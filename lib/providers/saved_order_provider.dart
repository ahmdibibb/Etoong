import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/supabase_config.dart';
import '../config/supabase_tables.dart';
import '../models/cart_item.dart';
import '../utils/app_logger.dart';
import 'auth_provider.dart';
import 'auth_epoch_provider.dart';

const _legacySavedOrdersKey = 'saved_orders';

String _ordersKey(String userId, String storeId) =>
    'u_${userId}_s_${storeId}_saved_orders';

String _legacyUserOrdersKey(String userId) => 'u_${userId}_saved_orders';

/// A saved / held order represents an open table or pending order.
/// Supports multi-terminal cross-device sync, versioning, and optimistic concurrency.
class SavedOrder {
  final String id;
  final String tableName;
  final List<CartItem> items;
  final int totalAmount;
  final String status;
  final int version;
  final String? deviceId;
  final String? completedTransactionId;
  final DateTime createdAt;
  final DateTime updatedAt;

  SavedOrder({
    required this.id,
    required this.tableName,
    required this.items,
    int? totalAmount,
    this.status = 'held',
    this.version = 1,
    this.deviceId,
    this.completedTransactionId,
    required this.createdAt,
    DateTime? updatedAt,
  }) : totalAmount =
           totalAmount ?? items.fold(0, (sum, item) => sum + item.subtotal),
       updatedAt = updatedAt ?? createdAt;

  int get total => totalAmount;
  int get itemCount => items.fold(0, (sum, item) => sum + item.quantity);
  bool get isConverted => status == 'converted';
  bool get isHeld => status == 'held' || status == 'resumed';

  Map<String, dynamic> toJson() => {
    'id': id,
    'tableName': tableName,
    'items': items.map((item) => item.toJson()).toList(),
    'totalAmount': totalAmount,
    'status': status,
    'version': version,
    'deviceId': deviceId,
    'completedTransactionId': completedTransactionId,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory SavedOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? [];
    return SavedOrder(
      id: json['id'].toString(),
      tableName:
          json['tableName'] as String? ??
          json['table_name'] as String? ??
          'Pesanan',
      items: rawItems
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      totalAmount: (json['totalAmount'] ?? json['total_amount'] as num?)
          ?.toInt(),
      status: json['status'] as String? ?? 'held',
      version: (json['version'] as num?)?.toInt() ?? 1,
      deviceId: json['deviceId'] as String? ?? json['device_id'] as String?,
      completedTransactionId:
          json['completedTransactionId'] as String? ??
          json['completed_transaction_id'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : (json['created_at'] != null
                ? DateTime.parse(json['created_at'] as String)
                : DateTime.now()),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : (json['updated_at'] != null
                ? DateTime.parse(json['updated_at'] as String)
                : DateTime.now()),
    );
  }

  factory SavedOrder.fromDbJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? [];
    return SavedOrder(
      id: json['id'].toString(),
      tableName: json['table_name'] as String? ?? 'Pesanan',
      items: rawItems
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      totalAmount: (json['total_amount'] as num?)?.toInt(),
      status: json['status'] as String? ?? 'held',
      version: (json['version'] as num?)?.toInt() ?? 1,
      deviceId: json['device_id'] as String?,
      completedTransactionId: json['completed_transaction_id'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String).toLocal()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String).toLocal()
          : DateTime.now(),
    );
  }
}

class SavedOrderNotifier extends Notifier<List<SavedOrder>> {
  @override
  List<SavedOrder> build() {
    ref.watch(authEpochProvider);
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return [];

    final storeId = ref.watch(profileProvider).asData?.value?.storeId;
    if (storeId == null || storeId.isEmpty) return [];

    // Cache hanya boleh dibaca setelah pasangan akun+toko diketahui.
    _initOrders(userId, storeId);
    return [];
  }

  bool _isCurrentScope(String userId, String storeId) {
    final currentUserId = ref.read(currentUserIdProvider);
    final currentStoreId = ref.read(profileProvider).asData?.value?.storeId;
    return currentUserId == userId && currentStoreId == storeId;
  }

  Future<void> _initOrders(String userId, String storeId) async {
    await _loadFromDisk(userId, storeId);
    if (!_isCurrentScope(userId, storeId)) return;
    await syncWithServer();
  }

  /// Sync saved orders with Supabase server for the current store.
  Future<void> syncWithServer() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final storeId = ref.read(profileProvider).asData?.value?.storeId;
    if (storeId == null || storeId.isEmpty) return;

    try {
      final client = SupabaseConfig.client;
      final response = await client
          .from(SupaTables.savedOrders)
          .select('*')
          .eq('store_id', storeId)
          .inFilter('status', ['held', 'resumed'])
          .order('created_at', ascending: false);
      if (!_isCurrentScope(userId, storeId)) return;
      final list = (response as List<dynamic>)
          .map((row) => SavedOrder.fromDbJson(row as Map<String, dynamic>))
          .toList();

      state = list;
      await _saveToDisk();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Server sync for saved orders fallback to local cache: $e',
        tag: 'SavedOrderProvider',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _loadFromDisk(String userId, String storeId) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_isCurrentScope(userId, storeId)) return;

    await _migrateLegacyIfNeeded(prefs, userId);
    if (!_isCurrentScope(userId, storeId)) return;

    final key = _ordersKey(userId, storeId);
    final jsonString = prefs.getString(key);
    if (jsonString == null || jsonString.isEmpty) {
      return;
    }
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString) as List<dynamic>;
      state = jsonList
          .map((item) => SavedOrder.fromJson(item as Map<String, dynamic>))
          .where((o) => o.isHeld)
          .toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to decode saved orders from disk for user $userId',
        tag: 'SavedOrderProvider',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _migrateLegacyIfNeeded(
    SharedPreferences prefs,
    String userId,
  ) async {
    // Cache lama tidak membawa store_id, sehingga tidak aman dipindahkan ke
    // toko aktif. Server adalah sumber kebenaran sejak saved order Phase 3.
    await prefs.remove(_legacyUserOrdersKey(userId));
    await prefs.remove(_legacySavedOrdersKey);
  }

  Future<void> _saveToDisk() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final storeId = ref.read(profileProvider).asData?.value?.storeId;
    if (storeId == null || storeId.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (!_isCurrentScope(userId, storeId)) return;
    final key = _ordersKey(userId, storeId);

    final jsonString = jsonEncode(
      state.map((order) => order.toJson()).toList(),
    );
    await prefs.setString(key, jsonString);
  }

  static const int maxSavedOrders = 30;

  /// Simpan pesanan baru atau update pesanan berjalan ke server dan disk.
  Future<void> saveOrder(
    String tableName,
    List<CartItem> items, {
    String? orderId,
    int? expectedVersion,
  }) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    final storeId = ref.read(profileProvider).asData?.value?.storeId;
    if (storeId == null || storeId.isEmpty) return;

    final total = items.fold(0, (sum, i) => sum + i.subtotal);
    final itemsJson = items.map((i) => i.toJson()).toList();

    // 1. Optimistic / offline update to UI
    final existingIndex = orderId != null
        ? state.indexWhere((o) => o.id == orderId)
        : -1;

    final localId = orderId ?? DateTime.now().millisecondsSinceEpoch.toString();
    final localOrder = SavedOrder(
      id: localId,
      tableName: tableName,
      items: List.from(items),
      totalAmount: total,
      status: 'held',
      version: (existingIndex >= 0 ? state[existingIndex].version + 1 : 1),
      createdAt: existingIndex >= 0
          ? state[existingIndex].createdAt
          : DateTime.now(),
      updatedAt: DateTime.now(),
    );

    if (existingIndex >= 0) {
      state = [
        for (int i = 0; i < state.length; i++)
          if (i == existingIndex) localOrder else state[i],
      ];
    } else {
      final next = [...state, localOrder];
      state = next.length > maxSavedOrders
          ? next.sublist(next.length - maxSavedOrders)
          : next;
    }
    await _saveToDisk();

    // 2. Call RPC on Supabase server if available
    try {
      final client = SupabaseConfig.client;
      final isUuid =
          orderId != null && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(orderId);

      final rpcRes = await client.rpc(
        'save_held_order',
        params: {
          'p_table_name': tableName,
          'p_items': itemsJson,
          'p_total_amount': total,
          'p_order_id': isUuid ? orderId : null,
          'p_expected_version':
              expectedVersion ??
              (existingIndex >= 0 ? state[existingIndex].version : null),
          'p_device_id': null,
        },
      );

      if (rpcRes != null && rpcRes is Map<String, dynamic>) {
        if (!_isCurrentScope(userId, storeId)) return;
        final serverOrder = SavedOrder.fromDbJson(rpcRes);
        state = [
          for (final o in state)
            if (o.id == localId || o.id == serverOrder.id) serverOrder else o,
        ];
        await _saveToDisk();
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        'Server save_held_order warning (kept in local state): $e',
        tag: 'SavedOrderProvider',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  List<CartItem> loadOrder(String orderId) {
    final order = state.firstWhere(
      (o) => o.id == orderId,
      orElse: () => throw Exception('Pesanan tidak ditemukan'),
    );
    return order.items;
  }

  /// Hapus / batalkan pesanan tersimpan
  Future<void> deleteOrder(String orderId) async {
    state = state.where((o) => o.id != orderId).toList();
    await _saveToDisk();

    try {
      if (RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(orderId)) {
        await SupabaseConfig.client.rpc(
          'delete_held_order',
          params: {'p_order_id': orderId},
        );
      }
    } catch (e) {
      AppLogger.warning(
        'Failed to delete held order on server: $e',
        tag: 'SavedOrderProvider',
      );
    }
  }

  /// Tandai pesanan telah dibayar (convert to sale)
  Future<void> convertToSale(
    String orderId,
    String transactionId, {
    bool serverAlreadyConverted = false,
  }) async {
    state = state.where((o) => o.id != orderId).toList();
    await _saveToDisk();

    if (serverAlreadyConverted) return;

    try {
      if (RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(orderId)) {
        await SupabaseConfig.client.rpc(
          'convert_held_order_to_sale',
          params: {'p_order_id': orderId, 'p_transaction_id': transactionId},
        );
      }
    } catch (e) {
      AppLogger.warning(
        'Failed to convert held order to sale on server: $e',
        tag: 'SavedOrderProvider',
      );
    }
  }

  void updateOrder(String orderId, List<CartItem> items) {
    final existing = state.where((o) => o.id == orderId).firstOrNull;
    if (existing != null) {
      saveOrder(
        existing.tableName,
        items,
        orderId: orderId,
        expectedVersion: existing.version,
      );
    }
  }
}

final savedOrdersProvider =
    NotifierProvider<SavedOrderNotifier, List<SavedOrder>>(
      SavedOrderNotifier.new,
    );
