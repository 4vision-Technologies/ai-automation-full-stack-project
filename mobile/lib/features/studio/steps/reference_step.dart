import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../data/models/models.dart';
import '../widgets/reference_form.dart';
import '../widgets/step_header.dart';

/// Step 01 — Reference URL. Shows the saved reference (if any) and the shared
/// analyze form in "existing project" mode.
class ReferenceStep extends StatelessWidget {
  const ReferenceStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final hasDna = project.dna != null;
    final reference = project.reference;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 01 · Reference',
          icon: Icons.radar_rounded,
          title: hasDna ? 'Revisit the *signal.*' : 'Start with a channel that already *wins.*',
          subtitle: hasDna
              ? 'Your DNA report is saved. Re-analyzing the reference rebuilds the strategy from scratch and resets later steps.'
              : 'Paste a public channel or video. Origyn reads the niche, hooks, structure, pacing and visual language behind its performance.',
          trailing: const StepAsideNote('Analysis takes a few seconds and saves automatically.'),
        ),
        if (hasDna && reference.url.isNotEmpty) ...[
          const SizedBox(height: 18),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const MicroLabel('Current reference'),
                Text(
                  reference.creator.isEmpty ? 'Reference' : reference.creator,
                  style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.2),
                ),
                if (project.dna != null) AppPill(project.dna!.niche, dark: true),
                Text(
                  reference.url,
                  style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.3),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        ReferenceForm(
          mode: ReferenceFormMode.existing,
          existing: project,
          initialUrl: reference.url,
        ),
        const SizedBox(height: 24),
        const ResponsiveGrid(
          minItemWidth: 220,
          maxColumns: 3,
          spacing: 16,
          runSpacing: 16,
          children: [
            _InfoTile(
              icon: Icons.biotech_rounded,
              color: AppColors.lime,
              title: 'Content DNA report',
              copy: 'Niche, audience, hook mechanics, story structure, editing style and the real reasons behind virality.',
            ),
            _InfoTile(
              icon: Icons.lightbulb_outline_rounded,
              color: AppColors.cyan,
              title: 'Original idea radar',
              copy: 'Four timely concepts built from the DNA — never copies — plus room for your own angle.',
            ),
            _InfoTile(
              icon: Icons.auto_fix_high_rounded,
              color: AppColors.coral,
              title: 'Production-ready brief',
              copy: 'Everything carries forward into your character, script, storyboard and final render.',
            ),
          ],
        ),
        const SizedBox(height: 18),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.verified_user_outlined, size: 15, color: AppColors.muted2),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Only public references are analyzed. Your files, renders and project data stay in this local studio.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted2, height: 1.5),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.color, required this.title, required this.copy});

  final IconData icon;
  final Color color;
  final String title;
  final String copy;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon, color: color, size: 38),
          const SizedBox(height: 12),
          Text(title, style: AppText.body(size: 14, color: AppColors.text, weight: FontWeight.w600, height: 1.3)),
          const SizedBox(height: 6),
          Text(copy, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.55)),
        ],
      ),
    );
  }
}
