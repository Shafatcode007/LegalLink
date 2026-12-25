import '../../domain/entities/case_export.dart';

/// Maps the `get_case_export_bundle` JSON contract (snake_case) to the
/// domain bundle. Whitelist-only: unknown keys are ignored, PII keys can
/// never be mapped because they do not exist on the entity.
abstract final class CaseExportDto {
  static CaseExportBundle fromJson(Map<String, dynamic> json) {
    final caseBlock = _map(json['case']);
    return CaseExportBundle(
      caseId: caseBlock['id'] as String? ?? '',
      caseNumber: caseBlock['case_number'] as String?,
      caseNumberNormalized: caseBlock['case_number_normalized'] as String?,
      caseType: caseBlock['case_type'] as String? ?? '',
      state: caseBlock['state'] as String? ?? '',
      district: caseBlock['district'] as String?,
      court: caseBlock['court'] as String?,
      description: caseBlock['description'] as String?,
      createdAt: _parseDate(caseBlock['created_at']),
      updatedAt: _parseDate(caseBlock['updated_at']),
      publicRecordId: caseBlock['public_record_id'] as String?,
      advocateName:
          _map(json['advocate_status'])['current_advocate_name'] as String?,
      advocateHistory: _list(_map(json['advocate_status'])['history'])
          .map(CaseExportHistoryEntryDto.fromJson)
          .toList(),
      hearings: _list(json['hearings'])
          .map(CaseExportHearingDto.fromJson)
          .toList(),
      documents: _list(json['documents'])
          .map(CaseExportDocumentDto.fromJson)
          .toList(),
      invoicesSummary: CaseExportInvoicesSummaryDto.fromJson(
        _map(json['invoices_summary']),
      ),
      statutes: _list(json['applicable_statutes'])
          .map(CaseExportStatuteDto.fromJson)
          .toList(),
      generatedAt: _parseDate(json['generated_at']),
      appAttribution: json['app_attribution'] as String? ?? 'LegalLink',
    );
  }

  static Map<String, dynamic> toJson(CaseExportBundle bundle) => {
    'case': {
      'id': bundle.caseId,
      'case_number': bundle.caseNumber,
      'case_number_normalized': bundle.caseNumberNormalized,
      'case_type': bundle.caseType,
      'state': bundle.state,
      'district': bundle.district,
      'court': bundle.court,
      'description': bundle.description,
      if (bundle.createdAt != null)
        'created_at': bundle.createdAt!.toUtc().toIso8601String(),
      if (bundle.updatedAt != null)
        'updated_at': bundle.updatedAt!.toUtc().toIso8601String(),
      'public_record_id': bundle.publicRecordId,
    },
    'advocate_status': {
      'current_advocate_name': bundle.advocateName,
      'history': [
        for (final h in bundle.advocateHistory)
          CaseExportHistoryEntryDto.toJson(h),
      ],
    },
    'hearings': [
      for (final h in bundle.hearings) CaseExportHearingDto.toJson(h),
    ],
    'documents': [
      for (final d in bundle.documents) CaseExportDocumentDto.toJson(d),
    ],
    'invoices_summary': CaseExportInvoicesSummaryDto.toJson(
      bundle.invoicesSummary,
    ),
    'applicable_statutes': [
      for (final s in bundle.statutes) CaseExportStatuteDto.toJson(s),
    ],
    if (bundle.generatedAt != null)
      'generated_at': bundle.generatedAt!.toUtc().toIso8601String(),
    'app_attribution': bundle.appAttribution,
  };

  static Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  static List<Map<String, dynamic>> _list(Object? value) =>
      value is List ? value.cast<Map<String, dynamic>>() : const [];

  static DateTime? _parseDate(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;
}

abstract final class CaseExportHistoryEntryDto {
  static CaseExportHistoryEntry fromJson(Map<String, dynamic> json) =>
      CaseExportHistoryEntry(
        createdAt: _parse(json['created_at']),
        action: json['action'] as String? ?? 'removed',
        feeStatus: json['fee_status'] as String? ?? '',
        paidInvoiceCount: _int(json['paid_invoice_count']),
        paidTotal: _double(json['paid_total']),
        currency: json['currency'] as String? ?? 'BDT',
      );

  static Map<String, dynamic> toJson(CaseExportHistoryEntry e) => {
    if (e.createdAt != null)
      'created_at': e.createdAt!.toUtc().toIso8601String(),
    'action': e.action,
    'fee_status': e.feeStatus,
    'paid_invoice_count': e.paidInvoiceCount,
    'paid_total': e.paidTotal,
    'currency': e.currency,
  };
}

abstract final class CaseExportHearingDto {
  static CaseExportHearing fromJson(Map<String, dynamic> json) =>
      CaseExportHearing(
        hearingDate: _parse(json['hearing_date']),
        court: json['court'] as String?,
        outcomeNotes: json['outcome_notes'] as String?,
        nextHearingDate: _parse(json['next_hearing_date']),
      );

  static Map<String, dynamic> toJson(CaseExportHearing h) => {
    'hearing_date': _dateOnly(h.hearingDate),
    'court': h.court,
    'outcome_notes': h.outcomeNotes,
    'next_hearing_date': _dateOnly(h.nextHearingDate),
  };
}

abstract final class CaseExportDocumentDto {
  static CaseExportDocument fromJson(Map<String, dynamic> json) =>
      CaseExportDocument(
        docType: json['doc_type'] as String? ?? '',
        mimeType: json['mime_type'] as String?,
        sizeBytes: _intOrNull(json['size_bytes']),
        status: json['status'] as String? ?? '',
        createdAt: _parse(json['created_at']),
      );

  static Map<String, dynamic> toJson(CaseExportDocument d) => {
    'doc_type': d.docType,
    'mime_type': d.mimeType,
    'size_bytes': d.sizeBytes,
    'status': d.status,
    if (d.createdAt != null)
      'created_at': d.createdAt!.toUtc().toIso8601String(),
  };
}

abstract final class CaseExportInvoicesSummaryDto {
  static CaseExportInvoicesSummary fromJson(Map<String, dynamic> json) =>
      CaseExportInvoicesSummary(
        paidCount: _int(json['paid_count']),
        paidTotal: _double(json['paid_total']),
        unpaidCount: _int(json['unpaid_count']),
        unpaidTotal: _double(json['unpaid_total']),
        currency: json['currency'] as String? ?? 'BDT',
        feeClearanceStatus:
            json['fee_clearance_status'] as String? ?? 'no_advocate',
      );

  static Map<String, dynamic> toJson(CaseExportInvoicesSummary s) => {
    'paid_count': s.paidCount,
    'paid_total': s.paidTotal,
    'unpaid_count': s.unpaidCount,
    'unpaid_total': s.unpaidTotal,
    'currency': s.currency,
    'fee_clearance_status': s.feeClearanceStatus,
  };
}

abstract final class CaseExportStatuteDto {
  static CaseExportStatute fromJson(Map<String, dynamic> json) =>
      CaseExportStatute(
        actId: _int(json['act_id']),
        title: json['title'] as String? ?? '',
        year: _intOrNull(json['year']),
        sourceUrl: json['source_url'] as String?,
      );

  static Map<String, dynamic> toJson(CaseExportStatute s) => {
    'act_id': s.actId,
    'title': s.title,
    'year': s.year,
    'source_url': s.sourceUrl,
  };
}

int _int(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s) ?? 0,
  _ => 0,
};

int? _intOrNull(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s),
  _ => null,
};

double _double(Object? value) => switch (value) {
  final double d => d,
  final num n => n.toDouble(),
  final String s => double.tryParse(s) ?? 0,
  _ => 0,
};

DateTime? _parse(Object? value) {
  if (value is! String || value.isEmpty) return null;
  // Date-only values (hearing dates) parse as deterministic UTC midnight.
  final normalized = value.length == 10 ? '${value}T00:00:00Z' : value;
  return DateTime.tryParse(normalized);
}

String? _dateOnly(DateTime? value) =>
    value?.toUtc().toIso8601String().split('T').first;
