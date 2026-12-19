import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_field.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/display_title.dart';
import '../../core/widgets/page_layout.dart';
import '../../core/widgets/pills.dart';
import '../../core/widgets/responsive_grid.dart';
import '../../core/widgets/skeletons.dart';
import '../../data/models/models.dart';
import '../../state/workspace_provider.dart';
import '../projects/widgets/offline_banner.dart';
import '../studio/widgets/reference_form.dart';

class _PipelineStep {
  const _PipelineStep(this.title, this.icon, this.copy, {this.accent = false});

  final String title;
  final IconData icon;
  final String copy;
  final bool accent;
}

const List<_PipelineStep> _pipeline = [
  _PipelineStep('Analyze', Icons.radar_rounded, 'Extract hooks, pacing, structure and visual language.'),
  _PipelineStep('Ideate', Icons.lightbulb_outline_rounded, 'Turn what is working into original, timely concepts.'),
  _PipelineStep('Cast', Icons.person_outline_rounded, 'Bring your own AI character with a consistent look.'),
  _PipelineStep('Write', Icons.description_outlined, 'Get a scene-by-scene script and editable storyboard.'),
  _PipelineStep('Produce', Icons.movie_filter_rounded, "Generate every scene in your character's world."),
  _PipelineStep('Auto-edit', Icons.graphic_eq_rounded, 'Voiceover, score, motion, captions and color — automatically.'),
  _PipelineStep('Export', Icons.ios_share_rounded, 'Publish-ready renders for every major platform.'),
  _PipelineStep(
    'Your original',
    Icons.auto_awesome_rounded,
    'A finished cut that borrows the strategy, never the content.',
    accent: true,
  ),
];

const List<String> _dnaChecklist = [
  'Niche, audience and what they are really watching for',
  'Hook patterns and opening-second mechanics',
  'Story architecture scene by scene',
  'Editing rhythm, typography, grade and sound',
  'Virality drivers and live content opportunities',
];

const List<String> _formatChips = ['9:16', '16:9', '1:1', '720p', '1080p', '4K'];

/// "New project" screen: paste a reference link (or pick a sample) and launch
/// the guided eight-step studio flow.
class NewProjectScreen extends StatelessWidget {
  const NewProjectScreen({super.key, this.initialUrl = ''});

  final String initialUrl;

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceProvider>();
    final config = workspace.config;
    final compact = AppLayout.isCompact(context);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          child: PageWrap(
            top: 14,
            bottom: 48,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconAction(
                      icon: Icons.arrow_back_rounded,
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 12),
                    const AppLogo(size: 34),
                  ],
                ),
                const SizedBox(height: 26),
                const Eyebrow('New project', icon: Icons.auto_fix_high_rounded),
                const SizedBox(height: 12),
                DisplayTitle('Start with a link.\nFinish with a *finished film.*', size: compact ? 31 : 42),
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Text(
                    'Paste a public channel or video. Origyn breaks down why it works, turns that DNA into an original concept, and produces an edited video with your own AI character.',
                    style: AppText.body(size: 15, color: AppColors.muted, height: 1.62),
                  ),
                ),
                const SizedBox(height: 18),
                _ModeBadge(config: config),
                const SizedBox(height: 24),
                if (config == null)
                  _ConfigState(workspace: workspace)
                else
                  ReferenceForm(
                    mode: ReferenceFormMode.newProject,
                    initialUrl: initialUrl,
                    autoRun: initialUrl.trim().isNotEmpty,
                  ),
                const SizedBox(height: 34),
                _LowerSection(isMock: (workspace.health?.mode ?? (workspace.isMock ? 'mock' : 'demo')) == 'mock'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeBadge extends StatelessWidget {
  const _ModeBadge({required this.config});

  final AppConfig? config;

  @override
  Widget build(BuildContext context) {
    if (config == null) return const SizedBox.shrink();
    final mode = config!.health.mode;
    if (mode == 'ai') {
      return const Align(
        alignment: Alignment.centerLeft,
        child: AppPill('Live AI reasoning', icon: Icons.bolt_rounded, color: AppColors.lime),
      );
    }
    if (mode == 'mock') {
      return const Align(
        alignment: Alignment.centerLeft,
        child: AppPill('Mockup · mock AI models', icon: Icons.auto_awesome_rounded, color: AppColors.cyan),
      );
    }
    return const Align(
      alignment: Alignment.centerLeft,
      child: AppPill('Local demo intelligence', icon: Icons.memory_rounded, color: AppColors.violet),
    );
  }
}

class _ConfigState extends StatelessWidget {
  const _ConfigState({required this.workspace});

  final WorkspaceProvider workspace;

  @override
  Widget build(BuildContext context) {
    final error = workspace.error;
    if (error != null) {
      return OfflineBanner(message: error, onRetry: () => workspace.refresh(initial: true));
    }
    return const AppCard(
      radius: 22,
      padding: EdgeInsets.all(22),
      child: Align(alignment: Alignment.centerLeft, child: LoadingLine('Loading studio configuration…')),
    );
  }
}

class _LowerSection extends StatelessWidget {
  const _LowerSection({required this.isMock});

  final bool isMock;

  @override
  Widget build(BuildContext context) {
    final pipelineCard = AppCard(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Eyebrow('One continuous flow', icon: Icons.movie_filter_rounded),
          const SizedBox(height: 8),
          Text(
            'From reference to release, without leaving the studio',
            style: AppText.serif(size: 23, weight: FontWeight.w600, height: 1.2),
          ),
          const SizedBox(height: 18),
          ResponsiveGrid(
            minItemWidth: 220,
            maxColumns: 2,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var i = 0; i < _pipeline.length; i++)
                _PipelineTile(number: '${i + 1}'.padLeft(2, '0'), step: _pipeline[i]),
            ],
          ),
        ],
      ),
    );

    final aside = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          radius: 24,
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Inside the DNA report', icon: Icons.biotech_rounded),
              const SizedBox(height: 8),
              Text('Know exactly why it works.', style: AppText.serif(size: 22, weight: FontWeight.w600, height: 1.2)),
              const SizedBox(height: 16),
              for (final item in _dnaChecklist)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.check_circle_rounded, size: 16, color: AppColors.lime),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(item, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.5)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          radius: 24,
          padding: const EdgeInsets.all(22),
          borderColor: AppColors.lime.withValues(alpha: 0.22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.lime.withValues(alpha: 0.10), AppColors.lime.withValues(alpha: 0.02)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Eyebrow(isMock ? 'Mockup mode' : 'Built for output', color: AppColors.lime),
              const SizedBox(height: 8),
              Text(
                isMock ? 'Simulated renders, real workflow.' : 'Real, downloadable renders.',
                style: AppText.serif(size: 22, weight: FontWeight.w600, height: 1.2),
              ),
              const SizedBox(height: 10),
              Text(
                isMock
                    ? 'Every screen is live and driven by mock models: DNA reports, trend ideas, scripts, storyboard frames and timed render jobs. The backend will replace the mock layer without changing this UI.'
                    : 'Origyn renders every cut locally with FFmpeg: animated scenes, a consistent character, synthesized voiceover, a custom score, captions, transitions and platform-ready aspect ratios.',
                style: AppText.body(size: 13, color: AppColors.muted, height: 1.62),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final chip in _formatChips) TagChip(chip, quiet: true)],
              ),
            ],
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [pipelineCard, const SizedBox(height: 16), aside],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: pipelineCard),
            const SizedBox(width: 18),
            SizedBox(width: 350, child: aside),
          ],
        );
      },
    );
  }
}

class _PipelineTile extends StatelessWidget {
  const _PipelineTile({required this.number, required this.step});

  final String number;
  final _PipelineStep step;

  @override
  Widget build(BuildContext context) {
    final accent = step.accent;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: accent ? AppColors.lime.withValues(alpha: 0.07) : AppColors.panel2.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent ? AppColors.lime.withValues(alpha: 0.24) : AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 26,
            child: Text(
              number,
              style: AppText.mono(
                size: 11,
                color: accent ? AppColors.lime : AppColors.muted2,
                weight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(step.icon, size: 15, color: accent ? AppColors.lime : AppColors.textSoft),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        step.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(
                          size: 13.5,
                          color: accent ? AppColors.lime : AppColors.text,
                          weight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(step.copy, style: AppText.body(size: 12, color: AppColors.muted, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
