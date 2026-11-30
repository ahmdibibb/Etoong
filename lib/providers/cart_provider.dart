import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/product.dart';
import '../models/cart_item.dart';
import 'auth_provider.dart';
import 'auth_epoch_provider.dart';
import 'product_provider.dart';

final blockedCartProductIdsProvider = Provider.autoDispose<Set<String>>((ref) {
  final inactive = ref.watch(inactiveProductIdsProvider);
  return {
    for (final item in ref.watch(cartProvider))
      if (inactive.contains(item.product.id)) item.product.id,
  };
});

// Cart Notifier
class CartNotifier extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() {
    ref.watch(authEpochProvider);
    // Reset in-memory cart whenever the logged-in account changes.
    ref.watch(currentUserIdProvider);
    return [];
  }

  /// Menambah satu unit produk ke keranjang.
  ///
  /// [checkStock] aktifkan pembatasan jumlah; [availableStock] adalah sisa
  /// stok fisik yang boleh dijual. Mengembalikan `false` bila penambahan
  /// ditolak karena akan melebihi stok.
  bool addItem(
    Product product, {
    bool checkStock = false,
    int availableStock = 0,
  }) {
    final index = state.indexWhere((item) => item.product.id == product.id);
    final currentQty = index >= 0 ? state[index].quantity : 0;

    if (checkStock && currentQty + 1 > availableStock) {
      return false;
    }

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
    return true;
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

  void clear() {
    state = [];
  }

  bool markCheckoutRejection(Object error) {
    if (error is! PostgrestException || error.code != '23514') return false;
    final detail = error.details;
    const prefix = 'PK08_PRODUCT_INACTIVE:';
    if (detail is! String || !detail.startsWith(prefix)) return false;
    final id = detail.substring(prefix.length);
    if (!state.any((item) => item.product.id == id)) return false;
    ref.read(checkoutProductRejectionsProvider.notifier).markInactive(id);
    return true;
  }
}

final cartProvider = NotifierProvider<CartNotifier, List<CartItem>>(
  CartNotifier.new,
);

// Total cart amount
final cartTotalProvider = Provider.autoDispose<int>((ref) {
  final cart = ref.watch(cartProvider);
  return cart.fold(0, (sum, item) => sum + item.subtotal);
});

// Total cart items count
final cartItemCountProvider = Provider.autoDispose<int>((ref) {
  final cart = ref.watch(cartProvider);
  return cart.fold(0, (sum, item) => sum + item.quantity);
});

// Active loaded saved order tracking
class ActiveSavedOrderIdNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(authEpochProvider);
    ref.watch(currentUserIdProvider);
    return null;
  }

  void set(String? val) => state = val;
}

final activeSavedOrderIdProvider =
    NotifierProvider<ActiveSavedOrderIdNotifier, String?>(
      ActiveSavedOrderIdNotifier.new,
    );

class ActiveSavedOrderNameNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(authEpochProvider);
    ref.watch(currentUserIdProvider);
    return null;
  }

  void set(String? val) => state = val;
}

final activeSavedOrderNameProvider =
    NotifierProvider<ActiveSavedOrderNameNotifier, String?>(
      ActiveSavedOrderNameNotifier.new,
    );
