import 'package:riverpod/riverpod.dart';

import '../entities/advocate_request.dart';
import '../entities/advocate_search_filter.dart';
import '../entities/case_lookup.dart';
import '../entities/client_case.dart';
import '../entities/legal_statute.dart';
import '../entities/offence.dart';
import '../entities/public_advocate.dart';

/// Pure Dart repository interface for the client Find Advocate +
/// direct-request workflow (migration 20261225000002 RPCs).
///
/// Implementations: `SupabaseAdvocateDiscoveryRepository` (live) and
/// `MockAdvocateDiscoveryRepository` (demo/widget tests). Bound only in
/// `lib/app/di.dart` (TRD ADR-016).
abstract class AdvocateDiscoveryRepository {
  /// Verified advocates matching [filter] via `advocate_search_v2`.
  Future<List<PublicAdvocate>> searchAdvocates(AdvocateSearchFilter filter);

  /// One verified advocate by id, or null when not verified/unknown.
  Future<PublicAdvocate?> getVerifiedAdvocate(String advocateId);

  /// The caller's cases without an assigned advocate (request targets).
  Future<List<ClientCaseBrief>> listUnassignedClientCases();

  /// The caller's advocate requests, newest first.
  Future<List<AdvocateRequest>> listClientRequests();

  /// Live stream of the caller's advocate requests (Realtime, client_id
  /// filtered). Implementations must unsubscribe when the stream is cancelled.
  Stream<List<AdvocateRequest>> watchClientRequests();

  /// `create_client_case` RPC.
  Future<ClientCaseBrief> createClientCase(ClientCaseDraft draft);

  /// `request_advocate` RPC on an existing case.
  Future<AdvocateRequest> requestAdvocate({
    required String caseId,
    required String advocateId,
    String? message,
  });

  /// `request_advocate_with_new_case` RPC — atomic case + request.
  Future<AdvocateRequest> requestAdvocateWithNewCase({
    required ClientCaseDraft draft,
    required String advocateId,
    String? message,
  });

  /// `cancel_advocate_request` RPC (pending only, owner only).
  Future<AdvocateRequest> cancelRequest(String requestId);

  /// `lookup_case_by_number` RPC — 3-tier privacy-safe lookup
  /// (migration 20261225000004). Requires a live session; an offline or
  /// expired-session failure must surface as an error, NEVER as a fake
  /// `not_found` result.
  Future<CaseLookupResult> lookupCaseByNumber({
    required String caseNumber,
    String? district,
    String? court,
  });

  /// `create_client_case_from_record` RPC — links a public snapshot into
  /// the caller's own cases atomically.
  Future<ClientCaseBrief> createClientCaseFromRecord({
    required String publicRecordId,
    String? description,
  });

  /// `get_statutes_for_case_type` RPC (PR #83) — metadata-only catalog
  /// rows for one case type. Live-only: session/offline failures surface
  /// as errors, never as a silent empty list; unknown types may return [].
  Future<List<LegalStatuteRef>> getStatutesForCaseType(
    String caseType, {
    int limit = 4,
  });

  /// `get_offence_guide` RPC — the section recorded for [caseId] plus common
  /// offences for [caseType] (every offence when null).
  Future<OffenceGuide> getOffenceGuide({String? caseType, String? caseId});

  /// `set_case_offence` RPC — records the case's law section; null clears it.
  Future<void> setCaseOffence({required String caseId, String? offenceId});
}

final advocateDiscoveryRepositoryProvider =
    Provider<AdvocateDiscoveryRepository>((ref) {
      throw StateError(
        'AdvocateDiscoveryRepository must be overridden in lib/app/di.dart',
      );
    });
