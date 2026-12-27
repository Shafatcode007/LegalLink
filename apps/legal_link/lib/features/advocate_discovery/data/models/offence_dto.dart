import '../../domain/entities/offence.dart';

/// Maps the `get_offence_guide` jsonb payload.
OffenceGuide offenceGuideFromJson(Map<String, dynamic> json) {
  final known = json['known'];
  return OffenceGuide(
    known: known is Map ? _offence(known) : null,
    possible: [
      for (final row in json['possible'] as List? ?? const [])
        _offence(row as Map),
    ],
  );
}

Offence _offence(Map<dynamic, dynamic> json) => Offence(
  id: json['id'] as String,
  caseType: json['case_type'] as String,
  titleEn: json['title_en'] as String,
  titleBn: json['title_bn'] as String,
  descriptionEn: json['description_en'] as String,
  descriptionBn: json['description_bn'] as String,
  punishmentEn: json['punishment_en'] as String,
  punishmentBn: json['punishment_bn'] as String,
  lawTitle: json['law_title'] as String,
  section: json['section'] as String,
  sourceUrl: json['source_url'] as String,
  sourceAsOf: json['source_as_of'] as String,
);
