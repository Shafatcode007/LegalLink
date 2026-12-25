import 'package:flutter/material.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../../../advocate_discovery/presentation/widgets/case_type_labels.dart';
import '../../../advocate_discovery/presentation/widgets/request_status_chip.dart';
import 'dhaka_timestamp.dart';

/// One incoming request in the advocate inbox: safe non-PII preview only
/// (case number/type/district/court/description, client display name,
/// client message), icon+text status chip, Dhaka timestamps with Western
/// digits, and Accept / Reject / Open Case actions gated by [canAct].
class IncomingRequestCard extends StatelessWidget {
  const IncomingRequestCard({
    required this.request,
    required this.canAct,
    required this.isActing,
    required this.onAccept,
    required this.onReject,
    required this.onOpenCase,
    super.key,
  });

  final AdvocateRequest request;
  final bool canAct;
  final bool isActing;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final ValueChanged<String> onOpenCase;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(l10n),
            const SizedBox(height: 10),
            _location(l10n),
            if ((request.clientName ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              _row(l10n.clientLabel, request.clientName!),
            ],
            if ((request.caseDescription ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              _row(l10n.descriptionLabel, request.caseDescription!),
            ],
            if ((request.message ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              _row(l10n.requestMessageLabel, request.message!),
            ],
            if (request.rejectionReason != null &&
                request.rejectionReason!.isNotEmpty) ...[
              const SizedBox(height: 8),
              _row(l10n.rejectionReasonLabel, request.rejectionReason!),
            ],
            _timestamps(l10n),
            if (request.isPending) _pendingActions(l10n),
            if (request.isAccepted) _acceptedAction(l10n),
          ],
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n) {
    final title = (request.caseNumber ?? '').trim().isEmpty
        ? l10n.noCaseNumberLabel
        : request.caseNumber!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(title, style: AppTypography.displayHeading(fontSize: 18)),
        ),
        const SizedBox(width: 8),
        RequestStatusChip(status: request.status),
      ],
    );
  }

  Widget _location(AppLocalizations l10n) {
    final bits = <String>[
      if ((request.caseType ?? '').isNotEmpty)
        caseTypeLabel(request.caseType!, l10n),
      if ((request.caseDistrict ?? '').isNotEmpty) request.caseDistrict!,
      if ((request.caseCourt ?? '').isNotEmpty) request.caseCourt!,
    ];
    if (bits.isEmpty) return const SizedBox.shrink();
    return Text(
      bits.join(' · '),
      style: AppTypography.uiBody(fontSize: 14, color: AppColors.oxfordSoft),
    );
  }

  Widget _row(String label, String value) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 130,
        child: Text(
          label,
          style: AppTypography.caption(color: AppColors.oxfordMuted),
        ),
      ),
      Expanded(
        child: Text(
          value,
          style: AppTypography.banglaBody(fontSize: 16, height: 1.6),
        ),
      ),
    ],
  );

  Widget _timestamps(AppLocalizations l10n) {
    final created = formatDhakaTimestamp(request.createdAt);
    final responded = formatDhakaTimestamp(request.respondedAt);
    if (created.isEmpty) return const SizedBox.shrink();
    final parts = <String>[
      l10n.requestedOn(created),
      if (responded.isNotEmpty) l10n.respondedOn(responded),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        parts.join(' · '),
        style: AppTypography.caption(color: AppColors.oxfordMuted),
      ),
    );
  }

  Widget _pendingActions(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      children: [
        Expanded(
          child: AppButton.primary(
            label: l10n.acceptRequestAction,
            icon: const Icon(Icons.check_rounded),
            isLoading: isActing,
            onPressed: canAct ? onAccept : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton.secondary(
            label: l10n.rejectRequestAction,
            icon: const Icon(Icons.close_rounded),
            onPressed: canAct && !isActing ? onReject : null,
          ),
        ),
      ],
    ),
  );

  Widget _acceptedAction(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: AppButton.secondary(
      label: l10n.openCaseAction,
      icon: const Icon(Icons.folder_open_rounded),
      isFullWidth: true,
      onPressed: () => onOpenCase(request.caseId),
    ),
  );
}
