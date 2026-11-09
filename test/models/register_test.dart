import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/models/register.dart';

void main() {
  test('Register memetakan kontrak list_authorized_registers', () {
    final register = Register.fromJson({
      'id': 'register-a',
      'store_id': 'store-a',
      'code': 'REG-01',
      'name': 'Kasir Utama',
      'is_active': true,
      'active_shift_id': 'shift-a',
      'active_shift_owner_id': 'user-a',
    });

    expect(register.id, 'register-a');
    expect(register.storeId, 'store-a');
    expect(register.label, 'REG-01 · Kasir Utama');
    expect(register.hasOpenShift, isTrue);
    expect(register.activeShiftOwnerId, 'user-a');
  });

  test('Register menerima active shift yang kosong', () {
    final register = Register.fromJson({
      'id': 'register-b',
      'store_id': 'store-a',
      'code': 'REG-02',
      'name': 'Kasir Belakang',
      'is_active': false,
    });

    expect(register.activeShiftId, isNull);
    expect(register.hasOpenShift, isFalse);
    expect(register.isActive, isFalse);
  });
}
