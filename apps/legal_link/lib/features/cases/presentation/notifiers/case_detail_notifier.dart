import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../domain/hearing_outbox.dart';
import '../../domain/entities/case_detail.dart';
import '../../domain/repositories/case_repository.dart';

/// UI state for Case Detail + Vertical Timeline + Hive Offline Read (Sprint 4).
class CaseDetailState {
  const CaseDetailState({
    this.caseId = '',
    this.caseDetail,
    this.isLoading = false,
    this.isSavingHearing = false,
    this.isOfflineMode = false,
    this.fromCache = false,
    this.cachedAt,
    this.isRequestingUpdate = false,
    this.updateRequested = false,
    this.errorMessage,
    this.isRealtimeSubscribed = false,
  });

  final String caseId;
  final CaseDetail? caseDetail;
  final bool isLoading;
  final bool isSavingHearing;
  final bool isOfflineMode;
  final bool fromCache;
  final DateTime? cachedAt;
  final bool isRequestingUpdate;
  final bool updateRequested;
  final String? errorMessage;
  final bool isRealtimeSubscribed;

  CaseDetailState copyWith({
    String? caseId,
    CaseDetail? caseDetail,
    bool? isLoading,
    bool? isSavingHearing,
    bool? isOfflineMode,
    bool? fromCache,
    DateTime? cachedAt,
    bool? isRequestingUpdate,
    bool? updateRequested,
    String? errorMessage,
    bool? isRealtimeSubscribed,
    bool clearError = false,
  }) {
    return CaseDetailState(
      caseId: caseId ?? this.caseId,
      caseDetail: caseDetail ?? this.caseDetail,
      isLoading: isLoading ?? this.isLoading,
      isSavingHearing: isSavingHearing ?? this.isSavingHearing,
      isOfflineMode: isOfflineMode ?? this.isOfflineMode,
      fromCache: fromCache ?? this.fromCache,
      cachedAt: cachedAt ?? this.cachedAt,
      isRequestingUpdate: isRequestingUpdate ?? this.isRequestingUpdate,
      updateRequested: updateRequested ?? this.updateRequested,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isRealtimeSubscribed: isRealtimeSubscribed ?? this.isRealtimeSubscribed,
    );
  }
}

class CaseDetailNotifier extends Notifier<CaseDetailState> {
  int _request = 0;
  late CaseRepository _repository;
  StreamSubscription<CaseDetail>? _realtimeSubscription;

  @override
  CaseDetailState build() {
    _repository = ref.watch(caseRepositoryProvider);
    return const CaseDetailState();
  }

  Future<void> load(
    String caseId, {
    required bool clientReadOnly,
    bool? forceOffline,
  }) async {
    // Stop any previous realtime subscription.
    await _realtimeSubscription?.cancel();
    _realtimeSubscription = null;

    final request = ++_request;
    final offline = forceOffline ?? state.isOfflineMode;
    state = CaseDetailState(
      caseId: caseId,
      isLoading: true,
      isOfflineMode: offline,
    );
    try {
      final result = await _repository.getCaseDetail(
        caseId,
        clientReadOnly: clientReadOnly,
        forceOffline: offline,
      );
      if (ref.mounted && request == _request) {
        state = state.copyWith(
          caseId: caseId,
          caseDetail: result.caseDetail,
          fromCache: result.fromCache,
          cachedAt: result.cachedAt,
          isLoading: false,
        );
        // Subscribe to realtime updates for this case (case:{id} channel).
        if (!offline) {
          _subscribeRealtime(caseId, clientReadOnly: clientReadOnly);
        }
      }
    } catch (e) {
      if (ref.mounted && request == _request) {
        state = state.copyWith(isLoading: false, errorMessage: e.toString());
      }
    }
  }

  void _subscribeRealtime(String caseId, {required bool clientReadOnly}) {
    final owner = Supabase.instance.client.auth.currentUser?.id;
    if (owner == null) return;
    _realtimeSubscription = _repository
        .watchCaseDetail(caseId, clientReadOnly: clientReadOnly, owner: owner)
        .listen(
          (detail) {
            if (ref.mounted) {
              state = state.copyWith(
                caseDetail: detail,
                isRealtimeSubscribed: true,
              );
            }
          },
          onError: (_) {
            if (ref.mounted) {
              state = state.copyWith(isRealtimeSubscribed: false);
            }
          },
        );
  }

  Future<void> toggleOfflineMode(
    bool offline, {
    required bool clientReadOnly,
  }) async {
    final queue = ref.read(outboxProvider);
    if (queue != null) {
      queue.paused = offline;
      if (!offline) {
        await queue.flush();
      }
    }
    await load(
      state.caseId,
      clientReadOnly: clientReadOnly,
      forceOffline: offline,
    );
  }

  Future<bool> logHearing({
    required String caseId,
    required DateTime hearingDate,
    required String court,
    required String outcomeNotes,
    DateTime? nextHearingDate,
    required bool publishImmediately,
    required String advocateId,
  }) async {
    state = state.copyWith(isSavingHearing: true, clearError: true);
    try {
      final queue = ref.read(outboxProvider);
      if (queue != null) {
        await queue.enqueue(
          hearingFields(
            caseId,
            advocateId,
            hearingDate,
            court,
            outcomeNotes,
            nextHearingDate,
            publishImmediately,
          ),
        );
        if (ref.mounted) {
          state = state.copyWith(isSavingHearing: false);
        }
        queue.autoFlush();
        return true;
      }
      await _repository.logHearing(
        caseId: caseId,
        hearingDate: hearingDate,
        court: court,
        outcomeNotes: outcomeNotes,
        nextHearingDate: nextHearingDate,
        publishImmediately: publishImmediately,
        advocateId: advocateId,
      );
      if (!ref.mounted) return true;
      state = state.copyWith(isSavingHearing: false);
      await load(caseId, clientReadOnly: false);
      return true;
    } catch (e) {
      if (ref.mounted) _saveError(e);
      return false;
    }
  }

  void _saveError(Object error) {
    state = state.copyWith(
      isSavingHearing: false,
      errorMessage: error.toString(),
    );
  }

  Future<void> requestUpdate() async {
    if (state.caseId.isEmpty || state.updateRequested) return;
    state = state.copyWith(isRequestingUpdate: true, clearError: true);
    try {
      final queue = ref.read(outboxProvider);
      if (queue != null && queue.owner.isNotEmpty && !queue.paused) {
        try {
          await _repository
              .requestUpdate(state.caseId)
              .timeout(const Duration(seconds: 12));
        } catch (e) {
          if (e is! http.ClientException && e is! TimeoutException) {
            rethrow;
          }
          await queue.queue('request_update', state.caseId, {});
        }
      } else {
        await _repository.requestUpdate(state.caseId);
      }
      if (ref.mounted) {
        state = state.copyWith(
          isRequestingUpdate: false,
          updateRequested: true,
        );
      }
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isRequestingUpdate: false,
          errorMessage: e.toString(),
        );
      }
    }
  }

  Map<String, dynamic> hearingFields(
    String caseId,
    String advocateId,
    DateTime hearingDate,
    String court,
    String outcomeNotes,
    DateTime? nextHearingDate,
    bool publishImmediately,
  ) => {
    'id': const Uuid().v4(),
    'case_id': caseId,
    'entered_by': advocateId,
    'hearing_date': hearingDate.toIso8601String().split('T').first,
    'court': court,
    'outcome_notes': outcomeNotes,
    if (nextHearingDate != null)
      'next_hearing_date': nextHearingDate.toIso8601String().split('T').first,
    'published_at': publishImmediately
        ? DateTime.now().toUtc().toIso8601String()
        : null,
  };
}

final caseDetailProvider =
    NotifierProvider<CaseDetailNotifier, CaseDetailState>(
      CaseDetailNotifier.new,
    );
