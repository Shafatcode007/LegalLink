import '../../domain/entities/checklist_item.dart';
import '../../domain/repositories/checklist_repository.dart';

/// Hardcoded template-backed [ChecklistRepository] for Sprint 3 stub/demo/test flows.
///
/// Mirrors `checklist_templates` & `checklist_items` seeded in `db/seed.sql` so
/// opening any case immediately displays `suggested_pending_advocate` items and
/// supports the `suggested_pending_advocate -> approved` transition in-memory.
class StubChecklistRepository implements ChecklistRepository {
  StubChecklistRepository({Map<String, List<ChecklistItem>>? initialByCase})
    : _store = {
        for (final entry in (initialByCase ?? _defaultCases()).entries)
          entry.key: List<ChecklistItem>.from(entry.value),
      };

  final Map<String, List<ChecklistItem>> _store;

  static Map<String, List<ChecklistItem>> _defaultCases() => {
    'CASE-2026-DHAKA-001': _bailTemplateItems('CASE-2026-DHAKA-001'),
    '33333333-3333-3333-3333-333333333301': _bailTemplateItems(
      '33333333-3333-3333-3333-333333333301',
    ),
  };

  static List<ChecklistItem> _bailTemplateItems(String caseId) {
    final now = DateTime.now().toUtc();
    return [
      ChecklistItem(
        id: '$caseId-item-1',
        caseId: caseId,
        itemNameBn: 'এফআইআর কপি (FIR Copy)',
        itemNameEn: 'FIR copy',
        importance: ChecklistImportance.high,
        status: ChecklistItemState.suggestedPendingAdvocate,
        aiReasonBn: 'মামলার মূল দলিল ও অভিযোগ যাচাইয়ের জন্য',
        createdAt: now,
      ),
      ChecklistItem(
        id: '$caseId-item-2',
        caseId: caseId,
        itemNameBn: 'গ্রেপ্তার মেমো (Arrest Memo)',
        itemNameEn: 'Arrest memo',
        importance: ChecklistImportance.high,
        status: ChecklistItemState.suggestedPendingAdvocate,
        aiReasonBn: 'গ্রেপ্তারের আইনি প্রমাণ ও সময় নিশ্চিত করতে',
        createdAt: now,
      ),
      ChecklistItem(
        id: '$caseId-item-3',
        caseId: caseId,
        itemNameBn: 'গ্রেপ্তার ব্যক্তির এনআইডি (NID Copy)',
        itemNameEn: 'Arrested person NID',
        importance: ChecklistImportance.medium,
        status: ChecklistItemState.suggestedPendingAdvocate,
        aiReasonBn: 'পরিচয় ও ঠিকানা যাচাইয়ের জন্য',
        createdAt: now,
      ),
      ChecklistItem(
        id: '$caseId-item-4',
        caseId: caseId,
        itemNameBn: 'জামিনদারের জাতীয় পরিচয়পত্র ও ঠিকানা (Surety ID)',
        itemNameEn: 'Surety NID and address proof',
        importance: ChecklistImportance.low,
        status: ChecklistItemState.suggestedPendingAdvocate,
        aiReasonBn: 'জামিন বন্ড দাখিলের প্রস্তুতির জন্য সহায়ক',
        createdAt: now,
      ),
    ];
  }

  List<ChecklistItem> _ensureCaseList(String caseId) {
    return _store.putIfAbsent(caseId, () => _bailTemplateItems(caseId));
  }

  @override
  List<ChecklistItem> getCachedChecklist(String caseId) {
    return List.unmodifiable(_store[caseId] ?? const []);
  }

  @override
  Future<List<ChecklistItem>> getCaseChecklist(String caseId) async {
    return List.unmodifiable(_ensureCaseList(caseId));
  }

  @override
  Future<List<ChecklistItem>> seedFromSuggestions({
    required String caseId,
    required List<ChecklistItem> items,
  }) async {
    final normalized = [
      for (var i = 0; i < items.length; i++)
        items[i].copyWith(
          id: items[i].id.isEmpty ? '$caseId-triage-${i + 1}' : items[i].id,
          caseId: caseId,
          status: ChecklistItemState.suggestedPendingAdvocate,
          createdAt: items[i].createdAt ?? DateTime.now().toUtc(),
        ),
    ];
    _store[caseId] = normalized;
    return List.unmodifiable(normalized);
  }

  @override
  Future<ChecklistItem> approveItem({
    required String caseId,
    required String itemId,
    required String advocateId,
  }) async {
    return _updateItem(caseId, itemId, (current) {
      if (!current.status.canTransitionTo(ChecklistItemState.approved)) {
        throw StateError('Invalid transition from ${current.status.wireValue}');
      }
      final now = DateTime.now().toUtc();
      return current.copyWith(
        status: ChecklistItemState.approved,
        approvedBy: advocateId,
        approvedAt: now,
        rejectReason: null,
        updatedAt: now,
      );
    });
  }

  @override
  Future<ChecklistItem> rejectItem({
    required String caseId,
    required String itemId,
    required String reason,
  }) async {
    return _updateItem(caseId, itemId, (current) {
      if (!current.status.canTransitionTo(ChecklistItemState.rejected)) {
        throw StateError('Invalid transition from ${current.status.wireValue}');
      }
      return current.copyWith(
        status: ChecklistItemState.rejected,
        rejectReason: reason,
        updatedAt: DateTime.now().toUtc(),
      );
    });
  }

  @override
  Future<ChecklistItem> markUploaded({
    required String caseId,
    required String itemId,
  }) async {
    return _updateItem(caseId, itemId, (current) {
      if (!current.status.canTransitionTo(ChecklistItemState.uploaded)) {
        throw StateError('Only approved items can be marked uploaded');
      }
      return current.copyWith(
        status: ChecklistItemState.uploaded,
        isChecked: true,
        updatedAt: DateTime.now().toUtc(),
      );
    });
  }

  ChecklistItem _updateItem(
    String caseId,
    String itemId,
    ChecklistItem Function(ChecklistItem) transform,
  ) {
    final list = _ensureCaseList(caseId);
    final index = list.indexWhere((item) => item.id == itemId);
    if (index == -1) {
      throw StateError('Checklist item $itemId not found for case $caseId');
    }
    final updated = transform(list[index]);
    list[index] = updated;
    return updated;
  }
}
