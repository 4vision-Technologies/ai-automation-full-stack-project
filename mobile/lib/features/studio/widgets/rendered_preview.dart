import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/mock_player.dart';
import '../../../core/widgets/scene_frame.dart';
import '../../../data/models/models.dart';

/// True for simulated media URLs produced by the mock engines.
bool isMockMediaUrl(String? url) => (url ?? '').startsWith('mock:');

/// Plays simulated (`mock:`) renders on-device with [MockPlayer] and falls
/// back to a poster frame for real render URLs until a native video player is
/// wired in.
class RenderedPreview extends StatelessWidget {
  const RenderedPreview({
    super.key,
    required this.project,
    required this.url,
    this.aspect = '9:16',
    this.settings,
    this.borderRadius = 22,
    this.autoPlay = false,
  });

  final Project project;
  final String url;
  final String aspect;
  final EditSettings? settings;
  final double borderRadius;
  final bool autoPlay;

  @override
  Widget build(BuildContext context) {
    if (isMockMediaUrl(url)) {
      return MockPlayer(
        key: ValueKey(url),
        project: project,
        aspect: aspect,
        settings: settings,
        autoPlay: autoPlay,
        borderRadius: borderRadius,
      );
    }
    return _PosterFallback(
      project: project,
      aspect: aspect,
      borderRadius: borderRadius,
      grade: settings?.colorGrade,
      captions: settings?.captions,
    );
  }
}

class _PosterFallback extends StatelessWidget {
  const _PosterFallback({
    required this.project,
    required this.aspect,
    required this.borderRadius,
    required this.grade,
    required this.captions,
  });

  final Project project;
  final String aspect;
  final double borderRadius;
  final String? grade;
  final bool? captions;

  double get _ratio {
    switch (aspect) {
      case '16:9':
        return 16 / 9;
      case '1:1':
        return 1;
      default:
        return 9 / 16;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scenes = project.script?.scenes ?? const <Scene>[];
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: AspectRatio(
        aspectRatio: _ratio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (scenes.isNotEmpty)
              SceneFrame(
                project: project,
                scene: scenes.first,
                aspect: aspect,
                captions: captions,
                grade: grade,
                sceneIndex: 0,
                totalScenes: scenes.length,
                borderRadius: 0,
              )
            else
              const ColoredBox(color: Color(0xFF050607)),
            ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.55),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
                      ),
                      child: const Icon(Icons.play_arrow_rounded, size: 32, color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Rendered video ready',
                      textAlign: TextAlign.center,
                      style: AppText.body(size: 12.5, weight: FontWeight.w600, color: Colors.white, height: 1.3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Poster shown — open the render URL to play the file.',
                      textAlign: TextAlign.center,
                      style: AppText.body(size: 11, color: Colors.white.withValues(alpha: 0.7), height: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
