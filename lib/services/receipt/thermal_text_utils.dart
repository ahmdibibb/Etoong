/// Helper teks untuk printer thermal 58 mm (32 kolom) dan 80 mm (48 kolom).
///
/// Diekstrak dari `receipt_bluetooth_printer.dart` supaya laporan tutup kasir
/// memakai pembungkus baris yang sama persis dengan struk: tidak ada dua
/// implementasi pemotongan teks yang bisa berbeda hasil.
library;

import '../../utils/currency_formatter.dart';

class ThermalText {
  ThermalText._();

  /// Jumlah kolom Font A standar: 58 mm = 32, 80 mm = 48.
  static int cols(String paperSize) => paperSize == '80mm' ? 48 : 32;

  static String divider(int cols) => '-' * cols;

  /// Pecah teks per kata agar tidak melebihi [cols].
  static List<String> wrap(String text, int cols) {
    if (text.trim().isEmpty) return const [];
    final words = text.trim().split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';

    for (final word in words) {
      if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= cols) {
        current += ' $word';
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  /// Kiri + kanan pada satu baris; bila tidak cukup, kanan dipindah ke baris
  /// berikutnya dan rata kanan.
  static List<String> row(String left, String right, int cols) {
    if (left.length + right.length + 1 <= cols) {
      return [pad(left, right, cols)];
    }
    return [left, padRight(right, cols)];
  }

  static String pad(String left, String right, int cols) {
    final space = cols - left.length - right.length;
    if (space > 0) return left + (' ' * space) + right;
    return '$left $right';
  }

  static String padRight(String text, int cols) {
    final space = cols - text.length;
    if (space > 0) return (' ' * space) + text;
    return text;
  }

  /// Baris rata tengah (dipotong bila lebih panjang dari [cols]).
  static String center(String text, int cols) {
    final trimmed = text.trim();
    if (trimmed.length >= cols) return trimmed;
    final left = (cols - trimmed.length) ~/ 2;
    return (' ' * left) + trimmed;
  }

  /// Nominal rupiah untuk kertas thermal.
  static String money(int amount) => CurrencyFormatter.format(amount);
}
