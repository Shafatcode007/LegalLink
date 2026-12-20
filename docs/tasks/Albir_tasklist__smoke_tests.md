# LegalLink — Member 3 (Frontend/UI Lead) Smoke Test List
**Sprints:** W4 + W5 + W6  
**Owner:** Member 3 — Frontend & Offline UI Lead (Flutter Web + Android, Riverpod, GoRouter, Hive, outbox)  
**Status:** Draft — mark each checkbox when the smoke test passes on `main`.

---

## Sprint 4 — W4: Real AI + Timeline + Offline Read Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S4-1 | Case detail + timeline screens (mobile + responsive web) | Case page loads on Web (`< 600px` and `>= 600px`) and Android; timeline shows hearings chronologically | [ ] |
| S4-2 | Hearing-log form with Bangla voice-to-text dictation | `speech_to_text` (bn-BD) converts spoken Bangla to text; hearing saved after dictation | [ ] |
| S4-3 | Client read-only view + empty/loading states | Client sees only `published_at IS NOT NULL` hearings; empty state shows when no hearings exist; loading spinner during fetch | [ ] |
| S4-4 | Accessibility baseline (48 dp, Bangla semantics, scale 1.0–2.0) | Every tappable widget ≥ 48×48 dp; Bangla semantic labels present; UI does not break at `textScaleFactor` 2.0 | [ ] |
| S4-5 | Offline spike: case-detail read from Hive cache | Airplane mode shows last-cached case detail; "showing cached data" badge visible | [ ] |
| S4-6 | Triage Q&A form (Bangla) wired to real AI endpoint (replace stub) | Submitting Bangla answers calls `/v1/ai/triage` (not hardcoded); checklist items populate from response | [ ] |
| S4-7 | Checklist UI states (`suggested_pending_advocate → approved`) | New item shows "Suggested"; advocate taps approve → status changes to "Approved by your lawyer" | [ ] |
| S4-8 | GoRouter routes `/triage`, `/checklist`, `/cases/:caseId/checklist` | Navigating to each route loads correct screen; role guards block unauthorized access | [ ] |

**Sprint 4 Done Gate:** All S4 checkboxes checked; no `TODO`/`FIXME` in demo path; both form factors ready by Thursday 6pm.

---

## Sprint 5 — W5: HITL Publish + Billing (HTML) + Offline Write Spike

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S5-1 | "Legal Notice" card + editor + PIN pad | Advocate edits draft; enters 4-digit PIN → summary publishes; client receives push notification | [ ] |
| S5-2 | Lockout UI (wrong PIN 5× → 30-min countdown) | After 5 wrong PIN attempts, lockout screen shows countdown timer; further attempts blocked until expiry | [ ] |
| S5-3 | Client published view (read-only published summaries) | Client sees only `state = 'published'` summaries; drafts invisible (RLS-enforced) | [ ] |
| S5-4 | Invoice list/detail + record-payment (HTML invoice view) | Invoice renders as HTML (not PDF); recording payment updates `paid_bdt` and state moves toward `paid` | [ ] |
| S5-5 | Offline write: hearing-log form → outbox + `SyncBadge` | Airplane mode: form submits to Hive outbox; `SyncBadge` shows pending count; reconnect flushes queue | [ ] |
| S5-6 | Outbox FIFO worker prototype (100-item cap, **SOS accept never queued**) | Ops are replayed FIFO on reconnect; queue caps at 100 items; `accept_sos` calls RPC live, never enqueued | [ ] |
| S5-7 | Conflict sheet UI starts here (keep mine / use theirs) | Stale write shows conflict modal with both versions; user can choose "Keep mine" or "Use theirs" | [ ] |

**Sprint 5 Done Gate:** All S5 checkboxes checked; draft-invisibility + PIN-lockout tests green; HTML invoice renders.

---

## Sprint 6 — W6: Offline Product-Wide + Release + All Gates

| # | Task | Smoke Test / Done Rule | Status |
|---|------|------------------------|--------|
| S6-1 | Offline product-wide: Hive core reads on all screens | Every core screen (case, timeline, checklist, invoice) works offline from Hive cache | [ ] |
| S6-2 | Outbox across all screens + `SyncBadge` | All mutation screens queue to outbox when offline; `SyncBadge` reflects total pending ops | [ ] |
| S6-3 | **Conflict sheet** finalized (keep mine / use theirs) | Conflict resolution UI complete for all conflict scenarios; no silent overwrites | [ ] |
| S6-4 | Responsive polish + text scaling 1.0–2.0 final audit | Layouts usable at mobile and desktop breakpoints; text scaling 2.0 does not clip content | [ ] |
| S6-5 | **Signed APK** build + release | `flutter build apk --release` produces signed APK; installs on test Android device | [ ] |

**Sprint 6 Done Gate:** All S6 checkboxes checked; `G-4.1` 20-step pilot passes; `G-4.3` RLS denial proof captured; Web + APK ready.

---

**Overall Done:** All 4 sprint sections complete and signed off by Member 4 (QA/Ops Lead).
