import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/pills.dart';

/// One curated trend signal shown on the overview.
class SignalItem {
  const SignalItem({
    required this.topic,
    required this.growth,
    required this.copy,
    required this.tags,
    required this.sample,
    required this.color,
  });

  final String topic;
  final String growth;
  final String copy;
  final List<String> tags;
  final String sample;
  final Color color;
}

const List<SignalItem> kSignals = [
  SignalItem(
    topic: 'Overthinking at work',
    growth: '+148%',
    copy: 'Saves are surging on “view from above” reframes and 60-second philosophy rituals for knowledge workers.',
    tags: ['Mindset', 'Evergreen', 'High saves'],
    sample: 'https://www.youtube.com/@TheStoicEdge',
    color: AppColors.lime,
  ),
  SignalItem(
    topic: 'Fermentation at home',
    growth: '+77%',
    copy: 'Viewers want the science behind simple two-ingredient ferments — not another recipe list.',
    tags: ['Food science', 'Series', 'Saveable'],
    sample: 'https://www.instagram.com/futurefoodlab',
    color: AppColors.coral,
  ),
  SignalItem(
    topic: 'Slow productivity',
    growth: '+96%',
    copy: 'Creators are pushing back on output culture and asking what sustainable creative work actually looks like.',
    tags: ['Creative', 'Reflective', 'Comments'],
    sample: 'https://www.youtube.com/@QuietFrame',
    color: AppColors.violet,
  ),
];

const List<double> _bars = [22, 28, 24, 36, 32, 44, 41, 58, 52, 64, 72, 86];

/// Trend radar card with growth pill, sparkline, tags and an explore action.
class SignalCard extends StatelessWidget {
  const SignalCard({super.key, required this.signal, required this.index, required this.onExplore});

  final SignalItem signal;
  final int index;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '0${index + 1}',
                style: AppText.mono(size: 11, color: AppColors.muted2, letterSpacing: 1.4),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: signal.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.trending_up_rounded, size: 13, color: signal.color),
                    const SizedBox(width: 4),
                    Text(
                      signal.growth,
                      style: AppText.body(size: 12, color: signal.color, weight: FontWeight.w700, height: 1.2),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(signal.topic, style: AppText.serif(size: 21, weight: FontWeight.w600, height: 1.15)),
          const SizedBox(height: 8),
          Text(signal.copy, style: AppText.body(size: 13, color: AppColors.muted, height: 1.6)),
          const SizedBox(height: 16),
          SizedBox(
            height: 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < _bars.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FractionallySizedBox(
                        heightFactor: _bars[i] / 100,
                        alignment: Alignment.bottomCenter,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: signal.color.withValues(alpha: 0.35 + i * 0.055),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final tag in signal.tags) TagChip(tag)],
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: onExplore,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Explore angle',
                    style: AppText.body(size: 12.5, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2),
                  ),
                  const SizedBox(width: 5),
                  const Icon(Icons.arrow_forward_rounded, size: 14, color: AppColors.textSoft),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
