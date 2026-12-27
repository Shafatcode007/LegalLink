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
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/client_case.dart';
import 'package:legal_link/features/advocate_discovery/presentation/screens/advocates_screen.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/case_draft_form.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/request_advocate_sheet.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/unassigned_case_card.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
import 'package:legal_link/features/cases/domain/entities/case_detail.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

typedef Responder = Future<({int status, Object? body})> Function(
  http.Request request,
);

SupabaseClient buildFixtureClient(
  Responder respond, {
  List<http.Request>? log,
}) {
  return SupabaseClient(
    'https://example.supabase.co',
    'public-test-key',
    httpClient: MockClient((request) async {
      log?.add(request);
      final result = await respond(request);
      return http.Response(
        jsonEncode(result.body),
        result.status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
}

Future<void> signInFixture(SupabaseClient client) async {
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': 'client-1',
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      }),
    ),
  );
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': 'eyJhbGciOiJIUzI1NiJ9.$payload.signature',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': 'client-1',
        'aud': 'authenticated',
        'role': 'authenticated',
        'phone': '8801712345678',
        'created_at': '2026-10-01T00:00:00Z',
        'app_metadata': {'role': 'client'},
        'user_metadata': <String, dynamic>{},
      },
    }),
  );
}

/// Fails the unassigned-case query on demand to prove errors surface as
/// retry UI instead of a silent "no open cases".
class _FlakyCasesRepo extends MockAdvocateDiscoveryRepository {
  _FlakyCasesRepo({this.fail = true});

  bool fail;

  @override
  Future<List<ClientCaseBrief>> listUnassignedClientCases() async {
    if (fail) throw StateError('network_offline');
    return super.listUnassignedClientCases();
  }
}

Future<ProviderContainer> pumpClientApp(
  WidgetTester tester, {
  required MockAdvocateDiscoveryRepository repo,
  StubCaseRepository? caseRepo,
  String language = 'bn',
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final authRepo = WidgetFakeAuthRepository()
    ..verifiedPhone = '+8801700000001'
    ..currentUser = AppUser(
      id: 'test-user',
      phone: '+8801700000001',
      fullName: 'ক্লায়েন্ট ক',
      language: language,
      role: UserRole.client,
    );
  final container = ProviderContainer(
    overrides: [
      ...createDiOverrides(
        advocateDiscoveryRepository: repo,
        caseRepository: caseRepo ?? StubCaseRepository(),
      ),
      appModeProvider.overrideWithValue(AppMode.demo),
      authRepositoryProvider.overrideWithValue(authRepo),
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
  return container;
}

/// Reliable harness navigation: `go()` only, sheet entered via the modal
/// CTA tap (container-level router.push is a no-op inside widget tests —
/// go_router 18 RouteInformationState plumbing does not settle there).
Future<void> openSheetViaProfile(
  WidgetTester tester, {
  String ctaLabel = 'আইনজীবী অনুরোধ করুন',
}) async {
  expect(find.text(ctaLabel), findsOneWidget);
  await tester.tap(find.text(ctaLabel));
  await tester.pumpAndSettle();
  expect(find.byType(RequestAdvocateSheet), findsOneWidget);
}

Finder _sendButton([String label = 'অনুরোধ পাঠান']) =>
    find.widgetWithText(AppButton, label);

bool _sendEnabled(WidgetTester tester, [String label = 'অনুরোধ পাঠান']) =>
    tester.widget<AppButton>(_sendButton(label)).onPressed != null;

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

  group('URL builders carry the threaded request context safely', () {
    test('directoryPath: presets + requestCaseId, never bare caseId', () {
      final path = UnassignedCaseCard.directoryPath(
        const CaseDetail(
          id: 'CASE-UNASSIGNED',
          clientId: 'c-1',
          caseType: 'bail',
          court: 'Dhaka CMM Court 1',
          district: 'Dhaka',
        ),
      );
      expect(path, startsWith('/advocates?'));
      final query = Uri.parse(path.substring(path.indexOf('?')))
          .queryParameters;
      expect(query['type'], 'bail');
      expect(query['district'], 'Dhaka');
      expect(query['court'], 'Dhaka CMM Court 1');
      expect(query['requestCaseId'], 'CASE-UNASSIGNED');
      // router.dart's live-mode UUID guard scans ?caseId= on any route and
      // would bounce non-UUID values — the bare name must never reappear.
      expect(query.containsKey('caseId'), isFalse);
    });

    test('profilePath preserves requestCaseId for the sheet preselect', () {
      expect(
        advocateProfilePath('mock-adv-1', 'CASE-UNASSIGNED'),
        '/advocates/mock-adv-1?requestCaseId=CASE-UNASSIGNED',
      );
      expect(advocateProfilePath('mock-adv-1', null), '/advocates/mock-adv-1');
    });
  });

  group('listUnassignedClientCases query contract', () {
    test('filters include BOTH created and active, exclude assigned', () async {
      final log = <http.Request>[];
      final client = buildFixtureClient((request) async {
        if (request.url.path.endsWith('/cases')) {
          return (status: 200, body: <Object>[]);
        }
        if (request.url.path.endsWith('/advocate_requests')) {
          return (status: 200, body: <Object>[]);
        }
        return (status: 404, body: {'message': 'not routed'});
      }, log: log);
      await signInFixture(client);
      final repo = SupabaseAdvocateDiscoveryRepository(client);

      await repo.listUnassignedClientCases();

      final casesQuery = log
          .firstWhere((r) => r.url.path.endsWith('/cases'))
          .url
          .queryParameters;
      expect(casesQuery['client_id'], 'eq.client-1');
      expect(casesQuery['advocate_id'], 'is.null');
      // The live bug class: 'created'-only filters would hide active cases.
      // (supabase's inFilter quotes string literals.)
      expect(casesQuery['state'], 'in.("created","active")');
    });

    test(
      'missing session raises session_required (never a silent [])',
      () async {
        final client = buildFixtureClient(
          (request) async => (status: 200, body: <Object>[]),
        );
        // No signIn → currentUser null → uid '' → guard fires BEFORE HTTP.
        final repo = SupabaseAdvocateDiscoveryRepository(client);
        await expectLater(
          repo.listUnassignedClientCases(),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'session_required',
            ),
          ),
        );
      },
    );
  });

  group('Request Advocate sheet behaviour', () {
    testWidgets('single eligible case auto-selects and enables sending', (
      tester,
    ) async {
      final container = await pumpClientApp(
        tester,
        repo: MockAdvocateDiscoveryRepository(
          cases: const [
            ClientCaseBrief(
              id: 'mock-case-only',
              caseType: 'bail',
              caseNumber: 'GR-ONLY/2026',
              district: 'Dhaka',
            ),
          ],
        ),
      );
      container.read(routerProvider).go('/advocates/mock-adv-1');
      await tester.pumpAndSettle();
      await openSheetViaProfile(tester);

      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
      expect(find.text('GR-ONLY/2026'), findsWidgets);
      expect(_sendEnabled(tester), isTrue);
    });

    testWidgets(
      'threaded requestCaseId pre-selects over unrelated other cases',
      (tester) async {
        final container = await pumpClientApp(
          tester,
          repo: MockAdvocateDiscoveryRepository(
            cases: const [
              ClientCaseBrief(
                id: 'CASE-UNASSIGNED',
                caseType: 'bail',
                caseNumber: 'GR-55/2026',
                district: 'Dhaka',
                court: 'Dhaka CMM Court 1',
              ),
              ClientCaseBrief(
                id: 'mock-case-other',
                caseType: 'family',
                caseNumber: 'GR-66/2026',
                district: 'Chattogram',
              ),
            ],
          ),
        );
        // Same URL shape UnassignedCaseCard.directoryPath produces when it
        // carries the originating /cases/:caseId context through the
        // directory into the profile.
        container
            .read(routerProvider)
            .go('/advocates/mock-adv-1?requestCaseId=CASE-UNASSIGNED');
        await tester.pumpAndSettle();
        await openSheetViaProfile(tester);

        // Two cases seeded → auto-select alone could NOT have picked this
        // one; the threaded parameter wins.
        expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
        expect(find.text('GR-55/2026'), findsWidgets);
        expect(find.text('GR-66/2026'), findsNothing);
        expect(_sendEnabled(tester), isTrue);
      },
    );

    testWidgets(
      'an assigned replacement case never falls back to another case',
      (tester) async {
        final container = await pumpClientApp(
          tester,
          repo: MockAdvocateDiscoveryRepository(
            cases: const [
              ClientCaseBrief(
                id: 'other-open-case',
                caseType: 'bail',
                caseNumber: 'OTHER/2026',
                district: 'Dhaka',
              ),
            ],
          ),
        );
        container
            .read(routerProvider)
            .go('/advocates/mock-adv-1?requestCaseId=already-assigned');
        await tester.pumpAndSettle();
        await openSheetViaProfile(tester);

        final sheet = find.byType(RequestAdvocateSheet);
        final l10n = AppLocalizations.of(tester.element(sheet));
        expect(find.text(l10n.caseReplacementUnavailable), findsOneWidget);
        expect(find.text('OTHER/2026'), findsNothing);
        expect(find.text(l10n.createNewCaseTab), findsNothing);
        expect(_sendEnabled(tester), isFalse);
      },
    );

    testWidgets('query error shows cause + retry, never "no open cases"', (
      tester,
    ) async {
      final repo = _FlakyCasesRepo(fail: true);
      final container = await pumpClientApp(tester, repo: repo);
      container.read(routerProvider).go('/advocates/mock-adv-1');
      await tester.pumpAndSettle();
      await openSheetViaProfile(tester);

      expect(find.textContaining('ইন্টারনেট সংযোগ নেই'), findsOneWidget);
      expect(find.text('এখনো কোনো খোলা মামলা নেই'), findsNothing);
      // Retry = the only refresh-icon button inside the sheet.
      expect(
        find.widgetWithIcon(AppButton, Icons.refresh_rounded),
        findsOneWidget,
      );

      // Retry re-runs the provider once the failure clears.
      repo.fail = false;
      await tester.tap(find.widgetWithIcon(AppButton, Icons.refresh_rounded));
      await tester.pumpAndSettle();
      expect(find.text('GR-124/2026'), findsWidgets);
      expect(find.textContaining('ইন্টারনেট সংযোগ নেই'), findsNothing);
    });

    testWidgets(
      'empty list offers a direct jump into the new-case tab (copy fixed)',
      (tester) async {
        final container = await pumpClientApp(
          tester,
          repo: MockAdvocateDiscoveryRepository(cases: const []),
        );
        container.read(routerProvider).go('/advocates/mock-adv-1');
        await tester.pumpAndSettle();
        await openSheetViaProfile(tester);

        // Empty-state copy joins title + hint with a newline, so match by
        // containing rather than exact text.
        expect(find.textContaining('এখনো কোনো খোলা মামলা নেই'), findsOneWidget);
        // Misleading "below/নিচে" copy is gone everywhere on screen.
        expect(find.textContaining('নিচে'), findsNothing);

        await tester.tap(
          find.widgetWithText(AppButton, 'নতুন মামলা তৈরি করুন'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CaseDraftForm), findsOneWidget);

        // Submitting creates the case atomically and lands on its detail.
        await tester.tap(find.text('জামিন'));
        await tester.pumpAndSettle();
        expect(_sendEnabled(tester), isTrue);
        await tester.tap(_sendButton());
        await tester.pumpAndSettle();
        expect(
          find.text(
            'অনুরোধ পাঠানো হয়েছে। আইনজীবী সাড়া দিলে আপনি জানতে পারবেন।',
          ),
          findsOneWidget,
        );
      },
    );

    const matchingCases = [
      ClientCaseBrief(id: 'bail-case', caseType: 'bail'),
      ClientCaseBrief(id: 'criminal-case', caseType: 'criminal'),
    ];

    testWidgets('disabled send explains itself on both tabs (bn), hint in en', (
      tester,
    ) async {
      final container = await pumpClientApp(
        tester,
        repo: MockAdvocateDiscoveryRepository(cases: matchingCases),
      );
      container.read(routerProvider).go('/advocates/mock-adv-1');
      await tester.pumpAndSettle();
      await openSheetViaProfile(tester);

      // Nothing selected yet → disabled with an inline reason.
      expect(_sendEnabled(tester), isFalse);
      expect(
        find.textContaining('অনুরোধ পাঠান সক্রিয় করতে একটি মামলা বাছুন'),
        findsOneWidget,
      );

      // New-case tab explains its own requirement.
      await tester.tap(find.text('নতুন মামলা তৈরি করুন'));
      await tester.pumpAndSettle();
      expect(_sendEnabled(tester), isFalse);
      expect(find.textContaining('মামলার ধরন বাছুন'), findsWidgets);
    });

    testWidgets('english rendering smoke for the new hints', (tester) async {
      final container = await pumpClientApp(
        tester,
        repo: MockAdvocateDiscoveryRepository(cases: matchingCases),
        language: 'en',
      );
      container.read(routerProvider).go('/advocates/mock-adv-1');
      await tester.pumpAndSettle();
      await openSheetViaProfile(tester, ctaLabel: 'Request Advocate');
      expect(_sendEnabled(tester, 'Send Request'), isFalse);
      expect(
        find.textContaining('Select a case to enable sending'),
        findsOneWidget,
      );
    });

    testWidgets('textScaleFactor 2.0 renders hints + CTA without exceptions', (
      tester,
    ) async {
      final container = await pumpClientApp(
        tester,
        repo: MockAdvocateDiscoveryRepository(cases: const []),
        textScale: 2.0,
      );
      container.read(routerProvider).go('/advocates/mock-adv-1');
      await tester.pumpAndSettle();
      await openSheetViaProfile(tester);
      expect(find.textContaining('এখনো কোনো খোলা মামলা নেই'), findsOneWidget);
      expect(
        find.widgetWithText(AppButton, 'নতুন মামলা তৈরি করুন'),
        findsOneWidget,
      );
      expect(find.byType(MinTapTarget), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
