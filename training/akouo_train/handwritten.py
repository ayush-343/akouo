import json

from .config import SHARED
from .pairs import Pair


def load_handwritten() -> list[Pair]:
    cases = json.loads((SHARED / "handwritten_cases.json").read_text(encoding="utf-8"))
    return [Pair(c["input"], c["expected"], c["skill"], "handwritten") for c in cases]
