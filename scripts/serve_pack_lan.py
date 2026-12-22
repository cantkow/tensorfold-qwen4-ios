#!/usr/bin/env python3
"""Multi-pack LAN HTTP server with HTTP Range resume for TensorFoldQwen4.app."""
from __future__ import annotations

import argparse
import functools
import http.server
import json
from pathlib import Path
import socket
from typing import Dict, List, Tuple
import urllib.parse


def detect_lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("1.1.1.1", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def inspect_pack(pack_dir: Path) -> Dict[str, object]:
    files: List[Dict[str, object]] = []
    total = 0
    has_vision = False
    is_fitq = (pack_dir / "fitq_manifest.json").is_file()
    for p in sorted(pack_dir.iterdir()):
        if p.is_file() and not p.name.startswith("."):
            sz = p.stat().st_size
            total += sz
            if p.name.startswith("vision-") and p.suffix == ".safetensors":
                has_vision = True
            files.append({"name": p.name, "size": sz})
    if not has_vision and is_fitq:
        cfg = (pack_dir / "config.json").read_text(errors="ignore")
        if '"vision_config"' in cfg:
            has_vision = True
    fmt = "FITQ 2.0" if is_fitq else "EXL3"
    return {
        "name": pack_dir.name,
        "total_bytes": total,
        "file_count": len(files),
        "has_vision": has_vision,
        "format": fmt,
        "files": files,
    }


class PackHandler(http.server.BaseHTTPRequestHandler):
    def __init__(self, *args, packs: Dict[str, Path], default_pack: str, **kwargs):
        self.packs = packs
        self.default_pack = default_pack
        super().__init__(*args, **kwargs)

    def _send_json(self, obj: object) -> None:
        payload = json.dumps(obj, indent=2).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def _serve_file(self, target: Path) -> None:
        if not target.is_file():
            self.send_error(404, "Not found")
            return
        size = target.stat().st_size
        start = 0
        end = size - 1
        status = 200
        rng = self.headers.get("Range")
        if rng and rng.startswith("bytes="):
            spec = rng[len("bytes="):].split(",")[0].strip()
            parts = spec.split("-", 1)
            try:
                if parts[0]:
                    start = int(parts[0])
                if len(parts) > 1 and parts[1]:
                    end = min(end, int(parts[1]))
                if start < 0 or start >= size or end < start:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{size}")
                    self.end_headers()
                    return
                status = 206
            except ValueError:
                start, end, status = 0, size - 1, 200

        length = max(0, end - start + 1) if size > 0 else 0
        self.send_response(status)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(length))
        if status == 206:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        if length == 0:
            return
        with target.open("rb") as f:
            f.seek(start)
            rem = length
            while rem > 0:
                chunk = f.read(min(4 * 1024 * 1024, rem))
                if not chunk:
                    break
                try:
                    self.wfile.write(chunk)
                except (BrokenPipeError, ConnectionResetError):
                    return
                rem -= len(chunk)

    def do_GET(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path

        if path == "/packs.json":
            entries = []
            for name in sorted(self.packs):
                info = inspect_pack(self.packs[name])
                entries.append({
                    "name": info["name"],
                    "total_bytes": info["total_bytes"],
                    "file_count": info["file_count"],
                    "has_vision": info["has_vision"],
                    "format": info["format"],
                })
            self._send_json({"packs": entries})
            return

        if path == "/manifest.json":
            info = inspect_pack(self.packs[self.default_pack])
            self._send_json({"model_name": self.default_pack, "files": info["files"]})
            return

        if path.startswith("/files/"):
            rel = urllib.parse.unquote(path[len("/files/"):])
            if "/" in rel or "\\" in rel or rel in ("", ".", ".."):
                self.send_error(400, "Invalid file name")
                return
            self._serve_file(self.packs[self.default_pack] / rel)
            return

        if path.startswith("/packs/"):
            rest = path[len("/packs/"):]
            parts = rest.split("/", 1)
            if len(parts) != 2:
                self.send_error(404, "Bad pack path")
                return
            pack_name = urllib.parse.unquote(parts[0])
            sub = parts[1]
            pack_dir = self.packs.get(pack_name)
            if pack_dir is None:
                self.send_error(404, f"Unknown pack: {pack_name}")
                return
            if sub == "manifest.json":
                info = inspect_pack(pack_dir)
                self._send_json({"model_name": pack_name, "files": info["files"]})
                return
            if sub.startswith("files/"):
                rel = urllib.parse.unquote(sub[len("files/"):])
                if "/" in rel or "\\" in rel or rel in ("", ".", ".."):
                    self.send_error(400, "Invalid file name")
                    return
                self._serve_file(pack_dir / rel)
                return

        self.send_error(404, "Use /packs.json, /manifest.json, or /packs/<name>/manifest.json")


def collect_packs(pack_dirs: List[Path], models_dir: Path | None) -> Tuple[Dict[str, Path], str]:
    found: Dict[str, Path] = {}
    order: List[str] = []
    for p in pack_dirs:
        rp = p.resolve()
        if not (rp / "config.json").is_file():
            raise SystemExit(f"Not a model pack directory (missing config.json): {rp}")
        found[rp.name] = rp
        order.append(rp.name)
    if models_dir is not None:
        rm = models_dir.resolve()
        for child in sorted(rm.iterdir()):
            if child.is_dir() and (child / "config.json").is_file():
                if child.name not in found:
                    found[child.name] = child
                    order.append(child.name)
    if not found:
        raise SystemExit("No model pack directories found.")
    return found, order[0]


def main() -> None:
    ap = argparse.ArgumentParser(description="Serve one or more Qwen4 iOS model packs over LAN HTTP")
    ap.add_argument("pack_dirs", nargs="*", type=Path, help="One or more model pack directories")
    ap.add_argument("--models-dir", type=Path, default=None, help="Auto-discover all packs in this directory")
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=8765)
    args = ap.parse_args()

    packs, default_pack = collect_packs(args.pack_dirs, args.models_dir)
    lan_ip = detect_lan_ip()
    handler = functools.partial(PackHandler, packs=packs, default_pack=default_pack)
    server = http.server.ThreadingHTTPServer((args.host, args.port), handler)
    print(f"Serving {len(packs)} pack(s) at http://{lan_ip}:{args.port} (default: {default_pack})", flush=True)
    for name, p in sorted(packs.items()):
        info = inspect_pack(p)
        gib = float(info["total_bytes"]) / (1024 ** 3)
        print(f"  - {name} ({gib:.2f} GiB, {info['format']}, vision={info['has_vision']})", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
