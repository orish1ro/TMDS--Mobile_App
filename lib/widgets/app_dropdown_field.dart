import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'app_dialogs.dart';
import 'app_search_bar.dart';

/// A modern, touch-friendly dropdown field that opens a bottom sheet picker
/// with optional search (when > 8 items), 56 dp rows, and a check mark on
/// the selected item.
class AppDropdownField<T> extends FormField<T> {
  AppDropdownField({
    required this.items,
    required ValueChanged<T?>? onChanged,
    T? value,
    super.validator,
    this.label,
    this.hint,
    this.helperText,
    this.disabledHelperText,
    this.prefixIcon,
    this.sheetTitle,
    this.showSearch,
    this.onAddOption,
    super.enabled = true,
    super.autovalidateMode,
    super.key,
  }) : _onChanged = onChanged,
       super(
         initialValue: value,
         builder: (FormFieldState<T> field) {
           final state = field as _AppDropdownFieldState<T>;
           return state._buildField(field.context);
         },
       );

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? _onChanged;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? disabledHelperText;
  final IconData? prefixIcon;
  final String? sheetTitle;
  final bool? showSearch;
  final Future<String?> Function(String value)? onAddOption;

  @override
  FormFieldState<T> createState() => _AppDropdownFieldState<T>();
}

class _AppDropdownFieldState<T> extends FormFieldState<T> {
  @override
  AppDropdownField<T> get widget => super.widget as AppDropdownField<T>;

  @override
  void didUpdateWidget(covariant AppDropdownField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      setValue(widget.initialValue);
    }
  }

  String _extractItemLabel(DropdownMenuItem<T> item) {
    final child = item.child;
    if (child is Text) return child.data ?? '';
    if (child is Row) {
      for (final c in child.children) {
        if (c is Text && c.data != null) return c.data!;
        if (c is Expanded && c.child is Text) {
          return (c.child as Text).data ?? '';
        }
      }
    }
    return item.value?.toString() ?? '';
  }

  String _normalizeText(String text) =>
      text.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _openPicker(BuildContext context) async {
    final searchCtrl = TextEditingController();
    final showSearch = widget.showSearch ?? widget.items.length > 8;
    final title =
        widget.sheetTitle ?? widget.label ?? widget.hint ?? 'Select option';
    var isAdding = false;
    String? addError;

    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final theme = Theme.of(ctx);
            final media = MediaQuery.of(ctx);
            final maxSheetHeight =
                (media.size.height - media.viewInsets.bottom - 72).clamp(
              220.0,
              media.size.height * 0.72,
            );
            final normalizedTyped = _normalizeText(searchCtrl.text);
            final query = normalizedTyped.toLowerCase();
            final filtered = widget.items.where((item) {
              if (query.isEmpty) return true;
              return _normalizeText(_extractItemLabel(item))
                  .toLowerCase()
                  .contains(query);
            }).toList();
            final hasExactMatch = query.isEmpty ||
                widget.items.any(
                  (item) =>
                      _normalizeText(_extractItemLabel(item)).toLowerCase() ==
                      query,
                );
            final canShowAddRow = widget.onAddOption != null &&
                normalizedTyped.isNotEmpty &&
                !hasExactMatch &&
                query != 'other' &&
                query != 'others';

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: maxSheetHeight,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title.replaceAll(' *', ''),
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close_rounded),
                        onPressed:
                            isAdding ? null : () => Navigator.pop(sheetCtx),
                      ),
                    ],
                  ),
                  if (showSearch) ...[
                    const SizedBox(height: AppSpacing.sm),
                    AppSearchBar(
                      controller: searchCtrl,
                      hintText: 'Search...',
                      showBorder: true,
                      onChanged: (_) => setSheetState(() {
                        addError = null;
                      }),
                    ),
                  ],
                  if (canShowAddRow) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.ofSoftBurgundy(ctx),
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                        border: Border.all(
                          color: AppColors.ofMaroonAccent(ctx),
                          width: 1.5,
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                          onTap: isAdding
                              ? null
                              : () async {
                                  setSheetState(() {
                                    isAdding = true;
                                    addError = null;
                                  });
                                  final err = await widget.onAddOption!(
                                    normalizedTyped,
                                  );
                                  if (!sheetCtx.mounted) return;
                                  if (err != null) {
                                    setSheetState(() {
                                      isAdding = false;
                                      addError = err;
                                    });
                                    return;
                                  }
                                  Navigator.pop(sheetCtx);
                                },
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 52),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.sm,
                              ),
                              child: Row(
                                children: [
                                  if (isAdding) ...[
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.ofMaroonAccent(ctx),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                  ],
                                  Expanded(
                                    child: Text(
                                      "+ Add '$normalizedTyped'",
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ofMaroonAccent(ctx),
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
                    if (addError != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        addError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ],
                  if (filtered.isNotEmpty || !canShowAddRow) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Flexible(
                      child: filtered.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(AppSpacing.xl),
                              child: Text(
                                'No matching options',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppColors.ofMuted(ctx),
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final item = filtered[index];
                                final isSelected = item.value == value;
                                final itemLabel = _extractItemLabel(item);
                                return Container(
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.ofSoftBurgundy(ctx)
                                        : AppColors.ofCard(ctx),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.r12,
                                    ),
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.ofMaroonAccent(ctx)
                                          : AppColors.ofBorder(ctx),
                                      width: isSelected ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.r12,
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.r12,
                                      ),
                                      onTap: isAdding
                                          ? null
                                          : () {
                                              didChange(item.value);
                                              widget._onChanged
                                                  ?.call(item.value);
                                              Navigator.pop(sheetCtx);
                                            },
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 52,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.lg,
                                            vertical: AppSpacing.sm,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  itemLabel,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                    fontWeight: isSelected
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                    color: isSelected
                                                        ? AppColors
                                                            .ofMaroonAccent(
                                                            ctx,
                                                          )
                                                        : AppColors.ofInk(ctx),
                                                  ),
                                                ),
                                              ),
                                              if (isSelected) ...[
                                                const SizedBox(
                                                  width: AppSpacing.sm,
                                                ),
                                                Icon(
                                                  Icons.check_rounded,
                                                  color:
                                                      AppColors.ofMaroonAccent(
                                                    ctx,
                                                  ),
                                                  size: 22,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
    searchCtrl.dispose();
  }

  Widget _buildField(BuildContext context) {
    final theme = Theme.of(context);
    final isEnabled = widget.enabled && widget._onChanged != null;

    DropdownMenuItem<T>? selectedItem;
    for (final item in widget.items) {
      if (item.value == value) {
        selectedItem = item;
        break;
      }
    }
    final selectedText =
        selectedItem != null ? _extractItemLabel(selectedItem) : null;
    final hasSelection = selectedText != null && selectedText.isNotEmpty;

    final effectiveHelper = !isEnabled
        ? (widget.disabledHelperText ?? widget.helperText)
        : widget.helperText;

    return InkWell(
      onTap: isEnabled ? () => _openPicker(context) : null,
      borderRadius: BorderRadius.circular(AppRadius.r12),
      child: InputDecorator(
        isEmpty: !hasSelection,
        decoration: InputDecoration(
          enabled: isEnabled,
          filled: true,
          fillColor: isEnabled
              ? AppColors.ofField(context)
              : AppColors.ofBackground(context),
          labelText: widget.label,
          helperText: effectiveHelper,
          helperMaxLines: 2,
          errorText: errorText,
          errorMaxLines: 2,
          prefixIcon: widget.prefixIcon != null
              ? Icon(
                  widget.prefixIcon,
                  color: isEnabled
                      ? AppColors.ofMuted(context)
                      : AppColors.ofMuted(context).withValues(alpha: 0.5),
                )
              : null,
          suffixIcon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: isEnabled
                ? AppColors.ofInk(context)
                : AppColors.ofMuted(context).withValues(alpha: 0.5),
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
              color: hasSelection
                  ? AppColors.ofMaroonAccent(context).withValues(alpha: 0.45)
                  : AppColors.ofBorder(context),
              width: 1.5,
            ),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.r12),
            borderSide: BorderSide(
              color: AppColors.ofBorder(context),
              width: 1.5,
            ),
          ),
        ),
        child: hasSelection
            ? Text(
                selectedText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isEnabled
                      ? AppColors.ofInk(context)
                      : AppColors.ofMuted(context),
                  fontWeight: FontWeight.w600,
                ),
              )
            : (widget.label == null
                ? Text(
                    widget.hint ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.ofMuted(context),
                    ),
                  )
                : const SizedBox.shrink()),
      ),
    );
  }
}
