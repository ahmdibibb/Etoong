import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'cart_provider.dart';

/// A saved order represents an open table / pending order
class SavedOrder {
  final String id;
  final String tableName;
  final List<CartItem> items;
  final DateTime createdAt;

  SavedOrder({
    required this.id,
    required this.tableName,
    required this.items,
    required this.createdAt,
  });

  int get total => items.fold(0, (sum, item) => sum + item.subtotal);
  int get itemCount => items.fold(0, (sum, item) => sum + item.quantity);
}

class SavedOrderNotifier extends Notifier<List<SavedOrder>> {
  @override
  List<SavedOrder> build() => [];

  /// Save the current cart as a pending order
  void saveOrder(String tableName, List<CartItem> items) {
    final order = SavedOrder(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      tableName: tableName,
      items: List.from(items),
      createdAt: DateTime.now(),
    );
    state = [...state, order];
  }

  /// Load a saved order back into the cart (removes from saved)
  List<CartItem> loadOrder(String orderId) {
    final order = state.firstWhere((o) => o.id == orderId);
    state = state.where((o) => o.id != orderId).toList();
    return order.items;
  }

  /// Delete a saved order
  void deleteOrder(String orderId) {
    state = state.where((o) => o.id != orderId).toList();
  }

  /// Update a saved order's items (e.g. after editing)
  void updateOrder(String orderId, List<CartItem> items) {
    state = [
      for (final o in state)
        if (o.id == orderId)
          SavedOrder(
            id: o.id,
            tableName: o.tableName,
            items: List.from(items),
            createdAt: o.createdAt,
          )
        else
          o,
    ];
  }
}

final savedOrdersProvider =
    NotifierProvider<SavedOrderNotifier, List<SavedOrder>>(
        SavedOrderNotifier.new);
