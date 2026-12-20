import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config.dart';
import '../../../../shared/shared.dart';
import '../../../checklist/domain/entities/checklist_item.dart';
import '../../../checklist/presentation/notifiers/checklist_notifier.dart';
import '../../domain/entities/triage.dart';
import '../notifiers/triage_notifier.dart';
import '../widgets/triage_result_view.dart';

/// Guided Bangla Triage Q&A screen for standalone and case-linked sessions.
class TriageFormScreen extends ConsumerStatefulWidget {
  const TriageFormScreen({super.key, this.caseId});

  final String? caseId;

  @override
  ConsumerState<TriageFormScreen> createState() => _TriageFormScreenState();
}

class _TriageFormScreenState extends ConsumerState<TriageFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _thanaController = TextEditingController();
  final _situationController = TextEditingController();

  static const _caseTypes = [
    ('bail', 'জামিন (Bail)'),
    ('criminal', 'ফৌজদারি (Criminal)'),
    ('family', 'পারিবারিক (Family)'),
    ('property', 'জমি ও সম্পত্তি (Property)'),
    ('labor', 'শ্রম (Labor)'),
    ('women_child', 'নারী ও শিশু (Women & Child)'),
  ];

  static const _arrestOptions = [
    ('yes', 'হ্যাঁ, আটক করা হয়েছে'),
    ('no', 'না, নোটিশ বা অভিযোগ'),
    ('unknown', 'নিশ্চিত নই'),
  ];

  static const _urgencyOptions = [
    ('critical', 'অতি জরুরি (Critical)'),
    ('high', 'জরুরি (High)'),
    ('medium', 'সাধারণ (Medium)'),
  ];

  static const _demoScenarios = [
    (
      'থানায় গ্রেপ্তার — জামিন',
      'bail',
      'yes',
      'high',
      'ধানমন্ডি থানা / ঢাকা সিএমএম আদালত',
      'রাতে সন্দেহভাজন হিসেবে আটক করা হয়েছে। জরুরি জামিনের আবেদন করতে হবে।',
    ),
    (
      'পারিবারিক ভরণপোষণ',
      'family',
      'no',
      'medium',
      'ঢাকা পারিবারিক আদালত',
      'পারিবারিক আদালতে কাবিননামা ও ভরণপোষণের আবেদন করতে চাই।',
    ),
    (
      'জমির দলিল বিরোধ',
      'property',
      'no',
      'medium',
      'ঢাকা জেলা জজ আদালত',
      'পৈতৃক জমির খতিয়ান ও সীমানা নিয়ে বিরোধ চলছে।',
    ),
  ];

  void _applyScenario(
    TriageNotifier notifier,
    (String, String, String, String, String, String) scenario,
  ) {
    notifier.setCaseType(scenario.$2);
    notifier.setArrestStatus(scenario.$3);
    notifier.setUrgency(scenario.$4);
    _thanaController.text = scenario.$5;
    _situationController.text = scenario.$6;
    notifier.setThanaOrCourt(scenario.$5);
    notifier.setSituationBn(scenario.$6);
  }

  @override
  void dispose() {
    _thanaController.dispose();
    _situationController.dispose();
    super.dispose();
  }

  Future<void> _submit(TriageNotifier notifier) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    notifier.setThanaOrCourt(_thanaController.text);
    notifier.setSituationBn(_situationController.text);
    await notifier.submit(caseId: widget.caseId);
    if (!mounted) return;
    final error = ref.read(triageProvider).errorMessage;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _openChecklist(TriageResult result) async {
    if (AppConfig.useSupabaseAuth) {
      final id = widget.caseId;
      context.push(
        id == null
            ? '/checklist'
            : '/cases/${Uri.encodeComponent(id)}/checklist',
      );
      return;
    }
    final targetCaseId = widget.caseId ?? 'CASE-2026-DHAKA-001';
    final mapped = _mapSuggestionsToItems(targetCaseId, result.checklist);
    await ref
        .read(checklistProvider.notifier)
        .seedFromSuggestions(caseId: targetCaseId, items: mapped);
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/cases/${Uri.encodeComponent(targetCaseId)}/checklist');
    }
  }

  List<ChecklistItem> _mapSuggestionsToItems(
    String caseId,
    List<ChecklistSuggestion> suggestions,
  ) {
    return [
      for (var i = 0; i < suggestions.length; i++)
        ChecklistItem(
          id: '$caseId-stub-${i + 1}',
          caseId: caseId,
          templateId: suggestions[i].templateId,
          itemNameBn: suggestions[i].itemNameBn,
          importance: ChecklistImportance.fromWire(
            suggestions[i].importance.name,
          ),
          status: ChecklistItemState.suggestedPendingAdvocate,
          aiReasonBn: suggestions[i].reasonBn,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(triageProvider);
    final notifier = ref.read(triageProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.parchment,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 840;
            return isWide
                ? _buildWideLayout(state, notifier)
                : _buildMobileLayout(state, notifier);
          },
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.parchment,
      surfaceTintColor: Colors.transparent,
      title: Text(
        'প্রাথমিক আইনি প্রশ্নোত্তর (Triage)',
        style: AppTypography.displayHeading(fontSize: 20),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: AppColors.stone, height: 1),
      ),
    );
  }

  Widget _buildMobileLayout(TriageFormState state, TriageNotifier notifier) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildFormCard(state, notifier),
              if (state.isSubmitting) ...[
                const SizedBox(height: 20),
                const Center(
                  child: GavelBreathingRingLoader(
                    message: 'বিশ্লেষণ করা হচ্ছে… (Thinking…)',
                  ),
                ),
              ],
              if (state.result != null && !state.isSubmitting) ...[
                const SizedBox(height: 24),
                _buildResultPanel(state, notifier),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideLayout(TriageFormState state, TriageNotifier notifier) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: _buildFormCard(state, notifier)),
              const SizedBox(width: 28),
              Expanded(flex: 5, child: _buildWideRightColumn(state, notifier)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideRightColumn(TriageFormState state, TriageNotifier notifier) {
    if (state.isSubmitting) {
      return const Padding(
        padding: EdgeInsets.only(top: 48),
        child: Center(
          child: GavelBreathingRingLoader(
            message: 'বিশ্লেষণ করা হচ্ছে… (Thinking…)',
          ),
        ),
      );
    }
    if (state.result != null) {
      return _buildResultPanel(state, notifier);
    }
    return const AiDisclaimerBanner();
  }

  Widget _buildResultPanel(TriageFormState state, TriageNotifier notifier) {
    return TriageResultView(
      result: state.result!,
      onOpenChecklist: () => _openChecklist(state.result!),
      onReset: () {
        _thanaController.clear();
        _situationController.clear();
        notifier.reset();
      },
    );
  }

  Widget _buildFormCard(TriageFormState state, TriageNotifier notifier) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stone, width: 1.2),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildIntroHeader(),
            const SizedBox(height: 12),
            _buildGatewayHealthRow(state, notifier),
            const SizedBox(height: 14),
            _buildDemoScenarioChips(notifier),
            const SizedBox(height: 18),
            _buildCaseTypeSelector(state, notifier),
            const SizedBox(height: 18),
            _buildArrestSelector(state, notifier),
            const SizedBox(height: 18),
            _buildThanaField(),
            const SizedBox(height: 18),
            _buildSituationField(),
            const SizedBox(height: 18),
            _buildUrgencySelector(state, notifier),
            if (state.errorMessage != null) ...[
              const SizedBox(height: 16),
              _buildErrorBanner(state.errorMessage!),
            ],
            const SizedBox(height: 22),
            AppButton.primary(
              label: 'নথির প্রাথমিক তালিকা দেখুন (Submit Q&A)',
              icon: const Icon(Icons.fact_check_outlined),
              isLoading: state.isSubmitting,
              isFullWidth: true,
              onPressed: state.isSubmitting ? null : () => _submit(notifier),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntroHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'কয়েকটি সহজ প্রশ্নের উত্তর দিন',
          style: AppTypography.displayHeading(fontSize: 20),
        ),
        const SizedBox(height: 4),
        Text(
          'আপনার পরিস্থিতির ভিত্তিতে প্রয়োজনীয় কাগজপত্রের প্রাথমিক তালিকা তৈরি করা হবে।',
          style: AppTypography.banglaBody(
            fontSize: 16,
            color: AppColors.oxfordSoft,
          ),
        ),
      ],
    );
  }

  Widget _buildGatewayHealthRow(
    TriageFormState state,
    TriageNotifier notifier,
  ) {
    final health = state.health;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        MinTapTarget(
          minHeight: 48,
          minWidth: 48,
          child: OutlinedButton.icon(
            onPressed: state.isCheckingHealth
                ? null
                : notifier.checkGatewayHealth,
            icon: const Icon(Icons.health_and_safety_outlined, size: 18),
            label: Text(
              state.isCheckingHealth
                  ? 'যাচাই হচ্ছে...'
                  : 'AI Gateway স্থিতি যাচাই',
              style: AppTypography.caption(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.oxford,
              ),
            ),
          ),
        ),
        if (health != null) _buildHealthPill(health),
      ],
    );
  }

  Widget _buildHealthPill(AiHealthStatus health) {
    final ok = health.reachable;
    final label = !ok
        ? 'Gateway সংযোগ ব্যর্থ'
        : health.hasApiKey
        ? 'সংযুক্ত (${health.provider} • API Key সক্রিয়)'
        : 'সংযুক্ত (${health.provider})';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ok ? AppColors.brassWash : AppColors.burgundyWash,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ok ? AppColors.brass : AppColors.burgundy),
      ),
      child: Text(
        label,
        style: AppTypography.caption(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: ok ? AppColors.brass : AppColors.burgundy,
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.burgundyWash,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.burgundy),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, color: AppColors.burgundy),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: AppTypography.banglaBody(
                  fontSize: 16,
                  color: AppColors.burgundy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDemoScenarioChips(TriageNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'দ্রুত উদাহরণ (Quick scenarios):',
          style: AppTypography.caption(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.brass,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final scenario in _demoScenarios)
              ActionChip(
                avatar: const Icon(
                  Icons.bolt_rounded,
                  size: 16,
                  color: AppColors.brass,
                ),
                label: Text(
                  scenario.$1,
                  style: AppTypography.caption(
                    fontSize: 12,
                    color: AppColors.oxford,
                  ),
                ),
                backgroundColor: AppColors.brassWash,
                side: const BorderSide(color: AppColors.stone),
                onPressed: () => _applyScenario(notifier, scenario),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCaseTypeSelector(
    TriageFormState state,
    TriageNotifier notifier,
  ) {
    return _buildChipQuestion(
      question: '1. আপনার বিষয়টি কোন ধরনের?',
      options: _caseTypes,
      selectedValue: state.caseType,
      onSelected: notifier.setCaseType,
    );
  }

  Widget _buildArrestSelector(TriageFormState state, TriageNotifier notifier) {
    return _buildChipQuestion(
      question: '2. কাউকে কি গ্রেপ্তার বা আটক করা হয়েছে?',
      options: _arrestOptions,
      selectedValue: state.arrestStatus,
      onSelected: notifier.setArrestStatus,
    );
  }

  Widget _buildUrgencySelector(TriageFormState state, TriageNotifier notifier) {
    return _buildChipQuestion(
      question: '5. পরিস্থিতি কতটা জরুরি?',
      options: _urgencyOptions,
      selectedValue: state.urgency,
      onSelected: notifier.setUrgency,
    );
  }

  Widget _buildChipQuestion({
    required String question,
    required List<(String, String)> options,
    required String selectedValue,
    required ValueChanged<String> onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          question,
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              _SelectableOptionChip(
                label: option.$2,
                selected: selectedValue == option.$1,
                onTap: () => onSelected(option.$1),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildThanaField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '3. থানা বা আদালতের নাম (ঐচ্ছিক)',
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _thanaController,
          style: AppTypography.banglaBody(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'যেমন: ধানমন্ডি থানা / ঢাকা সিএমএম আদালত',
            filled: true,
            fillColor: AppColors.parchment,
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildSituationField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '4. ঘটনার সংক্ষিপ্ত বিবরণ লিখুন *',
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _situationController,
          minLines: 3,
          maxLines: 5,
          style: AppTypography.banglaBody(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'কী ঘটেছে তা সংক্ষেপে বাংলায় লিখুন...',
            filled: true,
            fillColor: AppColors.parchment,
            border: OutlineInputBorder(),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'অনুগ্রহ করে ঘটনার সংক্ষিপ্ত বিবরণ লিখুন।';
            }
            return null;
          },
        ),
      ],
    );
  }
}

class _SelectableOptionChip extends StatelessWidget {
  const _SelectableOptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MinTapTarget(
      minHeight: 48,
      minWidth: 48,
      child: ChoiceChip(
        label: Text(
          label,
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.brass : AppColors.oxford,
          ),
        ),
        selected: selected,
        selectedColor: AppColors.brassWash,
        backgroundColor: AppColors.parchment,
        side: BorderSide(
          color: selected ? AppColors.brass : AppColors.stone,
          width: selected ? 1.5 : 1.0,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}
