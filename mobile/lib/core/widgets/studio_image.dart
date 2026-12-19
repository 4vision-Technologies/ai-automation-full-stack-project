import 'dart:convert';

import 'package:flutter/material.dart';

import '../../data/models/models.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Resolves the image source for a character: bundled preset portraits first,
/// then uploaded data URIs or remote URLs.
String? characterImageSource(Character? character) {
  if (character == null) return null;
  final presetId = character.presetId;
  if (presetId != null && presetId.isNotEmpty) return 'assets/characters/$presetId.png';
  final url = character.imageUrl;
  if (url != null && url.isNotEmpty) return url;
  return null;
}

/// Resolves the image source for a studio preset card.
String? presetImageSource(CharacterPreset? preset) {
  if (preset == null) return null;
  if (preset.imageUrl.isNotEmpty) return preset.imageUrl;
  if (preset.presetId.isNotEmpty) return 'assets/characters/${preset.presetId}.png';
  return null;
}

/// Turns a stored image source into a Flutter [ImageProvider]. Supports
/// bundled assets, remote URLs and base64 data URIs.
ImageProvider? studioImageProvider(String? source) {
  final value = source?.trim() ?? '';
  if (value.isEmpty) return null;
  if (value.startsWith('data:image')) {
    final comma = value.indexOf(',');
    if (comma < 0 || !value.substring(0, comma).contains('base64')) return null;
    try {
      final bytes = base64Decode(value.substring(comma + 1));
      if (bytes.isEmpty) return null;
      return MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }
  if (value.startsWith('http://') || value.startsWith('https://')) return NetworkImage(value);
  if (value.startsWith('assets/') || value.startsWith('packages/')) return AssetImage(value);
  if (value.startsWith('/')) return AssetImage(value.substring(1));
  return null;
}

bool hasImageSource(String? source) => studioImageProvider(source) != null;

/// Displays any studio image source (asset, network or data URI) with a
/// gradient fallback when the source is missing or fails to decode.
class StudioImage extends StatelessWidget {
  const StudioImage({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.width,
    this.height,
    this.fallback,
  });

  final String? source;
  final BoxFit fit;
  final Alignment alignment;
  final double? width;
  final double? height;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final provider = studioImageProvider(source);
    if (provider == null) return fallback ?? const _ImageFallback();
    return Image(
      image: provider,
      fit: fit,
      alignment: alignment,
      width: width,
      height: height,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => fallback ?? const _ImageFallback(),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B1F26), Color(0xFF0E1013)],
        ),
      ),
    );
  }
}

/// Round avatar for a character with a serif initial fallback.
class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({super.key, this.character, this.preset, this.size = 38, this.accent});

  final Character? character;
  final CharacterPreset? preset;
  final double size;
  final String? accent;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.fromHex(accent ?? character?.accent ?? preset?.accent, fallback: AppColors.lime);
    final source = character != null ? characterImageSource(character) : presetImageSource(preset);
    final name = (character?.name ?? preset?.name ?? '').trim();
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: color.withValues(alpha: 0.16),
        child: SizedBox(
          width: size,
          height: size,
          child: StudioImage(
            source: source,
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            fallback: Center(
              child: Text(
                initial,
                style: AppText.serif(size: size * 0.44, weight: FontWeight.w700, color: color, height: 1, letterSpacing: 0),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
