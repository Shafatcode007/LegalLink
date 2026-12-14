import 'dart:convert';

import 'package:hive/hive.dart';

import '../../domain/entities/case_detail.dart';
import '../models/case_detail_dto.dart';

/// Hive `cache_box` storage for Case Detail offline reads (Sprint 4 S4-5,
/// `docs/offline_and_sync_spec.md` §2.1).
class HiveCaseCache {
  HiveCaseCache({this.box, Map<String, String>? memoryStore})
    : _memoryStore = memoryStore ?? {};

  static const boxName = 'cache_box';

  final Box<dynamic>? box;
  final Map<String, String> _memoryStore;

  Box<dynamic>? get _activeBox {
    if (box != null && box!.isOpen) return box;
    if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
    return null;
  }

  String _key(String caseId) => 'case:$caseId';

  Future<void> save(
    CaseDetail detail, {
    String? owner,
    DateTime? cachedAt,
  }) async {
    final payload = jsonEncode({
      'cached_at': (cachedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'case': CaseDetailDto.toJson(detail),
    });
    final key = _key(owner == null ? detail.id : '$owner:${detail.id}');
    _memoryStore[key] = payload;
    final box = _activeBox;
    if (box != null) {
      await box.put(key, payload);
    }
  }

  CaseDetailResult? read(String caseId, {String? owner}) {
    final key = _key(owner == null ? caseId : '$owner:$caseId');
    final raw = (_activeBox?.get(key) as String?) ?? _memoryStore[key];
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final detail = CaseDetailDto.fromJson(
        decoded['case'] as Map<String, dynamic>,
      );
      final cachedAt = DateTime.tryParse(decoded['cached_at'] as String? ?? '');
      return CaseDetailResult(
        caseDetail: detail,
        fromCache: true,
        cachedAt: cachedAt,
      );
    } catch (_) {
      return null;
    }
  }
}
