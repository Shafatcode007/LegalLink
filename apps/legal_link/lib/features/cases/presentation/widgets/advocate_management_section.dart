import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../advocate_discovery/domain/entities/advocate_search_filter.dart';
import '../../../advocate_discovery/domain/repositories/advocate_discovery_repository.dart';
import '../../../advocate_discovery/presentation/providers/advocate_discovery_providers.dart';
import '../../../advocate_discovery/presentation/widgets/unassigned_case_card.dart';
import '../../domain/entities/case_advocate_management.dart';
import '../../domain/entities/case_detail.dart';
import '../notifiers/case_detail_notifier.dart';
import '../providers/case_management_providers.dart';
import '../screens/billing.dart';
import 'lawyer_change_dialogs.dart';

/// Client-only "Advocate Management" section on the case detail screen:
/// fee clearance badge + Change/Remove Lawyer (assigned) or Find/Assign
/// Lawyer + handover history strip (unassigned). Every gate action
/// re-fetches the fee status live — never a stale cache.
class AdvocateManagementSection extends ConsumerStatefulWidget {
  const AdvocateManagementSection({required this.detail, super.key});

  final CaseDetail detail;

  @override
  ConsumerState<AdvocateManagementSection> createState() =>
      _AdvocateManagementSectionState();
}

class _AdvocateManagementSectionState
    extends ConsumerState<AdvocateManagementSection> {
  bool _busy = false;
  String? _error;

  String get _caseId => widget.detail.id;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final feeAsync = ref.watch(caseFeeStatusProvider(_caseId));
    final terminal =
        widget.detail.state == CaseLifecycleState.closed ||
        widget.detail.state == CaseLifecycleState.archived;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.advocateManagementTitle,
              style: AppTypography.displayHeading(fontSize: 17),
            ),
            const SizedBox(height: 12),
            feeAsync.when(
              loading: () => terminal
                  ? _terminalBody(l10n, null)
                  : Text(
                      l10n.feeClearanceLoading,
                      style: AppTypography.caption(
                        color: AppColors.oxfordMuted,
                      ),
                    ),
              error: (e, _) =>
                  terminal ? _terminalBody(l10n, null) : _errorRow(l10n, e),
              data: (fee) {
                if (terminal || fee.blockingReason == 'case_not_open') {
                  return _terminalBody(l10n, fee);
                }
                return fee.hasAdvocate
                    ? _assignedBody(context, l10n, fee)
                    : _unassignedBody(context, l10n);
              },
            ),
            if (_error != null) _errorBanner(l10n),
          ],
        ),
      ),
    );
  }

  /// Read-only view for closed/archived cases (or when the server reports
  /// `case_not_open`): a localized note replaces every Change/Remove/Find
  /// CTA. Download/Share, hearing history and bills live outside this
  /// section and stay accessible.
  Widget _terminalBody(AppLocalizations l10n, CaseAdvocateFeeStatus? fee) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.brassWash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.lock_outline,
                  color: AppColors.brass,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.lawyerAssignmentLockedNote,
                    style: AppTypography.uiBody(fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          if (fee != null && fee.hasAdvocate) ...[
            const SizedBox(height: 12),
            _feeBadge(l10n, fee),
          ],
        ],
      );

  Widget _assignedBody(
    BuildContext context,
    AppLocalizations l10n,
    CaseAdvocateFeeStatus fee,
  ) {
    final name = (fee.advocateDisplayName ?? '').trim().isEmpty
        ? '—'
        : fee.advocateDisplayName!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.person_outline, color: AppColors.brass),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.currentAdvocateLabel}: $name',
                    style: AppTypography.uiBody(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  _feeBadge(l10n, fee),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(l10n.caseOneAdvocateNote),
        const SizedBox(height: 16),
        _actionButtons(l10n),
      ],
    );
  }

  Widget _actionButtons(AppLocalizations l10n) => Wrap(
    spacing: 12,
    runSpacing: 12,
    children: [
      SizedBox(
        width: 220,
        child: AppButton.secondary(
          label: l10n.changeLawyerAction,
          icon: const Icon(Icons.swap_horiz_rounded),
          isFullWidth: true,
          isLoading: _busy,
          onPressed: _busy ? null : () => _gateAndConfirm('change_initiated'),
        ),
      ),
      SizedBox(
        width: 220,
        child: AppButton.secondary(
          label: l10n.removeLawyerAction,
          icon: const Icon(Icons.person_remove_outlined),
          isFullWidth: true,
          isLoading: _busy,
          onPressed: _busy ? null : () => _gateAndConfirm('removed'),
        ),
      ),
    ],
  );

  Widget _unassignedBody(BuildContext context, AppLocalizations l10n) {
    final historyAsync = ref.watch(caseAdvocateHistoryProvider(_caseId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton.primary(
          label: l10n.findAssignLawyerAction,
          icon: const Icon(Icons.person_search_rounded),
          isFullWidth: true,
          onPressed: () => _openDirectory(context),
        ),
        historyAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (history) => history.isEmpty
              ? const SizedBox.shrink()
              : _historyStrip(l10n, history),
        ),
      ],
    );
  }

  Widget _feeBadge(AppLocalizations l10n, CaseAdvocateFeeStatus fee) {
    final (label, color) = switch (fee.feeStatus) {
      CaseFeeStatus.allPaid => (l10n.feeBadgeAllPaid, AppColors.verifiedForest),
      CaseFeeStatus.noInvoicesIssued => (
        l10n.feeBadgeNoInvoices,
        AppColors.brass,
      ),
      CaseFeeStatus.unpaidFees => (
        l10n.feeBadgeUnpaid(fee.unpaidTotal.toStringAsFixed(2)),
        AppColors.burgundy,
      ),
      CaseFeeStatus.noAdvocate => (l10n.feeBadgeNoInvoices, AppColors.brass),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTypography.badgeText(color: color, fontSize: 12),
      ),
    );
  }

  Widget _historyStrip(
    AppLocalizations l10n,
    List<CaseAdvocateHistoryEntry> history,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(
          l10n.handoverHistoryTitle,
          style: AppTypography.uiBody(fontSize: 14),
        ),
        children: [
          for (final entry in history)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    entry.action == CaseAdvocateAction.changeInitiated
                        ? Icons.swap_horiz_rounded
                        : Icons.person_remove_outlined,
                    size: 18,
                    color: AppColors.oxfordMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_fmtDate(entry.createdAt)} · '
                      '${entry.action == CaseAdvocateAction.changeInitiated ? l10n.historyActionChange : l10n.historyActionRemoved} · '
                      '${entry.feeStatus == CaseFeeStatus.allPaid ? l10n.feeBadgeAllPaid : l10n.feeBadgeNoInvoices}',
                      style: AppTypography.caption(color: AppColors.oxfordSoft),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _errorRow(AppLocalizations l10n, Object error) {
    return Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.burgundy, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            describeCaseFailure(error),
            style: AppTypography.uiBody(fontSize: 13),
          ),
        ),
        AppButton.secondary(
          label: l10n.loadFailedRetry,
          onPressed: () => ref.invalidate(caseFeeStatusProvider(_caseId)),
        ),
      ],
    );
  }

  Widget _errorBanner(AppLocalizations l10n) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.burgundyWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.burgundy),
        const SizedBox(width: 10),
        Expanded(
          child: Text(_error!, style: AppTypography.uiBody(fontSize: 14)),
        ),
      ],
    ),
  );

  /// Fresh fee gate → blocked sheet OR acknowledgment dialog → removal.
  ///
  /// `_busy` only covers in-flight RPCs — never the open sheet/dialog —
  /// so the button loader can't spin (and animations can't run forever)
  /// while the user reads a dialog.
  Future<void> _gateAndConfirm(String intent) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final CaseAdvocateFeeStatus fee;
    try {
      fee = await ref.read(getCaseAdvocateFeeStatusProvider)(_caseId);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeCaseFailure(e);
        });
      }
      return;
    }
    if (!mounted) return;
    if (!fee.canRemove) {
      setState(() => _busy = false);
      await _showUnpaidBlock(fee);
      return;
    }

    final isChange = intent == 'change_initiated';
    final warning = isChange ? await _replacementWarning() : null;
    if (!mounted) return;
    setState(() => _busy = false);

    final outcome = await showRemoveLawyerConfirmDialog(
      context,
      fee: fee,
      isChangeIntent: isChange,
      warning: warning,
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    await _runRemoval(intent, outcome);
  }

  /// Changing lawyer unassigns the current one first, so say beforehand when
  /// no other verified advocate can take this type of case, or when that
  /// could not be checked. Null means a replacement exists.
  Future<String?> _replacementWarning() async {
    final l10n = AppLocalizations.of(context);
    final caseType = widget.detail.caseType;
    if (caseType.isEmpty) return l10n.replacementCheckFailedWarning;
    try {
      // Two rows are enough: at most one of them is the current advocate.
      final matches = await ref
          .read(advocateDiscoveryRepositoryProvider)
          .searchAdvocates(AdvocateSearchFilter(type: caseType, limit: 2));
      return matches.any((a) => a.id != widget.detail.advocateId)
          ? null
          : l10n.noReplacementWarning;
    } catch (_) {
      return l10n.replacementCheckFailedWarning;
    }
  }

  Future<void> _showUnpaidBlock(CaseAdvocateFeeStatus fee) async {
    final navigator = Navigator.of(context);
    await showUnpaidFeesBlockSheet(
      context,
      fee: fee,
      // Client invoices live on the pushed Bills screen (the /invoices
      // route is advocate-gated in router.dart); same surface as the
      // "বিল ও পরিশোধ" service link.
      onViewInvoices: () => navigator.push(
        MaterialPageRoute(builder: (_) => Bills(_caseId, false)),
      ),
    );
  }

  Future<void> _runRemoval(String intent, LawyerChangeOutcome outcome) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.maybeOf(context);
    setState(() => _busy = true);
    try {
      await ref.read(removeCaseAdvocateProvider)(
        _caseId,
        reason: outcome.reason,
        intent: intent,
      );
      if (!mounted) return;
      _invalidateAll();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            intent == 'change_initiated'
                ? l10n.changeSuccess
                : l10n.removeSuccess,
          ),
        ),
      );
      if (intent == 'change_initiated' && router != null) {
        router.push(UnassignedCaseCard.directoryPath(widget.detail));
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeCaseFailure(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openDirectory(BuildContext context) {
    GoRouter.maybeOf(context)
        ?.push(UnassignedCaseCard.directoryPath(widget.detail));
  }

  /// PR #81 invalidation lesson: after removal EVERY surface that can
  /// show stale case/advocate/billing state is invalidated.
  void _invalidateAll() {
    ref.invalidate(caseFeeStatusProvider(_caseId));
    ref.invalidate(caseAdvocateHistoryProvider(_caseId));
    ref.invalidate(caseExportBundleProvider(_caseId));
    ref.invalidate(clientAdvocateRequestsProvider);
    ref.invalidate(unassignedClientCasesProvider);
    ref.read(caseDetailProvider.notifier).load(_caseId, clientReadOnly: true);
  }
}

String describeCaseFailure(Object e) {
  final raw = e is StateError ? e.message : e.toString();
  return raw;
}

String _fmtDate(DateTime? value) {
  if (value == null) return '—';
  final d = value.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}
