import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/product.dart';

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

// Cart Notifier
class CartNotifier extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() => [];

  void addItem(Product product) {
    final index = state.indexWhere((item) => item.product.id == product.id);
    if (index >= 0) {
      state = [
        for (int i = 0; i < state.length; i++)
          if (i == index)
            state[i].copyWith(quantity: state[i].quantity + 1)
          else
            state[i],
      ];
    } else {
      state = [...state, CartItem(product: product, quantity: 1)];
    }
  }

  void removeItem(Product product) {
    final index = state.indexWhere((item) => item.product.id == product.id);
    if (index >= 0) {
      if (state[index].quantity > 1) {
        state = [
          for (int i = 0; i < state.length; i++)
            if (i == index)
              state[i].copyWith(quantity: state[i].quantity - 1)
            else
              state[i],
        ];
      } else {
        state = state.where((item) => item.product.id != product.id).toList();
      }
    }
  }

  void removeProduct(Product product) {
    state = state.where((item) => item.product.id != product.id).toList();
  }

  int getQuantity(String productId) {
    final index = state.indexWhere((item) => item.product.id == productId);
    return index >= 0 ? state[index].quantity : 0;
  }

  void clear() {
    state = [];
  }
}

final cartProvider =
    NotifierProvider<CartNotifier, List<CartItem>>(CartNotifier.new);

// Total cart amount
final cartTotalProvider = Provider<int>((ref) {
  final cart = ref.watch(cartProvider);
  return cart.fold(0, (sum, item) => sum + item.subtotal);
});

// Total cart items count
final cartItemCountProvider = Provider<int>((ref) {
  final cart = ref.watch(cartProvider);
  return cart.fold(0, (sum, item) => sum + item.quantity);
});

// Active loaded saved order tracking
class ActiveSavedOrderIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;
}
final activeSavedOrderIdProvider = NotifierProvider<ActiveSavedOrderIdNotifier, String?>(ActiveSavedOrderIdNotifier.new);

class ActiveSavedOrderNameNotifier extends Notifier<String?> {
  @override
  String? build() => null;
}
final activeSavedOrderNameProvider = NotifierProvider<ActiveSavedOrderNameNotifier, String?>(ActiveSavedOrderNameNotifier.new);
