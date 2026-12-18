# Akouo training

Synthetic data and fine-tuning pipeline for the Akouo cleanup model (Qwen3-0.6B + LoRA, shipped as GGUF).
All stages are plain functions in `akouo_train/`; the notebooks in `notebooks/` are thin Colab wrappers.
Run `.venv/bin/pytest -q` from this folder for the unit tests.

## Notebooks (run in order, Colab Pro)

| # | Notebook | GPU | Rough runtime | Does |
|---|----------|-----|---------------|------|
| 00 | `00_setup` | any / CPU | 2 min | Mount Drive, clone repo (`REPO_URL`), HF cache on Drive |
| 01 | `01_generate` | **L4 or A100** (fails on T4) | 2-4 h | vLLM serves Qwen3-8B, writes `raw.jsonl` |
| 02 | `02_build` | CPU | 5 min | Dictation pairs, rule noise, `pairs_*.jsonl`, `exam.jsonl` |
| 03 | `03_tts_asr` | L4 / A100 | 1-2 h | Kokoro to Parakeet: 6000 train + 600 test pairs |
| 04 | `04_train` | **A100 preferred** (L4 works, slower) | 1-2 h | LoRA, 2 epochs, merged model |
| 05 | `05_export` | CPU | 10 min | Build llama.cpp, GGUF Q8_0 + Q4_K_M, manifests |
| 06 | `06_eval` | any / CPU | 15 min | Score every GGUF, write `report.json`, download files |

Runtimes are estimates; check against the first run.

## Output layout (Drive)

```
MyDrive/akouo/hf_cache/                      Hugging Face cache
MyDrive/akouo/runs/<YYYY-MM-DD>-v1/
  config.json                                written once: models, prompt, LoRA, scale, seed, git commit
  raw.jsonl  pairs_train.jsonl  pairs_test.jsonl  exam.jsonl
  asr_train.jsonl  asr_test.jsonl  train.jsonl
  model/merged/                              merged HF model
  gguf/Q8_0/  gguf/Q4_K_M/                   *.gguf + manifest.json
  report.json
  .<stage>.done                              stage markers
```

## Resuming

Every notebook starts with `run_dir("v1")`, which reuses the newest `*-v1` folder, so re-running after a
disconnect continues the same run. A finished stage is skipped (its `.<stage>.done` file exists; delete the
file to redo it). Generation (01) and TTS/ASR (03) also resume row by row inside the stage. Seed is fixed at 1.

## Owner steps

1. `00_setup` clones `https://github.com/ayush-343/akouo.git` at `main`.
2. Run `00` to `06` in order using `run_dir("v2")` (for `v2`; `v1` is already shipped).
   - `v2` adds `quote_direct` (direct speech / signs / labels), 4 spoken list cue styles (`first/second`, `number one/two`, `item one/two`, `one/two/three`), mid-clause & unpunctuated fillers, `no wait` + unpunctuated self-corrections, and trailing-period ASR noise to close the `v1` out-of-distribution (`handwritten_cases.json`) gap.
3. Keep `shared/exam.jsonl` frozen (never regenerate it) so `v1` and `v2` scores stay directly comparable.
4. Copy `report.json` to `training/reports/v2.json` and commit.
5. Mac ship gate: run `swift run -c release akouo-bench cleanup` on the `v2` GGUFs (`Q8_0` and `Q4_K_M`):
   - `exam.jsonl`: `exact >= 93%`, `guard_pass >= 99%`, `over_edit <= 0.5%`
   - `handwritten_cases.json`: `exact >= 75%` (up from `v1`'s `54.9%`), `guard_pass >= 98.5%`
   - Publish the winning GGUF + `manifest.json` to `https://huggingface.co/JustCoding343/akouo-cleanup` via `scripts/publish-cleanup-model.sh`.

## Training backend notes

- **0.6B cleanup models (`v1` / `v2`)**: Use plain `transformers + peft` (`akouo_train/train.py`, micro-batch `8 × grad_accum 8`, ~7 GB VRAM on L4) for exact answer-only loss masking and minimal Colab dependency churn.
- **Future larger models (`1.7B` / `4B`, e.g., dedicated Voice Edit model)**: Consider [Unsloth](https://github.com/unslothai/unsloth) for ~1.5–2× faster training, ~50% lower VRAM, and built-in GGUF export — verifying `train_on_responses_only` matches Qwen3's `<think>\n\n</think>\n\n` template.
