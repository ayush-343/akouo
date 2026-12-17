"""Merged HF model -> GGUF (f16 -> Q8_0 / Q4_K_M) plus manifest.json."""

import hashlib
import json
import subprocess
import sys
from pathlib import Path

from .config import PROMPT_VERSION

BASE_MODEL = "Qwen/Qwen3-0.6B"
QUANTS = ("Q8_0", "Q4_K_M")


def write_manifest(gguf_path: Path, version: str, quant: str) -> dict:
    gguf_path = Path(gguf_path)
    sha = hashlib.sha256()
    with gguf_path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            sha.update(chunk)
    m = {"version": version, "prompt_version": PROMPT_VERSION, "sha256": sha.hexdigest(),
         "quant": quant, "base_model": BASE_MODEL}
    (gguf_path.parent / "manifest.json").write_text(json.dumps(m, indent=2), encoding="utf-8")
    return m


def _fix_tokenizer_config(merged: Path) -> None:
    """transformers 5 saves extra_special_tokens as a list; the 4.x that llama.cpp's converter uses wants a dict."""
    p = merged / "tokenizer_config.json"
    cfg = json.loads(p.read_text())
    if isinstance(cfg.get("extra_special_tokens"), list):
        cfg["extra_special_tokens"] = {}
        p.write_text(json.dumps(cfg, indent=2))


def export(merged: Path, out_dir: Path, llama_cpp: Path, version: str) -> list[Path]:
    out_dir, llama_cpp = Path(out_dir), Path(llama_cpp)
    out_dir.mkdir(parents=True, exist_ok=True)
    f16 = out_dir / "model-f16.gguf"
    _fix_tokenizer_config(merged)
    subprocess.run([sys.executable, str(llama_cpp / "convert_hf_to_gguf.py"), str(merged),
                    "--outtype", "f16", "--outfile", str(f16)], check=True)
    paths = []
    for quant in QUANTS:
        d = out_dir / quant
        d.mkdir(exist_ok=True)
        out = d / f"akouo-cleanup-{version}-{quant}.gguf"
        subprocess.run([str(llama_cpp / "build" / "bin" / "llama-quantize"), str(f16), str(out), quant],
                       check=True)
        write_manifest(out, version, quant)
        paths.append(out)
    return paths
