import 'package:flutter/material.dart';
import '../../../config/app_constants.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/ticket_provider.dart';
import '../../../utils/currency_formatter.dart';
import 'cart_colors.dart';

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

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CartColors.border),
      ),
      child: Column(
        children: [
          // Subtotal
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Subtotal',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: CartColors.textSecondary,
                ),
              ),
              Text(
                formatCurrency(cartTotal),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: CartColors.textPrimary,
                ),
              ),
            ],
          ),

          // Discount (if any)
          if (discountAmount > 0) ...[
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Diskon',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: CartColors.amberWarning,
                  ),
                ),
                Text(
                  '- ${formatCurrency(discountAmount)}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: CartColors.amberWarning,
                  ),
                ),
              ],
            ),
          ],

          // Tax (if enabled)
          if (settings.taxEnabled) ...[
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isTaxExempt
                      ? 'Pajak (Bebas Pajak)'
                      : 'Pajak (${settings.taxRate.toStringAsFixed(0)}%)',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isTaxExempt
                        ? CartColors.greenSuccess
                        : CartColors.skyTax,
                  ),
                ),
                Text(
                  isTaxExempt ? 'Rp 0' : '+ ${formatCurrency(taxAmount)}',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isTaxExempt
                        ? CartColors.greenSuccess
                        : CartColors.skyTax,
                  ),
                ),
              ],
            ),
          ],

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: CartColors.border, height: 1),
          ),

          // Grand Total Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Text(
                'Total Tagihan',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: CartColors.textPrimary,
                ),
              ),
              Text(
                formatCurrency(grandTotal),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: CartColors.textPrimary,
                ),
              ),
            ],
          ),

          // Kembalian (if cash and received amount entered)
          if (paymentMethod == PaymentMethods.tunaiLabel &&
              receivedAmount > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: receivedAmount >= grandTotal
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: receivedAmount >= grandTotal
                      ? const Color(0xFFBBF7D0)
                      : const Color(0xFFFECACA),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    receivedAmount >= grandTotal ? 'Kembalian' : 'Uang Kurang',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: receivedAmount >= grandTotal
                          ? CartColors.greenSuccess
                          : CartColors.redDanger,
                    ),
                  ),
                  Text(
                    receivedAmount >= grandTotal
                        ? formatCurrency(receivedAmount - grandTotal)
                        : formatCurrency(grandTotal - receivedAmount),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: receivedAmount >= grandTotal
                          ? CartColors.greenSuccess
                          : CartColors.redDanger,
                    ),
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
