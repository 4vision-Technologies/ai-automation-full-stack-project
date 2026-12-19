import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/busy_panel.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../core/widgets/scene_frame.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/step_header.dart';

const List<String> _buildSteps = [
  'Grading cinematic backgrounds',
  'Compositing your character with rim light',
  'Laying out headlines, captions and brand kit',
  'Rendering scene frames at 1080×1920',
  'Checking safe zones and finishing touches',
];

const int _buildTickMs = 620;
const int _minBuildMs = 2400;

String _pad2(int value) => value.toString().padLeft(2, '0');

/// Step 06 — Scene production: composites one frame per storyboard scene,
/// then lets the user step through the frames and inspect each scene's notes.
class ProductionStep extends StatefulWidget {
  const ProductionStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  State<ProductionStep> createState() => _ProductionStepState();
}

class _ProductionStepState extends State<ProductionStep> {
  late bool _building;
  late String _activeId;
  int _buildStep = 0;
  bool _running = false;
  String? _error;
  Timer? _buildTimer;

  List<Scene> get _scenes => widget.project.script?.scenes ?? const <Scene>[];

  List<ProductionFrame> get _frames => widget.project.production.frames;

  bool get _needsBuild {
    final scenes = _scenes;
    if (scenes.isEmpty) return false;
    final production = widget.project.production;
    return production.generatedAt == null || production.frames.length != scenes.length;
  }

  @override
  void initState() {
    super.initState();
    final scenes = _scenes;
    _building = _needsBuild;
    _activeId = scenes.isNotEmpty ? scenes.first.id : '';
    if (_needsBuild) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_build(false));
      });
    }
  }

  @override
  void didUpdateWidget(covariant ProductionStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    final scenes = _scenes;
    if (scenes.isNotEmpty && !scenes.any((scene) => scene.id == _activeId)) {
      _activeId = scenes.first.id;
    }
  }

  @override
  void dispose() {
    _buildTimer?.cancel();
    super.dispose();
  }

  Future<void> _build(bool isRebuild) async {
    if (_running) return;
    _running = true;
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _building = true;
      _buildStep = 0;
    });
    _buildTimer?.cancel();
    _buildTimer = Timer.periodic(const Duration(milliseconds: _buildTickMs), (_) {
      if (!mounted) return;
      setState(() => _buildStep = (_buildStep + 1) % _buildSteps.length);
    });
    final stopwatch = Stopwatch()..start();
    final ok = await studio.startProduction();
    final elapsed = stopwatch.elapsedMilliseconds;
    if (elapsed < _minBuildMs) {
      await Future<void>.delayed(Duration(milliseconds: _minBuildMs - elapsed));
    }
    _buildTimer?.cancel();
    _buildTimer = null;
    _running = false;
    if (!mounted) return;
    if (ok) {
      final nextScenes = studio.project?.script?.scenes ?? const <Scene>[];
      setState(() {
        _building = false;
        _activeId = nextScenes.isNotEmpty ? nextScenes.first.id : '';
      });
      if (isRebuild) showToastOn(messenger, 'All scene frames were rebuilt.');
      return;
    }
    final message = studio.actionError ?? 'Could not generate scene frames';
    studio.clearActionError();
    setState(() {
      _building = false;
      _error = message;
    });
  }

  Future<void> _rebuild() async {
    if (_building || _running) return;
    final project = widget.project;
    final hasDownstream = (project.edit.previewUrl ?? '').isNotEmpty || project.exports.isNotEmpty;
    if (hasDownstream) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Rebuild scene frames?',
        message: 'Rebuilding scene frames resets your current edit, draft video and exports. Continue?',
        confirmLabel: 'Rebuild frames',
      );
      if (!confirmed || !mounted) return;
    }
    await _build(true);
  }

  void _selectScene(String sceneId) {
    if (sceneId == _activeId) return;
    setState(() => _activeId = sceneId);
  }

  void _stepScene(int delta) {
    final scenes = _scenes;
    if (scenes.length < 2) return;
    var index = scenes.indexWhere((scene) => scene.id == _activeId);
    if (index < 0) index = 0;
    final next = (index + delta + scenes.length) % scenes.length;
    setState(() => _activeId = scenes[next].id);
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final scenes = _scenes;
    final frames = _frames;
    final rawName = project.character?.name.trim() ?? '';
    final characterName = rawName.isEmpty ? 'your character' : rawName;

    if (_building) return _buildBuilding(scenes, characterName);
    if (_error != null) return _buildFailure();
    if (_needsBuild && scenes.isNotEmpty) return _buildBuilding(scenes, characterName);
    if (scenes.isEmpty) return _buildEmpty();

    var activeIndex = scenes.indexWhere((scene) => scene.id == _activeId);
    if (activeIndex < 0) activeIndex = 0;
    final scene = scenes[activeIndex];
    final backgroundName = widget.config.backgroundById(scene.bgKey)?.name ?? scene.bgKey;
    final studio = context.read<StudioProvider>();

    final stage = _StageCard(
      project: project,
      config: widget.config,
      scene: scene,
      index: activeIndex,
      total: scenes.length,
      onPrev: scenes.length > 1 ? () => _stepScene(-1) : null,
      onNext: scenes.length > 1 ? () => _stepScene(1) : null,
    );
    final notes = _SceneNotesCard(
      scene: scene,
      backgroundName: backgroundName,
      totalDuration: project.script?.totalDuration ?? 0,
      onEditStoryboard: () => studio.goTo(StudioStep.script),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 06 · Scene production',
          icon: Icons.movie_creation_outlined,
          title: 'Every frame, in *$characterName’s* world.',
          subtitle:
              '${frames.length} scenes generated from your approved storyboard. Step through each frame — then let the auto-editor add motion, voice, music and cuts.',
          trailing: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppPill('${frames.length} frames ready', color: AppColors.lime, icon: Icons.check_rounded),
              AppButton(
                label: 'Rebuild frames',
                icon: Icons.refresh_rounded,
                tone: AppButtonTone.ghost,
                small: true,
                onPressed: _rebuild,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [stage, const SizedBox(height: 18), notes],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 360, child: stage),
                const SizedBox(width: 22),
                Expanded(child: notes),
              ],
            );
          },
        ),
        const SizedBox(height: 26),
        SectionHeading(
          eyebrow: const Eyebrow('Filmstrip', icon: Icons.movie_creation_outlined),
          title: 'All ${scenes.length} frames',
          trailing: Text(
            'Click a frame to inspect it up close.',
            style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.45),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < scenes.length; i++) ...[
                _FilmThumb(
                  key: ValueKey(scenes[i].id),
                  project: project,
                  config: widget.config,
                  scene: scenes[i],
                  index: i,
                  total: scenes.length,
                  active: scenes[i].id == scene.id,
                  onTap: () => _selectScene(scenes[i].id),
                ),
                if (i < scenes.length - 1) const SizedBox(width: 12),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        StepFooterBar(
          eyebrow: 'Next · Step 07',
          title: 'Automated edit: motion, transitions, voiceover, music & captions',
          subtitle: 'Turn these ${scenes.length} frames into a finished, platform-ready cut in one pass.',
          actionLabel: 'Open auto-editor',
          onAction: () => studio.goTo(StudioStep.edit),
        ),
      ],
    );
  }

  Widget _buildBuilding(List<Scene> scenes, String characterName) {
    final step = _buildSteps[_buildStep % _buildSteps.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 06 · Scene production',
          icon: Icons.movie_creation_outlined,
          title: 'Rendering your scenes *now.*',
          subtitle:
              'Each frame is composited at full resolution with $characterName, the scene background, on-screen typography and captions.',
        ),
        const SizedBox(height: 20),
        BusyPanel(
          icon: Icons.movie_creation_outlined,
          title: '$step…',
          subtitle: '${scenes.length} scenes in your storyboard · hosted by $characterName',
          progress: ((_buildStep + 1) / _buildSteps.length) * 100,
          steps: _buildSteps,
          activeStep: _buildStep,
        ),
      ],
    );
  }

  Widget _buildFailure() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeader(
          eyebrow: 'Step 06 · Scene production',
          icon: Icons.movie_creation_outlined,
          title: 'The studio hit a *snag.*',
          subtitle: 'Your storyboard is saved. Render the scene frames again to continue.',
        ),
        const SizedBox(height: 20),
        StepErrorPanel(
          title: 'Scene generation failed',
          message: _error ?? 'Could not generate scene frames',
          actionLabel: 'Try again',
          onAction: () => unawaited(_build(false)),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    final studio = context.read<StudioProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeader(
          eyebrow: 'Step 06 · Scene production',
          icon: Icons.movie_creation_outlined,
          title: 'Your storyboard is *empty.*',
        ),
        const SizedBox(height: 20),
        StepErrorPanel(
          title: 'No scenes to show',
          message: 'Your storyboard has no scenes yet. Go back to the script step and add one.',
          actionLabel: 'Back to script',
          actionIcon: Icons.arrow_back_rounded,
          icon: Icons.layers_clear_outlined,
          onAction: () => studio.goTo(StudioStep.script),
        ),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Stage                                                                      */
/* -------------------------------------------------------------------------- */

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.project,
    required this.config,
    required this.scene,
    required this.index,
    required this.total,
    required this.onPrev,
    required this.onNext,
  });

  final Project project;
  final AppConfig config;
  final Scene scene;
  final int index;
  final int total;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _PhoneStage(
              onPrev: onPrev,
              onNext: onNext,
              child: SceneFrame(
                project: project,
                scene: scene,
                aspect: '9:16',
                sceneIndex: index,
                totalScenes: total,
                backgrounds: config.backgrounds,
                borderRadius: 28,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppPill('Scene ${_pad2(index + 1)} / ${_pad2(total)}', dark: true),
              Text(scene.label, style: AppText.serif(size: 19, weight: FontWeight.w600, height: 1.2)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.schedule_rounded, size: 13, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Text(
                    '${scene.duration.toStringAsFixed(1)}s',
                    style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.2),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Phone-like bezel around a live scene frame with previous / next arrows.
class _PhoneStage extends StatelessWidget {
  const _PhoneStage({required this.child, this.onPrev, this.onNext});

  final Widget child;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFF050607),
              borderRadius: BorderRadius.circular(38),
              border: Border.all(color: AppColors.lineStrong, width: 1.5),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 34, offset: const Offset(0, 18)),
              ],
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(30), child: child),
          ),
          if (onPrev != null)
            Positioned(
              left: -8,
              child: _StageNav(icon: Icons.chevron_left_rounded, tooltip: 'Previous scene', onTap: onPrev!),
            ),
          if (onNext != null)
            Positioned(
              right: -8,
              child: _StageNav(icon: Icons.chevron_right_rounded, tooltip: 'Next scene', onTap: onNext!),
            ),
        ],
      ),
    );
  }
}

class _StageNav extends StatelessWidget {
  const _StageNav({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFF0B0C0E).withValues(alpha: 0.85),
        shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon, size: 24, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Scene notes                                                                */
/* -------------------------------------------------------------------------- */

class _SceneNotesCard extends StatelessWidget {
  const _SceneNotesCard({
    required this.scene,
    required this.backgroundName,
    required this.totalDuration,
    required this.onEditStoryboard,
  });

  final Scene scene;
  final String backgroundName;
  final int totalDuration;
  final VoidCallback onEditStoryboard;

  @override
  Widget build(BuildContext context) {
    final headline = scene.onScreenText.trim().isNotEmpty ? scene.onScreenText.trim() : scene.title.trim();
    final vo = scene.vo.trim();
    final visual = scene.visual.trim();
    final action = scene.action.trim();
    final durationLabel = '${scene.duration.toStringAsFixed(1)}s · total ~${formatTime(totalDuration)}';

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Eyebrow('Scene notes'),
          const SizedBox(height: 8),
          Text(
            headline.isEmpty ? 'Untitled beat' : headline,
            style: AppText.serif(size: 24, weight: FontWeight.w600, height: 1.15),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
            decoration: BoxDecoration(
              color: AppColors.panel2.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MicroLabel('Narration', icon: Icons.mic_none_rounded, color: AppColors.lime),
                const SizedBox(height: 6),
                Text(
                  vo.isEmpty ? '—' : '“$vo”',
                  style: AppText.body(size: 13.5, color: AppColors.textSoft, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const MicroLabel('Visual direction'),
          const SizedBox(height: 5),
          Text(
            visual.isEmpty ? '—' : visual,
            style: AppText.body(size: 13, color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 18),
          ResponsiveGrid(
            minItemWidth: 150,
            maxColumns: 2,
            spacing: 14,
            runSpacing: 14,
            children: [
              _DetailItem(icon: Icons.layers_outlined, label: 'Background', value: backgroundName),
              _DetailItem(
                icon: Icons.videocam_outlined,
                label: 'Camera',
                value: scene.camera.trim().isEmpty ? '—' : scene.camera.trim(),
              ),
              _DetailItem(
                icon: Icons.person_outline_rounded,
                label: 'Expression',
                value: scene.expression.trim().isEmpty ? '—' : scene.expression.trim(),
              ),
              _DetailItem(
                icon: Icons.person_outline_rounded,
                label: 'Pose',
                value: scene.pose.trim().isEmpty ? '—' : scene.pose.trim(),
              ),
              _DetailItem(icon: Icons.open_with_rounded, label: 'Motion', value: SceneMotion.label(scene.motion)),
              _DetailItem(
                icon: Icons.movie_creation_outlined,
                label: 'Transition out',
                value: scene.transition.trim().isEmpty ? '—' : capitalize(scene.transition.trim()),
              ),
              _DetailItem(icon: Icons.auto_awesome_rounded, label: 'Action', value: action.isEmpty ? '—' : action),
              _DetailItem(icon: Icons.schedule_rounded, label: 'Runtime', value: durationLabel),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                label: 'Edit storyboard',
                icon: Icons.edit_outlined,
                tone: AppButtonTone.ghost,
                small: true,
                onPressed: onEditStoryboard,
              ),
              Text(
                'Frames carry your character, lighting, headline and caption styling into the final edit.',
                style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.45),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailItem extends StatelessWidget {
  const _DetailItem({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MicroLabel(label, icon: icon),
        const SizedBox(height: 4),
        Text(value, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.45)),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Filmstrip                                                                  */
/* -------------------------------------------------------------------------- */

class _FilmThumb extends StatelessWidget {
  const _FilmThumb({
    super.key,
    required this.project,
    required this.config,
    required this.scene,
    required this.index,
    required this.total,
    required this.active,
    required this.onTap,
  });

  final Project project;
  final AppConfig config;
  final Scene scene;
  final int index;
  final int total;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      child: AppCard(
        onTap: onTap,
        radius: 16,
        padding: const EdgeInsets.all(6),
        borderColor: active ? AppColors.lime.withValues(alpha: 0.6) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SceneFrame(
              project: project,
              scene: scene,
              aspect: '9:16',
              sceneIndex: index,
              totalScenes: total,
              backgrounds: config.backgrounds,
              borderRadius: 11,
            ),
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Row(
                children: [
                  Text(
                    _pad2(index + 1),
                    style: AppText.serif(
                      size: 14,
                      weight: FontWeight.w700,
                      color: active ? AppColors.lime : AppColors.muted2,
                      height: 1,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      scene.label.trim().isEmpty ? 'Scene' : scene.label.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(size: 11.5, color: active ? AppColors.text : AppColors.muted, height: 1.2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
