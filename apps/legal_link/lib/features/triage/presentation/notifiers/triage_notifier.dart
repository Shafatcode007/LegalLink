import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/triage.dart';
import '../providers/ai_service_provider.dart';

/// Guided Bangla Triage Q&A form state (Sprint 3 B4).
class TriageFormState {
  const TriageFormState({
    this.caseType = 'bail',
    this.arrestStatus = 'yes',
    this.thanaOrCourt = '',
    this.situationBn = '',
    this.urgency = 'high',
    this.isSubmitting = false,
    this.result,
    this.errorMessage,
  });

  final String caseType;
  final String arrestStatus;
  final String thanaOrCourt;
  final String situationBn;
  final String urgency;
  final bool isSubmitting;
  final TriageResult? result;
  final String? errorMessage;

  TriageFormState copyWith({
    String? caseType,
    String? arrestStatus,
    String? thanaOrCourt,
    String? situationBn,
    String? urgency,
    bool? isSubmitting,
    TriageResult? result,
    bool clearResult = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return TriageFormState(
      caseType: caseType ?? this.caseType,
      arrestStatus: arrestStatus ?? this.arrestStatus,
      thanaOrCourt: thanaOrCourt ?? this.thanaOrCourt,
      situationBn: situationBn ?? this.situationBn,
      urgency: urgency ?? this.urgency,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      result: clearResult ? null : (result ?? this.result),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages Bangla Triage Q&A answers and calls the stubbed [aiServiceProvider].
class TriageNotifier extends Notifier<TriageFormState> {
  @override
  TriageFormState build() => const TriageFormState();

  void setCaseType(String value) {
    state = state.copyWith(caseType: value, clearError: true);
  }

  void setArrestStatus(String value) {
    state = state.copyWith(arrestStatus: value, clearError: true);
  }

  void setThanaOrCourt(String value) {
    state = state.copyWith(thanaOrCourt: value);
  }

  void setSituationBn(String value) {
    state = state.copyWith(situationBn: value, clearError: true);
  }

  void setUrgency(String value) {
    state = state.copyWith(urgency: value);
  }

  Future<TriageResult?> submit() async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final input = TriageInput(
        caseType: state.caseType,
        answers: {
          'arrest_status': state.arrestStatus,
          'thana_or_court': state.thanaOrCourt.trim(),
          'situation_bn': state.situationBn.trim(),
          'urgency': state.urgency,
        },
      );
      final result = await ref.read(aiServiceProvider).triage(input);
      if (ref.mounted) {
        state = state.copyWith(isSubmitting: false, result: result);
      }
      return result;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isSubmitting: false, errorMessage: e.toString());
      }
      return null;
    }
  }

  void reset() {
    state = const TriageFormState();
  }
}

final triageProvider = NotifierProvider<TriageNotifier, TriageFormState>(
  TriageNotifier.new,
);
