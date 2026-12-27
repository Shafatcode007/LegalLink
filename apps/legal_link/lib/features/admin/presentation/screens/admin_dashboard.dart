import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../../shared/widgets/dashboard_actions.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/admin_workspace.dart';
import '../widgets/notice_composer.dart';

class AdminDashboard extends ConsumerWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final pending = ref.watch(adminPendingCountProvider).value;
    final workspace = ref.watch(adminWorkspaceProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.appName)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 970),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                l.adminWorkspace,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 18),
              _verification(context, ref, l, pending),
              const SizedBox(height: 24),
              DashboardAction(
                icon: Icons.folder_open_outlined,
                title: l.adminOngoingCases,
                description: l.adminCasesDescription,
                onTap: () => context.push('/admin/cases'),
              ),
              const SizedBox(height: 24),
              _directories(context, l),
              const SizedBox(height: 24),
              _notices(context, l, workspace),
              const SizedBox(height: 24),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppButton.secondary(
                  label: l.signOut,
                  icon: const Icon(Icons.logout),
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).signOut(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _verification(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
    int? pending,
  ) => DashboardAction(
    icon: Icons.fact_check_outlined,
    title: l.adminQueue,
    description: pending == null
        ? l.adminQueueDescription
        : l.adminQueueCount(pending),
    highlight: true,
    onTap: () async {
      await context.push('/admin/queue');
      if (context.mounted) ref.invalidate(adminPendingCountProvider);
    },
  );

  Widget _directories(BuildContext context, AppLocalizations l) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(l.adminPeopleHeading, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      DashboardActions(
        children: [
          DashboardAction(
            icon: Icons.people_outline,
            title: l.adminClients,
            description: l.adminClientsDescription,
            onTap: () => context.push('/admin/clients'),
          ),
          DashboardAction(
            icon: Icons.gavel_outlined,
            title: l.adminAdvocates,
            description: l.adminAdvocatesDescription,
            onTap: () => context.push('/admin/advocates'),
          ),
        ],
      ),
    ],
  );

  Widget _notices(
    BuildContext context,
    AppLocalizations l,
    AdminWorkspace? workspace,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(l.adminInbox, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      DashboardActions(
        children: [
          DashboardAction(
            icon: Icons.history,
            title: l.adminSent,
            description: l.adminSentDescription,
            onTap: () => context.push('/admin/notices'),
          ),
          if (workspace != null)
            DashboardAction(
              icon: Icons.campaign_outlined,
              title: l.adminNoticeSend,
              description: l.adminGroupNoticeDescription,
              onTap: () => _chooseAudience(context, l, workspace),
            ),
        ],
      ),
    ],
  );

  Future<void> _chooseAudience(
    BuildContext context,
    AppLocalizations l,
    AdminWorkspace workspace,
  ) async {
    final audience = await showDialog<NoticeAudience>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(l.adminRecipients),
        children: [
          ListTile(
            minTileHeight: 48,
            title: Text(l.adminAllClients),
            onTap: () => Navigator.of(dialog).pop(NoticeAudience.clients),
          ),
          ListTile(
            minTileHeight: 48,
            title: Text(l.adminAllAdvocates),
            onTap: () => Navigator.of(dialog).pop(NoticeAudience.advocates),
          ),
        ],
      ),
    );
    if (context.mounted && audience != null) {
      await showNoticeComposer(context, workspace, audience);
    }
  }
}
