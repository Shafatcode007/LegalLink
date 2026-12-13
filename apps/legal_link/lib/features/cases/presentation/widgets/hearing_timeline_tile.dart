import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';
import '../../domain/entities/case_detail.dart';

/// Vertical timeline node rendering completed, adjourned, upcoming, and draft
/// hearing states per `docs/ui_ux.md` §3.5 & §1.5 accessibility contract.
class HearingTimelineTile extends StatelessWidget {
  const HearingTimelineTile({
    super.key,
    required this.entry,
    required this.isLast,
    this.now,
  });

  final HearingEntry entry;
  final bool isLast;
  final DateTime? now;

  static const _bnMonths = [
    'জানু',
    'ফেব্রু',
    'মার্চ',
    'এপ্রিল',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টে',
    'অক্টো',
    'নভে',
    'ডিসে',
  ];

  String _formatDate(DateTime date) =>
      '${date.day} ${_bnMonths[date.month - 1]} ${date.year}';

  @override
  Widget build(BuildContext context) {
    final status = entry.displayState(now ?? DateTime.now());
    final dateText = _formatDate(entry.hearingDate);
    final statusLabel = _statusLabel(status);
    final title = _titleForStatus(status);

    return Semantics(
      container: true,
      label: '$dateText, $title, $statusLabel',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildRail(status),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: _buildCard(status, dateText, title, statusLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRail(HearingDisplayState status) {
    final isUpcoming = status == HearingDisplayState.upcoming;
    return SizedBox(
      width: 24,
      child: Column(
        children: [
          Container(
            width: isUpcoming ? 18 : 14,
            height: isUpcoming ? 18 : 14,
            decoration: BoxDecoration(
              color: isUpcoming ? AppColors.oxford : AppColors.stone,
              shape: BoxShape.circle,
              border: isUpcoming
                  ? Border.all(color: AppColors.brass, width: 3)
                  : null,
            ),
          ),
          if (!isLast)
            Expanded(child: Container(width: 2, color: AppColors.stone)),
        ],
      ),
    );
  }

  Widget _buildCard(
    HearingDisplayState status,
    String dateText,
    String title,
    String statusLabel,
  ) {
    final isUpcoming = status == HearingDisplayState.upcoming;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isUpcoming ? AppColors.parchmentElevated : AppColors.parchment,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isUpcoming ? AppColors.brass : AppColors.stone,
          width: isUpcoming ? 1.5 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDateAndChips(status, dateText, statusLabel),
          const SizedBox(height: 8),
          Text(
            title,
            style: AppTypography.banglaBody(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.oxford,
            ),
          ),
          if (entry.outcomeNotes != null && entry.outcomeNotes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              entry.outcomeNotes!,
              style: AppTypography.banglaBody(
                fontSize: 16,
                color: AppColors.oxfordSoft,
              ),
            ),
          ],
          if (entry.nextHearingDate != null) ...[
            const SizedBox(height: 10),
            _buildNextDateStrip(_formatDate(entry.nextHearingDate!)),
          ],
        ],
      ),
    );
  }

  Widget _buildDateAndChips(
    HearingDisplayState status,
    String dateText,
    String statusLabel,
  ) {
    final isAdjourned = status == HearingDisplayState.adjourned;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          dateText,
          style:
              AppTypography.caption(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: status == HearingDisplayState.upcoming
                    ? AppColors.oxford
                    : AppColors.oxfordMuted,
              ).copyWith(
                decoration: isAdjourned ? TextDecoration.lineThrough : null,
              ),
        ),
        _statusChip(status, statusLabel),
        if (entry.isAmended) _amendedChip(),
      ],
    );
  }

  Widget _statusChip(HearingDisplayState status, String label) {
    final isUpcoming = status == HearingDisplayState.upcoming;
    final isDraft = status == HearingDisplayState.draft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: isUpcoming
            ? AppColors.oxford
            : isDraft
            ? AppColors.brassWash
            : AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isUpcoming ? AppColors.oxford : AppColors.stone,
        ),
      ),
      child: Text(
        label,
        style: AppTypography.caption(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isUpcoming ? AppColors.parchment : AppColors.oxfordSoft,
        ),
      ),
    );
  }

  Widget _amendedChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        'সংশোধিত (Amended)',
        style: AppTypography.caption(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.brass,
        ),
      ),
    );
  }

  Widget _buildNextDateStrip(String nextDateText) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'পরবর্তী শুনানি (Next hearing): $nextDateText',
        style: AppTypography.caption(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.brass,
        ),
      ),
    );
  }

  String _statusLabel(HearingDisplayState status) {
    return switch (status) {
      HearingDisplayState.completed => '○ সম্পন্ন (Done)',
      HearingDisplayState.adjourned => '↻ স্থগিত (Adjourned)',
      HearingDisplayState.upcoming => '◆ পরবর্তী (Next)',
      HearingDisplayState.draft => 'খসড়া (Draft)',
    };
  }

  String _titleForStatus(HearingDisplayState status) {
    return switch (status) {
      HearingDisplayState.completed => 'শুনানি সম্পন্ন (Hearing completed)',
      HearingDisplayState.adjourned => 'শুনানি স্থগিত (Hearing adjourned)',
      HearingDisplayState.upcoming => 'আসন্ন শুনানি (Upcoming hearing)',
      HearingDisplayState.draft => 'অপ্রকাশিত নোট (Advocate draft)',
    };
  }
}
