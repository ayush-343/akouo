# Akouo

A native macOS menu-bar dictation app. Hold Fn, speak, release: your words are
transcribed on-device and pasted at the cursor in any app. Apple Silicon only,
macOS 14+. No account, no analytics.

## Build

```sh
swift test                      # core package tests
scripts/make-signing-identity.sh   # once: creates the "Akouo Self-Signed" identity
scripts/build-app.sh            # generates the Xcode project and builds build/Build/Products/Release/Akouo.app
```

`build-app.sh` falls back to ad-hoc signing with a warning if the identity is missing.
Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

## Credits

Speech recognition uses NVIDIA Parakeet TDT 0.6B v2 (CC-BY-4.0) via
[FluidAudio](https://github.com/FluidInference/FluidAudio).

## Licence

MIT
