"""Unsloth-accelerated LoRA SFT (+ optional DPO) trainer for Akouo v3 (Qwen3-1.7B Pro & Qwen3-0.6B Fast).

Uses Unsloth's fused Triton kernels, sequence packing (`packing=True`), `adamw_8bit`,
and verified response-only loss masking after `<|im_start|>assistant\n<think>\n\n</think>\n\n`.
"""

import hashlib
import json
from pathlib import Path

from .build import read_jsonl
from .config import PROMPT_VERSION, SYSTEM_PROMPT

LORA_TARGETS = ["q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"]
INSTRUCTION_PART = "<|im_start|>user\n"
RESPONSE_PART = "<|im_start|>assistant\n<think>\n\n</think>\n\n"


def format_chat_text(inp: str, target: str) -> str:
    """Exact Qwen3 non-thinking ChatML string matching inference in QwenCleaner.swift."""
    return (
        f"<|im_start|>system\n{SYSTEM_PROMPT}<|im_end|>\n"
        f"{INSTRUCTION_PART}{inp}<|im_end|>\n"
        f"{RESPONSE_PART}{target}<|im_end|>"
    )


def verify_response_masking(sample: dict, tokenizer) -> None:
    """Pre-flight check ensuring prompt tokens are masked (-100) and response tokens are unmasked."""
    labels = sample["labels"]
    unmasked = [tid for tid in labels if tid != -100]
    if not unmasked:
        raise RuntimeError("Masking check failed: ALL labels are -100! Check RESPONSE_PART.")
    decoded = tokenizer.decode(unmasked, skip_special_tokens=False)
    if "<|im_start|>system" in decoded or "<think>" in decoded:
        raise RuntimeError(f"Masking check failed: prompt/think tokens leaked into loss: {decoded[:120]!r}")


def train_unsloth(
    train_path: Path,
    out_dir: Path,
    base: str = "Qwen/Qwen3-1.7B",
    version: str = "v3",
    quant_methods: tuple[str, ...] = ("q4_k_m", "q8_0"),
    lora_r: int = 32,
    epochs: int = 2,
    max_seq_length: int = 1024,
    packing: bool = True,
    seed: int = 1,
) -> Path:
    """Runs Unsloth LoRA SFT with packing + response-only masking and exports GGUF + manifest.json."""
    import torch
    from datasets import Dataset
    from trl import SFTConfig, SFTTrainer
    from unsloth import FastLanguageModel
    from unsloth.chat_templates import train_on_responses_only

    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    model, tokenizer = FastLanguageModel.from_pretrained(
        model_name=base,
        max_seq_length=max_seq_length,
        dtype=None,            # auto-selects bfloat16 on L4 / A100
        load_in_4bit=False,    # full bf16 LoRA for maximum formatting accuracy
    )
    model = FastLanguageModel.get_peft_model(
        model,
        r=lora_r,
        lora_alpha=lora_r * 2,
        lora_dropout=0.0,
        bias="none",
        target_modules=LORA_TARGETS,
        use_gradient_checkpointing="unsloth",
        random_state=seed,
    )

    pairs = read_jsonl(train_path)
    texts = [format_chat_text(p.input, p.output) for p in pairs]
    dataset = Dataset.from_dict({"text": texts})

    trainer = SFTTrainer(
        model=model,
        processing_class=tokenizer,
        train_dataset=dataset,
        args=SFTConfig(
            dataset_text_field="text",
            max_length=max_seq_length,
            packing=packing,
            per_device_train_batch_size=8,
            gradient_accumulation_steps=4,
            warmup_ratio=0.03,
            num_train_epochs=epochs,
            learning_rate=2e-4,
            lr_scheduler_type="cosine",
            optim="adamw_8bit",
            bf16=torch.cuda.is_bf16_supported(),
            fp16=not torch.cuda.is_bf16_supported(),
            logging_steps=25,
            save_steps=250,
            output_dir=str(out_dir / "checkpoints"),
            seed=seed,
            report_to=[],
        ),
    )

    trainer = train_on_responses_only(
        trainer,
        instruction_part=INSTRUCTION_PART,
        response_part=RESPONSE_PART,
    )
    verify_response_masking(trainer.train_dataset[0], tokenizer)
    trainer.train()

    gguf_root = out_dir / "gguf"
    gguf_root.mkdir(parents=True, exist_ok=True)

    for q in quant_methods:
        q_upper = q.upper()
        q_dir = gguf_root / q_upper
        q_dir.mkdir(parents=True, exist_ok=True)
        model.save_pretrained_gguf(str(q_dir), tokenizer, quantization_method=q)
        # Rename exported GGUF to Akouo's canonical naming convention and write manifest.json
        exported = sorted(q_dir.glob("*.gguf"))
        if exported:
            canonical = q_dir / f"akouo-cleanup-{version}-{q_upper}.gguf"
            if exported[0] != canonical:
                exported[0].rename(canonical)
            sha = hashlib.sha256(canonical.read_bytes()).hexdigest()
            manifest = {
                "version": version,
                "prompt_version": PROMPT_VERSION,
                "sha256": sha,
                "quant": q_upper,
                "base_model": base,
            }
            (q_dir / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    return gguf_root
