import 'dart:convert';

import 'package:hive/hive.dart';

import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../models/incoming_request_dto.dart';

/// Account-scoped Hive read cache for the advocate incoming inbox.
/// Every key carries the signed-in advocate id, so switching accounts can
/// never surface another advocate's cached requests (offline rule: read
/// caches are user-scoped). Mirrors `AdvocateDiscoveryCache` (box
/// `cache_box`, in-memory fallback for tests).
class IncomingRequestsCache {
  IncomingRequestsCache({this.box, Map<String, String>? memoryStore})
    : _memoryStore = memoryStore ?? {};

  static const boxName = 'cache_box';

  final Box<dynamic>? box;
  final Map<String, String> _memoryStore;

  Box<dynamic>? get _activeBox {
    if (box != null && box!.isOpen) return box;
    if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
    return null;
  }

  String _key(String owner, String statusTag) =>
      'adv-incoming:$owner:$statusTag';

  Future<void> save(
    String owner,
    String statusTag,
    List<AdvocateRequest> requests, {
    DateTime? cachedAt,
  }) async {
    final payload = jsonEncode({
      'cached_at': (cachedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'requests': requests.map(_row).toList(),
    });
    final key = _key(owner, statusTag);
    _memoryStore[key] = payload;
    final active = _activeBox;
    if (active != null) await active.put(key, payload);
  }

  ({List<AdvocateRequest> requests, DateTime? cachedAt})? read(
    String owner,
    String statusTag,
  ) {
    final raw =
        (_activeBox?.get(_key(owner, statusTag)) as String?) ??
        _memoryStore[_key(owner, statusTag)];
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['requests'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      return (
        requests: list
            .map((row) => IncomingRequestDto.fromJson(row).toEntity())
            .toList(),
        cachedAt: DateTime.tryParse(decoded['cached_at'] as String? ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _row(AdvocateRequest r) => {
    'id': r.id,
    'case_id': r.caseId,
    'client_id': r.clientId,
    'advocate_id': r.advocateId,
    'case_number': r.caseNumber,
    'case_type': r.caseType,
    'district': r.caseDistrict,
    'court': r.caseCourt,
    'case_description': r.caseDescription,
    'client_name': r.clientName,
    'message': r.message,
    'status': r.status.wireValue,
    'rejection_reason': r.rejectionReason,
    'created_at': r.createdAt?.toIso8601String(),
    'responded_at': r.respondedAt?.toIso8601String(),
    'updated_at': r.updatedAt?.toIso8601String(),
  };
}
