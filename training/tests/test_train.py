import pytest

from akouo_train.config import SYSTEM_PROMPT
from akouo_train.export import write_manifest
from akouo_train.train import encode

transformers = pytest.importorskip("transformers")


@pytest.fixture(scope="module")
def tok():
    try:
        return transformers.AutoTokenizer.from_pretrained("Qwen/Qwen3-0.6B")
    except Exception:
        pytest.skip("Qwen3 tokenizer unavailable (offline)")


def test_encode_masks_prompt(tok):
    e = encode(tok, "hi there", "Hi there.")
    n = e["labels"].count(-100)
    assert n > 0 and all(l == -100 for l in e["labels"][:n])
    assert tok.decode([i for i, l in zip(e["input_ids"], e["labels"]) if l != -100]) == "Hi there.<|im_end|>"


def test_encode_prompt_matches_app_template(tok):
    e = encode(tok, "a", "A.")
    n = e["labels"].count(-100)
    assert tok.decode(e["input_ids"][:n]) == tok.apply_chat_template(
        [{"role": "system", "content": SYSTEM_PROMPT}, {"role": "user", "content": "a"}],
        tokenize=False, add_generation_prompt=True, enable_thinking=False)


def test_encode_truncates(tok):
    e = encode(tok, "word " * 1000, "x")
    assert len(e["input_ids"]) == 512 == len(e["labels"])


def test_manifest_fields(tmp_path):
    g = tmp_path / "m.gguf"
    g.write_bytes(b"abc")
    m = write_manifest(g, "v1", "Q8_0")
    assert set(m) == {"version", "prompt_version", "sha256", "quant", "base_model"}
    assert m["prompt_version"] == "p1" and (tmp_path / "manifest.json").exists()
