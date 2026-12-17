# Akouo

A native macOS menu-bar dictation app. Hold Fn, speak, release: your words are
transcribed on-device and pasted at the cursor in any app. Apple Silicon only,
macOS 14+. No account, no analytics.

## Install

1. Download `Akouo-<version>.dmg` from the [latest release](https://github.com/ayush-343/akouo/releases/latest), open it and drag Akouo to Applications.
2. Akouo is not notarized (no Apple Developer account), so macOS blocks the first launch. Open Akouo once and dismiss the warning:

   ![Gatekeeper warning](docs/images/open-anyway-1.png)

3. Open System Settings, then Privacy & Security, scroll down to the message that Akouo was blocked and click **Open Anyway**:

   ![Open Anyway button](docs/images/open-anyway-2.png)

4. Confirm with your password or Touch ID, then click **Open** in the final dialog:

   ![Final confirmation](docs/images/open-anyway-3.png)

5. Follow the onboarding to grant permissions and download the speech model (one time, about 0.6 GB).

Akouo updates itself through Sparkle (menu bar, Check for Updates).

## Permissions

- **Microphone**: to record while you hold the dictation key.
- **Accessibility**: to detect the Fn key globally and to paste the text at the cursor.

If Fn opens the emoji picker or system dictation, set System Settings, Keyboard, "Press 🌐 key to" to Do Nothing.

## Privacy

No account, no analytics. Audio is processed on-device and discarded (unless you turn on Keep audio).
Nothing leaves your Mac except the one-time model download and Sparkle update checks.

## Build

```sh
swift test                      # core package tests
scripts/make-signing-identity.sh   # once: creates the "Akouo Self-Signed" identity
scripts/build-app.sh            # generates the Xcode project and builds build/Build/Products/Release/Akouo.app
```

`build-app.sh` falls back to ad-hoc signing with a warning if the identity is missing.
Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

Back up the "Akouo Self-Signed" identity (Keychain Access, export as .p12): rebuilding with a different identity makes macOS forget the Microphone and Accessibility grants.

Packaging: `scripts/make-dmg.sh` builds `build/Akouo-<version>.dmg`; `scripts/release.sh <version>` also writes the Sparkle `appcast.xml` and prints the `gh release create` command.

## Credits

Speech recognition uses NVIDIA Parakeet TDT 0.6B v2 (CC-BY-4.0) via
[FluidAudio](https://github.com/FluidInference/FluidAudio). Optional smart
formatting uses a fine-tuned [Qwen3-0.6B](https://huggingface.co/Qwen/Qwen3-0.6B)
(Apache-2.0) running on-device via [llama.cpp](https://github.com/ggml-org/llama.cpp).
Updates use [Sparkle](https://sparkle-project.org).

## Licence

MIT
