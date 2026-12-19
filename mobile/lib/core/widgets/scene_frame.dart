import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/mock/presets/presets.dart';
import '../../data/models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'studio_image.dart';
import 'text_fit.dart';

/// Logical canvas layouts mirroring `src/mock/frames.ts`. Every frame is
/// painted on a fixed logical canvas and scaled to fit the available space.
class _FrameLayout {
  const _FrameLayout({
    required this.width,
    required this.height,
    required this.brandX,
    required this.brandY,
    required this.mark,
    required this.progressX,
    required this.progressY,
    required this.progressW,
    required this.kickerX,
    required this.kickerY,
    required this.headX,
    required this.headTop,
    required this.headMaxW,
    required this.headMaxLines,
    required this.headMaxSize,
    required this.headMinSize,
    required this.cardX,
    required this.cardY,
    required this.cardW,
    required this.cardH,
    required this.cardRadius,
    required this.captionX,
    required this.captionBottom,
    required this.captionW,
    required this.captionMaxSize,
    required this.captionMinSize,
    required this.captionMaxLines,
    required this.captionFourLineMaxSize,
    required this.footerY,
    required this.showMeta,
  });

  final double width;
  final double height;
  final double brandX;
  final double brandY;
  final double mark;
  final double progressX;
  final double progressY;
  final double progressW;
  final double kickerX;
  final double kickerY;
  final double headX;
  final double headTop;
  final double headMaxW;
  final int headMaxLines;
  final double headMaxSize;
  final double headMinSize;
  final double cardX;
  final double cardY;
  final double cardW;
  final double cardH;
  final double cardRadius;
  final double captionX;
  final double captionBottom;
  final double captionW;
  final double captionMaxSize;
  final double captionMinSize;
  final int captionMaxLines;
  final double? captionFourLineMaxSize;
  final double footerY;
  final bool showMeta;

  static const String _defaultAspect = '9:16';

  static const Map<String, _FrameLayout> _layouts = {
    '9:16': _FrameLayout(
      width: 1080,
      height: 1920,
      brandX: 64,
      brandY: 78,
      mark: 42,
      progressX: 64,
      progressY: 166,
      progressW: 952,
      kickerX: 64,
      kickerY: 284,
      headX: 64,
      headTop: 352,
      headMaxW: 952,
      headMaxLines: 3,
      headMaxSize: 112,
      headMinSize: 62,
      cardX: 570,
      cardY: 736,
      cardW: 444,
      cardH: 560,
      cardRadius: 44,
      captionX: 56,
      captionBottom: 1572,
      captionW: 968,
      captionMaxSize: 46,
      captionMinSize: 32,
      captionMaxLines: 4,
      captionFourLineMaxSize: 34,
      footerY: 1646,
      showMeta: true,
    ),
    '16:9': _FrameLayout(
      width: 1920,
      height: 1080,
      brandX: 80,
      brandY: 72,
      mark: 40,
      progressX: 80,
      progressY: 150,
      progressW: 1760,
      kickerX: 88,
      kickerY: 242,
      headX: 88,
      headTop: 308,
      headMaxW: 1080,
      headMaxLines: 3,
      headMaxSize: 108,
      headMinSize: 60,
      cardX: 1318,
      cardY: 200,
      cardW: 474,
      cardH: 640,
      cardRadius: 46,
      captionX: 80,
      captionBottom: 996,
      captionW: 1130,
      captionMaxSize: 44,
      captionMinSize: 30,
      captionMaxLines: 4,
      captionFourLineMaxSize: null,
      footerY: 1040,
      showMeta: true,
    ),
    '1:1': _FrameLayout(
      width: 1080,
      height: 1080,
      brandX: 56,
      brandY: 54,
      mark: 36,
      progressX: 56,
      progressY: 122,
      progressW: 968,
      kickerX: 58,
      kickerY: 214,
      headX: 58,
      headTop: 268,
      headMaxW: 632,
      headMaxLines: 4,
      headMaxSize: 88,
      headMinSize: 50,
      cardX: 716,
      cardY: 196,
      cardW: 306,
      cardH: 410,
      cardRadius: 38,
      captionX: 54,
      captionBottom: 1012,
      captionW: 972,
      captionMaxSize: 42,
      captionMinSize: 30,
      captionMaxLines: 4,
      captionFourLineMaxSize: null,
      footerY: 1052,
      showMeta: false,
    ),
  };

  static _FrameLayout of(String aspect) => _layouts[aspect] ?? _layouts[_defaultAspect]!;
}

Background? _findBackground(String id, List<Background>? extra) {
  if (extra != null) {
    for (final bg in extra) {
      if (bg.id == id) return bg;
    }
  }
  for (final bg in kBackgrounds) {
    if (bg.id == id) return bg;
  }
  return null;
}

/// Paints a storyboard scene on-device: graded background, character card,
/// brand kit, headline, expression pill, captions and footer.
class SceneFrame extends StatelessWidget {
  const SceneFrame({
    super.key,
    required this.project,
    required this.scene,
    this.aspect = '9:16',
    this.captions,
    this.grade,
    this.totalScenes,
    this.sceneIndex,
    this.backgrounds,
    this.borderRadius = 20,
  });

  final Project project;
  final Scene scene;
  final String aspect;

  /// Overrides the project edit settings when set.
  final bool? captions;
  final String? grade;
  final int? totalScenes;
  final int? sceneIndex;

  /// Optional config backgrounds; bundled presets are used as fallback.
  final List<Background>? backgrounds;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final layout = _FrameLayout.of(aspect);
    final scenes = project.script?.scenes ?? const <Scene>[];
    var index = sceneIndex ?? -1;
    if (index < 0) {
      index = scenes.indexWhere((item) => item.id == scene.id);
      if (index < 0) index = 0;
    }
    final total = (totalScenes != null && totalScenes! > 0) ? totalScenes! : math.max(1, scenes.length);
    final dnaPalette = project.dna?.palette ?? const <String>[];
    final palette = dnaPalette.isNotEmpty ? dnaPalette : const <String>['#D8FF5F', '#E0B070', '#1B1D22', '#F4EFE3'];
    final accent = AppColors.fromHex(project.character?.accent ?? palette.first, fallback: AppColors.lime);
    final settings = project.edit.settings;
    final effectiveGrade = grade ?? settings.colorGrade;
    final showCaptions = captions ?? settings.captions;
    final rawCreator = project.reference.creator.trim();
    final creator = rawCreator.isEmpty ? 'Original' : rawCreator;
    final bg = _findBackground(scene.bgKey, backgrounds);
    final charSource = characterImageSource(project.character);

    // Headline.
    final headText = scene.onScreenText.trim().isNotEmpty
        ? scene.onScreenText.trim()
        : (scene.title.trim().isNotEmpty ? scene.title.trim() : 'The big idea');
    final headFit = fitText(
      text: headText,
      maxWidth: layout.headMaxW,
      maxLines: layout.headMaxLines,
      maxSize: layout.headMaxSize,
      minSize: layout.headMinSize,
      style: (size) => AppText.serif(
        size: size,
        weight: FontWeight.w700,
        color: const Color(0xFFF6F2E8),
        height: 1.03,
        letterSpacing: -size * 0.012,
      ),
    );
    final headlineBottom = layout.headTop + headFit.lines * headFit.size * 1.03;

    // Expression pill.
    final exprSource = scene.expression.trim().isNotEmpty
        ? scene.expression.trim()
        : (project.character?.expression ?? 'Grounded');
    final pillText = 'EXPRESSION · ${exprSource.toUpperCase()}';
    final pillStyle = AppText.body(size: 19, weight: FontWeight.w700, color: accent, height: 1).copyWith(
      letterSpacing: 2,
    );
    final pillPainter = TextPainter(
      text: TextSpan(text: pillText, style: pillStyle),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final pillW = math.max(226.0, (pillPainter.width + 56).roundToDouble());
    pillPainter.dispose();
    const pillH = 50.0;
    final pillLeft = layout.cardX + layout.cardW - pillW + 6;
    final pillTop = layout.cardY + layout.cardH - pillH / 2 - 2;

    // Captions.
    final vo = scene.vo.trim();
    _CaptionLayout? captionLayout;
    if (showCaptions && vo.isNotEmpty) {
      TextStyle capStyle(double size) => AppText.body(
            size: size,
            weight: FontWeight.w700,
            color: Colors.white,
            height: 1.26,
          );
      const capHeight = 1.26;
      final maxWidth = layout.captionW - 96;
      var fit = fitText(
        text: vo,
        maxWidth: maxWidth,
        maxLines: layout.captionMaxLines,
        maxSize: layout.captionMaxSize,
        minSize: layout.captionMinSize,
        style: capStyle,
      );
      final fourLineMax = layout.captionFourLineMaxSize;
      if (fit.lines > 3 && fourLineMax != null && fit.size > fourLineMax) {
        fit = fitText(
          text: vo,
          maxWidth: maxWidth,
          maxLines: layout.captionMaxLines,
          maxSize: fourLineMax,
          minSize: layout.captionMinSize,
          style: capStyle,
        );
      }
      final lineHeight = fit.size * capHeight;
      final boxH = fit.lines * lineHeight + 56;
      captionLayout = _CaptionLayout(
        text: vo,
        style: capStyle(fit.size),
        top: layout.captionBottom - boxH,
        height: boxH,
      );
    }

    final sceneNumber = index + 1;
    final progressFill = math.max(12.0, (layout.progressW * sceneNumber / total).roundToDouble());
    final characterName = (project.character?.name.trim().isNotEmpty ?? false)
        ? project.character!.name.trim()
        : 'Your character';
    final initial = characterName.isEmpty ? 'O' : characterName[0].toUpperCase();
    final kicker = 'SCENE ${_pad(sceneNumber)}  ·  ${(scene.label.trim().isEmpty ? 'The story' : scene.label.trim()).toUpperCase()}';

    final canvas = SizedBox(
      width: layout.width,
      height: layout.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Background.
          Positioned.fill(
            child: _BackgroundLayer(source: bg?.assetPath, palette: palette, grade: effectiveGrade),
          ),
          // 2. Shade + accent glow.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF07090C).withValues(alpha: 0.72),
                    const Color(0xFF07090C).withValues(alpha: 0.16),
                    const Color(0xFF07090C).withValues(alpha: 0.30),
                    const Color(0xFF07090C).withValues(alpha: 0.90),
                  ],
                  stops: const [0, 0.34, 0.72, 1],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.56, 0),
                  radius: 0.56 * layout.width / math.min(layout.width, layout.height),
                  colors: [accent.withValues(alpha: 0.26), accent.withValues(alpha: 0)],
                  stops: const [0, 1],
                ),
              ),
            ),
          ),
          // 3. Rings.
          Positioned.fill(
            child: CustomPaint(
              painter: _RingsPainter(
                center: Offset(layout.cardX + layout.cardW / 2, layout.cardY + layout.cardH / 2),
                innerRadius: (layout.cardW * 0.78).roundToDouble(),
                outerRadius: (layout.cardW * 0.92).roundToDouble(),
                accent: accent,
              ),
            ),
          ),
          // 4. Character plates.
          Positioned(
            left: layout.cardX - 8 + 14,
            top: layout.cardY - 8 + 14,
            width: layout.cardW + 16,
            height: layout.cardH + 16,
            child: _Plate(color: accent.withValues(alpha: 0.94), radius: layout.cardRadius + 10),
          ),
          Positioned(
            left: layout.cardX - 9,
            top: layout.cardY - 9,
            width: layout.cardW + 18,
            height: layout.cardH + 18,
            child: _Plate(color: const Color(0xFF0B0C0E).withValues(alpha: 0.72), radius: layout.cardRadius + 10),
          ),
          // 5. Character card.
          Positioned(
            left: layout.cardX,
            top: layout.cardY,
            width: layout.cardW,
            height: layout.cardH,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(layout.cardRadius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (charSource != null) ...[
                    StudioImage(source: charSource, fit: BoxFit.cover, alignment: Alignment.topCenter),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withValues(alpha: 0.08),
                            Colors.black.withValues(alpha: 0.24),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    const ColoredBox(color: Color(0xFF15171B)),
                    Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: layout.cardH * 0.08),
                        child: Text(
                          initial,
                          textAlign: TextAlign.center,
                          style: AppText.serif(
                            size: layout.cardH * 0.42,
                            weight: FontWeight.w700,
                            color: accent,
                            height: 1,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // 6. Brand lockup + scene counter.
          Positioned(
            left: layout.brandX,
            top: layout.brandY,
            width: layout.mark,
            height: layout.mark,
            child: CustomPaint(painter: _BrandMarkPainter(color: accent)),
          ),
          Positioned(
            left: layout.brandX + layout.mark + 16,
            top: layout.brandY,
            height: layout.mark,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'ORIGYN',
                style: AppText.body(size: layout.mark * 0.56, weight: FontWeight.w700, color: const Color(0xFFF5F1E8), height: 1)
                    .copyWith(letterSpacing: layout.mark * 0.16),
              ),
            ),
          ),
          Positioned(
            left: layout.width - layout.brandX - 132,
            top: layout.brandY + (layout.mark - (layout.mark * 0.94).roundToDouble()) / 2,
            width: 132,
            height: (layout.mark * 0.94).roundToDouble(),
            child: _SceneChip(label: '${_pad(sceneNumber)} / ${_pad(total)}'),
          ),
          // 7. Progress rail.
          Positioned(
            left: layout.progressX,
            top: layout.progressY - 2,
            width: layout.progressW,
            height: 8,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 4,
                  height: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: progressFill,
                  height: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              ],
            ),
          ),
          // 8. Kicker.
          Positioned(
            left: layout.kickerX,
            top: layout.kickerY - 15,
            width: 34,
            height: 3,
            child: ColoredBox(color: accent),
          ),
          Positioned(
            left: layout.kickerX + 46,
            top: layout.kickerY - 29,
            width: layout.width - layout.kickerX - 46 - layout.brandX,
            child: Text(
              kicker,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(size: 22, weight: FontWeight.w700, color: accent, height: 1).copyWith(letterSpacing: 4),
            ),
          ),
          // 9. Headline + accent underline.
          Positioned(
            left: layout.headX,
            top: layout.headTop,
            width: layout.headMaxW,
            child: Text(
              headText,
              maxLines: layout.headMaxLines,
              overflow: TextOverflow.ellipsis,
              style: AppText.serif(
                size: headFit.size,
                weight: FontWeight.w700,
                color: const Color(0xFFF6F2E8),
                height: 1.03,
                letterSpacing: -headFit.size * 0.012,
              ),
            ),
          ),
          Positioned(
            left: layout.headX,
            top: headlineBottom + 10,
            width: 118,
            height: 10,
            child: _Plate(color: accent, radius: 5),
          ),
          // 10. Meta line (vertical + landscape only).
          if (layout.showMeta) ...[
            Positioned(
              left: layout.headX,
              top: headlineBottom + 58,
              width: 320,
              height: 1.5,
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.18)),
            ),
            Positioned(
              left: layout.headX,
              top: headlineBottom + 58 + 20,
              child: Text(
                'WITH ${characterName.toUpperCase()}',
                maxLines: 1,
                style: AppText.body(
                  size: 19,
                  weight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.58),
                  height: 1,
                ).copyWith(letterSpacing: 3),
              ),
            ),
            Positioned(
              left: layout.headX,
              top: headlineBottom + 58 + 50,
              width: layout.headMaxW,
              child: Text(
                scene.camera.trim().isEmpty ? 'Cinematic frame' : scene.camera.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body(size: 21, color: Colors.white.withValues(alpha: 0.72), height: 1.1),
              ),
            ),
          ],
          // 11. Expression pill.
          Positioned(
            left: pillLeft,
            top: pillTop,
            width: pillW,
            height: pillH,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF0B0C0E),
                borderRadius: BorderRadius.circular(pillH / 2),
                border: Border.all(color: accent.withValues(alpha: 0.72), width: 2),
              ),
              child: Text(pillText, maxLines: 1, softWrap: false, style: pillStyle),
            ),
          ),
          // 12. Captions.
          if (captionLayout != null)
            Positioned(
              left: layout.captionX,
              top: captionLayout.top,
              width: layout.captionW,
              height: captionLayout.height,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF08090B).withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 2),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 26,
                      width: 6,
                      height: captionLayout.height - 52,
                      child: _Plate(color: accent, radius: 3),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(48, 28, 48, 28),
                        child: Center(
                          child: Text(
                            captionLayout.text,
                            textAlign: TextAlign.center,
                            maxLines: layout.captionMaxLines,
                            overflow: TextOverflow.ellipsis,
                            style: captionLayout.style,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // 13. Footer.
          Positioned(
            left: layout.brandX,
            top: layout.footerY - 16,
            child: Text(
              'ORIGYN ORIGINAL',
              style: AppText.body(
                size: 18,
                weight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.48),
                height: 1,
              ).copyWith(letterSpacing: 3),
            ),
          ),
          Positioned(
            right: layout.brandX,
            top: layout.footerY - 16,
            child: Text(
              creator.toUpperCase(),
              style: AppText.body(
                size: 18,
                color: Colors.white.withValues(alpha: 0.48),
                height: 1,
              ).copyWith(letterSpacing: 1.5),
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
            aspectRatio: layout.width / layout.height,
            child: FittedBox(fit: BoxFit.contain, child: canvas),
          ),
        ),
      ),
    );
  }
}

class _CaptionLayout {
  const _CaptionLayout({required this.text, required this.style, required this.top, required this.height});

  final String text;
  final TextStyle style;
  final double top;
  final double height;
}

String _pad(int value) => value.toString().padLeft(2, '0');

class _Plate extends StatelessWidget {
  const _Plate({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
    );
  }
}

class _SceneChip extends StatelessWidget {
  const _SceneChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        return Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF0B0C0E).withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(h / 2),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1.5),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: AppText.body(size: h * 0.4, weight: FontWeight.w700, color: Colors.white, height: 1).copyWith(
              letterSpacing: 2,
            ),
          ),
        );
      },
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Painters + background layer                                                */
/* -------------------------------------------------------------------------- */

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final mark = size.width;
    final rect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular((mark * 0.3).roundToDouble()));
    canvas.drawRRect(rect, Paint()..color = color);
    final px = mark * 0.34;
    final path = Path()
      ..moveTo(px, mark * 0.27)
      ..lineTo(px + mark * 0.34, mark * 0.5)
      ..lineTo(px, mark * 0.73)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF0B0C0E));
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => oldDelegate.color != color;
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter({
    required this.center,
    required this.innerRadius,
    required this.outerRadius,
    required this.accent,
  });

  final Offset center;
  final double innerRadius;
  final double outerRadius;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent.withValues(alpha: 0.24);
    _dashedCircle(canvas, center, innerRadius, dashPaint, dashLength: 3, gap: 14);

    final solidPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.10);
    canvas.drawCircle(center, outerRadius, solidPaint);
  }

  void _dashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint, {
    required double dashLength,
    required double gap,
  }) {
    if (radius <= 0) return;
    final circumference = 2 * math.pi * radius;
    final count = math.max(1, (circumference / (dashLength + gap)).floor());
    final stepSweep = (dashLength + gap) / radius;
    final dashSweep = dashLength / radius;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < count; i++) {
      canvas.drawArc(rect, i * stepSweep, dashSweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.innerRadius != innerRadius ||
      oldDelegate.outerRadius != outerRadius ||
      oldDelegate.accent != accent;
}

/// Paints the graded background image (or a palette gradient fallback) with
/// the same brightness/saturation + soft-light tint treatment as the canvas.
class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer({required this.source, required this.palette, required this.grade});

  final String? source;
  final List<String> palette;
  final String grade;

  @override
  Widget build(BuildContext context) {
    if (source == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.fromHex(palette.length > 2 ? palette[2] : null, fallback: const Color(0xFF14161A)),
              const Color(0xFF101218),
              AppColors.fromHex(palette.isNotEmpty ? palette.first : null, fallback: AppColors.lime),
            ],
            stops: const [0, 0.6, 1],
          ),
        ),
      );
    }

    Widget layer = ColorFiltered(
      colorFilter: ColorFilter.matrix(_gradeMatrix(grade)),
      child: Image.asset(
        source!,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => const ColoredBox(color: Color(0xFF101218)),
      ),
    );
    final tint = _gradeTint(grade);
    if (tint != null) {
      layer = ColorFiltered(colorFilter: ColorFilter.mode(tint, BlendMode.softLight), child: layer);
    }
    final flat = _gradeFlat(grade);
    return Stack(
      fit: StackFit.expand,
      children: [
        layer,
        if (flat != null) ColoredBox(color: flat),
        ColoredBox(color: const Color(0xFF06080A).withValues(alpha: 0.2)),
      ],
    );
  }
}

Color? _gradeTint(String grade) {
  switch (grade) {
    case 'vivid':
      return const Color(0xFFD8FF5F).withValues(alpha: 0.10);
    case 'teal':
      return const Color(0xFF00949E).withValues(alpha: 0.24);
    case 'noir':
    case 'none':
      return null;
    default:
      return const Color(0xFFFF8A3E).withValues(alpha: 0.20);
  }
}

Color? _gradeFlat(String grade) {
  switch (grade) {
    case 'noir':
      return const Color(0xFF0A0C10).withValues(alpha: 0.34);
    case 'none':
      return const Color(0xFF06080A).withValues(alpha: 0.14);
    default:
      return null;
  }
}

/// Saturation + brightness matrix matching the canvas `ctx.filter` values.
List<double> _gradeMatrix(String grade) {
  var saturation = 1.0;
  var brightness = 0.86;
  switch (grade) {
    case 'noir':
      saturation = 0;
    case 'vivid':
      saturation = 1.28;
    case 'teal':
      saturation = 1.02;
      brightness = 0.84;
    default:
      break;
  }
  const lumR = 0.2126;
  const lumG = 0.7152;
  const lumB = 0.0722;
  final inv = 1 - saturation;
  final r = lumR * inv;
  final g = lumG * inv;
  final b = lumB * inv;
  return [
    (r + saturation) * brightness, g * brightness, b * brightness, 0, 0,
    r * brightness, (g + saturation) * brightness, b * brightness, 0, 0,
    r * brightness, g * brightness, (b + saturation) * brightness, 0, 0,
    0, 0, 0, 1, 0,
  ];
}
