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
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/cases/cases.dart';
import 'package:legal_link/features/cases/data/data.dart';
import 'package:legal_link/features/triage/data/worker_ai_service.dart';
import 'package:legal_link/features/triage/triage.dart';
import 'package:legal_link/l10n/app_localizations.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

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

  group('S4-6: WorkerAIService (/v1/ai/triage & /v1/ai/summarize)', () {
    test('calls POST /v1/ai/triage and parses Worker JSON response', () async {
      Uri? capturedUri;
      String? capturedAuth;
      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedAuth = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'case_type': 'bail',
            'urgency': 'high',
            'overview_bn': 'রিয়েল এআই পর্যালোচনা সম্পন্ন।',
            'actions_bn': ['থানা থেকে এফআইআর কপি সংগ্রহ করুন'],
            'checklist': [
              {
                'template_id': 'tpl-1',
                'item_name_bn': 'এফআইআর কপি',
                'importance': 'high',
                'reason_bn': 'মামলার মূল দলিল',
              },
            ],
            'questions_to_ask_lawyer_bn': ['জামিন শুনানি কবে?'],
            'disclaimer_bn': canonicalDisclaimerBn,
            'model': 'qwen2.5-7b-instruct',
            'prompt_version': 'triage_v1',
            'cached': false,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final service = WorkerAIService(
        baseUrl: 'https://api.legallink.bd/',
        client: client,
        getAccessToken: () async => 'jwt-token-123',
      );
      final result = await service.triage(
        const TriageInput(caseType: 'bail', answers: {'arrest_status': 'yes'}),
      );

      expect(capturedUri.toString(), 'https://api.legallink.bd/v1/ai/triage');
      expect(capturedAuth, 'Bearer jwt-token-123');
      expect(result.model, 'qwen2.5-7b-instruct');
      expect(result.overviewBn, 'রিয়েল এআই পর্যালোচনা সম্পন্ন।');
      expect(result.fallbackUsed, isFalse);
      expect(result.checklist.single.itemNameBn, 'এফআইআর কপি');
    });

    test(
      'falls back to TemplateAIService on HTTP 500 for triage & summarize',
      () async {
        final client = MockClient((_) async => http.Response('error', 500));
        final service = WorkerAIService(
          baseUrl: 'https://api.legallink.bd',
          client: client,
        );
        final triageResult = await service.triage(
          const TriageInput(caseType: 'bail', answers: {}),
        );
        expect(triageResult.model, 'template');
        expect(triageResult.fallbackUsed, isTrue);

        final summaryResult = await service.summarize(
          const SummaryInput(rawNotes: 'জামিন মঞ্জুর', caseType: 'bail'),
        );
        expect(summaryResult.model, 'template');
        expect(summaryResult.draftBn, 'জামিন মঞ্জুর');
      },
    );
  });

  group('DTO & HiveCaseCache serialization (Sprint 4 S4-5)', () {
    test(
      'CaseDetailDto and HiveCaseCache roundtrip case and hearings',
      () async {
        final now = DateTime.utc(2026, 11, 10, 9, 0);
        final detail = CaseDetail(
          id: 'case-100',
          caseNumber: 'GR-100',
          clientId: 'client-1',
          advocateId: 'adv-1',
          advocateName: 'এডভোকেট করিম',
          advocateVerified: true,
          caseType: 'criminal',
          court: 'Dhaka CMM Court 2',
          district: 'Dhaka',
          updatedAt: now,
          hearings: [
            HearingEntry(
              id: 'h-1',
              caseId: 'case-100',
              hearingDate: DateTime.utc(2026, 11, 1),
              court: 'Dhaka CMM Court 2',
              outcomeNotes: 'শুনানি সম্পন্ন',
              nextHearingDate: DateTime.utc(2026, 11, 20),
              enteredBy: 'adv-1',
              isAmended: true,
              publishedAt: now,
            ),
          ],
        );

        final cache = HiveCaseCache();
        await cache.save(detail, cachedAt: now);
        final restored = cache.read('case-100');

        expect(restored, isNotNull);
        expect(restored!.fromCache, isTrue);
        expect(restored.cachedAt, now);
        expect(restored.caseDetail.displayTitle, 'GR-100');
        expect(restored.caseDetail.hearings.single.isAmended, isTrue);
      },
    );
  });

  group(
    'S4-1..S4-5 & S4-8: Case Detail, Timeline, Dictation, Cache & A11y',
    () {
      Widget buildCaseApp({
        required String caseId,
        required UserRole role,
        StubCaseRepository? repo,
        BanglaDictationService? dictation,
        double textScale = 1.0,
      }) {
        final authRepo = WidgetFakeAuthRepository()
          ..verifiedPhone = '+8801700000001'
          ..currentUser = AppUser(
            id: role == UserRole.advocate ? 'adv-1' : 'client-1',
            phone: '+8801700000001',
            fullName: role == UserRole.advocate
                ? 'এডভোকেট রহমান'
                : 'ক্লায়েন্ট ক',
            language: 'bn',
            role: role,
          );
        return ProviderScope(
          overrides: [
            ...createDiOverrides(
              caseRepository: repo ?? StubCaseRepository(),
              dictationService:
                  dictation ??
                  DemoBanglaDictationService(
                    simulatedDelay: const Duration(milliseconds: 20),
                  ),
            ),
            appModeProvider.overrideWithValue(AppMode.demo),
            authRepositoryProvider.overrideWithValue(authRepo),
          ],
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
            home: CaseDetailScreen(
              caseId: caseId,
              isAdvocateOverride: role == UserRole.advocate,
            ),
          ),
        );
      }

      testWidgets(
        'S4-1 & S4-3: Client sees published hearings only; drafts hidden; request update works',
        (tester) async {
          await tester.pumpWidget(
            buildCaseApp(caseId: 'CASE-2026-DHAKA-001', role: UserRole.client),
          );
          await tester.pumpAndSettle();

          expect(find.text('GR-2026-0412'), findsOneWidget);
          expect(find.text('শুনানির সময়রেখা (Case Timeline)'), findsOneWidget);
          expect(find.textContaining('জামিন আবেদন দাখিল'), findsWidgets);
          expect(find.textContaining('অভ্যন্তরীণ খসড়া নোট'), findsNothing);

          final reqBtn = find.text('আপডেট চান (Request update)');
          await tester.ensureVisible(reqBtn);
          await tester.tap(reqBtn);
          await tester.pumpAndSettle();
          expect(find.text('আপডেটের অনুরোধ পাঠানো হয়েছে'), findsOneWidget);
        },
      );

      testWidgets('S4-3: Empty timeline renders Stone empty state', (
        tester,
      ) async {
        final emptyRepo = StubCaseRepository(
          initialCases: {
            'CASE-EMPTY': const CaseDetail(
              id: 'CASE-EMPTY',
              caseNumber: 'GR-2026-0000',
              clientId: 'c-1',
              caseType: 'bail',
              hearings: [],
            ),
          },
        );
        await tester.pumpWidget(
          buildCaseApp(
            caseId: 'CASE-EMPTY',
            role: UserRole.client,
            repo: emptyRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('আপনার মামলা শুরু হয়েছে'), findsOneWidget);
        expect(
          find.text('প্রথম শুনানির তারিখ এখানে দেখা যাবে।'),
          findsOneWidget,
        );
      });

      testWidgets(
        'S4-5: Offline airplane mode reads from Hive cache and shows cached badge',
        (tester) async {
          await tester.pumpWidget(
            buildCaseApp(caseId: 'CASE-2026-DHAKA-001', role: UserRole.client),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('ক্যাশ করা তথ্য দেখানো হচ্ছে (Showing cached data)'),
            findsNothing,
          );

          final toggle = find.byType(Switch);
          await tester.ensureVisible(toggle);
          await tester.pumpAndSettle();
          await tester.tap(toggle);
          await tester.pumpAndSettle();

          expect(
            find.text('ক্যাশ করা তথ্য দেখানো হচ্ছে (Showing cached data)'),
            findsOneWidget,
          );
          expect(find.text('GR-2026-0412'), findsOneWidget);
        },
      );

      testWidgets(
        'S4-1 & S4-4: Renders cleanly on Web (1280x800) at 2.0x text scale',
        (tester) async {
          tester.view.physicalSize = const Size(1280, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            buildCaseApp(
              caseId: 'CASE-2026-DHAKA-001',
              role: UserRole.client,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'S4-1 & S4-4: Renders cleanly on Mobile (360x780) at 2.0x text scale',
        (tester) async {
          tester.view.physicalSize = const Size(360, 780);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            buildCaseApp(
              caseId: 'CASE-2026-DHAKA-001',
              role: UserRole.client,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'S4-2: Hearing-log form converts Bangla voice dictation (bn-BD) and saves',
        (tester) async {
          final repo = StubCaseRepository();
          final authRepo = WidgetFakeAuthRepository()
            ..verifiedPhone = '+8801700000201'
            ..currentUser = const AppUser(
              id: 'adv-1',
              phone: '+8801700000201',
              fullName: 'এডভোকেট রহমান',
              language: 'bn',
              role: UserRole.advocate,
            );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...createDiOverrides(
                  caseRepository: repo,
                  dictationService: DemoBanglaDictationService(
                    simulatedDelay: const Duration(milliseconds: 20),
                  ),
                ),
                appModeProvider.overrideWithValue(AppMode.demo),
                authRepositoryProvider.overrideWithValue(authRepo),
              ],
              child: const MaterialApp(
                home: HearingLogScreen(caseId: 'CASE-2026-DHAKA-001'),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final voiceBtn = find.text('বাংলা ভয়েস (bn-BD)');
          await tester.ensureVisible(voiceBtn);
          await tester.tap(voiceBtn);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pumpAndSettle();

          expect(
            find.text('ভয়েস থেকে বাংলা লেখা যুক্ত হয়েছে।'),
            findsOneWidget,
          );

          final saveBtn = find.text('শুনানি সংরক্ষণ করুন (Save Hearing)');
          await tester.ensureVisible(saveBtn);
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          final updated = await repo.getCaseDetail(
            'CASE-2026-DHAKA-001',
            clientReadOnly: false,
          );
          expect(
            updated.caseDetail.hearings.any(
              (h) => (h.outcomeNotes ?? '').contains(
                'জামিন আবেদন দাখিল করা হয়েছে',
              ),
            ),
            isTrue,
          );
        },
      );

      testWidgets(
        'S4-8: Client is blocked from advocate-only hearing-log route',
        (tester) async {
          final authRepo = WidgetFakeAuthRepository()
            ..verifiedPhone = '+8801700000001'
            ..currentUser = const AppUser(
              id: 'client-1',
              phone: '+8801700000001',
              fullName: 'ক্লায়েন্ট ক',
              language: 'bn',
              role: UserRole.client,
            );
          final container = ProviderContainer(
            overrides: [
              ...createDiOverrides(),
              appModeProvider.overrideWithValue(AppMode.demo),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const AinSohayApp(),
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));

          container
              .read(routerProvider)
              .go('/cases/CASE-2026-DHAKA-001/hearings/new');
          await tester.pump(const Duration(milliseconds: 400));

          expect(find.byType(HearingLogScreen), findsNothing);
          await tester.pumpWidget(const SizedBox());
        },
      );
    },
  );
}
