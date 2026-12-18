"""Generator prompts, one per skill, and the parser for the generator's replies.

The generator writes FINISHED text only. Task 3 turns each row backwards into
its dictated form. Templates are str.format strings taking {n} and {topic}.
"""

import json
import re
from dataclasses import dataclass
from typing import Literal

_COMMON = (
    "Write natural, everyday English only. Output exactly {n} items, one per line, "
    "with no numbering, bullets, headings or commentary. "
)

_JSON_COMMON = (
    "Write natural, everyday English only. Output exactly {n} JSON objects, one per line "
    "(JSON Lines), with no numbering, code fences or commentary. "
)


@dataclass(frozen=True)
class SkillPrompt:
    name: str
    template: str
    output: Literal["lines", "json"]


SKILL_PROMPTS: dict[str, SkillPrompt] = {p.name: p for p in [
    SkillPrompt("quote_mention", (
        "Write {n} finished sentences about {topic} that mention a word or short phrase "
        "as a word, the way people write when they refer to what to type, say or reply, "
        'for example: Type "yes" to confirm. / She kept saying the word "maybe". / '
        'Reply with "stop" to opt out. Put the mentioned word or phrase in double quotes. '
        "Vary the sentence shapes and lengths (6 to 25 words). " + _COMMON
    ), "lines"),
    SkillPrompt("quote_direct", (
        "Write {n} finished sentences about {topic} that include direct speech, a short "
        "spoken remark, a question, a sign, a label, or an email subject line in double "
        'quotes, for example: She said "I will be there at noon". / '
        'The sign says "no parking after six". / He asked "are we there yet". / '
        'The label read "handle with care". / The email subject was "urgent please reply". '
        "Vary the sentence shapes and lengths (6 to 25 words). " + _COMMON
    ), "lines"),
    SkillPrompt("quote_direct_negative", (
        "Write {n} finished sentences about {topic} that use reporting or label words "
        "(said, told, asked, listed, read, reads, subject, labeled, wrote, replied) in "
        "INDIRECT speech or ordinary prose with NO quotation marks, for example: "
        "She said that the report was ready. / Item prices are listed on the back page. / "
        "He told me to call back tomorrow. / The email subject was about the budget. "
        "Do NOT use any quotation marks. Vary lengths (6 to 25 words). " + _COMMON
    ), "lines"),
    SkillPrompt("quote_names_negative", (
        "Write {n} finished sentences about {topic} that name a title or thing, such as a "
        "book, film, song, app, company, product or place, in running text. Do NOT use any "
        "quotation marks in the sentences. Vary the sentence shapes and lengths "
        "(6 to 25 words). " + _COMMON
    ), "lines"),
    SkillPrompt("list_options", (
        "Write {n} finished messages about {topic}, each offering a few options. Each is one "
        "JSON object with keys: \"before\" (a short lead-in sentence, ending without the "
        "list), \"options\" (a list of 3 to 6 short items, each 1 to 4 words), \"after\" "
        "(a short closing sentence, or an empty string). Example: "
        '{{"before": "You can pick", "options": ["red", "blue", "green"], '
        '"after": "Let me know which."}} ' + _JSON_COMMON
    ), "json"),
    SkillPrompt("list_steps", (
        "Write {n} finished messages about {topic}, each giving a few things to do in order. "
        "Each is one JSON object with keys: \"before\" (a short lead-in sentence), "
        "\"steps\" (a list of 3 to 6 short imperative steps, each 2 to 8 words, without "
        "numbering), \"after\" (a short closing sentence, or an empty string). Example: "
        '{{"before": "Here is what to do", "steps": ["Preheat the oven", "Mix the batter", '
        '"Bake for ten minutes"], "after": ""}} ' + _JSON_COMMON
    ), "json"),
    SkillPrompt("list_short_numbered", (
        "Write {n} short everyday lists about {topic} (groceries, packing, meeting agendas, "
        "priorities, ingredients, quick todos). Each is one JSON object with keys: "
        "\"before\" (a short lead-in like \"I need to buy\", \"The agenda is\", \"Shopping list\"), "
        "\"steps\" (a list of 2 to 5 SHORT noun phrases of 1 to 3 words each, without numbering), "
        "\"after\" (an empty string or short closing sentence). Example: "
        '{{"before": "The agenda is", "steps": ["budget", "hiring", "offsite"], "after": ""}} ' + _JSON_COMMON
    ), "json"),
    SkillPrompt("correction_value", (
        "Write {n} finished sentences about {topic} that state a specific value: a number, "
        "an amount, a time, a day of the week, or a person's name. Each is one JSON object "
        "with keys: \"text\" (the sentence), \"right\" (the value exactly as it appears in "
        "the sentence), \"wrong\" (a plausible different value of the same kind, which does "
        "not appear in the sentence). Example: "
        '{{"text": "The meeting is on Thursday at the main office.", "right": "Thursday", '
        '"wrong": "Tuesday"}} ' + _JSON_COMMON
    ), "json"),
    SkillPrompt("correction_phrase", (
        "Write {n} finished sentences about {topic}. Each is one JSON object with keys: "
        "\"text\" (the sentence, 8 to 25 words), \"right\" (a short phrase of 1 to 4 words "
        "taken exactly as it appears in the sentence), \"wrong\" (an alternative phrase of "
        "similar shape and length that a speaker might say by mistake, not in the sentence). "
        'Example: {{"text": "Let us meet at the old library after lunch.", '
        '"right": "the old library", "wrong": "the town hall"}} ' + _JSON_COMMON
    ), "json"),
    SkillPrompt("plain", (
        "Write {n} varied, finished pieces of everyday dictation about {topic}: "
        "messages, notes, reminders or remarks a person might speak aloud. Each is 5 to 40 "
        "words, and some have two or three sentences. Use ordinary punctuation, and no "
        "quotation marks or lists. " + _COMMON
    ), "lines"),
    SkillPrompt("cue_words_negative", (
        "Write {n} finished sentences about {topic} that use the following words in their "
        "ordinary meaning, never as a correction and never as a list: actually, no, I mean, "
        "sorry, wait, or rather, scratch that, make that, make it, first time, second "
        "thoughts, two of us, number of people, item on the shelf, next to, then. "
        "Make a mix covering every one of these words or phrases, for example: I actually "
        "liked it. / No problem at all. / It was our first time here. / There are two of "
        "us. Do not use quotation marks. " + _COMMON
    ), "lines"),
    SkillPrompt("cue_words_hard_negative", (
        "Write {n} finished sentences about {topic} that use tricky phrases literally (NOT as "
        "corrections and NOT as lists): \"is or rather was\", \"or rather\", \"number one priority\", "
        "\"item prices\", \"first time\", \"second thoughts\", \"scratch that itch\", \"make that call\", "
        "\"make it work\", \"actually prefer\". Example: He is or rather was the owner of the shop. / "
        "That is our number one priority this quarter. / Item prices are listed on the back page. "
        "Do NOT use quotation marks. " + _COMMON
    ), "lines"),
]}

_NUMBERING = re.compile(r"^\s*(?:\d+[.)]|[-*•])\s+")
_CURLY = str.maketrans({"“": '"', "”": '"', "‘": "'", "’": "'"})


_NO_QUOTES = frozenset({"plain", "quote_names_negative", "quote_direct_negative", "cue_words_negative", "cue_words_hard_negative"})


def _clean_line(line: str) -> str:
    line = _NUMBERING.sub("", line.strip()).translate(_CURLY).strip()
    if len(line) >= 2 and line[0] == '"' and line[-1] == '"' and line.count('"') == 2:
        line = line[1:-1].strip()
    return line


def _str(v: object, allow_empty: bool = False) -> str | None:
    if not isinstance(v, str):
        return None
    v = v.translate(_CURLY).strip()
    return v if v or allow_empty else None


def _items(v: object) -> list[str] | None:
    if not isinstance(v, list):
        return None
    items = [_str(x) for x in v]
    if len(items) < 2 or any(x is None for x in items):
        return None
    return items  # type: ignore[return-value]


def _parse_object(name: str, obj: dict) -> dict | None:
    if name in ("list_options", "list_steps", "list_short_numbered"):
        key = "options" if name == "list_options" else "steps"
        before, after, items = _str(obj.get("before")), _str(obj.get("after"), True), _items(obj.get(key))
        if before is None or after is None or items is None:
            return None
        return {"before": before, key: items, "after": after}
    text, right, wrong = _str(obj.get("text")), _str(obj.get("right")), _str(obj.get("wrong"))
    if text is None or right is None or wrong is None or right not in text or wrong == right:
        return None
    if name == "correction_phrase" and not 1 <= len(right.split()) <= 4:
        return None
    return {"text": text, "right": right, "wrong": wrong}


def parse_reply(prompt: SkillPrompt, text: str) -> list[dict]:
    """One dict per usable line (lines skills) or JSON object (json skills)."""
    rows: list[dict] = []
    for raw in text.splitlines():
        line = _clean_line(raw) if prompt.output == "lines" else _NUMBERING.sub("", raw.strip())
        if not line:
            continue
        if prompt.output == "lines":
            if line.endswith(":"):
                continue
            if prompt.name in _NO_QUOTES and '"' in line:
                continue
            rows.append({"text": line})
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        row = _parse_object(prompt.name, obj) if isinstance(obj, dict) else None
        if row is not None:
            rows.append(row)
    return rows
