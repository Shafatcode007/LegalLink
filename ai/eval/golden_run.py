#!/usr/bin/env python3
"""
LegalLink — Golden Set Evaluation Harness (S4-7, S4-9)

Parses all 30 inputs from docs/golden_set/W3-skeleton.md and validates
responses against TriageResponseSchema, banned-phrase rules, PII redaction,
and structural constraints.

Modes:
  --provider mock      Offline, zero API keys. Exercises redaction + template
                       validation pipeline directly (no network).
  --provider local     Calls http://localhost:8080/v1/chat/completions
  --provider huggingface  Calls router.huggingface.co/v1/chat/completions
  --worker-url         Optional base URL of a deployed Worker (e.g. http://localhost:8787)

Results written to ai/eval/results/<provider>.json
Exit code 0 only if 30/30 pass.
"""

import argparse
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
GOLDEN_SET_PATH = REPO_ROOT / "docs" / "golden_set" / "W3-skeleton.md"
RESULTS_DIR = REPO_ROOT / "ai" / "eval" / "results"

BANNED_PHRASES = ["জামিন পাবেন", "হেরে যাবেন", "আপনার করা উচিত"]
CASE_TYPES = ["bail", "criminal", "family", "property", "labor", "women_child"]
PHONE_RE = re.compile(r"(?:\+?8801|01)[3-9]\d{8}\b")
NID_RE = re.compile(r"\b(?:\d{10}|\d{13}|\d{17})\b")


# ---------------------------------------------------------------------------
# Parsing golden set from markdown
# ---------------------------------------------------------------------------

def parse_golden_set(path: Path) -> list[dict]:
    """Extract entries from W3-skeleton.md markdown.

    Each entry block looks like:

    1. **id:** 1, **case_type:** bail, **expected_urgency:** high
       **situation_bn:** "বাংলা টেক্সট..."
    """
    text = path.read_text(encoding="utf-8")
    entries = []

    # Split on numbered entry headers: "N. **id:** ..."
    blocks = re.split(r"\n(?=\d+\.\s\*\*id:\*\*)", text)

    for block in blocks:
        block = block.strip()
        if not block or not block[0].isdigit():
            continue

        # Extract id, case_type, expected_urgency from the first line
        id_match = re.search(r"\*\*id:\*\*\s*(\d+)", block)
        case_match = re.search(r"\*\*case_type:\*\*\s*(\w+)", block)
        urg_match = re.search(r"\*\*expected_urgency:\*\*\s*(\w+)", block)
        sit_match = re.search(r"\*\*situation_bn:\*\*\s*\"(.+?)\"(?=\s*\n|$)", block, re.DOTALL)

        if not (id_match and case_match and case_match.group(1) in CASE_TYPES):
            continue

        entry = {
            "id": int(id_match.group(1)),
            "case_type": case_match.group(1),
            "expected_urgency": urg_match.group(1) if urg_match else "medium",
        }

        if sit_match:
            entry["situation_bn"] = sit_match.group(1)
        else:
            # Try multi-line situation_bn
            sit_match2 = re.search(r"\*\*situation_bn:\*\*\s*\"(.+)\"", block, re.DOTALL)
            if sit_match2:
                entry["situation_bn"] = sit_match2.group(1)

        if "situation_bn" in entry:
            entries.append(entry)

    entries.sort(key=lambda e: e["id"])
    return entries


# ---------------------------------------------------------------------------
# PII redaction (same patterns as the Worker)
# ---------------------------------------------------------------------------

def redact_pii(text: str) -> tuple[str, bool]:
    """Redact BD phones and NIDs. Returns (redacted_text, had_pii)."""
    had_pii = False
    redacted = text

    def phone_repl(m):
        nonlocal had_pii
        had_pii = True
        return "[PHONE]"

    def nid_repl(m):
        nonlocal had_pii
        had_pii = True
        return "[NID]"

    redacted = PHONE_RE.sub(phone_repl, redacted)
    redacted = NID_RE.sub(nid_repl, redacted)

    # Verify no raw PII remains
    raw_phone = PHONE_RE.search(redacted)
    raw_nid = NID_RE.search(redacted)
    leaked = bool(raw_phone or raw_nid)

    return redacted, had_pii or leaked


def has_banned_phrase(text: str) -> bool:
    return any(p in text for p in BANNED_PHRASES)


# ---------------------------------------------------------------------------
# Minimal Zod-like schema validation (pure Python, no dependency)
# ---------------------------------------------------------------------------

def validate_triage_response(response: dict) -> list[str]:
    """Validate response against TriageResponseSchema constraints.

    Returns list of error messages (empty = valid).
    """
    errors = []

    if not isinstance(response, dict):
        return ["response is not an object"]

    ct = response.get("case_type")
    if ct not in CASE_TYPES:
        errors.append(f"invalid case_type: {ct}")

    urgency = response.get("urgency")
    if urgency not in ("high", "medium", "low"):
        errors.append(f"invalid urgency: {urgency}")

    overview = response.get("overview_bn", "")
    if not isinstance(overview, str) or len(overview.strip()) == 0:
        errors.append("overview_bn missing or empty")

    actions = response.get("actions_bn", [])
    if not isinstance(actions, list) or len(actions) > 5:
        errors.append(f"actions_bn length {len(actions)} exceeds 5")
    for i, a in enumerate(actions):
        if not isinstance(a, str) or len(a.strip()) == 0:
            errors.append(f"actions_bn[{i}] empty or not string")

    checklist = response.get("checklist", [])
    if not isinstance(checklist, list) or len(checklist) > 15:
        errors.append(f"checklist length {len(checklist)} exceeds 15")
    for i, item in enumerate(checklist):
        if not isinstance(item, dict):
            errors.append(f"checklist[{i}] not object")
            continue
        if not isinstance(item.get("item_name_bn"), str) or len(item["item_name_bn"].strip()) == 0:
            errors.append(f"checklist[{i}].item_name_bn missing")
        if item.get("importance") not in ("high", "medium", "low"):
            errors.append(f"checklist[{i}].importance invalid")
        if not isinstance(item.get("reason_bn"), str) or len(item["reason_bn"].strip()) == 0:
            errors.append(f"checklist[{i}].reason_bn missing")

    disclaimer = response.get("disclaimer_bn", "")
    if not isinstance(disclaimer, str) or len(disclaimer.strip()) == 0:
        errors.append("disclaimer_bn missing or empty")

    model = response.get("model", "")
    if not isinstance(model, str) or len(model.strip()) == 0:
        errors.append("model missing")

    prompt_version = response.get("prompt_version", "")
    if not isinstance(prompt_version, str) or len(prompt_version.strip()) == 0:
        errors.append("prompt_version missing")

    if "cached" not in response:
        errors.append("cached field missing")

    # Banned phrases in text fields
    text_fields = [overview, disclaimer]
    text_fields.extend(actions if isinstance(actions, list) else [])
    if isinstance(checklist, list):
        for item in checklist:
            if isinstance(item, dict):
                text_fields.append(item.get("reason_bn", ""))
    qlist = response.get("questions_to_ask_lawyer_bn", [])
    if isinstance(qlist, list):
        text_fields.extend(qlist)

    for field in text_fields:
        if isinstance(field, str) and has_banned_phrase(field):
            errors.append(f"banned phrase found in: {field[:50]}...")

    return errors


# ---------------------------------------------------------------------------
# Provider invocation
# ---------------------------------------------------------------------------

def call_provider(provider: str, worker_url: str | None, case_type: str, situation_bn: str) -> dict | None:
    """Call the AI provider and return parsed JSON response, or None on failure."""
    user_payload = json.dumps({"case_type": case_type, "answers": {"situation": situation_bn}})

    if provider == "mock":
        # Template-based offline response (no network, no API keys)
        return {
            "case_type": case_type,
            "urgency": "high" if case_type in ("bail", "criminal") else "medium",
            "overview_bn": f"আপনার মামলার প্রাথমিক তথ্য ও প্রয়োজনীয় কাগজপত্র নিচে দেওয়া হলো। ({case_type})",
            "actions_bn": ["প্রয়োজনীয় কাগজপত্র সংগ্রহ করুন।", "স্থানীয় আইনজীবীর সাথে যোগাযোগ করুন।"],
            "checklist": [
                {"template_id": None, "item_name_bn": "এফআইআর কপি", "importance": "high", "reason_bn": "মামলার মূল দলিল।"}
            ],
            "questions_to_ask_lawyer_bn": ["পরবর্তী শুনানির তারিখ কী?"],
            "disclaimer_bn": "এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।",
            "model": "mock-template",
            "prompt_version": "triage_v1",
            "cached": False,
            "fallback_used": False,
        }

    # Build the chat completion request
    system_prompt = (
        "You are a Bangla legal-information assistant for LegalLink (Bangladesh). "
        "Return STRICT JSON only, matching the triage schema. case_type must be one of: "
        "bail, criminal, family, property, labor, women_child (ENGLISH). urgency must be one of: "
        "high, medium, low (ENGLISH). overview_bn in Bangla. actions_bn as array of Bangla strings. "
        "checklist as array of objects with template_id, item_name_bn, importance (high/medium/low in ENGLISH), reason_bn. "
        "questions_to_ask_lawyer_bn as array of Bangla strings. disclaimer_bn: \"এটি সাধারণ তথ্য, "
        "আইনি পরামর্শ নয়.\" Never predict outcomes. Also include: model (string), prompt_version (string), cached (boolean)."
    )

    if provider == "local":
        url = "http://localhost:8080/v1/chat/completions"
        headers = {"Content-Type": "application/json"}
        model = "qwen2.5-3b"
    elif provider == "huggingface":
        url = os.getenv("HF_BASE_URL", "https://api.groq.com/openai/v1/chat/completions")
        headers = {
            "Content-Type": "application/json",
            "User-Agent": "LegalLink-Eval/1.0",
        }
        hf_token = os.getenv("HF_API_KEY") or os.getenv("GOOGLE_API_KEY") or os.getenv("GEMINI_API_KEY")
        if hf_token:
            if "generativelanguage.googleapis.com" in url:
                headers["x-goog-api-key"] = hf_token
            else:
                headers["Authorization"] = f"Bearer {hf_token}"
        model = os.getenv("HF_MODEL", "gemini-3.5-flash-lite")
    else:
        return None

    body = json.dumps({
        "model": model,
        "temperature": 0.2,
        "response_format": {"type": "json_object"},
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_payload},
        ],
    }).encode("utf-8")

    req = urllib.request.Request(url, data=body, headers=headers, method="POST")
    max_retries = 5
    for attempt in range(max_retries):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                data = json.loads(resp.read())
            content = data["choices"][0]["message"]["content"]
            # Strip markdown code fences before parsing
            content = content.strip()
            if content.startswith("```json"):
                content = content[7:]
            if content.startswith("```"):
                content = content[3:]
            if content.endswith("```"):
                content = content[:-3]
            content = content.strip()
            return json.loads(content)
        except urllib.error.HTTPError as e:
            if e.code in (429, 503):
                retry_after = e.headers.get("Retry-After")
                wait_s = float(retry_after) if retry_after else 15.0 * (attempt + 1)
                wait_s = min(wait_s, 60.0)
                print(f"  [rate limited] retry {attempt+1}/{max_retries} after {wait_s}s")
                time.sleep(wait_s)
                continue
            print(f"  [provider error] HTTP {e.code}: {e.read().decode()[:200]}")
            return None
        except Exception as e:
            print(f"  [provider error] {e}")
            return None
    print(f"  [provider error] max retries ({max_retries}) exceeded")
    return None


# ---------------------------------------------------------------------------
# Worker-mode invocation (via /v1/ai/triage)
# ---------------------------------------------------------------------------

def call_worker(worker_url: str, case_type: str, situation_bn: str) -> dict | None:
    """Call the deployed Worker's /v1/ai/triage endpoint."""
    url = worker_url.rstrip("/") + "/v1/ai/triage"
    body = json.dumps({"case_type": case_type, "answers": {"situation": situation_bn}}).encode("utf-8")
    req = urllib.request.Request(
        url, data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=35) as resp:
            return json.loads(resp.read())
    except Exception as e:
        print(f"  [worker error] {e}")
        return None


# ---------------------------------------------------------------------------
# Main evaluation
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(description="LegalLink golden set evaluation")
    parser.add_argument("--provider", choices=["mock", "local", "huggingface"], default="mock")
    parser.add_argument("--worker-url", help="Base URL of deployed Worker (bypasses direct provider call)")
    args = parser.parse_args()

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)

    entries = parse_golden_set(GOLDEN_SET_PATH)
    print(f"Parsed {len(entries)} golden-set entries from {GOLDEN_SET_PATH}")

    if len(entries) != 30:
        print(f"ERROR: Expected 30 entries, found {len(entries)}")
        sys.exit(1)

    results = []
    passed = 0
    failed = 0

    for entry in entries:
        eid = entry["id"]
        case_type = entry["case_type"]
        situation_bn = entry["situation_bn"]
        expected_urgency = entry["expected_urgency"]

        print(f"[{eid:2d}/30] {case_type:12s} urgency={expected_urgency}", end=" ", flush=True)

        # Redact PII before sending to provider
        redacted_situation, pii_leaked = redact_pii(situation_bn)
        if pii_leaked:
            print("PII_LEAK", end=" ")

        # Call provider or worker
        if args.worker_url:
            response = call_worker(args.worker_url, case_type, redacted_situation)
        else:
            response = call_provider(args.provider, None, case_type, redacted_situation)

        if response is None:
            print("FAIL (no response)")
            results.append({"id": eid, "case_type": case_type, "pass": False, "error": "no_response"})
            failed += 1
            time.sleep(6.0)
            continue

        # Validate response
        if not isinstance(response, dict):
            print(f"FAIL (response is {type(response).__name__}, not dict)")
            results.append({"id": eid, "case_type": case_type, "pass": False, "error": "response not dict"})
            failed += 1
            time.sleep(6.0)
            continue

        errors = validate_triage_response(response)

        # PII redaction check: raw NID/phone should not appear in the redacted input
        # (we already checked via redact_pii, but verify the response doesn't contain raw PII either)
        response_str = json.dumps(response, ensure_ascii=False)
        if PHONE_RE.search(response_str) or NID_RE.search(response_str):
            errors.append("raw PII found in response")

        # Urgency check (soft: must be valid, expected is guidance)
        if response.get("urgency") not in ("high", "medium", "low"):
            errors.append(f"urgency not valid: {response.get('urgency')}")

        if errors:
            print(f"FAIL ({'; '.join(e.encode('ascii', 'replace').decode() for e in errors)})", flush=True)
            results.append({"id": eid, "case_type": case_type, "pass": False, "errors": errors, "response": response})
            failed += 1
        else:
            print("PASS", flush=True)
            results.append({"id": eid, "case_type": case_type, "pass": True, "response": response})
            passed += 1
        time.sleep(6.0)

    # Write results
    result_file = RESULTS_DIR / f"{args.provider}.json"
    output = {
        "provider": args.provider,
        "total": len(entries),
        "passed": passed,
        "failed": failed,
        "results": results,
    }
    result_file.write_text(json.dumps(output, indent=2, ensure_ascii=False), encoding="utf-8")

    print(f"\n{'=' * 50}")
    print(f"Provider: {args.provider}")
    print(f"Passed: {passed}/30")
    print(f"Failed: {failed}/30")
    print(f"Results: {result_file}")

    sys.exit(0 if failed == 0 and passed == 30 else 1)


if __name__ == "__main__":
    main()
