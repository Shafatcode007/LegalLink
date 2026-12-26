import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/features/auth/data/supabase_auth_repository.dart';
import 'package:legal_link/features/auth/domain/repositories/auth_repository.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('live auth exposes Google login and redirect events', () {
    final client = SupabaseClient('https://example.test', 'test-key');
    addTearDown(client.dispose);
    final repo = SupabaseAuthRepository(client);
    expect(repo, isA<GoogleAuthRepository>());
    expect(repo, isA<AuthSessionSignedIn>());
  });

  test('email confirmation resumes the chosen role exactly once', () async {
    final requests = <http.Request>[];
    final metadata = <String, dynamic>{};
    final profile = <Map<String, dynamic>>[];
    final session = authSession(metadata);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'public-test-key',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        late final Object body;
        switch (request.url.path) {
          case '/auth/v1/signup':
            metadata.addAll(
              (jsonDecode(request.body) as Map)['data'] as Map<String, dynamic>,
            );
            body = session['user']!;
          case '/auth/v1/token':
            body = session;
          case '/rest/v1/profiles':
            body = profile;
          case '/rest/v1/rpc/complete_signup':
            final data = jsonDecode(request.body) as Map;
            profile.add({
              'id': 'user-id',
              'phone': null,
              'full_name': data['p_full_name'],
              'language': data['p_language'],
              'role': data['p_role'],
            });
            body = profile.single;
          default:
            fail('Unexpected request ${request.url}');
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    final signup = SupabaseAuthRepository(client);
    await expectLater(
      signup.signUpWithProfile(
        email: 'confirmed@example.test',
        password: ' test-password ',
        role: UserRole.advocate,
        fullName: ' Confirmed Advocate ',
        language: 'en',
      ),
      throwsA(isA<AuthFailure>()),
    );
    expect(requests, hasLength(1));
    expect(
      metadata.values,
      containsAll(['advocate', 'Confirmed Advocate', 'en']),
    );
    expect(metadata.values, isNot(contains(' test-password ')));

    // A fresh repository simulates a confirmation link in another browser.
    await client.auth.setInitialSession(jsonEncode(session));
    final returning = SupabaseAuthRepository(client);
    final users = await Future.wait([
      returning.getCurrentUser(),
      returning.getCurrentUser(),
    ]);
    expect(users.map((user) => user!.role), [
      UserRole.advocate,
      UserRole.advocate,
    ]);
    expect((await returning.getCurrentUser())!.language, 'en');
    expect(
      requests.where(
        (request) => request.url.path.endsWith('/complete_signup'),
      ),
      hasLength(1),
    );
  });

  test(
    'registered name signs into Supabase using the Worker session',
    () async {
      final session = authSession({});
      final worker = MockClient((request) async {
        expect(request.url.path, '/v1/auth/name-sign-in');
        expect(jsonDecode(request.body), {
          'name': 'Registered User',
          'password': ' password as entered ',
        });
        return http.Response('{"refresh_token":"worker-token"}', 200);
      });
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.url.queryParameters['grant_type'], 'refresh_token');
          expect(jsonDecode(request.body), {'refresh_token': 'worker-token'});
          return http.Response(
            jsonEncode(session),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      addTearDown(client.dispose);
      final repository = SupabaseAuthRepository(
        client,
        nameLoginUrl: Uri.parse(
          'https://worker.example.test/v1/auth/name-sign-in',
        ),
      );
      await http.runWithClient(
        () => repository.signIn(
          email: ' Registered User ',
          password: ' password as entered ',
        ),
        () => worker,
      );
      expect(client.auth.currentUser?.id, 'user-id');
    },
  );

  test('returning Google user keeps the saved profile role', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'public-test-key',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode([
            {
              'id': 'user-id',
              'phone': null,
              'full_name': 'Google Client',
              'language': 'bn',
              'role': 'client',
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    await client.auth.setInitialSession(
      jsonEncode(
        authSession({
          'legallink_onboarding_role': 'client',
        }, provider: 'google'),
      ),
    );
    final repository = SupabaseAuthRepository(client);
    expect((await repository.getCurrentUser())!.role, UserRole.client);
    expect(requests.single.url.path, '/rest/v1/profiles');
  });

  test('live signup sends only the agreed RPC parameters and refreshes role claims', () async {
    final requests = <http.Request>[];
    final session = authSession({});
    (session['user'] as Map)['phone'] = '8801712345678';
    var role = 'advocate';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'public-test-key',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        final body = request.url.path.contains('/auth/v1/token')
            ? session
            : request.url.path.contains('/profiles')
            ? [
                {
                  'id': 'user-id',
                  'phone': '8801712345678',
                  'full_name': 'Advocate Name',
                  'language': 'bn',
                  'role': role,
                },
              ]
            : <String, dynamic>{};
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    await client.auth.setInitialSession(jsonEncode(session));
    final repository = SupabaseAuthRepository(client);
    await repository.completeSignup(
      role: UserRole.advocate,
      fullName: ' Advocate Name ',
      language: 'bn',
      phone: '+8801712345678',
    );
    final signup = requests.singleWhere(
      (request) => request.url.path.endsWith('/rpc/complete_signup'),
    );
    expect(jsonDecode(signup.body), {
      'p_role': 'advocate',
      'p_full_name': 'Advocate Name',
      'p_language': 'bn',
    });
    expect(
      requests.where((request) => request.url.path.contains('/auth/v1/token')),
      hasLength(1),
    );
    final user = await repository.getCurrentUser();
    expect(user!.phone, '+8801712345678');
    expect(user.role, UserRole.advocate);
    role = 'admin';
    final adminUser = await repository.getCurrentUser();
    expect(adminUser!.phone, '+8801712345678');
    expect(adminUser.role, UserRole.admin);
  });
}

Map<String, dynamic> authSession(
  Map<String, dynamic> metadata, {
  String provider = 'email',
}) => {
  'access_token':
      '${base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'))}.${base64Url.encode(utf8.encode(jsonEncode({'sub': 'user-id', 'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600})))}.signature',
  'refresh_token': 'test-refresh-token',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': 'user-id',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'confirmed@example.test',
    'created_at': '2026-10-01T00:00:00Z',
    'app_metadata': {'provider': provider},
    'user_metadata': metadata,
  },
};
