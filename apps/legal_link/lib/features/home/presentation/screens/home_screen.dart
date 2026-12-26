import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../shared/widgets/dashboard_actions.dart';

import '../../../../app/config.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../advocate_discovery/presentation/widgets/my_advocate_requests_section.dart';
import '../../../admin/presentation/screens/admin_dashboard.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/domain/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import 'advocate_dashboard.dart';
import '../widgets/dashboard_notices.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    final user = auth.user;
    if (user == null) return _loading();
    if (user.role == UserRole.admin) return const AdminDashboard();
    if (user.role == UserRole.advocate) {
      return AdvocateDashboard(
        key: ValueKey(user.id),
        user: user,
        account: Column(
          children: [
            _profile(user, l10n),
            const SizedBox(height: 16),
            ..._actions(context, ref, auth, l10n),
          ],
        ),
      );
    }
    return _clientDashboard(context, ref, auth, l10n, user);
  }

  Widget _clientDashboard(
    BuildContext context,
    WidgetRef ref,
    AuthState auth,
    AppLocalizations l,
    AppUser user,
  ) => Scaffold(
    appBar: _clientAppBar(context, l),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 970),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _welcome(context, l, user),
                const SizedBox(height: 20),
                ..._clientSections(context, l, user),
                const SizedBox(height: 20),
                Text(
                  l.clientAccountHeading,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                _profile(user, l),
                const SizedBox(height: 12),
                ..._actions(context, ref, auth, l),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  AppBar _clientAppBar(BuildContext context, AppLocalizations l10n) => AppBar(
    title: Text(l10n.appName),
    actions: [
      IconButton(
        tooltip: l10n.adminInbox,
        onPressed: () => context.push('/platform-notices'),
        icon: const Icon(Icons.notifications_outlined),
      ),
    ],
  );

  Widget _loading() => const Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LegalSkeletonLoader(width: 88, height: 88, borderRadius: 24),
              SizedBox(height: 24),
              LegalSkeletonLoader(width: 220, height: 26, borderRadius: 8),
              SizedBox(height: 16),
              LegalSkeletonLoader(width: 320, height: 120, borderRadius: 16),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _welcome(BuildContext context, AppLocalizations l, AppUser user) =>
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.brassWash,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Padding(
              padding: EdgeInsetsDirectional.only(end: 14),
              child: Icon(
                Icons.account_circle_outlined,
                color: AppColors.brass,
                size: 38,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.clientWorkspaceHeading,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    l.clientDashboardGreeting(user.fullName),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _profile(AppUser user, AppLocalizations l10n) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _InfoRow(
            icon: Icons.person_outline,
            label: l10n.fullName,
            value: user.fullName,
          ),
          const Divider(height: 30),
          _InfoRow(
            icon: Icons.badge_outlined,
            label: l10n.role,
            value: user.role == UserRole.client
                ? l10n.clientRole
                : l10n.advocateRole,
          ),
          if (user.phone.isNotEmpty || user.email.isNotEmpty) ...[
            const Divider(height: 30),
            _InfoRow(
              icon: user.phone.isNotEmpty
                  ? Icons.phone_outlined
                  : Icons.email_outlined,
              label: user.phone.isNotEmpty ? l10n.phone : l10n.email,
              value: user.phone.isNotEmpty ? user.phone : user.email,
            ),
          ],
          const Divider(height: 30),
          _InfoRow(
            icon: Icons.language_rounded,
            label: l10n.language,
            value: user.language == 'bn' ? l10n.bangla : l10n.english,
          ),
        ],
      ),
    ),
  );

  List<Widget> _actions(
    BuildContext context,
    WidgetRef ref,
    AuthState auth,
    AppLocalizations l10n,
  ) => [
    AppButton.secondary(
      label: l10n.signOut,
      icon: const Icon(Icons.logout_rounded),
      isLoading: auth.loading,
      isFullWidth: true,
      onPressed: auth.loading
          ? null
          : () => ref.read(authControllerProvider.notifier).signOut(),
    ),
    if (auth.error != null) ...[
      const SizedBox(height: 16),
      Semantics(liveRegion: true, child: Text(l10n.somethingWentWrong)),
    ],
  ];

  List<Widget> _clientSections(
    BuildContext context,
    AppLocalizations l,
    AppUser user,
  ) => [
    _caseActions(context, l),
    const SizedBox(height: 20),
    const MyAdvocateRequestsSection(),
    const SizedBox(height: 20),
    _helpActions(context, l),
    const SizedBox(height: 20),
    DashboardNotices(userId: user.id),
  ];

  Widget _caseActions(BuildContext context, AppLocalizations l) =>
      DashboardActions(
        children: [
          DashboardAction(
            icon: Icons.folder_open_outlined,
            title: l.workCases,
            description: l.clientCasesDescription,
            highlight: true,
            onTap: () => context.push(
              AppConfig.useSupabaseAuth
                  ? '/cases'
                  : '/cases/CASE-2026-DHAKA-001',
            ),
          ),
          DashboardAction(
            icon: Icons.note_add_outlined,
            title: l.postCaseAction,
            description: l.clientNewCaseDescription,
            onTap: () => context.push('/cases/new'),
          ),
          DashboardAction(
            icon: Icons.person_search_rounded,
            title: l.findAdvocateAction,
            description: l.clientAdvocateDescription,
            onTap: () => context.push('/advocates'),
          ),
          DashboardAction(
            icon: Icons.manage_search_rounded,
            title: l.findCaseAction,
            description: l.clientLookupDescription,
            onTap: () => context.push('/cases/lookup'),
          ),
        ],
      );

  Widget _helpActions(BuildContext context, AppLocalizations l) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(l.clientHelpHeading, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      DashboardActions(
        children: [
          DashboardAction(
            icon: Icons.fact_check_outlined,
            title: l.openChecklistAction,
            description: l.clientChecklistDescription,
            onTap: () => context.push('/checklist'),
          ),
          DashboardAction(
            icon: Icons.quiz_outlined,
            title: l.openTriageAction,
            description: l.clientTriageDescription,
            onTap: () => context.push('/triage'),
          ),
        ],
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => context.go('/sos'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.info_outline),
          label: Text(l.openSos),
        ),
      ),
    ],
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.brass.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.brass, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.oxfordMuted),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
