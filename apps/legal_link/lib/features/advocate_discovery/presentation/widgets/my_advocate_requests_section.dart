import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/advocate_request.dart';
import '../providers/advocate_discovery_providers.dart';
import 'case_type_labels.dart';

/// "আমার আইনজীবী অনুরোধ (My Advocate Requests)" strip for the client
/// dashboard: status chips (icon + text, never color alone), cancel with
/// confirm dialog on pending, and Choose Another Advocate on
/// rejected/cancelled (pre-filtered by the case's type/district/court).
class MyAdvocateRequestsSection extends ConsumerWidget {
  const MyAdvocateRequestsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final requests = ref.watch(clientAdvocateRequestsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.myAdvocateRequestsTitle,
          style: AppTypography.displayHeading(fontSize: 20),
        ),
        const SizedBox(height: 12),
        requests.when(
          loading: () =>
              const LegalSkeletonLoader(width: double.infinity, height: 88),
          error: (e, _) => _retry(context, ref, l10n),
          data: (list) =>
              list.isEmpty ? _empty(l10n) : _list(context, ref, list),
        ),
      ],
    );
  }

  Widget _empty(AppLocalizations l10n) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Icon(Icons.gavel_rounded, size: 44, color: AppColors.stoneText),
          const SizedBox(height: 10),
          Text(l10n.noRequestsYet, style: AppTypography.uiBody()),
          const SizedBox(height: 4),
          Text(
            l10n.noRequestsBody,
            style: AppTypography.caption(color: AppColors.oxfordMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );

  Widget _retry(BuildContext context, WidgetRef ref, AppLocalizations l10n) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            // Not an AppButton: the client home keeps exactly one
            // AppButton (sign-out) for existing widget-test contracts.
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l10n.loadFailedRetry),
            onPressed: () => ref.invalidate(clientAdvocateRequestsProvider),
          ),
        ),
      );

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    List<AdvocateRequest> requests,
  ) => Column(
    children: [for (final request in requests) _RequestTile(request: request)],
  );
}

class _RequestTile extends ConsumerWidget {
  const _RequestTile({required this.request});

  final AdvocateRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: _title(l10n)),
                _StatusChip(status: request.status),
              ],
            ),
            const SizedBox(height: 8),
            _meta(l10n),
            if (request.isPending || request.allowsReRequest) ...[
              const SizedBox(height: 12),
              _actions(context, ref, l10n),
            ],
          ],
        ),
      ),
    );
  }

  Widget _title(AppLocalizations l10n) {
    final caseLabel = (request.caseNumber ?? '').trim().isNotEmpty
        ? request.caseNumber!
        : (request.caseType == null
              ? l10n.noCaseNumberLabel
              : caseTypeLabel(request.caseType!, l10n));
    return Text(
      '${l10n.caseLabel}: $caseLabel',
      style: AppTypography.uiBody(fontWeight: FontWeight.w600),
    );
  }

  Widget _meta(AppLocalizations l10n) {
    final advocate = request.advocateName ?? l10n.advocateFallbackName;
    final bits = <String>[
      '${l10n.advocateLabel}: $advocate',
      if (request.caseType != null && (request.caseNumber ?? '').isNotEmpty)
        caseTypeLabel(request.caseType!, l10n),
    ];
    return Text(
      bits.join(' · '),
      style: AppTypography.caption(color: AppColors.oxfordMuted),
    );
  }

  Widget _actions(BuildContext context, WidgetRef ref, AppLocalizations l10n) {
    return Row(
      children: [
        if (request.isPending)
          Expanded(
            child: AppButton.secondary(
              label: l10n.cancelRequestAction,
              icon: const Icon(Icons.cancel_outlined),
              onPressed: () => _confirmCancel(context, ref, l10n),
            ),
          ),
        if (request.allowsReRequest)
          Expanded(
            child: AppButton.primary(
              label: l10n.chooseAnotherAdvocateAction,
              icon: const Icon(Icons.person_search_rounded),
              onPressed: () => _reRequest(context),
            ),
          ),
      ],
    );
  }

  void _reRequest(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final query = request.reRequestQuery;
    router.push(query.isEmpty ? '/advocates' : '/advocates?$query');
  }

  Future<void> _confirmCancel(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.cancelRequestConfirmTitle),
        content: Text(l10n.cancelRequestConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.keepRequestAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.cancelConfirmAction,
              style: const TextStyle(color: AppColors.burgundy),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(cancelAdvocateRequestProvider)(request.id);
    } catch (_) {
      // The realtime stream will reconcile; the tile stays as-is on failure.
    }
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final AdvocateRequestStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, label, color) = switch (status) {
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.parchmentSunken,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.stone),
      ),
      child: _content(icon, label, color),
    );
  }

  Widget _content(IconData icon, String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 5),
      Text(label, style: AppTypography.badgeText(fontSize: 12, color: color)),
    ],
  );
}
