import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../../domain/repositories/advocate_requests_repository.dart';
import '../models/incoming_request_dto.dart';
import '../sources/incoming_requests_cache.dart';

/// Live Supabase implementation of [AdvocateRequestsRepository].
///
/// Reads go through `list_advocate_incoming_requests` (migration
/// 20261225000003) — the plain PostgREST embed cannot see pending case
/// metadata or the client name under RLS (Phase 0 probe). Mutations call
/// `accept_advocate_request` / `reject_advocate_request` LIVE ONLY: no
/// outbox wiring exists here by design (TRD §8.4). Errors surface as
/// machine-code [StateError]s; presentation localizes them.
class SupabaseAdvocateRequestsRepository implements AdvocateRequestsRepository {
  SupabaseAdvocateRequestsRepository(
    this._client, {
    IncomingRequestsCache? cache,
  }) : _cache = cache ?? IncomingRequestsCache();

  final SupabaseClient _client;
  final IncomingRequestsCache _cache;

  static const limit = 100;

  String get _uid => _client.auth.currentUser?.id ?? '';

  String _tag(AdvocateRequestStatus? status) => status?.wireValue ?? 'all';

  @override
  Future<IncomingListResult> listIncoming({
    AdvocateRequestStatus? status,
  }) async {
    try {
      final rows = await _client
          .rpc(
            'list_advocate_incoming_requests',
            params: {'p_status': status?.wireValue, 'p_limit': limit},
          )
          .timeout(const Duration(seconds: 12));
      final list = _toList(rows);
      await _cache.save(_uid, _tag(status), list);
      return IncomingListResult(requests: list);
    } on PostgrestException catch (e) {
      throw StateError(mapError(e));
    } on Exception {
      final cached = _cache.read(_uid, _tag(status));
      if (cached != null) {
        return IncomingListResult(
          requests: cached.requests,
          fromCache: true,
          cachedAt: cached.cachedAt,
        );
      }
      throw StateError('network_offline');
    }
  }

  List<AdvocateRequest> _toList(Object? rows) {
    if (rows is! List) return const [];
    return rows
        .cast<Map<String, dynamic>>()
        .map((row) => IncomingRequestDto.fromJson(row).toEntity())
        .toList();
  }

  @override
  Stream<List<AdvocateRequest>> watchIncoming() async* {
    final uid = _uid;
    if (uid.isEmpty) {
      yield const [];
      return;
    }
    final controller = StreamController<List<AdvocateRequest>>();
    final channel = _client.channel('adv-incoming:$uid');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'advocate_requests',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'advocate_id',
        value: uid,
      ),
      callback: (_) => _push(controller),
    );
    channel.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _push(controller);
      } else if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError) {
        if (!controller.isClosed) controller.close();
      }
    });
    yield* controller.stream;
    unawaited(_client.removeChannel(channel));
    await controller.close();
  }

  Future<void> _push(StreamController<List<AdvocateRequest>> c) async {
    try {
      final result = await listIncoming();
      if (!c.isClosed) c.add(result.requests);
    } catch (_) {
      // Transient failure: the next change (or manual refresh) retries.
    }
  }

  @override
  Future<AdvocateRequest> acceptIncoming(String requestId) =>
      _mutate('accept_advocate_request', {'p_request_id': requestId});

  @override
  Future<AdvocateRequest> rejectIncoming(String requestId, {String? reason}) {
    final trimmed = (reason ?? '').trim();
    return _mutate('reject_advocate_request', {
      'p_request_id': requestId,
      'p_reason': trimmed.isEmpty ? null : trimmed,
    });
  }

  Future<AdvocateRequest> _mutate(
    String fn,
    Map<String, dynamic> params,
  ) async {
    try {
      final row = await _client
          .rpc(fn, params: params)
          .timeout(const Duration(seconds: 12));
      return IncomingRequestDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toEntity();
    } on PostgrestException catch (e) {
      throw StateError(mapError(e));
    } on Exception {
      throw StateError('network_offline');
    }
  }

  /// Maps RPC error codes to machine codes for the presentation mapper.
  static String mapError(PostgrestException e) {
    final message = e.message;
    if (message.contains('not_verified_advocate')) {
      return 'not_verified_advocate';
    }
    if (message.contains('request_not_pending')) return 'request_not_pending';
    if (message.contains('case_already_assigned')) {
      return 'case_already_assigned';
    }
    if (message.contains('advocate_specialty_mismatch')) {
      return 'advocate_specialty_mismatch';
    }
    if (message.contains('request_not_found')) return 'request_not_found';
    if (message.contains('reason_too_long')) return 'reason_too_long';
    if (message.contains('invalid_filter')) return 'invalid_filter';
    if (message.contains('rls_denied')) return 'rls_denied';
    return 'unknown_error';
  }
}
