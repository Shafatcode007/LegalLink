import '../../domain/entities/legal_statute.dart';

/// Wire DTO for one `get_statutes_for_case_type` jsonb row (PR #83).
/// Explicit whitelist mapping only — the RPC never emits body text.
class LegalStatuteDto {
  const LegalStatuteDto({
    required this.actId,
    required this.title,
    required this.year,
    required this.language,
    this.needs2026Review = false,
    this.amendmentNoteEn,
    this.amendmentNoteBn,
    this.noteEn,
    this.noteBn,
    required this.sourceUrl,
    required this.sourceAttribution,
  });

  final int actId;
  final String title;
  final int year;
  final String language;
  final bool needs2026Review;
  final String? amendmentNoteEn;
  final String? amendmentNoteBn;
  final String? noteEn;
  final String? noteBn;
  final String sourceUrl;
  final String sourceAttribution;

  factory LegalStatuteDto.fromJson(Map<String, dynamic> json) {
    return LegalStatuteDto(
      actId: (json['act_id'] as num).toInt(),
      title: (json['title'] as String?) ?? '',
      year: (json['year'] as num?)?.toInt() ?? 0,
      language: (json['language'] as String?) ?? 'en',
      needs2026Review: (json['needs_2026_review'] as bool?) ?? false,
      amendmentNoteEn: json['amendment_note_en'] as String?,
      amendmentNoteBn: json['amendment_note_bn'] as String?,
      noteEn: json['note_en'] as String?,
      noteBn: json['note_bn'] as String?,
      sourceUrl: (json['source_url'] as String?) ?? '',
      sourceAttribution: (json['source_attribution'] as String?) ?? '',
    );
  }

  LegalStatuteRef toEntity() => LegalStatuteRef(
    actId: actId,
    title: title,
    year: year,
    language: language,
    needs2026Review: needs2026Review,
    amendmentNoteEn: amendmentNoteEn,
    amendmentNoteBn: amendmentNoteBn,
    noteEn: noteEn,
    noteBn: noteBn,
    sourceUrl: sourceUrl,
    sourceAttribution: sourceAttribution,
  );
}
