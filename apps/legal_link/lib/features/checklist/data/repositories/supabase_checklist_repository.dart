import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/checklist_item.dart';
import '../../domain/repositories/checklist_repository.dart';
import '../models/checklist_item_dto.dart';
import 'stub_checklist_repository.dart';

/// Live Supabase [ChecklistRepository] backed by `checklist_items` PostgREST API
/// (`docs/api_contracts.md` §3.4), with local stub support for non-UUID demo cases.
class SupabaseChecklistRepository implements ChecklistRepository {
  SupabaseChecklistRepository(this._client, {StubChecklistRepository? stub})
    : _stub = stub ?? StubChecklistRepository();

  final SupabaseClient _client;
  final StubChecklistRepository _stub;
  final Map<String, List<ChecklistItem>> _cache = {};

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  bool _isUuid(String value) => _uuidRegex.hasMatch(value);

  @override
  List<ChecklistItem> getCachedChecklist(String caseId) {
    return List.unmodifiable(
      _isUuid(caseId)
          ? const <ChecklistItem>[]
          : _stub.getCachedChecklist(caseId),
    );
  }

  @override
  Future<List<ChecklistItem>> getCaseChecklist(String caseId) async {
    if (!_isUuid(caseId)) {
      return _stub.getCaseChecklist(caseId);
    }
    final rows = await _client
        .from('checklist_items')
        .select()
        .eq('case_id', caseId)
        .order('importance', ascending: true);
    final items = (rows as List<dynamic>)
        .map((row) => ChecklistItemDto.fromJson(row as Map<String, dynamic>))
        .toList();
    _cache[caseId] = items;
    return List.unmodifiable(items);
  }

  @override
  Future<List<ChecklistItem>> seedFromSuggestions({
    required String caseId,
    required List<ChecklistItem> items,
  }) async {
    final seeded = await _stub.seedFromSuggestions(
      caseId: caseId,
      items: items,
    );
    _cache[caseId] = seeded;
    return seeded;
  }

  @override
  Future<ChecklistItem> approveItem({
    required String caseId,
    required String itemId,
    required String advocateId,
  }) async {
    if (!_isUuid(caseId) || !_isUuid(itemId)) {
      return _stub.approveItem(
        caseId: caseId,
        itemId: itemId,
        advocateId: advocateId,
      );
    }
    final row = await _client
        .from('checklist_items')
        .update({
          'status': ChecklistItemState.approved.wireValue,
          'approved_by': advocateId,
          'approved_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('status', ChecklistItemState.suggestedPendingAdvocate.wireValue)
        .eq('case_id', caseId)
        .eq('id', itemId)
        .select()
        .single();
    final updated = ChecklistItemDto.fromJson(row);
    _replaceInCache(caseId, updated);
    return updated;
  }

  @override
  Future<ChecklistItem> rejectItem({
    required String caseId,
    required String itemId,
    required String reason,
  }) async {
    if (!_isUuid(caseId) || !_isUuid(itemId)) {
      return _stub.rejectItem(caseId: caseId, itemId: itemId, reason: reason);
    }
    final row = await _client
        .from('checklist_items')
        .update({
          'status': ChecklistItemState.rejected.wireValue,
          'reject_reason': reason,
        })
        .eq('case_id', caseId)
        .eq('id', itemId)
        .select()
        .single();
    final updated = ChecklistItemDto.fromJson(row);
    _replaceInCache(caseId, updated);
    return updated;
  }

  @override
  Future<ChecklistItem> markUploaded({
    required String caseId,
    required String itemId,
  }) async {
    if (!_isUuid(caseId) || !_isUuid(itemId)) {
      return _stub.markUploaded(caseId: caseId, itemId: itemId);
    }
    final row = await _client
        .from('checklist_items')
        .update({'status': ChecklistItemState.uploaded.wireValue})
        .eq('case_id', caseId)
        .eq('id', itemId)
        .select()
        .single();
    final updated = ChecklistItemDto.fromJson(row);
    _replaceInCache(caseId, updated);
    return updated;
  }

  void _replaceInCache(String caseId, ChecklistItem updated) {
    final current = List<ChecklistItem>.from(_cache[caseId] ?? const []);
    final idx = current.indexWhere((e) => e.id == updated.id);
    if (idx != -1) {
      current[idx] = updated;
      _cache[caseId] = current;
    }
  }
}
