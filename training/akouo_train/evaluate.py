"""Score a formatter on pairs, always judging what would actually be pasted."""

import random
import time
from pathlib import Path
from typing import Protocol

from .build import write_jsonl
from .config import SYSTEM_PROMPT
from .guard import check
from .pairs import Pair


class Formatter(Protocol):
    def format(self, text: str) -> str | None: ...   # None = cut off / failed


class LlamaCppFormatter:
    """llama-cpp-python over a GGUF; greedy; same prompt as training (thinking off)."""

    def __init__(self, model_path: str | Path):
        from llama_cpp import Llama
        self.llm = Llama(model_path=str(model_path), n_ctx=1024, n_gpu_layers=-1, verbose=False)  # all layers on GPU when built with CUDA

    def format(self, text: str) -> str | None:
        prompt = (f"<|im_start|>system\n{SYSTEM_PROMPT}<|im_end|>\n<|im_start|>user\n{text}<|im_end|>\n"
                  "<|im_start|>assistant\n<think>\n\n</think>\n\n")
        n = len(self.llm.tokenize(text.encode("utf-8"), add_bos=False))
        r = self.llm.create_completion(prompt, temperature=0, max_tokens=int(n * 1.5) + 16,
                                       stop=["<|im_end|>"])["choices"][0]
        return r["text"] if r["finish_reason"] == "stop" else None


def pasted(inp: str, out: str | None) -> str:
    return out if out is not None and check(inp, out) else inp


def _norm(s: str) -> str:
    s = s.replace("“", '"').replace("”", '"').replace("‘", "'").replace("’", "'")
    return "\n".join(line.rstrip() for line in s.split("\n"))


def _semantic_norm(s: str) -> str:
    """Normalizes harmless stylistic punctuation (trailing period, list lead-in colon, case on first char)."""
    lines = _norm(s).split("\n")
    if len(lines) > 1 and lines[0].endswith(":"):
        lines[0] = lines[0][:-1]
    joined = "\n".join(lines).strip()
    if joined.endswith(".") and not joined.endswith(".."):
        joined = joined[:-1]
    return joined.lower()


def _group(p: Pair) -> str:
    return p.skill + (" noisy" if p.noisy else "") + (" tts" if p.source == "tts" else "")


def _pct(xs: list[float], q: float) -> float:
    s = sorted(xs)
    return s[min(len(s) - 1, int(q * len(s)))] if s else 0.0


def _block(rows: list[tuple[Pair, str | None, str, float]]) -> dict:
    n = len(rows)
    same = [r for r in rows if r[0].skill == "same"]
    edits = [r for r in rows if r[0].skill != "same"]
    ms = [r[3] for r in rows]
    return {
        "n": n,
        "exact": sum(_norm(r[2]) == _norm(r[0].output) for r in rows) / n,
        "semantic_exact": sum(_semantic_norm(r[2]) == _semantic_norm(r[0].output) for r in rows) / n,
        "baseline": sum(_norm(r[0].input) == _norm(r[0].output) for r in rows) / n,
        "guard_pass": sum(r[1] is not None and check(r[0].input, r[1]) for r in rows) / n,
        "over_edit": sum(r[2] != r[0].input for r in same) / len(same) if same else 0.0,
        "under_edit": sum(r[2] == r[0].input for r in edits) / len(edits) if edits else 0.0,
        "p50_ms": _pct(ms, 0.5),
        "p95_ms": _pct(ms, 0.95),
    }


def score(formatter: Formatter, pairs: list[Pair], failures_path: Path | None = None) -> dict:
    import json
    rows = []
    failures = []
    for p in pairs:
        t = time.perf_counter()
        out = formatter.format(p.input)
        ms = (time.perf_counter() - t) * 1000
        p_out = pasted(p.input, out)
        rows.append((p, out, p_out, ms))
        guard_ok = out is not None and check(p.input, out)
        is_over_edit = p.skill == "same" and p_out != p.input
        if not guard_ok or is_over_edit:
            failures.append({
                "skill": p.skill, "input": p.input, "expected": p.output,
                "raw_out": out, "pasted": p_out, "guard_ok": guard_ok, "over_edit": is_over_edit,
            })
    if failures_path is not None:
        failures_path.parent.mkdir(parents=True, exist_ok=True)
        failures_path.write_text("\n".join(json.dumps(f, ensure_ascii=False) for f in failures) + ("\n" if failures else ""), encoding="utf-8")
    groups: dict[str, list] = {}
    for r in rows:
        groups.setdefault(_group(r[0]), []).append(r)
    return {"overall": _block(rows) if rows else {}, "by_group": {k: _block(v) for k, v in groups.items()}}


def make_exam(test_pairs: list[Pair], n: int = 500, seed: int = 7) -> list[Pair]:
    return random.Random(seed).sample(test_pairs, min(n, len(test_pairs)))


def write_exam(pairs: list[Pair], path: Path) -> None:
    """Freeze the exam: never overwrites an existing file."""
    if not Path(path).exists():
        write_jsonl(pairs, path)
