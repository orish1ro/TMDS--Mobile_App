import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Unified search bar matching the TMDS input fill and [AppRadius.r16] style.
class AppSearchBar extends StatelessWidget {
  const AppSearchBar({
    required this.controller,
    required this.hintText,
    this.onChanged,
    this.onClear,
    this.semanticLabel,
    this.autofocus = false,
    this.showBorder = false,
    super.key,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;
  final String? semanticLabel;
  final bool autofocus;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      textField: true,
      label: semanticLabel ?? hintText,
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
                color: AppColors.ofMuted(context),
              ),
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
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
                borderRadius: BorderRadius.circular(AppRadius.r16),
                borderSide: showBorder
                    ? BorderSide(color: AppColors.ofBorder(context))
                    : BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.r16),
                borderSide: showBorder
                    ? BorderSide(color: AppColors.ofBorder(context))
                    : BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.r16),
                borderSide: const BorderSide(
                  color: AppColors.burgundy,
                  width: 1.5,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
