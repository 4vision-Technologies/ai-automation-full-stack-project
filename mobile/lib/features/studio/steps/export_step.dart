import 'dart:async';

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
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../core/widgets/scene_frame.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/rendered_preview.dart';
import '../widgets/step_header.dart';

/* -------------------------------------------------------------------------- */
/* Copy + option tables                                                       */
/* -------------------------------------------------------------------------- */

class _PresetStyle {
  const _PresetStyle(this.short, this.color);

  final String short;
  final String color;
}

const Map<String, _PresetStyle> _presetStyles = {
  'youtube': _PresetStyle('YT', '#FF4444'),
  'shorts': _PresetStyle('SH', '#FF4444'),
  'reels': _PresetStyle('IG', '#E1306C'),
  'facebook': _PresetStyle('FB', '#1877F2'),
  'tiktok': _PresetStyle('TT', '#25F4EE'),
  'square': _PresetStyle('SQ', '#D8FF5F'),
};

const _PresetStyle _fallbackStyle = _PresetStyle('EX', '#D8FF5F');

_PresetStyle _styleFor(String presetId) => _presetStyles[presetId] ?? _fallbackStyle;

IconData _aspectIcon(String aspect) {
  if (aspect == '16:9') return Icons.tv_rounded;
  if (aspect == '1:1') return Icons.crop_square_rounded;
  return Icons.smartphone_rounded;
}

String _aspectWord(String aspect) {
  if (aspect == '16:9') return 'Landscape';
  if (aspect == '1:1') return 'Square';
  return 'Vertical';
}

double _previewRatio(String aspect) {
  if (aspect == '16:9') return 16 / 9;
  if (aspect == '1:1') return 1;
  return 9 / 16;
}

double _frameWidth(String aspect) {
  if (aspect == '16:9') return 560;
  if (aspect == '1:1') return 320;
  return 248;
}

double _dialogWidth(String aspect) {
  if (aspect == '16:9') return 480;
  if (aspect == '1:1') return 300;
  return 240;
}

({int width, int height}) _dimsFor(String aspect, String resolution) {
  final baseW = aspect == '16:9' ? 1920 : 1080;
  final baseH = aspect == '9:16' ? 1920 : 1080;
  final factor = resolution == '4K' ? 2.0 : (resolution == '720p' ? 2 / 3 : 1.0);
  int even(int value) => ((value * factor) / 2).round() * 2;
  return (width: even(baseW), height: even(baseH));
}

String _stampLabel(String? iso) {
  final date = DateTime.tryParse(iso ?? '')?.toLocal();
  if (date == null) return '';
  return '${formatShortDate(date)} · ${formatClock(date)}';
}

Future<void> _downloadRecord(BuildContext context, ExportRecord record) async {
  final url = record.url ?? '';
  if (isMockMediaUrl(url)) {
    showInfoToast(context, 'Mock export — the real MP4 download lands once the render backend is connected.');
    return;
  }
  await Clipboard.setData(ClipboardData(text: url));
  if (!context.mounted) return;
  showAppToast(context, 'Download URL copied to clipboard.');
}

/// Step 08 — Multi-platform export: picks a destination preset, aspect and
/// resolution, renders the variant, and keeps an export library with previews.
class ExportStep extends StatefulWidget {
  const ExportStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  State<ExportStep> createState() => _ExportStepState();
}

class _ExportStepState extends State<ExportStep> {
  late String _presetId;
  late String _aspect;
  late String _resolution;
  bool _safeZones = true;
  bool _exporting = false;
  String? _error;
  Timer? _pollTimer;

  List<ExportPreset> get _presets => widget.config.exportPresets;

  List<Scene> get _scenes => widget.project.script?.scenes ?? const <Scene>[];

  ExportRecord? get _latestExport =>
      widget.project.exports.isEmpty ? null : widget.project.exports.last;

  ExportPreset? get _preset {
    for (final item in _presets) {
      if (item.id == _presetId) return item;
    }
    return _presets.isNotEmpty ? _presets.first : null;
  }

  bool get _hasStaleRendering => widget.project.exports.any((record) => record.isRendering);

  @override
  void initState() {
    super.initState();
    final presets = widget.config.exportPresets;
    final latest = _latestExport;
    ExportPreset? initial;
    for (final preset in presets) {
      if (preset.id == latest?.presetId) {
        initial = preset;
        break;
      }
    }
    if (initial == null) {
      for (final preset in presets) {
        if (preset.id == 'shorts') {
          initial = preset;
          break;
        }
      }
    }
    initial ??= presets.isNotEmpty ? presets.first : null;
    _presetId = initial?.id ?? 'shorts';
    _aspect = initial?.aspect ?? '9:16';
    _resolution = initial?.resolution ?? '1080p';
    _syncPollTimer();
  }

  @override
  void didUpdateWidget(covariant ExportStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPollTimer();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _quietRefresh() async {
    if (!mounted) return;
    final studio = context.read<StudioProvider>();
    await studio.refreshProject();
    if (studio.actionError != null) studio.clearActionError();
  }

  void _syncPollTimer() {
    final needs = !_exporting && _hasStaleRendering;
    if (needs) {
      _pollTimer ??= Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_quietRefresh()));
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _selectPreset(ExportPreset preset) {
    if (_exporting) return;
    setState(() {
      _presetId = preset.id;
      _aspect = preset.aspect;
      _resolution = preset.resolution;
      _error = null;
    });
  }

  Future<void> _runExport() async {
    if (_exporting) return;
    final preset = _preset;
    if (preset == null) return;
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _exporting = true;
    });
    _syncPollTimer();
    final ok = await studio.createExport(
      presetId: preset.id,
      aspect: _aspect,
      resolution: _resolution,
    );
    final failure = ok ? null : (studio.actionError ?? 'Export failed');
    if (!ok) studio.clearActionError();
    if (!mounted) return;
    setState(() {
      _exporting = false;
      _error = failure;
    });
    _syncPollTimer();
    if (ok) {
      showToastOn(messenger, '${preset.platform} export ready — preview or download below.');
      return;
    }
    if (failure != null) {
      showToastOn(messenger, failure, icon: Icons.error_outline_rounded, color: AppColors.danger);
    }
    unawaited(_quietRefresh());
  }

  Future<void> _openPreview(ExportRecord record) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ExportPreviewDialog(project: widget.project, record: record),
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final config = widget.config;
    final studio = context.read<StudioProvider>();
    final scenes = _scenes;

    if (scenes.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StepHeader(
            eyebrow: 'Step 08 · Multi-platform export',
            icon: Icons.movie_creation_outlined,
            title: 'Nothing to *export yet.*',
            subtitle: 'Generate a storyboard and draft first, then come back to publish-ready renders.',
          ),
          const SizedBox(height: 20),
          StepErrorPanel(
            title: 'Storyboard missing',
            message: 'Exports are rendered from your approved storyboard and edited draft.',
            actionLabel: 'Go to script',
            actionIcon: Icons.arrow_back_rounded,
            icon: Icons.movie_creation_outlined,
            onAction: () => studio.goTo(StudioStep.script),
          ),
        ],
      );
    }

    final exportsList = [...project.exports]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final readyCount = exportsList.where((record) => record.isReady).length;
    final editSettings = project.edit.settings;
    final preset = _preset;
    final dims = _dimsFor(_aspect, _resolution);
    final job = context.select<StudioProvider, Job?>((state) => state.activeJob);
    final progress = _exporting ? (job?.progress ?? 0).clamp(0, 100) : 0;
    final message = _exporting ? (job?.message ?? '') : '';

    final previewCol = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SafeZoneCard(
          project: project,
          config: config,
          scene: scenes.first,
          totalScenes: scenes.length,
          editSettings: editSettings,
          aspect: _aspect,
          dims: dims,
          safeZones: _safeZones,
          onToggleSafeZones: () => setState(() => _safeZones = !_safeZones),
          onAdjustEdit: () => studio.goTo(StudioStep.edit),
        ),
        const SizedBox(height: 18),
        _ExportLibraryCard(
          exports: exportsList,
          onRefresh: () => unawaited(_quietRefresh()),
          onPreview: (record) => unawaited(_openPreview(record)),
        ),
      ],
    );

    final controlsCol = _DestinationCard(
      presets: _presets,
      preset: preset,
      presetId: _presetId,
      aspect: _aspect,
      resolution: _resolution,
      dims: dims,
      exporting: _exporting,
      progress: progress,
      message: message,
      error: _error,
      onSelectPreset: _selectPreset,
      onAspect: (value) => setState(() {
        _aspect = value;
        _error = null;
      }),
      onResolution: (value) => setState(() {
        _resolution = value;
        _error = null;
      }),
      onExport: () => unawaited(_runExport()),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 08 · Multi-platform export',
          icon: Icons.movie_creation_outlined,
          title: 'Ready for *every feed.*',
          subtitle:
              'Render platform-optimized versions from the same edit — choose where it’s going, confirm the frame and resolution, then export.',
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppPill('$readyCount ready', color: AppColors.lime, icon: Icons.check_rounded),
              AppPill('${formatTime(project.edit.duration)} runtime', dark: true, icon: Icons.schedule_rounded),
            ],
          ),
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
                Expanded(flex: 23, child: previewCol),
                const SizedBox(width: 20),
                Expanded(flex: 17, child: controlsCol),
              ],
            );
          },
        ),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Safe-zone preview card                                                     */
/* -------------------------------------------------------------------------- */

class _SafeZoneCard extends StatelessWidget {
  const _SafeZoneCard({
    required this.project,
    required this.config,
    required this.scene,
    required this.totalScenes,
    required this.editSettings,
    required this.aspect,
    required this.dims,
    required this.safeZones,
    required this.onToggleSafeZones,
    required this.onAdjustEdit,
  });

  final Project project;
  final AppConfig config;
  final Scene scene;
  final int totalScenes;
  final EditSettings editSettings;
  final String aspect;
  final ({int width, int height}) dims;
  final bool safeZones;
  final VoidCallback onToggleSafeZones;
  final VoidCallback onAdjustEdit;

  @override
  Widget build(BuildContext context) {
    final voiceId = editSettings.voiceId.isNotEmpty
        ? editSettings.voiceId
        : (project.character?.voiceId ?? 'Studio');
    return AppCard(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            eyebrow: const Eyebrow('Safe-zone preview', icon: Icons.visibility_outlined),
            title: 'How it will sit in the feed',
            trailing: _SafeZoneToggle(active: safeZones, onTap: onToggleSafeZones),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
              gradient: RadialGradient(
                center: const Alignment(0, -0.44),
                radius: 1,
                colors: [
                  Color.lerp(const Color(0xFF0B0D10), AppColors.lime, 0.07)!,
                  const Color(0xFF0B0D10),
                ],
                stops: const [0, 0.6],
              ),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: _frameWidth(aspect)),
                child: _ExportFrame(
                  project: project,
                  config: config,
                  scene: scene,
                  totalScenes: totalScenes,
                  editSettings: editSettings,
                  aspect: aspect,
                  dims: dims,
                  safeZones: safeZones,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ResponsiveGrid(
            minItemWidth: 150,
            maxColumns: 3,
            spacing: 10,
            runSpacing: 10,
            children: [
              _MetaTile(label: 'Headlines & captions', value: 'Positioned inside the safe area'),
              _MetaTile(
                label: 'Source edit',
                value: '${editSettings.pacing} pacing · ${editSettings.colorGrade} grade',
              ),
              _MetaTile(label: 'Audio', value: '$voiceId voiceover + score'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.auto_awesome_rounded, size: 14, color: AppColors.lime),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Exports reuse the voice, pacing, captions and color grade from your latest draft.',
                      style: AppText.body(size: 12, color: AppColors.muted, height: 1.55),
                    ),
                    _TextLink(label: 'Adjust in Auto-edit', onTap: onAdjustEdit),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExportFrame extends StatelessWidget {
  const _ExportFrame({
    required this.project,
    required this.config,
    required this.scene,
    required this.totalScenes,
    required this.editSettings,
    required this.aspect,
    required this.dims,
    required this.safeZones,
  });

  final Project project;
  final AppConfig config;
  final Scene scene;
  final int totalScenes;
  final EditSettings editSettings;
  final String aspect;
  final ({int width, int height}) dims;
  final bool safeZones;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF050607),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        boxShadow: const [BoxShadow(color: Color(0x75000000), blurRadius: 60, offset: Offset(0, 24))],
      ),
      child: AspectRatio(
        aspectRatio: _previewRatio(aspect),
        child: Stack(
          fit: StackFit.expand,
          children: [
            SceneFrame(
              project: project,
              scene: scene,
              aspect: aspect,
              captions: editSettings.captions,
              grade: editSettings.colorGrade,
              sceneIndex: 0,
              totalScenes: totalScenes,
              backgrounds: config.backgrounds,
              borderRadius: 0,
            ),
            if (safeZones) _SafeZoneOverlay(aspect: aspect),
            Positioned(
              top: 10,
              left: 10,
              child: _FrameTag(aspect: aspect, dims: dims),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafeZoneOverlay extends StatelessWidget {
  const _SafeZoneOverlay({required this.aspect});

  final String aspect;

  @override
  Widget build(BuildContext context) {
    final line = AppColors.lime.withValues(alpha: 0.68);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final children = <Widget>[];
        if (aspect == '9:16') {
          children.addAll([
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: h * 0.09,
              child: _ZoneBox(label: 'Top UI', border: Border(bottom: BorderSide(color: line, width: 1.5))),
            ),
            Positioned(
              top: h * 0.09,
              right: 0,
              bottom: h * 0.2,
              width: w * 0.16,
              child: _ZoneBox(
                label: 'Actions',
                vertical: true,
                border: Border(left: BorderSide(color: line, width: 1.5)),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: h * 0.2,
              child: _ZoneBox(
                label: 'Caption & UI safe zone',
                border: Border(top: BorderSide(color: line, width: 1.5)),
              ),
            ),
          ]);
        } else if (aspect == '16:9') {
          children.add(
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: h * 0.14,
              child: _ZoneBox(
                label: 'Progress bar & controls',
                border: Border(top: BorderSide(color: line, width: 1.5)),
              ),
            ),
          );
        } else {
          children.add(
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: h * 0.17,
              child: _ZoneBox(
                label: 'Feed UI safe zone',
                border: Border(top: BorderSide(color: line, width: 1.5)),
              ),
            ),
          );
        }
        return Stack(children: children);
      },
    );
  }
}

class _ZoneBox extends StatelessWidget {
  const _ZoneBox({required this.label, required this.border, this.vertical = false});

  final String label;
  final BoxBorder border;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final text = Container(
      padding: vertical
          ? const EdgeInsets.symmetric(horizontal: 2, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF090A0C).withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label.toUpperCase(),
        maxLines: 1,
        style: AppText.body(size: 8.5, weight: FontWeight.w700, color: AppColors.lime, height: 1.4)
            .copyWith(letterSpacing: 0.68),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: border,
        color: AppColors.lime.withValues(alpha: 0.05),
      ),
      child: Center(
        child: vertical ? RotatedBox(quarterTurns: 1, child: text) : text,
      ),
    );
  }
}

class _FrameTag extends StatelessWidget {
  const _FrameTag({required this.aspect, required this.dims});

  final String aspect;
  final ({int width, int height}) dims;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF090A0C).withValues(alpha: 0.76),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_aspectIcon(aspect), size: 13, color: AppColors.textSoft),
          const SizedBox(width: 5),
          Text(
            '$aspect · ${dims.width}×${dims.height}',
            style: AppText.body(size: 10.5, weight: FontWeight.w700, color: AppColors.text, height: 1.2),
          ),
        ],
      ),
    );
  }
}

class _SafeZoneToggle extends StatelessWidget {
  const _SafeZoneToggle({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.lime : AppColors.muted;
    final radius = BorderRadius.circular(999);
    return Material(
      color: active ? AppColors.lime.withValues(alpha: 0.13) : Colors.white.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: active ? AppColors.lime.withValues(alpha: 0.45) : AppColors.line),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_outlined, size: 13, color: fg),
              const SizedBox(width: 5),
              Text(
                'Safe zones ${active ? 'on' : 'off'}',
                style: AppText.body(size: 12, weight: FontWeight.w600, color: fg, height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaTile extends StatelessWidget {
  const _MetaTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.022),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: AppText.mono(size: 10, color: AppColors.muted2, letterSpacing: 1.1)),
          const SizedBox(height: 4),
          Text(value, style: AppText.body(size: 12.5, weight: FontWeight.w600, color: AppColors.textSoft, height: 1.4)),
        ],
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        child: Text(label, style: AppText.body(size: 12, weight: FontWeight.w600, color: AppColors.lime, height: 1.55)),
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Export library                                                             */
/* -------------------------------------------------------------------------- */

class _ExportLibraryCard extends StatelessWidget {
  const _ExportLibraryCard({required this.exports, required this.onRefresh, required this.onPreview});

  final List<ExportRecord> exports;
  final VoidCallback onRefresh;
  final ValueChanged<ExportRecord> onPreview;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            eyebrow: const Eyebrow('Export library', icon: Icons.download_rounded),
            title: 'Rendered files',
            trailing: AppButton(
              label: 'Refresh',
              icon: Icons.refresh_rounded,
              tone: AppButtonTone.ghost,
              small: true,
              onPressed: onRefresh,
            ),
          ),
          const SizedBox(height: 14),
          if (exports.isEmpty)
            const _EmptyLibrary()
          else
            for (var i = 0; i < exports.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ExportRow(
                key: ValueKey(exports[i].id),
                record: exports[i],
                onPreview: () => onPreview(exports[i]),
              ),
            ],
        ],
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.015),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.lineStrong),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.lime.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.lime.withValues(alpha: 0.22)),
            ),
            child: const Icon(Icons.movie_creation_outlined, size: 22, color: AppColors.lime),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('No exports yet', style: AppText.body(size: 14, weight: FontWeight.w600, color: AppColors.text, height: 1.3)),
                const SizedBox(height: 3),
                Text(
                  'Pick a destination on the right and render your first platform-ready file.',
                  style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExportRow extends StatelessWidget {
  const _ExportRow({super.key, required this.record, required this.onPreview});

  final ExportRecord record;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(record.presetId);
    final dims = record.width > 0 && record.height > 0 ? '${record.width}×${record.height}' : '';
    final stamp = _stampLabel(record.completedAt ?? record.createdAt);
    final title = record.label.isNotEmpty ? record.label : record.platform;

    final meta = Wrap(
      spacing: 11,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _MetaBit(text: record.aspect, icon: _aspectIcon(record.aspect)),
        _MetaBit(text: record.resolution),
        if (dims.isNotEmpty) _MetaBit(text: dims),
        if (record.isReady) _MetaBit(text: formatBytes(record.size)),
        if (record.isReady && record.duration > 0) _MetaBit(text: formatTime(record.duration)),
        if (stamp.isNotEmpty) _MetaBit(text: stamp),
      ],
    );

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: AppText.body(size: 14, weight: FontWeight.w600, color: AppColors.text, height: 1.3)),
            if (record.format.isNotEmpty) TagChip(record.format, quiet: true),
            if (record.isReady) const AppPill('Ready', color: AppColors.lime, icon: Icons.check_rounded),
            if (record.isRendering) const AppPill('Rendering', dark: true, busy: true),
            if (!record.isReady && !record.isRendering) const AppPill('Failed', color: AppColors.danger),
          ],
        ),
        const SizedBox(height: 5),
        meta,
        if (!record.isReady && !record.isRendering && (record.error ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(record.error!, style: AppText.body(size: 12, color: AppColors.danger, height: 1.45)),
        ],
      ],
    );

    final body = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ExportLogo(short: style.short, color: style.color),
        const SizedBox(width: 12),
        Expanded(child: main),
      ],
    );

    final canOpen = record.isReady && (record.url ?? '').isNotEmpty;
    final actions = canOpen
        ? Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                label: 'Preview',
                icon: Icons.play_arrow_rounded,
                tone: AppButtonTone.dark,
                small: true,
                onPressed: onPreview,
              ),
              AppButton(
                label: 'Download',
                icon: Icons.download_rounded,
                tone: AppButtonTone.primary,
                small: true,
                onPressed: () => unawaited(_downloadRecord(context, record)),
              ),
            ],
          )
        : Text(
            record.isRendering ? 'Working…' : 'Unavailable',
            style: AppText.body(size: 12, color: AppColors.muted2, height: 1.4),
          );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.022),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [body, const SizedBox(height: 10), Align(alignment: Alignment.centerRight, child: actions)],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Expanded(child: body), const SizedBox(width: 12), actions],
          );
        },
      ),
    );
  }
}

class _ExportLogo extends StatelessWidget {
  const _ExportLogo({required this.short, required this.color, this.size = 38});

  final String short;
  final String color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = AppColors.fromHex(color, fallback: AppColors.lime);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.29),
      ),
      child: Text(
        short,
        style: AppText.body(size: size * 0.32, weight: FontWeight.w800, color: tint, height: 1).copyWith(letterSpacing: 0.4),
      ),
    );
  }
}

class _MetaBit extends StatelessWidget {
  const _MetaBit({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 12, color: AppColors.muted), const SizedBox(width: 4)],
        Text(text, style: AppText.body(size: 11.5, color: AppColors.muted, height: 1.35)),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Destination card                                                           */
/* -------------------------------------------------------------------------- */

class _DestinationCard extends StatelessWidget {
  const _DestinationCard({
    required this.presets,
    required this.preset,
    required this.presetId,
    required this.aspect,
    required this.resolution,
    required this.dims,
    required this.exporting,
    required this.progress,
    required this.message,
    required this.error,
    required this.onSelectPreset,
    required this.onAspect,
    required this.onResolution,
    required this.onExport,
  });

  final List<ExportPreset> presets;
  final ExportPreset? preset;
  final String presetId;
  final String aspect;
  final String resolution;
  final ({int width, int height}) dims;
  final bool exporting;
  final int progress;
  final String message;
  final String? error;
  final ValueChanged<ExportPreset> onSelectPreset;
  final ValueChanged<String> onAspect;
  final ValueChanged<String> onResolution;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final enabled = !exporting;
    final sizeLabel = resolution == '4K' ? 'Large · 4K' : (resolution == '720p' ? 'Compact' : 'Standard');
    final platform = preset?.platform ?? 'video';
    return AppCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeading(eyebrow: Eyebrow('Destination'), title: 'Platform preset'),
          const SizedBox(height: 14),
          for (var i = 0; i < presets.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _PresetTile(
              key: ValueKey(presets[i].id),
              preset: presets[i],
              active: presets[i].id == presetId,
              enabled: enabled,
              onTap: () => onSelectPreset(presets[i]),
            ),
          ],
          const SizedBox(height: 16),
          LabeledField(
            label: 'Aspect ratio',
            child: AppSegmented<String>(
              value: aspect,
              enabled: enabled,
              options: const [
                SegmentOption(value: '9:16', label: '9:16', hint: 'Vertical', icon: Icons.smartphone_rounded),
                SegmentOption(value: '16:9', label: '16:9', hint: 'Landscape', icon: Icons.tv_rounded),
                SegmentOption(value: '1:1', label: '1:1', hint: 'Square', icon: Icons.crop_square_rounded),
              ],
              onChanged: onAspect,
            ),
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: 'Resolution',
            child: AppSegmented<String>(
              value: resolution,
              enabled: enabled,
              options: const [
                SegmentOption(value: '720p', label: '720p', hint: 'Fast'),
                SegmentOption(value: '1080p', label: '1080p', hint: 'Recommended'),
                SegmentOption(value: '4K', label: '4K', hint: 'Slowest'),
              ],
              onChanged: onResolution,
            ),
          ),
          const SizedBox(height: 14),
          ResponsiveGrid(
            minItemWidth: 96,
            maxColumns: 3,
            spacing: 8,
            runSpacing: 8,
            children: [
              _SummaryTile(label: 'Output', value: '${dims.width} × ${dims.height}'),
              _SummaryTile(label: 'Format', value: '${_aspectWord(aspect)} MP4'),
              _SummaryTile(label: 'Est. size', value: sizeLabel),
            ],
          ),
          if (preset != null && preset!.note.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(preset!.note, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.55)),
          ],
          if (resolution == '4K') ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.error_outline_rounded, size: 13, color: AppColors.amber),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '4K renders take noticeably longer — consider exporting 1080p first.',
                    style: AppText.body(size: 12.5, color: const Color(0xFFFFD0A1), height: 1.55),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          if (exporting)
            _ExportProgressPanel(platform: platform, progress: progress, message: message, dims: dims)
          else
            AppButton(
              label: 'Export $platform · $resolution',
              icon: Icons.download_rounded,
              tone: AppButtonTone.primary,
              large: true,
              expand: true,
              onPressed: preset == null ? null : onExport,
            ),
          if (error != null) ...[
            const SizedBox(height: 12),
            InlineError(error!),
          ],
          const SizedBox(height: 12),
          Text(
            'Every export is rendered locally from your draft settings and saved to this project.',
            textAlign: TextAlign.center,
            style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    super.key,
    required this.preset,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final ExportPreset preset;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(preset.id);
    final radius = BorderRadius.circular(14);
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: active ? AppColors.lime.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.025),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: active ? AppColors.lime.withValues(alpha: 0.55) : AppColors.line),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Row(
              children: [
                _ExportLogo(short: style.short, color: style.color, size: 34),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        preset.platform,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(size: 13, weight: FontWeight.w600, color: AppColors.text, height: 1.25),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${preset.format} · ${preset.aspect} · ${preset.resolution}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(size: 10.5, color: AppColors.muted, height: 1.3),
                      ),
                    ],
                  ),
                ),
                if (active) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(color: AppColors.lime.withValues(alpha: 0.16), shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded, size: 13, color: AppColors.lime),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0D10),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: AppText.mono(size: 9.5, color: AppColors.muted2, letterSpacing: 1)),
          const SizedBox(height: 4),
          Text(value, style: AppText.body(size: 11.5, weight: FontWeight.w600, color: AppColors.textSoft, height: 1.35)),
        ],
      ),
    );
  }
}

class _ExportProgressPanel extends StatelessWidget {
  const _ExportProgressPanel({
    required this.platform,
    required this.progress,
    required this.message,
    required this.dims,
  });

  final String platform;
  final int progress;
  final String message;
  final ({int width, int height}) dims;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.lime.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.lime.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Rendering $platform export',
                        style: AppText.body(size: 12.5, weight: FontWeight.w600, color: AppColors.text, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$progress%',
                style: AppText.serif(size: 23, weight: FontWeight.w700, color: AppColors.lime, height: 1),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (progress / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: const AlwaysStoppedAnimation(AppColors.lime),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            message.isEmpty ? 'Preparing timeline' : message,
            style: AppText.body(size: 12, color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 6),
          Text(
            'Rendering ${dims.width}×${dims.height} · voiceover, captions, transitions and audio mix included. '
            'You can keep this screen open — the file lands in the export library automatically.',
            textAlign: TextAlign.center,
            style: AppText.body(size: 12, color: AppColors.muted2, height: 1.5),
          ),
        ],
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Preview dialog                                                             */
/* -------------------------------------------------------------------------- */

class _ExportPreviewDialog extends StatelessWidget {
  const _ExportPreviewDialog({required this.project, required this.record});

  final Project project;
  final ExportRecord record;

  @override
  Widget build(BuildContext context) {
    final url = record.url ?? '';
    final mock = isMockMediaUrl(url);
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      backgroundColor: AppColors.bgElev,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: AppColors.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Eyebrow(
                            '${record.platform} · ${record.aspect} · ${record.resolution}',
                            icon: _aspectIcon(record.aspect),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${record.width}×${record.height} · ${formatBytes(record.size)}',
                            style: AppText.body(size: 13, weight: FontWeight.w600, color: AppColors.text, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconAction(
                      icon: Icons.close_rounded,
                      tooltip: 'Close preview',
                      filled: false,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: _dialogWidth(record.aspect)),
                    child: RenderedPreview(
                      project: project,
                      url: url,
                      aspect: record.aspect,
                      settings: project.edit.settings,
                      autoPlay: true,
                      borderRadius: 18,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  mock
                      ? 'Simulated preview — frames and captions painted on-device. Real MP4 encoding ships with the backend.'
                      : 'Encoded with H.264 video + AAC audio, fast-start enabled.',
                  style: AppText.body(size: 11.5, color: AppColors.muted, height: 1.5),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      label: 'Close',
                      tone: AppButtonTone.ghost,
                      small: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    AppButton(
                      label: 'Download MP4',
                      icon: Icons.download_rounded,
                      tone: AppButtonTone.primary,
                      small: true,
                      onPressed: () => unawaited(_downloadRecord(context, record)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
