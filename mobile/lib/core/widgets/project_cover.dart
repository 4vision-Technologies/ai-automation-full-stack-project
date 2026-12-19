import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'studio_image.dart';
import 'text_fit.dart';

const double _coverWidth = 1280;
const double _coverHeight = 720;

/// On-device project cover (mirrors `mockCoverUrl` in the web mockup): palette
/// glow, rings, optional character card, brand lockup, niche kicker, fitted
/// title and footer chips. Painted on a fixed logical canvas and scaled.
class ProjectCover extends StatelessWidget {
  const ProjectCover({super.key, required this.project, this.borderRadius = 18});

  final ProjectSummary project;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final palette = project.palette ?? const <String>[];
    final accent = AppColors.fromHex(palette.isNotEmpty ? palette.first : null, fallback: AppColors.lime);
    final charSource = project.characterImage;
    final hasChar = hasImageSource(charSource);
    final titleMaxWidth = hasChar ? 770.0 : 1000.0;
    final title = project.title.trim().isEmpty ? 'New original' : project.title.trim();
    final niche = (project.niche ?? '').trim().isEmpty ? 'NEW ORIGINAL' : project.niche!.trim();

    final titleFit = fitText(
      text: title,
      maxWidth: titleMaxWidth,
      maxLines: 3,
      maxSize: 68,
      minSize: 40,
      style: (size) => AppText.serif(
        size: size,
        weight: FontWeight.w700,
        color: const Color(0xFFF6F2E8),
        height: 1,
        letterSpacing: -size * 0.015,
      ),
    );
    const lineHeight = 72.0;
    final titleTop = 268 + (titleFit.size < 68 ? (68 - titleFit.size) * 2 : 0.0);
    final underlineTop = titleTop + titleFit.lines * lineHeight - 30;
    final score = project.score ?? 0;

    final canvas = SizedBox(
      width: _coverWidth,
      height: _coverHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Background gradient.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF111419), Color(0xFF15181E), Color(0xFF1C2026)],
                  stops: [0, 0.62, 1],
                ),
              ),
            ),
          ),
          // Accent glow.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.578, -0.333),
                  radius: 560 / _coverHeight,
                  colors: [
                    accent.withValues(alpha: 0.42),
                    accent.withValues(alpha: 0.10),
                    accent.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
          ),
          // Bottom shade.
          Positioned(
            left: 0,
            right: 0,
            top: 420,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [const Color(0xFF07090C).withValues(alpha: 0), const Color(0xFF07090C).withValues(alpha: 0.72)],
                ),
              ),
            ),
          ),
          // Rings.
          const Positioned.fill(
            child: CustomPaint(
              painter: _CoverRingsPainter(center: Offset(1010, 360), innerRadius: 210, outerRadius: 300),
            ),
          ),
          // Character card.
          if (hasChar) ...[
            Positioned(
              left: 912,
              top: 190,
              width: 300,
              height: 392,
              child: _RoundPlate(color: accent.withValues(alpha: 0.94), radius: 34),
            ),
            Positioned(
              left: 893,
              top: 169,
              width: 314,
              height: 406,
              child: _RoundPlate(color: const Color(0xFF0B0C0E).withValues(alpha: 0.72), radius: 42),
            ),
            Positioned(
              left: 900,
              top: 176,
              width: 300,
              height: 392,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: StudioImage(source: charSource, fit: BoxFit.cover, alignment: Alignment.topCenter),
              ),
            ),
          ],
          // Brand lockup.
          const Positioned(
            left: 64,
            top: 56,
            width: 40,
            height: 40,
            child: CustomPaint(painter: _CoverBrandPainter()),
          ),
          Positioned(
            left: 120,
            top: 56,
            height: 40,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'ORIGYN',
                style: AppText.body(size: 23, weight: FontWeight.w700, color: const Color(0xFFF5F1E8), height: 1)
                    .copyWith(letterSpacing: 5),
              ),
            ),
          ),
          // Niche kicker.
          Positioned(
            left: 64,
            top: 178,
            width: hasChar ? 780 : 1152,
            child: Text(
              niche.toUpperCase(),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(size: 18, weight: FontWeight.w700, color: accent, height: 1).copyWith(letterSpacing: 4),
            ),
          ),
          // Title.
          Positioned(
            left: 64,
            top: titleTop,
            width: titleMaxWidth,
            child: Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppText.serif(
                size: titleFit.size,
                weight: FontWeight.w700,
                color: const Color(0xFFF6F2E8),
                height: lineHeight / titleFit.size,
                letterSpacing: -titleFit.size * 0.015,
              ),
            ),
          ),
          Positioned(
            left: 64,
            top: underlineTop,
            width: 100,
            height: 8,
            child: _RoundPlate(color: accent, radius: 4),
          ),
          // Footer chips.
          Positioned(
            left: 64,
            top: 640,
            width: 250,
            height: 38,
            child: Container(
              padding: const EdgeInsets.only(left: 22),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(19),
              ),
              child: Text(
                'ORIGYN ORIGINAL',
                style: AppText.body(size: 17, weight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.72), height: 1)
                    .copyWith(letterSpacing: 2.5),
              ),
            ),
          ),
          if (score > 0)
            Positioned(
              left: 330,
              top: 640,
              width: 168,
              height: 38,
              child: Container(
                padding: const EdgeInsets.only(left: 22),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Text(
                  'DNA SCORE $score',
                  style: AppText.body(size: 17, weight: FontWeight.w700, color: accent, height: 1).copyWith(letterSpacing: 2),
                ),
              ),
            ),
        ],
      ),
    );

    return RepaintBoundary(
      child: MediaQuery.withNoTextScaling(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: AspectRatio(
            aspectRatio: _coverWidth / _coverHeight,
            child: FittedBox(fit: BoxFit.contain, child: canvas),
          ),
        ),
      ),
    );
  }
}

class _RoundPlate extends StatelessWidget {
  const _RoundPlate({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
    );
  }
}

class _CoverBrandPainter extends CustomPainter {
  const _CoverBrandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      Paint()..color = AppColors.lime,
    );
    final path = Path()
      ..moveTo(13, 11)
      ..lineTo(27, 20)
      ..lineTo(13, 29)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF0B0C0E));
  }

  @override
  bool shouldRepaint(_CoverBrandPainter oldDelegate) => false;
}

class _CoverRingsPainter extends CustomPainter {
  const _CoverRingsPainter({required this.center, required this.innerRadius, required this.outerRadius});

  final Offset center;
  final double innerRadius;
  final double outerRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.14);
    final circumference = 2 * math.pi * outerRadius;
    final count = math.max(1, (circumference / 19).floor());
    final stepSweep = 19 / outerRadius;
    final dashSweep = 3 / outerRadius;
    final rect = Rect.fromCircle(center: center, radius: outerRadius);
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * stepSweep, dashSweep, false, dashPaint);
    }

    final solidPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.10);
    canvas.drawCircle(center, innerRadius, solidPaint);
  }

  @override
  bool shouldRepaint(_CoverRingsPainter oldDelegate) =>
      oldDelegate.center != center || oldDelegate.innerRadius != innerRadius || oldDelegate.outerRadius != outerRadius;
}
