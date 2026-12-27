import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';
import '../widgets/confirm_admin_action.dart';
import '../widgets/workspace_page_controls.dart';

class AdminCasesScreen extends ConsumerStatefulWidget {
  const AdminCasesScreen({super.key});

  @override
  ConsumerState<AdminCasesScreen> createState() => _AdminCasesScreenState();
}

class _AdminCasesScreenState extends ConsumerState<AdminCasesScreen> {
  int page = 0;
  bool archiving = false;
  late Future<List<AdminCase>> cases = _load();

  Future<List<AdminCase>> _load() async =>
      await ref.read(adminWorkspaceProvider)?.cases(page) ?? [];

  void _reload(int to) => setState(() {
    page = to;
    cases = _load();
  });

  Future<void> _archive(AdminCase item, bool onlyRow) async {
    final l = AppLocalizations.of(context);
    final workspace = ref.read(adminWorkspaceProvider);
    final confirmed = await confirmAdminAction(
      context,
      label: l.adminCaseArchive,
      prompt: l.adminCaseArchivePrompt,
    );
    if (!mounted || !confirmed || archiving || workspace == null) return;
    setState(() => archiving = true);
    try {
      await workspace.archiveCase(item.id);
      if (mounted) _reload(onlyRow && page > 0 ? page - 1 : page);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.adminActionFailed)));
      }
    } finally {
      if (mounted) setState(() => archiving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.adminOngoingCases)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: FutureBuilder(
            future: cases,
            builder: (context, snapshot) => _results(l, snapshot),
          ),
        ),
      ),
    );
  }

  Widget _results(AppLocalizations l, AsyncSnapshot<List<AdminCase>> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const LegalSkeletonLoader(
        width: 360,
        height: 144,
        borderRadius: 12,
      );
    }
    if (snapshot.hasError) {
      return AppButton.secondary(
        label: l.adminLoadError,
        onPressed: () => _reload(page),
      );
    }
    final rows = snapshot.requireData;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (rows.isEmpty) Text(l.adminEmpty),
        for (final item in rows) _caseCard(l, item, rows.length == 1),
        WorkspacePageControls(page: page, count: rows.length, onPage: _reload),
      ],
    );
  }

  Widget _caseCard(AppLocalizations l, AdminCase item, bool onlyRow) {
    final dates = MaterialLocalizations.of(context);
    final state = item.state == AdminCaseState.active
        ? l.adminCaseActive
        : l.adminCaseNew;
    final lawyer = item.assigned
        ? item.advocate ?? l.adminUnnamed
        : l.adminCaseUnassigned;
    final number = item.number?.trim();
    final next = item.nextHearing;
    final court = item.court?.trim();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              number == null || number.isEmpty ? l.adminCaseNoNumber : number,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              [
                state,
                item.type,
                if (court != null && court.isNotEmpty) court,
              ].join(' · '),
            ),
            const SizedBox(height: 8),
            Text('${l.clientLabel} · ${item.client ?? l.adminUnnamed}'),
            Text('${l.advocateLabel} · $lawyer'),
            Text(
              '${l.adminCaseUpdated} · ${dates.formatMediumDate(item.updatedAt.toLocal())}',
            ),
            if (next != null)
              Text('${l.nextHearingLabel} · ${dates.formatMediumDate(next)}'),
            const SizedBox(height: 8),
            AppButton.secondary(
              label: l.adminCaseArchive,
              icon: const Icon(Icons.archive_outlined),
              onPressed: archiving ? null : () => _archive(item, onlyRow),
            ),
          ],
        ),
      ),
    );
  }
}
