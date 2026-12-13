import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/currency_format.dart';
import '../../models/customer_booking.dart';
import '../../services/app_data.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_filter_chips.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_header.dart';
import '../../widgets/tmds_search_bar.dart';
import '../service/service_detail_screen.dart';

class CancellationHistoryScreen extends StatefulWidget {
  const CancellationHistoryScreen({super.key});

  static List<CustomerBooking> filterCancelled(
    List<CustomerBooking> source, {
    required String query,
    required String dateFilter,
    DateTime? now,
  }) {
    final q = query.trim().toLowerCase();
    final current = now ?? DateTime.now();
    final startOfToday = DateTime(current.year, current.month, current.day);

    return source.where((b) {
      if (q.isNotEmpty) {
        final by = (b.cancelledBy ?? '').toLowerCase();
        final matchesQuery =
            b.customerName.toLowerCase().contains(q) ||
            b.vehicleDisplay.toLowerCase().contains(q) ||
            b.plateNumber.toLowerCase().contains(q) ||
            b.cancelReason.toLowerCase().contains(q) ||
            by.contains(q);
        if (!matchesQuery) return false;
      }

      if (dateFilter != 'All') {
        final dt = b.cancelledAt;
        if (dt == null) return false;
        switch (dateFilter) {
          case 'Today':
            if (dt.isBefore(startOfToday)) return false;
            break;
          case '7 days':
            if (dt.isBefore(startOfToday.subtract(const Duration(days: 6)))) {
              return false;
            }
            break;
          case '30 days':
            if (dt.isBefore(startOfToday.subtract(const Duration(days: 29)))) {
              return false;
            }
            break;
        }
      }
      return true;
    }).toList();
  }

  @override
  State<CancellationHistoryScreen> createState() =>
      _CancellationHistoryScreenState();
}

class _CancellationHistoryScreenState extends State<CancellationHistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _dateFilter = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDateTime(DateTime? dt) {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = AppColors.isDark(context);

    return Scaffold(
      backgroundColor: AppColors.ofBackground(context),
      body: ListenableBuilder(
        listenable: AppData.instance,
        builder: (context, _) {
          final allCancelled = AppData.instance.cancelledBookings;
          final items = CancellationHistoryScreen.filterCancelled(
            allCancelled,
            query: _searchController.text,
            dateFilter: _dateFilter,
          );

          return PageContainer(
            child: Column(
              children: [
                TmdsHeader(
                  title: 'Cancellation history',
                  showBack: true,
                  bottomOverlapSpace: 26,
                ),
                Transform.translate(
                  offset: const Offset(0, -24),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.pagePad,
                    ),
                    child: TmdsSearchBar(
                      controller: _searchController,
                      hintText: 'Search customer, vehicle, reason, or staff...',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePad,
                    0,
                    AppSpacing.pagePad,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppSegmentedFilter<String>(
                        selected: _dateFilter,
                        onSelected: (v) => setState(() => _dateFilter = v),
                        items: const [
                          AppFilterChipItem(value: 'All', label: 'All'),
                          AppFilterChipItem(value: 'Today', label: 'Today'),
                          AppFilterChipItem(value: '7 days', label: '7 days'),
                          AppFilterChipItem(value: '30 days', label: '30 days'),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        '${items.length} cancelled booking${items.length == 1 ? '' : 's'}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.ofMuted(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? const SingleChildScrollView(
                          padding: EdgeInsets.all(AppSpacing.pagePad),
                          child: EmptyState(
                            icon: Icons.cancel_outlined,
                            title: 'No cancelled bookings',
                            hint:
                                'Cancelled bookings and their audit trail will appear here.',
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.pagePad,
                            AppSpacing.xs,
                            AppSpacing.pagePad,
                            AppSpacing.xxl,
                          ),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.md),
                          itemBuilder: (context, index) {
                            final b = items[index];
                            final by =
                                (b.cancelledBy ?? '').trim().isNotEmpty
                                ? b.cancelledBy!.trim()
                                : 'Not recorded';
                            return AppCard(
                              padding: const EdgeInsets.all(AppSpacing.cardPad),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ServiceDetailScreen(booking: b),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              b.customerName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              b.vehicleDisplay,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: AppColors.ofMuted(
                                                      context,
                                                    ),
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      const StatusBadge('Cancelled'),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    b.servicesSummary,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? AppColors.darkDangerBg
                                          : AppColors.dangerBg,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.r12,
                                      ),
                                    ),
                                    child: Text(
                                      b.cancelReason.isNotEmpty
                                          ? 'Reason: ${b.cancelReason}'
                                          : 'Reason: No reason recorded',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: isDark
                                            ? AppColors.darkDangerText
                                            : AppColors.dangerText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Total',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: AppColors.ofMuted(
                                                      context,
                                                    ),
                                                  ),
                                            ),
                                            MoneyText(b.totalAmount),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              'Amount paid',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: AppColors.ofMuted(
                                                      context,
                                                    ),
                                                  ),
                                            ),
                                            MoneyText(
                                              b.actualAmountPaid,
                                              style: TextStyle(
                                                color: b.actualAmountPaid > 0
                                                    ? (isDark
                                                          ? AppColors
                                                                .darkWarningText
                                                          : AppColors
                                                                .warningStrongText)
                                                    : AppColors.ofInk(context),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (b.actualAmountPaid > 0) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Payment of ₱${b.actualAmountPaid.toCurrency()} was recorded — refund or settle with the customer',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: isDark
                                            ? AppColors.darkWarningText
                                            : AppColors.warningStrongText,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  const Divider(height: AppSpacing.lg),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.person_outline,
                                        size: 14,
                                        color: AppColors.ofMuted(context),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          '$by • ${_formatDateTime(b.cancelledAt)}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: AppColors.ofMuted(
                                                  context,
                                                ),
                                              ),
                                        ),
                                      ),
                                    ],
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
        },
      ),
    );
  }
}
