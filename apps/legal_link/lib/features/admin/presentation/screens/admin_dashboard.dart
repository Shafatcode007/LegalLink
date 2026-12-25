import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/admin_workspace.dart';

class AdminDashboard extends ConsumerWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final pending = ref.watch(adminPendingCountProvider).value;
    return Scaffold(
      appBar: AppBar(title: Text(l.adminWorkspace)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _link(
                context,
                Icons.fact_check_outlined,
                pending == null ? l.adminQueue : '${l.adminQueue} ($pending)',
                '/admin/queue',
                after: () => ref.invalidate(adminPendingCountProvider),
              ),
              _link(
                context,
                Icons.people_outline,
                l.adminClients,
                '/admin/clients',
              ),
              _link(context, Icons.gavel, l.adminAdvocates, '/admin/advocates'),
              _link(
                context,
                Icons.notifications_outlined,
                l.adminSent,
                '/admin/notices',
              ),
              const SizedBox(height: 20),
              AppButton.secondary(
                label: l.signOut,
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _link(
    BuildContext context,
    IconData icon,
    String label,
    String route, {
    VoidCallback? after,
  }) => Card(
    child: ListTile(
      minTileHeight: 56,
      leading: Icon(icon),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        await context.push(route);
        if (context.mounted) after?.call();
      },
    ),
  );
}
