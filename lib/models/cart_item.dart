import 'product.dart';

// Cart item model
class CartItem {
  final Product product;
  final int quantity;

  const CartItem({required this.product, required this.quantity});

  int get subtotal => product.price * quantity;

  /// Serialize for local persistence
  Map<String, dynamic> toJson() => {
        'product': product.toFullJson(),
        'quantity': quantity,
      };

  /// Deserialize from local persistence
  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      product: Product.fromJson(json['product'] as Map<String, dynamic>),
      quantity: json['quantity'] as int,
    );
  }

  CartItem copyWith({int? quantity}) {
    return CartItem(
      product: product,
      quantity: quantity ?? this.quantity,
    );
  }
}
