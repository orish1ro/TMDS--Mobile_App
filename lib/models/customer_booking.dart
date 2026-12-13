import 'payment_transaction.dart';
import 'service_item.dart';

class CustomerBooking {
  CustomerBooking({
    required this.id,
    required this.customerName,
    required this.phone,
    this.address = '',
    this.brand = '',
    this.model = '',
    String? vehicle,
    this.plateNumber = '',
    this.color = '',
    this.notes = '',
    String? assignedMechanic,
    String? mainWorker,
    List<ServiceItem>? services,
    this.actualAmountPaid = 0.0,
    String? serviceStatus,
    String? paymentStatus,
    List<PaymentTransaction>? paymentHistory,
    DateTime? createdAt,
    DateTime? bookingDate,
    this.completedAt,
    this.isArchived = false,
    this.cancelReason = '',
    this.cancelledAt,
    this.cancelledBy,
  }) : vehicle =
           vehicle ??
           (brand.isNotEmpty || model.isNotEmpty
               ? '$brand $model'.trim()
               : 'Vehicle'),
       services = services ?? [],
       paymentHistory = paymentHistory ?? [],
       createdAt = createdAt ?? DateTime.now(),
       bookingDate = _dateOnly(bookingDate ?? createdAt ?? DateTime.now()),
       _explicitServiceStatus = serviceStatus,
       _explicitPaymentStatus = paymentStatus {
    if ((serviceStatus == 'Completed') && completedAt == null) {
      completedAt = DateTime.now();
    }
  }

  final String id;
  String customerName;
  String phone;
  String address;
  String brand;
  String model;
  String vehicle;
  String plateNumber;
  String color;
  String notes;
  List<ServiceItem> services;
  double actualAmountPaid;
  String? _explicitServiceStatus;
  String? _explicitPaymentStatus;
  List<PaymentTransaction> paymentHistory;
  DateTime createdAt;
  DateTime bookingDate;
  DateTime? completedAt;
  bool isArchived;
  String cancelReason;
  DateTime? cancelledAt;
  String? cancelledBy;

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String _formatSqlDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  bool get isCancelled => serviceStatus.trim().toLowerCase() == 'cancelled';

  double get totalAmount =>
      services.fold<double>(0.0, (sum, item) => sum + item.price);

  double get suggestedDownPayment => (totalAmount * 0.50);

  static bool isHalfPaidCents({required double paid, required double total}) {
    final totalCents = (total * 100).round();
    if (totalCents <= 0) return false;
    final paidCents = (paid * 100).round();
    return paidCents * 2 >= totalCents;
  }

  bool get hasMetHalfDownPayment =>
      isHalfPaidCents(paid: actualAmountPaid, total: totalAmount);

  static int paidPercentFloor({required double paid, required double total}) {
    final totalCents = (total * 100).round();
    if (totalCents <= 0) return 0;
    final paidCents = (paid * 100).round();
    if (paidCents <= 0) return 0;
    if (paidCents >= totalCents) return 100;
    final pct = (paidCents * 100) ~/ totalCents;
    if (pct <= 0) return 1;
    return pct >= 100 ? 99 : pct;
  }

  int get paidPercent =>
      paidPercentFloor(paid: actualAmountPaid, total: totalAmount);

  String get paidPercentLabel => '$paidPercent% paid';

  double get balance {
    final rem = totalAmount - actualAmountPaid;
    return rem < 0.005 ? 0.0 : (rem * 100).round() / 100.0;
  }

  // Total commissions across all individual services for this customer
  double get totalEmployeeCommissions =>
      services.fold<double>(0.0, (sum, item) => sum + item.employeeShare);

  double get totalOwnerShare =>
      services.fold<double>(0.0, (sum, item) => sum + item.ownerShare);

  // Service Status: Pending, In Progress, Completed, Released
  String get serviceStatus {
    if (_explicitServiceStatus != null && _explicitServiceStatus!.isNotEmpty) {
      final normalized =
          (_explicitServiceStatus == 'Working' ||
              _explicitServiceStatus == 'In-Progress')
          ? 'In Progress'
          : _explicitServiceStatus!;
      if (normalized.toLowerCase() == 'cancelled') {
        return 'Cancelled';
      }
      if (normalized == 'Pending' && hasMetHalfDownPayment) {
        return 'In Progress';
      }
      return normalized;
    }
    if (!hasMetHalfDownPayment) {
      return 'Pending';
    }
    return 'In Progress';
  }

  set serviceStatus(String status) {
    final normalized = (status == 'Working' || status == 'In-Progress')
        ? 'In Progress'
        : status;
    _explicitServiceStatus = normalized;
    if (normalized == 'Completed' && completedAt == null) {
      completedAt = DateTime.now();
    }
  }

  // Archives are explicit and can only be created after release.
  bool get isAutoArchived {
    return isArchived;
  }

  // Payment Status: Unpaid, Partial, Paid
  String get paymentStatus {
    if (_explicitPaymentStatus != null && _explicitPaymentStatus!.isNotEmpty) {
      return _explicitPaymentStatus!;
    }
    if (actualAmountPaid <= 0) {
      return 'Unpaid';
    }
    if (balance <= 0) {
      return 'Paid';
    }
    return 'Partial';
  }

  set paymentStatus(String status) {
    _explicitPaymentStatus = status;
  }

  // Receipt Ready rule: Service is Completed AND Payment is Paid
  bool get isReceiptReady =>
      serviceStatus == 'Completed' && paymentStatus == 'Paid';

  void recordPayment(
    double amount, {
    String method = 'Cash',
    String note = '',
    DateTime? date,
    String? referenceNumber,
  }) {
    actualAmountPaid = ((actualAmountPaid + amount) * 100).round() / 100.0;
    if (totalAmount > 0 && (totalAmount - actualAmountPaid).abs() < 0.005) {
      actualAmountPaid = (totalAmount * 100).round() / 100.0;
    }
    paymentHistory.insert(
      0,
      PaymentTransaction(
        id: 'txn_${DateTime.now().millisecondsSinceEpoch}',
        amount: amount,
        date: date ?? DateTime.now(),
        referenceNumber: referenceNumber,
        method: method,
        note: note,
      ),
    );

    if (balance <= 0) {
      _explicitPaymentStatus = 'Paid';
    } else {
      _explicitPaymentStatus = 'Partial';
    }

    if ((_explicitServiceStatus == 'Pending' ||
            _explicitServiceStatus == null) &&
        hasMetHalfDownPayment) {
      _explicitServiceStatus = 'Working';
    }
  }

  String get servicesSummary {
    if (services.isEmpty) return 'No services added';
    return services.map((s) => s.name).join(', ');
  }

  String get vehicleDisplay {
    final v = vehicle.isNotEmpty ? vehicle : '$brand $model'.trim();
    if (plateNumber.isNotEmpty) {
      return '$v ($plateNumber)';
    }
    return v.isNotEmpty ? v : 'No vehicle specified';
  }

  // Backwards compatibility getters & setters for code still querying single worker/mechanic:
  String get assignedMechanic {
    final workers = services
        .map((s) => s.assignedEmployee)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    return workers.join(', ');
  }

  set assignedMechanic(String val) {
    if (val.isNotEmpty && services.isNotEmpty) {
      for (final s in services) {
        if (s.assignedEmployee.isEmpty) {
          s.assignedEmployee = val;
        }
      }
    }
  }

  String get mainWorker => assignedMechanic;
  set mainWorker(String val) => assignedMechanic = val;

  Map<String, dynamic> toMap() => {
    'id': id,
    'customer_name': customerName,
    'phone': phone,
    'address': address,
    'brand': brand,
    'model': model,
    'vehicle': vehicle,
    'plate_number': plateNumber,
    'color': color,
    'notes': notes,
    'actual_amount_paid': actualAmountPaid,
    'service_status': serviceStatus,
    'payment_status': paymentStatus,
    'created_at': createdAt.toIso8601String(),
    'booking_date': _formatSqlDate(bookingDate),
    'completed_at': completedAt?.toIso8601String(),
    'is_archived': isArchived,
    'cancel_reason': cancelReason,
    'cancelled_at': cancelledAt?.toIso8601String(),
    'cancelled_by': cancelledBy,
    'services': services.map((s) => s.toMap()).toList(),
    'payment_history': paymentHistory.map((p) => p.toMap()).toList(),
  };

  factory CustomerBooking.fromMap(Map<String, dynamic> map) => CustomerBooking(
    id: map['id']?.toString() ?? '',
    customerName: map['customer_name'] ?? map['customerName'] ?? '',
    phone: map['phone'] ?? '',
    address: map['address'] ?? '',
    brand: map['brand'] ?? '',
    model: map['model'] ?? '',
    vehicle: map['vehicle'],
    plateNumber: map['plate_number'] ?? map['plateNumber'] ?? '',
    color: map['color'] ?? '',
    notes: map['notes'] ?? '',
    actualAmountPaid: (map['actual_amount_paid'] as num?)?.toDouble() ?? 0.0,
    serviceStatus: map['service_status'],
    paymentStatus: map['payment_status'],
    createdAt: map['created_at'] != null
        ? DateTime.tryParse(map['created_at'])
        : null,
    bookingDate: map['booking_date'] != null &&
            map['booking_date'].toString().trim().isNotEmpty
        ? DateTime.tryParse(map['booking_date'].toString().trim())
        : null,
    completedAt: map['completed_at'] != null
        ? DateTime.tryParse(map['completed_at'])
        : null,
    isArchived: map['is_archived'] ?? false,
    cancelReason: map['cancel_reason']?.toString() ?? '',
    cancelledAt: map['cancelled_at'] != null &&
            map['cancelled_at'].toString().trim().isNotEmpty
        ? DateTime.tryParse(map['cancelled_at'].toString().trim())
        : null,
    cancelledBy: map['cancelled_by']?.toString(),
    services:
        (map['services'] as List<dynamic>?)
            ?.map((e) => ServiceItem.fromMap(Map<String, dynamic>.from(e)))
            .toList() ??
        [],
    paymentHistory:
        (map['payment_history'] as List<dynamic>?)
            ?.map(
              (e) => PaymentTransaction.fromMap(Map<String, dynamic>.from(e)),
            )
            .toList() ??
        [],
  );

  CustomerBooking copyWith({
    String? id,
    String? customerName,
    String? phone,
    String? address,
    String? brand,
    String? model,
    String? vehicle,
    String? plateNumber,
    String? color,
    String? notes,
    List<ServiceItem>? services,
    double? actualAmountPaid,
    String? serviceStatus,
    String? paymentStatus,
    List<PaymentTransaction>? paymentHistory,
    DateTime? createdAt,
    DateTime? bookingDate,
    DateTime? completedAt,
    bool? isArchived,
    String? cancelReason,
    DateTime? cancelledAt,
    String? cancelledBy,
  }) {
    return CustomerBooking(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      vehicle: vehicle ?? this.vehicle,
      plateNumber: plateNumber ?? this.plateNumber,
      color: color ?? this.color,
      notes: notes ?? this.notes,
      services: services ?? this.services.map((s) => s.copyWith()).toList(),
      actualAmountPaid: actualAmountPaid ?? this.actualAmountPaid,
      serviceStatus: serviceStatus ?? _explicitServiceStatus,
      paymentStatus: paymentStatus ?? _explicitPaymentStatus,
      paymentHistory: paymentHistory ?? List.from(this.paymentHistory),
      createdAt: createdAt ?? this.createdAt,
      bookingDate: bookingDate ?? this.bookingDate,
      completedAt: completedAt ?? this.completedAt,
      isArchived: isArchived ?? this.isArchived,
      cancelReason: cancelReason ?? this.cancelReason,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      cancelledBy: cancelledBy ?? this.cancelledBy,
    );
  }
}
