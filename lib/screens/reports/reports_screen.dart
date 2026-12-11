import 'package:tmds_app/core/utils/currency_format.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_filter_chips.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/skeleton_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTimeRange? selectedDateRange;
  String _selectedPreset = 'all';

  String _formatDateRange(DateTimeRange range) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final s = range.start;
    final e = range.end;
    if (s.year == e.year) {
      if (s.month == e.month) {
        return '${months[s.month - 1]} ${s.day} – ${e.day}, ${s.year}';
      }
      return '${months[s.month - 1]} ${s.day} – ${months[e.month - 1]} ${e.day}, ${s.year}';
    }
    return '${months[s.month - 1]} ${s.day}, ${s.year} – ${months[e.month - 1]} ${e.day}, ${e.year}';
  }

  void _setDatePreset(String preset) {
    final now = DateTime.now();
    setState(() {
      _selectedPreset = preset;
      switch (preset) {
        case '7d':
          selectedDateRange = DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          );
          break;
        case '30d':
          selectedDateRange = DateTimeRange(
            start: now.subtract(const Duration(days: 29)),
            end: now,
          );
          break;
        case 'month':
          selectedDateRange = DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: DateTime(now.year, now.month + 1, 0),
          );
          break;
        case 'all':
        default:
          selectedDateRange = null;
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      backgroundColor: AppColors.ofBackground(context),
      body: Column(
        children: [
          TmdsHeader(
            title: 'Reports',
            showBack: !isWide && Navigator.canPop(context),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: data,
              builder: (context, _) {
                final theme = Theme.of(context);
                if (data.isLoading) {
                  return PageContainer(
                    child: ListView(
                      padding: const EdgeInsets.all(AppSpacing.pagePad),
                      children: const [
                        SkeletonCard(height: 140, lines: 3),
                        SizedBox(height: AppSpacing.md),
                        SkeletonCard(height: 96, lines: 2),
                        SizedBox(height: AppSpacing.md),
                        SkeletonCard(height: 160, lines: 3),
                      ],
                    ),
                  );
                }

                if (data.loadError != null && data.bookings.isEmpty) {
                  return EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load reports',
                    hint: data.loadError!,
                    action: FilledButton.icon(
                      onPressed: () => AppData.instance.initializeFromSupabase(),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Retry'),
                    ),
                  );
                }

          // Filter active bookings based on selected date range
          final filteredBookings = selectedDateRange == null
              ? data.activeBookings
              : data.activeBookings.where((b) {
                  final start = DateTime(
                    selectedDateRange!.start.year,
                    selectedDateRange!.start.month,
                    selectedDateRange!.start.day,
                    0, 0, 0,
                  );
                  final end = DateTime(
                    selectedDateRange!.end.year,
                    selectedDateRange!.end.month,
                    selectedDateRange!.end.day,
                    23, 59, 59,
                  );
                  final checkDates = [
                    b.createdAt,
                    if (b.completedAt != null) b.completedAt!,
                  ];
                  return checkDates.any((d) => !d.isBefore(start) && !d.isAfter(end));
                }).toList();

          final revenue = filteredBookings.fold<double>(
            0,
            (sum, item) => sum + item.actualAmountPaid,
          );
          final materials = data.materials.fold<double>(
            0,
            (sum, item) => sum + item.price * item.quantity,
          );
          final totalServicesCount = filteredBookings.fold<int>(
            0,
            (sum, item) => sum + item.services.length,
          );
          final completedCount = filteredBookings
              .where((item) => item.serviceStatus == 'Completed')
              .length;

          // Filter payments in range
          final filteredPayments = filteredBookings
              .where((b) => b.actualAmountPaid > 0)
              .toList();

          return PageContainer(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.pagePad),
        children: [
          // Compact Date Range Filter Card
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.cardPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: now.add(const Duration(days: 365)),
                      initialDateRange: selectedDateRange ??
                          DateTimeRange(
                            start: now.subtract(const Duration(days: 7)),
                            end: now,
                          ),
                      builder: (context, child) => Theme(
                        data: Theme.of(context),
                        child: child!,
                      ),
                    );
                    if (picked != null) {
                      setState(() {
                        selectedDateRange = picked;
                        _selectedPreset = '';
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.ofField(context),
                      borderRadius: BorderRadius.circular(AppRadius.r12),
                      border: Border.all(
                        color: AppColors.ofBorder(context),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_month,
                          color: AppColors.ofMaroonAccent(context),
                          size: 20,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            selectedDateRange == null
                                ? 'All Time (Tap to pick date range)'
                                : _formatDateRange(selectedDateRange!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: selectedDateRange == null
                                  ? AppColors.ofMuted(context)
                                  : AppColors.ofInk(context),
                            ),
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.ofInk(context),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                // 4 equal-width segments
                AppSegmentedFilter<String>(
                  selected: _selectedPreset,
                  onSelected: _setDatePreset,
                  items: const [
                    AppFilterChipItem(value: '7d', label: '7 Days'),
                    AppFilterChipItem(value: '30d', label: '30 Days'),
                    AppFilterChipItem(value: 'month', label: 'Month'),
                    AppFilterChipItem(value: 'all', label: 'All'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2x2 Grid of equal-size StatCards
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: StatCard(
                    label: 'Total services',
                    value: '$totalServicesCount',
                    icon: Icons.car_repair_outlined,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: StatCard(
                    label: 'Completed',
                    value: '$completedCount',
                    icon: Icons.check_circle_outline,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: StatCard(
                    label: 'Collected',
                    value: '₱${revenue.toCurrency()}',
                    icon: Icons.payments_outlined,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: StatCard(
                    label: 'Materials Value',
                    value: '₱${materials.toCurrency()}',
                    icon: Icons.inventory_2_outlined,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Progress card
          AppCard(
            color: AppColors.ofCream(context),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.ofSoftBurgundy(context),
                  borderRadius: BorderRadius.circular(AppRadius.r12),
                ),
                child: Icon(
                  Icons.insights_outlined,
                  color: AppColors.ofMaroonAccent(context),
                ),
              ),
              title: Text(
                selectedDateRange == null
                    ? 'All-time progress'
                    : _formatDateRange(selectedDateRange!),
                style: theme.textTheme.titleSmall,
              ),
              subtitle: Text(
                _progressMessage(revenue, totalServicesCount),
                style: theme.textTheme.bodySmall,
              ),
              trailing: StatusBadge(
                _progressLabel(revenue) == 'HIGH' ? 'Active' : 'Partial',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // Recent payment collections in selected range
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Payment Collections', style: theme.textTheme.titleMedium),
                    Text(
                      '${filteredPayments.length} entries',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (filteredPayments.isEmpty)
                  EmptyState(
                    icon: Icons.payments_outlined,
                    title: 'No payment collections',
                    hint: selectedDateRange == null
                        ? 'No payments recorded yet.'
                        : 'No payment collections found in ${_formatDateRange(selectedDateRange!)}.',
                  )
                else
                  ...filteredPayments
                      .take(8)
                      .map(
                        (booking) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      booking.customerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    Text(
                                      '${booking.vehicleDisplay} • Status: ${booking.serviceStatus}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  MoneyText(
                                    booking.actualAmountPaid,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: AppColors.ofMaroonAccent(context),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  StatusBadge(booking.paymentStatus),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
        },
      ),
          ),
        ],
      ),
    );
  }

  String _progressLabel(double revenue) => revenue >= 10000 ? 'HIGH' : 'LOW';

  String _progressMessage(double revenue, int services) => revenue >= 10000
      ? 'Revenue and service activity are strong for this selected range.'
      : 'Activity is low for this selected date range (indicator: LOW).';
}

