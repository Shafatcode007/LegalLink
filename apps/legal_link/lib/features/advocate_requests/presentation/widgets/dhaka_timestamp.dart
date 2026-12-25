/// Asia/Dhaka timestamp formatting with Western digits (ui_ux.md §1.2 —
/// numbers/dates always Western digits, even inside Bangla copy).
String formatDhakaTimestamp(DateTime? utc) {
  if (utc == null) return '';
  final d = utc.toUtc().add(const Duration(hours: 6));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} '
      '${two(d.hour)}:${two(d.minute)}';
}
