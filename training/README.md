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

1. `00_setup` clones https://github.com/ayush-343/akouo.git at branch `claude/cleanup-training-1d30c7` (change `BRANCH` once merged).
2. Run `00` to `06` in order for run `v1`.
3. On the first `03` run, verify the Kokoro and NeMo calls (`KokoroSpeaker`, `ParakeetRecognizer`); they were written
   from docs and have not run on a GPU yet.
4. Copy `run/exam.jsonl` to `shared/exam.jsonl` **once** and commit it. It is the frozen exam; never regenerate it.
5. Copy `report.json` to `training/reports/v1.json` and commit.
6. Mac ship gate: Tasks 9-11 (other branch): `QwenCleaner`, then `akouo-bench cleanup` on the GGUFs.
   Ship the Q8_0 or Q4_K_M that passes the gate with lower latency (prefer Q8_0 on a tie).
