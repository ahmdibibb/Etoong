import 'package:flutter/material.dart';
import 'cart_colors.dart';

class CartActionButton extends StatelessWidget {
  const CartActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.isProcessing,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool isProcessing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: isProcessing ? null : onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: CartColors.border),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: CartColors.navyPrimary, size: 22),
          ),
        ),
      ),
    );
  }
}
