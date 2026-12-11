import 'package:flutter/material.dart';

import '../tokens/app_colors.dart';
import '../tokens/app_typography.dart';

/// Visual states for checklist items (Sprint 3 B1 & B2).
enum ChecklistBadgeKind { suggested, approved, rejected, uploaded, needsReview }

/// Renders the visual distinction between Suggested and Approved checklist items.
///
/// - Approved items use the Forest badge (#2F4A38) with check icon + text:
///   '✓ উকিল অনুমোদিত (Approved by your lawyer)'
/// - Suggested items use neutral Stone/Parchment styling so clients never
///   mistake an AI/template suggestion for lawyer-confirmed advice.
class ChecklistStatusBadge extends StatelessWidget {
  const ChecklistStatusBadge({
    super.key,
    required this.kind,
    this.customLabel,
    this.compact = false,
  });

  const ChecklistStatusBadge.suggested({
    super.key,
    this.customLabel,
    this.compact = false,
  }) : kind = ChecklistBadgeKind.suggested;

  const ChecklistStatusBadge.approved({
    super.key,
    this.customLabel,
    this.compact = false,
  }) : kind = ChecklistBadgeKind.approved;

  final ChecklistBadgeKind kind;
  final String? customLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final spec = _badgeSpec();
    return Semantics(
      label: spec.label,
      container: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: compact ? 4 : 6,
        ),
        decoration: BoxDecoration(
          color: spec.background,
          borderRadius: BorderRadius.circular(20),
          border: spec.border == null
              ? null
              : Border.all(color: spec.border!, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(spec.icon, size: compact ? 14 : 16, color: spec.foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                spec.label,
                style: AppTypography.badgeText(
                  fontSize: compact ? 12 : 13,
                  color: spec.foreground,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _BadgeVisual _badgeSpec() {
    switch (kind) {
      case ChecklistBadgeKind.approved:
        return _BadgeVisual(
          background: AppColors.verifiedForest,
          foreground: AppColors.white,
          icon: Icons.check_circle_rounded,
          label: customLabel ?? '✓ উকিল অনুমোদিত (Approved by your lawyer)',
        );
      case ChecklistBadgeKind.suggested:
        return _BadgeVisual(
          background: AppColors.parchmentSunken,
          foreground: AppColors.oxfordSoft,
          border: AppColors.stone,
          icon: Icons.schedule_rounded,
          label: customLabel ?? 'প্রস্তাবিত (Suggested)',
        );
      case ChecklistBadgeKind.rejected:
        return _BadgeVisual(
          background: AppColors.burgundyWash,
          foreground: AppColors.burgundy,
          border: AppColors.burgundy,
          icon: Icons.cancel_outlined,
          label: customLabel ?? 'প্রত্যাখ্যাত (Rejected)',
        );
      case ChecklistBadgeKind.uploaded:
        return _BadgeVisual(
          background: AppColors.brassWash,
          foreground: AppColors.brass,
          border: AppColors.brass,
          icon: Icons.cloud_done_outlined,
          label: customLabel ?? 'আপলোড সম্পন্ন (Uploaded)',
        );
      case ChecklistBadgeKind.needsReview:
        return _BadgeVisual(
          background: AppColors.brassWash,
          foreground: AppColors.oxford,
          border: AppColors.brass,
          icon: Icons.rate_review_outlined,
          label: customLabel ?? 'পর্যালোচনাধীন (Needs review)',
        );
    }
  }
}

class _BadgeVisual {
  const _BadgeVisual({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.label,
    this.border,
  });

  final Color background;
  final Color foreground;
  final Color? border;
  final IconData icon;
  final String label;
}
