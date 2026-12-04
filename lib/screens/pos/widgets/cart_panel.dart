import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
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
    final textTheme = Theme.of(context).textTheme;
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        ),
        title: Text(
          'Kosongkan tiket?',
          style: (textTheme.titleMedium ?? const TextStyle(fontSize: 16))
              .copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
        ),
        content: Text(
          'Semua item di tiket ini akan dihapus. Diskon dan pembebasan pajak '
          'ikut direset.',
          style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
              .copyWith(color: AppColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              shape: buttonShape,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.onPrimary,
              elevation: 0,
              shape: buttonShape,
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
          color: AppColors.surface,
          border: Border(left: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, ref, itemCount, cart.isEmpty),
            const Divider(height: 1, thickness: 1, color: AppColors.border),
            Expanded(
              child: cart.isEmpty
                  ? _buildEmptyState(context)
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: cart.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        thickness: 1,
                        color: AppColors.border,
                      ),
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
              const Divider(height: 1, thickness: 1, color: AppColors.border),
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
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
      child: Row(
        children: [
          const Icon(
            Icons.receipt_long_rounded,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Tiket Aktif',
                  style: (textTheme.titleSmall ?? const TextStyle(fontSize: 14))
                      .copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                ),
                Text(
                  isEmpty ? 'Belum ada item' : '$itemCount item',
                  style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                      .copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      )
                      .tnum,
                ),
              ],
            ),
          ),
          if (!isEmpty)
            IconButton(
              tooltip: 'Kosongkan tiket',
              onPressed: () => _clearTicket(context, ref),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              color: AppColors.error,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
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
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 24,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Tiket masih kosong',
              style: (textTheme.titleMedium ?? const TextStyle(fontSize: 15))
                  .copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Ketuk produk di katalog kiri untuk menambahkannya ke tiket.',
              textAlign: TextAlign.center,
              style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                  .copyWith(color: AppColors.textSecondary, height: 1.4),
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
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _summaryRow(context, 'Subtotal', formatCurrency(totals.subtotal)),
          if (totals.discount > 0) ...[
            const SizedBox(height: 4),
            _summaryRow(
              context,
              'Diskon',
              '− ${formatCurrency(totals.discount)}',
              valueColor: AppColors.error,
            ),
          ],
          if (totals.tax > 0) ...[
            const SizedBox(height: 4),
            _summaryRow(context, 'Pajak PB1', formatCurrency(totals.tax)),
          ],
          if (discount.isTaxExempt) ...[
            const SizedBox(height: 4),
            _summaryRow(
              context,
              'Bebas pajak',
              discount.taxExemptReason.isEmpty
                  ? 'Tanpa keterangan'
                  : discount.taxExemptReason,
              valueColor: AppColors.info,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, thickness: 1, color: AppColors.border),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Total',
                style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                    .copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    formatCurrency(totals.total),
                    style: AppTextStyles.priceLg.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (blocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Keluarkan produk nonaktif sebelum membayar.',
                style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                    .copyWith(color: AppColors.onErrorSurface),
              ),
            ),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: blocked ? null : () => context.push('/cart'),
              icon: const Icon(Icons.point_of_sale_rounded, size: 20),
              label: const Text('Bayar'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final style =
        (Theme.of(context).textTheme.bodySmall ?? const TextStyle(fontSize: 12))
            .tnum;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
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
            style: style.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Baris tiket datar di dalam [CartPanel] (tanpa kartu bersarang, dipisah
/// hairline 1 dp antar baris dengan tombol sentuh 48 dp).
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

  @override
  Widget build(BuildContext context) {
    final isSingle = item.quantity <= 1;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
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
                  style: (textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
                      .copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                ),
                if (isInactive)
                  Text(
                    'Produk nonaktif',
                    style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                        .copyWith(color: AppColors.onErrorSurface),
                  ),
                const SizedBox(height: 3),
                Text(
                  '${formatCurrency(item.product.price)} × ${item.quantity}',
                  style: (textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                      .copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      )
                      .tnum,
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
                style: AppTextStyles.priceMd.copyWith(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _stepper(
                      icon: isSingle
                          ? Icons.delete_outline_rounded
                          : Icons.remove_rounded,
                      color: isSingle ? AppColors.error : AppColors.primary,
                      tooltip: isSingle ? 'Hapus item' : 'Kurangi jumlah',
                      onTap: onRemove,
                    ),
                    Container(
                      constraints: const BoxConstraints(minWidth: 28),
                      alignment: Alignment.center,
                      child: Text(
                        '${item.quantity}',
                        style: (textTheme.labelLarge ??
                                const TextStyle(fontSize: 14))
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            )
                            .tnum,
                      ),
                    ),
                    if (onAdd != null)
                      _stepper(
                        icon: Icons.add_rounded,
                        color: AppColors.primary,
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
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}
