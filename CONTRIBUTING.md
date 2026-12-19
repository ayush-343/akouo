# Contributing to Akouo

Thank you for your interest in contributing to **Akouo**! Whether you are fixing a bug, improving the Swift/SwiftUI macOS app, adding evaluation cases to the cleanup benchmark, or improving documentation, your contributions are welcome.

---

## Ways to Contribute

- **Bug Reports & Feature Requests**: Open an issue using the [GitHub Issue Templates](https://github.com/ayush-343/akouo/issues/new/choose).
- **macOS App (`App/` & `Sources/AkouoCore/`)**: UI/UX polish, accessibility improvements, app-aware tone presets, audio pipeline enhancements, or bug fixes.
- **On-Device ML & Training (`training/` & `shared/`)**: New handwritten test cases, synthetic data recipes, evaluation scripts, or quantization/latency optimizations.
- **Documentation**: Clearer setup guides, troubleshooting tips, or architecture notes.

---

## Development Setup

### Prerequisites

- **Hardware**: Apple Silicon Mac (M1, M2, M3, or M4)
- **OS**: macOS 14.0 (Sonoma) or later
- **Tools**:
  - Xcode 15+ (with Command Line Tools)
  - [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
  - Python 3.10+ (optional, only needed for `training/` scripts and benchmarks)

### Clone & Build

1. Fork the repository on GitHub and clone your fork:
   ```sh
   git clone https://github.com/<your-username>/akouo.git
   cd akouo
   ```
2. Run the core Swift package unit tests to verify your environment:
   ```sh
   swift test
   ```
3. (One-time) Create a local self-signed identity so macOS remembers Microphone and Accessibility permissions across rebuilds:
   ```sh
   scripts/make-signing-identity.sh
   ```
4. Build the `.app` bundle:
   ```sh
   scripts/build-app.sh
   ```
   The built app is output to `build/Build/Products/Release/Akouo.app`.

---

## Repository Layout

| Path | Description |
| :--- | :--- |
| `App/` | Native SwiftUI macOS app shell (menu bar, floating indicator, settings, onboarding, permissions) |
| `Sources/AkouoCore/` | Core Swift package: audio capture, Parakeet ASR integration, 3-way cleanup gate, `llama.cpp` bridge, safety guard, app-context detection |
| `Tests/` | Unit tests for `AkouoCore` (`swift test`) |
| `UITests/` & `TestHost/` | macOS UI tests and host target |
| `training/` | Python & Colab pipeline for fine-tuning `akouo-cleanup` (Qwen3 LoRA + GGUF quantization) and benchmark reports |
| `shared/` | Frozen evaluation datasets (`exam.jsonl`, `handwritten_cases.json`) shared between Swift and Python |
| `scripts/` | Build, signing, DMG packaging, and release scripts |
| `docs/` | Architecture specs, benchmark charts, and release checklists |

---

## Pull Request Process

1. **Create a branch** from `main` using a descriptive name:
   ```sh
   git checkout -b feat/your-feature-name
   # or
   git checkout -b fix/short-bug-description
   ```
2. **Keep changes focused**: One feature or bug fix per pull request makes review faster and cleaner.
3. **Run tests** before pushing:
   ```sh
   swift test
   ```
   If you modified `App/` or `project.yml`, also verify `scripts/build-app.sh` succeeds.
4. **Follow commit conventions**: Use clear, conventional commit messages when possible (e.g., `feat(ui): ...`, `fix(asr): ...`, `docs: ...`, `test: ...`).
5. **Open a Pull Request**: Fill out the PR template with a clear summary, how you tested it, and screenshots/recordings for UI changes.

---

## Code & Design Guidelines

- **Privacy is non-negotiable**: Akouo is 100% on-device with zero telemetry, zero analytics, and zero cloud dependencies. Do not introduce external network calls (other than explicit user-initiated model downloads or Sparkle update checks).
- **Guard safety**: Any change to the cleanup LLM prompt, gate, or post-processing must preserve the deterministic anti-hallucination guard and pass `swift test`.
- **Swift style**: Follow standard Swift API Design Guidelines and keep `AkouoCore` cleanly decoupled from AppKit/SwiftUI UI code so it remains unit-testable via `swift test`.

---

## Code of Conduct

This project adheres to the [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you are expected to uphold this code.
