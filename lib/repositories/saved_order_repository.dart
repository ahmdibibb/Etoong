import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../local/app_database.dart';
import '../models/cart_item.dart';
import '../models/saved_order.dart';

class SavedOrderScope {
  final String userId;
  final String storeId;

  const SavedOrderScope({required this.userId, required this.storeId});
}

class SavedOrderRepository {
  static const maxAcknowledgedOrders = 30;

  final AppDatabase _db;

  SavedOrderRepository(this._db);

  Future<List<SavedOrder>> loadVisible(SavedOrderScope scope) async {
    final query = _db.select(_db.localSavedOrders)
      ..where(
        (row) =>
            row.userId.equals(scope.userId) &
            row.storeId.equals(scope.storeId) &
            row.status.isNotIn(const ['deleted', 'converted']),
      )
      ..orderBy([(row) => OrderingTerm.desc(row.updatedAt)]);
    return (await query.get()).map(_fromRow).toList();
  }

  Future<void> savePending(
    SavedOrderScope scope,
    SavedOrder order, {
    required String operationId,
  }) async {
    final pending = order.copyWith(
      syncStatus: SavedOrderSyncStatus.pending,
      updatedAt: DateTime.now().toUtc(),
    );
    final payload = _payload(scope, pending);

    await _db.transaction(() async {
      await _db
          .into(_db.localSavedOrders)
          .insertOnConflictUpdate(_orderCompanion(scope, pending));
      await (_db.delete(_db.syncOutbox)..where(
            (row) =>
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId) &
                row.aggregateId.equals(pending.id),
          ))
          .go();
      await _db
          .into(_db.syncOutbox)
          .insertOnConflictUpdate(
            _outboxCompanion(
              scope: scope,
              order: pending,
              operationId: operationId,
              operationType: 'saved_order.upsert',
              payload: payload,
            ),
          );
    });
  }

  Future<void> acknowledgeSave(
    SavedOrderScope scope, {
    required String localId,
    required String operationId,
    required SavedOrder serverOrder,
  }) async {
    await _db.transaction(() async {
      final existing = await _find(scope, localId);
      if (existing == null) {
        throw StateError('Saved order lokal tidak ditemukan: $localId');
      }
      final acknowledged = serverOrder.copyWith(
        id: localId,
        serverId: serverOrder.serverId ?? serverOrder.id,
        syncStatus: SavedOrderSyncStatus.acknowledged,
        createdAt: existing.createdAt,
      );
      await _db
          .into(_db.localSavedOrders)
          .insertOnConflictUpdate(_orderCompanion(scope, acknowledged));
      await (_db.delete(_db.syncOutbox)..where(
            (row) =>
                row.operationId.equals(operationId) &
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId),
          ))
          .go();
      await _pruneAcknowledged(scope);
    });
  }

  Future<void> markDeletePending(
    SavedOrderScope scope, {
    required String localId,
    required String operationId,
  }) async {
    await _db.transaction(() async {
      final existing = await _find(scope, localId);
      if (existing == null) return;

      if (existing.serverId == null) {
        await _deleteLocalAggregate(scope, localId);
        return;
      }

      final deleted = existing.copyWith(
        status: 'deleted',
        syncStatus: SavedOrderSyncStatus.pending,
        updatedAt: DateTime.now().toUtc(),
      );
      await _db
          .into(_db.localSavedOrders)
          .insertOnConflictUpdate(_orderCompanion(scope, deleted));
      await (_db.delete(_db.syncOutbox)..where(
            (row) =>
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId) &
                row.aggregateId.equals(localId),
          ))
          .go();
      final payload = _payload(scope, deleted);
      await _db
          .into(_db.syncOutbox)
          .insert(
            _outboxCompanion(
              scope: scope,
              order: deleted,
              operationId: operationId,
              operationType: 'saved_order.delete',
              payload: payload,
            ),
          );
    });
  }

  Future<void> acknowledgeDelete(
    SavedOrderScope scope, {
    required String localId,
    required String operationId,
  }) async {
    await _db.transaction(() async {
      await _deleteLocalAggregate(scope, localId);
      await (_db.delete(_db.syncOutbox)..where(
            (row) =>
                row.operationId.equals(operationId) &
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId),
          ))
          .go();
    });
  }

  Future<void> completeLocally(
    SavedOrderScope scope, {
    required String localId,
  }) {
    return _db.transaction(() => _deleteLocalAggregate(scope, localId));
  }

  Future<void> mergeServerSnapshot(
    SavedOrderScope scope,
    List<SavedOrder> serverOrders,
  ) async {
    await _db.transaction(() async {
      final localRows =
          await (_db.select(_db.localSavedOrders)..where(
                (row) =>
                    row.userId.equals(scope.userId) &
                    row.storeId.equals(scope.storeId),
              ))
              .get();
      final localByServerId = <String, LocalSavedOrder>{
        for (final row in localRows)
          if (row.serverId != null) row.serverId!: row,
      };
      final remoteIds = <String>{};

      for (final remote in serverOrders) {
        final serverId = remote.serverId ?? remote.id;
        remoteIds.add(serverId);
        final local = localByServerId[serverId];
        if (local != null && local.syncStatus != 'acknowledged') continue;

        final merged = remote.copyWith(
          id: local?.localId ?? serverId,
          serverId: serverId,
          syncStatus: SavedOrderSyncStatus.acknowledged,
          createdAt: local?.createdAt ?? remote.createdAt,
        );
        await _db
            .into(_db.localSavedOrders)
            .insertOnConflictUpdate(_orderCompanion(scope, merged));
      }

      for (final local in localRows) {
        if (local.syncStatus == 'acknowledged' &&
            local.serverId != null &&
            !remoteIds.contains(local.serverId)) {
          await (_db.delete(
            _db.localSavedOrders,
          )..where((row) => row.localId.equals(local.localId))).go();
        }
      }

      await _pruneAcknowledged(scope);
    });
  }

  Future<SavedOrder?> findVisible(SavedOrderScope scope, String localId) async {
    final order = await _find(scope, localId);
    if (order == null || !order.isHeld) return null;
    return order;
  }

  Future<SavedOrder?> _find(SavedOrderScope scope, String localId) async {
    final query = _db.select(_db.localSavedOrders)
      ..where(
        (row) =>
            row.localId.equals(localId) &
            row.userId.equals(scope.userId) &
            row.storeId.equals(scope.storeId),
      );
    final row = await query.getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  Future<void> _deleteLocalAggregate(
    SavedOrderScope scope,
    String localId,
  ) async {
    await (_db.delete(_db.syncOutbox)..where(
          (row) =>
              row.userId.equals(scope.userId) &
              row.storeId.equals(scope.storeId) &
              row.aggregateId.equals(localId),
        ))
        .go();
    await (_db.delete(_db.localSavedOrders)..where(
          (row) =>
              row.localId.equals(localId) &
              row.userId.equals(scope.userId) &
              row.storeId.equals(scope.storeId),
        ))
        .go();
  }

  Future<void> _pruneAcknowledged(SavedOrderScope scope) async {
    final visible =
        await (_db.select(_db.localSavedOrders)
              ..where(
                (row) =>
                    row.userId.equals(scope.userId) &
                    row.storeId.equals(scope.storeId) &
                    row.status.isNotIn(const ['deleted', 'converted']),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.updatedAt)]))
            .get();
    var excess = visible.length - maxAcknowledgedOrders;
    if (excess <= 0) return;

    for (final row in visible) {
      if (excess <= 0) break;
      if (row.syncStatus != 'acknowledged') continue;
      await (_db.delete(
        _db.localSavedOrders,
      )..where((candidate) => candidate.localId.equals(row.localId))).go();
      excess--;
    }
  }

  LocalSavedOrdersCompanion _orderCompanion(
    SavedOrderScope scope,
    SavedOrder order,
  ) {
    return LocalSavedOrdersCompanion.insert(
      localId: order.id,
      serverId: Value(order.serverId),
      userId: scope.userId,
      storeId: scope.storeId,
      displayName: order.tableName,
      itemsJson: jsonEncode(order.items.map((item) => item.toJson()).toList()),
      totalAmount: order.totalAmount,
      status: order.status,
      serverVersion: Value(order.version),
      syncStatus: order.syncStatus.name,
      createdAt: order.createdAt.toUtc(),
      updatedAt: order.updatedAt.toUtc(),
    );
  }

  SyncOutboxCompanion _outboxCompanion({
    required SavedOrderScope scope,
    required SavedOrder order,
    required String operationId,
    required String operationType,
    required String payload,
  }) {
    return SyncOutboxCompanion.insert(
      operationId: operationId,
      userId: scope.userId,
      storeId: scope.storeId,
      aggregateType: 'saved_order',
      aggregateId: order.id,
      operationType: operationType,
      payloadJson: payload,
      payloadHash: sha256.convert(utf8.encode(payload)).toString(),
      syncStatus: 'pending',
      localCreatedAt: DateTime.now().toUtc(),
    );
  }

  SavedOrder _fromRow(LocalSavedOrder row) {
    final rawItems = jsonDecode(row.itemsJson) as List<dynamic>;
    return SavedOrder(
      id: row.localId,
      serverId: row.serverId,
      tableName: row.displayName,
      items: rawItems
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      totalAmount: row.totalAmount,
      status: row.status,
      version: row.serverVersion ?? 1,
      syncStatus: SavedOrderSyncStatus.parse(row.syncStatus),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  String _payload(SavedOrderScope scope, SavedOrder order) {
    return jsonEncode({
      'user_id': scope.userId,
      'store_id': scope.storeId,
      'saved_order': order.toJson(),
    });
  }
}
