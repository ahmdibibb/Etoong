import 'package:etoong/services/receipt/receipt_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unit test untuk teks struk bersama. Fungsi ini sebelumnya disalin tiga kali
/// (pratinjau, printer PDF, printer Bluetooth), jadi perilakunya dipatok di
/// satu tempat.
void main() {
  group('resolveReceiptCashierName', () {
    test('nama kasir dipakai dan di-trim lebih dulu', () {
      expect(
        resolveReceiptCashierName('uuid-1', '  Budi Santoso  '),
        'Budi Santoso',
      );
    });

    test('nama kasir menang walau ID berbentuk UUID', () {
      expect(
        resolveReceiptCashierName(
          'a1b2c3d4-e5f6-7890-abcd-ef1234567890',
          'Budi',
        ),
        'Budi',
      );
    });

    test('nama kosong atau hanya spasi dianggap tidak ada', () {
      expect(resolveReceiptCashierName('kasir-1', ''), 'kasir-1');
      expect(resolveReceiptCashierName('kasir-1', '   '), 'kasir-1');
      expect(resolveReceiptCashierName('kasir-1', null), 'kasir-1');
    });

    test('ID null atau kosong menghasilkan Kasir', () {
      expect(resolveReceiptCashierName(null, null), 'Kasir');
      expect(resolveReceiptCashierName('', null), 'Kasir');
      expect(resolveReceiptCashierName('   ', null), 'Kasir');
    });

    test('ID berbentuk UUID menghasilkan Kasir', () {
      expect(
        resolveReceiptCashierName('a1b2c3d4-e5f6-7890-abcd-ef1234567890', null),
        'Kasir',
      );
    });

    test('tanda hubung dengan panjang di bawah 32 tetap dicetak', () {
      // Batasnya panjang >= 32, bukan sekadar mengandung tanda hubung.
      expect(resolveReceiptCashierName('kasir-1', null), 'kasir-1');
      expect(resolveReceiptCashierName('a-b', null), 'a-b');
      expect(resolveReceiptCashierName('a' * 31, null), 'a' * 31);
    });

    test('ID tanpa tanda hubung sepanjang apa pun tetap dicetak', () {
      expect(resolveReceiptCashierName('a' * 40, null), 'a' * 40);
    });

    test('ID di-trim', () {
      expect(resolveReceiptCashierName('  kasir-1  ', null), 'kasir-1');
    });

    test('ID yang tepat 32 karakter dengan tanda hubung menjadi Kasir', () {
      final id = '${'a' * 30}-b';
      expect(id.length, 32);
      expect(resolveReceiptCashierName(id, null), 'Kasir');
    });

    test('ID 31 karakter dengan tanda hubung tetap dicetak', () {
      final id = '${'a' * 29}-b';
      expect(id.length, 31);
      expect(resolveReceiptCashierName(id, null), id);
    });
  });
}
