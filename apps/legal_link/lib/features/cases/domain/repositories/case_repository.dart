import 'package:riverpod/riverpod.dart';

import '../entities/case_advocate_management.dart';
import '../entities/case_detail.dart';
import '../entities/case_export.dart';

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

  /// Fee-clearance snapshot for the Remove / Change Lawyer gate
  /// (`get_case_advocate_fee_status`; owner/admin only server-side).
  Future<CaseAdvocateFeeStatus> getCaseAdvocateFeeStatus(String caseId);

  /// Fee-gated removal / change initiation (`remove_case_advocate`).
  /// [intent] is `'removed'` or `'change_initiated'`; [reason] is
  /// optional free text (max 500 chars, enforced server-side).
  Future<CaseAdvocateRemovalResult> removeCaseAdvocate(
    String caseId, {
    String? reason,
    String intent = 'removed',
  });

  /// Immutable handover history rows for [caseId] (direct RLS read; the
  /// removed advocate keeps their own rows, the owner keeps the case's).
  Future<List<CaseAdvocateHistoryEntry>> listCaseAdvocateHistory(String caseId);

  /// Non-PII dossier source bundle (`get_case_export_bundle`).
  Future<CaseExportBundle> getCaseExportBundle(String caseId);

  /// Best-effort export logging (`record_case_export`); returns the log
  /// id. Callers must never block a download on this.
  Future<String> recordCaseExport(
    String caseId, {
    required String format,
    List<String> sections = const [],
  });
}

final caseRepositoryProvider = Provider<CaseRepository>((ref) {
  throw UnimplementedError(
    'caseRepositoryProvider must be overridden in lib/app/di.dart',
  );
});
