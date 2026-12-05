import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_theme.dart';
import '../../../providers/saved_order_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_error_message.dart';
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
    final inactive = ref.watch(inactiveProductIdsProvider);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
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
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.bookmark, color: AppColors.primary, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pesanan Tersimpan',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: orders.isEmpty
                ? SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 48,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bookmark_border,
                              color: AppColors.primary,
                              size: 32,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'Belum ada pesanan tersimpan',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Simpan keranjang dari kasir agar pesanan muncul di sini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: scrollController,
                    padding: EdgeInsets.symmetric(
                      horizontal: MediaQuery.sizeOf(context).width < 400
                          ? 12
                          : 20,
                      vertical: 20,
                    ),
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
                        decoration: AppColors.cardDecoration(withShadow: false),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final stackAmount =
                                    constraints.maxWidth < 360 ||
                                    MediaQuery.textScalerOf(context).scale(1) >
                                        1.2;
                                final identity = Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.table_restaurant,
                                        color: AppColors.primary,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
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
                                  ],
                                );
                                final amount = Text(
                                  formatCurrency(order.total),
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                );

                                if (stackAmount) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      identity,
                                      const SizedBox(height: 8),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: amount,
                                      ),
                                    ],
                                  );
                                }

                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: identity),
                                    const SizedBox(width: 16),
                                    amount,
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceMuted.withValues(
                                  alpha: 0.5,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusSm,
                                ),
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
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              inactive.contains(
                                                    order.items[i].product.id,
                                                  )
                                                  ? '${order.items[i].product.name} (Nonaktif)'
                                                  : order.items[i].product.name,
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
                                              color: AppColors.textSecondary,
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
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (order.items.any(
                              (item) => inactive.contains(item.product.id),
                            ))
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text(
                                  'Keluarkan produk nonaktif sebelum membayar.',
                                ),
                              ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _SyncStatus(status: order.syncStatus),
                                if (order.syncStatus ==
                                    SavedOrderSyncStatus.retry)
                                  TextButton(
                                    onPressed: () => ref
                                        .read(savedOrdersProvider.notifier)
                                        .retrySync(force: true),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.primary,
                                      minimumSize: const Size(44, 44),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    child: const Text(
                                      'Coba sinkronkan',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final stackActions =
                                    constraints.maxWidth < 420 ||
                                    MediaQuery.textScalerOf(context).scale(1) >
                                        1.2;
                                final deleteButton = OutlinedButton.icon(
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
                                          content: Text(userMessage(error)),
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
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                    minimumSize: const Size(44, 48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                );
                                final loadButton = ElevatedButton.icon(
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
                                    ref.read(cartProvider.notifier).clear();
                                    for (final item in items) {
                                      for (int i = 0; i < item.quantity; i++) {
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
                                          activeSavedOrderNameProvider.notifier,
                                        )
                                        .set(order.tableName);
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Pesanan "${order.tableName}" dimuat ke kasir',
                                          style: const TextStyle(
                                            color: AppColors.surface,
                                          ),
                                        ),
                                        backgroundColor: AppColors.primary,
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
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: AppColors.surface,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                    minimumSize: const Size(44, 48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                );

                                if (stackActions) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      loadButton,
                                      const SizedBox(height: 8),
                                      deleteButton,
                                    ],
                                  );
                                }

                                return Row(
                                  children: [
                                    Expanded(child: deleteButton),
                                    const SizedBox(width: 12),
                                    Expanded(flex: 2, child: loadButton),
                                  ],
                                );
                              },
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

class _SyncStatus extends StatelessWidget {
  const _SyncStatus({required this.status});

  final SavedOrderSyncStatus status;

  @override
  Widget build(BuildContext context) {
    final presentation = _SyncPresentation.from(status);

    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: presentation.background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(presentation.icon, size: 16, color: presentation.foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              presentation.label,
              style: TextStyle(
                color: presentation.foreground,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncPresentation {
  const _SyncPresentation({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;

  factory _SyncPresentation.from(SavedOrderSyncStatus status) {
    return switch (status) {
      SavedOrderSyncStatus.queued => const _SyncPresentation(
        label: 'Menunggu sinkronisasi',
        icon: Icons.schedule_outlined,
        foreground: Color(0xFF9A3412),
        background: Color(0xFFFFF7ED),
      ),
      SavedOrderSyncStatus.syncing => const _SyncPresentation(
        label: 'Sedang menyinkronkan',
        icon: Icons.sync,
        foreground: Color(0xFF1E40AF),
        background: Color(0xFFDBEAFE),
      ),
      SavedOrderSyncStatus.acknowledged => const _SyncPresentation(
        label: 'Tersinkron',
        icon: Icons.check_circle_outline,
        foreground: Color(0xFF166534),
        background: Color(0xFFDCFCE7),
      ),
      SavedOrderSyncStatus.retry => const _SyncPresentation(
        label: 'Akan dicoba lagi',
        icon: Icons.refresh,
        foreground: Color(0xFF92400E),
        background: Color(0xFFFEF3C7),
      ),
      SavedOrderSyncStatus.conflict => const _SyncPresentation(
        label: 'Perlu ditinjau',
        icon: Icons.report_problem_outlined,
        foreground: Color(0xFF991B1B),
        background: Color(0xFFFEE2E2),
      ),
      SavedOrderSyncStatus.blocked => const _SyncPresentation(
        label: 'Sinkronisasi terhenti',
        icon: Icons.block_outlined,
        foreground: Color(0xFF374151),
        background: Color(0xFFE5E7EB),
      ),
    };
  }
}
