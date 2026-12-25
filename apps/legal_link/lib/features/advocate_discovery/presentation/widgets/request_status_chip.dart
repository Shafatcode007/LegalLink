import 'package:flutter/material.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/advocate_request.dart';

/// Shared request status chip — icon + text, never color alone
/// (ui_ux.md §1.4.5 / WCAG 1.4.1). Used by the client "My Advocate
/// Requests" strip and the advocate Incoming Requests inbox.
class RequestStatusChip extends StatelessWidget {
  const RequestStatusChip({required this.status, super.key});

  final AdvocateRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, label, color) = _chipVisual(status, l10n);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.stone),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTypography.badgeText(fontSize: 12, color: color),
          ),
        ],
      ),
    );
  }
}

(IconData, String, Color) _chipVisual(
  AdvocateRequestStatus status,
  AppLocalizations l10n,
) => switch (status) {
  AdvocateRequestStatus.pending => (
    Icons.hourglass_top_rounded,
    l10n.statusPending,
    AppColors.brass,
  ),
  AdvocateRequestStatus.accepted => (
    Icons.check_circle_outline,
    l10n.statusAccepted,
    AppColors.oxford,
  ),
  AdvocateRequestStatus.rejected => (
    Icons.cancel_outlined,
    l10n.statusRejected,
    AppColors.oxfordMuted,
  ),
  AdvocateRequestStatus.cancelled => (
    Icons.remove_circle_outline,
    l10n.statusCancelled,
    AppColors.oxfordMuted,
  ),
  AdvocateRequestStatus.expired => (
    Icons.schedule_outlined,
    l10n.statusExpired,
    AppColors.stoneText,
  ),
};
