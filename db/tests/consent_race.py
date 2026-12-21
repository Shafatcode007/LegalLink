"""Check overlapping offline sync and consent revocation on a seeded local DB."""

import os
import subprocess
from contextlib import contextmanager
from urllib.parse import urlsplit

CASE = "33333333-3333-3333-3333-333333333301"
CLIENT = "11111111-1111-1111-1111-111111111101"
ADVOCATE = "11111111-1111-1111-1111-111111111201"


@contextmanager
def session(actor):
    url = os.environ["PG_URL"]
    if urlsplit(url).hostname not in ("localhost", "127.0.0.1", "::1"):
        raise ValueError("Use a disposable local database")
    with subprocess.Popen(
        ["psql", "-XqAt", "-v", "ON_ERROR_STOP=1", url],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True,
    ) as process:
        try:
            process.stdin.write(f"""
                begin;
                set local statement_timeout = '8s';
                set local idle_in_transaction_session_timeout = '15s';
                set local role authenticated;
                set local request.jwt.claims = '{{"sub":"{actor}","role":"authenticated"}}';
            """)
            yield process
        finally:
            if process.poll() is None:
                process.communicate("rollback;\n", timeout=12)


def expect(process, sql, expected):
    process.stdin.write(sql + "\n")
    process.stdin.flush()
    result = process.stdout.readline().strip()
    if result != expected:
        raise RuntimeError(f"Expected {expected}, got {result or 'no result'}")


def main():
    with session(ADVOCATE) as writer, session(CLIENT) as client:
        expect(writer, f"""
            select (sync_case_details('{CASE}', now()+interval '1 second',
                '{{"court":"pending"}}')).court;
        """, "pending")
        expect(client, f"""
            update consents set revoked_at=now(), version=version+1
            where case_id='{CASE}' and advocate_id='{ADVOCATE}' and revoked_at is null
            returning case_id;
        """, CASE)
        # Fire the same deferred checks as COMMIT without persisting fixtures.
        _, error = writer.communicate("set constraints all immediate; rollback;\n", timeout=12)
        if writer.returncode != 3 or "consent_revoked" not in error:
            raise RuntimeError(f"Pending revocation did not reject sync: {error}")
    print("PASS: pending client revocation rejected the in-flight advocate edit")


if __name__ == "__main__":
    main()
