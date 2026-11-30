import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_provider.dart';
import 'cart_provider.dart';
import 'settings_provider.dart';
import 'auth_epoch_provider.dart';

/// Potongan dan pembebasan pajak untuk tiket yang sedang dibuka.
///
/// Disimpan di provider, bukan di dalam widget, karena tiket yang sama
/// ditampilkan dua tempat di tablet (panel samping) dan satu tempat di ponsel
/// (layar pembayaran). Satu sumber angka berarti tidak ada dua total berbeda.
class TicketDiscount {
  const TicketDiscount({
    this.amount = 0,
    this.isTaxExempt = false,
    this.taxExemptReason = '',
  });

  /// Diskon nominal dalam rupiah.
  final int amount;

  /// `true` bila tiket ini sengaja dibebaskan dari pajak.
  final bool isTaxExempt;

  final String taxExemptReason;

  TicketDiscount copyWith({
    int? amount,
    bool? isTaxExempt,
    String? taxExemptReason,
  }) {
    return TicketDiscount(
      amount: amount ?? this.amount,
      isTaxExempt: isTaxExempt ?? this.isTaxExempt,
      taxExemptReason: taxExemptReason ?? this.taxExemptReason,
    );
  }
}

/// Hitungan akhir sebuah tiket. Dipisah sebagai fungsi murni supaya bisa diuji
/// tanpa widget.
class TicketTotals {
  const TicketTotals({
    required this.subtotal,
    required this.discount,
    required this.tax,
    required this.total,
  });

  final int subtotal;
  final int discount;
  final int tax;
  final int total;

  /// Kembalian untuk uang tunai yang diterima, tidak pernah negatif.
  int changeFor(int received) => (received - total).clamp(0, 999999999);
}

/// Pajak dihitung dari subtotal setelah diskon, mengikuti aturan RPC server.
TicketTotals computeTicketTotals({
  required int subtotal,
  required TicketDiscount discount,
  required bool taxEnabled,
  required double taxRate,
}) {
  final appliedDiscount = discount.amount.clamp(0, subtotal);
  final taxableBase = subtotal - appliedDiscount;
  final tax = (taxEnabled && !discount.isTaxExempt && taxRate > 0)
      ? (taxableBase * taxRate / 100).round()
      : 0;
  return TicketTotals(
    subtotal: subtotal,
    discount: appliedDiscount,
    tax: tax,
    total: taxableBase + tax,
  );
}

class TicketDiscountNotifier extends Notifier<TicketDiscount> {
  @override
  TicketDiscount build() {
    ref.watch(authEpochProvider);
    // Tiket milik sesi kasir, jadi ikut direset saat akun berganti.
    ref.watch(currentUserIdProvider);
    return const TicketDiscount();
  }

  void setAmount(int amount) => state = state.copyWith(amount: amount);

  void setTaxExempt({required bool isExempt, String? reason}) => state =
      state.copyWith(isTaxExempt: isExempt, taxExemptReason: reason ?? '');

  void reset() => state = const TicketDiscount();
}

final ticketDiscountProvider =
    NotifierProvider<TicketDiscountNotifier, TicketDiscount>(
      TicketDiscountNotifier.new,
    );

/// Total yang harus dibayar untuk tiket aktif, sudah termasuk diskon & pajak.
final ticketTotalsProvider = Provider.autoDispose<TicketTotals>((ref) {
  final subtotal = ref.watch(cartTotalProvider);
  final discount = ref.watch(ticketDiscountProvider);
  final settings = ref.watch(
    settingsProvider.select(
      (s) => (taxEnabled: s.taxEnabled, taxRate: s.taxRate),
    ),
  );
  return computeTicketTotals(
    subtotal: subtotal,
    discount: discount,
    taxEnabled: settings.taxEnabled,
    taxRate: settings.taxRate,
  );
});
