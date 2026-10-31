// === Currency Formatter ===
String formatCurrency(int amount) {
  final formatted = amount.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return 'Rp $formatted';
}

class CurrencyFormatter {
  static String format(int amount) => formatCurrency(amount);

  static String formatNumber(dynamic number) {
    if (number == null) return '0';
    final n = number is num ? number.toInt() : (int.tryParse(number.toString()) ?? 0);
    return n.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]}.',
    );
  }
}
