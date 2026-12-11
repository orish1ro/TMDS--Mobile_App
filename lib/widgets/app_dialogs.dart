import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  double maxWidth = 520,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    showDragHandle: true,
    backgroundColor: AppColors.ofCard(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.r28)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.xl,
              right: AppSpacing.xl,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
            ),
            child: builder(ctx),
          ),
        ),
      ),
    ),
  );
}

Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  IconData? icon,
  bool isDanger = false,
}) async {
  final accent = isDanger ? AppColors.danger : AppColors.ofMaroonAccent(context);

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.ofCard(ctx),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.r28),
      ),
      title: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: accent, size: 22),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Text(
              title,
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              color: AppColors.ofMuted(ctx),
            ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            cancelLabel,
            style: TextStyle(color: AppColors.ofMuted(ctx)),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: isDanger ? AppColors.danger : AppColors.burgundy,
            minimumSize: const Size(0, 48),
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );

  return result == true;
}

/// Shows a themed centered modal dialog with [AppRadius.r28] and consistent
/// header/action styling. Use for desktop-friendly forms or rich previews;
/// use [showConfirmDialog] for yes/no confirmations and [showAppBottomSheet]
/// for sheet-based flows.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder content,
  String? title,
  IconData? icon,
  Color? iconColor,
  List<Widget>? actions,
  double maxWidth = 480,
  bool barrierDismissible = true,
  bool scrollable = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.ofCard(ctx),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.r28),
      ),
      title: title == null
          ? null
          : Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: iconColor ?? AppColors.burgundy, size: 22),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
      content: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: scrollable
            ? SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: content(ctx),
              )
            : content(ctx),
      ),
      actions: actions,
    ),
  );
}
