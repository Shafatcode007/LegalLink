import 'dart:convert';

import 'package:hive/hive.dart';

import '../../domain/entities/advocate_request.dart';
import '../../domain/entities/public_advocate.dart';
import '../models/advocate_request_dto.dart';
import '../models/public_advocate_dto.dart';

/// Account-scoped Hive read cache for the advocate directory.
///
/// Every key is prefixed with the signed-in user id, so switching accounts
/// can never surface another account's cached search results or requests
/// (docs/offline rules: read caches are user-scoped). Mirrors
/// `HiveCaseCache` (box `cache_box`, in-memory fallback for tests).
class AdvocateDiscoveryCache {
  AdvocateDiscoveryCache({this.box, Map<String, String>? memoryStore})
    : _memoryStore = memoryStore ?? {};

  static const boxName = 'cache_box';

  final Box<dynamic>? box;
  final Map<String, String> _memoryStore;

  Box<dynamic>? get _activeBox {
    if (box != null && box!.isOpen) return box;
    if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
    return null;
  }

  String _searchKey(String owner, String filterCacheKey) =>
      'adv-search:$owner:$filterCacheKey';

  String _requestsKey(String owner) => 'adv-requests:$owner';

  Future<void> saveSearch(
    String owner,
    String filterCacheKey,
    List<PublicAdvocate> advocates, {
    DateTime? cachedAt,
  }) async {
    final payload = jsonEncode({
      'cached_at': (cachedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'advocates': advocates
          .map(
            (a) => PublicAdvocateDto(
              id: a.id,
              fullName: a.fullName,
              avatarUrl: a.avatarUrl,
              specializations: a.specializations,
              courts: a.courts,
              districts: a.districts,
              languages: a.languages,
              yearsPractice: a.yearsPractice,
              feeMinBdt: a.feeMinBdt,
              feeMaxBdt: a.feeMaxBdt,
              verification: a.verification,
            ).toJson(),
          )
          .toList(),
    });
    final key = _searchKey(owner, filterCacheKey);
    _memoryStore[key] = payload;
    final active = _activeBox;
    if (active != null) await active.put(key, payload);
  }

  ({List<PublicAdvocate> advocates, DateTime? cachedAt})? readSearch(
    String owner,
    String filterCacheKey,
  ) {
    final raw =
        (_activeBox?.get(_searchKey(owner, filterCacheKey)) as String?) ??
        _memoryStore[_searchKey(owner, filterCacheKey)];
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['advocates'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      return (
        advocates: list
            .map((row) => PublicAdvocateDto.fromJson(row).toEntity())
            .toList(),
        cachedAt: DateTime.tryParse(decoded['cached_at'] as String? ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveRequests(
    String owner,
    List<AdvocateRequest> requests, {
    DateTime? cachedAt,
  }) async {
    final payload = jsonEncode({
      'cached_at': (cachedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'requests': requests
          .map(
            (r) => AdvocateRequestDto(
              id: r.id,
              caseId: r.caseId,
              clientId: r.clientId,
              advocateId: r.advocateId,
              advocateName: r.advocateName,
              message: r.message,
              status: r.status.wireValue,
              rejectionReason: r.rejectionReason,
              respondedAt: r.respondedAt,
              createdAt: r.createdAt,
            ).toJson(),
          )
          .toList(),
    });
    final key = _requestsKey(owner);
    _memoryStore[key] = payload;
    final active = _activeBox;
    if (active != null) await active.put(key, payload);
  }

  ({List<AdvocateRequest> requests, DateTime? cachedAt})? readRequests(
    String owner,
  ) {
    final raw =
        (_activeBox?.get(_requestsKey(owner)) as String?) ??
        _memoryStore[_requestsKey(owner)];
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['requests'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      return (
        requests: list
            .map((row) => AdvocateRequestDto.fromJson(row).toEntity())
            .toList(),
        cachedAt: DateTime.tryParse(decoded['cached_at'] as String? ?? ''),
      );
    } catch (_) {
      return null;
    }
  }
}
