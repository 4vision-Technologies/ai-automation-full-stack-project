import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_snack.dart';
import '../../core/widgets/page_layout.dart';
import '../../core/widgets/pills.dart';
import '../../core/widgets/responsive_grid.dart';
import '../../core/widgets/skeletons.dart';
import '../../core/widgets/studio_image.dart';
import '../../data/models/models.dart';
import '../../state/settings_provider.dart';
import '../../state/workspace_provider.dart';
import '../projects/widgets/offline_banner.dart';
import '../projects/widgets/project_library.dart';
import 'widgets/flow_strip.dart';
import 'widgets/hero_panel.dart';
import 'widgets/signal_card.dart';
import 'widgets/stats_grid.dart';

/// Overview tab: quick-start hero, workspace stats, the pipeline flow, recent
/// projects and curated trend signals.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final TextEditingController _quickController = TextEditingController();
  String _heroSig = '';
  Project? _heroProject;
  String? _deletingId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncHero(context.watch<WorkspaceProvider>().projects);
  }

  @override
  void dispose() {
    _quickController.dispose();
    super.dispose();
  }

  /// Picks the most complete project for the hero phone preview and loads its
  /// storyboard so the first scene can be painted on-device.
  void _syncHero(List<ProjectSummary> projects) {
    ProjectSummary? pick;
    for (final project in projects) {
      if (project.sceneCount > 0 && hasImageSource(project.characterImage)) {
        pick = project;
        break;
      }
    }
    if (pick == null) {
      for (final project in projects) {
        if (project.sceneCount > 0) {
          pick = project;
          break;
        }
      }
    }
    pick ??= projects.isEmpty ? null : projects.first;

    final sig = pick == null ? '' : '${pick.id}:${pick.rev}';
    if (sig == _heroSig) return;
    _heroSig = sig;
    _heroProject = null;
    if (pick == null) return;

    final api = context.read<SettingsProvider>().api;
    api.getProject(pick.id).then((project) {
      if (!mounted || _heroSig != sig) return;
      setState(() => _heroProject = project);
    }).catchError((Object _) {
      // Fallback art is shown when the hero project cannot be loaded.
    });
  }

  void _openNew([String url = '']) {
    Navigator.of(context).pushNamed(AppRoutes.newProject, arguments: url);
  }

  void _analyzeQuick() {
    _openNew(_quickController.text.trim());
  }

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
    final projects = workspace.projects;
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
              const PageHeader(
                eyebrow: Eyebrow('Studio overview', icon: Icons.auto_awesome_rounded),
                title: 'Turn viral signals into *original stories.*',
                subtitle:
                    'Research any channel, find its content DNA, and produce a new, professionally edited video with your own AI character — all in one flow.',
                trailing: _DateBadge(),
              ),
              const SizedBox(height: 22),
              HeroPanel(
                urlController: _quickController,
                onAnalyze: _analyzeQuick,
                samples: workspace.config?.samples ?? const [],
                onSample: _openNew,
                heroProject: _heroProject,
              ),
              const SizedBox(height: 20),
              StatsGrid(stats: workspace.stats),
              const SizedBox(height: 24),
              if (offline != null) ...[
                OfflineBanner(message: offline, onRetry: () => workspace.refresh(initial: true)),
                const SizedBox(height: 16),
              ],
              const FlowStrip(),
              const SizedBox(height: 30),
              ProjectLibrary(
                projects: projects,
                loading: workspace.loading,
                deletingId: _deletingId,
                onDelete: _handleDelete,
                onOpen: _openProject,
                onStartProject: _openNew,
                limit: 4,
                trailing: projects.isEmpty
                    ? null
                    : _TextLink(
                        label: 'View all ${projects.length}',
                        icon: Icons.north_east_rounded,
                        onTap: widget.onViewAll,
                      ),
              ),
              const SizedBox(height: 34),
              SectionHeading(
                eyebrow: const Eyebrow('Signals this week', icon: Icons.trending_up_rounded),
                title: "What's breaking through right now",
                trailing: Text(
                  'Curated trend radar · Updated weekly',
                  style: AppText.body(size: 12, color: AppColors.muted2, height: 1.3),
                ),
              ),
              const SizedBox(height: 16),
              ResponsiveGrid(
                minItemWidth: 280,
                maxColumns: 3,
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (var i = 0; i < kSignals.length; i++)
                    SignalCard(signal: kSignals[i], index: i, onExplore: () => _openNew(kSignals[i].sample)),
                ],
              ),
              if (workspace.loading)
                const Padding(
                  padding: EdgeInsets.only(top: 26),
                  child: Center(child: LoadingLine('Syncing studio…')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const MicroLabel('Today'),
        const SizedBox(height: 4),
        Text(formatWeekdayDate(DateTime.now()), style: AppText.serif(size: 18, weight: FontWeight.w600)),
      ],
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: AppText.body(size: 13, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2)),
            const SizedBox(width: 5),
            Icon(icon, size: 15, color: AppColors.textSoft),
          ],
        ),
      ),
    );
  }
}
