import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/features/admin/presentation/screens/admin_dashboard.dart';
import 'package:legal_link/features/admin/presentation/screens/admin_cases_screen.dart';
import 'package:legal_link/features/admin/presentation/screens/admin_directory.dart';
import 'package:legal_link/features/admin/presentation/screens/workspace_notices.dart';
import 'package:legal_link/features/home/presentation/widgets/dashboard_notices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:legal_link/features/admin/domain/admin_workspace.dart';
import 'package:legal_link/features/admin/presentation/widgets/notice_composer.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/features/admin/presentation/screens/advocate_profile_view_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';

class _Workspace implements AdminWorkspace {
  @override
  Future<DirectoryProfile?> directoryProfile(String profileId) async => (
    phone: '+8801712345678',
    email: 'directory@example.test',
    language: 'en',
    createdAt: DateTime.utc(2026, 1, 1),
    deactivated: deactivated.contains(profileId),
  );

  final ongoing = <AdminCase>[];
  final archived = <String>[];
  final deactivated = <String>[];

  @override
  Future<List<AdminCase>> cases(int page) async => [...ongoing];

  @override
  Future<void> archiveCase(String id) async {
    archived.add(id);
    ongoing.removeWhere((item) => item.id == id);
  }

  @override
  Future<void> deactivateAccount(String id) async => deactivated.add(id);

  final attempts = <NoticeDraft>[];
  List<WorkspaceNotice> received = [];
  @override
  Future<AdvocateContact?> advocateContact(String advocateId) async =>
      const AdvocateContact(
        phone: '+8801712345678',
        email: 'review@example.test',
      );

  @override
  Future<int> pendingCount() async => 0;
  @override
  Future<int> audienceCount(NoticeAudience audience) async => 3;
  @override
  Future<int> send(NoticeDraft draft) async {
    attempts.add(draft);
    if (attempts.length == 1) throw StateError('Connection lost');
    return draft.expectedCount;
  }

  @override
  Future<List<DirectoryMember>> directory({
    required bool advocates,
    required String search,
    required String? verification,
    required int page,
  }) async => [
    DirectoryMember(
      'member-id',
      advocates ? 'Example Advocate' : 'Example Client',
      advocates ? 'verified' : null,
    ),
  ];
  @override
  Future<List<WorkspaceNotice>> notices({
    required bool sent,
    required int page,
  }) async => received;
}

void main() {
  testWidgets('admin sees case assignments and must confirm archival', (
    tester,
  ) async {
    final workspace = _Workspace()
      ..ongoing.add((
        id: 'case-id',
        number: 'GR-12/2026',
        type: 'family',
        court: 'District Court',
        state: AdminCaseState.active,
        updatedAt: DateTime(2026, 1, 3),
        nextHearing: DateTime(2026, 2, 4),
        client: 'Example Client',
        advocate: 'Example Advocate',
        assigned: true,
      ));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminWorkspaceProvider.overrideWithValue(workspace)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const AdminCasesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('GR-12/2026'), findsOneWidget);
    expect(find.textContaining('Example Client'), findsOneWidget);
    expect(find.textContaining('Example Advocate'), findsOneWidget);
    expect(find.textContaining('Next hearing'), findsOneWidget);
    await tester.tap(find.text('Archive case'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(workspace.archived, isEmpty);
    await tester.tap(find.text('Archive case'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final confirm = find.descendant(
      of: dialog,
      matching: find.widgetWithText(AppButton, 'Archive case'),
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(workspace.archived, ['case-id']);
    expect(find.text('GR-12/2026'), findsNothing);
  });

  for (final advocates in [false, true]) {
    testWidgets('admin can open a member profile (advocates: $advocates)', (
      tester,
    ) async {
      final workspace = _Workspace();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminWorkspaceProvider.overrideWithValue(workspace),
            ...appOverrides,
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: AdminDirectory(advocates: advocates),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(advocates ? 'Example Advocate' : 'Example Client'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profile details'), findsOneWidget);
      expect(find.text('directory@example.test'), findsOneWidget);
      expect(find.text('+8801712345678'), findsOneWidget);
      expect(
        find.text('Review credentials and documents'),
        advocates ? findsOneWidget : findsNothing,
      );
      final deactivate = find.widgetWithText(AppButton, 'Deactivate account');
      await tester.ensureVisible(deactivate);
      await tester.tap(deactivate);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(AlertDialog), matching: deactivate),
      );
      await tester.pumpAndSettle();
      expect(workspace.deactivated, ['member-id']);
      expect(find.text('Account deactivated'), findsOneWidget);
    });
  }

  testWidgets(
    'admin dashboard keeps the verification queue and group notices easy to reach',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminWorkspaceProvider.overrideWithValue(_Workspace())],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: const AdminDashboard(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Verification queue'), findsOneWidget);
      expect(find.text('Clients'), findsOneWidget);
      expect(find.text('Advocates'), findsOneWidget);
      final send = find.text('Send notice');
      await tester.scrollUntilVisible(send, 160);
      await tester.ensureVisible(send);
      await tester.pumpAndSettle();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text('All clients'), findsOneWidget);
      await tester.tap(find.text('All advocates'));
      await tester.pumpAndSettle();
      expect(find.text('Subject'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('admin profile shows contact and drafts the rejection notice', (
    tester,
  ) async {
    final workspace = _Workspace();
    const advocateId = 'adv-001';
    const reason = 'Please upload a clearer certificate.';

    Future<void> showProfile({required bool adminReview}) async {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(adminReview),
          overrides: [
            ...appOverrides,
            adminWorkspaceProvider.overrideWithValue(workspace),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AdvocateProfileViewScreen(
              advocateId: advocateId,
              adminReview: adminReview,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await showProfile(adminReview: false);
    expect(find.text('review@example.test'), findsNothing);
    expect(find.text('Send notice'), findsNothing);

    await showProfile(adminReview: true);
    expect(find.text('+8801712345678'), findsOneWidget);
    expect(find.text('review@example.test'), findsOneWidget);
    final reject = find.widgetWithText(AppButton, 'Reject');
    await tester.ensureVisible(reject);
    await tester.tap(reject);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(AppButton, 'Confirm rejection');
    expect(tester.widget<AppButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField), reason);
    await tester.pump();
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text(reason)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('Advocate verification rejected'),
      ),
      findsOneWidget,
    );
    expect(workspace.attempts, isEmpty);
    await tester.tap(find.widgetWithText(AppButton, 'Review notice'));
    await tester.pumpAndSettle();
    expect(find.text('Recipients · 1'), findsOneWidget);
    expect(workspace.attempts, isEmpty);
    await tester.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(AppButton, 'Send notice'),
      ),
    );
    await tester.pumpAndSettle();
    expect(workspace.attempts.single.recipientId, advocateId);
    expect(workspace.attempts.single.body, reason);
  });

  testWidgets(
    'compact notice row previews the latest subject and opens the full inbox',
    (tester) async {
      final workspace = _Workspace()
        ..received = [
          for (final day in [3, 2, 1])
            WorkspaceNotice(
              'Notice $day',
              'Message $day',
              NoticeAudience.clients,
              DateTime(2026, 12, day),
              0,
            ),
        ];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const Scaffold(body: DashboardNotices(userId: 'member')),
          ),
          GoRoute(
            path: '/platform-notices',
            builder: (_, _) => const WorkspaceNotices(sent: false),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminWorkspaceProvider.overrideWithValue(workspace)],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(DashboardNotices)).height,
        lessThanOrEqualTo(80),
      );
      expect(find.text('Notice 3'), findsOneWidget);
      expect(find.text('Message 3'), findsNothing);
      expect(find.text('Notice 2'), findsNothing);
      expect(find.text('Notice 1'), findsNothing);
      await tester.tap(find.text('Platform notices'));
      await tester.pumpAndSettle();
      expect(find.text('Notice 1'), findsOneWidget);
    },
  );

  testWidgets(
    'group notice shows its audience and retries with the same request ID',
    (tester) async {
      final workspace = _Workspace();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showNoticeComposer(
                  context,
                  workspace,
                  NoticeAudience.advocates,
                ),
                child: const Text('Compose'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Compose'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Maintenance');
      await tester.enterText(
        find.byType(TextField).at(1),
        'The site will restart.',
      );
      await tester.pumpAndSettle();
      final preview = find.widgetWithText(AppButton, 'Review notice');
      expect(tester.widget<AppButton>(preview).onPressed, isNotNull);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.text('All advocates'), findsOneWidget);
      expect(find.text('Recipients · 3'), findsOneWidget);
      final send = find.widgetWithText(AppButton, 'Send notice');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(workspace.attempts, hasLength(1));
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(workspace.attempts, hasLength(2));
      expect(workspace.attempts.first.id, workspace.attempts.last.id);
      expect(workspace.attempts.last.expectedCount, 3);
      expect(find.text('Notice sent · Recipients 3'), findsOneWidget);
    },
  );
}
