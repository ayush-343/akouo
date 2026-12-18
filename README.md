# Akouo

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: macOS 14+ Apple Silicon](https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-black?logo=apple)](https://github.com/ayush-343/akouo/releases/latest)
[![Open Weights: Hugging Face](https://img.shields.io/badge/Open%20Weights-Hugging%20Face-FFD21E?logo=huggingface&logoColor=black)](https://huggingface.co/JustCoding343/akouo-cleanup)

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
- **Optional Smart Formatting (Open Weights)**: Fine-tuned **Qwen3-0.6B** (`akouo-cleanup-v1`, Apache-2.0) running locally via [llama.cpp](https://github.com/ggml-org/llama.cpp) removes filler words, fixes mid-sentence self-corrections, formats spoken lists, and adds quotes — protected by a deterministic **Guard** that prevents hallucinations and over-editing (`0.0%` over-edit on the frozen 500-case exam).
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

Every model in Akouo is open-weight and runs locally on Apple Silicon:

| Component | Model | License | Size | Format / Runtime | Source |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Speech-to-Text (English / Multilingual)** | NVIDIA Parakeet TDT 0.6B v2 / v3 | CC-BY-4.0 | ~600 MB | CoreML / FluidAudio | Selectable in Settings |
| **Smart Cleanup — Pro (Recommended)** | `akouo-cleanup-v3-Q4_K_M` (Qwen3-1.7B LoRA via Unsloth) | Apache-2.0 | 1.0 GB | GGUF (`Q4_K_M`) / llama.cpp | [Hugging Face](https://huggingface.co/JustCoding343/akouo-cleanup) (`manifest-pro.json`) |
| **Smart Cleanup — Fast (Lightweight)** | `akouo-cleanup-v1-Q8_0` (Qwen3-0.6B LoRA) | Apache-2.0 | 610 MB | GGUF (`Q8_0`) / llama.cpp | [Hugging Face](https://huggingface.co/JustCoding343/akouo-cleanup) (`manifest.json`) |

The entire training recipe — synthetic pair generation, Kokoro TTS → Parakeet ASR noise pairs, LoRA fine-tuning, GGUF quantization, and the frozen 500-case evaluation exam (`shared/exam.jsonl`) — is open source in [`training/`](training/).

---

## Benchmarks (Apple M3, macOS)

All numbers below come directly from [`training/reports/v1-mac.json`](training/reports/v1-mac.json) and [`models/v1/report.json`](models/v1/report.json), measured locally on an **Apple M3** with `llama.cpp b13418`.

### 1. Smart Formatting Accuracy by Skill (`exam.jsonl`, n = 500)

`akouo-cleanup-v1` (`Q8_0`, shipped) jumps overall exact match from **35.2%** (raw ASR baseline) to **92.4%**, with **99.4% guard pass** and **0.0% over-edit** on already-clean sentences.

```mermaid
xychart-beta
    title "akouo-cleanup-v1 (Q8_0) Exact Match Accuracy by Skill (%)"
    x-axis ["Same (No-Op)", "Corrections", "Fillers", "Lists", "Quotes", "Overall", "Raw Baseline"]
    y-axis "Exact Match (%)" 0 --> 100
    bar [100.0, 97.0, 92.9, 81.3, 81.0, 92.4, 35.2]
```

| Skill (`exam.jsonl`) | Cases (`n`) | Raw Baseline | `Q8_0` Exact Match | `Q4_K_M` Exact Match | Guard Pass (`Q8_0`) | Over-Edit |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Same** (preserve clean text) | 176 | 100.0% | **100.0%** | 100.0% | 100.0% | **0.0%** |
| **Corrections** (self-repairs) | 135 | 0.0% | **97.0%** | 94.8% | 99.3% | **0.0%** |
| **Fillers** (`um`, `uh`, etc.) | 14 | 0.0% | **92.9%** | 92.9% | 100.0% | **0.0%** |
| **Lists** (spoken → formatted) | 112 | 0.0% | **81.3%** | 88.4% | 98.2% | **0.0%** |
| **Quotes** (spoken quotes) | 63 | 0.0% | **81.0%** | 81.0% | 100.0% | **0.0%** |
| **Overall** | **500** | **35.2%** | **92.4%** | **93.4%** | **99.4%** | **0.0%** |

### 2. End-to-End Audio Latency (20 Audio Fixtures, Apple M3)

Full pipeline latency from audio clip to cleaned text (Parakeet TDT 0.6B v2 + Cleanup Gate + Cleanup Model):

```mermaid
xychart-beta
    title "End-to-End Latency on Apple M3 (ms, lower is faster)"
    x-axis ["Filler Baseline p50", "Q4_K_M p50", "Q8_0 p50", "Filler Baseline p95", "Q4_K_M p95", "Q8_0 p95"]
    y-axis "Latency (ms)" 0 --> 200
    bar [55.5, 54.6, 54.0, 58.2, 162.4, 185.0]
```

| Configuration | Model Size | E2E p50 | E2E p95 | Fixture WER | Exam Semantic Exact | Handwritten Exact / Guard / Over-Edit |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Filler-only baseline** | — | 55.5 ms | 58.2 ms | 4.3% | — | — |
| **`akouo-cleanup-v1-Q8_0` (Fast 0.6B)** | 610 MB | 54.0 ms | 185.0 ms | 4.7% | 92.4% | 54.9% / 98.6% / 3.1% |
| **`akouo-cleanup-v3-Q4_K_M` (Pro 1.7B)** | 1.0 GB | **54.1 ms** | 336.6 ms | **4.7%** | **96.4%** | **74.7% (93.0% sem) / 98.6% / 0.0%** |

> **`v3 Pro` (`Qwen3-1.7B`, trained with Unsloth + `packing=True`)** achieves **0.0% over-edit** on both the frozen exam (`0/176`) and the out-of-distribution handwritten stress set (`0/32`), **93.0% semantic exact** on handwritten (`100%` same, `100%` fillers, `100%` corrections, `90.9%` lists), **95.5% semantic exact / 99.6% guard** on real Parakeet `asr_test`, and keeps end-to-end p50 latency at **54.1 ms** on Apple M3.

---

## Comparison with Other macOS Dictation Apps

| Feature | **Akouo** | **Apple Dictation** | **Wispr Flow** | **Superwhisper** | **MacWhisper** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Open Source App** | ✅ MIT | ❌ | ❌ | ❌ | ❌ |
| **Open-Weight Cleanup Model & Training Code** | ✅ Apache-2.0 | ❌ | ❌ | ❌ | ❌ |
| **Price** | **Free** | Free (built-in) | Freemium / Paid | Freemium / Paid | Freemium / Paid |
| **100% On-Device (No Cloud Required)** | ✅ | ✅ (Apple Silicon) | ❌ (Cloud) | ✅ (Local mode) | ✅ |
| **No Account / No Telemetry** | ✅ | ✅ | ❌ | ✅ | ✅ |
| **LLM Smart Formatting (Corrections, Lists, Fillers)** | ✅ (Local Qwen3-0.6B) | ❌ Basic punctuation | ✅ (Cloud) | ✅ (Pro / LLM modes) | ⚠️ Limited |
| **Anti-Hallucination Safety Guard** | ✅ Deterministic Guard | N/A | Proprietary | ❌ | ❌ |
| **ASR Engine** | Parakeet TDT 0.6B v2 / v3 (25 langs) | Apple Speech | Cloud ASR | Whisper / Parakeet | Whisper |
| **App-Aware Formatting** | ✅ (Chat / Code / Natural + Overrides) | ❌ | ✅ (Cloud) | ✅ (Pro modes) | ❌ |
| **Live Streaming Preview** | ✅ (On-Device) | ✅ | ✅ | ❌ | ❌ |
| **Voice Edit / Command Mode** | ✅ (Local LLM + Rules) | ❌ | ✅ (Cloud) | ✅ (Pro modes) | ❌ |
| **End-to-End p50 Latency (Apple M3)** | **~54 ms** | Low | Network-bound | Varies by model | Varies by model |

---

## Install

### Option A: Direct Download (DMG)

1. Download `Akouo-<version>.dmg` from the [latest release](https://github.com/ayush-343/akouo/releases/latest), open it, and drag **Akouo** to Applications.
2. Akouo is not notarized (no Apple Developer account), so macOS blocks the first launch. Open Akouo once and dismiss the warning.
3. Open **System Settings → Privacy & Security**, scroll down to the message that Akouo was blocked, and click **Open Anyway**.
4. Confirm with your password or Touch ID, then click **Open** in the final dialog.
5. Follow onboarding to grant permissions and download the speech model (one time, ~0.6 GB). You can also enable Smart Formatting in Settings to download `akouo-cleanup-v1` (610 MB).

### Option B: Homebrew Cask

```sh
brew tap ayush-343/akouo https://github.com/ayush-343/akouo
brew install --cask akouo
```

Akouo updates itself through Sparkle (menu bar → *Check for Updates*).

---

## Permissions

- **Microphone**: to record while you hold the dictation key.
- **Accessibility**: to detect the `Fn` key globally and paste text at the cursor.

If `Fn` opens the emoji picker or system dictation, set **System Settings → Keyboard → "Press 🌐 key to"** to **Do Nothing**.

---

## Privacy

No account, no analytics, no telemetry. Audio is processed on-device and discarded immediately (unless you turn on *Keep audio*). Nothing leaves your Mac except the one-time model download and Sparkle update checks.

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

---

## Credits

- Speech recognition: **NVIDIA Parakeet TDT 0.6B v2** (CC-BY-4.0) via [FluidAudio](https://github.com/FluidInference/FluidAudio).
- Smart formatting: Fine-tuned **[Qwen3-0.6B](https://huggingface.co/Qwen/Qwen3-0.6B)** (Apache-2.0) running on-device via [llama.cpp](https://github.com/ggml-org/llama.cpp).
- Updates: [Sparkle](https://sparkle-project.org).

---

## License

MIT — see [LICENSE](LICENSE).
