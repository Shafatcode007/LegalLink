import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../home/domain/advocate_work.dart';
import '../../domain/entities/sos_accept_result.dart';
import '../../domain/entities/sos_request_item.dart';
import '../../domain/repositories/sos_realtime_repository.dart';
import '../../domain/repositories/sos_repository.dart';
import '../../domain/sos_channels.dart';

export '../../domain/entities/case_creation_result.dart';
export '../../domain/entities/sos_accept_result.dart';

/// State representation for the Advocate SOS Inbox (Sprint 2, Role B2).
class SosInboxState {
  const SosInboxState({
    required this.items,
    this.isLoading = false,
    this.acceptingIds = const {},
    this.createdCases = const {},
    this.alreadyTakenIds = const {},
    this.errorMessage,
  });

  final List<SosRequestItem> items;
  final bool isLoading;

  /// IDs of SOS alerts currently undergoing the accept flow (UI instantly locks).
  final Set<String> acceptingIds;

  /// Map of sosId -> caseId for successfully accepted SOS alerts ("Case Created").
  final Map<String, String> createdCases;

  /// Set of sosIds that returned null from backend ("This SOS is already taken").
  final Set<String> alreadyTakenIds;

  final String? errorMessage;

  /// Whether a specific SOS alert is currently locked in the accept action.
  bool isAccepting(String sosId) => acceptingIds.contains(sosId);

  /// Whether a specific SOS alert was won and has a case created.
  bool isCaseCreated(String sosId) => createdCases.containsKey(sosId);

  /// Returns the case ID created for this SOS, if any.
  String? getCreatedCaseId(String sosId) => createdCases[sosId];

  /// Whether a specific SOS alert was lost to another advocate (backend returned null).
  bool isAlreadyTaken(String sosId) => alreadyTakenIds.contains(sosId);

  int get liveAlertsCount => items
      .where(
        (item) =>
            !alreadyTakenIds.contains(item.id) &&
            !createdCases.containsKey(item.id),
      )
      .length;

  SosInboxState copyWith({
    List<SosRequestItem>? items,
    bool? isLoading,
    Set<String>? acceptingIds,
    Map<String, String>? createdCases,
    Set<String>? alreadyTakenIds,
    String? errorMessage,
  }) {
    return SosInboxState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      acceptingIds: acceptingIds ?? this.acceptingIds,
      createdCases: createdCases ?? this.createdCases,
      alreadyTakenIds: alreadyTakenIds ?? this.alreadyTakenIds,
      errorMessage: errorMessage,
    );
  }
}

/// Riverpod Notifier managing the Advocate SOS Inbox and Single Accept Flow.
///
/// Implements:
/// - Instant UI lock when Accept is tapped
/// - Single-accept success transition -> "Case Created"
/// - Race condition transition -> "This SOS is already taken" when backend returns null
class SosInboxNotifier extends Notifier<SosInboxState> {
  late SosRepository _repository;
  ProviderSubscription<AsyncValue<SosChange>>? _feed;
  StreamSubscription<void>? _resyncs;
  String? _districtKey;

  @override
  SosInboxState build() {
    _repository = ref.watch(sosRepositoryProvider);
    ref.onDispose(_stopRealtime);
    ref.listen(
      advocateSosDistrictsProvider,
      (_, next) => _followDistricts(next.value ?? const []),
      fireImmediately: true,
    );
    final initialItems = _repository.getCachedInbox();
    return SosInboxState(items: initialItems);
  }

  /// Live `sos:{district}` feed (TRD §6.5); polling via [load]/[refresh]
  /// stays as the fallback. Feed errors are not shown here: the shared hub
  /// recovers the channel and a resync re-fetches the inbox.
  void _followDistricts(List<String> districts) {
    final key = sosDistrictKey(districts);
    if (key == _districtKey) return;
    _stopRealtime();
    if (key.isEmpty) return;
    _districtKey = key;
    _feed = ref.listen(sosDistrictFeedProvider(key), (_, next) {
      if (next case AsyncData(:final value)) _applyChange(value);
    });
    _resyncs = ref
        .read(sosRealtimeRepositoryProvider)
        .resyncs
        .listen((_) => refresh());
  }

  void _stopRealtime() {
    _feed?.close();
    _resyncs?.cancel();
    _feed = null;
    _resyncs = null;
    _districtKey = null;
  }

  void _applyChange(SosChange change) {
    final request = change.request;
    final exists = state.items.any((i) => i.id == request.id);
    if (request.status.isOpen) {
      state = state.copyWith(
        items: exists
            ? [for (final i in state.items) i.id == request.id ? request : i]
            : [request, ...state.items],
      );
      return;
    }
    final protected =
        state.acceptingIds.contains(request.id) ||
        state.createdCases.containsKey(request.id) ||
        state.alreadyTakenIds.contains(request.id);
    if (!exists || protected) return;
    state = state.copyWith(
      items: state.items.where((i) => i.id != request.id).toList(),
    );
  }

  /// Loads open alerts asynchronously from the repository.
  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    try {
      final items = await _repository.getAdvocateInbox();
      if (ref.mounted) {
        state = state.copyWith(items: items, isLoading: false);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
    }
  }

  /// Advocate taps "Accept" on an SOS alert.
  ///
  /// Invariant (Task 2 & 3):
  /// 1. Instantly locks the UI for this alert (disables both Accept & Decline).
  /// 2. If won -> displays "Case Created" with case details.
  /// 3. If backend returns null -> displays "This SOS is already taken".
  Future<SosAcceptResult> accept(String sosId) async {
    // 1. Instantly lock the UI for this alert
    final updatedAccepting = Set<String>.from(state.acceptingIds)..add(sosId);
    state = state.copyWith(acceptingIds: updatedAccepting);

    try {
      final caseResult = await _repository.acceptSos(sosId);
      if (caseResult != null) {
        return _handleAcceptSuccess(sosId, caseResult);
      } else {
        return _handleAcceptTaken(sosId);
      }
    } catch (e) {
      return _handleAcceptError(sosId, e);
    }
  }

  SosAcceptResult _handleAcceptSuccess(
    String sosId,
    CaseCreationResult caseResult,
  ) {
    if (ref.mounted) {
      refreshAdvocateWork(ref);
      final clearedAccepting = Set<String>.from(state.acceptingIds)
        ..remove(sosId);
      final updatedCases = Map<String, String>.from(state.createdCases)
        ..[sosId] = caseResult.caseId;
      state = state.copyWith(
        acceptingIds: clearedAccepting,
        createdCases: updatedCases,
      );
    }

    if (caseResult is SosAcceptSuccess) {
      return caseResult;
    }

    final item = _fallbackItem(sosId, caseResult);
    return SosAcceptSuccess(sosRequest: item, caseId: caseResult.caseId);
  }

  SosAcceptResult _handleAcceptTaken(String sosId) {
    if (ref.mounted) {
      final clearedAccepting = Set<String>.from(state.acceptingIds)
        ..remove(sosId);
      final updatedTaken = Set<String>.from(state.alreadyTakenIds)..add(sosId);
      state = state.copyWith(
        acceptingIds: clearedAccepting,
        alreadyTakenIds: updatedTaken,
      );
    }
    return SosAcceptAlreadyTaken(sosId: sosId);
  }

  SosAcceptResult _handleAcceptError(String sosId, Object e) {
    if (ref.mounted) {
      final clearedAccepting = Set<String>.from(state.acceptingIds)
        ..remove(sosId);
      state = state.copyWith(
        acceptingIds: clearedAccepting,
        errorMessage: e.toString(),
      );
    }
    return SosAcceptFailure(message: e.toString());
  }

  SosRequestItem _fallbackItem(String sosId, CaseCreationResult result) {
    return state.items.firstWhere(
      (i) => i.id == sosId,
      orElse: () => SosRequestItem(
        id: sosId,
        clientId: 'client-1',
        personName: result.clientName ?? 'ক্লায়েন্ট',
        thana: result.thana ?? '',
        district: result.district ?? '',
        contactPhone: result.contactPhone ?? '',
      ),
    );
  }

  /// Advocate declines / dismisses an SOS alert from their inbox.
  Future<void> decline(String sosId) async {
    final updatedItems = state.items.where((i) => i.id != sosId).toList();
    state = state.copyWith(items: updatedItems);
    try {
      await _repository.declineSos(sosId);
    } catch (_) {
      // Non-critical local dismissal
    }
  }

  /// Refreshes the advocate inbox.
  Future<void> refresh() async {
    state = state.copyWith(isLoading: true);
    try {
      await _repository.refresh();
      final items = await _repository.getAdvocateInbox();
      if (ref.mounted) {
        state = state.copyWith(items: items, isLoading: false);
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
    }
  }
}

/// Provider for Advocate SOS Inbox
final sosInboxProvider = NotifierProvider<SosInboxNotifier, SosInboxState>(
  SosInboxNotifier.new,
);
