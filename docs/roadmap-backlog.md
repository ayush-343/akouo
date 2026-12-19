# Akouo — Feature Ideas & Future Backlog

A running backlog of high-impact feature and improvement ideas for Akouo, separated into the public **README Roadmap** and **Additional Backlog Ideas** for future milestones.

---

## Public Roadmap (Featured in `README.md`)

1. **Context-Aware Cleanup (`v4` Model)**
   - Pass surrounding cursor text (via macOS Accessibility API) into the local cleanup model so capitalization, punctuation, and mid-sentence continuations match what you are already typing.
2. **Pluggable ASR Backends (Whisper / MLX)**
   - Add an optional Whisper (`whisper.cpp` or `mlx-audio`) backend alongside Parakeet TDT v2/v3 to unlock **90+ languages** (including Hindi, Japanese, Korean, Mandarin, and other languages beyond Parakeet v3).
3. **Audio File & Meeting Transcription (Batch + System Audio)**
   - Drag-and-drop audio/video file transcription and optional local meeting capture (via `ScreenCaptureKit` audio) with speaker diarization — bridging live dictation and local file transcription.
4. **Local OpenAI-Compatible / Ollama / LM Studio Hook**
   - Let power users optionally route Voice Edit and AI Polish to any local model server they already run (Ollama, LM Studio, MLX server) while keeping 100% zero-cloud privacy.
5. **iOS / iPadOS Companion Keyboard**
   - On-device dictation keyboard synced with your personal dictionary via iCloud or local export.
6. **Intel Mac & Cross-Platform Exploration** *(Help Wanted)*
   - Evaluate CPU/GPU fallback paths for Intel Macs and explore a shared core for Linux and Windows.

---

## Additional Backlog Ideas

### Developer & Power-User Workflows
- **Voice Snippets & Spoken Macros**: Trigger reusable text expansions by voice (e.g., say *"insert calendar link"* or *"my email"* → expands to a custom template).
- **IDE & Coding Context Awareness**: Detect active file names, symbols, or editor context in VS Code / Cursor / Xcode / Terminal so technical terms (`camelCase`, `snake_case`, file paths, CLI flags) are formatted accurately without manual dictionary entries.
- **Custom Modes & Prompts**: Let users define custom modes (e.g., *Strict Literal*, *SQL / Code*, *Meeting Notes*, *Translate to English*) with their own hotkey and local prompt template.

### Hardware, Audio & Distribution
- **Apple Developer Notarization**: Eliminates the macOS Gatekeeper warning on first launch so non-technical users can install with a single drag-and-drop.
- **Audio Device & Bluetooth HFP Handling**: Dedicated microphone picker in Settings with smart handling to prevent AirPods from dropping output audio quality when the mic activates.

### Privacy-Safe UX & Productivity
- **Opt-In Encrypted Local History & Search**: Currently history is strictly in RAM; an opt-in, locally encrypted searchable history (with auto-expiry like 24h / 7d) for daily users who want to re-paste earlier dictations.
- **Auto-Learning Personal Dictionary**: Detect when a user immediately corrects a pasted word and offer a 1-click *"Add to Dictionary"* prompt.
