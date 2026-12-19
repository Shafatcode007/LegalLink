import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/app/sync_bar.dart';
import 'package:legal_link/shared/widgets/sync_badge.dart';
import 'package:legal_link/features/cases/data/repositories/case_services.dart';
import 'package:legal_link/features/cases/presentation/screens/billing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:legal_link/features/cases/data/sources/offline_store.dart';
import 'package:legal_link/features/cases/domain/hearing_outbox.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final width in [360.0, 600.0, 1280.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('invoice and sync review at width $width and scale $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 740);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final key = GlobalKey<NavigatorState>();
        final q = HearingOutbox(
          'a',
          [],
          (_) async {},
          (op) async => throw SyncConflict({
            'version': 2,
            'paid_bdt': 100,
            'total_bdt': 200,
          }),
        );
        addTearDown(q.close);
        q.paused = true;
        await q.queue('payments', 'case', {
          'p_expected_version': 1,
          'p_amount_bdt': 100,
        });
        q.paused = false;
        await q.flush();
        final bill = (await DemoServices().invoices('case')).single;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [outboxProvider.overrideWithValue(q)],
            child: MaterialApp(
              navigatorKey: key,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: SyncBar(key, child!),
              ),
              home: InvoiceScreen(bill, false),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(SyncBadge));
        await tester.pumpAndSettle();
        expect(find.textContaining('Keep mine'), findsOneWidget);
        final discard = find.textContaining('Use theirs');
        await tester.ensureVisible(discard);
        await tester.pumpAndSettle();
        await tester.tap(discard);
        await tester.pumpAndSettle();
        expect(q.rows, isEmpty);
        expect(find.byType(SyncBadge), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
  test('core Hive reads survive restart and isolate users and roles', () async {
    final dir = await Directory.systemTemp.createTemp('ll6');
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    await Hive.openBox<dynamic>('cache_box');
    final store = OfflineStore('a');
    for (final path in ['items:c', 'bills:c', 'notices:true:c', 'profile']) {
      await store.fetch(
        path,
        () async => [
          {'id': path},
        ],
      );
    }
    await Hive.close();
    await Hive.openBox<dynamic>('cache_box');
    for (final path in ['items:c', 'bills:c', 'notices:true:c', 'profile']) {
      final rows = await store.fetch(
        path,
        () async => throw http.ClientException('offline'),
      );
      expect(rows.single['id'], path);
      expect(OfflineStore('b').read(path), isNull);
    }
    expect(store.read('notices:false:c'), isNull);
    await expectLater(
      store.fetch(
        'items:c',
        () async =>
            throw const PostgrestException(message: 'denied', code: '42501'),
      ),
      throwsA(isA<PostgrestException>()),
    );
    expect(store.read('items:c'), isNull);
  });

  test('payment conflict pauses FIFO until explicit resolution', () async {
    final sent = <String>[];
    final q = HearingOutbox('a', [], (_) async {}, (row) async {
      if (row['target'] == 'payments' &&
          row['payload']['p_expected_version'] == 1) {
        throw SyncConflict({'version': 2});
      }
      sent.add(row['target']);
    });
    addTearDown(q.close);
    q.paused = true;
    await q.queue('payments', 'c', {'p_expected_version': 1});
    await q.queue('request_update', 'c', {});
    q.paused = false;
    await q.flush();
    expect(q.status.blocked, isTrue);
    expect(q.status.count, 2);
    await q.autoFlush();
    expect(sent, isEmpty);
    await q.resolve(true);
    expect(sent, ['payments', 'request_update']);
    expect(q.status.count, 0);
  });
  test('server choice discards only the stale entry and resumes', () async {
    final sent = <String>[];
    final q = HearingOutbox('a', [], (_) async {}, (op) async {
      if (op['target'] == 'checklist_items') {
        throw SyncConflict({'status': 'approved'});
      }
      sent.add(op['target']);
    });
    addTearDown(q.close);
    q.paused = true;
    await q.queue(
      'checklist_items',
      'c',
      {'status': 'rejected'},
      base: 'old',
      itemId: 'id',
    );
    await q.queue('ai_summaries', 'c', {'draft_bn': 'test'});
    q.paused = false;
    await q.flush();
    await q.resolve(false);
    expect(sent, ['ai_summaries']);
    await expectLater(q.queue('accept_sos', 'c', {}), throwsArgumentError);
    await expectLater(
      q.queue('publish_ai_summary', 'c', {}),
      throwsArgumentError,
    );
  });
  test('transient failures retain entries and pause automatic replay after five attempts', () async {
    final q = HearingOutbox(
      'a',
      [],
      (_) async {},
      (op) async => throw Offline(),
    );
    addTearDown(q.close);
    q.paused = true;
    await q.queue('request_update', 'c', {});
    q.paused = false;
    for (var i = 0; i < 5; i++) {
      await q.flush();
    }
    expect(q.status.blocked, isTrue);
    expect(q.rows.single['attempts'], 5);
    final restored = HearingOutbox(
      'a',
      [...q.rows],
      (_) async {},
      (op) async {},
    );
    addTearDown(restored.close);
    await restored.autoFlush();
    expect(restored.status.blocked, isTrue);
    expect(restored.status.count, 1);
  });
}
