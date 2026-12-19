import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_snack.dart';
import '../../core/widgets/page_layout.dart';
import '../../core/widgets/pills.dart';
import '../../data/models/models.dart';
import '../../state/workspace_provider.dart';
import 'widgets/offline_banner.dart';
import 'widgets/project_library.dart';

/// Projects tab: the full library with delete + continue actions.
class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key, required this.onStartProject});

  final VoidCallback onStartProject;

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  String? _deletingId;

  void _openProject(ProjectSummary project, StudioStep step) {
    Navigator.of(context).pushNamed(
      AppRoutes.project(project.id),
      arguments: StudioRouteArgs(project.id, step: step),
    );
  }

  Future<void> _handleDelete(String id) async {
    final workspace = context.read<WorkspaceProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deletingId = id);
    final error = await workspace.deleteProject(id);
    if (!mounted) return;
    setState(() => _deletingId = null);
    if (error == null) {
      showToastOn(messenger, 'Project deleted.', icon: Icons.delete_outline_rounded, color: AppColors.cyan);
    } else {
      showToastOn(messenger, error, icon: Icons.error_outline_rounded, color: AppColors.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceProvider>();
    final offline = workspace.error;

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
                eyebrow: const Eyebrow('Projects', icon: Icons.folder_rounded),
                title: "Every story you're *building.*",
                subtitle: 'Pick up where you left off, revisit a DNA report, or export a finished cut.',
                trailing: AppButton(
                  label: 'New project',
                  icon: Icons.add_rounded,
                  tone: AppButtonTone.primary,
                  large: true,
                  onPressed: widget.onStartProject,
                ),
              ),
              if (offline != null) ...[
                const SizedBox(height: 18),
                OfflineBanner(message: offline, onRetry: () => workspace.refresh(initial: true)),
              ],
              const SizedBox(height: 28),
              ProjectLibrary(
                projects: workspace.projects,
                loading: workspace.loading,
                deletingId: _deletingId,
                onDelete: _handleDelete,
                onOpen: _openProject,
                onStartProject: widget.onStartProject,
                eyebrow: 'All work',
                title: 'Your projects',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
