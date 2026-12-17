"""Build the train/test pair sets: backwards pairs, guard filter, topic split, balance."""

import json
import logging
import random
from collections import Counter
from dataclasses import asdict, fields
from pathlib import Path

from .guard import check
from .pairs import FILLER_SHARE_OTHER, Pair, to_dictated, with_fillers
from .topics import TEST_TOPICS

log = logging.getLogger(__name__)

_NOISED_SKILLS = frozenset({"quotes", "lists", "corrections"})


def _balance_same(pairs: list[Pair], same_share: float, rng: random.Random) -> list[Pair]:
    """Down- or up-sample `same` pairs so they make up same_share of the result."""
    same = [p for p in pairs if p.skill == "same"]
    other = [p for p in pairs if p.skill != "same"]
    if not same or not other or not 0 < same_share < 1:
        return pairs
    target = round(len(other) * same_share / (1 - same_share))
    if target <= len(same):
        same = rng.sample(same, target)
    else:
        same = same + rng.choices(same, k=target - len(same))
    return other + same


def build(raw_rows: list[dict], seed: int = 1, same_share: float = 0.5,
          stats: dict | None = None) -> tuple[list[Pair], list[Pair]]:
    """(train, test). Every pair passes check(); test topics never reach train.

    If `stats` is given, it is filled with counts: kept/rejected per skill,
    unusable rows per raw skill, and final train/test sizes.
    """
    rng = random.Random(seed)
    test_topics = set(TEST_TOPICS)
    kept: Counter[str] = Counter()
    rejected: Counter[str] = Counter()
    unusable: Counter[str] = Counter()
    train: list[Pair] = []
    test: list[Pair] = []
    for row in raw_rows:
        pair = to_dictated(row, rng)
        if pair is None:
            unusable[row.get("skill", "?")] += 1
            continue
        if pair.skill in _NOISED_SKILLS and rng.random() < FILLER_SHARE_OTHER:
            pair = with_fillers(pair, rng)
        if not check(pair.input, pair.output):
            rejected[pair.skill] += 1
            continue
        kept[pair.skill] += 1
        (test if pair.topic in test_topics else train).append(pair)

    train = _balance_same(train, same_share, rng)
    rng.shuffle(train)

    summary = {"kept": dict(kept), "rejected": dict(rejected), "unusable": dict(unusable),
               "train": len(train), "test": len(test)}
    log.info("build: %s", summary)
    if stats is not None:
        stats.update(summary)
    return train, test


_FIELDS = tuple(f.name for f in fields(Pair))


def write_jsonl(pairs: list[Pair], path: Path) -> None:
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as f:
        for p in pairs:
            f.write(json.dumps(asdict(p), ensure_ascii=False) + "\n")


def read_jsonl(path: Path) -> list[Pair]:
    pairs = []
    with Path(path).open(encoding="utf-8") as f:
        for line in f:
            if line.strip():
                obj = json.loads(line)
                pairs.append(Pair(**{k: obj[k] for k in _FIELDS if k in obj}))
    return pairs
