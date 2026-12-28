import 'package:material_ui/material_ui.dart';

class ZapSnackbar {
  final IconData? icon;
  final String? content;
  final String actionLabel;
  final VoidCallback? onActionTap;
  final Duration? duration;

  ZapSnackbar({
    this.icon,
    this.content,
    this.actionLabel = "OK",
    this.onActionTap,
    this.duration,
  });

  void show(BuildContext context) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final theme = Theme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        dismissDirection: DismissDirection.down,
        duration: duration ?? const Duration(seconds: 4),
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: theme.colorScheme.onSurface, size: 20),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                content ?? "",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          textColor: theme.colorScheme.primary,
          label: actionLabel,
          onPressed: onActionTap ??
              () {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
              },
        ),
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: theme.colorScheme.primary, width: 1),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}
