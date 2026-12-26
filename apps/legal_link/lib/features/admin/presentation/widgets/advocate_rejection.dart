import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';
import '../providers/admin_verification_provider.dart';
import 'notice_composer.dart';

Future<void> sendAdvocateNotice(
  BuildContext context,
  AdminWorkspace workspace,
  AdvocateVerificationItem advocate, {
  String? rejectionReason,
}) => showNoticeComposer(
  context,
  workspace,
  NoticeAudience.individual,
  member: DirectoryMember(advocate.id, advocate.fullName, null),
  initialTitle: rejectionReason == null
      ? ''
      : AppLocalizations.of(context).adminRejectionNoticeTitle,
  initialBody: rejectionReason ?? '',
);

Future<void> rejectAdvocate(
  BuildContext context,
  WidgetRef ref,
  AdvocateVerificationItem advocate,
) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (_) => const _RejectionDialog(),
  );
  if (!context.mounted || reason == null) return;

  await ref
      .read(adminVerificationProvider.notifier)
      .reject(advocate.id, reason: reason);
  if (!context.mounted) return;

  final l = AppLocalizations.of(context);
  final failed = ref.read(adminVerificationProvider).hasError;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(failed ? l.adminRejectError : l.adminRejectSuccess)),
  );
  if (failed) return;

  final workspace = ref.read(adminWorkspaceProvider);
  if (workspace != null) {
    await sendAdvocateNotice(
      context,
      workspace,
      advocate,
      rejectionReason: reason,
    );
  }
}

class _RejectionDialog extends StatefulWidget {
  const _RejectionDialog();

  @override
  State<_RejectionDialog> createState() => _RejectionDialogState();
}

class _RejectionDialogState extends State<_RejectionDialog> {
  String reason = '';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.adminRejectReason),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: TextField(
          decoration: InputDecoration(labelText: l.adminRejectReason),
          minLines: 2,
          maxLines: 5,
          maxLength: 2000,
          onChanged: (value) => setState(() => reason = value.trim()),
        ),
      ),
      actions: [
        AppButton.secondary(
          label: l.cancelAction,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton.primary(
          label: l.adminConfirmRejection,
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.of(context).pop(reason),
        ),
      ],
    );
  }
}
