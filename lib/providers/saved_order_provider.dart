import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cart_item.dart';
import '../utils/app_logger.dart';
import 'auth_provider.dart';
import 'auth_epoch_provider.dart';

const _legacySavedOrdersKey = 'saved_orders';

String _ordersKey(String userId) => 'u_${userId}_saved_orders';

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

  Map<String, dynamic> toJson() => {
    'id': id,
    'tableName': tableName,
    'items': items.map((item) => item.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
  };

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
    ref.watch(authEpochProvider);
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return [];
    _loadFromDisk(userId);
    return [];
  }

  Future<void> _loadFromDisk(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    if (ref.read(currentUserIdProvider) != userId) return;

    await _migrateLegacyIfNeeded(prefs, userId);
    if (ref.read(currentUserIdProvider) != userId) return;

    final jsonString = prefs.getString(_ordersKey(userId));
    if (jsonString == null || jsonString.isEmpty) {
      state = [];
      return;
    }
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString) as List<dynamic>;
      state = jsonList
          .map((item) => SavedOrder.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to decode saved orders from disk for user $userId',
        tag: 'SavedOrderProvider',
        error: e,
        stackTrace: stackTrace,
      );
      state = [];
    }
  }

  Future<void> _migrateLegacyIfNeeded(
    SharedPreferences prefs,
    String userId,
  ) async {
    if (prefs.containsKey(_ordersKey(userId))) return;
    final legacy = prefs.getString(_legacySavedOrdersKey);
    if (legacy == null || legacy.isEmpty) return;
    await prefs.setString(_ordersKey(userId), legacy);
    await prefs.remove(_legacySavedOrdersKey);
  }

  Future<void> _saveToDisk() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (ref.read(currentUserIdProvider) != userId) return;
    final jsonString = jsonEncode(
      state.map((order) => order.toJson()).toList(),
    );
    await prefs.setString(_ordersKey(userId), jsonString);
  }

  /// Jumlah order tersimpan yang dipertahankan. Order paling lama dibuang
  /// lebih dulu supaya SharedPreferences tidak tumbuh tanpa batas.
  static const int maxSavedOrders = 20;

  void saveOrder(String tableName, List<CartItem> items) {
    if (ref.read(currentUserIdProvider) == null) return;
    final order = SavedOrder(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      tableName: tableName,
      items: List.from(items),
      createdAt: DateTime.now(),
    );
    final next = [...state, order];
    state = next.length > maxSavedOrders
        ? next.sublist(next.length - maxSavedOrders)
        : next;
    _saveToDisk();
  }

  List<CartItem> loadOrder(String orderId) {
    final order = state.firstWhere((o) => o.id == orderId);
    return order.items;
  }

  void deleteOrder(String orderId) {
    state = state.where((o) => o.id != orderId).toList();
    _saveToDisk();
  }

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
      SavedOrderNotifier.new,
    );
