import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/step_header.dart';

/// Step 03 — Trend radar & ideas: pick one of the generated concepts, expand
/// its story beats, or bring a custom topic.
class IdeasStep extends StatefulWidget {
  const IdeasStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  State<IdeasStep> createState() => _IdeasStepState();
}

class _IdeasStepState extends State<IdeasStep> {
  late String? _selected = widget.project.selectedIdeaId;
  String? _expanded;
  String? _busyKey;
  String? _error;
  final TextEditingController _customController = TextEditingController();

  bool get _busy => _busyKey != null;

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  Future<void> _choose(String ideaId) async {
    if (_busy) return;
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _selected = ideaId;
      _busyKey = ideaId;
    });
    final ok = await studio.selectIdea(ideaId: ideaId);
    if (ok) {
      showToastOn(messenger, 'Concept locked in. Next: cast your character.');
      return;
    }
    final message = studio.actionError ?? 'Could not select this idea';
    studio.clearActionError();
    if (!mounted) return;
    setState(() {
      _busyKey = null;
      _error = message;
    });
  }

  Future<void> _useCustom() async {
    if (_busy) return;
    final topic = _customController.text.trim();
    if (topic.length < 6) {
      setState(() => _error = 'Describe your topic in a few more words (at least 6 characters).');
      return;
    }
    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _busyKey = 'custom';
    });
    final ok = await studio.selectIdea(customTopic: topic);
    if (ok) {
      showToastOn(messenger, 'Custom topic saved. Next: cast your character.');
      return;
    }
    final message = studio.actionError ?? 'Could not save your topic';
    studio.clearActionError();
    if (!mounted) return;
    setState(() {
      _busyKey = null;
      _error = message;
    });
  }

  void _reset() {
    setState(() {
      _selected = widget.project.selectedIdeaId;
      _customController.clear();
      _error = null;
      _expanded = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final creator = project.reference.creator.trim();
    final resetsScript = project.script?.scenes.isNotEmpty ?? false;
    Idea? currentIdea;
    for (final idea in project.ideas) {
      if (idea.id == project.selectedIdeaId) {
        currentIdea = idea;
        break;
      }
    }
    final usingCustomTopic = currentIdea != null && currentIdea.source == 'custom';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 03 · Trend radar & ideas',
          icon: Icons.lightbulb_outline_rounded,
          title: 'Four original angles, *zero copies.*',
          subtitle:
              'Built from ${creator.isEmpty ? 'the reference' : creator}’s DNA and current format momentum. Pick one to produce — or bring your own topic.',
          trailing: AppButton(
            label: 'Reset selection',
            icon: Icons.restart_alt_rounded,
            tone: AppButtonTone.ghost,
            small: true,
            onPressed: _reset,
          ),
        ),
        const SizedBox(height: 18),
        if (resetsScript) ...[
          const WarnStrip(
            'This project already has a script and generated media. Picking a different idea rebuilds the script and resets scenes, edit and exports.',
            icon: Icons.restart_alt_rounded,
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppPill(
              '${project.ideas.length} concepts ready',
              color: AppColors.lime,
              icon: Icons.auto_awesome_rounded,
            ),
            Text(
              'Potential is scored on hook strength, timeliness and fit with the DNA.',
              style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.4),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ResponsiveGrid(
          minItemWidth: 360,
          maxColumns: 2,
          spacing: 16,
          runSpacing: 16,
          children: [
            for (var i = 0; i < project.ideas.length; i++)
              _IdeaCard(
                key: ValueKey(project.ideas[i].id),
                idea: project.ideas[i],
                index: i,
                selected: _selected == project.ideas[i].id,
                current: project.selectedIdeaId == project.ideas[i].id,
                expanded: _expanded == project.ideas[i].id,
                busyKey: _busyKey,
                onSelect: () => setState(() => _selected = project.ideas[i].id),
                onToggleBeats: () => setState(() => _expanded = _expanded == project.ideas[i].id ? null : project.ideas[i].id),
                onChoose: () => _choose(project.ideas[i].id),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _CustomTopicCard(
          controller: _customController,
          busyKey: _busyKey,
          onUse: _useCustom,
          onChanged: () => setState(() {}),
          currentTitle: usingCustomTopic ? currentIdea.title : null,
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          InlineError(_error!),
        ],
      ],
    );
  }
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard({
    super.key,
    required this.idea,
    required this.index,
    required this.selected,
    required this.current,
    required this.expanded,
    required this.busyKey,
    required this.onSelect,
    required this.onToggleBeats,
    required this.onChoose,
  });

  final Idea idea;
  final int index;
  final bool selected;
  final bool current;
  final bool expanded;
  final String? busyKey;
  final VoidCallback onSelect;
  final VoidCallback onToggleBeats;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final isCustom = idea.source == 'custom';
    final busy = busyKey != null;
    final thisBusy = busyKey == idea.id;

    return AppCard(
      onTap: onSelect,
      radius: 22,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      borderColor: current
          ? AppColors.lime.withValues(alpha: 0.55)
          : selected
              ? AppColors.lime.withValues(alpha: 0.32)
              : null,
      gradient: current
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.lime.withValues(alpha: 0.09), AppColors.panel],
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${index + 1}'.padLeft(2, '0'),
                style: AppText.serif(
                  size: 26,
                  weight: FontWeight.w700,
                  color: current ? AppColors.lime : AppColors.muted2,
                  height: 1,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (current)
                      const AppPill('Current pick', color: AppColors.lime, icon: Icons.check_rounded),
                    if (isCustom) const AppPill('Your topic', dark: true),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.trending_up_rounded, size: 13, color: AppColors.lime),
                        const SizedBox(width: 4),
                        Text(
                          '${idea.potential}% potential',
                          style: AppText.body(size: 12, color: AppColors.lime, weight: FontWeight.w700, height: 1.2),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(idea.title, style: AppText.serif(size: 21, weight: FontWeight.w600, height: 1.18)),
          const SizedBox(height: 8),
          Text(idea.angle, style: AppText.body(size: 13, color: AppColors.muted, height: 1.62)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              TagChip(idea.format, icon: Icons.wifi_rounded),
              TagChip(idea.duration, icon: Icons.schedule_rounded),
              for (final tag in idea.tags.take(3))
                TagChip('#${tag.replaceAll(RegExp(r'\s+'), '')}', quiet: true),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
            decoration: BoxDecoration(
              color: AppColors.panel2.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MicroLabel('Opening hook', icon: Icons.local_fire_department_rounded, color: AppColors.lime),
                const SizedBox(height: 6),
                Text('“${idea.hook}”', style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.58)),
              ],
            ),
          ),
          const SizedBox(height: 11),
          const MicroLabel('Why now', icon: Icons.bolt_rounded, color: AppColors.violet),
          const SizedBox(height: 5),
          Text(idea.whyNow, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.58)),
          if (expanded) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(13, 12, 13, 5),
              decoration: BoxDecoration(
                color: AppColors.panel2.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final beat in idea.beats)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MicroLabel(beat.label),
                          const SizedBox(height: 4),
                          Text(beat.value, style: AppText.body(size: 12.5, color: AppColors.textSoft, height: 1.52)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                label: expanded ? 'Hide story beats' : 'See story beats',
                tone: AppButtonTone.ghost,
                small: true,
                onPressed: onToggleBeats,
              ),
              AppButton(
                label: thisBusy ? 'Locking in…' : (current ? 'Continue with this' : 'Build this concept'),
                icon: thisBusy ? null : Icons.track_changes_rounded,
                tone: selected ? AppButtonTone.primary : AppButtonTone.dark,
                small: true,
                busy: thisBusy,
                onPressed: busy ? null : onChoose,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CustomTopicCard extends StatelessWidget {
  const _CustomTopicCard({
    required this.controller,
    required this.busyKey,
    required this.onUse,
    required this.onChanged,
    required this.currentTitle,
  });

  final TextEditingController controller;
  final String? busyKey;
  final VoidCallback onUse;
  final VoidCallback onChanged;
  final String? currentTitle;

  @override
  Widget build(BuildContext context) {
    final busy = busyKey != null;
    final canUse = !busy && controller.text.trim().length >= 6;
    final copy = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconTile(icon: Icons.edit_rounded, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Have your own topic?', style: AppText.serif(size: 20, weight: FontWeight.w600, height: 1.2)),
              const SizedBox(height: 6),
              Text(
                'Describe the idea in a sentence. Origyn wraps it in the reference’s hook and story architecture so it still feels native to the DNA.',
                style: AppText.body(size: 13, color: AppColors.muted, height: 1.58),
              ),
            ],
          ),
        ),
      ],
    );

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          maxLength: 140,
          onChanged: (_) => onChanged(),
          onSubmitted: (_) => onUse(),
          textInputAction: TextInputAction.done,
          style: AppText.body(size: 14, color: AppColors.text, height: 1.4),
          decoration: const InputDecoration(
            counterText: '',
            hintText: 'e.g. Why your first 90 days at a new job decide the next five years',
          ),
        ),
        const SizedBox(height: 10),
        AppButton(
          label: busyKey == 'custom' ? 'Shaping…' : 'Use my topic',
          trailingIcon: busyKey == 'custom' ? null : Icons.arrow_forward_rounded,
          tone: AppButtonTone.primary,
          busy: busyKey == 'custom',
          expand: true,
          onPressed: canUse ? onUse : null,
        ),
      ],
    );

    return AppCard(
      radius: 22,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [copy, const SizedBox(height: 14), form],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: copy),
                  const SizedBox(width: 24),
                  SizedBox(width: 420, child: form),
                ],
              );
            },
          ),
          if (currentTitle != null) ...[
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Currently using your topic: '),
                  TextSpan(
                    text: currentTitle,
                    style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.45),
            ),
          ],
        ],
      ),
    );
  }
}
