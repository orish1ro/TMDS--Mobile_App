import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';

class GradientHeader extends StatelessWidget {
  const GradientHeader({
    required this.child,
    this.horizontalPadding = 18,
    this.topExtraPadding = 12,
    this.bottomPadding = 34,
    this.bottomRadius = 24,
    super.key,
  });

  final Widget child;
  final double horizontalPadding;
  final double topExtraPadding;
  final double bottomPadding;
  final double bottomRadius;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(bottomRadius),
        ),
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.burgundy, AppColors.burgundyDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _HeaderShineStripesPainter()),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  topInset + topExtraPadding,
                  horizontalPadding,
                  bottomPadding,
                ),
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderShineStripesPainter extends CustomPainter {
  const _HeaderShineStripesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final thinPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final startX = size.width * 0.62;
    canvas.drawLine(
      Offset(startX, size.height + 10),
      Offset(startX + 74, -12),
      paint,
    );
    canvas.drawLine(
      Offset(startX + 34, size.height + 10),
      Offset(startX + 108, -12),
      thinPaint,
    );
    canvas.drawLine(
      Offset(startX + 64, size.height + 10),
      Offset(startX + 138, -12),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
