import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class AppSheetAction {
  const AppSheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.description,
    this.isDanger = false,
  });

  final IconData icon;
  final String label;
  final String? description;
  final bool isDanger;
  final VoidCallback onTap;
}

Future<void> showAppActionSheet({
  required BuildContext context,
  required String title,
  String? subtitle,
  required IconData headerIcon,
  required List<AppSheetAction> actions,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.ofBackground(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.r24)),
    ),
    builder: (ctx) {
      final isDark = AppColors.isDark(ctx);
      final theme = Theme.of(ctx);
      final normalActions = actions.where((a) => !a.isDanger).toList();
      final dangerActions = actions.where((a) => a.isDanger).toList();

      return SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pagePad,
                0,
                AppSpacing.pagePad,
                AppSpacing.pagePad,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.ofSoftBurgundy(ctx),
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                        ),
                        child: Icon(
                          headerIcon,
                          size: 22,
                          color: AppColors.ofMaroonAccent(ctx),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ofInk(ctx),
                              ),
                            ),
                            if (subtitle != null && subtitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 13,
                                  color: AppColors.ofMuted(ctx),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Close',
                        child: InkWell(
                          onTap: () => Navigator.pop(ctx),
                          customBorder: const CircleBorder(),
                          hoverColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          splashColor: AppColors.ofMaroonAccent(
                            ctx,
                          ).withValues(alpha: 0.1),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.ofBorder(
                                ctx,
                              ).withValues(alpha: isDark ? 0.35 : 0.25),
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.ofInk(ctx),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (int i = 0; i < normalActions.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _ActionSheetCard(
                      action: normalActions[i],
                      onPressed: () {
                        Navigator.pop(ctx);
                        normalActions[i].onTap();
                      },
                    ),
                  ],
                  if (normalActions.isNotEmpty && dangerActions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.ofBorder(ctx).withValues(alpha: 0.6),
                      ),
                    ),
                  for (int i = 0; i < dangerActions.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _ActionSheetCard(
                      action: dangerActions[i],
                      onPressed: () {
                        Navigator.pop(ctx);
                        dangerActions[i].onTap();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _ActionSheetCard extends StatelessWidget {
  const _ActionSheetCard({required this.action, required this.onPressed});

  final AppSheetAction action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final isDanger = action.isDanger;
    final theme = Theme.of(context);

    final dangerFg = isDark ? AppColors.darkDangerText : AppColors.dangerText;
    final cardBg = isDanger
        ? (isDark ? AppColors.darkDangerBg : AppColors.dangerBg)
        : AppColors.ofCard(context);
    final borderColor = isDanger
        ? dangerFg.withValues(alpha: 0.35)
        : AppColors.ofBorder(context);
    final tileBg = isDanger
        ? dangerFg.withValues(alpha: 0.14)
        : AppColors.ofSoftBurgundy(context);
    final iconColor = isDanger
        ? (isDark ? AppColors.darkDangerText : AppColors.danger)
        : AppColors.ofMaroonAccent(context);
    final labelColor = isDanger ? dangerFg : AppColors.ofInk(context);
    final descColor = isDanger
        ? dangerFg.withValues(alpha: 0.85)
        : AppColors.ofMuted(context);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(AppRadius.r12),
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          splashColor: iconColor.withValues(alpha: 0.08),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tileBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(action.icon, size: 20, color: iconColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          action.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
                          ),
                        ),
                        if (action.description != null &&
                            action.description!.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            action.description!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: descColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: isDanger ? dangerFg : AppColors.ofMuted(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
