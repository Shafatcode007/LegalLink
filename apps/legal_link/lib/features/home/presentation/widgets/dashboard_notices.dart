import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../admin/domain/admin_workspace.dart';

final _recentNotices = FutureProvider.autoDispose
    .family<List<WorkspaceNotice>, String>((ref, _) async {
      final workspace = ref.watch(adminWorkspaceProvider);
      if (workspace == null) return const [];
      final notices = await workspace.notices(sent: false, page: 0);
      return notices.take(2).toList(growable: false);
    }, retry: (_, _) => null);

class DashboardNotices extends ConsumerWidget {
  const DashboardNotices({required this.userId, super.key});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notices = ref.watch(_recentNotices(userId));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(
              context,
              l10n,
              notices.isLoading
                  ? null
                  : () => ref.invalidate(_recentNotices(userId)),
            ),
            notices.when(
              data: (rows) => _preview(context, l10n, rows),
              error: (_, _) => Text(l10n.adminLoadError),
              loading: () => const LegalSkeletonLoader(
                width: double.infinity,
                height: 56,
                borderRadius: 8,
              ),
            ),
            const SizedBox(height: 12),
            AppButton.secondary(
              label: l10n.dashboardOpenNotices,
              icon: const Icon(Icons.chevron_right),
              onPressed: () async {
                await context.push('/platform-notices');
                if (context.mounted) ref.invalidate(_recentNotices(userId));
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback? refresh,
  ) => Row(
    children: [
      const Icon(Icons.notifications_outlined, color: AppColors.brass),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          l10n.adminInbox,
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      IconButton(
        tooltip: l10n.refreshAction,
        onPressed: refresh,
        icon: const Icon(Icons.refresh),
      ),
    ],
  );

  Widget _preview(
    BuildContext context,
    AppLocalizations l10n,
    List<WorkspaceNotice> notices,
  ) {
    if (notices.isEmpty) return Text(l10n.dashboardNoNotices);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final notice in notices) ...[
          const Divider(),
          Text(
            notice.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(notice.body, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(
            MaterialLocalizations.of(context)
                .formatMediumDate(notice.createdAt.toLocal()),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
