import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_field.dart';
import '../../core/widgets/page_layout.dart';
import '../../core/widgets/pills.dart';
import '../../data/mock/engines/engine_registry.dart';
import '../../data/models/models.dart';
import '../../state/studio_provider.dart';
import '../../state/workspace_provider.dart';
import 'steps/character_step.dart';
import 'steps/dna_step.dart';
import 'steps/editor_step.dart';
import 'steps/export_step.dart';
import 'steps/ideas_step.dart';
import 'steps/production_step.dart';
import 'steps/reference_step.dart';
import 'steps/script_step.dart';

/// The eight-step studio workspace for one project: sticky header with a
/// scrollable progress rail, the active engine strip and the current step.
class StudioScreen extends StatefulWidget {
  const StudioScreen({
    super.key,
    required this.projectId,
    this.requestedStep,
    this.autoAnalyzeUrl,
  });

  final String projectId;
  final StudioStep? requestedStep;
  final String? autoAnalyzeUrl;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final ScrollController _scroll = ScrollController();
  final Map<StudioStep, GlobalKey> _railKeys = {
    for (final step in StudioStep.values) step: GlobalKey(),
  };

  StudioProvider? _studio;
  String? _lastProjectId;
  StudioStep? _lastStep;

  @override
  void initState() {
    super.initState();
    _openProject();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _studio = context.read<StudioProvider>();
  }

  @override
  void didUpdateWidget(covariant StudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId || oldWidget.requestedStep != widget.requestedStep) {
      _openProject();
    }
  }

  @override
  void dispose() {
    final studio = _studio;
    final projectId = widget.projectId;
    if (studio != null) {
      // Deferred so provider listeners are never notified while the route
      // tree is being torn down. Skips if another project already took over.
      scheduleMicrotask(() {
        final current = studio.project;
        if (current == null || current.id == projectId) studio.leave();
      });
    }
    _scroll.dispose();
    super.dispose();
  }

  void _openProject() {
    _lastProjectId = null;
    _lastStep = null;
    final studio = _studio ?? context.read<StudioProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        studio.open(
          widget.projectId,
          requestedStep: widget.requestedStep,
          autoAnalyzeUrl: widget.autoAnalyzeUrl,
        ),
      );
    });
  }

  void _backToLibrary() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushNamedAndRemoveUntil(AppRoutes.home, (route) => false);
    }
  }

  void _newProject() {
    Navigator.of(context).pushNamed(AppRoutes.newProject);
  }

  void _revealStep(StudioStep step) {
    final target = _railKeys[step]?.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      ),
    );
  }

  String _platformLabel(Project project, AppConfig config) {
    final reference = project.reference;
    final own = reference.platformLabel?.trim() ?? '';
    if (own.isNotEmpty) return own;
    final label = config.platforms[reference.platform]?.label.trim() ?? '';
    if (label.isNotEmpty) return label;
    return reference.platform.trim().isNotEmpty ? reference.platform : 'Reference';
  }

  @override
  Widget build(BuildContext context) {
    final studio = context.read<StudioProvider>();
    final workspace = context.watch<WorkspaceProvider>();

    final loading = context.select<StudioProvider, bool>((state) => state.loading);
    final loadError = context.select<StudioProvider, String?>((state) => state.loadError);
    final project = context.select<StudioProvider, Project?>((state) => state.project);
    final step = context.select<StudioProvider, StudioStep>((state) => state.step);
    final actionError = context.select<StudioProvider, String?>((state) => state.actionError);
    final busy = context.select<StudioProvider, bool>((state) => state.busy);
    final config = workspace.config;

    if (loading && project == null) {
      return const _StudioFrame(
        child: _StudioMessage(
          title: 'Opening your studio…',
          subtitle: 'Loading project, storyboard and renders',
        ),
      );
    }

    if (loadError != null || project == null) {
      return _StudioFrame(
        child: _StudioErrorPanel(
          icon: Icons.error_outline_rounded,
          title: 'This project could not be opened',
          message: loadError ?? 'The project may have been removed.',
          actions: [
            AppButton(
              label: 'Try again',
              icon: Icons.refresh_rounded,
              tone: AppButtonTone.primary,
              small: true,
              onPressed: () => unawaited(studio.retry()),
            ),
            AppButton(
              label: 'All projects',
              icon: Icons.arrow_back_rounded,
              tone: AppButtonTone.ghost,
              small: true,
              onPressed: _backToLibrary,
            ),
          ],
        ),
      );
    }

    if (config == null) {
      if (workspace.error != null) {
        return _StudioFrame(
          child: _StudioErrorPanel(
            icon: Icons.wifi_off_rounded,
            title: 'Studio configuration is unavailable',
            message: workspace.error!,
            actions: [
              AppButton(
                label: 'Retry',
                icon: Icons.refresh_rounded,
                tone: AppButtonTone.primary,
                small: true,
                onPressed: () => unawaited(workspace.refresh(initial: true)),
              ),
            ],
          ),
        );
      }
      return const _StudioFrame(
        child: _StudioMessage(
          title: 'Loading studio tools…',
          subtitle: 'Connecting to the Origyn engine',
        ),
      );
    }

    if (_lastProjectId != project.id || _lastStep != step) {
      final changed = _lastProjectId != null;
      _lastProjectId = project.id;
      _lastStep = step;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (changed && _scroll.hasClients) _scroll.jumpTo(0);
        _revealStep(step);
      });
    }

    final engine = engineByStep(step);
    final mockMode = config.health.mode == 'mock';

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(project: project, config: config, step: step, busy: busy),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                child: PageWrap(
                  top: 20,
                  bottom: 48,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (actionError != null) ...[
                        _ActionErrorBanner(
                          message: actionError,
                          onDismiss: studio.clearActionError,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (engine != null) ...[
                        _EngineBar(engine: engine, isMock: mockMode),
                        const SizedBox(height: 18),
                      ],
                      _StageEntrance(
                        key: ValueKey('${project.id}-${step.name}'),
                        child: _StepView(step: step, project: project, config: config),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar({
    required Project project,
    required AppConfig config,
    required StudioStep step,
    required bool busy,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 780;
    final compact = width < AppLayout.compactBreakpoint;
    final showBackLabel = width >= 460;
    final mode = config.health.mode;
    final horizontal = compact ? 14.0 : AppLayout.gutter;

    final reference = project.reference;
    final creator = reference.creator.trim().isEmpty ? 'New project' : reference.creator.trim();
    final niche = project.dna?.niche.trim() ?? '';
    final kickerParts = <String>[
      _platformLabel(project, config),
      creator,
      if (niche.isNotEmpty) niche,
    ];
    final title = _StudioTitle(project.title, size: compact ? 20 : 22);

    final header = narrow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _BackPill(showLabel: showBackLabel, onTap: _backToLibrary),
                  const Spacer(),
                  _ModePill(mode: mode, compact: width < 640),
                  const SizedBox(width: 8),
                  AppButton(
                    label: 'New project',
                    icon: Icons.add_rounded,
                    tone: AppButtonTone.dark,
                    small: true,
                    onPressed: _newProject,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _Kicker(parts: kickerParts),
              const SizedBox(height: 3),
              title,
            ],
          )
        : Row(
            children: [
              _BackPill(showLabel: true, onTap: _backToLibrary),
              const SizedBox(width: 14),
              Container(width: 1, height: 34, color: AppColors.line),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Kicker(parts: kickerParts),
                    const SizedBox(height: 2),
                    title,
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _ModePill(mode: mode),
              const SizedBox(width: 9),
              AppButton(
                label: 'New project',
                tone: AppButtonTone.dark,
                small: true,
                onPressed: _newProject,
              ),
            ],
          );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgElev.withValues(alpha: 0.94),
        border: const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 10, horizontal, 10),
            child: header,
          ),
          _ProgressRail(
            project: project,
            active: step,
            enabled: !busy,
            itemKeys: _railKeys,
            onSelect: (next) => context.read<StudioProvider>().goTo(next),
          ),
        ],
      ),
    );
  }
}

/// Padded page frame used for the loading and error states.
class _StudioFrame extends StatelessWidget {
  const _StudioFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          child: PageWrap(top: 28, bottom: 48, child: child),
        ),
      ),
    );
  }
}

class _StudioMessage extends StatelessWidget {
  const _StudioMessage({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 72, horizontal: 8),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.lime),
            ),
            const SizedBox(width: 14),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: AppText.body(size: 14.5, color: AppColors.text, weight: FontWeight.w600, height: 1.35)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.45)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioErrorPanel extends StatelessWidget {
  const _StudioErrorPanel({
    required this.icon,
    required this.title,
    required this.message,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      borderColor: AppColors.danger.withValues(alpha: 0.24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                ),
                child: Icon(icon, size: 20, color: AppColors.danger),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.serif(size: 20, weight: FontWeight.w600, height: 1.2)),
                    const SizedBox(height: 6),
                    Text(message, style: AppText.body(size: 13.5, color: AppColors.muted, height: 1.55)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: actions),
        ],
      ),
    );
  }
}

class _BackPill extends StatelessWidget {
  const _BackPill({required this.onTap, this.showLabel = true});

  final VoidCallback onTap;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    final color = AppColors.muted;
    return Material(
      color: Colors.white.withValues(alpha: 0.03),
      shape: StadiumBorder(side: BorderSide(color: AppColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: showLabel ? const EdgeInsets.fromLTRB(10, 8, 13, 8) : const EdgeInsets.all(9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back_rounded, size: 15, color: color),
              if (showLabel) ...[
                const SizedBox(width: 5),
                Text(
                  'Projects',
                  style: AppText.body(size: 12, color: color, weight: FontWeight.w600, height: 1.2),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker({required this.parts});

  final List<String> parts;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) {
        children.add(
          Text('·', style: AppText.mono(size: 10, color: AppColors.muted2, weight: FontWeight.w700, letterSpacing: 1.2)),
        );
      }
      children.add(
        Text(
          parts[i].toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.mono(size: 10.5, color: AppColors.muted, weight: FontWeight.w700, letterSpacing: 1.3),
        ),
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

class _StudioTitle extends StatelessWidget {
  const _StudioTitle(this.title, {required this.size});

  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    final clean = title.trim();
    return Text(
      clean.isEmpty ? 'Untitled project' : clean,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.serif(size: size, weight: FontWeight.w600, height: 1.15, letterSpacing: -0.3),
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({required this.mode, this.compact = false});

  final String mode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isAi = mode == 'ai';
    final isMock = mode == 'mock';
    final label = compact
        ? (isAi ? 'Live AI' : isMock ? 'Mockup' : 'Local')
        : (isAi ? 'Live AI engine' : isMock ? 'Mockup · sample data' : 'Local engine');
    final dot = isAi ? AppColors.lime : (isMock ? AppColors.cyan : AppColors.violet);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.panel2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ModeDot(color: dot, size: 7),
          const SizedBox(width: 7),
          Text(
            label,
            maxLines: 1,
            style: AppText.body(size: 11.5, color: AppColors.textSoft, weight: FontWeight.w600, height: 1.2),
          ),
        ],
      ),
    );
  }
}

class _ProgressRail extends StatelessWidget {
  const _ProgressRail({
    required this.project,
    required this.active,
    required this.enabled,
    required this.itemKeys,
    required this.onSelect,
  });

  final Project project;
  final StudioStep active;
  final bool enabled;
  final Map<StudioStep, GlobalKey> itemKeys;
  final ValueChanged<StudioStep> onSelect;

  @override
  Widget build(BuildContext context) {
    final compact = AppLayout.isCompact(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(compact ? 8 : 12, 2, compact ? 8 : 12, 10),
      child: Row(
        children: [
          for (final step in StudioStep.values)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _RailStep(
                key: itemKeys[step],
                label: step.label,
                number: step.order.toString().padLeft(2, '0'),
                done: project.isStepDone(step),
                unlocked: project.isStepUnlocked(step),
                active: step == active,
                enabled: enabled,
                onTap: () => onSelect(step),
              ),
            ),
        ],
      ),
    );
  }
}

class _RailStep extends StatelessWidget {
  const _RailStep({
    super.key,
    required this.label,
    required this.number,
    required this.done,
    required this.unlocked,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String number;
  final bool done;
  final bool unlocked;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final locked = !unlocked;
    final Color labelColor;
    if (active) {
      labelColor = AppColors.text;
    } else if (done) {
      labelColor = AppColors.textSoft;
    } else {
      labelColor = locked ? AppColors.muted2 : AppColors.muted;
    }

    final Color dotBg;
    final Color dotBorder;
    final Color dotFg;
    if (active) {
      dotBg = AppColors.lime;
      dotBorder = AppColors.lime;
      dotFg = AppColors.ink;
    } else if (done) {
      dotBg = AppColors.lime.withValues(alpha: 0.13);
      dotBorder = AppColors.lime.withValues(alpha: 0.35);
      dotFg = AppColors.lime;
    } else {
      dotBg = Colors.transparent;
      dotBorder = AppColors.line;
      dotFg = AppColors.muted;
    }

    final showCheck = done && !active;
    final canTap = unlocked && !active && enabled;
    final pill = Material(
      color: active ? AppColors.lime.withValues(alpha: 0.11) : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: active ? AppColors.lime.withValues(alpha: 0.34) : Colors.transparent),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: canTap ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 6, 12, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dotBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: dotBorder),
                ),
                child: showCheck
                    ? Icon(Icons.check_rounded, size: 13, color: dotFg)
                    : Text(
                        number,
                        style: AppText.mono(size: 9.5, color: dotFg, weight: FontWeight.w700, letterSpacing: 0.3),
                      ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppText.body(size: 12.5, color: labelColor, weight: FontWeight.w600, height: 1.1),
              ),
            ],
          ),
        ),
      ),
    );

    return Tooltip(
      message: unlocked
          ? (active ? '$label · Current step' : 'Open $label')
          : 'Complete the previous step to unlock',
      child: Opacity(opacity: locked ? 0.4 : 1, child: pill),
    );
  }
}

class _ActionErrorBanner extends StatelessWidget {
  const _ActionErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.error_outline_rounded, size: 17, color: AppColors.danger),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.5)),
          ),
          const SizedBox(width: 6),
          IconAction(
            icon: Icons.close_rounded,
            tooltip: 'Dismiss',
            size: 28,
            iconSize: 14,
            filled: false,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _EngineBar extends StatelessWidget {
  const _EngineBar({required this.engine, required this.isMock});

  final EngineMeta engine;
  final bool isMock;

  @override
  Widget build(BuildContext context) {
    final output = engine.outputs.isEmpty ? 'Output' : engine.outputs.first;
    final number = engine.order.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
        gradient: LinearGradient(
          colors: [AppColors.lime.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0.015)],
          stops: const [0, 0.55],
        ),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.lime.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.lime.withValues(alpha: 0.22)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome_rounded, size: 13, color: AppColors.lime),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Engine $number · ${engine.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(size: 11.5, color: AppColors.text, weight: FontWeight.w600, height: 1.2),
                      ),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Text(engine.tagline, style: AppText.body(size: 12, color: AppColors.muted, height: 1.45)),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ModeDot(color: isMock ? AppColors.cyan : AppColors.lime, size: 7),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '${isMock ? 'Mock model' : 'Independent engine'} · $output',
                  style: AppText.body(size: 11, color: AppColors.muted, weight: FontWeight.w600, height: 1.3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Fades and lifts the step body whenever the active step changes.
class _StageEntrance extends StatefulWidget {
  const _StageEntrance({super.key, required this.child});

  final Widget child;

  @override
  State<_StageEntrance> createState() => _StageEntranceState();
}

class _StageEntranceState extends State<_StageEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )..forward();
  late final CurvedAnimation _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(_curve),
        child: widget.child,
      ),
    );
  }
}

class _StepView extends StatelessWidget {
  const _StepView({required this.step, required this.project, required this.config});

  final StudioStep step;
  final Project project;
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    switch (step) {
      case StudioStep.reference:
        return ReferenceStep(project: project, config: config);
      case StudioStep.dna:
        return DnaStep(project: project, config: config);
      case StudioStep.ideas:
        return IdeasStep(project: project, config: config);
      case StudioStep.character:
        return CharacterStep(project: project, config: config);
      case StudioStep.script:
        return ScriptStep(project: project, config: config);
      case StudioStep.production:
        return ProductionStep(project: project, config: config);
      case StudioStep.edit:
        return EditorStep(project: project, config: config);
      case StudioStep.export:
        return ExportStep(project: project, config: config);
    }
  }
}
