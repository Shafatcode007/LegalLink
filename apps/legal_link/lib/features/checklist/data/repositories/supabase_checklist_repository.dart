import 'package:legal_link/core/ordered_query.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/checklist_item.dart';
import '../../domain/repositories/checklist_repository.dart';
import '../models/checklist_item_dto.dart';
import 'stub_checklist_repository.dart';
import '../../../cases/data/sources/offline_store.dart';
import '../../../cases/domain/hearing_outbox.dart';
import '../../../cases/domain/case_services.dart';

/// Live Supabase [ChecklistRepository] backed by `checklist_items` PostgREST API
/// (`docs/api_contracts.md` §3.4), with local stub support for non-UUID demo cases.
class SupabaseChecklistRepository implements ChecklistRepository {
  SupabaseChecklistRepository(
    this._client, {
    StubChecklistRepository? stub,
    this.queue,
  }) : _stub = stub ?? StubChecklistRepository();

  final HearingOutbox? queue;
  final SupabaseClient _client;
  OfflineStore get store => OfflineStore(_client.auth.currentUser!.id);
  Future<ChecklistItem> mutate(
    String caseId,
    String itemId,
    CaseRow patch,
  ) async {
    final path = 'items:$caseId';
    final local = store.read(path)?.singleWhere((r) => r['id'] == itemId);
    if (local == null || local['updated_at'] == null) {
      throw StateError('Reload checklist');
    }
    final op = {
      'case_id': caseId,
      'item_id': itemId,
      'base': local['updated_at'],
    };
    try {
      await applyChecklist(
        _client,
        op,
        patch,
        store,
      ).timeout(const Duration(seconds: 10));
    } catch (e) {
      if ((!transportFailure(e) && e is! SyncConflict) || queue == null) {
        rethrow;
      }
      await queue!.queue(
        'checklist_items',
        caseId,
        patch,
        itemId: itemId,
        base: local['updated_at'],
      );
    }
    return ChecklistItemDto.fromJson({...local, ...patch});
  }

  final StubChecklistRepository _stub;

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  bool _isUuid(String value) => _uuidRegex.hasMatch(value);

  @override
  List<ChecklistItem> getCachedChecklist(String caseId) {
    return List.unmodifiable(
      _isUuid(caseId)
          ? (store.read('items:$caseId') ?? [])
                .map(ChecklistItemDto.fromJson)
                .toList()
          : _stub.getCachedChecklist(caseId),
    );
  }

  @override
  Future<List<ChecklistItem>> getCaseChecklist(String caseId) async {
    if (!_isUuid(caseId)) {
      return _stub.getCaseChecklist(caseId);
    }
    final rows = await store.fetch(
      'items:$caseId',
      () async => _client
          .from('checklist_items')
          .select()
          .eq('case_id', caseId)
          .orderBy('importance.asc'),
    );
    for (final op in queue?.rows ?? <CaseRow>[]) {
      if (op['target'] != 'checklist_items' || op['case_id'] != caseId) {
        continue;
      }
      for (final r in rows) {
        if (r['id'] == op['item_id']) {
          r.addAll(op['payload']);
        }
      }
    }
    return List.unmodifiable(rows.map(ChecklistItemDto.fromJson));
  }

  @override
  Future<List<ChecklistItem>> seedFromSuggestions({
    required String caseId,
    required List<ChecklistItem> items,
  }) async {
    return _stub.seedFromSuggestions(caseId: caseId, items: items);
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
    return mutate(caseId, itemId, {
      'status': ChecklistItemState.approved.wireValue,
      'reject_reason': null,
      'approved_by': advocateId,
      'approved_at': DateTime.now().toUtc().toIso8601String(),
    });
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
    return mutate(caseId, itemId, {
      'status': ChecklistItemState.rejected.wireValue,
      'reject_reason': reason,
    });
  }

  @override
  Future<ChecklistItem> markUploaded({
    required String caseId,
    required String itemId,
  }) async {
    if (!_isUuid(caseId) || !_isUuid(itemId)) {
      return _stub.markUploaded(caseId: caseId, itemId: itemId);
    }
    return mutate(caseId, itemId, {
      'reject_reason': null,
      'status': ChecklistItemState.uploaded.wireValue,
    });
  }
}
