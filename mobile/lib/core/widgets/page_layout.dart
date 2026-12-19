import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'display_title.dart';

/// Centres content and keeps it readable on tablets, desktop web and phones.
class PageWrap extends StatelessWidget {
  const PageWrap({super.key, required this.child, this.top = 22, this.bottom = 40});

  final Widget child;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final compact = AppLayout.isCompact(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppLayout.maxWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 14 : AppLayout.gutter, top, compact ? 14 : AppLayout.gutter, bottom),
          child: child,
        ),
      ),
    );
  }
}

/// Heading used at the top of every screen: eyebrow, display title, subtitle
/// and an optional trailing widget (usually an action button).
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
    this.titleSize = 36,
  });

  final String title;
  final Widget? eyebrow;
  final String? subtitle;
  final Widget? trailing;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[eyebrow!, const SizedBox(height: 12)],
        DisplayTitle(title, size: titleSize),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Text(subtitle!, style: AppText.body(size: 15, color: AppColors.muted, height: 1.6)),
          ),
        ],
      ],
    );
    if (trailing == null) return copy;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [copy, const SizedBox(height: 16), trailing!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [Expanded(child: copy), const SizedBox(width: 24), trailing!],
        );
      },
    );
  }
}

/// Section heading with an optional trailing note or link.
class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, required this.title, this.eyebrow, this.trailing});

  final String title;
  final Widget? eyebrow;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[eyebrow!, const SizedBox(height: 8)],
        Text(title, style: AppText.serif(size: 24)),
      ],
    );
    if (trailing == null) return copy;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      runSpacing: 8,
      spacing: 16,
      children: [copy, trailing!],
    );
  }
}
