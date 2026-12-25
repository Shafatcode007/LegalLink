import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:legal_link/features/admin/domain/admin_workspace.dart';
import 'package:legal_link/features/admin/presentation/widgets/notice_composer.dart';
import 'package:legal_link/l10n/app_localizations.dart';

class _Workspace implements AdminWorkspace {
  final attempts = <NoticeDraft>[];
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
  }) async => [];
  @override
  Future<List<WorkspaceNotice>> notices({
    required bool sent,
    required int page,
  }) async => [];
}

void main() {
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
