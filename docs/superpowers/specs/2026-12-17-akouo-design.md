# Akouo — Design

*Working name (from the project folder). Date: 2026-12-17.*

A Mac dictation app in the spirit of Wispr Flow: hold a key, speak, let go, and clean, punctuated
text appears at the cursor in any app. Speech recognition and cleanup run entirely on the user's
Mac. Built from scratch in native Swift, using [Utter](https://github.com/Stroiko/utter) (MIT,
Windows, Rust/Tauri) as the reference for architecture, pipeline and — above all — how to train a
small cleanup model on synthetic data.

## 1. Intent and why

- **A product for other people**, not a personal tool.
- **Open source** (owner's decision), free to use. MIT licence (builder's call, matching Utter).
- **Why someone picks it** *(builder's reading)*: everything runs locally — no account, no
  subscription, no audio leaves the Mac — with cleanup that is smarter than the other free local
  dictation apps (FreeFlow, VoiceInk, Handy), because of a purpose-trained cleanup model, and the
  whole recipe (app, data pipeline, training) is open.
- **Success for v1**: for a ~10 s dictation, text appears ≤ ~0.5 s after the key is released (on an
  M1 or newer) and lands correctly in Slack, Mail, Chrome, Notes, VS Code and Terminal.

## 2. Goals, non-goals, anti-goals

**Goals (v1)**
- Hold-to-talk dictation into any macOS app.
- On-device ASR with NVIDIA Parakeet TDT 0.6B **v2** (owner's decision).
- On-device cleanup with a fine-tuned **Qwen3-0.6B** (owner's decision, following Utter).
- English only.

**Non-goals (v1)**
- Windows, Linux, iOS. (Mac first; Windows is a later, separate native shell reusing the models.)
- Other languages. (Parakeet v3 is a near drop-in later if needed.)
- Cloud transcription, accounts, sync, teams.
- Streaming / live text while speaking (text is inserted on release).
- Per-app tone rewriting (possible later as opt-in).

**Anti-goals (would be failure even if it "works")**
- Cleanup that changes what the user said (reworded meaning, dropped or invented words).
- Noticeable lag after release.
- Clobbering the user's clipboard.
- Any audio or text leaving the Mac without explicit opt-in.

## 3. Constraints

- Apple Silicon only, macOS 14+ (FluidAudio / Core ML on the Neural Engine).
- Distributed as a direct download from **GitHub Releases** (DMG + Sparkle updates), **not** the
  Mac App Store: the App Store sandbox forbids posting keystrokes into other apps.
- **No Apple Developer account for now** (owner's decision): builds are not notarized. Consequences
  the plan must handle:
  - First launch is blocked by Gatekeeper; on macOS 15+ users must allow it in System Settings →
    Privacy & Security → "Open Anyway". The README and the download page show this step with
    screenshots.
  - Accessibility/Microphone grants are tied to the app's code signature. With ad-hoc signing every
    update looks like a new app and users must re-grant Accessibility. Mitigation: sign every build
    with one stable self-signed certificate kept by the owner, so the signature identity stays the
    same across updates; onboarding detects a lost grant and walks the user through re-granting.
  - Sparkle updates are verified with Sparkle's own EdDSA key (no Apple account needed).
  - Getting a Developer ID before a wide public launch is recommended; the build is set up so adding
    it later is a config change.
- **Hosting**: app on GitHub Releases; models (Parakeet v2 GGUF/Core ML, cleanup GGUF) on
  **Hugging Face** in the project's own repos, with sha256 in the app's manifest.
- Requires Microphone and Accessibility permissions.
- Model licences: Parakeet v2 is CC-BY-4.0 (attribution in About/credits); Qwen3-0.6B is
  Apache-2.0. Training data is generated with **open-weight models only** (no closed-model outputs),
  to avoid terms that restrict training on outputs.
- Training runs on **Google Colab Pro** (L4/A100) (owner's decision); the owner's development
  machine is a Mac.

## 4. Approaches considered

| | Approach | Trade-off | Outcome |
|---|---|---|---|
| A | Fork Utter, port to Mac (Tauri + Rust) | Fastest, Windows nearly free; web-view UI, inherits a young codebase | Rejected — owner wants to build from scratch |
| B | **Native Swift app** | Best Mac feel and latency (Neural Engine), clean Accessibility/pasteboard APIs; Windows later is a second shell | **Chosen** |
| C | Shared Rust core + native shells | Best long-term, most upfront work | Deferred — possible evolution |

Rationale for B: most of a dictation app is OS integration (hotkeys, insertion, Accessibility,
menu bar, permissions, audio), which must be written per-OS regardless. What is genuinely shared
across platforms — the models and the training pipeline — stays portable.

ASR model alternatives considered (Dec 2026, [Open ASR Leaderboard](https://huggingface.co/spaces/hf-audio/open_asr_leaderboard)):
Cohere Transcribe 2.0 (2B, Apache, more accurate but ~3× bigger, no Mac build yet), Canary-Qwen 2.5B,
Qwen3-ASR 1.7B, Whisper large-v3-turbo, Moonshine, Parakeet v3. Parakeet v2 chosen for speed, size,
built-in punctuation, licence and mature Mac runtime. **Watch: Cohere Transcribe 2 Nano (450M).**

## 5. The work, as three projects (in order)

**Release scope (builder's call, from the owner's emphasis on the trained Qwen model):** the first
public release = Project 1 + Project 2. Release is blocked until the cleanup model passes its eval
(guard pass rate and over-edit rate within targets set during Project 2). Project 1 alone is an
internal/beta milestone. Project 3 comes after the first release. The app and the training pipeline
can be built in parallel; they meet at the `Cleaner` protocol.

### Project 1 — Mac app: core dictation loop

**What the user meets**
```
 Menu bar:   … 🎙 ◔ 🔋 12:41        ← lives in the menu bar, no Dock icon

 While dictating, a pill floats above the Dock:
             ╭──────────────────╮
             │  ● ▂▅▇▅▂▁▃▆  0:04 │   ← live mic level
             ╰──────────────────╯
 Release → brief "…" → text appears at the cursor.
```

**Behaviour**
- **Hold-to-talk**: hold **Fn/🌐** (default; rebindable in Settings), speak, release.
- **Hands-free**: double-tap Fn to start, tap Fn again to stop.
- **Recording**: 16 kHz mono via AVAudioEngine; ignore presses shorter than ~250 ms; hard cap on
  length (builder sets, e.g. 5 min).
- **ASR**: Parakeet TDT 0.6B v2 via **FluidAudio** (Core ML). Model downloaded on first run
  (~0.5 GB) with progress and checksum; stored in Application Support.
- **Cleanup**: Project 2's model when present; otherwise rule-based filler removal ("um", "uh").
- **Insertion**: save clipboard → put text on pasteboard → post ⌘V to the frontmost app →
  restore the previous clipboard contents after a short delay.
- **Onboarding**: permissions (Mic, Accessibility) with clear explanations → model download →
  a test dictation.
- **Settings**: hotkey, mic device, launch at login, cleanup on/off, keep-audio toggle (off by
  default).
- **Privacy**: no account, no analytics, no network after the model download (except Sparkle
  update checks).

### Project 2 — Cleanup model (Qwen3-0.6B fine-tune)

**Scope of cleanup** *(owner's decision)*: **narrow, like Utter, plus fillers** — quotation marks for words mentioned as words, spoken lists laid out as lists,
self-corrections applied ("Tuesday, no, make that Wednesday" → "Wednesday"), filler words removed.
Otherwise return the text unchanged. Broader rewriting (grammar, tone) is out of scope for v1.

**Data pipeline (Colab notebooks, data persisted to Google Drive)** — adapted from Utter's
`training/`:
1. **Generate** finished, well-formatted sentences per skill × topic with an open model
   (Qwen3-8B or larger, served with vLLM on the Colab GPU). Topics split into train/test so test
   topics never appear in training.
2. **Build backwards**: turn each finished sentence into its dictated form (strip quotes, speak the
   list, insert the correction, insert fillers). Every pair must pass a **guard** (the words in the
   output are the words in the input, minus removed fillers/corrected spans).
3. **ASR noise**: (a) rule-based punctuation noise that mimics Parakeet's habits; (b) a share of
   inputs spoken by **Kokoro** TTS (many voices, varied rate) and transcribed by **Parakeet v2
   (NeMo)**, so inputs carry real ASR errors.
4. **Balance**: ~50% "leave unchanged" examples — over-editing is the main failure of small models.
   For unchanged examples, input and target share the same noise (the model must not learn to fix
   punctuation generally).
5. Target scale: on the order of Utter's ~39k examples.

**Training (Colab)**: LoRA on Qwen3-0.6B, loss on the answer only, thinking disabled. Starting
point from Utter: r16 / alpha 32 / dropout 0.05 on all linear layers, lr 2e-4 cosine, 2 epochs.
Merge → convert to **GGUF** with llama.cpp → quantize (Q8_0 and Q4_K_M candidates) → download.

**Evaluation**: held-out test topics (clean and ASR-noisy), handwritten hard cases, and a set of
real dictations recorded on the Mac through the actual app. Report exact-match, guard pass rate,
over-edit rate (changed when it should not) and under-edit rate.

**In the app**: llama.cpp linked into the Swift app (Metal), model loaded at launch and kept warm.
Target ≤ ~0.3 s for a typical dictation. **Guard at runtime**: if the output fails the guard, paste
the raw transcript instead. Model shipped as a separate download (Qwen licence included).

### Project 3 — Smart features
- **Personal dictionary**: user words boosted in ASR (Parakeet/FluidAudio vocabulary boosting,
  or post-ASR fuzzy replacement where boosting isn't available).
- **Learn from corrections**: after a paste, watch the focused field via the macOS Accessibility
  API for ≤ 30 s; if the user retypes a pasted word, offer to add it to the dictionary. Never read
  secure fields; store nothing unless the user clicks Add.
- **Snippets**: spoken trigger → expanded text.
- **History**: recent dictations, copy again, retention setting.
- **Personal accuracy check**: mark saved dictations "use for testing"; a bench run scores ASR +
  cleanup on them (Utter's `bench_real`).

## 6. Architecture (Mac app)

```
HotkeyMonitor (CGEventTap) ─► Recorder (AVAudioEngine, 16 kHz)
                                   │ release
                                   ▼
                          Transcriber protocol ── ParakeetTranscriber (FluidAudio)
                                   ▼
                          Cleaner protocol ────── QwenCleaner (llama.cpp) │ RuleCleaner
                                   ▼                 └─ Guard (fallback to raw)
                          Inserter (pasteboard + ⌘V, clipboard restore)
UI: MenuBarExtra, floating indicator panel, Settings, Onboarding (SwiftUI)
Store: settings, dictionary, history (local, Application Support)
```

The ASR and cleanup steps sit behind protocols so models can be swapped and benchmarked without
touching the rest of the app.

### 6.1 Runtime pipeline (one dictation)

A single `DictationSession` state machine owns each dictation; only one runs at a time.

```
idle ──key down──► arming ──(held ≥ 250 ms)──► recording ──key up──► transcribing
  ▲                  │ released early → idle (discard)                  │
  │                                                                     ▼
  └──── done ◄── inserting ◄── guarding ◄── cleaning ◄────────── (transcript)
        any stage error/timeout → insert best text so far (raw transcript) or show error pill
```

- **Concurrency**: hotkey tap on its own run loop thread; audio on the AVAudioEngine render thread
  into a lock-free ring buffer; ASR and LLM on a dedicated serial inference actor (never the main
  thread); UI updates on the main actor.
- **Pre-roll**: the mic engine starts on key-down (during `arming`) and keeps ~300 ms of pre-roll
  so the first word is not clipped.
- **Warm models**: both models load at launch (after onboarding) and stay resident; a tiny warm-up
  inference runs at load so the first real dictation is not slow. Unload after long idle is an
  optional setting, off by default.
- **Cancellation**: Esc during recording cancels; a new key-down while a previous dictation is still
  processing queues nothing — it is ignored and the pill shows "busy".
- **Long audio**: up to ~25 s goes to Parakeet in one pass; longer recordings are chunked by
  FluidAudio with overlap and stitched. Cleanup runs per sentence-group (≤ ~120 tokens) for long text.

**Latency budget** (10 s dictation, M1, the v1 target of ≤ ~0.5 s after key-up):

| Step | Budget |
|---|---|
| Finalize audio | ≤ 20 ms |
| Parakeet v2 on Neural Engine | ≤ 150 ms |
| Cleanup gate + Qwen (when run) | ≤ 250 ms |
| Guard + insertion | ≤ 50 ms |

### 6.2 Inference

**ASR (Parakeet v2 via FluidAudio / Core ML)**
- Input: 16 kHz mono Float32. Output: text with punctuation/capitalisation (+ token timestamps,
  kept for Project 3's correction re-listening).
- Compute units: Neural Engine preferred, GPU/CPU fallback.
- Silence: if VAD finds no speech, insert nothing and show "didn't catch that".

**Cleanup (Qwen3-0.6B fine-tune via llama.cpp, Metal)**
- **Gate first**: a cheap rule check runs before the LLM. If the transcript has no cue that cleanup
  could act on (no correction cues like "actually / I mean / scratch that / make that", no list or
  quote cues, no fillers beyond what rules remove), skip the LLM entirely. Most short dictations
  skip it, which keeps median latency near ASR-only. The gate's cue lists come from the same
  vocabulary the training data uses.
- **Prompt**: fixed system prompt (identical to training) + transcript; thinking disabled. The
  system-prompt prefix is evaluated once and its KV cache reused for every call.
- **Decoding**: greedy (temperature 0), max new tokens = input tokens × 1.5 + 16, stop on
  end-of-turn. Hard timeout (e.g. 600 ms) → fall back to the rule-cleaned transcript.
- **Guard** (Swift port of Utter's `guard.py` idea, same rules as the training guard): the output's
  words must equal the input's words, allowing only removed fillers, removed corrected spans, added
  quotes/punctuation/list markup. Fail → insert the input instead. Guard decisions are logged
  locally (counts only) for the debug panel.
- **Model packaging**: GGUF (quant chosen in Project 2), versioned (`cleanup-v1.2.gguf`) with a
  manifest (version, sha256, prompt version). App refuses a model whose prompt version doesn't match.

### 6.3 Harnesses

**a) Offline bench (`akouo-bench`, Swift command-line target)** — the same `Transcriber`,
`Cleaner` and `Guard` code the app uses, run without UI:
- `akouo-bench asr <dir-of-wav+txt>` → WER, RTF, p50/p95 latency.
- `akouo-bench cleanup <jsonl>` → exact match, guard pass rate, over-edit / under-edit rate,
  gate skip rate, latency.
- `akouo-bench e2e <dir>` → audio in, final text out, compared with expected text.
- Outputs JSON so runs can be compared; a `compare` subcommand diffs two runs.
- This is how any model swap (Parakeet v3, Cohere Nano, a new cleanup checkpoint, a new quant) is
  accepted or rejected.

**b) Test sets**
- *Fixtures*: ~50 short WAVs with expected text, generated with Kokoro + recorded by the owner,
  checked into the repo (small) — used by unit tests and CI.
- *Cleanup test set*: the held-out-topic JSONL from Project 2 (clean + ASR-noisy) + handwritten
  hard cases.
- *Real-voice set*: dictations the owner (later, opted-in beta users) marks "use for testing"; kept
  locally, never uploaded.

**c) Automated tests**
- Unit tests (XCTest/Swift Testing): state machine transitions, gate, guard, filler rules,
  clipboard save/restore, chunk stitching.
- Model tests (slower, tagged): fixtures through real models, thresholds on WER and guard pass.
- Insertion E2E: a small test host app with a text field; a UI test holds the hotkey, plays a
  fixture into a virtual audio device, and asserts the field's contents. Manual checklist for
  Slack, Mail, Chrome, Notes, VS Code, Terminal before each release.

**d) Regression gate for releases**: a release candidate must not be worse than the previous release
on the bench (WER, guard pass, over-edit rate, p95 latency) beyond set tolerances.

### 6.4 Training pipeline (Colab), as artifacts

```
prompts/ + topics.yaml ─► 01_generate.ipynb ─► raw.jsonl
raw.jsonl ─► 02_build.ipynb (backwards + guard + rule noise) ─► pairs_train/test.jsonl
pairs ─► 03_tts_asr.ipynb (Kokoro → Parakeet NeMo, keep if guard passes) ─► asr_train/test.jsonl
all ─► 04_train.ipynb (LoRA, merge) ─► merged/ ─► 05_export.ipynb (GGUF + quants + manifest)
merged + test sets ─► 06_eval.ipynb ─► report.json
```

- Code lives in a `training/` Python package in the repo; notebooks are thin wrappers that
  `pip install -e` it, so the same logic runs locally for small tests.
- Every stage writes to a versioned Drive folder (`runs/2026-12-20-v1/…`) and is resumable
  (Colab sessions drop). Seeds fixed; configs saved next to outputs.
- The guard is one shared spec with two implementations (Python for data, Swift for runtime),
  kept in sync by a shared test-case file both test suites run.
- Final check on the Mac: the exported GGUF goes through `akouo-bench cleanup` and the real-voice
  set before it can ship (Colab NeMo Parakeet ≠ app's Core ML Parakeet in every detail, so the Mac
  bench is the source of truth).

## 7. Decided by the owner
- Product for others; English only.
- Parakeet TDT 0.6B v2 for ASR.
- Qwen-based fine-tuned cleanup model, as in Utter.
- Mac first; native Swift; built from scratch with Utter as reference.
- Training on Google Colab Pro.
- Open source.
- Cleanup scope: narrow + fillers.
- No Apple Developer account for now; unsigned/self-signed distribution.
- Hosting: Hugging Face (models), GitHub Releases (app).

## 8. Builder's calls (owner may override)
- Fn/🌐 as default hotkey; double-tap for hands-free.
- Apple Silicon + macOS 14+ only; direct download with Sparkle, not the App Store.
- MIT licence; stable self-signed certificate to keep permission grants across updates.
- Insertion via pasteboard + ⌘V with clipboard restore.
- Kokoro + Parakeet (NeMo) for ASR-noise data; open-weight generator only.
- Working name "Akouo".
- Runtime: one-at-a-time state machine, warm models, pre-roll, rule gate before the LLM,
  greedy decoding with timeout, guard fallback, latency budget in §6.1.
- Harnesses: `akouo-bench` CLI sharing app code, fixture/cleanup/real-voice test sets, insertion
  E2E via a test host app, release regression gate.
- Training: `training/` package + thin Colab notebooks, versioned resumable Drive runs, shared guard
  test cases across Python and Swift.

## 9. Left to the builder
- Exact thresholds (min press length, max recording, clipboard-restore delay).
- Quantization level of the cleanup model, chosen by eval and latency.
- Settings layout, visual design of the indicator and onboarding.
- Swift package structure, test strategy, CI.
