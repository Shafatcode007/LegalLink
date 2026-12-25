import '../entities/client_case.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: client posts a new case (optional case number) before
/// choosing an advocate.
class CreateClientCase {
  const CreateClientCase(this._repository);

  final AdvocateDiscoveryRepository _repository;

  Future<ClientCaseBrief> call(ClientCaseDraft draft) {
    final error = draft.validationError();
    if (error != null) {
      return Future.error(StateError(error));
    }
    return _repository.createClientCase(draft);
  }
}
