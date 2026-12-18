"""Turn raw generator rows (finished text) backwards into dictation pairs.

Each raw row holds FINISHED text. to_dictated() derives how it would have been
said (the input) and keeps the finished text as the output.
"""

import random
import re
from dataclasses import dataclass

from .config import FILLERS
from .guard import check

SKILLS = ("quotes", "lists", "corrections", "fillers", "same")

FILLER_SHARE_PLAIN = 1 / 3      # plain rows that become `fillers` pairs
FILLER_SHARE_OTHER = 0.3        # quotes/lists/corrections inputs that also get fillers (build)

VALUE_CUES = ("actually", "no", "sorry", "I mean", "make that", "make it", "or rather", "wait")
PHRASE_CUES = VALUE_CUES + ("scratch that",)
_COMMA_AFTER_CUE = frozenset({"no", "sorry", "wait", "scratch that"})
_DOUBLE_CUE_SHARE = 0.15        # "no, make that 3"
_MAX_CORRECTION_WORDS = 12

_FILLER_LIST = sorted(FILLERS)
_WORD = re.compile(r"[^\W_]+(?:'[^\W_]+)*")
_LEADING_WORD = re.compile(r"^([^\w]*)([^\W_]+(?:'[^\W_]+)*)")

# Words that are lowercased when a filler is put in front of them at sentence
# start. Anything else (names, "I", acronyms) keeps its capital.
_COMMON_STARTERS = frozenset("""
a an the this that these those there here it its it's they them their we our you your
he she his her my me us if when while so but and or then also just maybe please
can could would should will shall do does did is are was were have has had be been
what where why how who which let let's what's that's there's here's we're we'll you're
they're i've don't can't won't didn't isn't aren't doesn't wasn't
on in at for to from with about after before by as of not no yes all some any every
one two three first next now today tomorrow tonight yesterday still well okay ok sure
thanks thank remember make take bring send call check go get try keep tell ask
type reply say use put set add open pick choose buy find look write read meet
remind need want think know see hope give show move stop start leave turn pay book
cancel order drop grab clean fix update share schedule confirm note really actually
only even since because though although once until unless perhaps
""".split())


@dataclass
class Pair:
    input: str
    output: str
    skill: str
    topic: str
    noisy: bool = False
    source: str = "rule"    # rule | tts


# --- small text helpers ----------------------------------------------------

def _cap(s: str) -> str:
    return s[:1].upper() + s[1:]


def _decap_starter(s: str) -> str:
    """Lowercase a sentence-initial common word ("The" -> "the"), keep names and "I"."""
    m = _LEADING_WORD.match(s)
    if not m:
        return s
    lead, word = m.group(1), m.group(2)
    if word.lower() not in _COMMON_STARTERS or (len(word) > 1 and not word[1:].islower()):
        return s
    return lead + word[0].lower() + s[len(lead) + 1:]


def _decap_item(s: str) -> str:
    """Lowercase the first letter of a list item said inline, unless it is "I" or an acronym."""
    m = _LEADING_WORD.match(s)
    if not m:
        return s
    word = m.group(2)
    if word == "I" or word.startswith("I'") or (len(word) > 1 and not word[1:].islower()):
        return s
    lead = m.group(1)
    return lead + word[0].lower() + s[len(lead) + 1:]


def _strip_item(s: str) -> str:
    return s.strip().rstrip(".,;:!?").strip()


# --- fillers ---------------------------------------------------------------

def add_fillers(text: str, rng: random.Random, max_fillers: int = 2) -> str:
    """Insert 1..max_fillers fillers at sentence starts, after commas, or mid-clause."""
    # Insertion slots: (index, kind) where kind is "start" | "comma" | "mid"
    slots: list[tuple[int, str]] = []
    first = re.search(r"\S", text)
    if first is None:
        return text
    slots.append((first.start(), "start"))
    for m in re.finditer(r"[.!?] +(?=\S)", text):
        slots.append((m.end(), "start"))
    for m in re.finditer(r", +(?=\S)", text):
        slots.append((m.end(), "comma"))
    # Mid-clause word-boundary slots (not right after sentence punctuation or comma).
    for m in re.finditer(r"(?<=[A-Za-z0-9']) +(?=[A-Za-z])", text):
        slots.append((m.end(), "mid"))
    k = rng.randint(1, max(1, min(max_fillers, len(slots))))
    chosen = sorted(rng.sample(slots, k), reverse=True)
    for idx, kind in chosen:
        filler = rng.choice(_FILLER_LIST)
        if kind == "start":
            if rng.random() < 0.7:
                text = text[:idx] + _cap(filler) + ", " + _decap_starter(text[idx:])
            else:
                text = text[:idx] + _cap(filler) + " " + _decap_starter(text[idx:])
        elif kind == "comma":
            sep = ", " if rng.random() < 0.7 else " "
            text = text[:idx] + filler + sep + text[idx:]
        else:
            sep = ", " if rng.random() < 0.3 else " "
            text = text[:idx] + filler + sep + text[idx:]
    return text


def with_fillers(pair: Pair, rng: random.Random) -> Pair:
    """The pair with fillers added to its input, or unchanged if that would fail check()."""
    noisy = add_fillers(pair.input, rng)
    if not check(noisy, pair.output):
        return pair
    return Pair(noisy, pair.output, pair.skill, pair.topic, pair.noisy, pair.source)


# --- per-skill builders ----------------------------------------------------

def _quotes(row: dict, rng: random.Random) -> Pair | None:
    out = row["text"]
    if '"' not in out and "“" not in out and "”" not in out:
        return None
    inp = re.sub(r"[\"“”]", "", out)
    inp = re.sub(r" {2,}", " ", inp).strip()
    return Pair(inp, out, "quotes", row["topic"])


def _lead_in(before: str) -> tuple[str, str, bool]:
    """(output lead-in line, input lead-in, list starts a new sentence in input)."""
    b = before.strip()
    if b.endswith(("?", "!")):
        return b, b, True
    core = b.rstrip(".,;: ").strip()
    new_sentence = b.endswith(".")
    return core + ":", core + ("." if new_sentence else ""), new_sentence


def _join_spoken(lead: str, new_sentence: bool, spoken: str, after: str) -> str:
    spoken = _cap(spoken) if new_sentence else spoken
    inp = f"{lead} {spoken}."
    if after:
        inp += " " + after
    return inp


def _list_options(row: dict, rng: random.Random) -> Pair | None:
    items = [_strip_item(o) for o in row["options"]]
    if len(items) < 2 or not all(items):
        return None
    head, lead, new_sentence = _lead_in(row["before"])
    after = row.get("after", "").strip()
    out = head + "\n" + "\n".join(f"- {o}" for o in items) + (f"\n{after}" if after else "")
    spoken_items = [_decap_item(o) for o in items]
    spoken = ", ".join(spoken_items[:-1]) + " and " + spoken_items[-1]
    inp = _join_spoken(lead, new_sentence, spoken, after)
    return Pair(inp, out, "lists", row["topic"])


_ORDINALS = ("first", "second", "third", "fourth", "fifth", "sixth")
_CARDINALS = ("one", "two", "three", "four", "five", "six")


def _step_cue(i: int, n: int, style: str, rng: random.Random) -> str:
    if style == "number" and i < len(_CARDINALS):
        return f"number {_CARDINALS[i]}"
    if style == "item" and i < len(_CARDINALS):
        return f"item {_CARDINALS[i]}"
    if style == "cardinal" and i < len(_CARDINALS):
        return _CARDINALS[i]
    if i == 0:
        return "first"
    if i == n - 1:
        return rng.choice(("and finally", "finally", "lastly", "and then",
                           _ORDINALS[i] if i < len(_ORDINALS) else "finally"))
    options = ["next", "then", "and then"]
    if i < len(_ORDINALS):
        options += [_ORDINALS[i]] * 2
    return rng.choice(options)


def _list_steps(row: dict, rng: random.Random) -> Pair | None:
    steps = [_strip_item(s) for s in row["steps"]]
    if len(steps) < 2 or not all(steps):
        return None
    head, lead, new_sentence = _lead_in(row["before"])
    after = row.get("after", "").strip()
    out = head + "\n" + "\n".join(f"{i}. {s}" for i, s in enumerate(steps, 1)) + (f"\n{after}" if after else "")
    n = len(steps)
    style = rng.choices(("ordinal", "number", "item", "cardinal"), weights=(5, 2, 2, 1.5), k=1)[0]
    joiner = ", " if rng.random() < 0.70 else " "
    parts = []
    for i, s in enumerate(steps):
        cue = _step_cue(i, n, style, rng)
        prefix = "and " if (i == n - 1 and not cue.startswith("and ") and rng.random() < 0.2) else ""
        parts.append(f"{prefix}{cue} {_decap_item(s)}")
    spoken = joiner.join(parts)
    inp = _join_spoken(lead, new_sentence, spoken, after)
    return Pair(inp, out, "lists", row["topic"])


def _correction(row: dict, rng: random.Random, cues: tuple[str, ...]) -> Pair | None:
    out, wrong = row["text"], (row.get("wrong") or "").strip()
    right = row.get("right")
    if right is None:
        tokens = _WORD.findall(out)
        right = tokens[-1] if tokens else ""
    if not right or not wrong or wrong.lower() == right.lower():
        return None
    matches = list(re.finditer(r"(?<!\w)" + re.escape(right) + r"(?!\w)", out))
    if not matches:
        return None
    at = matches[-1].start()
    cue = rng.choice(cues)
    if rng.random() < _DOUBLE_CUE_SHARE:
        second_cue = rng.choice(("make that", "make it", "I mean", "wait"))
        cue = ("no, " if rng.random() < 0.6 else "no ") + second_cue
    use_comma = rng.random() < 0.6
    pre = ", " if use_comma else " "
    sep = ", " if (use_comma and cue in _COMMA_AFTER_CUE) else " "
    spoken_wrong = _cap(wrong) if at == 0 or out[:at].rstrip().endswith((".", "!", "?")) else wrong
    inp = out[:at] + f"{spoken_wrong}{pre}{cue}{sep}" + out[at:]
    if len(_WORD.findall(f"{wrong} {cue}")) > _MAX_CORRECTION_WORDS or not check(inp, out):
        return None
    return Pair(inp, out, "corrections", row["topic"])


def _plain(row: dict, rng: random.Random) -> Pair | None:
    out = row["text"].strip()
    if not out:
        return None
    if rng.random() < FILLER_SHARE_PLAIN:
        return Pair(add_fillers(out, rng), out, "fillers", row["topic"])
    return Pair(out, out, "same", row["topic"])


def _same(row: dict, rng: random.Random) -> Pair | None:
    out = row["text"].strip()
    return Pair(out, out, "same", row["topic"]) if out else None


_BUILDERS = {
    "quote_mention": _quotes,
    "quote_direct": _quotes,
    "quote_direct_negative": _same,
    "quote_names_negative": _same,
    "cue_words_negative": _same,
    "cue_words_hard_negative": _same,
    "plain": _plain,
    "list_options": _list_options,
    "list_steps": _list_steps,
    "list_short_numbered": _list_steps,
    "correction_value": lambda row, rng: _correction(row, rng, VALUE_CUES),
    "correction_phrase": lambda row, rng: _correction(row, rng, PHRASE_CUES),
}


def to_dictated(row: dict, rng: random.Random) -> Pair | None:
    """The (dictated input, finished output) pair for a raw row, or None if unusable."""
    builder = _BUILDERS.get(row.get("skill", ""))
    if builder is None:
        return None
    try:
        return builder(row, rng)
    except (KeyError, TypeError, AttributeError):
        return None
