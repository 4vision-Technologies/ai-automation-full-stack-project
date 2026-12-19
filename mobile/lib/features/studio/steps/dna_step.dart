import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/step_header.dart';

/// Step 02 — Content DNA report: score, metrics, audience, pillars, hooks,
/// story architecture, editing language, viral factors and opportunities.
class DnaStep extends StatelessWidget {
  const DnaStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final dna = project.dna;
    if (dna == null) {
      return const SizedBox.shrink();
    }
    final creator = project.reference.creator.trim().isEmpty ? 'this creator' : project.reference.creator.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeader(
          eyebrow: 'Step 02 · Content DNA report',
          icon: Icons.auto_awesome_rounded,
          title: 'The DNA behind *$creator.*',
          subtitle: dna.subNiche,
          trailing: AppPill(
            dna.engine == 'ai' ? 'AI-researched report' : 'Local intelligence report',
            dark: true,
            icon: dna.engine == 'ai' ? Icons.bolt_rounded : Icons.memory_rounded,
          ),
        ),
        const SizedBox(height: 20),
        _DnaHero(dna: dna),
        const SizedBox(height: 16),
        _MetricsCard(dna: dna),
        const SizedBox(height: 16),
        _HooksCard(hooks: dna.hooks),
        const SizedBox(height: 16),
        ResponsiveGrid(
          minItemWidth: 380,
          maxColumns: 2,
          spacing: 16,
          runSpacing: 16,
          children: [
            _AudienceCard(audience: dna.audience),
            _PillarsCard(pillars: dna.pillars),
            _StructureCard(beats: dna.structure),
            _EditingCard(editing: dna.editing),
            _FactorsCard(factors: dna.viralFactors),
            _OpportunitiesCard(opportunities: dna.opportunities),
          ],
        ),
        const SizedBox(height: 20),
        StepFooterBar(
          eyebrow: 'Next · Step 03',
          title: 'Turn this DNA into original video ideas',
          actionLabel: 'Explore content ideas',
          onAction: () => context.read<StudioProvider>().goTo(StudioStep.ideas),
        ),
      ],
    );
  }
}

class _DnaHero extends StatelessWidget {
  const _DnaHero({required this.dna});

  final Dna dna;

  @override
  Widget build(BuildContext context) {
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppPill(dna.niche, color: AppColors.lime),
            for (final word in dna.toneWords) TagChip(word),
          ],
        ),
        const SizedBox(height: 14),
        Text(dna.summary, style: AppText.body(size: 15.5, color: AppColors.textSoft, height: 1.68)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const MicroLabel('Signature palette'),
            PaletteDots(colors: dna.palette, size: 18),
          ],
        ),
      ],
    );

    final score = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScoreRing(score: dna.score, size: 152),
        const SizedBox(height: 10),
        Text('Virality potential', style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.25)),
        const SizedBox(height: 4),
        Text(
          'Based on hook, pacing, retention and emotional pull',
          textAlign: TextAlign.center,
          style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.45),
        ),
      ],
    );

    return AppCard(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.lime.withValues(alpha: 0.07), AppColors.lime.withValues(alpha: 0.01)],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 680) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [main, const SizedBox(height: 22), Center(child: score)],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: main),
              const SizedBox(width: 24),
              SizedBox(width: 230, child: score),
            ],
          );
        },
      ),
    );
  }
}

class _MetricsCard extends StatelessWidget {
  const _MetricsCard({required this.dna});

  final Dna dna;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: ResponsiveGrid(
        minItemWidth: 160,
        maxColumns: math.max(1, dna.metrics.length),
        spacing: 20,
        runSpacing: 18,
        children: [
          for (final metric in dna.metrics)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        metric.label,
                        style: AppText.body(size: 12.5, color: AppColors.muted, weight: FontWeight.w600, height: 1.3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${metric.value}', style: AppText.serif(size: 24, weight: FontWeight.w700, height: 1)),
                  ],
                ),
                const SizedBox(height: 10),
                MetricBar(value: metric.value.toDouble()),
                const SizedBox(height: 8),
                Text(metric.note, style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.45)),
              ],
            ),
        ],
      ),
    );
  }
}

class _AudienceCard extends StatelessWidget {
  const _AudienceCard({required this.audience});

  final AudienceProfile audience;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.groups_rounded,
      title: 'Who is watching — and why',
      children: [
        Text(audience.primary, style: AppText.body(size: 13.5, color: AppColors.textSoft, height: 1.65)),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AppPill('Core age · ${audience.ageRange}', dark: true),
        ),
        const SizedBox(height: 16),
        const MicroLabel('What pulls them in'),
        const SizedBox(height: 10),
        for (var i = 0; i < audience.motivators.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '${i + 1}'.padLeft(2, '0'),
                    style: AppText.mono(size: 11, color: AppColors.lime, letterSpacing: 0.6),
                  ),
                ),
                Expanded(
                  child: Text(
                    audience.motivators[i],
                    style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.panel2.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.format_quote_rounded, size: 16, color: AppColors.muted2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const MicroLabel('They stay watching for'),
                    const SizedBox(height: 5),
                    Text(audience.watchingFor, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.55)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PillarsCard extends StatelessWidget {
  const _PillarsCard({required this.pillars});

  final List<ContentPillar> pillars;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.layers_rounded,
      title: 'Content pillars',
      children: [
        const Text(
          'The recurring themes that build recognition and keep the audience coming back.',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.55),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < pillars.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${'${i + 1}'.padLeft(2, '0')}  ',
                        style: AppText.mono(size: 11, color: AppColors.lime, letterSpacing: 0.6),
                      ),
                      TextSpan(
                        text: pillars[i].title,
                        style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${pillars[i].share}%',
                style: AppText.body(size: 12.5, color: AppColors.lime, weight: FontWeight.w700, height: 1.2),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MetricBar(value: math.min(100, pillars[i].share * 2.4), height: 5),
          const SizedBox(height: 8),
          Text(pillars[i].description, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.55)),
        ],
      ],
    );
  }
}

class _HooksCard extends StatelessWidget {
  const _HooksCard({required this.hooks});

  final List<HookPattern> hooks;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.local_fire_department_rounded,
      title: 'The hook playbook',
      note: 'Patterns to adapt, not copy',
      children: [
        ResponsiveGrid(
          minItemWidth: 250,
          maxColumns: 3,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < hooks.length; i++)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.panel2.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '0${i + 1}',
                          style: AppText.mono(size: 11, color: AppColors.lime, weight: FontWeight.w700),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hooks[i].name,
                            style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.lime.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.lime.withValues(alpha: 0.18)),
                      ),
                      child: Text(
                        hooks[i].pattern,
                        style: AppText.mono(size: 11, color: AppColors.lime, letterSpacing: 0.2),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '“${hooks[i].example}”',
                      style: AppText.serif(size: 13.5, color: AppColors.textSoft, height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.auto_awesome_rounded, size: 13, color: AppColors.violet),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            hooks[i].why,
                            style: AppText.body(size: 12, color: AppColors.muted, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _StructureCard extends StatelessWidget {
  const _StructureCard({required this.beats});

  final List<StoryBeat> beats;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.account_tree_rounded,
      title: 'Story architecture',
      children: [
        for (var i = 0; i < beats.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 16,
                  child: Column(
                    children: [
                      const SizedBox(height: 4),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                      ),
                      if (i < beats.length - 1)
                        Expanded(
                          child: Container(
                            width: 1.5,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            color: AppColors.line,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < beats.length - 1 ? 16 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              beats[i].label,
                              style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.3),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                beats[i].range,
                                style: AppText.mono(size: 10.5, color: AppColors.muted, letterSpacing: 0.4),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(beats[i].purpose, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.55)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EditingCard extends StatelessWidget {
  const _EditingCard({required this.editing});

  final EditingLanguage editing;

  @override
  Widget build(BuildContext context) {
    final rows = editing.rows;
    return _SectionCard(
      icon: Icons.tune_rounded,
      title: 'Editing & visual language',
      children: [
        for (var i = 0; i < rows.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: i < rows.length - 1 ? AppColors.line : Colors.transparent),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    rows[i].label,
                    style: AppText.body(size: 12, color: AppColors.muted, weight: FontWeight.w600, height: 1.45),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(rows[i].value, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.5)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _FactorsCard extends StatelessWidget {
  const _FactorsCard({required this.factors});

  final List<ViralFactor> factors;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.bolt_rounded,
      title: 'Why it performs',
      children: [
        for (var i = 0; i < factors.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < factors.length - 1 ? 14 : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 36,
                  child: Text(
                    '0${i + 1}',
                    style: AppText.serif(size: 22, weight: FontWeight.w700, color: AppColors.lime, height: 1.05),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        factors[i].title,
                        style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.3),
                      ),
                      const SizedBox(height: 4),
                      Text(factors[i].detail, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.55)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _OpportunitiesCard extends StatelessWidget {
  const _OpportunitiesCard({required this.opportunities});

  final List<ContentOpportunity> opportunities;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: Icons.trending_up_rounded,
      title: 'Opportunities to own next',
      children: [
        for (var i = 0; i < opportunities.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < opportunities.length - 1 ? 14 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        opportunities[i].title,
                        style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TagChip(opportunities[i].signal, color: AppColors.lime),
                  ],
                ),
                const SizedBox(height: 5),
                Text(opportunities[i].detail, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.55)),
              ],
            ),
          ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.children,
    this.note,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: icon, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title, style: AppText.serif(size: 20, weight: FontWeight.w600, height: 1.2)),
              ),
              if (note != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    note!,
                    textAlign: TextAlign.right,
                    style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.3),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}
