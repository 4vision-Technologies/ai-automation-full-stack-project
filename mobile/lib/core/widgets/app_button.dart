import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum AppButtonTone { primary, dark, ghost, danger }

/// The single button component used across the app. Handles busy spinners,
/// disabled state, icon placement and full-width layouts.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.trailingIcon,
    this.tone = AppButtonTone.dark,
    this.busy = false,
    this.expand = false,
    this.small = false,
    this.large = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final AppButtonTone tone;
  final bool busy;
  final bool expand;
  final bool small;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    final Color bg;
    final Color fg;
    final Color border;
    switch (tone) {
      case AppButtonTone.primary:
        bg = AppColors.lime;
        fg = AppColors.ink;
        border = AppColors.lime;
      case AppButtonTone.dark:
        bg = AppColors.panel2;
        fg = AppColors.text;
        border = AppColors.lineStrong;
      case AppButtonTone.ghost:
        bg = Colors.transparent;
        fg = AppColors.textSoft;
        border = AppColors.line;
      case AppButtonTone.danger:
        bg = AppColors.dangerSoft;
        fg = AppColors.danger;
        border = AppColors.danger.withValues(alpha: 0.35);
    }

    final iconSize = small ? 15.0 : (large ? 19.0 : 17.0);
    final fontSize = small ? 12.5 : (large ? 15.0 : 13.5);
    final radius = BorderRadius.circular(small ? 10 : 13);
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox(
            width: iconSize - 1,
            height: iconSize - 1,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: iconSize, color: fg),
        if (busy || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.body(
              size: fontSize,
              color: fg,
              weight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: 7),
          Icon(trailingIcon, size: iconSize, color: fg),
        ],
      ],
    );

    final button = Material(
      color: bg,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: border)),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: small ? 12 : (large ? 22 : 16),
            vertical: small ? 8 : (large ? 14 : 11),
          ),
          child: child,
        ),
      ),
    );

    return Opacity(
      opacity: enabled || busy ? 1 : 0.45,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}
