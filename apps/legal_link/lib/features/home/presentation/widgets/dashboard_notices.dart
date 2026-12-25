import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../admin/domain/admin_workspace.dart';

final _latestNotice = FutureProvider.autoDispose
    .family<WorkspaceNotice?, String>((ref, _) async {
      final workspace = ref.watch(adminWorkspaceProvider);
      if (workspace == null) return null;
      final notices = await workspace.notices(sent: false, page: 0);
      return notices.firstOrNull;
    }, retry: (_, _) => null);

class DashboardNotices extends ConsumerWidget {
  const DashboardNotices({required this.userId, super.key});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notice = ref.watch(_latestNotice(userId));
    final detail = notice.when(
      data: (item) => item?.title ?? l10n.dashboardNoNotices,
      error: (_, _) => null,
      loading: () => null,
    );
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 56,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        leading: const Icon(
          Icons.notifications_outlined,
          color: AppColors.brass,
        ),
        title: Text(l10n.adminInbox),
        subtitle: detail == null
            ? null
            : Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await context.push('/platform-notices');
          if (context.mounted) ref.invalidate(_latestNotice(userId));
        },
      ),
    );
  }
}
