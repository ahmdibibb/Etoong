import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/app_theme.dart';
import '../../../models/product.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/currency_formatter.dart';

class ProductCard extends ConsumerWidget {
  final Product product;
  final int? quantity;
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;
  final VoidCallback? onTap;
  final bool showQuantityControls;

  /// `stores.inventory_enabled` — opsional; bila `null`, dibaca selektif lewat [settingsProvider].
  final bool? inventoryEnabled;

  const ProductCard({
    super.key,
    required this.product,
    this.quantity,
    this.onAdd,
    this.onRemove,
    this.onTap,
    this.showQuantityControls = true,
    this.inventoryEnabled,
  });

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    final clean = parts.isEmpty ? 'PR' : parts[0];
    return clean.substring(0, clean.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int effectiveQty =
        quantity ??
        ref.watch(
          cartProvider.select<int>((items) {
            for (final item in items) {
              if (item.product.id == product.id) return item.quantity;
            }
            return 0;
          }),
        );
    final bool effectiveInventoryEnabled =
        inventoryEnabled ??
        ref.watch(settingsProvider.select<bool>((s) => s.inventoryEnabled));

    final stockTracked = effectiveInventoryEnabled && product.trackStock;
    final outOfStock = stockTracked && product.currentStock <= 0;
    final isUnavailable = !product.isActive || outOfStock;
    final lowStock = stockTracked && !outOfStock && product.currentStock <= 5;
    final atStockLimit = stockTracked && effectiveQty >= product.currentStock;
    final isSelected = !isUnavailable && effectiveQty > 0;

    final textTheme = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final categoryLabel = product.category.isNotEmpty ? product.category : 'Umum';
    final imageUrl = product.imageUrl?.trim() ?? '';

    final initialsThumb = Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.accent.withValues(alpha: 0.14)
            : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials(product.name),
        style: (textTheme.labelMedium ?? const TextStyle(fontSize: 12))
            .copyWith(
              fontWeight: FontWeight.w700,
              color: isSelected ? AppColors.accent : AppColors.textPrimary,
            ),
      ),
    );

    final thumbWidget = imageUrl.isNotEmpty
        ? ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            child: Image.network(
              imageUrl,
              width: 34,
              height: 34,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => initialsThumb,
            ),
          )
        : initialsThumb;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      clipBehavior: Clip.antiAlias,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: isUnavailable
              ? AppColors.surfaceMuted
              : isSelected
              ? AppColors.accentSurface
              : AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(
            color: isSelected ? AppColors.accent : AppColors.border,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: InkWell(
          onTap: isUnavailable ? null : (onTap ?? onAdd),
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Tipografi fallback / thumbnail + kategori + status stok
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (scale < 1.5) ...[thumbWidget, const SizedBox(width: 8)],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            categoryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: (textTheme.labelSmall ??
                                    const TextStyle(fontSize: 11))
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                          ),
                          if (!product.isActive)
                            Text(
                              'Nonaktif',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: (textTheme.labelSmall ??
                                      const TextStyle(fontSize: 11))
                                  .copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.onErrorSurface,
                                  ),
                            )
                          else if (stockTracked)
                            Text(
                              outOfStock
                                  ? 'Stok Habis'
                                  : 'Sisa: ${product.currentStock}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: (textTheme.labelSmall ??
                                      const TextStyle(fontSize: 11))
                                  .copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: outOfStock
                                        ? AppColors.onErrorSurface
                                        : lowStock
                                        ? AppColors.onWarningSurface
                                        : AppColors.textSecondary,
                                  )
                                  .tnum,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                // Product Name (maks 2 baris)
                Text(
                  product.name,
                  style: (textTheme.titleMedium ?? const TextStyle(fontSize: 14))
                      .copyWith(
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),

                const Spacer(),

                // Harga priceMd tnum
                Text(
                  formatCurrency(product.price),
                  style: AppTextStyles.priceMd.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                if (showQuantityControls && !isUnavailable) ...[
                  const SizedBox(height: 6),
                  _buildControls(
                    context,
                    quantity: effectiveQty,
                    atStockLimit: atStockLimit,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControls(
    BuildContext context, {
    required int quantity,
    required bool atStockLimit,
  }) {
    if (quantity <= 0) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: _circleStepperButton(
          icon: Icons.add_rounded,
          tooltip: 'Tambah jumlah',
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          onTap: onAdd,
        ),
      );
    }

    final isSingle = quantity <= 1;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _circleStepperButton(
          icon: Icons.remove_rounded,
          tooltip: isSingle ? 'Hapus item' : 'Kurangi jumlah',
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.primary,
          borderColor: AppColors.border,
          onTap: onRemove,
        ),
        Expanded(
          child: Text(
            '$quantity',
            textAlign: TextAlign.center,
            maxLines: 1,
            style: (Theme.of(context).textTheme.labelLarge ??
                    const TextStyle(fontSize: 14))
                .copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                )
                .tnum,
          ),
        ),
        _circleStepperButton(
          icon: Icons.add_rounded,
          tooltip: 'Tambah jumlah',
          backgroundColor: atStockLimit
              ? AppColors.surfaceMuted
              : AppColors.primary,
          foregroundColor: atStockLimit
              ? AppColors.textSecondary
              : AppColors.onPrimary,
          onTap: atStockLimit ? null : onAdd,
        ),
      ],
    );
  }

  Widget _circleStepperButton({
    required IconData icon,
    required String tooltip,
    required Color backgroundColor,
    required Color foregroundColor,
    Color? borderColor,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: CircleBorder(
          side: borderColor == null
              ? BorderSide.none
              : BorderSide(color: borderColor),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 18, color: foregroundColor),
          ),
        ),
      ),
    );
  }
}
