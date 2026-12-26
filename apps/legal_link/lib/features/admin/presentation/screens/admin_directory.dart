import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';
import '../widgets/notice_composer.dart';
import '../widgets/workspace_page_controls.dart';
import 'admin_directory_profile.dart';

class AdminDirectory extends ConsumerStatefulWidget {
  const AdminDirectory({required this.advocates, super.key});
  final bool advocates;
  @override
  ConsumerState<AdminDirectory> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<AdminDirectory> {
  final searchField = TextEditingController();
  String search = '';

  @override
  void dispose() {
    searchField.dispose();
    super.dispose();
  }

  void _submitSearch() {
    search = searchField.text.trim();
    _reload(0);
  }

  String? verification;
  int page = 0;
  late Future<List<DirectoryMember>> results = _load();

  Future<List<DirectoryMember>> _load() async {
    final repo = ref.read(adminWorkspaceProvider);
    if (repo == null) return [];
    return repo.directory(
      advocates: widget.advocates,
      search: search,
      verification: verification,
      page: page,
    );
  }

  void _reload(int nextPage) => setState(() {
    page = nextPage;
    results = _load();
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = ref.watch(adminWorkspaceProvider);
    final audience = widget.advocates
        ? NoticeAudience.advocates
        : NoticeAudience.clients;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.advocates ? l.adminAdvocates : l.adminClients),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _search(l),
              if (repo != null) ...[
                const SizedBox(height: 12),
                AppButton.secondary(
                  label: widget.advocates
                      ? l.adminAllAdvocates
                      : l.adminAllClients,
                  icon: const Icon(Icons.group_outlined),
                  onPressed: () => showNoticeComposer(context, repo, audience),
                ),
              ],
              const SizedBox(height: 12),
              FutureBuilder(
                future: results,
                builder: (_, snapshot) => _results(l, repo, snapshot),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _search(AppLocalizations l) => Column(
    children: [
      TextField(
        controller: searchField,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _submitSearch(),
        decoration: InputDecoration(
          labelText: l.adminSearch,
          suffixIcon: IconButton(
            tooltip: l.adminSearch,
            onPressed: _submitSearch,
            icon: const Icon(Icons.search),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
        ),
      ),
      if (widget.advocates) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: verification ?? '',
          items: [
            for (final state in ['', 'pending', 'verified', 'rejected'])
              DropdownMenuItem(
                value: state,
                child: Text(
                  state.isEmpty ? l.adminAllStatuses : _status(l, state),
                ),
              ),
          ],
          onChanged: (value) {
            verification = value?.isNotEmpty == true ? value : null;
            _reload(0);
          },
        ),
      ],
    ],
  );

  Widget _results(
    AppLocalizations l,
    AdminWorkspace? repo,
    AsyncSnapshot<List<DirectoryMember>> snapshot,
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
    final members = snapshot.requireData;
    return Column(
      children: [
        if (members.isEmpty) Text(l.adminEmpty),
        for (final member in members) _member(l, repo, member),
        WorkspacePageControls(
          page: page,
          count: members.length,
          onPage: _reload,
        ),
      ],
    );
  }

  Widget _member(
    AppLocalizations l,
    AdminWorkspace? repo,
    DirectoryMember member,
  ) {
    final name = member.name.isEmpty ? l.adminUnnamed : member.name;
    return Card(
      child: ListTile(
        minTileHeight: 64,
        title: Text(name),
        leading: const Icon(Icons.badge_outlined),
        onTap: repo == null
            ? null
            : () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminDirectoryProfile(
                      member: member,
                      name: name,
                      workspace: repo,
                      status: widget.advocates
                          ? _status(l, member.verification)
                          : null,
                    ),
                  ),
                );
                if (mounted) _reload(page);
              },
        subtitle: widget.advocates
            ? Text(_status(l, member.verification))
            : null,
        trailing: IconButton(
          tooltip: l.adminNoticeSend,
          icon: const Icon(Icons.mail_outline),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: repo == null
              ? null
              : () => showNoticeComposer(
                  context,
                  repo,
                  NoticeAudience.individual,
                  member: member,
                ),
        ),
      ),
    );
  }

  String _status(AppLocalizations l, String? status) => switch (status) {
    'verified' => l.registrationVerified,
    'pending' => l.registrationPending,
    'rejected' => l.registrationRejected,
    _ => l.adminNoApplication,
  };
}
