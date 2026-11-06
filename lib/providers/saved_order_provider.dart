import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local/app_database.dart';
import '../models/cart_item.dart';
import '../models/saved_order.dart';
import '../repositories/saved_order_repository.dart';
import '../services/saved_order_remote_data_source.dart';
import '../services/saved_order_sync_engine.dart';
import '../utils/app_logger.dart';
import '../utils/idempotency.dart';
import 'auth_epoch_provider.dart';
import 'auth_provider.dart';

export '../models/saved_order.dart';

const _legacySavedOrdersKey = 'saved_orders';

String _ordersKey(String userId, String storeId) =>
    'u_${userId}_s_${storeId}_saved_orders';

String _legacyUserOrdersKey(String userId) => 'u_${userId}_saved_orders';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(() => unawaited(database.close()));
  return database;
});

final savedOrderRepositoryProvider = Provider<SavedOrderRepository>((ref) {
  return SavedOrderRepository(ref.watch(appDatabaseProvider));
});

final savedOrderRemoteDataSourceProvider = Provider<SavedOrderRemoteDataSource>(
  (ref) => SupabaseSavedOrderRemoteDataSource(),
);

final savedOrderSyncRemoteDataSourceProvider =
    Provider<SavedOrderSyncRemoteDataSource>((ref) {
      final remote = ref.watch(savedOrderRemoteDataSourceProvider);
      return switch (remote) {
        SavedOrderSyncRemoteDataSource syncRemote => syncRemote,
        _ => throw StateError(
          'Saved order remote belum mendukung sync operation',
        ),
      };
    });

SavedOrderScope? _readSavedOrderScope(Ref ref) {
  final userId = ref.read(currentUserIdProvider);
  final storeId = ref.read(profileProvider).asData?.value?.storeId;
  if (userId == null || storeId == null || storeId.isEmpty) return null;
  return SavedOrderScope(userId: userId, storeId: storeId);
}

final savedOrderSyncEngineProvider = Provider<SavedOrderSyncEngine>((ref) {
  final random = Random();
  return SavedOrderSyncEngine(
    repository: ref.watch(savedOrderRepositoryProvider),
    remote: ref.watch(savedOrderSyncRemoteDataSourceProvider),
    clock: () => DateTime.now().toUtc(),
    jitter: (_) => Duration(milliseconds: random.nextInt(1000)),
    workerId: Idempotency.newKey('saved-order-sync-worker'),
    activeScope: () => _readSavedOrderScope(ref),
  );
});

class SavedOrderPersistenceException implements Exception {
  final Object cause;

  const SavedOrderPersistenceException(this.cause);

  @override
  String toString() => 'Pesanan tidak dapat disimpan di perangkat: $cause';
}

class SavedOrderSaveResult {
  final SavedOrder order;
  final bool serverAcknowledged;

  const SavedOrderSaveResult({
    required this.order,
    required this.serverAcknowledged,
  });
}

class SavedOrderNotifier extends Notifier<List<SavedOrder>> {
  @override
  List<SavedOrder> build() {
    ref.watch(authEpochProvider);
    final scope = _currentScope();
    if (scope == null) return [];
    unawaited(_initialize(scope));
    return [];
  }

  SavedOrderScope? _currentScope() {
    final userId = ref.watch(currentUserIdProvider);
    final storeId = ref.watch(profileProvider).asData?.value?.storeId;
    if (userId == null || storeId == null || storeId.isEmpty) return null;
    return SavedOrderScope(userId: userId, storeId: storeId);
  }

  SavedOrderScope? _readScope() {
    return _readSavedOrderScope(ref);
  }

  bool _isCurrentScope(SavedOrderScope scope) {
    final current = _readScope();
    return current?.userId == scope.userId && current?.storeId == scope.storeId;
  }

  Future<void> _initialize(SavedOrderScope scope) async {
    try {
      await _migrateLegacyIfNeeded(scope);
      await _reload(scope);
      await syncWithServer(scope: scope);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Saved order local initialization failed',
        tag: 'SavedOrderProvider',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _reload(SavedOrderScope scope) async {
    final orders = await ref
        .read(savedOrderRepositoryProvider)
        .loadVisible(scope);
    if (_isCurrentScope(scope)) state = orders;
  }

  Future<void> syncWithServer({SavedOrderScope? scope}) async {
    final activeScope = scope ?? _readScope();
    if (activeScope == null) return;

    await _reload(activeScope);
    try {
      await ref.read(savedOrderSyncEngineProvider).drain(activeScope);
      await _reload(activeScope);
      final serverOrders = await ref
          .read(savedOrderRemoteDataSourceProvider)
          .fetchHeldOrders(activeScope.storeId);
      await ref
          .read(savedOrderRepositoryProvider)
          .mergeServerSnapshot(activeScope, serverOrders);
      await _reload(activeScope);
    } catch (error, stackTrace) {
      AppLogger.error(
        'Server sync for saved orders kept local state: $error',
        tag: 'SavedOrderProvider',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> retrySync({bool force = false}) async {
    final scope = _readScope();
    if (scope == null) return;
    if (force) {
      await ref.read(savedOrderRepositoryProvider).makeQueuedDue(scope);
    }
    await syncWithServer(scope: scope);
  }

  Future<void> _migrateLegacyIfNeeded(SavedOrderScope scope) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_legacySavedOrdersKey);
    await prefs.remove(_legacyUserOrdersKey(scope.userId));

    final key = _ordersKey(scope.userId, scope.storeId);
    final encoded = prefs.getString(key);
    if (encoded == null || encoded.isEmpty) return;

    final raw = jsonDecode(encoded) as List<dynamic>;
    final repository = ref.read(savedOrderRepositoryProvider);
    for (final item in raw) {
      final order = SavedOrder.fromJson(item as Map<String, dynamic>);
      if (!order.isHeld) continue;
      final hasServerId = RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(order.id);
      await repository.savePending(
        scope,
        order.copyWith(serverId: hasServerId ? order.id : null),
        operationId:
            'legacy-import:${scope.userId}:${scope.storeId}:${order.id}',
      );
    }
    await prefs.remove(key);
  }

  Future<SavedOrderSaveResult> saveOrder(
    String tableName,
    List<CartItem> items, {
    String? orderId,
    int? expectedVersion,
  }) async {
    final scope = _readScope();
    if (scope == null) {
      throw const SavedOrderPersistenceException(
        'Akun dan toko aktif belum tersedia',
      );
    }

    final existing = orderId == null
        ? null
        : await ref
              .read(savedOrderRepositoryProvider)
              .findVisible(scope, orderId);
    final now = DateTime.now().toUtc();
    final localId = existing?.id ?? Idempotency.newKey('saved-order');
    final operationId = Idempotency.newKey('saved-order-upsert');
    final previousServerVersion = expectedVersion ?? existing?.version;
    final localOrder = SavedOrder(
      id: localId,
      serverId: existing?.serverId,
      tableName: tableName,
      items: List<CartItem>.from(items),
      status: 'held',
      version: previousServerVersion ?? 1,
      syncStatus: SavedOrderSyncStatus.queued,
      deviceId: existing?.deviceId,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      await ref
          .read(savedOrderRepositoryProvider)
          .savePending(scope, localOrder, operationId: operationId);
      await _reload(scope);
    } catch (error) {
      throw SavedOrderPersistenceException(error);
    }

    try {
      await ref.read(savedOrderSyncEngineProvider).drain(scope);
      await _reload(scope);
      final acknowledged = await ref
          .read(savedOrderRepositoryProvider)
          .findVisible(scope, localId);
      return SavedOrderSaveResult(
        order: acknowledged ?? localOrder,
        serverAcknowledged:
            acknowledged?.syncStatus == SavedOrderSyncStatus.acknowledged,
      );
    } catch (error, stackTrace) {
      AppLogger.error(
        'Saved order sync failed; durable operation remains queued: $error',
        tag: 'SavedOrderProvider',
        error: error,
        stackTrace: stackTrace,
      );
      return SavedOrderSaveResult(order: localOrder, serverAcknowledged: false);
    }
  }

  List<CartItem> loadOrder(String orderId) {
    final order = state.firstWhere(
      (candidate) => candidate.id == orderId,
      orElse: () => throw Exception('Pesanan tidak ditemukan'),
    );
    return order.items;
  }

  Future<void> deleteOrder(String orderId) async {
    final scope = _readScope();
    if (scope == null) {
      throw const SavedOrderPersistenceException(
        'Akun dan toko aktif belum tersedia',
      );
    }
    final existing = await ref
        .read(savedOrderRepositoryProvider)
        .findVisible(scope, orderId);
    if (existing == null) return;
    final operationId = Idempotency.newKey('saved-order-delete');

    try {
      await ref
          .read(savedOrderRepositoryProvider)
          .markDeletePending(scope, localId: orderId, operationId: operationId);
      await _reload(scope);
    } catch (error) {
      throw SavedOrderPersistenceException(error);
    }

    try {
      await ref.read(savedOrderSyncEngineProvider).drain(scope);
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Saved order delete sync failed; tombstone remains queued: $error',
        tag: 'SavedOrderProvider',
      );
      AppLogger.error(
        'Saved order delete pending',
        tag: 'SavedOrderProvider',
        error: error,
        stackTrace: stackTrace,
      );
    }
    await _reload(scope);
  }

  Future<void> convertToSale(
    String orderId,
    String transactionId, {
    bool serverAlreadyConverted = false,
  }) async {
    final scope = _readScope();
    if (scope == null) {
      throw const SavedOrderPersistenceException(
        'Akun dan toko aktif belum tersedia',
      );
    }
    try {
      await ref
          .read(savedOrderRepositoryProvider)
          .completeLocally(scope, localId: orderId);
      await _reload(scope);
    } catch (error) {
      throw SavedOrderPersistenceException(error);
    }
  }

  Future<SavedOrderSaveResult> updateOrder(
    String orderId,
    List<CartItem> items,
  ) async {
    final existing = state.where((order) => order.id == orderId).firstOrNull;
    if (existing == null) {
      throw const SavedOrderPersistenceException(
        'Pesanan aktif tidak ditemukan di penyimpanan lokal',
      );
    }
    return saveOrder(
      existing.tableName,
      items,
      orderId: orderId,
      expectedVersion: existing.version,
    );
  }

  String? serverIdFor(String localId) {
    return state.where((order) => order.id == localId).firstOrNull?.serverId;
  }
}

final savedOrdersProvider =
    NotifierProvider<SavedOrderNotifier, List<SavedOrder>>(
      SavedOrderNotifier.new,
    );
