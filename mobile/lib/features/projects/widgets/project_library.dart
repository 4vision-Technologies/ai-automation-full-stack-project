import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/display_title.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../data/models/models.dart';
import 'project_card.dart';

typedef ProjectOpenCallback = void Function(ProjectSummary project, StudioStep step);

/// Reusable project list section: skeleton loading, responsive card grid and
/// the friendly empty state. Shared by the overview and the projects tab.
class ProjectLibrary extends StatelessWidget {
  const ProjectLibrary({
    super.key,
    required this.projects,
    required this.loading,
    required this.deletingId,
    required this.onDelete,
    required this.onOpen,
    required this.onStartProject,
    this.eyebrow = 'Continue creating',
    this.title = 'Recent projects',
    this.limit,
    this.trailing,
  });

  final List<ProjectSummary> projects;
  final bool loading;
  final String? deletingId;
  final ValueChanged<String> onDelete;
  final ProjectOpenCallback onOpen;
  final VoidCallback onStartProject;
  final String eyebrow;
  final String title;
  final int? limit;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final visible = limit != null && projects.length > limit! ? projects.sublist(0, limit!) : projects;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(title: title, eyebrow: Eyebrow(eyebrow), trailing: trailing),
        const SizedBox(height: 16),
        if (loading)
          const ResponsiveGrid(
            minItemWidth: 320,
            maxColumns: 2,
            children: [SkeletonProjectCard(), SkeletonProjectCard()],
          )
        else if (visible.isNotEmpty)
          ResponsiveGrid(
            minItemWidth: 320,
            maxColumns: 2,
            runSpacing: 18,
            spacing: 18,
            children: [
              for (final project in visible)
                ProjectCard(
                  key: ValueKey(project.id),
                  project: project,
                  deleting: deletingId == project.id,
                  onDelete: () => onDelete(project.id),
                  onOpen: (step) => onOpen(project, step),
                ),
            ],
          )
        else
          _EmptyProjects(onStartProject: onStartProject),
      ],
    );
  }
}

class _EmptyProjects extends StatelessWidget {
  const _EmptyProjects({required this.onStartProject});

  final VoidCallback onStartProject;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
      child: Column(
        children: [
          const IconTile(icon: Icons.movie_filter_rounded, size: 58, color: AppColors.lime),
          const SizedBox(height: 18),
          const DisplayTitle(
            'Your first original is one link away.',
            size: 25,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              'Start with a reference channel and Origyn will guide you from DNA to final export.',
              textAlign: TextAlign.center,
              style: AppText.body(size: 14, color: AppColors.muted, height: 1.6),
            ),
          ),
          const SizedBox(height: 20),
          AppButton(
            label: 'Start a new project',
            icon: Icons.add_rounded,
            tone: AppButtonTone.primary,
            onPressed: onStartProject,
          ),
        ],
      ),
    );
  }
}
