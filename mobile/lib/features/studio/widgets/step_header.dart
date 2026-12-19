import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/display_title.dart';
import '../../../core/widgets/pills.dart';

/// Standard step heading: eyebrow, display title with optional emphasis,
/// subtitle and an optional trailing note/action.
class StepHeader extends StatelessWidget {
  const StepHeader({
    super.key,
    required this.eyebrow,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String eyebrow;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(eyebrow, icon: icon),
        const SizedBox(height: 12),
        DisplayTitle(title, size: compact ? 29 : 36),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Text(subtitle!, style: AppText.body(size: 14.5, color: AppColors.muted, height: 1.62)),
          ),
        ],
      ],
    );
    if (trailing == null) return copy;
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [copy, const SizedBox(height: 14), trailing!],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: copy),
        const SizedBox(width: 20),
        trailing!,
      ],
    );
  }
}

/// "Next step" footer card with a short description and primary action.
class StepFooterBar extends StatelessWidget {
  const StepFooterBar({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.subtitle,
    this.icon = Icons.arrow_forward_rounded,
    this.busy = false,
    this.enabled = true,
    this.disabledHint,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final String actionLabel;
  final VoidCallback onAction;
  final IconData icon;
  final bool busy;
  final bool enabled;

  /// Tooltip shown when [enabled] is false (e.g. "Render a draft first").
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Eyebrow(eyebrow),
        const SizedBox(height: 5),
        Text(title, style: AppText.serif(size: 18, weight: FontWeight.w600, height: 1.25)),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(subtitle!, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.45)),
        ],
      ],
    );
    final button = AppButton(
      label: actionLabel,
      trailingIcon: busy ? null : icon,
      tone: AppButtonTone.primary,
      large: true,
      busy: busy,
      onPressed: enabled && !busy ? onAction : null,
    );
    final action = !enabled && disabledHint != null ? Tooltip(message: disabledHint!, child: button) : button;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [copy, const SizedBox(height: 14), action],
            );
          }
          return Row(
            children: [
              Expanded(child: copy),
              const SizedBox(width: 18),
              action,
            ],
          );
        },
      ),
    );
  }
}

/// Error card with a title, message and a single retry / recovery action.
class StepErrorPanel extends StatelessWidget {
  const StepErrorPanel({
    super.key,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.icon = Icons.error_outline_rounded,
    this.actionIcon = Icons.refresh_rounded,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final IconData icon;
  final IconData actionIcon;

  @override
  Widget build(BuildContext context) {
    final copy = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.dangerSoft,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
          ),
          child: Icon(icon, size: 20, color: AppColors.danger),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.serif(size: 20, weight: FontWeight.w600, height: 1.2)),
              const SizedBox(height: 6),
              Text(message, style: AppText.body(size: 13.5, color: AppColors.muted, height: 1.55)),
            ],
          ),
        ),
      ],
    );
    final button = AppButton(
      label: actionLabel,
      icon: actionIcon,
      tone: AppButtonTone.primary,
      small: true,
      onPressed: onAction,
    );
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [copy, const SizedBox(height: 14), Align(alignment: Alignment.centerLeft, child: button)],
            );
          }
          return Row(
            children: [Expanded(child: copy), const SizedBox(width: 16), button],
          );
        },
      ),
    );
  }
}

/// Small tinted note used beside step headings.
class StepAsideNote extends StatelessWidget {
  const StepAsideNote(this.message, {super.key, this.icon = Icons.auto_awesome_rounded});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: AppColors.lime),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(message, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.45)),
          ),
        ],
      ),
    );
  }
}
