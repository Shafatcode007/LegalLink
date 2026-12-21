# W6 Demo Rehearsal: Thursday 24 Dec 2026, 6:00 PM +06 (S6-4)

**Scope:** the full W6 demo: offline product-wide, the conflict sheet, and all gates. It runs on Web (Cloudflare Pages) and on the Android APK.
**Owner:** Mehadi (Lane D), with a witness from another lane.
**Status:** not run. Tick a box only for a step watched passing on that form factor.

## Pre-flight (morning of the rehearsal)

- [ ] Freeze §7 signed, and the triage outcome recorded in §8.
- [ ] Drift guard ×2 on `main` is green and pasted into `W6-drift-guard.md`.
- [ ] Pages build runs live auth, not demo mode (triage T-5). Pages URL: ______
- [ ] APK built from the same `main` commit: ______ (signed if `key.properties` is provisioned; otherwise record "unsigned").
- [ ] Worker health: `GET /v1/ai/health` gives `provider: gemini`, `reachable: true`, `latency_ms < 2000`.
- [ ] Template strings fixed (T-4) before the Gemini-down drill.
- [ ] Accounts ready: client A, client B, a verified advocate (PIN set), a second verified advocate (for the SOS race), and an admin. Plan at most one fresh registration.
- [ ] Fallback video of G-4.2 and G-4.3 available offline.

## Run sheet

| # | Segment | Gate step | Web | Android | Notes |
|---|---|---|---|---|---|
| 1 | Sign in with email/password, and with Google; no OTP | G-4.1 step 1, S6-7 | [ ] | [ ] | |
| 2 | Client B probes client A's case | G-4.1 step 2, G-4.3 item 1 | [ ] | [ ] | |
| 3 | SOS, then two advocates accept: one wins | steps 3–6 | [ ] | [ ] | |
| 4 | Triage checklist "Suggested", then the advocate approves it | steps 7, 9 | [ ] | [ ] | |
| 5 | FIR upload, signed URL, 15-min expiry | step 8, G-4.3 item 2 | [ ] | [ ] | |
| 6 | Gemini-down drill: template output, "AI is busy", flow not blocked | step 10, S6-3 | [ ] | [ ] | |
| 7 | Hearing logged, then published to the client timeline; request update deduped | steps 11–13 | [ ] | [ ] | |
| 8 | AI draft invisible to the client, then PIN publish | steps 14–16, G-4.3 item 3 | [ ] | [ ] | |
| 9 | 5 wrong PINs lock it for 30 min, with attempts shown | step 17 | [ ] | [ ] | |
| 10 | Invoice with 15% VAT renders as HTML | step 18 | [ ] | [ ] | |
| 11 | Offline product-wide: airplane mode, edits on several screens, reconnect, "All changes saved" | step 19 | [ ] | [ ] | `accept_sos` and PIN never queued |
| 12 | Conflict sheet: edit the same row on two devices, then "Keep mine" / "Use theirs" | S6 conflict sheet | [ ] | [ ] | If cut, it becomes an inline banner (§5) |
| 13 | `audit_logs` insert rejected via the API | G-4.3 item 4 | [ ] | [ ] | |
| 14 | Admin force-publish with a reason | step 20 | [ ] | [ ] | |

## Issues found

| # | Segment | Form factor | What happened | Owner | Fixed before Friday |
|---|---|---|---|---|---|
| | | | | | |

## Sign-off

| Role | Name | Signature |
|---|---|---|
| Runner | Mehadi Hasan | |
| Witness | | |
