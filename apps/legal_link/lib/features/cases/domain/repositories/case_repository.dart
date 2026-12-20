import 'package:riverpod/riverpod.dart';

import '../entities/case_detail.dart';

/// Pure Dart repository interface for Case Detail, Timeline & Offline Cache (Sprint 4).
abstract class CaseRepository {
  /// Loads case detail and hearings.
  ///
  /// When [clientReadOnly] is true, only hearings with `publishedAt != null`
  /// are returned (mirroring `hearings_client_read` RLS).
  /// When [forceOffline] is true or network fails, reads from Hive `cache_box`.
  Future<CaseDetailResult> getCaseDetail(
    String caseId, {
    required bool clientReadOnly,
    bool forceOffline = false,
  });

  /// Subscribe to realtime updates for a case (case:{id} channel, TRD §6.5).
  Stream<CaseDetail> watchCaseDetail(
    String caseId, {
    required bool clientReadOnly,
    required String owner,
  });

  /// Advocate logs a new hearing entry for [caseId].
  Future<HearingEntry> logHearing({
    required String caseId,
    required DateTime hearingDate,
    required String court,
    required String outcomeNotes,
    DateTime? nextHearingDate,
    required bool publishImmediately,
    required String advocateId,
  });

  /// Client requests a case update (1 per 24h deduped on server).
  Future<void> requestUpdate(String caseId);
}

final caseRepositoryProvider = Provider<CaseRepository>((ref) {
  throw UnimplementedError(
    'caseRepositoryProvider must be overridden in lib/app/di.dart',
  );
});
