import 'package:riverpod/riverpod.dart';

import '../entities/checklist_item.dart';

/// Pure Dart repository interface for Case Document Checklist (Sprint 3 B1).
///
/// TRD §8.1: No flutter, supabase_flutter, hive, data/, or presentation/ imports.
abstract class ChecklistRepository {
  /// Synchronously returns cached items for a case if already loaded.
  List<ChecklistItem> getCachedChecklist(String caseId);

  /// Loads checklist items for [caseId].
  Future<List<ChecklistItem>> getCaseChecklist(String caseId);

  /// Seeds suggested checklist items from a triage template output.
  Future<List<ChecklistItem>> seedFromSuggestions({
    required String caseId,
    required List<ChecklistItem> items,
  });

  /// Advocate approves an item (`suggested_pending_advocate -> approved`).
  Future<ChecklistItem> approveItem({
    required String caseId,
    required String itemId,
    required String advocateId,
  });

  /// Advocate rejects an item with a reason.
  Future<ChecklistItem> rejectItem({
    required String caseId,
    required String itemId,
    required String reason,
  });

  /// Client marks an item as uploaded (`approved -> uploaded`).
  Future<ChecklistItem> markUploaded({
    required String caseId,
    required String itemId,
  });
}

/// Abstract provider token declared in domain layer (TRD §8.1).
///
/// Concrete binding lives ONLY in `lib/app/di.dart`.
final checklistRepositoryProvider = Provider<ChecklistRepository>((ref) {
  throw UnimplementedError(
    'checklistRepositoryProvider must be overridden in lib/app/di.dart',
  );
});
