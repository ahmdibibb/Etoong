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

/// Catatan pesanan yang menempel di nama produk untuk tiket dapur.
///
/// Sumber pertama adalah isi kurung pada nama produk. Kalau tidak ada, dipakai
/// jalur cadangan berbasis kata kunci yang sudah ada sebelumnya. Nama produk
/// tanpa kurung dan tanpa kata kunci dikenal menghasilkan string kosong.
String extractReceiptItemNote(String name) {
  final match = RegExp(r'\((.*?)\)').firstMatch(name);
  if (match != null) {
    final note = match.group(1)?.trim() ?? '';
    if (note.isNotEmpty) return note;
  }
  if (name.contains('Kopi')) return 'Less Sugar, Extra Ice';
  if (name.contains('Nasi')) return 'Pedas Sedang, Telur Ceplok Matang';
  if (name.contains('Kentang')) return 'Saus Sambal Terpisah';
  return '';
}

/// Nama produk tanpa keterangan dalam kurung, dipakai di tiket dapur supaya
/// nama yang tercetak tetap pendek.
String extractReceiptCleanName(String name) {
  return name.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim();
}
