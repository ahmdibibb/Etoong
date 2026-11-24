import 'package:etoong/config/app_constants.dart';
import 'package:etoong/providers/settings_provider.dart';
import 'package:etoong/services/receipt/preview/receipt_sample_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Data contoh pratinjau struk dipindah dari `showSampleReceiptDialog`. Isinya
/// dipatok apa adanya supaya pemindahan tidak diam-diam mengubah angka, nama
/// produk, atau cara pajak dihitung.
SettingsState _settings({bool taxEnabled = false, double taxRate = 0}) =>
    SettingsState(
      storeName: 'Toko A',
      storeAddress: 'Jl. Contoh 1',
      storePhone: '021',
      taxEnabled: taxEnabled,
      taxName: 'PPN',
      taxRate: taxRate,
      receiptType: 'Pembayaran',
      paperSize: '80mm',
    );

void main() {
  group('contoh tiket dapur', () {
    test('empat item tanpa harga dan nomor DAPUR #04', () {
      final tx = buildSampleDapurTransaction();

      expect(tx.id, 'sample-kitchen-tx');
      expect(tx.invoiceNumber, 'DAPUR #04');
      expect(tx.paymentMethod, 'Pesanan Dapur');
      expect(tx.cashierId, 'Budi Santoso');
      expect(tx.items, hasLength(4));
      expect(tx.totalAmount, 102000);
      expect(tx.subtotalAmount, 102000);
      expect(tx.taxAmount, 0);
      expect(tx.discountAmount, 0);
      // Kuantitas 2 + 1 + 1 + 1 = 5 porsi.
      expect(tx.items.fold<int>(0, (s, i) => s + i.quantity), 5);
    });

    test('nama produk membawa catatan dalam kurung', () {
      final names = buildSampleDapurTransaction().items
          .map((i) => i.productName)
          .toList();

      expect(names[0], 'Kopi Susu Gula Aren (Less Sugar, Extra Ice)');
      expect(
        names[1],
        'Nasi Goreng Spesial (Pedas Sedang, Telur Ceplok Matang)',
      );
      expect(names[2], 'Matcha Latte Ice (No Whipped Cream)');
      expect(names[3], 'Kentang Goreng Keju (Saus Sambal Terpisah)');
    });

    test('tanggal contoh memakai waktu sekarang, bukan tanggal tetap', () {
      // Data contoh harus ikut waktu dialog dibuka; golden memakai transaksi
      // sendiri yang tanggalnya dikunci.
      final before = DateTime.now();
      final tx = buildSampleDapurTransaction();
      final after = DateTime.now();

      expect(tx.createdAt.isBefore(before), isFalse);
      expect(tx.createdAt.isAfter(after), isFalse);
    });
  });

  group('contoh struk tagihan', () {
    test('subtotal dan pajak mengikuti pengaturan toko', () {
      final tanpaPajak = buildSampleTagihanTransaction(_settings());
      expect(tanpaPajak.subtotalAmount, 102000);
      expect(tanpaPajak.taxAmount, 0);
      expect(tanpaPajak.totalAmount, 102000);

      final denganPajak = buildSampleTagihanTransaction(
        _settings(taxEnabled: true, taxRate: 11),
      );
      expect(denganPajak.taxAmount, 11220);
      expect(denganPajak.totalAmount, 113220);
    });

    test('identitas dan metode belum lunas', () {
      final tx = buildSampleTagihanTransaction(_settings());

      expect(tx.id, 'sample-bill-tx');
      expect(tx.invoiceNumber, 'BILL/20261024/002');
      expect(tx.paymentMethod, 'Belum Lunas');
      expect(tx.cashierId, 'Budi Santoso');
      expect(tx.items, hasLength(4));
      expect(tx.discountAmount, 0);
    });

    test('pajak dibulatkan, bukan dipotong', () {
      // 102000 * 2.5 / 100 = 2550 tepat; 102000 * 1.25 / 100 = 1275 tepat.
      expect(
        buildSampleTagihanTransaction(
          _settings(taxEnabled: true, taxRate: 2.5),
        ).taxAmount,
        2550,
      );
    });
  });

  group('contoh struk pembayaran', () {
    test('subtotal dan pajak mengikuti pengaturan toko', () {
      final tanpaPajak = buildSamplePembayaranTransaction(_settings());
      expect(tanpaPajak.subtotalAmount, 102000);
      expect(tanpaPajak.taxAmount, 0);
      expect(tanpaPajak.totalAmount, 102000);

      final denganPajak = buildSamplePembayaranTransaction(
        _settings(taxEnabled: true, taxRate: 11),
      );
      expect(denganPajak.taxAmount, 11220);
      expect(denganPajak.totalAmount, 113220);
    });

    test('identitas dan metode tunai', () {
      final tx = buildSamplePembayaranTransaction(_settings());

      expect(tx.id, 'sample-preview-tx');
      expect(tx.invoiceNumber, 'INV/20261024/POS-0089');
      expect(tx.paymentMethod, PaymentMethods.cashDb);
      expect(tx.cashierId, 'Budi Santoso');
      expect(tx.items, hasLength(4));
    });

    test('nama produk tanpa catatan kurung', () {
      final names = buildSamplePembayaranTransaction(
        _settings(),
      ).items.map((i) => i.productName).toList();

      expect(names, [
        'Kopi Susu Gula Aren',
        'Nasi Goreng Spesial',
        'Matcha Latte Ice',
        'Kentang Goreng Keju',
      ]);
    });

    test('kembalian contoh dihitung dari uang 120000', () {
      final tx = buildSamplePembayaranTransaction(_settings());
      // Ini yang dipakai showSampleReceiptDialog: (120000 - total).clamp(0, ...).
      expect((120000 - tx.totalAmount).clamp(0, 1000000), 18000);

      final kenaPajak = buildSamplePembayaranTransaction(
        _settings(taxEnabled: true, taxRate: 11),
      );
      expect((120000 - kenaPajak.totalAmount).clamp(0, 1000000), 6780);
    });
  });
}
