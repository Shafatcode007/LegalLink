import '../../domain/entities/case_detail.dart';

/// Maps `cases` and `hearings` JSON rows (`snake_case`) to domain entities.
abstract final class CaseDetailDto {
  static CaseDetail fromJson(Map<String, dynamic> json) {
    final rawHearings = json['hearings'] as List<dynamic>? ?? const [];
    final hearings = rawHearings
        .map((e) => HearingEntryDto.fromJson(e as Map<String, dynamic>))
        .toList();
    return CaseDetail(
      id: json['id'] as String,
      caseNumber: json['case_number'] as String?,
      clientId: json['client_id'] as String? ?? '',
      advocateId: json['advocate_id'] as String?,
      advocateName: json['advocate_name'] as String?,
      advocateVerified: json['advocate_verified'] as bool? ?? false,
      caseType: json['case_type'] as String? ?? 'bail',
      court: json['court'] as String?,
      district: json['district'] as String?,
      state: CaseLifecycleState.fromWire(json['state'] as String?),
      hearings: hearings,
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  static Map<String, dynamic> toJson(CaseDetail item) => {
    'id': item.id,
    'case_number': item.caseNumber,
    'client_id': item.clientId,
    'advocate_id': item.advocateId,
    'advocate_name': item.advocateName,
    'advocate_verified': item.advocateVerified,
    'case_type': item.caseType,
    'court': item.court,
    'district': item.district,
    'state': item.state.wireValue,
    'hearings': [for (final h in item.hearings) HearingEntryDto.toJson(h)],
    if (item.updatedAt != null)
      'updated_at': item.updatedAt!.toUtc().toIso8601String(),
  };

  static DateTime? _parseDate(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;
}

abstract final class HearingEntryDto {
  static HearingEntry fromJson(Map<String, dynamic> json) {
    return HearingEntry(
      id: json['id'] as String,
      caseId: json['case_id'] as String,
      hearingDate: DateTime.parse(json['hearing_date'] as String),
      court: json['court'] as String?,
      outcomeNotes: json['outcome_notes'] as String?,
      nextHearingDate: _parseDate(json['next_hearing_date']),
      enteredBy: json['entered_by'] as String? ?? '',
      version: (json['version'] as num?)?.toInt() ?? 1,
      supersedesId: json['supersedes_id'] as String?,
      isAmended: json['is_amended'] as bool? ?? false,
      publishedAt: _parseDate(json['published_at']),
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  static Map<String, dynamic> toJson(HearingEntry entry) => {
    'id': entry.id,
    'case_id': entry.caseId,
    'hearing_date': entry.hearingDate
        .toUtc()
        .toIso8601String()
        .split('T')
        .first,
    'court': entry.court,
    'outcome_notes': entry.outcomeNotes,
    if (entry.nextHearingDate != null)
      'next_hearing_date': entry.nextHearingDate!
          .toUtc()
          .toIso8601String()
          .split('T')
          .first,
    'entered_by': entry.enteredBy,
    'version': entry.version,
    'supersedes_id': entry.supersedesId,
    'is_amended': entry.isAmended,
    if (entry.publishedAt != null)
      'published_at': entry.publishedAt!.toUtc().toIso8601String(),
    if (entry.createdAt != null)
      'created_at': entry.createdAt!.toUtc().toIso8601String(),
    if (entry.updatedAt != null)
      'updated_at': entry.updatedAt!.toUtc().toIso8601String(),
  };

  static DateTime? _parseDate(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;
}
