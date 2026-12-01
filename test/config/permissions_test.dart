import 'package:etoong/config/permissions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Matriks izin peran', () {
    test('owner memiliki seluruh izin yang dikenal client', () {
      final owner = Perm.rolePermissions[StoreRole.owner]!.toSet();
      expect(owner, equals(Perm.labels.keys.toSet()));
    });

    test(
      'manajer mengelola staf terbatas tanpa pengaturan toko atau pajak',
      () {
        final manager = Perm.rolePermissions[StoreRole.manager]!.toSet();
        expect(manager.contains(Perm.staffManage), isTrue);
        expect(manager.contains(Perm.storeTax), isFalse);
        expect(manager.contains(Perm.storeSettings), isFalse);
        // Tapi tetap boleh operasional.
        expect(manager.contains(Perm.purchasingReceive), isTrue);
        expect(manager.contains(Perm.opnameApprove), isTrue);
      },
    );

    test('kasir hanya POS, lihat stok, dan shift miliknya', () {
      final cashier = Perm.rolePermissions[StoreRole.cashier]!.toSet();
      expect(cashier.contains(Perm.posSell), isTrue);
      expect(cashier.contains(Perm.posVoid), isFalse);
      expect(cashier.contains(Perm.inventoryAdjust), isFalse);
      expect(cashier.contains(Perm.opnamePost), isFalse);
      expect(cashier.contains(Perm.purchasingReceive), isFalse);
      expect(cashier.contains(Perm.expensesRecord), isTrue);
      expect(cashier.contains(Perm.expensesManage), isFalse);
      expect(cashier.contains(Perm.shiftOpen), isTrue);
      expect(cashier.contains(Perm.shiftManage), isFalse);
    });

    test(
      'gudang boleh terima barang dan hitung opname, tanpa jual/approve',
      () {
        final warehouse = Perm.rolePermissions[StoreRole.warehouse]!.toSet();
        expect(warehouse.contains(Perm.purchasingReceive), isTrue);
        expect(warehouse.contains(Perm.opnameCount), isTrue);
        expect(warehouse.contains(Perm.opnameApprove), isFalse);
        expect(warehouse.contains(Perm.posSell), isFalse);
      },
    );

    test('staf melihat stok, menghitung, dan mencatat absensi', () {
      final staff = Perm.rolePermissions[StoreRole.staff]!.toSet();
      expect(
        staff,
        equals({
          Perm.inventoryView,
          Perm.opnameCount,
          Perm.attendanceView,
          Perm.attendanceClock,
        }),
      );
      expect(staff.contains(Perm.attendanceManage), isFalse);
    });

    test('setiap kunci izin punya label dan setiap peran punya label', () {
      expect(Perm.labels.length, 29);
      for (final key in Perm.rolePermissions.values.expand((e) => e)) {
        expect(Perm.labels.containsKey(key), isTrue, reason: key);
      }
      for (final role in StoreRole.all) {
        expect(StoreRole.labels.containsKey(role), isTrue, reason: role);
        expect(Perm.rolePermissions.containsKey(role), isTrue, reason: role);
      }
    });

    test(
      'hanya pemilik dan manajer dapat mengubah status atau menghapus produk',
      () {
        expect(
          Perm.rolePermissions.entries
              .where((entry) => entry.value.contains(Perm.productsDelete))
              .map((entry) => entry.key)
              .toSet(),
          {StoreRole.owner, StoreRole.manager},
        );
      },
    );

    test('owner dan peran lama staff tidak bisa ditetapkan dari layar kelola akses', () {
      expect(StoreRole.assignable.contains(StoreRole.owner), isFalse);
      expect(StoreRole.assignable.contains(StoreRole.staff), isFalse);
      expect(StoreRole.assignable.length, 3);
    });
  });
}
