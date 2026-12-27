import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/client_case.dart';
import 'package:legal_link/features/advocate_discovery/presentation/screens/advocates_screen.dart';
import 'package:legal_link/features/advocate_discovery/presentation/screens/new_case_screen.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/my_advocate_requests_section.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/request_advocate_sheet.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/unassigned_case_card.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
import 'package:legal_link/features/cases/domain/entities/case_detail.dart';
import 'package:legal_link/features/cases/presentation/screens/case_detail_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

const _seedCases = [
  ClientCaseBrief(
    id: 'mock-case-1',
    caseType: 'bail',
    caseNumber: 'GR-124/2026',
    district: 'Dhaka',
    court: 'Dhaka CMM Court 1',
  ),
];

AdvocateRequest _pendingRequest() => const AdvocateRequest(
  id: 'mock-req-1',
  caseId: 'mock-case-1',
  clientId: 'mock-client',
  advocateId: 'mock-adv-1',
  advocateName: 'Karim Rahman',
  status: AdvocateRequestStatus.pending,
  caseNumber: 'GR-124/2026',
  caseType: 'bail',
  caseDistrict: 'Dhaka',
  caseCourt: 'Dhaka CMM Court 1',
);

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
}) async {
  // Tall surface so long client screens render without off-screen taps.
  tester.view.physicalSize = const Size(1000, 2400);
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

void main() {
  testWidgets(
    'case discovery uses the saved category after filters are cleared',
    (tester) async {
      final repo = MockAdvocateDiscoveryRepository(cases: [..._seedCases]);
      await pumpApp(tester, role: UserRole.client, language: 'en', repo: repo);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container
          .read(routerProvider)
          .go('/advocates?requestCaseId=mock-case-1&type=family');
      await tester.pumpAndSettle();
      expect(find.text('Karim Rahman'), findsOneWidget);
      expect(find.text('Nasrin Akter'), findsNothing);
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();
      expect(find.text('Karim Rahman'), findsOneWidget);
      expect(find.text('Nasrin Akter'), findsNothing);
    },
  );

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

  group('Client home discovery entries', () {
    testWidgets('shows Find an Advocate, Post a Case and request chips', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        repo: MockAdvocateDiscoveryRepository(requests: [_pendingRequest()]),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();

      expect(find.text('আইনজীবী খুঁজুন'), findsWidgets);
      expect(find.text('নতুন মামলা পোস্ট করুন'), findsOneWidget);
      expect(find.text('আমার আইনজীবী অনুরোধ'), findsOneWidget);
      expect(find.text('অপেক্ষমাণ'), findsWidgets);
      expect(find.textContaining('GR-124/2026'), findsWidgets);
      expect(find.textContaining('Karim Rahman'), findsWidgets);
      expect(find.text('অনুরোধ বাতিল'), findsOneWidget);
    });

    testWidgets('Find an Advocate CTA navigates to the directory', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();

      await tester.tap(find.text('আইনজীবী খুঁজুন').last);
      await tester.pumpAndSettle();
      expect(find.byType(AdvocatesScreen), findsOneWidget);
      expect(find.text('Karim Rahman'), findsOneWidget);
    });

    testWidgets('advocate home is unaffected', (tester) async {
      await pumpApp(tester, role: UserRole.advocate);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();

      expect(find.text('আইনজীবী খুঁজুন'), findsNothing);
      expect(find.text('নতুন মামলা পোস্ট করুন'), findsNothing);
      expect(find.byType(MyAdvocateRequestsSection), findsNothing);
    });

    testWidgets('cancel flow confirms then flips the chip to cancelled', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        repo: MockAdvocateDiscoveryRepository(requests: [_pendingRequest()]),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();

      await tester.tap(find.text('অনুরোধ বাতিল'));
      await tester.pumpAndSettle();
      expect(find.text('অনুরোধটি বাতিল করবেন?'), findsOneWidget);
      await tester.tap(find.text('হ্যাঁ, বাতিল করুন'));
      await tester.pumpAndSettle();
      expect(find.text('বাতিল'), findsWidgets);
    });
  });

  group('Advocate directory', () {
    testWidgets('renders verified cards, fee range, explainer, no win-rate', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/advocates');
      await tester.pumpAndSettle();

      expect(find.text('Karim Rahman'), findsOneWidget);
      expect(find.text('Nasrin Akter'), findsOneWidget);
      expect(find.byType(VerifiedBadge), findsWidgets);
      expect(find.text('টাকা 5,000 – 15,000'), findsOneWidget);
      expect(
        find.text('মামলার ধরন, আদালত ও অভিজ্ঞতা অনুযায়ী সাজানো'),
        findsOneWidget,
      );
      expect(find.textContaining('win rate'), findsNothing);
      expect(find.textContaining('win-rate'), findsNothing);
      expect(find.byType(MinTapTarget), findsWidgets);
    });

    testWidgets('pre-filtered presets narrow the directory', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/advocates?type=bail&district=Dhaka');
      await tester.pumpAndSettle();

      expect(find.text('Karim Rahman'), findsOneWidget);
      expect(find.text('Nasrin Akter'), findsNothing);
    });

    testWidgets('empty state offers clear filters', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        repo: MockAdvocateDiscoveryRepository(advocates: const []),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/advocates');
      await tester.pumpAndSettle();

      expect(find.text('কোনো আইনজীবী পাওয়া যায়নি'), findsOneWidget);
      expect(find.text('ফিল্টার পরিষ্কার করুন'), findsWidgets);
    });
  });

  group('Request advocate sheet', () {
    Future<void> openSheet(WidgetTester tester) async {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/advocates/mock-adv-1');
      await tester.pumpAndSettle();
      await tester.tap(find.text('আইনজীবী অনুরোধ করুন'));
      await tester.pumpAndSettle();
      expect(find.byType(RequestAdvocateSheet), findsOneWidget);
    }

    testWidgets('offers existing-case and new-case options', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      await openSheet(tester);
      expect(find.text('বিদ্যমান মামলা নির্বাচন করুন'), findsOneWidget);
      expect(find.text('নতুন মামলা তৈরি করুন'), findsOneWidget);
      expect(find.text('GR-124/2026'), findsWidgets);
    });

    testWidgets('existing case submit navigates to the case', (tester) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        repo: MockAdvocateDiscoveryRepository(
          cases: [
            ..._seedCases,
            const ClientCaseBrief(
              id: 'different-type',
              caseType: 'family',
              caseNumber: 'FAMILY-1',
            ),
          ],
        ),
      );
      await openSheet(tester);
      expect(find.text('FAMILY-1'), findsNothing);

      await tester.tap(find.text('GR-124/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('অনুরোধ পাঠান'));
      await tester.pumpAndSettle();

      expect(find.byType(CaseDetailScreen), findsOneWidget);
      expect(
        find.text(
          'অনুরোধ পাঠানো হয়েছে। আইনজীবী সাড়া দিলে আপনি জানতে পারবেন।',
        ),
        findsOneWidget,
      );
    });

    testWidgets('new case with case_number submits atomically', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      await openSheet(tester);

      await tester.tap(find.text('নতুন মামলা তৈরি করুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('জামিন'));
      await tester.pumpAndSettle();
      final numberField = find.byType(TextField).at(1);
      await tester.enterText(numberField, 'GR-77/2026');
      await tester.pumpAndSettle();
      await tester.tap(find.text('অনুরোধ পাঠান'));
      await tester.pumpAndSettle();

      expect(find.byType(CaseDetailScreen), findsOneWidget);
    });

    testWidgets('duplicate pending request shows the Bangla error', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        repo: MockAdvocateDiscoveryRepository(
          cases: _seedCases,
          requests: [_pendingRequest()],
        ),
      );
      await openSheet(tester);

      await tester.tap(find.text('GR-124/2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('অনুরোধ পাঠান'));
      await tester.pumpAndSettle();

      expect(
        find.text('এই আইনজীবীর সাথে আপনার অনুরোধ ইতিমধ্যে অপেক্ষমাণ আছে।'),
        findsOneWidget,
      );
      expect(find.byType(CaseDetailScreen), findsNothing);
    });
  });

  group('Post a case screen', () {
    testWidgets('save is disabled until a case type is chosen', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/cases/new');
      await tester.pumpAndSettle();

      expect(find.byType(NewCaseScreen), findsOneWidget);
      final save = tester.widget<AppButton>(find.byType(AppButton).last);
      expect(save.onPressed, isNull);

      await tester.tap(find.text('জামিন'));
      await tester.pumpAndSettle();
      final enabled = tester.widget<AppButton>(find.byType(AppButton).last);
      expect(enabled.onPressed, isNotNull);
    });

    testWidgets('valid save navigates to the new case detail', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/cases/new');
      await tester.pumpAndSettle();

      await tester.tap(find.text('জামিন'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), 'GR-88/2026');
      await tester.pumpAndSettle();
      await tester.tap(find.text('মামলা সংরক্ষণ করুন ও আইনজীবী খুঁজুন'));
      await tester.pumpAndSettle();

      expect(find.byType(CaseDetailScreen), findsOneWidget);
      expect(find.text('মামলা সংরক্ষণ করা হয়েছে'), findsOneWidget);
    });
  });

  group('Case detail unassigned client view', () {
    testWidgets('unassigned case shows info card + specialist CTA', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        caseRepo: StubCaseRepository(
          initialCases: {
            'CASE-UNASSIGNED': const CaseDetail(
              id: 'CASE-UNASSIGNED',
              caseNumber: 'GR-2026-0000',
              clientId: 'c-1',
              caseType: 'bail',
              court: 'Dhaka CMM Court 1',
              district: 'Dhaka',
              hearings: [],
            ),
          },
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/cases/CASE-UNASSIGNED');
      await tester.pumpAndSettle();

      expect(find.byType(UnassignedCaseCard), findsOneWidget);
      expect(find.text('আইনজীবী নির্ধারিত হয়নি'), findsOneWidget);
      expect(find.text('বিশেষজ্ঞ আইনজীবী খুঁজুন'), findsOneWidget);
      expect(find.text('GR-2026-0000'), findsWidgets);
    });

    testWidgets('assigned case keeps the existing view unchanged', (
      tester,
    ) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/cases/CASE-2026-DHAKA-001');
      await tester.pumpAndSettle();

      expect(find.byType(UnassignedCaseCard), findsNothing);
      expect(find.text('আইনজীবী নির্ধারিত হয়নি'), findsNothing);
    });
  });

  group('Routing & localization', () {
    testWidgets('/cases/new resolves to the Post Case screen', (tester) async {
      await pumpApp(tester, role: UserRole.client);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/cases/new');
      await tester.pumpAndSettle();

      expect(find.byType(NewCaseScreen), findsOneWidget);
      expect(find.byType(CaseDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('English locale renders directory copy', (tester) async {
      await pumpApp(tester, role: UserRole.client, language: 'en');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();
      expect(find.text('Find an Advocate'), findsWidgets);

      container.read(routerProvider).go('/advocates');
      await tester.pumpAndSettle();
      expect(find.text('Verified Advocates'), findsOneWidget);
      expect(find.text('BDT 5,000 – 15,000'), findsOneWidget);
    });

    testWidgets('textScaleFactor 2.0 renders without exceptions', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        textScale: 2.0,
        repo: MockAdvocateDiscoveryRepository(requests: [_pendingRequest()]),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AinSohayApp)),
      );
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      container.read(routerProvider).go('/advocates');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
