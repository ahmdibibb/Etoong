import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../utils/currency_formatter.dart';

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
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected ? AppColors.primary : AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(
                color: isSelected ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.onPrimary : AppColors.primary,
              ).tnum,
            ),
          ),
        );
      }).toList(),
    );
  }
}
