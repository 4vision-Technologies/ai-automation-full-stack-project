import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Editorial serif heading that highlights `*emphasised*` fragments in italic
/// accent colour — the same convention used by the web studio.
class DisplayTitle extends StatelessWidget {
  const DisplayTitle(
    this.text, {
    super.key,
    this.size = 34,
    this.textAlign = TextAlign.start,
    this.color = AppColors.text,
    this.accent = AppColors.lime,
    this.maxLines,
    this.height = 1.08,
  });

  final String text;
  final double size;
  final TextAlign textAlign;
  final Color color;
  final Color accent;
  final int? maxLines;
  final double height;

  static List<InlineSpan> parseSpans(
    String text, {
    required double size,
    required Color color,
    required Color accent,
    double height = 1.08,
    double letterSpacing = -0.4,
  }) {
    final spans = <InlineSpan>[];
    final parts = text.split('*');
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part.isEmpty) continue;
      final emphasised = i.isOdd;
      spans.add(
        TextSpan(
          text: part,
          style: AppText.serif(
            size: size,
            color: emphasised ? accent : color,
            height: height,
            letterSpacing: letterSpacing,
          ).copyWith(fontStyle: emphasised ? FontStyle.italic : FontStyle.normal),
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: parseSpans(
          text,
          size: size,
          color: color,
          accent: accent,
          height: height,
        ),
      ),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
    );
  }
}
