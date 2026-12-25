import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/data/sources/advocate_discovery_cache.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_search_filter.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/client_case.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/public_advocate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Responder = Future<({int status, Object? body})> Function(
  http.Request request,
);

SupabaseClient buildClient(Responder respond) {
  return SupabaseClient(
    'https://example.supabase.co',
    'public-test-key',
    httpClient: MockClient((request) async {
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

Future<void> signIn(SupabaseClient client) async {
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': 'client-1',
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
        'id': 'client-1',
        'aud': 'authenticated',
        'role': 'authenticated',
        'phone': '8801712345678',
        'created_at': '2026-10-01T00:00:00Z',
        'app_metadata': {'role': 'client'},
        'user_metadata': <String, dynamic>{},
      },
    }),
  );
}

({int status, Object? body}) rpcError(String message) =>
    (status: 400, body: {'code': 'P0001', 'message': message});

void main() {
  group('RPC error code → Bangla message mapping', () {
    test('request_already_pending maps to a calm Bangla error', () async {
      final client = buildClient(
        (request) async =>
            rpcError('request_advocate\nrequest_already_pending'),
      );
      await signIn(client);
      final repo = SupabaseAdvocateDiscoveryRepository(client);
      await expectLater(
        repo.requestAdvocate(caseId: 'c-1', advocateId: 'a-1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('ইতিমধ্যে অপেক্ষমাণ'),
          ),
        ),
      );
    });

    test(
      'not_verified_advocate / case_already_assigned / rate_limited map',
      () async {
        final expectations = {
          'not_verified_advocate': 'যাচাইকৃত নন',
          'case_already_assigned': 'ইতিমধ্যে আইনজীবী নির্ধারিত',
          'rate_limited': 'কিছুক্ষণ পরে আবার চেষ্টা',
        };
        for (final entry in expectations.entries) {
          final client = buildClient(
            (request) async => rpcError('request_advocate\n${entry.key}'),
          );
          await signIn(client);
          final repo = SupabaseAdvocateDiscoveryRepository(client);
          await expectLater(
            repo.requestAdvocate(caseId: 'c-1', advocateId: 'a-1'),
            throwsA(
              isA<StateError>().having(
                (e) => e.message,
                'message',
                contains(entry.value),
              ),
            ),
            reason: entry.key,
          );
        }
      },
    );

    test('unknown codes get a generic retry hint, never a raw dump', () async {
      final client = buildClient(
        (request) async => rpcError('some_internal_detail_leak'),
      );
      await signIn(client);
      final repo = SupabaseAdvocateDiscoveryRepository(client);
      await expectLater(
        repo.requestAdvocate(caseId: 'c-1', advocateId: 'a-1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('সম্পন্ন করা যায়নি'),
              isNot(contains('some_internal_detail_leak')),
            ),
          ),
        ),
      );
    });
  });

  group('Success paths', () {
    test('searchAdvocates parses rows and writes the account cache', () async {
      final client = buildClient((request) async {
        if (request.url.path.endsWith('/rpc/advocate_search_v2')) {
          return (
            status: 200,
            body: [
              {
                'id': 'a-1',
                'full_name': 'Karim Rahman',
                'avatar_url': null,
                'specializations': ['bail'],
                'courts': ['Dhaka CMM Court 1'],
                'districts': ['Dhaka'],
                'languages': ['bn'],
                'years_practice': 12,
                'fee_min_bdt': '5000.00',
                'fee_max_bdt': '15000.00',
                'verification': 'verified',
              },
            ],
          );
        }
        return (status: 404, body: {'message': 'not routed'});
      });
      await signIn(client);
      final cache = AdvocateDiscoveryCache();
      final repo = SupabaseAdvocateDiscoveryRepository(client, cache: cache);

      final results = await repo.searchAdvocates(
        const AdvocateSearchFilter(district: 'Dhaka'),
      );
      expect(results.single.fullName, 'Karim Rahman');
      expect(results.single.feeMinBdt, 5000);

      const sameFilter = AdvocateSearchFilter(district: 'Dhaka');
      expect(cache.readSearch('client-1', sameFilter.cacheKey), isNotNull);
    });

    test('createClientCase returns the brief', () async {
      final client = buildClient(
        (request) async => (
          status: 200,
          body: {
            'id': 'c-9',
            'case_number': 'GR-9/2026',
            'case_type': 'bail',
            'district': 'Dhaka',
            'court': 'Dhaka CMM Court 1',
            'state': 'created',
          },
        ),
      );
      await signIn(client);
      final repo = SupabaseAdvocateDiscoveryRepository(client);
      final brief = await repo.createClientCase(
        const ClientCaseDraft(caseType: 'bail', caseNumber: 'GR-9/2026'),
      );
      expect(brief.id, 'c-9');
      expect(brief.caseNumber, 'GR-9/2026');
    });

    test('listClientRequests embeds case info and advocate names', () async {
      final client = buildClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/advocate_requests')) {
          return (
            status: 200,
            body: [
              {
                'id': 'r-1',
                'case_id': 'c-1',
                'client_id': 'client-1',
                'advocate_id': 'a-1',
                'message': null,
                'status': 'pending',
                'rejection_reason': null,
                'responded_at': null,
                'created_at': '2026-12-25T00:00:00Z',
                'cases': {
                  'case_number': 'GR-1/2026',
                  'case_type': 'bail',
                  'district': 'Dhaka',
                  'court': 'Dhaka CMM Court 1',
                },
              },
            ],
          );
        }
        if (path.endsWith('/advocate_public')) {
          return (
            status: 200,
            body: [
              {'id': 'a-1', 'full_name': 'Karim Rahman'},
            ],
          );
        }
        return (status: 404, body: {'message': 'not routed'});
      });
      await signIn(client);
      final repo = SupabaseAdvocateDiscoveryRepository(client);
      final requests = await repo.listClientRequests();
      expect(requests.single.caseNumber, 'GR-1/2026');
      expect(requests.single.advocateName, 'Karim Rahman');
      expect(requests.single.reRequestQuery, contains('type=bail'));
    });
  });

  group('Offline fallback', () {
    test(
      'search falls back to the account-scoped cache on network failure',
      () async {
        final client = buildClient((request) async {
          throw http.ClientException('offline');
        });
        await signIn(client);
        final cache = AdvocateDiscoveryCache();
        const filter = AdvocateSearchFilter(district: 'Dhaka');
        await cache.saveSearch('client-1', filter.cacheKey, [
          const PublicAdvocate(id: 'a-1', fullName: 'Karim Rahman'),
        ]);
        final repo = SupabaseAdvocateDiscoveryRepository(client, cache: cache);
        final results = await repo.searchAdvocates(filter);
        expect(results.single.id, 'a-1');
      },
    );

    test(
      'network failure without cache surfaces the offline Bangla message',
      () async {
        final client = buildClient((request) async {
          throw http.ClientException('offline');
        });
        await signIn(client);
        final repo = SupabaseAdvocateDiscoveryRepository(client);
        await expectLater(
          repo.searchAdvocates(const AdvocateSearchFilter()),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('ইন্টারনেট সংযোগ নেই'),
            ),
          ),
        );
      },
    );
  });
}
