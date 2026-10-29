import 'package:flutter_test/flutter_test.dart';
import 'package:etoong/providers/ticket_provider.dart';

void main() {
  group('computeTicketTotals', () {
    test('tanpa diskon dan pajak mati: total sama dengan subtotal', () {
      final t = computeTicketTotals(
        subtotal: 63000,
        discount: const TicketDiscount(),
        taxEnabled: false,
        taxRate: 10,
      );
      expect(t.subtotal, 63000);
      expect(t.discount, 0);
      expect(t.tax, 0);
      expect(t.total, 63000);
    });

    test('pajak dihitung dari subtotal sebelum diskon', () {
      final t = computeTicketTotals(
        subtotal: 63000,
        discount: const TicketDiscount(amount: 13000),
        taxEnabled: true,
        taxRate: 10,
      );
      expect(t.tax, 6300, reason: '10% dari 63.000, bukan dari 50.000');
      expect(t.discount, 13000);
      expect(t.total, 63000 - 13000 + 6300);
    });

    test('bebas pajak membuat pajak nol meski pajak toko aktif', () {
      final t = computeTicketTotals(
        subtotal: 50000,
        discount: const TicketDiscount(isTaxExempt: true),
        taxEnabled: true,
        taxRate: 10,
      );
      expect(t.tax, 0);
      expect(t.total, 50000);
    });

    test('diskon lebih besar dari subtotal dipangkas ke subtotal', () {
      final t = computeTicketTotals(
        subtotal: 20000,
        discount: const TicketDiscount(amount: 50000),
        taxEnabled: false,
        taxRate: 10,
      );
      expect(t.discount, 20000);
      expect(t.total, 0);
    });

    test('diskon negatif dianggap nol', () {
      final t = computeTicketTotals(
        subtotal: 15000,
        discount: const TicketDiscount(amount: -5000),
        taxEnabled: false,
        taxRate: 10,
      );
      expect(t.discount, 0);
      expect(t.total, 15000);
    });

    test('keranjang kosong tetap menghasilkan total nol', () {
      final t = computeTicketTotals(
        subtotal: 0,
        discount: const TicketDiscount(amount: 10000),
        taxEnabled: true,
        taxRate: 11,
      );
      expect(t.tax, 0);
      expect(t.total, 0);
    });

    test('kembalian tidak pernah negatif', () {
      final t = computeTicketTotals(
        subtotal: 69000,
        discount: const TicketDiscount(),
        taxEnabled: false,
        taxRate: 0,
      );
      expect(t.changeFor(100000), 31000);
      expect(t.changeFor(50000), 0);
    });
  });
}
