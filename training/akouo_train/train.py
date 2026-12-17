"""LoRA fine-tune of Qwen3-0.6B on cleanup pairs; loss on the answer only."""

from pathlib import Path

from .build import read_jsonl
from .config import SYSTEM_PROMPT

LORA_TARGETS = ["q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"]


def _prompt(tok, inp: str) -> str:
    return tok.apply_chat_template(
        [{"role": "system", "content": SYSTEM_PROMPT}, {"role": "user", "content": inp}],
        tokenize=False, add_generation_prompt=True, enable_thinking=False)


def encode(tok, inp: str, target: str, max_len: int = 512) -> dict:
    p = tok(_prompt(tok, inp), add_special_tokens=False)["input_ids"]
    t = tok(target + "<|im_end|>", add_special_tokens=False)["input_ids"]
    return {"input_ids": (p + t)[:max_len], "labels": ([-100] * len(p) + t)[:max_len]}


def train(train_path: Path, out_dir: Path, base: str = "Qwen/Qwen3-0.6B", seed: int = 1) -> Path:
    import torch
    from peft import LoraConfig, get_peft_model
    from transformers import (AutoModelForCausalLM, AutoTokenizer, DataCollatorForSeq2Seq,
                              Trainer, TrainingArguments)

    out_dir = Path(out_dir)
    tok = AutoTokenizer.from_pretrained(base)
    rows = [encode(tok, p.input, p.output, 10**9) for p in read_jsonl(train_path)]
    kept = [r for r in rows if len(r["input_ids"]) <= 512]
    print(f"dropped {len(rows) - len(kept)} examples longer than 512 tokens")

    model = AutoModelForCausalLM.from_pretrained(base, torch_dtype=torch.bfloat16)
    model = get_peft_model(model, LoraConfig(
        r=16, lora_alpha=32, lora_dropout=0.05, target_modules=LORA_TARGETS, task_type="CAUSAL_LM"))
    ckpts = out_dir / "checkpoints"
    args = TrainingArguments(
        output_dir=str(ckpts), per_device_train_batch_size=32, gradient_accumulation_steps=2,
        learning_rate=2e-4, lr_scheduler_type="cosine", num_train_epochs=2, bf16=torch.cuda.is_bf16_supported(), fp16=not torch.cuda.is_bf16_supported(),
        save_steps=500, logging_steps=50, seed=seed, report_to=[])
    trainer = Trainer(model=model, args=args, train_dataset=kept,
                      data_collator=DataCollatorForSeq2Seq(tok, label_pad_token_id=-100))
    resume = ckpts.exists() and any(ckpts.glob("checkpoint-*"))
    trainer.train(resume_from_checkpoint=True if resume else None)

    merged = out_dir / "merged"
    trainer.model.merge_and_unload().save_pretrained(merged)
    tok.save_pretrained(merged)
    return merged
