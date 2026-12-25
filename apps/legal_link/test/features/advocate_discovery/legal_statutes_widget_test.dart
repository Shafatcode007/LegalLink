import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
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

/// Chained autoDispose providers need explicit pump cycles (pumpAndSettle
/// alone can return while a zero-duration timer is still pending).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }
}

Future<void> _search(
  WidgetTester tester,
  String number, {
  String buttonLabel = 'মামলার তথ্য খুঁজুন',
}) async {
  await tester.enterText(find.byType(TextField).first, number);
  await tester.pumpAndSettle();
  final cta = find.text(buttonLabel);
  if (cta.evaluate().isEmpty) {
    for (var i = 0; i < 30 && cta.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }
  await tester.tap(cta.last);
  await settle(tester);
}

Future<void> _openLookup(WidgetTester tester) async {
  _go(tester, '/cases/lookup');
  await tester.pumpAndSettle();
}

const _launcherChannel = MethodChannel('plugins.flutter.io/url_launcher');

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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_launcherChannel, null);
  });

  group('Applicable laws across lookup tiers', () {
    testWidgets('own_case shows statutes for the case type', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      await _openLookup(tester);

      await _search(tester, 'GR-124/2026');
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      // bail catalog rank 1 (mock parity)
      expect(
        find.text('The Code of Criminal Procedure, 1898, 1898'),
        findsWidgets,
      );
      expect(
        find.textContaining('সর্বশেষ সমন্বিত পাঠ যাচাই করুন'),
        findsOneWidget,
      );
    });

    testWidgets('public_record shows statutes + review badge + amendment', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      await _openLookup(tester);

      await _search(tester, 'CR-455/2026');
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      expect(find.text('2026 যাচাই বাকি'), findsWidgets);
      expect(
        find.text('অধ্যাদেশ, ২০২৫ (act id 1549) দ্বারা সংশোধিত।'),
        findsWidgets,
      );
    });

    testWidgets('not_found WITH hint shows statutes; WITHOUT hint hides them', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      await _openLookup(tester);
      await _search(tester, 'ZZ-9/2026');
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsNothing);

      _go(tester, '/cases/lookup');
      await tester.pumpAndSettle();
      await _search(tester, 'GR-999/2026');
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      expect(find.text('The Penal Code, 1860, 1860'), findsWidgets);
    });

    testWidgets('English locale renders statutes copy', (tester) async {
      await pumpApp(tester, role: UserRole.client, language: 'en');
      await _openLookup(tester);
      await _search(tester, 'BB-2201/2026', buttonLabel: 'Find Case Details');
      expect(find.text('Applicable Laws'), findsOneWidget);
      expect(
        find.textContaining('verify the latest consolidated text'),
        findsOneWidget,
      );
    });
  });

  group('Statute link launching', () {
    testWidgets('tap opens bdlaws via url_launcher (channel mocked)', (
      tester,
    ) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_launcherChannel, (call) async {
            calls.add(call);
            return true;
          });
      await pumpApp(tester, role: UserRole.client);
      await _openLookup(tester);
      await _search(tester, 'GR-124/2026');

      await tester.tap(
        find.text('The Code of Criminal Procedure, 1898, 1898').last,
      );
      await settle(tester);

      expect(calls, isNotEmpty);
      expect(
        find.text('লিংক খোলা যায়নি — bdlaws.minlaw.gov.bd-এ সরাসরি যান।'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('launch failure degrades to the Bangla snackbar', (
      tester,
    ) async {
      // Simulate the real "cannot open" outcome deterministically: the
      // launcher channel answers false. (Without ANY handler the test-env
      // future simply never resolves — a harness artifact, not device
      // behaviour; on-device failures throw or return false and are both
      // covered by the production catch.)
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_launcherChannel, (call) async => false);
      await pumpApp(tester, role: UserRole.client);
      await _openLookup(tester);
      await _search(tester, 'GR-124/2026');

      await tester.tap(
        find.text('The Code of Criminal Procedure, 1898, 1898').last,
      );
      await settle(tester);

      expect(
        find.text('লিংক খোলা যায়নি — bdlaws.minlaw.gov.bd-এ সরাসরি যান।'),
        findsOneWidget,
      );
    });
  });

  group('A11y & overflow gate', () {
    testWidgets('statutes render at textScale 2.0 / 360px without overflow', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        textScale: 2.0,
        surface: const Size(360, 3600),
      );
      await _openLookup(tester);
      await _search(tester, 'GR-999/2026');

      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      expect(find.text('2026 যাচাই বাকি'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MinTapTarget wraps every statute tile', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      await _openLookup(tester);
      await _search(tester, 'GR-124/2026');

      final titleFinder = find.text(
        'The Code of Criminal Procedure, 1898, 1898',
      );
      expect(titleFinder, findsWidgets);
      expect(
        find.ancestor(of: titleFinder, matching: find.byType(MinTapTarget)),
        findsWidgets,
      );
    });
  });
}
