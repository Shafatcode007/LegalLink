/// Domain entities for the Case Number Lookup workflow (/cases/lookup).
///
/// [PublicCaseRecord] mirrors one row of `public.public_case_records` —
/// a NON-PII public cause-list snapshot (migration 20261225000004). It
/// deliberately carries no client_id, phone, NID or note fields.
/// [CaseLookupResult] is the three-tier RPC payload (`own_case`,
/// `public_record`, `not_found`).
enum CaseLookupSource { ownCase, publicRecord, notFound }

class PublicCaseRecord {
  const PublicCaseRecord({
    required this.id,
    required this.caseNumber,
    required this.caseType,
    required this.court,
    required this.district,
    this.filingYear,
    required this.statusLabelBn,
    required this.statusLabelEn,
    this.lastHearingDate,
    this.nextHearingDate,
    required this.sourceName,
    required this.syncedAt,
    this.isDemoSeed = false,
  });

  final String id;
  final String caseNumber;
  final String caseType;
  final String court;
  final String district;
  final int? filingYear;
  final String statusLabelBn;
  final String statusLabelEn;
  final DateTime? lastHearingDate;
  final DateTime? nextHearingDate;
  final String sourceName;
  final DateTime syncedAt;
  final bool isDemoSeed;

  /// Western-digit ISO date for display inside Bangla text (ui_ux.md §1.2:
  /// Bangla copy never carries Bangla digits). Calendar fields are used
  /// verbatim (no timezone shifting) so '2026-01-12' always renders itself.
  static String formatDay(DateTime? date) => date == null ? '—' : _iso(date);

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

class CaseLookupResult {
  const CaseLookupResult({
    required this.source,
    required this.normalizedCaseNumber,
    this.ownCaseId,
    this.ownCaseType,
    this.ownCaseDistrict,
    this.ownCaseCourt,
    this.ownCaseState,
    this.publicRecords = const [],
    this.suggestedCaseType,
  });

  final CaseLookupSource source;
  final String normalizedCaseNumber;
  final String? ownCaseId;
  final String? ownCaseType;
  final String? ownCaseDistrict;
  final String? ownCaseCourt;
  final String? ownCaseState;
  final List<PublicCaseRecord> publicRecords;

  /// Editable prefix hint from the RPC ('criminal', 'family', …) or null.
  final String? suggestedCaseType;

  bool get isOwnCase => source == CaseLookupSource.ownCase;
  bool get isPublicRecord => source == CaseLookupSource.publicRecord;
  bool get isNotFound => source == CaseLookupSource.notFound;
}

/// Immutable family key for the autoDispose lookup provider (Riverpod
/// families require value equality).
class CaseLookupQuery {
  const CaseLookupQuery({required this.caseNumber, this.district, this.court});

  final String caseNumber;
  final String? district;
  final String? court;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CaseLookupQuery &&
          other.caseNumber == caseNumber &&
          other.district == district &&
          other.court == court);

  @override
  int get hashCode => Object.hash(caseNumber, district, court);
}
