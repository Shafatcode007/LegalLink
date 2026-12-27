import '../case_number_normalizer.dart';

/// One entry of the offence guide (migration 20261226000014): a plain-language
/// summary of an offence and its punishment, never the statutory text.
class Offence {
  const Offence({
    required this.id,
    required this.caseType,
    required this.titleEn,
    required this.titleBn,
    required this.descriptionEn,
    required this.descriptionBn,
    required this.punishmentEn,
    required this.punishmentBn,
    required this.lawTitle,
    required this.section,
    required this.sourceUrl,
    required this.sourceAsOf,
  });

  final String id;
  final String caseType;
  final String titleEn;
  final String titleBn;
  final String descriptionEn;
  final String descriptionBn;
  final String punishmentEn;
  final String punishmentBn;
  final String lawTitle;
  final String section;
  final String sourceUrl;

  /// Day the summary was checked against the official text (yyyy-MM-dd).
  final String sourceAsOf;

  String titleFor(String language) => language == 'bn' ? titleBn : titleEn;
  String descriptionFor(String language) =>
      language == 'bn' ? descriptionBn : descriptionEn;
  String punishmentFor(String language) =>
      language == 'bn' ? punishmentBn : punishmentEn;

  /// Case-insensitive search; Bangla digits also match section numbers.
  bool matches(String query) {
    final needle = CaseNumberNormalizer.normalize(query)!;
    return [
      titleEn,
      titleBn,
      descriptionEn,
      descriptionBn,
      lawTitle,
      section,
    ].any((text) => text.toUpperCase().contains(needle));
  }
}

/// What the lookup can say about the law behind a case. [known] is the section
/// recorded for the case; [possible] are common offences for the case type and
/// must never be presented as the charge.
class OffenceGuide {
  const OffenceGuide({this.known, this.possible = const []});

  final Offence? known;
  final List<Offence> possible;
}
