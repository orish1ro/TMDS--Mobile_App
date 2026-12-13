import 'package:tmds_app/core/utils/currency_format.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_action_sheet.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_dropdown_field.dart';
import '../../widgets/app_filter_chips.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/form_helpers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';
import '../../widgets/tmds_search_bar.dart';

class AddServiceScreen extends StatefulWidget {
  const AddServiceScreen({super.key});

  @override
  State<AddServiceScreen> createState() => _AddServiceScreenState();
}

class _AddServiceScreenState extends State<AddServiceScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategoryFilter = 'All';

  static const List<String> _categories = [
    'Car Detailer',
    'Master Detailer',
    'Car Painter',
    'Technician',
    'Other',
  ];

  static ({Color bg, Color fg}) _getCategoryTint(
    String category, {
    bool isDark = false,
  }) {
    switch (category) {
      case 'Car Detailer':
        return isDark
            ? (bg: AppColors.darkSoftBurgundy, fg: AppColors.darkMaroonAccent)
            : (bg: AppColors.softBurgundy, fg: AppColors.burgundy);
      case 'Master Detailer':
        return isDark
            ? (bg: AppColors.darkInfoBg, fg: AppColors.darkInfoText)
            : (bg: AppColors.infoBg, fg: AppColors.infoText);
      case 'Car Painter':
        return isDark
            ? (bg: AppColors.darkSuccessBg, fg: AppColors.darkSuccessText)
            : (bg: AppColors.successBg, fg: AppColors.successText);
      case 'Technician':
        return isDark
            ? (bg: AppColors.darkWarningBg, fg: AppColors.darkWarningText)
            : (bg: AppColors.warningBg, fg: AppColors.warningStrongText);
      default:
        return isDark
            ? (bg: AppColors.darkField, fg: AppColors.darkMuted)
            : (bg: AppColors.neutralBg, fg: AppColors.mutedWarm);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final canEditServices = AppData.instance.canEdit(AppModuleKey.services);
        return Scaffold(
          backgroundColor: AppColors.ofBackground(context),
          floatingActionButton: canEditServices
              ? FloatingActionButton.extended(
                  onPressed: () => _showServiceDialog(context),
                  backgroundColor: AppColors.burgundy,
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: Text(
                    'Add service',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                )
              : null,
          body: Builder(
            builder: (context) {
              final allServices = AppData.instance.masterServices;
          final query = _searchController.text.trim().toLowerCase();

          final filteredServices = allServices.where((service) {
            final matchesQuery = query.isEmpty ||
                service.name.toLowerCase().contains(query) ||
                service.category.toLowerCase().contains(query) ||
                service.description.toLowerCase().contains(query);

            if (!matchesQuery) return false;

            if (_selectedCategoryFilter == 'Inactive') {
              return !service.active;
            }
            if (!service.active) return false;
            if (_selectedCategoryFilter == 'All') return true;
            if (_selectedCategoryFilter == 'Other') {
              return !_categories.sublist(0, 4).contains(service.category);
            }
            return service.category == _selectedCategoryFilter;
          }).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TmdsHeader(
                title: 'Services',
                showBack: !isWide && Navigator.canPop(context),
                bottomOverlapSpace: 26,
                trailing: !canEditServices
                    ? const StatusBadge('View only')
                    : null,
              ),
              Expanded(
                child: PageContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Transform.translate(
                        offset: const Offset(0, -24),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.pagePad,
                          ),
                          child: TmdsSearchBar(
                            controller: _searchController,
                            hintText: 'Search service name or category...',
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ),

                      // Category Filter Grid (3 columns x 2 rows)
                      AppGridFilter<String>(
                        columns: 3,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.pagePad,
                        ),
                        selected: _selectedCategoryFilter,
                        onSelected: (cat) =>
                            setState(() => _selectedCategoryFilter = cat),
                        items: ['All', ..._categories, 'Inactive']
                            .map((cat) =>
                                AppFilterChipItem(value: cat, label: cat))
                            .toList(),
                      ),
                      const SizedBox(height: AppSpacing.sm),

                      // Service List
                      Expanded(
                        child: AppData.instance.loadError != null &&
                                allServices.isEmpty
                            ? EmptyState(
                                icon: Icons.cloud_off_outlined,
                                title: 'Could not load services',
                                hint: AppData.instance.loadError!,
                                action: FilledButton.icon(
                                  onPressed: () => AppData.instance
                                      .initializeFromSupabase(),
                                  icon: const Icon(Icons.refresh, size: 18),
                                  label: const Text('Retry'),
                                ),
                              )
                            : filteredServices.isEmpty
                            ? EmptyState(
                                icon: Icons.miscellaneous_services_outlined,
                                title: query.isEmpty
                                    ? 'No services found'
                                    : 'No services matching "$query"',
                                hint:
                                    'Add a service to your master catalog to use it in bookings.',
                                action: canEditServices
                                    ? FilledButton.icon(
                                        onPressed: () =>
                                            _showServiceDialog(context),
                                        icon: const Icon(Icons.add, size: 18),
                                        label: const Text('Add service'),
                                      )
                                    : null,
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.pagePad,
                                  AppSpacing.sm,
                                  AppSpacing.pagePad,
                                  104,
                                ),
                                itemCount: filteredServices.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: AppSpacing.md),
                        itemBuilder: (context, index) {
                          final service = filteredServices[index];
                          final tint = _getCategoryTint(
                            service.category,
                            isDark: AppColors.isDark(context),
                          );
                          return _ServiceCard(
                            service: service,
                            categoryBg: tint.bg,
                            categoryFg: tint.fg,
                            onTap: canEditServices
                                ? () => _showServiceDialog(
                                    context,
                                    service: service,
                                  )
                                : null,
                            onToggleActive: canEditServices
                                ? () => _confirmToggleActive(context, service)
                                : null,
                          );
                        },
                      ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
      },
    );
  }

  void _showServiceDialog(BuildContext context, {MasterService? service}) {
    final isEditing = service != null;
    final nameController = TextEditingController(text: service?.name ?? '');
    final priceController = TextEditingController(
      text: service != null ? service.defaultPrice.toCurrency() : '',
    );
    final descController = TextEditingController(
      text: service?.description ?? '',
    );

    // If editing a service whose category is not in standard list, set to 'Other'
    String? selectedCategory;
    final customCategoryController = TextEditingController();
    final nameFocus = FocusNode();
    final priceFocus = FocusNode();
    final customCategoryFocus = FocusNode();
    final descFocus = FocusNode();
    bool isSaving = false;

    if (service != null) {
      if (_categories.sublist(0, 4).contains(service.category)) {
        selectedCategory = service.category;
      } else {
        selectedCategory = 'Other';
        customCategoryController.text = service.category;
      }
    }

    String resolvedCategory() {
      if (selectedCategory == 'Other') {
        return AppValidators.collapseSpaces(customCategoryController.text);
      }
      return selectedCategory ?? '';
    }

    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.ofCard(ctx),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.r28),
              ),
              title: Row(
                children: [
                  Icon(
                    isEditing ? Icons.edit_outlined : Icons.add_circle_outline,
                    color: AppColors.ofMaroonAccent(ctx),
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      isEditing ? 'Edit service' : 'Add new service',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Form(
                  key: formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const FormRequiredLegend(),
                      // Service Name
                      Text(
                        'Service Name *',
                        style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkWarm,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: nameController,
                        focusNode: nameFocus,
                        decoration: _inputDecoration('e.g. Ceramic Tint, Interior Shampoo'),
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        maxLength: 80,
                        buildCounter: AppFormHelpers.buildCounterNearLimit,
                        validator: (v) =>
                            AppValidators.uniqueMasterServiceName(
                              v,
                              resolvedCategory(),
                              AppData.instance.masterServices.map(
                                (ms) => (
                                  id: ms.id,
                                  name: ms.name,
                                  category: ms.category,
                                ),
                              ),
                              excludeId: service?.id,
                            ),
                      ),
                      const SizedBox(height: 14),

                      // Default Price
                      Text(
                        'Default Price (₱) *',
                        style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkWarm,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: priceController,
                        focusNode: priceFocus,
                        decoration: _inputDecoration('0.00', prefixText: '₱ '),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        inputFormatters: AppFormatters.decimalMoney(),
                        validator: (v) =>
                            AppValidators.moneyAmount(v, label: 'Price'),
                      ),
                      const SizedBox(height: 14),

                      // Category
                      Text(
                        'Category *',
                        style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkWarm,
                        ),
                      ),
                      const SizedBox(height: 6),
                      AppDropdownField<String>(
                        value: selectedCategory,
                        hint: 'Select category',
                        prefixIcon: Icons.category_outlined,
                        sheetTitle: 'Category',
                        items: _categories
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedCategory = v);
                          }
                        },
                        validator: (v) => AppValidators.requiredSelection(
                          v,
                          message: 'Select a category',
                        ),
                      ),

                      // Box where user can type custom category when "Other" is clicked
                      if (selectedCategory == 'Other') ...[
                        const SizedBox(height: 12),
                        Text(
                          'Specify Other Category *',
                          style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.burgundy,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: customCategoryController,
                          focusNode: customCategoryFocus,
                          autofocus: true,
                          decoration: _inputDecoration('Enter custom category name (e.g. Tinting)'),
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          maxLength: 60,
                          buildCounter: AppFormHelpers.buildCounterNearLimit,
                          validator: (v) {
                            if (selectedCategory == 'Other') {
                              return AppValidators.catalogName(
                                v,
                                label: 'Category name',
                              );
                            }
                            return null;
                          },
                        ),
                      ],

                      const SizedBox(height: 14),

                      // Description
                      Text(
                        'Description (Optional)',
                        style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkWarm,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: descController,
                        focusNode: descFocus,
                        decoration: _inputDecoration('Scope of work, warranty, details...'),
                        maxLines: 3,
                        maxLength: 200,
                        buildCounter: AppFormHelpers.buildCounterNearLimit,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        validator: (v) => AppValidators.optionalText(
                          v,
                          maxLength: 200,
                          label: 'Description',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          try {
                            final valid =
                                AppFormHelpers.validateAndFocusFirstInvalid(
                                  formKey,
                                  [
                                    (
                                      node: nameFocus,
                                      isInvalid: () =>
                                          AppValidators.uniqueMasterServiceName(
                                            nameController.text,
                                            resolvedCategory(),
                                            AppData.instance.masterServices.map(
                                              (ms) => (
                                                id: ms.id,
                                                name: ms.name,
                                                category: ms.category,
                                              ),
                                            ),
                                            excludeId: service?.id,
                                          ) !=
                                          null,
                                    ),
                                    (
                                      node: priceFocus,
                                      isInvalid: () =>
                                          AppValidators.moneyAmount(
                                            priceController.text,
                                            label: 'Price',
                                          ) !=
                                          null,
                                    ),
                                    if (selectedCategory == 'Other')
                                      (
                                        node: customCategoryFocus,
                                        isInvalid: () =>
                                            AppValidators.catalogName(
                                              customCategoryController.text,
                                              label: 'Category name',
                                            ) !=
                                            null,
                                      ),
                                    (
                                      node: descFocus,
                                      isInvalid: () =>
                                          AppValidators.optionalText(
                                            descController.text,
                                            maxLength: 200,
                                            label: 'Description',
                                          ) !=
                                          null,
                                    ),
                                  ],
                                );
                            if (!valid) return;

                            setDialogState(() => isSaving = true);

                            final price = double.parse(
                              priceController.text.trim().replaceAll(',', ''),
                            );

                            final finalCategory = (selectedCategory == 'Other' &&
                                    customCategoryController.text
                                        .trim()
                                        .isNotEmpty)
                                ? AppValidators.collapseSpaces(
                                    customCategoryController.text,
                                  )
                                : (selectedCategory ?? '');

                            final newService = MasterService(
                              id: service?.id ??
                                  'ms_${DateTime.now().millisecondsSinceEpoch}',
                              name: AppValidators.collapseSpaces(
                                nameController.text,
                              ),
                              defaultPrice: price,
                              category: finalCategory,
                              description: descController.text.trim(),
                            );

                            final err = isEditing
                                ? await AppData.instance.updateMasterService(
                                    newService,
                                  )
                                : await AppData.instance.addMasterService(
                                    newService,
                                  );

                            if (!ctx.mounted) return;
                            if (err != null) {
                              setDialogState(() => isSaving = false);
                              AppSnackbar.showError(ctx, err);
                              return;
                            }

                            AppSnackbar.showSuccess(
                              context,
                              'Service "${newService.name}" saved.',
                            );

                            Navigator.of(ctx).pop();
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            AppSnackbar.showError(
                              context,
                              'Error saving service: ${e.toString()}',
                            );
                          }
                        },
                  child: Text(isEditing ? 'Save changes' : 'Add service'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _confirmToggleActive(
    BuildContext context,
    MasterService service,
  ) async {
    final willActivate = !service.active;
    final confirmed = await showConfirmDialog(
      context: context,
      title: willActivate ? 'Reactivate service?' : 'Deactivate service?',
      message: willActivate
          ? 'Make "${service.name}" available in the booking service picker again?'
          : 'Hide "${service.name}" from new bookings? Existing bookings are not affected.',
      confirmLabel: willActivate ? 'Reactivate' : 'Deactivate',
      icon: willActivate
          ? Icons.check_circle_outline
          : Icons.visibility_off_outlined,
      isDanger: !willActivate,
    );
    if (!confirmed || !context.mounted) return;

    try {
      final err = await AppData.instance.setMasterServiceActive(
        service,
        willActivate,
      );
      if (!context.mounted) return;
      if (err != null) {
        AppSnackbar.showError(context, err);
        return;
      }
      AppSnackbar.showSuccess(
        context,
        willActivate
            ? '${service.name} reactivated.'
            : '${service.name} deactivated.',
      );
    } catch (e) {
      AppSnackbar.showError(
        context,
        'Error updating service: ${e.toString()}',
      );
    }
  }

  InputDecoration _inputDecoration(String hint, {String? prefixText}) {
    return InputDecoration(
      hintText: hint,
      prefixText: prefixText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.r16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.r16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.r16),
        borderSide: const BorderSide(color: AppColors.burgundy, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.service,
    required this.categoryBg,
    required this.categoryFg,
    required this.onTap,
    required this.onToggleActive,
  });

  final MasterService service;
  final Color categoryBg;
  final Color categoryFg;
  final VoidCallback? onTap;
  final VoidCallback? onToggleActive;

  IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('master')) return Icons.workspace_premium_outlined;
    if (lower.contains('paint')) return Icons.format_paint_outlined;
    if (lower.contains('tech')) return Icons.build_outlined;
    if (lower.contains('detail')) return Icons.auto_awesome_outlined;
    return Icons.local_car_wash_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      onTap: onTap,
      child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: categoryBg,
                borderRadius: BorderRadius.circular(AppRadius.r12),
              ),
              child: Icon(
                _categoryIcon(service.category),
                color: categoryFg,
                size: 24,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            // Service info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    service.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (service.description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      service.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: categoryBg,
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                        ),
                        child: Text(
                          service.category,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: categoryFg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!service.active) const StatusBadge('Inactive'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            MoneyText(
              service.defaultPrice,
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.ofMaroonAccent(context),
                fontWeight: FontWeight.w700,
              ),
            ),

            // Overflow menu with >=48dp tap area (only when user can edit/deactivate)
            if (onTap != null || onToggleActive != null)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: IconButton(
                  tooltip: 'Service options',
                  icon: Icon(
                    Icons.more_vert,
                    color: AppColors.ofMuted(context),
                    size: 22,
                  ),
                  onPressed: () => showAppActionSheet(
                    context: context,
                    title: service.name,
                    subtitle: service.active
                        ? service.category
                        : '${service.category} • Inactive',
                    headerIcon: _categoryIcon(service.category),
                    actions: [
                      if (onTap != null)
                        AppSheetAction(
                          icon: Icons.edit_outlined,
                          label: 'Edit service',
                          description: 'Change name, price, or category',
                          onTap: onTap!,
                        ),
                      if (onToggleActive != null)
                        AppSheetAction(
                          icon: service.active
                              ? Icons.visibility_off_outlined
                              : Icons.check_circle_outline,
                          label: service.active
                              ? 'Deactivate service'
                              : 'Reactivate service',
                          description: service.active
                              ? 'Hide from new bookings'
                              : 'Show in booking picker again',
                          isDanger: service.active,
                          onTap: onToggleActive!,
                        ),
                    ],
                  ),
                ),
              )
            else
              const SizedBox(width: 8),
          ],
        ),
    );
  }
}

