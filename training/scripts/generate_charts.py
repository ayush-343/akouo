#!/usr/bin/env python3
"""Generate clean, GitHub-friendly SVG benchmark charts in docs/images/."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "images"
OUT.mkdir(parents=True, exist_ok=True)

BG = "#0d1117"
CARD_BORDER = "#30363d"
GRID = "#21262d"
TEXT = "#e6edf3"
MUTED = "#8b949e"

C_V1 = "#58a6ff"     # Blue - v1 Fast
C_V2 = "#f85149"     # Red/coral - v2 Held
C_V3 = "#3fb950"     # Green - v3 Pro
C_SEM = "#a371f7"    # Purple - v3 Pro Semantic
C_BASE = "#8b949e"   # Slate - Filler baseline


def esc(s: str) -> str:
    return (
        s.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def render_grouped_bar_chart(
    filename: str,
    title: str,
    subtitle: str,
    categories: list[str],
    series: list[tuple[str, str, list[float | None]]],
    y_max: float,
    y_ticks: list[float],
    y_unit: str = "%",
    value_fmt: str = "{:.1f}%",
    width: int = 860,
    height: int = 420,
    footnote: str = "",
) -> None:
    ml, mr, mt, mb = 64, 28, 96, 72 if not footnote else 88
    pw = width - ml - mr
    ph = height - mt - mb

    lines: list[str] = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" role="img" aria-label="{esc(title)}">',
        "  <style>",
        '    text { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }',
        "  </style>",
        f'  <rect x="0.5" y="0.5" width="{width - 1}" height="{height - 1}" rx="12" fill="{BG}" stroke="{CARD_BORDER}" />',
        f'  <text x="{ml}" y="34" fill="{TEXT}" font-size="18" font-weight="600">{esc(title)}</text>',
        f'  <text x="{ml}" y="54" fill="{MUTED}" font-size="12.5">{esc(subtitle)}</text>',
    ]

    # Legend (top right / below subtitle)
    lx = ml
    ly = 74
    for label, color, _ in series:
        lines.append(f'  <rect x="{lx}" y="{ly - 9}" width="11" height="11" rx="2.5" fill="{color}" />')
        lines.append(f'  <text x="{lx + 16}" y="{ly}" fill="{TEXT}" font-size="12">{esc(label)}</text>')
        lx += 24 + len(label) * 7.0

    # Gridlines & Y labels
    for tick in y_ticks:
        y = mt + ph - (tick / y_max) * ph
        lines.append(f'  <line x1="{ml}" y1="{y:.1f}" x2="{width - mr}" y2="{y:.1f}" stroke="{GRID}" stroke-width="1" />')
        tick_lbl = f"{int(tick)}{y_unit}" if tick == int(tick) else f"{tick}{y_unit}"
        lines.append(f'  <text x="{ml - 10}" y="{y + 4:.1f}" fill="{MUTED}" font-size="11.5" text-anchor="end">{esc(tick_lbl)}</text>')

    # Baseline axis
    lines.append(f'  <line x1="{ml}" y1="{mt + ph}" x2="{width - mr}" y2="{mt + ph}" stroke="{CARD_BORDER}" stroke-width="1.2" />')

    # Grouped bars
    n_cat = len(categories)
    n_ser = len(series)
    group_w = pw / n_cat
    inner_pad = min(22, group_w * 0.16)
    usable_w = group_w - 2 * inner_pad
    bar_gap = 6
    bar_w = max(14, (usable_w - bar_gap * (n_ser - 1)) / n_ser)
    total_bars_w = bar_w * n_ser + bar_gap * (n_ser - 1)

    for ci, cat in enumerate(categories):
        gx = ml + ci * group_w + (group_w - total_bars_w) / 2
        for si, (_, color, vals) in enumerate(series):
            val = vals[ci]
            if val is None:
                continue
            bh = max(2.0, (val / y_max) * ph) if val > 0 else 2.0
            bx = gx + si * (bar_w + bar_gap)
            by = mt + ph - bh
            lines.append(f'  <rect x="{bx:.1f}" y="{by:.1f}" width="{bar_w:.1f}" height="{bh:.1f}" rx="4" fill="{color}" />')
            lbl = value_fmt.format(val)
            lines.append(
                f'  <text x="{bx + bar_w / 2:.1f}" y="{by - 6:.1f}" fill="{TEXT}" font-size="11" font-weight="600" text-anchor="middle">{esc(lbl)}</text>'
            )

        # Category label (supports \n two-line)
        cx = ml + (ci + 0.5) * group_w
        parts = cat.split("\n")
        for pi, part in enumerate(parts):
            lines.append(
                f'  <text x="{cx:.1f}" y="{mt + ph + 20 + pi * 15}" fill="{TEXT if pi == 0 else MUTED}" font-size="{12 if pi == 0 else 11}" font-weight="{500 if pi == 0 else 400}" text-anchor="middle">{esc(part)}</text>'
            )

    if footnote:
        lines.append(f'  <text x="{ml}" y="{height - 14}" fill="{MUTED}" font-size="11">{esc(footnote)}</text>')

    lines.append("</svg>")
    (OUT / filename).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Wrote {OUT / filename}")


def main() -> None:
    # 1. v1 vs v2 vs v3 Pro overall comparison
    render_grouped_bar_chart(
        filename="v1-v2-v3-overall.svg",
        title="Akouo Cleanup Models: v1 vs v2 (Held) vs v3 Pro",
        subtitle="Apple M3 Metal benchmarks · Handwritten OOD stress set (n = 71) & Frozen Exam (n = 500)",
        categories=[
            "Handwritten Exact\n(n = 71, strict)",
            "Handwritten Guard\n(ship gate >= 98.5%)",
            "No Over-Edit\n(100% - over-edit)",
            "Frozen Exam Exact\n(n = 500)",
        ],
        series=[
            ("v1 Fast (0.6B Q8_0)", C_V1, [54.9, 98.6, 96.9, 92.4]),
            ("v2 Held (0.6B Q8_0)", C_V2, [42.3, 95.8, 93.8, 92.4]),
            ("v3 Pro (1.7B Q4_K_M)", C_V3, [74.7, 98.6, 100.0, 91.6]),
            ("v3 Pro Semantic (Colab)", C_SEM, [93.0, 100.0, 100.0, 96.4]),
        ],
        y_max=108,
        y_ticks=[0, 20, 40, 60, 80, 100],
        footnote="Sources: training/reports/v1-mac.json, v2-mac.json, v3-pro-mac.json, v3-pro.json · v2 was held after failing the 98.5% Mac guard gate.",
    )

    # 2. v1 vs v3 Pro skill breakdown on handwritten OOD set
    render_grouped_bar_chart(
        filename="v1-vs-v3-skills.svg",
        title="v1 Fast (0.6B) vs v3 Pro (1.7B): Handwritten Accuracy by Skill",
        subtitle="Out-of-distribution handwritten stress set (n = 71) · Apple M3 strict exact & v3 Pro semantic exact",
        categories=[
            "Same (No-Op)\n(n = 32)",
            "Fillers\n(n = 8)",
            "Corrections\n(n = 11)",
            "Quotes\n(n = 9)",
            "Lists\n(n = 11)",
            "Overall\n(n = 71)",
        ],
        series=[
            ("v1 Fast (0.6B, Mac strict)", C_V1, [96.9, 25.0, 45.5, 11.1, 0.0, 54.9]),
            ("v3 Pro (1.7B, Mac strict)", C_V3, [100.0, 100.0, 90.9, 33.3, 0.0, 74.7]),
            ("v3 Pro (1.7B, Colab semantic)", C_SEM, [100.0, 100.0, 100.0, 55.6, 90.9, 93.0]),
        ],
        y_max=108,
        y_ticks=[0, 20, 40, 60, 80, 100],
        footnote="Note: Lists score 0% strict exact due to valid bullet/numbering formatting variants, but v3 Pro achieves 90.9% semantic exact & 100% guard pass.",
    )

    # 3. End-to-End Audio Latency on Apple M3
    render_grouped_bar_chart(
        filename="e2e-latency-m3.svg",
        title="End-to-End Audio Latency on Apple M3 (Lower Is Faster)",
        subtitle="20 real audio fixtures · Parakeet TDT 0.6B v2 + 3-Way Cleanup Gate + Local Qwen3 GGUF",
        categories=[
            "End-to-End p50\n(median dictation)",
            "End-to-End p95\n(complex formatting)",
            "LLM-Only p50\n(handwritten, n = 71)",
        ],
        series=[
            ("Filler-Only Baseline", C_BASE, [55.5, 58.2, None]),
            ("v1 Fast (0.6B Q8_0, 610 MB)", C_V1, [54.0, 185.0, 105.8]),
            ("v3 Pro (1.7B Q4_K_M, 1.0 GB)", C_V3, [54.1, 336.6, 432.3]),
        ],
        y_max=480,
        y_ticks=[0, 100, 200, 300, 400],
        y_unit=" ms",
        value_fmt="{:.1f} ms",
        footnote="3-Way Cleanup Gate skips the LLM on clean & filler-only speech, keeping median E2E latency at ~54 ms for both Fast (0.6B) and Pro (1.7B).",
    )


if __name__ == "__main__":
    main()
