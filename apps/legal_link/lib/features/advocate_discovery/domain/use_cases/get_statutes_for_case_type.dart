import '../entities/client_case.dart';
import '../entities/legal_statute.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: fetch the curated applicable-statute list for one case type.
/// Validates the type against the six PR #82 wire values BEFORE any
/// network call; the RPC itself also degrades unknown types to [].
class GetStatutesForCaseType {
  const GetStatutesForCaseType(this._repository);

  final AdvocateDiscoveryRepository _repository;

  Future<List<LegalStatuteRef>> call(String caseType, {int limit = 4}) {
    if (!ClientCaseDraft.allowedCaseTypes.contains(caseType)) {
      return Future.error(StateError('invalid_case_type'));
    }
    return _repository.getStatutesForCaseType(caseType, limit: limit);
  }
}
