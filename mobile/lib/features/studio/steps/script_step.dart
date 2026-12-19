import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/id_utils.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_field.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/busy_panel.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../core/widgets/scene_frame.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/step_header.dart';

const List<String> _writingSteps = [
  'Reading the chosen angle and DNA',
  'Structuring the opening hook',
  'Shaping scene beats and turns',
  'Writing narration in your character’s voice',
  'Planning camera, backgrounds and transitions',
  'Timing each scene and tightening the CTA',
];

const List<String> _transitions = ['soft cut', 'whip pan', 'flash cut', 'match cut', 'fade', 'zoom punch'];

const int _maxScenes = 16;
const int _autosaveDelayMs = 1100;
const int _generationTickMs = 1100;
const double _minDuration = 2.5;
const double _maxDuration = 20;
const double _durationStep = 0.5;

enum _SaveState { saved, dirty, saving, failed }

Script _normalizeScript(Script script) => script.withScenes(script.scenes);

String _scriptSignature(Script script) {
  return jsonEncode({
    'title': script.title,
    'hook': script.hook,
    'cta': script.cta,
    'scenes': [for (final scene in script.scenes) scene.toJson()],
  });
}

Scene _newScene({
  required int index,
  required String bgKey,
  required String expression,
  required String pose,
}) {
  return Scene(
    id: uid('sc_'),
    index: index + 1,
    label: 'Scene ${index + 1}',
    title: 'New beat',
    onScreenText: 'New beat',
    vo: '',
    visual: '',
    action: '',
    camera: 'Slow cinematic push-in',
    bgKey: bgKey,
    duration: 4.5,
    transition: 'soft cut',
    expression: expression,
    pose: pose,
    sfx: 'subtle whoosh',
    motion: SceneMotion.all[index % SceneMotion.all.length],
  );
}

String _pad2(int value) => value.toString().padLeft(2, '0');

/// Step 05 — Script & storyboard: review the generated cut, refine every
/// scene beat with live frame previews, then approve to render the frames.
class ScriptStep extends StatefulWidget {
  const ScriptStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  State<ScriptStep> createState() => _ScriptStepState();
}

class _ScriptStepState extends State<ScriptStep> {
  Script? _draft;
  String? _savedSignature;
  _SaveState _saveState = _SaveState.saved;
  DateTime? _savedAt;

  Timer? _autosaveTimer;
  Timer? _genTimer;
  Future<bool>? _inFlight;

  int _genStep = 0;
  bool _generating = false;
  bool _approving = false;
  String? _genError;
  String? _error;
  final TextEditingController _instruction = TextEditingController();

  bool get _dirty {
    final draft = _draft;
    return draft != null && _scriptSignature(draft) != _savedSignature;
  }

  bool get _persisting => _inFlight != null;

  @override
  void initState() {
    super.initState();
    final script = widget.project.script;
    if (script != null) {
      final normalized = _normalizeScript(script);
      _draft = normalized;
      _savedSignature = _scriptSignature(normalized);
      _savedAt = DateTime.now();
    }
    if (script == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_generate(''));
      });
    }
  }

  @override
  void didUpdateWidget(covariant ScriptStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incoming = widget.project.script;
    if (incoming == null) return;
    final normalized = _normalizeScript(incoming);
    final signature = _scriptSignature(normalized);
    if (signature == _savedSignature) return;
    if (_dirty || _persisting) return;
    _draft = normalized;
    _savedSignature = signature;
    _saveState = _SaveState.saved;
    _savedAt = DateTime.now();
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    _genTimer?.cancel();
    _instruction.dispose();
    super.dispose();
  }

  /* ------------------------------------------------------------------ */
  /* Persistence                                                         */
  /* ------------------------------------------------------------------ */

  void _scheduleSave({bool immediate = false}) {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(
      Duration(milliseconds: immediate ? 0 : _autosaveDelayMs),
      () => unawaited(_persist()),
    );
  }

  void _apply(Script next, {bool immediate = false}) {
    final dirty = _scriptSignature(next) != _savedSignature;
    setState(() {
      _draft = next;
      _error = null;
      _saveState = dirty ? _SaveState.dirty : _SaveState.saved;
    });
    if (dirty) {
      _scheduleSave(immediate: immediate);
    } else {
      _autosaveTimer?.cancel();
    }
  }

  Future<bool> _persist({bool surfaceError = false}) async {
    final running = _inFlight;
    if (running != null) {
      final result = await running;
      if (!result) return false;
    }
    final draft = _draft;
    if (draft == null) return true;
    final signature = _scriptSignature(draft);
    if (signature == _savedSignature) {
      if (mounted && _saveState != _SaveState.saved) {
        setState(() => _saveState = _SaveState.saved);
      }
      return true;
    }
    final future = _runPersist(draft, signature, surfaceError: surfaceError);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) _inFlight = null;
    }
  }

  Future<bool> _runPersist(Script draft, String signature, {required bool surfaceError}) async {
    final studio = context.read<StudioProvider>();
    if (studio.busy) {
      if (mounted) {
        setState(() {
          _saveState = _SaveState.dirty;
          if (surfaceError) _error = 'Another action is still running. Try again in a moment.';
        });
        _scheduleSave();
      }
      return false;
    }
    if (mounted) setState(() => _saveState = _SaveState.saving);
    final ok = await studio.updateScript(draft);
    if (!mounted) return ok;
    if (!ok) {
      final message = studio.actionError ?? 'Could not save storyboard edits';
      studio.clearActionError();
      setState(() {
        _saveState = _SaveState.failed;
        if (surfaceError) _error = message;
      });
      return false;
    }
    _savedSignature = signature;
    _savedAt = DateTime.now();
    final latest = _draft;
    final stillDirty = latest != null && _scriptSignature(latest) != _savedSignature;
    setState(() {
      _error = null;
      _saveState = stillDirty ? _SaveState.dirty : _SaveState.saved;
    });
    if (stillDirty) _scheduleSave();
    return true;
  }

  /* ------------------------------------------------------------------ */
  /* Generation                                                          */
  /* ------------------------------------------------------------------ */

  Future<void> _generate(String instruction) async {
    if (_generating || _approving) return;
    final character = widget.project.character;
    if (character == null || character.name.trim().isEmpty) {
      setState(() => _genError = 'Cast a character before generating the script.');
      return;
    }
    _autosaveTimer?.cancel();
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final hadScript = widget.project.script != null;
    setState(() {
      _generating = true;
      _genStep = 0;
      _genError = null;
      _error = null;
    });
    _genTimer?.cancel();
    _genTimer = Timer.periodic(const Duration(milliseconds: _generationTickMs), (_) {
      if (!mounted) return;
      setState(() => _genStep = (_genStep + 1) % _writingSteps.length);
    });
    final ok = await studio.generateScript(instruction: instruction.trim());
    _genTimer?.cancel();
    _genTimer = null;
    if (!mounted) return;
    if (ok) {
      final next = studio.project?.script;
      final normalized = next == null ? null : _normalizeScript(next);
      setState(() {
        _generating = false;
        if (normalized != null) {
          _draft = normalized;
          _savedSignature = _scriptSignature(normalized);
          _saveState = _SaveState.saved;
          _savedAt = DateTime.now();
        }
      });
      _instruction.clear();
      showToastOn(
        messenger,
        instruction.trim().isEmpty
            ? 'Script and storyboard are ready to review.'
            : (hadScript ? 'Fresh cut written from your direction.' : 'Script and storyboard are ready to review.'),
      );
      return;
    }
    final message = studio.actionError ?? 'Could not write the script';
    studio.clearActionError();
    setState(() {
      _generating = false;
      _genError = message;
    });
  }

  Future<void> _regenerate() => _generate(_instruction.text);

  Future<void> _approve() async {
    if (_generating || _approving || _draft == null) return;
    _autosaveTimer?.cancel();
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _approving = true;
      _error = null;
    });
    final saved = _dirty ? await _persist(surfaceError: true) : true;
    if (!mounted) return;
    setState(() => _approving = false);
    if (!saved) return;
    showToastOn(messenger, 'Storyboard approved. Generating your scenes now.');
    studio.goTo(StudioStep.production);
  }

  /* ------------------------------------------------------------------ */
  /* Scene edits                                                         */
  /* ------------------------------------------------------------------ */

  void _editDraft(Script Function(Script current) transform) {
    final current = _draft;
    if (current == null) return;
    _apply(_normalizeScript(transform(current)));
  }

  void _editScene(String sceneId, Scene Function(Scene scene) patch) {
    _editDraft(
      (current) => current.copyWith(
        scenes: [
          for (final scene in current.scenes) scene.id == sceneId ? patch(scene) : scene,
        ],
      ),
    );
  }

  void _moveScene(String sceneId, int delta) {
    final current = _draft;
    if (current == null) return;
    final scenes = [...current.scenes];
    final index = scenes.indexWhere((scene) => scene.id == sceneId);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= scenes.length) return;
    final moved = scenes.removeAt(index);
    scenes.insert(target, moved);
    _apply(_normalizeScript(current.copyWith(scenes: scenes)));
  }

  void _removeScene(String sceneId) {
    final current = _draft;
    if (current == null || current.scenes.length <= 1) return;
    _apply(
      _normalizeScript(
        current.copyWith(scenes: [for (final scene in current.scenes) if (scene.id != sceneId) scene]),
      ),
      immediate: true,
    );
  }

  void _addScene() {
    final current = _draft;
    if (current == null || current.scenes.length >= _maxScenes) return;
    final backgrounds = widget.config.backgrounds;
    final last = current.scenes.isNotEmpty ? current.scenes.last : null;
    final fallbackBg = backgrounds.isEmpty
        ? (last?.bgKey ?? 'calm-kitchen')
        : backgrounds[current.scenes.length % backgrounds.length].id;
    final character = widget.project.character;
    final scene = _newScene(
      index: current.scenes.length,
      bgKey: fallbackBg,
      expression: (character?.expression ?? '').trim().isEmpty ? 'Grounded' : character!.expression!.trim(),
      pose: (character?.pose ?? '').trim().isEmpty ? 'Direct to camera' : character!.pose!.trim(),
    );
    _apply(_normalizeScript(current.copyWith(scenes: [...current.scenes, scene])), immediate: true);
  }

  String get _saveLabel {
    switch (_saveState) {
      case _SaveState.saving:
        return 'Saving edits…';
      case _SaveState.dirty:
        return 'Unsaved changes…';
      case _SaveState.failed:
        return 'Save failed — retrying on next edit';
      case _SaveState.saved:
        final at = _savedAt;
        return at == null ? 'All edits saved' : 'All edits saved · ${formatClock(at)}';
    }
  }

  /* ------------------------------------------------------------------ */
  /* Build                                                               */
  /* ------------------------------------------------------------------ */

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    if (_generating || (draft == null && _genError == null)) {
      return _buildWriting(context);
    }
    if (draft == null) {
      return _buildFailure();
    }
    return _buildEditor(draft);
  }

  Widget _buildWriting(BuildContext context) {
    final character = widget.project.character;
    final voice = widget.config.voiceById(character?.voiceId);
    final rawName = character?.name.trim() ?? '';
    final hostName = rawName.isEmpty ? 'Your character' : rawName;
    final voiceCopy = voice == null ? '' : ' The voiceover will be voiced by ${voice.name} (${voice.locale}).';
    return BusyPanel(
      icon: Icons.auto_fix_high_rounded,
      title: 'Shaping ${widget.project.script != null ? 'a fresh' : 'the first'} cut',
      subtitle:
          '$hostName is hosting.$voiceCopy Scenes, narration and camera directions are being drafted from the chosen angle and your content DNA.',
      steps: _writingSteps,
      activeStep: _genStep,
    );
  }

  Widget _buildFailure() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeader(
          eyebrow: 'Step 05 · Script & storyboard',
          icon: Icons.auto_fix_high_rounded,
          title: 'The script could not be *written.*',
        ),
        const SizedBox(height: 20),
        StepErrorPanel(
          title: 'We hit a snag',
          message: _genError ?? 'Something went wrong while generating the script.',
          actionLabel: 'Try again',
          onAction: () => unawaited(_generate('')),
        ),
      ],
    );
  }

  Widget _buildEditor(Script draft) {
    final project = widget.project;
    final config = widget.config;
    final rawName = project.character?.name.trim() ?? '';
    final characterName = rawName.isEmpty ? 'your character' : rawName;
    final scenes = draft.scenes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 05 · Script & storyboard',
          icon: Icons.auto_fix_high_rounded,
          title: 'Review every beat. *Then roll camera.*',
          subtitle:
              'Edit the title, hook, narration and scene directions. Previews and timings update as you refine — then approve to generate the scene frames.',
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppPill('${scenes.length} scenes', color: AppColors.lime, icon: Icons.movie_creation_outlined),
                  AppPill('~${formatTime(draft.totalDuration)}', dark: true, icon: Icons.schedule_rounded),
                  const AppPill('9:16 · 1080×1920', dark: true),
                ],
              ),
              const SizedBox(height: 9),
              _SaveIndicator(state: _saveState, label: _saveLabel),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _StoryCard(
          title: draft.title,
          hook: draft.hook,
          cta: draft.cta,
          instructionController: _instruction,
          onTitleChanged: (value) => _editDraft((current) => current.copyWith(title: value)),
          onHookChanged: (value) => _editDraft((current) => current.copyWith(hook: value)),
          onCtaChanged: (value) => _editDraft((current) => current.copyWith(cta: value)),
          onRegenerate: _regenerate,
        ),
        const SizedBox(height: 24),
        SectionHeading(
          eyebrow: const Eyebrow('Visual storyboard', icon: Icons.movie_creation_outlined),
          title: 'Scene by scene',
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              'Frames are live previews using $characterName and the final backgrounds.',
              style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.45),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < scenes.length; i++) ...[
          _SceneEditorCard(
            key: ValueKey(scenes[i].id),
            project: project,
            config: config,
            scene: scenes[i],
            index: i,
            total: scenes.length,
            characterName: characterName,
            onPatch: (patch) => _editScene(scenes[i].id, patch),
            onMoveUp: i > 0 ? () => _moveScene(scenes[i].id, -1) : null,
            onMoveDown: i < scenes.length - 1 ? () => _moveScene(scenes[i].id, 1) : null,
            onRemove: scenes.length > 1 ? () => _removeScene(scenes[i].id) : null,
          ),
          const SizedBox(height: 14),
        ],
        AppButton(
          label: scenes.length >= _maxScenes ? 'Add a scene (16 scene maximum)' : 'Add a scene',
          icon: Icons.add_rounded,
          tone: AppButtonTone.dark,
          expand: true,
          onPressed: scenes.length >= _maxScenes ? null : _addScene,
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          InlineError(_error!),
        ],
        const SizedBox(height: 22),
        StepFooterBar(
          eyebrow: 'Next · Step 06',
          title: 'Generate cinematic frames for every scene',
          subtitle:
              '${scenes.length} scenes · ~${formatTime(draft.totalDuration)} runtime · hosted by $characterName',
          actionLabel: _approving ? 'Saving storyboard…' : 'Approve & generate scenes',
          busy: _approving,
          enabled: !_generating,
          onAction: _approve,
        ),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Status + story card                                                        */
/* -------------------------------------------------------------------------- */

class _SaveIndicator extends StatelessWidget {
  const _SaveIndicator({required this.state, required this.label});

  final _SaveState state;
  final String label;

  @override
  Widget build(BuildContext context) {
    final Color color;
    switch (state) {
      case _SaveState.saved:
        color = AppColors.lime;
      case _SaveState.dirty:
        color = AppColors.amber;
      case _SaveState.saving:
        color = AppColors.cyan;
      case _SaveState.failed:
        color = AppColors.danger;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state == _SaveState.saving)
          SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.6, color: color))
        else
          ModeDot(color: color, size: 7),
        const SizedBox(width: 7),
        Flexible(
          child: Text(label, style: AppText.body(size: 12, color: AppColors.muted, height: 1.3)),
        ),
      ],
    );
  }
}

class _StoryCard extends StatelessWidget {
  const _StoryCard({
    required this.title,
    required this.hook,
    required this.cta,
    required this.instructionController,
    required this.onTitleChanged,
    required this.onHookChanged,
    required this.onCtaChanged,
    required this.onRegenerate,
  });

  final String title;
  final String hook;
  final String cta;
  final TextEditingController instructionController;
  final ValueChanged<String> onTitleChanged;
  final ValueChanged<String> onHookChanged;
  final ValueChanged<String> onCtaChanged;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final regenerate = AppButton(
      label: 'Regenerate',
      icon: Icons.refresh_rounded,
      tone: AppButtonTone.ghost,
      small: true,
      onPressed: onRegenerate,
    );
    final titleField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Eyebrow('Video title'),
        const SizedBox(height: 8),
        AppTextFormField(
          key: const ValueKey('script-title'),
          initialValue: title,
          hint: 'Your video title',
          maxLength: 140,
          onChanged: onTitleChanged,
          style: AppText.serif(size: 24, weight: FontWeight.w600, height: 1.18),
        ),
      ],
    );

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [titleField, const SizedBox(height: 10), regenerate],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [Expanded(child: titleField), const SizedBox(width: 12), regenerate],
              );
            },
          ),
          const SizedBox(height: 14),
          ResponsiveGrid(
            minItemWidth: 260,
            maxColumns: 2,
            spacing: 12,
            runSpacing: 12,
            children: [
              LabeledField(
                label: 'Opening hook',
                child: AppTextFormField(
                  key: const ValueKey('script-hook'),
                  initialValue: hook,
                  hint: 'The first lines that stop the scroll',
                  maxLines: 2,
                  maxLength: 600,
                  onChanged: onHookChanged,
                ),
              ),
              LabeledField(
                label: 'Ending / CTA',
                child: AppTextFormField(
                  key: const ValueKey('script-cta'),
                  initialValue: cta,
                  hint: 'What should viewers do next?',
                  maxLines: 2,
                  maxLength: 600,
                  onChanged: onCtaChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.panel2.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final input = Row(
                  children: [
                    const Icon(Icons.auto_fix_high_rounded, size: 16, color: AppColors.lime),
                    const SizedBox(width: 9),
                    Expanded(
                      child: AppTextField(
                        controller: instructionController,
                        hint: 'Optional direction for a rewrite — e.g. make the hook more contrarian, add a story about a first job…',
                        maxLength: 500,
                        onSubmitted: (_) => onRegenerate(),
                      ),
                    ),
                  ],
                );
                final button = AppButton(
                  label: 'Rewrite with direction',
                  icon: Icons.auto_awesome_rounded,
                  tone: AppButtonTone.dark,
                  small: true,
                  onPressed: onRegenerate,
                );
                if (constraints.maxWidth < 620) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      input,
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerRight, child: button),
                    ],
                  );
                }
                return Row(
                  children: [Expanded(child: input), const SizedBox(width: 10), button],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Scene editor                                                               */
/* -------------------------------------------------------------------------- */

class _SceneEditorCard extends StatelessWidget {
  const _SceneEditorCard({
    super.key,
    required this.project,
    required this.config,
    required this.scene,
    required this.index,
    required this.total,
    required this.characterName,
    required this.onPatch,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final Project project;
  final AppConfig config;
  final Scene scene;
  final int index;
  final int total;
  final String characterName;
  final void Function(Scene Function(Scene scene) patch) onPatch;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final preview = _ScenePreview(
      project: project,
      scene: scene,
      index: index,
      total: total,
      backgrounds: config.backgrounds,
    );
    final editor = _buildEditor(context);
    return AppCard(
      radius: 22,
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: SizedBox(width: 210, child: preview)),
                const SizedBox(height: 14),
                editor,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 200, child: preview),
              const SizedBox(width: 18),
              Expanded(child: editor),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEditor(BuildContext context) {
    final bgOptions = [
      for (final bg in config.backgrounds) SelectOption(value: bg.id, label: bg.name),
      if (!config.backgrounds.any((bg) => bg.id == scene.bgKey))
        SelectOption(value: scene.bgKey, label: config.backgroundById(scene.bgKey)?.name ?? scene.bgKey),
    ];
    final transitionOptions = [
      for (final item in _transitions) SelectOption(value: item, label: capitalize(item)),
      if (!_transitions.contains(scene.transition))
        SelectOption(value: scene.transition, label: capitalize(scene.transition)),
    ];
    final motionOptions = [
      for (final item in SceneMotion.all) SelectOption(value: item, label: SceneMotion.label(item)),
      if (!SceneMotion.all.contains(scene.motion))
        SelectOption(value: scene.motion, label: SceneMotion.label(scene.motion)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHead(context),
        const SizedBox(height: 12),
        LabeledField(
          label: 'On-screen headline',
          child: AppTextFormField(
            key: ValueKey('headline-${scene.id}'),
            initialValue: scene.onScreenText,
            hint: 'Headline shown in the frame',
            maxLength: 90,
            onChanged: (value) => onPatch((current) => current.copyWith(onScreenText: value)),
            style: AppText.body(size: 14.5, color: AppColors.text, weight: FontWeight.w600, height: 1.35),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Narration / voiceover',
          labelIcon: Icons.mic_none_rounded,
          child: AppTextFormField(
            key: ValueKey('vo-${scene.id}'),
            initialValue: scene.vo,
            hint: 'What $characterName says in this scene',
            maxLines: 3,
            maxLength: 900,
            onChanged: (value) => onPatch((current) => current.copyWith(vo: value)),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Visual direction',
          labelIcon: Icons.visibility_outlined,
          child: AppTextFormField(
            key: ValueKey('visual-${scene.id}'),
            initialValue: scene.visual,
            hint: 'Mood, location and props behind the host',
            maxLines: 2,
            maxLength: 900,
            onChanged: (value) => onPatch((current) => current.copyWith(visual: value)),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Character action',
          child: AppTextFormField(
            key: ValueKey('action-${scene.id}'),
            initialValue: scene.action,
            hint: 'e.g. Turns from the window to camera',
            maxLength: 600,
            onChanged: (value) => onPatch((current) => current.copyWith(action: value)),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Camera movement',
          labelIcon: Icons.videocam_outlined,
          child: AppTextFormField(
            key: ValueKey('camera-${scene.id}'),
            initialValue: scene.camera,
            hint: 'e.g. Slow cinematic push-in',
            maxLength: 90,
            onChanged: (value) => onPatch((current) => current.copyWith(camera: value)),
          ),
        ),
        const SizedBox(height: 12),
        ResponsiveGrid(
          minItemWidth: 190,
          maxColumns: 2,
          spacing: 12,
          runSpacing: 12,
          children: [
            LabeledField(
              label: 'Background',
              labelIcon: Icons.image_outlined,
              child: AppSelect<String>(
                value: scene.bgKey,
                options: bgOptions,
                onChanged: (value) => onPatch((current) => current.copyWith(bgKey: value)),
              ),
            ),
            LabeledField(
              label: 'Duration (seconds)',
              labelIcon: Icons.timer_outlined,
              child: _DurationStepper(
                value: scene.duration,
                onChanged: (value) => onPatch((current) => current.copyWith(duration: value)),
              ),
            ),
            LabeledField(
              label: 'Transition out',
              labelIcon: Icons.swap_horiz_rounded,
              child: AppSelect<String>(
                value: scene.transition,
                options: transitionOptions,
                onChanged: (value) => onPatch((current) => current.copyWith(transition: value)),
              ),
            ),
            LabeledField(
              label: 'In-frame motion',
              labelIcon: Icons.open_with_rounded,
              child: AppSelect<String>(
                value: scene.motion,
                options: motionOptions,
                onChanged: (value) => onPatch((current) => current.copyWith(motion: value)),
              ),
            ),
            LabeledField(
              label: 'Expression',
              labelIcon: Icons.mood_rounded,
              child: AppTextFormField(
                key: ValueKey('expression-${scene.id}'),
                initialValue: scene.expression,
                hint: 'Grounded',
                maxLength: 32,
                onChanged: (value) => onPatch((current) => current.copyWith(expression: value)),
              ),
            ),
            LabeledField(
              label: 'Pose',
              labelIcon: Icons.accessibility_new_rounded,
              child: AppTextFormField(
                key: ValueKey('pose-${scene.id}'),
                initialValue: scene.pose,
                hint: 'Direct to camera',
                maxLength: 40,
                onChanged: (value) => onPatch((current) => current.copyWith(pose: value)),
              ),
            ),
            LabeledField(
              label: 'Sound effect',
              labelIcon: Icons.graphic_eq_rounded,
              child: AppTextFormField(
                key: ValueKey('sfx-${scene.id}'),
                initialValue: scene.sfx,
                hint: 'subtle whoosh',
                maxLength: 40,
                onChanged: (value) => onPatch((current) => current.copyWith(sfx: value)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHead(BuildContext context) {
    final pill = AppPill('Scene ${_pad2(index + 1)}', color: AppColors.lime, dark: true);
    final labelField = AppTextFormField(
      key: ValueKey('label-${scene.id}'),
      initialValue: scene.label,
      hint: 'Hook',
      maxLength: 40,
      onChanged: (value) => onPatch((current) => current.copyWith(label: value)),
      style: AppText.body(size: 14, color: AppColors.text, weight: FontWeight.w600, height: 1.35),
    );
    final tools = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconAction(icon: Icons.arrow_upward_rounded, tooltip: 'Move up', onPressed: onMoveUp),
        const SizedBox(width: 6),
        IconAction(icon: Icons.arrow_downward_rounded, tooltip: 'Move down', onPressed: onMoveDown),
        const SizedBox(width: 6),
        IconAction(icon: Icons.delete_outline_rounded, tooltip: 'Delete scene', danger: true, onPressed: onRemove),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  pill,
                  const SizedBox(width: 10),
                  Expanded(child: labelField),
                ],
              ),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: tools),
            ],
          );
        }
        return Row(
          children: [
            pill,
            const SizedBox(width: 10),
            Expanded(child: labelField),
            const SizedBox(width: 8),
            tools,
          ],
        );
      },
    );
  }
}

class _ScenePreview extends StatelessWidget {
  const _ScenePreview({
    required this.project,
    required this.scene,
    required this.index,
    required this.total,
    required this.backgrounds,
  });

  final Project project;
  final Scene scene;
  final int index;
  final int total;
  final List<Background> backgrounds;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SceneFrame(
          project: project,
          scene: scene,
          aspect: '9:16',
          sceneIndex: index,
          totalScenes: total,
          backgrounds: backgrounds,
          borderRadius: 16,
        ),
        Positioned(left: 8, top: 8, child: _FrameBadge(label: _pad2(index + 1))),
        Positioned(left: 8, bottom: 8, child: _FrameBadge(label: '${scene.duration.toStringAsFixed(1)}s')),
      ],
    );
  }
}

class _FrameBadge extends StatelessWidget {
  const _FrameBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Text(
        label,
        style: AppText.mono(size: 10, color: Colors.white, weight: FontWeight.w700, letterSpacing: 0.6),
      ),
    );
  }
}

class _DurationStepper extends StatelessWidget {
  const _DurationStepper({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  double _nudge(int direction) {
    final steps = (value / _durationStep).round() + direction;
    return (steps * _durationStep).clamp(_minDuration, _maxDuration).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(_minDuration, _maxDuration).toDouble();
    final canDecrease = clamped > _minDuration + 0.001;
    final canIncrease = clamped < _maxDuration - 0.001;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: AppColors.panel2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          IconAction(
            icon: Icons.remove_rounded,
            tooltip: 'Shorter',
            filled: false,
            onPressed: canDecrease ? () => onChanged(_nudge(-1)) : null,
          ),
          Expanded(
            child: Center(
              child: Text(
                '${clamped.toStringAsFixed(1)}s',
                style: AppText.mono(size: 13, color: AppColors.text, letterSpacing: 0.6),
              ),
            ),
          ),
          IconAction(
            icon: Icons.add_rounded,
            tooltip: 'Longer',
            filled: false,
            onPressed: canIncrease ? () => onChanged(_nudge(1)) : null,
          ),
        ],
      ),
    );
  }
}
