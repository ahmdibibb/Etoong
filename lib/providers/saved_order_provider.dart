import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cart_provider.dart';

/// Key used in SharedPreferences to persist saved orders
const _savedOrdersKey = 'saved_orders';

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

  /// Serialize to JSON for local persistence
  Map<String, dynamic> toJson() => {
        'id': id,
        'tableName': tableName,
        'items': items.map((item) => item.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  /// Deserialize from JSON
  factory SavedOrder.fromJson(Map<String, dynamic> json) {
    return SavedOrder(
      id: json['id'] as String,
      tableName: json['tableName'] as String,
      items: (json['items'] as List)
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class SavedOrderNotifier extends Notifier<List<SavedOrder>> {
  @override
  List<SavedOrder> build() {
    // Load saved orders from disk on initialization
    _loadFromDisk();
    return [];
  }

  /// Load saved orders from SharedPreferences
  Future<void> _loadFromDisk() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_savedOrdersKey);
    if (jsonString != null && jsonString.isNotEmpty) {
      try {
        final List<dynamic> jsonList = jsonDecode(jsonString) as List<dynamic>;
        final orders = jsonList
            .map((item) => SavedOrder.fromJson(item as Map<String, dynamic>))
            .toList();
        state = orders;
      } catch (e) {
        // If data is corrupted, start fresh
        state = [];
      }
    }
  }

  /// Persist current state to SharedPreferences
  Future<void> _saveToDisk() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString =
        jsonEncode(state.map((order) => order.toJson()).toList());
    await prefs.setString(_savedOrdersKey, jsonString);
  }

  /// Save the current cart as a pending order
  void saveOrder(String tableName, List<CartItem> items) {
    final order = SavedOrder(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      tableName: tableName,
      items: List.from(items),
      createdAt: DateTime.now(),
    );
    state = [...state, order];
    _saveToDisk();
  }

  /// Load a saved order back into the cart (removes from saved)
  List<CartItem> loadOrder(String orderId) {
    final order = state.firstWhere((o) => o.id == orderId);
    state = state.where((o) => o.id != orderId).toList();
    _saveToDisk();
    return order.items;
  }

  /// Delete a saved order
  void deleteOrder(String orderId) {
    state = state.where((o) => o.id != orderId).toList();
    _saveToDisk();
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
    _saveToDisk();
  }
}

final savedOrdersProvider =
    NotifierProvider<SavedOrderNotifier, List<SavedOrder>>(
        SavedOrderNotifier.new);
