"""Constants shared by every pipeline stage (and mirrored by the Mac app)."""

import json
from pathlib import Path

SHARED = Path(__file__).resolve().parents[2] / "shared"

_prompt = json.loads((SHARED / "prompt.json").read_text(encoding="utf-8"))
SYSTEM_PROMPT: str = _prompt["system"]
PROMPT_VERSION: str = _prompt["version"]

FILLERS: frozenset[str] = frozenset({"um", "uh", "uhm", "umm", "er", "erm", "ah", "hmm"})

CORRECTION_CUES: tuple[str, ...] = (
    "actually", "no", "i mean", "sorry", "wait",
    "or rather", "scratch that", "make that", "make it",
)

LIST_CUE_WORDS: frozenset[str] = frozenset({
    "first", "second", "third", "fourth", "fifth", "sixth",
    "one", "two", "three", "four", "five", "six",
    "number", "item", "next", "then", "finally", "lastly", "and",
})
