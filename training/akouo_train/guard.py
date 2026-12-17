"""Word-preservation guard: the contract every cleanup pair must pass.

Ported line-by-line to Swift; both implementations run shared/guard_cases.json.

check(inp, out) is true iff words(out) is a subsequence of words(inp) and every
maximal run of input words skipped by the alignment is either
  (a) only fillers,
  (b) only fillers and list-cue words, while `out` has list layout (a digit
      token counts as a list cue only right after "number" or "item" in the
      same run), or
  (c) a correction run: at most MAX_CORRECTION_WORDS words containing a
      correction cue, with at least one non-filler word before the first cue
      (the wrong span), ending in a cue (fillers aside), and followed by a
      kept word (the replacement).
The alignment is searched exhaustively, so check passes if any alignment
satisfies these rules.
"""

import re

from .config import CORRECTION_CUES, FILLERS, LIST_CUE_WORDS

MAX_CORRECTION_WORDS = 12
_NUMBERING_WORDS = frozenset({"number", "item"})

_MARKER = re.compile(r"^[ \t]*(?:\d+[.)]|[-*•])[ \t]+", re.MULTILINE)
_WORD = re.compile(r"[^\W_]+(?:'[^\W_]+)*")
_THINK = re.compile(r"</?think", re.IGNORECASE)
_CUES = sorted((tuple(c.split()) for c in CORRECTION_CUES), key=len, reverse=True)


def words(text: str) -> list[str]:
    text = text.replace("’", "'").replace("‘", "'")
    text = _MARKER.sub("", text)
    return _WORD.findall(text.lower())


def has_list_layout(text: str) -> bool:
    return _MARKER.search(text) is not None


def _is_list_run(run: list[str]) -> bool:
    """Only fillers, list-cue words, and digits right after "number"/"item"."""
    for idx, w in enumerate(run):
        if w in FILLERS or w in LIST_CUE_WORDS:
            continue
        if w.isdigit() and idx > 0 and run[idx - 1] in _NUMBERING_WORDS:
            continue
        return False
    return True


def _cue_spans(run: list[str]) -> list[tuple[int, int]]:
    """Non-overlapping (start, end) spans of correction cues, left to right."""
    spans, i = [], 0
    while i < len(run):
        for cue in _CUES:
            if tuple(run[i:i + len(cue)]) == cue:
                spans.append((i, i + len(cue)))
                i += len(cue)
                break
        else:
            i += 1
    return spans


def _is_correction(run: list[str]) -> bool:
    if len(run) > MAX_CORRECTION_WORDS:
        return False
    spans = _cue_spans(run)
    if not spans:
        return False
    wrong_span = run[:spans[0][0]]
    if all(w in FILLERS for w in wrong_span):
        return False
    end = len(run)
    while end > 0 and run[end - 1] in FILLERS:
        end -= 1
    return any(e == end for _, e in spans)


def check(inp: str, out: str) -> bool:
    if _THINK.search(out):
        return False
    a, b = words(inp), words(out)
    if not b:
        return all(w in FILLERS for w in a)
    layout = has_list_layout(out)
    n, m = len(a), len(b)

    # free[i][j]: a[:i] aligned to b[:j], next step may skip or match.
    # held[i][j]: a skipped run just ended at i; next step must match (or end),
    # so every skipped run is maximal and classified as a whole.
    free = [[False] * (m + 1) for _ in range(n + 1)]
    held = [[False] * (m + 1) for _ in range(n + 1)]
    free[0][0] = True
    for i in range(n + 1):
        for j in range(m + 1):
            if not (free[i][j] or held[i][j]):
                continue
            if i < n and j < m and a[i] == b[j]:
                free[i + 1][j + 1] = True
            if not free[i][j]:
                continue
            for k in range(i + 1, n + 1):
                run = a[i:k]
                only_droppable = (_is_list_run(run) if layout
                                  else all(w in FILLERS for w in run))
                stutter = j > 0 and all(w == b[j - 1] or w in FILLERS for w in run)
                if only_droppable or stutter or (k < n and j < m and _is_correction(run)):
                    held[k][j] = True
                elif len(run) >= MAX_CORRECTION_WORDS:
                    break
    return free[n][m] or held[n][m]
