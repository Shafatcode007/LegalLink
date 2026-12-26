import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/features/sos/data/repositories/mock_sos_repository.dart';
import 'package:legal_link/features/sos/data/sources/supabase_sos_data_source.dart';
import 'package:legal_link/features/sos/domain/entities/sos_request_item.dart';
import 'package:legal_link/features/sos/presentation/screens/advocate_sos_inbox_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, PostgrestException, SupabaseClient;

import '../../support/supabase_fixture.dart';

class _FlakyInbox extends MockSosRepository {
  bool failing = true;

  @override
  List<SosRequestItem> getCachedInbox() => const [];

  @override
  Future<List<SosRequestItem>> getAdvocateInbox() async {
    if (failing) throw StateError('offline');
    return const [];
  }
}

void main() {
  test('live error propagates instead of sample alerts', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'public-test-key',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'code': '42601', 'message': 'syntax error'}),
          400,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    await expectLater(
      SupabaseSosDataSource(client: client).fetchOpenAlerts(),
      throwsA(isA<PostgrestException>()),
    );
  });

  test('live empty response stays empty and is ordered safely', () async {
    final fixture = SupabaseFixture((_) async => <Object>[]);
    addTearDown(fixture.client.dispose);
    final source = SupabaseSosDataSource(client: fixture.client);
    expect(await source.fetchOpenAlerts(), isEmpty);
    expect(
      fixture.requests.last.url.queryParameters['order'],
      'created_at.desc',
    );
  });

  for (final (locale, message, retry) in [
    ('en', 'Couldn’t load SOS alerts', 'Retry'),
    ('bn', 'SOS অ্যালার্ট লোড হয়নি', 'আবার চেষ্টা করুন'),
  ]) {
    testWidgets('failed load is not shown as "no SOS" ($locale)', (
      tester,
    ) async {
      final inbox = _FlakyInbox();
      await tester.pumpWidget(
        ProviderScope(
          overrides: createDiOverrides(sosRepository: inbox),
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale(locale),
            home: const AdvocateSosInboxScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('কোনো সক্রিয় জরুরি SOS নেই'), findsNothing);

      inbox.failing = false;
      await tester.tap(find.widgetWithText(AppButton, retry));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsNothing);
      expect(find.text('কোনো সক্রিয় জরুরি SOS নেই'), findsOneWidget);
    });
  }
}
