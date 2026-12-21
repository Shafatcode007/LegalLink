import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/sync_bar.dart';
import 'package:legal_link/app/theme.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/auth/presentation/screens/email_sign_in_screen.dart';
import 'package:legal_link/features/cases/domain/hearing_outbox.dart';
import 'package:legal_link/features/sos/domain/sos_draft.dart';
import 'package:legal_link/features/sos/domain/sos_providers.dart';
import 'package:legal_link/features/sos/presentation/screens/sos_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import 'auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

double _linear(double channel) => channel <= 0.03928
    ? channel / 12.92
    : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();

double _contrastRatio(Color a, Color b) {
  double lum(Color c) =>
      0.2126 * _linear(c.r) + 0.7152 * _linear(c.g) + 0.0722 * _linear(c.b);
  final l1 = math.max(lum(a), lum(b));
  final l2 = math.min(lum(a), lum(b));
  return (l1 + 0.05) / (l2 + 0.05);
}

class _OfflineSosRepository implements SosRepository {
  @override
  Future<ClientSosRequest?> currentOpen() async => null;

  @override
  Future<ClientSosRequest> submit(SosDraft draft) async =>
      throw ClientSosFailure.unavailable;

  @override
  Stream<ClientSosRequest> watch(String requestId, String district) =>
      const Stream.empty();

  @override
  Future<ClientSosRequest> cancel(String requestId) async =>
      throw ClientSosFailure.unavailable;
}

void main() {
  group('TRD §8.8 Accessibility, Contrast & Bundled Bangla Typography', () {
    test('AppColors pairs satisfy WCAG AA/AAA contrast thresholds', () {
      expect(
        _contrastRatio(AppColors.oxford, AppColors.parchment),
        greaterThanOrEqualTo(7.0),
      );
      expect(
        _contrastRatio(AppColors.oxfordSoft, AppColors.parchment),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.white, AppColors.brass),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.white, AppColors.verifiedForest),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.white, AppColors.burgundy),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.burgundy, AppColors.burgundyWash),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.brass, AppColors.parchmentElevated),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('AppTheme bn binds bundled NotoSansBengali >= 16sp / 1.6 height', () {
      final theme = AppTheme.light('bn');
      expect(theme.textTheme.bodyLarge?.fontFamily, 'NotoSansBengali');
      expect(theme.textTheme.bodyLarge?.fontSize, greaterThanOrEqualTo(16));
      expect(theme.textTheme.bodyLarge?.height, 1.6);
      expect(theme.textTheme.bodySmall?.fontSize, greaterThanOrEqualTo(16));
      expect(AppTypography.banglaBody().fontFamily, 'NotoSansBengali');
      expect(AppTypography.banglaBody().height, 1.6);

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: NotoSansBengali'));
      expect(pubspec, contains('NotoSansBengali-Regular.ttf'));
      expect(pubspec, contains('NotoSansBengali-Bold.ttf'));
    });

    testWidgets('reduced-motion disables infinite loader animations cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  GavelBreathingRingLoader(message: 'যাচাই হচ্ছে...'),
                  LegalSkeletonLoader(width: 180, height: 20),
                  BrassArcLoader(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('যাচাই হচ্ছে...'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Web keyboard Tab traverses EmailSignInScreen fields cleanly', (
      tester,
    ) async {
      final repo = WidgetFakeAuthRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: EmailSignInScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final firstFocus = FocusManager.instance.primaryFocus;
      expect(firstFocus, isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final secondFocus = FocusManager.instance.primaryFocus;
      expect(secondFocus, isNotNull);
      expect(secondFocus, isNot(equals(firstFocus)));
    });
  });

  group(
    'W6 Outbox 50-row Warn Banner, Consent Revocation & Offline SOS 109',
    () {
      testWidgets('SyncBar renders 50-row warning banner when 50 ops queued', (
        tester,
      ) async {
        final key = GlobalKey<NavigatorState>();
        final q = HearingOutbox('adv-1', [], (_) async {}, (_) async {});
        addTearDown(q.close);
        q.paused = true;
        for (var i = 0; i < 50; i++) {
          await q.queue('request_update', 'case-$i', {'n': i});
        }

        await tester.pumpWidget(
          ProviderScope(
            overrides: [outboxProvider.overrideWithValue(q)],
            child: MaterialApp(
              navigatorKey: key,
              builder: (context, child) => SyncBar(key, child!),
              home: const Scaffold(body: SizedBox.shrink()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('সতর্কতা: সারি 50/100'), findsOneWidget);
      });

      testWidgets('Consent revocation blocks Keep mine and allows discard', (
        tester,
      ) async {
        final key = GlobalKey<NavigatorState>();
        final q = HearingOutbox(
          'adv-1',
          [],
          (_) async {},
          (_) async => throw StateError('42501 consent_revoked'),
        );
        addTearDown(q.close);
        q.paused = true;
        await q.queue('checklist_items', 'case-1', {'status': 'approved'});
        q.paused = false;
        await q.flush();

        expect(q.consentRevoked, isTrue);
        expect(q.status.blocked, isTrue);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [outboxProvider.overrideWithValue(q)],
            child: MaterialApp(
              navigatorKey: key,
              builder: (context, child) => SyncBar(key, child!),
              home: const Scaffold(body: SizedBox.shrink()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('সম্মতি প্রত্যাহার'), findsOneWidget);
        await tester.tap(find.byType(SyncBadge));
        await tester.pumpAndSettle();

        expect(find.textContaining('Keep mine'), findsNothing);
        final discard = find.textContaining('Discard');
        expect(discard, findsOneWidget);
        await tester.ensureVisible(discard);
        await tester.tap(discard);
        await tester.pumpAndSettle();

        expect(q.rows, isEmpty);
        expect(q.consentRevoked, isFalse);
      });

      testWidgets(
        'Offline SOS failure surfaces 109 helpline action in capture sheet',
        (tester) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appModeProvider.overrideWithValue(AppMode.demo),
                sosRepositoryProvider.overrideWithValue(
                  _OfflineSosRepository(),
                ),
              ],
              child: const MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: SosCaptureSheet(contactPhone: '01711223344'),
                ),
              ),
            ),
          );
          await tester.pump();

          await tester.enterText(
            find.byType(TextFormField).at(0),
            'করিম মিয়া',
          );
          await tester.enterText(
            find.byType(TextFormField).at(1),
            'ধানমন্ডি থানা',
          );
          await tester.enterText(find.byType(TextFormField).at(2), 'ঢাকা');
          await tester.pump();

          final sendBtn = find.byType(AppButton).last;
          await tester.ensureVisible(sendBtn);
          await tester.tap(sendBtn);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(find.byType(SosPhoneAction), findsOneWidget);
        },
      );
    },
  );
}
