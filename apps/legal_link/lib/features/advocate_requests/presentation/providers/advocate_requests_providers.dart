import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../home/domain/advocate_work.dart';
import '../../domain/repositories/advocate_requests_repository.dart';

/// Live incoming-requests stream keyed on the signed-in advocate id, so a
/// session change rebuilds (and cancels the previous Realtime subscription —
/// TRD §6.5). The `async*` wrapper turns a missing repository binding into
/// an AsyncValue.error instead of a build crash. Feeds both the dashboard
/// badge and the inbox screen.
final incomingRequestsStreamProvider = StreamProvider<List<AdvocateRequest>>((
  ref,
) async* {
  final userId = ref.watch(
    authControllerProvider.select((state) => state.user?.id),
  );
  if (userId == null) {
    yield const [];
    return;
  }
  final repository = ref.read(advocateRequestsRepositoryProvider);
  yield* repository.watchIncoming();
});

/// UI state for the advocate Incoming Requests inbox.
class IncomingRequestsState {
  const IncomingRequestsState({
    this.status = AdvocateRequestStatus.pending,
    this.requests = const [],
    this.isLoading = false,
    this.fromCache = false,
    this.cachedAt,
    this.errorMessage,
    this.isActing = false,
    this.acceptedCaseId,
  });

  final AdvocateRequestStatus status;
  final List<AdvocateRequest> requests;
  final bool isLoading;

  /// True when the visible rows came from the account-scoped Hive cache —
  /// Accept/Reject must stay disabled with a calm hint in this mode.
  final bool fromCache;
  final DateTime? cachedAt;
  final String? errorMessage;
  final bool isActing;

  /// Case id of the most recently accepted request (drives the Open Case
  /// success banner); cleared by [IncomingRequestsNotifier.clearSuccess].
  final String? acceptedCaseId;

  bool get canAct => !fromCache && !isLoading;

  IncomingRequestsState copyWith({
    AdvocateRequestStatus? status,
    List<AdvocateRequest>? requests,
    bool? isLoading,
    bool? fromCache,
    DateTime? cachedAt,
    String? errorMessage,
    bool? isActing,
    String? acceptedCaseId,
    bool clearError = false,
    bool clearAccepted = false,
  }) {
    return IncomingRequestsState(
      status: status ?? this.status,
      requests: requests ?? this.requests,
      isLoading: isLoading ?? this.isLoading,
      fromCache: fromCache ?? this.fromCache,
      cachedAt: cachedAt ?? this.cachedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isActing: isActing ?? this.isActing,
      acceptedCaseId: clearAccepted
          ? null
          : (acceptedCaseId ?? this.acceptedCaseId),
    );
  }
}

class IncomingRequestsNotifier extends Notifier<IncomingRequestsState> {
  int _loadSeq = 0;
  late AdvocateRequestsRepository _repository;

  @override
  IncomingRequestsState build() {
    _repository = ref.watch(advocateRequestsRepositoryProvider);
    return const IncomingRequestsState();
  }

  Future<void> selectStatus(AdvocateRequestStatus status) =>
      load(status: status);

  Future<void> load({AdvocateRequestStatus? status}) async {
    final target = status ?? state.status;
    final seq = ++_loadSeq;
    state = state.copyWith(status: target, isLoading: true, clearError: true);
    try {
      final result = await _repository.listIncoming(status: target);
      if (!ref.mounted || seq != _loadSeq) return;
      state = state.copyWith(
        requests: result.requests,
        isLoading: false,
        fromCache: result.fromCache,
        cachedAt: result.cachedAt,
      );
    } catch (e) {
      if (ref.mounted && seq == _loadSeq) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: incomingFailureMessage(e),
        );
      }
    }
  }

  Future<bool> accept(String requestId) async {
    state = state.copyWith(isActing: true, clearError: true);
    try {
      final request = await _repository.acceptIncoming(requestId);
      if (!ref.mounted) return false;
      refreshAdvocateWork(ref);
      state = state.copyWith(acceptedCaseId: request.caseId);
      await load();
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(errorMessage: incomingFailureMessage(e));
      }
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(isActing: false);
    }
  }

  Future<bool> reject(String requestId, {String? reason}) async {
    state = state.copyWith(isActing: true, clearError: true);
    try {
      await _repository.rejectIncoming(requestId, reason: reason);
      if (!ref.mounted) return false;
      await load();
      return true;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(errorMessage: incomingFailureMessage(e));
      }
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(isActing: false);
    }
  }

  void clearSuccess() => state = state.copyWith(clearAccepted: true);
}

final incomingRequestsProvider =
    NotifierProvider<IncomingRequestsNotifier, IncomingRequestsState>(
      IncomingRequestsNotifier.new,
    );

/// Maps repository machine codes to calm Bangla messages (unknown payloads
/// fall through unchanged — never a raw error dump, ui_ux.md §4.4).
String incomingFailureMessage(Object e) {
  final raw = e is StateError ? e.message : e.toString();
  const codes = {
    'not_verified_advocate':
        'অনুরোধ গ্রহণ বা প্রত্যাখ্যান করতে আপনার যাচাইকৃত হওয়া প্রয়োজন।',
    'request_not_pending':
        'এই অনুরোধটি আর অপেক্ষমাণ নেই — তালিকা রিফ্রেশ করুন।',
    'case_already_assigned':
        'এই মামলায় ইতিমধ্যে অন্য একজন আইনজীবী নির্ধারিত হয়েছে।',
    'request_not_found': 'অনুরোধটি পাওয়া যায়নি। তালিকা রিফ্রেশ করুন।',
    'reason_too_long': 'কারণ ৫০০ অক্ষরের কম হতে হবে।',
    'invalid_filter': 'ফিল্টার সঠিক নয়।',
    'rls_denied': 'আপনার এই কাজের অনুমতি নেই।',
    'network_offline': 'ইন্টারনেট সংযোগ নেই — আবার চেষ্টা করুন।',
  };
  return codes[raw] ?? raw;
}
