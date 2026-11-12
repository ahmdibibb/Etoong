import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/features/attendance/models/attendance_record.dart';

void main() {
  group('AttendanceRecord — isCheckedOut', () {
    test('false when clockOut is null', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 8, 0),
        createdAt: DateTime(2026, 10, 25, 8, 0),
      );
      expect(record.isCheckedOut, isFalse);
    });

    test('true when clockOut is set', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 8, 0),
        clockOut: DateTime(2026, 10, 25, 17, 0),
        createdAt: DateTime(2026, 10, 25, 8, 0),
      );
      expect(record.isCheckedOut, isTrue);
    });
  });

  group('AttendanceRecord — workDuration', () {
    test('null when not checked out', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 8, 0),
        createdAt: DateTime(2026, 10, 25, 8, 0),
      );
      expect(record.workDuration, isNull);
    });

    test('correct duration for full shift (8h → 17h = 9 hours)', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 8, 0),
        clockOut: DateTime(2026, 10, 25, 17, 0),
        createdAt: DateTime(2026, 10, 25, 8, 0),
      );
      expect(record.workDuration, equals(const Duration(hours: 9)));
    });

    test('short shift (30 minutes)', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 9, 0),
        clockOut: DateTime(2026, 10, 25, 9, 30),
        createdAt: DateTime(2026, 10, 25, 9, 0),
      );
      expect(record.workDuration, equals(const Duration(minutes: 30)));
    });

    test('overnight shift crossing midnight', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 22, 0),
        clockOut: DateTime(2026, 10, 26, 6, 0),
        createdAt: DateTime(2026, 10, 25, 22, 0),
      );
      expect(record.workDuration, equals(const Duration(hours: 8)));
    });

    test('duration includes minutes and seconds', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 8, 15, 30),
        clockOut: DateTime(2026, 10, 25, 17, 45, 45),
        createdAt: DateTime(2026, 10, 25, 8, 15, 30),
      );
      final d = record.workDuration!;
      expect(d.inHours, equals(9));
      expect(d.inMinutes % 60, equals(30));
      expect(d.inSeconds % 60, equals(15));
    });
  });

  group('AttendanceRecord — fromJson', () {
    test('parses without employee join', () {
      final json = {
        'id': 'r1',
        'employee_id': 'e1',
        'clock_in': '2026-10-25T01:00:00Z',
        'clock_out': '2026-10-25T10:00:00Z',
        'notes': 'shift pagi',
        'created_at': '2026-10-25T01:00:00Z',
      };

      final record = AttendanceRecord.fromJson(json);
      expect(record.id, equals('r1'));
      expect(record.employeeId, equals('e1'));
      expect(record.employeeName, isNull);
      expect(record.isCheckedOut, isTrue);
      expect(record.notes, equals('shift pagi'));
      expect(record.date, isNull);
      expect(record.status, isNull);
    });

    test('parses server date and status dari Phase 5', () {
      final json = {
        'id': 'r1',
        'employee_id': 'e1',
        'clock_in': '2026-10-25T01:00:00Z',
        'clock_out': null,
        'notes': null,
        'created_at': '2026-10-25T01:00:00Z',
        'date': '2026-10-25',
        'status': 'Hadir',
      };

      final record = AttendanceRecord.fromJson(json);
      expect(record.date, equals(DateTime(2026, 10, 25)));
      expect(record.status, equals('Hadir'));
    });

    test('parses with employee join', () {
      final json = {
        'id': 'r1',
        'employee_id': 'e1',
        'employees': {'name': 'Budi'},
        'clock_in': '2026-10-25T01:00:00Z',
        'clock_out': null,
        'notes': null,
        'created_at': '2026-10-25T01:00:00Z',
      };

      final record = AttendanceRecord.fromJson(json);
      expect(record.employeeName, equals('Budi'));
      expect(record.isCheckedOut, isFalse);
    });
  });

  group('AttendanceRecord — toJson', () {
    test('serialises clockIn/clockOut to UTC ISO 8601', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime.utc(2026, 10, 25, 1, 0),
        clockOut: DateTime.utc(2026, 10, 25, 10, 0),
        notes: 'test',
        createdAt: DateTime.utc(2026, 10, 25, 1, 0),
      );

      final json = record.toJson();
      expect(json['employee_id'], equals('e1'));
      expect(json['clock_in'], contains('2026-10-25'));
      expect(json['clock_out'], contains('2026-10-25'));
      expect(json['notes'], equals('test'));
    });

    test('clockOut is null in JSON when not checked out', () {
      final record = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime.utc(2026, 10, 25, 1, 0),
        createdAt: DateTime.utc(2026, 10, 25, 1, 0),
      );

      final json = record.toJson();
      expect(json['clock_out'], isNull);
    });
  });

  group('AttendanceRecord — copyWith', () {
    test('returns copy with updated clockOut', () {
      final original = AttendanceRecord(
        id: 'r1',
        employeeId: 'e1',
        clockIn: DateTime(2026, 10, 25, 8, 0),
        createdAt: DateTime(2026, 10, 25, 8, 0),
      );

      final updated = original.copyWith(
        clockOut: DateTime(2026, 10, 25, 17, 0),
      );

      expect(updated.isCheckedOut, isTrue);
      expect(updated.workDuration, equals(const Duration(hours: 9)));
      expect(updated.id, equals('r1'));
      expect(updated.employeeId, equals('e1'));
    });
  });
}
