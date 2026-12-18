# Sprint 5 Flutter verification

Run from `apps/legal_link`. Use synthetic hearing notes and test invoices on a QA project. The live actions below write data. Do not run them against a shared production account.

## Local checks

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test
dart run tool/check_role_b_rules.dart
flutter analyze
flutter test test/sprint5_test.dart test/sprint5_contract_test.dart
flutter test
flutter run -d chrome
```

Demo mode has in-memory notices and invoices. The demo PIN is `1234`. With no Worker configured, the editor uses redacted notes as its fallback. Switch the case offline in demo mode to hold hearing writes until the switch is turned off. Pending writes persist in Hive per account. Demo data held in memory resets when the process restarts.

## Live dependencies

Use `flutter run -d chrome --dart-define-from-file=.env.local` or replace chrome with the Android device ID. The ignored file uses `USE_SUPABASE_AUTH=true`, `SUPABASE_URL`, `SUPABASE_ANON_KEY` (the publishable key) and `WORKER_BASE_URL` for the approved AI gateway. Never put service credentials in a Flutter build.

For device notifications, supply public Firebase client settings via `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_SENDER_ID`, and the platform-specific `FIREBASE_APP_ID`. Web also needs the public `FIREBASE_VAPID_KEY` and HTTPS or localhost. Enable notifications from the bell in the client's notice list. The app registers an FCM token in the client profile. The backend sender must deliver the queued notification with string data fields `case_id` and `summary_id` and a generic notification title and body for background display. Never include hearing notes or the PIN. The foreground app also checks the signed-in client's notification rows every 30 seconds. A database row alone does not demonstrate device delivery.

The backend must expose the W4 hearing and W5 billing migrations, plus an assigned advocate with a configured PIN and a client on the same case. Use a sent invoice. A CLI management login does not provide an app session.

## QA checks

| ID | Action and expected result |
|---|---|
| S5-1 | Open a case, select আইনি নোটিশ, enter notes, generate and edit a draft, then publish with the correct PIN. Confirm the client's device receives a single notification and the final text appears. Check whether the provider used fallback. |
| S5-2 | With a disposable test advocate, enter five bad PINs. Reopen the editor and verify the server lock persists, counts down and expires. |
| S5-3 | Compare advocate and client accounts. The client sees only published final text. Verify direct database denial separately with the RLS suite. |
| S5-4 | Open বিল ও পরিশোধ, inspect the HTML invoice and record a partial then final payment. Check the updated balance after reopening. Avoid resubmitting if a receipt is uncertain. |
| S5-5 | Disconnect after opening a case, submit a hearing, confirm the queued count, restart and reconnect. Check the timeline and server for a single hearing. |
| S5-6 | Submit in sequence. Check the 100-item ceiling and FIFO order. SOS acceptance remains a live operation. |
| S5-7 | Open an invoice on two devices. Record a partial payment on one, then submit from the stale screen. Compare balances. Keeping the entry requires fresh confirmation. Choosing the server version clears the entry. Also compare changed notice drafts. |

## Known boundaries

The hearing RPC assigns IDs and has no idempotency key. Replay compares matching hearings against the IDs present before the first attempt. Concurrent identical entries or a delayed commit can still require reconciliation. The payment RPC checks the invoice version atomically. Notice conflicts are checked before publishing, but the publish RPC has no expected-version argument. The automated contract tests use simulated HTTP responses and do not verify hosted RLS, Firebase delivery or the live AI provider.
