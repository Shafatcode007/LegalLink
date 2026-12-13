"""Check a fresh, private, 15-minute demo URL without printing its token."""
import base64
import json
import os
import time
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, urlopen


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
    time.sleep(max(0, claims["exp"] - time.time() + 2))
    result = status(url)
    if result != 403:
        raise SystemExit(f"G-4.3 expected HTTP 403 after expiry, got {result}")
    print("G-4.3 signed URL passed (200 before expiry, 403 afterwards)")


if __name__ == "__main__":
    main()
