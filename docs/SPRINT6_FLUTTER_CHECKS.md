# Sprint 6 Flutter verification

Run these checks from `apps/legal_link` on a development machine with the project Flutter SDK.

```sh
dart format --output=none --set-exit-if-changed lib test
dart run tool/check_role_b_rules.dart
flutter analyze
flutter test
```

## Offline pilot

Use a test account and synthetic data on a trusted device. Hive retains account-specific records on disk. A first visit online is required to populate each cache.

| Check | Expected result |
| --- | --- |
| Open a case, timeline, checklist and invoice, disconnect, then restart with the same session | Previously fetched records remain available. Client notices contain only published text. |
| Switch accounts and retry offline | The second account cannot view the first account's cached rows or pending operations. |
| Save a hearing, checklist decision, notice draft, payment or update request during a connection failure | The banner displays the total pending count. Reconnect and verify each entry on the server. |
| Change the same checklist item on a second device before reconnecting | Replay pauses. Open the banner and compare both versions. Test both choices on separate attempts. |
| Change the invoice version on a second device | Verify receipts before choosing Keep mine. Choosing it submits the amount against the new version. Use theirs discards the queued payment. |
| Disconnect during PIN publication or SOS acceptance | Neither action enters the outbox. No PIN is persisted. |
| Open invoice and conflict review at 360, 600 and 1280 logical pixels with normal and double text | Review both choices and scroll to the final action. |

The automated tests use local fixtures. Live two-device tests, backend authorization checks and team pilot sign-off require separate verification.

## Android pilot

Configure an ignored `android/key.properties` with `storeFile` relative to the Android project, `keyAlias`, `storePassword` and `keyPassword`. Keep the pilot keystore and its backup private. Without that configuration the release variant is unsigned.

```sh
flutter build apk --release --dart-define=USE_SUPABASE_AUTH=true
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -W -n com.legallink.legal_link/.MainActivity
```

Release builds must run in live-auth mode (W6 freeze §3.1): omitting `--dart-define=USE_SUPABASE_AUTH=true` ships a demo-mode app with no backend wiring — the same applies to the Gradle equivalent below. Confirm the configured environment and signing certificate before distribution.

For Windows installations with a separate JDK 21 and a pub cache on another drive, the Gradle equivalent from `android` is `gradlew.bat :app:assembleRelease -Pkotlin.incremental=false -Pkotlin.compiler.execution.strategy=in-process --max-workers=2` (the same live-auth define must be forwarded to the Gradle invocation as well).
