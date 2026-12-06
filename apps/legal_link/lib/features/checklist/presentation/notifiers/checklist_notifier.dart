import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/checklist_item.dart';
import '../../domain/repositories/checklist_repository.dart';

/// Immutable UI state for the Case Document Checklist screen (Sprint 3 B1–B3).
class ChecklistState {
  const ChecklistState({
    this.caseId = '',
    this.items = const [],
    this.isLoading = false,
    this.updatingItemIds = const {},
    this.hasAssignedAdvocate = true,
    this.errorMessage,
  });

  final String caseId;
  final List<ChecklistItem> items;
  final bool isLoading;
  final Set<String> updatingItemIds;
  final bool hasAssignedAdvocate;
  final String? errorMessage;

  int get totalCount => items.length;

  int get suggestedCount =>
      items.where((item) => item.status.isSuggested).length;

  int get approvedCount => items
      .where(
        (item) =>
            item.status.isApproved ||
            item.status == ChecklistItemState.uploaded,
      )
      .length;

  bool get allSuggestedApproved =>
      items.isNotEmpty && suggestedCount == 0 && approvedCount > 0;

  bool isUpdating(String itemId) => updatingItemIds.contains(itemId);

  List<ChecklistItem> itemsForImportance(ChecklistImportance importance) =>
      items.where((item) => item.importance == importance).toList();

  ChecklistState copyWith({
    String? caseId,
    List<ChecklistItem>? items,
    bool? isLoading,
    Set<String>? updatingItemIds,
    bool? hasAssignedAdvocate,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChecklistState(
      caseId: caseId ?? this.caseId,
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      updatingItemIds: updatingItemIds ?? this.updatingItemIds,
      hasAssignedAdvocate: hasAssignedAdvocate ?? this.hasAssignedAdvocate,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages checklist loading and the `suggested_pending_advocate -> approved`
/// state machine transitions.
class ChecklistNotifier extends Notifier<ChecklistState> {
  late ChecklistRepository _repository;

  @override
  ChecklistState build() {
    _repository = ref.watch(checklistRepositoryProvider);
    return const ChecklistState();
  }

  Future<void> load(String caseId, {bool hasAssignedAdvocate = true}) async {
    final cached = _repository.getCachedChecklist(caseId);
    state = state.copyWith(
      caseId: caseId,
      items: cached,
      isLoading: cached.isEmpty,
      hasAssignedAdvocate: hasAssignedAdvocate,
      clearError: true,
    );
    try {
      final items = await _repository.getCaseChecklist(caseId);
      if (ref.mounted) {
        state = state.copyWith(caseId: caseId, items: items, isLoading: false);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
    }
  }

  Future<void> seedFromSuggestions({
    required String caseId,
    required List<ChecklistItem> items,
  }) async {
    state = state.copyWith(caseId: caseId, isLoading: true, clearError: true);
    try {
      final seeded = await _repository.seedFromSuggestions(
        caseId: caseId,
        items: items,
      );
      if (ref.mounted) {
        state = state.copyWith(caseId: caseId, items: seeded, isLoading: false);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
    }
  }

  Future<void> approveItem(
    String itemId, {
    String advocateId = 'adv-demo',
  }) async {
    await _runItemTransition(
      itemId,
      () => _repository.approveItem(
        caseId: state.caseId,
        itemId: itemId,
        advocateId: advocateId,
      ),
    );
  }

  Future<void> approveAllPending({String advocateId = 'adv-demo'}) async {
    final pendingIds = state.items
        .where((item) => item.status.isSuggested)
        .map((item) => item.id)
        .toList();
    for (final id in pendingIds) {
      await approveItem(id, advocateId: advocateId);
    }
  }

  Future<void> rejectItem(String itemId, String reason) async {
    await _runItemTransition(
      itemId,
      () => _repository.rejectItem(
        caseId: state.caseId,
        itemId: itemId,
        reason: reason,
      ),
    );
  }

  Future<void> markUploaded(String itemId) async {
    await _runItemTransition(
      itemId,
      () => _repository.markUploaded(caseId: state.caseId, itemId: itemId),
    );
  }

  Future<void> _runItemTransition(
    String itemId,
    Future<ChecklistItem> Function() operation,
  ) async {
    final busy = Set<String>.from(state.updatingItemIds)..add(itemId);
    state = state.copyWith(updatingItemIds: busy, clearError: true);
    try {
      final updated = await operation();
      if (!ref.mounted) return;
      final nextItems = [
        for (final item in state.items) item.id == itemId ? updated : item,
      ];
      final cleared = Set<String>.from(state.updatingItemIds)..remove(itemId);
      state = state.copyWith(items: nextItems, updatingItemIds: cleared);
    } catch (e) {
      if (!ref.mounted) return;
      final cleared = Set<String>.from(state.updatingItemIds)..remove(itemId);
      state = state.copyWith(
        updatingItemIds: cleared,
        errorMessage: e.toString(),
      );
    }
  }
}

final checklistProvider = NotifierProvider<ChecklistNotifier, ChecklistState>(
  ChecklistNotifier.new,
);
