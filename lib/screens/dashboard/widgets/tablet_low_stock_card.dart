import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_theme.dart';
import '../../../models/product.dart';
import '../../../providers/product_provider.dart';
import '../../../utils/app_error_message.dart';
import '../../../widgets/app_badge.dart';

/// Kartu peringatan stok rendah pada dashboard tablet.
class TabletLowStockCard extends ConsumerWidget {
  const TabletLowStockCard({super.key});

  IconData _getProductIcon(Product product) {
    final cat = product.category.toLowerCase();
    if (cat.contains('kopi') ||
        cat.contains('minum') ||
        cat.contains('drink') ||
        cat.contains('coffee')) {
      return Icons.local_cafe_rounded;
    }
    if (cat.contains('makan') || cat.contains('food') || cat.contains('dish')) {
      return Icons.restaurant_rounded;
    }
    if (cat.contains('snack') ||
        cat.contains('camilan') ||
        cat.contains('roti')) {
      return Icons.cookie_rounded;
    }
    return Icons.inventory_2_outlined;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productsAsync = ref.watch(productsProvider);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: AppColors.cardDecoration(radius: AppTheme.radiusLg),
      child: productsAsync.when(
        loading: () => const SizedBox(
          height: 160,
          child: Center(
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.accent,
            ),
          ),
        ),
        error: (err, _) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text(
              userMessage(err),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
        data: (products) {
          final lowStockProducts =
              products.where((product) => product.isLowStock).toList()
                ..sort((a, b) => a.currentStock.compareTo(b.currentStock));
          final count = lowStockProducts.length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 20,
                          color: count > 0
                              ? AppColors.error
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Peringatan Stok Rendah',
                            style: textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: AppBadge(
                      label: count > 0
                          ? '$count Item Menipis'
                          : 'Semua Stok Aman',
                      tone: count > 0
                          ? AppBadgeTone.error
                          : AppBadgeTone.success,
                      compact: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (lowStockProducts.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 24,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                        size: 32,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Semua Stok Bahan & Produk Aman',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tidak ada produk aktif yang berada di bawah ambang batas stok minimum.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: lowStockProducts.take(3).length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = lowStockProducts[index];
                    final criticalThreshold = (item.minStock / 2).floor();
                    final isCritical = item.currentStock <= criticalThreshold;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.errorSurface.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: AppColors.cardDecoration(
                              radius: AppTheme.radiusMd,
                            ),
                            child: Icon(
                              _getProductIcon(item),
                              size: 20,
                              color: AppColors.onErrorSurface,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: (textTheme.bodyMedium ??
                                          const TextStyle(fontSize: 13.5))
                                      .copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Batas Minimum: ${item.minStock} ${item.unit}',
                                  style: (textTheme.bodySmall ??
                                          const TextStyle(fontSize: 12))
                                      .copyWith(color: AppColors.textSecondary)
                                      .tnum,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Sisa ${item.currentStock} ${item.unit}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: (textTheme.bodyMedium ??
                                          const TextStyle(fontSize: 13.5))
                                      .copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.onErrorSurface,
                                      )
                                      .tnum,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.currentStock == 0
                                      ? 'Stok Habis'
                                      : (isCritical
                                            ? 'Perlu Restock Segera'
                                            : 'Mendekati Batas'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: isCritical
                                        ? AppColors.onErrorSurface
                                        : AppColors.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/products'),
                  icon: const Icon(Icons.inventory_rounded, size: 17),
                  label: const Text('Perbarui Stok & PO Bahan'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
