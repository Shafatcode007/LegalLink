import '../../advocate_discovery/data/models/legal_statute_dto.dart';
import '../../advocate_discovery/domain/entities/legal_statute.dart';

/// Canonical official-source URL shape mirrored from the catalog CHECK and
/// the Worker whitelist — client-side defence in depth (PR #84).
final RegExp _canonicalActUrl = RegExp(
  r'^https://bdlaws\.minlaw\.gov\.bd/act-print-\d+\.html$',
);

/// Parses the Worker's PR #84 `citations` array defensively: absent key ⇒
/// empty list (legacy payloads keep working); malformed individual entries
/// are skipped so one bad row can never break result rendering. Entries
/// whose source_url is not the canonical bdlaws act-print URL are dropped
/// even though the DTO itself is permissive.
List<LegalStatuteRef> parseCitations(Object? raw) {
  if (raw is! List) return const [];
  final out = <LegalStatuteRef>[];
  for (final entry in raw) {
    if (entry is! Map<String, dynamic>) continue;
    try {
      final law = LegalStatuteDto.fromJson(entry).toEntity();
      if (law.title.trim().isEmpty) continue;
      if (!_canonicalActUrl.hasMatch(law.sourceUrl)) continue;
      out.add(law);
    } catch (_) {
      // Defensive skip — the server-side whitelist already validated rows.
    }
  }
  return out;
}
