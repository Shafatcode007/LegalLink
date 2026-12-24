import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/sos/presentation/widgets/hold_to_confirm_sos_button.dart';
import 'package:legal_link/l10n/app_localizations.dart';

/// BB-F3-003 — Hold-to-Arm SOS Button Boundary Value Analysis (BVA).
///
/// Verifies exact threshold behavior around `HoldToConfirmSosButton.holdDuration`
/// (600 ms): holds at 0 ms, 300 ms, and 599 ms cancel silently (0 confirmations),
/// while holds at 600 ms and 1000 ms arm and invoke `onConfirmed` exactly once.
void main() {
  Future<int> runHoldBva(WidgetTester tester, int holdMs) async {
    var confirmations = 0;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          locale: const Locale('bn'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: HoldToConfirmSosButton(onConfirmed: () => confirmations++),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final center = tester.getCenter(find.byType(HoldToConfirmSosButton));
    final gesture = await tester.startGesture(center);
    if (holdMs > 0) {
      await tester.pump(Duration(milliseconds: holdMs));
    }
    await gesture.up();
    await tester.pump();
    // Advance well past 600ms after release to ensure a cancelled hold never fires late.
    await tester.pump(const Duration(milliseconds: 800));
    return confirmations;
  }

  group('BB-F3-003: HoldToConfirmSosButton 600 ms BVA', () {
    for (final ms in [0, 300, 599]) {
      testWidgets('hold for $ms ms (< 600 ms) cancels silently', (
        tester,
      ) async {
        expect(await runHoldBva(tester, ms), 0);
        expect(tester.takeException(), isNull);
      });
    }

    for (final ms in [600, 1000]) {
      testWidgets('hold for $ms ms (>= 600 ms) arms exactly once', (
        tester,
      ) async {
        expect(await runHoldBva(tester, ms), 1);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
