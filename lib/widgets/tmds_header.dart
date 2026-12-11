import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'gradient_header.dart';
import 'header_help_button.dart';

class TmdsHeader extends StatelessWidget {
  const TmdsHeader({
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.onBack,
    this.trailing,
    this.bottomOverlapSpace = 0,
    this.isHome = false,
    this.roleLabel,
    this.avatarInitials,
    this.onAvatarTap,
    this.onHelpTap,
    super.key,
  });

  const TmdsHeader.home({
    required this.title,
    this.roleLabel = 'Owner / Admin',
    this.avatarInitials,
    this.onAvatarTap,
    this.onHelpTap,
    this.bottomOverlapSpace = 28,
    super.key,
  }) : subtitle = null,
       showBack = false,
       onBack = null,
       trailing = null,
       isHome = true;

  final String title;
  final String? subtitle;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? trailing;
  final double bottomOverlapSpace;
  final bool isHome;
  final String? roleLabel;
  final String? avatarInitials;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onHelpTap;

  @override
  Widget build(BuildContext context) {
    return GradientHeader(
      horizontalPadding: AppSpacing.pagePad,
      topExtraPadding: AppSpacing.lg,
      bottomPadding: AppSpacing.lg + bottomOverlapSpace,
      bottomRadius: AppRadius.r24,
      child: isHome
          ? _buildHomeContent(context)
          : _buildStandardContent(context),
    );
  }

  Widget _buildHomeContent(BuildContext context) {
    final initials = (avatarInitials?.trim().isNotEmpty == true)
        ? avatarInitials!.trim()
        : 'OA';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              if (roleLabel != null && roleLabel!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  roleLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        if (onHelpTap != null) ...[
          HeaderHelpButton(onTap: onHelpTap),
          const SizedBox(width: 10),
        ],
        Semantics(
          button: onAvatarTap != null,
          label: 'Profile',
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onAvatarTap,
              splashColor: Colors.white.withValues(alpha: 0.2),
              highlightColor: Colors.white.withValues(alpha: 0.1),
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  initials,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStandardContent(BuildContext context) {
    return Row(
      children: [
        if (showBack || onBack != null) ...[
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onBack ?? () => Navigator.maybePop(context),
                  splashColor: Colors.white.withValues(alpha: 0.2),
                  highlightColor: Colors.white.withValues(alpha: 0.1),
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    child: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}
