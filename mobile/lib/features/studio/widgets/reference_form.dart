import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_field.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/page_layout.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../../../state/workspace_provider.dart';
import 'analyzing_panel.dart';

enum ReferenceFormMode { newProject, existing }

class _PlatformTab {
  const _PlatformTab(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;
}

const List<_PlatformTab> _platformTabs = [
  _PlatformTab('youtube', 'YouTube', Icons.smart_display_rounded),
  _PlatformTab('tiktok', 'TikTok', Icons.music_note_rounded),
  _PlatformTab('instagram', 'Instagram', Icons.camera_alt_rounded),
  _PlatformTab('facebook', 'Facebook', Icons.facebook_rounded),
];

/// The "analyze a reference" form shared by the New project screen and the
/// studio's Reference step. In new-project mode it creates the project and
/// hands off to the studio; in existing mode it re-runs the analysis in place.
class ReferenceForm extends StatefulWidget {
  const ReferenceForm({
    super.key,
    this.mode = ReferenceFormMode.newProject,
    this.existing,
    this.initialUrl = '',
    this.autoRun = false,
  });

  final ReferenceFormMode mode;
  final Project? existing;
  final String initialUrl;
  final bool autoRun;

  @override
  State<ReferenceForm> createState() => _ReferenceFormState();
}

class _ReferenceFormState extends State<ReferenceForm> {
  late final TextEditingController _controller;
  bool _analyzing = false;
  String _urlInFlight = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUrl.trim().isNotEmpty
        ? widget.initialUrl.trim()
        : (widget.existing?.reference.url ?? '');
    _controller = TextEditingController(text: initial);
    if (widget.autoRun && widget.initialUrl.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(widget.initialUrl);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(String raw) async {
    if (_analyzing) return;
    final value = raw.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Paste a channel or video link to get started.');
      return;
    }
    if (!isValidReferenceUrl(value)) {
      setState(
        () => _error = 'That does not look like a valid link. Try a full YouTube, TikTok, Instagram or Facebook URL.',
      );
      return;
    }
    final normalized = normalizeUrl(value);
    setState(() {
      _error = null;
      _analyzing = true;
      _urlInFlight = normalized;
    });

    if (widget.mode == ReferenceFormMode.newProject) {
      final workspace = context.read<WorkspaceProvider>();
      final navigator = Navigator.of(context);
      try {
        final project = await workspace.createProject(normalized);
        if (!mounted) return;
        await navigator.pushReplacementNamed(
          AppRoutes.project(project.id),
          arguments: StudioRouteArgs(project.id, autoAnalyzeUrl: normalized),
        );
      } catch (failure) {
        if (!mounted) return;
        setState(() {
          _analyzing = false;
          _error = errorMessage(failure);
        });
      }
      return;
    }

    final studio = context.read<StudioProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await studio.analyzeReference(normalized);
    if (ok) {
      showToastOn(messenger, 'Content DNA report is ready.');
    } else {
      final message = studio.actionError;
      if (message != null) studio.clearActionError();
      if (mounted) {
        setState(() {
          _analyzing = false;
          _error = message ?? 'Analysis failed. Please try again.';
        });
      }
    }
  }

  void _pickSample(String url) {
    _controller.text = url;
    _run(url);
  }

  @override
  Widget build(BuildContext context) {
    if (_analyzing) {
      return AnalyzingPanel(url: _urlInFlight.isEmpty ? _controller.text.trim() : _urlInFlight);
    }

    final platform = detectPlatform(_controller.text);
    final hasDownstream = widget.existing?.dna != null;
    final samples = widget.mode == ReferenceFormMode.newProject
        ? (context.watch<WorkspaceProvider>().config?.samples ?? const <Sample>[])
        : const <Sample>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          radius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FieldLabel('Public channel or video URL'),
                  Text(
                    'Public content only · No login required',
                    style: TextStyle(fontSize: 12, color: AppColors.muted2),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final field = TextField(
                    controller: _controller,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _run(_controller.text),
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    autocorrect: false,
                    style: AppText.body(size: 14.5, color: AppColors.text, height: 1.3),
                    decoration: const InputDecoration(
                      hintText: 'Paste a YouTube, TikTok, Instagram or Facebook link…',
                      prefixIcon: Padding(
                        padding: EdgeInsets.only(left: 15, right: 10),
                        child: Icon(Icons.link_rounded, size: 19, color: AppColors.muted),
                      ),
                      prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
                    ),
                  );
                  final button = AppButton(
                    label: 'Analyze content DNA',
                    trailingIcon: Icons.arrow_forward_rounded,
                    tone: AppButtonTone.primary,
                    large: true,
                    expand: constraints.maxWidth < 620,
                    onPressed: () => _run(_controller.text),
                  );
                  if (constraints.maxWidth < 620) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [field, const SizedBox(height: 10), button],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: 10),
                      button,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Works with', style: AppText.body(size: 12, color: AppColors.muted2)),
                  for (final tab in _platformTabs)
                    _PlatformChip(label: tab.label, icon: tab.icon, active: platform == tab.id),
                ],
              ),
              if (hasDownstream) ...[
                const SizedBox(height: 12),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(Icons.error_outline_rounded, size: 14, color: AppColors.amber),
                    ),
                    SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Re-analyzing resets ideas, script, scenes and exports.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.amber, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 14),
                InlineError(_error!),
              ],
            ],
          ),
        ),
        if (samples.isNotEmpty) ...[
          const SizedBox(height: 26),
          SectionHeading(
            eyebrow: const Eyebrow('No link handy?'),
            title: 'Start with a reference we know well',
            trailing: Text(
              'One click runs the full analysis',
              style: AppText.body(size: 12, color: AppColors.muted2, height: 1.3),
            ),
          ),
          const SizedBox(height: 14),
          ResponsiveGrid(
            minItemWidth: 250,
            maxColumns: 3,
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final sample in samples)
                _SampleCard(
                  sample: sample,
                  color: _sampleColor(context, sample.platform),
                  onTap: () => _pickSample(sample.url),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Color _sampleColor(BuildContext context, String platform) {
    final hex = context.read<WorkspaceProvider>().config?.platforms[platform]?.color;
    return AppColors.fromHex(hex, fallback: AppColors.lime);
  }
}

class _PlatformChip extends StatelessWidget {
  const _PlatformChip({required this.label, required this.icon, required this.active});

  final String label;
  final IconData icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.lime : AppColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: active ? AppColors.lime.withValues(alpha: 0.12) : AppColors.panel2,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: active ? AppColors.lime.withValues(alpha: 0.45) : AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(label, style: AppText.body(size: 12, color: fg, weight: FontWeight.w600, height: 1.2)),
        ],
      ),
    );
  }
}

class _SampleCard extends StatelessWidget {
  const _SampleCard({required this.sample, required this.color, required this.onTap});

  final Sample sample;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tab = _platformTabs.firstWhere(
      (item) => item.id == sample.platform,
      orElse: () => const _PlatformTab('other', 'Web', Icons.public_rounded),
    );
    return Material(
      color: AppColors.panel,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              IconTile(icon: tab.icon, color: color, size: 40),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      sample.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(size: 13.5, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sample.meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.muted2),
            ],
          ),
        ),
      ),
    );
  }
}
