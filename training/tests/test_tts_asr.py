import json

import numpy as np

from akouo_train.build import Pair
from akouo_train.tts_asr import sample_for_tts, tts_asr


class FakeSpeaker:
    def speak(self, text, voice, speed):
        return np.zeros(10, dtype=np.float32)


class FakeRecognizer:
    def __init__(self, outs):
        self.outs, self.calls = list(outs), 0

    def transcribe(self, audio):
        self.calls += 1
        res, self.outs = self.outs[:len(audio)], self.outs[len(audio):]
        return res


def rows(path):
    return [json.loads(line) for line in path.read_text().splitlines()]


def test_edit_keeps_target_and_drops_mangled(tmp_path):
    pairs = [Pair("Meet at 2 actually 3", "Meet at 3.", "corrections", "t"),
             Pair("Meet at two", "Meet at 2.", "corrections", "t")]
    out = tmp_path / "o.jsonl"
    n = tts_asr(pairs, FakeSpeaker(), FakeRecognizer(["Meet at 2 actually 3", "Meat at two"]), out)
    r = rows(out)
    assert n == 1 and len(r) == 1
    assert r[0]["input"] == "Meet at 2 actually 3" and r[0]["output"] == "Meet at 3." and r[0]["source"] == "tts"


def test_same_uses_transcript_both_sides(tmp_path):
    out = tmp_path / "o.jsonl"
    tts_asr([Pair("See you then, Sam.", "See you then, Sam.", "same", "t")],
            FakeSpeaker(), FakeRecognizer(["see you then sam"]), out)
    r = rows(out)[0]
    assert r["input"] == r["output"] == "see you then sam"


def test_resume_skips_done_rows(tmp_path):
    pairs = [Pair("a b", "a b", "same", "t"), Pair("Meet at two", "Meet at 2.", "corrections", "t")]
    out = tmp_path / "o.jsonl"
    tts_asr(pairs, FakeSpeaker(), FakeRecognizer(["a b", "Meat at two"]), out)
    rec = FakeRecognizer([])
    assert tts_asr(pairs, FakeSpeaker(), rec, out) == 0
    assert rec.calls == 0 and len(rows(out)) == 1


def test_sample_half_same():
    mixed = [Pair(f"w{i}", f"w{i}", "same", "t") for i in range(200)]
    mixed += [Pair(f"x{i}", f"x{i}", s, "t") for i in range(60) for s in ("quotes", "lists", "fillers")]
    mixed += [Pair("n", "n", "same", "t", noisy=True)] * 50
    s = sample_for_tts(mixed, 100)
    assert len(s) == 100 and sum(p.skill == "same" for p in s) == 50 and not any(p.noisy for p in s)
    assert {p.skill for p in s} >= {"quotes", "lists", "fillers"}
