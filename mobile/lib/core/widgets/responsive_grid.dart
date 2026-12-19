import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Simple wrapping grid that picks a column count from the available width.
/// Keeps cards evenly sized without needing a scrollable [GridView].
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 240,
    this.maxColumns = 4,
    this.spacing = 14,
    this.runSpacing = 14,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = math.max(1, math.min(maxColumns, ((width + spacing) / (minItemWidth + spacing)).floor()));
        final itemWidth = ((width - spacing * (columns - 1)) / columns).floorToDouble();
        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing,
          children: [
            for (final child in children) SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}
