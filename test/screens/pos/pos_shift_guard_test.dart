import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/features/cash_shift/models/cash_shift.dart';
import 'package:etoong/models/register.dart';
import 'package:etoong/screens/pos/cart_screen.dart';

Register register() => const Register(
  id: 'register-a',
  storeId: 'store-a',
  code: 'REG-01',
  name: 'Kasir Utama',
  isActive: true,
);

CashShift shift({
  String registerId = 'register-a',
  String openedBy = 'user-a',
}) => CashShift(
  id: 'shift-a',
  storeId: 'store-a',
  registerId: registerId,
  shiftNumber: 'SH-001',
  status: 'open',
  openingCash: 0,
  openedBy: openedBy,
  openedAt: DateTime.utc(2026, 1, 1),
);

void main() {
  test(
    'checkout diblokir tanpa register dan callback tidak berjalan',
    () async {
      var checkoutCalls = 0;
      final reason = checkoutRegisterShiftBlockReason(
        register: null,
        shift: null,
        userId: 'user-a',
      );

      final proceeded = await runCheckoutWhenAuthorized(
        blockReason: reason,
        checkout: () async => checkoutCalls += 1,
      );

      expect(reason, contains('Pilih register'));
      expect(proceeded, isFalse);
      expect(checkoutCalls, 0);
    },
  );

  test('checkout diblokir bila shift register atau pemilik tidak cocok', () {
    expect(
      checkoutRegisterShiftBlockReason(
        register: register(),
        shift: shift(registerId: 'register-b'),
        userId: 'user-a',
      ),
      contains('register yang dipilih'),
    );
    expect(
      checkoutRegisterShiftBlockReason(
        register: register(),
        shift: shift(openedBy: 'user-b'),
        userId: 'user-a',
      ),
      contains('kasir lain'),
    );
  });

  test(
    'checkout berjalan untuk register dan shift milik kasir aktif',
    () async {
      var checkoutCalls = 0;
      final reason = checkoutRegisterShiftBlockReason(
        register: register(),
        shift: shift(),
        userId: 'user-a',
      );

      final proceeded = await runCheckoutWhenAuthorized(
        blockReason: reason,
        checkout: () async => checkoutCalls += 1,
      );

      expect(reason, isNull);
      expect(proceeded, isTrue);
      expect(checkoutCalls, 1);
    },
  );
}
