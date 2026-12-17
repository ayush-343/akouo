"""Resumable generator: asks an OpenAI-compatible server (vLLM) for finished text."""

import hashlib
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from .skills import SKILL_PROMPTS, parse_reply
from .topics import TEST_TOPICS, TRAIN_TOPICS


def row_key(skill: str, topic: str, call: int) -> str:
    return f"{skill}|{topic}|{call}"


def _call_seed(seed: int, key: str) -> int:
    return int.from_bytes(hashlib.sha256(f"{seed}|{key}".encode()).digest()[:4], "big") % 2**31


def _existing_keys(path: Path) -> set[str]:
    if not path.exists():
        return set()
    keys = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            try:
                r = json.loads(line)
                keys.add(row_key(r["skill"], r["topic"], r["call"]))
            except (ValueError, KeyError, TypeError):
                continue  # half-written line from an interrupted run
    return keys


def generate(client, model: str, out_path: Path, per_call: int = 10, calls_per_pair: int = 1,
             seed: int = 1, done: set[str] | None = None, workers: int = 32) -> int:
    """Append rows for every (skill, topic, call) not already done; return rows written.

    Resume key is "skill|topic|call", read from out_path and merged with `done`.
    A call whose reply has no usable rows writes nothing and is retried next run.
    `workers` requests run concurrently so vLLM can batch them; rows are written in job order.
    """
    out_path.parent.mkdir(parents=True, exist_ok=True)
    skip = _existing_keys(out_path) | (done or set())
    written = 0
    if out_path.exists() and out_path.stat().st_size:
        with out_path.open("rb") as f:
            f.seek(-1, 2)
            needs_newline = f.read(1) != b"\n"
    else:
        needs_newline = False
    with out_path.open("a", encoding="utf-8") as f:
        if needs_newline:
            f.write("\n")
        jobs = [(skill, prompt, topic, call)
                for skill, prompt in SKILL_PROMPTS.items()
                for topic in TRAIN_TOPICS + TEST_TOPICS
                for call in range(calls_per_pair)
                if row_key(skill, topic, call) not in skip]

        def ask(job):
            skill, prompt, topic, call = job
            resp = client.chat.completions.create(
                model=model,
                messages=[{"role": "user", "content": prompt.template.format(n=per_call, topic=topic)}],
                temperature=0.9,
                seed=_call_seed(seed, row_key(skill, topic, call)),
                extra_body={"chat_template_kwargs": {"enable_thinking": False}},
            )
            return resp.choices[0].message.content or ""

        with ThreadPoolExecutor(max_workers=workers) as pool:
            for (skill, prompt, topic, call), text in zip(jobs, pool.map(ask, jobs)):
                for row in parse_reply(prompt, text):
                    f.write(json.dumps({"skill": skill, "topic": topic, "call": call, **row},
                                       ensure_ascii=False) + "\n")
                    written += 1
                f.flush()
    return written
