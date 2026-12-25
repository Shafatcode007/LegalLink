/// Filter value object for `advocate_search_v2`.
///
/// Immutable; `copyWith` for UI edits. [cacheKey] drives the account-scoped
/// Hive read cache and the pre-filtered `/advocates?type=…` navigation.
class AdvocateSearchFilter {
  const AdvocateSearchFilter({
    this.type,
    this.district,
    this.court,
    this.minFee,
    this.maxFee,
    this.minYears,
    this.lang,
    this.query,
    this.limit = 20,
    this.offset = 0,
  });

  final String? type;
  final String? district;
  final String? court;
  final num? minFee;
  final num? maxFee;
  final int? minYears;
  final String? lang;
  final String? query;
  final int limit;
  final int offset;

  /// Boundary-value validation mirroring the RPC's `invalid_filter` guard.
  String? validationError() {
    if (minFee != null && minFee! < 0) return 'invalid_filter';
    if (maxFee != null && maxFee! < 0) return 'invalid_filter';
    if (minYears != null && minYears! < 0) return 'invalid_filter';
    if (minFee != null && maxFee != null && maxFee! < minFee!) {
      return 'invalid_filter';
    }
    return null;
  }

  bool get hasActiveFilters =>
      type != null ||
      district != null ||
      court != null ||
      minFee != null ||
      maxFee != null ||
      minYears != null ||
      lang != null ||
      (query != null && query!.isNotEmpty);

  AdvocateSearchFilter copyWith({
    String? type,
    String? district,
    String? court,
    num? minFee,
    num? maxFee,
    int? minYears,
    String? lang,
    String? query,
    int? limit,
    int? offset,
    bool clearType = false,
    bool clearDistrict = false,
    bool clearCourt = false,
    bool clearFees = false,
    bool clearYears = false,
    bool clearLang = false,
    bool clearQuery = false,
  }) {
    return AdvocateSearchFilter(
      type: clearType ? null : (type ?? this.type),
      district: clearDistrict ? null : (district ?? this.district),
      court: clearCourt ? null : (court ?? this.court),
      minFee: clearFees ? null : (minFee ?? this.minFee),
      maxFee: clearFees ? null : (maxFee ?? this.maxFee),
      minYears: clearYears ? null : (minYears ?? this.minYears),
      lang: clearLang ? null : (lang ?? this.lang),
      query: clearQuery ? null : (query ?? this.query),
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
    );
  }

  AdvocateSearchFilter cleared() => const AdvocateSearchFilter();

  /// Stable key for the account-scoped Hive cache (sorted parts).
  String get cacheKey {
    final parts = <String>[
      't=${type ?? ''}',
      'd=${district ?? ''}',
      'c=${court ?? ''}',
      'fMin=${minFee ?? ''}',
      'fMax=${maxFee ?? ''}',
      'y=${minYears ?? ''}',
      'l=${lang ?? ''}',
      'q=${(query ?? '').toLowerCase()}',
      'lim=$limit',
      'off=$offset',
    ]..sort();
    return parts.join('|');
  }

  /// Query-string form used by the Find Specialist Advocate navigation.
  String toQueryString() {
    final params = <String, String>{
      if (type != null && type!.isNotEmpty) 'type': type!,
      if (district != null && district!.isNotEmpty) 'district': district!,
      if (court != null && court!.isNotEmpty) 'court': court!,
    };
    if (params.isEmpty) return '';
    final uri = Uri(queryParameters: params);
    return uri.hasQuery ? uri.query : '';
  }

  factory AdvocateSearchFilter.fromQueryParams(Map<String, String> params) {
    return AdvocateSearchFilter(
      type: _nullIfBlank(params['type']),
      district: _nullIfBlank(params['district']),
      court: _nullIfBlank(params['court']),
    );
  }

  static String? _nullIfBlank(String? value) =>
      (value == null || value.trim().isEmpty) ? null : value.trim();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AdvocateSearchFilter &&
          other.type == type &&
          other.district == district &&
          other.court == court &&
          other.minFee == minFee &&
          other.maxFee == maxFee &&
          other.minYears == minYears &&
          other.lang == lang &&
          other.query == query &&
          other.limit == limit &&
          other.offset == offset);

  @override
  int get hashCode => Object.hash(
    type,
    district,
    court,
    minFee,
    maxFee,
    minYears,
    lang,
    query,
    limit,
    offset,
  );
}
