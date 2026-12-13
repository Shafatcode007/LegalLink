import 'package:flutter/material.dart';

import '../../../../shared/shared.dart';
import '../../domain/entities/checklist_item.dart';

/// Individual checklist item row rendering the Suggested vs Approved distinction
/// and role-appropriate actions (Advocate approve/reject, Client upload).
class ChecklistItemTile extends StatelessWidget {
  const ChecklistItemTile({
    super.key,
    required this.item,
    required this.isAdvocateView,
    this.isBusy = false,
    this.onApprove,
    this.onReject,
    this.onUpload,
  });

  final ChecklistItem item;
  final bool isAdvocateView;
  final bool isBusy;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onUpload;

  bool get _isApprovedVisual =>
      item.status.isApproved || item.status == ChecklistItemState.uploaded;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _isApprovedVisual
            ? AppColors.parchmentElevated
            : AppColors.parchment,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _isApprovedVisual ? AppColors.verifiedForest : AppColors.stone,
          width: _isApprovedVisual ? 1.5 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTitleRow(),
          if (isBusy && !isAdvocateView) ...[
            const SizedBox(height: 8),
            _buildUploadProgress(),
          ],
          if (item.aiReasonBn != null && item.aiReasonBn!.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildReasonText(),
          ],
          if (item.rejectReason != null && item.rejectReason!.isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildRejectReason(),
          ],
          const SizedBox(height: 12),
          _buildBottomRow(),
        ],
      ),
    );
  }

  Widget _buildTitleRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLeadingStateIcon(),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            item.itemNameBn,
            style: AppTypography.banglaBody(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.oxford,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLeadingStateIcon() {
    final bool done = item.status == ChecklistItemState.uploaded;
    return MinTapTarget(
      minHeight: 48,
      minWidth: 48,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: done
              ? AppColors.brass
              : _isApprovedVisual
              ? AppColors.verifiedForest.withValues(alpha: 0.12)
              : AppColors.parchmentSunken,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: done
                ? AppColors.brass
                : _isApprovedVisual
                ? AppColors.verifiedForest
                : AppColors.stone,
            width: 1.5,
          ),
        ),
        child: Icon(
          done
              ? Icons.check_rounded
              : _isApprovedVisual
              ? Icons.verified_outlined
              : Icons.description_outlined,
          size: 18,
          color: done
              ? AppColors.white
              : _isApprovedVisual
              ? AppColors.verifiedForest
              : AppColors.oxfordSoft,
        ),
      ),
    );
  }

  Widget _buildUploadProgress() {
    return Padding(
      padding: const EdgeInsets.only(left: 44),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LinearProgressIndicator(
            minHeight: 2,
            color: AppColors.brass,
            backgroundColor: AppColors.parchmentSunken,
          ),
          const SizedBox(height: 4),
          Text(
            'আপলোড হচ্ছে — শুধু এই ডিভাইসে দেখা যাচ্ছে',
            style: AppTypography.caption(color: AppColors.brass),
          ),
        ],
      ),
    );
  }

  Widget _buildReasonText() {
    return Padding(
      padding: const EdgeInsets.only(left: 44),
      child: Text(
        item.aiReasonBn!,
        style: AppTypography.banglaBody(
          fontSize: 16,
          color: AppColors.oxfordSoft,
        ),
      ),
    );
  }

  Widget _buildRejectReason() {
    return Padding(
      padding: const EdgeInsets.only(left: 44),
      child: Text(
        'কারণ: ${item.rejectReason}',
        style: AppTypography.banglaBody(
          fontSize: 16,
          color: AppColors.burgundy,
        ),
      ),
    );
  }

  Widget _buildBottomRow() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        ChecklistStatusBadge(kind: _badgeKind()),
        if (isAdvocateView && item.status.isSuggested) _buildAdvocateActions(),
        if (!isAdvocateView && item.status.isApproved && onUpload != null)
          AppButton.secondary(
            label: 'আপলোড (Upload)',
            icon: const Icon(Icons.upload_file_rounded),
            isLoading: isBusy,
            onPressed: isBusy ? null : onUpload,
          ),
      ],
    );
  }

  Widget _buildAdvocateActions() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (onReject != null)
          AppButton.secondary(
            label: 'প্রত্যাখ্যান (Reject)',
            isLoading: false,
            onPressed: isBusy ? null : onReject,
          ),
        AppButton.primary(
          label: 'অনুমোদন করুন (Approve)',
          icon: const Icon(Icons.check_rounded),
          isLoading: isBusy,
          onPressed: isBusy ? null : onApprove,
        ),
      ],
    );
  }

  ChecklistBadgeKind _badgeKind() {
    switch (item.status) {
      case ChecklistItemState.suggestedPendingAdvocate:
        return ChecklistBadgeKind.suggested;
      case ChecklistItemState.approved:
        return ChecklistBadgeKind.approved;
      case ChecklistItemState.rejected:
        return ChecklistBadgeKind.rejected;
      case ChecklistItemState.uploaded:
        return ChecklistBadgeKind.uploaded;
      case ChecklistItemState.needsReview:
        return ChecklistBadgeKind.needsReview;
    }
  }
}
