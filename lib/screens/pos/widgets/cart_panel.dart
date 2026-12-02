import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/cart_item.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/ticket_provider.dart';
import '../../../utils/currency_formatter.dart';

/// Tiket pesanan yang selalu terbuka di sisi kanan layar kasir tablet.
///
/// Widget ini hanya UI: semua angka berasal dari [cartProvider] dan
/// [ticketTotalsProvider], dan pembayaran tetap ditangani `CartScreen`.
/// Menekan "Bayar" membuka jalur pembayaran yang sama dengan ponsel, jadi
/// tidak ada logika transaksi yang disalin ke sini.
class CartPanel extends ConsumerWidget {
  const CartPanel({super.key, required this.width});

  /// Lebar panel; dipakai juga oleh pemanggil untuk menghitung zona katalog.
  final double width;

  static const Color _navy = Color(0xFF0F172A);
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textSecondary = Color(0xFF64748B);

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _addItem(BuildContext context, WidgetRef ref, CartItem item) {
    final settings = ref.read(settingsProvider);
    final added = ref
        .read(cartProvider.notifier)
        .addItem(
          item.product,
          checkStock: settings.inventoryEnabled && item.product.trackStock,
          availableStock: item.product.currentStock,
        );
    if (!added) {
      final remaining = item.product.currentStock.clamp(0, 1 << 30);
      _showMessage(
        context,
        remaining == 0
            ? 'Stok ${item.product.name} habis.'
            : 'Stok ${item.product.name} hanya tersisa $remaining.',
      );
    }
  }

  Future<void> _clearTicket(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Kosongkan tiket?',
          style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Semua item di tiket ini akan dihapus. Diskon dan pembebasan pajak '
          'ikut direset.',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: _textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Kosongkan'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    ref.read(cartProvider.notifier).clear();
    ref.read(ticketDiscountProvider.notifier).reset();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final blockedProducts = ref.watch(blockedCartProductIdsProvider);
    final totals = ref.watch(ticketTotalsProvider);
    final discount = ref.watch(ticketDiscountProvider);
    final itemCount = ref.watch(cartItemCountProvider);

    return SizedBox(
      width: width,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(left: BorderSide(color: _border, width: 1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, ref, itemCount, cart.isEmpty),
            const Divider(height: 1, thickness: 1, color: _border),
            Expanded(
              child: cart.isEmpty
                  ? _buildEmptyState(context)
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      itemCount: cart.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = cart[index];
                        return _CompactTicketItem(
                          item: item,
                          isInactive: blockedProducts.contains(item.product.id),
                          onAdd: blockedProducts.contains(item.product.id)
                              ? null
                              : () => _addItem(context, ref, item),
                          onRemove: () => ref
                              .read(cartProvider.notifier)
                              .removeItem(item.product),
                        );
                      },
                    ),
            ),
            if (cart.isNotEmpty) ...[
              const Divider(height: 1, thickness: 1, color: _border),
              _buildFooter(
                context,
                totals,
                discount,
                blockedProducts.isNotEmpty,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    WidgetRef ref,
    int itemCount,
    bool isEmpty,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_rounded, size: 18, color: _navy),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Tiket Aktif',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
                Text(
                  isEmpty ? 'Belum ada item' : '$itemCount item',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (!isEmpty)
            Tooltip(
              message: 'Kosongkan tiket',
              child: IconButton(
                onPressed: () => _clearTicket(context, ref),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                color: const Color(0xFFDC2626),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 24,
                color: _textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Tiket masih kosong',
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Ketuk produk di katalog kiri untuk menambahkannya ke tiket.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: _textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    TicketTotals totals,
    TicketDiscount discount,
    bool blocked,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      color: const Color(0xFFFCFDFE),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _summaryRow('Subtotal', formatCurrency(totals.subtotal)),
          if (totals.discount > 0) ...[
            const SizedBox(height: 4),
            _summaryRow(
              'Diskon',
              '− ${formatCurrency(totals.discount)}',
              valueColor: const Color(0xFFDC2626),
            ),
          ],
          if (totals.tax > 0) ...[
            const SizedBox(height: 4),
            _summaryRow('Pajak PB1', formatCurrency(totals.tax)),
          ],
          if (discount.isTaxExempt) ...[
            const SizedBox(height: 4),
            _summaryRow(
              'Bebas pajak',
              discount.taxExemptReason.isEmpty
                  ? 'Tanpa keterangan'
                  : discount.taxExemptReason,
              valueColor: const Color(0xFF0284C7),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, thickness: 1, color: _border),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Total',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatCurrency(totals.total),
                    style: GoogleFonts.inter(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: _navy,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (blocked)
            const Text('Keluarkan produk nonaktif sebelum membayar.'),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: blocked ? null : () => context.push('/cart'),
              icon: const Icon(Icons.point_of_sale_rounded, size: 20),
              label: Text(
                'Bayar',
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _navy,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: _textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? _navy,
            ),
          ),
        ),
      ],
    );
  }
}

/// Baris tiket versi padat: nama, harga satuan, total, dan stepper dalam satu
/// baris supaya muat banyak item di kolom sempit tanpa mengorbankan ukuran
/// tombol sentuh.
class _CompactTicketItem extends StatelessWidget {
  const _CompactTicketItem({
    required this.item,
    required this.onAdd,
    required this.onRemove,
    required this.isInactive,
  });

  final CartItem item;
  final VoidCallback? onAdd;
  final VoidCallback onRemove;
  final bool isInactive;

  static const Color _navy = Color(0xFF0F172A);
  static const Color _border = Color(0xFFE2E8F0);
  static const Color _textSecondary = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final isSingle = item.quantity <= 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _navy,
                    height: 1.25,
                  ),
                ),
                if (isInactive) const Text('Produk nonaktif'),
                const SizedBox(height: 3),
                Text(
                  '${formatCurrency(item.product.price)} × ${item.quantity}',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatCurrency(item.subtotal),
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _stepper(
                      icon: isSingle
                          ? Icons.delete_outline_rounded
                          : Icons.remove_rounded,
                      color: isSingle ? const Color(0xFFEF4444) : _navy,
                      tooltip: isSingle ? 'Hapus item' : 'Kurangi jumlah',
                      onTap: onRemove,
                    ),
                    Container(
                      constraints: const BoxConstraints(minWidth: 34),
                      alignment: Alignment.center,
                      child: Text(
                        '${item.quantity}',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _navy,
                        ),
                      ),
                    ),
                    if (onAdd != null)
                      _stepper(
                        icon: Icons.add_rounded,
                        color: _navy,
                        tooltip: 'Tambah jumlah',
                        onTap: onAdd!,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepper({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }
}
