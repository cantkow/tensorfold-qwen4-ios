#!/usr/bin/env python3
"""Repack an existing FITQ 2.0 Qwen4 desktop checkpoint into a compact iOS pack.

Preserves all quantized core, head, expert, and vision shards verbatim (zero-copy APFS clone
when supported), drops unused mtp.* weights, and converts BF16 PLE ngram_embedding shards
to per-tensor scaled FP8 E4M3 so disk footprint drops from ~55.1 GiB to ~33.6 GiB.
"""
from __future__ import annotations

import argparse
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Any, Dict, List, Tuple

import torch
from safetensors import safe_open


def _import_fitq_io(engine_root: Path):
    if str(engine_root) not in sys.path:
        sys.path.insert(0, str(engine_root))
    from tools.fitq2_quant import container_io as cio  # noqa: E402
    return cio


def _clone_or_copy(src: Path, dst: Path) -> None:
    if sys.platform == "darwin":
        res = subprocess.run(["cp", "-c", str(src), str(dst)], capture_output=True)
        if res.returncode == 0:
            return
    shutil.copy2(src, dst)


def _tensor_payload_bytes(cio: Any, t: torch.Tensor) -> Tuple[bytes, str, List[int]]:
    return cio._exact_to_bytes_dtype_shape(t)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--src", "--source-dir", dest="src", type=Path, required=True)
    ap.add_argument("--dst", "--out-dir", dest="dst", type=Path, required=True)
    ap.add_argument(
        "--engine-root",
        type=Path,
        default=Path(__file__).resolve().parent.parent.parent / "TensorFold-ios-engine",
    )
    ap.add_argument("--max-shard-mib", type=int, default=4096)
    ap.add_argument("--overwrite", action="store_true")
    args = ap.parse_args()

    t0 = time.monotonic()
    cio = _import_fitq_io(args.engine_root)

    src = args.src.resolve()
    dst = args.dst.resolve()
    if dst.exists() and not args.overwrite:
        raise FileExistsError(f"destination {dst} exists; pass --overwrite to replace")

    manifest = json.loads((src / cio.MANIFEST).read_text())
    src_meta = manifest["meta"]
    src_shards = src_meta["shards"]
    src_tensors = manifest["tensors"]
    src_tsha = src_meta["tensor_sha256"]
    src_cfg = json.loads((src / "config.json").read_text())

    # Identify verbatim-reusable shards (core, experts, vision) vs rebuilt shards (native, ple).
    keep_groups = {"core", "experts", "vision"}
    reused_old_indices: List[int] = []
    native_old_indices: List[int] = []
    ple_old_indices: List[int] = []
    for si, sh in enumerate(src_shards):
        grp = sh["group"]
        if grp in keep_groups:
            reused_old_indices.append(si)
        elif grp == "native":
            native_old_indices.append(si)
        elif grp == "ple":
            ple_old_indices.append(si)
        else:
            raise ValueError(f"unexpected shard group {grp!r} at index {si}")

    # Split reused shards so shard order stays: core, experts, native, ple, vision.
    reused_before = [si for si in reused_old_indices if src_shards[si]["group"] in ("core", "experts")]
    reused_after = [si for si in reused_old_indices if src_shards[si]["group"] == "vision"]

    # Collect native exact records excluding mtp.*
    native_recs = []
    dropped_mtp = 0
    for name in sorted(src_tensors):
        rec = src_tensors[name]
        if rec["shard"] not in native_old_indices:
            continue
        if name.startswith("mtp."):
            dropped_mtp += 1
            continue
        if rec["kind"] != "exact":
            raise ValueError(f"unexpected non-exact tensor {name!r} in native shard")
        native_recs.append((name, rec))

    # Collect PLE shard keys in sorted order.
    ple_keys = sorted(
        name for name, rec in src_tensors.items()
        if rec["shard"] in ple_old_indices and "ngram_embedding.shard_" in name
    )
    if not ple_keys:
        raise RuntimeError("no PLE ngram_embedding shards found in source pack")

    print(
        f"[plan] src={src.name} reused={len(reused_before)}+{len(reused_after)} shards, "
        f"native={len(native_recs)} (dropped {dropped_mtp} mtp.*), ple={len(ple_keys)} -> FP8 E4M3",
        flush=True,
    )

    # Pass 1: find global PLE amax across all 128 BF16 ngram_embedding shards.
    t_ple = time.monotonic()
    ple_by_shard: Dict[int, List[str]] = {}
    for k in ple_keys:
        ple_by_shard.setdefault(src_tensors[k]["shard"], []).append(k)
    amax = 0.0
    for si, keys in sorted(ple_by_shard.items()):
        sh_path = src / src_shards[si]["file"]
        with safe_open(sh_path, framework="pt") as f:
            for k in keys:
                m = float(f.get_tensor(k).abs().max().item())
                if m > amax:
                    amax = m
    scale_val = max(amax / 448.0, 1e-12)
    scale_tensor = torch.tensor([scale_val], dtype=torch.float32)
    inv_scale = 1.0 / float(scale_tensor.item())
    scale_key = "model.language_model.layers.1.ple.ple_embedding.ngram_embedding.weight_scale"
    print(f"[ple] amax={amax:.6f} scale={scale_val:.8e} ({time.monotonic() - t_ple:.1f}s)", flush=True)

    # Plan FP8 PLE shard grouping so each shard stays <= max_shard_mib.
    max_shard_bytes = args.max_shard_mib * 1024 * 1024
    ple_groups: List[List[str]] = []
    cur_grp: List[str] = []
    cur_bytes = 0
    for k in ple_keys:
        shape = src_tensors[k]["shape"]
        est = int(shape[0]) * int(shape[1]) + 256
        if cur_grp and cur_bytes + est > max_shard_bytes:
            ple_groups.append(cur_grp)
            cur_grp, cur_bytes = [], 0
        cur_grp.append(k)
        cur_bytes += est
    if cur_grp:
        ple_groups.append(cur_grp)

    n_total_shards = len(reused_before) + 1 + len(ple_groups) + len(reused_after)
    shard_names = [f"model-{i:05d}-of-{n_total_shards:05d}.safetensors" for i in range(1, n_total_shards + 1)]

    dst.parent.mkdir(parents=True, exist_ok=True)
    stage_dir = Path(tempfile.mkdtemp(prefix=f".{dst.name}.fitq2-ios-", dir=dst.parent))
    os.chmod(stage_dir, 0o755)

    try:
        new_shards_meta: List[Dict[str, Any]] = []
        new_tensors: Dict[str, Dict[str, Any]] = {}
        new_tsha: Dict[str, str] = {}
        weight_map: Dict[str, str] = {}
        total_payload_bytes = 0
        next_si = 0

        def add_reused_shard(old_si: int) -> None:
            nonlocal next_si, total_payload_bytes
            sh = src_shards[old_si]
            fname = shard_names[next_si]
            _clone_or_copy(src / sh["file"], stage_dir / fname)
            new_shards_meta.append({
                "file": fname,
                "bytes": sh["bytes"],
                "data_offset": sh["data_offset"],
                "sha256": sh["sha256"],
                "group": sh["group"],
            })
            # Gather exact byte lengths from safetensors header for total_size accounting.
            st_path = stage_dir / fname
            with open(st_path, "rb") as fp:
                hlen = int.from_bytes(fp.read(8), "little")
                st_hdr = json.loads(fp.read(hlen))
            for name, rec in src_tensors.items():
                if rec["shard"] != old_si:
                    continue
                rec_copy = deepcopy(rec)
                rec_copy["shard"] = next_si
                new_tensors[name] = rec_copy
                new_tsha[name] = src_tsha[name]
                for st_name in rec_copy["parts"].values():
                    weight_map[st_name] = fname
                    offs = st_hdr[st_name]["data_offsets"]
                    total_payload_bytes += int(offs[1]) - int(offs[0])
            print(
                f"[shard {next_si:2d}/{n_total_shards}] cloned {sh['group']:8s} -> {fname} "
                f"({sh['bytes'] / 1073741824:.3f} GiB)",
                flush=True,
            )
            next_si += 1

        # 1. Core + Experts shards (cloned verbatim).
        for old_si in reused_before:
            add_reused_shard(old_si)

        # 2. Native shard (rebuilt without mtp.*).
        native_pending = []
        native_by_old: Dict[int, List[Tuple[str, Dict[str, Any]]]] = {}
        for name, rec in native_recs:
            native_by_old.setdefault(rec["shard"], []).append((name, rec))
        for old_si, items in sorted(native_by_old.items()):
            with safe_open(src / src_shards[old_si]["file"], framework="pt") as f:
                for name, rec in items:
                    st_name = rec["parts"]["data"]
                    raw, st_dt, shape = _tensor_payload_bytes(cio, f.get_tensor(st_name))
                    native_pending.append(
                        cio._PendingRecord(
                            name=name,
                            record={
                                "kind": "exact",
                                "layer": int(rec["layer"]),
                                "role": str(rec["role"]),
                                "shape": shape,
                                "dtype": st_dt,
                                "parts": {"data": name},
                            },
                            parts=[cio._PendingPart(name, "data", st_dt, shape, raw)],
                            group="native",
                            layer=int(rec["layer"]),
                        )
                    )
        native_pending.sort(key=lambda r: r.name)
        fname = shard_names[next_si]
        nbytes, doff, shard_sha = cio.write_aligned_shard(stage_dir / fname, native_pending)
        new_shards_meta.append({
            "file": fname,
            "bytes": nbytes,
            "data_offset": doff,
            "sha256": shard_sha,
            "group": "native",
        })
        for r in native_pending:
            rec_entry = deepcopy(r.record)
            rec_entry["shard"] = next_si
            new_tensors[r.name] = rec_entry
            part = r.parts[0]
            new_tsha[r.name] = hashlib.sha256(part.data).hexdigest()
            weight_map[part.st_name] = fname
            total_payload_bytes += len(part.data)
            part.data = b""
        print(
            f"[shard {next_si:2d}/{n_total_shards}] wrote  native   -> {fname} "
            f"({nbytes / 1073741824:.3f} GiB, {len(native_pending)} tensors)",
            flush=True,
        )
        next_si += 1

        # 3. FP8 E4M3 PLE shards (stream one output shard at a time to keep host RAM low).
        open_handles: Dict[int, Any] = {}
        try:
            for gi, grp_keys in enumerate(ple_groups):
                pending = []
                if gi == 0:
                    s_raw, s_dt, s_shape = _tensor_payload_bytes(cio, scale_tensor)
                    pending.append(
                        cio._PendingRecord(
                            name=scale_key,
                            record={
                                "kind": "exact",
                                "layer": 1,
                                "role": "ple",
                                "shape": s_shape,
                                "dtype": s_dt,
                                "parts": {"data": scale_key},
                            },
                            parts=[cio._PendingPart(scale_key, "data", s_dt, s_shape, s_raw)],
                            group="ple",
                            layer=1,
                        )
                    )
                for k in grp_keys:
                    old_si = src_tensors[k]["shard"]
                    if old_si not in open_handles:
                        open_handles[old_si] = safe_open(src / src_shards[old_si]["file"], framework="pt")
                    t_bf16 = open_handles[old_si].get_tensor(k)
                    fp8 = (t_bf16.float() * inv_scale).clamp(-448.0, 448.0).to(torch.float8_e4m3fn)
                    raw, st_dt, shape = _tensor_payload_bytes(cio, fp8)
                    pending.append(
                        cio._PendingRecord(
                            name=k,
                            record={
                                "kind": "exact",
                                "layer": 1,
                                "role": "ple",
                                "shape": shape,
                                "dtype": st_dt,
                                "parts": {"data": k},
                            },
                            parts=[cio._PendingPart(k, "data", st_dt, shape, raw)],
                            group="ple",
                            layer=1,
                        )
                    )
                pending.sort(key=lambda r: r.name)
                fname = shard_names[next_si]
                nbytes, doff, shard_sha = cio.write_aligned_shard(stage_dir / fname, pending)
                new_shards_meta.append({
                    "file": fname,
                    "bytes": nbytes,
                    "data_offset": doff,
                    "sha256": shard_sha,
                    "group": "ple",
                })
                for r in pending:
                    rec_entry = deepcopy(r.record)
                    rec_entry["shard"] = next_si
                    new_tensors[r.name] = rec_entry
                    part = r.parts[0]
                    new_tsha[r.name] = hashlib.sha256(part.data).hexdigest()
                    weight_map[part.st_name] = fname
                    total_payload_bytes += len(part.data)
                    part.data = b""
                print(
                    f"[shard {next_si:2d}/{n_total_shards}] wrote  ple fp8  -> {fname} "
                    f"({nbytes / 1073741824:.3f} GiB, {len(pending)} tensors)",
                    flush=True,
                )
                next_si += 1
        finally:
            open_handles.clear()

        # 4. Vision shard (cloned verbatim).
        for old_si in reused_after:
            add_reused_shard(old_si)

        # 5. Write config.json, model.safetensors.index.json, fitq_manifest.json, and support files.
        cfg_doc = cio.config_document(src_cfg)
        cfg_bytes = (json.dumps(cfg_doc, sort_keys=True, indent=2, ensure_ascii=True) + "\n").encode("utf-8")
        cfg_sha = hashlib.sha256(cfg_bytes).hexdigest()

        sorted_tsha = {k: new_tsha[k] for k in sorted(new_tsha)}
        sorted_tensors = {k: new_tensors[k] for k in sorted(new_tensors)}
        w_sha = cio.weights_sha256(sorted_tsha, sorted_tensors)

        meta_doc: Dict[str, Any] = {
            "snapshot": src_meta.get("snapshot", cio.SNAPSHOT),
            "partial": src_meta.get("partial"),
            "names": src_meta["names"],
            "shards": new_shards_meta,
            "tensor_sha256": sorted_tsha,
            "weights_sha256": w_sha,
            "a8_block_size": src_meta.get("a8_block_size", cio.A8_BLOCK_DEFAULT),
            "model": {
                "model_type": str(cfg_doc.get("model_type", "qwen4_moe")),
                "config_sha256": cfg_sha,
            },
        }
        if src_meta.get("required_features"):
            meta_doc["required_features"] = src_meta["required_features"]

        index_doc = {
            "metadata": {"total_size": total_payload_bytes},
            "weight_map": {k: weight_map[k] for k in sorted(weight_map)},
        }
        cio._atomic_write_bytes(
            stage_dir / cio.INDEX,
            (json.dumps(index_doc, sort_keys=True, indent=2, ensure_ascii=True) + "\n").encode("utf-8"),
        )
        cio._atomic_write_bytes(stage_dir / "config.json", cfg_bytes)
        cio._atomic_write_bytes(stage_dir / cio.MANIFEST, cio.manifest_bytes(meta_doc, sorted_tensors))
        cio.copy_model_support_files(src, stage_dir)
        cio._fsync_dir(stage_dir)

        if not dst.exists():
            os.rename(stage_dir, dst)
        else:
            backup = Path(tempfile.mkdtemp(prefix=f".{dst.name}.fitq2-old-", dir=dst.parent))
            os.rmdir(backup)
            os.rename(dst, backup)
            try:
                os.rename(stage_dir, dst)
            except BaseException:
                os.rename(backup, dst)
                raise
            cio._fsync_dir(dst.parent)
            shutil.rmtree(backup)
        cio._fsync_dir(dst.parent)
    except BaseException:
        if stage_dir.exists():
            shutil.rmtree(stage_dir, ignore_errors=True)
        raise

    total_disk = sum(s["bytes"] for s in new_shards_meta)
    print(
        f"[DONE] {dst}: {len(new_tensors)} records, {len(new_shards_meta)} shards, "
        f"{total_disk / 1073741824:.2f} GiB total, weights_sha256={w_sha[:16]}... "
        f"in {time.monotonic() - t0:.1f}s",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
