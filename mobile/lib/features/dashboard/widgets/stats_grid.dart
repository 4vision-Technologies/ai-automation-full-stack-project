import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/display_title.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../data/models/models.dart';

/// Four workspace counters shown under the overview hero.
class StatsGrid extends StatelessWidget {
  const StatsGrid({super.key, this.stats});

  final ProjectStats? stats;

  @override
  Widget build(BuildContext context) {
    final current = stats;
    final totalSeconds = current?.totalSeconds ?? 0;
    final avgScore = current?.avgScore ?? 0;
    return ResponsiveGrid(
      minItemWidth: 200,
      maxColumns: 4,
      children: [
        _StatCard(
          icon: Icons.folder_rounded,
          label: 'Projects',
          value: current == null ? '—' : '${current.projects}',
          sub: 'Across your studio',
          accent: AppColors.lime,
        ),
        _StatCard(
          icon: Icons.movie_filter_rounded,
          label: 'Storyboard scenes',
          value: current == null ? '—' : '${current.scenes}',
          sub: 'Written, directed and ready',
          accent: AppColors.cyan,
        ),
        _StatCard(
          icon: Icons.download_rounded,
          label: 'Renders ready',
          value: current == null ? '—' : '${current.exports}',
          sub: totalSeconds > 0 ? '${formatTime(totalSeconds)} of edited video' : 'Drafts & platform exports',
          accent: AppColors.coral,
        ),
        _StatCard(
          icon: Icons.speed_rounded,
          label: 'Avg. DNA score',
          value: avgScore > 0 ? '$avgScore' : '—',
          sub: 'Across analyzed references',
          accent: AppColors.violet,
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: icon, color: accent, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 12.5, color: AppColors.muted, weight: FontWeight.w600, height: 1.25),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DisplayTitle(value, size: 32),
          const SizedBox(height: 6),
          Text(sub, style: AppText.body(size: 12, color: AppColors.muted2, height: 1.45)),
        ],
      ),
    );
  }
}
