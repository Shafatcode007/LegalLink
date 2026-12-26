import '../../domain/entities/case_advocate_management.dart';

/// Maps the `get_case_advocate_fee_status` / `remove_case_advocate` /
/// `case_advocate_history` JSON contracts (snake_case) to domain entities.
abstract final class CaseAdvocateManagementDto {
  static CaseAdvocateFeeStatus feeStatusFromJson(Map<String, dynamic> json) {
    return CaseAdvocateFeeStatus(
      caseId: json['case_id'] as String? ?? '',
      hasAdvocate: json['has_advocate'] as bool? ?? false,
      advocateId: json['advocate_id'] as String?,
      advocateDisplayName: json['advocate_display_name'] as String?,
      paidInvoiceCount: _asInt(json['paid_invoice_count']),
      paidTotal: _asDouble(json['paid_total']),
      unpaidInvoiceCount: _asInt(json['unpaid_invoice_count']),
      unpaidTotal: _asDouble(json['unpaid_total']),
      draftInvoiceCount: _asInt(json['draft_invoice_count']),
      currency: json['currency'] as String? ?? 'BDT',
      feeStatus: CaseFeeStatus.fromWire(json['fee_status'] as String?),
      canRemove: json['can_remove'] as bool? ?? false,
      blockingReason: json['blocking_reason'] as String?,
    );
  }

  static Map<String, dynamic> feeStatusToJson(CaseAdvocateFeeStatus s) => {
    'case_id': s.caseId,
    'has_advocate': s.hasAdvocate,
    'advocate_id': s.advocateId,
    'advocate_display_name': s.advocateDisplayName,
    'paid_invoice_count': s.paidInvoiceCount,
    'paid_total': s.paidTotal,
    'unpaid_invoice_count': s.unpaidInvoiceCount,
    'unpaid_total': s.unpaidTotal,
    'draft_invoice_count': s.draftInvoiceCount,
    'currency': s.currency,
    'fee_status': s.feeStatus.wireValue,
    'can_remove': s.canRemove,
    'blocking_reason': s.blockingReason,
  };

  static CaseAdvocateHistoryEntry historyFromJson(Map<String, dynamic> json) {
    return CaseAdvocateHistoryEntry(
      caseId: json['case_id'] as String? ?? '',
      action: CaseAdvocateAction.fromWire(json['action'] as String?),
      feeStatus: CaseFeeStatus.fromWire(json['fee_status'] as String?),
      paidInvoiceCount: _asInt(json['paid_invoice_count']),
      paidTotal: _asDouble(json['paid_total']),
      currency: json['currency'] as String? ?? 'BDT',
      createdAt: _parseDate(json['created_at']),
    );
  }

  static Map<String, dynamic> historyToJson(CaseAdvocateHistoryEntry h) => {
    'case_id': h.caseId,
    'action': h.action.wireValue,
    'fee_status': h.feeStatus.wireValue,
    'paid_invoice_count': h.paidInvoiceCount,
    'paid_total': h.paidTotal,
    'currency': h.currency,
    if (h.createdAt != null)
      'created_at': h.createdAt!.toUtc().toIso8601String(),
  };

  static CaseAdvocateRemovalResult removalFromJson(Map<String, dynamic> json) {
    return CaseAdvocateRemovalResult(
      caseId: json['case_id'] as String? ?? '',
      previousAdvocateId: json['previous_advocate_id'] as String? ?? '',
      newState: json['new_state'] as String? ?? '',
      feeStatus: CaseFeeStatus.fromWire(json['fee_status'] as String?),
      paidInvoiceCount: _asInt(json['paid_invoice_count']),
      paidTotal: _asDouble(json['paid_total']),
      currency: json['currency'] as String? ?? 'BDT',
      removedAt: _parseDate(json['removed_at']),
    );
  }

  static Map<String, dynamic> removalToJson(CaseAdvocateRemovalResult r) => {
    'case_id': r.caseId,
    'previous_advocate_id': r.previousAdvocateId,
    'new_state': r.newState,
    'fee_status': r.feeStatus.wireValue,
    'paid_invoice_count': r.paidInvoiceCount,
    'paid_total': r.paidTotal,
    'currency': r.currency,
    if (r.removedAt != null)
      'removed_at': r.removedAt!.toUtc().toIso8601String(),
  };

  static int _asInt(Object? value) => switch (value) {
    final int i => i,
    final num n => n.toInt(),
    final String s => int.tryParse(s) ?? 0,
    _ => 0,
  };

  static double _asDouble(Object? value) => switch (value) {
    final double d => d,
    final num n => n.toDouble(),
    final String s => double.tryParse(s) ?? 0,
    _ => 0,
  };

  static DateTime? _parseDate(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;
}
