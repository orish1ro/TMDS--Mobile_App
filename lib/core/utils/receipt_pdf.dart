import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/customer_booking.dart';
import 'currency_format.dart';

/// Pure helpers for building A5 PDF receipts and random UUID v4 paths.
abstract final class ReceiptPdfBuilder {
  static String randomUuidV4() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final h = bytes.map(hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
        '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20, 32)}';
  }

  static String _formatDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$m/$day/${d.year}';
  }

  static String _vehicleText(CustomerBooking b) {
    final parts = <String>[
      if (b.brand.trim().isNotEmpty) b.brand.trim(),
      if (b.model.trim().isNotEmpty) b.model.trim(),
    ];
    final base = parts.isNotEmpty ? parts.join(' ') : b.vehicle.trim();
    final plate = b.plateNumber.trim();
    if (base.isEmpty && plate.isEmpty) return 'N/A';
    if (plate.isEmpty) return base;
    if (base.isEmpty) return plate;
    return '$base ($plate)';
  }

  static Future<Uint8List> buildA5(CustomerBooking booking) async {
    final doc = pw.Document();
    const ink = PdfColor.fromInt(0xff1a1719);
    const muted = PdfColor.fromInt(0xff5f585b);
    const maroon = PdfColor.fromInt(0xff8a0f1e);
    const border = PdfColor.fromInt(0xffcbc3c0);
    const success = PdfColor.fromInt(0xff047857);
    const surface = PdfColor.fromInt(0xfff9f7f6);

    final isPaidInFull = booking.balance <= 0;
    final receiptTitle = isPaidInFull
        ? 'Official Electronic Service Receipt'
        : 'Payment Receipt';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(20),
        theme: pw.ThemeData.base(),
        build: (ctx) => pw.Container(
          color: PdfColors.white,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(
                'TMDS',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: maroon,
                  letterSpacing: 2,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Tony Marapao Car Detailing Services',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                receiptTitle,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9, color: muted),
              ),
              pw.Divider(height: 16, color: border),

              _infoRow('Receipt No.', 'REC-${booking.id.toUpperCase()}', ink, muted),
              _infoRow('Date', _formatDate(booking.createdAt), ink, muted),
              _infoRow('Customer', booking.customerName, ink, muted),
              _infoRow('Vehicle', _vehicleText(booking), ink, muted),
              pw.Divider(height: 14, color: border),

              pw.Text(
                'Services',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
              pw.SizedBox(height: 4),
              if (booking.services.isEmpty)
                pw.Text(
                  'No services listed',
                  style: const pw.TextStyle(fontSize: 9, color: muted),
                )
              else
                ...booking.services.map(
                  (s) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            s.name,
                            style: const pw.TextStyle(fontSize: 9, color: ink),
                          ),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Text(
                          'PHP ${s.price.toCurrency()}',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              if (booking.paymentHistory.isNotEmpty) ...[
                pw.Divider(height: 14, color: border),
                pw.Text(
                  'Payment History',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
                pw.SizedBox(height: 4),
                ...booking.paymentHistory.map(
                  (txn) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            '${_formatDate(txn.date)} - ${txn.method}',
                            style: const pw.TextStyle(fontSize: 9, color: muted),
                          ),
                        ),
                        pw.SizedBox(width: 8),
                        pw.Text(
                          'PHP ${txn.amount.toCurrency()}',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              pw.Divider(height: 14, color: border),
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: surface,
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(color: border, width: 0.6),
                ),
                child: pw.Column(
                  children: [
                    _totalRow(
                      'Total',
                      'PHP ${booking.totalAmount.toCurrency()}',
                      ink,
                      muted,
                    ),
                    _totalRow(
                      'Paid',
                      'PHP ${booking.actualAmountPaid.toCurrency()}',
                      ink,
                      muted,
                    ),
                    _totalRow(
                      'Balance',
                      'PHP ${booking.balance.toCurrency()}',
                      isPaidInFull ? success : maroon,
                      muted,
                      boldLabel: true,
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Text(
                isPaidInFull
                    ? 'PAID IN FULL'
                    : 'BALANCE DUE: PHP ${booking.balance.toCurrency()}',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: isPaidInFull ? success : maroon,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return doc.save();
  }

  static pw.Widget _infoRow(
    String label,
    String value,
    PdfColor ink,
    PdfColor muted,
  ) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 72,
          child: pw.Text(
            label,
            style: pw.TextStyle(fontSize: 9, color: muted),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
        ),
      ],
    ),
  );

  static pw.Widget _totalRow(
    String label,
    String value,
    PdfColor valueColor,
    PdfColor muted, {
    bool boldLabel = false,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: boldLabel ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: boldLabel ? valueColor : muted,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    ),
  );
}
