import '../entities/advocate_request.dart';
import '../entities/client_case.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: submit a request to a verified advocate — either on an
/// existing unassigned case or atomically with a new case.
class SubmitAdvocateRequest {
  const SubmitAdvocateRequest(this._repository);

  final AdvocateDiscoveryRepository _repository;

  Future<AdvocateRequest> call({
    required String advocateId,
    String? caseId,
    ClientCaseDraft? newCase,
    String? message,
  }) {
    final error = _validate(caseId: caseId, newCase: newCase, message: message);
    if (error != null) return Future.error(StateError(error));
    if (caseId != null) {
      return _repository.requestAdvocate(
        caseId: caseId,
        advocateId: advocateId,
        message: message,
      );
    }
    return _repository.requestAdvocateWithNewCase(
      draft: newCase!,
      advocateId: advocateId,
      message: message,
    );
  }

  String? _validate({
    String? caseId,
    ClientCaseDraft? newCase,
    String? message,
  }) {
    if ((caseId == null || caseId.isEmpty) && newCase == null) {
      return 'case_required';
    }
    if (message != null &&
        message.trim().isNotEmpty &&
        message.trim().length > ClientCaseDraft.maxMessageLength) {
      return 'message_too_long';
    }
    if (newCase != null) return newCase.validationError();
    return null;
  }
}
