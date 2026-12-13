import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_format.dart';
import '../../core/utils/validators.dart';
import '../../models/customer_booking.dart';
import '../../models/user_profile.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/progress_bar_paid.dart';
import '../../widgets/status_badge.dart';
import '../module/cancellation_history_screen.dart';

class ServiceDetailScreen extends StatefulWidget {
  const ServiceDetailScreen({required this.booking, super.key});
  final CustomerBooking booking;

  @override
  State<ServiceDetailScreen> createState() => _ServiceDetailScreenState();
}

class _ServiceDetailScreenState extends State<ServiceDetailScreen> {
  late CustomerBooking _booking;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
  }

  String _formatBookingDate(DateTime dt) {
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
    final formatted = '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateOnly = DateTime(dt.year, dt.month, dt.day);
    if (dateOnly.isBefore(today)) {
      return '$formatted (Past date)';
    }
    return formatted;
  }

  String _formatCancelDateTime(DateTime? dt) {
    if (dt == null) return 'Date not recorded';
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

  Future<void> _changeServiceStatus(String newStatus) async {
    if (newStatus == 'Archived') {
      final blocked = AppData.instance.archiveBlockReason(_booking);
      if (blocked != null) {
        AppSnackbar.showWarning(context, blocked);
        return;
      }
      final confirmed = await showConfirmDialog(
        context: context,
        title: 'Archive service?',
        message: 'Are you sure you want to archive this service?',
        confirmLabel: 'Archive',
        icon: Icons.archive_outlined,
      );
      if (!confirmed) return;
      final err = await AppData.instance.archiveBookingAsync(_booking.id);
      if (!mounted) return;
      if (err != null) {
        AppSnackbar.showError(context, err);
        return;
      }
      Navigator.pop(context);
      return;
    }

    if (newStatus == 'Released') {
      if (_booking.balance > 0) {
        AppSnackbar.showError(
          context,
          'Cannot release. The payment must be fully paid first.',
        );
        return;
      }
      final confirmed = await showConfirmDialog(
        context: context,
        title: 'Release vehicle?',
        message:
            'Do you really want to release this vehicle? Once released, it will automatically go to archives.',
        confirmLabel: 'Release',
        icon: Icons.directions_car_outlined,
      );
      if (!confirmed) return;

      final err = await AppData.instance.updateBookingServiceStatusAsync(
        _booking.id,
        'Released',
      );
      if (!mounted) return;
      if (err != null) {
        AppSnackbar.showError(context, err);
        return;
      }
      final archiveErr = await AppData.instance.archiveBookingAsync(
        _booking.id,
      );
      if (!mounted) return;
      if (archiveErr != null) {
        AppSnackbar.showError(
          context,
          'Vehicle released, but it could not be moved to Archives: $archiveErr',
        );
        return;
      }

      AppSnackbar.showSuccess(context, 'Vehicle released');
      Navigator.pop(context);
      return;
    }

    if (_booking.isCancelled) {
      AppSnackbar.showError(
        context,
        'This booking is cancelled and cannot change status.',
      );
      return;
    }

    if (_booking.serviceStatus == 'Released') {
      AppSnackbar.showError(
        context,
        'Once released, you cannot go back to Completed, Working, etc.',
      );
      return;
    }

    try {
      final errorMessage = await AppData.instance
          .updateBookingServiceStatusAsync(
        _booking.id,
        newStatus,
      );
      if (!mounted) return;
      if (errorMessage != null) {
        AppSnackbar.showError(context, errorMessage);
        return;
      }
      setState(
        () => _booking = AppData.instance.bookings.firstWhere(
          (booking) => booking.id == _booking.id,
        ),
      );
      AppSnackbar.showInfo(context, 'Service status updated to $newStatus.');
    } catch (e) {
      AppSnackbar.showError(context, 'Error updating status: $e');
    }
  }



  Future<void> _cancelBooking() async {
    if (_booking.actualAmountPaid > 0) {
      final proceed = await showConfirmDialog(
        context: context,
        title: 'Booking has recorded payments',
        message:
            'This booking already has ₱${_booking.actualAmountPaid.toCurrency()} in payments. Cancelling will exclude it from active revenue and counts while keeping all records. Continue?',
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
                    'Enter a short reason for cancelling ${_booking.customerName}\'s booking. All records will be kept.',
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
                                          _booking.id,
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
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    navigator.pop();
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: const Text(
          'Booking cancelled',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: AppColors.info,
        duration: const Duration(seconds: 3),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppData.instance,
      builder: (context, _) {
        final latest = AppData.instance.bookings
            .where((b) => b.id == _booking.id)
            .firstOrNull;
        if (latest != null) _booking = latest;
        final canEditBookings = AppData.instance.canEdit(AppModuleKey.bookings);
        return Scaffold(
          backgroundColor: AppColors.ofBackground(context),
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back, color: AppColors.ofInk(context)),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(
              'Service Details',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            actions: [
              if (!canEditBookings)
                const Padding(
                  padding: EdgeInsets.only(right: AppSpacing.md),
                  child: StatusBadge('View only'),
                ),
            ],
          ),
      body: PageContainer(
        maxWidth: 600,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          // Customer Summary Card
          AppCard(
            child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Customer Name',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          _booking.customerName,
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Phone Number',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          _booking.phone.isNotEmpty ? _booking.phone : 'N/A',
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Vehicle',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          _booking.vehicleDisplay,
                          textAlign: TextAlign.end,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.xl),

                  // Separate Service Status & Payment Status
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Service Status',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Row(
                        children: [
                          StatusBadge(_booking.serviceStatus),
                          if (canEditBookings && !_booking.isCancelled)
                            PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.arrow_drop_down,
                                color: AppColors.muted,
                                size: 20,
                              ),
                              onSelected: _changeServiceStatus,
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'Pending',
                                  child: Text('Pending'),
                                ),
                                PopupMenuItem(
                                  value: 'In-Progress',
                                  child: Text('Working'),
                                ),
                                PopupMenuItem(
                                  value: 'Completed',
                                  child: Text('Completed'),
                                ),
                                PopupMenuItem(
                                  value: 'Released',
                                  child: Text('Released'),
                                ),
                                PopupMenuItem(
                                  value: 'Archived',
                                  child: Text('Archive'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Payment Status',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Row(children: [StatusBadge(_booking.paymentStatus)]),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Booking Date',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        _formatBookingDate(_booking.bookingDate),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ),
          const SizedBox(height: 16),

          // 4-Step Service Status Stepper (matches 07 · Booking detail.png)
          _StatusProgressStepper(currentStatus: _booking.serviceStatus),
          const SizedBox(height: 20),

          // Services Applied Section
          Text(
            'Services Applied',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),

          AppCard(
            child: Column(
              children: [
                ..._booking.services.map(
                  (service) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                service.name,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              if (service.assignedWorkers.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Assigned: ${service.assignedWorkers.join(', ')}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        MoneyText(
                          service.price,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 18, color: AppColors.ofBorder(context)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Due',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.ofMaroonAccent(context),
                      ),
                    ),
                    MoneyText(
                      _booking.totalAmount,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.ofMaroonAccent(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Payment Summary & Installment Record Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProgressBarPaid(
                  value: _booking.totalAmount > 0
                      ? _booking.actualAmountPaid / _booking.totalAmount
                      : 0,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Due',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    MoneyText(_booking.totalAmount),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Paid',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    MoneyText(
                      _booking.actualAmountPaid,
                      style: const TextStyle(color: AppColors.successText),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Remaining Balance',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    MoneyText(
                      _booking.balance,
                      style: TextStyle(
                        color: _booking.balance > 0
                            ? AppColors.burgundy
                            : AppColors.successText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Payments are recorded in the Payments section.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),

                  // Payment History Audit Trail
                  if (_booking.paymentHistory.isNotEmpty) ...[
                    const Divider(height: AppSpacing.xxl),
                    Text(
                      'Payment History',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ..._booking.paymentHistory.map(
                      (txn) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${txn.date.month}/${txn.date.day}/${txn.date.year} (${txn.method})${txn.note.isNotEmpty ? ' - ${txn.note}' : ''}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            MoneyText(
                              txn.amount,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(color: AppColors.success),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
            ),
          ),
          const SizedBox(height: 16),

          // Cancellation details audit card
          if (_booking.isCancelled) ...[
            AppCard(
              color: AppColors.isDark(context)
                  ? AppColors.darkDangerBg
                  : AppColors.dangerBg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.cancel_outlined,
                        color: AppColors.danger,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'Cancellation details',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.isDark(context)
                              ? AppColors.darkDangerText
                              : AppColors.dangerText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Cancelled on',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Flexible(
                        child: Text(
                          _formatCancelDateTime(_booking.cancelledAt),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Cancelled by',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Flexible(
                        child: Text(
                          (_booking.cancelledBy ?? '').trim().isNotEmpty
                              ? _booking.cancelledBy!.trim()
                              : 'Not recorded',
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Reason: ${_booking.cancelReason.isNotEmpty ? _booking.cancelReason : 'No reason recorded'}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.isDark(context)
                          ? AppColors.darkDangerText
                          : AppColors.dangerText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Amount already paid',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      MoneyText(_booking.actualAmountPaid),
                    ],
                  ),
                  if (_booking.actualAmountPaid > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Payment of ₱${_booking.actualAmountPaid.toCurrency()} was recorded — refund or settle with the customer',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.isDark(context)
                            ? AppColors.darkWarningText
                            : AppColors.warningStrongText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (canEditBookings &&
              !_booking.isCancelled &&
              _booking.serviceStatus != 'Released') ...[
            OutlinedButton.icon(
              onPressed: _cancelBooking,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('Cancel booking'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
              ),
            ),
            const SizedBox(height: 14),
          ],

          const SizedBox(height: 30),
        ],
      ),
      ),
    );
      },
    );
  }
}

class _StatusProgressStepper extends StatelessWidget {
  const _StatusProgressStepper({required this.currentStatus});

  final String currentStatus;

  static const _steps = ['Pending', 'Working', 'Completed', 'Released'];

  int get _activeIndex {
    final lower = currentStatus.trim().toLowerCase();
    if (lower == 'released') return 3;
    if (lower == 'completed' || lower == 'complete') return 2;
    if (lower == 'in progress' || lower == 'in-progress' || lower == 'working') {
      return 1;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeIndex;
    return Row(
      children: [
        for (int i = 0; i < _steps.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= active
                        ? AppColors.ofMaroonAccent(context)
                        : AppColors.ofBorder(context),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _steps[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: i == active ? FontWeight.w700 : FontWeight.w500,
                    color: i <= active
                        ? AppColors.ofMaroonAccent(context)
                        : AppColors.ofMuted(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

