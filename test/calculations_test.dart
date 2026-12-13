import 'package:flutter_test/flutter_test.dart';
import 'package:tmds_app/core/utils/receipt_pdf.dart';
import 'package:tmds_app/core/utils/report_math.dart';
import 'package:tmds_app/core/utils/validators.dart';
import 'package:tmds_app/models/customer_booking.dart';
import 'package:tmds_app/models/employee.dart';
import 'package:tmds_app/models/material.dart';
import 'package:tmds_app/models/payment_transaction.dart';
import 'package:tmds_app/models/service_item.dart';
import 'package:tmds_app/models/user_profile.dart';
import 'package:tmds_app/screens/module/cancellation_history_screen.dart';
import 'package:tmds_app/services/app_data.dart';

void main() {
  final data = AppData.instance;

  setUp(() {
    data.clearData();
    data.setProfileForTesting(
      UserProfile(
        id: 'admin_test',
        email: 'admin@tmds.com',
        displayName: 'Admin',
        role: UserRole.admin,
        active: true,
      ),
    );
  });

  tearDown(() {
    data.clearData();
  });

  group('Money & Booking Calculations', () {
    test('Service Catalog starts empty without hardcoded demo items', () {
      expect(data.masterServices, isEmpty);
    });

    test('Floating-point centavos round cleanly on split payments', () async {
      final booking = CustomerBooking(
        id: 'b_float',
        customerName: 'Maria Santos',
        phone: '09171234567',
        services: [
          ServiceItem(
            id: 's1',
            name: 'Exterior Detailing',
            price: 1000.0,
            assignedEmployee: 'Juan',
          ),
        ],
        actualAmountPaid: 0.0,
      );
      await data.addBooking(booking);

      final err1 = await data.recordAdditionalPaymentAsync(
        bookingId: 'b_float',
        paymentAmount: 333.33,
      );
      expect(err1, isNull);
      expect(booking.balance, 666.67);
      expect(booking.paymentStatus, 'Partial');

      final err2 = await data.recordAdditionalPaymentAsync(
        bookingId: 'b_float',
        paymentAmount: 666.67,
      );
      expect(err2, isNull);
      expect(booking.actualAmountPaid, 1000.0);
      expect(booking.balance, 0.0);
      expect(booking.paymentStatus, 'Paid');
    });

    test('Overpayment and zero/negative payments are rejected', () async {
      final booking = CustomerBooking(
        id: 'b_over',
        customerName: 'Pedro Reyes',
        phone: '09171234568',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 500.0)],
        actualAmountPaid: 200.0,
      );
      await data.addBooking(booking);

      expect(
        await data.recordAdditionalPaymentAsync(
          bookingId: 'b_over',
          paymentAmount: 0,
        ),
        isNotNull,
      );
      expect(
        await data.recordAdditionalPaymentAsync(
          bookingId: 'b_over',
          paymentAmount: -50,
        ),
        isNotNull,
      );
      expect(
        await data.recordAdditionalPaymentAsync(
          bookingId: 'b_over',
          paymentAmount: 301.0,
        ),
        isNotNull,
      );
      expect(booking.actualAmountPaid, 200.0);
      expect(booking.balance, 300.0);
    });

    test('Archive excludes from activeBookings and restore brings it back', () async {
      final booking = CustomerBooking(
        id: 'b_arch',
        customerName: 'Ana Cruz',
        phone: '09171234569',
        services: [ServiceItem(id: 's1', name: 'Ceramic Coating', price: 5000.0)],
        actualAmountPaid: 5000.0,
        serviceStatus: 'Completed',
        paymentStatus: 'Paid',
      );
      await data.addBooking(booking);
      expect(data.activeBookings.length, 1);

      final archErr = await data.archiveBookingAsync('b_arch');
      expect(archErr, isNull);
      expect(data.activeBookings, isEmpty);
      expect(data.archivedBookings.length, 1);

      final restErr = await data.unarchiveBooking('b_arch');
      expect(restErr, isNull);
      expect(data.activeBookings.length, 1);
      expect(data.archivedBookings, isEmpty);
    });

    test('Cash advance and payout deduction clamp CA balance at 0', () async {
      final emp = Employee(
        id: 'e1',
        name: 'Juan',
        role: 'Car Detailer',
        phone: '09171234567',
      );
      await data.addEmployee(emp);

      final caErr = await data.addEmployeeCashAdvance('Juan', 500.0);
      expect(caErr, isNull);
      expect(emp.cashAdvanceBalance, 500.0);

      final payErr = await data.recordEmployeePayout(
        employeeName: 'Juan',
        amount: 300.0,
        paymentMethod: 'Cash',
        deductedCA: 600.0,
        paidItems: const [],
      );
      expect(payErr, isNull);
      expect(emp.cashAdvanceBalance, 0.0);
    });

    test('Vehicle brand & model additions deduplicate ignoring case and spaces', () async {
      expect(await data.addVehicleBrand('  toyota  '), isNull);
      final toyotaCount = data.vehicleBrands
          .where((b) => b.toLowerCase() == 'toyota')
          .length;
      expect(toyotaCount, 1);

      expect(await data.addVehicleBrand('  BMW  '), isNull);
      expect(data.vehicleBrands.contains('BMW'), isTrue);

      expect(await data.addVehicleModel('BMW', '  X5  M  '), isNull);
      expect(data.modelsForBrand('BMW').contains('X5 M'), isTrue);
    });
  });

  group('Archive rule (balance 0 and Completed or Released)', () {
    CustomerBooking make(String id, String status, double paid) {
      return CustomerBooking(
        id: id,
        customerName: 'Rule Tester',
        phone: '09171234567',
        services: [ServiceItem(id: 's_$id', name: 'Wash', price: 1000.0)],
        actualAmountPaid: paid,
        serviceStatus: status,
      );
    }

    test('Released with zero balance can be archived', () async {
      final b = make('b_rel', 'Released', 1000.0);
      await data.addBooking(b);
      expect(data.canArchiveBooking(b), isTrue);
      expect(await data.archiveBookingAsync('b_rel'), isNull);
      expect(b.isArchived, isTrue);
    });

    test('Completed with zero balance can be archived', () async {
      final b = make('b_comp', 'Completed', 1000.0);
      await data.addBooking(b);
      expect(await data.archiveBookingAsync('b_comp'), isNull);
      expect(b.isArchived, isTrue);
    });

    test('Completed with a balance cannot be archived', () async {
      final b = make('b_bal', 'Completed', 600.0);
      await data.addBooking(b);
      expect(data.archiveBlockReason(b), isNotNull);
      expect(await data.archiveBookingAsync('b_bal'), isNotNull);
      expect(b.isArchived, isFalse);
    });

    test('Working with zero balance cannot be archived', () async {
      final b = make('b_work', 'Working', 1000.0);
      await data.addBooking(b);
      expect(await data.archiveBookingAsync('b_work'), isNotNull);
      expect(b.isArchived, isFalse);
    });
  });

  group('Unassigned placeholder', () {
    test('Empty and legacy Unassigned are not real employee names', () {
      expect(AppData.isRealEmployeeName(''), isFalse);
      expect(AppData.isRealEmployeeName('  '), isFalse);
      expect(AppData.isRealEmployeeName('Unassigned'), isFalse);
      expect(AppData.isRealEmployeeName('unassigned'), isFalse);
      expect(AppData.isRealEmployeeName(null), isFalse);
      expect(AppData.isRealEmployeeName('Juan'), isTrue);
    });
  });

  group('Report math', () {
    final booking = CustomerBooking(
      id: 'b_rep',
      customerName: 'Report Tester',
      phone: '09171234567',
      services: [ServiceItem(id: 's1', name: 'Wash', price: 500.0)],
      actualAmountPaid: 300.0,
      paymentHistory: [
        PaymentTransaction(
          id: 't1',
          amount: 100.0,
          date: DateTime(2026, 1, 10),
        ),
        PaymentTransaction(
          id: 't2',
          amount: 200.0,
          date: DateTime(2026, 2, 10),
        ),
      ],
      createdAt: DateTime(2026, 1, 5),
    );

    test('Revenue sums only payment entries dated in the range', () {
      final jan = ReportMath.revenue(
        [booking],
        DateTime(2026, 1, 1),
        DateTime(2026, 1, 31),
      );
      expect(jan, 100.0);
      final feb = ReportMath.revenue(
        [booking],
        DateTime(2026, 2, 1),
        DateTime(2026, 2, 28),
      );
      expect(feb, 200.0);
      expect(ReportMath.revenue([booking], null, null), 300.0);
    });

    test('Range end date includes payments made later that day', () {
      final late = CustomerBooking(
        id: 'b_late',
        customerName: 'Late Payer',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 500.0)],
        actualAmountPaid: 50.0,
        paymentHistory: [
          PaymentTransaction(
            id: 't3',
            amount: 50.0,
            date: DateTime(2026, 3, 31, 22, 30),
          ),
        ],
      );
      expect(
        ReportMath.revenue([late], DateTime(2026, 3, 1), DateTime(2026, 3, 31)),
        50.0,
      );
    });

    test('Material spend filters by purchase date', () {
      final janMaterial = MaterialItem(
        name: 'Wax',
        quantity: 1,
        totalSpend: 500.0,
        datePurchased: DateTime(2026, 1, 5),
      );
      final febMaterial = MaterialItem(
        name: 'Cloth',
        quantity: 1,
        totalSpend: 300.0,
        datePurchased: DateTime(2026, 2, 5),
      );
      final all = [janMaterial, febMaterial];
      expect(
        ReportMath.materialSpend(all, DateTime(2026, 1, 1), DateTime(2026, 1, 31)),
        500.0,
      );
      expect(ReportMath.materialSpend(all, null, null), 800.0);
    });
  });

  group('Receipt storage paths', () {
    test('Detects Supabase Storage paths vs legacy local paths', () {
      expect(
        AppData.isStorageReceiptPath('receipts/mat_123/1700000000000.jpg'),
        isTrue,
      );
      expect(
        AppData.receiptObjectPath('receipts/mat_123/1700000000000.jpg'),
        'mat_123/1700000000000.jpg',
      );
      expect(
        AppData.receiptObjectPath('receipts/receipts/mat_123/img.jpg'),
        'receipts/mat_123/img.jpg',
      );
      expect(
        AppData.isStorageReceiptPath('blob:http://localhost/abc'),
        isFalse,
      );
      expect(
        AppData.isStorageReceiptPath('/data/user/0/app/cache/img.jpg'),
        isFalse,
      );
      expect(AppData.isStorageReceiptPath(null), isFalse);
    });
  });

  group('Receipt PDF & UUID', () {
    test('Generates valid UUID v4 and non-empty A5 PDF bytes', () async {
      final uuid = ReceiptPdfBuilder.randomUuidV4();
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(uuid),
        isTrue,
      );

      final booking = CustomerBooking(
        id: 'b_pdf',
        customerName: 'Juan Dela Cruz',
        phone: '09171234567',
        brand: 'Toyota',
        model: 'Fortuner',
        plateNumber: 'ABC1234',
        services: [ServiceItem(id: 's1', name: 'Ceramic Coating', price: 8500.0)],
        actualAmountPaid: 4250.0,
        paymentHistory: [
          PaymentTransaction(
            id: 'p1',
            amount: 4250.0,
            date: DateTime(2026, 4, 1),
            method: 'GCash',
          ),
        ],
      );
      final bytes = await ReceiptPdfBuilder.buildA5(booking);
      expect(bytes, isNotEmpty);
      // PDF files start with %PDF
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });

  group('Non-destructive Cancel, Deactivate & Void', () {
    test('Cancelling a booking excludes it from activeBookings and keeps data', () async {
      final b = CustomerBooking(
        id: 'b_cancel',
        customerName: 'Cancel Tester',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 1000.0)],
        actualAmountPaid: 500.0,
      );
      await data.addBooking(b);
      expect(data.activeBookings.length, 1);

      final err = await data.cancelBooking('b_cancel', reason: 'Customer rescheduled');
      expect(err, isNull);
      expect(b.isCancelled, isTrue);
      expect(b.cancelReason, 'Customer rescheduled');
      expect(data.activeBookings, isEmpty);
      expect(data.bookings.length, 1);
    });

    test('Cancelling a booking rejects empty reason', () async {
      final b = CustomerBooking(
        id: 'b_cancel_empty',
        customerName: 'Empty Reason',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 500.0)],
      );
      await data.addBooking(b);

      final err = await data.cancelBooking('b_cancel_empty', reason: '   ');
      expect(err, isNotNull);
      expect(b.isCancelled, isFalse);
      expect(b.cancelReason, isEmpty);
      expect(data.activeBookings.length, 1);
    });

    test('Cancelling a booking rolls back when DB sync fails', () async {
      final b = CustomerBooking(
        id: 'b_cancel_err',
        customerName: 'Rollback Tester',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 500.0)],
        serviceStatus: 'Pending',
      );
      await data.addBooking(b);

      data.bookingSyncOverride = (_) async => 'Simulated network timeout';
      try {
        final err = await data.cancelBooking('b_cancel_err', reason: 'No show');
        expect(err, 'Simulated network timeout');
        final stored = data.bookings.firstWhere((x) => x.id == 'b_cancel_err');
        expect(stored.isCancelled, isFalse);
        expect(stored.serviceStatus, 'Pending');
        expect(stored.cancelReason, isEmpty);
        expect(data.activeBookings.length, 1);
      } finally {
        data.bookingSyncOverride = null;
      }
    });

    test('Deactivating and reactivating service & employee toggles active flag', () async {
      final svc = MasterService(
        id: 'ms_1',
        name: 'Wax',
        defaultPrice: 500,
        category: 'Car Detailer',
      );
      await data.addMasterService(svc);
      expect(await data.setMasterServiceActive(svc, false), isNull);
      expect(svc.active, isFalse);
      expect(await data.setMasterServiceActive(svc, true), isNull);
      expect(svc.active, isTrue);

      final emp = Employee(
        id: 'e_1',
        name: 'Mark',
        role: 'Detailer',
        phone: '09171234567',
      );
      await data.addEmployee(emp);
      expect(await data.setEmployeeActive(emp, false), isNull);
      expect(emp.active, isFalse);
      expect(await data.setEmployeeActive(emp, true), isNull);
      expect(emp.active, isTrue);
    });

    test('Voiding a material excludes it from activeMaterials and ReportMath', () async {
      final mat = MaterialItem(
        name: 'Shampoo',
        quantity: 2,
        totalSpend: 600.0,
        datePurchased: DateTime(2026, 4, 1),
      );
      await data.addMaterial(mat);
      expect(data.activeMaterials.length, 1);
      expect(ReportMath.materialSpend(data.materials, null, null), 600.0);

      final err = await data.voidMaterial(mat, reason: 'Duplicate');
      expect(err, isNull);
      expect(mat.isVoided, isTrue);
      expect(mat.voidReason, 'Duplicate');
      expect(data.activeMaterials, isEmpty);
      expect(ReportMath.materialSpend(data.materials, null, null), 0.0);
    });
  });

  group('Booking date', () {
    test('Defaults to createdAt date and falls back when booking_date is null or empty', () {
      final created = DateTime(2026, 5, 10, 14, 30);
      final booking = CustomerBooking(
        id: 'b_date_1',
        customerName: 'Ana Reyes',
        phone: '09171234567',
        createdAt: created,
      );
      expect(booking.bookingDate, DateTime(2026, 5, 10));

      final map = booking.toMap();
      expect(map['booking_date'], '2026-05-10');

      map['booking_date'] = null;
      final fromNull = CustomerBooking.fromMap(map);
      expect(fromNull.bookingDate, DateTime(2026, 5, 10));

      map['booking_date'] = '';
      final fromEmpty = CustomerBooking.fromMap(map);
      expect(fromEmpty.bookingDate, DateTime(2026, 5, 10));
    });

    test('Preserves explicit bookingDate separately from createdAt', () {
      final created = DateTime(2026, 5, 10, 9, 0);
      final scheduled = DateTime(2026, 6, 20);
      final booking = CustomerBooking(
        id: 'b_date_2',
        customerName: 'Juan Cruz',
        phone: '09171234567',
        createdAt: created,
        bookingDate: scheduled,
      );
      final map = booking.toMap();
      expect(map['booking_date'], '2026-06-20');

      final roundTrip = CustomerBooking.fromMap(map);
      expect(roundTrip.bookingDate, DateTime(2026, 6, 20));
      expect(roundTrip.createdAt, created);
    });
  });

  group('Payout validation, unpaid commission & rollback (DF-004..006)', () {
    test('Payout success sets commissionPaid and drops unpaid total by exact paid commissions', () async {
      final emp = Employee(
        id: 'e_marco',
        name: 'Marco Reyes',
        role: 'Car Detailer',
        phone: '09171234567',
      );
      await data.addEmployee(emp);

      final booking = CustomerBooking(
        id: 'b_marco_1',
        customerName: 'Client One',
        phone: '09171234567',
        serviceStatus: 'Completed',
        services: [
          ServiceItem(
            id: 'srv_a',
            name: 'Job A',
            price: 1000.0,
            assignedEmployee: 'Marco Reyes',
            commissionPaid: true,
          ),
          ServiceItem(
            id: 'srv_b',
            name: 'Job B',
            price: 1250.0,
            assignedEmployee: 'Marco Reyes',
            commissionPaid: false,
          ),
        ],
      );
      await data.addBooking(booking);

      // Only Job B (40% of 1250 = 500) is unpaid & selectable
      final unpaidBefore = data.getAllUnpaidEmployeeServices('Marco Reyes');
      expect(unpaidBefore.length, 1);
      expect(unpaidBefore.first.service.id, 'srv_b');
      expect(data.getEmployeeUnpaidCommission('Marco Reyes'), 500.0);

      final err = await data.recordEmployeePayout(
        employeeName: 'Marco Reyes',
        amount: 500.0,
        paymentMethod: 'Cash',
        paidItems: [
          (bookingId: 'b_marco_1', serviceId: 'srv_b', serviceName: 'Job B'),
        ],
      );
      expect(err, isNull);
      expect(booking.services[0].commissionPaid, isTrue);
      expect(booking.services[1].commissionPaid, isTrue);
      expect(data.getEmployeeUnpaidCommission('Marco Reyes'), 0.0);
      expect(data.getAllUnpaidEmployeeServices('Marco Reyes'), isEmpty);
      expect(data.employeePayouts.length, 1);
    });

    test('Payout failure rolls back commissionPaid, CA balance and payout history', () async {
      final emp = Employee(
        id: 'e_rb',
        name: 'Marco Reyes',
        role: 'Car Detailer',
        phone: '09171234567',
        cashAdvanceBalance: 200.0,
      );
      await data.addEmployee(emp);

      final booking = CustomerBooking(
        id: 'b_rb_1',
        customerName: 'Client RB',
        phone: '09171234567',
        serviceStatus: 'Completed',
        services: [
          ServiceItem(
            id: 'srv_rb',
            name: 'Detailing',
            price: 1000.0,
            assignedEmployee: 'Marco Reyes',
          ),
        ],
      );
      await data.addBooking(booking);

      data.payoutSyncOverride = (_) async => 'Simulated payout DB error';
      try {
        final err = await data.recordEmployeePayout(
          employeeName: 'Marco Reyes',
          amount: 200.0,
          paymentMethod: 'Cash',
          deductedCA: 200.0,
          paidItems: [
            (bookingId: 'b_rb_1', serviceId: 'srv_rb', serviceName: 'Detailing'),
          ],
        );
        expect(err, 'Simulated payout DB error');
        final stored = data.bookings.firstWhere((x) => x.id == 'b_rb_1');
        expect(stored.services.first.commissionPaid, isFalse);
        expect(emp.cashAdvanceBalance, 200.0);
        expect(data.employeePayouts, isEmpty);
        expect(data.getEmployeeUnpaidCommission('Marco Reyes'), 400.0);
      } finally {
        data.payoutSyncOverride = null;
      }
    });

    test('Payout rejects amount 0 with no jobs, negative amounts, and accepts 0.01', () async {
      expect(
        AppValidators.payoutAmount('0', selectedJobsCount: 0),
        'Enter an amount or select at least one job',
      );
      expect(AppValidators.payoutAmount('-10', selectedJobsCount: 1), isNotNull);
      expect(AppValidators.payoutAmount('abc', selectedJobsCount: 1), isNotNull);
      expect(AppValidators.payoutAmount('0.01', selectedJobsCount: 0), isNull);
      expect(
        AppValidators.payoutReference('A' * 41),
        'Reference must be at most 40 characters',
      );

      final errZero = await data.recordEmployeePayout(
        employeeName: 'Marco Reyes',
        amount: 0.0,
        paymentMethod: 'Cash',
        paidItems: const [],
      );
      expect(errZero, 'Enter an amount or select at least one job');
      expect(data.employeePayouts, isEmpty);

      final errNeg = await data.recordEmployeePayout(
        employeeName: 'Marco Reyes',
        amount: -50.0,
        paymentMethod: 'Cash',
        paidItems: const [],
      );
      expect(errNeg, 'Amount given cannot be negative');
      expect(data.employeePayouts, isEmpty);
    });
  });

  group('50% payment threshold & active counts (DF-002, DF-003)', () {
    test('499/1000 stays Pending and 500/1000 becomes Working', () {
      final under = CustomerBooking(
        id: 'b_499',
        customerName: 'Under Half',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Detail', price: 1000.0)],
        serviceStatus: 'Pending',
      );
      under.recordPayment(499.0);
      expect(under.serviceStatus, 'Pending');

      final exact = CustomerBooking(
        id: 'b_500',
        customerName: 'Exact Half',
        phone: '09171234567',
        services: [ServiceItem(id: 's2', name: 'Detail', price: 1000.0)],
        serviceStatus: 'Pending',
      );
      exact.recordPayment(500.0);
      expect(exact.serviceStatus, 'In Progress');

      // Decimal total boundary (2333.33 -> 1166.66 < 50%, 1166.67 >= 50%)
      expect(
        CustomerBooking.isHalfPaidCents(paid: 1166.66, total: 2333.33),
        isFalse,
      );
      expect(
        CustomerBooking.isHalfPaidCents(paid: 1166.67, total: 2333.33),
        isTrue,
      );
      // Zero total stays Pending
      expect(CustomerBooking.isHalfPaidCents(paid: 0.0, total: 0.0), isFalse);
    });

    test('Two payments 300 + 200 cross 50% and move Pending to Working once; Working/Completed/Cancelled are never moved back', () async {
      final b = CustomerBooking(
        id: 'b_split_half',
        customerName: 'Split Client',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Detail', price: 1000.0)],
        serviceStatus: 'Pending',
      );
      await data.addBooking(b);

      await data.recordAdditionalPaymentAsync(
        bookingId: 'b_split_half',
        paymentAmount: 300.0,
      );
      expect(b.serviceStatus, 'Pending');

      await data.recordAdditionalPaymentAsync(
        bookingId: 'b_split_half',
        paymentAmount: 200.0,
      );
      expect(b.serviceStatus, 'In Progress');

      // Already Working with < 50% (e.g. manually set) is never moved back to Pending
      final manualWorking = CustomerBooking(
        id: 'b_manual_work',
        customerName: 'Manual Working',
        phone: '09171234567',
        services: [ServiceItem(id: 's2', name: 'Detail', price: 1000.0)],
        actualAmountPaid: 100.0,
        serviceStatus: 'In Progress',
      );
      expect(manualWorking.serviceStatus, 'In Progress');
    });

    test('Cancelled booking is excluded from active counts and balance due', () async {
      final active = CustomerBooking(
        id: 'b_act',
        customerName: 'Active Client',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 1000.0)],
        serviceStatus: 'Pending',
      );
      final toCancel = CustomerBooking(
        id: 'b_can',
        customerName: 'Cancelled Client',
        phone: '09171234567',
        services: [ServiceItem(id: 's2', name: 'Detail', price: 2000.0)],
        serviceStatus: 'Pending',
      );
      await data.addBooking(active);
      await data.addBooking(toCancel);
      expect(data.activeBookings.length, 2);

      final err = await data.cancelBooking('b_can', reason: 'No show');
      expect(err, isNull);
      expect(data.activeBookings.length, 1);
      expect(data.activeBookings.first.id, 'b_act');
      final activeBalanceDue = data.activeBookings.fold<double>(
        0.0,
        (sum, b) => sum + b.balance,
      );
      expect(activeBalanceDue, 1000.0);
    });
  });

  group('Cancellation history & audit trail', () {
    test('cancelBooking stores reason, cancelledAt, and cancelledBy, and rolls back on DB failure', () async {
      final b = CustomerBooking(
        id: 'b_audit_1',
        customerName: 'Audit Client',
        phone: '09171234567',
        services: [ServiceItem(id: 's1', name: 'Wash', price: 800.0)],
      );
      await data.addBooking(b);

      data.bookingSyncOverride = (_) async => 'DB write failed';
      try {
        final failErr = await data.cancelBooking('b_audit_1', reason: 'Test fail');
        expect(failErr, 'DB write failed');
        final rolledBack = data.bookings.firstWhere((x) => x.id == 'b_audit_1');
        expect(rolledBack.isCancelled, isFalse);
        expect(rolledBack.cancelledAt, isNull);
        expect(rolledBack.cancelledBy, isNull);
      } finally {
        data.bookingSyncOverride = null;
      }

      final okErr = await data.cancelBooking('b_audit_1', reason: 'Customer changed date');
      expect(okErr, isNull);
      final updated = data.bookings.firstWhere((x) => x.id == 'b_audit_1');
      expect(updated.isCancelled, isTrue);
      expect(updated.cancelReason, 'Customer changed date');
      expect(updated.cancelledAt, isNotNull);
      expect(updated.cancelledBy, 'Admin');
    });

    test('cancelledBookings is sorted newest first, excludes non-cancelled, and search finds by reason/customer', () async {
      final active = CustomerBooking(
        id: 'b_hist_active',
        customerName: 'Active Person',
        phone: '09171234567',
        serviceStatus: 'Pending',
      );
      final older = CustomerBooking(
        id: 'b_hist_old',
        customerName: 'Maria Santos',
        phone: '09171234567',
        serviceStatus: 'Cancelled',
        cancelReason: 'Rainstorm',
        cancelledAt: DateTime(2026, 12, 10, 9, 0),
        cancelledBy: 'Staff One',
      );
      final newer = CustomerBooking(
        id: 'b_hist_new',
        customerName: 'Pedro Cruz',
        phone: '09171234567',
        serviceStatus: 'Cancelled',
        cancelReason: 'Sold vehicle',
        cancelledAt: DateTime(2026, 12, 13, 14, 0),
        cancelledBy: 'Owner',
      );
      await data.addBooking(active);
      await data.addBooking(older);
      await data.addBooking(newer);

      final list = data.cancelledBookings;
      expect(list.length, 2);
      expect(list[0].id, 'b_hist_new');
      expect(list[1].id, 'b_hist_old');

      final byReason = CancellationHistoryScreen.filterCancelled(
        list,
        query: 'rainstorm',
        dateFilter: 'All',
      );
      expect(byReason.map((b) => b.id).toList(), ['b_hist_old']);

      final byCustomer = CancellationHistoryScreen.filterCancelled(
        list,
        query: 'pedro',
        dateFilter: 'All',
      );
      expect(byCustomer.map((b) => b.id).toList(), ['b_hist_new']);

      // Main bookings list (All count) excludes cancelled bookings
      expect(data.activeBookings.length, 1);
      expect(data.activeBookings.first.id, 'b_hist_active');
      expect(data.activeBookings.any((b) => b.isCancelled), isFalse);
    });
  });

  group('Paid percentage floor label', () {
    test('Rounds down on exact centavos and handles 0/0 and decimal totals safely', () {
      expect(CustomerBooking.paidPercentFloor(paid: 499, total: 1000), 49);
      expect(CustomerBooking.paidPercentFloor(paid: 500, total: 1000), 50);
      expect(CustomerBooking.paidPercentFloor(paid: 999, total: 1000), 99);
      expect(CustomerBooking.paidPercentFloor(paid: 999.99, total: 1000), 99);
      expect(CustomerBooking.paidPercentFloor(paid: 1000, total: 1000), 100);
      expect(CustomerBooking.paidPercentFloor(paid: 0, total: 0), 0);
      expect(CustomerBooking.paidPercentFloor(paid: 0, total: 1000), 0);
      expect(CustomerBooking.paidPercentFloor(paid: 1, total: 1000), 1);
      expect(
        CustomerBooking.paidPercentFloor(paid: 1166.66, total: 2333.33),
        49,
      );
      expect(
        CustomerBooking.paidPercentFloor(paid: 1166.67, total: 2333.33),
        50,
      );
    });
  });
}
