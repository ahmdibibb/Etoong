import 'dart:math';

/// Pembuat kunci idempotensi untuk operasi tulis yang tidak boleh terduplikasi
/// (checkout, penerimaan barang, posting opname, buka/tutup shift).
///
/// Kunci dibentuk SEKALI per percobaan aksi dan dipakai ulang saat retry,
/// sehingga server dapat mengenali percobaan yang sama dan mengembalikan
/// hasil sebelumnya alih-alih membuat dokumen kedua.
class Idempotency {
  Idempotency._();

  static final Random _random = Random.secure();

  /// Kunci unik ber-prefix agar mudah dibaca di log server.
  static String newKey(String scope) {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final suffix = List.generate(
      4,
      (_) => _random.nextInt(0x10000).toRadixString(16).padLeft(4, '0'),
    ).join();
    return '$scope:$ts:$suffix';
  }
}
