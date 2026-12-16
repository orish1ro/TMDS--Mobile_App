import 'package:tmds_app/core/utils/currency_format.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/customer_booking.dart';
import '../../models/employee.dart';
import '../../models/employee_payout.dart';
import '../../models/material.dart';
import '../../models/service_item.dart';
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
import '../../widgets/progress_bar_paid.dart';
import '../../widgets/receipt_image.dart';
import '../../widgets/skeleton_card.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';
import '../../widgets/tmds_search_bar.dart';
import 'add_material_screen.dart';
import 'cancellation_history_screen.dart';
import '../customer/add_customer_screen.dart';
import '../service/receipt_screen.dart';
import '../service/service_detail_screen.dart';

enum AppModule { customers, services, employees, materials, payments, archives }

class ModuleScreen extends StatefulWidget {
  const ModuleScreen({
    required this.module,
    this.embedded = false,
    this.initialFilter,
    super.key,
  });

  final AppModule module;
  final bool embedded;
  final String? initialFilter;

  @override
  State<ModuleScreen> createState() => _ModuleScreenState();
}

class _ModuleScreenState extends State<ModuleScreen> {
  final searchController = TextEditingController();
  String _selectedFilter = 'All';
  String _paymentFilter = 'All';
  String _employeeRoleFilter = 'All roles';
  String _materialFilter = 'Active';
  String _archiveDateFilter = 'All';
  String _archiveCategoryFilter = 'Customers & Services';
  DateTimeRange? _archiveDateRange;

  @override
  void initState() {
    super.initState();
    if (widget.initialFilter != null) {
      _selectedFilter = widget.initialFilter!;
    }
  }

  String get title => switch (widget.module) {
    AppModule.customers || AppModule.services => 'Bookings',
    AppModule.employees => 'Employees',
    AppModule.materials => 'Material Records',
    AppModule.payments => 'Payments',
    AppModule.archives => 'Archives',
  };

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $hour:$minute $period';
  }

  String _formatDateShort(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  void _openAddCustomerAndService() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddCustomerScreen()),
    );
    if (result == true && mounted) {
      setState(() {});
    }
  }

  void _openServiceDetails(CustomerBooking booking) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ServiceDetailScreen(booking: booking)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _changeCustomerServiceStatus(
    CustomerBooking booking,
    String newStatus,
  ) async {
    if (newStatus == 'Archived') {
      await _archiveCustomerBooking(booking);
      return;
    }



    final error = await AppData.instance.updateBookingServiceStatusAsync(
      booking.id,
      newStatus,
    );
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.showError(context, error);
      return;
    }
    setState(() {});
    AppSnackbar.showSuccess(
      context,
      'Status updated to $newStatus for ${booking.customerName}.',
    );
  }

  Future<void> _archiveCustomerBooking(CustomerBooking booking) async {
    final blocked = AppData.instance.archiveBlockReason(booking);
    if (blocked != null) {
      AppSnackbar.showError(context, blocked);
      return;
    }

    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Archive record?',
      message:
          'Are you sure you want to archive ${booking.customerName}\'s booking? This moves it to Archives.',
      confirmLabel: 'Archive',
      icon: Icons.archive_outlined,
    );

    if (confirmed == true) {
      final err = await AppData.instance.archiveBookingAsync(booking.id);
      if (!mounted) return;
      if (err != null) {
        AppSnackbar.showError(context, err);
        return;
      }
      setState(() {});
      AppSnackbar.showInfo(
        context,
        '${booking.customerName} moved to Archives.',
      );
    }
  }

  Future<void> _editCustomerBooking(CustomerBooking booking) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AddCustomerScreen(booking: booking)),
    );
    if (result == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _confirmCancelCustomerBooking(CustomerBooking booking) async {
    if (booking.actualAmountPaid > 0) {
      final proceed = await showConfirmDialog(
        context: context,
        title: 'Booking has recorded payments',
        message:
            'This booking already has ₱${booking.actualAmountPaid.toCurrency()} in payments. Cancelling will exclude it from active revenue and counts while keeping all records. Continue?',
        confirmLabel: 'Continue',
        icon: Icons.warning_amber_rounded,
        isDanger: true,
      );
      if (!proceed || !mounted) return;
    }

    final formKey = GlobalKey<FormState>();
    final reasonCtrl = TextEditingController();
    var isSaving = false;
    var submitted = false;
    String? cancelErr;

    await showAppDialog<bool>(
      context: context,
      title: 'Cancel booking',
      icon: Icons.cancel_outlined,
      iconColor: AppColors.danger,
      barrierDismissible: false,
      content: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SizedBox(
            width: double.infinity,
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Enter a short reason for cancelling ${booking.customerName} (${booking.vehicleDisplay}). All records will be kept.',
                    style: Theme.of(dialogCtx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: reasonCtrl,
                    enabled: !isSaving,
                    maxLength: 200,
                    maxLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Cancellation reason *',
                      hintText: 'e.g. Customer rescheduled or did not arrive',
                    ),
                    validator: (v) => AppValidators.requiredText(
                      v,
                      label: 'Cancellation reason',
                      maxLength: 200,
                    ),
                  ),
                  if (isSaving) ...[
                    const SizedBox(height: AppSpacing.sm),
                    const SizedBox(
                      height: 4,
                      child: LinearProgressIndicator(),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: isSaving
                              ? null
                              : () => Navigator.pop(dialogCtx, false),
                          child: const Text(
                            'Keep booking',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.danger,
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  if (!formKey.currentState!.validate()) return;
                                  setDialogState(() => isSaving = true);
                                  try {
                                    cancelErr = await AppData.instance
                                        .cancelBooking(
                                          booking.id,
                                          reason: reasonCtrl.text.trim(),
                                        );
                                    submitted = true;
                                  } catch (e) {
                                    cancelErr = 'Could not cancel booking: $e';
                                    submitted = true;
                                  } finally {
                                    if (dialogCtx.mounted) {
                                      Navigator.pop(dialogCtx, true);
                                    }
                                  }
                                },
                          child: Text(
                            isSaving ? 'Cancelling...' : 'Cancel booking',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => reasonCtrl.dispose());
    if (!submitted || !mounted) return;

    if (cancelErr != null) {
      AppSnackbar.showError(context, cancelErr!);
      return;
    }
    setState(() {});
    final navigator = Navigator.of(context);
    AppSnackbar.showInfo(
      context,
      'Booking cancelled',
      action: SnackBarAction(
        label: 'View history',
        textColor: Colors.white,
        onPressed: () {
          navigator.push(
            MaterialPageRoute(
              builder: (_) => const CancellationHistoryScreen(),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmArchiveFromPayment(CustomerBooking booking) async {
    final blocked = AppData.instance.archiveBlockReason(booking);
    if (blocked != null) {
      AppSnackbar.showError(context, blocked);
      return;
    }

    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Archive record',
      message:
          'Are you sure you want to archive this record for ${booking.customerName} (${booking.vehicleDisplay})? This will move it to the Archives section.',
      confirmLabel: 'Archive',
      icon: Icons.archive_outlined,
    );

    if (confirmed == true) {
      final err = await AppData.instance.archiveBookingAsync(booking.id);
      if (!mounted) return;
      if (err != null) {
        AppSnackbar.showError(context, err);
        return;
      }
      setState(() {});
      AppSnackbar.showInfo(
        context,
        '${booking.customerName} moved to Archives.',
      );
    }
  }

  Future<void> _confirmRestoreBooking(CustomerBooking booking) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Restore record?',
      message:
          'Are you sure you want to restore ${booking.customerName}\'s booking back to active records?',
      confirmLabel: 'Restore',
      icon: Icons.unarchive_outlined,
    );

    if (confirmed == true) {
      final err = await AppData.instance.unarchiveBooking(booking.id);
      if (!mounted) return;
      if (err != null) {
        AppSnackbar.showError(context, err);
        return;
      }
      setState(() {});
      AppSnackbar.showSuccess(
        context,
        '${booking.customerName} restored to active list.',
      );
    }
  }

  void _viewMaterialDetail(MaterialItem mat) {
    final theme = Theme.of(context);
    showAppDialog<void>(
      context: context,
      title: mat.name,
      icon: Icons.inventory_2,
      content: (ctx) {
        final dialogWidth = (MediaQuery.sizeOf(ctx).width - 96).clamp(
          220.0,
          440.0,
        );
        return SizedBox(
          width: dialogWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (mat.receiptPath != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  child: GestureDetector(
                    onTap: () => _viewPhoto(mat.receiptPath!),
                    child: Container(
                      height: 180,
                      width: dialogWidth,
                      decoration: BoxDecoration(
                        color: AppColors.ofBackground(ctx),
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                        border: Border.all(color: AppColors.ofBorder(ctx)),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ReceiptImage(
                            path: mat.receiptPath!,
                            width: dialogWidth,
                            height: 180,
                            fit: BoxFit.contain,
                          ),
                          Positioned(
                            right: AppSpacing.sm,
                            bottom: AppSpacing.sm,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.inkWarm.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.r12,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.zoom_in,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Text(
                                    'Tap to zoom',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.ofBackground(ctx),
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  border: Border.all(color: AppColors.ofBorder(ctx)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Text('Total items', style: theme.textTheme.labelSmall),
                          const SizedBox(height: 2),
                          Text(
                            '${mat.items.isNotEmpty ? mat.items.length : mat.quantity}',
                            style: theme.textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'Overall expense',
                            style: theme.textTheme.labelSmall,
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: MoneyText(
                              mat.totalExpense,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.ofMaroonAccent(ctx),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (mat.items.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Products breakdown',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                for (final it in mat.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            it.name,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.ofInk(ctx),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '× ${it.quantity}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ofMuted(ctx),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        );
      },
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        FilledButton.tonalIcon(
          onPressed: () {
            Navigator.pop(context);
            _editMaterial(mat);
          },
          icon: const Icon(Icons.edit, size: 16),
          label: const Text('Edit'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmVoidMaterial(AppData data, MaterialItem mat) async {
    final formKey = GlobalKey<FormState>();
    final reasonCtrl = TextEditingController();
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: 'Void material record?',
      icon: Icons.block_outlined,
      iconColor: AppColors.danger,
      content: (ctx) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SizedBox(
          width: double.infinity,
          child: Form(
            key: formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Voiding "${mat.name}" excludes it from expense totals while keeping the record for audit.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: reasonCtrl,
                  maxLength: 200,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Void reason *',
                    hintText: 'e.g. Duplicate entry or wrong amount',
                  ),
                  validator: (v) => AppValidators.requiredText(
                    v,
                    label: 'Void reason',
                    maxLength: 200,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            minimumSize: const Size(0, 48),
          ),
          onPressed: () {
            if (!formKey.currentState!.validate()) return;
            Navigator.pop(context, true);
          },
          child: const Text('Void record'),
        ),
      ],
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final err = await data.voidMaterial(mat, reason: reason);
    if (!mounted) return;
    if (err != null) {
      AppSnackbar.showError(context, err);
      return;
    }
    setState(() {});
    AppSnackbar.showInfo(context, '"${mat.name}" voided.');
  }

  void _openAddGenericRecord() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => widget.module == AppModule.materials
            ? const AddMaterialScreen()
            : _AddGenericRecordScreen(module: widget.module),
      ),
    );
    if (result == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _showCardActionsSheet({
    required String title,
    String? subtitle,
    required IconData headerIcon,
    required List<AppSheetAction> actions,
  }) => showAppActionSheet(
    context: context,
    title: title,
    subtitle: subtitle,
    headerIcon: headerIcon,
    actions: actions,
  );

  Widget _moreCardButton(VoidCallback onPressed) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.more_horiz_rounded, size: 20),
      label: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('More', maxLines: 1),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.inkWarm,
        side: const BorderSide(color: AppColors.border),
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      ),
    );
  }

  // Quick bottom sheet to record installment payment on vehicle
  void _openRecordPaymentDialog(CustomerBooking booking) {
    final formKey = GlobalKey<FormState>();
    final amountFocus = FocusNode();
    final noteFocus = FocusNode();
    final amountController = TextEditingController(
      text: booking.balance.toCurrency(),
    );
    String method = 'Cash';
    final noteController = TextEditingController();
    bool isSaving = false;

    showAppBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final theme = Theme.of(context);
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Form(
              key: formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Record payment',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Text(
                  '${booking.customerName} • ${booking.vehicleDisplay}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'BALANCE REMAINING',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                MoneyText(
                  booking.balance,
                  style: theme.textTheme.displayMedium?.copyWith(
                    color: AppColors.burgundy,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const FormRequiredLegend(),
                TextFormField(
                  controller: amountController,
                  focusNode: amountFocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  inputFormatters: AppFormatters.decimalMoney(),
                  decoration: const InputDecoration(
                    labelText: 'Amount (₱) *',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                  validator: (v) => AppValidators.moneyAmount(
                    v,
                    label: 'Payment amount',
                    maxAllowed: booking.balance,
                    maxErrorMessage:
                        'Payment cannot exceed the remaining balance.',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setModalState(
                          () => amountController.text =
                              (booking.balance / 2).toCurrency(),
                        ),
                        child: const Text('Half'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => setModalState(
                          () => amountController.text =
                              booking.balance.toCurrency(),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.softBurgundy,
                          foregroundColor: AppColors.burgundyDark,
                        ),
                        child: const Text('Full balance'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppDropdownField<String>(
                  value: method,
                  label: 'Payment method *',
                  prefixIcon: Icons.payments_outlined,
                  items: ['Cash', 'GCash', 'Maya', 'Bank Transfer']
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => method = val);
                  },
                  validator: (v) => AppValidators.requiredSelection(
                    v,
                    message: 'Select a payment method',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: noteController,
                  focusNode: noteFocus,
                  maxLength: 200,
                  buildCounter: AppFormHelpers.buildCounterNearLimit,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Note / Remarks (Optional)',
                    hintText: 'e.g. Partial downpayment',
                  ),
                  validator: (v) => AppValidators.optionalText(
                    v,
                    maxLength: 200,
                    label: 'Note',
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final valid =
                              AppFormHelpers.validateAndFocusFirstInvalid(
                                formKey,
                                [
                                  (
                                    node: amountFocus,
                                    isInvalid: () =>
                                        AppValidators.moneyAmount(
                                          amountController.text,
                                          label: 'Payment amount',
                                          maxAllowed: booking.balance,
                                        ) !=
                                        null,
                                  ),
                                  (
                                    node: noteFocus,
                                    isInvalid: () =>
                                        AppValidators.optionalText(
                                          noteController.text,
                                          maxLength: 200,
                                          label: 'Note',
                                        ) !=
                                        null,
                                  ),
                                ],
                              );
                          if (!valid) return;
                          setModalState(() => isSaving = true);
                          final pay =
                              double.tryParse(
                                amountController.text
                                    .trim()
                                    .replaceAll(',', ''),
                              ) ??
                              0.0;
                          if (pay > 0) {
                            final err = await AppData.instance
                                .recordAdditionalPaymentAsync(
                              bookingId: booking.id,
                              paymentAmount: pay,
                              method: method,
                              note: noteController.text.trim(),
                            );
                            if (!ctx.mounted) return;
                            if (err != null) {
                              setModalState(() => isSaving = false);
                              AppSnackbar.showError(ctx, err);
                              return;
                            }
                            Navigator.pop(ctx);
                            setState(() {});
                            AppSnackbar.showSuccess(
                              context,
                              '₱${pay.toCurrency()} payment recorded for ${booking.customerName}. Remaining balance: ₱${booking.balance.toCurrency()}',
                            );
                          } else {
                            setModalState(() => isSaving = false);
                          }
                        },
                  child: const Text('Confirm payment'),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Payment cannot exceed the remaining balance.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  void _viewPhoto(String path) {
    showAppDialog<void>(
      context: context,
      title: 'Receipt photo',
      icon: Icons.receipt_long_outlined,
      content: (ctx) {
        final size = MediaQuery.sizeOf(ctx);
        final w = (size.width - 96).clamp(220.0, 440.0);
        final h = (size.height * 0.55).clamp(220.0, 440.0);
        return SizedBox(
          width: w,
          height: h,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.r16),
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: ReceiptImage(
                path: path,
                width: w,
                height: h,
                fit: BoxFit.contain,
              ),
            ),
          ),
        );
      },
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  bool _canEditCurrentModule(AppData data) => switch (widget.module) {
    AppModule.customers ||
    AppModule.services => data.canEdit(AppModuleKey.bookings),
    AppModule.payments => data.canEdit(AppModuleKey.payments),
    AppModule.archives => data.canEdit(AppModuleKey.archives),
    AppModule.employees => data.canEdit(AppModuleKey.employees),
    AppModule.materials => data.canEdit(AppModuleKey.materials),
  };

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final body = PageContainer(child: _buildBody());

    if (widget.embedded) {
      return body;
    }

    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final canEdit = _canEditCurrentModule(AppData.instance);
        final usesTmdsHeader =
            widget.module == AppModule.customers ||
            widget.module == AppModule.services ||
            widget.module == AppModule.payments ||
            widget.module == AppModule.archives;
        return Scaffold(
          backgroundColor: AppColors.ofBackground(context),
          appBar: usesTmdsHeader
              ? null
              : AppBar(
            automaticallyImplyLeading: false,
            leading: (!isWide && Navigator.canPop(context))
                ? IconButton(
                    icon: Icon(
                      Icons.arrow_back,
                      color: AppColors.ofInk(context),
                    ),
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                  )
                : null,
            title: Text(
              title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            actions: [
              if (!canEdit)
                const Padding(
                  padding: EdgeInsets.only(right: AppSpacing.md),
                  child: StatusBadge('View only'),
                ),
              if (canEdit &&
                  (widget.module == AppModule.customers ||
                      widget.module == AppModule.services))
                IconButton(
                  tooltip: 'Add Customer & Service',
                  icon: const Icon(Icons.person_add_alt_1),
                  onPressed: _openAddCustomerAndService,
                ),
            ],
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.endFloat,
          floatingActionButton:
              canEdit &&
                  (widget.module == AppModule.employees ||
                      widget.module == AppModule.materials)
              ? FloatingActionButton.extended(
                  onPressed: _openAddGenericRecord,
                  icon: const Icon(Icons.add),
                  label: Text(switch (widget.module) {
                    AppModule.employees => 'Add employee',
                    AppModule.materials => 'Add material',
                    _ => 'Add',
                  }),
                )
              : null,
          body: body,
        );
      },
    );
  }

  Widget _buildBody() {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final data = AppData.instance;
        if (data.isLoading) {
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.pagePad),
            children: const [
              SkeletonCard(height: 110, lines: 2),
              SizedBox(height: AppSpacing.sm),
              SkeletonCard(height: 140, lines: 3),
              SizedBox(height: AppSpacing.sm),
              SkeletonCard(height: 140, lines: 3),
            ],
          );
        }
        if (data.loadError != null &&
            ((widget.module == AppModule.customers && data.bookings.isEmpty) ||
                (widget.module == AppModule.services &&
                    data.bookings.isEmpty) ||
                (widget.module == AppModule.payments &&
                    data.bookings.isEmpty) ||
                (widget.module == AppModule.archives &&
                    data.archivedBookings.isEmpty &&
                    data.employeePayouts.isEmpty) ||
                (widget.module == AppModule.employees &&
                    data.employees.isEmpty) ||
                (widget.module == AppModule.materials &&
                    data.materials.isEmpty))) {
          return EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load data',
            hint: data.loadError!,
            action: FilledButton.icon(
              onPressed: () => AppData.instance.initializeFromSupabase(),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
          );
        }
        final Widget content;
        if (widget.module == AppModule.customers ||
            widget.module == AppModule.services) {
          content = _buildCustomersAndServicesView(data);
        } else if (widget.module == AppModule.employees) {
          content = _buildEmployeesView(data);
        } else if (widget.module == AppModule.materials) {
          content = _buildMaterialsView(data);
        } else if (widget.module == AppModule.archives) {
          content = _buildArchivesView(data);
        } else {
          content = _buildPaymentsView(data);
        }

        if (widget.embedded && !_canEditCurrentModule(data)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pagePad,
                  AppSpacing.sm,
                  AppSpacing.pagePad,
                  0,
                ),
                child: Row(
                  children: [
                    const StatusBadge('View only'),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'You have read-only access to $title.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: content),
            ],
          );
        }

        return content;
      },
    );
  }

  // --- 1. CUSTOMERS & SERVICES VIEW ---
  Widget _buildCustomersAndServicesView(AppData data) {
    final query = searchController.text.trim().toLowerCase();
    final sourceList = data.activeBookings;
    final pendingCount =
        sourceList.where((b) => b.serviceStatus == 'Pending').length;
    final inProgressCount = sourceList
        .where(
          (b) =>
              b.serviceStatus == 'In Progress' ||
              b.serviceStatus == 'In-Progress' ||
              b.serviceStatus == 'Working',
        )
        .length;
    final completedCount =
        sourceList.where((b) => b.serviceStatus == 'Completed').length;
    final releasedCount =
        sourceList.where((b) => b.serviceStatus == 'Released').length;

    final items = sourceList.where((booking) {
      final matchesSearch =
          booking.customerName.toLowerCase().contains(query) ||
          booking.vehicleDisplay.toLowerCase().contains(query) ||
          _formatDateShort(booking.bookingDate).toLowerCase().contains(query) ||
          booking.services.any(
            (service) => service.name.toLowerCase().contains(query),
          );

      final matchesFilter = switch (_selectedFilter) {
        'All' => true,
        'Pending' => booking.serviceStatus == 'Pending',
        'In Progress' ||
        'In-Progress' =>
          booking.serviceStatus == 'In Progress' ||
          booking.serviceStatus == 'In-Progress' ||
          booking.serviceStatus == 'Working',
        'Completed' => booking.serviceStatus == 'Completed',
        'Released' => booking.serviceStatus == 'Released',
        _ => true,
      };

      return matchesSearch && matchesFilter;
    }).toList();

    final theme = Theme.of(context);

    final canEditBookings = data.canEdit(AppModuleKey.bookings);

    return Column(
      children: [
        TmdsHeader(
          title: 'Bookings',
          showBack: !widget.embedded,
          bottomOverlapSpace: 26,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!canEditBookings) const StatusBadge('View only'),
              if (canEditBookings && !widget.embedded)
                Tooltip(
                  message: 'Add booking',
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _openAddCustomerAndService,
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
                          Icons.person_add_alt_1,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
            child: TmdsSearchBar(
              controller: searchController,
              hintText: 'Search customer, vehicle, service',
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        AppSegmentedFilter<String>(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
          selected: _selectedFilter,
          onSelected: (val) => setState(() => _selectedFilter = val),
          items: [
            AppFilterChipItem(
              value: 'All',
              label: 'All',
              count: sourceList.length,
            ),
            AppFilterChipItem(
              value: 'Pending',
              label: 'Pending',
              count: pendingCount,
            ),
            AppFilterChipItem(
              value: 'In Progress',
              label: 'Working',
              count: inProgressCount,
            ),
            AppFilterChipItem(
              value: 'Completed',
              label: 'Done',
              count: completedCount,
            ),
            AppFilterChipItem(
              value: 'Released',
              label: 'Released',
              count: releasedCount,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: items.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.pagePad),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const EmptyState(
                        icon: Icons.directions_car_outlined,
                        title: 'No bookings found',
                        hint:
                            'Try a different search or filter, or tap + to add a booking.',
                      ),
                      if (query.isNotEmpty &&
                          CancellationHistoryScreen.filterCancelled(
                            data.cancelledBookings,
                            query: query,
                            dateFilter: 'All',
                          ).isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Looking for a cancelled booking? See Cancellations.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.ofMuted(context),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const CancellationHistoryScreen(),
                            ),
                          ),
                          icon: const Icon(Icons.cancel_outlined, size: 18),
                          label: const Text('See Cancellations'),
                        ),
                      ],
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePad,
                    AppSpacing.sm,
                    AppSpacing.pagePad,
                    100,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, index) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final booking = items[index];
                    final isDark = AppColors.isDark(context);
                    final ratio = booking.totalAmount > 0
                        ? (booking.actualAmountPaid / booking.totalAmount)
                              .clamp(0.0, 1.0)
                        : 0.0;
                    final paidLabel = booking.paidPercentLabel;
                    final canEditBookings = data.canEdit(
                      AppModuleKey.bookings,
                    );
                    final showComplete =
                        canEditBookings &&
                        (booking.serviceStatus == 'Working' ||
                            booking.serviceStatus == 'In Progress' ||
                            booking.serviceStatus == 'In-Progress');
                    final showArchive =
                        canEditBookings && data.canArchiveBooking(booking);

                    return _buildUnifiedCardShell(
                      context,
                      accentColor: _statusAccentColor(
                        context,
                        booking.serviceStatus,
                      ),
                      onTap: () => _openServiceDetails(booking),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCardTopRow(
                            context,
                            customerName: booking.customerName,
                            vehicleDisplay: booking.vehicleDisplay,
                            status: booking.serviceStatus,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 14,
                                color: AppColors.ofMuted(context),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _formatDateShort(booking.bookingDate),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.ofMuted(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (booking.isCancelled &&
                              booking.cancelReason.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Cancelled: ${booking.cancelReason}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark
                                    ? AppColors.darkDangerText
                                    : AppColors.dangerText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: booking.services.map((service) {
                                    final worker =
                                        service.assignedEmployee.isNotEmpty
                                        ? service.assignedEmployee
                                        : 'Unassigned';
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.ofBackground(context),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppColors.ofBorder(context),
                                        ),
                                      ),
                                      child: Text(
                                        '${service.name} ($worker)',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: AppColors.ofInk(context),
                                            ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(width: 12),
                              MoneyText(
                                booking.totalAmount,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ofMaroonAccent(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ProgressBarPaid(
                            value: ratio,
                            height: 5,
                            fillColor: booking.balance <= 0
                                ? (isDark
                                      ? AppColors.darkSuccessText
                                      : AppColors.successText)
                                : AppColors.ofMaroonAccent(context),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                paidLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.ofMuted(context),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Paid ',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.ofMuted(context),
                                ),
                              ),
                              MoneyText(
                                booking.actualAmountPaid,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ofInk(context),
                                ),
                              ),
                              Text(
                                '  •  Bal ',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.ofMuted(context),
                                ),
                              ),
                              MoneyText(
                                booking.balance,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: booking.balance <= 0
                                      ? (isDark
                                            ? AppColors.darkSuccessText
                                            : AppColors.successText)
                                      : AppColors.ofMaroonAccent(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildCardActionRow(
                            context,
                            mainLabel: showComplete
                                ? 'Complete'
                                : (showArchive ? 'Archive' : 'View details'),
                            mainIcon: showComplete
                                ? Icons.check_circle_outline
                                : (showArchive
                                      ? Icons.archive_outlined
                                      : Icons.visibility_outlined),
                            onMainPressed: showComplete
                                ? () => _changeCustomerServiceStatus(
                                    booking,
                                    'Completed',
                                  )
                                : (showArchive
                                      ? () => _archiveCustomerBooking(booking)
                                      : () => _openServiceDetails(booking)),
                            onMorePressed: canEditBookings
                                ? () => _showCardActionsSheet(
                                    title: booking.customerName,
                                    subtitle: booking.vehicleDisplay,
                                    headerIcon: Icons.directions_car_outlined,
                                    actions: [
                                      if (showComplete || showArchive)
                                        AppSheetAction(
                                          icon: Icons.visibility_outlined,
                                          label: 'View details',
                                          description:
                                              'See status, services, and payment history',
                                          onTap: () =>
                                              _openServiceDetails(booking),
                                        ),
                                      AppSheetAction(
                                        icon: Icons.edit_outlined,
                                        label: 'Edit booking',
                                        description:
                                            'Update customer, vehicle, or services',
                                        onTap: () =>
                                            _editCustomerBooking(booking),
                                      ),
                                      if (!booking.isCancelled &&
                                          booking.serviceStatus != 'Released')
                                        AppSheetAction(
                                          icon: Icons.cancel_outlined,
                                          label: 'Cancel booking',
                                          description:
                                              'Mark cancelled with a reason; keeps all records',
                                          isDanger: true,
                                          onTap: () =>
                                              _confirmCancelCustomerBooking(
                                                booking,
                                              ),
                                        ),
                                    ],
                                  )
                                : null,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // --- 2. PAYMENTS VIEW ---
  Widget _buildPaymentsView(AppData data) {
    final filtered = data.activeBookings.where((b) {
      if (_paymentFilter == 'All') return true;
      if (_paymentFilter == 'Paid') return b.paymentStatus == 'Paid';
      if (_paymentFilter == 'Partial') return b.paymentStatus == 'Partial';
      if (_paymentFilter == 'Unpaid') return b.paymentStatus == 'Unpaid';
      return true;
    }).toList();

    final collected = filtered.fold<double>(
      0,
      (sum, b) => sum + b.actualAmountPaid,
    );
    final balanceDue = filtered.fold<double>(
      0,
      (sum, b) => sum + b.balance,
    );
    final theme = Theme.of(context);

    final canEditPayments = data.canEdit(AppModuleKey.payments);

    return Column(
      children: [
        TmdsHeader(
          title: 'Payments',
          showBack: !widget.embedded,
          bottomOverlapSpace: 26,
          trailing: !canEditPayments ? const StatusBadge('View only') : null,
        ),
        Transform.translate(
          offset: const Offset(0, -24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
            child: Row(
              children: [
                Expanded(
                  child: AppCard(
                    color: AppColors.ofCard(context),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Collected',
                          style: theme.textTheme.labelMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: MoneyText(
                            collected,
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: AppColors.ofMaroonAccent(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppCard(
                    color: AppColors.ofCard(context),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Balance due',
                          style: theme.textTheme.labelMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: MoneyText(
                            balanceDue,
                            style: theme.textTheme.displayMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        AppSegmentedFilter<String>(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
          selected: _paymentFilter,
          onSelected: (val) => setState(() => _paymentFilter = val),
          items: [
            AppFilterChipItem(
              value: 'All',
              label: 'All',
              count: data.activeBookings.length,
            ),
            AppFilterChipItem(
              value: 'Paid',
              label: 'Paid',
              count: data.activeBookings
                  .where((b) => b.paymentStatus == 'Paid')
                  .length,
            ),
            AppFilterChipItem(
              value: 'Partial',
              label: 'Partial',
              count: data.activeBookings
                  .where((b) => b.paymentStatus == 'Partial')
                  .length,
            ),
            AppFilterChipItem(
              value: 'Unpaid',
              label: 'Unpaid',
              count: data.activeBookings
                  .where((b) => b.paymentStatus == 'Unpaid')
                  .length,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.payments_outlined,
                  title: 'No payments found',
                  hint: 'No bookings match the selected payment filter.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePad,
                    AppSpacing.sm,
                    AppSpacing.pagePad,
                    100,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (_, index) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final booking = filtered[index];
                    final isPaid = booking.paymentStatus == 'Paid' ||
                        booking.balance <= 0;
                    final isDark = AppColors.isDark(context);
                    final ratio = booking.totalAmount > 0
                        ? (booking.actualAmountPaid / booking.totalAmount)
                              .clamp(0.0, 1.0)
                        : 0.0;
                    final paidLabel = booking.paidPercentLabel;
                    final canEditPayments = data.canEdit(
                      AppModuleKey.payments,
                    );
                    final showRecordPay =
                        canEditPayments && booking.balance > 0;

                    return _buildUnifiedCardShell(
                      context,
                      accentColor: _statusAccentColor(
                        context,
                        booking.paymentStatus,
                      ),
                      backgroundColor: isPaid
                          ? (isDark
                                ? AppColors.darkSuccessBg
                                : AppColors.successBg)
                          : AppColors.ofCard(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCardTopRow(
                            context,
                            customerName: booking.customerName,
                            vehicleDisplay: booking.vehicleDisplay,
                            status: booking.paymentStatus,
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isPaid
                                  ? AppColors.ofCard(
                                      context,
                                    ).withValues(alpha: isDark ? 0.55 : 0.72)
                                  : AppColors.ofBackground(context),
                              borderRadius: BorderRadius.circular(
                                AppRadius.r12,
                              ),
                              border: Border.all(
                                color: AppColors.ofBorder(
                                  context,
                                ).withValues(alpha: 0.6),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _buildPaymentStatCol(
                                    context,
                                    label: 'Paid',
                                    amount: booking.actualAmountPaid,
                                    valueColor: AppColors.ofInk(context),
                                  ),
                                ),
                                Expanded(
                                  child: _buildPaymentStatCol(
                                    context,
                                    label: 'Total',
                                    amount: booking.totalAmount,
                                    valueColor: AppColors.ofInk(context),
                                  ),
                                ),
                                Expanded(
                                  child: _buildPaymentStatCol(
                                    context,
                                    label: 'Balance',
                                    amount: booking.balance,
                                    valueColor: isPaid
                                        ? (isDark
                                              ? AppColors.darkSuccessText
                                              : AppColors.successText)
                                        : AppColors.ofMaroonAccent(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          ProgressBarPaid(
                            value: ratio,
                            height: 5,
                            fillColor: isPaid
                                ? (isDark
                                      ? AppColors.darkSuccessText
                                      : AppColors.successText)
                                : AppColors.ofMaroonAccent(context),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            paidLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.ofMuted(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildCardActionRow(
                            context,
                            mainLabel: showRecordPay
                                ? 'Record payment'
                                : 'Receipt',
                            mainIcon: showRecordPay
                                ? Icons.payments_outlined
                                : Icons.receipt_long_outlined,
                            onMainPressed: showRecordPay
                                ? () => _openRecordPaymentDialog(booking)
                                : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ReceiptScreen(booking: booking),
                                    ),
                                  ),
                            onMorePressed: canEditPayments
                                ? () => _showCardActionsSheet(
                                    title: booking.customerName,
                                    subtitle: booking.vehicleDisplay,
                                    headerIcon: Icons.payments_outlined,
                                    actions: [
                                      if (showRecordPay)
                                        AppSheetAction(
                                          icon: Icons.receipt_long_outlined,
                                          label: 'View receipt',
                                          description:
                                              'Open e-receipt and payment history',
                                          onTap: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => ReceiptScreen(
                                                booking: booking,
                                              ),
                                            ),
                                          ),
                                        ),
                                      AppSheetAction(
                                        icon: Icons.archive_outlined,
                                        label: 'Archive booking',
                                        description:
                                            'Move completed, paid booking to Archives',
                                        onTap: () =>
                                            _confirmArchiveFromPayment(booking),
                                      ),
                                    ],
                                  )
                                : null,
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Color _statusAccentColor(BuildContext context, String status) {
    final isDark = AppColors.isDark(context);
    switch (status.trim().toLowerCase()) {
      case 'pending':
        return isDark ? AppColors.darkInfoText : AppColors.info;
      case 'working':
      case 'in progress':
      case 'in-progress':
      case 'inprogress':
      case 'partial':
      case 'partially paid':
      case 'down payment paid':
      case 'balance due':
        return isDark ? AppColors.darkWarningText : AppColors.warning;
      case 'completed':
      case 'complete':
      case 'released':
      case 'paid':
      case 'fully paid':
        return isDark ? AppColors.darkSuccessText : AppColors.success;
      case 'unpaid':
      case 'cancelled':
        return AppColors.danger;
      default:
        return AppColors.ofBorder(context);
    }
  }

  Widget _buildUnifiedCardShell(
    BuildContext context, {
    required Color accentColor,
    required Widget child,
    Color? backgroundColor,
    VoidCallback? onTap,
  }) {
    final body = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(width: 4, color: accentColor),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: child,
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.ofCard(context),
        borderRadius: BorderRadius.circular(AppRadius.r16),
        border: Border.all(color: AppColors.ofBorder(context), width: 1),
        boxShadow: AppShadows.softCard,
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.r16),
                child: body,
              ),
            )
          : body,
    );
  }

  Widget _buildCardTopRow(
    BuildContext context, {
    required String customerName,
    required String vehicleDisplay,
    required String status,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.ofSoftBurgundy(context),
            borderRadius: BorderRadius.circular(AppRadius.r12),
          ),
          child: Icon(
            Icons.directions_car_outlined,
            size: 22,
            color: AppColors.ofMaroonAccent(context),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                customerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ofInk(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                vehicleDisplay,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ofMuted(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        StatusBadge(status),
      ],
    );
  }

  Widget _buildPaymentStatCol(
    BuildContext context, {
    required String label,
    required double amount,
    required Color valueColor,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.ofMuted(context),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: MoneyText(
            amount,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCardActionRow(
    BuildContext context, {
    required String mainLabel,
    required IconData mainIcon,
    required VoidCallback onMainPressed,
    VoidCallback? onMorePressed,
  }) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: onMainPressed,
            icon: Icon(mainIcon, size: 18),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(mainLabel, maxLines: 1),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.burgundy,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.r12),
              ),
            ),
          ),
        ),
        if (onMorePressed != null) ...[
          const SizedBox(width: AppSpacing.sm),
          Tooltip(
            message: 'More actions',
            child: OutlinedButton(
              onPressed: onMorePressed,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
                maximumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                foregroundColor: AppColors.ofInk(context),
                side: BorderSide(color: AppColors.ofBorder(context)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                ),
              ),
              child: const Icon(Icons.more_horiz_rounded, size: 20),
            ),
          ),
        ],
      ],
    );
  }

  // --- 3. EMPLOYEES VIEW ---
  Widget _buildEmployeesView(AppData data) {
    final employees = data.employees
        .where(
          (employee) =>
              _employeeRoleFilter == 'All roles' ||
              employee.role == _employeeRoleFilter,
        )
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pagePad,
            AppSpacing.sm,
            AppSpacing.pagePad,
            AppSpacing.xs,
          ),
          child: AppDropdownField<String>(
            value: _employeeRoleFilter,
            label: 'Filter employee type',
            prefixIcon: Icons.filter_list_outlined,
            items:
                [
                      'All roles',
                      ...data.employees
                          .map((employee) => employee.role)
                          .toSet(),
                    ]
                    .map(
                      (role) =>
                          DropdownMenuItem(value: role, child: Text(role)),
                    )
                    .toList(),
            onChanged: (value) =>
                setState(() => _employeeRoleFilter = value ?? 'All roles'),
          ),
        ),
        Expanded(
          child: employees.isEmpty
              ? const EmptyState(
                  icon: Icons.badge_outlined,
                  title: 'No employees found',
                  hint: 'Tap "+ Add employee" to add your crew.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePad,
                    AppSpacing.sm,
                    AppSpacing.pagePad,
                    100,
                  ),
                  itemCount: employees.length,
                  separatorBuilder: (_, index) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final theme = Theme.of(context);
                    final emp = employees[index];
                    final activeJobs = data.getEmployeeActiveServices(emp.name);
                    final completedJobs = data.getEmployeeCompletedServices(
                      emp.name,
                    );
                    final totalEarnings = data.getEmployeeTotalCommission(
                      emp.name,
                    );
                    final unpaid = data.getEmployeeUnpaidCommission(emp.name);
                    final paid = data.getEmployeePaidCommission(emp.name);
                    final historyCount = data
                        .getEmployeePayoutHistory(emp.name)
                        .length;

                    return AppCard(
                      padding: EdgeInsets.zero,
                      child: ExpansionTile(
                        shape: const Border(),
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.softBurgundy,
                          child: Icon(
                            Icons.person,
                            color: AppColors.burgundy,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                emp.name,
                                style: theme.textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!emp.active) ...[
                              const StatusBadge('Inactive'),
                              const SizedBox(width: AppSpacing.xs),
                            ],
                            if (unpaid > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.softBurgundy,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  'Unpaid: ₱${unpaid.toCurrency()}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.burgundy,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              )
                            else if (totalEarnings > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.isDark(context)
                                      ? AppColors.darkSuccessBg
                                      : AppColors.successBg,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  'All paid up',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.isDark(context)
                                        ? AppColors.darkSuccessText
                                        : AppColors.successText,
                                  ),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.ofField(context),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  'No jobs yet',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ofMuted(context),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          '${emp.role} • ${emp.phone}',
                          style: theme.textTheme.bodySmall,
                        ),
                        children: [
                          const Divider(height: 1, color: AppColors.border),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: _employeeStatTile(
                                        'Earnings',
                                        '₱${totalEarnings.toCurrency()}',
                                        AppColors.inkWarm,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _employeeStatTile(
                                        'Unpaid',
                                        '₱${unpaid.toCurrency()}',
                                        AppColors.burgundy,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _employeeStatTile(
                                        'CA Balance',
                                        '₱${emp.cashAdvanceBalance.toCurrency()}',
                                        AppColors.warningStrongText,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _employeeStatTile(
                                        'Paid',
                                        '₱${paid.toCurrency()}',
                                        AppColors.successText,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Builder(
                                  builder: (context) {
                                    final canEditEmployees = data.canEdit(
                                      AppModuleKey.employees,
                                    );
                                    return Row(
                                      children: [
                                        if (canEditEmployees) ...[
                                          Expanded(
                                            child: FilledButton(
                                              onPressed: () =>
                                                  _openRecordPayoutDialog(
                                                    emp,
                                                    unpaid,
                                                    data
                                                        .getAllUnpaidEmployeeServices(
                                                          emp.name,
                                                        ),
                                                  ),
                                              style: FilledButton.styleFrom(
                                                minimumSize: const Size(0, 56),
                                              ),
                                              child: const FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  'Record payout',
                                                  maxLines: 1,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Expanded(
                                            child: _moreCardButton(
                                              () => _showCardActionsSheet(
                                                title: emp.name,
                                                subtitle: emp.role,
                                                headerIcon: Icons.badge_outlined,
                                                actions: [
                                                  AppSheetAction(
                                                    icon:
                                                        Icons.currency_exchange,
                                                    label: 'Cash advance',
                                                    description:
                                                        'Give an advance before payout',
                                                    onTap: () =>
                                                        _openAddCashAdvanceDialog(
                                                          emp,
                                                        ),
                                                  ),
                                                  AppSheetAction(
                                                    icon: Icons.receipt_long,
                                                    label:
                                                        'View records ($historyCount)',
                                                    description:
                                                        'See past payouts and cash advances',
                                                    onTap: () =>
                                                        _openEmployeePaymentHistoryDialog(
                                                          emp,
                                                        ),
                                                  ),
                                                  AppSheetAction(
                                                    icon: Icons.edit_outlined,
                                                    label: 'Edit employee',
                                                    description:
                                                        'Update name, role, or phone number',
                                                    onTap: () =>
                                                        _editEmployee(emp),
                                                  ),
                                                  AppSheetAction(
                                                    icon: emp.active
                                                        ? Icons.person_off_outlined
                                                        : Icons.person_outline,
                                                    label: emp.active
                                                        ? 'Deactivate employee'
                                                        : 'Reactivate employee',
                                                    description: emp.active
                                                        ? 'Hide from new assignments; keep history'
                                                        : 'Allow new job assignments again',
                                                    isDanger: emp.active,
                                                    onTap: () =>
                                                        _confirmToggleEmployeeActive(
                                                          data,
                                                          emp,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ] else
                                          Expanded(
                                            child: OutlinedButton.icon(
                                              onPressed: () =>
                                                  _openEmployeePaymentHistoryDialog(
                                                    emp,
                                                  ),
                                              icon: const Icon(
                                                Icons.receipt_long,
                                                size: 18,
                                              ),
                                              label: Text(
                                                'View records ($historyCount)',
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (activeJobs.isEmpty && completedJobs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              child: Text(
                                'No jobs assigned yet',
                                style: theme.textTheme.bodySmall,
                              ),
                            )
                          else ...[
                            if (activeJobs.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.lg,
                                  AppSpacing.md,
                                  AppSpacing.lg,
                                  AppSpacing.xs,
                                ),
                                child: Text(
                                  'Active jobs (tap status to edit/pay)',
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              ...activeJobs.map(
                                (job) =>
                                    _buildJobItem(job.booking, job.service),
                              ),
                            ],
                            if (completedJobs.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.lg,
                                  AppSpacing.md,
                                  AppSpacing.lg,
                                  AppSpacing.xs,
                                ),
                                child: Text(
                                  'Completed jobs (tap status to edit/pay)',
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              ...completedJobs.map(
                                (job) =>
                                    _buildJobItem(job.booking, job.service),
                              ),
                            ],
                          ],
                          const Divider(height: 16),
                          _buildPayoutHistorySection(data, emp),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // Dialog to record an advance payment (Worker wants advance even before work is finished)
  void _openAddCashAdvanceDialog(Employee emp) {
    final formKey = GlobalKey<FormState>();
    final amtFocus = FocusNode();
    final refFocus = FocusNode();
    final noteFocus = FocusNode();
    final activeJobs = AppData.instance.getEmployeeActiveServices(emp.name);
    final amtController = TextEditingController();
    final noteController = TextEditingController();
    final refController = TextEditingController();
    DateTime advanceDate = DateTime.now();
    String selectedMethod = 'Cash';
    String? selectedJob;
    bool isSaving = false;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: AppColors.ofCard(ctx),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.r28),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.currency_exchange,
                  color: AppColors.ofMaroonAccent(ctx),
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Add cash advance',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Form(
                  key: formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    Text(
                      'Record an advance payment requested by ${emp.name}, even before work is finished.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    const FormRequiredLegend(),

                    // Amount Given
                    TextFormField(
                      controller: amtController,
                      focusNode: amtFocus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      inputFormatters: AppFormatters.decimalMoney(),
                      decoration: const InputDecoration(
                        labelText: 'Advance Amount Given (₱) *',
                        hintText: 'e.g. 500',
                        prefixIcon: Icon(Icons.attach_money, size: 20),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => AppValidators.moneyAmount(
                        v,
                        label: 'Advance amount',
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Secure Payment Date Picker
                    Text(
                      'Payment Date (Secured)',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: advanceDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                          builder: (context, child) => Theme(
                            data: Theme.of(context),
                            child: child!,
                          ),
                        );
                        if (picked != null) {
                          setModalState(() {
                            advanceDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              advanceDate.hour,
                              advanceDate.minute,
                            );
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                          color: AppColors.paper,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_month,
                                    size: 18,
                                    color: AppColors.burgundy,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _formatDate(advanceDate),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.titleSmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Change Date',
                              maxLines: 1,
                              softWrap: false,
                              style: Theme.of(ctx).textTheme.labelMedium
                                  ?.copyWith(color: AppColors.burgundy),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Ongoing / Active Job Association
                    if (activeJobs.isNotEmpty) ...[
                      Text(
                        'Link to Ongoing Job (Optional)',
                        style: Theme.of(ctx).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      AppDropdownField<String?>(
                        value: selectedJob,
                        label: 'Link to Ongoing Job (Optional)',
                        prefixIcon: Icons.work_outline,
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text(
                              'General Advance (Not linked to single job)',
                            ),
                          ),
                          ...activeJobs.map(
                            (j) => DropdownMenuItem(
                              value:
                                  '${j.service.name} (${j.booking.customerName})',
                              child: Text(
                                '${j.service.name} - ${j.booking.customerName}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (val) =>
                            setModalState(() => selectedJob = val),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Payment Method
                    AppDropdownField<String>(
                      value: selectedMethod,
                      label: 'Payment Method *',
                      prefixIcon: Icons.payments_outlined,
                      items: ['Cash', 'GCash', 'Maya', 'Bank Transfer']
                          .map(
                            (m) => DropdownMenuItem(value: m, child: Text(m)),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedMethod = val);
                        }
                      },
                      validator: (v) => AppValidators.requiredSelection(
                        v,
                        message: 'Select a payment method',
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Reference Number
                    TextFormField(
                      controller: refController,
                      focusNode: refFocus,
                      maxLength: 40,
                      buildCounter: AppFormHelpers.buildCounterNearLimit,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Reference Number (Optional)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      validator: AppValidators.payoutReference,
                    ),
                    const SizedBox(height: 14),

                    // Notes / Reason
                    TextFormField(
                      controller: noteController,
                      focusNode: noteFocus,
                      maxLength: 200,
                      buildCounter: AppFormHelpers.buildCounterNearLimit,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Reason / Note (Optional)',
                        hintText: 'e.g. Worker requested advance for personal emergency',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => AppValidators.optionalText(
                        v,
                        maxLength: 200,
                        label: 'Reason / Note',
                      ),
                    ),
                  ],
                ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
              FilledButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        final valid =
                            AppFormHelpers.validateAndFocusFirstInvalid(
                              formKey,
                              [
                                (
                                  node: amtFocus,
                                  isInvalid: () =>
                                      AppValidators.moneyAmount(
                                        amtController.text,
                                        label: 'Advance amount',
                                      ) !=
                                      null,
                                ),
                                (
                                  node: refFocus,
                                  isInvalid: () =>
                                      AppValidators.payoutReference(
                                        refController.text,
                                      ) !=
                                      null,
                                ),
                                (
                                  node: noteFocus,
                                  isInvalid: () =>
                                      AppValidators.optionalText(
                                        noteController.text,
                                        maxLength: 200,
                                        label: 'Reason / Note',
                                      ) !=
                                      null,
                                ),
                              ],
                            );
                        if (!valid) return;
                        setModalState(() => isSaving = true);
                        final amt =
                            double.tryParse(
                              amtController.text.trim().replaceAll(',', ''),
                            ) ??
                            0.0;
                        final err = await AppData.instance
                            .addEmployeeCashAdvance(
                          emp.name,
                          amt,
                          date: advanceDate,
                          paymentMethod: selectedMethod,
                          referenceNumber: refController.text.trim(),
                          notes: noteController.text.trim(),
                          relatedJobName: selectedJob,
                        );
                        if (!ctx.mounted) return;
                        if (err != null) {
                          setModalState(() => isSaving = false);
                          AppSnackbar.showError(ctx, err);
                          return;
                        }
                        Navigator.pop(ctx);
                        if (!mounted) return;
                        setState(() {});
                        AppSnackbar.showSuccess(
                          context,
                          'Advance of ₱${amt.toCurrency()} recorded for ${emp.name} on ${_formatDateShort(advanceDate)}.',
                        );
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.burgundy,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                ),
                child: const Text('Record Advance'),
              ),
            ],
          );
        },
      ),
    );
  }

  // Dialog to record commission payout (can manually put how much was given and secure dates)
  void _openRecordPayoutDialog(
    Employee emp,
    double unpaidTotal,
    List<({CustomerBooking booking, ServiceItem service})> allJobs,
  ) {
    final unpaidJobs = allJobs.where((j) => !j.service.commissionPaid).toList();
    final selectedJobIds = unpaidJobs
        .map((j) => '${j.booking.id}_${j.service.id}')
        .toSet();

    double calculateSelectedTotal() {
      double sum = 0;
      for (final j in unpaidJobs) {
        if (selectedJobIds.contains('${j.booking.id}_${j.service.id}')) {
          sum += j.service.employeeShare;
        }
      }
      return sum;
    }

    double currentSubtotal = calculateSelectedTotal();
    bool deductCA = emp.cashAdvanceBalance > 0;
    double maxDeductibleCA = emp.cashAdvanceBalance > currentSubtotal
        ? currentSubtotal
        : emp.cashAdvanceBalance;
    double initialPayout = deductCA
        ? currentSubtotal - maxDeductibleCA
        : currentSubtotal;

    String selectedMethod = 'Cash';
    final formKey = GlobalKey<FormState>();
    final amtFocus = FocusNode();
    final refFocus = FocusNode();
    final noteFocus = FocusNode();
    final refController = TextEditingController();
    final noteController = TextEditingController();
    final amountGivenController = TextEditingController(
      text: initialPayout > 0 ? initialPayout.toCurrency() : '0',
    );
    DateTime paymentDate = DateTime.now();
    bool isSaving = false;
    String? jobsError;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final curJobsTotal = calculateSelectedTotal();
          final curMaxDeductible = emp.cashAdvanceBalance > curJobsTotal
              ? curJobsTotal
              : emp.cashAdvanceBalance;
          final suggestedPayout = deductCA
              ? curJobsTotal - curMaxDeductible
              : curJobsTotal;

          return AlertDialog(
            backgroundColor: AppColors.ofCard(ctx),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.r28),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Record payout',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Paying ${emp.name} (Unpaid Comm: ₱${unpaidTotal.toCurrency()})',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: SingleChildScrollView(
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
                    // Manual Amount Given input
                    TextFormField(
                      controller: amountGivenController,
                      focusNode: amtFocus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      inputFormatters: AppFormatters.decimalMoney(),
                      onChanged: (_) => setModalState(() => jobsError = null),
                      decoration: InputDecoration(
                        labelText: 'Amount Given / Paid (₱) *',
                        hintText: 'Manually put how much you gave',
                        prefixIcon: const Icon(Icons.payments, size: 20),
                        suffixText:
                            'Suggested: ₱${suggestedPayout.toCurrency()}',
                        suffixStyle: Theme.of(ctx).textTheme.labelSmall,
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) => AppValidators.payoutAmount(
                        v,
                        selectedJobsCount: selectedJobIds.length,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Secure Payment Date
                    Text(
                      'Payment Date (Secured)',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: paymentDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                          builder: (context, child) => Theme(
                            data: Theme.of(context),
                            child: child!,
                          ),
                        );
                        if (picked != null) {
                          setModalState(() {
                            paymentDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              paymentDate.hour,
                              paymentDate.minute,
                            );
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                          color: AppColors.paper,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_month,
                                    size: 18,
                                    color: AppColors.burgundy,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _formatDate(paymentDate),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.titleSmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Change Date',
                              maxLines: 1,
                              softWrap: false,
                              style: Theme.of(ctx).textTheme.labelMedium
                                  ?.copyWith(color: AppColors.burgundy),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Cash Advance Deduction if applicable
                    if (emp.cashAdvanceBalance > 0) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Outstanding CA: ₱${emp.cashAdvanceBalance.toCurrency()}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Material(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                AppRadius.r12,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: CheckboxListTile(
                                value: deductCA,
                                onChanged: (val) {
                                  setModalState(() {
                                    deductCA = val ?? false;
                                    final newSug = deductCA
                                        ? curJobsTotal - curMaxDeductible
                                        : curJobsTotal;
                                    amountGivenController.text = newSug
                                        .toCurrency();
                                  });
                                },
                                title: Text(
                                  'Deduct CA from this payout',
                                  style: Theme.of(ctx).textTheme.bodyMedium,
                                ),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                              ),
                            ),
                            if (deductCA)
                              Text(
                                'Deducting: ₱${curMaxDeductible.toCurrency()} from CA',
                                style: Theme.of(ctx).textTheme.labelMedium
                                    ?.copyWith(
                                      color: AppColors.burgundy,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              'You can deduct up to ₱${curMaxDeductible.toCurrency()}',
                              style: Theme.of(ctx).textTheme.labelSmall
                                  ?.copyWith(
                                    color: AppColors.mutedWarm,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Payment Method
                    AppDropdownField<String>(
                      value: selectedMethod,
                      label: 'Payment Method *',
                      prefixIcon: Icons.payments_outlined,
                      items: ['Cash', 'GCash', 'Maya', 'Bank Transfer']
                          .map(
                            (m) => DropdownMenuItem(value: m, child: Text(m)),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedMethod = val);
                        }
                      },
                      validator: (v) => AppValidators.requiredSelection(
                        v,
                        message: 'Select a payment method',
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: refController,
                      focusNode: refFocus,
                      maxLength: 40,
                      buildCounter: AppFormHelpers.buildCounterNearLimit,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Reference Number (Optional)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      validator: AppValidators.payoutReference,
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: noteController,
                      focusNode: noteFocus,
                      maxLength: 200,
                      buildCounter: AppFormHelpers.buildCounterNearLimit,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Note / Memo (Optional)',
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      validator: (v) => AppValidators.optionalText(
                        v,
                        maxLength: 200,
                        label: 'Note',
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Jobs selection (if unpaid jobs exist)
                    if (unpaidJobs.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Select Jobs Covered:',
                            style: Theme.of(ctx).textTheme.titleSmall,
                          ),
                          TextButton(
                            onPressed: () {
                              setModalState(() {
                                if (selectedJobIds.length ==
                                    unpaidJobs.length) {
                                  selectedJobIds.clear();
                                } else {
                                  selectedJobIds.addAll(
                                    unpaidJobs.map(
                                      (j) => '${j.booking.id}_${j.service.id}',
                                    ),
                                  );
                                }
                                final newTotal = calculateSelectedTotal();
                                final newDed = emp.cashAdvanceBalance > newTotal
                                    ? newTotal
                                    : emp.cashAdvanceBalance;
                                final newSug = deductCA
                                    ? newTotal - newDed
                                    : newTotal;
                                amountGivenController.text = newSug
                                    .toCurrency();
                              });
                            },
                            child: Text(
                              selectedJobIds.length == unpaidJobs.length
                                  ? 'Deselect All'
                                  : 'Select All',
                              style: Theme.of(ctx).textTheme.labelMedium
                                  ?.copyWith(color: AppColors.burgundy),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 160),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(AppRadius.r12),
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: unpaidJobs.map((job) {
                              final key =
                                  '${job.booking.id}_${job.service.id}';
                              final isChecked = selectedJobIds.contains(key);
                              return CheckboxListTile(
                                dense: true,
                                value: isChecked,
                                title: Text(
                                  job.service.name,
                                  style: Theme.of(ctx).textTheme.titleSmall,
                                ),
                                subtitle: Text(
                                  '${job.booking.customerName} • ${job.booking.vehicleDisplay}',
                                  style: Theme.of(ctx).textTheme.labelSmall,
                                ),
                                secondary: MoneyText(
                                  job.service.employeeShare,
                                  style: Theme.of(ctx).textTheme.titleSmall
                                      ?.copyWith(color: AppColors.burgundy),
                                ),
                                onChanged: isSaving
                                    ? null
                                    : (val) {
                                        setModalState(() {
                                          if (val == true) {
                                            selectedJobIds.add(key);
                                          } else {
                                            selectedJobIds.remove(key);
                                          }
                                          final newTotal =
                                              calculateSelectedTotal();
                                          final newDed =
                                              emp.cashAdvanceBalance > newTotal
                                              ? newTotal
                                              : emp.cashAdvanceBalance;
                                          final newSug = deductCA
                                              ? newTotal - newDed
                                              : newTotal;
                                          amountGivenController.text = newSug
                                              .toCurrency();
                                          jobsError = null;
                                        });
                                      },
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      if (jobsError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          jobsError!,
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                      if (isSaving) ...[
                        const SizedBox(height: AppSpacing.sm),
                        const SizedBox(
                          height: 4,
                          child: LinearProgressIndicator(),
                        ),
                      ],
                    ],
                  ],
                ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.burgundy,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        final manualAmt =
                            double.tryParse(
                              amountGivenController.text
                                  .trim()
                                  .replaceAll(',', ''),
                            ) ??
                            0.0;
                        if (manualAmt <= 0 && selectedJobIds.isEmpty) {
                          setModalState(() {
                            jobsError = unpaidJobs.isNotEmpty
                                ? 'Select at least one job or enter an amount above ₱0'
                                : 'Enter an amount above ₱0';
                          });
                        }
                        final valid =
                            AppFormHelpers.validateAndFocusFirstInvalid(
                              formKey,
                              [
                                (
                                  node: amtFocus,
                                  isInvalid: () =>
                                      AppValidators.payoutAmount(
                                        amountGivenController.text,
                                        selectedJobsCount:
                                            selectedJobIds.length,
                                      ) !=
                                      null,
                                ),
                                (
                                  node: refFocus,
                                  isInvalid: () =>
                                      AppValidators.payoutReference(
                                        refController.text,
                                      ) !=
                                      null,
                                ),
                                (
                                  node: noteFocus,
                                  isInvalid: () =>
                                      AppValidators.optionalText(
                                        noteController.text,
                                        maxLength: 200,
                                        label: 'Note',
                                      ) !=
                                      null,
                                ),
                              ],
                            );
                        if (!valid) {
                          if (manualAmt <= 0 && selectedJobIds.isEmpty) {
                            AppSnackbar.showError(
                              context,
                              'Please enter an amount or select jobs to pay.',
                            );
                          }
                          return;
                        }
                        setModalState(() => isSaving = true);

                  String? err;
                  try {
                    final coveredJobs = unpaidJobs
                        .where(
                          (j) => selectedJobIds.contains(
                            '${j.booking.id}_${j.service.id}',
                          ),
                        )
                        .toList();
                    final items = coveredJobs
                        .map(
                          (j) => (
                            bookingId: j.booking.id,
                            serviceId: j.service.id,
                            serviceName:
                                '${j.service.name} • ${j.booking.customerName} (${j.booking.vehicleDisplay})',
                          ),
                        )
                        .toList();

                    err = await AppData.instance.recordEmployeePayout(
                      employeeName: emp.name,
                      amount: manualAmt,
                      date: paymentDate,
                      paymentMethod: selectedMethod,
                      deductedCA: deductCA ? curMaxDeductible : 0.0,
                      referenceNumber: refController.text.trim(),
                      notes: noteController.text.trim().isNotEmpty
                          ? noteController.text.trim()
                          : (items.isNotEmpty
                                ? 'Payout for ${items.length} job(s)'
                                : 'Direct payment to employee'),
                      paidItems: items,
                    );
                  } catch (e) {
                    err = 'Could not record payout: $e';
                  } finally {
                    if (ctx.mounted) {
                      setModalState(() => isSaving = false);
                    }
                  }
                  if (!ctx.mounted) return;
                  if (err != null) {
                    AppSnackbar.showError(ctx, err);
                    return;
                  }

                  Navigator.pop(ctx);
                  if (!mounted) return;
                  setState(() {});
                  AppSnackbar.showSuccess(
                    context,
                    'Payout of ₱${manualAmt.toCurrency()} recorded for ${emp.name} on ${_formatDateShort(paymentDate)}.',
                  );
                },
                child: Text(isSaving ? 'Saving...' : 'Confirm payout'),
              ),
            ],
          );
        },
      ),
    ).then((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        amtFocus.dispose();
        refFocus.dispose();
        noteFocus.dispose();
        refController.dispose();
        noteController.dispose();
        amountGivenController.dispose();
      });
    });
  }

  // Dedicated dialog to view all cash advances given to an employee
  void _openEmployeePaymentHistoryDialog(Employee emp) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final data = AppData.instance;
          // Only show non-archived cash advances
          final advances = data
              .getEmployeePayoutHistory(emp.name)
              .where((p) => p.isAdvance && !p.isArchived)
              .toList();

          final totalAdvances = advances.fold<double>(0, (sum, p) => sum + p.amount);

          return AlertDialog(
            backgroundColor: AppColors.ofCard(ctx),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.r28),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.currency_exchange,
                  color: AppColors.ofMaroonAccent(ctx),
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Cash advance records: ${emp.name}',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450, maxHeight: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Summary Banner
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.paper,
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _employeeStatTile(
                            'Total CA Given',
                            '₱${totalAdvances.toCurrency()}',
                            AppColors.warningStrongText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _employeeStatTile(
                            'CA Balance',
                            '₱${emp.cashAdvanceBalance.toCurrency()}',
                            AppColors.warningStrongText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _employeeStatTile(
                            'Active Advances',
                            '${advances.length}',
                            AppColors.inkWarm,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // History List
                  Expanded(
                    child: advances.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.currency_exchange,
                                  size: 40,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'No active cash advances.',
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: advances.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, i) {
                              final p = advances[i];
                              return _buildHistoryItem(data, p);
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _openAddCashAdvanceDialog(emp);
                },
                icon: const Icon(Icons.currency_exchange, size: 16),
                label: const Text('+ Give Advance'),
                style: TextButton.styleFrom(foregroundColor: AppColors.ink),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'Close',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // Dialog to edit individual job commission and pay status
  void _openEditJobPayStatusDialog(
    CustomerBooking booking,
    ServiceItem service,
  ) {
    final formKey = GlobalKey<FormState>();
    final shareFocus = FocusNode();
    final wasPaid = service.commissionPaid;
    bool isPaid = service.commissionPaid;
    bool isSaving = false;
    final shareController = TextEditingController(
      text: service.employeeShare.toCurrency(),
    );

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: AppColors.ofCard(ctx),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.r28),
            ),
            title: Row(
              children: [
                Icon(
                  isPaid ? Icons.check_circle : Icons.pending_actions,
                  color: isPaid ? AppColors.success : AppColors.burgundy,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Edit job pay status',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Form(
                key: formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${service.name} • ${booking.customerName}',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    Text(
                      'Vehicle: ${booking.vehicleDisplay}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Pay Status Toggle
                    Text(
                      'Payment status to worker',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => setModalState(() => isPaid = false),
                            icon: Icon(
                              isPaid
                                  ? Icons.radio_button_unchecked
                                  : Icons.radio_button_checked,
                              color: !isPaid
                                  ? AppColors.burgundy
                                  : AppColors.muted,
                              size: 18,
                            ),
                            label: Text(
                              'Unpaid',
                              style: TextStyle(
                                color: !isPaid
                                    ? AppColors.burgundy
                                    : AppColors.muted,
                                fontWeight: !isPaid
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: !isPaid
                                    ? AppColors.burgundy
                                    : AppColors.border,
                                width: !isPaid ? 1.5 : 1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => setModalState(() => isPaid = true),
                            icon: Icon(
                              isPaid
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: isPaid ? AppColors.success : AppColors.muted,
                              size: 18,
                            ),
                            label: Text(
                              'Paid',
                              style: TextStyle(
                                color: isPaid
                                    ? AppColors.success
                                    : AppColors.muted,
                                fontWeight: isPaid
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: isPaid
                                    ? AppColors.success
                                    : AppColors.border,
                                width: isPaid ? 1.5 : 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Commission share input
                    TextFormField(
                      controller: shareController,
                      focusNode: shareFocus,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.done,
                      inputFormatters: AppFormatters.decimalMoney(),
                      decoration: const InputDecoration(
                        labelText: 'Worker Commission Share (₱) *',
                        prefixText: '₱ ',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => AppValidators.moneyAmount(
                        v,
                        label: 'Commission share',
                        allowZero: true,
                        maxAllowed: service.price > 0 ? service.price : null,
                        maxErrorMessage:
                            'Cannot exceed service price (₱${service.price.toCurrency()})',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: const Text(
                  'Cancel',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.burgundy,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        final valid =
                            AppFormHelpers.validateAndFocusFirstInvalid(
                              formKey,
                              [
                                (
                                  node: shareFocus,
                                  isInvalid: () =>
                                      AppValidators.moneyAmount(
                                        shareController.text,
                                        label: 'Commission share',
                                        allowZero: true,
                                        maxAllowed: service.price > 0
                                            ? service.price
                                            : null,
                                      ) !=
                                      null,
                                ),
                              ],
                            );
                        if (!valid) return;
                        setModalState(() => isSaving = true);
                        final newShare = double.parse(
                          shareController.text.trim().replaceAll(',', ''),
                        );

                  String? err;
                  if (!wasPaid && isPaid) {
                    err = await AppData.instance.recordEmployeePayout(
                      employeeName: service.assignedEmployee,
                      amount: newShare,
                      paymentMethod: 'Cash',
                      paidItems: [
                        (
                          bookingId: booking.id,
                          serviceId: service.id,
                          serviceName: '${service.name} • ${booking.customerName} (${booking.vehicleDisplay})'
                        )
                      ],
                    );
                  } else {
                    err = await AppData.instance.updateServiceCommission(
                      bookingId: booking.id,
                      serviceId: service.id,
                      employeeShare: newShare,
                      isPaid: isPaid,
                    );
                    if (err == null && isPaid) {
                      AppData.instance.autoArchiveForEmployeePaid(booking.id);
                    }
                  }
                  if (!ctx.mounted) return;
                  if (err != null) {
                    setModalState(() => isSaving = false);
                    AppSnackbar.showError(ctx, err);
                    return;
                  }
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  setState(() {});
                  if (isPaid) {
                    AppSnackbar.showSuccess(
                      context,
                      'Updated "${service.name}" pay status to PAID (₱${newShare.toCurrency()}).',
                    );
                  } else {
                    AppSnackbar.showInfo(
                      context,
                      'Updated "${service.name}" pay status to UNPAID (₱${newShare.toCurrency()}).',
                    );
                  }
                },
                child: const Text('Save pay status'),
              ),
            ],
          );
        },
      ),
    );
  }


  Widget _buildPayoutHistorySection(AppData data, Employee emp) {
    // Show only active (non-archived) cash advances
    final advances = data
        .getEmployeePayoutHistory(emp.name)
        .where((p) => p.isAdvance && !p.isArchived)
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(
                      Icons.currency_exchange,
                      size: 16,
                      color: AppColors.ink,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Cash Advance Records',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _openEmployeePaymentHistoryDialog(emp),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                ),
                child: Text(
                  'Full View (${advances.length})',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.burgundy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (advances.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.circular(AppRadius.r12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'No active cash advances.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
            ...advances.map((p) => _buildHistoryItem(data, p)),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(AppData data, EmployeePayout p) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.r12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.warningBg,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              'Advance',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.warningText,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '₱${p.amount.toCurrency()} • ${p.paymentMethod}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      _formatDate(p.date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
                if (p.notes.isNotEmpty || p.paidServiceNames.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    p.notes.isNotEmpty
                        ? p.notes
                        : p.paidServiceNames.join(', '),
                    style: Theme.of(context).textTheme.labelSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          // Archive button for cash advances
          IconButton(
            icon: const Icon(
              Icons.archive_outlined,
              size: 18,
              color: AppColors.mutedWarm,
            ),
            tooltip: 'Archive this cash advance',
            onPressed: () async {
              final confirmed = await showConfirmDialog(
                context: context,
                title: 'Archive cash advance?',
                message:
                    'Are you sure you want to archive this ₱${p.amount.toCurrency()} cash advance? It will be moved to Archives.',
                confirmLabel: 'Archive',
                icon: Icons.archive_outlined,
              );
              if (!confirmed) return;
              final err = await data.archiveEmployeePayout(p.id);
              if (!mounted) return;
              if (err != null) {
                AppSnackbar.showError(context, err);
                return;
              }
              setState(() {});
              AppSnackbar.showInfo(
                context,
                'Cash advance of ₱${p.amount.toCurrency()} archived.',
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _confirmToggleEmployeeActive(AppData data, Employee emp) async {
    final willActivate = !emp.active;
    final nameKey = emp.name.trim().toLowerCase();
    final assignedJobs = data.bookings.fold<int>(
      0,
      (sum, b) =>
          sum +
          b.services
              .where((s) => s.assignedEmployee.trim().toLowerCase() == nameKey)
              .length,
    );
    final unpaid = data.getEmployeeUnpaidCommission(emp.name);
    final advance = emp.cashAdvanceBalance;
    final notes = <String>[
      if (assignedJobs > 0)
        '$assignedJobs assigned job${assignedJobs == 1 ? '' : 's'}',
      if (unpaid > 0) '₱${unpaid.toCurrency()} unpaid commission',
      if (advance > 0) '₱${advance.toCurrency()} cash advance balance',
    ];
    final confirmed = await showConfirmDialog(
      context: context,
      title: willActivate ? 'Reactivate employee?' : 'Deactivate employee?',
      message: willActivate
          ? 'Make ${emp.name} available for new job assignments again?'
          : (notes.isNotEmpty
                ? '${emp.name} has ${notes.join(', ')}. Deactivating hides them from new assignments while keeping all jobs, payouts and history intact.'
                : 'Deactivate ${emp.name}? They will be hidden from new job assignments while keeping all history.'),
      confirmLabel: willActivate ? 'Reactivate' : 'Deactivate',
      icon: willActivate ? Icons.person_outline : Icons.person_off_outlined,
      isDanger: !willActivate,
    );
    if (!confirmed) return;
    final err = await data.setEmployeeActive(emp, willActivate);
    if (!mounted) return;
    if (err != null) {
      AppSnackbar.showError(context, err);
      return;
    }
    setState(() {});
    AppSnackbar.showSuccess(
      context,
      willActivate
          ? '${emp.name} reactivated.'
          : '${emp.name} deactivated.',
    );
  }

  Widget _buildJobItem(CustomerBooking booking, ServiceItem service) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.circular(AppRadius.r12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    booking.customerName,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    '${service.name} • ${booking.vehicleDisplay}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                MoneyText(
                  service.employeeShare,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.burgundy,
                  ),
                ),
                const SizedBox(height: 4),
                InkWell(
                  onTap: AppData.instance.canEdit(AppModuleKey.employees)
                      ? () => _openEditJobPayStatusDialog(booking, service)
                      : null,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: service.commissionPaid
                          ? AppColors.successBg
                          : AppColors.softBurgundy,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: service.commissionPaid
                            ? AppColors.success
                            : AppColors.burgundy,
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          service.commissionPaid
                              ? Icons.check_circle
                              : Icons.pending_outlined,
                          size: 11,
                          color: service.commissionPaid
                              ? AppColors.success
                              : AppColors.burgundy,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          service.commissionPaid
                              ? 'Paid (Edit)'
                              : 'Unpaid (Pay)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: service.commissionPaid
                                    ? AppColors.successText
                                    : AppColors.burgundy,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _employeeStatTile(String label, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.r16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: valueColor,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- 4. MATERIAL RECORDS VIEW (Renamed from Materials Inventory) ---
  Widget _buildMaterialsView(AppData data) {
    if (data.materials.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No material records yet',
        hint: 'Tap "+ Add material record" to add supplies and receipts.',
      );
    }

    final activeList = data.activeMaterials;
    final voidedList = data.materials.where((m) => m.isVoided).toList();
    final filteredMaterials = _materialFilter == 'Voided'
        ? voidedList
        : activeList;
    final totalItems = activeList.fold<int>(0, (s, m) => s + m.quantity);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pagePad,
            AppSpacing.sm,
            AppSpacing.pagePad,
            AppSpacing.xs,
          ),
          child: AppSegmentedFilter<String>(
            selected: _materialFilter,
            onSelected: (val) => setState(() => _materialFilter = val),
            items: [
              AppFilterChipItem(
                value: 'Active',
                label: 'Active',
                count: activeList.length,
              ),
              AppFilterChipItem(
                value: 'Voided',
                label: 'Voided',
                count: voidedList.length,
              ),
            ],
          ),
        ),
        Expanded(
          child: filteredMaterials.isEmpty
              ? EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: _materialFilter == 'Voided'
                      ? 'No voided material records'
                      : 'No active material records',
                  hint: _materialFilter == 'Voided'
                      ? 'Voided material records appear here.'
                      : 'Tap "+ Add material record" to add supplies and receipts.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePad,
                    AppSpacing.sm,
                    AppSpacing.pagePad,
                    100,
                  ),
                  itemCount: filteredMaterials.length + 1,
                  separatorBuilder: (_, index) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return AppCard(
                        color: AppColors.ofCream(context),
                        borderColor: Colors.transparent,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.inventory_2_outlined,
                              color: AppColors.burgundy,
                              size: 22,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${activeList.length} purchase ${activeList.length == 1 ? 'record' : 'records'} • $totalItems ${totalItems == 1 ? 'item' : 'items'}',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    'Track supplies, purchases, and receipts.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final mat = filteredMaterials[index - 1];
        return AppCard(
          onTap: () => _viewMaterialDetail(mat),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              mat.receiptPath != null
                  ? GestureDetector(
                      onTap: () => _viewPhoto(mat.receiptPath!),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                        child: ReceiptImage(
                          path: mat.receiptPath!,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          compact: true,
                        ),
                      ),
                    )
                  : Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(AppRadius.r12),
                      ),
                      child: const Icon(
                        Icons.receipt_long_outlined,
                        color: AppColors.burgundy,
                      ),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mat.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    if (mat.isVoided) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const StatusBadge('Voided'),
                          if (mat.voidReason.isNotEmpty)
                            Text(
                              mat.voidReason,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.ofMuted(context),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      mat.supplier.isNotEmpty
                          ? mat.supplier
                          : 'Supplier not provided',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                    Builder(
                      builder: (context) {
                        final count = mat.items.isNotEmpty
                            ? mat.items.length
                            : mat.quantity;
                        return Text(
                          '$count ${count == 1 ? 'item' : 'items'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.ofInk(context),
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        MoneyText(
                          mat.totalExpense,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppColors.ofMaroonAccent(context),
                          ),
                        ),
                        Text(
                          _formatDate(mat.datePurchased),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Builder(
                builder: (context) {
                  final canEditMaterials = data.canEdit(AppModuleKey.materials);
                  return Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => _viewMaterialDetail(mat),
                          icon: const Icon(Icons.visibility_outlined, size: 18),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('View', maxLines: 1),
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 56),
                          ),
                        ),
                      ),
                      if (canEditMaterials) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _moreCardButton(
                            () => _showCardActionsSheet(
                              title: mat.name,
                              subtitle: mat.supplier.isNotEmpty
                                  ? mat.supplier
                                  : 'Material record',
                              headerIcon: Icons.inventory_2_outlined,
                              actions: [
                                AppSheetAction(
                                  icon: Icons.edit_outlined,
                                  label: 'Edit material',
                                  description:
                                      'Change items, quantities or cost',
                                  onTap: () => _editMaterial(mat),
                                ),
                                if (!mat.isVoided)
                                  AppSheetAction(
                                    icon: Icons.block_outlined,
                                    label: 'Void record',
                                    description:
                                        'Exclude from totals with a reason',
                                    isDanger: true,
                                    onTap: () =>
                                        _confirmVoidMaterial(data, mat),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
        ),
      ],
    );
  }

  Widget _buildArchivesView(AppData data) {
    final query = searchController.text.trim().toLowerCase();
    final now = DateTime.now();

    // Show commission payouts (always archived) + manually archived cash advances
    final payoutItems = data.employeePayouts.where((payout) {
      // Only show: commission payouts, OR advances that were manually archived
      if (payout.isAdvance && !payout.isArchived) return false;

      final matchesSearch = payout.employeeName.toLowerCase().contains(query) ||
          payout.paidServiceNames.any((name) => name.toLowerCase().contains(query));

      final dt = payout.date;
      bool matchesDate = true;
      if (_archiveDateRange != null) {
        final start = _archiveDateRange!.start;
        final end = _archiveDateRange!.end.add(const Duration(days: 1));
        matchesDate = dt.isAfter(start) && dt.isBefore(end);
      } else {
        matchesDate = switch (_archiveDateFilter) {
          'Today' =>
            dt.year == now.year && dt.month == now.month && dt.day == now.day,
          'This Week' =>
            now.difference(dt).inDays <= 7 &&
                dt.isBefore(now.add(const Duration(days: 1))),
          'This Month' => dt.year == now.year && dt.month == now.month,
          _ => true,
        };
      }
      return matchesSearch && matchesDate;
    }).toList();


    final items = data.archivedBookings.where((booking) {
      final matchesSearch =
          booking.customerName.toLowerCase().contains(query) ||
          booking.vehicleDisplay.toLowerCase().contains(query) ||
          booking.plateNumber.toLowerCase().contains(query) ||
          booking.services.any(
            (service) => service.name.toLowerCase().contains(query),
          );

      final dt = booking.completedAt ?? booking.createdAt;
      bool matchesDate = true;
      if (_archiveDateRange != null) {
        final start = _archiveDateRange!.start;
        final end = _archiveDateRange!.end.add(const Duration(days: 1));
        matchesDate = dt.isAfter(start) && dt.isBefore(end);
      } else {
        matchesDate = switch (_archiveDateFilter) {
          'Today' =>
            dt.year == now.year && dt.month == now.month && dt.day == now.day,
          'This Week' =>
            now.difference(dt).inDays <= 7 &&
                dt.isBefore(now.add(const Duration(days: 1))),
          'This Month' => dt.year == now.year && dt.month == now.month,
          _ => true,
        };
      }

      return matchesSearch && matchesDate;
    }).toList();

    final canEditArchives = data.canEdit(AppModuleKey.archives);

    return Column(
      children: [
        TmdsHeader(
          title: 'Archives',
          showBack: !widget.embedded,
          bottomOverlapSpace: 26,
          trailing: !canEditArchives ? const StatusBadge('View only') : null,
        ),
        Transform.translate(
          offset: const Offset(0, -24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
            child: TmdsSearchBar(
              controller: searchController,
              hintText: 'Search archived customer, vehicle, service...',
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        AppSegmentedFilter<String>(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
          selected: _archiveCategoryFilter,
          onSelected: (val) => setState(() => _archiveCategoryFilter = val),
          items: const [
            AppFilterChipItem(
              value: 'Customers & Services',
              label: 'Bookings',
            ),
            AppFilterChipItem(
              value: 'Payments',
              label: 'Payments',
            ),
            AppFilterChipItem(
              value: 'Employee Payouts',
              label: 'Payouts',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePad),
          child: Row(
            children: [
              Expanded(
                child: AppSegmentedFilter<String>(
                  selected: _archiveDateRange != null ? 'Custom' : _archiveDateFilter,
                  onSelected: (val) => setState(() {
                    _archiveDateFilter = val;
                    if (val != 'Custom') {
                      _archiveDateRange = null;
                    }
                  }),
                  items: const [
                    AppFilterChipItem(value: 'All', label: 'All'),
                    AppFilterChipItem(value: 'Today', label: 'Today'),
                    AppFilterChipItem(value: 'This Week', label: 'Week'),
                    AppFilterChipItem(value: 'This Month', label: 'Month'),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                decoration: BoxDecoration(
                  color: _archiveDateRange != null
                      ? AppColors.burgundy
                      : AppColors.ofCard(context),
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  border: Border.all(
                    color: _archiveDateRange != null
                        ? AppColors.burgundy
                        : AppColors.ofBorder(context),
                    width: 1.5,
                  ),
                ),
                child: IconButton(
                  tooltip: 'Select custom date range',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(
                    Icons.date_range,
                    color: _archiveDateRange != null
                        ? Colors.white
                        : AppColors.ofMaroonAccent(context),
                  ),
                  onPressed: () async {
                  final range = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2030),
                    initialDateRange: _archiveDateRange,
                    builder: (context, child) {
                      return Theme(
                        data: Theme.of(context),
                        child: child!,
                      );
                    },
                  );
                  if (range != null) {
                    setState(() {
                      _archiveDateRange = range;
                      _archiveDateFilter = 'Custom';
                    });
                  }
                },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: (_archiveCategoryFilter == 'Employee Payouts' ? payoutItems.isEmpty : items.isEmpty)
              ? EmptyState(
                  icon: Icons.archive_outlined,
                  title: _archiveDateFilter == 'All'
                      ? 'No archived records yet'
                      : 'No archived records for $_archiveDateFilter',
                  hint: 'Completed and archived records will appear here.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePad,
                    AppSpacing.sm,
                    AppSpacing.pagePad,
                    100,
                  ),
                  itemCount: _archiveCategoryFilter == 'Employee Payouts' ? payoutItems.length : items.length,
                  separatorBuilder: (_, index) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final theme = Theme.of(context);
                    if (_archiveCategoryFilter == 'Employee Payouts') {
                      final payout = payoutItems[index];
                      final isArchivedAdvance = payout.isAdvance && payout.isArchived;
                      return AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        payout.employeeName,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        '${isArchivedAdvance ? 'Archived Cash Advance' : 'Commission Payout'}: ${_formatDate(payout.date)}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.sm,
                                    vertical: AppSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isArchivedAdvance
                                        ? AppColors.warningBg
                                        : AppColors.successBg,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                  ),
                                  child: Text(
                                    isArchivedAdvance ? 'Cash Advance' : 'Payout',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: isArchivedAdvance
                                          ? AppColors.warningText
                                          : AppColors.successText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            if (payout.notes.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Text(
                                  payout.notes,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ...payout.paidServiceNames.map((name) => Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xs,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isArchivedAdvance
                                        ? Icons.currency_exchange
                                        : Icons.check_circle,
                                    size: 16,
                                    color: isArchivedAdvance
                                        ? AppColors.warningText
                                        : AppColors.successText,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      name,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                            )),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: Text(
                                    '${isArchivedAdvance ? 'Amount' : 'Paid'}: ',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: isArchivedAdvance
                                          ? AppColors.warningText
                                          : AppColors.burgundy,
                                    ),
                                  ),
                                ),
                                MoneyText(
                                  payout.amount,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: isArchivedAdvance
                                        ? AppColors.warningText
                                        : AppColors.burgundy,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }

                    final booking = items[index];
                    final dt = booking.completedAt ?? booking.createdAt;

                    if (_archiveCategoryFilter == 'Payments') {
                      return AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const CircleAvatar(
                                  radius: 18,
                                  backgroundColor: AppColors.successBg,
                                  child: Icon(
                                    Icons.payments_outlined,
                                    size: 20,
                                    color: AppColors.successText,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        booking.customerName,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        '${booking.vehicleDisplay} • Archived: ${_formatDate(dt)}',
                                        style: theme.textTheme.bodySmall,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusBadge('Paid'),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Paid: ₱${booking.actualAmountPaid.toCurrency()} / ₱${booking.totalAmount.toCurrency()}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.successText,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ReceiptScreen(booking: booking),
                                ),
                              ),
                              icon: const Icon(
                                Icons.receipt_long_outlined,
                                size: 18,
                              ),
                              label: const Text('View receipt'),
                            ),
                          ],
                        ),
                      );
                    }

                    // Customers & Services
                    return AppCard(
                      onTap: () => _openServiceDetails(booking),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  booking.customerName,
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.neutralBg,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.archive_outlined,
                                      size: 14,
                                      color: AppColors.mutedWarm,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Text(
                                      'Archived',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.mutedWarm,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              const Icon(
                                Icons.directions_car_outlined,
                                size: 16,
                                color: AppColors.mutedWarm,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  booking.vehicleDisplay,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              MoneyText(
                                booking.totalAmount,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppColors.burgundy,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Archived: ${_formatDate(dt)}',
                            style: theme.textTheme.labelSmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: booking.services
                                .map(
                                  (service) => Chip(
                                    label: Text(
                                      '${service.name} (${service.assignedEmployee.isNotEmpty ? service.assignedEmployee : "Unassigned"})',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: AppColors.paper,
                                    side: const BorderSide(
                                      color: AppColors.border,
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'Paid: ₱${booking.actualAmountPaid.toCurrency()}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.successText,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Builder(
                            builder: (context) {
                              final canEditArchives = data.canEdit(
                                AppModuleKey.archives,
                              );
                              return Row(
                                children: [
                                  Expanded(
                                    child: canEditArchives
                                        ? FilledButton(
                                            onPressed: () =>
                                                _confirmRestoreBooking(booking),
                                            style: FilledButton.styleFrom(
                                              minimumSize: const Size(0, 56),
                                            ),
                                            child: const FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'Restore',
                                                maxLines: 1,
                                              ),
                                            ),
                                          )
                                        : FilledButton.tonalIcon(
                                            onPressed: () =>
                                                _openServiceDetails(booking),
                                            icon: const Icon(
                                              Icons.visibility_outlined,
                                              size: 18,
                                            ),
                                            label: const FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'View details',
                                                maxLines: 1,
                                              ),
                                            ),
                                            style: FilledButton.styleFrom(
                                              minimumSize: const Size(0, 56),
                                            ),
                                          ),
                                  ),
                                  if (canEditArchives) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: _moreCardButton(
                                        () => _showCardActionsSheet(
                                          title: booking.customerName,
                                          subtitle: booking.vehicleDisplay,
                                          headerIcon: Icons.archive_outlined,
                                          actions: [
                                            AppSheetAction(
                                              icon: Icons.visibility_outlined,
                                              label: 'View details',
                                              description:
                                                  'See archived booking and payment history',
                                              onTap: () =>
                                                  _openServiceDetails(booking),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _editEmployee(Employee employee) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _AddGenericRecordScreen(
          module: AppModule.employees,
          employee: employee,
        ),
      ),
    );
    if (result == true && mounted) setState(() {});
  }

  Future<void> _editMaterial(MaterialItem material) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AddMaterialScreen(material: material)),
    );
    if (result == true && mounted) setState(() {});
  }
}

class _AddGenericRecordScreen extends StatefulWidget {
  const _AddGenericRecordScreen({required this.module, this.employee});
  final AppModule module;
  final Employee? employee;

  @override
  State<_AddGenericRecordScreen> createState() =>
      _AddGenericRecordScreenState();
}

class _AddGenericRecordScreenState extends State<_AddGenericRecordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.employee?.name ?? '');
  late final _third = TextEditingController(text: widget.employee?.phone ?? '');
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  bool _isSaving = false;

  static const _roleOptions = [
    'Detailer',
    'Painter',
    'Technician',
    'Helper',
    'Manager',
    'Other',
  ];

  String? _selectedRole;

  @override
  void initState() {
    super.initState();
    if (widget.employee != null) {
      final existingRole = widget.employee!.role;
      _selectedRole = _roleOptions.contains(existingRole)
          ? existingRole
          : _roleOptions.first;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _third.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final valid = AppFormHelpers.validateAndFocusFirstInvalid(
      _formKey,
      [
        (
          node: _nameFocus,
          isInvalid: () =>
              AppValidators.uniqueEmployeeName(
                _name.text,
                AppData.instance.employees.map(
                  (e) => (id: e.id, name: e.name),
                ),
                excludeId: widget.employee?.id,
              ) !=
              null,
        ),
        (
          node: _phoneFocus,
          isInvalid: () =>
              AppValidators.phMobile(_third.text, required: false) != null,
        ),
      ],
    );
    if (!valid) return;
    setState(() => _isSaving = true);
    final data = AppData.instance;
    if (widget.module == AppModule.employees) {
      final cleanName = AppValidators.normalizePersonName(_name.text);
      final cleanPhone = AppValidators.normalizePhMobile(_third.text);
      final role = _selectedRole ?? _roleOptions.first;
      final employee = widget.employee;
      String? err;
      if (employee == null) {
        err = await data.addEmployee(
          Employee(
            name: cleanName,
            role: role,
            phone: cleanPhone,
          ),
        );
      } else {
        final prevName = employee.name;
        final prevRole = employee.role;
        final prevPhone = employee.phone;
        employee.name = cleanName;
        employee.role = role;
        employee.phone = cleanPhone;
        err = await data.updateEmployee(employee);
        if (err != null) {
          employee.name = prevName;
          employee.role = prevRole;
          employee.phone = prevPhone;
        }
      }
      if (!mounted) return;
      if (err != null) {
        setState(() => _isSaving = false);
        AppSnackbar.showError(context, err);
        return;
      }
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.ofBackground(context),
      appBar: AppBar(
        title: Text('${widget.employee != null ? 'Edit' : 'Add'} employee'),
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.arrow_back, color: AppColors.ofInk(context)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: PageContainer(
        maxWidth: 600,
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(AppSpacing.pagePad),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FormRequiredLegend(),
                    Text('Employee details', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      controller: _name,
                      focusNode: _nameFocus,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      maxLength: 60,
                      buildCounter: AppFormHelpers.buildCounterNearLimit,
                      decoration: const InputDecoration(
                        labelText: 'Employee Full Name *',
                        hintText: 'e.g. Juan dela Cruz',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (v) => AppValidators.uniqueEmployeeName(
                        v,
                        AppData.instance.employees.map(
                          (e) => (id: e.id, name: e.name),
                        ),
                        excludeId: widget.employee?.id,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppDropdownField<String>(
                      value: _selectedRole,
                      hint: 'Select role',
                      label: 'Role *',
                      prefixIcon: Icons.work_outline,
                      items: _roleOptions
                          .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedRole = val);
                      },
                      validator: (v) => AppValidators.requiredSelection(
                        v,
                        message: 'Select a role',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      controller: _third,
                      focusNode: _phoneFocus,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      inputFormatters: AppFormatters.phMobile(),
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (Optional)',
                        hintText: 'e.g. 0917 123 4567',
                        helperText: 'Optional · PH mobile: 09XX XXX XXXX',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      validator: (v) => AppValidators.phMobile(
                        v,
                        required: false,
                        optionalHint: ' (or clear to leave blank)',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.ofCard(context),
          border: Border(top: BorderSide(color: AppColors.ofBorder(context))),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pagePad,
              AppSpacing.md,
              AppSpacing.pagePad,
              AppSpacing.md,
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: const Text('Save'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


