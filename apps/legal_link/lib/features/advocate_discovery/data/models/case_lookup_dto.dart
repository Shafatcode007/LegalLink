import '../../domain/entities/case_lookup.dart';

/// Wire DTO for one `public.public_case_records` row returned inside the
/// `lookup_case_by_number` jsonb payload. Explicit field mapping only —
/// the table itself holds no PII columns.
class PublicCaseRecordDto {
  const PublicCaseRecordDto({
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

  factory PublicCaseRecordDto.fromJson(Map<String, dynamic> json) {
    return PublicCaseRecordDto(
      id: json['id'] as String,
      caseNumber: json['case_number'] as String,
      caseType: json['case_type'] as String,
      court: json['court'] as String,
      district: json['district'] as String,
      filingYear: (json['filing_year'] as num?)?.toInt(),
      statusLabelBn: (json['status_label_bn'] as String?) ?? '',
      statusLabelEn: (json['status_label_en'] as String?) ?? '',
      lastHearingDate: _date(json['last_hearing_date']),
      nextHearingDate: _date(json['next_hearing_date']),
      sourceName: (json['source_name'] as String?) ?? '',
      // synced_at is NOT NULL server-side; the sentinel only guards a
      // malformed payload so parsing never throws mid-render.
      syncedAt: _date(json['synced_at']) ?? DateTime.utc(2000),
      isDemoSeed: (json['is_demo_seed'] as bool?) ?? false,
    );
  }

  static DateTime? _date(Object? value) {
    if (value is! String) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    // Date-only literals ('2025-12-01') are pinned to UTC so the calendar
    // day always renders itself verbatim, whatever the host timezone is.
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return DateTime.utc(parsed.year, parsed.month, parsed.day);
    }
    return parsed;
  }

  PublicCaseRecord toEntity() => PublicCaseRecord(
    id: id,
    caseNumber: caseNumber,
    caseType: caseType,
    court: court,
    district: district,
    filingYear: filingYear,
    statusLabelBn: statusLabelBn,
    statusLabelEn: statusLabelEn,
    lastHearingDate: lastHearingDate,
    nextHearingDate: nextHearingDate,
    sourceName: sourceName,
    syncedAt: syncedAt,
    isDemoSeed: isDemoSeed,
  );
}

/// Wire DTO for the full `lookup_case_by_number` jsonb result (all three
/// tiers share one shape; tier-specific keys are simply absent/null).
class CaseLookupResultDto {
  const CaseLookupResultDto({
    required this.matchSource,
    required this.normalizedCaseNumber,
    this.ownCaseId,
    this.ownCaseType,
    this.ownCaseDistrict,
    this.ownCaseCourt,
    this.ownCaseState,
    this.publicRecords = const [],
    this.suggestedCaseType,
  });

  final String matchSource;
  final String normalizedCaseNumber;
  final String? ownCaseId;
  final String? ownCaseType;
  final String? ownCaseDistrict;
  final String? ownCaseCourt;
  final String? ownCaseState;
  final List<PublicCaseRecordDto> publicRecords;
  final String? suggestedCaseType;

  factory CaseLookupResultDto.fromJson(Map<String, dynamic> json) {
    final records = json['public_records'];
    return CaseLookupResultDto(
      matchSource: (json['match_source'] as String?) ?? 'not_found',
      normalizedCaseNumber: (json['normalized_case_number'] as String?) ?? '',
      ownCaseId: json['own_case_id'] as String?,
      ownCaseType: json['own_case_type'] as String?,
      ownCaseDistrict: json['own_case_district'] as String?,
      ownCaseCourt: json['own_case_court'] as String?,
      ownCaseState: json['own_case_state'] as String?,
      publicRecords: records is List
          ? records
                .cast<Map<String, dynamic>>()
                .map(PublicCaseRecordDto.fromJson)
                .toList()
          : const [],
      suggestedCaseType: json['suggested_case_type'] as String?,
    );
  }

  CaseLookupResult toEntity() => CaseLookupResult(
    source: switch (matchSource) {
      'own_case' => CaseLookupSource.ownCase,
      'public_record' => CaseLookupSource.publicRecord,
      _ => CaseLookupSource.notFound,
    },
    normalizedCaseNumber: normalizedCaseNumber,
    ownCaseId: ownCaseId,
    ownCaseType: ownCaseType,
    ownCaseDistrict: ownCaseDistrict,
    ownCaseCourt: ownCaseCourt,
    ownCaseState: ownCaseState,
    publicRecords: publicRecords.map((dto) => dto.toEntity()).toList(),
    suggestedCaseType: suggestedCaseType,
  );
}
