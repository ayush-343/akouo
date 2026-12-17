"""Run bookkeeping for Colab: dated run folder, config.json, per-stage done markers."""

import datetime
import json
import subprocess
from pathlib import Path

from .config import FILLERS, PROMPT_VERSION, SYSTEM_PROMPT
from .export import BASE_MODEL, QUANTS
from .train import LORA_TARGETS

DEFAULT_ROOT = Path("/content/drive/MyDrive/akouo/runs")


def _git_commit() -> str | None:
    try:
        r = subprocess.run(["git", "rev-parse", "HEAD"], cwd=Path(__file__).parent,
                           capture_output=True, text=True, check=True)
        return r.stdout.strip() or None
    except (OSError, subprocess.CalledProcessError):
        return None


def run_dir(name: str, root: Path = DEFAULT_ROOT) -> Path:
    root = Path(root)
    existing = sorted(root.glob(f"*-{name}")) if root.exists() else []
    d = existing[-1] if existing else root / f"{datetime.date.today().isoformat()}-{name}"
    d.mkdir(parents=True, exist_ok=True)
    cfg = d / "config.json"
    if not cfg.exists():
        cfg.write_text(json.dumps({
            "name": name, "base_model": BASE_MODEL, "generator_model": "Qwen/Qwen3-8B",
            "prompt_version": PROMPT_VERSION, "system_prompt": SYSTEM_PROMPT,
            "fillers": sorted(FILLERS), "seed": 1, "quants": list(QUANTS),
            "lora": {"r": 16, "alpha": 32, "dropout": 0.05, "targets": LORA_TARGETS,
                     "lr": 2e-4, "schedule": "cosine", "epochs": 2, "max_len": 512},
            "scale": {"train_pairs": 40000, "tts_train": 6000, "tts_test": 600},
            "git_commit": _git_commit(),
        }, indent=2), encoding="utf-8")
    return d


def stage_done(run: Path, stage: str) -> bool:
    return (Path(run) / f".{stage}.done").exists()


def mark_done(run: Path, stage: str) -> None:
    (Path(run) / f".{stage}.done").touch()
