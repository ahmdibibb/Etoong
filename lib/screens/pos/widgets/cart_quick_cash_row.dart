import 'package:flutter/material.dart';
import '../../../utils/currency_formatter.dart';
import 'cart_colors.dart';

class CartQuickCashRow extends StatelessWidget {
  const CartQuickCashRow({
    super.key,
    required this.suggestions,
    required this.grandTotal,
    required this.receivedAmount,
    required this.onAmountSelected,
  });

  final List<int> suggestions;
  final int grandTotal;
  final int receivedAmount;
  final ValueChanged<int> onAmountSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: suggestions.map((amount) {
        final isPas = amount == grandTotal;
        final isSelected = receivedAmount == amount;
        final label = isPas
            ? 'Pas (${formatCurrency(amount)})'
            : formatCurrency(amount);

        return InkWell(
          onTap: () => onAmountSelected(amount),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isSelected
                  ? CartColors.navyPrimary
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? CartColors.navyPrimary : CartColors.border,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : CartColors.navyPrimary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
