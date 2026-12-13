import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/receipt_pdf.dart';
import '../../models/customer_booking.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/money_text.dart';
import '../../widgets/page_container.dart';
import '../../widgets/progress_bar_paid.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/tmds_logo.dart';

class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({required this.booking, super.key});
  final CustomerBooking booking;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  static const String _sharedReceiptsBucket = 'shared-receipts';
  static const int _thirtyDaysSeconds = 30 * 24 * 60 * 60;

  bool _isPrinting = false;
  bool _isSharing = false;

  CustomerBooking get booking => widget.booking;
  bool get _hasPayment =>
      booking.actualAmountPaid > 0 || booking.paymentHistory.isNotEmpty;
  bool get _isBusy => _isPrinting || _isSharing;

  Future<void> _printReceipt() async {
    if (_isBusy) return;
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await ReceiptPdfBuilder.buildA5(booking);
      await Printing.layoutPdf(
        onLayout: (_) async => pdfBytes,
        name: 'TMDS-Receipt-${booking.id}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, 'Could not open print dialog: $e');
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _shareReceiptLink() async {
    if (_isBusy) return;
    setState(() => _isSharing = true);
    try {
      final pdfBytes = await ReceiptPdfBuilder.buildA5(booking);
      final objectPath = '${ReceiptPdfBuilder.randomUuidV4()}/receipt.pdf';
      final client = Supabase.instance.client;

      await client.storage.from(_sharedReceiptsBucket).uploadBinary(
            objectPath,
            pdfBytes,
            fileOptions: const FileOptions(
              contentType: 'application/pdf',
              upsert: false,
            ),
          );

      final signedUrl = await client.storage
          .from(_sharedReceiptsBucket)
          .createSignedUrl(objectPath, _thirtyDaysSeconds);

      if (!mounted) return;

      if (kIsWeb) {
        await Clipboard.setData(ClipboardData(text: signedUrl));
        if (!mounted) return;
        AppSnackbar.showSuccess(
          context,
          'Receipt link copied to clipboard.',
        );
        return;
      }

      try {
        await Share.share(
          'Here is your TMDS receipt (${booking.customerName}): $signedUrl',
          subject: 'TMDS Receipt REC-${booking.id.toUpperCase()}',
        );
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: signedUrl));
        if (!mounted) return;
        AppSnackbar.showSuccess(
          context,
          'Receipt link copied to clipboard.',
        );
      }
    } on StorageException catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        e.message.isNotEmpty
            ? 'Could not upload receipt: ${e.message}'
            : 'Could not upload receipt PDF.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        'Could not share receipt link. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasBalance = booking.balance > 0;

    return Scaffold(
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
                        hasBalance
                            ? 'Payment receipt'
                            : 'Official Electronic Service Receipt',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const Divider(height: 28, color: AppColors.border),
                      _row('Receipt No.', 'REC-${booking.id.toUpperCase()}'),
                      _row('Customer', booking.customerName),
                      _row(
                        'Phone',
                        booking.phone.isNotEmpty ? booking.phone : 'N/A',
                      ),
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
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                MoneyText(
                                  txn.amount,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(color: AppColors.inkWarm),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const Divider(height: 28, color: AppColors.border),
                      Text(
                        !hasBalance
                            ? 'FULLY PAID & VERIFIED'
                            : 'PARTIALLY PAID / BALANCE PENDING',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: !hasBalance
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
            if (_hasPayment) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isBusy ? null : _printReceipt,
                      icon: _isPrinting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.print_outlined, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _isPrinting ? 'Preparing...' : 'Print / Save PDF',
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isBusy ? null : _shareReceiptLink,
                      icon: _isSharing
                          ? SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.ofMaroonAccent(context),
                              ),
                            )
                          : const Icon(Icons.share_outlined, size: 18),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _isSharing ? 'Uploading...' : 'Share link',
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Anyone with the link can open this receipt for 30 days.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.ofMuted(context),
                    ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to Service Details'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _moneyRow(String label, double amount) => Builder(
    builder: (context) {
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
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
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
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
