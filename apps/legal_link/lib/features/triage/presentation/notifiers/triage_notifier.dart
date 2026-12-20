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
    this.isCheckingHealth = false,
    this.health,
    this.result,
    this.errorMessage,
  });

  final String caseType;
  final String arrestStatus;
  final String thanaOrCourt;
  final String situationBn;
  final String urgency;
  final bool isSubmitting;
  final bool isCheckingHealth;
  final AiHealthStatus? health;
  final TriageResult? result;
  final String? errorMessage;

  TriageFormState copyWith({
    String? caseType,
    String? arrestStatus,
    String? thanaOrCourt,
    String? situationBn,
    String? urgency,
    bool? isSubmitting,
    bool? isCheckingHealth,
    AiHealthStatus? health,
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
      isCheckingHealth: isCheckingHealth ?? this.isCheckingHealth,
      health: health ?? this.health,
      result: clearResult ? null : (result ?? this.result),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages Bangla Triage Q&A answers and calls the [aiServiceProvider].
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

  Future<AiHealthStatus> checkGatewayHealth() async {
    state = state.copyWith(isCheckingHealth: true);
    final status = await ref.read(aiServiceProvider).checkHealth();
    if (ref.mounted) {
      state = state.copyWith(isCheckingHealth: false, health: status);
    }
    return status;
  }

  Future<TriageResult?> submit({String? caseId}) async {
    if (state.isSubmitting) return null;
    state = state.copyWith(
      isSubmitting: true,
      clearError: true,
      clearResult: true,
    );
    try {
      final story = state.situationBn.trim();
      final input = TriageInput(
        caseType: state.caseType,
        answers: {
          'story': story,
          'arrest_status': state.arrestStatus,
          'thana_or_court': state.thanaOrCourt.trim(),
          'situation_bn': story,
          'urgency': state.urgency,
        },
      );
      final save = ref.read(saveTriageProvider);
      final result = await ref.read(aiServiceProvider).triage(input);
      await save?.call(_sessionPayload(input, result, caseId));
      if (ref.mounted) {
        state = state.copyWith(isSubmitting: false, result: result);
      }
      return result;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: e is StateError
              ? e.message
              : 'তথ্য পাঠানো যায়নি। আবার চেষ্টা করুন।',
        );
      }
      return null;
    }
  }

  void reset() {
    state = const TriageFormState();
  }
}

final triageProvider =
    NotifierProvider.autoDispose<TriageNotifier, TriageFormState>(
      TriageNotifier.new,
    );

Map<String, dynamic> _sessionPayload(
  TriageInput input,
  TriageResult result,
  String? caseId,
) => {
  'case_type': input.caseType,
  'answers': input.answers,
  'case_id': ?caseId,
  'model': result.model,
  'prompt_version': result.promptVersion,
  'fallback_used': result.fallbackUsed,
  'output': {
    'case_type': result.caseType,
    'urgency': result.urgency,
    'overview_bn': result.overviewBn,
    'actions_bn': result.actionsBn,
    'disclaimer_bn': result.disclaimerBn,
    'checklist': [
      for (final item in result.checklist)
        {
          'template_id': item.templateId,
          'item_name_bn': item.itemNameBn,
          'importance': item.importance.name,
          'reason_bn': item.reasonBn,
        },
    ],
  },
};
