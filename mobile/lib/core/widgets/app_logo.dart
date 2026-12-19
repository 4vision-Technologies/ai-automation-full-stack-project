import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Origyn mark: an accent rounded square with a dark play triangle plus the
/// `origyn` wordmark and `STORY ENGINE` kicker.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.lime,
            borderRadius: BorderRadius.circular(size * 0.28),
          ),
          child: Icon(Icons.play_arrow_rounded, color: AppColors.ink, size: size * 0.74),
        ),
        SizedBox(width: size * 0.28),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'origyn',
              style: AppText.serif(size: size * 0.66, letterSpacing: -0.8, height: 1),
            ),
            const SizedBox(height: 2),
            Text(
              'STORY ENGINE',
              style: AppText.mono(size: size * 0.24, letterSpacing: 2.2, color: AppColors.muted),
            ),
          ],
        ),
      ],
    );
  }
}
