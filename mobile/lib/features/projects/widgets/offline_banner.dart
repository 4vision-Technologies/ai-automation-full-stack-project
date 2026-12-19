import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';

/// Banner shown when the workspace failed to load from the active API.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      borderColor: AppColors.danger.withValues(alpha: 0.28),
      color: AppColors.danger.withValues(alpha: 0.06),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Studio API is not reachable.',
                style: AppText.body(size: 14, color: AppColors.text, weight: FontWeight.w600, height: 1.3),
              ),
              const SizedBox(height: 4),
              Text(
                '$message. Make sure the studio server is running and reachable from this device.',
                style: AppText.body(size: 13, color: AppColors.muted, height: 1.5),
              ),
            ],
          );
          final button = AppButton(
            label: 'Retry',
            icon: Icons.refresh_rounded,
            tone: AppButtonTone.dark,
            onPressed: onRetry,
          );
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [copy, const SizedBox(height: 12), button],
            );
          }
          return Row(
            children: [Expanded(child: copy), const SizedBox(width: 16), button],
          );
        },
      ),
    );
  }
}
