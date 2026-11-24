/// Teks struk yang dipakai bersama oleh pratinjau, printer PDF, dan printer
/// Bluetooth.
///
/// Isi setiap fungsi di sini identik dengan versi yang sebelumnya diduplikasi
/// di tiga file. Kalau perilakunya perlu berubah, ubah di satu tempat ini dan
/// jalankan test ketiga jalur cetak.
library;

/// Nama kasir yang dicetak di struk.
///
/// Urutan prioritas dipertahankan apa adanya dari versi sebelumnya:
/// 1. `cashierName` yang tidak kosong menang, dan di-trim.
/// 2. ID kosong menjadi `'Kasir'`.
/// 3. ID berbentuk UUID (mengandung `-` dan panjang >= 32) menjadi `'Kasir'`,
///    supaya hash mentah tidak ikut tercetak di kertas thermal.
/// 4. Selain itu ID dipakai dan di-trim.
String resolveReceiptCashierName(String? cashierId, String? cashierName) {
  if (cashierName != null && cashierName.trim().isNotEmpty) {
    return cashierName.trim();
  }
  if (cashierId == null || cashierId.trim().isEmpty) {
    return 'Kasir';
  }
  if (cashierId.contains('-') && cashierId.length >= 32) {
    return 'Kasir';
  }
  return cashierId.trim();
}
