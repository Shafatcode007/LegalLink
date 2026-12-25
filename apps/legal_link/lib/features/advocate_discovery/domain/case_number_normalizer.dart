/// Client mirror of `public.normalize_case_number` (migration
/// 20261225000004). Deterministic rule, documented identically in SQL and
/// here — used for pre-flight display consistency only; the canonical
/// normalized value always comes from the RPC response.
///
/// Rule: NULL -> NULL; Bangla digits ০-৯ -> 0-9; trim + collapse internal
/// whitespace to single spaces; spaces immediately around '-' and '/' are
/// removed; ASCII upper(). A separator between letters and digits survives
/// as one space unless adjacent to '-' or '/'; separators are never
/// inserted where none existed. Worked example:
///   '  gr  ১২৪ / ২০২৬ ' -> 'GR 124/2026'.
class CaseNumberNormalizer {
  const CaseNumberNormalizer._();

  static const String _banglaDigits = '০১২৩৪৫৬৭৮৯';

  static String? normalize(String? input) {
    if (input == null) return null;
    final translated = StringBuffer();
    for (final rune in input.runes) {
      final banglaIndex = _banglaDigits.indexOf(String.fromCharCode(rune));
      translated.write(
        banglaIndex >= 0
            ? String.fromCharCode(0x30 + banglaIndex)
            : String.fromCharCode(rune),
      );
    }
    final collapsed = translated.toString().trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final glued = collapsed.replaceAllMapped(
      RegExp(r'\s*([-/])\s*'),
      (match) => match.group(1)!,
    );
    return glued.toUpperCase();
  }
}
