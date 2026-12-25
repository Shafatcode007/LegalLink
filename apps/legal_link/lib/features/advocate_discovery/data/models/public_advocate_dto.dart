import '../../domain/entities/public_advocate.dart';

/// Wire DTO for `advocate_search_v2` / `advocate_public` rows
/// (snake_case matching Postgres exactly — TRD §6.1).
class PublicAdvocateDto {
  const PublicAdvocateDto({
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

  factory PublicAdvocateDto.fromJson(Map<String, dynamic> json) {
    return PublicAdvocateDto(
      id: json['id'] as String,
      fullName: (json['full_name'] as String?) ?? '',
      avatarUrl: json['avatar_url'] as String?,
      specializations: _stringList(json['specializations']),
      courts: _stringList(json['courts']),
      districts: _stringList(json['districts']),
      languages: _stringList(json['languages']),
      yearsPractice: _asInt(json['years_practice']),
      feeMinBdt: _asNum(json['fee_min_bdt']),
      feeMaxBdt: _asNum(json['fee_max_bdt']),
      verification: (json['verification'] as String?) ?? 'verified',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': fullName,
    'avatar_url': avatarUrl,
    'specializations': specializations,
    'courts': courts,
    'districts': districts,
    'languages': languages,
    'years_practice': yearsPractice,
    'fee_min_bdt': feeMinBdt,
    'fee_max_bdt': feeMaxBdt,
    'verification': verification,
  };

  PublicAdvocate toEntity() => PublicAdvocate(
    id: id,
    fullName: fullName,
    avatarUrl: avatarUrl,
    specializations: specializations,
    courts: courts,
    districts: districts,
    languages: languages,
    yearsPractice: yearsPractice,
    feeMinBdt: feeMinBdt,
    feeMaxBdt: feeMaxBdt,
    verification: verification,
  );

  static List<String> _stringList(Object? raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).toList(growable: false);
    }
    return const [];
  }

  static int? _asInt(Object? raw) =>
      raw is int ? raw : int.tryParse(raw?.toString() ?? '');

  static num? _asNum(Object? raw) =>
      raw is num ? raw : num.tryParse(raw?.toString() ?? '');
}
