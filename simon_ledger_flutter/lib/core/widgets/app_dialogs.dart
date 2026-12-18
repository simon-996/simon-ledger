import 'package:flutter/material.dart';

import 'app_buttons.dart';
import 'app_components.dart';

/// Shared two-action confirmation built on [AppAlertDialog].
///
/// Cancel uses [AppButton.text] and the primary action uses
/// [AppButton.primary] (or [AppButton.destructive] when [destructive] is set),
/// keeping every destructive prompt visually identical.
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = '确认',
  String cancelLabel = '取消',
  bool destructive = false,
  IconData? icon,
  Color? iconColor,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final accent = destructive
          ? theme.colorScheme.error
          : theme.colorScheme.primary;
      return AppAlertDialog(
        icon: icon == null
            ? null
            : Icon(icon, color: iconColor ?? accent),
        title: Text(title, style: theme.textTheme.titleLarge),
        content: message == null
            ? null
            : Text(message, style: theme.textTheme.bodyMedium),
        actions: [
          AppButton.text(
            label: cancelLabel,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          if (destructive)
            AppButton.destructive(
              label: confirmLabel,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            )
          else
            AppButton.primary(
              label: confirmLabel,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
        ],
      );
    },
  );
  return confirmed == true;
}