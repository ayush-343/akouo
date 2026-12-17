"""Kokoro TTS -> Parakeet ASR: realistic transcripts of clean inputs. Audio is never saved."""

import json
import random
from dataclasses import asdict, replace
from pathlib import Path
from typing import TYPE_CHECKING, Protocol

from .build import Pair
from .guard import check

if TYPE_CHECKING:
    import numpy as np

SPEEDS = (0.9, 1.0, 1.0, 1.1, 1.2)


class Speaker(Protocol):
    def speak(self, text: str, voice: str, speed: float) -> "np.ndarray": ...   # 16 kHz mono float32


class Recognizer(Protocol):
    def transcribe(self, audio: "list[np.ndarray]") -> list[str]: ...


class KokoroSpeaker:
    VOICES = ("af_heart", "af_bella", "am_michael", "am_fenrir",
              "bf_emma", "bf_isabella", "bm_george", "bm_fable")

    def __init__(self) -> None:
        from kokoro import KPipeline
        self._pipes = {"a": KPipeline(lang_code="a"), "b": KPipeline(lang_code="b")}

    def speak(self, text: str, voice: str, speed: float) -> "np.ndarray":
        import numpy as np
        from scipy.signal import resample_poly
        chunks = [np.asarray(a, dtype=np.float32) for _, _, a in self._pipes[voice[0]](text, voice=voice, speed=speed)]
        audio = np.concatenate(chunks) if chunks else np.zeros(1600, dtype=np.float32)
        return resample_poly(audio, 2, 3).astype(np.float32)   # 24 kHz -> 16 kHz


class ParakeetRecognizer:
    def __init__(self) -> None:
        import nemo.collections.asr as nemo_asr
        self._model = nemo_asr.models.ASRModel.from_pretrained("nvidia/parakeet-tdt-0.6b-v2")

    def transcribe(self, audio: "list[np.ndarray]") -> list[str]:
        out = self._model.transcribe(audio, batch_size=32)
        out = out[0] if isinstance(out, tuple) else out
        return [getattr(h, "text", h) for h in out]


def sample_for_tts(pairs: list[Pair], n: int, seed: int = 1) -> list[Pair]:
    """n clean pairs: half edits (spread over skills), half `same`."""
    rng = random.Random(seed)
    same = [p for p in pairs if not p.noisy and p.skill == "same"]
    by_skill: dict[str, list[Pair]] = {}
    for p in pairs:
        if not p.noisy and p.skill != "same":
            by_skill.setdefault(p.skill, []).append(p)
    for pool in (same, *by_skill.values()):
        rng.shuffle(pool)
    n_same, n_edit = n // 2, n - n // 2
    edits: list[Pair] = []
    pools = [list(v) for _, v in sorted(by_skill.items())]
    while len(edits) < n_edit and any(pools):          # round-robin across skills
        for pool in pools:
            if pool and len(edits) < n_edit:
                edits.append(pool.pop())
    out = same[:n_same] + edits
    rng.shuffle(out)
    return out


def tts_asr(pairs: list[Pair], speaker: Speaker, recognizer: Recognizer,
            out_path: Path, seed: int = 1, batch: int = 64) -> int:
    """Speak and re-transcribe `pairs`; append kept rows to out_path. Returns rows written.

    Processed indices (kept or dropped) go to `<out_path>.done`, so reruns skip them.
    """
    out_path = Path(out_path)
    done_path = Path(str(out_path) + ".done")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    done = set(map(int, done_path.read_text().split())) if done_path.exists() else set()
    rng = random.Random(seed)
    written = 0
    todo = [i for i in range(len(pairs))]
    # Draw voice/speed for every index so results don't depend on what was already done.
    choices = {i: (rng.choice(KokoroSpeaker.VOICES), rng.choice(SPEEDS)) for i in todo}
    todo = [i for i in todo if i not in done]
    for s in range(0, len(todo), batch):
        idx = todo[s:s + batch]
        audio = [speaker.speak(pairs[i].input, *choices[i]) for i in idx]
        transcripts = recognizer.transcribe(audio)
        rows = []
        for i, t in zip(idx, transcripts):
            p, t = pairs[i], t.strip()
            if not t:
                continue
            if p.skill == "same":
                rows.append(replace(p, input=t, output=t, source="tts"))
            elif check(t, p.output):
                rows.append(replace(p, input=t, source="tts"))
        with out_path.open("a", encoding="utf-8") as f:
            for r in rows:
                f.write(json.dumps(asdict(r), ensure_ascii=False) + "\n")
        with done_path.open("a") as f:
            f.writelines(f"{i}\n" for i in idx)
        written += len(rows)
    return written


if __name__ == "__main__":  # Colab 03: runs under a Python 3.12 venv (kokoro needs < 3.13)
    import sys
    from .build import read_jsonl
    from .run import mark_done, stage_done
    run = Path(sys.argv[1])
    if not stage_done(run, "tts_asr"):
        speaker, rec = KokoroSpeaker(), ParakeetRecognizer()
        for split, n in (("train", 6000), ("test", 600)):
            pairs = sample_for_tts(read_jsonl(run / f"pairs_{split}.jsonl"), n)
            print(split, tts_asr(pairs, speaker, rec, run / f"asr_{split}.jsonl"), flush=True)
        mark_done(run, "tts_asr")
    print("TTS_ASR DONE")
