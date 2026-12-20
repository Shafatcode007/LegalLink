import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/case_detail.dart';
import '../../domain/repositories/case_repository.dart';
import '../models/case_detail_dto.dart';
import '../sources/hive_case_cache.dart';
import 'stub_case_repository.dart';

/// Live Supabase [CaseRepository] with Hive `cache_box` offline fallback (S4-5).
class SupabaseCaseRepository implements CaseRepository {
  SupabaseCaseRepository(
    this._client, {
    HiveCaseCache? cache,
    StubCaseRepository? stub,
  }) : _cache = cache ?? HiveCaseCache(),
       _stub = stub ?? StubCaseRepository(cache: cache);

  final SupabaseClient _client;
  final HiveCaseCache _cache;
  final StubCaseRepository _stub;

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  bool _isUuid(String value) => _uuidRegex.hasMatch(value);

  @override
  Future<CaseDetailResult> getCaseDetail(
    String caseId, {
    required bool clientReadOnly,
    bool forceOffline = false,
  }) async {
    if (!_isUuid(caseId)) {
      return _stub.getCaseDetail(
        caseId,
        clientReadOnly: clientReadOnly,
        forceOffline: forceOffline,
      );
    }
    final owner = _client.auth.currentUser?.id;
    if (owner == null) throw StateError('Sign in required');
    if (forceOffline) {
      return _readCacheOrThrow(caseId, clientReadOnly, owner);
    }
    try {
      final row = await _client
          .from('cases')
          .select('*, hearings(*)')
          .eq('id', caseId)
          .single()
          .timeout(const Duration(seconds: 12));
      final detail = _filterAndSort(
        CaseDetailDto.fromJson(row),
        clientReadOnly,
      );
      await _cache.save(detail, owner: owner);
      return CaseDetailResult(
        caseDetail: detail,
        fromCache: false,
        cachedAt: DateTime.now().toUtc(),
      );
    } on http.ClientException {
      return _readCacheOrThrow(caseId, clientReadOnly, owner);
    } on TimeoutException {
      return _readCacheOrThrow(caseId, clientReadOnly, owner);
    }
  }

  @override
  Future<HearingEntry> logHearing({
    required String caseId,
    required DateTime hearingDate,
    required String court,
    required String outcomeNotes,
    DateTime? nextHearingDate,
    required bool publishImmediately,
    required String advocateId,
  }) async {
    if (!_isUuid(caseId)) {
      return _stub.logHearing(
        caseId: caseId,
        hearingDate: hearingDate,
        court: court,
        outcomeNotes: outcomeNotes,
        nextHearingDate: nextHearingDate,
        publishImmediately: publishImmediately,
        advocateId: advocateId,
      );
    }
    final now = DateTime.now().toUtc();
    final row = await _client
        .from('hearings')
        .insert({
          'case_id': caseId,
          'hearing_date': hearingDate.toIso8601String().split('T').first,
          'court': court,
          'outcome_notes': outcomeNotes,
          if (nextHearingDate != null)
            'next_hearing_date': nextHearingDate
                .toIso8601String()
                .split('T')
                .first,
          'entered_by': advocateId,
          'published_at': publishImmediately ? now.toIso8601String() : null,
        })
        .select()
        .single();
    return HearingEntryDto.fromJson(row);
  }

  @override
  Future<void> requestUpdate(String caseId) async {
    if (!_isUuid(caseId)) return;
    await _client.rpc('request_update', params: {'p_case_id': caseId});
  }

  CaseDetailResult _readCacheOrThrow(
    String caseId,
    bool clientReadOnly,
    String owner,
  ) {
    final cached = _cache.read(caseId, owner: owner);
    if (cached == null) {
      throw StateError('অফলাইন ক্যাশে এই মামলার তথ্য পাওয়া যায়নি।');
    }
    return CaseDetailResult(
      caseDetail: _filterAndSort(cached.caseDetail, clientReadOnly),
      fromCache: true,
      cachedAt: cached.cachedAt,
    );
  }

  CaseDetail _filterAndSort(CaseDetail detail, bool clientReadOnly) {
    final list = clientReadOnly
        ? detail.hearings.where((h) => h.isPublished).toList()
        : List<HearingEntry>.from(detail.hearings);
    list.sort((a, b) => a.hearingDate.compareTo(b.hearingDate));
    return detail.copyWith(hearings: list);
  }

  /// Subscribe to realtime updates for a case (case:{id} channel, TRD §6.5).
  /// Emits the latest case detail whenever hearings rows change.
  @override
  Stream<CaseDetail> watchCaseDetail(
    String caseId, {
    required bool clientReadOnly,
    required String owner,
  }) async* {
    if (!_isUuid(caseId)) {
      return;
    }
    final controller = StreamController<CaseDetail>();
    final channel = _client.channel('case:$caseId');

    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'hearings',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'case_id',
        value: caseId,
      ),
      callback: (_) => _onCaseChange(controller, caseId, clientReadOnly),
    );

    channel.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError) {
        if (!controller.isClosed) controller.close();
      }
    });

    yield* controller.stream;
    unawaited(_client.removeChannel(channel));
    await controller.close();
  }

  Future<void> _onCaseChange(
    StreamController<CaseDetail> controller,
    String caseId,
    bool clientReadOnly,
  ) async {
    try {
      final row = await _client
          .from('cases')
          .select('*, hearings(*)')
          .eq('id', caseId)
          .single()
          .timeout(const Duration(seconds: 12));
      if (!controller.isClosed) {
        controller.add(
          _filterAndSort(CaseDetailDto.fromJson(row), clientReadOnly),
        );
      }
    } catch (_) {
      // Emit nothing on transient failure; next change will retry.
    }
  }
}
