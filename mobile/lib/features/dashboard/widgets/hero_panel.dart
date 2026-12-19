import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/display_title.dart';
import '../../../core/widgets/studio_image.dart';
import '../../../core/widgets/scene_frame.dart';
import '../../../data/models/models.dart';

/// Hero panel on the studio overview: quick-start URL form plus a phone
/// preview of the most complete project (or a branded fallback).
class HeroPanel extends StatelessWidget {
  const HeroPanel({
    super.key,
    required this.urlController,
    required this.onAnalyze,
    required this.samples,
    required this.onSample,
    required this.heroProject,
  });

  final TextEditingController urlController;
  final VoidCallback onAnalyze;
  final List<Sample> samples;
  final ValueChanged<String> onSample;
  final Project? heroProject;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 860;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.line),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: _HeroBackdrop()),
          Padding(
            padding: EdgeInsets.fromLTRB(compact ? 20 : 44, compact ? 26 : 42, compact ? 20 : 44, compact ? 26 : 42),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HeroCopy(
                        urlController: urlController,
                        onAnalyze: onAnalyze,
                        samples: samples,
                        onSample: onSample,
                        titleSize: 31,
                      ),
                      const SizedBox(height: 22),
                      SizedBox(height: 340, child: _HeroVisual(project: heroProject)),
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: _HeroCopy(
                          urlController: urlController,
                          onAnalyze: onAnalyze,
                          samples: samples,
                          onSample: onSample,
                          titleSize: 40,
                        ),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(width: 340, height: 390, child: _HeroVisual(project: heroProject)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _HeroBackdrop extends StatelessWidget {
  const _HeroBackdrop();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x0AFFFFFF), Color(0x02FFFFFF)],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.76, -0.6),
              radius: 0.95,
              colors: [AppColors.lime.withValues(alpha: 0.10), AppColors.lime.withValues(alpha: 0)],
              stops: const [0, 0.66],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.84, 1.2),
              radius: 0.75,
              colors: [AppColors.violet.withValues(alpha: 0.08), AppColors.violet.withValues(alpha: 0)],
              stops: const [0, 0.62],
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroCopy extends StatelessWidget {
  const _HeroCopy({
    required this.urlController,
    required this.onAnalyze,
    required this.samples,
    required this.onSample,
    required this.titleSize,
  });

  final TextEditingController urlController;
  final VoidCallback onAnalyze;
  final List<Sample> samples;
  final ValueChanged<String> onSample;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PulseDot(),
            SizedBox(width: 9),
            Text(
              'FROM REFERENCE TO RELEASE',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                color: AppColors.textSoft,
                height: 1.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        DisplayTitle('Paste a link.\nGet an *original* video.', size: titleSize),
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
            "Drop in a public YouTube, TikTok, Instagram or Facebook channel or video. We'll deconstruct what works and build something new that is entirely yours.",
            style: AppText.body(size: 14.5, color: AppColors.muted, height: 1.62),
          ),
        ),
        const SizedBox(height: 22),
        _HeroForm(controller: urlController, onAnalyze: onAnalyze),
        if (samples.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Try a sample:', style: AppText.body(size: 12.5, color: AppColors.muted2)),
              for (final sample in samples.take(3))
                InkWell(
                  onTap: () => onSample(sample.url),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      sample.label,
                      style: AppText.body(size: 12.5, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: AppColors.lime,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.lime.withValues(alpha: 0.10 + 0.16 * t),
                spreadRadius: 3 + 2.5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HeroForm extends StatelessWidget {
  const _HeroForm({required this.controller, required this.onAnalyze});

  final TextEditingController controller;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final field = Container(
      height: 54,
      padding: const EdgeInsets.only(left: 15, right: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0D10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          const Icon(Icons.link_rounded, size: 18, color: AppColors.muted),
          const SizedBox(width: 9),
          Expanded(
            child: TextField(
              controller: controller,
              onSubmitted: (_) => onAnalyze(),
              textInputAction: TextInputAction.go,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: AppText.body(size: 14, color: AppColors.text, height: 1.3),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Paste a channel or video URL…',
                hintStyle: AppText.body(size: 14, color: AppColors.muted2, height: 1.3),
              ),
            ),
          ),
          const SizedBox(width: 8),
          AppButton(
            label: 'Analyze link',
            trailingIcon: Icons.arrow_forward_rounded,
            tone: AppButtonTone.primary,
            onPressed: onAnalyze,
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 430) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 10),
              AppButton(
                label: 'Analyze link',
                trailingIcon: Icons.arrow_forward_rounded,
                tone: AppButtonTone.primary,
                large: true,
                expand: true,
                onPressed: onAnalyze,
              ),
            ],
          );
        }
        return field;
      },
    );
  }
}

class _HeroVisual extends StatelessWidget {
  const _HeroVisual({required this.project});

  final Project? project;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 280,
          height: 300,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [AppColors.lime.withValues(alpha: 0.30), AppColors.lime.withValues(alpha: 0)],
            ),
          ),
        ),
        Container(
          width: 330,
          height: 330,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.lime.withValues(alpha: 0.14)),
          ),
        ),
        Container(
          width: 450,
          height: 450,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
        ),
        Transform.rotate(
          angle: 3 * 3.141592653589793 / 180,
          child: Container(
            height: 318,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFF050607),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: Colors.white.withValues(alpha: 0.17)),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 40, offset: const Offset(0, 24)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(27),
              child: AspectRatio(
                aspectRatio: 9 / 16,
                child: _PhoneScreen(project: project),
              ),
            ),
          ),
        ),
        const Positioned(
          left: 0,
          top: 26,
          child: _FloatChip(icon: Icons.graphic_eq_rounded, label: 'Voiceover synced'),
        ),
        const Positioned(
          right: 0,
          top: 136,
          child: _FloatChip(icon: Icons.closed_caption_rounded, label: 'Captions styled'),
        ),
        const Positioned(
          left: 8,
          bottom: 16,
          child: _FloatChip(icon: Icons.movie_filter_rounded, label: '9:16 · Ready to post'),
        ),
      ],
    );
  }
}

class _PhoneScreen extends StatelessWidget {
  const _PhoneScreen({required this.project});

  final Project? project;

  @override
  Widget build(BuildContext context) {
    final current = project;
    final scenes = current?.script?.scenes ?? const <Scene>[];
    if (current != null && scenes.isNotEmpty) {
      return SceneFrame(
        project: current,
        scene: scenes.first,
        aspect: '9:16',
        borderRadius: 27,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        const Opacity(
          opacity: 0.85,
          child: StudioImage(source: 'assets/backgrounds/bg-2.jpg'),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x26050608), Color(0xD1050608)],
            ),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ORIGYN ORIGINAL',
                style: AppText.mono(size: 9, color: AppColors.lime, weight: FontWeight.w700, letterSpacing: 2),
              ),
              const SizedBox(height: 6),
              Text('Every signal becomes a story.', style: AppText.serif(size: 20, weight: FontWeight.w600, height: 1.12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _FloatChip extends StatelessWidget {
  const _FloatChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0F12).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.lineStrong),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.lime),
          const SizedBox(width: 6),
          Text(label, style: AppText.body(size: 11.5, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2)),
        ],
      ),
    );
  }
}
