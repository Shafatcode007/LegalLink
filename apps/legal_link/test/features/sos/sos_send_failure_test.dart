import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:legal_link/features/sos/data/repositories/mock_sos_repository.dart';
import 'package:legal_link/features/sos/data/repositories/supabase_sos_repository.dart';
import 'package:legal_link/features/sos/data/sources/supabase_sos_data_source.dart';
import 'package:legal_link/features/sos/domain/entities/sos_request_item.dart';
import 'package:legal_link/features/sos/domain/repositories/sos_repository.dart';
import 'package:legal_link/features/sos/presentation/notifiers/sos_form_notifier.dart';
import 'package:legal_link/features/sos/presentation/screens/sos_broadcast_form_screen.dart';
import 'package:legal_link/shared/widgets/sync_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, PostgrestException, SupabaseClient;

const _request = SosRequestItem(
  id: 'sos-1',
  clientId: 'client-current',
  personName: 'Test',
  thana: 'Dhanmondi',
  district: 'Dhaka',
  contactPhone: '01711223344',
);

/// The live repository against a server that rejects the insert.
SupabaseSosRepository _rejecting() {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'public-test-key',
    httpClient: MockClient(
      (request) async => http.Response(
        jsonEncode({'code': '22P02', 'message': 'invalid uuid'}),
        400,
        headers: {'content-type': 'application/json'},
        request: request,
      ),
    ),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return SupabaseSosRepository(
    dataSource: SupabaseSosDataSource(client: client),
  );
}

class _Failing extends MockSosRepository {
  @override
  Future<SosRequestItem> broadcastSos(
    SosRequestItem request, {
    required bool isOffline,
  }) async => throw StateError('rejected');
}

void _fill(SosFormNotifier notifier) => notifier
  ..updatePersonName('Test')
  ..updateThana('Dhanmondi')
  ..updateContactPhone('01711223344');

void main() {
  test('a rejected insert throws instead of returning the request', () async {
    await expectLater(
      _rejecting().broadcastSos(_request, isOffline: false),
      throwsA(isA<PostgrestException>()),
    );
  });

  test('a failed send is reported and never marked as broadcast', () async {
    final container = ProviderContainer(
      overrides: [sosRepositoryProvider.overrideWithValue(_rejecting())],
    );
    addTearDown(container.dispose);
    final notifier = container.read(sosFormProvider.notifier);
    _fill(notifier);
    await notifier.submitSos();
    final state = container.read(sosFormProvider);
    expect(state.errorMessage, contains('SOS পাঠানো যায়নি'));
    expect(state.isBroadcastActive, isFalse);
    expect(state.isSubmitting, isFalse);
    expect(state.submittedRequest, isNull);
    expect(state.notifiedAdvocatesCount, 0);
    expect(state.syncStatus, SyncStatus.offline);
  });

  test('a failed sync keeps the request queued', () async {
    final container = ProviderContainer(
      overrides: [sosRepositoryProvider.overrideWithValue(_rejecting())],
    );
    addTearDown(container.dispose);
    final notifier = container.read(sosFormProvider.notifier);
    _fill(notifier);
    notifier.toggleOffline(true);
    await notifier.submitSos();
    await notifier.syncPendingQueue();
    final state = container.read(sosFormProvider);
    expect(state.syncStatus, SyncStatus.queued);
    expect(state.pendingQueueCount, 1);
    expect(state.errorMessage, isNotNull);
  });

  testWidgets('the form shows the failure, not the broadcast screen', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [sosRepositoryProvider.overrideWithValue(_Failing())],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SosBroadcastFormScreen()),
      ),
    );
    final notifier = container.read(sosFormProvider.notifier);
    _fill(notifier);
    unawaited(notifier.submitSos());
    await tester.pumpAndSettle();
    expect(find.textContaining('SOS পাঠানো যায়নি'), findsOneWidget);
    expect(find.textContaining('উকিলকে জানানো হয়েছে'), findsNothing);
  });
}
