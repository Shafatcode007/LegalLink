import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_requests/data/repositories/mock_advocate_requests_repository.dart';
import 'package:legal_link/features/advocate_requests/presentation/providers/advocate_requests_providers.dart';
import 'package:legal_link/features/advocate_requests/presentation/screens/incoming_requests_screen.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/home/data/advocate_work_repository.dart';
import 'package:legal_link/features/home/domain/advocate_work.dart';
import 'package:legal_link/features/onboarding/domain/advocate_application.dart';
import 'package:legal_link/features/onboarding/domain/advocate_registration.dart';
import 'package:legal_link/features/onboarding/domain/onboarding_providers.dart';
import 'package:legal_link/features/sos/data/repositories/mock_sos_repository.dart';
import 'package:legal_link/features/sos/presentation/notifiers/sos_inbox_notifier.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, PostgrestException, SupabaseClient;

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;
import '../../support/supabase_fixture.dart';

const _pending = AdvocateRequest(
  id: 'in-1',
  caseId: 'case-1',
  clientId: 'cl-1',
  advocateId: 'user-id',
  status: AdvocateRequestStatus.pending,
  caseNumber: 'GR-124/2026',
  caseType: 'bail',
);

/// Stands in for the server: an advocate's cases are the ones they accepted.
class _FakeWork implements AdvocateWork {
  _FakeWork([this.requests]);
  final MockAdvocateRequestsRepository? requests;
  final loads = <String>[];
  Object? error;

  @override
  Future<int> alerts(String owner) async => 0;

  @override
  Future<List<WorkCase>> cases(String owner) async {
    loads.add(owner);
    if (error case final Object error) throw error;
    return [
      for (final r in requests?.requests ?? const <AdvocateRequest>[])
        if (r.advocateId == owner && r.status == AdvocateRequestStatus.accepted)
          WorkCase(
            id: r.caseId,
            number: r.caseNumber ?? '',
            court: '',
            type: r.caseType ?? 'bail',
          ),
    ];
  }
}

// createDiOverrides already binds advocateWorkProvider, so bind one level up.
Override _bind(AdvocateWork work) =>
    workCasesProvider.overrideWith((ref, id) => work.cases(id));

Future<ProviderContainer> _pumpHome(
  WidgetTester tester, {
  required AdvocateWork? work,
  MockAdvocateRequestsRepository? requests,
  String language = 'en',
  double textScale = 1,
  Size size = const Size(1000, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = WidgetFakeAuthRepository()
    ..verifiedPhone = '+8801700000001'
    ..currentUser = AppUser(
      id: 'user-id',
      phone: '+8801700000001',
      fullName: 'Advocate Test',
      language: language,
      role: UserRole.advocate,
    );
  final container = ProviderContainer(
    overrides: [
      ...createDiOverrides(
        advocateRequestsRepository:
            requests ?? MockAdvocateRequestsRepository(incoming: const []),
      ),
      appModeProvider.overrideWithValue(AppMode.demo),
      authRepositoryProvider.overrideWithValue(auth),
      if (work != null) _bind(work),
      advocateApplicationProvider('user-id').overrideWith(
        (ref) async => const AdvocateApplication(
          registration: AdvocateRegistration(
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
          verification: AdvocateVerification.verified,
        ),
      ),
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
  group('live repository', () {
    test(
      'keeps a newly accepted case whose optional fields are null',
      () async {
        final fixture = SupabaseFixture(
          (_) async => [
            {
              'id': 'new-case',
              'case_number': null,
              'case_type': 'family',
              'court': null,
              'district': null,
              'state': 'active',
              'hearings': <Object>[],
              'checklist_items': <Object>[],
              'invoices': <Object>[],
            },
          ],
        );
        addTearDown(fixture.client.dispose);
        await fixture.signIn();
        final row = (await SupabaseAdvocateWork(
          fixture.client,
        ).cases('user-id')).single;
        expect(row.id, 'new-case');
        expect((row.number, row.court, row.nextDate), ('', '', null));
        expect((row.closed, row.reviews, row.outstanding), (false, 0, 0));
      },
    );

    test('empty response stays empty', () async {
      final fixture = SupabaseFixture((_) async => <Object>[]);
      addTearDown(fixture.client.dispose);
      await fixture.signIn();
      expect(
        await SupabaseAdvocateWork(fixture.client).cases('user-id'),
        isEmpty,
      );
    });

    // PostgREST 17.2 emits invalid SQL when the last order term has an
    // explicit nulls suffix and a limit applies, failing every load.
    test('orders without a nulls suffix', () async {
      final fixture = SupabaseFixture((_) async => <Object>[]);
      addTearDown(fixture.client.dispose);
      await fixture.signIn();
      await SupabaseAdvocateWork(fixture.client).cases('user-id');
      final query = fixture.requests.last.url.queryParameters;
      expect(query['order'], 'updated_at.desc,id.desc');
      expect(query['hearings.order'], 'hearing_date.desc,created_at.desc');
    });

    test('PostgREST error propagates', () async {
      final fixture = SupabaseFixture((_) async => <Object>[]);
      addTearDown(fixture.client.dispose);
      await fixture.signIn();
      final failing = SupabaseClient(
        'https://example.supabase.co',
        'public-test-key',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'code': '42601', 'message': 'syntax error'}),
            400,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(failing.dispose);
      await failing.auth.setInitialSession(
        jsonEncode(fixture.client.auth.currentSession!.toJson()),
      );
      await expectLater(
        SupabaseAdvocateWork(failing).cases('user-id'),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('unparseable row propagates', () async {
      final fixture = SupabaseFixture(
        (_) async => [
          {'id': null, 'hearings': <Object>[]},
        ],
      );
      addTearDown(fixture.client.dispose);
      await fixture.signIn();
      await expectLater(
        SupabaseAdvocateWork(fixture.client).cases('user-id'),
        throwsA(isA<TypeError>()),
      );
    });
  });

  group('accept refreshes the dashboard', () {
    test('request accept reloads assigned cases', () async {
      final requests = MockAdvocateRequestsRepository(incoming: [_pending]);
      final container = ProviderContainer(
        overrides: [
          ...createDiOverrides(advocateRequestsRepository: requests),
          _bind(_FakeWork(requests)),
        ],
      );
      addTearDown(container.dispose);
      container.listen(workCasesProvider('user-id'), (_, _) {});
      expect(
        await container.read(workCasesProvider('user-id').future),
        isEmpty,
      );
      await container.read(incomingRequestsProvider.notifier).accept('in-1');
      final rows = await container.read(workCasesProvider('user-id').future);
      expect(rows.single.id, 'case-1');
    });

    test('accept_sos reloads and keeps the Case Created state', () async {
      final work = _FakeWork();
      final container = ProviderContainer(
        overrides: [
          ...createDiOverrides(sosRepository: MockSosRepository()),
          _bind(work),
        ],
      );
      addTearDown(container.dispose);
      container.listen(workCasesProvider('user-id'), (_, _) {});
      container.listen(sosInboxProvider, (_, _) {});
      await container.read(workCasesProvider('user-id').future);
      final id = container.read(sosInboxProvider).items.first.id;
      final result = await container.read(sosInboxProvider.notifier).accept(id);
      expect(result, isA<SosAcceptSuccess>());
      await container.read(workCasesProvider('user-id').future);
      expect(work.loads, hasLength(2));
      expect(container.read(sosInboxProvider).isCaseCreated(id), isTrue);
    });

    test('cases never cross accounts', () async {
      final requests = MockAdvocateRequestsRepository(incoming: [_pending]);
      await requests.acceptIncoming('in-1');
      final container = ProviderContainer(
        overrides: [_bind(_FakeWork(requests))],
      );
      addTearDown(container.dispose);
      container.listen(workCasesProvider('user-id'), (_, _) {});
      container.listen(workCasesProvider('advocate-b'), (_, _) {});
      expect(
        await container.read(workCasesProvider('user-id').future),
        hasLength(1),
      );
      expect(
        await container.read(workCasesProvider('advocate-b').future),
        isEmpty,
      );
    });
  });

  group('AdvocateDashboard', () {
    for (final (language, title, all, active, action) in [
      (
        'en',
        'No cases assigned yet',
        'All cases · 0',
        'Active cases · 0',
        'View incoming requests',
      ),
      (
        'bn',
        'এখনও কোনো মামলা বরাদ্দ হয়নি',
        'সব মামলা · 0',
        'চলমান মামলা · 0',
        'আগত অনুরোধ দেখুন',
      ),
    ]) {
      // work: null keeps the app's own default binding, which once served a
      // hardcoded case.
      testWidgets('empty state at 360px, textScale 2.0 ($language)', (
        tester,
      ) async {
        await _pumpHome(
          tester,
          work: null,
          language: language,
          textScale: 2,
          size: const Size(360, 800),
        );
        expect(find.text(title), findsOneWidget);
        expect(find.text(all), findsOneWidget);
        expect(find.text(active), findsOneWidget);
        expect(find.textContaining('GR-2026-0412'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text(action));
        await tester.pumpAndSettle();
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        expect(find.byType(IncomingRequestsScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('error state is not an empty list, and Retry recovers', (
      tester,
    ) async {
      final work = _FakeWork()..error = StateError('offline');
      await _pumpHome(tester, work: work);
      expect(
        find.text('Couldn’t load your cases. Check your connection and retry.'),
        findsOneWidget,
      );
      expect(find.text('No cases assigned yet'), findsNothing);

      work.error = null;
      await tester.tap(find.widgetWithText(AppButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(find.text('No cases assigned yet'), findsOneWidget);
    });

    testWidgets('pull-to-refresh reloads cases', (tester) async {
      final work = _FakeWork();
      await _pumpHome(tester, work: work);
      final before = work.loads.length;
      await tester.fling(
        find.byType(SingleChildScrollView).first,
        const Offset(0, 600),
        1000,
      );
      await tester.pumpAndSettle();
      expect(work.loads.length, before + 1);
    });

    // Home uses go(), which never completes the dashboard's push() future,
    // so only the accept itself can refresh the dashboard on that path.
    for (final viaHome in [false, true]) {
      testWidgets('accepted case shows on return, viaHome=$viaHome', (
        tester,
      ) async {
        final requests = MockAdvocateRequestsRepository(incoming: [_pending]);
        final container = await _pumpHome(
          tester,
          work: _FakeWork(requests),
          requests: requests,
        );
        expect(find.text('All cases · 0'), findsOneWidget);

        await tester.tap(find.text('View incoming requests'));
        await tester.pumpAndSettle();
        final accepted = container
            .read(incomingRequestsProvider.notifier)
            .accept('in-1');
        await tester.pumpAndSettle();
        expect(await accepted, isTrue);
        final router = container.read(routerProvider);
        viaHome ? router.go('/home') : router.pop();
        await tester.pumpAndSettle();

        expect(find.text('GR-124/2026'), findsOneWidget);
        expect(find.text('All cases · 1'), findsOneWidget);
        expect(find.text('Active cases · 1'), findsOneWidget);
        expect(find.text('No cases assigned yet'), findsNothing);
      });
    }
  });
}
