import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class SkeletonCard extends StatelessWidget {
  const SkeletonCard({
    this.height = 96,
    this.lines = 2,
    super.key,
  });

  final double height;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final shimmer = AppColors.ofField(context);
    return Container(
      height: height,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.ofCard(context),
        borderRadius: BorderRadius.circular(AppRadius.r16),
        border: Border.all(color: AppColors.ofBorder(context)),
        boxShadow: AppShadows.softCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            height: 14,
            width: 140,
            decoration: BoxDecoration(
              color: shimmer,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
          for (int i = 1; i < lines; i++) ...[
            const SizedBox(height: 10),
            Container(
              height: 12,
              width: i == lines - 1 ? 200 : double.infinity,
              decoration: BoxDecoration(
                color: shimmer,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
