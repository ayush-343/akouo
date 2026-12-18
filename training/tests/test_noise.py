import random

from akouo_train.build import Pair
from akouo_train.guard import check, words
from akouo_train.noise import add_noise, noisy

SAMPLE_EDIT = Pair("Meet at two, no, make that three. Then we go home, okay, and rest a bit.",
                   "Meet at three. Then we go home, okay, and rest a bit.", "corrections", "t")
SAMPLE_PAIRS = [SAMPLE_EDIT, Pair("Well, see you then, Sam.", "Well, see you then, Sam.", "same", "t")]


def test_same_gets_identical_noise_both_sides():
    for seed in range(30):
        p = noisy(SAMPLE_PAIRS[1], random.Random(seed))
        assert p is None or p.input == p.output


def test_edit_noise_only_on_input():
    src = Pair("Type yes, no, or maybe.", 'Type "yes", "no", or "maybe".', "quotes", "t")
    seen = False
    for seed in range(30):
        p = noisy(src, random.Random(seed))
        assert p is None or (
            p.output in (src.output, src.output.rstrip("."))
            and p.input != src.input
            and p.noisy
            and check(p.input, p.output)
        )
        seen = seen or p is not None
    assert seen


def test_words_never_change():
    for seed in range(50):
        p = noisy(SAMPLE_EDIT, random.Random(seed))
        assert p is None or words(p.input) == words(SAMPLE_EDIT.input)


def test_add_noise_share():
    out = add_noise(SAMPLE_PAIRS * 100, share=0.5)
    assert 0.3 <= sum(p.noisy for p in out) / len(out) <= 0.5
