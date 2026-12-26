/// Pure Dart domain entities for the client-side Remove / Change Lawyer
/// feature (migration 20261226000003_case_advocate_change_and_export.sql).
///
/// Mirrors the `get_case_advocate_fee_status` / `remove_case_advocate`
/// JSON contracts and the `case_advocate_history` table.
enum CaseFeeStatus {
  noAdvocate('no_advocate'),
  allPaid('all_paid'),
  noInvoicesIssued('no_invoices_issued'),
  unpaidFees('unpaid_fees');

  const CaseFeeStatus(this.wireValue);

  final String wireValue;

  static CaseFeeStatus fromWire(String? raw) {
    for (final value in CaseFeeStatus.values) {
      if (value.wireValue == raw) return value;
    }
    return CaseFeeStatus.noAdvocate;
  }
}

enum CaseAdvocateAction {
  removed('removed'),
  changeInitiated('change_initiated');

  const CaseAdvocateAction(this.wireValue);

  final String wireValue;

  static CaseAdvocateAction fromWire(String? raw) {
    for (final value in CaseAdvocateAction.values) {
      if (value.wireValue == raw) return value;
    }
    return CaseAdvocateAction.removed;
  }
}

/// Fee-clearance snapshot for one case (RPC whitelist — no PII beyond the
/// advocate display name).
class CaseAdvocateFeeStatus {
  const CaseAdvocateFeeStatus({
    required this.caseId,
    required this.hasAdvocate,
    this.advocateId,
    this.advocateDisplayName,
    this.paidInvoiceCount = 0,
    this.paidTotal = 0,
    this.unpaidInvoiceCount = 0,
    this.unpaidTotal = 0,
    this.draftInvoiceCount = 0,
    this.currency = 'BDT',
    this.feeStatus = CaseFeeStatus.noAdvocate,
    this.canRemove = false,
    this.blockingReason,
  });

  final String caseId;
  final bool hasAdvocate;
  final String? advocateId;
  final String? advocateDisplayName;
  final int paidInvoiceCount;
  final double paidTotal;
  final int unpaidInvoiceCount;
  final double unpaidTotal;

  /// Additive (migration 20261226000004): unsent `draft` invoices — these
  /// never block removal. Informational only.
  final int draftInvoiceCount;
  final String currency;
  final CaseFeeStatus feeStatus;
  final bool canRemove;
  final String? blockingReason;
}

/// One immutable `case_advocate_history` row (handover strip; zero PII —
/// no advocate id/phone/email).
class CaseAdvocateHistoryEntry {
  const CaseAdvocateHistoryEntry({
    required this.caseId,
    required this.action,
    required this.feeStatus,
    this.paidInvoiceCount = 0,
    this.paidTotal = 0,
    this.currency = 'BDT',
    this.createdAt,
  });

  final String caseId;
  final CaseAdvocateAction action;
  final CaseFeeStatus feeStatus;
  final int paidInvoiceCount;
  final double paidTotal;
  final String currency;
  final DateTime? createdAt;
}

/// Result of a successful `remove_case_advocate` call.
class CaseAdvocateRemovalResult {
  const CaseAdvocateRemovalResult({
    required this.caseId,
    required this.previousAdvocateId,
    required this.newState,
    required this.feeStatus,
    this.paidInvoiceCount = 0,
    this.paidTotal = 0,
    this.currency = 'BDT',
    this.removedAt,
  });

  final String caseId;
  final String previousAdvocateId;
  final String newState;
  final CaseFeeStatus feeStatus;
  final int paidInvoiceCount;
  final double paidTotal;
  final String currency;
  final DateTime? removedAt;
}
