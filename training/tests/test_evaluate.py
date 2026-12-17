import json

from akouo_train.config import SHARED
from akouo_train.evaluate import make_exam, pasted, score, write_exam
from akouo_train.guard import check
from akouo_train.handwritten import load_handwritten
from akouo_train.build import read_jsonl
from akouo_train.pairs import Pair

TEST_PAIRS = [Pair(f"word{i} here", f"word{i} here", "same", "t") for i in range(50)]


class EchoFormatter:
    def format(self, text):
        return text


def test_pasted_falls_back_on_guard_fail():
    assert pasted("Can you send it?", "Could you send it?") == "Can you send it?"


def test_pasted_falls_back_on_none():
    assert pasted("Hi.", None) == "Hi."


def test_score_counts():
    r = score(EchoFormatter(), [Pair("a b", "a b", "same", "t"), Pair("type yes", 'type "yes"', "quotes", "t")])
    assert r["by_group"]["same"]["exact"] == 1.0
    assert r["by_group"]["quotes"]["under_edit"] == 1.0
    assert r["overall"]["over_edit"] == 0.0


def test_score_groups_noisy_tts():
    r = score(EchoFormatter(), [Pair("a", "a", "same", "t", noisy=True, source="tts")])
    assert "same noisy tts" in r["by_group"]


def test_exam_is_stable_and_frozen(tmp_path):
    assert make_exam(TEST_PAIRS, 10) == make_exam(TEST_PAIRS, 10)
    p = tmp_path / "exam.jsonl"
    write_exam(make_exam(TEST_PAIRS, 10), p)
    first = p.read_text()
    write_exam(make_exam(TEST_PAIRS, 5), p)
    assert p.read_text() == first and len(read_jsonl(p)) == 10


def test_handwritten_file_valid():
    cases = json.load(open(SHARED / "handwritten_cases.json"))
    assert len(cases) >= 60 and all(check(c["input"], c["expected"]) for c in cases)
    assert len(load_handwritten()) == len(cases)
