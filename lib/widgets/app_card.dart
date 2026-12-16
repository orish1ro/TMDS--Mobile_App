import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class AppCard extends StatefulWidget {
  const AppCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.cardPad),
    this.margin,
    this.color,
    this.borderColor,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: widget.padding, child: widget.child);

    final card = Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        color: widget.color ?? AppColors.ofCard(context),
        borderRadius: BorderRadius.circular(AppRadius.r16),
        border: widget.borderColor != null
            ? Border.all(color: widget.borderColor!)
            : null,
        boxShadow: AppShadows.softCard,
      ),
      clipBehavior: Clip.antiAlias,
      child: widget.onTap != null
          ? Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.r16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (v) {
                  if (_pressed != v) setState(() => _pressed = v);
                },
                borderRadius: BorderRadius.circular(AppRadius.r16),
                child: content,
              ),
            )
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.r16),
              clipBehavior: Clip.antiAlias,
              child: content,
            ),
    );

    if (widget.onTap == null) return card;

    return AnimatedScale(
      scale: _pressed ? 0.985 : 1.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      child: card,
    );
  }
}
