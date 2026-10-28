import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/utils/currency_formatter.dart';

void main() {
  group('formatCurrency', () {
    test('zero', () {
      expect(formatCurrency(0), equals('Rp 0'));
    });

    test('small amount (< 1000) has no separator', () {
      expect(formatCurrency(500), equals('Rp 500'));
    });

    test('exactly 1000', () {
      expect(formatCurrency(1000), equals('Rp 1.000'));
    });

    test('tens of thousands', () {
      expect(formatCurrency(25000), equals('Rp 25.000'));
    });

    test('hundreds of thousands', () {
      expect(formatCurrency(150000), equals('Rp 150.000'));
    });

    test('millions', () {
      expect(formatCurrency(1500000), equals('Rp 1.500.000'));
    });

    test('tens of millions', () {
      expect(formatCurrency(12345678), equals('Rp 12.345.678'));
    });

    test('negative amount', () {
      // Rupiah should handle negative for deficit display
      final result = formatCurrency(-50000);
      expect(result, contains('50.000'));
    });
  });

  group('formatCurrencyShort', () {
    test('below 1000 shows exact amount', () {
      expect(formatCurrencyShort(999), equals('Rp 999'));
      expect(formatCurrencyShort(0), equals('Rp 0'));
    });

    test('thousands abbreviated as rb', () {
      expect(formatCurrencyShort(5000), equals('Rp 5rb'));
      expect(formatCurrencyShort(25000), equals('Rp 25rb'));
      expect(formatCurrencyShort(999000), equals('Rp 999rb'));
    });

    test('millions abbreviated as jt', () {
      expect(formatCurrencyShort(1000000), equals('Rp 1.0jt'));
      expect(formatCurrencyShort(1500000), equals('Rp 1.5jt'));
      expect(formatCurrencyShort(10000000), equals('Rp 10.0jt'));
    });

    test('boundary: exactly 1000 → rb', () {
      expect(formatCurrencyShort(1000), equals('Rp 1rb'));
    });

    test('boundary: exactly 1000000 → jt', () {
      expect(formatCurrencyShort(1000000), equals('Rp 1.0jt'));
    });
  });
}
