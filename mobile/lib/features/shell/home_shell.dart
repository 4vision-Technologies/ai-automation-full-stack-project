import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/pills.dart';
import '../../state/workspace_provider.dart';
import '../characters/characters_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../projects/projects_screen.dart';
import '../settings/settings_screen.dart';

class _NavEntry {
  const _NavEntry(this.label, this.icon, this.section);

  final String label;
  final IconData icon;
  final String section;
}

const List<_NavEntry> _navEntries = [
  _NavEntry('Overview', Icons.space_dashboard_rounded, 'Workspace'),
  _NavEntry('Projects', Icons.folder_rounded, 'Workspace'),
  _NavEntry('Characters', Icons.groups_rounded, 'Library'),
  _NavEntry('System', Icons.tune_rounded, 'Library'),
];

/// Root shell: a persistent sidebar on tablets/desktop and a compact top bar +
/// bottom navigation on phones. Tabs keep their state via [IndexedStack].
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  void _newProject() {
    Navigator.of(context).pushNamed(AppRoutes.newProject);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      DashboardScreen(onViewAll: () => _select(1)),
      ProjectsScreen(onStartProject: _newProject),
      const CharactersScreen(),
      const SettingsScreen(),
    ];

    if (AppLayout.useRail(context)) {
      return HomeShellScope(
        select: _select,
        child: Scaffold(
          body: SafeArea(
            child: Row(
              children: [
                _Sidebar(index: _index, onSelect: _select, onNewProject: _newProject),
                Expanded(
                  child: IndexedStack(index: _index, children: pages),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return HomeShellScope(
      select: _select,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _CompactBar(onNewProject: _newProject),
              Expanded(
                child: IndexedStack(index: _index, children: pages),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _select,
            destinations: [
              for (final entry in _navEntries)
                NavigationDestination(icon: Icon(entry.icon), label: entry.label),
            ],
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.index, required this.onSelect, required this.onNewProject});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onNewProject;

  @override
  Widget build(BuildContext context) {
    final sections = <String>[];
    for (final entry in _navEntries) {
      if (!sections.contains(entry.section)) sections.add(entry.section);
    }

    return Container(
      width: 268,
      decoration: const BoxDecoration(
        color: AppColors.bgElev,
        border: Border(right: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
            child: Row(
              children: const [AppLogo(size: 38)],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AppButton(
              label: 'New project',
              icon: Icons.add_rounded,
              tone: AppButtonTone.primary,
              expand: true,
              onPressed: onNewProject,
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final section in sections) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
                    child: MicroLabel(section),
                  ),
                  for (var i = 0; i < _navEntries.length; i++)
                    if (_navEntries[i].section == section)
                      _SidebarLink(
                        entry: _navEntries[i],
                        selected: i == index,
                        onTap: () => onSelect(i),
                      ),
                ],
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _SidebarModeCard(),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: Text(
              'Origyn Studio · v0.1',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted2, letterSpacing: 0.2),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarLink extends StatelessWidget {
  const _SidebarLink({required this.entry, required this.selected, required this.onTap});

  final _NavEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.text : AppColors.muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.panel2 : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? AppColors.line : Colors.transparent),
            ),
            child: Row(
              children: [
                Icon(entry.icon, size: 18, color: selected ? AppColors.lime : AppColors.muted),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    entry.label,
                    style: AppText.body(
                      size: 13.5,
                      color: fg,
                      weight: selected ? FontWeight.w600 : FontWeight.w500,
                      height: 1.2,
                    ),
                  ),
                ),
                if (selected) const ModeDot(color: AppColors.lime, size: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarModeCard extends StatelessWidget {
  const _SidebarModeCard();

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<WorkspaceProvider>();
    final health = workspace.health;
    final offline = workspace.config == null && workspace.error != null;
    final mode = health?.mode ?? (workspace.isMock ? 'mock' : 'demo');

    final String title;
    final Color dot;
    final String body;
    if (offline) {
      title = 'API offline';
      dot = AppColors.danger;
      body = 'API offline — start the server to reconnect.';
    } else if (mode == 'ai') {
      title = 'Live AI engine';
      dot = AppColors.lime;
      body = 'Connected to ${health?.llm.model ?? 'your model'}.';
    } else if (mode == 'mock') {
      title = 'Mockup · sample data';
      dot = AppColors.cyan;
      body = 'Front-end mockup with mock models. Projects are saved on this device.';
    } else {
      title = 'Demo intelligence';
      dot = AppColors.violet;
      body = 'Local demo intelligence driven by curated presets.';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ModeDot(color: dot, size: 7),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 12.5, color: AppColors.text, weight: FontWeight.w600, height: 1.2),
                ),
              ),
              const Icon(Icons.auto_awesome_rounded, size: 14, color: AppColors.muted),
            ],
          ),
          const SizedBox(height: 8),
          Text(body, style: AppText.body(size: 12, color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => HomeShellScope.maybeOf(context)?.select(3),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'System status',
                    style: AppText.body(size: 12, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward_rounded, size: 13, color: AppColors.textSoft),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lets deep sidebar widgets jump to another tab without prop drilling.
class HomeShellScope extends InheritedWidget {
  const HomeShellScope({super.key, required this.select, required super.child});

  final ValueChanged<int> select;

  static HomeShellScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<HomeShellScope>();

  @override
  bool updateShouldNotify(HomeShellScope oldWidget) => select != oldWidget.select;
}

class _CompactBar extends StatelessWidget {
  const _CompactBar({required this.onNewProject});

  final VoidCallback onNewProject;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: AppColors.bgElev,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          const AppLogo(size: 34),
          const Spacer(),
          AppButton(
            label: 'New project',
            icon: Icons.add_rounded,
            tone: AppButtonTone.primary,
            small: true,
            onPressed: onNewProject,
          ),
        ],
      ),
    );
  }
}
