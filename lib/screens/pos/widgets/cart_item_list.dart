import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/cart_item.dart';
import '../../../models/product.dart';
import 'cart_item_tile.dart';

class CartItemList extends StatelessWidget {
  const CartItemList({
    super.key,
    required this.cart,
    required this.blockedProducts,
    required this.onAdd,
    required this.onRemove,
  });

  final List<CartItem> cart;
  final Set<String> blockedProducts;
  final ValueChanged<Product> onAdd;
  final ValueChanged<Product> onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      child: ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: cart.length,
        separatorBuilder: (context, index) => const Divider(
          height: 1,
          thickness: 1,
          color: AppColors.border,
        ),
        itemBuilder: (context, index) {
          final item = cart[index];
          return CartItemTile(
            item: item,
            isInactive: blockedProducts.contains(item.product.id),
            onAdd: blockedProducts.contains(item.product.id)
                ? null
                : () => onAdd(item.product),
            onRemove: () => onRemove(item.product),
          );
        },
      ),
    );
  }
}
