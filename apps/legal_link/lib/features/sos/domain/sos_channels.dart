/// Realtime channel naming is fixed by TRD §6.5 (push&commit_rules §1.3).
String sosChannelTopic(String district) => 'sos:$district';

/// Stable, de-duplicated district set (TRD §8.3): equal inputs map to the
/// same channels. Values stay case-sensitive because they must match
/// `sos_requests.district` exactly.
Set<String> sosDistricts(Iterable<String> districts) => {
  for (final d in districts)
    if (d.trim().isNotEmpty) d.trim(),
};

const _keySeparator = '|';

/// Stable String family key for a district set (TRD §8.3): trimmed,
/// de-duplicated, sorted and joined, never a List/Set identity.
String sosDistrictKey(Iterable<String> districts) =>
    (sosDistricts(districts).toList()..sort()).join(_keySeparator);

Set<String> sosDistrictsFromKey(String key) =>
    sosDistricts(key.split(_keySeparator));
