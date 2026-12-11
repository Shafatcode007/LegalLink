import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/checklist/checklist.dart';
import 'package:legal_link/features/checklist/data/data.dart';
import 'package:legal_link/shared/shared.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

void main() {
  group('Checklist Domain & State Machine (Sprint 3 B1)', () {
    test('wire values map bidirectionally for all checklist_state values', () {
      for (final state in ChecklistItemState.values) {
        expect(ChecklistItemState.fromWire(state.wireValue), state);
      }
      expect(
        ChecklistItemState.fromWire('unknown_value'),
        ChecklistItemState.suggestedPendingAdvocate,
      );
    });

    test(
      'state machine allows suggested -> approved and guards invalid hops',
      () {
        expect(
          ChecklistItemState.suggestedPendingAdvocate.canTransitionTo(
            ChecklistItemState.approved,
          ),
          isTrue,
        );
        expect(
          ChecklistItemState.suggestedPendingAdvocate.canTransitionTo(
            ChecklistItemState.rejected,
          ),
          isTrue,
        );
        expect(
          ChecklistItemState.suggestedPendingAdvocate.canTransitionTo(
            ChecklistItemState.uploaded,
          ),
          isFalse,
        );
        expect(
          ChecklistItemState.approved.canTransitionTo(
            ChecklistItemState.uploaded,
          ),
          isTrue,
        );
      },
    );

    test('ChecklistItemDto serializes and deserializes snake_case JSON', () {
      final now = DateTime.utc(2026, 11, 2, 10, 0);
      final item = ChecklistItem(
        id: 'item-1',
        caseId: 'case-1',
        templateId: 'tpl-1',
        itemNameBn: 'এফআইআর কপি',
        importance: ChecklistImportance.high,
        status: ChecklistItemState.approved,
        aiReasonBn: 'মামলার মূল দলিল',
        approvedBy: 'adv-1',
        approvedAt: now,
      );

      final json = ChecklistItemDto.toJson(item);
      expect(json['case_id'], 'case-1');
      expect(json['item_name_bn'], 'এফআইআর কপি');
      expect(json['status'], 'approved');
      expect(json['approved_by'], 'adv-1');

      final parsed = ChecklistItemDto.fromJson(json);
      expect(parsed.id, item.id);
      expect(parsed.caseId, item.caseId);
      expect(parsed.status, ChecklistItemState.approved);
      expect(parsed.importance, ChecklistImportance.high);
      expect(parsed.approvedAt, now);
    });
  });

  group('StubChecklistRepository & ChecklistNotifier (Sprint 3 B1)', () {
    late StubChecklistRepository repo;
    late ProviderContainer container;

    setUp(() {
      repo = StubChecklistRepository();
      container = ProviderContainer(
        overrides: [checklistRepositoryProvider.overrideWithValue(repo)],
      );
    });

    tearDown(() => container.dispose());

    test(
      'loads suggested items and transitions suggested -> approved',
      () async {
        final notifier = container.read(checklistProvider.notifier);
        await notifier.load('CASE-2026-DHAKA-001');

        final initial = container.read(checklistProvider);
        expect(initial.items, isNotEmpty);
        expect(initial.suggestedCount, initial.totalCount);
        expect(initial.approvedCount, 0);

        final firstId = initial.items.first.id;
        await notifier.approveItem(firstId, advocateId: 'adv-1');

        final afterOne = container.read(checklistProvider);
        expect(afterOne.items.first.status, ChecklistItemState.approved);
        expect(afterOne.items.first.approvedBy, 'adv-1');
        expect(afterOne.approvedCount, 1);
        expect(afterOne.allSuggestedApproved, isFalse);

        await notifier.approveAllPending(advocateId: 'adv-1');
        final afterAll = container.read(checklistProvider);
        expect(afterAll.suggestedCount, 0);
        expect(afterAll.allSuggestedApproved, isTrue);
      },
    );

    test('rejectItem and markUploaded update item state cleanly', () async {
      final notifier = container.read(checklistProvider.notifier);
      await notifier.load('CASE-2026-DHAKA-001');

      final items = container.read(checklistProvider).items;
      await notifier.approveItem(items[0].id);
      await notifier.markUploaded(items[0].id);
      await notifier.rejectItem(items[1].id, 'অস্পষ্ট কপি');

      final updated = container.read(checklistProvider).items;
      expect(updated[0].status, ChecklistItemState.uploaded);
      expect(updated[1].status, ChecklistItemState.rejected);
      expect(updated[1].rejectReason, 'অস্পষ্ট কপি');
    });

    test('createDiOverrides binds StubChecklistRepository by default', () {
      final containerDefault = ProviderContainer(
        overrides: createDiOverrides(),
      );
      addTearDown(containerDefault.dispose);
      expect(
        containerDefault.read(checklistRepositoryProvider),
        isA<StubChecklistRepository>(),
      );
    });
  });

  group('Checklist UI: Badges, Disclaimer, Transitions, Web & Android (B1-B5)', () {
    Widget buildChecklistApp({
      required String caseId,
      required UserRole role,
      bool? initialAdvocateView,
      bool hasAssignedAdvocate = true,
      StubChecklistRepository? repo,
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
          appModeProvider.overrideWithValue(AppMode.demo),
          authRepositoryProvider.overrideWithValue(authRepo),
          checklistRepositoryProvider.overrideWithValue(
            repo ?? StubChecklistRepository(),
          ),
        ],
        child: MaterialApp(
          home: CaseChecklistScreen(
            caseId: caseId,
            initialAdvocateView: initialAdvocateView,
            hasAssignedAdvocate: hasAssignedAdvocate,
          ),
        ),
      );
    }

    testWidgets(
      'Client view shows Disclaimer Banner & neutral Suggested badges',
      (tester) async {
        await tester.pumpWidget(
          buildChecklistApp(
            caseId: 'CASE-2026-DHAKA-001',
            role: UserRole.client,
            initialAdvocateView: false,
          ),
        );
        await tester.pumpAndSettle();

        // B3: Disclaimer banner visible on client view
        expect(find.byType(AiDisclaimerBanner), findsOneWidget);
        expect(
          find.text('আইনজীবীর অনুমোদন সাপেক্ষে প্রস্তাবিত তালিকা'),
          findsOneWidget,
        );
        expect(find.text('এটি সাধারণ তথ্য, আইনি পরামর্শ নয়।'), findsOneWidget);

        // B2: Suggested styling present, Forest Approved badge absent initially
        expect(find.text('প্রস্তাবিত (Suggested)'), findsWidgets);
        expect(
          find.text('✓ উকিল অনুমোদিত (Approved by your lawyer)'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Unassigned advocate shows burgundy-wash general list warning',
      (tester) async {
        await tester.pumpWidget(
          buildChecklistApp(
            caseId: 'CASE-2026-DHAKA-001',
            role: UserRole.client,
            initialAdvocateView: false,
            hasAssignedAdvocate: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'এটি একটি সাধারণ তালিকা। অনুগ্রহ করে একজন যাচাইকৃত',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'B1 & B2: Advocate approval flips item from Suggested to Forest Approved badge',
      (tester) async {
        await tester.pumpWidget(
          buildChecklistApp(
            caseId: 'CASE-2026-DHAKA-001',
            role: UserRole.advocate,
            initialAdvocateView: true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('প্রস্তাবিত (Suggested)'), findsNWidgets(4));

        // Tap Approve on the first item
        final approveBtn = find.text('অনুমোদন করুন (Approve)').first;
        await tester.ensureVisible(approveBtn);
        await tester.tap(approveBtn);
        await tester.pumpAndSettle();

        // Forest badge renders for approved item
        final approvedText = find.text(
          '✓ উকিল অনুমোদিত (Approved by your lawyer)',
        );
        expect(approvedText, findsOneWidget);

        // Verify the Forest (#2F4A38) container color on the approved badge
        final badgeFinder = find.ancestor(
          of: approvedText,
          matching: find.byType(Container),
        );
        final containers = tester.widgetList<Container>(badgeFinder);
        final hasForest = containers.any(
          (c) =>
              c.decoration is BoxDecoration &&
              (c.decoration as BoxDecoration).color == AppColors.verifiedForest,
        );
        expect(hasForest, isTrue);
      },
    );

    testWidgets('B5: Renders cleanly on Android narrow viewport (360x780)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildChecklistApp(
          caseId: 'CASE-2026-DHAKA-001',
          role: UserRole.client,
          initialAdvocateView: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AiDisclaimerBanner), findsOneWidget);
      expect(find.text('এফআইআর কপি (FIR Copy)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('B5: Renders two-column Web desktop viewport (1280x800)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildChecklistApp(
          caseId: 'CASE-2026-DHAKA-001',
          role: UserRole.client,
          initialAdvocateView: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AiDisclaimerBanner), findsOneWidget);
      expect(find.text('এফআইআর কপি (FIR Copy)'), findsOneWidget);
      expect(
        find.textContaining('পরবর্তী শুনানির আগে 2টি অত্যন্ত প্রয়োজনীয় নথি'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Filter chips and advocate reject reason dialog work', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildChecklistApp(
          caseId: 'CASE-2026-DHAKA-001',
          role: UserRole.advocate,
          initialAdvocateView: true,
        ),
      );
      await tester.pumpAndSettle();

      // Filter to Approved (0 items initially) -> shows empty filter card
      final approvedFilter = find.text('অনুমোদিত (0)');
      await tester.ensureVisible(approvedFilter);
      await tester.tap(approvedFilter);
      await tester.pumpAndSettle();
      expect(find.text('এই ফিল্টারে কোনো নথি নেই।'), findsOneWidget);

      // Return to All filter and open Reject reason dialog
      final allFilter = find.text('সব (4)');
      await tester.ensureVisible(allFilter);
      await tester.tap(allFilter);
      await tester.pumpAndSettle();

      final rejectBtn = find.text('প্রত্যাখ্যান (Reject)').first;
      await tester.ensureVisible(rejectBtn);
      await tester.tap(rejectBtn);
      await tester.pumpAndSettle();

      expect(find.byType(ChecklistRejectDialog), findsOneWidget);
      await tester.tap(find.text('অস্পষ্ট বা অসম্পূর্ণ নথি'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('নিশ্চিত করুন'));
      await tester.pumpAndSettle();

      expect(find.text('প্রত্যাখ্যাত (Rejected)'), findsOneWidget);
      expect(find.text('কারণ: অস্পষ্ট বা অসম্পূর্ণ নথি'), findsOneWidget);
    });

    testWidgets('Client tile shows brass upload progress indicator when busy', (
      tester,
    ) async {
      const item = ChecklistItem(
        id: 'i-1',
        caseId: 'c-1',
        itemNameBn: 'এফআইআর কপি',
        importance: ChecklistImportance.high,
        status: ChecklistItemState.approved,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ChecklistItemTile(
              item: item,
              isAdvocateView: false,
              isBusy: true,
            ),
          ),
        ),
      );

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        find.text('আপলোড হচ্ছে — শুধু এই ডিভাইসে দেখা যাচ্ছে'),
        findsOneWidget,
      );
    });
  });
}
