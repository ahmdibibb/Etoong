import 'package:etoong/screens/pos/cart_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cases = {
    -1: [10000, 20000, 50000, 100000],
    0: [10000, 20000, 50000, 100000],
    18001: [18001, 20000, 50000, 100000],
    50000: [50000, 100000],
    99999: [99999, 100000],
    100000: [100000],
    100001: [100001, 110000, 150000, 200000],
  };

  for (final entry in cases.entries) {
    test('saran tunai untuk total ${entry.key}', () {
      expect(cartQuickCashSuggestions(entry.key), entry.value);
    });
  }
}
