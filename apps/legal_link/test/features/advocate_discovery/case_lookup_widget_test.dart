import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/presentation/screens/case_lookup_screen.dart';
import 'package:legal_link/features/advocate_discovery/presentation/screens/new_case_screen.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
import 'package:legal_link/features/cases/domain/entities/case_detail.dart';
import 'package:legal_link/features/cases/presentation/screens/case_detail_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

WidgetFakeAuthRepository _fakeAuth(UserRole role, {String language = 'bn'}) {
  return WidgetFakeAuthRepository()
    ..verifiedPhone = '+8801700000001'
    ..currentUser = AppUser(
      id: 'test-user',
      phone: '+8801700000001',
      fullName: role == UserRole.client ? 'ক্লায়েন্ট ক' : 'এডভোকেট রহমান',
      language: language,
      role: role,
    );
}

Future<void> pumpApp(
  WidgetTester tester, {
  required UserRole role,
  String language = 'bn',
  MockAdvocateDiscoveryRepository? repo,
  StubCaseRepository? caseRepo,
  double textScale = 1.0,
  Size surface = const Size(1000, 2400),
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(
    overrides: [
      ...createDiOverrides(
        advocateDiscoveryRepository: repo,
        caseRepository: caseRepo ?? StubCaseRepository(),
      ),
      appModeProvider.overrideWithValue(AppMode.demo),
      authRepositoryProvider.overrideWithValue(
        _fakeAuth(role, language: language),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const AinSohayApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _go(WidgetTester tester, String location) {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AinSohayApp)),
  );
  container.read(routerProvider).go(location);
}

CaseDetail _stubCase(String id) => CaseDetail(
  id: id,
  caseNumber: 'GR-9/2026',
  clientId: 'test-user',
  caseType: 'bail',
  court: 'Dhaka CMM Court 1',
  district: 'Dhaka',
  hearings: [],
);

bool _chipSelected(WidgetTester tester, String label) {
  final chip = tester.widget<ChoiceChip>(
    find.ancestor(of: find.text(label), matching: find.byType(ChoiceChip)),
  );
  return chip.selected;
}

/// Chained autoDispose providers (lookup → matched specialists) need
/// explicit pump cycles: pumpAndSettle alone can return while a
/// zero-duration timer is still pending.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }
}

/// Taps the lookup CTA after entering [number]. Off-screen CTAs (narrow
/// surfaces) are scrolled into view first — lazy ListViews only build
/// viewport-range widgets.
Future<void> _search(
  WidgetTester tester,
  String number, {
  String buttonLabel = 'মামলার তথ্য খুঁজুন',
}) async {
  await tester.enterText(find.byType(TextField).first, number);
  await tester.pumpAndSettle();
  final cta = find.text(buttonLabel);
  if (cta.evaluate().isEmpty) {
    // Lazy ListView: drag the page until the CTA materialises.
    for (var i = 0; i < 30 && cta.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }
  await tester.tap(cta.last);
  await settle(tester);
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });
  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });

  group('Route order & guards', () {
    testWidgets('/cases/lookup is never swallowed by /cases/:caseId', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      expect(find.byType(CaseLookupScreen), findsOneWidget);
      expect(find.byType(CaseDetailScreen), findsNothing);
      expect(find.text('মামলা নম্বর দিয়ে খুঁজুন'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('client home exposes the lookup entry point', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      _go(tester, '/home');
      await tester.pumpAndSettle();

      expect(find.text('মামলা নম্বর দিয়ে খুঁজুন'), findsWidgets);
      await tester.tap(find.text('মামলা নম্বর দিয়ে খুঁজুন').last);
      await tester.pumpAndSettle();
      expect(find.byType(CaseLookupScreen), findsOneWidget);
    });

    testWidgets('advocate home stays untouched (no lookup entry)', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.advocate);
      _go(tester, '/home');
      await tester.pumpAndSettle();

      expect(find.text('মামলা নম্বর দিয়ে খুঁজুন'), findsNothing);
      expect(find.text('আইনজীবী খুঁজুন'), findsNothing);
    });

    testWidgets('/cases/new prefill params populate fields without ?caseId=', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      _go(
        tester,
        '/cases/new?caseNumber=GR-9%2F2026&type=bail&district=Dhaka'
        '&court=CMM%20One',
      );
      await tester.pumpAndSettle();

      expect(find.byType(NewCaseScreen), findsOneWidget);
      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields.first.controller?.text, 'GR-9/2026');
      expect(fields.toList()[1].controller?.text, 'Dhaka');
      expect(fields.toList()[2].controller?.text, 'CMM One');
      expect(_chipSelected(tester, 'জামিন'), isTrue);
      final save = tester.widget<AppButton>(find.byType(AppButton).last);
      expect(save.onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('Tier 1 — own case', () {
    testWidgets('normalized match renders badge + Open Case CTA', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        caseRepo: StubCaseRepository(
          initialCases: {'mock-case-1': _stubCase('mock-case-1')},
        ),
      );
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      await _search(tester, 'gr-124/2026');
      expect(find.text('আপনার নিজের মামলা'), findsOneWidget);
      expect(find.text('GR-124/2026'), findsWidgets);
      expect(find.text('মামলা খুলুন'), findsOneWidget);

      await tester.tap(find.text('মামলা খুলুন'));
      await settle(tester);
      expect(find.byType(CaseDetailScreen), findsOneWidget);
    });
  });

  group('Tier 2 — public snapshot', () {
    testWidgets('badges, synced date, matched specialists and add CTA', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        caseRepo: StubCaseRepository(
          initialCases: {
            'mock-case-from-record-1': _stubCase('mock-case-from-record-1'),
          },
        ),
      );
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      await _search(tester, 'BB-2201/2026');
      expect(find.text('পাবলিক কজ-লিস্ট স্ন্যাপশট'), findsOneWidget);
      expect(find.text('ডেমো নমুনা তথ্য'), findsOneWidget);
      expect(find.text('সিংক: 2026-01-15'), findsOneWidget);
      expect(find.text('শুনানি চলছে'), findsOneWidget);
      expect(find.text('2026-02-02'), findsOneWidget);
      expect(find.text('Demo Public Cause-List Snapshot'), findsOneWidget);

      // bail + Dhaka matches mock-adv-1 only.
      expect(find.text('Karim Rahman'), findsOneWidget);
      expect(find.text('Nasrin Akter'), findsNothing);
      expect(find.text('টাকা 5,000 – 15,000'), findsOneWidget);
      expect(find.byType(VerifiedBadge), findsWidgets);

      await tester.tap(find.text('আমার মামলায় যোগ করুন ও আইনজীবী খুঁজুন'));
      await settle(tester);
      expect(
        find.text('স্ন্যাপশটটি আপনার মামলা তালিকায় যোগ হয়েছে'),
        findsOneWidget,
      );
      expect(find.byType(CaseDetailScreen), findsOneWidget);
    });
  });

  group('Tier 3 — not found', () {
    testWidgets('unknown prefix: editable chips gate the post-as-new CTA', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      await _search(tester, 'ZZ-9/2026');
      expect(
        find.text('পাবলিক রেকর্ডে এই মামলা নম্বরটি পাওয়া যায়নি'),
        findsOneWidget,
      );
      expect(find.text('ZZ-9/2026'), findsWidgets);
      var save = tester.widget<AppButton>(find.byType(AppButton).last);
      expect(save.onPressed, isNull);

      await tester.tap(find.text('শ্রম'));
      await settle(tester);
      save = tester.widget<AppButton>(find.byType(AppButton).last);
      expect(save.onPressed, isNotNull);

      await tester.tap(
        find.text('নতুন মামলা হিসেবে পোস্ট করুন ও বিশেষজ্ঞ খুঁজুন'),
      );
      await settle(tester);
      expect(find.byType(NewCaseScreen), findsOneWidget);
      final numberField = tester
          .widgetList<TextField>(find.byType(TextField))
          .first;
      expect(numberField.controller?.text, 'ZZ-9/2026');
      expect(_chipSelected(tester, 'শ্রম'), isTrue);
    });

    testWidgets('known prefix preselects the suggested type', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      await _search(tester, 'GR-999/2026');
      expect(
        find.text('পাবলিক রেকর্ডে এই মামলা নম্বরটি পাওয়া যায়নি'),
        findsOneWidget,
      );
      expect(_chipSelected(tester, 'ফৌজদারি'), isTrue);
      final save = tester.widget<AppButton>(find.byType(AppButton).last);
      expect(save.onPressed, isNotNull);
    });
  });

  group('Errors are never not_found', () {
    testWidgets('offline shows error card + Retry; retry recovers', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        repo: MockAdvocateDiscoveryRepository(
          lookupFailures: [StateError('network_offline')],
        ),
      );
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      await _search(tester, 'BB-2201/2026');
      expect(
        find.text('ইন্টারনেট সংযোগ নেই — আবার চেষ্টা করুন।'),
        findsOneWidget,
      );
      expect(
        find.text('পাবলিক রেকর্ডে এই মামলা নম্বরটি পাওয়া যায়নি'),
        findsNothing,
      );

      await tester.tap(find.text('আবার চেষ্টা করুন'));
      await settle(tester);
      expect(find.text('ডেমো নমুনা তথ্য'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('too-short input is rejected locally before any request', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'a');
      await tester.pumpAndSettle();
      await tester.tap(find.text('মামলার তথ্য খুঁজুন'));
      await tester.pumpAndSettle();

      expect(find.text('মামলার নম্বর কমপক্ষে ২ অক্ষর হতে হবে'), findsOneWidget);
      expect(
        find.text('পাবলিক রেকর্ডে এই মামলা নম্বরটি পাওয়া যায়নি'),
        findsNothing,
      );
    });
  });

  group('Localization, scaling & widths', () {
    testWidgets('English locale renders lookup copy', (tester) async {
      await pumpApp(tester, role: UserRole.client, language: 'en');
      _go(tester, '/home');
      await tester.pumpAndSettle();
      expect(find.text('Find Case by Number'), findsWidgets);

      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();
      expect(find.text('Find Case Details by Case Number'), findsOneWidget);

      await _search(tester, 'BB-2201/2026', buttonLabel: 'Find Case Details');
      expect(find.text('Public cause-list snapshot'), findsOneWidget);
      expect(find.text('Demo sample data'), findsOneWidget);
      expect(find.text('Synced: 2026-01-15'), findsOneWidget);
      expect(find.text('Hearing ongoing'), findsOneWidget);
    });

    testWidgets('publicRecord state survives textScale 2.0 at 360px', (
      tester,
    ) async {
      // Tall virtual surface (suite convention): the gate is the NARROW
      // WIDTH + large text, not vertical scrolling.
      await pumpApp(
        tester,
        role: UserRole.client,
        textScale: 2.0,
        surface: const Size(360, 3600),
      );
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _search(tester, 'BB-2201/2026');
      expect(find.text('ডেমো নমুনা তথ্য'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('wide 1280px layout renders without exceptions', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        surface: const Size(1280, 900),
      );
      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();
      await _search(tester, 'LC-12/2026');
      expect(find.text('LC-12/2026'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
