import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Small uppercase mono label that sits above headings.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.label, {super.key, this.icon, this.color = AppColors.muted});

  final String label;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 7)],
        Flexible(
          child: Text(
            label.toUpperCase(),
            style: AppText.mono(size: 11, color: color, letterSpacing: 1.5),
          ),
        ),
      ],
    );
  }
}

/// Tiny uppercase label used inside cards.
class MicroLabel extends StatelessWidget {
  const MicroLabel(this.label, {super.key, this.icon, this.color = AppColors.muted2});

  final String label;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 5)],
        Flexible(
          child: Text(
            label.toUpperCase(),
            style: AppText.mono(size: 10, color: color, letterSpacing: 1.3),
          ),
        ),
      ],
    );
  }
}

/// Rounded status pill. [color] drives text, tint background and border.
class AppPill extends StatelessWidget {
  const AppPill(
    this.label, {
    super.key,
    this.color = AppColors.muted,
    this.icon,
    this.dark = false,
    this.busy = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool dark;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? AppColors.textSoft : color;
    final bg = dark ? AppColors.panel2 : color.withValues(alpha: 0.14);
    final border = dark ? AppColors.line : color.withValues(alpha: 0.3);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(strokeWidth: 1.6, color: fg),
            )
          else if (icon != null)
            Icon(icon, size: 12, color: fg),
          if (busy || icon != null) const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(size: 12, color: fg, weight: FontWeight.w600, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quiet hashtag / metadata chip.
class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.icon, this.quiet = false, this.color});

  final String label;
  final IconData? icon;
  final bool quiet;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? (quiet ? AppColors.muted2 : AppColors.muted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: quiet ? Colors.transparent : AppColors.panel2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: quiet ? AppColors.line : AppColors.lineStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(size: 11.5, color: fg, weight: FontWeight.w500, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Glowing status dot next to modes and live indicators.
class ModeDot extends StatelessWidget {
  const ModeDot({super.key, this.color = AppColors.muted, this.size = 8});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 8, spreadRadius: 1)],
      ),
    );
  }
}

/// Circular score gauge with the numeric score in the middle.
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.score,
    this.size = 152,
    this.strokeWidth = 9,
    this.color = AppColors.lime,
  });

  final int score;
  final double size;
  final double strokeWidth;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final value = score.clamp(0, 100);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ScoreRingPainter(progress: value / 100, color: color, strokeWidth: strokeWidth),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$value',
                style: AppText.serif(size: size * 0.25, weight: FontWeight.w700, height: 1),
              ),
              const SizedBox(height: 4),
              Text('/ 100', style: AppText.mono(size: 11, color: AppColors.muted, letterSpacing: 1)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  const _ScoreRingPainter({required this.progress, required this.color, required this.strokeWidth});

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = Colors.white.withValues(alpha: 0.09);
    canvas.drawCircle(center, radius, track);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0, 1),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_ScoreRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Row of colour swatches used for palettes and accents.
class PaletteDots extends StatelessWidget {
  const PaletteDots({super.key, required this.colors, this.size = 16, this.onTap});

  final List<String> colors;
  final double size;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final hex in colors)
          GestureDetector(
            onTap: onTap == null ? null : () => onTap!(hex),
            child: Tooltip(
              message: hex,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: AppColors.fromHex(hex),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Thin horizontal progress bar used for metrics and pillar shares.
class MetricBar extends StatelessWidget {
  const MetricBar({super.key, required this.value, this.color = AppColors.lime, this.height = 6});

  /// Progress on a 0–100 scale.
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fraction = (value / 100).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: Colors.white.withValues(alpha: 0.08),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: fraction,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
          ),
        ),
      ),
    );
  }
}

/// Inline error message shown under forms and panels.
class InlineError extends StatelessWidget {
  const InlineError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.error_outline_rounded, size: 16, color: AppColors.danger),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: AppText.body(size: 13, color: AppColors.danger, height: 1.45)),
        ),
      ],
    );
  }
}

/// Amber notice strip for destructive or state-changing actions.
class WarnStrip extends StatelessWidget {
  const WarnStrip(this.message, {super.key, this.icon = Icons.info_outline_rounded});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: AppColors.amber),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

/// Small square icon tile used in feature lists and library cards.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.color = AppColors.lime, this.size = 38});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}
