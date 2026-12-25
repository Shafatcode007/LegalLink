import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';
import '../../../advocate_discovery/presentation/widgets/applicable_laws_section.dart';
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
        if (result.actionsBn.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildBulletCard(
            title: 'করণীয় পদক্ষেপ (Recommended Actions)',
            icon: Icons.checklist_rtl_rounded,
            items: result.actionsBn,
          ),
        ],
        const SizedBox(height: 16),
        _buildItemsList(),
        if (result.questionsToAskLawyerBn.isNotEmpty) ...[
          const SizedBox(height: 16),
          _buildBulletCard(
            title: 'আইনজীবীকে জিজ্ঞাসার প্রশ্ন (Questions for Lawyer)',
            icon: Icons.help_outline_rounded,
            items: result.questionsToAskLawyerBn,
          ),
        ],
        // PR #84: grounded statute citations (hidden entirely when the
        // legacy Worker response carries none).
        if (result.citations.isNotEmpty)
          ApplicableLawsList(laws: result.citations, topSpacing: 16),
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
          const SizedBox(height: 10),
          _buildOverviewMeta(),
        ],
      ),
    );
  }

  Widget _buildOverviewMeta() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildModeBadge(),
        const SizedBox(height: 8),
        Text(
          'ধরন: ${result.caseType} • জরুরিতা: ${result.urgency} • মোড: ${result.model}',
          style: AppTypography.caption(color: AppColors.oxfordSoft),
        ),
        if (result.fallbackReason != null &&
            result.fallbackReason!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'ফলব্যাক কারণ: ${result.fallbackReason}',
            style: AppTypography.caption(color: AppColors.oxfordSoft),
          ),
        ],
        if (result.flagged) ...[
          const SizedBox(height: 4),
          Text(
            'নিরাপত্তা যাচাইয়ের কারণে নিরাপদ টেমপ্লেট দেখানো হয়েছে।',
            style: AppTypography.caption(color: AppColors.burgundy),
          ),
        ],
      ],
    );
  }

  Widget _buildModeBadge() {
    final isLive = !result.fallbackUsed;
    final bg = isLive ? AppColors.parchmentElevated : AppColors.parchmentSunken;
    final fg = isLive ? AppColors.brass : AppColors.oxfordSoft;
    final label = isLive
        ? 'লাইভ AI (${result.model})'
        : 'টেমপ্লেট ফলব্যাক (${result.model})';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isLive ? AppColors.brass : AppColors.stone),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isLive ? Icons.bolt_rounded : Icons.inventory_2_outlined,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: AppTypography.caption(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBulletCard({
    required String title,
    required IconData icon,
    required List<String> items,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.stone),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.brass),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.displayHeading(fontSize: 17),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '• $item',
                style: AppTypography.banglaBody(
                  fontSize: 16,
                  color: AppColors.oxford,
                ),
              ),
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
