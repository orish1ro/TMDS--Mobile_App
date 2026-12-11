import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

class TmdsSearchBar extends StatelessWidget {
  const TmdsSearchBar({
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onClear,
    this.semanticLabel,
    this.autofocus = false,
    super.key,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final String? semanticLabel;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      textField: true,
      label: semanticLabel ?? hintText,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.ofField(context),
          borderRadius: BorderRadius.circular(AppRadius.r12),
          boxShadow: AppShadows.softCard,
        ),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            return TextField(
              controller: controller,
              autofocus: autofocus,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.ofMuted(context),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: AppColors.ofMaroonAccent(context),
                ),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: AppColors.ofMuted(context),
                        ),
                        onPressed: () {
                          controller.clear();
                          onClear?.call();
                          onChanged?.call('');
                        },
                      ),
                filled: true,
                fillColor: AppColors.ofField(context),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  borderSide: BorderSide(
                    color: AppColors.ofBorder(context),
                    width: 1.5,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  borderSide: BorderSide(
                    color: AppColors.ofBorder(context),
                    width: 1.5,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  borderSide: BorderSide(
                    color: AppColors.ofMaroonAccent(context),
                    width: 1.5,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
