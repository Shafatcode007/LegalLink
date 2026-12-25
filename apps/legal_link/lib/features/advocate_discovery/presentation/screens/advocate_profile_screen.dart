import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/public_advocate.dart';
import '../providers/advocate_discovery_providers.dart';
import '../widgets/advocate_card.dart';
import '../widgets/case_type_labels.dart';
import '../widgets/request_advocate_sheet.dart';

/// Public advocate profile (`/advocates/:advocateId`). Shows only the
/// `advocate_public` projection — never NID, Sanad, phone or PIN.
/// Sticky Brass CTA opens the Request Advocate sheet; a calm banner
/// appears when a pending request to this advocate already exists.
class AdvocateProfileScreen extends ConsumerWidget {
  const AdvocateProfileScreen({required this.advocateId, super.key});

  final String advocateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(advocateProfileProvider(advocateId));
    final advocate = profile.value;
    return BackToHomePopScope(
      fallbackRoute: '/advocates',
      child: Scaffold(
        backgroundColor: AppColors.parchment,
        appBar: AppBar(
          backgroundColor: AppColors.parchment,
          automaticallyImplyLeading: false,
          leading: const CaseNavLeadingButton(fallbackRoute: '/advocates'),
          title: Text(
            l10n.advocateProfileTitle,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          actions: const [GoHomeActionButton(homeRoute: '/home')],
        ),
        body: SafeArea(
          child: profile.when(
            loading: () => const Center(
              child: LegalSkeletonLoader(width: 320, height: 220),
            ),
            error: (e, _) => _centeredMessage(
              l10n,
              describeFailure(e),
              onRetry: () =>
                  ref.invalidate(advocateProfileProvider(advocateId)),
            ),
            data: (data) => data == null
                ? _centeredMessage(l10n, l10n.advocateNotFound)
                : _profileBody(context, ref, l10n, data),
          ),
        ),
        bottomNavigationBar: advocate == null
            ? null
            : _stickyCta(context, ref, l10n, advocate, _routedCaseId(context)),
      ),
    );
  }

  /// Threaded request context from `/advocates/:id?requestCaseId=…` (set
  /// by the Find Specialist Advocate card on an unassigned case). Named
  /// requestCaseId on purpose: router.dart's live-mode UUID guard scans
  /// any route's ?caseId= and would bounce non-UUID values to /home.
  String? _routedCaseId(BuildContext context) {
    if (GoRouter.maybeOf(context) == null) return null;
    final value = GoRouterState.of(context)
        .uri
        .queryParameters['requestCaseId'];
    return (value == null || value.isEmpty) ? null : value;
  }

  Widget _profileBody(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PublicAdvocate advocate,
  ) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _pendingBanner(ref, l10n),
        AdvocateCard(advocate: advocate),
        const SizedBox(height: 8),
        _details(l10n, advocate),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _pendingBanner(WidgetRef ref, AppLocalizations l10n) {
    final requests = ref.watch(clientAdvocateRequestsProvider);
    final hasPending =
        requests.value?.any((r) => r.isPending && r.advocateId == advocateId) ??
        false;
    if (!hasPending) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded, color: AppColors.brass),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.existingPendingBanner,
              style: AppTypography.uiBody(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  List<List<String>> _detailRows(
    AppLocalizations l10n,
    PublicAdvocate advocate,
  ) => [
    [
      l10n.filterMinExperience,
      advocate.yearsPractice == null
          ? '—'
          : l10n.yearsPractice(advocate.yearsPractice!),
    ],
    [l10n.languageLabel, advocate.languages.join(', ')],
    [l10n.districtLabel, advocate.districts.join(', ')],
    [l10n.courtsLabel, advocate.courts.join(', ')],
    [
      l10n.specializationsLabel,
      advocate.specializations.map((s) => caseTypeLabel(s, l10n)).join(', '),
    ],
    [l10n.feeRangeLabel, formatFeeRange(advocate, l10n)],
  ];

  Widget _details(AppLocalizations l10n, PublicAdvocate advocate) {
    final rows = _detailRows(l10n, advocate);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in rows)
              if (row[1].isNotEmpty && row[1] != '—')
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 160,
                        child: Text(
                          row[0],
                          style: AppTypography.caption(
                            color: AppColors.oxfordMuted,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          row[1],
                          style: AppTypography.uiBody(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _stickyCta(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    PublicAdvocate advocate,
    String? preselectedCaseId,
  ) {
    return Container(
      color: AppColors.parchmentElevated,
      padding: const EdgeInsets.all(16),
      child: SafeArea(
        top: false,
        child: AppButton.primary(
          label: l10n.requestAdvocateAction,
          icon: const Icon(Icons.handshake_outlined),
          isFullWidth: true,
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppColors.parchmentElevated,
            builder: (_) => RequestAdvocateSheet(
              advocate: advocate,
              preselectedCaseId: preselectedCaseId,
            ),
          ),
        ),
      ),
    );
  }

  Widget _centeredMessage(
    AppLocalizations l10n,
    String message, {
    VoidCallback? onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.person_off_outlined,
              size: 56,
              color: AppColors.stone,
            ),
            const SizedBox(height: 16),
            Text(message, style: AppTypography.uiBody()),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              AppButton.secondary(
                label: l10n.loadFailedRetry,
                icon: const Icon(Icons.refresh_rounded),
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
