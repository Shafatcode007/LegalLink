import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_requests/data/repositories/mock_advocate_requests_repository.dart';
import 'package:legal_link/features/advocate_requests/presentation/screens/incoming_requests_screen.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/auth/presentation/screens/email_sign_in_screen.dart';
import 'package:legal_link/features/cases/presentation/screens/case_detail_screen.dart';
import 'package:legal_link/features/home/domain/advocate_work.dart';
import 'package:legal_link/features/home/presentation/screens/home_screen.dart';
import 'package:legal_link/features/onboarding/domain/advocate_application.dart';
import 'package:legal_link/features/onboarding/domain/advocate_registration.dart';
import 'package:legal_link/features/onboarding/domain/onboarding_providers.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

const _pendingOne = AdvocateRequest(
  id: 'in-1',
  caseId: 'case-1',
  clientId: 'cl-1',
  advocateId: 'user-id',
  clientName: 'ক্লায়েন্ট ক',
  message: 'জরুরি জামিন দরকার',
  status: AdvocateRequestStatus.pending,
  createdAt: null,
  caseNumber: 'GR-124/2026',
  caseType: 'bail',
  caseDistrict: 'Dhaka',
  caseCourt: 'Dhaka CMM Court 1',
  caseDescription: 'আত্মীয়ের বিরুদ্ধে অভিযোগ',
);

const _pendingTwo = AdvocateRequest(
  id: 'in-2',
  caseId: 'case-2',
  clientId: 'cl-2',
  advocateId: 'user-id',
  status: AdvocateRequestStatus.pending,
  caseType: 'family',
  caseDistrict: 'Chattogram',
);

const _acceptedOne = AdvocateRequest(
  id: 'in-3',
  caseId: 'case-3',
  clientId: 'cl-3',
  advocateId: 'user-id',
  clientName: 'সলিমা খাতুন',
  status: AdvocateRequestStatus.accepted,
  caseNumber: 'GR-88/2026',
  caseType: 'criminal',
);

const _rejectedOne = AdvocateRequest(
  id: 'in-4',
  caseId: 'case-4',
  clientId: 'cl-4',
  advocateId: 'user-id',
  status: AdvocateRequestStatus.rejected,
  rejectionReason: 'এই সপ্তাহে অবসর',
  caseType: 'labor',
);

const _cancelledRedacted = AdvocateRequest(
  id: 'in-5',
  caseId: 'case-5',
  clientId: 'cl-5',
  advocateId: 'user-id',
  status: AdvocateRequestStatus.cancelled,
  rejectionReason: 'অন্য আইনজীবী গ্রহণ করেছেন',
  caseType: 'property',
);

AdvocateApplication _application({required bool verified}) =>
    AdvocateApplication(
      registration: const AdvocateRegistration(
        nid: '',
        barCouncilNumber: '',
        courts: [],
        specializations: {},
        feeMin: 0,
        feeMax: 0,
        languages: {},
        sanadReference: '',
        nidReference: '',
      ),
      verification: verified
          ? AdvocateVerification.verified
          : AdvocateVerification.pending,
    );

Future<ProviderContainer> pumpFullApp(
  WidgetTester tester, {
  required UserRole role,
  MockAdvocateRequestsRepository? inboxRepo,
  bool verified = true,
  String language = 'bn',
  double textScale = 1.0,
  Size size = const Size(1000, 2400),
  bool signedIn = true,
  int? sosAlerts,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final authRepo = WidgetFakeAuthRepository()..verifiedPhone = '+8801700000001';
  if (signedIn) {
    authRepo.currentUser = AppUser(
      id: 'user-id',
      phone: '+8801700000001',
      fullName: role == UserRole.client ? 'ক্লায়েন্ট ক' : 'এডভোকেট রহমান',
      language: language,
      role: role,
    );
  }

  final overrides = <Override>[
    ...createDiOverrides(advocateRequestsRepository: inboxRepo),
    appModeProvider.overrideWithValue(AppMode.demo),
    authRepositoryProvider.overrideWithValue(authRepo),
    advocateApplicationProvider('user-id')
        .overrideWith((ref) async => _application(verified: verified)),
    if (sosAlerts != null)
      workAlertsProvider('user-id').overrideWith((ref) async => sosAlerts),
  ];
  final container = ProviderContainer(overrides: overrides);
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
  return container;
}

Finder _buttonWith(String label) => find.widgetWithText(AppButton, label);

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

  group('Route guards', () {
    testWidgets('advocate reaches /advocate/requests', (tester) async {
      final container = await pumpFullApp(
        tester,
        role: UserRole.advocate,
        inboxRepo: MockAdvocateRequestsRepository(),
      );
      container.read(routerProvider).go('/advocate/requests');
      await tester.pumpAndSettle();
      expect(find.byType(IncomingRequestsScreen), findsOneWidget);
    });

    testWidgets('client is redirected home; anon is redirected to login', (
      tester,
    ) async {
      final clientContainer = await pumpFullApp(tester, role: UserRole.client);
      clientContainer.read(routerProvider).go('/advocate/requests');
      await tester.pumpAndSettle();
      expect(find.byType(IncomingRequestsScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      final anonContainer = await pumpFullApp(
        tester,
        role: UserRole.advocate,
        signedIn: false,
      );
      anonContainer.read(routerProvider).go('/advocate/requests');
      await tester.pumpAndSettle();
      expect(find.byType(IncomingRequestsScreen), findsNothing);
      expect(find.byType(EmailSignInScreen), findsOneWidget);
    });

    testWidgets('existing advocate routes stay unchanged', (tester) async {
      final container = await pumpFullApp(
        tester,
        role: UserRole.advocate,
        language: 'en',
      );
      container.read(routerProvider).go('/advocate/profile');
      await tester.pumpAndSettle();
      expect(find.byType(IncomingRequestsScreen), findsNothing);

      container.read(routerProvider).go('/sos/inbox');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Dashboard entry tile', () {
    testWidgets(
      'shows live pending badge beside the untouched SOS inbox block',
      (tester) async {
        final container = await pumpFullApp(
          tester,
          role: UserRole.advocate,
          language: 'en',
          sosAlerts: 3,
          inboxRepo: MockAdvocateRequestsRepository(
            incoming: const [_pendingOne, _pendingTwo, _acceptedOne],
          ),
        );
        container.read(routerProvider).go('/home');
        await tester.pumpAndSettle();

        expect(find.text('Incoming Case Requests'), findsWidgets);
        expect(find.text('2'), findsOneWidget); // pending badge
        expect(find.text('3'), findsOneWidget); // SOS badge untouched
        expect(find.text('Advocate SOS Inbox'), findsOneWidget);
        expect(find.text('My cases'), findsOneWidget);

        await tester.tap(find.text('Incoming Case Requests').last);
        await tester.pumpAndSettle();
        expect(find.byType(IncomingRequestsScreen), findsOneWidget);
      },
    );
  });

  group('Inbox tabs and cards', () {
    Future<void> openInbox(
      WidgetTester tester,
      MockAdvocateRequestsRepository repo,
    ) async {
      final container = await pumpFullApp(
        tester,
        role: UserRole.advocate,
        inboxRepo: repo,
      );
      container.read(routerProvider).go('/advocate/requests');
      await tester.pumpAndSettle();
    }

    testWidgets('pending tab lists cards; other tabs filter', (tester) async {
      await openInbox(
        tester,
        MockAdvocateRequestsRepository(
          incoming: const [
            _pendingOne,
            _pendingTwo,
            _acceptedOne,
            _rejectedOne,
            _cancelledRedacted,
          ],
        ),
      );

      // Default tab = pending: two cards, others hidden.
      expect(find.text('GR-124/2026'), findsOneWidget);
      expect(find.text('GR-88/2026'), findsNothing);
      expect(find.text('ক্লায়েন্টের বার্তা'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'গৃহীত'));
      await tester.pumpAndSettle();
      expect(find.text('GR-88/2026'), findsOneWidget);
      expect(find.text('GR-124/2026'), findsNothing);
      expect(_buttonWith('মামলা খুলুন'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'প্রত্যাখ্যাত'));
      await tester.pumpAndSettle();
      expect(find.textContaining('এই সপ্তাহে অবসর'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'বাতিল'));
      await tester.pumpAndSettle();
      // Lost-race card is redacted: no case number, no client, no details.
      expect(find.text('মামলা নম্বর নেই'), findsOneWidget);
      expect(find.text('GR-124/2026'), findsNothing);
      expect(find.textContaining('ক্লায়েন্ট ক'), findsNothing);
    });

    testWidgets('empty states per tab', (tester) async {
      await openInbox(
        tester,
        MockAdvocateRequestsRepository(incoming: const []),
      );
      expect(find.text('কোনো অপেক্ষমাণ অনুরোধ নেই'), findsOneWidget);
      expect(find.text('নতুন অনুরোধ এলে এখানে দেখা যাবে।'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'গৃহীত'));
      await tester.pumpAndSettle();
      expect(find.text('কোনো গৃহীত অনুরোধ নেই'), findsOneWidget);
    });

    testWidgets('English rendering smoke', (tester) async {
      await openInbox(
        tester,
        MockAdvocateRequestsRepository(
          incoming: const [_pendingOne, _acceptedOne],
        ),
      );
      // Re-pump under en locale for label assertions.
      await tester.pumpWidget(const SizedBox.shrink());
      final container = await pumpFullApp(
        tester,
        role: UserRole.advocate,
        language: 'en',
        inboxRepo: MockAdvocateRequestsRepository(
          incoming: const [_pendingOne, _acceptedOne],
        ),
      );
      container.read(routerProvider).go('/advocate/requests');
      await tester.pumpAndSettle();
      expect(find.text('Incoming Case Requests'), findsOneWidget);
      expect(_buttonWith('Accept'), findsOneWidget);
      expect(_buttonWith('Reject'), findsOneWidget);
    });
  });

  group('Accept flow', () {
    testWidgets('confirm dialog → live RPC → success + Open Case', (
      tester,
    ) async {
      final repo = MockAdvocateRequestsRepository(
        incoming: const [_pendingOne],
      );
      await openInboxFor(tester, repo);

      await tester.tap(_buttonWith('গ্রহণ করুন'));
      await tester.pumpAndSettle();
      expect(find.text('অনুরোধটি গ্রহণ করবেন?'), findsOneWidget);
      expect(
        find.textContaining('সম্মতি রেকর্ড'),
        findsOneWidget,
      ); // consent + auto-cancel explanation

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('হ্যাঁ, গ্রহণ করুন'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('অনুরোধ গৃহীত হয়েছে — মামলাটি এখন আপনার।'),
        findsOneWidget,
      );
      expect(find.text('GR-124/2026'), findsNothing); // left pending tab
      expect(repo.requests.single.status, AdvocateRequestStatus.accepted);

      await tester.tap(_buttonWith('মামলা খুলুন'));
      await tester.pumpAndSettle();
      expect(find.byType(CaseDetailScreen), findsOneWidget);
    });

    testWidgets('case_already_assigned shows localized error, no stuck state', (
      tester,
    ) async {
      final repo = MockAdvocateRequestsRepository(
        incoming: const [_pendingOne],
        failWith: 'case_already_assigned',
      );
      await openInboxFor(tester, repo);

      await tester.tap(_buttonWith('গ্রহণ করুন'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('হ্যাঁ, গ্রহণ করুন'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('ইতিমধ্যে অন্য একজন আইনজীবী'), findsOneWidget);
      expect(repo.requests.single.isPending, isTrue);
      expect(_buttonWith('গ্রহণ করুন'), findsOneWidget);
    });
  });

  group('Stale specialty mismatch', () {
    for (final language in ['bn', 'en']) {
      testWidgets('accept explains the mismatch ($language)', (tester) async {
        final l10n = lookupAppLocalizations(Locale(language));
        final repo = MockAdvocateRequestsRepository(
          incoming: const [_pendingOne],
          failWith: 'advocate_specialty_mismatch',
        );
        final container = await pumpFullApp(
          tester,
          role: UserRole.advocate,
          inboxRepo: repo,
          language: language,
        );
        container.read(routerProvider).go('/advocate/requests');
        await tester.pumpAndSettle();

        await tester.tap(_buttonWith(l10n.acceptRequestAction));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(l10n.acceptConfirmAccept),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.requestSpecialtyMismatch), findsOneWidget);
        expect(find.textContaining('advocate_specialty'), findsNothing);
        expect(repo.requests.single.isPending, isTrue);
      });
    }
  });

  group('Reject reason BVA', () {
    testWidgets('blank submits null; 500 valid; 501 capped', (tester) async {
      final repo = MockAdvocateRequestsRepository(
        incoming: const [_pendingOne],
      );
      await openInboxFor(tester, repo);

      // Blank → null
      await tester.tap(_buttonWith('প্রত্যাখ্যান করুন'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('প্রত্যাখ্যান করুন'),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.rejectedReasons['in-1'], isNull);

      // 500 chars valid; 501 input capped by the field.
      final repo2 = MockAdvocateRequestsRepository(
        incoming: const [_pendingTwo],
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await openInboxFor(tester, repo2);
      await tester.tap(_buttonWith('প্রত্যাখ্যান করুন'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'r' * 501,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('প্রত্যাখ্যান করুন'),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo2.rejectedReasons['in-2'], hasLength(500));
    });
  });

  group('Gating banners', () {
    testWidgets('unverified advocate sees banner; actions disabled', (
      tester,
    ) async {
      await openInboxFor(
        tester,
        MockAdvocateRequestsRepository(incoming: const [_pendingOne]),
        verified: false,
      );
      expect(find.textContaining('যাচাইকৃত হওয়া প্রয়োজন'), findsOneWidget);
      final accept = tester.widget<AppButton>(_buttonWith('গ্রহণ করুন'));
      expect(accept.onPressed, isNull);
      final reject = tester.widget<AppButton>(_buttonWith('প্রত্যাখ্যান করুন'));
      expect(reject.onPressed, isNull);
    });

    testWidgets('cache-served (offline) list disables actions with hint', (
      tester,
    ) async {
      await openInboxFor(
        tester,
        MockAdvocateRequestsRepository(
          incoming: const [_pendingOne],
          serveFromCache: true,
        ),
      );
      expect(find.textContaining('সংরক্ষিত তথ্য দেখানো হচ্ছে'), findsOneWidget);
      expect(find.textContaining('ইন্টারনেট সংযোগ প্রয়োজন'), findsOneWidget);
      expect(find.textContaining('শেষ আপডেট'), findsOneWidget);
      final accept = tester.widget<AppButton>(_buttonWith('গ্রহণ করুন'));
      expect(accept.onPressed, isNull);
    });
  });

  group('Accessibility & responsiveness', () {
    testWidgets(
      'renders at 360/1280 px and textScale 1.0/2.0 without exceptions',
      (tester) async {
        for (final size in [const Size(360, 900), const Size(1280, 900)]) {
          for (final scale in [1.0, 2.0]) {
            await tester.pumpWidget(const SizedBox.shrink());
            await pumpFullApp(
              tester,
              role: UserRole.advocate,
              size: size,
              textScale: scale,
              inboxRepo: MockAdvocateRequestsRepository(
                incoming: const [_pendingOne, _cancelledRedacted],
              ),
            );
            final container = ProviderScope.containerOf(
              tester.element(find.byType(AinSohayApp)),
            );
            container.read(routerProvider).go('/advocate/requests');
            await tester.pumpAndSettle();
            expect(
              find.text('আগত মামলার অনুরোধ'),
              findsWidgets,
              reason: 'size=$size scale=$scale',
            );
            expect(find.byType(MinTapTarget), findsWidgets);
            expect(
              tester.takeException(),
              isNull,
              reason: 'size=$size scale=$scale',
            );
          }
        }
      },
    );
  });
}

/// Shared inbox opener for the grouped tests above.
Future<void> openInboxFor(
  WidgetTester tester,
  MockAdvocateRequestsRepository repo, {
  bool verified = true,
}) async {
  final container = await pumpFullApp(
    tester,
    role: UserRole.advocate,
    inboxRepo: repo,
    verified: verified,
  );
  container.read(routerProvider).go('/advocate/requests');
  await tester.pumpAndSettle();
}
