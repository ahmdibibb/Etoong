import 'package:flutter/material.dart';
import 'cart_colors.dart';

class CartPaymentMethodTab extends StatelessWidget {
  const CartPaymentMethodTab({
    super.key,
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onSelected,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () => onSelected(label),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 38,
          decoration: BoxDecoration(
            color: isSelected ? CartColors.navyPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : CartColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? Colors.white : CartColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
