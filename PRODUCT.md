# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users
Daily knowledge workers and developers on macOS (Apple Silicon) who dictate frequently across chat, email, docs, and code editors. Most dictation happens in the background by holding a modifier key (`Fn`, `Right Option`, or `Right Command`), and users open Akouo's UI to review/copy recent dictations, manage their personal dictionary, tune app-aware tone styles, monitor or switch on-device speech and formatting models, and configure hotkeys/haptics/permissions.

## Product Purpose
Akouo is an open-source, open-weights, 100% on-device macOS dictation app. Hold `Fn`, speak, and release — speech is transcribed locally on Apple Silicon (NVIDIA Parakeet TDT 0.6B v2/v3 via FluidAudio), optionally cleaned up by a fine-tuned local LLM (Qwen3-1.7B Pro or Qwen3-0.6B Fast via llama.cpp) with an anti-hallucination safety guard, and pasted straight at the cursor in any app. Success means effortless, trustworthy local dictation with zero cloud latency or privacy compromise, backed by a calm, professional native macOS workspace for history, vocabulary, app styles, models, and onboarding.

## Positioning
100% on-device, open-source (MIT) and open-weights (Apache-2.0 / CC-BY-4.0) macOS dictation with no account, no subscription, no cloud, and no telemetry — combining ~54 ms p50 on-device ASR with browser-aware app tone formatting, local Voice Edit commands, and a deterministic anti-hallucination guard.

## Operating Context
macOS 14+ on Apple Silicon. Lives primarily in the macOS menu bar (`MenuBarExtra`) with a borderless floating bottom-edge dictation indicator (`IndicatorPanel`) during active speech, plus a unified native Main Window (Home/History, Dictionary, App Styles, Models, Settings), a guided Onboarding flow, and an About window. Must feel native alongside daily developer and writing tools (Xcode, VS Code, Terminal, Slack, Mail, Linear, Safari/Chrome) in both Light Mode and Dark Mode.

## Capabilities and Constraints
- **Target OS & Stack**: Native macOS 14+ (Apple Silicon), 100% SwiftUI + AppKit (no Electron, no webviews).
- **Appearance**: Must support both Light Mode and Dark Mode natively, following macOS system appearance.
- **Core Surfaces to Redesign**:
  - Unified Main Window (Home/History, Personal Dictionary, App-Aware Tone Styles & Overrides, On-Device Models, General Settings).
  - Rich Menu Bar Popover (status, quick copy last dictation, recent dictations, quick toggles, open main window).
  - Guided Onboarding Window (Microphone, Accessibility, Fn key setup, Speech Model download + live try-it box, optional Smart Formatting download).
  - About Window (app identity, version, open-source/open-weights attribution & licenses).
  - Floating Dictation Indicator (`IndicatorPanel` — harmonize with the chosen visual system while preserving its non-activating, bottom-edge, loudness-reactive real-time feedback).
- **Privacy Constraints**: Dictation history is kept strictly in RAM (never written to disk unless user explicitly enables "Keep audio recordings"); audio is processed locally and discarded after transcription.
- **No fabricated claims**: Preserve exact real model names (`Parakeet TDT 0.6B v2`, `Parakeet TDT 0.6B v3`, `akouo-cleanup-v3` Pro / `Qwen3-1.7B`, `akouo-cleanup-v1` Fast / `Qwen3-0.6B`), real licenses (MIT, CC-BY-4.0, Apache-2.0), and real capabilities.

## Brand Commitments
- Name: **Akouo** (Greek *ἀκούω*, "I hear / I listen").
- Core ethos: Open-source, open-weights, private, fast, calm, and native to macOS.
- Visual standard: Native macOS HIG utility conventions (The Usual / canon) at the craft bar of Wispr Flow and Superwhisper — polished dictation workspace, scannable history feed, tone styles, and native Light & Dark Mode support without webview chrome or smuggled quirk.

## Evidence on Hand
- Full working SwiftUI/AppKit codebase in `App/` and `Sources/AkouoCore/`.
- Verified local M3 benchmarks and model manifests in `README.md` and `training/reports/`.
- Existing floating bottom-edge indicator in `App/IndicatorPanel.swift`.

## Product Principles
- **Quiet until needed, legible at a glance**: Background dictation stays frictionless; opening the app immediately surfaces status, recent dictations, and controls without clutter.
- **Local-first transparency**: Make on-device status, model readiness, and privacy unmistakable without marketing fluff.
- **Native macOS craft**: Respect macOS windowing, Light/Dark Mode, keyboard shortcuts, and tactile responsiveness.
- **Zero-trust-gap honesty**: Only show real states, real models, and real telemetry-free behavior.

## Accessibility & Inclusion
- Support macOS Light Mode and Dark Mode with strong semantic contrast.
- Keyboard-accessible controls, clear focus rings, and respect for Reduce Motion where appropriate.
