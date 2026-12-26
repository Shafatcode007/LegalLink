import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/cases/domain/case_messages.dart';
import 'package:legal_link/features/cases/presentation/screens/case_messages_screen.dart';
import 'package:legal_link/features/home/domain/advocate_work.dart';
import 'package:legal_link/features/home/presentation/widgets/work_cases.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

class _Messages implements CaseMessagesRepository {
  _Messages(this.thread);

  CaseConversation? thread;
  List<CaseMessage> rows = [];
  final attempts = <String>[];
  bool failOnce = true;

  @override
  Future<CaseConversation?> open(String caseId) async => thread;

  @override
  Future<List<CaseMessage>> list(
    CaseConversation thread, {
    int? beforeId,
  }) async => rows;

  @override
  Future<void> send(
    CaseConversation thread,
    String requestId,
    String body,
  ) async {
    attempts.add(requestId);
    if (failOnce) {
      failOnce = false;
      throw StateError('Temporary network failure');
    }
    rows = [
      CaseMessage(
        id: 2,
        senderId: thread.viewerId,
        body: body,
        createdAt: DateTime(2026),
      ),
      ...rows,
    ];
  }
}

Widget _app(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: home,
);

void main() {
  for (final viewer in ['client', 'advocate']) {
    testWidgets('$viewer can read and reply, and retries without duplicating', (
      tester,
    ) async {
      final repository =
          _Messages(
              CaseConversation(
                caseId: 'case',
                clientId: 'client',
                advocateId: 'advocate',
                viewerId: viewer,
                caseNumber: 'GR-42',
                canSend: true,
              ),
            )
            ..rows = [
              CaseMessage(
                id: 1,
                senderId: viewer == 'client' ? 'advocate' : 'client',
                body: 'What is the hearing date?',
                createdAt: DateTime(2026),
              ),
            ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            caseMessagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: _app(const CaseMessagesScreen(caseId: 'case')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('What is the hearing date?'), findsOneWidget);
      expect(
        find.text(viewer == 'client' ? 'Advocate' : 'Client'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextField),
        'The hearing is on Monday.',
      );
      await tester.pump();
      final send = find.widgetWithText(AppButton, 'Send message');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not confirm delivery. Try sending the message again.'),
        findsOneWidget,
      );
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(repository.attempts, hasLength(2));
      expect(repository.attempts.toSet(), hasLength(1));
      expect(find.text('The hearing is on Monday.'), findsOneWidget);

      repository.thread = null;
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(find.text('What is the hearing date?'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'the advocate dashboard title has the case number and client name',
    (tester) async {
      String? opened;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: WorkCases(
              rows: const [
                WorkCase(
                  id: 'case',
                  number: 'GR-42',
                  court: '',
                  type: 'family',
                  clientName: 'Test Client',
                ),
              ],
              open: (path) => opened = path,
              canAccept: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('GR-42 · Test Client'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Case messages'));
      expect(opened, '/cases/case/messages');
    },
  );
}
