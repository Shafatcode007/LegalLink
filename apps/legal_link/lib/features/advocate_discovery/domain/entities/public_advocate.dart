/// Pure Dart domain entity for the verified advocate directory.
/// Mirrors the `advocate_public` projection / `advocate_search_v2` rows.
class PublicAdvocate {
  const PublicAdvocate({
    required this.id,
    required this.fullName,
    this.avatarUrl,
    this.specializations = const [],
    this.courts = const [],
    this.districts = const [],
    this.languages = const [],
    this.yearsPractice,
    this.feeMinBdt,
    this.feeMaxBdt,
    this.verification = 'verified',
  });

  final String id;
  final String fullName;
  final String? avatarUrl;
  final List<String> specializations;
  final List<String> courts;
  final List<String> districts;
  final List<String> languages;
  final int? yearsPractice;
  final num? feeMinBdt;
  final num? feeMaxBdt;
  final String verification;

  bool get isVerified => verification == 'verified';

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      final single = parts.first;
      return single.length >= 2
          ? single.substring(0, 2).toUpperCase()
          : single.toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PublicAdvocate &&
          other.id == id &&
          other.fullName == fullName &&
          other.yearsPractice == yearsPractice &&
          other.feeMinBdt == feeMinBdt &&
          other.feeMaxBdt == feeMaxBdt);

  @override
  int get hashCode =>
      Object.hash(id, fullName, yearsPractice, feeMinBdt, feeMaxBdt);
}
