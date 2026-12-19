import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'scene_frame.dart';

class _Mark {
  const _Mark(this.start, this.end);

  final double start;
  final double end;

  double get duration => end - start;
}

/// Simulated video player for mock mode: steps through the storyboard scene
/// by scene, painting each frame on-device with gentle Ken Burns motion. It
/// stands in for a real `<video>` element until the render backend is wired.
class MockPlayer extends StatefulWidget {
  const MockPlayer({
    super.key,
    required this.project,
    this.aspect = '9:16',
    this.settings,
    this.autoPlay = false,
    this.borderRadius = 22,
  });

  final Project project;
  final String aspect;

  /// Overrides the project edit settings when set.
  final EditSettings? settings;
  final bool autoPlay;
  final double borderRadius;

  @override
  State<MockPlayer> createState() => _MockPlayerState();
}

class _MockPlayerState extends State<MockPlayer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _playing = false;
  double _total = 0;
  List<_Mark> _marks = const [];
  String _timelineKey = '';

  List<Scene> get _scenes => widget.project.script?.scenes ?? const <Scene>[];
  EditSettings get _effective => widget.settings ?? widget.project.edit.settings;
  double get _time => _total <= 0 ? 0 : _controller.value * _total;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))
      ..addListener(_onTick)
      ..addStatusListener(_onStatus);
    _syncTimeline(autoPlay: widget.autoPlay);
  }

  @override
  void didUpdateWidget(covariant MockPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final key = _scenes.map((scene) => '${scene.id}@${scene.duration}@${scene.bgKey}').join('|');
    if (key != _timelineKey) {
      final wasPlaying = _playing;
      _syncTimeline(autoPlay: false);
      if (wasPlaying && _total > 0) {
        _playing = true;
        _controller.forward(from: _controller.value.clamp(0.0, 0.999));
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncTimeline({required bool autoPlay}) {
    final scenes = _scenes;
    var acc = 0.0;
    final marks = <_Mark>[];
    for (final scene in scenes) {
      final duration = scene.duration < 0.8 ? 0.8 : scene.duration;
      marks.add(_Mark(acc, acc + duration));
      acc += duration;
    }
    _marks = marks;
    _total = acc;
    _timelineKey = scenes.map((scene) => '${scene.id}@${scene.duration}@${scene.bgKey}').join('|');
    _controller.duration = Duration(milliseconds: math.max(1, (_total * 1000).round()));
    if (_total <= 0) {
      _playing = false;
      _controller.stop();
      _controller.value = 0;
    } else if (autoPlay && !_playing) {
      _playing = true;
      _controller.forward(from: 0);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  void _onStatus(AnimationStatus status) {
    // Loop playback until the user pauses.
    if (status == AnimationStatus.completed && _playing && _total > 0) {
      _controller.forward(from: 0);
    }
  }

  void _playFromCurrent() {
    if (_total <= 0) return;
    final remainingMs = math.max(1, ((1 - _controller.value) * _total * 1000).round());
    _controller.animateTo(1, duration: Duration(milliseconds: remainingMs));
  }

  void _toggle() {
    if (_total <= 0) return;
    setState(() {
      if (_playing) {
        _playing = false;
        _controller.stop();
      } else {
        _playing = true;
        if (_controller.value >= 0.999) {
          _controller.forward(from: 0);
        } else {
          _playFromCurrent();
        }
      }
    });
  }

  void _restart() {
    if (_total <= 0) return;
    setState(() {
      _playing = false;
      _controller.stop();
      _controller.value = 0;
    });
  }

  void _seek(double next) {
    if (_total <= 0) return;
    final clamped = next.clamp(0.0, _total).toDouble();
    _controller.stop();
    _controller.value = (clamped / _total).clamp(0.0, 1.0);
    if (_playing) _playFromCurrent();
  }

  int _activeIndex(double time) {
    if (_marks.isEmpty) return 0;
    for (var i = 0; i < _marks.length; i++) {
      if (time < _marks[i].end - 0.001) return i;
    }
    return _marks.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final scenes = _scenes;
    final effective = _effective;
    final aspectRatio = widget.aspect == '16:9' ? 16 / 9 : (widget.aspect == '1:1' ? 1.0 : 9 / 16);
    final time = _time;
    final index = _activeIndex(time);
    final scene = scenes.isEmpty ? null : scenes[index];

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ColoredBox(
          color: const Color(0xFF050607),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (scene != null)
                _buildScene(scene, index, effective)
              else
                Center(
                  child: Text('No scenes to preview', style: AppText.body(size: 13, color: AppColors.muted2)),
                ),
              Positioned(left: 12, top: 12, child: _badge('Simulated preview')),
              if (scene != null)
                Positioned(
                  left: 12,
                  top: 42,
                  right: 12,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _badge(
                      'Scene ${(index + 1).toString().padLeft(2, '0')} · ${scene.label}',
                    ),
                  ),
                ),
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggle,
                  child: _playing ? const SizedBox.shrink() : Center(child: _BigPlay(visible: scene != null)),
                ),
              ),
              Positioned(left: 0, right: 0, bottom: 0, child: _bar(time)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScene(Scene scene, int index, EditSettings effective) {
    final frame = SceneFrame(
      project: widget.project,
      scene: scene,
      aspect: widget.aspect,
      sceneIndex: index,
      totalScenes: _scenes.length,
      captions: effective.captions,
      grade: effective.colorGrade,
      borderRadius: 0,
    );
    final subtle = effective.motion == 'subtle';
    final zoom = subtle ? 0.03 : 0.06;
    final panFraction = subtle ? 0.014 : 0.03;
    return Positioned.fill(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _controller,
          child: frame,
          builder: (context, child) {
            final mark = _marks[index];
            final local = mark.duration <= 0 ? 0.0 : ((_time - mark.start) / mark.duration).clamp(0.0, 1.0);
            final t = Curves.easeInOut.transform(local);
            var scale = 1.0;
            var pan = 0.0;
            switch (scene.motion) {
              case SceneMotion.pullOut:
                scale = 1 + zoom * (1 - t);
              case SceneMotion.panLeft:
                scale = 1 + zoom * 0.6;
                pan = panFraction * (1 - 2 * t);
              case SceneMotion.panRight:
                scale = 1 + zoom * 0.6;
                pan = -panFraction * (1 - 2 * t);
              default:
                scale = 1 + zoom * t;
            }
            Widget result = child!;
            if (pan != 0) result = FractionalTranslation(translation: Offset(pan, 0), child: result);
            if (scale != 1) result = Transform.scale(scale: scale, child: result);
            return result;
          },
        ),
      ),
    );
  }

  Widget _badge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.body(size: 10.5, weight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.82), height: 1.1),
      ),
    );
  }

  Widget _bar(double time) {
    final maxValue = _total > 0 ? _total : 0.1;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 30, 10, 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.8)],
        ),
      ),
      child: Row(
        children: [
          _BarButton(
            icon: _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            tooltip: _playing ? 'Pause' : 'Play',
            onTap: _toggle,
          ),
          _BarButton(icon: Icons.replay_rounded, tooltip: 'Restart preview', onTap: _restart),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '${formatTime(time)} / ${formatTime(_total)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.mono(size: 11, color: Colors.white.withValues(alpha: 0.84), letterSpacing: 0.4),
            ),
          ),
          Expanded(
            flex: 3,
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 3,
                activeTrackColor: AppColors.lime,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
                thumbColor: AppColors.lime,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                overlayColor: AppColors.lime.withValues(alpha: 0.16),
              ),
              child: Slider(
                value: time.clamp(0.0, maxValue).toDouble(),
                min: 0,
                max: maxValue,
                onChanged: _total > 0 ? _seek : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.45),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
      ),
    );
  }
}

class _BigPlay extends StatelessWidget {
  const _BigPlay({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withValues(alpha: 0.55),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: const Icon(Icons.play_arrow_rounded, size: 34, color: Colors.white),
    );
  }
}
