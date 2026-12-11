import 'package:flutter_test/flutter_test.dart';
import 'package:tmds_app/models/customer_booking.dart';
import 'package:tmds_app/models/employee.dart';
import 'package:tmds_app/models/service_item.dart';
import 'package:tmds_app/models/user_profile.dart';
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
}
