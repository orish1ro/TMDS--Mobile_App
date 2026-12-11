import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:tmds_app/core/utils/currency_format.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/customer.dart';
import '../models/customer_booking.dart';
import '../models/employee.dart';
import '../models/employee_payout.dart';
import '../models/material.dart';
import '../models/payment.dart';
import '../models/service_item.dart';
import '../models/user_profile.dart';

class MasterService {
  MasterService({
    required this.id,
    required this.name,
    required this.defaultPrice,
    required this.category,
    this.description = '',
  });

  final String id;
  final String name;
  final double defaultPrice;
  final String category; // e.g. 'Detailer', 'Painter', 'Technician'
  final String description;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'default_price': defaultPrice,
    'category': category,
    'description': description,
  };

  factory MasterService.fromMap(Map<String, dynamic> map) => MasterService(
    id: map['id']?.toString() ?? '',
    name: map['name'] ?? '',
    defaultPrice: (map['default_price'] as num?)?.toDouble() ?? 0.0,
    category: map['category'] ?? '',
    description: map['description'] ?? '',
  );
}

class AppData extends ChangeNotifier with WidgetsBindingObserver {
  bool isLoading = true;
  UserProfile? currentProfile;
  String? lastPermissionError;
  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeDebounce;
  bool _isRefreshing = false;
  bool _refreshQueued = false;

  AppData._() {
    _initMasterServices();
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // Safe when running pure unit tests without WidgetsFlutterBinding.
    }
  }
  static final instance = AppData._();

  bool get isAdmin => currentProfile?.isAdmin ?? false;

  bool canView(AppModuleKey module) =>
      currentProfile?.canView(module) ?? false;

  bool canEdit(AppModuleKey module) =>
      currentProfile?.canEdit(module) ?? false;

  @visibleForTesting
  void setProfileForTesting(UserProfile? profile) {
    currentProfile = profile;
    lastPermissionError = null;
    isLoading = false;
    notifyListeners();
  }

  bool _requireEdit(AppModuleKey module, [String? action]) {
    if (canEdit(module)) {
      lastPermissionError = null;
      return true;
    }
    lastPermissionError =
        'You do not have permission to ${action ?? 'edit ${module.label}'}.';
    return false;
  }

  bool _requireAnyEdit(List<AppModuleKey> modules, String action) {
    if (modules.any(canEdit)) {
      lastPermissionError = null;
      return true;
    }
    lastPermissionError = 'You do not have permission to $action.';
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshFromSupabaseSilent();
    }
  }

  @override
  void dispose() {
    _stopRealtimeSubscriptions();
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    super.dispose();
  }

  Future<void> refreshCurrentProfile({bool notify = true}) async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        currentProfile = null;
        if (notify) notifyListeners();
        return;
      }

      final profileRow = await client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (profileRow == null) {
        currentProfile = null;
        if (notify) notifyListeners();
        return;
      }

      final permRows = await client
          .from('module_permissions')
          .select()
          .eq('user_id', user.id);

      currentProfile = UserProfile.fromMap(
        profileRow,
        permissionRows: permRows
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
      );
      if (notify) notifyListeners();
    } catch (_) {
      // Keep existing state or leave null on transient errors.
    }
  }

  Future<void> refreshFromSupabaseSilent() =>
      initializeFromSupabase(silent: true);

  Future<void> initializeFromSupabase({bool silent = false}) async {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      isLoading = false;
      notifyListeners();
      return;
    }
    if (client.auth.currentUser == null) {
      _stopRealtimeSubscriptions();
      currentProfile = null;
      isLoading = false;
      notifyListeners();
      return;
    }

    if (_isRefreshing) {
      _refreshQueued = true;
      return;
    }
    _isRefreshing = true;

    if (!silent) {
      isLoading = true;
      notifyListeners();
    }
    try {
      await refreshCurrentProfile(notify: false);
      if (currentProfile == null || !currentProfile!.active) {
        _stopRealtimeSubscriptions();
        bookings.clear();
        customers.clear();
        materials.clear();
        payments.clear();
        employeePayouts.clear();
        employees.clear();
        isLoading = false;
        notifyListeners();
        return;
      }

      // Load bookings
      try {
        final bRes = await client.from('bookings').select();
        bookings.clear();
        for (final map in bRes) {
          bookings.add(CustomerBooking.fromMap(map));
        }
      } catch (_) {
        if (!silent) bookings.clear();
      }

      // Load employees
      try {
        final eRes = await client.from('employees').select();
        employees.clear();
        for (final map in eRes) {
          employees.add(Employee.fromMap(map));
        }
      } catch (_) {
        if (!silent) employees.clear();
      }

      // Load materials
      try {
        final mRes = await client.from('materials').select();
        materials.clear();
        for (final map in mRes) {
          materials.add(MaterialItem.fromMap(map));
        }
      } catch (_) {
        if (!silent) materials.clear();
      }

      // Load payouts
      try {
        final pRes = await client.from('employee_payouts').select();
        employeePayouts.clear();
        for (final map in pRes) {
          employeePayouts.add(EmployeePayout.fromMap(map));
        }
      } catch (_) {
        if (!silent) employeePayouts.clear();
      }

      // Load master services if table exists
      try {
        final msRes = await client.from('master_services').select();
        if (msRes.isNotEmpty) {
          masterServices.clear();
          for (final map in msRes) {
            masterServices.add(MasterService.fromMap(map));
          }
        }
      } catch (_) {
        // Keep seeded defaults or empty when denied.
      }

      // Populate customers & payments derived from bookings
      customers.clear();
      payments.clear();
      for (final booking in bookings) {
        customers.add(
          Customer(
            id: booking.id,
            name: booking.customerName,
            phone: booking.phone,
            address: booking.address,
            vehicle: booking.vehicleDisplay,
            plateNumber: booking.plateNumber,
            color: booking.color,
            notes: booking.notes,
          ),
        );
        payments.add(
          Payment(
            id: 'payment-${booking.id}',
            bookingId: booking.id,
            customer: booking.customerName,
            service: booking.servicesSummary,
            total: booking.totalAmount,
            paid: booking.actualAmountPaid,
          ),
        );
      }

      _startRealtimeSubscriptions();
    } catch (e) {
      debugPrint('Supabase initialize overall error: $e');
    } finally {
      _isRefreshing = false;
    }
    isLoading = false;
    notifyListeners();

    if (_refreshQueued) {
      _refreshQueued = false;
      unawaited(refreshFromSupabaseSilent());
    }
  }

  void _startRealtimeSubscriptions() {
    if (_realtimeChannel != null) return;
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      final channel = client.channel('tmds-live-sync');
      const tables = [
        'bookings',
        'customers',
        'payments',
        'employees',
        'materials',
        'employee_payouts',
        'master_services',
        'profiles',
        'module_permissions',
      ];
      for (final table in tables) {
        channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (_) => _scheduleSilentRefresh(),
        );
      }
      channel.subscribe();
      _realtimeChannel = channel;
    } catch (_) {
      // Safe when Supabase is not initialized (e.g. unit tests).
    }
  }

  void _scheduleSilentRefresh() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 350), () {
      refreshFromSupabaseSilent();
    });
  }

  void _stopRealtimeSubscriptions() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = null;
    final channel = _realtimeChannel;
    _realtimeChannel = null;
    if (channel != null) {
      try {
        Supabase.instance.client.removeChannel(channel);
      } catch (_) {}
    }
  }

  void clearData() {
    _stopRealtimeSubscriptions();
    _refreshQueued = false;
    bookings.clear();
    customers.clear();
    materials.clear();
    payments.clear();
    employeePayouts.clear();
    employees.clear();
    currentProfile = null;
    lastPermissionError = null;
    notifyListeners();
  }

  // Clean initial state: Starts completely empty as requested
  final List<CustomerBooking> bookings = [];
  List<CustomerBooking> get services => bookings;

  // Active bookings (excludes completed services auto-archived after 3 days)
  List<CustomerBooking> get activeBookings =>
      bookings.where((b) => !b.isAutoArchived).toList();

  // Archived bookings (completed >= 3 days or explicitly archived)
  List<CustomerBooking> get archivedBookings =>
      bookings.where((b) => b.isAutoArchived).toList();

  final List<Customer> customers = [];
  final List<Employee> employees = [];
  final List<MaterialItem> materials = [];
  final List<Payment> payments = [];
  final List<EmployeePayout> employeePayouts = [];

  // Master Services Catalog (Price snapshots are copied from here)
  final List<MasterService> masterServices = [];

  void _initMasterServices() {
    masterServices.addAll([
      MasterService(
        id: 'ms_1',
        name: 'Exterior Detailing',
        defaultPrice: 3000,
        category: 'Car Detailer',
        description: 'Comprehensive exterior hand wash, buff, and wax',
      ),
      MasterService(
        id: 'ms_2',
        name: 'Interior Deep Cleaning',
        defaultPrice: 2500,
        category: 'Car Detailer',
        description:
            'Deep vacuum, upholstery shampoo, and leather conditioning',
      ),
      MasterService(
        id: 'ms_3',
        name: 'Ceramic Coating',
        defaultPrice: 8500,
        category: 'Master Detailer',
        description: '9H nano-ceramic multi-year protective coating',
      ),
      MasterService(
        id: 'ms_4',
        name: 'Full Body Paint',
        defaultPrice: 60000,
        category: 'Car Painter',
        description: 'Complete exterior strip and multi-coat oven bake paint',
      ),
      MasterService(
        id: 'ms_5',
        name: 'Panel Touch-up & Repaint',
        defaultPrice: 3500,
        category: 'Car Painter',
        description: 'Single panel scratch removal and color-matched repaint',
      ),
      MasterService(
        id: 'ms_6',
        name: 'Engine Bay Cleaning',
        defaultPrice: 1500,
        category: 'Technician',
        description: 'Degrease, steam clean, and engine dressing',
      ),
    ]);
  }

  void addMasterService(MasterService service) {
    if (!_requireEdit(AppModuleKey.services, 'add services')) return;
    masterServices.add(service);
    notifyListeners();
    _safeSupabaseSyncMasterService(service);
  }

  void updateMasterService(MasterService service) {
    if (!_requireEdit(AppModuleKey.services, 'edit services')) return;
    final index = masterServices.indexWhere((item) => item.id == service.id);
    if (index != -1) {
      masterServices[index] = service;
      notifyListeners();
      _safeSupabaseSyncMasterService(service);
    }
  }

  void removeMasterService(MasterService service) {
    if (!_requireEdit(AppModuleKey.services, 'delete services')) return;
    masterServices.removeWhere((item) => item.id == service.id);
    notifyListeners();
    _safeSupabaseDelete('master_services', service.id);
  }

  // --- CRUD & Business Logic ---

  void addBooking(CustomerBooking booking) {
    if (!_requireEdit(AppModuleKey.bookings, 'add bookings')) return;
    bookings.insert(0, booking);

    // Sync or add customer
    customers.removeWhere(
      (c) => c.name.toLowerCase() == booking.customerName.toLowerCase(),
    );
    final customer = Customer(
      id: booking.id,
      name: booking.customerName,
      phone: booking.phone,
      address: booking.address,
      vehicle: booking.vehicleDisplay,
      plateNumber: booking.plateNumber,
      color: booking.color,
      notes: booking.notes,
    );
    customers.insert(0, customer);

    // Record initial payment entry in payments master list
    final initialPayment = Payment(
      id: 'pay-${booking.id}-${DateTime.now().millisecondsSinceEpoch}',
      bookingId: booking.id,
      customer: booking.customerName,
      service: booking.servicesSummary,
      total: booking.totalAmount,
      paid: booking.actualAmountPaid,
    );
    payments.insert(0, initialPayment);

    notifyListeners();
    _safeSupabaseSyncBooking(booking);
    _safeSupabaseSyncCustomer(customer);
    _safeSupabaseSyncPayment(initialPayment);
  }

  void updateBooking(CustomerBooking updated) {
    if (!_requireEdit(AppModuleKey.bookings, 'edit bookings')) return;
    final index = bookings.indexWhere((b) => b.id == updated.id);
    if (index != -1) {
      bookings[index] = updated;

      final pIndex = payments.indexWhere((p) => p.bookingId == updated.id);
      if (pIndex != -1) {
        payments[pIndex].total = updated.totalAmount;
        payments[pIndex].paid = updated.actualAmountPaid;
        payments[pIndex].service = updated.servicesSummary;
        _safeSupabaseSyncPayment(payments[pIndex]);
      }

      notifyListeners();
      _safeSupabaseSyncBooking(updated);
    }
  }

  // Record additional installment payment with strict validation and reference number
  String? recordAdditionalPayment({
    required String bookingId,
    required double paymentAmount,
    String method = 'Cash',
    String note = '',
  }) {
    if (!_requireEdit(AppModuleKey.payments, 'record payments')) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found';
    if (paymentAmount <= 0) return 'Payment amount must be greater than zero';

    final booking = bookings[bIndex];
    if (paymentAmount > booking.balance) {
      return 'Payment cannot be greater than the remaining balance (₱${booking.balance.toCurrency()})';
    }

    booking.recordPayment(paymentAmount, method: method, note: note);

    final pIndex = payments.indexWhere((p) => p.bookingId == bookingId);
    if (pIndex != -1) {
      payments[pIndex].paid = booking.actualAmountPaid;
      payments[pIndex].method = method;
      _safeSupabaseSyncPayment(payments[pIndex]);
    } else {
      final newPay = Payment(
        id: 'pay-$bookingId-${DateTime.now().millisecondsSinceEpoch}',
        bookingId: bookingId,
        customer: booking.customerName,
        service: booking.servicesSummary,
        total: booking.totalAmount,
        paid: booking.actualAmountPaid,
        method: method,
      );
      payments.insert(0, newPay);
      _safeSupabaseSyncPayment(newPay);
    }

    notifyListeners();
    _safeSupabaseSyncBooking(booking);
    return null;
  }

  String? updateBookingServiceStatus(String bookingId, String newStatus) {
    if (!_requireEdit(AppModuleKey.bookings, 'update booking status')) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found';

    final booking = bookings[bIndex];
    final normalized = newStatus == 'In-Progress' ? 'In Progress' : newStatus;
    if (normalized == 'Pending' &&
        booking.actualAmountPaid >= booking.suggestedDownPayment) {
      return 'A booking paid at least 50% must remain Working or move forward.';
    }
    if (normalized == 'In Progress' &&
        booking.actualAmountPaid < booking.suggestedDownPayment) {
      return 'Working starts only after at least 50% of the total is paid.';
    }

    booking.serviceStatus = normalized;
    notifyListeners();
    _safeSupabaseSyncBooking(booking);
    return null;
  }

  void updateBookingPaymentStatus(String bookingId, String newStatus) {
    if (!_requireAnyEdit(
      [AppModuleKey.bookings, AppModuleKey.payments],
      'update payment status',
    )) {
      return;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex != -1) {
      bookings[bIndex].paymentStatus = newStatus;
      notifyListeners();
      _safeSupabaseSyncBooking(bookings[bIndex]);
    }
  }

  void toggleServiceCommissionPaid({
    required String bookingId,
    required String serviceId,
    required bool isPaid,
  }) {
    if (!_requireEdit(AppModuleKey.employees, 'update job pay status')) return;
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex != -1) {
      final sIndex = bookings[bIndex].services.indexWhere(
        (s) => s.id == serviceId,
      );
      if (sIndex != -1) {
        bookings[bIndex].services[sIndex].commissionPaid = isPaid;
        notifyListeners();
        _safeSupabaseSyncBooking(bookings[bIndex]);
      }
    }
  }

  void updateServiceCommission({
    required String bookingId,
    required String serviceId,
    required double employeeShare,
    required bool isPaid,
  }) {
    if (!_requireEdit(AppModuleKey.employees, 'update job commission')) return;
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex != -1) {
      final sIndex = bookings[bIndex].services.indexWhere(
        (s) => s.id == serviceId,
      );
      if (sIndex != -1) {
        bookings[bIndex].services[sIndex].employeeShare = employeeShare;
        bookings[bIndex].services[sIndex].commissionPaid = isPaid;
        notifyListeners();
        _safeSupabaseSyncBooking(bookings[bIndex]);
      }
    }
  }

  void removeBooking(String bookingId) {
    if (!_requireAnyEdit(
      [AppModuleKey.bookings, AppModuleKey.archives],
      'delete bookings',
    )) {
      return;
    }
    bookings.removeWhere((b) => b.id == bookingId);
    payments.removeWhere((p) => p.bookingId == bookingId);
    customers.removeWhere((c) => c.id == bookingId);
    notifyListeners();
    _safeSupabaseDelete('bookings', bookingId);
    _safeSupabaseDelete('customers', bookingId);
  }

  // --- Archiving & Retention Methods ---
  bool archiveBooking(String bookingId) {
    if (!_requireAnyEdit(
      [AppModuleKey.archives, AppModuleKey.payments, AppModuleKey.bookings],
      'archive bookings',
    )) {
      return false;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return false;
    final booking = bookings[bIndex];
    if (booking.serviceStatus != 'Completed' || booking.paymentStatus != 'Paid') return false;

    booking.isArchived = true;
    notifyListeners();
    _safeSupabaseSyncBooking(booking);
    return true;
  }

  /// Auto-archives a booking when every assigned-employee service commission is paid,
  /// the job is Completed, and the customer payment status is Paid.
  void autoArchiveForEmployeePaid(String bookingId) {
    if (!_requireAnyEdit(
      [AppModuleKey.employees, AppModuleKey.archives],
      'auto-archive bookings',
    )) {
      return;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return;
    final booking = bookings[bIndex];
    if (booking.isArchived) return;

    // Must be Completed + fully Paid by customer
    if (booking.serviceStatus != 'Completed' || booking.paymentStatus != 'Paid') return;

    // All services with an assigned employee must have commission paid
    final assignedServices = booking.services.where((s) => s.assignedEmployee.isNotEmpty).toList();
    if (assignedServices.isEmpty) return;
    if (assignedServices.any((s) => !s.commissionPaid)) return;

    booking.isArchived = true;
    notifyListeners();
    _safeSupabaseSyncBooking(booking);
  }

  void unarchiveBooking(String bookingId) {
    if (!_requireEdit(AppModuleKey.archives, 'restore archived bookings')) {
      return;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex != -1) {
      final b = bookings[bIndex];
      b.isArchived = false;
      if (b.completedAt != null &&
          DateTime.now().difference(b.completedAt!).inDays >= 3) {
        b.completedAt = DateTime.now();
      }
      notifyListeners();
      _safeSupabaseSyncBooking(b);
    }
  }

  void checkAndAutoArchive() {
    // Archiving is explicit and guarded by archiveBooking.
  }


  void deleteAllArchives() {
    if (!_requireEdit(AppModuleKey.archives, 'delete all archives')) return;
    final archived = bookings.where((b) => b.isAutoArchived).toList();
    for (final b in archived) {
      bookings.remove(b);
      _safeSupabaseDelete('bookings', b.id);
    }
    notifyListeners();
  }

  // --- Employees CRUD ---
  void addEmployee(Employee employee) {
    if (!_requireEdit(AppModuleKey.employees, 'add employees')) return;
    employees.add(employee);
    notifyListeners();
    _safeSupabaseSyncEmployees();
  }

  void updateEmployee(Employee employee) {
    if (!_requireEdit(AppModuleKey.employees, 'edit employees')) return;
    notifyListeners();
    _safeSupabaseSyncEmployees();
  }

  void removeEmployee(Employee employee) {
    if (!_requireEdit(AppModuleKey.employees, 'delete employees')) return;
    employees.remove(employee);
    notifyListeners();
    _safeSupabaseDelete('employees', employee.id);
  }

  // --- Material Records CRUD ---
  void addMaterial(MaterialItem material) {
    if (!_requireEdit(AppModuleKey.materials, 'add materials')) return;
    materials.insert(0, material);
    notifyListeners();
    _safeSupabaseSyncMaterial(material);
  }

  void updateMaterial(MaterialItem material) {
    if (!_requireEdit(AppModuleKey.materials, 'edit materials')) return;
    notifyListeners();
    _safeSupabaseSyncMaterial(material);
  }

  void removeMaterial(MaterialItem material) {
    if (!_requireEdit(AppModuleKey.materials, 'delete materials')) return;
    materials.remove(material);
    notifyListeners();
    _safeSupabaseDelete('materials', material.id);
  }

  // --- Employee Work Tracker & Commission Queries ---
  List<({CustomerBooking booking, ServiceItem service})>
  getEmployeeActiveServices(String employeeName) {
    final results = <({CustomerBooking booking, ServiceItem service})>[];
    for (final booking in activeBookings) {
      if (booking.serviceStatus != 'Completed' &&
          booking.serviceStatus != 'Cancelled') {
        for (final srv in booking.services) {
          if (srv.assignedEmployee.toLowerCase() ==
                  employeeName.toLowerCase() &&
              !srv.commissionPaid) {
            results.add((booking: booking, service: srv));
          }
        }
      }
    }
    return results;
  }

  List<({CustomerBooking booking, ServiceItem service})>
  getEmployeeCompletedServices(String employeeName) {
    final results = <({CustomerBooking booking, ServiceItem service})>[];
    for (final booking in activeBookings) {
      if (booking.serviceStatus == 'Completed') {
        for (final srv in booking.services) {
          if (srv.assignedEmployee.toLowerCase() ==
                  employeeName.toLowerCase() &&
              !srv.commissionPaid) {
            results.add((booking: booking, service: srv));
          }
        }
      }
    }
    return results;
  }

  // Total commission earned (40% of all assigned jobs handled)
  double getEmployeeTotalCommission(String employeeName) {
    double total = 0.0;
    for (final booking in bookings) {
      for (final srv in booking.services) {
        if (srv.assignedEmployee.toLowerCase() == employeeName.toLowerCase()) {
          total += srv.employeeShare;
        }
      }
    }
    return total;
  }

  List<({CustomerBooking booking, ServiceItem service})>
  getAllUnpaidEmployeeServices(String employeeName) {
    final results = <({CustomerBooking booking, ServiceItem service})>[];
    for (final booking in bookings) {
      for (final srv in booking.services) {
        if (srv.assignedEmployee.toLowerCase() == employeeName.toLowerCase() &&
            !srv.commissionPaid) {
          results.add((booking: booking, service: srv));
        }
      }
    }
    return results;
  }

  double getEmployeeUnpaidCommission(String employeeName) {
    double total = 0.0;
    for (final booking in bookings) {
      for (final srv in booking.services) {
        if (srv.assignedEmployee.toLowerCase() == employeeName.toLowerCase() &&
            !srv.commissionPaid) {
          total += srv.employeeShare;
        }
      }
    }
    return total;
  }

  double getEmployeePaidCommission(String employeeName) {
    double total = 0.0;
    for (final booking in bookings) {
      for (final srv in booking.services) {
        if (srv.assignedEmployee.toLowerCase() == employeeName.toLowerCase() &&
            srv.commissionPaid) {
          total += srv.employeeShare;
        }
      }
    }
    return total;
  }

  void addEmployeeCashAdvance(
    String employeeName,
    double amount, {
    DateTime? date,
    String paymentMethod = 'Cash',
    String referenceNumber = '',
    String notes = '',
    String? relatedJobName,
  }) {
    if (!_requireEdit(AppModuleKey.employees, 'record cash advances')) return;
    final index = employees.indexWhere(
      (e) => e.name.toLowerCase() == employeeName.toLowerCase(),
    );
    if (index != -1) {
      employees[index].cashAdvanceBalance += amount;
      _safeSupabaseSyncEmployees();

      final advancePayout = EmployeePayout(
        id: 'advance_${DateTime.now().millisecondsSinceEpoch}',
        employeeName: employeeName,
        amount: amount,
        date: date ?? DateTime.now(),
        paymentMethod: paymentMethod,
        referenceNumber: referenceNumber,
        notes: notes.isNotEmpty
            ? notes
            : 'Advance payment given before job completion',
        payoutType: 'Advance Payment',
        paidServiceNames: relatedJobName != null
            ? [relatedJobName]
            : ['Advance Payment'],
        paidJobCount: relatedJobName != null ? 1 : 0,
      );
      employeePayouts.insert(0, advancePayout);
      notifyListeners();
      _safeSupabaseSyncPayout(advancePayout);
    }
  }

  void recordEmployeePayout({
    required String employeeName,
    required double amount,
    required String paymentMethod,
    DateTime? date,
    double deductedCA = 0.0,
    String referenceNumber = '',
    String notes = '',
    required List<({String bookingId, String serviceId, String serviceName})>
    paidItems,
  }) {
    if (!_requireEdit(AppModuleKey.employees, 'record payouts')) return;
    for (final item in paidItems) {
      final bIndex = bookings.indexWhere((b) => b.id == item.bookingId);
      if (bIndex != -1) {
        final sIndex = bookings[bIndex].services.indexWhere(
          (s) => s.id == item.serviceId,
        );
        if (sIndex != -1) {
          bookings[bIndex].services[sIndex].commissionPaid = true;
          _safeSupabaseSyncBooking(bookings[bIndex]);
        }
      }
    }

    if (deductedCA > 0) {
      final index = employees.indexWhere(
        (e) => e.name.toLowerCase() == employeeName.toLowerCase(),
      );
      if (index != -1) {
        employees[index].cashAdvanceBalance -= deductedCA;
        if (employees[index].cashAdvanceBalance < 0) {
          employees[index].cashAdvanceBalance = 0;
        }
        _safeSupabaseSyncEmployees();
      }
    }

    final payout = EmployeePayout(
      id: 'payout_${DateTime.now().millisecondsSinceEpoch}',
      employeeName: employeeName,
      amount: amount,
      date: date ?? DateTime.now(),
      paymentMethod: paymentMethod,
      referenceNumber: referenceNumber,
      notes: notes,
      payoutType: 'Commission Payout',
      paidServiceNames: paidItems.map((e) => e.serviceName).toList(),
      paidJobCount: paidItems.length,
    );
    employeePayouts.insert(0, payout);
    notifyListeners();
    _safeSupabaseSyncPayout(payout);

    // Auto-archive each affected booking if now fully commission-paid + Completed + Paid
    final affectedBookingIds = paidItems.map((i) => i.bookingId).toSet();
    for (final bookingId in affectedBookingIds) {
      autoArchiveForEmployeePaid(bookingId);
    }
  }

  void updateEmployeePayout({
    required String payoutId,
    required double newAmount,
    required DateTime newDate,
    required String newPaymentMethod,
    required String newReferenceNumber,
    required String newNotes,
  }) {
    if (!_requireEdit(AppModuleKey.employees, 'update payouts')) return;
    final index = employeePayouts.indexWhere((p) => p.id == payoutId);
    if (index != -1) {
      final old = employeePayouts[index];
      if (old.isAdvance) {
        final empIndex = employees.indexWhere(
          (e) => e.name.toLowerCase() == old.employeeName.toLowerCase(),
        );
        if (empIndex != -1) {
          final diff = newAmount - old.amount;
          employees[empIndex].cashAdvanceBalance += diff;
          if (employees[empIndex].cashAdvanceBalance < 0) {
            employees[empIndex].cashAdvanceBalance = 0;
          }
          _safeSupabaseSyncEmployees();
        }
      }
      old.amount = newAmount;
      old.date = newDate;
      old.paymentMethod = newPaymentMethod;
      old.referenceNumber = newReferenceNumber;
      old.notes = newNotes;
      notifyListeners();
      _safeSupabaseSyncPayout(old);
    }
  }

  void deleteEmployeePayout(String payoutId) {
    if (!_requireEdit(AppModuleKey.employees, 'delete payouts')) return;
    final index = employeePayouts.indexWhere((p) => p.id == payoutId);
    if (index != -1) {
      final old = employeePayouts[index];
      if (old.isAdvance) {
        final empIndex = employees.indexWhere(
          (e) => e.name.toLowerCase() == old.employeeName.toLowerCase(),
        );
        if (empIndex != -1) {
          employees[empIndex].cashAdvanceBalance -= old.amount;
          if (employees[empIndex].cashAdvanceBalance < 0) {
            employees[empIndex].cashAdvanceBalance = 0;
          }
          _safeSupabaseSyncEmployees();
        }
      }
      employeePayouts.removeAt(index);
      notifyListeners();
      _safeSupabaseDelete('employee_payouts', old.id);
    }
  }

  /// Archive a cash advance payout (marks isArchived = true so it moves to Archives tab)
  void archiveEmployeePayout(String payoutId) {
    if (!_requireEdit(AppModuleKey.employees, 'archive payouts')) return;
    final index = employeePayouts.indexWhere((p) => p.id == payoutId);
    if (index != -1) {
      employeePayouts[index].isArchived = true;
      notifyListeners();
      _safeSupabaseSyncPayout(employeePayouts[index]);
    }
  }

  List<EmployeePayout> getEmployeePayoutHistory(String employeeName) {
    return employeePayouts
        .where(
          (p) => p.employeeName.toLowerCase() == employeeName.toLowerCase(),
        )
        .toList();
  }

  // --- Financial & Reports Metrics ---
  double get totalServiceSales =>
      bookings.fold<double>(0.0, (sum, b) => sum + b.totalAmount);

  double get totalPaymentsCollected =>
      bookings.fold<double>(0.0, (sum, b) => sum + b.actualAmountPaid);

  double get totalOutstandingBalances =>
      bookings.fold<double>(0.0, (sum, b) => sum + b.balance);

  double get totalEmployeeCommissionsAll =>
      bookings.fold<double>(0.0, (sum, b) => sum + b.totalEmployeeCommissions);

  double get totalPaidCommissionsAll {
    double sum = 0;
    for (final b in bookings) {
      for (final s in b.services) {
        if (s.commissionPaid) sum += s.employeeShare;
      }
    }
    return sum;
  }

  double get totalUnpaidCommissionsAll {
    double sum = 0;
    for (final b in bookings) {
      for (final s in b.services) {
        if (!s.commissionPaid) sum += s.employeeShare;
      }
    }
    return sum;
  }

  double get totalMaterialExpenses =>
      materials.fold<double>(0.0, (sum, m) => sum + m.totalExpense);

  double get totalOwnerBusinessShare =>
      bookings.fold<double>(0.0, (sum, b) => sum + b.totalOwnerShare);

  // --- Supabase Persistence Methods ---
  Future<void> _safeSupabaseSyncBooking(CustomerBooking booking) async {
    try {
      final client = Supabase.instance.client;
      await client.from('bookings').upsert(booking.toMap());
    } catch (e) {
      debugPrint('Supabase sync booking error: $e');
    }
  }

  Future<void> _safeSupabaseSyncCustomer(Customer customer) async {
    try {
      final client = Supabase.instance.client;
      await client.from('customers').upsert(customer.toMap());
    } catch (e) {
      debugPrint('Supabase sync customer error: $e');
    }
  }

  Future<void> _safeSupabaseSyncPayment(Payment payment) async {
    try {
      final client = Supabase.instance.client;
      await client.from('payments').upsert(payment.toMap());
    } catch (e) {
      debugPrint('Supabase sync payment error: $e');
    }
  }

  Future<void> _safeSupabaseSyncMaterial(MaterialItem material) async {
    try {
      final client = Supabase.instance.client;
      await client.from('materials').upsert(material.toMap());
    } catch (e) {
      debugPrint('Supabase sync material error: $e');
    }
  }

  Future<void> _safeSupabaseSyncPayout(EmployeePayout payout) async {
    try {
      final client = Supabase.instance.client;
      await client.from('employee_payouts').upsert(payout.toMap());
    } catch (e) {
      debugPrint('Supabase sync payout error: $e');
    }
  }

  Future<void> _safeSupabaseSyncEmployees() async {
    try {
      final client = Supabase.instance.client;
      if (employees.isNotEmpty) {
        await client
            .from('employees')
            .upsert(employees.map((e) => e.toMap()).toList());
      }
    } catch (e) {
      debugPrint('Supabase sync employees error: $e');
    }
  }

  Future<void> _safeSupabaseSyncMasterService(MasterService service) async {
    try {
      final client = Supabase.instance.client;
      await client.from('master_services').upsert(service.toMap());
    } catch (e) {
      debugPrint('Supabase sync master service note: $e');
    }
  }

  // --- Admin User Management Methods ---
  Future<List<UserProfile>> listProfiles() async {
    if (!isAdmin) {
      lastPermissionError = 'Only active admins can list user profiles.';
      return const [];
    }
    final client = Supabase.instance.client;
    final profileRows = await client
        .from('profiles')
        .select()
        .order('created_at', ascending: true);
    final permRows = await client.from('module_permissions').select();

    final permsByUser = <String, List<Map<String, dynamic>>>{};
    for (final row in permRows) {
      final map = Map<String, dynamic>.from(row as Map);
      final uid = map['user_id']?.toString() ?? '';
      permsByUser.putIfAbsent(uid, () => []).add(map);
    }

    return profileRows.map((row) {
      final map = Map<String, dynamic>.from(row as Map);
      final uid = map['id']?.toString() ?? '';
      return UserProfile.fromMap(map, permissionRows: permsByUser[uid] ?? []);
    }).toList();
  }

  Future<String?> updateProfile({
    required String userId,
    required String displayName,
    required UserRole role,
    required bool active,
  }) async {
    if (!isAdmin) return 'Only active admins can update user profiles.';
    if (userId == currentProfile?.id && (role != UserRole.admin || !active)) {
      return 'You cannot demote or deactivate your own admin account.';
    }
    try {
      await Supabase.instance.client
          .from('profiles')
          .update({
            'display_name': displayName.trim(),
            'role': role.key,
            'active': active,
          })
          .eq('id', userId);
      if (userId == currentProfile?.id) {
        await refreshCurrentProfile(notify: false);
      }
      notifyListeners();
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> setPermissions(
    String userId,
    Map<AppModuleKey, AccessLevel> permissions,
  ) async {
    if (!isAdmin) return 'Only active admins can update permissions.';
    try {
      final rows = AppModuleKey.values
          .map(
            (mod) => {
              'user_id': userId,
              'module': mod.key,
              'level': (permissions[mod] ?? AccessLevel.none).key,
            },
          )
          .toList();
      await Supabase.instance.client.from('module_permissions').upsert(rows);
      if (userId == currentProfile?.id) {
        await refreshCurrentProfile(notify: false);
      }
      notifyListeners();
      return null;
    } on PostgrestException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<({UserProfile? user, String? error})> createUser({
    required String email,
    required String password,
    required String displayName,
    required UserRole role,
    required Map<AppModuleKey, AccessLevel> permissions,
  }) async {
    if (!isAdmin) {
      return (user: null, error: 'Only active admins can create users.');
    }
    try {
      final permMap = <String, String>{
        for (final mod in AppModuleKey.values)
          mod.key: (role == UserRole.admin
                  ? AccessLevel.edit
                  : (permissions[mod] ?? AccessLevel.none))
              .key,
      };
      final res = await Supabase.instance.client.functions.invoke(
        'create-user',
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'displayName': displayName.trim(),
          'role': role.key,
          'permissions': permMap,
        },
      );

      final data = res.data;
      if (res.status >= 400) {
        final errMsg = (data is Map && data['error'] != null)
            ? data['error'].toString()
            : 'Failed to create user (HTTP ${res.status}).';
        return (user: null, error: errMsg);
      }

      if (data is Map && data['user'] is Map) {
        final uMap = Map<String, dynamic>.from(data['user'] as Map);
        final created = UserProfile(
          id: uMap['id']?.toString() ?? '',
          email: uMap['email']?.toString() ?? email.trim().toLowerCase(),
          displayName: uMap['displayName']?.toString() ?? displayName.trim(),
          role: UserRole.fromKey(uMap['role']?.toString()),
          active: uMap['active'] as bool? ?? true,
          permissions: role == UserRole.admin
              ? {for (final m in AppModuleKey.values) m: AccessLevel.edit}
              : Map.unmodifiable(permissions),
        );
        notifyListeners();
        return (user: created, error: null);
      }
      return (user: null, error: 'Unexpected response from create-user.');
    } on FunctionException catch (e) {
      final details = e.details;
      final errMsg = (details is Map && details['error'] != null)
          ? details['error'].toString()
          : (e.reasonPhrase ?? 'Failed to create user.');
      return (user: null, error: errMsg);
    } catch (e) {
      return (user: null, error: e.toString());
    }
  }

  Future<void> _safeSupabaseDelete(String table, String id) async {
    try {
      final client = Supabase.instance.client;
      await client.from(table).delete().eq('id', id);
    } catch (e) {
      debugPrint('Supabase delete from $table error: $e');
    }
  }
}

