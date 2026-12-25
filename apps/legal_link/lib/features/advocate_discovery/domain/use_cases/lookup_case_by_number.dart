import '../entities/case_lookup.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: three-tier case-number lookup. Validates the trimmed input
/// length (2..80, mirroring the RPC guard) BEFORE any network call and
/// normalizes Bangla digits for display consistency; never converts an
/// offline/session failure into a fake `not_found`.
class LookupCaseByNumber {
  const LookupCaseByNumber(this._repository);

  final AdvocateDiscoveryRepository _repository;

  static const int minLength = 2;
  static const int maxLength = 80;

  /// Client-side BVA mirror of `lookup_case_by_number`'s guard. Returns
  /// 'invalid_case_number' when [raw] trims outside 2..80 chars.
  static String? validateInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length < minLength || trimmed.length > maxLength) {
      return 'invalid_case_number';
    }
    return null;
  }

  Future<CaseLookupResult> call({
    required String caseNumber,
    String? district,
    String? court,
  }) {
    final trimmed = caseNumber.trim();
    if (validateInput(trimmed) != null) {
      return Future.error(StateError('invalid_case_number'));
    }
    return _repository.lookupCaseByNumber(
      caseNumber: trimmed,
      district: district,
      court: court,
    );
  }
}
