import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../models/customer_booking.dart';
import '../../widgets/app_card.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/progress_bar_paid.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_logo.dart';

class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({required this.booking, super.key});
  final CustomerBooking booking;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('E-Receipt'),
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.pop(context),
      ),
    ),
    body: PageContainer(
      maxWidth: 600,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        Theme(
          data: AppTheme.lightTheme,
          child: AppCard(
            color: Colors.white,
            padding: const EdgeInsets.all(22),
            child: Builder(
              builder: (context) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              const Center(child: TmdsLogo(size: 40)),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'TMDS',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  color: AppColors.burgundy,
                  letterSpacing: 2,
                ),
              ),
              Text(
                'Tony Marapao Car Detailing Services',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Official Electronic Service Receipt',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 28, color: AppColors.border),

              _row('Receipt No.', 'REC-${booking.id.toUpperCase()}'),
              _row('Customer', booking.customerName),
              _row('Phone', booking.phone.isNotEmpty ? booking.phone : 'N/A'),
              _row('Vehicle', booking.vehicleDisplay),
              _row('Services', booking.servicesSummary),
              const Divider(height: 24, color: AppColors.border),

              _moneyRow('Total Amount', booking.totalAmount),
              _moneyRow('Total Paid', booking.actualAmountPaid),
              _moneyRow('Balance Due', booking.balance),
              const SizedBox(height: 4),
              ProgressBarPaid(
                value: booking.totalAmount > 0
                    ? booking.actualAmountPaid / booking.totalAmount
                    : 0,
              ),
              const SizedBox(height: 14),
              _statusRow('Payment Status', booking.paymentStatus),
              _statusRow('Service Status', booking.serviceStatus),

              if (booking.paymentHistory.isNotEmpty) ...[
                const Divider(height: 24, color: AppColors.border),
                Text(
                  'Payment Transactions',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                ...booking.paymentHistory.map(
                  (txn) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${txn.date.month}/${txn.date.day}/${txn.date.year} • ${txn.method}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(width: 12),
                        MoneyText(
                          txn.amount,
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppColors.inkWarm,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const Divider(height: 28, color: AppColors.border),
              Text(
                booking.paymentStatus == 'Fully Paid' || booking.paymentStatus == 'Paid'
                    ? 'FULLY PAID & VERIFIED'
                    : 'PARTIALLY PAID / BALANCE PENDING',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: booking.paymentStatus == 'Fully Paid' || booking.paymentStatus == 'Paid'
                      ? AppColors.successText
                      : AppColors.burgundy,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back to Service Details'),
        ),
      ],
    ),
    ),
  );

  Widget _moneyRow(String label, double amount) => Builder(
    builder: (context) {
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            MoneyText(amount, style: theme.textTheme.titleSmall),
          ],
        ),
      );
    },
  );

  Widget _statusRow(String label, String status) => Builder(
    builder: (context) {
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            StatusBadge(status),
          ],
        ),
      );
    },
  );

  Widget _row(String label, String value) => Builder(
    builder: (context) {
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 105,
              child: Text(label, style: theme.textTheme.bodySmall),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
      );
    },
  );
}

