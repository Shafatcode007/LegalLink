import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';

Future<bool> confirmAdminAction(
  BuildContext context, {
  required String label,
  required String prompt,
}) async {
  final l = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(label),
          content: Text(prompt),
          actions: [
            AppButton.secondary(
              label: l.cancelAction,
              onPressed: () => Navigator.of(dialog).pop(false),
            ),
            AppButton.primary(
              label: label,
              onPressed: () => Navigator.of(dialog).pop(true),
            ),
          ],
        ),
      ) ??
      false;
}
