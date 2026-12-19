# Security Policy

## Privacy & Security Model

Akouo is designed to be **100% on-device**:
- Audio is processed locally and discarded immediately after transcription (unless the user explicitly enables *Keep audio*).
- Downloaded model weights are verified against hardcoded **SHA-256** checksums before loading.
- Recent dictation history is kept strictly in RAM and never written to disk.

## Reporting a Vulnerability

If you discover a security vulnerability (for example, in model verification, Sparkle update handling, clipboard/accessibility handling, or local file permissions), **please do not open a public GitHub issue**.

Instead, please report it privately using [GitHub Security Advisories](https://github.com/ayush-343/akouo/security/advisories/new).

Please include:
- A clear description of the vulnerability and potential impact
- Steps to reproduce or a proof of concept
- Affected version(s) of Akouo and macOS

We will acknowledge your report as quickly as possible and work with you on a fix before public disclosure.
