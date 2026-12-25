import '../entities/advocate_search_filter.dart';
import '../entities/public_advocate.dart';
import '../repositories/advocate_discovery_repository.dart';

/// Use case: run a verified-advocate directory search.
class SearchAdvocates {
  const SearchAdvocates(this._repository);

  final AdvocateDiscoveryRepository _repository;

  Future<List<PublicAdvocate>> call(AdvocateSearchFilter filter) {
    final error = filter.validationError();
    if (error != null) {
      return Future.error(StateError(error));
    }
    return _repository.searchAdvocates(filter);
  }
}
