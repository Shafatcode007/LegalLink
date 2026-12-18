import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:legal_link/features/cases/data/repositories/case_services.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
import 'package:legal_link/features/cases/data/sources/outbox_store.dart';
import 'package:legal_link/features/cases/domain/case_services.dart';
import 'package:legal_link/features/cases/domain/hearing_outbox.dart';
import 'package:legal_link/features/cases/presentation/screens/notices.dart';
import 'package:legal_link/features/cases/presentation/screens/billing.dart';
import 'package:legal_link/features/triage/domain/entities/summary.dart';

const draft = SummaryDraft(
  draftBn: 'খসড়া',
  disclaimerBn: '',
  model: 'test',
  promptVersion: '1',
);
CaseRow hearing(int id) => {
  'id': '$id',
  'case_id': 'case',
  'hearing_date': '2026-12-16',
  'entered_by': 'a',
  'court': 'Court',
  'outcome_notes': 'Test',
};

void main() {
  testWidgets('PIN pad supports four digits, correction and clearing', (
    tester,
  ) async {
    final service = DemoServices();
    final row = await service.draft('case', 'notes', draft);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [servicesProvider.overrideWithValue(service)],
        child: MaterialApp(home: NoticeEditor(row, 'case', false)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.dialpad));
    await tester.pumpAndSettle();
    for (final key in ['1', '2', '3', '4', '5']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }
    final controller = tester
        .widget<TextField>(find.byType(TextField).last)
        .controller!;
    expect(controller.text, '1234');
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    expect(controller.text, '123');
    await tester.tap(find.byIcon(Icons.clear));
    expect(controller.text, isEmpty);
  });

  testWidgets('stale draft offers both versions and requires a fresh PIN', (
    tester,
  ) async {
    final service = DemoServices();
    final row = await service.draft('case', 'notes', draft);
    final original = {...row};
    row.addAll({'draft_bn': 'server version', 'updated_at': 'changed'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [servicesProvider.overrideWithValue(service)],
        child: MaterialApp(home: NoticeEditor(original, 'case', false)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'local version');
    await tester.enterText(find.byType(TextField).last, '1234');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Keep mine'), findsOneWidget);
    await tester.tap(find.textContaining('Use theirs'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'server version',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      isEmpty,
    );
    expect(await service.notices('case', false), isEmpty);
  });
  testWidgets('client sees rendered HTML without payment controls', (
    tester,
  ) async {
    final service = DemoServices();
    final bill = (await service.invoices('case')).single;
    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: InvoiceScreen(bill, false))),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('INV-2026-001', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });
  test('redact Bangla and ASCII numbers before drafting', () {
    expect(
      redactNotes('০১৭১২৩৪৫৬৭৮ +8801712345678 1234567890'),
      '[PHONE] [PHONE] [NID]',
    );
  });

  test('only published final text is visible to clients', () async {
    final service = DemoServices();
    final row = await service.draft('case', 'notes', draft);
    expect(await service.notices('case', false), isEmpty);
    expect(await service.publish(row['id'], '1234', 'প্রকাশিত'), isTrue);
    final visible = (await service.notices('case', false)).single;
    expect(visible['final_bn'], 'প্রকাশিত');
    expect(visible.containsKey('draft_bn'), isFalse);
    expect(await service.notices('other', false), isEmpty);
  });
  testWidgets('five failures disable publishing and display a countdown', (
    tester,
  ) async {
    final service = DemoServices();
    final row = await service.draft('case', 'notes', draft);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [servicesProvider.overrideWithValue(service)],
        child: MaterialApp(home: NoticeEditor(row, 'case', false)),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.enterText(find.byType(TextField).last, '0000');
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('পিন লক'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(await service.publish(row['id'], '1234', 'final'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });
  test('partial, exact and excessive payments, HTML escaping', () async {
    final service = DemoServices();
    final bill = (await service.invoices('case')).single;
    bill['invoice_no'] = '<script>';
    expect(invoiceHtml(bill), contains('&lt;script&gt;'));
    await service.pay(bill, paisa('12.35'), 'cash', '');
    expect(bill['state'], 'partially_paid');
    expect(balance(bill), 228765);
    expect(() => paymentUpdate(bill, 228766), throwsFormatException);
    await service.pay(bill, 228765, 'bank', '');
    expect(bill['state'], 'paid');
    expect(balance(bill), 0);
  });
  test('FIFO stops offline, excludes SOS, caps at 100, retries once', () async {
    final sent = <String>[];
    var offline = true;
    final q = HearingOutbox('a', [], (_) async {}, (row) async {
      if (offline) {
        throw Offline();
      }
      sent.add(row['id']);
    });
    addTearDown(q.close);
    await expectLater(q.enqueue({'rpc': 'accept_sos'}), throwsArgumentError);
    for (var i = 0; i < 100; i++) {
      await q.enqueue(hearing(i));
    }
    await expectLater(q.enqueue(hearing(100)), throwsStateError);
    await q.flush();
    expect(q.status.count, 100);
    offline = false;
    await Future.wait([q.flush(), q.flush()]);
    expect(sent, List.generate(100, (i) => '$i'));
    expect(q.status.count, 0);
  });
  test('Hive retains pending hearings across restarts per user', () async {
    final dir = await Directory.systemTemp.createTemp('hearing_test');
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    await Hive.openBox<dynamic>('outbox_box');
    final repo = StubCaseRepository();
    final q = openQueue('a', null, repo);
    await q.enqueue(hearing(1));
    q.close();
    await Hive.close();
    await Hive.openBox<dynamic>('outbox_box');
    final other = openQueue('b', null, repo);
    expect(other.status.count, 0);
    other.close();
    final restored = openQueue('a', null, repo);
    expect(restored.status.count, 1);
    await restored.flush();
    expect(restored.status.count, 0);
    restored.close();
  });
}
