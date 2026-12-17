# Akouo Cleanup Model v2 (`akouo-cleanup-v2`) — Design Spec

*Date: 2026-12-17*

## 1. Problem Statement & v1 Failure Audit

In `v1` (`training/reports/v1-mac.json`, Apple M3, `Q8_0`), the cleanup model achieved strong in-distribution scores on the frozen `exam.jsonl` (`92.4%` exact match, `99.4%` guard pass, `0.0%` over-edit), but dropped sharply on the out-of-distribution `shared/handwritten_cases.json` stress test (`n = 71`):

| Skill | `v1` `exam.jsonl` Exact | `v1` `handwritten` Exact | Root Cause in `v1` Data Pipeline |
| :--- | :---: | :---: | :--- |
| **Lists** | 81.3% | **0.0%** | `_list_steps` only generated `first / second / third` with commas and forced a colon on the lead-in. Never generated `number one`, `item one`, or `one / two / three` cues, or unpunctuated spoken lists. |
| **Quotes** | 81.0% | **11.1%** | `skills.py` only had `quote_mention` (`Type "yes"`). Never generated direct speech, reported dialogue, or signs/labels (`she said "..."`, `the sign says "..."`). |
| **Fillers** | 92.9% | **25.0%** | `add_fillers` only inserted fillers at sentence starts or after commas, always followed by a comma (`Um, ...`). Never generated mid-clause or unpunctuated fillers (`the report is uh almost done`, `um I think...`). |
| **Corrections** | 97.0% | **45.5%** | `_correction` always inserted a comma before the cue and never generated `no wait` or unpunctuated cues (`meet me at three actually four`). |
| **Same** | 100.0% | **96.9%** | Already strong; must remain `>= 98%` with `<= 1%` over-edit. |

## 2. Goals for `v2`

1. **Drop-in compatibility**: Keep `prompt_version = "p1"` (`shared/prompt.json`) and `Guard` constants unchanged so `akouo-cleanup-v2` works seamlessly with Akouo `v0.2.0+` without breaking existing clients.
2. **Close the OOD (`handwritten`) gap** by fixing all 4 data-generation blind spots in `training/akouo_train/`:
   - Add `quote_direct` skill for direct speech, questions, signs, labels, and subject lines.
   - Add all 4 spoken list cue styles (`ordinal`, `number_n`, `item_n`, `cardinal`) + unpunctuated & `"and"`-joined spoken variants.
   - Add mid-clause and unpunctuated filler insertion in `add_fillers`.
   - Add `no wait` double-cue and unpunctuated correction joins in `_correction`.
   - Add unpunctuated/lowercase-fragment ASR noise in `noise.py`.
3. **Target Ship Gate for `v2` (Apple M3, `Q8_0`)**:
   - `exam.jsonl` (`n = 500`, frozen): `exact >= 93%`, `guard_pass >= 99%`, `over_edit <= 0.5%`.
   - `handwritten_cases.json` (`n = 71`, OOD): `exact >= 75%` (up from `54.9%`), `guard_pass >= 98.5%`, `over_edit <= 3.5%`.
   - Latency: E2E p50 `<= 60 ms`, p95 `<= 200 ms` on Apple M3.

## 3. Training & Publishing Workflow

- Training remains 100% open-source and reproducible on Google Colab Pro (L4/A100) using `run_dir("v2")`.
- Base model: `Qwen/Qwen3-0.6B` (Apache-2.0) + LoRA (`r = 16`, `lora_alpha = 32`, 2 epochs), exported to GGUF (`Q8_0` and `Q4_K_M`) and published to `https://huggingface.co/JustCoding343/akouo-cleanup`.
