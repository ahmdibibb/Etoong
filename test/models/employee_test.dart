import 'package:etoong/features/attendance/models/employee.dart';
import 'package:etoong/features/attendance/models/employee_branch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Employee — Phase 5 scope', () {
    test('fromJson membaca store_id dan organization_id', () {
      final employee = Employee.fromJson({
        'id': 'e1',
        'name': 'Budi',
        'is_active': true,
        'created_at': '2026-11-11T01:00:00Z',
        'store_id': 'store-a',
        'organization_id': 'org-a',
      });

      expect(employee.storeId, equals('store-a'));
      expect(employee.organizationId, equals('org-a'));
    });

    test('fromJson tetap aman tanpa kolom scope', () {
      final employee = Employee.fromJson({
        'id': 'e1',
        'name': 'Budi',
        'created_at': '2026-11-11T01:00:00Z',
      });

      expect(employee.storeId, isNull);
      expect(employee.organizationId, isNull);
    });
  });

  group('EmployeeBranch', () {
    test('fromJson membaca assignment server', () {
      final branch = EmployeeBranch.fromJson({
        'id': 'a1',
        'store_id': 'store-b',
        'store_name': 'Cabang Barat',
        'is_active': false,
        'assigned_at': '2026-11-11T02:00:00Z',
      });

      expect(branch.id, equals('a1'));
      expect(branch.storeId, equals('store-b'));
      expect(branch.storeName, equals('Cabang Barat'));
      expect(branch.isActive, isFalse);
      expect(branch.assignedAt, isNotNull);
    });

    test('copyWith hanya mengubah status aktif', () {
      const branch = EmployeeBranch(
        id: 'a1',
        storeId: 'store-b',
        storeName: 'Cabang Barat',
        isActive: true,
      );

      final updated = branch.copyWith(isActive: false);
      expect(updated.isActive, isFalse);
      expect(updated.storeId, equals('store-b'));
    });
  });
}
