import json
from types import SimpleNamespace

from akouo_train.generate import generate
from akouo_train.skills import SKILL_PROMPTS, parse_reply
from akouo_train.topics import TEST_TOPICS, TRAIN_TOPICS


def test_topics_disjoint():
    assert not set(TRAIN_TOPICS) & set(TEST_TOPICS)
    assert len(TEST_TOPICS) == 8 and len(TRAIN_TOPICS) >= 60
    assert len(set(TRAIN_TOPICS)) == len(TRAIN_TOPICS)
    for t in ["a wedding", "car maintenance", "a sales call", "spreadsheet formulas",
              "a pet at the vet", "a research paper", "a dentist visit", "a camping trip"]:
        assert t in TEST_TOPICS


def test_templates_format():
    assert set(SKILL_PROMPTS) == {
        "quote_mention", "quote_direct", "quote_direct_negative", "quote_names_negative",
        "list_options", "list_steps", "list_short_numbered",
        "correction_value", "correction_phrase", "plain",
        "cue_words_negative", "cue_words_hard_negative",
    }
    for p in SKILL_PROMPTS.values():
        assert "a wedding" in p.template.format(n=10, topic="a wedding")


def test_parse_lines_strips_numbering_and_quotes():
    plain = SKILL_PROMPTS["plain"]
    assert parse_reply(plain, '1. "Call me at noon."\n2. Sure thing.') == [{"text": "Call me at noon."}, {"text": "Sure thing."}]
    assert parse_reply(plain, "- a\n* b\n• c\n3) d\n\n") == [{"text": t} for t in "abcd"]


def test_parse_keeps_inner_quotes_and_converts_curly():
    q = SKILL_PROMPTS["quote_mention"]
    assert parse_reply(q, '"Yes" means go, type "no" to stop.') == [{"text": '"Yes" means go, type "no" to stop.'}]
    assert parse_reply(q, "\u201cReply with stop now.\u201d") == [{"text": "Reply with stop now."}]
    assert parse_reply(q, "Reply with \u201cstop\u201d now.") == [{"text": 'Reply with "stop" now.'}]
    assert parse_reply(q, "It’s fine.") == [{"text": "It's fine."}]


def test_parse_json_skips_bad_lines():
    p = SKILL_PROMPTS["list_options"]
    assert len(parse_reply(p, '{"before": "Pick", "options": ["a","b"], "after": ""}\nnot json')) == 1
    assert parse_reply(p, '{"before": "Pick", "options": "a", "after": ""}') == []
    assert parse_reply(p, '{"before": "Pick", "options": ["a","b"]}') == []
    assert parse_reply(p, '[1, 2]') == []


def test_parse_corrections_validate_right_in_text():
    v = SKILL_PROMPTS["correction_value"]
    good = '{"text": "Meet on Friday.", "right": "Friday", "wrong": "Monday"}'
    bad = '{"text": "Meet on Friday.", "right": "Sunday", "wrong": "Monday"}'
    assert parse_reply(v, good + "\n" + bad) == [{"text": "Meet on Friday.", "right": "Friday", "wrong": "Monday"}]
    ph = SKILL_PROMPTS["correction_phrase"]
    long = '{"text": "Go to the big old red barn now.", "right": "the big old red barn", "wrong": "x"}'
    assert parse_reply(ph, long) == []


class FakeClient:
    def __init__(self):
        self.calls = []
        self.chat = SimpleNamespace(completions=SimpleNamespace(create=self._create))

    def _create(self, **kw):
        self.calls.append(kw)
        reply = ('{"before": "Pick", "options": ["a","b","c"], "steps": ["x","y"], "after": ""}\n'
                 '{"text": "Meet on Friday.", "right": "Friday", "wrong": "Monday"}\n'
                 f"A line about it. {len(self.calls)}")
        return SimpleNamespace(choices=[SimpleNamespace(message=SimpleNamespace(content=reply))])


def _rows(p):
    return [json.loads(l) for l in p.read_text().splitlines()]


def test_generate_resumes(tmp_path):
    out, c = tmp_path / "raw.jsonl", FakeClient()
    n = generate(c, "m", out, per_call=2, calls_per_pair=2)
    assert n > 0 and len(_rows(out)) == n and len(c.calls) == len(SKILL_PROMPTS) * (len(TRAIN_TOPICS) + 8) * 2
    first = len(c.calls)
    assert generate(c, "m", out, per_call=2, calls_per_pair=2) == 0
    assert len(c.calls) == first and len(_rows(out)) == n
    # raising calls_per_pair only runs the new call index
    generate(c, "m", out, per_call=2, calls_per_pair=3)
    assert len(c.calls) == first + len(SKILL_PROMPTS) * (len(TRAIN_TOPICS) + 8)
    assert {r["call"] for r in _rows(out)} == {0, 1, 2}


def test_generate_done_set_skips(tmp_path):
    c = FakeClient()
    out = tmp_path / "raw.jsonl"
    full = len(SKILL_PROMPTS) * (len(TRAIN_TOPICS) + 8)
    generate(c, "m", out, done={"plain|a wedding|0"})
    assert len(c.calls) == full - 1


def test_generate_disables_thinking_and_seeds(tmp_path):
    c = FakeClient()
    generate(c, "m", tmp_path / "raw.jsonl")
    assert all(k["extra_body"]["chat_template_kwargs"]["enable_thinking"] is False for k in c.calls)
    assert all(k["temperature"] == 0.9 and k["model"] == "m" for k in c.calls)
    seeds = sorted(k["seed"] for k in c.calls)
    assert len(set(seeds)) > len(seeds) * 0.99
    c2 = FakeClient()
    generate(c2, "m", tmp_path / "raw2.jsonl")
    assert sorted(k["seed"] for k in c2.calls) == seeds


def test_generate_row_shapes(tmp_path):
    out = tmp_path / "raw.jsonl"
    generate(FakeClient(), "m", out)
    rows = _rows(out)
    assert all({"skill", "topic", "call"} <= r.keys() for r in rows)
    assert any(r["skill"] == "list_steps" and "steps" in r for r in rows)


def test_parse_drops_commentary_and_stray_quotes():
    plain = SKILL_PROMPTS["plain"]
    assert parse_reply(plain, 'Here are 10 sentences:\nCall me.\nHe said "hi" to me.') == [{"text": "Call me."}]
    assert parse_reply(SKILL_PROMPTS["quote_mention"], 'Type "yes" now.') == [{"text": 'Type "yes" now.'}]


def test_generate_resume_survives_partial_line(tmp_path):
    out, c = tmp_path / "raw.jsonl", FakeClient()
    generate(c, "m", out)
    n = len(_rows(out))
    with out.open("a") as f:
        f.write('{"skill": "plain", "top')  # interrupted write, no newline
    c2 = FakeClient()
    assert generate(c2, "m", out, calls_per_pair=2) > 0
    good = [json.loads(l) for l in out.read_text().splitlines() if l.endswith("}")]
    assert len(good) > n and {r["call"] for r in good} == {0, 1}
    assert len(c2.calls) == len(SKILL_PROMPTS) * (len(TRAIN_TOPICS) + 8)  # only call index 1


def test_zero_row_reply_writes_nothing_and_is_retried(tmp_path):
    out, c = tmp_path / "raw.jsonl", FakeClient()
    orig, bad = c._create, []

    def create(**kw):
        if "JSON" in kw["messages"][0]["content"]:
            bad.append(1)
            return SimpleNamespace(choices=[SimpleNamespace(message=SimpleNamespace(content="not json"))])
        return orig(**kw)

    c.chat.completions.create = create
    generate(c, "m", out)
    assert not any(r["skill"] in ("list_options", "list_steps", "correction_value", "correction_phrase") for r in _rows(out))
    json_skills = sum(p.output == "json" for p in SKILL_PROMPTS.values())
    assert len(bad) == json_skills * (len(TRAIN_TOPICS) + 8)
    bad.clear()
    generate(c, "m", out)
    json_skills = sum(p.output == "json" for p in SKILL_PROMPTS.values())
    assert len(bad) == json_skills * (len(TRAIN_TOPICS) + 8)
