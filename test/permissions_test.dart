import 'package:flutter_test/flutter_test.dart';
import 'package:tmds_app/models/customer_booking.dart';
import 'package:tmds_app/models/employee.dart';
import 'package:tmds_app/models/material.dart';
import 'package:tmds_app/models/service_item.dart';
import 'package:tmds_app/models/user_profile.dart';
import 'package:tmds_app/services/app_data.dart';

void main() {
  final data = AppData.instance;

  setUp(() {
    data.clearData();
  });

  group('UserProfile & AccessLevel', () {
    test('fromMap and toMap parse role, active, and permissionRows', () {
      final profile = UserProfile.fromMap(
        {
          'id': 'u1',
          'email': 'staff@tmds.com',
          'display_name': 'Staff One',
          'role': 'staff',
          'active': true,
        },
        permissionRows: [
          {'module': 'bookings', 'level': 'edit'},
          {'module': 'payments', 'level': 'view'},
          {'module': 'materials', 'level': 'none'},
        ],
      );

      expect(profile.isAdmin, isFalse);
      expect(profile.canView(AppModuleKey.bookings), isTrue);
      expect(profile.canEdit(AppModuleKey.bookings), isTrue);
      expect(profile.canView(AppModuleKey.payments), isTrue);
      expect(profile.canEdit(AppModuleKey.payments), isFalse);
      expect(profile.canView(AppModuleKey.materials), isFalse);
      expect(profile.canEdit(AppModuleKey.materials), isFalse);
      expect(profile.canView(AppModuleKey.reports), isFalse);

      final map = profile.toMap();
      expect(map['display_name'], 'Staff One');
      expect(map['role'], 'staff');
      expect(map['active'], isTrue);
    });

    test('admin always has full view and edit access when active', () {
      const admin = UserProfile(
        id: 'a1',
        email: 'admin@tmds.com',
        displayName: 'Owner',
        role: UserRole.admin,
        active: true,
      );
      data.setProfileForTesting(admin);

      expect(data.isAdmin, isTrue);
      for (final mod in AppModuleKey.values) {
        expect(data.canView(mod), isTrue);
        expect(data.canEdit(mod), isTrue);
      }
    });

    test('null profile has no access', () {
      data.setProfileForTesting(null);

      expect(data.isAdmin, isFalse);
      for (final mod in AppModuleKey.values) {
        expect(data.canView(mod), isFalse);
        expect(data.canEdit(mod), isFalse);
      }
    });

    test('inactive user (even admin) has no access', () {
      const inactiveAdmin = UserProfile(
        id: 'a2',
        email: 'inactive@tmds.com',
        displayName: 'Inactive Admin',
        role: UserRole.admin,
        active: false,
        permissions: {AppModuleKey.bookings: AccessLevel.edit},
      );
      data.setProfileForTesting(inactiveAdmin);

      expect(data.isAdmin, isFalse);
      for (final mod in AppModuleKey.values) {
        expect(data.canView(mod), isFalse);
        expect(data.canEdit(mod), isFalse);
      }
    });
  });

  group('AppData mutation guards', () {
    CustomerBooking sampleBooking(String id) => CustomerBooking(
      id: id,
      customerName: 'Juan Dela Cruz',
      phone: '09171234567',
      vehicle: 'Toyota Vios',
      services: [
        ServiceItem(
          id: 'srv_1',
          name: 'Wash',
          price: 1000,
          assignedEmployee: 'Pedro',
        ),
      ],
    );

    test('blocks all writes when user only has View permission', () {
      const viewOnlyStaff = UserProfile(
        id: 's1',
        email: 'viewer@tmds.com',
        displayName: 'Viewer',
        role: UserRole.staff,
        active: true,
        permissions: {
          AppModuleKey.dashboard: AccessLevel.view,
          AppModuleKey.bookings: AccessLevel.view,
          AppModuleKey.payments: AccessLevel.view,
          AppModuleKey.archives: AccessLevel.view,
          AppModuleKey.employees: AccessLevel.view,
          AppModuleKey.materials: AccessLevel.view,
          AppModuleKey.reports: AccessLevel.view,
          AppModuleKey.services: AccessLevel.view,
        },
      );
      data.setProfileForTesting(viewOnlyStaff);

      data.addBooking(sampleBooking('b1'));
      expect(data.bookings, isEmpty);
      expect(data.lastPermissionError, isNotNull);

      final payErr = data.recordAdditionalPayment(
        bookingId: 'b1',
        paymentAmount: 500,
      );
      expect(payErr, isNotNull);

      final statusErr = data.updateBookingServiceStatus('b1', 'Completed');
      expect(statusErr, isNotNull);

      expect(data.archiveBooking('b1'), isFalse);

      data.addEmployee(Employee(name: 'Pedro', role: 'Detailer', phone: ''));
      expect(data.employees, isEmpty);

      data.addMaterial(MaterialItem(name: 'Wax', totalSpend: 500, quantity: 1));
      expect(data.materials, isEmpty);

      final initialSvcCount = data.masterServices.length;
      data.addMasterService(
        MasterService(
          id: 'ms_test',
          name: 'Test Service',
          defaultPrice: 100,
          category: 'Car Detailer',
        ),
      );
      expect(data.masterServices.length, initialSvcCount);
    });

    test('allows writes for modules with Edit while blocking others', () {
      const cashier = UserProfile(
        id: 's2',
        email: 'cashier@tmds.com',
        displayName: 'Cashier',
        role: UserRole.staff,
        active: true,
        permissions: {
          AppModuleKey.bookings: AccessLevel.edit,
          AppModuleKey.payments: AccessLevel.edit,
          AppModuleKey.materials: AccessLevel.none,
        },
      );
      data.setProfileForTesting(cashier);

      final b = sampleBooking('b_ok');
      data.addBooking(b);
      expect(data.bookings.length, 1);
      expect(data.lastPermissionError, isNull);

      final payErr = data.recordAdditionalPayment(
        bookingId: 'b_ok',
        paymentAmount: 500,
      );
      expect(payErr, isNull);
      expect(data.bookings.first.actualAmountPaid, 500);

      // Materials is None -> blocked
      data.addMaterial(MaterialItem(name: 'Soap', totalSpend: 200, quantity: 1));
      expect(data.materials, isEmpty);
      expect(data.lastPermissionError, isNotNull);

      // Archives is None -> unarchive blocked
      data.unarchiveBooking('b_ok');
      expect(data.lastPermissionError, isNotNull);
    });
  });
}
