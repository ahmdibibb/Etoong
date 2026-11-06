import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_theme.dart';
import '../../../providers/saved_order_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/adaptive_modal.dart';
import '../../../utils/date_format.dart';

class SavedOrdersSheet extends ConsumerWidget {
  final ScrollController? scrollController;

  const SavedOrdersSheet({super.key, this.scrollController});

  static void show(BuildContext context) {
    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      useRootNavigator: true,
      barrierColor: Colors.black54,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.85,
        builder: (_, scrollController) =>
            SavedOrdersSheet(scrollController: scrollController),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(savedOrdersProvider);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bgDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.bookmark, color: AppColors.goldBase, size: 22),
                SizedBox(width: 8),
                Text(
                  'Pesanan Tersimpan',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'Tidak ada pesanan tersimpan',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.all(20),
                    itemCount: orders.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      final order = orders[index];
                      final timeAgo = DateTime.now().difference(
                        order.createdAt,
                      );
                      String timeLabel;
                      if (timeAgo.inMinutes < 60) {
                        timeLabel = '${timeAgo.inMinutes} menit lalu';
                      } else {
                        timeLabel = AppDateFormat.timeHm.format(
                          order.createdAt,
                        );
                      }

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: AppColors.cardDecoration(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.goldBase.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.table_restaurant,
                                    color: AppColors.goldBase,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        order.tableName,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${order.itemCount} item • $timeLabel',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatCurrency(order.total),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.goldBase,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Item summary (up to 3 items)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceLight.withValues(
                                  alpha: 0.5,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (
                                    int i = 0;
                                    i <
                                        (order.items.length > 3
                                            ? 3
                                            : order.items.length);
                                    i++
                                  )
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 28,
                                            child: Text(
                                              '${order.items[i].quantity}x',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.goldBase,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              order.items[i].product.name,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: AppColors.textPrimary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Text(
                                            formatCurrency(
                                              order.items[i].subtotal,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (order.items.length > 3)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        '+ ${order.items.length - 3} item lainnya...',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontStyle: FontStyle.italic,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () async {
                                      if (order.isConverted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Pesanan ini sudah dibayar di kasir lain.',
                                            ),
                                            backgroundColor: AppColors.error,
                                          ),
                                        );
                                        return;
                                      }
                                      try {
                                        await ref
                                            .read(savedOrdersProvider.notifier)
                                            .deleteOrder(order.id);
                                      } on SavedOrderPersistenceException catch (
                                        error
                                      ) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(error.toString()),
                                            backgroundColor: AppColors.error,
                                          ),
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 16,
                                    ),
                                    label: const Text('Hapus'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.error,
                                      side: const BorderSide(
                                        color: AppColors.error,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 2,
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      if (order.isConverted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Pesanan ini sudah dibayar di kasir lain.',
                                            ),
                                            backgroundColor: AppColors.error,
                                          ),
                                        );
                                        return;
                                      }
                                      final items = ref
                                          .read(savedOrdersProvider.notifier)
                                          .loadOrder(order.id);
                                      // Clear current cart and load saved items
                                      ref.read(cartProvider.notifier).clear();
                                      for (final item in items) {
                                        for (
                                          int i = 0;
                                          i < item.quantity;
                                          i++
                                        ) {
                                          ref
                                              .read(cartProvider.notifier)
                                              .addItem(item.product);
                                        }
                                      }
                                      ref
                                          .read(
                                            activeSavedOrderIdProvider.notifier,
                                          )
                                          .set(order.id);
                                      ref
                                          .read(
                                            activeSavedOrderNameProvider
                                                .notifier,
                                          )
                                          .set(order.tableName);
                                      Navigator.pop(context);
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Pesanan "${order.tableName}" dimuat ke kasir',
                                            style: const TextStyle(
                                              color: AppColors.bgDark,
                                            ),
                                          ),
                                          backgroundColor: AppColors.goldBase,
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.shopping_cart_checkout,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'Muat Transaksi',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.goldBase,
                                      foregroundColor: AppColors.bgDark,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
