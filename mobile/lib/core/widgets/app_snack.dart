import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Shows a themed toast on the nearest [ScaffoldMessengerState]. Capture the
/// messenger before an `await` so toasts still work after navigation.
void showToastOn(
  ScaffoldMessengerState messenger,
  String message, {
  IconData icon = Icons.check_circle_rounded,
  Color color = AppColors.lime,
}) {
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 3),
      content: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

void showAppToast(
  BuildContext context,
  String message, {
  IconData icon = Icons.check_circle_rounded,
  Color color = AppColors.lime,
}) {
  showToastOn(ScaffoldMessenger.of(context), message, icon: icon, color: color);
}

/// Shows an info toast for mocked behaviour.
void showInfoToast(BuildContext context, String message) {
  showAppToast(context, message, icon: Icons.info_rounded, color: AppColors.cyan);
}

/// Simple confirmation dialog; resolves to true when the user confirms.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Continue',
  String cancelLabel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 19)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Text(message),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
