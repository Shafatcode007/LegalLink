"""Run against a disposable, migrated Supabase DB: python db/tests/verification_revoke_race.py.

An admin revocation and an accept that overlap must be ordered: the revocation
waits for an accept in progress, and an accept waits for a revocation in
progress and is then refused. Requires PG_URL and psql. Fixtures are committed
and discarded with the test database.
"""

import os
import secrets
import subprocess
import time
from uuid import uuid4

PSQL = ['psql', '-XqAt', '-v', 'ON_ERROR_STOP=1', os.environ['PG_URL']]


def query(sql):
    result = subprocess.run(PSQL, input=sql, text=True, capture_output=True,
                            timeout=25, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip())
    return result.stdout.strip()


def session(name, sql):
    process = subprocess.Popen(PSQL, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, text=True)
    process.stdin.write(f"set application_name = '{name}'; set statement_timeout = '20s'; begin;\n{sql}\n")
    process.stdin.flush()
    return process


def wait_until(name, condition):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        if query(f"select count(*) from pg_stat_activity "
                 f"where application_name = '{name}' and {condition}") == '1':
            return
        time.sleep(0.05)
    raise RuntimeError(f'{name} never reached: {condition}')


def claims(actor):
    return (f"set local role authenticated; set local request.jwt.claims = "
            f"'{{\"sub\":\"{actor}\",\"role\":\"authenticated\"}}';")


def fixture():
    client, advocate, admin, sos, case, request = (str(uuid4()) for _ in range(6))
    for actor, role in ((client, 'client'), (advocate, 'advocate'), (admin, 'admin')):
        phone = f'+88018{secrets.randbelow(10**8):08}'
        query(f"""
          insert into auth.users (id, aud, role, email, encrypted_password, phone)
          values ('{actor}', 'authenticated', 'authenticated', '{actor}@race.test', 'x', '{phone}');
          insert into profiles (id, role, phone, language) values ('{actor}', '{role}', '{phone}', 'bn');
        """)
    query(f"""
      insert into advocates (profile_id, bar_council_no, verification, districts, specializations)
      values ('{advocate}', 'revoke-{advocate}', 'verified', array['Dhaka'], array['bail']);
      insert into sos_requests (id, client_id, thana, district, contact_phone)
      values ('{sos}', '{client}', 'Thana', 'Dhaka', '+8801800000000');
      insert into cases (id, client_id, case_type, state) values ('{case}', '{client}', 'bail', 'created');
      insert into advocate_requests (id, case_id, client_id, advocate_id, status)
      values ('{request}', '{case}', '{client}', '{advocate}', 'pending');
    """)
    return advocate, admin, {
        'accept_sos': ('sos_requests', sos),
        'accept_advocate_request': ('advocate_requests', request),
    }


def check(function, revoke_first):
    advocate, admin, targets = fixture()
    table, target = targets[function]
    tag = uuid4().hex[:12]
    accept = f"{claims(advocate)} select ({function}('{target}')).status;"
    revoke = f"{claims(admin)} select admin_decide('{advocate}', 'rejected', 'race');"
    ordered = [('revoke', revoke), ('accept', accept)]
    if not revoke_first:
        ordered.reverse()
    first = session(f'first-{tag}', ordered[0][1])
    wait_until(f'first-{tag}', "state = 'idle in transaction' and query not like 'begin%'")
    second = session(f'second-{tag}', ordered[1][1])
    try:
        wait_until(f'second-{tag}', "wait_event_type = 'Lock'")
    finally:
        _, first_error = first.communicate('commit;\n', timeout=25)
        _, second_error = second.communicate('commit;\n', timeout=25)
    if first.returncode:
        raise RuntimeError(first_error.strip())
    refused = 'not_verified_advocate' in second_error
    if refused != revoke_first or (second.returncode and not refused):
        raise RuntimeError(f'{function}, revoke_first={revoke_first}: {second_error.strip()}')
    expected = ('open' if table == 'sos_requests' else 'pending') if revoke_first else 'accepted'
    status = query(f"select status from {table} where id = '{target}'")
    if status != expected:
        raise RuntimeError(f'{function}: expected {expected}, got {status}')


if __name__ == '__main__':
    for name in ('accept_sos', 'accept_advocate_request'):
        for order in (True, False):
            check(name, order)
    print('PASS: overlapping accepts and revocations are ordered; no accept survives a revocation')
