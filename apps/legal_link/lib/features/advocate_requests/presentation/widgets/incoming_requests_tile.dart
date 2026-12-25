import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../providers/advocate_requests_providers.dart';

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
            ?.where((request) => request.isPending)
            .length ??
        0;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        minTileHeight: 64,
        leading: const Icon(Icons.inbox_outlined, color: AppColors.brass),
        title: Text(l10n.incomingRequestsTitle),
        trailing: pending > 0
            ? Badge.count(count: pending, backgroundColor: AppColors.brass)
            : const Icon(Icons.chevron_right),
        onTap: onOpen,
      ),
    );
  }
}
