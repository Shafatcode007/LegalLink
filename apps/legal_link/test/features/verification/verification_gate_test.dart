import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/admin/admin.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_search_filter.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/client_case.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/public_advocate.dart';
import 'package:legal_link/features/advocate_discovery/presentation/screens/advocate_profile_screen.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/request_advocate_sheet.dart';
import 'package:legal_link/features/advocate_requests/data/repositories/mock_advocate_requests_repository.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/onboarding/domain/advocate_application.dart';
import 'package:legal_link/features/onboarding/domain/advocate_registration.dart';
import 'package:legal_link/features/onboarding/domain/onboarding_providers.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;
import '../../support/supabase_fixture.dart';

const _registration = AdvocateRegistration(
  nid: '',
  barCouncilNumber: '',
  courts: [],
  specializations: {},
  feeMin: 0,
  feeMax: 0,
  languages: {},
  sanadReference: '',
  nidReference: '',
);

const _pending = AdvocateApplication(
  registration: _registration,
  verification: AdvocateVerification.pending,
);

AdvocateApplication _rejected(String reason) => AdvocateApplication(
  registration: _registration,
  verification: AdvocateVerification.rejected,
  rejectionReason: reason,
);

Map<String, dynamic> _row(String id, String verification) => {
  'id': id,
  'full_name': id,
  'verification': verification,
  'specializations': ['bail'],
};

/// Verified when listed; revoked by the time the client sends the request.
class _RevokedDiscovery extends MockAdvocateDiscoveryRepository {
  int searches = 0;

  @override
  Future<List<ClientCaseBrief>> listUnassignedClientCases() async => const [
    ClientCaseBrief(id: 'case-1', caseType: 'bail'),
  ];

  @override
  Future<PublicAdvocate?> getVerifiedAdvocate(String advocateId) async => null;

  @override
  Future<List<PublicAdvocate>> searchAdvocates(
    AdvocateSearchFilter filter,
  ) async {
    searches++;
    return const [];
  }

  @override
  Future<AdvocateRequest> requestAdvocate({
    required String caseId,
    required String advocateId,
    String? message,
  }) async => throw StateError('not_verified_advocate');
}

Future<ProviderContainer> _pumpAdvocate(
  WidgetTester tester,
  AdvocateApplication application, {
  String language = 'en',
  Size size = const Size(1000, 2400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = WidgetFakeAuthRepository()
    ..verifiedPhone = '+8801700000001'
    ..currentUser = AppUser(
      id: 'user-id',
      phone: '+8801700000001',
      fullName: 'Test Advocate',
      language: language,
      role: UserRole.advocate,
    );
  final container = ProviderContainer(
    overrides: [
      ...createDiOverrides(
        advocateRequestsRepository: MockAdvocateRequestsRepository(
          incoming: [],
        ),
      ),
      appModeProvider.overrideWithValue(AppMode.demo),
      authRepositoryProvider.overrideWithValue(auth),
      advocateApplicationProvider('user-id')
          .overrideWith((ref) async => application),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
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

void main() {
  test('unverified rows are dropped from search and profile results', () async {
    final fixture = SupabaseFixture(
      (request) async => request.url.path.endsWith('/advocate_search_v2')
          ? [_row('v', 'verified'), _row('u', 'pending'), _row('r', 'rejected')]
          : [_row('u', 'pending')],
    );
    addTearDown(fixture.client.dispose);
    await fixture.signIn(role: 'client');
    final repository = SupabaseAdvocateDiscoveryRepository(fixture.client);
    final found = await repository.searchAdvocates(
      const AdvocateSearchFilter(),
    );
    expect(found.map((advocate) => advocate.id), ['v']);
    expect(await repository.getVerifiedAdvocate('u'), isNull);
  });

  test('the admin queue is ordered without a nulls suffix', () async {
    final fixture = SupabaseFixture((_) async => <Object>[]);
    addTearDown(fixture.client.dispose);
    await fixture.signIn(role: 'admin');
    await SupabaseAdminDataSource(client: fixture.client).fetchAdvocates();
    expect(
      fixture.requests.last.url.queryParameters['order'],
      'created_at.asc',
    );
  });

  for (final (language, pending) in [
    ('en', 'Pending admin verification'),
    ('bn', 'অ্যাডমিনের যাচাইয়ের অপেক্ষায়'),
  ]) {
    testWidgets('a pending advocate sees their status, not an empty inbox '
        '($language)', (tester) async {
      final container = await _pumpAdvocate(
        tester,
        _pending,
        language: language,
      );
      final router = container.read(routerProvider);
      router.go('/sos/inbox');
      await tester.pumpAndSettle();
      expect(find.text(pending), findsOneWidget);
      expect(find.text('কোনো সক্রিয় জরুরি SOS নেই'), findsNothing);

      router.go('/advocate/requests');
      await tester.pumpAndSettle();
      expect(find.text(pending), findsOneWidget);
    });

    testWidgets('requests and dashboard fit 360px at 2x text ($language)', (
      tester,
    ) async {
      final container = await _pumpAdvocate(
        tester,
        _rejected('Upload a clearer certificate. ' * 20),
        language: language,
        size: const Size(360, 800),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      container.read(routerProvider).go('/advocate/requests');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a rejected advocate sees the reason in the SOS inbox', (
    tester,
  ) async {
    final container = await _pumpAdvocate(tester, _rejected('Blurry sanad'));
    container.read(routerProvider).go('/sos/inbox');
    await tester.pumpAndSettle();
    expect(find.textContaining('Blurry sanad'), findsOneWidget);
  });

  testWidgets('an advocate revoked mid-request is explained and dropped', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _RevokedDiscovery();
    const advocate = PublicAdvocate(
      id: 'v',
      fullName: 'Revoked Advocate',
      specializations: ['bail'],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: createDiOverrides(advocateDiscoveryRepository: repository),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: RequestAdvocateSheet(
              advocate: advocate,
              preselectedCaseId: 'case-1',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(RequestAdvocateSheet)),
    );
    await tester.tap(find.widgetWithText(AppButton, l10n.sendRequestAction));
    await tester.pumpAndSettle();
    expect(find.text(l10n.advocateNotFound), findsOneWidget);
    expect(repository.searches, 1);
  });

  testWidgets('an unverified profile link shows no advocate and no request', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: createDiOverrides(
          advocateDiscoveryRepository: _RevokedDiscovery(),
        ),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AdvocateProfileScreen(advocateId: 'u'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('This advocate is not available or not verified.'),
      findsOneWidget,
    );
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('an admin can revoke a verified advocate with a reason', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: appOverrides);
    addTearDown(container.dispose);
    final notifier = container.read(adminVerificationProvider.notifier);
    await notifier.load();
    notifier.setFilter(VerificationStatus.approved);
    final verified = container.read(adminVerificationProvider).filteredItems;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AdminVerificationQueueScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(AppButton, 'Revoke verification').first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Licence expired');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Confirm rejection'));
    await tester.pumpAndSettle();
    final revoked = container
        .read(adminVerificationProvider)
        .items
        .singleWhere((item) => item.id == verified.first.id);
    expect(revoked.status, VerificationStatus.rejected);
    expect(revoked.rejectionReason, 'Licence expired');
  });
}
