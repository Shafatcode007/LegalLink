"""Local AI server (AI_PROVIDER=local).

Speaks the OpenAI-compatible /v1/chat/completions shape on localhost:8080 so
the Worker can target it exactly like router.huggingface.co.

Supports:
  - Mock mode (no transformers installed): fixed triage/summary JSON
  - Real mode: Qwen/Qwen2.5-3B-Instruct (4-bit NF4 quantized) + optional LoRA
    adapter via LORA_ADAPTER_PATH env var

Endpoints:
  GET  /health
  GET  /v1/models
  POST /v1/chat/completions

Usage:
    python ai/local_server/hf_server.py [--port 8080]
"""

import argparse
import json
import os
import re
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

MODEL_ID = os.getenv("MODEL_ID", "Qwen/Qwen2.5-3B-Instruct")
LORA_ADAPTER_PATH = os.getenv("LORA_ADAPTER_PATH", "./models/qwen2.5-3b-bangla-legal")

# Mirrors checklist_templates in db/seed.sql (the admin template set, TRD §7.2).
TEMPLATES = {
    "bail": [
        ("এফআইআর কপি", "high", "মামলার মূল দলিল"),
        ("গ্রেপ্তার মেমো", "high", "গ্রেপ্তারের আইনি প্রমাণ"),
        ("গ্রেপ্তার ব্যক্তির এনআইডি", "medium", "পরিচয় যাচাই"),
    ],
    "criminal": [
        ("এফআইআর কপি", "high", "অভিযোগের ভিত্তি"),
        ("চার্জশিট", "high", "অভিযোগপত্র"),
        ("সাক্ষীর তালিকা", "medium", "সাক্ষ্য প্রস্তুতি"),
    ],
    "family": [
        ("বিবাহের কাবিননামা", "high", "মামলার ভিত্তি দলিল"),
        ("ভরণপোষণের হিসাব", "medium", "দাবির পরিমাণ নির্ধারণ"),
    ],
    "property": [
        ("দলিল/খতিয়ান", "high", "মালিকানার প্রমাণ"),
        ("মৌজা ম্যাপ", "medium", "সীমানা নির্ধারণ"),
        ("মিউটেশন কপি", "medium", "নাম ট্রান্সফার প্রমাণ"),
    ],
    "labor": [
        ("চাকরির চুক্তিপত্র", "high", "চাকরির প্রমাণ"),
        ("বেতন স্লিপ", "medium", "বেতনের প্রমাণ"),
        ("ছাড়পত্র", "medium", "চাকরি চূড়ান্ত হওয়ার প্রমাণ"),
    ],
    "women_child": [
        ("এফআইআর কপি", "high", "মামলার মূল দলিল"),
        ("মেডিকেল রিপোর্ট", "high", "প্রমাণ সংরক্ষণ"),
        ("সহায়তা Kendrosের রেফারেল", "high", "জরুরি সুরক্ষা"),
    ],
}

TRIAGE_DISCLAIMER = "এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।"
SUMMARY_DISCLAIMER = "এটি আপনার আইনজীবীর অনুমোদন সাপেক্ষ।"
BANNED_PHRASES = ["জামিন পাবেন", "হেরে যাবেন", "আপনার করা উচিত"]

# ---------------------------------------------------------------------------
# Optional real model backend (4-bit NF4 for 6 GB VRAM)
# ---------------------------------------------------------------------------
_model = None
_tokenizer = None
_model_ready = False


def _load_real_model():
    """Lazy-load Qwen 2.5-3B-Instruct with 4-bit NF4 + optional LoRA adapter."""
    global _model, _tokenizer, _model_ready
    if _model_ready:
        return _model is not None
    try:
        from transformers import AutoModelForCausalLM, AutoTokenizer, BitsAndBytesConfig
        import torch

        print(f"[hf_server] Loading base model: {MODEL_ID} (4-bit NF4)")
        _tokenizer = AutoTokenizer.from_pretrained(MODEL_ID, trust_remote_code=True)
        if _tokenizer.pad_token is None:
            _tokenizer.pad_token = _tokenizer.eos_token

        bnb_config = BitsAndBytesConfig(
            load_in_4bit=True,
            bnb_4bit_quant_type="nf4",
            bnb_4bit_compute_dtype=torch.float16,
            bnb_4bit_use_double_quant=True,
        )

        _model = AutoModelForCausalLM.from_pretrained(
            MODEL_ID,
            quantization_config=bnb_config,
            device_map="auto",
            trust_remote_code=True,
        )

        if LORA_ADAPTER_PATH and os.path.isdir(LORA_ADAPTER_PATH):
            from peft import PeftModel
            print(f"[hf_server] Loading LoRA adapter: {LORA_ADAPTER_PATH}")
            _model = PeftModel.from_pretrained(_model, LORA_ADAPTER_PATH)
        elif LORA_ADAPTER_PATH:
            print(f"[hf_server] LoRA adapter path not found: {LORA_ADAPTER_PATH} (using base model only)")

        _model.eval()
        _model_ready = True
        print("[hf_server] Real model loaded successfully")
        return True
    except Exception as e:
        print(f"[hf_server] Real model unavailable, falling back to mock: {e}")
        _model = None
        _tokenizer = None
        _model_ready = True
        return False


def _message(messages, role):
    return next((m.get("content") or "" for m in messages if m.get("role") == role), "")


def _case_type(user_content):
    try:
        data = json.loads(user_content)
    except (json.JSONDecodeError, TypeError):
        return "bail"
    case_type = data.get("case_type") if isinstance(data, dict) else None
    return case_type if case_type in TEMPLATES else "bail"


def mock_triage(case_type):
    return {
        "case_type": case_type,
        "urgency": "high" if case_type == "bail" else "medium",
        "overview_bn": "আপনার মামলার প্রাথমিক তথ্য ও প্রয়োজনীয় কাগজপত্র নিচে দেওয়া হলো।",
        "actions_bn": ["প্রয়োজনীয় কাগজপত্র সংগ্রহ করুন"],
        "checklist": [
            {"template_id": None, "item_name_bn": name, "importance": importance, "reason_bn": reason}
            for name, importance, reason in TEMPLATES[case_type]
        ],
        "questions_to_ask_lawyer_bn": ["পরবর্তী শুনানির তারিখ কবে?"],
        "disclaimer_bn": TRIAGE_DISCLAIMER,
        "model": "qwen2.5-3b",
        "prompt_version": "triage_v1",
        "cached": False,
    }


def mock_summary():
    text = "শুনানিতে জামিনের আবেদন দাখিল করা হয়েছে। পরবর্তী তারিখ আদালত নির্ধারণ করবে।"
    return {
        "draft_bn": text,
        "summary_bn": text,
        "next_hearing_date": None,
        "events": ["জামিন আবেদন দাখিল"],
        "disclaimer_bn": SUMMARY_DISCLAIMER,
        "model": "qwen2.5-3b",
        "prompt_version": "summary_v1",
        "tokens": 0,
        "fallback_used": False,
    }


def _strip_code_fences(text: str) -> str:
    """Remove markdown code fences (```json ... ```) from model output."""
    text = text.strip()
    # Remove opening ```json or ``` fence
    text = re.sub(r"^```(?:json)?\s*", "", text, flags=re.IGNORECASE)
    # Remove closing ``` fence
    text = re.sub(r"\s*```$", "", text)
    return text.strip()


def _generate_with_model(system_prompt, user_content, response_format_json=False):
    """Generate completion using the real model (or mock fallback)."""
    if not _model_ready:
        _load_real_model()

    if _model is None or _tokenizer is None:
        # Mock fallback
        if "summary" in system_prompt.lower():
            return json.dumps(mock_summary(), ensure_ascii=False)
        case_type = _case_type(user_content)
        return json.dumps(mock_triage(case_type), ensure_ascii=False)

    import torch

    # Build chat prompt
    messages = [
        {"role": "system", "content": system_prompt},
        {"role": "user", "content": user_content},
    ]
    text = _tokenizer.apply_chat_template(
        messages, tokenize=False, add_generation_prompt=True
    )
    inputs = _tokenizer([text], return_tensors="pt").to(_model.device)

    gen_kwargs = dict(
        max_new_tokens=512,
        temperature=0.2,
        do_sample=True,
        pad_token_id=_tokenizer.eos_token_id,
    )

    with torch.no_grad():
        outputs = _model.generate(**inputs, **gen_kwargs)
    generated = outputs[0][inputs["input_ids"].shape[1]:]
    content = _tokenizer.decode(generated, skip_special_tokens=True)

    # Strip markdown code fences when the caller requested json_object
    if response_format_json:
        content = _strip_code_fences(content)

    # Try to parse as JSON; if it fails, wrap in mock structure
    try:
        json.loads(content)
        return content
    except (json.JSONDecodeError, TypeError):
        case_type = _case_type(user_content)
        return json.dumps(mock_triage(case_type), ensure_ascii=False)


def complete(messages, response_format_json=False):
    """Return the assistant message content for a chat request."""
    system = _message(messages, "system")
    user = _message(messages, "user")

    if "summary" in system.lower():
        return _generate_with_model(system, user, response_format_json)
    return _generate_with_model(system, user, response_format_json)


def chat_completion(body):
    content = complete(
        body.get("messages", []),
        response_format_json=body.get("response_format", {}).get("type") == "json_object",
    )
    return {
        "id": f"chatcmpl-{int(time.time() * 1000)}",
        "object": "chat.completion",
        "created": int(time.time()),
        "model": MODEL_ID,
        "choices": [{
            "index": 0,
            "message": {"role": "assistant", "content": content},
            "finish_reason": "stop",
        }],
        "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0},
    }


class Handler(BaseHTTPRequestHandler):
    def _send(self, status, payload):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _error(self, status, message):
        self._send(status, {"error": {"message": message, "type": "invalid_request_error"}})

    def do_GET(self):
        if self.path == "/health":
            return self._send(200, {"status": "ok", "provider": "local", "model": MODEL_ID})
        if self.path == "/v1/models":
            return self._send(200, {"object": "list", "data": [{"id": MODEL_ID, "object": "model"}]})
        self._error(404, f"no route for GET {self.path}")

    def do_POST(self):
        if self.path != "/v1/chat/completions":
            return self._error(404, f"no route for POST {self.path}")
        length = int(self.headers.get("Content-Length") or 0)
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except json.JSONDecodeError:
            return self._error(400, "body must be JSON")
        if not isinstance(body, dict):
            return self._error(400, "body must be a JSON object")
        self._send(200, chat_completion(body))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8080)
    args = parser.parse_args()

    # Pre-load model in background (non-blocking)
    import threading
    threading.Thread(target=_load_real_model, daemon=True).start()

    server = ThreadingHTTPServer((args.host, args.port), Handler)
    print(f"hf_server listening on http://{args.host}:{args.port} (model={MODEL_ID})")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
