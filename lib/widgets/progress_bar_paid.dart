import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class ProgressBarPaid extends StatelessWidget {
  const ProgressBarPaid({
    required this.value,
    this.height = 6,
    this.trackColor,
    this.fillColor,
    super.key,
  });

  final double value;
  final double height;
  final Color? trackColor;
  final Color? fillColor;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0).toDouble();

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: LinearProgressIndicator(
          value: clamped,
          backgroundColor: trackColor ?? AppColors.ofField(context),
          valueColor: AlwaysStoppedAnimation<Color>(
            fillColor ?? AppColors.ofMaroonAccent(context),
          ),
        ),
      ),
    );
  }
}
