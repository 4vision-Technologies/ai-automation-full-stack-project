import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Label text shown above form fields.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 13, color: AppColors.muted), const SizedBox(width: 5)],
        Flexible(
          child: Text(text, style: AppText.body(size: 12.5, color: AppColors.muted, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}

/// Groups a [FieldLabel] above any form control with the studio's spacing.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child, this.labelIcon});

  final String label;
  final Widget child;
  final IconData? labelIcon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label, icon: labelIcon),
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

/// Controller-driven text field styled like the web studio inputs.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    this.hint,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.textInputAction,
    this.prefixIcon,
    this.style,
  });

  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final IconData? prefixIcon;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      style: style ?? AppText.body(size: 14.5, color: AppColors.text, height: 1.4),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 19, color: AppColors.muted),
      ),
    );
  }
}

/// Initial-value text field for editors whose values come from immutable
/// snapshots (e.g. the storyboard editor). Re-create it with a new key when
/// the underlying snapshot is replaced.
class AppTextFormField extends StatelessWidget {
  const AppTextFormField({
    super.key,
    this.initialValue = '',
    this.hint,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.keyboardType,
    this.style,
    this.textCapitalization = TextCapitalization.none,
  });

  final String initialValue;
  final String? hint;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextStyle? style;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: initialValue,
      enabled: enabled,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      style: style ?? AppText.body(size: 14, color: AppColors.text, height: 1.45),
      decoration: InputDecoration(hintText: hint, counterText: ''),
    );
  }
}

/// Describes one choice inside [AppSelect].
class SelectOption<T> {
  const SelectOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Dropdown select with the studio's dark input styling.
class AppSelect<T> extends StatelessWidget {
  const AppSelect({
    super.key,
    required this.value,
    required this.options,
    this.onChanged,
    this.enabled = true,
    this.hint,
  });

  final T value;
  final List<SelectOption<T>> options;
  final ValueChanged<T>? onChanged;
  final bool enabled;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final hasValue = options.any((option) => option.value == value);
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.panel2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: hasValue ? value : null,
          isExpanded: true,
          hint: hint == null ? null : Text(hint!, style: AppText.body(size: 14, color: AppColors.muted2)),
          dropdownColor: AppColors.panel3,
          borderRadius: BorderRadius.circular(14),
          icon: const Icon(Icons.expand_more_rounded, color: AppColors.muted, size: 20),
          style: AppText.body(size: 14, color: AppColors.text),
          items: [
            for (final option in options)
              DropdownMenuItem<T>(
                value: option.value,
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 14, color: enabled ? AppColors.text : AppColors.muted),
                ),
              ),
          ],
          onChanged: enabled && onChanged != null ? (next) => onChanged!(next as T) : null,
        ),
      ),
    );
  }
}

/// One option for [AppSegmented].
class SegmentOption<T> {
  const SegmentOption({required this.value, required this.label, this.hint, this.icon});

  final T value;
  final String label;
  final String? hint;
  final IconData? icon;
}

/// Wrap-based segmented control: every option is a tappable tile showing a
/// label and an optional hint line. Wraps naturally on narrow screens.
class AppSegmented<T> extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.options,
    required this.value,
    this.onChanged,
    this.enabled = true,
  });

  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          _SegmentTile<T>(
            option: option,
            active: option.value == value,
            enabled: enabled,
            onTap: () => onChanged?.call(option.value),
          ),
      ],
    );
  }
}

class _SegmentTile<T> extends StatelessWidget {
  const _SegmentTile({
    required this.option,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final SegmentOption<T> option;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.lime : AppColors.textSoft;
    final radius = BorderRadius.circular(12);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: active ? AppColors.limeSoft : AppColors.panel2,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: active ? AppColors.lime.withValues(alpha: 0.55) : AppColors.line),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (option.icon != null) ...[
                      Icon(option.icon, size: 13, color: fg),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      option.label,
                      style: AppText.body(size: 12.5, color: fg, weight: FontWeight.w600, height: 1.2),
                    ),
                  ],
                ),
                if (option.hint != null) ...[
                  const SizedBox(height: 2),
                  Text(option.hint!, style: AppText.body(size: 10.5, color: AppColors.muted2, height: 1.2)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Material switch tinted with the lime accent.
class AppSwitch extends StatelessWidget {
  const AppSwitch({super.key, required this.value, this.onChanged, this.enabled = true});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Switch(
        value: value,
        onChanged: enabled ? onChanged : null,
        activeThumbColor: AppColors.ink,
        activeTrackColor: AppColors.lime,
        inactiveThumbColor: AppColors.muted,
        inactiveTrackColor: AppColors.panel3,
      ),
    );
  }
}

/// Small round icon button used for reorder / delete / navigation controls.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.danger = false,
    this.size = 34,
    this.iconSize = 16,
    this.filled = true,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool danger;
  final double size;
  final double iconSize;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = danger ? AppColors.danger : AppColors.textSoft;
    final button = Opacity(
      opacity: enabled ? 1 : 0.35,
      child: Material(
        color: filled ? AppColors.panel2 : Colors.white.withValues(alpha: 0.08),
        shape: CircleBorder(side: BorderSide(color: AppColors.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: iconSize, color: fg),
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
