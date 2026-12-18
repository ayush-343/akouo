"""Rule-based ASR punctuation noise (Parakeet habits). Words never change."""

import random
import re
from dataclasses import replace

from .build import Pair
from .guard import check, words

DROP_COMMA = 0.6
_INTRO = frozenset({"type", "say", "says", "said", "write", "reply", "choose", "pick", "are", "include"})
_FULL_STOP = re.compile(r"\. +([A-Z])(?=[a-z])")


def _noise_text(text: str, rng: random.Random) -> str:
    # Comma after a list/quote introducer.
    def intro(m: re.Match) -> str:
        return m.group(0) + "," if m.group(1).lower() in _INTRO and rng.random() < 0.5 else m.group(0)
    text = re.sub(r"\b(\w+)(?= [^\W\d_])", intro, text)
    # Dropped commas.
    text = re.sub(r",", lambda m: "" if rng.random() < DROP_COMMA else ",", text)
    # Extra pause comma mid-sentence.
    toks = text.split(" ")
    if len(toks) > 4 and rng.random() < 0.3:
        i = rng.randrange(1, len(toks) - 2)
        if toks[i][-1:].isalnum():
            toks[i] += ","
        text = " ".join(toks)
    # Dropped full stop, lowercase next word.
    text = _FULL_STOP.sub(lambda m: " " + m.group(1).lower() if rng.random() < 0.3 else m.group(0), text)
    return text


def noisy(pair: Pair, rng: random.Random) -> Pair | None:
    """A noisy copy of `pair`, or None if the noise changed nothing or would change words."""
    new = _noise_text(pair.input, rng)
    out = pair.output
    # Symmetrically drop trailing period on both input and output for short fragment simulation
    # so the model never learns to inject periods onto unpunctuated fragments.
    if new.endswith(".") and not new.endswith("..") and rng.random() < 0.25:
        new = new[:-1]
        if out.endswith(".") and not out.endswith("..") and "\n" not in out:
            out = out[:-1]
    if new == pair.input or words(new) != words(pair.input):
        return None
    if pair.skill == "same":
        return replace(pair, input=new, output=new, noisy=True)
    if not check(new, out):
        return None
    return replace(pair, input=new, output=out, noisy=True)


def add_noise(pairs: list[Pair], share: float = 0.5, seed: int = 1) -> list[Pair]:
    """Originals plus noisy copies of about `share` of them."""
    rng = random.Random(seed)
    out = list(pairs)
    for p in pairs:
        if rng.random() < share:
            for _ in range(5):
                n = noisy(p, rng)
                if n is not None:
                    out.append(n)
                    break
    return out
