/// Domain entity for one metadata-only catalog entry returned by
/// `get_statutes_for_case_type` (PR #83). Mirrors the whitelisted RPC
/// payload — no statutory body text exists anywhere in this layer
/// (licensing guard: metadata only until license verification).
class LegalStatuteRef {
  const LegalStatuteRef({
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

  /// Locale-picked one-liner with graceful fallbacks (bn -> en -> null).
  String? noteFor(String languageCode) => languageCode == 'bn'
      ? _firstNonNull(noteBn, noteEn)
      : _firstNonNull(noteEn, noteBn);

  String? amendmentNoteFor(String languageCode) => languageCode == 'bn'
      ? _firstNonNull(amendmentNoteBn, amendmentNoteEn)
      : _firstNonNull(amendmentNoteEn, amendmentNoteBn);

  static String? _firstNonNull(String? a, String? b) {
    if (a != null && a.trim().isNotEmpty) return a;
    if (b != null && b.trim().isNotEmpty) return b;
    return null;
  }
}
