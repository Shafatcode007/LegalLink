import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/admin_workspace.dart';

class WorkspacePageControls extends StatelessWidget {
  const WorkspacePageControls({
    required this.page,
    required this.count,
    required this.onPage,
    super.key,
  });
  final int page, count;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: l.adminPrevious,
          icon: const Icon(Icons.chevron_left),
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          onPressed: page > 0 ? () => onPage(page - 1) : null,
        ),
        Text('${page + 1}'),
        IconButton(
          tooltip: l.adminNext,
          icon: const Icon(Icons.chevron_right),
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          onPressed: count == AdminWorkspace.pageSize
              ? () => onPage(page + 1)
              : null,
        ),
      ],
    );
  }
}
