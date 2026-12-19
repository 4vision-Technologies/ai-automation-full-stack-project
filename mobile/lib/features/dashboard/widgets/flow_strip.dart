import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/pills.dart';

const List<String> _pipeline = [
  'Reference',
  'Content DNA',
  'Ideas',
  'Character',
  'Script',
  'Scenes',
  'Auto-edit',
  'Export',
];

/// Compact reminder of the eight guided steps in the production pipeline.
class FlowStrip extends StatelessWidget {
  const FlowStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final steps = Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < _pipeline.length; i++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StepChip(number: '${i + 1}'.padLeft(2, '0'), label: _pipeline[i]),
                    if (i < _pipeline.length - 1)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(Icons.arrow_forward_rounded, size: 13, color: AppColors.muted2),
                      ),
                  ],
                ),
            ],
          );

          const label = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Eyebrow('The flow'),
              SizedBox(height: 5),
              Text(
                'Eight guided steps. Zero timeline wrangling.',
                style: TextStyle(
                  fontFamily: 'Georgia',
                  fontFamilyFallback: ['Iowan Old Style', 'Palatino', 'Noto Serif', 'serif'],
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                  height: 1.25,
                ),
              ),
            ],
          );

          if (constraints.maxWidth < 800) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 14), steps],
            );
          }
          return Row(
            children: [
              const SizedBox(width: 240, child: label),
              const SizedBox(width: 20),
              Expanded(child: steps),
            ],
          );
        },
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({required this.number, required this.label});

  final String number;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.lime.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(number, style: AppText.mono(size: 10, color: AppColors.lime, letterSpacing: 0.6)),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppText.body(size: 12.5, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2)),
      ],
    );
  }
}
