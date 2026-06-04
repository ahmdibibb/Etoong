import 'package:flutter/material.dart';
import '../../../models/cart_item.dart';
import '../../../utils/currency_formatter.dart';

class CartItemTile extends StatelessWidget {
  final CartItem item;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const CartItemTile({
    super.key,
    required this.item,
    required this.onAdd,
    required this.onRemove,
  });

  static const Color _textPrimary = Color(0xFF1A2B48);
  static const Color _textSecondary = Color(0xFF6B7280);
  static const Color _accent = Color(0xFF1A2B48);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.product.name,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  letterSpacing: 0.2,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatCurrency(item.product.price),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
        ),
        Text(
          formatCurrency(item.subtotal),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
        const SizedBox(width: 16),
        Row(
          children: [
            _circularBtn(
              Icons.remove,
              onRemove,
            ),
            Container(
              width: 24,
              alignment: Alignment.center,
              child: Text(
                '${item.quantity}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: _accent,
                ),
              ),
            ),
            _circularBtn(
              Icons.add,
              onAdd,
            ),
          ],
        ),
      ],
    );
  }

  Widget _circularBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.grey.shade500, width: 1),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 14, color: _accent),
      ),
    );
  }
}
