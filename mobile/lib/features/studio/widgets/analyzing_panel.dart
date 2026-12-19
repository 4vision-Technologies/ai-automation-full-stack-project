import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/display_title.dart';
import '../../../core/widgets/pills.dart';

/// Phases shown while the Content DNA Engine reads a reference.
const List<String> kAnalysisSteps = [
  'Reading the profile and recent posts',
  'Extracting hooks and opening patterns',
  'Mapping storytelling structure and pacing',
  'Scoring the drivers behind virality',
  'Writing your Content DNA report',
];

/// "Reading the signal" panel: animated radar, progress track and the list of
/// analysis phases. Mirrors the web analyzing state of the reference form.
class AnalyzingPanel extends StatefulWidget {
  const AnalyzingPanel({
    super.key,
    required this.url,
    this.steps = kAnalysisSteps,
    this.complete = false,
  });

  final String url;
  final List<String> steps;

  /// When true every step is ticked and the track fills to 100%.
  final bool complete;

  @override
  State<AnalyzingPanel> createState() => _AnalyzingPanelState();
}

class _AnalyzingPanelState extends State<AnalyzingPanel> {
  int _phase = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 560), (timer) {
      if (!mounted || _phase >= widget.steps.length - 1) {
        timer.cancel();
        return;
      }
      setState(() => _phase++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final complete = widget.complete;
    final progress = complete ? 100.0 : math.min(92, 10 + _phase * 21).toDouble();
    final copy = _AnalyzingCopy(url: widget.url, steps: widget.steps, phase: _phase, complete: complete, progress: progress);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.line),
      ),
      child: Stack(
        children: [
          Positioned(
            left: -160,
            top: -140,
            width: 460,
            height: 460,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [AppColors.lime.withValues(alpha: 0.10), AppColors.lime.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 580) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: _Radar(size: 158)),
                      const SizedBox(height: 22),
                      copy,
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(30, 30, 34, 30),
                child: Row(
                  children: [
                    const _Radar(size: 176),
                    const SizedBox(width: 30),
                    Expanded(child: copy),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AnalyzingCopy extends StatelessWidget {
  const _AnalyzingCopy({
    required this.url,
    required this.steps,
    required this.phase,
    required this.complete,
    required this.progress,
  });

  final String url;
  final List<String> steps;
  final int phase;
  final bool complete;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Eyebrow('Reading the signal', icon: Icons.auto_awesome_rounded, color: AppColors.muted),
        const SizedBox(height: 12),
        const DisplayTitle('Deconstructing the content DNA…', size: 27),
        const SizedBox(height: 10),
        Text(
          url,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.45),
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 6,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0x1AFFFFFF)),
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: progress.clamp(0, 100)),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: (value / 100).clamp(0, 1),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [AppColors.lime, AppColors.cyan]),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StepBullet(done: complete || i < phase, active: i == phase && !complete),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    steps[i],
                    style: AppText.body(
                      size: 13.5,
                      color: (complete || i < phase)
                          ? AppColors.textSoft
                          : (i == phase ? AppColors.text : AppColors.muted2),
                      weight: i == phase && !complete ? FontWeight.w600 : FontWeight.w400,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StepBullet extends StatelessWidget {
  const _StepBullet({required this.done, required this.active});

  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (done) {
      return Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 13, color: AppColors.ink),
      );
    }
    if (active) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: Padding(
          padding: EdgeInsets.all(2.5),
          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime),
        ),
      );
    }
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.lineStrong),
      ),
    );
  }
}

class _Radar extends StatefulWidget {
  const _Radar({required this.size});

  final double size;

  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final core = size * 0.36;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          _ring(size * 0.4, AppColors.lime.withValues(alpha: 0.16)),
          _ring(size * 0.66, Colors.white.withValues(alpha: 0.08)),
          _ring(size, Colors.white.withValues(alpha: 0.07)),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Transform.rotate(angle: _controller.value * 2 * math.pi, child: child);
            },
            child: Container(
              width: size * 0.94,
              height: size * 0.94,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(
                  colors: [
                    AppColors.lime.withValues(alpha: 0),
                    AppColors.lime.withValues(alpha: 0),
                    AppColors.lime.withValues(alpha: 0.32),
                    AppColors.lime.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.62, 0.95, 1],
                ),
              ),
            ),
          ),
          Container(
            width: core,
            height: core,
            decoration: BoxDecoration(
              color: AppColors.panel2,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.lime.withValues(alpha: 0.5), width: 1.5),
              boxShadow: [
                BoxShadow(color: AppColors.lime.withValues(alpha: 0.22), blurRadius: 22, spreadRadius: 2),
              ],
            ),
            child: Icon(Icons.radar_rounded, size: core * 0.46, color: AppColors.lime),
          ),
          Positioned(
            left: size * 0.2,
            top: size * 0.26,
            child: _dot(5),
          ),
          Positioned(
            right: size * 0.16,
            top: size * 0.42,
            child: _dot(4),
          ),
          Positioned(
            left: size * 0.36,
            bottom: size * 0.14,
            child: _dot(4),
          ),
        ],
      ),
    );
  }

  Widget _ring(double diameter, Color color) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color)),
    );
  }

  Widget _dot(double diameter) {
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        color: AppColors.lime,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: AppColors.lime.withValues(alpha: 0.5), blurRadius: 8)],
      ),
    );
  }
}
