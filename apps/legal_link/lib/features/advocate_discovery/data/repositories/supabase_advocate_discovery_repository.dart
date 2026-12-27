import 'dart:async';

import 'package:legal_link/core/ordered_query.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/advocate_request.dart';
import '../../domain/entities/advocate_search_filter.dart';
import '../../domain/entities/case_lookup.dart';
import '../../domain/entities/client_case.dart';
import '../../domain/entities/legal_statute.dart';
import '../../domain/entities/offence.dart';
import '../../domain/entities/public_advocate.dart';
import '../../domain/repositories/advocate_discovery_repository.dart';
import '../models/advocate_request_dto.dart';
import '../models/case_lookup_dto.dart';
import '../models/client_case_dto.dart';
import '../models/legal_statute_dto.dart';
import '../models/offence_dto.dart';
import '../models/public_advocate_dto.dart';
import '../sources/advocate_discovery_cache.dart';

/// Live Supabase implementation of [AdvocateDiscoveryRepository].
///
/// All mutations go through the security-definer RPCs from migration
/// 20261225000002 (SELECT-only RLS on advocate_requests). Postgrest
/// error codes are mapped to calm Bangla [StateError] messages (repo
/// convention — see SupabaseCaseRepository). Network failures fall back
/// to the account-scoped Hive cache for reads; writes are never queued
/// silently (requests are live-validated).
class SupabaseAdvocateDiscoveryRepository
    implements AdvocateDiscoveryRepository {
  SupabaseAdvocateDiscoveryRepository(
    this._client, {
    AdvocateDiscoveryCache? cache,
  }) : _cache = cache ?? AdvocateDiscoveryCache();

  final SupabaseClient _client;
  final AdvocateDiscoveryCache _cache;

  static const offlineMessage = 'ইন্টারনেট সংযোগ নেই — আবার চেষ্টা করুন।';

  String get _uid => _client.auth.currentUser?.id ?? '';

  @override
  Future<List<PublicAdvocate>> searchAdvocates(
    AdvocateSearchFilter filter,
  ) async {
    if (filter.validationError() != null) {
      throw StateError('ফিল্টার সঠিক নয়।');
    }
    try {
      final rows = await _client
          .rpc('advocate_search_v2', params: _searchParams(filter))
          .timeout(const Duration(seconds: 12));
      final list = _toAdvocates(rows);
      await _cache.saveSearch(_uid, filter.cacheKey, list);
      return list;
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      final cached = _cache.readSearch(_uid, filter.cacheKey);
      if (cached != null) return cached.advocates;
      throw StateError(offlineMessage);
    }
  }

  Map<String, dynamic> _searchParams(AdvocateSearchFilter filter) => {
    'p_type': filter.type,
    'p_district': filter.district,
    'p_court': filter.court,
    'p_min_fee': filter.minFee,
    'p_max_fee': filter.maxFee,
    'p_min_years': filter.minYears,
    'p_lang': filter.lang,
    'p_query': (filter.query ?? '').trim().isEmpty
        ? null
        : filter.query!.trim(),
    'p_limit': filter.limit,
    'p_offset': filter.offset,
  };

  List<PublicAdvocate> _toAdvocates(Object? rows) {
    if (rows is! List) return const [];
    return rows
        .cast<Map<String, dynamic>>()
        .map((row) => PublicAdvocateDto.fromJson(row).toEntity())
        .where((advocate) => advocate.isVerified)
        .toList();
  }

  @override
  Future<PublicAdvocate?> getVerifiedAdvocate(String advocateId) async {
    try {
      final rows = await _client
          .from('advocate_public')
          .select('*')
          .eq('id', advocateId)
          .limit(1)
          .timeout(const Duration(seconds: 12));
      return _toAdvocates(rows).firstOrNull;
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  @override
  Future<List<ClientCaseBrief>> listUnassignedClientCases() async {
    // A missing/expired session must surface as an error, never as a silent
    // empty list: PostgREST + RLS answer an empty/anon identity with 200 and
    // zero rows, which would masquerade as "no open cases" in the sheet.
    if (_uid.isEmpty) throw StateError('session_required');
    try {
      final rows = await _client
          .from('cases')
          .select('id, case_number, case_type, district, court, state')
          .eq('client_id', _uid)
          .isFilter('advocate_id', null)
          .inFilter('state', ['created', 'active'])
          .orderBy('created_at.desc')
          .timeout(const Duration(seconds: 12));
      return await _withPendingCounts(rows);
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  Future<List<ClientCaseBrief>> _withPendingCounts(
    List<Map<String, dynamic>> rows,
  ) async {
    final ids = rows.map((r) => r['id'] as String).toList();
    final counts = <String, int>{};
    if (ids.isNotEmpty) {
      try {
        final pending = await _client
            .from('advocate_requests')
            .select('case_id')
            .inFilter('case_id', ids)
            .eq('status', 'pending')
            .timeout(const Duration(seconds: 12));
        for (final row in pending) {
          final caseId = row['case_id'] as String;
          counts[caseId] = (counts[caseId] ?? 0) + 1;
        }
      } on Exception {
        // Pending counts are decorative; never fail the list for them.
      }
    }
    return rows
        .map(
          (row) =>
              ClientCaseDto.fromJson(row)
                  .toEntity(pendingRequestCount: counts[row['id']] ?? 0),
        )
        .toList();
  }

  @override
  Future<List<AdvocateRequest>> listClientRequests() async {
    if (_uid.isEmpty) throw StateError('session_required');
    try {
      final rows = await _fetchRequestRows();
      final names = await _advocateNames(
        rows.map((r) => r['advocate_id'] as String).toList(),
      );
      return rows
          .map(
            (row) =>
                AdvocateRequestDto.fromJson(row)
                    .toEntity()
                    .copyWith(advocateName: names[row['advocate_id']]),
          )
          .toList();
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      final cached = _cache.readRequests(_uid);
      if (cached != null) return cached.requests;
      throw StateError(offlineMessage);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchRequestRows() async {
    final rows = await _client
        .from('advocate_requests')
        .select(
          'id, case_id, client_id, advocate_id, message, status, '
          'rejection_reason, responded_at, created_at, '
          'cases(case_number, case_type, district, court)',
        )
        .eq('client_id', _uid)
        .orderBy('created_at.desc')
        .timeout(const Duration(seconds: 12));
    await _cache.saveRequests(
      _uid,
      rows.map((row) => AdvocateRequestDto.fromJson(row).toEntity()).toList(),
    );
    return rows;
  }

  Future<Map<String, String>> _advocateNames(List<String> advocateIds) async {
    final unique = advocateIds.toSet().toList();
    if (unique.isEmpty) return const {};
    try {
      final rows = await _client
          .from('advocate_public')
          .select('id, full_name')
          .inFilter('id', unique)
          .timeout(const Duration(seconds: 12));
      return {
        for (final row in rows) row['id'] as String: row['full_name'] as String,
      };
    } on Exception {
      return const {};
    }
  }

  @override
  Stream<List<AdvocateRequest>> watchClientRequests() async* {
    final uid = _uid;
    if (uid.isEmpty) {
      yield const [];
      return;
    }
    final controller = StreamController<List<AdvocateRequest>>();
    final channel = _client.channel('adv-requests:$uid');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'advocate_requests',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'client_id',
        value: uid,
      ),
      callback: (_) => _pushRequests(controller),
    );
    channel.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _pushRequests(controller);
      } else if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError) {
        if (!controller.isClosed) controller.close();
      }
    });
    yield* controller.stream;
    unawaited(_client.removeChannel(channel));
    await controller.close();
  }

  Future<void> _pushRequests(StreamController<List<AdvocateRequest>> c) async {
    try {
      final list = await listClientRequests();
      if (!c.isClosed) c.add(list);
    } catch (_) {
      // Transient failure: the next change (or pull) will retry.
    }
  }

  @override
  Future<ClientCaseBrief> createClientCase(ClientCaseDraft draft) async {
    try {
      final row = await _client
          .rpc('create_client_case', params: draft.toRpcParams())
          .timeout(const Duration(seconds: 12));
      return ClientCaseDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toEntity();
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  @override
  Future<AdvocateRequest> requestAdvocate({
    required String caseId,
    required String advocateId,
    String? message,
  }) => _rpcRequest('request_advocate', {
    'p_case_id': caseId,
    'p_advocate_id': advocateId,
    'p_message': message,
  });

  @override
  Future<AdvocateRequest> requestAdvocateWithNewCase({
    required ClientCaseDraft draft,
    required String advocateId,
    String? message,
  }) => _rpcRequest('request_advocate_with_new_case', {
    'p_advocate_id': advocateId,
    ...draft.toRpcParams(),
    'p_message': message,
  });

  @override
  Future<AdvocateRequest> cancelRequest(String requestId) =>
      _rpcRequest('cancel_advocate_request', {'p_request_id': requestId});

  @override
  Future<CaseLookupResult> lookupCaseByNumber({
    required String caseNumber,
    String? district,
    String? court,
  }) async {
    // Lookup is live-only by design (PRD §18: no offline cache may fake a
    // not_found); a missing/expired session surfaces as an error, exactly
    // like listUnassignedClientCases (PR #81 contract).
    if (_uid.isEmpty) throw StateError('session_required');
    try {
      final json = await _client
          .rpc(
            'lookup_case_by_number',
            params: {
              'p_case_number': caseNumber,
              'p_district': district,
              'p_court': court,
            },
          )
          .timeout(const Duration(seconds: 12));
      return CaseLookupResultDto.fromJson(
        Map<String, dynamic>.from(json as Map),
      ).toEntity();
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  @override
  Future<ClientCaseBrief> createClientCaseFromRecord({
    required String publicRecordId,
    String? description,
  }) async {
    if (_uid.isEmpty) throw StateError('session_required');
    try {
      final row = await _client
          .rpc(
            'create_client_case_from_record',
            params: {
              'p_public_record_id': publicRecordId,
              'p_description': description,
            },
          )
          .timeout(const Duration(seconds: 12));
      return ClientCaseDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toEntity();
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  @override
  Future<List<LegalStatuteRef>> getStatutesForCaseType(
    String caseType, {
    int limit = 4,
  }) async {
    // Metadata-only catalog read; live-only like the lookup itself —
    // never fake an empty list on session/offline failure.
    if (_uid.isEmpty) throw StateError('session_required');
    try {
      final rows = await _client
          .rpc(
            'get_statutes_for_case_type',
            params: {'p_case_type': caseType, 'p_limit': limit},
          )
          .timeout(const Duration(seconds: 12));
      if (rows is! List) return const [];
      return rows
          .cast<Map<String, dynamic>>()
          .map((row) => LegalStatuteDto.fromJson(row).toEntity())
          .toList();
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  @override
  Future<OffenceGuide> getOffenceGuide({
    String? caseType,
    String? caseId,
  }) async => offenceGuideFromJson(
    Map<String, dynamic>.from(
      await _rpc('get_offence_guide', {
        'p_case_type': caseType,
        'p_case_id': caseId,
      }) as Map,
    ),
  );

  @override
  Future<void> setCaseOffence({required String caseId, String? offenceId}) =>
      _rpc('set_case_offence', {
        'p_case_id': caseId,
        'p_offence_id': offenceId,
      });

  Future<Object?> _rpc(String fn, Map<String, dynamic> params) async {
    if (_uid.isEmpty) throw StateError('session_required');
    try {
      return await _client
          .rpc<Object?>(fn, params: params)
          .timeout(const Duration(seconds: 12));
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  Future<AdvocateRequest> _rpcRequest(
    String fn,
    Map<String, dynamic> params,
  ) async {
    try {
      final row = await _client
          .rpc(fn, params: params)
          .timeout(const Duration(seconds: 12));
      return AdvocateRequestDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toEntity();
    } on PostgrestException catch (e) {
      throw StateError(mapPostgrestError(e));
    } on Exception {
      throw StateError(offlineMessage);
    }
  }

  /// RPC error code → calm Bangla copy, checked in order (first match
  /// wins); unknown codes fall through to a generic retry hint — never a
  /// raw error dump (ui_ux.md §4.4). Codes raised by migrations
  /// 20261225000002 / 20261225000004.
  static const List<(String, String)> _errorCopies = [
    ('not_verified_advocate', 'এই আইনজীবী যাচাইকৃত নন।'),
    (
      'request_already_pending',
      'এই আইনজীবীর সাথে আপনার অনুরোধ ইতিমধ্যে অপেক্ষমাণ আছে।',
    ),
    ('case_already_assigned', 'এই মামলায় ইতিমধ্যে আইনজীবী নির্ধারিত হয়েছে।'),
    ('case_not_open', 'এই মামলাটি এখন অনুরোধের জন্য খোলা নেই।'),
    ('case_closed', 'মামলাটি বন্ধ — আইনের ধারা আর পরিবর্তন করা যাবে না।'),
    ('offence_not_found', 'এই আইনের ধারাটি আর পাওয়া যাচ্ছে না।'),
    ('case_not_found', 'মামলাটি পাওয়া যায়নি — এটি আপনার মামলা নয়।'),
    ('request_not_pending', 'অনুরোধটি আর অপেক্ষমাণ নেই।'),
    (
      'rate_limited',
      'অনেক বেশি অনুরোধ হয়েছে — কিছুক্ষণ পরে আবার চেষ্টা করুন।',
    ),
    ('message_too_long', 'বার্তা খুব বড় — ১০০০ অক্ষরের কম রাখুন।'),
    ('case_number_too_long', 'মামলার নম্বর খুব বড় — ৮০ অক্ষরের কম রাখুন।'),
    ('description_too_long', 'বিবরণ খুব বড় — ২০০০ অক্ষরের কম রাখুন।'),
    ('invalid_case_type', 'তথ্য বা ফিল্টার সঠিক নয়।'),
    ('invalid_filter', 'তথ্য বা ফিল্টার সঠিক নয়।'),
    ('rls_denied', 'আপনার এই কাজের অনুমতি নেই।'),
    ('invalid_case_number', 'মামলার নম্বর ২–৮০ অক্ষরের মধ্যে দিন।'),
    ('public_record_not_found', 'এই স্ন্যাপশট রেকর্ডটি আর পাওয়া যাচ্ছে না।'),
    ('session_required', 'সেশনটি পাওয়া যায়নি — আবার সাইন ইন করুন।'),
  ];

  static String mapPostgrestError(PostgrestException e) {
    if (e.message == 'advocate_specialty_mismatch') return e.message;
    for (final (code, copy) in _errorCopies) {
      if (e.message.contains(code)) return copy;
    }
    return 'কাজটি সম্পন্ন করা যায়নি। আবার চেষ্টা করুন।';
  }
}
