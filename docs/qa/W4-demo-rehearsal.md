# W4 Demo Rehearsal Checklist (S4-5)

**Rehearsal:** Thursday 6pm · **Demo:** Friday
**Flow:** triage Q&A → real AI checklist → advocate approves → hearing logged → client's phone timeline updates live → airplane-mode read from cache
**Data:** fresh local reset + `db/seed.sql`, with no other writes before the run

## Seed accounts

| Who | Profile id | Phone |
|---|---|---|
| ক্লায়েন্ট ক (client, bail case `…301`) | `11111111-1111-1111-1111-111111111101` | +8801700000001 |
| ক্লায়েন্ট খ (client, criminal case `…302`) | `11111111-1111-1111-1111-111111111102` | +8801700000002 |
| ক্লায়েন্ট গ (client, family case `…303`, unassigned) | `11111111-1111-1111-1111-111111111103` | +8801700000003 |
| এডভোকেট রহমান (verified, PIN 1234, case `…301`) | `11111111-1111-1111-1111-111111111201` | +8801700000201 |
| এডভোকেট করিম (verified, PIN 1234, case `…302`) | `11111111-1111-1111-1111-111111111202` | +8801700000202 |

Seed users are phone-only. Confirm with Albir how they sign in on the local stack before Thursday.

## Pre-flight

- [ ] Worker reachable; `GET /v1/ai/health` shows the expected provider (`local` or `huggingface`).
- [ ] `WORKER_BASE_URL` set in the Flutter build (otherwise `_saveTriage` throws `WORKER_BASE_URL is missing`).
- [ ] Android device on the same network as the local stack; Web open at a width < 600 px **and** one ≥ 600 px.
- [ ] Drift guard green ×2 (`docs/qa/W4-drift-guard.md`).

## Script

Tick one box per cell.

| # | Step | Seed fixture | Expected result | Web < 600 px | Web ≥ 600 px | Android |
|---|---|---|---|---|---|---|
| 1 | ক্লায়েন্ট ক opens `/cases/33333333-3333-3333-3333-333333333301` → "triage" → answers the bail Q&A in Bangla (include a phone number in the text) | case `…301` (bail, no triage row yet) | Form submits; loading state shows; no hang over 30 s | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |
| 2 | Real AI checklist appears | Worker live provider | `model` is not `template`; items marked "Suggested"; `disclaimer_bn` banner visible; none of the banned phrases; the stored `input_redacted` shows `[PHONE]`, not the number | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |
| 2b | Kill-AI drill: stop the provider, repeat step 1 as ক্লায়েন্ট গ on `/triage` | family fallback row `77777777-…-777777777403` (reference shape) | Template checklist, `fallback_used = true`, no error screen. **Known risk N-1:** the family overview has a corrupted letter | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |
| 3 | এডভোকেট করিম opens `/cases/33333333-3333-3333-3333-333333333302/checklist` and approves "সাক্ষীর তালিকা" | criminal case `…302`: 2 pending + 1 approved (`জব্দ তালিকার কপি`, id `88888888-…-888888888402`) | Item moves Suggested → Approved; ক্লায়েন্ট খ sees "Approved by your lawyer" on refresh | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |
| 4 | এডভোকেট রহমান (web) opens `/cases/33333333-3333-3333-3333-333333333301/hearings/new` and logs a hearing | case `…301`, existing hearing dated today − 7 | New hearing saved; appears at the top of the advocate's timeline | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |
| 5 | ক্লায়েন্ট ক's phone, already on the case timeline, without manual refresh | same case | New hearing appears live. **Known risk N-2:** `hearings` is not in `supabase_realtime` and no subscription exists, so expect FAIL until Lane C/A land the case channel | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |
| 6 | ক্লায়েন্ট ক opens the case once online, enables airplane mode, closes and reopens the case | Hive cache (`hive_case_cache.dart`, key `case:<id>`) | Case detail and timeline load from cache; an offline indicator shows; no crash. Web column: use DevTools "Offline" | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail | ☐ Pass ☐ Fail |

## Sign-off

| Role | Name | Pass/Fail | Notes |
|---|---|---|---|
| Lane A | Rifat | | |
| Lane B | Albir | | |
| Lane C | Shafat | | |
| Lane D | Mehedi | | |
