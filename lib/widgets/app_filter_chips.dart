import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Data item for [AppFilterChips] and [AppSegmentedFilter].
class AppFilterChipItem<T> {
  const AppFilterChipItem({
    required this.value,
    required this.label,
    this.count,
  });

  final T value;
  final String label;
  final int? count;
}

/// Single-row horizontally scrollable filter chips (never wrapping) with
/// maroon ([AppColors.burgundy]) selected state and optional item count.
class AppFilterChips<T> extends StatelessWidget {
  const AppFilterChips({
    required this.items,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
    this.spacing = AppSpacing.sm,
    super.key,
  });

  final List<AppFilterChipItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry padding;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            _buildChip(context, theme, items[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildChip(
    BuildContext context,
    ThemeData theme,
    AppFilterChipItem<T> item,
  ) {
    final isSelected = item.value == selected;
    final text = item.count != null
        ? '${item.label} (${item.count})'
        : item.label;

    return ChoiceChip(
      label: Text(text),
      selected: isSelected,
      showCheckmark: false,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      backgroundColor: AppColors.ofCard(context),
      selectedColor: AppColors.burgundy,
      side: BorderSide(
        color: isSelected ? AppColors.burgundy : AppColors.ofBorder(context),
        width: 1.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.r12),
      ),
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: 12,
        color: isSelected ? Colors.white : AppColors.ofInk(context),
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
      ),
      onSelected: (_) => onSelected(item.value),
    );
  }
}

/// Full-width segmented filter control with equal-width segments that never
/// scroll horizontally, showing optional small counts under each label.
class AppSegmentedFilter<T> extends StatelessWidget {
  const AppSegmentedFilter({
    required this.items,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final List<AppFilterChipItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          color: AppColors.ofCard(context),
          borderRadius: BorderRadius.circular(AppRadius.r16),
          border: Border.all(color: AppColors.ofBorder(context), width: 1.5),
          boxShadow: AppShadows.softCard,
        ),
        child: Row(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.xs),
              Expanded(child: _buildSegment(context, theme, items[i])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSegment(
    BuildContext context,
    ThemeData theme,
    AppFilterChipItem<T> item,
  ) {
    final isSelected = item.value == selected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onSelected(item.value),
        borderRadius: BorderRadius.circular(AppRadius.r12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.burgundy : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.r12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isSelected ? Colors.white : AppColors.ofInk(context),
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              if (item.count != null) ...[
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${item.count}',
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 12,
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.9)
                          : AppColors.ofMuted(context),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Fixed-column grid filter (e.g. 3 columns x 2 rows) so all categories are
/// visible at once with no horizontal scrolling and no overflow on 360px screens.
class AppGridFilter<T> extends StatelessWidget {
  const AppGridFilter({
    required this.items,
    required this.selected,
    required this.onSelected,
    this.columns = 3,
    this.padding = EdgeInsets.zero,
    this.spacing = AppSpacing.sm,
    super.key,
  });

  final List<AppFilterChipItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final int columns;
  final EdgeInsetsGeometry padding;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <List<AppFilterChipItem<T>>>[];
    for (int i = 0; i < items.length; i += columns) {
      rows.add(
        items.sublist(
          i,
          (i + columns) > items.length ? items.length : i + columns,
        ),
      );
    }

    return Padding(
      padding: padding,
      child: Column(
        children: [
          for (int r = 0; r < rows.length; r++) ...[
            if (r > 0) SizedBox(height: spacing),
            Row(
              children: [
                for (int c = 0; c < columns; c++) ...[
                  if (c > 0) SizedBox(width: spacing),
                  Expanded(
                    child: c < rows[r].length
                        ? _buildCell(context, theme, rows[r][c])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    ThemeData theme,
    AppFilterChipItem<T> item,
  ) {
    final isSelected = item.value == selected;
    final text = item.count != null
        ? '${item.label} (${item.count})'
        : item.label;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onSelected(item.value),
        borderRadius: BorderRadius.circular(AppRadius.r12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.burgundy : AppColors.ofCard(context),
            borderRadius: BorderRadius.circular(AppRadius.r12),
            border: Border.all(
              color: isSelected ? AppColors.burgundy : AppColors.ofBorder(context),
              width: 1.5,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: 12,
                color: isSelected ? Colors.white : AppColors.ofInk(context),
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
