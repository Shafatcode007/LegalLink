import 'package:riverpod/riverpod.dart';

import '../../../advocate_discovery/domain/entities/advocate_request.dart';

/// Result of an incoming-requests read: live rows or the account-scoped
/// Hive fallback ([fromCache]) with its staleness timestamp.
class IncomingListResult {
  const IncomingListResult({
    required this.requests,
    this.fromCache = false,
    this.cachedAt,
  });

  final List<AdvocateRequest> requests;
  final bool fromCache;
  final DateTime? cachedAt;
}

/// Advocate-side inbox contract for `public.advocate_requests`.
///
/// Reads fall back to the uid-keyed Hive cache when offline; [acceptIncoming]
/// and [rejectIncoming] are LIVE-ONLY (TRD §8.4 / ADR-016): they must never
/// be enqueued in the offline outbox, so this interface intentionally has no
/// queue parameter and implementations hold none.
abstract class AdvocateRequestsRepository {
  /// The caller's own incoming requests, newest first. Null [status] lists
  /// every status; non-null filters server-side via the preview RPC.
  Future<IncomingListResult> listIncoming({AdvocateRequestStatus? status});

  /// Realtime stream filtered by `advocate_id = auth.uid()`, keyed per
  /// session; implementations remove the channel when the stream is
  /// cancelled (TRD §6.5).
  Stream<List<AdvocateRequest>> watchIncoming();

  /// `accept_advocate_request` RPC — live only.
  Future<AdvocateRequest> acceptIncoming(String requestId);

  /// `reject_advocate_request` RPC — live only; blank [reason] becomes null.
  Future<AdvocateRequest> rejectIncoming(String requestId, {String? reason});
}

final advocateRequestsRepositoryProvider = Provider<AdvocateRequestsRepository>(
  (ref) {
    throw StateError(
      'AdvocateRequestsRepository must be overridden in lib/app/di.dart',
    );
  },
);
