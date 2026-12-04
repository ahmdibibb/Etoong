import 'package:flutter/material.dart';

import '../../../config/app_constants.dart';
import '../../../config/app_theme.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/ticket_provider.dart';
import '../../../utils/currency_formatter.dart';

class CartPriceSummary extends StatelessWidget {
  const CartPriceSummary({
    super.key,
    required this.totals,
    required this.cartTotal,
    required this.discountAmount,
    required this.isTaxExempt,
    required this.settings,
    required this.paymentMethod,
    required this.receivedAmount,
  });

  final TicketTotals totals;
  final int cartTotal;
  final int discountAmount;
  final bool isTaxExempt;
  final SettingsState settings;
  final String paymentMethod;
  final int receivedAmount;

  @override
  Widget build(BuildContext context) {
    final taxAmount = totals.tax;
    final grandTotal = totals.total;
    final textTheme = Theme.of(context).textTheme;
    final rowLabelStyle = (textTheme.bodyMedium ?? const TextStyle(fontSize: 13))
        .copyWith(fontWeight: FontWeight.w500, color: AppColors.textSecondary);
    final rowValueStyle = (textTheme.bodyMedium ?? const TextStyle(fontSize: 13))
        .copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary)
        .tnum;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Subtotal', style: rowLabelStyle),
              Text(formatCurrency(cartTotal), style: rowValueStyle),
            ],
          ),
          if (discountAmount > 0) ...[
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Diskon',
                  style: rowLabelStyle.copyWith(color: AppColors.warning),
                ),
                Text(
                  '- ${formatCurrency(discountAmount)}',
                  style: rowValueStyle.copyWith(color: AppColors.warning),
                ),
              ],
            ),
          ],
          if (settings.taxEnabled) ...[
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isTaxExempt
                      ? 'Pajak (Bebas Pajak)'
                      : 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
                  style: rowLabelStyle.copyWith(
                    color: isTaxExempt ? AppColors.success : AppColors.info,
                  ),
                ),
                Text(
                  isTaxExempt ? 'Rp 0' : '+ ${formatCurrency(taxAmount)}',
                  style: rowValueStyle.copyWith(
                    color: isTaxExempt ? AppColors.success : AppColors.info,
                  ),
                ),
              ],
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: AppColors.border, height: 1, thickness: 1),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'Total Tagihan',
                style: (textTheme.titleSmall ?? const TextStyle(fontSize: 14))
                    .copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
              ),
              Flexible(
                child: Text(
                  formatCurrency(grandTotal),
                  style: AppTextStyles.priceLg.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (paymentMethod == PaymentMethods.tunaiLabel &&
              receivedAmount > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: receivedAmount >= grandTotal
                    ? AppColors.successSurface
                    : AppColors.errorSurface,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(
                  color: receivedAmount >= grandTotal
                      ? AppColors.success.withValues(alpha: 0.35)
                      : AppColors.error.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    receivedAmount >= grandTotal ? 'Kembalian' : 'Uang Kurang',
                    style: (textTheme.labelMedium ??
                            const TextStyle(fontSize: 12))
                        .copyWith(
                          fontWeight: FontWeight.w600,
                          color: receivedAmount >= grandTotal
                              ? AppColors.onSuccessSurface
                              : AppColors.onErrorSurface,
                        ),
                  ),
                  Text(
                    receivedAmount >= grandTotal
                        ? formatCurrency(receivedAmount - grandTotal)
                        : formatCurrency(grandTotal - receivedAmount),
                    style: (textTheme.labelLarge ??
                            const TextStyle(fontSize: 14))
                        .copyWith(
                          fontWeight: FontWeight.w700,
                          color: receivedAmount >= grandTotal
                              ? AppColors.onSuccessSurface
                              : AppColors.onErrorSurface,
                        )
                        .tnum,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
