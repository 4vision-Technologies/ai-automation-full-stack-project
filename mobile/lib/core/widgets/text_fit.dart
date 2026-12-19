import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Result of [fitText]: the chosen font size and how many lines it wraps to.
class FitTextResult {
  const FitTextResult(this.size, this.lines);

  final double size;
  final int lines;
}

/// Shrinks text from [maxSize] down to [minSize] (in 2px steps) until it fits
/// [maxLines] within [maxWidth]. Mirrors the canvas `fitText` helper used by
/// the web frame renderer so frames look the same on-device.
FitTextResult fitText({
  required String text,
  required double maxWidth,
  required int maxLines,
  required double maxSize,
  required double minSize,
  required TextStyle Function(double size) style,
}) {
  var size = maxSize;
  while (true) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style(size)),
      maxLines: maxLines,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: maxWidth);
    final count = painter.computeLineMetrics().length;
    final overflow = painter.didExceedMaxLines;
    painter.dispose();
    if (!overflow && count <= maxLines) {
      return FitTextResult(size, math.max(1, count));
    }
    if (size <= minSize) return FitTextResult(size, maxLines);
    final next = size - 2;
    size = next < minSize ? minSize : next;
  }
}
