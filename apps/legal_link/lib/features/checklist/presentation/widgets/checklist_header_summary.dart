import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';
import '../notifiers/checklist_notifier.dart';

/// Header summary card showing case identifier, overall approval state,
/// progress counter, and optional demo role preview switch.
class ChecklistHeaderSummary extends StatelessWidget {
  const ChecklistHeaderSummary({
    super.key,
    required this.caseId,
    required this.state,
    required this.isAdvocateView,
    this.showRoleToggle = false,
    this.onRoleToggle,
    this.onApproveAll,
    this.onOpenTriage,
  });

  final String caseId;
  final ChecklistState state;
  final bool isAdvocateView;
  final bool showRoleToggle;
  final ValueChanged<bool>? onRoleToggle;
  final VoidCallback? onApproveAll;
  final VoidCallback? onOpenTriage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stone, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTopRow(),
          const SizedBox(height: 12),
          _buildProgressBadgeRow(),
          if (state.missingCriticalCount > 0) ...[
            const SizedBox(height: 12),
            _buildCriticalReminderChip(),
          ],
          if (showRoleToggle && onRoleToggle != null) ...[
            const SizedBox(height: 16),
            _buildRoleSwitchRow(),
          ],
          if (isAdvocateView &&
              state.suggestedCount > 0 &&
              onApproveAll != null)
            _buildApproveAllAction(),
          if (onOpenTriage != null) _buildTriageShortcut(),
        ],
      ),
    );
  }

  Widget _buildTopRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'নথির চেকলিস্ট (Checklist)',
                style: AppTypography.displayHeading(fontSize: 22),
              ),
              const SizedBox(height: 4),
              Text(
                'মামলা: $caseId',
                style: AppTypography.caption(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.brass,
                ),
              ),
            ],
          ),
        ),
        _buildCountPill(),
      ],
    );
  }

  Widget _buildCountPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.stone),
      ),
      child: Text(
        '${state.approvedCount}/${state.totalCount} অনুমোদিত',
        style: AppTypography.caption(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.brass,
        ),
      ),
    );
  }

  Widget _buildProgressBadgeRow() {
    if (state.totalCount == 0) {
      return const ChecklistStatusBadge.suggested(
        customLabel: 'প্রস্তাবিত — আপনার উকিল শীঘ্রই নিশ্চিত করবেন',
      );
    }
    if (state.allSuggestedApproved) {
      return const ChecklistStatusBadge.approved();
    }
    return const ChecklistStatusBadge.suggested(
      customLabel: 'প্রস্তাবিত — আপনার উকিল শীঘ্রই নিশ্চিত করবেন (Suggested)',
    );
  }

  Widget _buildCriticalReminderChip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.brass, width: 1.0),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_active_outlined,
            size: 18,
            color: AppColors.brass,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'পরবর্তী শুনানির আগে ${state.missingCriticalCount}টি অত্যন্ত প্রয়োজনীয় নথি এখনো বাকি আছে।',
              style: AppTypography.banglaBody(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.oxford,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSwitchRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.stone),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.swap_horiz_rounded,
            size: 18,
            color: AppColors.brass,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isAdvocateView
                  ? 'আইনজীবী অনুমোদন মোড (Advocate)'
                  : 'ক্লায়েন্ট ভিউ (Client)',
              style: AppTypography.uiBody(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch.adaptive(
            value: isAdvocateView,
            activeTrackColor: AppColors.brass,
            onChanged: onRoleToggle,
          ),
        ],
      ),
    );
  }

  Widget _buildApproveAllAction() {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AppButton.primary(
        label: 'সব প্রস্তাবনা অনুমোদন করুন (Approve all)',
        icon: const Icon(Icons.done_all_rounded),
        isFullWidth: true,
        onPressed: onApproveAll,
      ),
    );
  }

  Widget _buildTriageShortcut() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AppButton.secondary(
        label: 'প্রশ্নোত্তর ফর্ম থেকে তালিকা আপডেট (Triage Q&A)',
        icon: const Icon(Icons.quiz_outlined),
        isFullWidth: true,
        onPressed: onOpenTriage,
      ),
    );
  }
}
