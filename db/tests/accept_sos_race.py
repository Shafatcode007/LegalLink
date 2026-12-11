"""Run against a disposable, migrated Supabase DB: python db/tests/accept_sos_race.py.

Requires PG_URL and psql. The committed fixtures include an immutable audit row
and are discarded with the test database. Each run uses different fixture IDs.
"""

import os
import secrets
import subprocess
import time
from uuid import uuid4


def main():
    psql = ['psql', '-XqAt', '-v', 'ON_ERROR_STOP=1', os.environ['PG_URL']]

    def query(sql):
        return subprocess.run(
            psql, input=sql, text=True, capture_output=True, timeout=25, check=False
        )

    def output(result):
        if result.returncode:
            raise RuntimeError(result.stderr.strip())
        return result.stdout.strip()

    client, first, second, sos = (str(uuid4()) for _ in range(4))
    token = sos.replace('-', '')
    accounts = [(client, 'client'), (first, 'advocate'), (second, 'advocate')]
    phones = [f'+88019{secrets.randbelow(10**8):08}' for _ in accounts]
    users = ','.join(
        f"('{actor}', 'authenticated', 'authenticated', '{actor}@race.test', 'x', '{phone}')"
        for (actor, _), phone in zip(accounts, phones)
    )
    profiles = ','.join(
        f"('{actor}', '{role}', '{phone}', 'bn')"
        for (actor, role), phone in zip(accounts, phones)
    )
    output(query(f"""
      begin;
      insert into auth.users (id, aud, role, email, encrypted_password, phone) values {users};
      insert into profiles (id, role, phone, language) values {profiles};
      insert into advocates (profile_id, bar_council_no, verification, districts)
      values ('{first}', 'race-a-{token}', 'verified', array['Dhaka']),
             ('{second}', 'race-b-{token}', 'verified', array['Dhaka']);
      insert into sos_requests (id, client_id, thana, district, contact_phone)
      values ('{sos}', '{client}', 'Thana', 'Dhaka', '{phones[0]}');
      commit;
    """))

    # Use a separate session to hold the target row until both real calls are
    # waiting for it. This proves overlap without relying on sleeps to align calls.
    with subprocess.Popen(psql, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True) as blocker:
        blocker.stdin.write(f"begin; select id from sos_requests where id = '{sos}' for update;\n")
        blocker.stdin.flush()
        if blocker.stdout.readline().strip() != sos:
            raise RuntimeError('Could not lock the SOS fixture')

        with subprocess.Popen(psql, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as a, \
             subprocess.Popen(psql, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, text=True) as b:
            for process, actor in [(a, first), (b, second)]:
                process.stdin.write(f"""
                  begin;
                  set local application_name = 'accept-sos-{token}';
                  set local statement_timeout = '20s';
                  set local role authenticated;
                  set local request.jwt.claims = '{{"sub":"{actor}","role":"authenticated"}}';
                  select coalesce((public.accept_sos('{sos}')).advocate_id::text, 'NULL');
                  commit;
                """)
                process.stdin.flush()

            try:
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline:
                    waiting = output(query(f"""
                      select count(*) from pg_stat_activity
                      where application_name = 'accept-sos-{token}'
                        and wait_event_type = 'Lock';
                    """))
                    if waiting == '2':
                        break
                    time.sleep(0.05)
                else:
                    raise RuntimeError('Both accept_sos sessions did not contend for the row')
            finally:
                blocker.communicate('commit;\n', timeout=10)

            results = []
            for process in (a, b):
                stdout, stderr = process.communicate(timeout=25)
                if process.returncode:
                    raise RuntimeError(stderr.strip())
                results.append(stdout.strip())

    if results not in ([first, 'NULL'], ['NULL', second]):
        raise RuntimeError(f'Expected one winner and one NULL response, got {results}')
    winner = first if results[0] == first else second
    persisted = output(query(f"""
      select s.status, s.advocate_id, c.advocate_id, c.client_id,
             (select count(*) from audit_logs where action = 'sos.accept' and entity_id = s.id)
        from sos_requests s join cases c on c.sos_id = s.id
       where s.id = '{sos}';
    """))
    if persisted != f'accepted|{winner}|{winner}|{client}|1':
        raise RuntimeError(f'Expected one case and audit entry for the winner, got {persisted}')
    print('PASS: overlapping accepts produced one winner, one case, and one NULL response')


if __name__ == '__main__':
    main()
