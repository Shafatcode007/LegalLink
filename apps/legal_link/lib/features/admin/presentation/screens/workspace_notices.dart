import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';
import '../widgets/workspace_page_controls.dart';

class WorkspaceNotices extends ConsumerStatefulWidget {
  const WorkspaceNotices({required this.sent, super.key});
  final bool sent;
  @override
  ConsumerState<WorkspaceNotices> createState() => _NoticeListState();
}

class _NoticeListState extends ConsumerState<WorkspaceNotices> {
  int page = 0;
  late Future<List<WorkspaceNotice>> result = _load();

  Future<List<WorkspaceNotice>> _load() async =>
      await ref
          .read(adminWorkspaceProvider)
          ?.notices(sent: widget.sent, page: page) ??
      [];

  void _reload(int next) => setState(() {
    page = next;
    result = _load();
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sent ? l.adminSent : l.adminInbox),
        actions: [
          IconButton(
            tooltip: l.refreshAction,
            onPressed: () => _reload(page),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: FutureBuilder(
            future: result,
            builder: (context, snapshot) => _content(l, snapshot),
          ),
        ),
      ),
    );
  }

  Widget _content(
    AppLocalizations l,
    AsyncSnapshot<List<WorkspaceNotice>> snapshot,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const LegalSkeletonLoader(
        width: double.infinity,
        height: 100,
        borderRadius: 12,
      );
    }
    if (snapshot.hasError) {
      return AppButton.secondary(
        label: l.adminLoadError,
        onPressed: () => _reload(page),
      );
    }
    final notices = snapshot.requireData;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (notices.isEmpty) Text(l.adminEmpty),
        for (final notice in notices) _card(l, notice),
        WorkspacePageControls(
          page: page,
          count: notices.length,
          onPage: _reload,
        ),
      ],
    );
  }

  Widget _card(AppLocalizations l, WorkspaceNotice notice) {
    final audience = switch (notice.audience) {
      NoticeAudience.clients => l.adminAllClients,
      NoticeAudience.advocates => l.adminAllAdvocates,
      NoticeAudience.individual => l.adminRecipients,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              MaterialLocalizations.of(context)
                  .formatMediumDate(notice.createdAt.toLocal()),
            ),
            Text(notice.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            SelectableText(notice.body),
            if (widget.sent) Text('$audience · ${notice.recipientCount}'),
          ],
        ),
      ),
    );
  }
}
