/// Pure Dart domain entities for the Case Details export dossier
/// (RPC `get_case_export_bundle`, migration 20261226000003). Explicit
/// non-PII whitelist: no storage paths, no txn ids, no phone/email/NID,
/// no statutory body text.
class CaseExportBundle {
  const CaseExportBundle({
    required this.caseId,
    this.caseNumber,
    this.caseNumberNormalized,
    this.caseType = '',
    this.state = '',
    this.district,
    this.court,
    this.description,
    this.createdAt,
    this.updatedAt,
    this.publicRecordId,
    this.advocateName,
    this.advocateHistory = const [],
    this.hearings = const [],
    this.documents = const [],
    this.invoicesSummary = const CaseExportInvoicesSummary(),
    this.statutes = const [],
    this.generatedAt,
    this.appAttribution = 'LegalLink',
  });

  final String caseId;
  final String? caseNumber;
  final String? caseNumberNormalized;
  final String caseType;
  final String state;
  final String? district;
  final String? court;
  final String? description;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? publicRecordId;
  final String? advocateName;
  final List<CaseExportHistoryEntry> advocateHistory;
  final List<CaseExportHearing> hearings;
  final List<CaseExportDocument> documents;
  final CaseExportInvoicesSummary invoicesSummary;
  final List<CaseExportStatute> statutes;
  final DateTime? generatedAt;
  final String appAttribution;
}

class CaseExportHistoryEntry {
  const CaseExportHistoryEntry({
    this.createdAt,
    this.action = 'removed',
    this.feeStatus = '',
    this.paidInvoiceCount = 0,
    this.paidTotal = 0,
    this.currency = 'BDT',
  });

  final DateTime? createdAt;
  final String action;
  final String feeStatus;
  final int paidInvoiceCount;
  final double paidTotal;
  final String currency;
}

class CaseExportHearing {
  const CaseExportHearing({
    this.hearingDate,
    this.court,
    this.outcomeNotes,
    this.nextHearingDate,
  });

  final DateTime? hearingDate;
  final String? court;
  final String? outcomeNotes;
  final DateTime? nextHearingDate;
}

class CaseExportDocument {
  const CaseExportDocument({
    this.docType = '',
    this.mimeType,
    this.sizeBytes,
    this.status = '',
    this.createdAt,
  });

  final String docType;
  final String? mimeType;
  final int? sizeBytes;
  final String status;
  final DateTime? createdAt;
}

class CaseExportInvoicesSummary {
  const CaseExportInvoicesSummary({
    this.paidCount = 0,
    this.paidTotal = 0,
    this.unpaidCount = 0,
    this.unpaidTotal = 0,
    this.currency = 'BDT',
    this.feeClearanceStatus = 'no_advocate',
  });

  final int paidCount;
  final double paidTotal;
  final int unpaidCount;
  final double unpaidTotal;
  final String currency;
  final String feeClearanceStatus;
}

class CaseExportStatute {
  const CaseExportStatute({
    this.actId = 0,
    this.title = '',
    this.year,
    this.sourceUrl,
  });

  final int actId;
  final String title;
  final int? year;
  final String? sourceUrl;
}

/// Optional dossier sections the client can toggle in the export sheet.
enum CaseExportSection {
  hearingHistory('hearing_history'),
  feeClearance('fee_clearance'),
  advocateHistory('advocate_history'),
  documentsList('documents_list'),
  applicableStatutes('applicable_statutes');

  const CaseExportSection(this.wireValue);

  final String wireValue;
}
