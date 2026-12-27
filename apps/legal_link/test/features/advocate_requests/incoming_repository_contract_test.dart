import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_requests/data/repositories/supabase_advocate_requests_repository.dart';
import 'package:legal_link/features/advocate_requests/data/sources/incoming_requests_cache.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Responder = Future<({int status, Object? body})> Function(
  http.Request request,
);

SupabaseClient buildClient(Responder respond, {List<http.Request>? log}) {
  return SupabaseClient(
    'https://example.supabase.co',
    'public-test-key',
    httpClient: MockClient((request) async {
      log?.add(request);
      final result = await respond(request);
      return http.Response(
        jsonEncode(result.body),
        result.status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
}

Future<void> signIn(SupabaseClient client, {String uid = 'adv-user'}) async {
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': uid,
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      }),
    ),
  );
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': 'eyJhbGciOiJIUzI1NiJ9.$payload.signature',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': uid,
        'aud': 'authenticated',
        'role': 'authenticated',
        'phone': '8801712345678',
        'created_at': '2026-10-01T00:00:00Z',
        'app_metadata': {'role': 'advocate'},
        'user_metadata': <String, dynamic>{},
      },
    }),
  );
}

Map<String, dynamic> rpcRow({String id = 'r-1', String status = 'pending'}) => {
  'id': id,
  'case_id': 'c-1',
  'client_id': 'cl-1',
  'advocate_id': 'adv-user',
  'case_number': 'GR-1/2026',
  'case_type': 'bail',
  'district': 'Dhaka',
  'court': 'Dhaka CMM Court 1',
  'case_description': 'বিবরণ',
  'client_name': 'ক্লায়েন্ট ক',
  'message': null,
  'status': status,
  'rejection_reason': null,
  'created_at': '2026-12-25T03:00:00Z',
  'responded_at': null,
  'updated_at': '2026-12-25T03:00:00Z',
};

void main() {
  group('list_advocate_incoming_requests reads', () {
    test('parses RPC rows into entities and primes the cache', () async {
      final client = buildClient((request) async {
        if (request.url.path.endsWith('/rpc/list_advocate_incoming_requests')) {
          return (status: 200, body: [rpcRow()]);
        }
        return (status: 404, body: {'message': 'not routed'});
      });
      await signIn(client);
      final cache = IncomingRequestsCache();
      final repo = SupabaseAdvocateRequestsRepository(client, cache: cache);

      final result = await repo.listIncoming();
      expect(result.fromCache, isFalse);
      final row = result.requests.single;
      expect(row.caseNumber, 'GR-1/2026');
      expect(row.clientName, 'ক্লায়েন্ট ক');
      expect(row.status, AdvocateRequestStatus.pending);

      final cached = cache.read('adv-user', 'all');
      expect(cached, isNotNull);
      expect(cached!.requests.single.id, 'r-1');
    });

    test('passes p_status and p_limit through to the RPC', () async {
      final log = <http.Request>[];
      final client = buildClient(
        (request) async => (status: 200, body: <Object>[]),
        log: log,
      );
      await signIn(client);
      final repo = SupabaseAdvocateRequestsRepository(client);
      final result = await repo.listIncoming(
        status: AdvocateRequestStatus.rejected,
      );
      expect(result.requests, isEmpty);
      final body = jsonDecode(log.single.body) as Map<String, dynamic>;
      expect(body['p_status'], 'rejected');
      expect(body['p_limit'], 100);
    });

    test('offline network failure falls back to the account cache', () async {
      final client = buildClient((request) async {
        throw http.ClientException('offline');
      });
      await signIn(client);
      final cache = IncomingRequestsCache();
      await cache.save('adv-user', 'all', [
        const AdvocateRequest(
          id: 'cached-1',
          caseId: 'c-9',
          clientId: 'cl-9',
          advocateId: 'adv-user',
          caseNumber: 'GR-CACHED/2026',
          caseType: 'bail',
        ),
      ]);
      final repo = SupabaseAdvocateRequestsRepository(client, cache: cache);

      final result = await repo.listIncoming();
      expect(result.fromCache, isTrue);
      expect(result.requests.single.id, 'cached-1');
    });

    test('offline without cache surfaces the machine code', () async {
      final client = buildClient((request) async {
        throw http.ClientException('offline');
      });
      await signIn(client);
      final repo = SupabaseAdvocateRequestsRepository(client);
      await expectLater(
        repo.listIncoming(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'network_offline',
          ),
        ),
      );
    });
  });

  group('Live-only mutations', () {
    test('accept maps Postgrest codes to machine codes', () async {
      final client = buildClient(
        (request) async => (
          status: 400,
          body: {'code': 'P0001', 'message': 'case_already_assigned'},
        ),
      );
      await signIn(client);
      final repo = SupabaseAdvocateRequestsRepository(client);
      await expectLater(
        repo.acceptIncoming('r-1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'case_already_assigned',
          ),
        ),
      );
    });

    test('a specialty mismatch keeps its own machine code', () async {
      final client = buildClient(
        (request) async => (
          status: 400,
          body: {'code': 'P0001', 'message': 'advocate_specialty_mismatch'},
        ),
      );
      await signIn(client);
      await expectLater(
        SupabaseAdvocateRequestsRepository(client).acceptIncoming('r-1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'advocate_specialty_mismatch',
          ),
        ),
      );
    });

    test('neither accept nor reject ever touches the offline outbox', () async {
      final log = <http.Request>[];
      final client = buildClient(
        (request) async => (status: 200, body: rpcRow(status: 'accepted')),
        log: log,
      );
      await signIn(client);
      final repo = SupabaseAdvocateRequestsRepository(client);

      await repo.acceptIncoming('r-1');
      await repo.rejectIncoming('r-2', reason: '  ব্যস্ত  ');

      final paths = log.map((r) => r.url.path).toList();
      expect(
        paths.where((p) => p.contains('offline_sync_queue')),
        isEmpty,
        reason: 'mutations must stay live-only (TRD §8.4 / ADR-016)',
      );
      expect(
        paths.where((p) => p.endsWith('/rpc/accept_advocate_request')),
        hasLength(1),
      );
      expect(
        paths.where((p) => p.endsWith('/rpc/reject_advocate_request')),
        hasLength(1),
      );
      // Blank reasons are normalized to null server-side anyway; verify
      // the trim happens client-side too.
      final rejectBody = jsonDecode(log.last.body) as Map<String, dynamic>;
      expect(rejectBody['p_reason'], 'ব্যস্ত');
    });
  });
}
