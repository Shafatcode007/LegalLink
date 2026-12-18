import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/features/cases/data/repositories/case_services.dart';
import 'package:legal_link/features/cases/data/sources/outbox_store.dart';
import 'package:legal_link/features/cases/domain/case_services.dart';
import 'package:legal_link/features/cases/domain/entities/case_detail.dart';
import 'package:legal_link/features/cases/domain/notice_alerts.dart';
import 'package:legal_link/features/cases/presentation/screens/notices.dart';
import 'package:legal_link/features/triage/domain/entities/summary.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Alerts implements NoticeAlerts {
  final stream = StreamController<String>.broadcast();
  @override
  Stream<String> get changes => stream.stream;
  @override
  bool get available => false;
  @override
  Future<bool> enable() async => false;
}

http.Response response(Object? data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'Content-Type': 'application/json; charset=utf-8'},
);
LiveServices mock(Future<http.Response> Function(http.Request) handler) {
  final client = SupabaseClient(
    'https://supabase.test',
    'public',
    httpClient: MockClient((request) async {
      final res = await handler(request);
      return http.Response.bytes(
        res.bodyBytes,
        res.statusCode,
        headers: res.headers,
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return LiveServices(client);
}

void main() {
  final bill = {
    'id': 'invoice',
    'version': 3,
    'paid_bdt': '2.01',
    'total_bdt': '10.00',
    'state': 'sent',
  };
  test(
    'payment sends one exact versioned RPC, never separate writes',
    () async {
      final calls = <http.Request>[];
      final api = mock((request) async {
        calls.add(request);
        return response({'invoice_id': 'invoice'});
      });
      await api.pay(bill, 799, 'bank', 'ref');
      expect(calls.single.url.path, '/rest/v1/rpc/record_payment');
      expect(jsonDecode(calls.single.body), {
        'p_invoice_id': 'invoice',
        'p_expected_version': 3,
        'p_txn_id': 'ref',
        'p_amount_bdt': '7.99',
        'p_method': 'bank',
      });
    },
  );
  test('stale payment requires explicit review', () async {
    final api = mock(
      (_) async => response({'message': 'sync_conflict', 'code': 'P0001'}, 400),
    );
    await expectLater(
      api.pay(bill, 1, 'cash', ''),
      throwsA(isA<PaymentConflict>()),
    );
  });
  test('client uses the restricted view without draft columns', () async {
    final calls = <http.Request>[];
    final api = mock((req) async {
      calls.add(req);
      return response([]);
    });
    await api.notices('case', false);
    final url = calls.single.url;
    expect(url.path, '/rest/v1/client_ai_summaries');
    expect(url.queryParameters['state'], 'eq.published');
    expect(url.queryParameters['select'], isNot(contains('draft_bn')));
  });
  test('publish accepts only confirmed server success', () async {
    final calls = <http.Request>[];
    final api = mock((req) async {
      calls.add(req);
      return response(calls.length == 1 ? null : {'state': 'published'});
    });
    expect(await api.publish('notice', '0000', 'edit'), isFalse);
    expect(await api.publish('notice', '1234', 'edit'), isTrue);
    expect(calls.last.url.path, '/rest/v1/rpc/publish_ai_summary');
    expect(jsonDecode(calls.last.body), {
      'p_summary_id': 'notice',
      'p_pin': '1234',
      'p_final_bn': 'edit',
    });
  });
  test('server owns hearing identity and publish timestamp', () {
    expect(
      hearingParams({
        'id': 'local',
        'entered_by': 'adv',
        'case_id': 'c',
        'court': 'C',
        'outcome_notes': 'note',
        'hearing_date': '2026-12-18',
        'published_at': 'local time',
      }),
      {
        'p_case_id': 'c',
        'p_court': 'C',
        'p_outcome_notes': 'note',
        'p_hearing_date': '2026-12-18',
        'p_next_hearing_date': null,
        'p_publish': true,
      },
    );
  });
  testWidgets('client notification refreshes only the matching case', (
    tester,
  ) async {
    final service = DemoServices();
    final alerts = Alerts();
    addTearDown(alerts.stream.close);
    final row = await service.draft(
      'c',
      'notes',
      const SummaryDraft(
        draftBn: 'hidden',
        disclaimerBn: '',
        model: 'test',
        promptVersion: '1',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          servicesProvider.overrideWithValue(service),
          noticeAlertsProvider.overrideWithValue(alerts),
        ],
        child: const MaterialApp(
          home: Notices(
            CaseDetail(id: 'c', clientId: 'client', caseType: 'bail'),
            false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('hidden'), findsNothing);
    await service.publish(row['id'], '1234', 'published text');
    alerts.stream.add('other');
    await tester.pumpAndSettle();
    expect(find.text('published text'), findsNothing);
    alerts.stream.add('c');
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == 'published text',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });
}
