import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../cases/domain/entities/case_detail.dart';
import '../providers/advocate_discovery_providers.dart';
import 'case_type_labels.dart';

/// Client-only card shown on `/cases/:caseId` while the case has no
/// advocate: case info, live pending-request count and the Find
/// Specialist Advocate CTA (pre-filtered by type/district/court).
/// Never rendered for advocates or assigned cases.
class UnassignedCaseCard extends ConsumerWidget {
  const UnassignedCaseCard({required this.detail, super.key});

  final CaseDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pending = _pendingCount(ref);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _statusRow(l10n, pending),
            const SizedBox(height: 12),
            _infoGrid(l10n),
            const SizedBox(height: 16),
            AppButton.primary(
              label: l10n.findSpecialistAction,
              icon: const Icon(Icons.person_search_rounded),
              isFullWidth: true,
              onPressed: () => _openDirectory(context),
            ),
          ],
        ),
      ),
    );
  }

  int _pendingCount(WidgetRef ref) {
    final requests = ref.watch(clientAdvocateRequestsProvider).value;
    if (requests == null) return 0;
    return requests.where((r) => r.caseId == detail.id && r.isPending).length;
  }

  Widget _statusRow(AppLocalizations l10n, int pending) {
    return Row(
      children: [
        const Icon(
          Icons.info_outline_rounded,
          color: AppColors.brass,
          size: 20,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.noAdvocateAssigned,
            style: AppTypography.uiBody(fontWeight: FontWeight.w600),
          ),
        ),
        if (pending > 0)
          Text(
            l10n.pendingCount(pending),
            style: AppTypography.caption(color: AppColors.brass),
          ),
      ],
    );
  }

  Widget _infoGrid(AppLocalizations l10n) {
    final rows = <List<String>>[
      [
        l10n.caseNumberLabelFull,
        (detail.caseNumber ?? '').trim().isEmpty ? '—' : detail.caseNumber!,
      ],
      [l10n.filterCaseType, caseTypeLabel(detail.caseType, l10n)],
      if ((detail.district ?? '').isNotEmpty)
        [l10n.districtLabel, detail.district!],
      if ((detail.court ?? '').isNotEmpty) [l10n.courtLabel, detail.court!],
    ];
    return Column(
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 140,
                  child: Text(
                    row[0],
                    style: AppTypography.caption(color: AppColors.oxfordMuted),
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
    );
  }

  void _openDirectory(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    router.push(directoryPath(detail));
  }

  /// Pre-filtered directory path carrying the threaded request context.
  ///
  /// The case id rides as `requestCaseId` — NOT `caseId`: router.dart's
  /// legacy UUID guard scans `queryParameters['caseId']` on EVERY route in
  /// live builds and would bounce a non-UUID value to /home.
  static String directoryPath(CaseDetail detail) {
    final params = <String, String>{
      if (detail.caseType.isNotEmpty) 'type': detail.caseType,
      if ((detail.district ?? '').isNotEmpty) 'district': detail.district!,
      if ((detail.court ?? '').isNotEmpty) 'court': detail.court!,
      // Threaded request context: the Request Advocate sheet pre-selects
      // this case when it is still eligible (fix/client-request-sheet-cases).
      'requestCaseId': detail.id,
    };
    final uri = Uri(path: '/advocates', queryParameters: params);
    return uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
  }
}
