import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    required this.selectedIndex,
    required this.onSelectTab,
    required this.onAddPressed,
    this.showHome = true,
    this.showBookings = true,
    this.showNew = true,
    this.showPayments = true,
    this.showMore = true,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onAddPressed;
  final bool showHome;
  final bool showBookings;
  final bool showNew;
  final bool showPayments;
  final bool showMore;

  static const double _barHeight = 60;
  static const double _fabSize = 52;
  static const double _radius = 30;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pagePad,
          0,
          AppSpacing.pagePad,
          AppSpacing.md,
        ),
        child: SizedBox(
          height: _barHeight + (_fabSize * 0.32),
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              // Notched translucent pill bar
              SizedBox(
                height: _barHeight,
                width: double.infinity,
                child: CustomPaint(
                  painter: _NotchedPillPainter(
                    radius: _radius,
                    notchRadius: 33,
                    fillColor: AppColors.ofCard(context),
                    borderColor: AppColors.ofBorder(context),
                  ),
                  child: ClipPath(
                    clipper: _NotchedPillClipper(
                      radius: _radius,
                      notchRadius: 33,
                    ),
                    child: Row(
                      children: [
                        if (showHome)
                          _NavSlot(
                            icon: Icons.home_outlined,
                            selectedIcon: Icons.home_rounded,
                            label: 'Home',
                            isSelected: selectedIndex == 0,
                            onTap: () => onSelectTab(0),
                          ),
                        if (showBookings)
                          _NavSlot(
                            icon: Icons.directions_car_outlined,
                            selectedIcon: Icons.directions_car_rounded,
                            label: 'Bookings',
                            isSelected: selectedIndex == 1,
                            onTap: () => onSelectTab(1),
                          ),
                        // Center gap for raised "+" button + "New" label
                        if (showNew)
                          Expanded(
                            child: Semantics(
                              button: true,
                              label: 'New',
                              child: Tooltip(
                                message: 'New booking',
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: onAddPressed,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'New',
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.ofMaroonAccent(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (showPayments)
                          _NavSlot(
                            icon: Icons.receipt_long_outlined,
                            selectedIcon: Icons.receipt_long_rounded,
                            label: 'Payments',
                            isSelected: selectedIndex == 2,
                            onTap: () => onSelectTab(2),
                          ),
                        if (showMore)
                          _NavSlot(
                            icon: Icons.menu_rounded,
                            selectedIcon: Icons.menu_rounded,
                            label: 'More',
                            isSelected: selectedIndex == 3,
                            onTap: () => onSelectTab(3),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // Raised center "+" button
              if (showNew)
                Positioned(
                  top: 0,
                  child: Semantics(
                    button: true,
                    label: 'New',
                    child: Tooltip(
                      message: 'New booking',
                      child: Container(
                        width: _fabSize,
                        height: _fabSize,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              AppColors.burgundy,
                              AppColors.burgundyDark,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: AppShadows.fabGlow,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: onAddPressed,
                            child: const Center(
                              child: Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatefulWidget {
  const _NavSlot({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_NavSlot> createState() => _NavSlotState();
}

class _NavSlotState extends State<_NavSlot> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: widget.isSelected,
        label: widget.label,
        child: Tooltip(
          message: widget.label,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: AnimatedScale(
                scale: _pressed ? 0.94 : 1.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: widget.isSelected
                                ? AppColors.ofSoftBurgundy(context)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Icon(
                            widget.isSelected
                                ? widget.selectedIcon
                                : widget.icon,
                            size: 22,
                            color: widget.isSelected
                                ? AppColors.ofMaroonAccent(context)
                                : AppColors.ofMuted(context),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: widget.isSelected
                                    ? AppColors.ofMaroonAccent(context)
                                    : AppColors.ofMuted(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Path _buildNotchedPillPath(Size size, double radius, double notchRadius) {
  final centerX = size.width / 2;
  final r = radius.clamp(0.0, size.height / 2);
  final notchHalf = notchRadius + 10;

  return Path()
    ..moveTo(r, 0)
    ..lineTo(centerX - notchHalf, 0)
    ..cubicTo(
      centerX - notchRadius * 0.85,
      0,
      centerX - notchRadius * 0.72,
      notchRadius * 0.78,
      centerX,
      notchRadius * 0.78,
    )
    ..cubicTo(
      centerX + notchRadius * 0.72,
      notchRadius * 0.78,
      centerX + notchRadius * 0.85,
      0,
      centerX + notchHalf,
      0,
    )
    ..lineTo(size.width - r, 0)
    ..arcToPoint(
      Offset(size.width, r),
      radius: Radius.circular(r),
    )
    ..lineTo(size.width, size.height - r)
    ..arcToPoint(
      Offset(size.width - r, size.height),
      radius: Radius.circular(r),
    )
    ..lineTo(r, size.height)
    ..arcToPoint(
      Offset(0, size.height - r),
      radius: Radius.circular(r),
    )
    ..lineTo(0, r)
    ..arcToPoint(
      Offset(r, 0),
      radius: Radius.circular(r),
    )
    ..close();
}

class _NotchedPillClipper extends CustomClipper<Path> {
  const _NotchedPillClipper({
    required this.radius,
    required this.notchRadius,
  });

  final double radius;
  final double notchRadius;

  @override
  Path getClip(Size size) => _buildNotchedPillPath(size, radius, notchRadius);

  @override
  bool shouldReclip(covariant _NotchedPillClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.notchRadius != notchRadius;
}

class _NotchedPillPainter extends CustomPainter {
  const _NotchedPillPainter({
    required this.radius,
    required this.notchRadius,
    required this.fillColor,
    required this.borderColor,
  });

  final double radius;
  final double notchRadius;
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildNotchedPillPath(size, radius, notchRadius);

    // Soft shadow
    canvas.drawShadow(
      path,
      AppColors.inkWarm.withValues(alpha: 0.14),
      14,
      false,
    );

    // Translucent white surface
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // Subtle border
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _NotchedPillPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor;
}
