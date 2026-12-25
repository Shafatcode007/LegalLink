import '../entities/client_case.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: link a public cause-list snapshot into the client's own
/// cases via `create_client_case_from_record` (atomic wrapper around the
/// unchanged `create_client_case`).
class CreateClientCaseFromRecord {
  const CreateClientCaseFromRecord(this._repository);

  final AdvocateDiscoveryRepository _repository;

  Future<ClientCaseBrief> call({
    required String publicRecordId,
    String? description,
  }) => _repository.createClientCaseFromRecord(
    publicRecordId: publicRecordId,
    description: description,
  );
}
