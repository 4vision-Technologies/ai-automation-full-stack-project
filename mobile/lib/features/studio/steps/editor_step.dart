import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_field.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/busy_panel.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/rendered_preview.dart';
import '../widgets/step_header.dart';

/* -------------------------------------------------------------------------- */
/* Copy + option tables                                                       */
/* -------------------------------------------------------------------------- */

class _Choice {
  const _Choice(this.value, this.label, {this.hint, this.swatch});

  final String value;
  final String label;
  final String? hint;
  final String? swatch;
}

const List<_Choice> _musicChoices = [
  _Choice('cinematic', 'Cinematic score'),
  _Choice('lofi', 'Lo-fi pulse'),
  _Choice('uplift', 'Uplifting build'),
  _Choice('ambient', 'Ambient bed'),
  _Choice('none', 'No music'),
];

const List<_Choice> _gradeChoices = [
  _Choice('warm', 'Warm', swatch: '#FF9A5A'),
  _Choice('teal', 'Teal', swatch: '#3BB8B0'),
  _Choice('noir', 'Noir', swatch: '#9AA0A6'),
  _Choice('vivid', 'Vivid', swatch: '#D8FF5F'),
  _Choice('none', 'Neutral', swatch: '#4A4E55'),
];

const List<_Choice> _captionStyleChoices = [
  _Choice('bold', 'Bold', hint: 'High-contrast pill'),
  _Choice('clean', 'Clean', hint: 'Editorial subtitle'),
];

const List<_Choice> _pacingChoices = [
  _Choice('relaxed', 'Relaxed', hint: 'Longer holds'),
  _Choice('balanced', 'Balanced', hint: 'Recommended'),
  _Choice('punchy', 'Punchy', hint: 'Quick cuts'),
];

const List<_Choice> _motionChoices = [
  _Choice('dynamic', 'Dynamic', hint: 'Visible push & pan'),
  _Choice('subtle', 'Subtle', hint: 'Gentle drift'),
];

const List<String> _draftChecklist = [
  'Real voiceover for every scene',
  'Composed score mixed under narration',
  'Animated scenes with captions & transitions',
];

class _AutoStep {
  const _AutoStep(this.icon, this.title, this.copy);

  final IconData icon;
  final String title;
  final String copy;
}

const List<_AutoStep> _autoSteps = [
  _AutoStep(
    Icons.layers_outlined,
    'Sequence & transitions',
    'Every scene arranged per storyboard with soft cuts, whip pans, flash cuts, match cuts, fades and zoom punches.',
  ),
  _AutoStep(
    Icons.play_circle_outline_rounded,
    'Motion & camera',
    'Push-ins, pull-outs and drifting pans give each frame subtle, cinematic movement.',
  ),
  _AutoStep(
    Icons.mic_none_rounded,
    'Voiceover & sync',
    'Your character’s voice is synthesized per scene, then the cut is retimed so narration and visuals breathe.',
  ),
  _AutoStep(
    Icons.music_note_rounded,
    'Score & mix',
    'A procedurally composed music bed tailored to the mood, ducked under narration and limited to broadcast-safe peaks.',
  ),
  _AutoStep(
    Icons.subtitles_outlined,
    'Captions & typography',
    'Burned-in headlines and captions with safe-zone placement plus a consistent brand kit.',
  ),
  _AutoStep(
    Icons.palette_outlined,
    'Color & polish',
    'Per-scene grades, gentle brightness and contrast balance, and H.264/AAC encoding with fast start.',
  ),
];

/* -------------------------------------------------------------------------- */
/* Settings helpers                                                           */
/* -------------------------------------------------------------------------- */

EditSettings _fallbackSettings(Project project, AppConfig config) {
  final characterVoice = project.character?.voiceId;
  final hasCharacterVoice = characterVoice != null && config.voices.any((voice) => voice.id == characterVoice);
  final defaultVoice = config.voices.length > 1
      ? config.voices[1].id
      : (config.voices.isNotEmpty ? config.voices.first.id : 'Daniel');
  return EditSettings.defaults.copyWith(voiceId: hasCharacterVoice ? characterVoice : defaultVoice);
}

EditSettings _savedSettings(Project project, AppConfig config, EditSettings fallback) {
  final saved = project.edit.settings;
  if (!config.voices.any((voice) => voice.id == saved.voiceId)) {
    return saved.copyWith(voiceId: fallback.voiceId);
  }
  return saved;
}

String _settingsSignature(EditSettings settings) => jsonEncode(settings.toJson());

String _pad2(int value) => value.toString().padLeft(2, '0');

String _renderedLabel(String? iso) {
  if (iso == null || iso.isEmpty) return 'Draft render';
  final date = DateTime.tryParse(iso)?.toLocal();
  if (date == null) return 'Draft render';
  return 'Rendered ${formatShortDate(date)} · ${formatClock(date)}';
}

List<SegmentOption<String>> _segmentOptions(List<_Choice> choices) {
  return [
    for (final choice in choices) SegmentOption(value: choice.value, label: choice.label, hint: choice.hint),
  ];
}

/// Step 07 — Automated edit: tunes voice, music, captions, pacing, motion and
/// color, renders a draft job with live progress, and previews the result.
class EditorStep extends StatefulWidget {
  const EditorStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  State<EditorStep> createState() => _EditorStepState();
}

class _EditorStepState extends State<EditorStep> {
  late EditSettings _settings;
  bool _rendering = false;
  String? _error;

  EditSettings get _fallback => _fallbackSettings(widget.project, widget.config);

  EditSettings get _saved => _savedSettings(widget.project, widget.config, _fallback);

  @override
  void initState() {
    super.initState();
    _settings = _saved;
  }

  @override
  void didUpdateWidget(covariant EditorStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldSaved = _savedSettings(oldWidget.project, widget.config, _fallbackSettings(oldWidget.project, widget.config));
    final newSaved = _saved;
    final projectChanged = oldWidget.project.id != widget.project.id;
    final wasClean = _settingsSignature(_settings) == _settingsSignature(oldSaved);
    if (projectChanged || (wasClean && _settingsSignature(oldSaved) != _settingsSignature(newSaved))) {
      _settings = newSaved;
    }
  }

  void _apply(EditSettings next) {
    setState(() {
      _settings = next;
      _error = null;
    });
  }

  void _resetDefaults() {
    if (_rendering) return;
    _apply(_fallback);
  }

  Future<void> _render() async {
    if (_rendering) return;
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _rendering = true;
    });
    final ok = await studio.renderDraft(_settings);
    final failure = ok ? null : (studio.actionError ?? 'Render failed');
    if (!ok) studio.clearActionError();
    if (!mounted) return;
    setState(() {
      _rendering = false;
      _error = failure;
    });
    if (ok) {
      showToastOn(messenger, 'Draft rendered. Preview it below, then export for any platform.');
    } else if (failure != null) {
      showToastOn(messenger, failure, icon: Icons.error_outline_rounded, color: AppColors.danger);
    }
  }

  Future<void> _downloadDraft() async {
    final url = widget.project.edit.previewUrl ?? '';
    if (isMockMediaUrl(url)) {
      showInfoToast(context, 'Simulated preview — the downloadable MP4 lands once the render backend is connected.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    showAppToast(context, 'Draft URL copied to clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final config = widget.config;
    final edit = project.edit;
    final previewUrl = edit.previewUrl;
    final hasPreview = previewUrl != null && previewUrl.isNotEmpty;
    final scenes = project.script?.scenes ?? const <Scene>[];
    var totalPlanned = 0.0;
    for (final scene in scenes) {
      totalPlanned += scene.duration;
    }
    final dirty = _settingsSignature(_settings) != _settingsSignature(_saved);
    final job = context.select<StudioProvider, Job?>((studio) => studio.activeJob);
    final progress = (job?.progress ?? 0).clamp(0, 100);
    final studio = context.read<StudioProvider>();

    final headerTrailing = hasPreview
        ? Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const AppPill('Draft ready', color: AppColors.lime, icon: Icons.check_rounded),
              AppPill(formatTime(edit.duration), dark: true, icon: Icons.schedule_rounded),
              AppPill(
                '${edit.width > 0 ? edit.width : 1080}×${edit.height > 0 ? edit.height : 1920}',
                dark: true,
              ),
            ],
          )
        : AppPill(
            '${scenes.length} scenes · ~${formatTime(totalPlanned)}',
            dark: true,
            icon: Icons.movie_creation_outlined,
          );

    final previewCol = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PreviewCard(
          project: project,
          settings: _settings,
          rendering: _rendering,
          progress: progress,
          message: job?.message ?? '',
          error: _error,
          onDownload: () => unawaited(_downloadDraft()),
        ),
        const SizedBox(height: 18),
        _TimelineCard(scenes: scenes, totalPlanned: totalPlanned),
      ],
    );

    final controlsCol = _SettingsCard(
      voices: config.voices,
      settings: _settings,
      rendering: _rendering,
      dirty: dirty,
      hasPreview: hasPreview,
      progress: progress,
      onChanged: _apply,
      onDefaults: _resetDefaults,
      onRender: () => unawaited(_render()),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 07 · Automated edit',
          icon: Icons.movie_creation_outlined,
          title: 'The edit, *done for you.*',
          subtitle:
              'Voiceover, score, captions, motion, transitions and color are assembled automatically. Tune the look, render a draft, and watch it right here.',
          trailing: headerTrailing,
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 980) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [previewCol, const SizedBox(height: 18), controlsCol],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 54, child: previewCol),
                const SizedBox(width: 20),
                Expanded(flex: 46, child: controlsCol),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        ResponsiveGrid(
          minItemWidth: 260,
          maxColumns: 3,
          spacing: 14,
          runSpacing: 14,
          children: [for (final step in _autoSteps) _AutoCard(step: step)],
        ),
        const SizedBox(height: 22),
        StepFooterBar(
          eyebrow: 'Next · Step 08',
          title: 'Export platform-ready versions',
          subtitle: 'YouTube, Shorts, Reels, Facebook and TikTok — 9:16, 16:9 or 1:1 in 720p, 1080p or 4K.',
          actionLabel: 'Continue to export',
          enabled: !_rendering && hasPreview,
          disabledHint: !hasPreview ? 'Render a draft first' : null,
          onAction: () => studio.goTo(StudioStep.export),
        ),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Preview card                                                               */
/* -------------------------------------------------------------------------- */

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.project,
    required this.settings,
    required this.rendering,
    required this.progress,
    required this.message,
    required this.error,
    required this.onDownload,
  });

  final Project project;
  final EditSettings settings;
  final bool rendering;
  final int progress;
  final String message;
  final String? error;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final edit = project.edit;
    final previewUrl = edit.previewUrl ?? '';
    final hasPreview = previewUrl.isNotEmpty;

    final Widget stage;
    if (rendering) {
      stage = _RenderingPanel(progress: progress, message: message);
    } else if (hasPreview) {
      stage = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 296),
          child: Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFF050607),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              boxShadow: const [
                BoxShadow(color: Color(0x80000000), blurRadius: 60, offset: Offset(0, 26)),
              ],
            ),
            child: RenderedPreview(
              project: project,
              url: previewUrl,
              aspect: '9:16',
              settings: settings,
              borderRadius: 24,
            ),
          ),
        ),
      );
    } else {
      stage = const _EmptyDraft();
    }

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 520),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
              gradient: RadialGradient(
                center: const Alignment(0, -0.48),
                radius: 1,
                colors: [
                  Color.lerp(const Color(0xFF0B0D10), AppColors.lime, 0.08)!,
                  const Color(0xFF0B0D10),
                ],
                stops: const [0, 0.56],
              ),
            ),
            child: stage,
          ),
          if (hasPreview && !rendering) ...[
            const SizedBox(height: 16),
            _PreviewFooter(edit: edit, settings: settings, onDownload: onDownload),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            InlineError(error!),
          ],
        ],
      ),
    );
  }
}

class _RenderingPanel extends StatelessWidget {
  const _RenderingPanel({required this.progress, required this.message});

  final int progress;
  final String message;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 390),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const WritingOrbit(icon: Icons.auto_fix_high_rounded, size: 84, iconSize: 18),
          const SizedBox(height: 14),
          const Eyebrow('Rendering draft · 9:16 · 1080×1920'),
          const SizedBox(height: 8),
          Text(
            '$progress%',
            style: AppText.serif(size: 54, weight: FontWeight.w700, color: AppColors.lime, height: 1, letterSpacing: -1.2),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (progress / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: const AlwaysStoppedAnimation(AppColors.lime),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message.isEmpty ? 'Preparing production timeline' : message,
            textAlign: TextAlign.center,
            style: AppText.body(size: 13, weight: FontWeight.w600, color: AppColors.textSoft, height: 1.4),
          ),
          const SizedBox(height: 6),
          Text(
            'Synthesizing voiceover, composing music, applying motion and encoding.',
            textAlign: TextAlign.center,
            style: AppText.body(size: 12, color: AppColors.muted2, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _EmptyDraft extends StatelessWidget {
  const _EmptyDraft();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 390),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.lime.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: AppColors.lime.withValues(alpha: 0.22)),
              ),
              child: const Icon(Icons.movie_creation_outlined, size: 26, color: AppColors.lime),
            ),
            const SizedBox(height: 12),
            Text('No draft yet', style: AppText.serif(size: 26, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              'Check the edit settings, then render your first draft. The auto-editor handles the heavy lifting in a single pass.',
              textAlign: TextAlign.center,
              style: AppText.body(size: 13, color: AppColors.muted, height: 1.62),
            ),
            const SizedBox(height: 14),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in _draftChecklist)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.check_rounded, size: 14, color: AppColors.lime),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(item, style: AppText.body(size: 12.5, color: AppColors.textSoft, height: 1.4)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewFooter extends StatelessWidget {
  const _PreviewFooter({required this.edit, required this.settings, required this.onDownload});

  final EditState edit;
  final EditSettings settings;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final width = edit.width > 0 ? edit.width : 1080;
    final height = edit.height > 0 ? edit.height : 1920;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const MicroLabel('Latest draft'),
        const SizedBox(height: 3),
        Text(_renderedLabel(edit.renderedAt), style: AppText.body(size: 14, weight: FontWeight.w600, color: AppColors.text, height: 1.3)),
        const SizedBox(height: 2),
        Text(
          '${formatTime(edit.duration)} · $width×$height · ${settings.pacing} pacing · ${settings.voiceId} voice',
          style: AppText.body(size: 12, color: AppColors.muted, height: 1.45),
        ),
      ],
    );
    final button = AppButton(
      label: 'Download draft',
      icon: Icons.download_rounded,
      tone: AppButtonTone.ghost,
      small: true,
      onPressed: onDownload,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [copy, const SizedBox(height: 12), button],
          );
        }
        return Row(
          children: [
            Expanded(child: copy),
            const SizedBox(width: 14),
            button,
          ],
        );
      },
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Timeline card                                                              */
/* -------------------------------------------------------------------------- */

class _TimelineCard extends StatelessWidget {
  const _TimelineCard({required this.scenes, required this.totalPlanned});

  final List<Scene> scenes;
  final double totalPlanned;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            eyebrow: const Eyebrow('Timeline', icon: Icons.movie_creation_outlined),
            title: 'Storyboard sequence',
            trailing: Text(
              'Transition names sit between scenes',
              style: AppText.body(size: 12, color: AppColors.muted2, height: 1.4),
            ),
          ),
          const SizedBox(height: 14),
          if (scenes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'No scenes yet — add scenes in the script step to see the timeline.',
                style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.5),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final natural = scenes.length * 74.0 + (scenes.length - 1) * 6.0;
                final width = math.max(constraints.maxWidth, natural);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: SizedBox(
                    width: width,
                    height: 70,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < scenes.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            flex: _segmentFlex(scenes[i]),
                            child: _TimelineSegment(key: ValueKey(scenes[i].id), scene: scenes[i], index: i),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _scaleLabel('0:00'),
              _scaleLabel(formatTime(totalPlanned / 2)),
              _scaleLabel(formatTime(totalPlanned)),
            ],
          ),
        ],
      ),
    );
  }
}

int _segmentFlex(Scene scene) {
  final duration = scene.duration.isFinite && scene.duration > 0 ? scene.duration : 4.0;
  return (math.max(2.5, duration) * 10).round();
}

Widget _scaleLabel(String label) {
  return Text(label, style: AppText.body(size: 10.5, color: AppColors.muted2, height: 1.2));
}

class _TimelineSegment extends StatelessWidget {
  const _TimelineSegment({super.key, required this.scene, required this.index});

  final Scene scene;
  final int index;

  @override
  Widget build(BuildContext context) {
    final barColor = HSVColor.fromAHSV(1, ((index * 47 + 74) % 360).toDouble(), 0.62, 0.62)
        .toColor()
        .withValues(alpha: 0.85);
    final label = scene.label.trim().isEmpty ? 'Scene' : scene.label.trim();
    return Tooltip(
      message: '${_pad2(index + 1)} · $label · ${scene.duration.toStringAsFixed(1)}s',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.025),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line),
          ),
          child: MediaQuery.withNoTextScaling(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(height: 3, color: barColor),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pad2(index + 1),
                          style: AppText.serif(size: 10.5, color: AppColors.muted, height: 1.2, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body(size: 11, weight: FontWeight.w600, color: AppColors.textSoft, height: 1.2),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${scene.duration.toStringAsFixed(1)}s',
                          style: AppText.body(size: 10, color: AppColors.muted2, height: 1.2),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Settings card                                                              */
/* -------------------------------------------------------------------------- */

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.voices,
    required this.settings,
    required this.rendering,
    required this.dirty,
    required this.hasPreview,
    required this.progress,
    required this.onChanged,
    required this.onDefaults,
    required this.onRender,
  });

  final List<Voice> voices;
  final EditSettings settings;
  final bool rendering;
  final bool dirty;
  final bool hasPreview;
  final int progress;
  final ValueChanged<EditSettings> onChanged;
  final VoidCallback onDefaults;
  final VoidCallback onRender;

  @override
  Widget build(BuildContext context) {
    final enabled = !rendering;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            eyebrow: const Eyebrow('Edit settings'),
            title: 'Direct the automation',
            trailing: AppButton(
              label: 'Defaults',
              icon: Icons.restart_alt_rounded,
              tone: AppButtonTone.ghost,
              small: true,
              onPressed: enabled ? onDefaults : null,
            ),
          ),
          const SizedBox(height: 6),
          _SettingGroup(
            icon: Icons.mic_none_rounded,
            title: 'Voiceover',
            subtitle: 'Narration voice for every scene',
            enabled: enabled,
            children: [
              AppSelect<String>(
                value: settings.voiceId,
                enabled: enabled,
                hint: 'Default voice',
                options: [
                  for (final voice in voices)
                    SelectOption(value: voice.id, label: '${voice.name} · ${voice.locale} · ${voice.tone}'),
                ],
                onChanged: (value) => onChanged(settings.copyWith(voiceId: value)),
              ),
            ],
          ),
          _SettingGroup(
            icon: Icons.music_note_rounded,
            title: 'Music bed',
            subtitle: 'Procedurally composed score',
            enabled: enabled,
            children: [
              AppSegmented<String>(
                value: settings.music,
                enabled: enabled,
                options: _segmentOptions(_musicChoices),
                onChanged: (value) => onChanged(settings.copyWith(music: value)),
              ),
              _VolumeSlider(
                value: settings.musicVolume,
                enabled: enabled && settings.music != 'none',
                onChanged: (value) => onChanged(settings.copyWith(musicVolume: value)),
              ),
            ],
          ),
          _SettingGroup(
            icon: Icons.subtitles_outlined,
            title: 'Captions',
            subtitle: 'Burned-in subtitles and headline treatment',
            enabled: enabled,
            trailing: AppSwitch(
              value: settings.captions,
              enabled: enabled,
              onChanged: (value) => onChanged(settings.copyWith(captions: value)),
            ),
            children: [
              AppSegmented<String>(
                value: settings.captionStyle,
                enabled: enabled && settings.captions,
                options: _segmentOptions(_captionStyleChoices),
                onChanged: (value) => onChanged(settings.copyWith(captionStyle: value)),
              ),
            ],
          ),
          _SettingGroup(
            icon: Icons.play_circle_outline_rounded,
            title: 'Pacing',
            subtitle: 'Breathing room between cuts',
            enabled: enabled,
            children: [
              AppSegmented<String>(
                value: settings.pacing,
                enabled: enabled,
                options: _segmentOptions(_pacingChoices),
                onChanged: (value) => onChanged(settings.copyWith(pacing: value)),
              ),
              const MicroLabel('In-frame motion', color: AppColors.muted2),
              AppSegmented<String>(
                value: settings.motion,
                enabled: enabled,
                options: _segmentOptions(_motionChoices),
                onChanged: (value) => onChanged(settings.copyWith(motion: value)),
              ),
            ],
          ),
          _SettingGroup(
            icon: Icons.palette_outlined,
            title: 'Color grade',
            subtitle: 'Applied to backgrounds, lighting and highlights',
            enabled: enabled,
            last: true,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final grade in _gradeChoices)
                    _GradeChip(
                      label: grade.label,
                      swatch: AppColors.fromHex(grade.swatch, fallback: AppColors.muted),
                      active: settings.colorGrade == grade.value,
                      enabled: enabled,
                      onTap: () => onChanged(settings.copyWith(colorGrade: grade.value)),
                    ),
                ],
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dirty && enabled) ...[
                  _DirtyNote(
                    hasPreview
                        ? 'Settings changed — re-render to apply them.'
                        : 'Your selected settings will be used for this render.',
                  ),
                  const SizedBox(height: 10),
                ],
                AppButton(
                  label: rendering
                      ? 'Rendering… $progress%'
                      : hasPreview
                          ? (dirty ? 'Re-render draft' : 'Draft is up to date')
                          : 'Render draft video',
                  icon: rendering
                      ? null
                      : hasPreview
                          ? (dirty ? Icons.refresh_rounded : Icons.check_rounded)
                          : Icons.auto_fix_high_rounded,
                  tone: AppButtonTone.primary,
                  large: true,
                  expand: true,
                  busy: rendering,
                  onPressed: (rendering || (hasPreview && !dirty)) ? null : onRender,
                ),
                if (hasPreview && !dirty) ...[
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Render again',
                    icon: Icons.refresh_rounded,
                    tone: AppButtonTone.ghost,
                    small: true,
                    expand: true,
                    onPressed: rendering ? null : onRender,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingGroup extends StatelessWidget {
  const _SettingGroup({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.children,
    this.trailing,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final List<Widget> children;
  final Widget? trailing;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.62,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.lime.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.lime.withValues(alpha: 0.2)),
                  ),
                  child: Icon(icon, size: 15, color: AppColors.lime),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: AppText.body(size: 13.5, weight: FontWeight.w600, color: AppColors.text, height: 1.25),
                      ),
                      const SizedBox(height: 1),
                      Text(subtitle, style: AppText.body(size: 11.5, color: AppColors.muted, height: 1.3)),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
            if (children.isNotEmpty) ...[
              const SizedBox(height: 11),
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 11),
                children[i],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({required this.value, required this.enabled, required this.onChanged});

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final percent = (value * 100).round().clamp(0, 80);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Music level', style: AppText.body(size: 12, color: AppColors.muted, height: 1.3)),
              Text(
                '$percent%',
                style: AppText.body(size: 12, color: AppColors.text, weight: FontWeight.w600, height: 1.3),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              activeTrackColor: AppColors.lime,
              inactiveTrackColor: Colors.white.withValues(alpha: 0.12),
              thumbColor: AppColors.lime,
              overlayColor: AppColors.lime.withValues(alpha: 0.16),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: percent.toDouble(),
              min: 0,
              max: 80,
              divisions: 40,
              onChanged: enabled ? (next) => onChanged(next.round() / 100) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _GradeChip extends StatelessWidget {
  const _GradeChip({
    required this.label,
    required this.swatch,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final Color swatch;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.lime : AppColors.textSoft;
    final radius = BorderRadius.circular(999);
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: active ? AppColors.lime.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.025),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: active ? AppColors.lime.withValues(alpha: 0.5) : AppColors.line),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                  ),
                ),
                const SizedBox(width: 7),
                Text(label, style: AppText.body(size: 12, weight: FontWeight.w600, color: fg, height: 1.2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DirtyNote extends StatelessWidget {
  const _DirtyNote(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.auto_awesome_rounded, size: 13, color: AppColors.amber),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(message, style: AppText.body(size: 12, color: const Color(0xFFFFD0A1), height: 1.45)),
        ),
      ],
    );
  }
}

class _AutoCard extends StatelessWidget {
  const _AutoCard({required this.step});

  final _AutoStep step;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: step.icon, size: 34),
          const SizedBox(height: 12),
          Text(
            step.title,
            style: AppText.body(size: 13.5, weight: FontWeight.w600, color: AppColors.text, height: 1.3),
          ),
          const SizedBox(height: 6),
          Text(step.copy, style: AppText.body(size: 12, color: AppColors.muted, height: 1.55)),
        ],
      ),
    );
  }
}
