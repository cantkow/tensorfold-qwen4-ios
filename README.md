# TensorFold Qwen4-35B-A3B for iPhone & iPad (Metal 4 NAX + FITQ 2.0)

Run **Qwen4-35B-A3B** (a 35-billion-parameter multimodal Mixture-of-Experts LLM with native vision, tool calling, and voice) **100% locally and offline** on **M5 iPad Pro** and **iPhone 17 Pro / 17 Pro Max** with a **free Apple ID** (zero paid entitlements, zero LAN server, zero Zig install required).

Supports **three prebuilt multimodal iOS/iPadOS model packs** selectable inside the app's **Models** tab:
- **FITQ 2.0 3.0 bpw (`34.38 GiB`, 24 files, highest accuracy):** [BobClawblaw/Qwen4-35B-A3B-FITQ2-3bpw-iOS](https://huggingface.co/BobClawblaw/Qwen4-35B-A3B-FITQ2-3bpw-iOS) - **10/10 logic** (thinking off and on), **49/50 (98.0%) GSM8K**, **51/57 (89.5%) MMLU**, **6/6 vision**, **18/18 structured**, **5/5 tools** ([Live Report](https://recipes.c21r.com/target/qwen4-35b-fitq2-3bpw-ios-m5/20261222-200440-quick/) | [Logic Traces](https://recipes.c21r.com/logic/qwen4-35b-fitq2-3bpw-ios-m5/))
- **EXL3 2.5 bpw Abliterated v1 (`31.66 GiB`, 57 files, fastest Metal 4 NAX):** [BobClawblaw/Qwen4-35B-A3B-Abliterated-v1-EXL3-2p5bpw-iOS](https://huggingface.co/BobClawblaw/Qwen4-35B-A3B-Abliterated-v1-EXL3-2p5bpw-iOS) - **9/10 logic**, **6/6 vision**, **`76.0 tok/s` photo prefill / `21.3 tok/s` decode** on M5 iPad Pro, **`52.2 tok/s` / `13.3 tok/s`** on iPhone 17 Pro Max ([Live Report](https://recipes.c21r.com/target/qwen4-35b-abliterated-v1-exl3-2p5bpw-ios-m5/20261209-144801-quick/) | [Logic Traces](https://recipes.c21r.com/logic/qwen4-35b-abliterated-v1-exl3-2p5bpw-ios-m5/) | [32K Prefill](https://recipes.c21r.com/target/qwen4-35b-abliterated-v1-exl3-2p5bpw-ios-m5/20261209-145126-prefill-32k/))
- **EXL3 2.0 bpw Abliterated v1 (`29.79 GiB`, 57 files, smallest footprint):** [BobClawblaw/Qwen4-35B-A3B-Abliterated-v1-EXL3-2bpw-iOS](https://huggingface.co/BobClawblaw/Qwen4-35B-A3B-Abliterated-v1-EXL3-2bpw-iOS) - **8/10 -> 9/10 logic**, **47/50 (94.0%) GSM8K**, **49/57 (86.0%) MMLU**, **6/6 vision**, **113 tok/s** M5 Ultra decode ([Live Report](https://recipes.c21r.com/target/qwen4-35b-abliterated-v1-exl3-2bpw-ios-m5/20261222-190632-quick/) | [Logic Traces](https://recipes.c21r.com/logic/qwen4-35b-abliterated-v1-exl3-2bpw-ios-m5/))
- **Prebuilt iOS Engine (`libtensorfold_qwen4_ios.a`, `5.0 MB`):** [GitHub Release `v0.4.0`](https://github.com/cantkow/tensorfold-qwen4-ios/releases/tag/v0.4.0) (built from [cantkow/TensorFold](https://github.com/cantkow/TensorFold/tree/feat/qwen4-ios-fitq2) `feat/qwen4-ios-fitq2` @ `513bdf650f`)
- **Live Telemetry & Recipe Hub:** [recipes.c21r.com/recipe/tensorfold-qwen4-ios](https://recipes.c21r.com/recipe/tensorfold-qwen4-ios/)

## Live On-Device Screenshots

Captured directly from physical devices running completely standalone with zero server offload:

<table>
  <tr>
    <td width="68%" valign="top">
      <img src="docs/screenshots/ipad-m5-pro-live.png" alt="M5 iPad Pro running Qwen4-35B-A3B locally at 76 tok/s photo prefill and 21.3 tok/s decode" />
      <p align="center"><b>M5 iPad Pro 13-inch (iPadOS 27.2.1, Apple M5 GPU)</b><br/>Text: <code>72.1 tok/s</code> prefill / <code>21.3 tok/s</code> decode &bull; Photo: <code>76.0 tok/s</code> prefill / <code>18.7 tok/s</code> decode (<code>LRU 2475/2475</code> warm)</p>
    </td>
    <td width="32%" valign="top">
      <img src="docs/screenshots/iphone-17-pro-max-live.png" alt="iPhone 17 Pro Max running Qwen4-35B-A3B vision locally at 52.2 tok/s prefill and 12.0 tok/s decode" />
      <p align="center"><b>iPhone 17 Pro Max (iOS 27.2.1, A19 Pro)</b><br/>Photo: <code>52.2 tok/s</code> prefill / <code>12.0 tok/s</code> decode (<code>2.61 GiB</code> Metal RAM, <code>3.29 GiB</code> ceiling)</p>
    </td>
  </tr>
</table>

## Model Pack Comparison (`recipe-harness` on Apple M5 Ultra, `64K` BF16 KV, Vision + Tools + Grammar)

| Pack | Format & Size | Logic (Off / On) | GSM8K | MMLU | Vision | Tools / Struct | M5 Ultra Decode | Telemetry |
| --- | --- | :---: | :---: | :---: | :---: | :---: | :---: | --- |
| **[FITQ2-3bpw-iOS](https://huggingface.co/BobClawblaw/Qwen4-35B-A3B-FITQ2-3bpw-iOS)** | FITQ 2.0 mixed `fq2..fq4` (3.0 bpw) + `fq6` dense/head + FP8 PLE (`34.38 GiB`, 24 files) | **10/10 / 10/10** | **49/50 (98.0%)** | **51/57 (89.5%)** | **6/6** | **5/5 / 18/18** | `50.4-52.7 tok/s` (`33.4 tok/s` in `2 GiB` LRU, 32/32 bit-exact) | [Dossier](https://recipes.c21r.com/target/qwen4-35b-fitq2-3bpw-ios-m5/20261222-200440-quick/) / [Logic](https://recipes.c21r.com/logic/qwen4-35b-fitq2-3bpw-ios-m5/) |
| **[EXL3-2p5bpw-iOS](https://huggingface.co/BobClawblaw/Qwen4-35B-A3B-Abliterated-v1-EXL3-2p5bpw-iOS)** | EXL3 `2.5 bpw` `mul1` + MLX Q4 `g64` + FP8 PLE (`31.66 GiB`, 57 files) | **9/10 / 9/10** | - | - | **6/6** | **5/5 / 18/18** | `142.5-143.4 tok/s` (`4,409 tok/s` 32K prefill) | [Dossier](https://recipes.c21r.com/target/qwen4-35b-abliterated-v1-exl3-2p5bpw-ios-m5/20261209-144801-quick/) / [Logic](https://recipes.c21r.com/logic/qwen4-35b-abliterated-v1-exl3-2p5bpw-ios-m5/) |
| **[EXL3-2bpw-iOS](https://huggingface.co/BobClawblaw/Qwen4-35B-A3B-Abliterated-v1-EXL3-2bpw-iOS)** | EXL3 `2.0 bpw` `mul1` + MLX Q4 `g64` + FP8 PLE (`29.79 GiB`, 57 files) | **8/10 / 9/10** | **47/50 (94.0%)** | **49/57 (86.0%)** | **6/6** | **5/5 / 18/18** | `112.1-114.1 tok/s` (`2,823 tok/s` prefill) | [Dossier](https://recipes.c21r.com/target/qwen4-35b-abliterated-v1-exl3-2bpw-ios-m5/20261222-190632-quick/) / [Logic](https://recipes.c21r.com/logic/qwen4-35b-abliterated-v1-exl3-2bpw-ios-m5/) |

## Live Benchmarks (Real Mobile Hardware, Standalone)

All mobile runs below use the `31.66 GiB` `EXL3-2p5bpw-iOS` pack (`ctx=2048`) under free Apple Personal Team Jetsam limits:

| Device | Workload | Before (Scalar) | After (Metal 4 NAX) | Speedup | Live Telemetry |
| --- | --- | --- | --- | --- | --- |
| **M5 iPad Pro 13-inch** (`iPad17,4`, `applegpu_g17g`) | Text (`189` prompt / `260` gen) | `7.4` prefill / `4.9` decode | **`72.1 tok/s` prefill / `21.3 tok/s` decode** | **9.7x / 4.3x** | `83.1%` hit (`2,475` slots), `4.04 GiB` Metal |
| **M5 iPad Pro 13-inch** (`iPad17,4`, `applegpu_g17g`) | Multimodal Photo (`139` prompt / `38` gen) | `7.4` prefill / `4.8` decode | **`76.0 tok/s` prefill / `18.7 tok/s` decode** | **10.3x / 3.9x** | `63.7%` hit (LRU stayed warm), `4.05 GiB` Metal |
| **iPhone 17 Pro Max** (`iPhone18,2`, `applegpu_g18p`) | Text (`189` prompt / `115` gen) | - | **`44.6 tok/s` prefill / `13.3 tok/s` decode** | - | `924` slots, `2.59 GiB` Metal |
| **iPhone 17 Pro Max** (`iPhone18,2`, `applegpu_g18p`) | Text long reply (`27` prompt / `442` gen) | - | **`28.2 tok/s` prefill / `12.7 tok/s` decode** | - | `924/924` warm, `2.60 GiB` Metal (`0.36 GiB` avail) |
| **iPhone 17 Pro Max** (`iPhone18,2`, `applegpu_g18p`) | Multimodal Photo (`136` prompt / `123` gen) | `4.2` prefill / `2.5` decode | **`52.2 tok/s` prefill / `12.0 tok/s` decode** | **12.4x / 4.8x** | `57.5%` hit (`5,176 ms` IO), `2.61 GiB` Metal |

## Install on Your Own iPhone or iPad (5 Minutes, Free Apple ID)

### Requirements
- **Apple device with Metal 4 + NAX tensor units:** M5 iPad Pro (`iPad17,4`, 16 GB) or iPhone 17 Pro / 17 Pro Max (`iPhone18,2`, 12 GB) or newer, running iOS / iPadOS 26+, with **~35-40 GB free storage** for the model pack.
- **Mac with Xcode 16+** (Xcode 26+ recommended for Metal 4 SDK) and any **free Apple ID** (no paid Apple Developer account required).
- **No Zig installation required:** `./scripts/fetch_ios_lib.sh` pulls the prebuilt `libtensorfold_qwen4_ios.a` static library directly from GitHub Releases.

### Step 1: Clone and Fetch the Prebuilt Engine Library

```bash
git clone https://github.com/cantkow/tensorfold-qwen4-ios.git
cd tensorfold-qwen4-ios
./scripts/fetch_ios_lib.sh
```

### Step 2: Build and Install on Your Device

First enable **Settings -> Privacy & Security -> Developer Mode** on your iPhone or iPad and connect it to your Mac (USB or paired Wi-Fi).

#### Option A: Install with Xcode (Easiest)
1. Open `app/TensorFoldQwen4.xcodeproj` in Xcode.
2. Click the **TensorFoldQwen4** project -> **TensorFoldQwen4** target -> **Signing & Capabilities**.
3. Under **Team**, select your Apple ID (Personal Team works out of the box).
4. **Important:** Change **Bundle Identifier** from `org.bobclawblaw.tensorfold-qwen4` to something unique to you (for example `com.yourname.tensorfold-qwen4`), because Apple requires Bundle IDs to be globally unique per Apple Team.
5. Select your physical iPhone or iPad in Xcode's device selector at the top and press **Run (`Cmd+R`)**.
6. On first install with a free Apple ID, open **Settings -> General -> VPN & Device Management** on your iPhone/iPad and tap **Trust** for your Apple ID certificate.

#### Option B: One-Line Terminal Deploy
Find your device UDID with `xcrun devicectl list devices` and pass your Apple Team ID plus a unique Bundle ID:

```bash
./scripts/deploy_ios.sh <DEVICE_UDID> <YOUR_TEAM_ID> com.yourname.tensorfold-qwen4
```

### Step 3: Download a Model Pack Inside the App

1. Open **TensorFold Qwen4** on your iPhone or iPad.
2. Switch to the **Models** tab.
3. Under **Download Model Pack from Hugging Face**, tap **Select** on any built-in preset (`FITQ 2.0 3.0 bpw`, `EXL3 2.5 bpw`, or `EXL3 2.0 bpw`) and tap **Download from Hugging Face** (resumable streaming HTTPS with stall recovery).
4. Once downloaded, tap **Load** and switch to **Chat**.

> **Optional faster local Wi-Fi transfer from your Mac:** If you already have one or more packs on your Mac, serve them with HTTP `Range` resume:
> ```bash
> python3 scripts/serve_pack_lan.py /path/to/pack1 /path/to/pack2 --host 0.0.0.0 --port 8765
> ```
> Then enter `http://<your-mac-ip>:8765` under **LAN Pack Server** in the app's **Models** tab and tap **Browse LAN Packs**.

> **Paid Apple Developer Program bonus:** Personal Teams run cleanly under default Jetsam limits (`3.29 GiB` on iPhone 17 Pro Max, `4.99 GiB` on M5 iPad Pro). With a paid Apple Developer account, enabling the `com.apple.developer.kernel.increased-memory-limit` entitlement automatically expands the GPU LRU expert cache for higher hit rates and faster decode.

## Features

- **FITQ 2.0 + EXL3 Metal 4 Engine (`513bdf650f`):** Runs both FITQ 2.0 (`fq2..fq4` mixed routed experts + `fq6` dense/`lm_head`, lazy `pread()` container open, vectorized K-split Metal kernels, fused dense `gate+up+SwiGLU`, and streaming GPU LRU expert cache) and EXL3 (`2.0 bpw` / `2.5 bpw` `mul1` NAX + MLX Q4 `g64` backbone) from the same universal binary.
- **Native Metal 4 Multimodal Vision + Optional On-Device OCR:** Attach photos from Camera or Photo Library with zero-copy `FileRepresentation` import, per-photo `64t / 128t / 192t / 256t` vision token presets, optional Apple Neural Engine OCR (`VNRecognizeTextRequest`), and block-by-block streamed Metal ViT + 3D M-RoPE (`~61 MiB` staging buffer instead of `852 MiB`).
- **Native On-Device Tool Calling:** Parses Qwen4's `<tool_call>` XML format and continues inside the live KV cache across up to 4 tool rounds (`run_javascript` via JavaScriptCore, `get_device_info`, clipboard read/write, local notes, iOS Calendar/Reminders via EventKit, Apple Shortcuts, optional `web_fetch`).
- **Offline Speech Input & Optional Voice Synthesis:** On-device `SFSpeechRecognizer` + `AVAudioEngine` microphone dictation (plus optional auto-send) and sentence-buffered `AVSpeechSynthesizer` spoken replies.
- **Full Markdown, Emoji Streaming, Persistent Chat History & Context Compaction:** Incremental UTF-8 byte buffering prevents split multi-byte emojis, `MarkdownMessageView` renders headings, bold/italic, lists, tables, blockquotes, and copyable code blocks, and conversations persist locally with automatic 85% context compaction and one-tap keyboard dismissal.
- **Native Dual-Display & Foldable Support (iOS 27.1+):** Adapts automatically between compact bottom tabs on outer cover displays and a balanced 2-pane `NavigationSplitView` sidebar (workspace switcher, live engine/KV status, searchable chat history) on unfolded wide displays and iPad Pro, preserves live drafts and attachments across fold transitions, aligns split columns and tabletop flex clearance to iOS 27.1+ `ReservedRegion.Kind.division` fold geometry, and reports live display/fold telemetry in the Probe tab.

## How a 35B Multimodal Model Fits Inside iPhone & iPad RAM

Running a 35B-parameter MoE (`3B` active per token) with a `19.07 GiB` Per-Layer Embedding (PLE) table inside mobile Jetsam ceilings uses seven engine innovations in [cantkow/TensorFold](https://github.com/cantkow/TensorFold/tree/feat/qwen4-ios-fitq2) (`feat/qwen4-ios-fitq2` @ `513bdf650f`):

1. **Zero-VA `pread()` Checkpoint I/O (EXL3 + FITQ 2.0):** Reads the `19.07 GiB` FP8 E4M3 PLE table and `0.95 GiB` `embed_tokens` directly by file descriptor and byte offset (~2-6 KB per token) without `mmap()`ing 20+ GiB of virtual address space.
2. **Vectorized K-Split FITQ 2.0 Metal Kernels + Streaming GPU LRU Cache:** Decodes all 16 FITQ 2.0 lattice codes (`fq1..fq8`, Hadamard-rotated 16x16 tiles) directly in Metal (`fitq2_fast.metal`) with fused dense `gate+up+SwiGLU`, 64-bit pointer-indexed MoE expert dispatch, and 32 MiB `mmap(ANONYMOUS)` + `bufferNoCopy` GPU LRU chunks loaded via parallel `dispatch_apply_f` `pread()` (32.9x faster than scalar FITQ 2.0, 32/32 bit-exact between `2 GiB` LRU and resident mode).
3. **Fused Metal 4 NAX16 + Wide Q4 `g64` Backbone (EXL3 Packs):** Quantizes the `4.32 GiB` BF16 text backbone to `1.25 GiB` MLX Q4 `g64` with fused Hyper-Connections, fused shared `gate+up+SwiGLU`, mixed-format `projectPacked` / `projectPair`, 4-col/simdgroup `r1` decode GEMV, and Metal 4 `uint4b_format` `nax16` hardware tensor-core GEMM.
4. **Vectorized `2.0 / 2.5 bpw` Decode GEMV + Metal 4 NAX Multi-Row EXL3 Experts:** Low-register FP32 decode GEMV for `rows=1` paired with Metal 4 NAX cooperative-tensor kernels (`m8`, `m16`, `p32`, `p64`, fused prefill `gate+up`) for multi-row speculative verification and prefill.
5. **Overlapped GPU/CPU Streaming LRU Cache & Jetsam Suspend:** Sizes the `mmap`-backed shared Metal LRU pool from `os_proc_available_memory()`, overlaps CPU NVMe expert reads with GPU `shared_expert` execution, and `munmap()`s LRU chunks on memory pressure or backgrounding to return physical RAM immediately to Jetsam.
6. **Zero-Weight Lossless N-Gram Prompt-Lookup Speculative Decoding:** Scans recent prompt and conversation history for 3-to-5-gram matches, verifies multiple candidate rows in one forward pass, and commits accepted frames with zero-copy `State.keep()` slot swaps.
7. **Block-Streamed Metal ViT:** Streams one vision transformer block at a time (`~30.5 MiB`) through a single `~61 MiB` staging buffer instead of loading the entire `852 MiB` vision tower into GPU RAM.

## Building the Zig Engine or Custom Packs from Source (Optional)

You only need Zig 0.17+ if you want to modify the Metal shaders or Zig engine code:

```bash
git clone -b feat/qwen4-ios-fitq2 https://github.com/cantkow/TensorFold.git ../TensorFold-ios-engine
./scripts/build_ios_lib.sh
```

To repack a desktop FITQ 2.0 3bpw checkpoint into an iOS/iPadOS pack (FP8 PLE + drop unused MTP):

```bash
python3 scripts/build_fitq2_ios_pack.py \
  --source-dir /path/to/Qwen4-35B-A3B-FITQ2-3bpw-mixed \
  --out-dir /path/to/Qwen4-35B-A3B-FITQ2-3bpw-iOS
```

To build a custom EXL3 2.0 or 2.5 bpw mobile pack from a `4.0 bpw` EXL3 checkpoint:

```bash
python3 scripts/build_ios_pack.py \
  --source-dir /path/to/Qwen4-35B-A3B-Abliterated-v1-EXL3-4bpw-metal \
  --hess-dir /path/to/qwen4_hessians \
  --out-dir /path/to/Qwen4-35B-A3B-Abliterated-v1-EXL3-2p5bpw-iOS \
  --backbone-bits 4 \
  --expert-bits 2.5 \
  --include-vision \
  --workers 4
```

## Repository Layout

- `app/` - Universal SwiftUI iPhone & iPad app (`TensorFoldQwen4.xcodeproj` with shared scheme)
- `docs/screenshots/` - Live on-device screenshots from M5 iPad Pro and iPhone 17 Pro Max
- `include/tensorfold_qwen4_ios.h` - C ABI bridge between Swift and the Zig Metal 4 engine
- `scripts/fetch_ios_lib.sh` - Fetch prebuilt `libtensorfold_qwen4_ios.a` from GitHub Releases (no Zig needed)
- `scripts/deploy_ios.sh` - Build, sign, and install `TensorFoldQwen4.app` on a physical iPhone or iPad
- `scripts/build_ios_lib.sh` - Cross-compile `libtensorfold_qwen4_ios.a` from source (`aarch64-ios`, `ReleaseFast`)
- `scripts/build_fitq2_ios_pack.py` - Repack a FITQ 2.0 checkpoint into a compact mobile pack (FP8 PLE, drop MTP, keep BF16 vision)
- `scripts/build_ios_pack.py` - Quantize and package EXL3 2.0-2.5 bpw + Q4/Q8 + vision mobile packs
- `scripts/serve_pack_lan.py` - Multi-pack local HTTP server with `Range` resume for fast Wi-Fi model transfers
- `scripts/push_pack_devicectl.py` - Copy a local model pack directly to an iPhone or iPad via `devicectl`
- `scripts/test_macos_c_api.c` - Host macOS C-ABI harness for verifying `pread()`, LRU cache, and Metal 4 parity
