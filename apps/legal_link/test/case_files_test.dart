import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/cases/domain/case_messages.dart';
import 'package:legal_link/features/documents/domain/case_files.dart';
import 'package:legal_link/features/documents/presentation/screens/case_files_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';

class _Assignment implements CaseMessagesRepository {
  _Assignment(this.viewer);
  final String viewer;

  @override
  Future<CaseConversation?> open(String caseId) async => CaseConversation(
    caseId: caseId,
    clientId: 'client',
    advocateId: 'advocate',
    viewerId: viewer,
    caseNumber: 'GR-42',
    canSend: true,
  );

  @override
  Future<List<CaseMessage>> list(
    CaseConversation thread, {
    int? beforeId,
  }) async => [];

  @override
  Future<void> send(
    CaseConversation thread,
    String requestId,
    String body,
  ) async {}
}

class _Files implements CaseFiles {
  String? uploadedBy;
  String? item;
  String? filename;

  @override
  Future<List<SharedCaseFile>> list(
    CaseConversation thread, {
    required int offset,
    String? checklistItemId,
  }) async => [
    if (filename case final name?)
      SharedCaseFile(
        key: 'key',
        name: name,
        senderId: uploadedBy!,
        createdAt: null,
        mimeType: 'application/pdf',
      ),
  ];

  @override
  Future<void> upload(
    CaseConversation thread,
    SelectedCaseFile file,
    String uploadId, {
    String? checklistItemId,
  }) async {
    uploadedBy = thread.viewerId;
    item = checklistItemId;
    filename = file.name;
  }

  @override
  Future<Uint8List> download(
    CaseConversation thread,
    SharedCaseFile file,
  ) async => Uint8List.fromList([1, 2, 3]);

  @override
  Future<Uri> previewPdf(CaseConversation thread, SharedCaseFile file) async =>
      Uri.parse('https://example.test/document.pdf');
}

class _Device implements CaseFileDevice {
  String? saved;
  @override
  Future<SelectedCaseFile?> pick() async =>
      SelectedCaseFile('court-order.pdf', Uint8List.fromList([1, 2, 3]));

  @override
  Future<void> save(SharedCaseFile file, Uint8List bytes) async {
    expect(bytes, [1, 2, 3]);
    saved = file.name;
  }
}

void main() {
  test(
    'download names cannot carry path separators or Windows device names',
    () {
      expect(safeCaseFileName(r'..\orders\NUL.pdf'), '.._orders_NUL.pdf');
      expect(safeCaseFileName('NUL.pdf'), '_NUL.pdf');
    },
  );

  for (final sender in ['client', 'advocate']) {
    testWidgets(
      '$sender shares a checklist file and the other party downloads it',
      (tester) async {
        final files = _Files();
        final device = _Device();
        var shared = 0;
        Future<void> open(String viewer) async {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey(viewer),
              overrides: [
                caseFilesProvider.overrideWithValue(files),
                caseFileDeviceProvider.overrideWithValue(device),
                caseMessagesRepositoryProvider.overrideWithValue(
                  _Assignment(viewer),
                ),
              ],
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                locale: const Locale('en'),
                home: CaseFilesScreen(
                  caseId: 'case',
                  checklistItemId: 'check-item',
                  onShared: () async {
                    shared++;
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await open(sender);
        expect(find.text('No files shared yet.'), findsOneWidget);
        await tester.tap(find.text('Share a file'));
        await tester.pumpAndSettle();
        expect(files.uploadedBy, sender);
        expect(files.item, 'check-item');
        expect(shared, 1);

        await open(sender == 'client' ? 'advocate' : 'client');
        expect(find.text('court-order.pdf'), findsOneWidget);
        await tester.tap(find.text('Download'));
        await tester.pumpAndSettle();
        expect(device.saved, 'court-order.pdf');
      },
    );
  }
}
