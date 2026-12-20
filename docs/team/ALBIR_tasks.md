# LegalLink — Albir (Frontend/UI Lead, Member 3) Tasks
**Sprints:** W5 + W6  
**Role:** Frontend & Offline UI Lead (Flutter Web + Android, Riverpod, GoRouter, Hive, outbox)  
**Status:** Draft — tick each box when the smoke test passes on `main`.  
**Plan change (W4→W5):** Auth screens use email/password + "Continue with Google" (phone OTP removed).

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S5-1 | "Legal Notice" card + editor + PIN pad | Advocate edits draft; enters 4-digit PIN → summary publishes; client receives push notification | [ ] |
| S5-2 | Lockout UI (wrong PIN 5× → 30-min countdown) | After 5 wrong PIN attempts, lockout screen shows countdown timer; further attempts blocked until expiry | [ ] |
| S5-3 | Client published view (read-only published summaries) | Client sees only `state='published'` summaries; drafts invisible (RLS-enforced) | [ ] |
| S5-4 | Invoice list/detail + record-payment (HTML invoice view) | Invoice renders as HTML (not PDF); recording payment updates `paid_bdt` and state moves toward `paid` | [ ] |
| S5-5 | Offline write: hearing-log form → outbox + `SyncBadge` | Airplane mode: form submits to Hive outbox; `SyncBadge` shows pending count; reconnect flushes queue | [ ] |
| S5-6 | Outbox FIFO worker prototype (100-item cap; SOS accept never queued) | Ops replayed FIFO on reconnect; queue caps at 100 items; `accept_sos` calls RPC live, never enqueued | [ ] |
| S5-7 | Conflict sheet UI starts here (keep mine / use theirs) | Stale write shows conflict modal with both versions; user can choose "Keep mine" or "Use theirs" | [ ] |
| S5-8 | **Auth screens: email/password + "Continue with Google"** | Replaces phone/OTP screens; GoRouter auth shell unchanged; sign-in works on Web + Android | [ ] |

**S5 Done Gate:** Correct PIN → publish; client receives push; 5 wrong PINs → lockout countdown; airplane-mode edit syncs on reconnect; HTML invoice renders; email + Google sign-in works.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Done Rule | Status |
|---|------|-----------|--------|
| S6-1 | Offline product-wide: Hive core reads on all screens | Every core screen (case, timeline, checklist, invoice) works offline from Hive cache | [ ] |
| S6-2 | Outbox across all screens + `SyncBadge` | All mutation screens queue to outbox when offline; `SyncBadge` reflects total pending ops | [ ] |
| S6-3 | Conflict sheet finalized (keep mine / use theirs) | Conflict resolution UI complete for all conflict scenarios; no silent overwrites | [ ] |
| S6-4 | Responsive polish + text scaling 1.0–2.0 final audit | Layouts usable at mobile and desktop breakpoints; text scaling 2.0 does not clip content | [ ] |
| S6-5 | **Signed APK build + release** | `flutter build apk --release` produces signed APK; installs on test Android device | [ ] |
| S6-6 | **Auth screens on release APK (email + Google)** | Email/password and Google sign-in work on the signed APK | [ ] |

**S6 Done Gate:** All core screens work offline; `SyncBadge` shows pending count; conflict sheet resolves all scenarios; signed APK installs on test device.

---

## Commit Message Convention (Albir)
`feat(ui): <description>` / `fix(ui): <description>` / `chore(ui): <description>`  
Example: `feat(ui): PIN pad and lockout UI for HITL publish`
