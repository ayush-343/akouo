# Release checklist

Run on a clean macOS 14+ Apple Silicon machine with the release build signed as "Akouo Self-Signed".

## Dictation per app
For each app, hold Fn, speak a sentence with a filler ("um, send the report tomorrow"), release.
Expected: the text lands at the cursor, fillers removed, and the previous clipboard contents are restored (copy something, dictate, paste it back).

- [ ] Slack (message box)
- [ ] Mail (compose body)
- [ ] Chrome: Gmail compose
- [ ] Chrome: Google Doc
- [ ] Notes
- [ ] VS Code (editor)
- [ ] Terminal (prompt)

## Core behaviours (Task 8 manual checks)
- [ ] Presses under 250 ms are discarded (no pill result, nothing pasted).
- [ ] Double-tap Fn starts hands-free; tapping Fn again stops and pastes.
- [ ] Esc while recording cancels with nothing pasted.
- [ ] Recording auto-stops and processes at 300 s.
- [ ] Focus in a password field: nothing pasted, pill shows "Can't type here", text left on the clipboard.
- [ ] Clipboard with an image or several items is restored exactly after a paste.
- [ ] Bluetooth headset mic transcribes correctly.
- [ ] Revoking Accessibility shows the menu bar warning and reopens onboarding's permission step.
- [ ] "Press 🌐 key to" not set to "Do Nothing" is detected in onboarding with instructions.
- [ ] "Keep audio" is off by default; nothing is saved when off.
- [ ] Latency: about 0.5 s or less from key-up to paste for a 10 s dictation.

## Automated
- [ ] `swift test`
- [ ] `swift run -c release akouo-bench e2e Tests/Fixtures/audio` gives wer <= 0.10, p95 <= 500 ms
- [ ] `xcodebuild test -scheme AkouoUITests -destination 'platform=macOS'` (the test runner needs Accessibility once: System Settings > Privacy & Security > Accessibility)
