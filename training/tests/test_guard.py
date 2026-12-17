import json

from akouo_train.config import SHARED
from akouo_train.guard import check, words


def test_unchanged_ok(): assert check("Send it to Sam.", "Send it to Sam.")
def test_quotes_ok(): assert check("Type yes in the box.", 'Type "yes" in the box.')
def test_filler_removed_ok(): assert check("Um, I think, uh, Tuesday.", "I think Tuesday.")
def test_correction_ok(): assert check("Meet at 2, actually 3.", "Meet at 3.")
def test_list_cues_ok(): assert check("Buy milk, eggs and bread.", "Buy:\n- milk\n- eggs\n- bread")
def test_reworded_rejected(): assert not check("Can you send it?", "Could you send it?")
def test_inserted_word_rejected(): assert not check("Send it.", "Please send it.")
def test_non_filler_dropped_rejected(): assert not check("I really like it.", "I like it.")
def test_think_rejected(): assert not check("Hi.", "<think></think>Hi.")
def test_preamble_rejected(): assert not check("Hi there.", "Here is the formatted text: Hi there.")


def test_cases_file():
    cases = json.load(open(SHARED / "guard_cases.json", encoding="utf-8"))
    assert len(cases) >= 40
    for c in cases:
        assert check(c["input"], c["output"]) == c["ok"], c["why"]


def test_words_normalises_case_apostrophes_and_markers():
    assert words("Don’t stop") == ["don't", "stop"]
    assert words("1. milk\n2) eggs\n- tea\n* jam\n• rice") == ["milk", "eggs", "tea", "jam", "rice"]
    assert words("It's 2-3 o'clock.") == ["it's", "2", "3", "o'clock"]
    assert words("'yes'") == ["yes"]
