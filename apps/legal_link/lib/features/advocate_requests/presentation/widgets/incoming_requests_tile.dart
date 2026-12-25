import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../providers/advocate_requests_providers.dart';

/// Dashboard entry tile for the advocate Incoming Case Requests inbox:
/// live pending-count badge (Realtime stream) + tap-through to
/// `/advocate/requests`. Additive — never touches the SOS inbox button,
/// verification card or case filter pills (PR #78 contract).
class IncomingRequestsTile extends ConsumerWidget {
  const IncomingRequestsTile({required this.onOpen, super.key});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pending =
        ref
            .watch(incomingRequestsStreamProvider)
            .value
            ?.where((AdvocateRequest r) => r.isPending)
            .length ??
        0;
    return Card(
      margin: EdgeInsets.zero,
      child: MinTapTarget(
        minHeight: 72,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                _icon(),
                const SizedBox(width: 14),
                Expanded(child: _labels(context, l10n)),
                if (pending > 0)
                  Badge.count(count: pending, backgroundColor: AppColors.brass),
                const Icon(Icons.chevron_right_rounded, color: AppColors.stone),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon() => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: AppColors.brassWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Icon(Icons.inbox_rounded, color: AppColors.brass, size: 22),
  );

  Widget _labels(BuildContext context, AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l10n.incomingRequestsTitle,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.oxford),
      ),
      const SizedBox(height: 2),
      Text(
        l10n.incomingRequestsSubtitle,
        style: AppTypography.caption(color: AppColors.oxfordMuted),
      ),
    ],
  );
}
