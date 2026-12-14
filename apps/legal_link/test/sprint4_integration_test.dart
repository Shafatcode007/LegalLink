import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/features/cases/data/data.dart';
import 'package:legal_link/features/triage/data/worker_ai_service.dart';
import 'package:legal_link/features/triage/domain/entities/triage.dart';
import 'package:legal_link/features/triage/presentation/notifiers/triage_notifier.dart';
import 'package:legal_link/features/triage/presentation/providers/ai_service_provider.dart';

void main() {
  test('cached case is scoped to the signed-in account', () async {
    final cache = HiveCaseCache();
    await cache.save(CaseDetailDto.fromJson({'id': 'abc'}), owner: 'a');
    expect(cache.read('abc', owner: 'a')?.caseDetail.id, 'abc');
    expect(cache.read('abc', owner: 'b'), isNull);
    expect(cache.read('abc'), isNull);
  });

  test('Worker Bangla suggestions reach the case session', () async {
    Map<String, dynamic>? saved;
    final worker = WorkerAIService(
      baseUrl: 'https://worker.test',
      getAccessToken: () async => 'token',
      client: MockClient((request) async {
        expect(request.url.path, '/v1/ai/triage');
        expect(request.headers['Authorization'], 'Bearer token');
        expect(jsonDecode(request.body)['answers']['situation_bn'], 'বেতন');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'case_type': 'labor',
              'checklist': [
                {'item_name_bn': 'বেতন রসিদ', 'importance': 'high'},
              ],
            }),
          ),
          200,
        );
      }),
    );
    final container = ProviderContainer(
      overrides: [
        aiServiceProvider.overrideWithValue(worker),
        saveTriageProvider.overrideWithValue((input) async {
          saved = input;
        }),
      ],
    );
    addTearDown(container.dispose);
    final form = container.read(triageProvider.notifier)
      ..setCaseType('labor')
      ..setSituationBn('বেতন');
    final result = await form.submit(caseId: 'abc');
    expect(result?.checklist.single.itemNameBn, 'বেতন রসিদ');
    expect(saved?['case_id'], 'abc');
    expect(saved?['output']['checklist'].single['importance'], 'high');
  });

  test('a rate limit never becomes a template success', () async {
    final worker = WorkerAIService(
      baseUrl: 'https://worker.test',
      client: MockClient(
        (_) async => http.Response('{"reset_at":"tomorrow"}', 429),
      ),
    );
    await expectLater(
      worker.triage(const TriageInput(caseType: 'bail', answers: {})),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('tomorrow'),
        ),
      ),
    );
  });
}
