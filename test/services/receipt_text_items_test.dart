import 'package:etoong/services/receipt/receipt_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fungsi ini sebelumnya privat di `receipt_preview.dart`. Perilakunya dipatok
/// apa adanya, termasuk jalur cadangan berbasis kata kunci.
void main() {
  group('extractReceiptItemNote', () {
    test('isi kurung dipakai apa adanya', () {
      expect(
        extractReceiptItemNote('Kopi Susu Gula Aren (Less Sugar, Extra Ice)'),
        'Less Sugar, Extra Ice',
      );
    });

    test('isi kurung di-trim', () {
      expect(extractReceiptItemNote('Kopi Susu (  Extra Ice  )'), 'Extra Ice');
    });

    test('kurung kosong jatuh ke jalur kata kunci', () {
      expect(extractReceiptItemNote('Kopi Susu ()'), 'Less Sugar, Extra Ice');
    });

    test('kurung berisi spasi saja juga jatuh ke kata kunci', () {
      expect(
        extractReceiptItemNote('Nasi Goreng (   )'),
        'Pedas Sedang, Telur Ceplok Matang',
      );
    });

    test('hanya kurung pertama yang dipakai', () {
      expect(extractReceiptItemNote('Kopi (Panas) Susu (Dingin)'), 'Panas');
    });

    test('kata kunci Kopi dipakai saat tidak ada kurung', () {
      expect(
        extractReceiptItemNote('Kopi Susu Gula Aren'),
        'Less Sugar, Extra Ice',
      );
    });

    test('kata kunci Nasi dipakai saat tidak ada kurung', () {
      expect(
        extractReceiptItemNote('Nasi Goreng Spesial'),
        'Pedas Sedang, Telur Ceplok Matang',
      );
    });

    test('kata kunci Kentang dipakai saat tidak ada kurung', () {
      expect(
        extractReceiptItemNote('Kentang Goreng Keju'),
        'Saus Sambal Terpisah',
      );
    });

    test('nama tanpa kurung dan tanpa kata kunci menghasilkan kosong', () {
      expect(extractReceiptItemNote('Matcha Latte Ice'), '');
      expect(extractReceiptItemNote(''), '');
    });

    test('pencocokan kata kunci peka huruf besar kecil', () {
      // KARAKTERISASI: perilaku saat ini, lihat laporan. `contains` peka huruf,
      // jadi "kopi" huruf kecil tidak mendapat catatan cadangan.
      expect(extractReceiptItemNote('kopi susu'), '');
      expect(extractReceiptItemNote('nasi goreng'), '');
    });

    test('kata kunci menang berurutan: Kopi sebelum Nasi sebelum Kentang', () {
      expect(extractReceiptItemNote('Kopi dan Nasi'), 'Less Sugar, Extra Ice');
      expect(
        extractReceiptItemNote('Nasi dan Kentang'),
        'Pedas Sedang, Telur Ceplok Matang',
      );
    });
  });

  group('extractReceiptCleanName', () {
    test('kurung beserta isinya dibuang', () {
      expect(
        extractReceiptCleanName('Kopi Susu Gula Aren (Less Sugar, Extra Ice)'),
        'Kopi Susu Gula Aren',
      );
    });

    test('spasi sebelum kurung ikut dibuang', () {
      expect(extractReceiptCleanName('Nasi Goreng   (Pedas)'), 'Nasi Goreng');
    });

    test('semua kurung dibuang, bukan hanya yang pertama', () {
      expect(
        extractReceiptCleanName('Kopi (Panas) Susu (Dingin)'),
        'Kopi Susu',
      );
    });

    test('nama tanpa kurung dikembalikan apa adanya', () {
      expect(extractReceiptCleanName('Matcha Latte Ice'), 'Matcha Latte Ice');
    });

    test('hasil akhir di-trim', () {
      expect(
        extractReceiptCleanName('  Matcha Latte Ice  '),
        'Matcha Latte Ice',
      );
    });

    test('nama yang hanya berisi kurung menjadi kosong', () {
      expect(extractReceiptCleanName('(Catatan)'), '');
    });

    test('kurung yang tidak ditutup tidak dibuang', () {
      // KARAKTERISASI: perilaku saat ini, lihat laporan. Regex butuh pasangan
      // tutup, jadi kurung buka tanpa tutup dibiarkan.
      expect(extractReceiptCleanName('Kopi (Panas'), 'Kopi (Panas');
    });
  });
}
