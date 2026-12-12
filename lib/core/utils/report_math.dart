import '../../models/customer_booking.dart';
import '../../models/material.dart';

/// Pure helpers for the Reports screen so the numbers can be unit tested.
///
/// A null [start] or [end] means "all time".
abstract final class ReportMath {
  static double _round2(double v) => (v * 100).round() / 100.0;

  static DateTime _startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _endOfDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

  static bool inRange(DateTime date, DateTime? start, DateTime? end) {
    if (start == null || end == null) return true;
    return !date.isBefore(_startOfDay(start)) && !date.isAfter(_endOfDay(end));
  }

  /// Money collected for [booking] inside the range.
  ///
  /// All time: the booking's total paid amount (same as Home). In a range: the
  /// sum of its paymentHistory entries dated in the range. Older bookings with
  /// a paid amount but no payment history are counted on their created date.
  static double paymentsInRange(
    CustomerBooking booking,
    DateTime? start,
    DateTime? end,
  ) {
    if (start == null || end == null) return booking.actualAmountPaid;
    if (booking.paymentHistory.isEmpty) {
      return booking.actualAmountPaid > 0 &&
              inRange(booking.createdAt, start, end)
          ? booking.actualAmountPaid
          : 0.0;
    }
    var sum = 0.0;
    for (final p in booking.paymentHistory) {
      if (inRange(p.date, start, end)) sum += p.amount;
    }
    return _round2(sum);
  }

  static double revenue(
    Iterable<CustomerBooking> bookings,
    DateTime? start,
    DateTime? end,
  ) {
    var sum = 0.0;
    for (final b in bookings) {
      sum += paymentsInRange(b, start, end);
    }
    return _round2(sum);
  }

  /// Material spend for non-voided records purchased inside the range.
  static double materialSpend(
    Iterable<MaterialItem> materials,
    DateTime? start,
    DateTime? end,
  ) {
    var sum = 0.0;
    for (final m in materials) {
      if (!m.isVoided && inRange(m.datePurchased, start, end)) {
        sum += m.totalExpense;
      }
    }
    return _round2(sum);
  }
}
