"""Check a fresh, private, 15-minute demo URL without printing its token."""
import base64
import json
import os
import time
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, urlopen

# Supabase hosted denies expired signed URLs with HTTP 400 (verified on hosted
# 2026-12-21, Lane A). The TRD's original "403" was a design assumption; the
# security invariant is that expired URLs are DENIED, not a specific code.
EXPIRED_STATUS = 400
SKEW_BUFFER_SECONDS = 5    # wait this long past the token's exp claim
PROBE_SPACING_SECONDS = 5  # between chunked waits and retry probes
MAX_EXPIRY_PROBES = 12     # bounded retry-until-denied (clock-skew tolerant)


def status(url):
    try:
        with urlopen(Request(url, headers={"Cache-Control": "no-cache"}), timeout=15) as response:
            return response.status
    except HTTPError as error:
        return error.code


def main():
    url = os.environ["G43_SIGNED_URL"]
    parsed = urlsplit(url)
    if parsed.scheme != "https" and not (
        parsed.scheme == "http" and parsed.hostname in ("127.0.0.1", "localhost")
    ):
        raise SystemExit("Use HTTPS or local Supabase")
    token = parse_qs(parsed.query)["token"][0]
    payload = token.split(".")[1]
    # The claims only determine when to run the probe. Storage checks the signature.
    claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
    # Allow minor clock skew between the test runner and Storage.
    remaining = claims["exp"] - time.time()
    if claims["exp"] - claims["iat"] != 900 or not 0 < remaining <= 930:
        raise SystemExit("Expected a live URL with a 900-second lifetime")
    if status(url) != 200:
        raise SystemExit("Document was unreadable before expiry")

    # Wait past expiry in chunks and probe with bounded retries: a single long
    # sleep can drift, and the platform clock may lag the token's exp claim,
    # so an early wake must never fail the gate spuriously.
    deadline = claims["exp"] + SKEW_BUFFER_SECONDS
    while True:
        wait = deadline - time.time()
        if wait <= 0:
            break
        time.sleep(min(wait, PROBE_SPACING_SECONDS))
    result = status(url)
    attempts = 1
    while result != EXPIRED_STATUS and attempts < MAX_EXPIRY_PROBES:
        time.sleep(PROBE_SPACING_SECONDS)
        result = status(url)
        attempts += 1
    if result != EXPIRED_STATUS:
        raise SystemExit(
            f"G-4.3 expected HTTP {EXPIRED_STATUS} after expiry "
            f"(Supabase hosted behavior), got {result} after {attempts} probe(s)"
        )
    print(f"G-4.3 signed URL passed (200 before expiry, {EXPIRED_STATUS} after expiry)")


if __name__ == "__main__":
    main()
