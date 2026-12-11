import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/checklist/checklist.dart';
import 'package:legal_link/features/checklist/data/data.dart';
import 'package:legal_link/features/triage/triage.dart';
import 'package:legal_link/shared/shared.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

void main() {
  group('TriageNotifier wired to TemplateAIService stub (Sprint 3 B4)', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: createDiOverrides());
    });

    tearDown(() => container.dispose());

    test(
      'submits Q&A answers to stub and returns template checklist',
      () async {
        final notifier = container.read(triageProvider.notifier);
        notifier.setCaseType('family');
        notifier.setArrestStatus('no');
        notifier.setThanaOrCourt('ঢাকা পারিবারিক আদালত');
        notifier.setSituationBn('ভরণপোষণ ও কাবিননামা সংক্রান্ত বিরোধ।');
        notifier.setUrgency('medium');

        final result = await notifier.submit();
        expect(result, isNotNull);
        expect(result!.caseType, 'family');
        expect(result.model, 'template');
        expect(result.fallbackUsed, isTrue);
        expect(result.disclaimerBn, canonicalDisclaimerBn);
        expect(result.checklist.map((e) => e.itemNameBn), [
          'বিবাহের কাবিননামা',
          'ভরণপোষণের হিসাব',
        ]);

        notifier.reset();
        expect(container.read(triageProvider).result, isNull);
      },
    );
  });

  group('TriageFormScreen Widget & Navigation Flow (Sprint 3 B4 & B5)', () {
    Widget buildRouterApp({StubChecklistRepository? checklistRepo}) {
      final authRepo = WidgetFakeAuthRepository()
        ..verifiedPhone = '+8801700000001'
        ..currentUser = const AppUser(
          id: 'client-1',
          phone: '+8801700000001',
          fullName: 'ক্লায়েন্ট ক',
          language: 'bn',
          role: UserRole.client,
        );
      final router = GoRouter(
        initialLocation: '/triage',
        routes: [
          GoRoute(
            path: '/triage',
            builder: (context, state) => const TriageFormScreen(),
          ),
          GoRoute(
            path: '/cases/:caseId/checklist',
            builder: (context, state) => CaseChecklistScreen(
              caseId: state.pathParameters['caseId']!,
              initialAdvocateView: false,
            ),
          ),
        ],
      );
      return ProviderScope(
        overrides: [
          ...createDiOverrides(
            checklistRepository: checklistRepo ?? StubChecklistRepository(),
          ),
          appModeProvider.overrideWithValue(AppMode.demo),
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: MaterialApp.router(routerConfig: router),
      );
    }

    testWidgets('validates situation field and submits Bangla Q&A to stub', (
      tester,
    ) async {
      await tester.pumpWidget(buildRouterApp());
      await tester.pumpAndSettle();

      // 1. Empty submit triggers Bangla validation error
      final submitBtn = find.text('নথির প্রাথমিক তালিকা দেখুন (Submit Q&A)');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('অনুগ্রহ করে ঘটনার সংক্ষিপ্ত বিবরণ লিখুন।'),
        findsOneWidget,
      );

      // 2. Select Family case type and enter situation in Bangla
      final familyChip = find.text('পারিবারিক (Family)');
      await tester.ensureVisible(familyChip);
      await tester.tap(familyChip);
      await tester.pumpAndSettle();

      final situationField = find.byType(TextFormField).last;
      await tester.enterText(
        situationField,
        'পারিবারিক আদালতে ভরণপোষণের আবেদন করতে চাই।',
      );
      await tester.pump();

      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // 3. Stubbed template items & disclaimer banner render
      expect(find.byType(TriageResultView), findsOneWidget);
      expect(find.byType(AiDisclaimerBanner), findsOneWidget);
      expect(find.text('বিবাহের কাবিননামা'), findsOneWidget);
      expect(find.text('ভরণপোষণের হিসাব'), findsOneWidget);
      expect(find.text('প্রস্তাবিত (Suggested)'), findsNWidgets(2));

      // 4. Open Case Checklist navigates and seeds stubbed items
      final openChecklistBtn = find.text(
        'মামলার চেকলিস্টে যান (Open Case Checklist)',
      );
      await tester.ensureVisible(openChecklistBtn);
      await tester.tap(openChecklistBtn);
      await tester.pumpAndSettle();

      expect(find.byType(CaseChecklistScreen), findsOneWidget);
      expect(find.text('বিবাহের কাবিননামা'), findsOneWidget);
      expect(find.byType(AiDisclaimerBanner), findsOneWidget);
    });

    testWidgets(
      'B5: Triage screen renders cleanly on narrow Android (360x780)',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(buildRouterApp());
        await tester.pumpAndSettle();

        expect(find.text('1. আপনার বিষয়টি কোন ধরনের?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('B5: Triage screen renders cleanly on wide Web (1280x800)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(buildRouterApp());
      await tester.pumpAndSettle();

      expect(find.text('1. আপনার বিষয়টি কোন ধরনের?'), findsOneWidget);
      expect(find.byType(AiDisclaimerBanner), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Quick demo scenario chip pre-fills Bangla Q&A and submits', (
      tester,
    ) async {
      await tester.pumpWidget(buildRouterApp());
      await tester.pumpAndSettle();

      final scenarioChip = find.text('জমির দলিল বিরোধ');
      await tester.ensureVisible(scenarioChip);
      await tester.tap(scenarioChip);
      await tester.pumpAndSettle();

      final submitBtn = find.text('নথির প্রাথমিক তালিকা দেখুন (Submit Q&A)');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('দলিল/খতিয়ান'), findsOneWidget);
      expect(find.text('মৌজা ম্যাপ'), findsOneWidget);
    });
  });
}
