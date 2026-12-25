import '../entities/case_advocate_management.dart';
import '../entities/case_export.dart';
import '../repositories/case_repository.dart';

/// Fetches the fee-clearance snapshot that gates Remove / Change Lawyer.
/// Always re-fetched on demand (never a stale cache — the RPC is the
/// single source of truth under the server-side row lock).
class GetCaseAdvocateFeeStatus {
  const GetCaseAdvocateFeeStatus(this._repository);

  final CaseRepository _repository;

  Future<CaseAdvocateFeeStatus> call(String caseId) =>
      _repository.getCaseAdvocateFeeStatus(caseId);
}

/// Client-owner-only removal / change initiation. Throws [StateError]
/// with the server error code (`unpaid_advocate_fees`,
/// `no_advocate_assigned`, `forbidden`, …) on denial.
class RemoveCaseAdvocate {
  const RemoveCaseAdvocate(this._repository);

  final CaseRepository _repository;

  Future<CaseAdvocateRemovalResult> call(
    String caseId, {
    String? reason,
    String intent = 'removed',
  }) => _repository.removeCaseAdvocate(caseId, reason: reason, intent: intent);
}

/// Immutable handover history rows for the case (zero PII).
class ListCaseAdvocateHistory {
  const ListCaseAdvocateHistory(this._repository);

  final CaseRepository _repository;

  Future<List<CaseAdvocateHistoryEntry>> call(String caseId) =>
      _repository.listCaseAdvocateHistory(caseId);
}

/// Non-PII dossier bundle for Download & Share.
class GetCaseExportBundle {
  const GetCaseExportBundle(this._repository);

  final CaseRepository _repository;

  Future<CaseExportBundle> call(String caseId) =>
      _repository.getCaseExportBundle(caseId);
}

/// Best-effort export logging (never blocks the user's download).
class RecordCaseExport {
  const RecordCaseExport(this._repository);

  final CaseRepository _repository;

  Future<String> call(
    String caseId, {
    required String format,
    List<String> sections = const [],
  }) =>
      _repository.recordCaseExport(caseId, format: format, sections: sections);
}
