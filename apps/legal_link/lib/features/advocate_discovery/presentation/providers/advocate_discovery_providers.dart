import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/entities/advocate_request.dart';
import '../../domain/entities/advocate_search_filter.dart';
import '../../domain/entities/case_lookup.dart';
import '../../domain/entities/client_case.dart';
import '../../domain/entities/legal_statute.dart';
import '../../domain/entities/offence.dart';
import '../../domain/entities/public_advocate.dart';
import '../../domain/repositories/advocate_discovery_repository.dart';
import '../../domain/use_cases/cancel_advocate_request.dart';
import '../../domain/use_cases/create_client_case.dart';
import '../../domain/use_cases/create_client_case_from_record.dart';
import '../../domain/use_cases/get_statutes_for_case_type.dart';
import '../../domain/use_cases/lookup_case_by_number.dart';
import '../../domain/use_cases/search_advocates.dart';
import '../../domain/use_cases/submit_advocate_request.dart';

/// UI state for the verified advocate directory (Find an Advocate).
class AdvocateSearchState {
  const AdvocateSearchState({
    this.filter = const AdvocateSearchFilter(),
    this.advocates = const [],
    this.isLoading = false,
    this.fromCache = false,
    this.cachedAt,
    this.errorMessage,
  });

  final AdvocateSearchFilter filter;
  final List<PublicAdvocate> advocates;
  final bool isLoading;
  final bool fromCache;
  final DateTime? cachedAt;
  final String? errorMessage;

  AdvocateSearchState copyWith({
    AdvocateSearchFilter? filter,
    List<PublicAdvocate>? advocates,
    bool? isLoading,
    bool? fromCache,
    DateTime? cachedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AdvocateSearchState(
      filter: filter ?? this.filter,
      advocates: advocates ?? this.advocates,
      isLoading: isLoading ?? this.isLoading,
      fromCache: fromCache ?? this.fromCache,
      cachedAt: cachedAt ?? this.cachedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AdvocateSearchNotifier extends Notifier<AdvocateSearchState> {
  int _request = 0;
  late SearchAdvocates _search;

  @override
  AdvocateSearchState build() {
    _search = SearchAdvocates(ref.watch(advocateDiscoveryRepositoryProvider));
    return const AdvocateSearchState();
  }

  Future<void> search(AdvocateSearchFilter filter) async {
    final request = ++_request;
    state = state.copyWith(filter: filter, isLoading: true, clearError: true);
    try {
      final advocates = await _search(filter);
      if (ref.mounted && request == _request) {
        state = state.copyWith(
          advocates: advocates,
          isLoading: false,
          fromCache: false,
        );
      }
    } catch (e) {
      if (ref.mounted && request == _request) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: describeFailure(e),
        );
      }
    }
  }
}

/// Unwraps [StateError] codes raised by the use cases / repository into
/// user-facing Bangla text; unknown payloads fall through unchanged.
String describeFailure(Object e) {
  final raw = e is StateError ? e.message : e.toString();
  const codes = {
    'invalid_filter': 'ফিল্টার সঠিক নয়।',
    'invalid_case_type': 'মামলার ধরন সঠিক নয়।',
    'case_number_too_long': 'মামলার নম্বর ৮০ অক্ষরের কম হতে হবে।',
    'description_too_long': 'বিবরণ ২০০০ অক্ষরের কম হতে হবে।',
    'message_too_long': 'বার্তা ১০০০ অক্ষরের কম হতে হবে।',
    'case_required': 'একটি মামলা বাছুন বা নতুন মামলা তৈরি করুন।',
    'session_required': 'সেশনটি পাওয়া যায়নি — আবার সাইন ইন করুন।',
    'network_offline': 'ইন্টারনেট সংযোগ নেই — আবার চেষ্টা করুন।',
    'request_already_pending':
        'এই আইনজীবীর সাথে আপনার অনুরোধ ইতিমধ্যে অপেক্ষমাণ আছে।',
    'not_verified_advocate': 'এই আইনজীবী যাচাইকৃত নন।',
    'case_already_assigned': 'এই মামলায় ইতিমধ্যে আইনজীবী নির্ধারিত হয়েছে।',
    'case_not_open': 'এই মামলাটি এখন অনুরোধের জন্য খোলা নেই।',
    'case_not_found': 'মামলাটি পাওয়া যায়নি — এটি আপনার মামলা নয়।',
    'request_not_pending': 'অনুরোধটি আর অপেক্ষমাণ নেই।',
    'request_not_found': 'অনুরোধটি পাওয়া যায়নি।',
    'rate_limited': 'অনেক বেশি অনুরোধ হয়েছে — কিছুক্ষণ পরে আবার চেষ্টা করুন।',
    'invalid_case_number': 'মামলার নম্বর ২–৮০ অক্ষরের মধ্যে দিন।',
    'public_record_not_found': 'এই স্ন্যাপশট রেকর্ডটি আর পাওয়া যাচ্ছে না।',
  };
  return codes[raw] ?? raw;
}

final advocateSearchProvider =
    NotifierProvider<AdvocateSearchNotifier, AdvocateSearchState>(
      AdvocateSearchNotifier.new,
    );

/// Live stream of the signed-in client's advocate requests. Keyed on the
/// signed-in user id so a session change rebuilds (and therefore cancels
/// the previous Realtime subscription — TRD §6.5 auth-change rule). The
/// `async*` wrapper converts a missing repository binding (StateError from
/// the provider token) into an AsyncValue.error instead of a build crash,
/// so surfaces that watch this degrade to a calm retry state.
final clientAdvocateRequestsProvider = StreamProvider<List<AdvocateRequest>>((
  ref,
) async* {
  final userId = ref.watch(
    authControllerProvider.select((state) => state.user?.id),
  );
  if (userId == null) {
    yield const [];
    return;
  }
  final repository = ref.read(advocateDiscoveryRepositoryProvider);
  yield* repository.watchClientRequests();
});

/// The client's unassigned open cases (request targets).
///
/// `autoDispose` on purpose: a plain FutureProvider caches its first result
/// for the whole app lifetime, so one transient empty resolution (session
/// restore race / expired token → RLS answers 0 rows instead of erroring)
/// would poison the Request Advocate sheet until a full reload. Re-fetching
/// per sheet open keeps eligibility truthful; the sheet's retry button
/// invalidates this provider explicitly.
final unassignedClientCasesProvider =
    FutureProvider.autoDispose<List<ClientCaseBrief>>((ref) async {
      return ref
          .watch(advocateDiscoveryRepositoryProvider)
          .listUnassignedClientCases();
    });

/// One verified advocate's public profile (null when unknown/unverified).
/// `autoDispose`: verification can be revoked, so every open re-checks.
final advocateProfileProvider = FutureProvider.autoDispose
    .family<PublicAdvocate?, String>((ref, advocateId) async {
      return ref
          .watch(advocateDiscoveryRepositoryProvider)
          .getVerifiedAdvocate(advocateId);
    });

final createClientCaseProvider = Provider<CreateClientCase>(
  (ref) => CreateClientCase(ref.watch(advocateDiscoveryRepositoryProvider)),
);

final submitAdvocateRequestProvider = Provider<SubmitAdvocateRequest>(
  (ref) =>
      SubmitAdvocateRequest(ref.watch(advocateDiscoveryRepositoryProvider)),
);

final cancelAdvocateRequestProvider = Provider<CancelAdvocateRequest>(
  (ref) =>
      CancelAdvocateRequest(ref.watch(advocateDiscoveryRepositoryProvider)),
);

/// Use-case bindings for the Case Number Lookup flow.
final lookupCaseByNumberProvider = Provider<LookupCaseByNumber>(
  (ref) => LookupCaseByNumber(ref.watch(advocateDiscoveryRepositoryProvider)),
);

final createClientCaseFromRecordProvider = Provider<CreateClientCaseFromRecord>(
  (ref) => CreateClientCaseFromRecord(
    ref.watch(advocateDiscoveryRepositoryProvider),
  ),
);

/// One lookup result per [CaseLookupQuery] key. `autoDispose` on purpose:
/// transient failures and empty resolutions must never be cached for the
/// app lifetime — every screen open re-runs the live RPC (same rationale
/// as unassignedClientCasesProvider above).
final caseLookupProvider = FutureProvider.autoDispose
    .family<CaseLookupResult, CaseLookupQuery>((ref, query) async {
      return ref.watch(lookupCaseByNumberProvider)(
        caseNumber: query.caseNumber,
        district: query.district,
        court: query.court,
      );
    });

/// Inline matched specialists for a public snapshot card (type + district
/// of the record). Capped at 3; autoDispose so directory state never
/// leaks between screens.
final matchedSpecialistsProvider = FutureProvider.autoDispose
    .family<List<PublicAdvocate>, AdvocateSearchFilter>((ref, filter) async {
      return ref
          .watch(advocateDiscoveryRepositoryProvider)
          .searchAdvocates(filter.copyWith(limit: 3));
    });

/// Use-case binding for the PR #83 metadata-only statute catalog.
final getStatutesForCaseTypeProvider = Provider<GetStatutesForCaseType>(
  (ref) =>
      GetStatutesForCaseType(ref.watch(advocateDiscoveryRepositoryProvider)),
);

/// Applicable-law suggestions keyed by case type. `autoDispose`: the
/// catalog read is decorative context — never cache it across screens or
/// sessions; every open re-fetches (same rationale as caseLookupProvider).
final statutesForCaseTypeProvider = FutureProvider.autoDispose
    .family<List<LegalStatuteRef>, String>((ref, caseType) async {
      return ref.watch(getStatutesForCaseTypeProvider)(caseType);
    });

/// Offence descriptions and punishments for a case type, plus the section
/// recorded for a case. A null case type loads every offence.
final offenceGuideProvider = FutureProvider.autoDispose
    .family<OffenceGuide, ({String? caseType, String? caseId})>(
      (ref, key) => ref
          .watch(advocateDiscoveryRepositoryProvider)
          .getOffenceGuide(caseType: key.caseType, caseId: key.caseId),
    );
