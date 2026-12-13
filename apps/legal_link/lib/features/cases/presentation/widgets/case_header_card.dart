import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';
import '../../domain/entities/case_detail.dart';
import '../notifiers/case_detail_notifier.dart';

/// Case overview card displaying case number, court, advocate VerifiedBadge,
/// offline Hive cache badge (S4-5), and checklist/hearing actions.
class CaseHeaderCard extends StatelessWidget {
  const CaseHeaderCard({
    super.key,
    required this.detail,
    required this.state,
    required this.isAdvocate,
    required this.onOpenChecklist,
    this.onLogHearing,
    this.onRequestUpdate,
    this.showOfflineToggle = false,
    this.onToggleOffline,
  });

  final CaseDetail detail;
  final CaseDetailState state;
  final bool isAdvocate;
  final VoidCallback onOpenChecklist;
  final VoidCallback? onLogHearing;
  final VoidCallback? onRequestUpdate;
  final bool showOfflineToggle;
  final ValueChanged<bool>? onToggleOffline;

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
          if (state.fromCache) ...[
            _buildCachedBadge(),
            const SizedBox(height: 12),
          ],
          _buildTitleSection(),
          const SizedBox(height: 12),
          _buildMetadataChips(),
          if (detail.advocateName != null) ...[
            const SizedBox(height: 14),
            _buildAdvocateRow(),
          ],
          if (showOfflineToggle && onToggleOffline != null) ...[
            const SizedBox(height: 14),
            _buildOfflineSwitch(),
          ],
          const SizedBox(height: 16),
          _buildActionButtons(),
        ],
      ),
    );
  }

  Widget _buildCachedBadge() {
    return Semantics(
      liveRegion: true,
      label: 'অফলাইন ক্যাশ করা তথ্য দেখানো হচ্ছে, Showing cached data',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.parchmentSunken,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.stone, width: 1.2),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 18,
              color: AppColors.oxfordSoft,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ক্যাশ করা তথ্য দেখানো হচ্ছে (Showing cached data)',
                style: AppTypography.caption(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.oxford,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          detail.displayTitle,
          style: AppTypography.displayHeading(fontSize: 22),
        ),
        if (detail.court != null && detail.court!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            detail.court!,
            style: AppTypography.banglaBody(
              fontSize: 16,
              color: AppColors.oxfordSoft,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMetadataChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _chip(detail.caseType.toUpperCase()),
        if (detail.district != null && detail.district!.isNotEmpty)
          _chip(detail.district!),
        _chip(detail.state.wireValue),
      ],
    );
  }

  Widget _chip(String label) {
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

  Widget _buildAdvocateRow() {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          detail.advocateName!,
          style: AppTypography.banglaBody(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (detail.advocateVerified)
          const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: VerifiedBadge(compact: true),
          ),
      ],
    );
  }

  Widget _buildOfflineSwitch() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.stone),
      ),
      child: Row(
        children: [
          const Icon(Icons.airplanemode_active_rounded, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'অফলাইন ক্যাশ পরীক্ষা (Airplane mode)',
              style: AppTypography.caption(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.oxford,
              ),
            ),
          ),
          Switch.adaptive(
            value: state.isOfflineMode,
            activeTrackColor: AppColors.brass,
            onChanged: onToggleOffline,
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isAdvocate && onLogHearing != null) ...[
          AppButton.primary(
            label: 'নতুন শুনানি যোগ করুন (Log Hearing)',
            icon: const Icon(Icons.add_circle_outline_rounded),
            isFullWidth: true,
            onPressed: onLogHearing,
          ),
          const SizedBox(height: 10),
        ],
        AppButton.secondary(
          label: 'নথির চেকলিস্ট দেখুন (Checklist)',
          icon: const Icon(Icons.fact_check_outlined),
          isFullWidth: true,
          onPressed: onOpenChecklist,
        ),
        if (!isAdvocate && onRequestUpdate != null) ...[
          const SizedBox(height: 8),
          AppButton.ribbon(
            label: state.updateRequested
                ? 'আপডেটের অনুরোধ পাঠানো হয়েছে'
                : 'আপডেট চান (Request update)',
            isLoading: state.isRequestingUpdate,
            onPressed: state.updateRequested ? null : onRequestUpdate,
          ),
        ],
      ],
    );
  }
}
