import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_field.dart';
import '../../core/widgets/app_snack.dart';
import '../../core/widgets/page_layout.dart';
import '../../core/widgets/pills.dart';
import '../../core/widgets/responsive_grid.dart';
import '../../data/api/studio_api.dart';
import '../../data/mock/engines/engine_registry.dart';
import '../../data/models/models.dart';
import '../../state/settings_provider.dart';
import '../../state/workspace_provider.dart';

const String _envTemplate = '''
# Server (repo root) — .env
PORT=8787
DATA_DIR=./data
OPENAI_API_KEY=
OPENAI_BASE_URL=https://api.openai.com/v1
OPENAI_MODEL=gpt-4o-mini
YOUTUBE_API_KEY=
''';

enum _RowTone { ok, warn, plan }

class _StackItem {
  const _StackItem(this.component, this.tech, this.detail, this.icon, this.badge, {this.ok = false});

  final String component;
  final String tech;
  final String detail;
  final IconData icon;
  final String badge;
  final bool ok;
}

const List<_StackItem> _stack = [
  _StackItem('Flutter app', 'Flutter + Provider', 'This app — dashboard, studio, characters and system settings', Icons.phone_iphone_rounded, 'Ready', ok: true),
  _StackItem('Web dashboard', 'React + Vite', 'Companion web studio sharing the same /api/* contract', Icons.layers_outlined, 'Ready', ok: true),
  _StackItem('Backend', 'Node.js + NestJS', 'Rest, validation and orchestration behind /api/*', Icons.dns_outlined, 'Planned'),
  _StackItem('Database', 'PostgreSQL', 'Projects, characters, scripts, exports', Icons.storage_rounded, 'Planned'),
  _StackItem('Background jobs', 'Redis + BullMQ', 'Queues for renders, exports and generation jobs', Icons.account_tree_outlined, 'Planned'),
  _StackItem('File storage', 'AWS S3 / Cloudflare R2', 'Uploads, scene frames, drafts and exports', Icons.cloud_outlined, 'Planned'),
  _StackItem('AI intelligence', 'LLM APIs', 'Content DNA, Trend Discovery and AI Director engines', Icons.auto_awesome_rounded, 'Planned'),
  _StackItem('Image generation', 'AI image generation APIs', 'Character art and scene keyframes', Icons.image_outlined, 'Planned'),
  _StackItem('Video generation', 'AI video generation APIs', 'AI Video Generation Engine scene clips', Icons.videocam_outlined, 'Planned'),
  _StackItem('Voice generation', 'AI voice APIs', 'Narration per scene for the Automated Video Editing Engine', Icons.graphic_eq_rounded, 'Planned'),
  _StackItem('Video processing', 'FFmpeg', 'Editing Engine cuts, captions, audio mix and Platform Optimization encodes', Icons.movie_filter_outlined, 'Planned'),
  _StackItem('Authentication', 'JWT / OAuth', 'Accounts, sessions and workspace access', Icons.lock_outline_rounded, 'Planned'),
  _StackItem('Infrastructure', 'AWS / Cloud hosting', 'Deployments, storage and scaling', Icons.cloud_queue_rounded, 'Planned'),
];

const List<String> _privacyPoints = [
  'Projects are stored on this device in local storage (origyn.mock.v1)',
  'Uploaded character images are downscaled on-device and never leave this machine',
  'No network requests are made in mockup mode — nothing is sent to any AI provider',
  'Reopening the app keeps your work; Reset mock data restores the seeded demo projects',
  'Drafts and exports are simulated previews — no MP4 is encoded yet, and download buttons explain what is mocked',
];

/// System tab: engine registry, runtime mode, API boundary, roadmap and
/// privacy notes for the on-device mock workspace.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;

  bool _refreshing = false;
  bool _resetting = false;
  bool _savingUrl = false;
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: context.read<SettingsProvider>().baseUrl);
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    final workspace = context.read<WorkspaceProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _refreshing = true);
    await workspace.refresh();
    if (!mounted) return;
    setState(() => _refreshing = false);
    final failed = workspace.error != null;
    showToastOn(
      messenger,
      failed ? 'Could not refresh system status.' : 'System status refreshed.',
      icon: failed ? Icons.error_outline_rounded : Icons.check_circle_rounded,
      color: failed ? AppColors.danger : AppColors.lime,
    );
  }

  Future<void> _resetMock() async {
    if (_resetting) return;
    final workspace = context.read<WorkspaceProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Reset mock data?',
      message: 'This restores the seeded demo projects and removes the changes saved in mockup mode on this device.',
      confirmLabel: 'Reset data',
    );
    if (!confirmed || !mounted) return;
    setState(() => _resetting = true);
    final error = await workspace.resetWorkspace();
    if (!mounted) return;
    setState(() => _resetting = false);
    if (error == null) {
      showToastOn(messenger, 'Mock workspace reset — seeded demo projects restored.');
    } else {
      showToastOn(messenger, error, icon: Icons.error_outline_rounded, color: AppColors.danger);
    }
  }

  Future<void> _setMode(ApiMode mode) async {
    final settings = context.read<SettingsProvider>();
    if (settings.mode == mode) return;
    final messenger = ScaffoldMessenger.of(context);
    await settings.setMode(mode);
    if (!mounted) return;
    showToastOn(
      messenger,
      mode == ApiMode.mock
          ? 'Switched to in-app mockup mode.'
          : 'Switched to live API — ${settings.baseUrl}',
      icon: mode == ApiMode.mock ? Icons.auto_awesome_rounded : Icons.dns_rounded,
      color: mode == ApiMode.mock ? AppColors.cyan : AppColors.lime,
    );
  }

  Future<void> _saveBaseUrl() async {
    if (_savingUrl) return;
    final settings = context.read<SettingsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _savingUrl = true);
    await settings.setBaseUrl(_urlController.text);
    if (!mounted) return;
    setState(() {
      _savingUrl = false;
      _urlController.text = settings.baseUrl;
    });
    showToastOn(messenger, 'Server URL saved: ${settings.baseUrl}');
  }

  Future<void> _copyTemplate() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(const ClipboardData(text: _envTemplate));
    } catch (_) {
      showToastOn(
        messenger,
        'Could not copy — select the text and copy it manually.',
        icon: Icons.error_outline_rounded,
        color: AppColors.danger,
      );
      return;
    }
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    showToastOn(messenger, 'Environment template copied.');
    _copiedTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final workspace = context.watch<WorkspaceProvider>();
    final config = workspace.config;
    final health = config?.health;
    final mode = health?.mode;
    final isMock = mode == 'mock' || (mode == null && settings.mode == ApiMode.mock);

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
                eyebrow: const Eyebrow('System', icon: Icons.tune_rounded),
                title: 'The stack *behind the studio.*',
                subtitle:
                    'This build runs on an in-app mock model — projects persist on this device, storyboard frames are painted on-device, and renders advance as timed jobs. The real backend plugs in behind the same API boundary next.',
                trailing: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (isMock)
                      AppButton(
                        label: 'Reset mock data',
                        icon: Icons.restart_alt_rounded,
                        tone: AppButtonTone.dark,
                        busy: _resetting,
                        onPressed: _resetting ? null : () => unawaited(_resetMock()),
                      ),
                    AppButton(
                      label: 'Refresh status',
                      icon: Icons.refresh_rounded,
                      tone: AppButtonTone.primary,
                      busy: _refreshing,
                      onPressed: _refreshing ? null : () => unawaited(_refresh()),
                    ),
                  ],
                ),
              ),
              if (workspace.error != null) ...[
                const SizedBox(height: 18),
                _ConfigErrorBanner(
                  message: workspace.error!,
                  onRetry: _refreshing ? null : () => unawaited(_refresh()),
                ),
              ],
              const SizedBox(height: 26),
              _buildEngineRegistry(isMock: isMock),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final runtime = _buildRuntimeCard(
                    settings: settings,
                    health: health,
                    mode: mode,
                    isMock: isMock,
                    config: config,
                  );
                  final apiBoundary = _buildApiBoundaryCard(settings: settings);
                  final roadmap = _buildRoadmapCard();
                  final privacy = _buildPrivacyCard();
                  if (constraints.maxWidth < 900) {
                    return _column([runtime, apiBoundary, roadmap, privacy]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _column([runtime, apiBoundary])),
                      const SizedBox(width: 16),
                      Expanded(child: _column([roadmap, privacy])),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _column(List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          items[i],
        ],
      ],
    );
  }

  Widget _buildEngineRegistry({required bool isMock}) {
    return _Panel(
      eyebrow: 'Engine registry',
      icon: Icons.memory_rounded,
      title: 'Seven independent AI engines',
      trailing: _ModeChip(
        label: isMock ? '7 mock modules active' : 'Backend engines',
        color: isMock ? AppColors.cyan : AppColors.violet,
      ),
      children: [
        const _Lead(
          'Each core capability is its own engine with a narrow contract — it can be swapped to its own LLM, image, video, voice or FFmpeg service without touching the others. Every studio step is powered by exactly one of them; in this mockup all seven run on-device as separate modules under lib/data/mock/engines.',
        ),
        const SizedBox(height: 16),
        ResponsiveGrid(
          minItemWidth: 320,
          maxColumns: 2,
          spacing: 12,
          runSpacing: 12,
          children: [for (final engine in kEngineList) _EngineCard(engine: engine, isMock: isMock)],
        ),
      ],
    );
  }

  Widget _buildRuntimeCard({
    required SettingsProvider settings,
    required HealthStatus? health,
    required String? mode,
    required bool isMock,
    required AppConfig? config,
  }) {
    final llm = health?.llm;
    final media = health?.media;
    final String lead;
    if (isMock) {
      lead =
          'The studio is running in mockup mode. DNA reports, trend ideas, scripts, character saves, storyboard frames, draft renders and platform exports are all produced by on-device mock models — no server, API keys or media tools needed.';
    } else if (mode == 'ai') {
      lead =
          'Origyn is calling ${llm?.model ?? 'your configured model'} for DNA reports, idea generation and scripts. Every AI response is validated and falls back to the local engine if anything fails.';
    } else {
      lead =
          'Origyn is running its curated local intelligence engine. DNA reports, ideas and scripts are fully functional offline. Add an OpenAI-compatible key to enable live reasoning.';
    }

    final rows = <Widget>[];
    if (isMock) {
      rows.addAll(const [
        _InfoRow(
          icon: Icons.phone_iphone_rounded,
          title: 'Flutter app',
          detail: 'Material 3 UI · API_MODE = mock',
          tone: _RowTone.ok,
          badge: 'Active',
        ),
        _InfoRow(
          icon: Icons.memory_rounded,
          title: 'Mock model layer',
          detail: 'lib/data/mock — seeded projects, AI-style outputs and simulated latency',
          tone: _RowTone.ok,
          badge: 'Active',
        ),
        _InfoRow(
          icon: Icons.movie_filter_outlined,
          title: 'On-device frame renderer',
          detail: 'Scene frames, covers and simulated playback painted on-device',
          tone: _RowTone.ok,
          badge: 'Active',
        ),
        _InfoRow(
          icon: Icons.account_tree_outlined,
          title: 'Timed render jobs',
          detail: 'Drafts and exports progress over a few seconds and persist on this device',
          tone: _RowTone.ok,
          badge: 'Active',
        ),
      ]);
    } else {
      rows.addAll([
        _InfoRow(
          icon: Icons.dns_outlined,
          title: 'Studio API',
          detail: config != null ? 'Connected · ${settings.baseUrl}' : 'Not connected',
          tone: config != null ? _RowTone.ok : _RowTone.warn,
          badge: config != null ? 'Active' : 'Unavailable',
        ),
        _InfoRow(
          icon: Icons.memory_rounded,
          title: 'LLM connection',
          detail: (llm?.configured ?? false)
              ? 'Model ${llm!.model} · ${llm.baseUrl}'
              : 'Optional · set OPENAI_API_KEY in .env and restart the server',
          tone: (llm?.configured ?? false) ? _RowTone.ok : _RowTone.warn,
          badge: (llm?.configured ?? false) ? 'Active' : 'Unavailable',
        ),
        _InfoRow(
          icon: Icons.auto_awesome_rounded,
          title: 'Live reasoning',
          detail: mode == 'ai'
              ? 'DNA, ideas and script generation use the configured LLM'
              : 'Local curated engine in use — no external requests are made',
          tone: mode == 'ai' ? _RowTone.ok : _RowTone.warn,
          badge: mode == 'ai' ? 'Active' : 'Unavailable',
        ),
        _InfoRow(
          icon: Icons.movie_filter_outlined,
          title: 'Media tools',
          detail: 'FFmpeg, FFprobe and speech synthesis for local draft renders',
          tone: (media != null && media.ffmpeg && media.ffprobe && media.tts) ? _RowTone.ok : _RowTone.warn,
          badge: (media != null && media.ffmpeg && media.ffprobe && media.tts) ? 'Active' : 'Unavailable',
        ),
      ]);
    }

    final String chipLabel;
    final Color chipColor;
    if (mode == 'ai') {
      chipLabel = 'Live AI';
      chipColor = AppColors.lime;
    } else if (isMock) {
      chipLabel = 'Mockup';
      chipColor = AppColors.cyan;
    } else if (mode == 'demo') {
      chipLabel = 'Local demo';
      chipColor = AppColors.violet;
    } else {
      chipLabel = 'Loading';
      chipColor = AppColors.muted;
    }

    return _Panel(
      eyebrow: 'Intelligence',
      icon: Icons.auto_awesome_rounded,
      title: 'Runtime mode',
      trailing: _ModeChip(label: chipLabel, color: chipColor),
      children: [
        _Lead(lead),
        const SizedBox(height: 14),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          rows[i],
        ],
      ],
    );
  }

  Widget _buildApiBoundaryCard({required SettingsProvider settings}) {
    final live = settings.mode == ApiMode.live;
    return _Panel(
      eyebrow: 'API boundary',
      icon: Icons.terminal_rounded,
      title: 'Swapping in the backend',
      children: [
        const _Lead(
          'Every screen talks to one place: StudioApi. In mockup mode each call routes to the in-app model. Switch to the live API to send the exact same calls to the HTTP backend.',
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Data source',
          child: AppSegmented<ApiMode>(
            value: settings.mode,
            onChanged: (next) => unawaited(_setMode(next)),
            options: const [
              SegmentOption(value: ApiMode.mock, label: 'Mockup', hint: 'In-app sample engine', icon: Icons.auto_awesome_rounded),
              SegmentOption(value: ApiMode.live, label: 'Live API', hint: 'Connected to Origyn server', icon: Icons.dns_rounded),
            ],
          ),
        ),
        const SizedBox(height: 14),
        LabeledField(
          label: 'Server URL',
          labelIcon: Icons.link_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                controller: _urlController,
                hint: SettingsProvider.defaultBaseUrl,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                prefixIcon: Icons.language_rounded,
                onSubmitted: (_) => unawaited(_saveBaseUrl()),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Used in Live API mode. On Android emulators use http://10.0.2.2:8787 to reach a server on your computer.',
                      style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.45),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AppButton(
                    label: 'Save',
                    icon: Icons.check_rounded,
                    tone: AppButtonTone.dark,
                    small: true,
                    busy: _savingUrl,
                    onPressed: _savingUrl ? null : () => unawaited(_saveBaseUrl()),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _InfoLine(
          label: 'Current mode',
          value: live ? 'live' : 'mock',
          trailing: live ? 'Live API' : 'Mockup',
        ),
        const SizedBox(height: 8),
        const _InfoLine(
          label: 'Backend contract',
          value: '/api/config · /api/projects · /api/projects/:id/* · /api/jobs/:id',
        ),
        const SizedBox(height: 14),
        const _StepNote(
          number: '1',
          title: 'Keep the UI as-is',
          copy: 'Screens call providers, providers call StudioApi — no widget knows which backend is live.',
        ),
        const SizedBox(height: 10),
        const _StepNote(
          number: '2',
          title: 'Point at the live API',
          copy: 'Switch to Live API and set your server URL — every request moves to HTTP /api/*.',
        ),
        const SizedBox(height: 10),
        const _StepNote(
          number: '3',
          title: 'Replace mock media',
          copy: 'Backend returns real MP4s, frames and downloads instead of mock:// previews.',
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line),
          ),
          child: SelectableText(
            _envTemplate.trim(),
            style: AppText.mono(size: 11, color: AppColors.textSoft, weight: FontWeight.w500, letterSpacing: 0.2).copyWith(height: 1.6),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            label: _copied ? 'Copied' : 'Copy server .env template',
            icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
            tone: AppButtonTone.dark,
            small: true,
            onPressed: () => unawaited(_copyTemplate()),
          ),
        ),
      ],
    );
  }

  Widget _buildRoadmapCard() {
    return _Panel(
      eyebrow: 'Roadmap',
      icon: Icons.layers_outlined,
      title: 'Recommended production stack',
      trailing: const AppPill('Next day · connect backend', dark: true),
      children: [
        const _Lead(
          'The app is shaped around this target architecture. Each piece maps to a slice of the mock layer, so swapping them in is incremental rather than a rewrite.',
        ),
        const SizedBox(height: 14),
        ResponsiveGrid(
          minItemWidth: 300,
          maxColumns: 2,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in _stack)
              _InfoRow(
                icon: item.icon,
                title: item.component,
                detail: '${item.tech} · ${item.detail}',
                tone: item.ok ? _RowTone.ok : _RowTone.plan,
                badge: item.badge,
                compact: true,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPrivacyCard() {
    return _Panel(
      eyebrow: 'Privacy',
      icon: Icons.shield_outlined,
      title: 'Where mock data lives',
      children: [
        for (final point in _privacyPoints)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.check_circle_rounded, size: 16, color: AppColors.lime),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(point, style: AppText.body(size: 13, color: AppColors.textSoft, height: 1.52)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.lime.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.lime.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.verified_user_outlined, size: 16, color: AppColors.lime),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Clearing app data also clears the mock workspace. The seeded projects are always recreated on the next launch.',
                  style: AppText.body(size: 12.5, color: AppColors.textSoft, height: 1.55),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return AppCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Eyebrow('Origyn Studio · mockup build'),
          const SizedBox(height: 8),
          Text(
            'Reference URL → Content DNA → Trend Discovery → AI Character → Script & Storyboard → Scene Generation → Auto Video Edit → Multi-Platform Export. Each step is powered by its own core engine — front-end mockup today, connected backend next.',
            style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.eyebrow,
    required this.title,
    required this.children,
    this.icon,
    this.trailing,
  });

  final String eyebrow;
  final IconData? icon;
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            eyebrow: Eyebrow(eyebrow, icon: icon),
            title: title,
            trailing: trailing,
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _Lead extends StatelessWidget {
  const _Lead(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: AppText.body(size: 13, color: AppColors.muted, height: 1.62));
  }
}

class _ConfigErrorBanner extends StatelessWidget {
  const _ConfigErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.28)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Studio configuration could not be loaded.',
                style: AppText.body(size: 14, color: AppColors.text, weight: FontWeight.w600, height: 1.3),
              ),
              const SizedBox(height: 4),
              Text(message, style: AppText.body(size: 13, color: AppColors.muted, height: 1.5)),
            ],
          );
          final button = AppButton(
            label: 'Retry',
            icon: Icons.refresh_rounded,
            tone: AppButtonTone.dark,
            small: true,
            onPressed: onRetry,
          );
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: 12), button],
            );
          }
          return Row(
            children: [Expanded(child: copy), const SizedBox(width: 14), button],
          );
        },
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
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
          ModeDot(color: color, size: 7),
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

class _EngineCard extends StatelessWidget {
  const _EngineCard({required this.engine, required this.isMock});

  final EngineMeta engine;
  final bool isMock;

  @override
  Widget build(BuildContext context) {
    final number = engine.order.toString().padLeft(2, '0');
    final stepNumber = engine.step.order.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.panel2.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.lime.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.lime.withValues(alpha: 0.22)),
                ),
                child: Text(
                  number,
                  style: AppText.mono(size: 11, color: AppColors.lime, weight: FontWeight.w700, letterSpacing: 0.4),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      engine.name,
                      style: AppText.body(size: 14, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Step $stepNumber · ${engine.stepLabel}',
                      style: AppText.body(size: 11.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isMock)
                const AppPill('Mock · active', color: AppColors.lime, icon: Icons.check_rounded)
              else
                const AppPill('Backend', color: AppColors.violet),
            ],
          ),
          const SizedBox(height: 11),
          Text(engine.description, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.58)),
          const SizedBox(height: 11),
          _IoLine(label: 'In', value: engine.inputs.join(' · ')),
          const SizedBox(height: 4),
          _IoLine(label: 'Out', value: engine.outputs.join(' · ')),
          if (engine.capabilities.isNotEmpty) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final capability in engine.capabilities) TagChip(capability)],
            ),
          ],
        ],
      ),
    );
  }
}

class _IoLine extends StatelessWidget {
  const _IoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 32,
          child: Padding(
            padding: const EdgeInsets.only(top: 1.5),
            child: Text(
              label.toUpperCase(),
              style: AppText.mono(size: 9.5, color: AppColors.muted2, weight: FontWeight.w700, letterSpacing: 0.8),
            ),
          ),
        ),
        Expanded(
          child: Text(value, style: AppText.body(size: 12, color: AppColors.textSoft, height: 1.45)),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.tone,
    required this.badge,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final _RowTone tone;
  final String badge;
  final bool compact;

  Color get _color {
    switch (tone) {
      case _RowTone.ok:
        return AppColors.lime;
      case _RowTone.warn:
        return AppColors.amber;
      case _RowTone.plan:
        return AppColors.violet;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 9 : 10),
      decoration: BoxDecoration(
        color: AppColors.panel2.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          IconTile(icon: icon, color: color, size: 34),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.body(size: 13, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                ),
                const SizedBox(height: 3),
                Text(detail, style: AppText.body(size: 12, color: AppColors.muted, height: 1.45)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppPill(
            badge,
            color: tone == _RowTone.ok || tone == _RowTone.warn ? color : AppColors.muted,
            icon: tone == _RowTone.ok ? Icons.check_rounded : null,
            dark: tone == _RowTone.plan,
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.panel2.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          MicroLabel(label),
          Text(
            value,
            style: AppText.mono(size: 11, color: AppColors.textSoft, weight: FontWeight.w600, letterSpacing: 0.3),
          ),
          if (trailing != null) AppPill(trailing!, color: AppColors.cyan),
        ],
      ),
    );
  }
}

class _StepNote extends StatelessWidget {
  const _StepNote({required this.number, required this.title, required this.copy});

  final String number;
  final String title;
  final String copy;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.lime.withValues(alpha: 0.10),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.lime.withValues(alpha: 0.26)),
          ),
          child: Text(
            number,
            style: AppText.mono(size: 10, color: AppColors.lime, weight: FontWeight.w700, letterSpacing: 0.2),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.body(size: 13, color: AppColors.text, weight: FontWeight.w600, height: 1.3)),
              const SizedBox(height: 3),
              Text(copy, style: AppText.body(size: 12.5, color: AppColors.muted, height: 1.5)),
            ],
          ),
        ),
      ],
    );
  }
}
