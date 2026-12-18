import random
import re

import pytest

from akouo_train.build import build, read_jsonl, write_jsonl
from akouo_train.config import FILLERS
from akouo_train.guard import check, words
from akouo_train.pairs import Pair, add_fillers, to_dictated
from akouo_train.topics import TEST_TOPICS, TRAIN_TOPICS


def sample_raw_rows() -> list[dict]:
    """Rows for every raw skill over some train topics and every test topic."""
    rows: list[dict] = []
    topics = TRAIN_TOPICS[:12] + TEST_TOPICS
    for i, topic in enumerate(topics):
        def add(skill: str, **fields) -> None:
            rows.append({"skill": skill, "topic": topic, "call": i, **fields})

        add("quote_mention", text=f'Type "yes" to confirm {topic}.')
        add("quote_mention", text=f'She kept saying the word "maybe" about {topic}.')
        add("quote_names_negative", text=f"We watched The Matrix before {topic}.")
        add("list_options", before="You can pick", options=["red", "blue", "green"],
            after="Let me know which.")
        add("list_options", before="Bring:", options=["tents", "food", "water", "a map"], after="")
        add("list_steps", before="Here is what to do.",
            steps=["Preheat the oven", "Mix the batter", "Bake for ten minutes"], after="")
        add("list_steps", before="For " + topic,
            steps=["Call Sam", "Book the room", "Send the invite", "Order lunch"],
            after="That should cover it.")
        add("correction_value", text=f"The meeting about {topic} is on Thursday.",
            right="Thursday", wrong="Tuesday")
        add("correction_value", text="Meet at 3.", wrong="2")
        add("correction_phrase", text="Let us meet at the old library after lunch.",
            right="the old library", wrong="the town hall")
        for j in range(4):
            add("plain", text=f"Remind me to check on {topic} later, around {j + 5} o'clock. "
                              "It should not take long.")
        add("cue_words_negative", text="I actually liked the movie.")
        add("cue_words_negative", text="No problem at all, it was our first time here.")
    return rows


def test_quotes_backwards():
    p = to_dictated({"skill": "quote_mention", "topic": "t", "text": 'Type "yes" to confirm.'}, random.Random(1))
    assert (p.input, p.output, p.skill) == ("Type yes to confirm.", 'Type "yes" to confirm.', "quotes")


def test_correction_backwards():
    p = to_dictated({"skill": "correction_value", "topic": "t", "text": "Meet at 3.", "wrong": "2"}, random.Random(1))
    assert p.output == "Meet at 3." and re.search(
        r"2,? (no,? )?(actually|no|sorry|I mean|make that|make it|or rather|wait),? 3", p.input)


def test_list_backwards():
    p = to_dictated({"skill": "list_options", "topic": "t", "before": "Bring",
                     "options": ["tents", "food", "water"], "after": ""}, random.Random(1))
    assert p.input == "Bring tents, food and water." and p.output == "Bring:\n- tents\n- food\n- water"


def test_fillers_inserted_only_from_set():
    s = add_fillers("I think Tuesday works.", random.Random(1))
    assert set(words(s)) - set(words("I think Tuesday works.")) <= FILLERS


def test_cueWordsAsNormalWords():
    p = to_dictated({"skill": "cue_words_negative", "topic": "t", "text": "I actually liked the movie."}, random.Random(1))
    assert p.input == p.output and p.skill == "same"


def test_build_split_by_topic_and_balanced():
    train, test = build(sample_raw_rows())
    assert {p.topic for p in test} <= set(TEST_TOPICS)
    assert not {p.topic for p in train} & set(TEST_TOPICS)
    assert 0.45 <= sum(p.skill == "same" for p in train) / len(train) <= 0.55


def test_every_pair_passes_guard():
    train, test = build(sample_raw_rows())
    assert all(check(p.input, p.output) for p in train + test)


# --- extra coverage -------------------------------------------------------

@pytest.mark.parametrize("seed", range(20))
def test_add_fillers_shape(seed):
    text = "I think Tuesday works, if that suits you. The room is booked."
    s = add_fillers(text, random.Random(seed))
    added = [w for w in words(s) if w in FILLERS]
    assert 1 <= len(added) <= 2
    assert [w for w in words(s) if w not in FILLERS] == words(text)
    assert s[0].isupper()
    assert check(s, text)


def test_add_fillers_keeps_I_and_lowercases_common_starter():
    rng1 = random.Random(3)
    outs = [add_fillers("The room is free.", rng1, max_fillers=1) for _ in range(30)]
    start_outs = [o for o in outs if words(o)[0] in FILLERS]
    assert start_outs and all(re.match(r"^[A-Z][a-z]+,? the room is free\.$", o) for o in start_outs)
    mid_outs = [o for o in outs if words(o)[0] not in FILLERS]
    assert mid_outs and all(check(o, "The room is free.") for o in mid_outs)

    outs_i = [add_fillers("I agree.", rng1, max_fillers=1) for _ in range(30)]
    start_i = [o for o in outs_i if words(o)[0] in FILLERS]
    assert start_i and all(re.match(r"^[A-Z][a-z]+,? I agree\.$", o) for o in start_i)


def test_list_steps_backwards():
    p = to_dictated({"skill": "list_steps", "topic": "t", "before": "Here is what to do.",
                     "steps": ["Preheat the oven", "Mix the batter", "Bake for ten minutes"],
                     "after": "Enjoy."}, random.Random(5))
    assert p.skill == "lists"
    assert p.output == "Here is what to do:\n1. Preheat the oven\n2. Mix the batter\n3. Bake for ten minutes\nEnjoy."
    assert p.input.startswith("Here is what to do. ")
    assert check(p.input, p.output)


def test_list_steps_v2_covers_all_cue_styles():
    row = {"skill": "list_steps", "topic": "t", "before": "Agenda",
           "steps": ["Budget", "Hiring", "Offsite"], "after": ""}
    inputs = [to_dictated(row, random.Random(s)).input for s in range(60)]
    assert any("number one" in x.lower() for x in inputs)
    assert any("item one" in x.lower() for x in inputs)
    assert any("first budget" in x.lower() for x in inputs)
    assert any(re.search(r"\bone budget\b", x.lower()) for x in inputs)
    assert all(check(x, "Agenda:\n1. Budget\n2. Hiring\n3. Offsite") for x in inputs)


def test_quote_direct_backwards():
    p = to_dictated({"skill": "quote_direct", "topic": "t",
                     "text": 'She said "I will be there at noon".'}, random.Random(1))
    assert p is not None and p.skill == "quotes"
    assert p.input == "She said I will be there at noon."
    assert check(p.input, p.output)


def test_v3_hard_negatives_and_short_numbered_lists():
    neg_q = to_dictated({"skill": "quote_direct_negative", "topic": "t",
                         "text": "Item prices are listed on the back page."}, random.Random(1))
    assert neg_q is not None and neg_q.skill == "same" and neg_q.input == neg_q.output

    neg_c = to_dictated({"skill": "cue_words_hard_negative", "topic": "t",
                         "text": "He is or rather was the owner of the shop."}, random.Random(1))
    assert neg_c is not None and neg_c.skill == "same" and neg_c.input == neg_c.output

    short_list = to_dictated({"skill": "list_short_numbered", "topic": "t",
                              "before": "I need to buy", "steps": ["eggs", "milk", "bread"], "after": ""},
                             random.Random(2))
    assert short_list is not None and short_list.skill == "lists"
    assert short_list.output == "I need to buy:\n1. eggs\n2. milk\n3. bread"
    assert check(short_list.input, short_list.output)


def test_list_options_with_after():
    p = to_dictated({"skill": "list_options", "topic": "t", "before": "You can pick:",
                     "options": ["red", "blue"], "after": "Let me know."}, random.Random(2))
    assert p.output == "You can pick:\n- red\n- blue\nLet me know."
    assert words(p.input)[:3] == ["you", "can", "pick"] and check(p.input, p.output)


def test_correction_with_right_and_phrase():
    for seed in range(30):
        r = random.Random(seed)
        p = to_dictated({"skill": "correction_phrase", "topic": "t",
                         "text": "Let us meet at the old library after lunch.",
                         "right": "the old library", "wrong": "the town hall"}, r)
        assert p.skill == "corrections" and p.output == "Let us meet at the old library after lunch."
        assert "the town hall" in p.input and check(p.input, p.output)


def test_correction_right_missing_returns_none():
    assert to_dictated({"skill": "correction_value", "topic": "t", "text": "Meet at 3.",
                        "right": "4", "wrong": "2"}, random.Random(1)) is None


def test_quote_without_marks_returns_none():
    assert to_dictated({"skill": "quote_mention", "topic": "t", "text": "No quotes here."}, random.Random(1)) is None


def test_plain_mix_of_same_and_fillers():
    r = random.Random(1)
    skills = [to_dictated({"skill": "plain", "topic": "t", "text": "Call me later, please."}, r).skill
              for _ in range(300)]
    share = skills.count("fillers") / len(skills)
    assert set(skills) == {"same", "fillers"} and 0.25 <= share <= 0.42


def test_build_deterministic_and_stats():
    rows = sample_raw_rows()
    s1: dict = {}
    a = build(rows, seed=7, stats=s1)
    b = build(rows, seed=7)
    assert a == b
    assert s1["train"] == len(a[0]) and s1["test"] == len(a[1])
    assert set(s1["kept"]) <= {"quotes", "lists", "corrections", "fillers", "same"}


def test_jsonl_round_trip(tmp_path):
    pairs = [Pair("a b", "a b", "same", "t"), Pair("x", '"x"', "quotes", "t", noisy=True, source="tts")]
    path = tmp_path / "p.jsonl"
    write_jsonl(pairs, path)
    with path.open("a", encoding="utf-8") as f:
        f.write('{"input": "q", "output": "q", "skill": "same", "topic": "t", "extra": 1}\n')
    assert read_jsonl(path) == pairs + [Pair("q", "q", "same", "t")]


def test_build_adds_fillers_to_some_formatting_inputs():
    train, test = build(sample_raw_rows() * 5, seed=3)
    noised = [p for p in train + test if p.skill in ("quotes", "lists", "corrections")]
    share = sum(any(w in FILLERS for w in words(p.input)) for p in noised) / len(noised)
    assert 0.2 <= share <= 0.4
