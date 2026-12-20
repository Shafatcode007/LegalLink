import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';
import '../../domain/entities/triage.dart';

/// Displays the stubbed AI Triage overview, disclaimer banner, and template
/// checklist items before handing off to the Case Checklist screen.
class TriageResultView extends StatelessWidget {
  const TriageResultView({
    super.key,
    required this.result,
    required this.onOpenChecklist,
    required this.onReset,
  });

  final TriageResult result;
  final VoidCallback onOpenChecklist;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AiDisclaimerBanner(canonicalDisclaimer: result.disclaimerBn),
        const SizedBox(height: 16),
        _buildOverviewCard(),
        const SizedBox(height: 16),
        _buildItemsList(),
        const SizedBox(height: 20),
        _buildActions(),
      ],
    );
  }

  Widget _buildOverviewCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.stone),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_outlined, color: AppColors.brass),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'প্রাথমিক পর্যালোচনা ও নথির প্রস্তাবনা',
                  style: AppTypography.displayHeading(fontSize: 18),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            result.overviewBn,
            style: AppTypography.banglaBody(
              fontSize: 16,
              color: AppColors.oxford,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'ধরন: ${result.caseType} • জরুরিতা: ${result.urgency} • মোড: ${result.model}',
            style: AppTypography.caption(color: AppColors.oxfordSoft),
          ),
        ],
      ),
    );
  }

  Widget _buildItemsList() {
    if (result.checklist.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.parchmentElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.stone),
        ),
        child: Text(
          'এই ধরনের জন্য এখনো কোনো টেমপ্লেট নথি যুক্ত হয়নি।',
          style: AppTypography.banglaBody(fontSize: 16),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in result.checklist) ...[
          _buildSuggestionCard(item),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildSuggestionCard(ChecklistSuggestion item) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stone),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.itemNameBn,
                  style: AppTypography.banglaBody(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _importanceChip(item.importance),
            ],
          ),
          if (item.reasonBn != null && item.reasonBn!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.reasonBn!,
              style: AppTypography.banglaBody(
                fontSize: 16,
                color: AppColors.oxfordSoft,
              ),
            ),
          ],
          const SizedBox(height: 10),
          const ChecklistStatusBadge.suggested(compact: true),
        ],
      ),
    );
  }

  Widget _importanceChip(Importance importance) {
    final label = switch (importance) {
      Importance.high => 'অত্যন্ত প্রয়োজনীয়',
      Importance.medium => 'প্রয়োজনীয়',
      Importance.low => 'বিকল্প',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: AppTypography.caption(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.brass,
        ),
      ),
    );
  }

  Widget _buildActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton.primary(
          label: 'মামলার চেকলিস্টে যান (Open Case Checklist)',
          icon: const Icon(Icons.fact_check_outlined),
          isFullWidth: true,
          onPressed: onOpenChecklist,
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          label: 'আবার শুরু করুন (Start over)',
          icon: const Icon(Icons.refresh_rounded),
          isFullWidth: true,
          onPressed: onReset,
        ),
      ],
    );
  }
}
