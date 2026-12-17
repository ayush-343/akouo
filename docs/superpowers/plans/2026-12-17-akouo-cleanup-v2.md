# Akouo Cleanup Model v2 (`akouo-cleanup-v2`) — Implementation Plan

*Spec: `docs/superpowers/specs/2026-12-17-akouo-cleanup-v2.md`*

## Tasks

### Task 1: Expand Skill Prompts (`training/akouo_train/skills.py`)
- Add `quote_direct` (`SkillPrompt`) covering direct speech (`she said "..."`), questions (`he asked "..."`), signs/labels (`the sign says "..."`), and email subjects.
- Keep all existing 8 prompts intact so `v1` raw rows remain valid.

### Task 2: Upgrade Pair Generation (`training/akouo_train/pairs.py`)
- **Lists (`_list_steps`)**:
  - Support 4 cue styles chosen randomly:
    1. Ordinals (`first ...`, `second ...`, `next / then / finally`)
    2. Numbered (`number one ...`, `number two ...`, `number three ...`)
    3. Itemized (`item one ...`, `item two ...`, `item three ...`)
    4. Cardinals (`one ...`, `two ...`, `three ...`)
  - Support unpunctuated spoken joins (space-separated as well as comma-separated) and optional `"and"` before the last item.
- **Quotes**:
  - Wire `quote_direct` to `_quotes` in `_BUILDERS`.
- **Fillers (`add_fillers`)**:
  - Add mid-clause word-boundary slots alongside sentence-start and post-comma slots.
  - Mix punctuated (`"Um, "`, `", uh, "`) and unpunctuated (`"um "`, `" uh "`) filler styles.
- **Corrections (`_correction`)**:
  - Add `"no wait"` / `"no, wait"` to double-cue choices.
  - Mix comma-separated (`"three, actually four"`) and unpunctuated (`"three actually four"`) joins.

### Task 3: Upgrade ASR Noise (`training/akouo_train/noise.py`)
- Add occasional trailing-period drop and unpunctuated fragment simulation while strictly preserving `words(new) == words(pair.input)` and `guard.check(new, pair.output)`.

### Task 4: Update Training Docs & Tests
- Update `training/tests/test_build.py` and `training/tests/test_noise.py` with comprehensive unit tests for every new v2 pattern (`quote_direct`, 4 list cue styles, mid-clause/unpunctuated fillers, `no wait`/unpunctuated corrections, unpunctuated noise).
- Update `training/README.md` with `v2` run instructions (`run_dir("v2")`) and ship-gate criteria.

### Task 5: Verification
- Run `PYTHONPATH=. python3 -m pytest -q --ignore=tests/test_tts_asr.py` in `training/`.
- Run `swift test` to confirm `Guard` & prompt alignment remain 100% green.
- Commit and push to `origin/main`.
