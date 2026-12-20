import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/app/config.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/repositories/auth_repository.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/auth/presentation/screens/email_sign_in_screen.dart';
import 'package:legal_link/features/cases/presentation/screens/billing.dart';
import 'package:legal_link/features/cases/presentation/screens/hearing_log_screen.dart';
import 'package:legal_link/features/triage/data/triage_result_mapper.dart';
import 'package:legal_link/features/triage/data/worker_ai_service.dart';
import 'package:legal_link/features/triage/domain/ai_service.dart';
import 'package:legal_link/features/triage/domain/entities/summary.dart';
import 'package:legal_link/features/triage/domain/entities/triage.dart';
import 'package:legal_link/features/triage/presentation/notifiers/triage_notifier.dart';
import 'package:legal_link/features/triage/presentation/widgets/triage_result_view.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

class _RecordingAIService implements AIService {
  TriageInput? lastInput;

  @override
  Future<AiHealthStatus> checkHealth() async => const AiHealthStatus(
    reachable: true,
    provider: 'gemini',
    hasApiKey: true,
    latencyMs: 35,
  );

  @override
  Future<TriageResult> triage(TriageInput input) async {
    lastInput = input;
    return const TriageResult(
      caseType: 'bail',
      urgency: 'high',
      overviewBn: 'জরুরি জামিনের প্রস্তুতি নিন।',
      actionsBn: ['থানা থেকে এফআইআর কপি সংগ্রহ করুন'],
      checklist: [],
      questionsToAskLawyerBn: ['আগাম জামিনের সুযোগ আছে কি?'],
      disclaimerBn: canonicalDisclaimerBn,
      model: 'gemini-3.5-flash-lite',
      promptVersion: 'triage_v1',
      fallbackUsed: false,
    );
  }

  @override
  Future<SummaryDraft> summarize(SummaryInput input) =>
      throw UnimplementedError();
}

class _FakeEmailAuthRepo
    implements
        AuthRepository,
        EmailPasswordAuthRepository,
        GoogleAuthRepository {
  String? lastEmail;
  bool? lastCreateAccount;
  bool googleCalled = false;
  AppUser? user;

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool createAccount,
  }) async {
    lastEmail = email;
    lastCreateAccount = createAccount;
    user = AppUser(
      id: 'email-user-1',
      phone: email,
      fullName: 'Albir Test',
      language: 'bn',
      role: UserRole.client,
    );
  }

  @override
  Future<void> signUp({required String email, required String password}) async {
    lastEmail = email;
    user = AppUser(
      id: 'email-user-1',
      phone: email,
      fullName: 'Albir Test',
      language: 'bn',
      role: UserRole.client,
    );
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    lastEmail = email;
    user = AppUser(
      id: 'email-user-1',
      phone: email,
      fullName: 'Albir Test',
      language: 'bn',
      role: UserRole.client,
    );
  }

  @override
  Future<void> signInWithGoogle() async {
    googleCalled = true;
    lastEmail = 'google@test.com';
    user = AppUser(
      id: 'google-user-1',
      phone: 'google@test.com',
      fullName: 'Albir Test',
      language: 'bn',
      role: UserRole.advocate,
    );
  }

  @override
  Future<void> sendOtp(String phone) async {}

  @override
  Future<void> verifyOtp({required String phone, required String otp}) async {}

  @override
  Future<String?> getVerifiedPhone() async => user?.phone;

  @override
  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
    required String phone,
  }) async {
    user = AppUser(
      id: 'email-user-1',
      phone: phone,
      fullName: fullName,
      language: language,
      role: role,
    );
  }

  @override
  Future<AppUser?> getCurrentUser() async => user;

  @override
  Future<void> signOut() async => user = null;
}

void main() {
  group('WorkerAIService (AI Gateway integration)', () {
    test('checkHealth calls GET /v1/ai/health without auth header', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'reachable': true,
            'hasApiKey': true,
            'provider': 'gemini',
            'latency_ms': 42,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = WorkerAIService(
        baseUrl: AppConfig.prodWorkerBaseUrl,
        client: client,
      );

      final health = await service.checkHealth();

      expect(captured.method, 'GET');
      expect(captured.url.path, '/v1/ai/health');
      expect(captured.headers['Authorization'], isNull);
      expect(health.reachable, isTrue);
      expect(health.hasApiKey, isTrue);
      expect(health.provider, 'gemini');
      expect(health.latencyMs, 42);
    });

    test('triage sends Bearer JWT and parses live Gemini payload', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'case_type': 'bail',
            'urgency': 'high',
            'overview_bn': 'জামিনের জন্য প্রাথমিক করণীয়',
            'actions_bn': ['থানা থেকে এফআইআর কপি নিন'],
            'checklist': [
              {
                'template_id': null,
                'item_name_bn': 'এফআইআর কপি',
                'importance': 'high',
                'reason_bn': 'মামলার মূল দলিল',
              },
            ],
            'questions_to_ask_lawyer_bn': ['জামিনের শুনানি কবে হতে পারে?'],
            'disclaimer_bn': canonicalDisclaimerBn,
            'model': 'gemini-3.5-flash-lite',
            'prompt_version': 'triage_v1',
            'cached': false,
            'fallback_used': false,
            'fallback_reason': null,
            'flagged': false,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final service = WorkerAIService(
        baseUrl: AppConfig.prodWorkerBaseUrl,
        client: client,
        getAccessToken: () async => 'test-jwt-token',
      );

      final result = await service.triage(
        const TriageInput(caseType: 'bail', answers: {'story': 'আটক ঘটনা'}),
      );

      expect(captured.headers['Authorization'], 'Bearer test-jwt-token');
      expect(captured.url.path, '/v1/ai/triage');
      expect(result.model, 'gemini-3.5-flash-lite');
      expect(result.fallbackUsed, isFalse);
      expect(result.actionsBn, ['থানা থেকে এফআইআর কপি নিন']);
      expect(result.questionsToAskLawyerBn, ['জামিনের শুনানি কবে হতে পারে?']);
    });

    test('triage surfaces 401 unauthenticated error envelope', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {
              'code': 'unauthenticated',
              'message': 'Missing JWT',
              'message_bn': 'লগইন টোকেন পাওয়া যায়নি।',
              'retryable': false,
            },
          }),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final service = WorkerAIService(
        baseUrl: AppConfig.prodWorkerBaseUrl,
        client: client,
      );

      await expectLater(
        () => service.triage(const TriageInput(caseType: 'bail', answers: {})),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'লগইন টোকেন পাওয়া যায়নি।',
          ),
        ),
      );
    });

    test(
      'triage surfaces 429 rate_limited reset_at from error envelope',
      () async {
        final client = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'rate_limited',
                'message': 'Rate limit exceeded',
                'reset_at': '2026-12-21T00:00:00Z',
              },
            }),
            429,
            headers: {'content-type': 'application/json'},
          ),
        );
        final service = WorkerAIService(
          baseUrl: AppConfig.prodWorkerBaseUrl,
          client: client,
        );

        await expectLater(
          () =>
              service.triage(const TriageInput(caseType: 'bail', answers: {})),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'rate_limited 2026-12-21T00:00:00Z',
            ),
          ),
        );
      },
    );

    test('triage falls back to template checklist on HTTP 500', () async {
      final client = MockClient((_) async => http.Response('error', 500));
      final service = WorkerAIService(
        baseUrl: AppConfig.prodWorkerBaseUrl,
        client: client,
      );

      final result = await service.triage(
        const TriageInput(caseType: 'bail', answers: {}),
      );

      expect(result.fallbackUsed, isTrue);
      expect(result.model, 'template');
      expect(result.checklist, isNotEmpty);
    });

    test('triageResultFromJson parses fallback_reason and flagged', () {
      final parsed = triageResultFromJson({
        'case_type': 'bail',
        'urgency': 'high',
        'overview_bn': 'ওভারভিউ',
        'checklist': <Map<String, dynamic>>[],
        'model': 'template',
        'fallback_used': true,
        'fallback_reason': 'banned_phrase_detected',
        'flagged': true,
      });

      expect(parsed.fallbackUsed, isTrue);
      expect(parsed.fallbackReason, 'banned_phrase_detected');
      expect(parsed.flagged, isTrue);
    });
  });

  group('TriageNotifier & TriageResultView integration', () {
    test('TriageNotifier sends story in answers and checks health', () async {
      final recording = _RecordingAIService();
      final container = ProviderContainer(
        overrides: createDiOverrides(aiService: recording),
      );
      addTearDown(container.dispose);

      final notifier = container.read(triageProvider.notifier);
      final health = await notifier.checkGatewayHealth();
      expect(health.hasApiKey, isTrue);
      expect(container.read(triageProvider).health?.provider, 'gemini');

      notifier.setSituationBn('বাড়িওয়ালা নোটিশ ছাড়াই বের করে দিচ্ছে');
      await notifier.submit();

      expect(
        recording.lastInput?.answers['story'],
        'বাড়িওয়ালা নোটিশ ছাড়াই বের করে দিচ্ছে',
      );
    });

    testWidgets('TriageResultView renders live badge, actions, and questions', (
      tester,
    ) async {
      const liveResult = TriageResult(
        caseType: 'bail',
        urgency: 'high',
        overviewBn: 'জামিনের প্রাথমিক নির্দেশনা।',
        actionsBn: ['এফআইআর কপি সংগ্রহ করুন'],
        checklist: [],
        questionsToAskLawyerBn: ['আগাম জামিন সম্ভব কি?'],
        disclaimerBn: canonicalDisclaimerBn,
        model: 'gemini-3.5-flash-lite',
        promptVersion: 'triage_v1',
        fallbackUsed: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TriageResultView(
                result: liveResult,
                onOpenChecklist: () {},
                onReset: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('লাইভ AI (gemini-3.5-flash-lite)'), findsOneWidget);
      expect(find.text('• এফআইআর কপি সংগ্রহ করুন'), findsOneWidget);
      expect(find.text('• আগাম জামিন সম্ভব কি?'), findsOneWidget);
    });
  });

  group('Email + Password Auth integration', () {
    testWidgets('EmailSignInScreen signs in user', (tester) async {
      final repo = _FakeEmailAuthRepo();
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

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'albir@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
      await tester.pump();

      final signInBtn = find.byType(AppButton).first;
      await tester.ensureVisible(signInBtn);
      await tester.tap(signInBtn);
      await tester.pumpAndSettle();

      expect(repo.lastEmail, 'albir@example.com');
      expect(repo.user, isNotNull);
    });

    testWidgets('EmailSignInScreen invokes Continue with Google', (
      tester,
    ) async {
      final repo = _FakeEmailAuthRepo();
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

      final googleBtn = find.textContaining(
        RegExp('Continue with Google|গুগল দিয়ে প্রবেশ করুন'),
      );
      await tester.ensureVisible(googleBtn);
      await tester.tap(googleBtn);
      await tester.pumpAndSettle();

      expect(repo.googleCalled, isTrue);
      expect(repo.user?.role, UserRole.advocate);
    });

    testWidgets('/invoices and /hearing-log routes resolve for advocate', (
      tester,
    ) async {
      final repo = _FakeEmailAuthRepo()
        ..user = const AppUser(
          id: 'adv-1',
          phone: 'adv@legallink.app',
          fullName: 'Advocate Test',
          language: 'bn',
          role: UserRole.advocate,
        );
      final container = ProviderContainer(
        overrides: [
          ...createDiOverrides(),
          authRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) => MaterialApp.router(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: ref.watch(routerProvider),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(routerProvider).go('/invoices');
      await tester.pumpAndSettle();
      expect(find.byType(Bills), findsOneWidget);

      container.read(routerProvider).go('/hearing-log');
      await tester.pumpAndSettle();
      expect(find.byType(HearingLogScreen), findsOneWidget);
    });
  });
}
