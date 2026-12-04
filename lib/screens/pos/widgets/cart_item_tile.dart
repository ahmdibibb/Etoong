import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/cart_item.dart';
import '../../../utils/currency_formatter.dart';

class CartItemTile extends StatelessWidget {
  final CartItem item;
  final VoidCallback? onAdd;
  final VoidCallback onRemove;
  final bool isInactive;

  const CartItemTile({
    super.key,
    required this.item,
    required this.onAdd,
    required this.onRemove,
    this.isInactive = false,
  });

  @override
  Widget build(BuildContext context) {
    final isSingle = item.quantity <= 1;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Product Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (textTheme.titleMedium ?? const TextStyle(fontSize: 15))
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
                const SizedBox(height: 4),
                Text(
                  '@ ${formatCurrency(item.product.price)}',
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
          const SizedBox(width: 12),

          // Total Price & Stepper
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatCurrency(item.subtotal),
                style: AppTextStyles.priceMd.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _stepperBtn(
                      icon: isSingle
                          ? Icons.delete_outline_rounded
                          : Icons.remove_rounded,
                      color: isSingle ? AppColors.error : AppColors.textPrimary,
                      onTap: onRemove,
                      tooltip: isSingle ? 'Hapus item' : 'Kurangi jumlah',
                    ),
                    Container(
                      constraints: const BoxConstraints(minWidth: 28),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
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
                      _stepperBtn(
                        icon: Icons.add_rounded,
                        color: AppColors.textPrimary,
                        onTap: onAdd!,
                        tooltip: 'Tambah jumlah',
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

  Widget _stepperBtn({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required String tooltip,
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
