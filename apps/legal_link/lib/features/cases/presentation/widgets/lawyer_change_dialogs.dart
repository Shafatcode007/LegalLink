import 'package:flutter/material.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/case_advocate_management.dart';

/// Result of the remove/change confirmation dialog.
class LawyerChangeOutcome {
  const LawyerChangeOutcome({required this.reason, required this.confirmed});

  final String? reason;
  final bool confirmed;
}

/// Blocked sheet: unpaid advocate fees must be cleared before removing or
/// changing the lawyer. No bypass — the CTA leads to the invoice route.
Future<void> showUnpaidFeesBlockSheet(
  BuildContext context, {
  required CaseAdvocateFeeStatus fee,
  required VoidCallback onViewInvoices,
}) {
  final l10n = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.parchmentElevated,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: _unpaidBlockContent(l10n, fee, sheetContext, onViewInvoices),
      ),
    ),
  );
}

Widget _unpaidBlockContent(
  AppLocalizations l10n,
  CaseAdvocateFeeStatus fee,
  BuildContext sheetContext,
  VoidCallback onViewInvoices,
) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Text(
      l10n.unpaidBlockTitle,
      style: AppTypography.displayHeading(fontSize: 18),
    ),
    const SizedBox(height: 12),
    Text(
      l10n.unpaidBlockBody(
        fee.unpaidInvoiceCount,
        fee.unpaidTotal.toStringAsFixed(2),
      ),
      style: AppTypography.uiBody(color: AppColors.oxfordSoft),
    ),
    const SizedBox(height: 20),
    AppButton.primary(
      label: l10n.viewInvoicesAction,
      icon: const Icon(Icons.receipt_long_outlined),
      isFullWidth: true,
      onPressed: () {
        Navigator.of(sheetContext).pop();
        onViewInvoices();
      },
    ),
    const SizedBox(height: 8),
    AppButton.secondary(
      label: l10n.cancelAction,
      isFullWidth: true,
      onPressed: () => Navigator.of(sheetContext).pop(),
    ),
  ],
);

/// Confirmation dialog with the exact fee-clearance line, a mandatory
/// acknowledgment checkbox and an optional ≤500-char reason. A [warning]
/// is shown first, above everything the user has to acknowledge.
Future<LawyerChangeOutcome?> showRemoveLawyerConfirmDialog(
  BuildContext context, {
  required CaseAdvocateFeeStatus fee,
  required bool isChangeIntent,
  String? warning,
}) {
  final l10n = AppLocalizations.of(context);
  final reasonController = TextEditingController();
  var acknowledged = false;
  return showDialog<LawyerChangeOutcome>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(
          isChangeIntent
              ? l10n.changeLawyerConfirmTitle
              : l10n.removeConfirmTitle,
        ),
        content: SingleChildScrollView(
          child: _confirmContent(
            l10n,
            fee,
            warning,
            reasonController,
            acknowledged,
            (value) => setDialogState(() => acknowledged = value),
          ),
        ),
        actions: _confirmActions(
          l10n,
          dialogContext,
          reasonController,
          acknowledged,
        ),
      ),
    ),
  );
}

Widget _confirmContent(
  AppLocalizations l10n,
  CaseAdvocateFeeStatus fee,
  String? warning,
  TextEditingController reasonController,
  bool acknowledged,
  ValueChanged<bool> onAckChanged,
) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    if (warning != null) ...[_warningBox(warning), const SizedBox(height: 12)],
    Text(
      fee.feeStatus == CaseFeeStatus.allPaid
          ? l10n.removeConfirmAllPaid(fee.paidTotal.toStringAsFixed(2))
          : l10n.removeConfirmNoInvoices,
      style: AppTypography.uiBody(fontSize: 14),
    ),
    const SizedBox(height: 12),
    CheckboxListTile(
      value: acknowledged,
      onChanged: (value) => onAckChanged(value ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: Text(
        l10n.removeAckLabel,
        style: AppTypography.uiBody(fontSize: 13),
      ),
    ),
    const SizedBox(height: 8),
    TextField(
      controller: reasonController,
      maxLength: 500,
      maxLines: 3,
      decoration: InputDecoration(
        labelText: l10n.removeReasonLabel,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    ),
  ],
);

Widget _warningBox(String warning) => Container(
  padding: const EdgeInsets.all(12),
  decoration: BoxDecoration(
    color: AppColors.burgundyWash,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Text(warning, style: AppTypography.uiBody(fontSize: 14)),
);

List<Widget> _confirmActions(
  AppLocalizations l10n,
  BuildContext dialogContext,
  TextEditingController reasonController,
  bool acknowledged,
) => [
  TextButton(
    onPressed: () => Navigator.of(dialogContext).pop(),
    child: Text(l10n.cancelAction),
  ),
  TextButton(
    onPressed: acknowledged
        ? () {
            final trimmed = reasonController.text.trim();
            Navigator.of(dialogContext).pop(
              LawyerChangeOutcome(
                reason: trimmed.isEmpty ? null : trimmed,
                confirmed: true,
              ),
            );
          }
        : null,
    child: Text(
      l10n.removeConfirmAction,
      style: const TextStyle(color: AppColors.brass),
    ),
  ),
];
