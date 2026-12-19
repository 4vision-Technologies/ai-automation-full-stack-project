import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/errors.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_field.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/display_title.dart';
import '../../../core/widgets/pills.dart';
import '../../../core/widgets/responsive_grid.dart';
import '../../../core/widgets/studio_image.dart';
import '../../../data/models/models.dart';
import '../../../state/studio_provider.dart';
import '../widgets/step_header.dart';

const List<String> _expressions = ['Grounded', 'Warm', 'Curious', 'Confident', 'Playful', 'Urgent'];
const List<String> _framings = ['Medium close-up', 'Close-up', 'Three-quarter', 'Full body', 'Wide shot'];
const String _defaultRole = 'On-camera AI host';
const String _defaultExpression = 'Grounded';
const String _defaultPose = 'Direct to camera';
const String _defaultFraming = 'Medium close-up';
const String _defaultAccent = '#D8FF5F';
const int _maxUploadBytes = 14 * 1024 * 1024;
final RegExp _hexPattern = RegExp(r'^#[0-9a-fA-F]{6}$');

/// Step 04 — Cast the AI talent: pick a studio preset or upload a portrait,
/// then shape the look, wardrobe, expression, voice and accent.
class CharacterStep extends StatefulWidget {
  const CharacterStep({super.key, required this.project, required this.config});

  final Project project;
  final AppConfig config;

  @override
  State<CharacterStep> createState() => _CharacterStepState();
}

class _CharacterStepState extends State<CharacterStep> {
  late final TextEditingController _name;
  late final TextEditingController _role;
  late final TextEditingController _description;
  late final TextEditingController _style;
  late final TextEditingController _wardrobe;
  late final TextEditingController _expression;
  late final TextEditingController _pose;
  late final TextEditingController _accent;
  late final TextEditingController _traits;

  late String _framing;
  late String _voiceId;
  late String? _presetId;
  late String _imageUrl;
  late bool _voiceTouched;
  String? _initialSignature;
  String? _error;
  bool _uploading = false;
  bool _saving = false;
  final ImagePicker _picker = ImagePicker();

  String get _fallbackVoice {
    final voices = widget.config.voices;
    if (voices.isEmpty) return 'Daniel';
    return voices.length > 1 ? voices[1].id : voices.first.id;
  }

  List<String> get _traitsList => _parseTraits(_traits.text);

  String get _accentHex => _hexPattern.hasMatch(_accent.text.trim()) ? _accent.text.trim() : _defaultAccent;

  Color get _accentColor => AppColors.fromHex(_accentHex, fallback: AppColors.lime);

  @override
  void initState() {
    super.initState();
    final existing = widget.project.character;
    final character = existing != null && existing.name.trim().isNotEmpty ? existing : null;
    final hasCharacter = character != null;
    final palette = widget.project.dna?.palette ?? const <String>[];
    final fallbackAccent = palette.isNotEmpty && _hexPattern.hasMatch(palette.first) ? palette.first : _defaultAccent;

    String pick(String? value, String fallback) => (value ?? '').trim().isNotEmpty ? value!.trim() : fallback;

    _name = TextEditingController(text: character?.name ?? '');
    _role = TextEditingController(text: pick(character?.role, _defaultRole));
    _description = TextEditingController(text: character?.description ?? '');
    _style = TextEditingController(text: character?.style ?? '');
    _wardrobe = TextEditingController(text: character?.wardrobe ?? '');
    _expression = TextEditingController(text: pick(character?.expression, _defaultExpression));
    _pose = TextEditingController(text: pick(character?.pose, _defaultPose));
    _accent = TextEditingController(text: pick(character?.accent, fallbackAccent));
    _traits = TextEditingController(text: character?.traits?.join(', ') ?? '');
    _framing = pick(character?.framing, _defaultFraming);
    _voiceId = pick(character?.voiceId, _fallbackVoice);
    _presetId = character?.presetId;
    _imageUrl = character?.imageUrl ?? '';
    _voiceTouched = (character?.voiceId ?? '').isNotEmpty;
    _initialSignature = hasCharacter ? _signature() : null;
  }

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _description.dispose();
    _style.dispose();
    _wardrobe.dispose();
    _expression.dispose();
    _pose.dispose();
    _accent.dispose();
    _traits.dispose();
    super.dispose();
  }

  String _signature() {
    return jsonEncode({
      'name': _name.text.trim(),
      'role': _role.text.trim(),
      'description': _description.text.trim(),
      'style': _style.text.trim(),
      'wardrobe': _wardrobe.text.trim(),
      'expression': _expression.text.trim(),
      'pose': _pose.text.trim(),
      'framing': _framing.trim(),
      'voiceId': _voiceId,
      'accent': _accent.text,
      'traits': _traitsList,
      'presetId': _presetId,
    });
  }

  void _applyPreset(CharacterPreset preset) {
    setState(() {
      _error = null;
      _name.text = preset.name;
      _role.text = preset.role.trim().isEmpty ? _defaultRole : preset.role;
      _description.text = preset.description;
      _style.text = preset.style;
      _wardrobe.text = preset.wardrobe;
      _expression.text = preset.expression.trim().isEmpty ? _defaultExpression : preset.expression;
      _pose.text = preset.pose.trim().isEmpty ? _defaultPose : preset.pose;
      _framing = preset.framing.trim().isEmpty ? _defaultFraming : preset.framing;
      if (!_voiceTouched) {
        _voiceId = preset.voiceId.isNotEmpty ? preset.voiceId : _fallbackVoice;
      }
      _accent.text = preset.accent.trim().isEmpty ? _defaultAccent : preset.accent;
      _traits.text = preset.traits.join(', ');
      _presetId = preset.id;
      _imageUrl = preset.imageUrl;
    });
  }

  Future<void> _pickImage() async {
    if (_uploading) return;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final mime = _resolveMime(picked.name, picked.mimeType);
      if (!mime.startsWith('image/')) {
        if (mounted) setState(() => _error = 'Please choose a PNG, JPG or WebP image.');
        return;
      }
      if (bytes.length > _maxUploadBytes) {
        if (mounted) setState(() => _error = 'That image is larger than 14 MB. Try a smaller file.');
        return;
      }
      if (!mounted) return;
      final studio = context.read<StudioProvider>();
      final messenger = ScaffoldMessenger.of(context);
      setState(() {
        _error = null;
        _uploading = true;
      });
      final ok = await studio.uploadPortrait(bytes: bytes, mimeType: mime, fileName: picked.name);
      if (!mounted) return;
      if (ok) {
        final uploaded = studio.project?.character?.imageUrl ?? '';
        setState(() {
          _uploading = false;
          _presetId = null;
          _imageUrl = uploaded;
        });
        showToastOn(messenger, 'Reference image uploaded. It will anchor every scene.');
        return;
      }
      final message = studio.actionError ?? 'Upload failed';
      studio.clearActionError();
      setState(() {
        _uploading = false;
        _error = message;
      });
    } catch (failure) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = errorMessage(failure);
      });
    }
  }

  Future<void> _save() async {
    if (_saving || _uploading) return;
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Give your character a name (at least 2 characters).');
      return;
    }
    if (_presetId == null && _imageUrl.isEmpty) {
      setState(() => _error = 'Pick a preset character or upload a reference image first.');
      return;
    }
    final unchanged = _initialSignature != null && _signature() == _initialSignature;
    final studio = context.read<StudioProvider>();
    if (unchanged && (widget.project.character?.name.trim().isNotEmpty ?? false)) {
      studio.goTo(StudioStep.script);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _error = null;
      _saving = true;
    });
    final ok = await studio.saveCharacter(
      Character(
        name: name,
        role: _role.text.trim(),
        description: _description.text.trim(),
        style: _style.text.trim(),
        wardrobe: _wardrobe.text.trim(),
        expression: _expression.text.trim(),
        pose: _pose.text.trim(),
        framing: _framing.trim(),
        voiceId: _voiceId,
        accent: _accentHex,
        traits: _traitsList,
        presetId: _presetId,
      ),
    );
    if (!mounted) return;
    if (ok) {
      setState(() => _saving = false);
      showToastOn(messenger, 'Character locked. Time to write the script.');
      studio.goTo(StudioStep.script);
      return;
    }
    final message = studio.actionError ?? 'Could not save the character';
    studio.clearActionError();
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.project;
    final config = widget.config;
    final resetsScript = project.script?.scenes.isNotEmpty ?? false;
    final activePreset = config.presetById(_presetId);
    final voice = config.voiceById(_voiceId);
    final traits = _traitsList;
    final accentColor = _accentColor;
    final busy = _saving || _uploading;

    final formColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _identitySection(config: config),
        const SizedBox(height: 16),
        _profileSection(activePreset),
        const SizedBox(height: 16),
        _presenceSection(config: config, traits: traits),
      ],
    );

    final aside = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CharacterPreviewCard(
          name: _name.text.trim(),
          role: _role.text.trim(),
          description: _description.text.trim(),
          imageUrl: _imageUrl,
          accentColor: accentColor,
          accentHex: _accentHex,
          traits: traits,
          expression: _expression.text.trim(),
          framing: _framing,
          voice: voice,
          voiceId: _voiceId,
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[InlineError(_error!), const SizedBox(height: 12)],
              AppButton(
                label: _saving ? 'Saving character…' : 'Save & write my script',
                trailingIcon: _saving ? null : Icons.arrow_forward_rounded,
                tone: AppButtonTone.primary,
                large: true,
                expand: true,
                busy: _saving,
                onPressed: busy ? null : _save,
              ),
              const SizedBox(height: 10),
              Text(
                _initialSignature != null &&
                        _signature() == _initialSignature &&
                        (project.character?.name.trim().isNotEmpty ?? false)
                    ? 'No changes — continuing keeps your existing script and media.'
                    : 'Saving a changed character rebuilds the script and later steps.',
                textAlign: TextAlign.center,
                style: AppText.body(size: 12, color: AppColors.muted2, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeader(
          eyebrow: 'Step 04 · Custom AI character',
          icon: Icons.auto_awesome_rounded,
          title: 'Cast your *AI talent.*',
          subtitle:
              'One character, consistent across every scene. Start from a studio preset or upload your own reference image, then shape the look, wardrobe and voice.',
          trailing: StepAsideNote(
            'The same face, wardrobe and palette are composited into every generated scene.',
            icon: Icons.lock_outline_rounded,
          ),
        ),
        if (resetsScript) ...[
          const SizedBox(height: 16),
          const WarnStrip(
            'Changing your character rebuilds the script, scenes, edit and exports. Keep the same setup to continue where you left off.',
            icon: Icons.auto_awesome_rounded,
          ),
        ],
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 940) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [formColumn, const SizedBox(height: 18), aside],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: formColumn),
                const SizedBox(width: 22),
                SizedBox(width: 340, child: aside),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _identitySection({required AppConfig config}) {
    final activeUpload = _presetId == null && _imageUrl.isNotEmpty;
    return _FormSection(
      eyebrow: '01 · Identity',
      title: 'Choose a starting point',
      trailing: AppButton(
        label: _uploading ? 'Uploading…' : 'Upload your own',
        icon: _uploading ? null : Icons.upload_rounded,
        tone: activeUpload ? AppButtonTone.primary : AppButtonTone.dark,
        small: true,
        busy: _uploading,
        onPressed: _uploading ? null : _pickImage,
      ),
      children: [
        ResponsiveGrid(
          minItemWidth: 148,
          maxColumns: 4,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final preset in config.characters)
              _PresetCard(
                key: ValueKey(preset.id),
                preset: preset,
                active: _presetId == preset.id,
                onTap: () => _applyPreset(preset),
              ),
            _UploadCard(
              imageUrl: activeUpload ? _imageUrl : '',
              active: activeUpload,
              uploading: _uploading,
              onTap: _pickImage,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'A clean, front-facing portrait works best. Uploaded images are resized locally and never leave this machine.',
          style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.5),
        ),
      ],
    );
  }

  Widget _profileSection(CharacterPreset? activePreset) {
    void touch() => setState(() {});
    return _FormSection(
      eyebrow: '02 · Profile',
      title: 'Name, role & story',
      trailing: activePreset == null ? null : AppPill('Preset · ${activePreset.name}', dark: true),
      children: [
        ResponsiveGrid(
          minItemWidth: 230,
          maxColumns: 2,
          spacing: 12,
          runSpacing: 12,
          children: [
            LabeledField(
              label: 'Character name',
              child: AppTextField(
                controller: _name,
                hint: 'e.g. Atlas',
                maxLength: 60,
                onChanged: (_) => touch(),
              ),
            ),
            LabeledField(
              label: 'Role',
              child: AppTextField(
                controller: _role,
                hint: _defaultRole,
                maxLength: 100,
                onChanged: (_) => touch(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Description',
          child: AppTextField(
            controller: _description,
            hint: 'Who are they, how do they carry themselves, and what makes them credible on camera?',
            maxLines: 3,
            minLines: 3,
            maxLength: 600,
            onChanged: (_) => touch(),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Appearance & style',
          child: AppTextField(
            controller: _style,
            hint: 'e.g. Minimal dark knitwear, soft rim light, cinematic portrait',
            maxLength: 200,
            onChanged: (_) => touch(),
          ),
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Wardrobe',
          child: AppTextField(
            controller: _wardrobe,
            hint: 'e.g. Charcoal overshirt, no logos, consistent in every scene',
            maxLength: 240,
            onChanged: (_) => touch(),
          ),
        ),
      ],
    );
  }

  Widget _presenceSection({required AppConfig config, required List<String> traits}) {
    void touch() => setState(() {});
    final palette = widget.project.dna?.palette ?? const <String>[];
    final expression = _expression.text.trim();
    return _FormSection(
      eyebrow: '03 · Presence',
      title: 'Expression, pose & voice',
      children: [
        ResponsiveGrid(
          minItemWidth: 250,
          maxColumns: 2,
          spacing: 12,
          runSpacing: 14,
          children: [
            LabeledField(
              label: 'Default expression',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppTextField(
                    controller: _expression,
                    maxLength: 32,
                    onChanged: (_) => touch(),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final item in _expressions)
                        _ChoiceChipButton(
                          label: item,
                          active: expression == item,
                          onTap: () {
                            setState(() {
                              _expression.text = item;
                              _error = null;
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LabeledField(
                  label: 'Camera framing',
                  child: AppSelect<String>(
                    value: _framing,
                    options: [
                      for (final item in _framings) SelectOption(value: item, label: item),
                    ],
                    onChanged: (value) => setState(() => _framing = value),
                  ),
                ),
                const SizedBox(height: 12),
                LabeledField(
                  label: 'Default pose',
                  child: AppTextField(
                    controller: _pose,
                    hint: _defaultPose,
                    maxLength: 40,
                    onChanged: (_) => touch(),
                  ),
                ),
              ],
            ),
            LabeledField(
              label: 'Voiceover voice',
              labelIcon: Icons.mic_none_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSelect<String>(
                    value: _voiceId,
                    hint: 'Studio default',
                    options: [
                      for (final voice in config.voices)
                        SelectOption(value: voice.id, label: '${voice.name} · ${voice.locale} · ${voice.tone}'),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _voiceTouched = true;
                        _voiceId = value;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Used for the auto-generated narration in your final cut.',
                    style: AppText.body(size: 12, color: AppColors.muted2, height: 1.45),
                  ),
                ],
              ),
            ),
            LabeledField(
              label: 'Signature accent',
              labelIcon: Icons.palette_outlined,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _accentColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                  ),
                  SizedBox(
                    width: 112,
                    child: AppTextField(
                      controller: _accent,
                      maxLength: 7,
                      onChanged: (_) => touch(),
                    ),
                  ),
                  if (palette.isNotEmpty)
                    PaletteDots(
                      colors: palette,
                      size: 20,
                      onTap: (hex) => setState(() {
                        _accent.text = hex;
                        _error = null;
                      }),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LabeledField(
          label: 'Personality traits (comma separated, up to 6)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppTextField(
                controller: _traits,
                hint: 'calm, precise, quietly funny',
                onChanged: (_) => touch(),
              ),
              if (traits.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final trait in traits) TagChip(trait),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Sections + form widgets                                                    */
/* -------------------------------------------------------------------------- */

class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.eyebrow,
    required this.title,
    required this.children,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Eyebrow(eyebrow),
                  const SizedBox(height: 5),
                  Text(title, style: AppText.serif(size: 20, weight: FontWeight.w600, height: 1.2)),
                ],
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _ChoiceChipButton extends StatelessWidget {
  const _ChoiceChipButton({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(10);
    return Material(
      color: active ? AppColors.limeSoft : AppColors.panel2,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: active ? AppColors.lime.withValues(alpha: 0.5) : AppColors.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Text(
            label,
            style: AppText.body(
              size: 12.5,
              color: active ? AppColors.lime : AppColors.textSoft,
              weight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({super.key, required this.preset, required this.active, required this.onTap});

  final CharacterPreset preset;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.fromHex(preset.accent, fallback: AppColors.lime);
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      radius: 18,
      borderColor: active ? AppColors.lime.withValues(alpha: 0.55) : null,
      gradient: active
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.lime.withValues(alpha: 0.1), AppColors.panel],
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: accent.withValues(alpha: 0.12),
                  child: StudioImage(
                    source: presetImageSource(preset),
                    alignment: Alignment.topCenter,
                    fallback: Center(
                      child: Text(
                        preset.name.isEmpty ? '?' : preset.name[0].toUpperCase(),
                        style: AppText.serif(size: 38, weight: FontWeight.w700, color: accent, height: 1),
                      ),
                    ),
                  ),
                ),
                if (active)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(color: AppColors.lime, shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded, size: 15, color: AppColors.ink),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 13, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                ),
                const SizedBox(height: 2),
                Text(
                  preset.role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({required this.imageUrl, required this.active, required this.uploading, required this.onTap});

  final String imageUrl;
  final bool active;
  final bool uploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: uploading ? null : onTap,
      padding: EdgeInsets.zero,
      radius: 18,
      borderColor: active ? AppColors.lime.withValues(alpha: 0.55) : null,
      gradient: active
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.lime.withValues(alpha: 0.1), AppColors.panel],
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: active && imageUrl.isNotEmpty
                ? StudioImage(source: imageUrl, alignment: Alignment.topCenter)
                : ColoredBox(
                    color: AppColors.panel2.withValues(alpha: 0.6),
                    child: Center(
                      child: uploading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lime),
                            )
                          : const Icon(Icons.add_photo_alternate_outlined, size: 24, color: AppColors.muted),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your own',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 13, color: AppColors.text, weight: FontWeight.w600, height: 1.25),
                ),
                const SizedBox(height: 2),
                Text(
                  uploading ? 'Uploading…' : 'Tap to upload a portrait',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 11.5, color: AppColors.muted2, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CharacterPreviewCard extends StatelessWidget {
  const _CharacterPreviewCard({
    required this.name,
    required this.role,
    required this.description,
    required this.imageUrl,
    required this.accentColor,
    required this.accentHex,
    required this.traits,
    required this.expression,
    required this.framing,
    required this.voice,
    required this.voiceId,
  });

  final String name;
  final String role;
  final String description;
  final String imageUrl;
  final Color accentColor;
  final String accentHex;
  final List<String> traits;
  final String expression;
  final String framing;
  final Voice? voice;
  final String voiceId;

  @override
  Widget build(BuildContext context) {
    final voiceLabel = voice != null ? '${voice!.name} · ${voice!.locale}' : voiceId;
    return AppCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4 / 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [accentColor.withValues(alpha: 0.16), Colors.transparent],
                      stops: const [0, 0.6],
                    ),
                  ),
                  child: imageUrl.isNotEmpty
                      ? StudioImage(source: imageUrl, alignment: Alignment.topCenter)
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 26),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add_photo_alternate_outlined, size: 32, color: AppColors.muted),
                                const SizedBox(height: 10),
                                Text(
                                  'Pick a preset or upload a portrait to see your character card.',
                                  textAlign: TextAlign.center,
                                  style: AppText.body(size: 12.5, color: AppColors.muted2, height: 1.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(height: 4, color: accentColor),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Character card'),
                const SizedBox(height: 8),
                DisplayTitle(name.isEmpty ? 'Unnamed character' : name, size: 25),
                const SizedBox(height: 5),
                Text(
                  role.isEmpty ? _defaultRole : role,
                  style: AppText.body(size: 13, color: AppColors.muted, weight: FontWeight.w600, height: 1.35),
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(description, style: AppText.body(size: 13, color: AppColors.muted, height: 1.55)),
                ],
                if (traits.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final trait in traits) TagChip(trait),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                _MetaRow(label: 'Expression', value: expression.isEmpty ? _defaultExpression : expression),
                _MetaRow(label: 'Framing', value: framing),
                _MetaRow(label: 'Voice', value: voiceLabel),
                const _MetaRow(label: 'Consistency', value: 'Locked across all scenes', divider: false),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value, this.divider = true});

  final String label;
  final String value;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: divider ? const Border(bottom: BorderSide(color: AppColors.line)) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: AppText.body(size: 12, color: AppColors.muted2, height: 1.4)),
          ),
          Expanded(
            child: Text(
              value,
              style: AppText.body(size: 12.5, color: AppColors.text, weight: FontWeight.w600, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/* -------------------------------------------------------------------------- */
/* Helpers                                                                    */
/* -------------------------------------------------------------------------- */

List<String> _parseTraits(String value) {
  final parts = value.split(',').map((item) => item.trim()).where((item) => item.isNotEmpty).take(6);
  return parts.toList();
}

String _resolveMime(String fileName, String? reported) {
  final declared = (reported ?? '').trim().toLowerCase();
  if (declared.startsWith('image/')) return declared;
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}
