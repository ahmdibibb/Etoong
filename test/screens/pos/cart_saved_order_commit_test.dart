import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/screens/pos/cart_screen.dart';

void main() {
  test(
    'cart baru dibersihkan setelah local saved order commit berhasil',
    () async {
      var cleared = false;

      await persistSavedOrderBeforeClearingCart(
        persist: () async {},
        clearCart: () => cleared = true,
      );

      expect(cleared, isTrue);
    },
  );

  test('kegagalan local commit tidak membersihkan cart', () async {
    var cleared = false;

    await expectLater(
      persistSavedOrderBeforeClearingCart(
        persist: () async => throw Exception('disk full'),
        clearCart: () => cleared = true,
      ),
      throwsException,
    );

    expect(cleared, isFalse);
  });
}
