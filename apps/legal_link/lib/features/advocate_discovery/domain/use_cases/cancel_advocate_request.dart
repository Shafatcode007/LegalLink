import '../entities/advocate_request.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: cancel one of the caller's own pending requests.
class CancelAdvocateRequest {
  const CancelAdvocateRequest(this._repository);

  final AdvocateDiscoveryRepository _repository;

  Future<AdvocateRequest> call(String requestId) =>
      _repository.cancelRequest(requestId);
}
