import 'package:flutter_test/flutter_test.dart';
import 'package:tmds_app/models/audit_log.dart';

void main() {
  group('AuditLogEntry', () {
    test('formats summary line with local timestamp', () {
      final localTime = DateTime(2026, 12, 16, 23, 34);
      final entry = AuditLogEntry.fromMap({
        'id': '1',
        'user_id': 'u1',
        'user_name': 'Juan',
        'role': 'staff',
        'action': 'void',
        'table_name': 'materials',
        'record_id': 'm-1',
        'old_data': {'name': 'Wax', 'voided_at': null},
        'new_data': {'name': 'Wax', 'voided_at': '2026-12-16T15:34:00Z'},
        'created_at': localTime.toUtc().toIso8601String(),
      });

      expect(
        entry.summaryLine(now: DateTime(2026, 12, 16, 23, 50)),
        'Juan (Staff) voided a material record, Dec 16, 11:34 PM',
      );
    });

    test('computes changed fields before unchanged fields', () {
      final entry = AuditLogEntry.fromMap({
        'id': '2',
        'user_id': 'u2',
        'user_name': 'Maria',
        'role': 'admin',
        'action': 'update',
        'table_name': 'module_permissions',
        'record_id': 'u1:payments',
        'old_data': {'user_id': 'u1', 'module': 'payments', 'level': 'view'},
        'new_data': {'user_id': 'u1', 'module': 'payments', 'level': 'edit'},
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      final diffs = entry.computeDiffs();
      expect(diffs.first.field, 'level');
      expect(diffs.first.changed, isTrue);
      expect(diffs.first.before, 'view');
      expect(diffs.first.after, 'edit');
      expect(diffs.where((d) => !d.changed).length, 2);
    });

    test('auditLogUtcBounds converts local start and exclusive next-day end to UTC', () {
      final day = DateTime(2026, 12, 16);
      final bounds = auditLogUtcBounds(startDate: day, endDate: day);

      final parsedStart = DateTime.parse(bounds.startUtcIso!);
      final parsedEnd = DateTime.parse(bounds.endExclusiveUtcIso!);
      expect(parsedStart.isUtc, isTrue);
      expect(parsedEnd.isUtc, isTrue);
      expect(parsedStart.toLocal(), DateTime(2026, 12, 16, 0, 0, 0));
      expect(parsedEnd.toLocal(), DateTime(2026, 12, 17, 0, 0, 0));
    });
  });
}
