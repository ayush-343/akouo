<p align="center">
  <img src="docs/assets/akouo-icon.png" alt="Akouo" width="128" height="128" />
</p>

# Akouo

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: macOS 14+ Apple Silicon](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-black?logo=apple)](https://github.com/ayush-343/akouo/releases/latest)
[![Open Weights: Hugging Face](https://img.shields.io/badge/Open%20Weights-Hugging%20Face-FFD21E?logo=huggingface&logoColor=black)](https://huggingface.co/JustCoding343/akouo-cleanup)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

**Open-source, open-weights, 100% on-device macOS dictation.**  
Hold `Fn`, speak, release — your words are transcribed locally on Apple Silicon, optionally cleaned up by a fine-tuned on-device LLM, and pasted straight at your cursor in any app.

No account. No subscription. No cloud. No analytics.

---

## Highlights

- **Fully Open Source & Open Weights**: MIT-licensed native Swift/SwiftUI macOS app, reproducible Python/Colab training pipeline in [`training/`](training/), and open-weight GGUF cleanup models on [Hugging Face](https://huggingface.co/JustCoding343/akouo-cleanup).
- **Fast On-Device Speech Recognition (English & Multilingual)**: Choose between **NVIDIA Parakeet TDT 0.6B v2** (English, fastest) and **Parakeet TDT 0.6B v3** (25 European languages) running natively on Apple Silicon via [FluidAudio](https://github.com/FluidInference/FluidAudio).
- **Live Streaming Preview**: Watch your words appear in real time above the loudness-reactive gradient indicator as you speak.
- **Voice Edit / Command Mode**: Highlight text in any app, hold **Right Option** (configurable in Settings), speak a command (*"make this shorter"*, *"turn into bullet points"*, *"fix grammar"*), and release — rewritten locally on-device without touching the cloud.
- **Browser-Aware App Tone & Formatting**: Detects both native macOS apps and active browser tabs (Gmail, Outlook, Slack Web, WhatsApp Web, Discord Web, GitHub, Google Docs) to adapt tone across 5 categories (**Email**, **Work Messaging**, **Personal Messaging**, **Code & Terminal**, **Docs & General**) with 5 styles (`Formal`, `Natural`, `Casual`, `Very Casual`, `Code`), opt-in **AI Polish**, and a live style badge on the floating indicator.
- **Optional Smart Formatting (Open Weights — Dual Tier)**: Choose between **`akouo-cleanup-v3` Pro** (fine-tuned **Qwen3-1.7B**, `Q4_K_M`, 1.0 GB, Apache-2.0) for best accuracy (`0.0%` over-edit, `93.0%` semantic exact on hard handwritten dictation) or **`akouo-cleanup-v1` Fast** (fine-tuned **Qwen3-0.6B**, `Q8_0`, 610 MB) for ultra-low memory — both running locally via [llama.cpp](https://github.com/ggml-org/llama.cpp) and protected by a deterministic **Guard** that prevents hallucinations and over-editing.
- **Smooth Loudness-Reactive Voice UI**: Floating borderless glass indicator with a fluid rotating gradient aura and waveform that smoothly expands and contracts with your voice loudness — plus a distinct emerald lock cue in double-tap **hands-free** mode.
- **Personal Dictionary & Recent History**: Add custom names, acronyms, and spoken-to-written replacements in Settings, and 1-click copy recent dictations from the menu bar (kept strictly in RAM, never written to disk).
- **Privacy First**: Audio stays on your Mac and is discarded immediately after transcription (unless you opt in to *Keep audio*).

---

## Pipeline Architecture

```mermaid
flowchart LR
    A["🎙️ Hold Fn & Speak"] --> CTX["App Context<br/>(App + Browser Tab)"]
    A --> B["Parakeet TDT v2 / v3<br/>(On-Device ASR)"]
    B --> C{"3-Way Cleanup Gate"}
    C -- "Clean text" --> G["Vocabulary → App Tone → Paste"]
    C -- "Fillers only (~0.1 ms)" --> F0["Deterministic FillerCleaner"] --> G
    C -- "Lists / Quotes / Corrections" --> D["Local Qwen3 GGUF<br/>(llama.cpp Metal, Dual KV Cache)"]
    D --> E{"Safety Guard +<br/>Repeat Check"}
    E -- "Pass" --> G
    E -- "Fallback" --> F0
    CTX --> G
```

---

## Open Weights & Models

Every model in Akouo is **open-weight**, **SHA-256 verified** on download, and runs **100% locally** on Apple Silicon:

| Tier / Component | Model | Base & Recipe | License | Size | Runtime & Manifest | Source |
| :--- | :--- | :--- | :--- | :---: | :--- | :--- |
| **Speech-to-Text (English)** | NVIDIA Parakeet TDT 0.6B v2 | Conformer-TDT | CC-BY-4.0 | ~600 MB | CoreML / FluidAudio | Auto-downloaded in app |
| **Speech-to-Text (25 Languages)** | NVIDIA Parakeet TDT 0.6B v3 | Conformer-TDT | CC-BY-4.0 | ~600 MB | CoreML / FluidAudio | Selectable in Settings |
| **Smart Cleanup — Pro (Recommended)** | `akouo-cleanup-v3-Q4_K_M.gguf` | **Qwen3-1.7B** LoRA (`r=32`, Unsloth + `packing=True`, 56k pairs) | Apache-2.0 | 1.0 GB | GGUF (`Q4_K_M`) / `llama.cpp` · `manifest-pro.json` | [Hugging Face](https://huggingface.co/JustCoding343/akouo-cleanup) |
| **Smart Cleanup — Fast (Lightweight)** | `akouo-cleanup-v1-Q8_0.gguf` | **Qwen3-0.6B** LoRA (`r=16`, HF SFTTrainer) | Apache-2.0 | 610 MB | GGUF (`Q8_0`) / `llama.cpp` · `manifest.json` | [Hugging Face](https://huggingface.co/JustCoding343/akouo-cleanup) |

### Open-Weights Verification & Reproducibility

- **Hugging Face Repository**: [`JustCoding343/akouo-cleanup`](https://huggingface.co/JustCoding343/akouo-cleanup)
  - `akouo-cleanup-v3-Q4_K_M.gguf` (`manifest-pro.json`) — SHA-256: `8ef6430ae8f1e8f2acb1e7bf5e9fdb0f78f10fcd4c41f1209a3e3d36fbc04268`
  - `akouo-cleanup-v1-Q8_0.gguf` (`manifest.json`) — SHA-256: `dc8c5fee4a78e082a3165b4e587db2b650b1d018412fe1b0d972ff6e040a6496`
- **Full Training Pipeline**: Synthetic pair generation, Kokoro TTS → Parakeet ASR noise pairs, 1-click Colab Unsloth LoRA fine-tuning ([`training/notebooks/04_06_unsloth_v3.ipynb`](training/notebooks/04_06_unsloth_v3.ipynb)), GGUF quantization, and the frozen 500-case exam (`shared/exam.jsonl`) + 71-case handwritten stress set (`shared/handwritten_cases.json`) are all open source in [`training/`](training/).

---

## Benchmarks & Model Comparison (Apple M3, macOS)

All numbers below come directly from [`training/reports/v1-mac.json`](training/reports/v1-mac.json), [`training/reports/v2-mac.json`](training/reports/v2-mac.json), [`training/reports/v3-pro-mac.json`](training/reports/v3-pro-mac.json), and [`training/reports/v3-pro.json`](training/reports/v3-pro.json), measured locally on an **Apple M3** with `llama.cpp` Metal.

### 1. `v1` vs `v2` (Held) vs `v3 Pro` — Overall Comparison

![Akouo Cleanup Models: v1 vs v2 vs v3 Pro](docs/images/v1-v2-v3-overall.svg)

| Metric | **`v1` Fast (Shipped)** | **`v2` (Held)** | **`v3 Pro` (Shipped)** |
| :--- | :---: | :---: | :---: |
| **Base Model & Quant** | `Qwen3-0.6B` (`Q8_0`, 610 MB) | `Qwen3-0.6B` (`Q8_0`, 610 MB) | **`Qwen3-1.7B` (`Q4_K_M`, 1.0 GB)** |
| **Training Stack** | HF `SFTTrainer` | HF `SFTTrainer` | **Unsloth + `packing=True`, LoRA `r=32`** |
| **Training Data** | Baseline synthetic + ASR | Expanded (~47k pairs) | **Upgraded ~56k pairs** (symmetric noise + hard negatives) |
| **Handwritten Exact (`n = 71`, Mac M3)** | 54.9% | 42.3% (−12.6%) | **74.7% (+19.7% vs `v1`)** |
| **Handwritten Semantic Exact (Colab)** | — | — | **93.0%** |
| **Handwritten Guard Pass (Mac M3)** | 98.6% | 95.8% (failed gate) | **98.6%** (`100.0%` Colab) |
| **Handwritten Over-Edit (`n = 32`, Mac M3)** | 3.1% (1/32) | 6.3% (2/32) | **0.0% (0/32)** |
| **Handwritten Under-Edit (Mac M3)** | 2.6% | 7.7% | **2.6%** |
| **Frozen Exam Exact / Guard / Over-Edit (`n = 500`)** | 92.4% / 99.4% / 0.0% | 92.4% / 99.4% / 0.0% | **91.6% (96.4% sem) / 99.4% / 0.0%** |
| **Parakeet `asr_test` Exact / Guard (`n = 490`, Colab)** | 90.6% / 99.4% | 91.4% / 99.8% | **90.4% (95.5% sem) / 99.6%** |
| **LLM Cleanup p50 (Handwritten, Mac M3)** | **105.8 ms** | 268.9 ms | 432.3 ms |
| **E2E Audio p50 / p95 (20 WAVs, Mac M3)** | **54.0 ms** / **185.0 ms** | — | **54.1 ms** / 336.6 ms |
| **E2E Audio WER (20 WAVs, Mac M3)** | 4.7% | 4.7% | **4.7%** |
| **Release Status** | Live (`manifest.json`) | Held (failed 98.5% gate) | **Live (`manifest-pro.json`)** |

> **Why `v2` was held & why both `v1` and `v3 Pro` ship:** `v2` tried to push harder formatting rules into the smaller `0.6B` model, which caused handwritten exact match to regress (`54.9% → 42.3%`), over-editing to double (`6.3%`), and Mac guard pass to fall below the `98.5%` ship gate (`95.8%`). Moving up to **`Qwen3-1.7B`** with Unsloth + `packing=True` in **`v3 Pro`** eliminated over-editing (`0.0%`) and jumped handwritten exact match by **+19.7%** (`93.0%` semantic exact) while keeping `v1` available as the lightweight Fast tier.

### 2. `v1` vs `v3 Pro` — Accuracy by Skill

![v1 Fast vs v3 Pro: Handwritten Accuracy by Skill](docs/images/v1-vs-v3-skills.svg)

| Skill (`exam.jsonl`, `n = 500`) | Cases (`n`) | Raw Baseline | `v1` Fast (`0.6B Q8_0`) | `v3 Pro` Strict (`1.7B`) | `v3 Pro` Semantic (`1.7B`) | Guard Pass (`v3 Pro`) | Over-Edit |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Same** (preserve clean text) | 176 | 100.0% | 100.0% | **100.0%** | **100.0%** | 100.0% | **0.0%** |
| **Corrections** (self-repairs) | 135 | 0.0% | **97.0%** | 95.6% | 95.6% | 99.3% | **0.0%** |
| **Fillers** (`um`, `uh`, etc.) | 14 | 0.0% | **92.9%** | 85.7% | 85.7% | 100.0% | **0.0%** |
| **Lists** (spoken → formatted) | 112 | 0.0% | 81.3% | 78.6% | **94.6%** | 98.2% | **0.0%** |
| **Quotes** (spoken quotes) | 63 | 0.0% | 81.0% | **84.1%** | **93.7%** | 100.0% | **0.0%** |
| **Overall (`exam.jsonl`)** | **500** | **35.2%** | **92.4%** | **91.6%** | **96.4%** | **99.4%** | **0.0%** |

### 3. End-to-End Audio Latency (20 Audio Fixtures, Apple M3)

![End-to-End Audio Latency on Apple M3](docs/images/e2e-latency-m3.svg)

| Configuration | Model Size | E2E p50 | E2E p95 | Fixture WER | Exam Semantic Exact | Handwritten Exact / Guard / Over-Edit |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Filler-only baseline** | — | 55.5 ms | 58.2 ms | 4.3% | — | — |
| **`akouo-cleanup-v1-Q8_0` (Fast 0.6B)** | 610 MB | **54.0 ms** | **185.0 ms** | 4.7% | 92.4% | 54.9% / 98.6% / 3.1% |
| **`akouo-cleanup-v3-Q4_K_M` (Pro 1.7B)** | 1.0 GB | **54.1 ms** | 336.6 ms | **4.7%** | **96.4%** | **74.7% (93.0% sem) / 98.6% / 0.0%** |

---

## Comparison with Other macOS Dictation Apps

| Feature | **Akouo** | **Apple Dictation** | **Wispr Flow** | **Superwhisper** | **MacWhisper** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Open Source App** | ✅ MIT | ❌ | ❌ | ❌ | ❌ |
| **Open-Weight Cleanup Model & Training Code** | ✅ Apache-2.0 | ❌ | ❌ | ❌ | ❌ |
| **Price** | **Free** | Free (built-in) | Freemium / Paid | Freemium / Paid | Freemium / Paid |
| **100% On-Device (No Cloud Required)** | ✅ | ✅ (Apple Silicon) | ❌ (Cloud) | ✅ (Local mode) | ✅ |
| **No Account / No Telemetry** | ✅ | ✅ | ❌ | ✅ | ✅ |
| **LLM Smart Formatting (Corrections, Lists, Fillers)** | ✅ (Local Qwen3-1.7B Pro / 0.6B Fast) | ❌ Basic punctuation | ✅ (Cloud) | ✅ (Pro / LLM modes) | ⚠️ Limited |
| **Anti-Hallucination Safety Guard** | ✅ Deterministic Guard | N/A | Proprietary | ❌ | ❌ |
| **ASR Engine** | Parakeet TDT 0.6B v2 / v3 (25 langs) | Apple Speech | Cloud ASR | Whisper / Parakeet | Whisper |
| **App-Aware Formatting** | ✅ (5 Categories × 5 Styles + Browser-Aware + AI Polish) | ❌ | ✅ (Cloud) | ✅ (Pro modes) | ❌ |
| **Live Streaming Preview** | ✅ (On-Device) | ✅ | ✅ | ❌ | ❌ |
| **Voice Edit / Command Mode** | ✅ (Local LLM + Rules) | ❌ | ✅ (Cloud) | ✅ (Pro modes) | ❌ |
| **End-to-End p50 Latency (Apple M3)** | **~54 ms** | Low | Network-bound | Varies by model | Varies by model |

---

## Install

### Option A: Direct Download (DMG)

1. Download `Akouo-<version>.dmg` from the [latest release](https://github.com/ayush-343/akouo/releases/latest), open it, and drag **Akouo** into **Applications**.
2. Launch **Akouo** from Applications.

> [!NOTE]
> **If macOS says *"Apple could not verify 'Akouo' is free of malware"*:**  
> Akouo is open-source and not notarized with a paid Apple Developer account, so macOS Gatekeeper blocks the first launch. You can allow it in two ways:
> - **System Settings (no terminal):** Click **Done**, open **System Settings → Privacy & Security**, scroll down to the Security section, click **Open Anyway** next to *"Akouo was blocked"*, and confirm with Touch ID or your password.
> - **Terminal (one command):**
>   ```sh
>   xattr -cr /Applications/Akouo.app
>   ```

3. Follow onboarding to grant permissions and download the speech model (one time, ~0.6 GB). In **Settings → Models**, enable Smart Formatting and choose **Pro (`akouo-cleanup-v3`, 1.0 GB, recommended)** or **Fast (`akouo-cleanup-v1`, 610 MB)**.

### Option B: Homebrew Cask

```sh
brew tap ayush-343/akouo https://github.com/ayush-343/akouo
brew install --cask --no-quarantine akouo   # skips the Gatekeeper prompt (not notarized)
```

To upgrade an existing Homebrew install to the latest release:

```sh
brew upgrade --cask akouo
```

After launching Akouo, open **Settings → General → Formatting model** to download **Pro (`akouo-cleanup-v3`, 1.0 GB, recommended)** or **Fast (`akouo-cleanup-v1`, 610 MB)** directly in-app.

Akouo also updates itself in-app through Sparkle (menu bar → *Check for Updates*).

---

## Permissions

- **Microphone**: to record while you hold the dictation key.
- **Accessibility**: to detect the `Fn` key globally and paste text at the cursor.

If `Fn` opens the emoji picker or system dictation, set **System Settings → Keyboard → "Press 🌐 key to"** to **Do Nothing**.

---

## Privacy

No account, no analytics, no telemetry. Audio is processed on-device and discarded immediately (unless you turn on *Keep audio*). Nothing leaves your Mac except the one-time model download and Sparkle update checks.

---

## Supported Devices & Requirements

| Platform / Hardware | Status | Notes |
| :--- | :---: | :--- |
| **Apple Silicon Macs (M1 / M2 / M3 / M4)** | ✅ Supported | macOS 14.0 (Sonoma) or later required |
| **8 GB Unified Memory** | ✅ Supported | Recommended with **Fast** (`akouo-cleanup-v1`, 610 MB) or ASR-only mode |
| **16 GB+ Unified Memory** | ✅ Recommended | Full speed with **Pro** (`akouo-cleanup-v3`, 1.0 GB) + Parakeet ASR |
| **Audio Inputs** | ✅ Supported | Built-in Mac microphones, USB/XLR mics, AirPods & Bluetooth headsets |
| **Intel Macs (x86_64)** | ❌ Not yet | CoreML / FluidAudio & Metal optimizations currently target Apple Silicon |
| **iOS / iPadOS** | 🗓️ Planned | Exploring a companion keyboard / dictation app on the roadmap |
| **Windows / Linux** | 🗓️ Exploring | Open to community discussion and cross-platform core contributions |

---

## Roadmap & Upcoming Features

Akouo is actively developed in the open. Here are the major capabilities planned next — contributions, design discussions, and PRs via [GitHub Issues](https://github.com/ayush-343/akouo/issues) are very welcome:

- [ ] **Context-Aware Cleanup (`v4` Model)**: Pass surrounding cursor text (via macOS Accessibility API) into the local cleanup model so capitalization, punctuation, and mid-sentence continuations match what you are already typing.
- [ ] **Pluggable ASR Backends (Whisper / MLX)**: Add an optional Whisper (`whisper.cpp` or `mlx-audio`) backend alongside Parakeet TDT v2/v3 to unlock **90+ languages** (including Hindi, Japanese, Korean, Mandarin, and other languages beyond Parakeet v3).
- [ ] **Audio File & Meeting Transcription (Batch + System Audio)**: Drag-and-drop audio/video file transcription and optional local meeting capture (via `ScreenCaptureKit` audio) with speaker diarization — bridging live dictation and local file transcription.
- [ ] **Local OpenAI-Compatible / Ollama / LM Studio Hook**: Let power users optionally route Voice Edit and AI Polish to any local model server they already run (Ollama, LM Studio, MLX server) while keeping 100% zero-cloud privacy.
- [ ] **iOS / iPadOS Companion Keyboard**: On-device dictation keyboard synced with your personal dictionary via iCloud or local export.
- [ ] **Intel Mac & Cross-Platform Exploration** *(Help Wanted)*: Evaluate CPU/GPU fallback paths for Intel Macs and explore a shared core for Linux and Windows.

---

## Build from Source

Requires macOS 14+ (Apple Silicon), Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
swift test                         # core package unit tests
scripts/make-signing-identity.sh   # once: creates the "Akouo Self-Signed" identity
scripts/build-app.sh               # generates the Xcode project and builds build/Build/Products/Release/Akouo.app
```

`build-app.sh` falls back to ad-hoc signing with a warning if the identity is missing. Back up the `"Akouo Self-Signed"` identity (Keychain Access → export as `.p12`): rebuilding with a different identity makes macOS forget Microphone and Accessibility grants.

Packaging: `scripts/make-dmg.sh` builds `build/Akouo-<version>.dmg`; `scripts/release.sh <version>` also writes the Sparkle `appcast.xml` and prints the `gh release create` command.

### Project Structure

| Directory | Purpose |
| :--- | :--- |
| `App/` | Native SwiftUI macOS application (menu bar, floating indicator, settings, onboarding) |
| `Sources/AkouoCore/` | Modular Swift package: audio capture, Parakeet ASR, 3-way cleanup gate, `llama.cpp` bridge, deterministic safety guard, browser/app context |
| `Tests/` & `UITests/` | Unit test suite (`swift test`) and macOS UI tests |
| `training/` | End-to-end Python & Colab LoRA fine-tuning pipeline, GGUF quantization, and benchmark reports |
| `shared/` | Frozen 500-case exam (`exam.jsonl`) and 71-case handwritten stress set (`handwritten_cases.json`) |
| `scripts/` | Build, code-signing, DMG packaging, and Sparkle release automation |

---

## Contributing

Contributions are welcome! Whether you want to improve the SwiftUI interface, optimize on-device inference, add evaluation cases, or help with documentation:

1. Read the [Contributing Guide](CONTRIBUTING.md) for local setup, architecture notes, and PR guidelines.
2. Check out open [Issues](https://github.com/ayush-343/akouo/issues) or open a new [Feature Request](https://github.com/ayush-343/akouo/issues/new?template=feature_request.yml) / [Bug Report](https://github.com/ayush-343/akouo/issues/new?template=bug_report.yml).
3. Please review our [Code of Conduct](CODE_OF_CONDUCT.md) and [Security Policy](SECURITY.md).

---

## Credits

- Speech recognition: **NVIDIA Parakeet TDT 0.6B v2 / v3** (CC-BY-4.0) via [FluidAudio](https://github.com/FluidInference/FluidAudio).
- Smart formatting: Fine-tuned **[Qwen3-1.7B](https://huggingface.co/Qwen/Qwen3-1.7B)** (`akouo-cleanup-v3` Pro) & **[Qwen3-0.6B](https://huggingface.co/Qwen/Qwen3-0.6B)** (`akouo-cleanup-v1` Fast), Apache-2.0, trained with [Unsloth](https://github.com/unslothai/unsloth) and running on-device via [llama.cpp](https://github.com/ggml-org/llama.cpp).
- Updates: [Sparkle](https://sparkle-project.org).

---

## License

MIT — see [LICENSE](LICENSE).
