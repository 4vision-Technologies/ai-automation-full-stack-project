import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'app_card.dart';

/// Pulsing orbit rings with a glowing icon — shared by the analysis, writing,
/// building and rendering panels.
class WritingOrbit extends StatefulWidget {
  const WritingOrbit({super.key, this.icon = Icons.auto_awesome_rounded, this.size = 112, this.iconSize = 22});

  final IconData icon;
  final double size;
  final double iconSize;

  @override
  State<WritingOrbit> createState() => _WritingOrbitState();
}

class _WritingOrbitState extends State<WritingOrbit> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _pulse(double t) => 0.35 + 0.65 * math.sin(t * math.pi).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final small = widget.size < 100;
    final ringBInset = small ? 14.0 : 18.0;
    final coreSize = small ? 40.0 : 54.0;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final pulseA = _pulse(t);
          final pulseB = _pulse((t + 0.208) % 1);
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: pulseA,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.fromBorderSide(
                        BorderSide(color: Color(0x38D8FF5F)),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.all(ringBInset),
                  child: Opacity(
                    opacity: pulseB,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.fromBorderSide(
                          BorderSide(color: Color(0x57D8FF5F)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child!,
            ],
          );
        },
        child: Container(
          width: coreSize,
          height: coreSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.lime.withValues(alpha: 0.14),
            border: Border.all(color: AppColors.lime.withValues(alpha: 0.42)),
            boxShadow: [BoxShadow(color: AppColors.lime.withValues(alpha: 0.26), blurRadius: 34)],
          ),
          child: Icon(widget.icon, size: widget.iconSize, color: AppColors.lime),
        ),
      ),
    );
  }
}

/// Centered progress card with an orbit, title, progress bar and optional
/// checklist. Used while analysis, writing, building or rendering runs.
class BusyPanel extends StatelessWidget {
  const BusyPanel({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.auto_awesome_rounded,
    this.progress,
    this.note,
    this.steps = const [],
    this.activeStep = 0,
    this.compactOrbit = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;

  /// Progress on a 0–100 scale. Hidden when null.
  final double? progress;
  final String? note;
  final List<String> steps;
  final int activeStep;
  final bool compactOrbit;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        WritingOrbit(
          icon: icon,
          size: compactOrbit ? 84 : 112,
          iconSize: compactOrbit ? 18 : 22,
        ),
        SizedBox(height: compactOrbit ? 14 : 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppText.serif(size: compactOrbit ? 26 : 29, weight: FontWeight.w600, height: 1.15),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: AppText.body(size: 13.5, color: AppColors.muted, height: 1.58),
            ),
          ),
        ],
        if (progress != null) ...[
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (progress! / 100).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation(AppColors.lime),
              ),
            ),
          ),
        ],
        if (steps.isNotEmpty) ...[
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              children: [
                for (var i = 0; i < steps.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 9),
                    child: _BusyStepRow(
                      label: steps[i],
                      index: i,
                      done: i < activeStep,
                      active: i == activeStep,
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (note != null && note!.isNotEmpty) ...[
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Text(
              note!,
              textAlign: TextAlign.center,
              style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.5),
            ),
          ),
        ],
      ],
    );

    return AppCard(
      radius: 26,
      padding: EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: RadialGradient(
            center: const Alignment(0, -1),
            radius: 1.15,
            colors: [AppColors.lime.withValues(alpha: 0.08), AppColors.lime.withValues(alpha: 0)],
            stops: const [0, 1],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 46, 22, 40),
          child: Center(child: content),
        ),
      ),
    );
  }
}

class _BusyStepRow extends StatelessWidget {
  const _BusyStepRow({
    required this.label,
    required this.index,
    required this.done,
    required this.active,
  });

  final String label;
  final int index;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Color fg;
    if (active) {
      fg = AppColors.text;
    } else if (done) {
      fg = AppColors.muted;
    } else {
      fg = AppColors.muted2;
    }
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done || active ? AppColors.lime.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.04),
            border: Border.all(
              color: done || active
                  ? AppColors.lime.withValues(alpha: active ? 0.42 : 0.28)
                  : Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 12, color: AppColors.lime)
              : Text(
                  '${index + 1}',
                  style: AppText.mono(
                    size: 10,
                    color: active ? AppColors.lime : AppColors.muted2,
                    weight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            label,
            style: AppText.body(
              size: 13,
              color: fg,
              weight: active ? FontWeight.w600 : FontWeight.w400,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
