"""
LegalLink — QLoRA fine-tuning for Qwen 2.5-3B on Bangla legal triage.

Designed for Kaggle 2x T4 GPUs (16GB VRAM each) using:
  - transformers, peft, bitsandbytes (4-bit NF4)
  - trl (SFTTrainer), accelerate

Base model: Qwen/Qwen2.5-3B-Instruct
Output: adapter weights + tokenizer saved to /kaggle/working/qwen2.5-3b-bangla-legal
Optionally pushes to Hugging Face Hub via HF_TOKEN.

Usage on Kaggle:
  python train_qwen25_3b_qlora.py
"""

import os
import json
import torch
from datasets import Dataset
from transformers import (
    AutoModelForCausalLM,
    AutoTokenizer,
    BitsAndBytesConfig,
    TrainingArguments,
    TrainerCallback,
)
from peft import LoraConfig, get_peft_model, prepare_model_for_kbit_training
from trl import SFTTrainer

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
BASE_MODEL = os.getenv("BASE_MODEL", "Qwen/Qwen2.5-3B-Instruct")
DATA_PATH = os.getenv("DATA_PATH", "/kaggle/input/legallink-triage-train/triage_train.jsonl")
OUTPUT_DIR = os.getenv("OUTPUT_DIR", "/kaggle/working/qwen2.5-3b-bangla-legal")
HF_TOKEN = os.getenv("HF_TOKEN", None)
PUSH_TO_HUB = os.getenv("PUSH_TO_HUB", "false").lower() == "true"
HUB_REPO_ID = os.getenv("HUB_REPO_ID", "legallink/qwen2.5-3b-bangla-legal")

MAX_SEQ_LENGTH = int(os.getenv("MAX_SEQ_LENGTH", "1024"))
NUM_EPOCHS = int(os.getenv("NUM_EPOCHS", "3"))
BATCH_SIZE = int(os.getenv("BATCH_SIZE", "2"))
GRAD_ACCUM = int(os.getenv("GRAD_ACCUM", "8"))
LEARNING_RATE = float(os.getenv("LEARNING_RATE", "2e-4"))
WARMUP_STEPS = int(os.getenv("WARMUP_STEPS", "10"))
LOGGING_STEPS = int(os.getenv("LOGGING_STEPS", "5"))
SAVE_STEPS = int(os.getenv("SAVE_STEPS", "50"))

# LoRA hyperparameters (QLoRA 4-bit NF4)
LORA_R = int(os.getenv("LORA_R", "16"))
LORA_ALPHA = int(os.getenv("LORA_ALPHA", "32"))
LORA_DROPOUT = float(os.getenv("LORA_DROPOUT", "0.05"))


def load_jsonl(path: str) -> list[dict]:
    records = []
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                records.append(json.loads(line))
    return records


def format_example(record: dict) -> str:
    """Flatten messages into a single training string with chat template."""
    messages = record["messages"]
    parts = []
    for m in messages:
        role = m["role"]
        content = m["content"]
        if role == "system":
            parts.append(f"system\n{content}")
        elif role == "user":
            parts.append(f"user\n{content}")
        elif role == "assistant":
            parts.append(f"assistant\n{content}")
    return "\n".join(parts)


def main():
    print(f"Loading dataset from {DATA_PATH}")
    raw = load_jsonl(DATA_PATH)
    print(f"Loaded {len(raw)} training examples")

    # Format as text dataset for SFTTrainer
    texts = [format_example(r) for r in raw]
    dataset = Dataset.from_list([{"text": t} for t in texts])

    # ------------------------------------------------------------------
    # Tokenizer
    # ------------------------------------------------------------------
    print(f"Loading tokenizer: {BASE_MODEL}")
    tokenizer = AutoTokenizer.from_pretrained(BASE_MODEL, trust_remote_code=True)
    tokenizer.pad_token = tokenizer.eos_token
    tokenizer.padding_side = "right"

    # ------------------------------------------------------------------
    # Base model (4-bit NF4 quantization)
    # ------------------------------------------------------------------
    print(f"Loading base model: {BASE_MODEL}")
    bnb_config = BitsAndBytesConfig(
        load_in_4bit=True,
        bnb_4bit_compute_dtype=torch.float16,
        bnb_4bit_use_double_quant=True,
        bnb_4bit_quant_type="nf4",
    )

    model = AutoModelForCausalLM.from_pretrained(
        BASE_MODEL,
        quantization_config=bnb_config,
        device_map="auto",
        trust_remote_code=True,
    )

    model = prepare_model_for_kbit_training(model)

    # ------------------------------------------------------------------
    # LoRA config
    # ------------------------------------------------------------------
    lora_config = LoraConfig(
        r=LORA_R,
        lora_alpha=LORA_ALPHA,
        lora_dropout=LORA_DROPOUT,
        bias="none",
        task_type="CAUSAL_LM",
        target_modules=["q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj"],
    )

    model = get_peft_model(model, lora_config)
    model.print_trainable_parameters()

    # ------------------------------------------------------------------
    # Training arguments
    # ------------------------------------------------------------------
    training_args = TrainingArguments(
        output_dir=OUTPUT_DIR,
        per_device_train_batch_size=BATCH_SIZE,
        gradient_accumulation_steps=GRAD_ACCUM,
        num_train_epochs=NUM_EPOCHS,
        learning_rate=LEARNING_RATE,
        warmup_steps=WARMUP_STEPS,
        logging_steps=LOGGING_STEPS,
        save_steps=SAVE_STEPS,
        save_total_limit=2,
        fp16=True,
        bf16=False,
        optim="paged_adamw_32bit",
        lr_scheduler_type="cosine",
        report_to="none",
        remove_unused_columns=False,
        push_to_hub=PUSH_TO_HUB,
        hub_model_id=HUB_REPO_ID if PUSH_TO_HUB else None,
        hub_token=HF_TOKEN if PUSH_TO_HUB else None,
    )

    # ------------------------------------------------------------------
    # Trainer
    # ------------------------------------------------------------------
    trainer = SFTTrainer(
        model=model,
        train_dataset=dataset,
        args=training_args,
        tokenizer=tokenizer,
        max_seq_length=MAX_SEQ_LENGTH,
        packing=False,
        dataset_text_field="text",
    )

    print("Starting training...")
    trainer.train()

    # ------------------------------------------------------------------
    # Save adapter + tokenizer
    # ------------------------------------------------------------------
    print(f"Saving adapter to {OUTPUT_DIR}")
    trainer.model.save_pretrained(OUTPUT_DIR)
    tokenizer.save_pretrained(OUTPUT_DIR)

    if PUSH_TO_HUB and HF_TOKEN:
        print(f"Pushing to Hugging Face Hub: {HUB_REPO_ID}")
        trainer.model.push_to_hub(HUB_REPO_ID, token=HF_TOKEN)
        tokenizer.push_to_hub(HUB_REPO_ID, token=HF_TOKEN)

    print("Training complete.")


if __name__ == "__main__":
    main()
