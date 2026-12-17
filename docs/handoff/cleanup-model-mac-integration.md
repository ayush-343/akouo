# Hand-off: cleanup model → Mac app (Tasks 9–11)

Status as of 2026-12-17. Training (plan Tasks 1–8) is **done**. This file is everything a new
agent needs to finish plan Tasks 9–11 without re-deriving anything.

## Read first (in this order)
1. `docs/superpowers/specs/2026-12-17-akouo-design.md` — the spec (Project 2, §6.1–6.4). Binding.
2. `docs/superpowers/plans/2026-12-17-akouo-cleanup-model.md` — Global Constraints + **Tasks 9, 10, 11** (exact interfaces, tests, ship gate).
3. `docs/superpowers/plans/2026-12-17-akouo-mac-app-core.md` — the app core these tasks plug into (`Cleaner`, `PassthroughCleaner`, `FillerCleaner`, `DictationSession`, `akouo-bench`).
4. `training/akouo_train/guard.py` — the guard to port line-by-line (docstring = the rules).
5. This file's "Decisions that bind the Swift side" below.

## Branches
| Branch | Holds |
|---|---|
| `akouo-mac-app-core` (GitHub default) | Swift app core (Package.swift, Sources/, App/). Tasks 9–11 land **here** (or a branch off it). |
| `claude/cleanup-training-1d30c7` | `training/`, `shared/`, this hand-off. Not merged yet. |

Tasks 9–11 need both: merge or rebase `claude/cleanup-training-1d30c7` into a branch off
`akouo-mac-app-core` first (they touch disjoint folders, so no conflicts are expected).
After merging, update `BRANCH` in `training/notebooks/00_setup.ipynb` and the `--branch` in
notebooks 01–06 to the merged branch.

## Artifacts already produced
| What | Where |
|---|---|
| Shared guard spec (69 cases, Python passes all) | `shared/guard_cases.json` |
| System prompt `p1` | `shared/prompt.json` |
| Handwritten hard cases (71, `{input, expected, skill}`) | `shared/handwritten_cases.json` |
| Frozen exam (500 held-out pairs, Pair JSON lines) | `shared/exam.jsonl` |
| Colab eval report | `training/reports/v1.json` |
| GGUF models + manifests (not in git) | `models/v1/Q8_0/`, `models/v1/Q4_K_M/` in the main checkout `/Users/ayushsrivastava/Projects/Akouo/models/v1/` (`models/` is git-ignored) |
| Full training run (raw data, pairs, checkpoints) | Google Drive `MyDrive/akouo/runs/2026-12-17-v1/` |

`exam.jsonl` / `pairs_*.jsonl` rows are `{"input","output","skill","topic","noisy","source"}`
(field `output` = expected). `akouo-bench cleanup` must accept both this shape and the
handwritten `{input, expected, skill}` shape.

Model manifests (`manifest.json` next to each GGUF):
```json
{"version": "v1", "prompt_version": "p1", "sha256": "<of the gguf>", "quant": "Q8_0", "base_model": "Qwen/Qwen3-0.6B"}
```
Q8_0 sha256 starts `dc8c5fee4a78e082`, Q4_K_M starts `ef6c17084873fd84`.

## Colab results (v1, L4 GPU — not the ship gate)
| | Q8_0 | Q4_K_M |
|---|---|---|
| test exact / no-change baseline | 90.6% / 32.8% | 91.3% |
| test guard pass | 98.6% | 98.5% |
| over-edit on `same` | 0.4% | 0.4% |
| ASR test exact (baseline 61.2%) | 90.6% | 90.0% |
| exam exact | 92.4% | 93.2% |
| handwritten guard pass | **98.6%** | 95.8% |
| p95 latency (GPU) | 152 ms | 122 ms |

Weakest skills: lists (~78–86%) and quotes (~73–79%), worse on noisy input. Q8_0 is the lead
candidate (only one passing guard on handwritten; plan prefers Q8_0 on a tie). The Mac bench
decides.

## Decisions that bind the Swift side
- **Prompt, byte-exact** (what training used; Qwen3 chat template, thinking off):
  ```
  <|im_start|>system\n{p1 system prompt}<|im_end|>\n<|im_start|>user\n{text}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n
  ```
  Stop on `<|im_end|>`. Greedy. max new tokens = input tokens × 1.5 + 16. Hitting the limit = cut off = paste input.
- **Guard rules** (port exactly; see `guard.py`):
  - words: curly `’ ‘` → `'`; strip list markers `1.` `1)` `-` `*` `•` + space/tab at line start; lowercase; tokens = `[^\W_]+('[^\W_]+)*` (Unicode letters/digits).
  - skipped runs: (a) fillers only; (b) fillers + list cues when output has list layout — a digit counts only right after `number`/`item` in the same run; (c) correction: ≤ 12 words, contains a cue (multi-word cues matched as consecutive words), ≥ 1 non-filler word before the first cue, run ends in a cue (fillers aside), followed by a kept word.
  - output containing `<think`/`</think` → false; empty output OK only if input is filler-only.
  - alignment is exhaustive (DP over two Bool matrices): pass if **any** alignment works.
  - Known accepted gap: "I actually liked it." → "Liked it." passes (word guard can't tell).
  - Swift port pitfalls: Python `^` with MULTILINE anchors only after `\n` (NSRegularExpression also treats `\r` etc. as line breaks); `[^\W_]` and lowercasing must be Unicode-equivalent. Add CRLF/non-ASCII cases to `shared/guard_cases.json` if behaviour could differ, and keep Python passing them.
- **Fillers**: `um, uh, uhm, umm, er, erm, ah, hmm`. **Correction cues**: actually, no, i mean, sorry, wait, or rather, scratch that, make that, make it. **List cues**: first…sixth, one…six, number, item, next, then, finally, lastly, and. Keep Swift lists identical (a test comparing them to `training/akouo_train/config.py` / `shared/` is required by the plan).
- **App refuses a model whose `prompt_version` ≠ `p1`** or whose sha256 ≠ manifest.
- **Model hosting**: Hugging Face repo with the GGUF, its `manifest.json`, and Qwen's Apache-2.0 licence. The app downloads `manifest.json` then the GGUF.

## Ship gate (plan Global Constraints, measured on the Mac via `akouo-bench cleanup`)
guard pass ≥ 98% on held-out test · over-edit on `same` ≤ 2% · exact ≥ no-change baseline on every
skill · p95 latency ≤ 250 ms on M1 for inputs ≤ 60 words. Run on: held-out test
(export `pairs_test.jsonl` + `asr_test.jsonl` from Drive), `shared/handwritten_cases.json`,
`shared/exam.jsonl`, and the owner's real-voice set via `akouo-bench e2e`. Record in
`training/reports/v1-mac.json`; pick the quant (Q8_0 on a tie).

## If a v2 model is ever needed
Training is reproducible: open `training/notebooks/0X_*.ipynb` from GitHub in Colab, new run name.
See `training/README.md`. Colab lessons already fixed in the notebooks: Python 3.13 (Kokoro runs in
a uv Python 3.12 venv), vLLM 0.10 needs transformers < 5, HF model cache on local disk not Drive,
generator sends 32 concurrent requests, export normalises `tokenizer_config.json`, eval builds
llama-cpp-python with CUDA. Ideas for v2: more list and quote data, especially noisy.
