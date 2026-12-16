import 'dart:convert';

class AuditFieldDiff {
  const AuditFieldDiff({
    required this.field,
    required this.before,
    required this.after,
    required this.changed,
  });

  final String field;
  final dynamic before;
  final dynamic after;
  final bool changed;
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.userId,
    required this.userName,
    required this.role,
    required this.action,
    required this.tableName,
    required this.recordId,
    required this.oldData,
    required this.newData,
    required this.createdAt,
  });

  final String id;
  final String? userId;
  final String userName;
  final String role;
  final String action;
  final String tableName;
  final String recordId;
  final Map<String, dynamic>? oldData;
  final Map<String, dynamic>? newData;
  final DateTime createdAt;

  factory AuditLogEntry.fromMap(Map<String, dynamic> map) {
    Map<String, dynamic>? parseJsonMap(dynamic raw) {
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return null;
    }

    final rawCreated = map['created_at']?.toString();
    final parsedCreated = rawCreated != null
        ? DateTime.tryParse(rawCreated) ?? DateTime.now()
        : DateTime.now();

    return AuditLogEntry(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString(),
      userName: (map['user_name']?.toString().trim().isNotEmpty ?? false)
          ? map['user_name'].toString().trim()
          : 'System',
      role: (map['role']?.toString().trim().isNotEmpty ?? false)
          ? map['role'].toString().trim().toLowerCase()
          : 'system',
      action: (map['action']?.toString().trim().toLowerCase() ?? 'update'),
      tableName: (map['table_name']?.toString().trim().toLowerCase() ?? ''),
      recordId: map['record_id']?.toString() ?? '',
      oldData: parseJsonMap(map['old_data']),
      newData: parseJsonMap(map['new_data']),
      createdAt: parsedCreated,
    );
  }

  String get roleLabel {
    switch (role) {
      case 'admin':
        return 'Admin';
      case 'staff':
        return 'Staff';
      case 'system':
        return 'System';
      default:
        if (role.isEmpty) return 'Unknown';
        return '${role[0].toUpperCase()}${role.substring(1)}';
    }
  }

  String get actorDisplay {
    if (role == 'system' && userName.toLowerCase() == 'system') {
      return 'System';
    }
    return '$userName ($roleLabel)';
  }

  String get actionLabel {
    switch (action) {
      case 'create':
        return 'Create';
      case 'update':
        return 'Update';
      case 'delete':
        return 'Delete';
      case 'cancel':
        return 'Cancel';
      case 'void':
        return 'Void';
      case 'deactivate':
        return 'Deactivate';
      case 'reactivate':
        return 'Reactivate';
      case 'archive':
        return 'Archive';
      case 'restore':
        return 'Restore';
      default:
        if (action.isEmpty) return 'Update';
        return '${action[0].toUpperCase()}${action.substring(1)}';
    }
  }

  String get actionVerb {
    switch (action) {
      case 'create':
        return 'created';
      case 'update':
        return 'updated';
      case 'delete':
        return 'deleted';
      case 'cancel':
        return 'cancelled';
      case 'void':
        return 'voided';
      case 'deactivate':
        return 'deactivated';
      case 'reactivate':
        return 'reactivated';
      case 'archive':
        return 'archived';
      case 'restore':
        return 'restored';
      default:
        return action;
    }
  }

  String get entityPhrase {
    switch (tableName) {
      case 'bookings':
        return 'a booking';
      case 'payments':
        return 'a payment';
      case 'master_services':
        return 'a service';
      case 'profiles':
        return 'a user profile';
      case 'materials':
        return 'a material record';
      case 'module_permissions':
        return 'module access';
      default:
        return tableName.isEmpty ? 'a record' : tableName;
    }
  }

  String get tableLabel {
    switch (tableName) {
      case 'bookings':
        return 'Bookings';
      case 'payments':
        return 'Payments';
      case 'master_services':
        return 'Services';
      case 'profiles':
        return 'User Profiles';
      case 'materials':
        return 'Materials';
      case 'module_permissions':
        return 'Module Access';
      default:
        return tableName;
    }
  }

  String formatLocalTimestamp({DateTime? now}) {
    final local = createdAt.toLocal();
    final current = (now ?? DateTime.now()).toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour =
        local.hour == 0 ? 12 : (local.hour > 12 ? local.hour - 12 : local.hour);
    final period = local.hour >= 12 ? 'PM' : 'AM';
    final minute = local.minute.toString().padLeft(2, '0');
    final datePart = local.year == current.year
        ? '${months[local.month - 1]} ${local.day}'
        : '${months[local.month - 1]} ${local.day}, ${local.year}';
    return '$datePart, $hour:$minute $period';
  }

  String summaryLine({DateTime? now}) =>
      '$actorDisplay $actionVerb $entityPhrase, ${formatLocalTimestamp(now: now)}';

  String? get recordSummary {
    final src = newData ?? oldData;
    if (src == null) return null;
    switch (tableName) {
      case 'bookings':
        final name = src['customer_name']?.toString().trim() ?? '';
        final vehicle = src['vehicle']?.toString().trim() ?? '';
        if (name.isNotEmpty && vehicle.isNotEmpty) return '$name • $vehicle';
        if (name.isNotEmpty) return name;
        return null;
      case 'payments':
        final customer = src['customer']?.toString().trim() ?? '';
        final paid = src['paid'];
        if (customer.isNotEmpty && paid != null) return '$customer • Paid: $paid';
        return customer.isNotEmpty ? customer : null;
      case 'master_services':
        final name = src['name']?.toString().trim() ?? '';
        final category = src['category']?.toString().trim() ?? '';
        if (name.isNotEmpty && category.isNotEmpty) return '$name ($category)';
        return name.isNotEmpty ? name : null;
      case 'profiles':
        final name = src['display_name']?.toString().trim() ?? '';
        final email = src['email']?.toString().trim() ?? '';
        if (name.isNotEmpty && email.isNotEmpty) return '$name ($email)';
        return name.isNotEmpty ? name : (email.isNotEmpty ? email : null);
      case 'materials':
        final name = src['name']?.toString().trim() ?? '';
        final supplier = src['supplier']?.toString().trim() ?? '';
        if (name.isNotEmpty && supplier.isNotEmpty) return '$name • $supplier';
        return name.isNotEmpty ? name : null;
      case 'module_permissions':
        final module = src['module']?.toString().trim() ?? '';
        final level = src['level']?.toString().trim() ?? '';
        if (module.isNotEmpty && level.isNotEmpty) return '$module → $level';
        return module.isNotEmpty ? module : null;
      default:
        return null;
    }
  }

  List<AuditFieldDiff> computeDiffs() {
    final keys = <String>{
      ...?oldData?.keys,
      ...?newData?.keys,
    }.toList()
      ..sort();

    final result = <AuditFieldDiff>[];
    for (final key in keys) {
      final before = oldData?[key];
      final after = newData?[key];
      final changed = !_deepEquals(before, after);
      result.add(
        AuditFieldDiff(
          field: key,
          before: before,
          after: after,
          changed: changed,
        ),
      );
    }
    // Show changed fields first, then unchanged fields alphabetically
    result.sort((a, b) {
      if (a.changed != b.changed) return a.changed ? -1 : 1;
      return a.field.compareTo(b.field);
    });
    return result;
  }

  static bool _deepEquals(dynamic a, dynamic b) {
    if (a == b) return true;
    if (a == null || b == null) return false;
    try {
      return jsonEncode(a) == jsonEncode(b);
    } catch (_) {
      return a.toString() == b.toString();
    }
  }

  static String formatValue(dynamic value) {
    if (value == null) return '—';
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is num) return value.toString();
    if (value is String) return value.isEmpty ? '—' : value;
    try {
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(value);
    } catch (_) {
      return value.toString();
    }
  }

  static String formatFieldName(String raw) {
    return raw
        .split('_')
        .where((p) => p.isNotEmpty)
        .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
        .join(' ');
  }
}

/// Computes local-time UTC bounds for Supabase `TIMESTAMPTZ` filtering.
/// [startDate] is inclusive (local 00:00:00), [endDate] is inclusive (next day local 00:00:00 exclusive).
({String? startUtcIso, String? endExclusiveUtcIso}) auditLogUtcBounds({
  DateTime? startDate,
  DateTime? endDate,
}) {
  String? startUtcIso;
  String? endExclusiveUtcIso;
  if (startDate != null) {
    final localStart = DateTime(startDate.year, startDate.month, startDate.day);
    startUtcIso = localStart.toUtc().toIso8601String();
  }
  if (endDate != null) {
    final localNextDay = DateTime(
      endDate.year,
      endDate.month,
      endDate.day,
    ).add(const Duration(days: 1));
    endExclusiveUtcIso = localNextDay.toUtc().toIso8601String();
  }
  return (startUtcIso: startUtcIso, endExclusiveUtcIso: endExclusiveUtcIso);
}
