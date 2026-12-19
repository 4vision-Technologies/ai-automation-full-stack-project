import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/page_layout.dart';
import '../../core/widgets/pills.dart';
import '../../core/widgets/responsive_grid.dart';
import '../../core/widgets/skeletons.dart';
import '../../core/widgets/studio_image.dart';
import '../../data/models/models.dart';
import '../../state/workspace_provider.dart';
import '../projects/widgets/offline_banner.dart';

/// Character library tab: studio presets, cinematic environments and the
/// narration voices available across the pipeline.
class CharactersScreen extends StatelessWidget {
  const CharactersScreen({super.key});

  void _newProject(BuildContext context) {
    Navigator.of(context).pushNamed(AppRoutes.newProject);
  }

  String _voiceName(AppConfig config, String voiceId) {
    final voice = config.voiceById(voiceId);
    if (voice != null) return '${voice.name} · ${voice.locale}';
    return voiceId.isEmpty ? 'Studio default' : voiceId;
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceProvider>();
    final config = workspace.config;

    if (config == null) {
      return SingleChildScrollView(
        child: PageWrap(
          bottom: 48,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PageHeader(
                eyebrow: Eyebrow('Character library', icon: Icons.groups_rounded),
                title: 'Consistent faces, *every scene.*',
              ),
              const SizedBox(height: 24),
              if (workspace.error != null)
                OfflineBanner(
                  message: workspace.error!,
                  onRetry: () => unawaited(workspace.refresh(initial: true)),
                )
              else
                const AppCard(
                  padding: EdgeInsets.all(22),
                  child: Align(alignment: Alignment.centerLeft, child: LoadingLine('Loading the character library…')),
                ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: workspace.refresh,
      color: AppColors.lime,
      backgroundColor: AppColors.panel2,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: PageWrap(
          bottom: 48,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                eyebrow: const Eyebrow('Character library', icon: Icons.groups_rounded),
                title: 'Consistent faces, *every scene.*',
                subtitle:
                    'Studio presets are ready to cast in any project — or upload your own portrait as the reference for a new on-camera AI host. The same character is composited into every generated frame.',
                trailing: AppButton(
                  label: 'New project',
                  icon: Icons.add_rounded,
                  tone: AppButtonTone.primary,
                  large: true,
                  onPressed: () => _newProject(context),
                ),
              ),
              if (workspace.error != null) ...[
                const SizedBox(height: 18),
                OfflineBanner(
                  message: workspace.error!,
                  onRetry: () => unawaited(workspace.refresh(initial: true)),
                ),
              ],
              const SizedBox(height: 28),
              SectionHeading(
                eyebrow: const Eyebrow('Preset talent', icon: Icons.auto_awesome_rounded),
                title: '${config.characters.length} ready-made characters',
                trailing: const _Note('Selectable in Step 04 · Character'),
              ),
              const SizedBox(height: 16),
              ResponsiveGrid(
                minItemWidth: 470,
                maxColumns: 2,
                spacing: 18,
                runSpacing: 18,
                children: [
                  for (final preset in config.characters)
                    _CharacterPresetCard(
                      preset: preset,
                      voiceName: _voiceName(config, preset.voiceId),
                      onStart: () => _newProject(context),
                    ),
                  _UploadCard(onStart: () => _newProject(context)),
                ],
              ),
              const SizedBox(height: 34),
              SectionHeading(
                eyebrow: const Eyebrow('Environments', icon: Icons.layers_outlined),
                title: '${config.backgrounds.length} cinematic backgrounds',
                trailing: const _Note('Matched automatically to your DNA · swap per scene in the storyboard'),
              ),
              const SizedBox(height: 16),
              ResponsiveGrid(
                minItemWidth: 240,
                maxColumns: 3,
                spacing: 14,
                runSpacing: 14,
                children: [for (final background in config.backgrounds) _BackgroundCard(background: background)],
              ),
              const SizedBox(height: 34),
              SectionHeading(
                eyebrow: const Eyebrow('Voices', icon: Icons.mic_none_rounded),
                title: 'Local narration voices',
                trailing: const _Note('Synthesized on this Mac · switchable in Character, Script and Auto-edit'),
              ),
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsets.all(10),
                child: ResponsiveGrid(
                  minItemWidth: 290,
                  maxColumns: 2,
                  spacing: 8,
                  runSpacing: 4,
                  children: [for (final voice in config.voices) _VoiceTile(voice: voice)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: AppText.body(size: 12, color: AppColors.muted2, height: 1.4));
  }
}

class _CharacterPresetCard extends StatelessWidget {
  const _CharacterPresetCard({
    required this.preset,
    required this.voiceName,
    required this.onStart,
  });

  final CharacterPreset preset;
  final String voiceName;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.fromHex(preset.accent, fallback: AppColors.lime);
    return AppCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 440;
          final portraitWidth = constraints.maxWidth >= 540 ? 186.0 : 156.0;
          final portrait = _Portrait(preset: preset, accent: accent);
          final body = Padding(
            padding: EdgeInsets.fromLTRB(wide ? 22 : 18, 20, wide ? 22 : 18, 20),
            child: _CharacterBody(preset: preset, voiceName: voiceName, onStart: onStart),
          );
          if (!wide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 230, child: portrait),
                body,
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: portraitWidth, child: portrait),
                Expanded(child: body),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait({required this.preset, required this.accent});

  final CharacterPreset preset;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: accent.withValues(alpha: 0.10),
      child: Stack(
        fit: StackFit.expand,
        children: [
          StudioImage(
            source: presetImageSource(preset),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: ColoredBox(color: accent),
          ),
        ],
      ),
    );
  }
}

class _CharacterBody extends StatelessWidget {
  const _CharacterBody({required this.preset, required this.voiceName, required this.onStart});

  final CharacterPreset preset;
  final String voiceName;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preset.name,
                    style: AppText.serif(size: 22, weight: FontWeight.w600, height: 1.15),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    preset.role,
                    style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.35),
                  ),
                ],
              ),
            ),
            if (preset.presetId.isNotEmpty) ...[
              const SizedBox(width: 10),
              const AppPill('Preset', color: AppColors.lime),
            ],
          ],
        ),
        const SizedBox(height: 11),
        Text(
          preset.description,
          style: AppText.body(size: 13, color: AppColors.muted, height: 1.6),
        ),
        if (preset.traits.isNotEmpty) ...[
          const SizedBox(height: 11),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final trait in preset.traits) TagChip(trait)],
          ),
        ],
        const SizedBox(height: 14),
        _MetaRow(label: 'Wardrobe', value: preset.wardrobe),
        const SizedBox(height: 8),
        _MetaRow(label: 'Look', value: preset.style),
        const SizedBox(height: 8),
        _MetaRow(label: 'Voice', icon: Icons.mic_none_rounded, value: voiceName),
        const SizedBox(height: 8),
        _MetaRow(
          label: 'Default frame',
          icon: Icons.image_outlined,
          value: '${preset.framing} · ${preset.expression} · ${preset.pose}',
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            PaletteDots(colors: preset.palette, size: 14),
            AppButton(
              label: 'Start a project',
              trailingIcon: Icons.arrow_forward_rounded,
              tone: AppButtonTone.dark,
              small: true,
              onPressed: onStart,
            ),
          ],
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value, this.icon});

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: MicroLabel(label, icon: icon),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: AppText.body(size: 12.5, color: AppColors.textSoft, height: 1.45),
          ),
        ),
      ],
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({required this.onStart});

  final VoidCallback onStart;

  static const List<String> _checks = [
    'PNG, JPG or WebP up to 14 MB',
    'Front-facing portraits work best',
    'Wardrobe, expression and accent are yours to define',
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(26),
      borderColor: AppColors.lime.withValues(alpha: 0.24),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.lime.withValues(alpha: 0.075), Colors.white.withValues(alpha: 0.012)],
        stops: const [0, 0.55],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(icon: Icons.image_outlined, color: AppColors.lime, size: 44),
          const SizedBox(height: 10),
          Text('Bring your own', style: AppText.serif(size: 26, weight: FontWeight.w600, height: 1.15)),
          const SizedBox(height: 10),
          Text(
            'Upload any clean portrait inside a project. Origyn resizes it locally, masks it into a character card and reuses the exact same face in every scene.',
            style: AppText.body(size: 13, color: AppColors.muted, height: 1.62),
          ),
          const SizedBox(height: 12),
          for (final check in _checks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.check_circle_rounded, size: 16, color: AppColors.lime),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(check, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.5)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          AppButton(
            label: 'Start with a new project',
            icon: Icons.add_rounded,
            tone: AppButtonTone.primary,
            small: true,
            onPressed: onStart,
          ),
        ],
      ),
    );
  }
}

class _BackgroundCard extends StatelessWidget {
  const _BackgroundCard({required this.background});

  final Background background;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                StudioImage(source: background.assetPath, fit: BoxFit.cover),
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF090A0C).withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
                    ),
                    child: PaletteDots(colors: background.palette, size: 13),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  background.name,
                  style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final keyword in background.keywords.take(4)) TagChip(keyword, quiet: true)],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceTile extends StatelessWidget {
  const _VoiceTile({required this.voice});

  final Voice voice;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Row(
        children: [
          const IconTile(icon: Icons.mic_none_rounded, color: AppColors.cyan, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  voice.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                ),
                const SizedBox(height: 2),
                Text(
                  '${voice.locale} · ${voice.tone}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 12, color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppPill('${voice.rate} wpm', dark: true),
        ],
      ),
    );
  }
}
