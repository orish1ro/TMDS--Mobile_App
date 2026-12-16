import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tmds_app/core/utils/currency_format.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/audit_log.dart';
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
    this.active = true,
  });

  final String id;
  final String name;
  final double defaultPrice;
  final String category; // e.g. 'Detailer', 'Painter', 'Technician'
  final String description;
  bool active;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'default_price': defaultPrice,
    'category': category,
    'description': description,
    'active': active,
  };

  factory MasterService.fromMap(Map<String, dynamic> map) => MasterService(
    id: map['id']?.toString() ?? '',
    name: map['name'] ?? '',
    defaultPrice: (map['default_price'] as num?)?.toDouble() ?? 0.0,
    category: map['category'] ?? '',
    description: map['description'] ?? '',
    active: map['active'] ?? true,
  );
}

class AppData extends ChangeNotifier with WidgetsBindingObserver {
  bool isLoading = true;
  String? loadError;
  UserProfile? currentProfile;
  String? lastPermissionError;
  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeDebounce;
  bool _isRefreshing = false;
  bool _refreshQueued = false;
  bool _isSavingMultiTable = false;

  AppData._() {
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

    if (_isRefreshing || _isSavingMultiTable) {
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

      final failedTables = <String>[];

      // Load bookings
      try {
        final bRes = await client.from('bookings').select();
        bookings.clear();
        for (final map in bRes) {
          bookings.add(CustomerBooking.fromMap(map));
        }
      } catch (_) {
        if (canView(AppModuleKey.bookings) ||
            canView(AppModuleKey.payments) ||
            canView(AppModuleKey.archives) ||
            canView(AppModuleKey.dashboard) ||
            canView(AppModuleKey.reports)) {
          failedTables.add('bookings');
        }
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
        if (canView(AppModuleKey.employees) || canEdit(AppModuleKey.bookings)) {
          failedTables.add('employees');
        }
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
        if (canView(AppModuleKey.materials)) {
          failedTables.add('materials');
        }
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
        if (canView(AppModuleKey.employees) ||
            canView(AppModuleKey.archives) ||
            canView(AppModuleKey.reports)) {
          failedTables.add('payouts');
        }
        if (!silent) employeePayouts.clear();
      }

      // Load master services
      try {
        final msRes = await client.from('master_services').select();
        masterServices.clear();
        for (final map in msRes) {
          masterServices.add(MasterService.fromMap(map));
        }
      } catch (_) {
        if (canView(AppModuleKey.services) || canEdit(AppModuleKey.bookings)) {
          failedTables.add('services');
        }
        if (!silent) masterServices.clear();
      }

      // Load custom vehicle brands and models
      try {
        final voRes = await client.from('vehicle_options').select();
        _safeVehicleOptions.clear();
        for (final map in voRes) {
          final brand = _normalizeVehicleOption(
            (map['brand'] ?? '').toString(),
          );
          final model = _normalizeVehicleOption(
            (map['model'] ?? '').toString(),
          );
          if (brand.isNotEmpty) {
            _safeVehicleOptions.add((brand: brand, model: model));
          }
        }
      } catch (_) {
        // Keep built-in defaults if vehicle_options is unavailable.
      }

      loadError = failedTables.isEmpty
          ? null
          : 'Could not load ${failedTables.join(', ')}. Check your connection and try again.';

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
      if (kDebugMode) debugPrint('Supabase initialize overall error: $e');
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
        'vehicle_options',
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
    loadError = null;
    bookings.clear();
    customers.clear();
    materials.clear();
    payments.clear();
    employeePayouts.clear();
    employees.clear();
    masterServices.clear();
    _safeVehicleOptions.clear();
    _receiptBytesCache.clear();
    currentProfile = null;
    lastPermissionError = null;
    notifyListeners();
  }

  // Clean initial state: Starts completely empty as requested
  final List<CustomerBooking> bookings = [];
  List<CustomerBooking> get services => bookings;

  // Active bookings (excludes archived and cancelled bookings)
  List<CustomerBooking> get activeBookings =>
      bookings.where((b) => !b.isAutoArchived && !b.isCancelled).toList();

  // Archived bookings (completed >= 3 days or explicitly archived)
  List<CustomerBooking> get archivedBookings =>
      bookings.where((b) => b.isAutoArchived).toList();

  // Cancelled bookings (sorted newest cancellation first)
  List<CustomerBooking> get cancelledBookings {
    final list = bookings.where((b) => b.isCancelled).toList();
    list.sort((a, b) {
      final aTime = a.cancelledAt ?? a.createdAt;
      final bTime = b.cancelledAt ?? b.createdAt;
      return bTime.compareTo(aTime);
    });
    return list;
  }

  final List<Customer> customers = [];
  final List<Employee> employees = [];
  final List<MaterialItem> materials = [];
  List<MaterialItem> get activeMaterials =>
      materials.where((m) => !m.isVoided).toList();
  final List<Payment> payments = [];
  final List<EmployeePayout> employeePayouts = [];

  // Master Services Catalog (Price snapshots are copied from here)
  final List<MasterService> masterServices = [];

  // Vehicle brand & model options (built-in defaults merged with Supabase vehicle_options)
  static const List<String> defaultVehicleBrands = [
    'Toyota',
    'Honda',
    'Mitsubishi',
    'Ford',
    'Nissan',
    'Hyundai',
    'Kia',
    'Mazda',
    'Subaru',
    'Suzuki',
    'Other',
    'Others',
  ];

  static const Map<String, List<String>> defaultVehicleModelsByBrand = {
    'Toyota': [
      'Fortuner',
      'Vios',
      'Innova',
      'Hilux',
      'Corolla Cross',
      'Wigo',
      'Avanza',
      'Other',
    ],
    'Honda': ['Civic', 'CR-V', 'City', 'BR-V', 'HR-V', 'Brio', 'Other'],
    'Mitsubishi': ['Mirage', 'Montero Sport', 'Xpander', 'Strada', 'Other'],
    'Ford': ['Ranger', 'Everest', 'Territory', 'Explorer', 'Other'],
    'Nissan': ['Navara', 'Terra', 'Almera', 'Livina', 'Other'],
    'Hyundai': ['Tucson', 'Staria', 'Creta', 'Accent', 'Other'],
    'Kia': ['Seltos', 'Carnival', 'Stonic', 'Sonet', 'Other'],
  };

  List<({String brand, String model})>? _customVehicleOptions;
  List<({String brand, String model})> get _safeVehicleOptions =>
      _customVehicleOptions ??= [];

  static String _normalizeVehicleOption(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  List<String> get vehicleBrands {
    final result = <String>[];
    final seen = <String>{};
    for (final b in defaultVehicleBrands) {
      if (b == 'Other' || b == 'Others') continue;
      final key = _normalizeVehicleOption(b).toLowerCase();
      if (seen.add(key)) result.add(b);
    }
    for (final opt in _safeVehicleOptions) {
      final clean = _normalizeVehicleOption(opt.brand);
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (key == 'other' || key == 'others') continue;
      if (seen.add(key)) result.add(clean);
    }
    result.addAll(['Other', 'Others']);
    return result;
  }

  List<String> modelsForBrand(String? brand) {
    final cleanBrand = _normalizeVehicleOption(brand ?? '');
    if (cleanBrand.isEmpty) return const [];
    final brandKey = cleanBrand.toLowerCase();
    if (brandKey == 'other' || brandKey == 'others') {
      return const ['Other'];
    }

    String? matchedDefaultBrand;
    for (final entry in defaultVehicleModelsByBrand.keys) {
      if (_normalizeVehicleOption(entry).toLowerCase() == brandKey) {
        matchedDefaultBrand = entry;
        break;
      }
    }

    final baseModels =
        defaultVehicleModelsByBrand[matchedDefaultBrand] ?? const ['Standard', 'Other'];
    final result = <String>[];
    final seen = <String>{};
    for (final m in baseModels) {
      if (m == 'Other') continue;
      final key = _normalizeVehicleOption(m).toLowerCase();
      if (seen.add(key)) result.add(m);
    }
    for (final opt in _safeVehicleOptions) {
      if (_normalizeVehicleOption(opt.brand).toLowerCase() != brandKey) continue;
      final cleanModel = _normalizeVehicleOption(opt.model);
      if (cleanModel.isEmpty) continue;
      final key = cleanModel.toLowerCase();
      if (key == 'other') continue;
      if (seen.add(key)) result.add(cleanModel);
    }
    result.add('Other');
    return result;
  }

  Future<String?> addVehicleBrand(String brand) async {
    if (!_requireEdit(AppModuleKey.bookings, 'add vehicle makes')) {
      return lastPermissionError;
    }
    final cleanBrand = _normalizeVehicleOption(brand);
    if (cleanBrand.isEmpty) return 'Make name cannot be empty.';
    final existing = vehicleBrands.any(
      (b) => _normalizeVehicleOption(b).toLowerCase() == cleanBrand.toLowerCase(),
    );
    if (existing) return null;

    try {
      final client = Supabase.instance.client;
      await client.from('vehicle_options').insert({
        'brand': cleanBrand,
        'model': '',
      });
    } catch (e) {
      debugPrint('Supabase insert vehicle_options brand error: $e');
      final err = _supabaseErrorMessage(e);
      if (err != null) return err;
    }
    _safeVehicleOptions.add((brand: cleanBrand, model: ''));
    notifyListeners();
    return null;
  }

  Future<String?> addVehicleModel(String brand, String model) async {
    if (!_requireEdit(AppModuleKey.bookings, 'add vehicle models')) {
      return lastPermissionError;
    }
    final cleanBrand = _normalizeVehicleOption(brand);
    final cleanModel = _normalizeVehicleOption(model);
    if (cleanBrand.isEmpty) return 'Select a make first.';
    if (cleanModel.isEmpty) return 'Model name cannot be empty.';
    final existing = modelsForBrand(cleanBrand).any(
      (m) => _normalizeVehicleOption(m).toLowerCase() == cleanModel.toLowerCase(),
    );
    if (existing) return null;

    try {
      final client = Supabase.instance.client;
      await client.from('vehicle_options').insert({
        'brand': cleanBrand,
        'model': cleanModel,
      });
    } catch (e) {
      debugPrint('Supabase insert vehicle_options model error: $e');
      final err = _supabaseErrorMessage(e);
      if (err != null) return err;
    }
    _safeVehicleOptions.add((brand: cleanBrand, model: cleanModel));
    notifyListeners();
    return null;
  }

  Future<String?> addMasterService(MasterService service) async {
    if (!_requireEdit(AppModuleKey.services, 'add services')) {
      return lastPermissionError;
    }
    masterServices.add(service);
    notifyListeners();
    final err = await _safeSupabaseSyncMasterService(service);
    if (err != null) {
      masterServices.removeWhere((item) => item.id == service.id);
      notifyListeners();
    }
    return err;
  }

  Future<String?> updateMasterService(MasterService service) async {
    if (!_requireEdit(AppModuleKey.services, 'edit services')) {
      return lastPermissionError;
    }
    final index = masterServices.indexWhere((item) => item.id == service.id);
    if (index == -1) return 'Service not found.';
    final previous = masterServices[index];
    masterServices[index] = service;
    notifyListeners();
    final err = await _safeSupabaseSyncMasterService(service);
    if (err != null) {
      masterServices[index] = previous;
      notifyListeners();
    }
    return err;
  }

  Future<String?> setMasterServiceActive(
    MasterService service,
    bool active,
  ) async {
    if (!_requireEdit(
      AppModuleKey.services,
      active ? 'reactivate services' : 'deactivate services',
    )) {
      return lastPermissionError;
    }
    final index = masterServices.indexWhere((item) => item.id == service.id);
    if (index == -1) return 'Service not found.';
    final prev = masterServices[index].active;
    masterServices[index].active = active;
    notifyListeners();
    final err = await _safeSupabaseSyncMasterService(masterServices[index]);
    if (err != null) {
      masterServices[index].active = prev;
      notifyListeners();
    }
    return err;
  }

  // --- CRUD & Business Logic ---

  Future<String?> addBooking(CustomerBooking booking) async {
    if (!_requireEdit(AppModuleKey.bookings, 'add bookings')) {
      return lastPermissionError;
    }
    bookings.insert(0, booking);

    // Sync or add customer
    final prevCustomers = customers
        .where(
          (c) => c.name.toLowerCase() == booking.customerName.toLowerCase(),
        )
        .toList();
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
    final bookingErr = await _safeSupabaseSyncBooking(booking);
    if (bookingErr != null) {
      bookings.removeWhere((b) => b.id == booking.id);
      payments.removeWhere((p) => p.id == initialPayment.id);
      customers.removeWhere((c) => c.id == customer.id);
      for (final prev in prevCustomers.reversed) {
        customers.insert(0, prev);
      }
      notifyListeners();
      return bookingErr;
    }
    final custErr = await _safeSupabaseSyncCustomer(customer);
    final payErr = await _safeSupabaseSyncPayment(initialPayment);
    return custErr ?? payErr;
  }

  Future<String?> updateBooking(CustomerBooking updated) async {
    if (!_requireEdit(AppModuleKey.bookings, 'edit bookings')) {
      return lastPermissionError;
    }
    final index = bookings.indexWhere((b) => b.id == updated.id);
    if (index == -1) return 'Booking not found.';
    final prevBooking = bookings[index];
    bookings[index] = updated;

    final pIndex = payments.indexWhere((p) => p.bookingId == updated.id);
    double? prevPayTotal;
    double? prevPayPaid;
    String? prevPayService;
    if (pIndex != -1) {
      prevPayTotal = payments[pIndex].total;
      prevPayPaid = payments[pIndex].paid;
      prevPayService = payments[pIndex].service;
      payments[pIndex].total = updated.totalAmount;
      payments[pIndex].paid = updated.actualAmountPaid;
      payments[pIndex].service = updated.servicesSummary;
    }

    notifyListeners();
    final bookingErr = await _safeSupabaseSyncBooking(updated);
    if (bookingErr != null) {
      bookings[index] = prevBooking;
      if (pIndex != -1) {
        payments[pIndex].total = prevPayTotal!;
        payments[pIndex].paid = prevPayPaid!;
        payments[pIndex].service = prevPayService!;
      }
      notifyListeners();
      return bookingErr;
    }
    if (pIndex != -1) {
      final payErr = await _safeSupabaseSyncPayment(payments[pIndex]);
      if (payErr != null) return payErr;
    }
    return null;
  }

  Future<String?> recordAdditionalPaymentAsync({
    required String bookingId,
    required double paymentAmount,
    String method = 'Cash',
    String note = '',
  }) async {
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found';
    final bookingSnapshot = CustomerBooking.fromMap(bookings[bIndex].toMap());
    final pIndex = payments.indexWhere((p) => p.bookingId == bookingId);
    final prevPayPaid = pIndex != -1 ? payments[pIndex].paid : null;
    final prevPayMethod = pIndex != -1 ? payments[pIndex].method : null;

    final validationErr = recordAdditionalPayment(
      bookingId: bookingId,
      paymentAmount: paymentAmount,
      method: method,
      note: note,
    );
    if (validationErr != null) return validationErr;

    final bookingErr = await _safeSupabaseSyncBooking(bookings[bIndex]);
    if (bookingErr != null) {
      bookings[bIndex] = bookingSnapshot;
      if (pIndex != -1) {
        payments[pIndex].paid = prevPayPaid!;
        payments[pIndex].method = prevPayMethod!;
      } else {
        payments.removeWhere((p) => p.bookingId == bookingId);
      }
      notifyListeners();
      return bookingErr;
    }
    final syncedPayIdx = payments.indexWhere((p) => p.bookingId == bookingId);
    if (syncedPayIdx != -1) {
      final payErr = await _safeSupabaseSyncPayment(payments[syncedPayIdx]);
      if (payErr != null) return payErr;
    }
    return null;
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
    if (paymentAmount > booking.balance + 0.005) {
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

  Future<String?> updateBookingServiceStatusAsync(
    String bookingId,
    String newStatus,
  ) async {
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found';
    final snapshot = CustomerBooking.fromMap(bookings[bIndex].toMap());
    final err = updateBookingServiceStatus(bookingId, newStatus);
    if (err != null) return err;

    final syncErr = await _safeSupabaseSyncBooking(bookings[bIndex]);
    if (syncErr != null) {
      bookings[bIndex] = snapshot;
      notifyListeners();
    }
    return syncErr;
  }

  String? updateBookingServiceStatus(String bookingId, String newStatus) {
    if (!_requireEdit(AppModuleKey.bookings, 'update booking status')) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found';

    final booking = bookings[bIndex];
    final normalized = newStatus == 'In-Progress' ? 'In Progress' : newStatus;
    if (normalized == 'Pending' && booking.hasMetHalfDownPayment) {
      return 'A booking paid at least 50% must remain Working or move forward.';
    }
    if (normalized == 'In Progress' && !booking.hasMetHalfDownPayment) {
      return 'Working starts only after at least 50% of the total is paid.';
    }

    booking.serviceStatus = normalized;
    notifyListeners();
    _safeSupabaseSyncBooking(booking);
    return null;
  }

  Future<String?> updateBookingPaymentStatus(
    String bookingId,
    String newStatus,
  ) async {
    if (!_requireAnyEdit(
      [AppModuleKey.bookings, AppModuleKey.payments],
      'update payment status',
    )) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found.';
    final snapshot = CustomerBooking.fromMap(bookings[bIndex].toMap());
    bookings[bIndex].paymentStatus = newStatus;
    notifyListeners();
    final err = await _safeSupabaseSyncBooking(bookings[bIndex]);
    if (err != null) {
      bookings[bIndex] = snapshot;
      notifyListeners();
    }
    return err;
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

  Future<String?> updateServiceCommission({
    required String bookingId,
    required String serviceId,
    required double employeeShare,
    required bool isPaid,
  }) async {
    if (!_requireEdit(AppModuleKey.employees, 'update job commission')) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found.';
    final sIndex = bookings[bIndex].services.indexWhere(
      (s) => s.id == serviceId,
    );
    if (sIndex == -1) return 'Service not found.';
    final prevShare = bookings[bIndex].services[sIndex].employeeShare;
    final prevPaid = bookings[bIndex].services[sIndex].commissionPaid;
    bookings[bIndex].services[sIndex].employeeShare = employeeShare;
    bookings[bIndex].services[sIndex].commissionPaid = isPaid;
    notifyListeners();
    final err = await _safeSupabaseSyncBooking(bookings[bIndex]);
    if (err != null) {
      bookings[bIndex].services[sIndex].employeeShare = prevShare;
      bookings[bIndex].services[sIndex].commissionPaid = prevPaid;
      notifyListeners();
    }
    return err;
  }

  Future<String?> cancelBooking(
    String bookingId, {
    required String reason,
  }) async {
    if (!_requireEdit(AppModuleKey.bookings, 'cancel bookings')) {
      return lastPermissionError;
    }
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      return 'Please enter a cancellation reason.';
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found.';
    final booking = bookings[bIndex];
    if (booking.isCancelled) return 'Booking is already cancelled.';
    final snapshot = CustomerBooking.fromMap(booking.toMap());
    final profile = currentProfile;
    final cancelledBy =
        (profile != null && profile.displayName.trim().isNotEmpty)
            ? profile.displayName.trim()
            : (profile != null && profile.email.trim().isNotEmpty
                ? profile.email.trim()
                : 'Owner / Admin');

    booking.serviceStatus = 'Cancelled';
    booking.cancelReason = trimmedReason;
    booking.cancelledAt = DateTime.now();
    booking.cancelledBy = cancelledBy;
    notifyListeners();

    final err = bookingSyncOverride != null
        ? await bookingSyncOverride!(booking)
        : await _safeSupabaseSyncBooking(booking);
    if (err != null) {
      bookings[bIndex] = snapshot;
      notifyListeners();
    }
    return err;
  }

  // --- Archiving & Retention Methods ---

  /// True when [name] is a real employee name (not empty and not the legacy
  /// placeholder text 'Unassigned' that older bookings may contain).
  static bool isRealEmployeeName(String? name) {
    final n = (name ?? '').trim().toLowerCase();
    return n.isNotEmpty && n != 'unassigned';
  }

  /// The single archive rule: balance is 0 and the status is Completed or
  /// Released. Returns the reason it cannot be archived, or null if it can.
  String? archiveBlockReason(CustomerBooking booking) {
    if (booking.isArchived) return 'This booking is already archived.';
    if (booking.balance > 0) {
      return 'Cannot archive. The payment must be fully paid first.';
    }
    final status = booking.serviceStatus;
    if (status != 'Completed' && status != 'Released') {
      return 'Only Completed or Released bookings can be archived.';
    }
    return null;
  }

  bool canArchiveBooking(CustomerBooking booking) =>
      archiveBlockReason(booking) == null;

  Future<String?> archiveBookingAsync(String bookingId) async {
    if (!_requireAnyEdit(
      [AppModuleKey.archives, AppModuleKey.payments, AppModuleKey.bookings],
      'archive bookings',
    )) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found.';
    final booking = bookings[bIndex];
    final blocked = archiveBlockReason(booking);
    if (blocked != null) return blocked;
    booking.isArchived = true;
    notifyListeners();
    final err = await _safeSupabaseSyncBooking(booking);
    if (err != null) {
      booking.isArchived = false;
      notifyListeners();
    }
    return err;
  }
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
    if (archiveBlockReason(booking) != null) return false;

    booking.isArchived = true;
    notifyListeners();
    _safeSupabaseSyncBooking(booking);
    return true;
  }

  /// Auto-archives a booking when every really-assigned employee's service
  /// commission is paid and the booking meets the archive rule.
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
    if (archiveBlockReason(booking) != null) return;

    // All services with a real assigned employee must have commission paid
    final assignedServices = booking.services
        .where((s) => isRealEmployeeName(s.assignedEmployee))
        .toList();
    if (assignedServices.isEmpty) return;
    if (assignedServices.any((s) => !s.commissionPaid)) return;

    booking.isArchived = true;
    notifyListeners();
    _safeSupabaseSyncBooking(booking);
  }

  Future<String?> unarchiveBooking(String bookingId) async {
    if (!_requireEdit(AppModuleKey.archives, 'restore archived bookings')) {
      return lastPermissionError;
    }
    final bIndex = bookings.indexWhere((b) => b.id == bookingId);
    if (bIndex == -1) return 'Booking not found.';
    final b = bookings[bIndex];
    final prevArchived = b.isArchived;
    final prevCompletedAt = b.completedAt;
    b.isArchived = false;
    if (b.completedAt != null &&
        DateTime.now().difference(b.completedAt!).inDays >= 3) {
      b.completedAt = DateTime.now();
    }
    notifyListeners();
    final err = await _safeSupabaseSyncBooking(b);
    if (err != null) {
      b.isArchived = prevArchived;
      b.completedAt = prevCompletedAt;
      notifyListeners();
    }
    return err;
  }

  void checkAndAutoArchive() {
    // Archiving is explicit and guarded by archiveBooking.
  }

  // --- Employees CRUD ---
  Future<String?> addEmployee(Employee employee) async {
    if (!_requireEdit(AppModuleKey.employees, 'add employees')) {
      return lastPermissionError;
    }
    employees.add(employee);
    notifyListeners();
    final err = await _safeSupabaseSyncEmployees();
    if (err != null) {
      employees.remove(employee);
      notifyListeners();
    }
    return err;
  }

  Future<String?> updateEmployee(Employee employee) async {
    if (!_requireEdit(AppModuleKey.employees, 'edit employees')) {
      return lastPermissionError;
    }
    notifyListeners();
    return await _safeSupabaseSyncEmployees();
  }

  Future<String?> setEmployeeActive(Employee employee, bool active) async {
    if (!_requireEdit(
      AppModuleKey.employees,
      active ? 'reactivate employees' : 'deactivate employees',
    )) {
      return lastPermissionError;
    }
    final index = employees.indexOf(employee);
    if (index == -1) return 'Employee not found.';
    final prev = employees[index].active;
    employees[index].active = active;
    notifyListeners();
    final err = await _safeSupabaseSyncEmployees();
    if (err != null) {
      employees[index].active = prev;
      notifyListeners();
    }
    return err;
  }

  // --- Material Records CRUD ---
  Future<String?> addMaterial(MaterialItem material) async {
    if (!_requireEdit(AppModuleKey.materials, 'add materials')) {
      return lastPermissionError;
    }
    materials.insert(0, material);
    notifyListeners();
    final err = await _safeSupabaseSyncMaterial(material);
    if (err != null) {
      materials.remove(material);
      notifyListeners();
    }
    return err;
  }

  Future<String?> updateMaterial(MaterialItem material) async {
    if (!_requireEdit(AppModuleKey.materials, 'edit materials')) {
      return lastPermissionError;
    }
    notifyListeners();
    return await _safeSupabaseSyncMaterial(material);
  }

  // --- Material Receipt Storage Helpers ---
  static const String _receiptsBucket = 'receipts';
  final Map<String, Uint8List> _receiptBytesCache = {};

  static bool isStorageReceiptPath(String? path) =>
      path != null && path.trim().startsWith('$_receiptsBucket/');

  static String receiptObjectPath(String storagePath) {
    final trimmed = storagePath.trim();
    const prefix = '$_receiptsBucket/';
    return trimmed.startsWith(prefix) ? trimmed.substring(prefix.length) : trimmed;
  }

  Future<({String? path, String? error})> uploadReceiptPhoto(
    String recordId,
    Uint8List bytes,
  ) async {
    if (!_requireEdit(AppModuleKey.materials, 'upload receipt photos')) {
      return (path: null, error: lastPermissionError);
    }
    final objectPath =
        '$recordId/${DateTime.now().millisecondsSinceEpoch}.jpg';
    try {
      final client = Supabase.instance.client;
      await client.storage.from(_receiptsBucket).uploadBinary(
            objectPath,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      final storagePath = '$_receiptsBucket/$objectPath';
      _receiptBytesCache[storagePath] = bytes;
      return (path: storagePath, error: null);
    } catch (e) {
      if (kDebugMode) debugPrint('Supabase upload receipt error: $e');
      if (e is StorageException) {
        return (
          path: null,
          error: e.message.isNotEmpty
              ? 'Receipt upload failed: ${e.message}'
              : 'Receipt upload failed.',
        );
      }
      final err = _supabaseErrorMessage(e);
      return (
        path: null,
        error: err ?? 'Could not upload receipt photo. Check your connection.',
      );
    }
  }

  Future<Uint8List> downloadReceiptBytes(String storagePath) async {
    final cached = _receiptBytesCache[storagePath];
    if (cached != null) return cached;

    final objectName = receiptObjectPath(storagePath);
    try {
      final client = Supabase.instance.client;
      final bytes = await client.storage
          .from(_receiptsBucket)
          .download(objectName);
      _receiptBytesCache[storagePath] = bytes;
      return bytes;
    } catch (e) {
      debugPrint('Receipt download failed for "$objectName": $e');
      if (e is StorageException && e.message.isNotEmpty) {
        throw Exception(e.message);
      }
      rethrow;
    }
  }

  Future<void> deleteReceiptPhoto(String? storagePath) async {
    if (!isStorageReceiptPath(storagePath)) return;
    final path = storagePath!;
    _receiptBytesCache.remove(path);
    try {
      final client = Supabase.instance.client;
      await client.storage
          .from(_receiptsBucket)
          .remove([receiptObjectPath(path)]);
    } catch (e) {
      if (kDebugMode) debugPrint('Supabase delete receipt error: $e');
    }
  }

  Future<String?> voidMaterial(
    MaterialItem material, {
    required String reason,
  }) async {
    if (!_requireEdit(AppModuleKey.materials, 'void material records')) {
      return lastPermissionError;
    }
    final index = materials.indexOf(material);
    if (index == -1) return 'Material record not found.';
    if (material.isVoided) return 'Material record is already voided.';
    final prevVoidedAt = material.voidedAt;
    final prevReason = material.voidReason;
    material.voidedAt = DateTime.now();
    material.voidReason = reason.trim();
    notifyListeners();
    final err = await _safeSupabaseSyncMaterial(material);
    if (err != null) {
      material.voidedAt = prevVoidedAt;
      material.voidReason = prevReason;
      notifyListeners();
    }
    return err;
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
      if (booking.isCancelled) continue;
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
      if (booking.isCancelled) continue;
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

  Future<String?> addEmployeeCashAdvance(
    String employeeName,
    double amount, {
    DateTime? date,
    String paymentMethod = 'Cash',
    String referenceNumber = '',
    String notes = '',
    String? relatedJobName,
  }) async {
    if (!_requireEdit(AppModuleKey.employees, 'record cash advances')) {
      return lastPermissionError;
    }
    final index = employees.indexWhere(
      (e) => e.name.toLowerCase() == employeeName.toLowerCase(),
    );
    if (index == -1) return 'Employee not found.';
    final prevBalance = employees[index].cashAdvanceBalance;
    employees[index].cashAdvanceBalance += amount;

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

    final empErr = await _safeSupabaseSyncEmployees();
    if (empErr != null) {
      employees[index].cashAdvanceBalance = prevBalance;
      employeePayouts.remove(advancePayout);
      notifyListeners();
      return empErr;
    }
    final payErr = await _safeSupabaseSyncPayout(advancePayout);
    if (payErr != null) {
      employees[index].cashAdvanceBalance = prevBalance;
      employeePayouts.remove(advancePayout);
      notifyListeners();
      await _safeSupabaseSyncEmployees();
      return payErr;
    }
    return null;
  }

  Future<String?> recordEmployeePayout({
    required String employeeName,
    required double amount,
    required String paymentMethod,
    DateTime? date,
    double deductedCA = 0.0,
    String referenceNumber = '',
    String notes = '',
    required List<({String bookingId, String serviceId, String serviceName})>
    paidItems,
  }) async {
    if (!_requireEdit(AppModuleKey.employees, 'record payouts')) {
      return lastPermissionError;
    }
    if (amount < 0) {
      return 'Amount given cannot be negative';
    }
    if (amount <= 0 && paidItems.isEmpty) {
      return 'Enter an amount or select at least one job';
    }
    if (referenceNumber.trim().length > 40) {
      return 'Reference must be at most 40 characters';
    }

    final affectedBookingIds = paidItems.map((i) => i.bookingId).toSet();
    final bookingSnapshots = <String, CustomerBooking>{};
    for (final id in affectedBookingIds) {
      final bIndex = bookings.indexWhere((b) => b.id == id);
      if (bIndex != -1) {
        bookingSnapshots[id] = CustomerBooking.fromMap(
          bookings[bIndex].toMap(),
        );
      }
    }
    final empIndex = employees.indexWhere(
      (e) => e.name.toLowerCase() == employeeName.toLowerCase(),
    );
    final prevCABalance =
        empIndex != -1 ? employees[empIndex].cashAdvanceBalance : null;

    for (final item in paidItems) {
      final bIndex = bookings.indexWhere((b) => b.id == item.bookingId);
      if (bIndex != -1) {
        final sIndex = bookings[bIndex].services.indexWhere(
          (s) => s.id == item.serviceId,
        );
        if (sIndex != -1) {
          bookings[bIndex].services[sIndex].commissionPaid = true;
        }
      }
    }

    if (deductedCA > 0 && empIndex != -1) {
      employees[empIndex].cashAdvanceBalance -= deductedCA;
      if (employees[empIndex].cashAdvanceBalance < 0) {
        employees[empIndex].cashAdvanceBalance = 0;
      }
    }

    final payout = EmployeePayout(
      id: 'payout_${DateTime.now().millisecondsSinceEpoch}',
      employeeName: employeeName,
      amount: amount,
      date: date ?? DateTime.now(),
      paymentMethod: paymentMethod,
      referenceNumber: referenceNumber.trim(),
      notes: notes,
      payoutType: 'Commission Payout',
      paidServiceNames: paidItems.map((e) => e.serviceName).toList(),
      paidJobCount: paidItems.length,
    );
    employeePayouts.insert(0, payout);

    for (final bookingId in affectedBookingIds) {
      autoArchiveForEmployeePaid(bookingId);
    }
    notifyListeners();

    void rollbackAll() {
      for (final entry in bookingSnapshots.entries) {
        final idx = bookings.indexWhere((b) => b.id == entry.key);
        if (idx != -1) {
          bookings[idx] = entry.value;
        }
      }
      if (empIndex != -1 && prevCABalance != null) {
        employees[empIndex].cashAdvanceBalance = prevCABalance;
      }
      employeePayouts.remove(payout);
      notifyListeners();
    }

    Future<String?> syncEmployees() => employeesSyncOverride != null
        ? employeesSyncOverride!()
        : _safeSupabaseSyncEmployees();

    Future<String?> syncBooking(CustomerBooking booking) =>
        bookingSyncOverride != null
            ? bookingSyncOverride!(booking)
            : _safeSupabaseSyncBooking(booking);

    Future<String?> syncPayout(EmployeePayout p) => payoutSyncOverride != null
        ? payoutSyncOverride!(p)
        : _safeSupabaseSyncPayout(p);

    _isSavingMultiTable = true;
    try {
      if (deductedCA > 0 && empIndex != -1) {
        final empErr = await syncEmployees();
        if (empErr != null) {
          rollbackAll();
          return empErr;
        }
      }

      for (final bookingId in bookingSnapshots.keys) {
        final bIdx = bookings.indexWhere((b) => b.id == bookingId);
        if (bIdx == -1) continue;
        final bErr = await syncBooking(bookings[bIdx]);
        if (bErr != null) {
          rollbackAll();
          if (deductedCA > 0 && empIndex != -1) {
            await syncEmployees();
          }
          return bErr;
        }
      }

      final payErr = await syncPayout(payout);
      if (payErr != null) {
        rollbackAll();
        if (deductedCA > 0 && empIndex != -1) {
          await syncEmployees();
        }
        for (final bookingId in bookingSnapshots.keys) {
          final bIdx = bookings.indexWhere((b) => b.id == bookingId);
          if (bIdx != -1) {
            await syncBooking(bookings[bIdx]);
          }
        }
        return payErr;
      }
      return null;
    } finally {
      _isSavingMultiTable = false;
      if (_refreshQueued) {
        _refreshQueued = false;
        unawaited(refreshFromSupabaseSilent());
      }
    }
  }

  Future<String?> updateEmployeePayout({
    required String payoutId,
    required double newAmount,
    required DateTime newDate,
    required String newPaymentMethod,
    required String newReferenceNumber,
    required String newNotes,
  }) async {
    if (!_requireEdit(AppModuleKey.employees, 'update payouts')) {
      return lastPermissionError;
    }
    final index = employeePayouts.indexWhere((p) => p.id == payoutId);
    if (index == -1) return 'Payout not found.';
    final old = employeePayouts[index];
    final prevAmount = old.amount;
    final prevDate = old.date;
    final prevMethod = old.paymentMethod;
    final prevRef = old.referenceNumber;
    final prevNotes = old.notes;

    int empIndex = -1;
    double? prevCABalance;
    if (old.isAdvance) {
      empIndex = employees.indexWhere(
        (e) => e.name.toLowerCase() == old.employeeName.toLowerCase(),
      );
      if (empIndex != -1) {
        prevCABalance = employees[empIndex].cashAdvanceBalance;
        final diff = newAmount - old.amount;
        employees[empIndex].cashAdvanceBalance += diff;
        if (employees[empIndex].cashAdvanceBalance < 0) {
          employees[empIndex].cashAdvanceBalance = 0;
        }
      }
    }
    old.amount = newAmount;
    old.date = newDate;
    old.paymentMethod = newPaymentMethod;
    old.referenceNumber = newReferenceNumber;
    old.notes = newNotes;
    notifyListeners();

    final payErr = await _safeSupabaseSyncPayout(old);
    if (payErr != null) {
      old.amount = prevAmount;
      old.date = prevDate;
      old.paymentMethod = prevMethod;
      old.referenceNumber = prevRef;
      old.notes = prevNotes;
      if (empIndex != -1 && prevCABalance != null) {
        employees[empIndex].cashAdvanceBalance = prevCABalance;
      }
      notifyListeners();
      return payErr;
    }
    if (empIndex != -1) {
      final empErr = await _safeSupabaseSyncEmployees();
      if (empErr != null) return empErr;
    }
    return null;
  }

  /// Archive a cash advance payout (marks isArchived = true so it moves to Archives tab)
  Future<String?> archiveEmployeePayout(String payoutId) async {
    if (!_requireEdit(AppModuleKey.employees, 'archive payouts')) {
      return lastPermissionError;
    }
    final index = employeePayouts.indexWhere((p) => p.id == payoutId);
    if (index == -1) return 'Payout not found.';
    employeePayouts[index].isArchived = true;
    notifyListeners();
    final err = await _safeSupabaseSyncPayout(employeePayouts[index]);
    if (err != null) {
      employeePayouts[index].isArchived = false;
      notifyListeners();
    }
    return err;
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
  String? _supabaseErrorMessage(Object e) {
    if (e is AssertionError) {
      // Supabase not initialized (e.g. unit tests) -> keep local state.
      return null;
    }
    if (e is PostgrestException) {
      return e.message.isNotEmpty ? e.message : 'Database request failed.';
    }
    return 'Could not save to server. Please check your connection and try again.';
  }

  @visibleForTesting
  Future<String?> Function(CustomerBooking booking)? bookingSyncOverride;

  Future<String?> _safeSupabaseSyncBooking(CustomerBooking booking) async {
    try {
      final client = Supabase.instance.client;
      await client
          .from('bookings')
          .upsert(booking.toMap())
          .timeout(const Duration(seconds: 15));
      return null;
    } catch (e) {
      debugPrint('Supabase sync booking error: $e');
      return _supabaseErrorMessage(e);
    }
  }

  Future<String?> _safeSupabaseSyncCustomer(Customer customer) async {
    try {
      final client = Supabase.instance.client;
      await client.from('customers').upsert(customer.toMap());
      return null;
    } catch (e) {
      debugPrint('Supabase sync customer error: $e');
      return _supabaseErrorMessage(e);
    }
  }

  Future<String?> _safeSupabaseSyncPayment(Payment payment) async {
    try {
      final client = Supabase.instance.client;
      await client.from('payments').upsert(payment.toMap());
      return null;
    } catch (e) {
      debugPrint('Supabase sync payment error: $e');
      return _supabaseErrorMessage(e);
    }
  }

  Future<String?> _safeSupabaseSyncMaterial(MaterialItem material) async {
    try {
      final client = Supabase.instance.client;
      await client.from('materials').upsert(material.toMap());
      return null;
    } catch (e) {
      debugPrint('Supabase sync material error: $e');
      return _supabaseErrorMessage(e);
    }
  }

  @visibleForTesting
  Future<String?> Function(EmployeePayout payout)? payoutSyncOverride;

  @visibleForTesting
  Future<String?> Function()? employeesSyncOverride;

  Future<String?> _safeSupabaseSyncPayout(EmployeePayout payout) async {
    try {
      final client = Supabase.instance.client;
      await client
          .from('employee_payouts')
          .upsert(payout.toMap())
          .timeout(const Duration(seconds: 15));
      return null;
    } catch (e) {
      debugPrint('Supabase sync payout error: $e');
      return _supabaseErrorMessage(e);
    }
  }

  Future<String?> _safeSupabaseSyncEmployees() async {
    try {
      final client = Supabase.instance.client;
      if (employees.isNotEmpty) {
        await client
            .from('employees')
            .upsert(employees.map((e) => e.toMap()).toList())
            .timeout(const Duration(seconds: 15));
      }
      return null;
    } catch (e) {
      debugPrint('Supabase sync employees error: $e');
      return _supabaseErrorMessage(e);
    }
  }

  Future<String?> _safeSupabaseSyncMasterService(MasterService service) async {
    try {
      final client = Supabase.instance.client;
      await client.from('master_services').upsert(service.toMap());
      return null;
    } catch (e) {
      debugPrint('Supabase sync master service note: $e');
      return _supabaseErrorMessage(e);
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

  Future<String?> updateOwnDisplayName(String displayName) async {
    final cleanName = displayName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleanName.length < 2 || cleanName.length > 60) {
      return 'Display name must be 2 to 60 characters.';
    }
    try {
      final client = Supabase.instance.client;
      await client.rpc(
        'update_my_display_name',
        params: {'p_display_name': cleanName},
      );
      try {
        await client.auth.updateUser(
          UserAttributes(data: {'full_name': cleanName}),
        );
      } catch (_) {}
      await refreshCurrentProfile(notify: true);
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

  static bool isDuplicateEmailError(String? message) {
    final msg = (message ?? '').toLowerCase();
    return msg.contains('already registered') ||
        msg.contains('already been registered') ||
        msg.contains('already exists') ||
        msg.contains('duplicate key') ||
        msg.contains('unique constraint') ||
        msg.contains('23505');
  }

  Future<bool> isEmailRegistered(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;
    final res = await Supabase.instance.client
        .from('profiles')
        .select('id')
        .ilike('email', cleanEmail)
        .limit(1);
    return (res as List).isNotEmpty;
  }

  Future<({UserProfile? user, String? temporaryPassword, String? error})>
      createUser({
    required String email,
    required UserRole role,
    required Map<AppModuleKey, AccessLevel> permissions,
  }) async {
    if (!isAdmin) {
      return (
        user: null,
        temporaryPassword: null,
        error: 'Only active admins can create users.',
      );
    }
    try {
      final cleanEmail = email.trim().toLowerCase();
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
          'email': cleanEmail,
          'role': role.key,
          'permissions': permMap,
        },
      );

      final dynamic rawData = res.data;
      dynamic data = rawData;
      if (rawData is String && rawData.trim().isNotEmpty) {
        try {
          data = jsonDecode(rawData);
        } catch (_) {}
      }

      if (res.status >= 400) {
        final rawErr = (data is Map && data['error'] != null)
            ? data['error'].toString()
            : 'Failed to create user (HTTP ${res.status}).';
        final errMsg = isDuplicateEmailError(rawErr)
            ? 'This email is already registered.'
            : rawErr;
        return (user: null, temporaryPassword: null, error: errMsg);
      }

      if (data is Map && data['user'] is Map) {
        final uMap = Map<String, dynamic>.from(data['user'] as Map);
        final fallbackName = cleanEmail.split('@').first;
        final created = UserProfile(
          id: uMap['id']?.toString() ?? '',
          email: uMap['email']?.toString() ?? cleanEmail,
          displayName: (uMap['displayName']?.toString().trim().isNotEmpty ??
                  false)
              ? uMap['displayName'].toString().trim()
              : (fallbackName.isNotEmpty ? fallbackName : 'User'),
          role: UserRole.fromKey(uMap['role']?.toString()),
          active: uMap['active'] as bool? ?? true,
          permissions: role == UserRole.admin
              ? {for (final m in AppModuleKey.values) m: AccessLevel.edit}
              : Map.unmodifiable(permissions),
        );
        final tempPassword =
            (data['temporaryPassword'] ?? data['temporary_password'])
                ?.toString();
        notifyListeners();
        return (
          user: created,
          temporaryPassword: tempPassword,
          error: null,
        );
      }
      return (
        user: null,
        temporaryPassword: null,
        error: 'Unexpected response from create-user.',
      );
    } on FunctionException catch (e) {
      dynamic details = e.details;
      if (details is String && details.trim().isNotEmpty) {
        try {
          details = jsonDecode(details);
        } catch (_) {}
      }
      final rawErr = (details is Map && details['error'] != null)
          ? details['error'].toString()
          : (e.reasonPhrase ?? 'Failed to create user.');
      final errMsg = isDuplicateEmailError(rawErr)
          ? 'This email is already registered.'
          : rawErr;
      return (user: null, temporaryPassword: null, error: errMsg);
    } catch (e) {
      final rawErr = e.toString();
      final errMsg = isDuplicateEmailError(rawErr)
          ? 'This email is already registered.'
          : rawErr;
      return (user: null, temporaryPassword: null, error: errMsg);
    }
  }

  Future<({List<AuditLogEntry> items, bool hasMore})> fetchAuditLogs({
    String? userId,
    String? action,
    DateTime? startDate,
    DateTime? endDate,
    int page = 0,
    int pageSize = 25,
  }) async {
    if (!isAdmin) {
      throw Exception('Only active admins can view the audit log.');
    }

    var query = Supabase.instance.client.from('audit_logs').select();

    if (userId != null && userId.isNotEmpty) {
      if (userId == '__system__') {
        query = query.isFilter('user_id', null);
      } else {
        query = query.eq('user_id', userId);
      }
    }

    if (action != null && action.isNotEmpty && action != 'all') {
      query = query.eq('action', action);
    }

    final bounds = auditLogUtcBounds(startDate: startDate, endDate: endDate);
    if (bounds.startUtcIso != null) {
      query = query.gte('created_at', bounds.startUtcIso!);
    }
    if (bounds.endExclusiveUtcIso != null) {
      query = query.lt('created_at', bounds.endExclusiveUtcIso!);
    }

    final from = page * pageSize;
    final to = from + pageSize; // fetch 1 extra row to determine hasMore

    final res = await query
        .order('created_at', ascending: false)
        .range(from, to);

    final rawList = (res as List)
        .map((e) => AuditLogEntry.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();

    final hasMore = rawList.length > pageSize;
    final items = hasMore ? rawList.sublist(0, pageSize) : rawList;
    return (items: items, hasMore: hasMore);
  }

}

