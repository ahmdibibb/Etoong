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

  Future<SyncOutboxData?> claimNext(
    SavedOrderScope scope, {
    required DateTime now,
    required String leaseOwner,
    required Duration leaseDuration,
  }) {
    return _db.transaction(() async {
      final expired =
          await (_db.select(_db.syncOutbox)..where(
                (row) =>
                    row.userId.equals(scope.userId) &
                    row.storeId.equals(scope.storeId) &
                    row.syncStatus.equals('syncing'),
              ))
              .get();
      for (final operation in expired) {
        final expiresAt = operation.leaseExpiresAt;
        if (expiresAt == null || expiresAt.isAfter(now)) continue;
        await (_db.update(
          _db.syncOutbox,
        )..where((row) => row.operationId.equals(operation.operationId))).write(
          const SyncOutboxCompanion(
            syncStatus: Value('queued'),
            leaseOwner: Value(null),
            leaseExpiresAt: Value(null),
          ),
        );
        await _setAggregateSyncStatus(scope, operation.aggregateId, 'retry');
      }

      final candidates =
          await (_db.select(_db.syncOutbox)
                ..where(
                  (row) =>
                      row.userId.equals(scope.userId) &
                      row.storeId.equals(scope.storeId) &
                      row.syncStatus.equals('queued'),
                )
                ..orderBy([(row) => OrderingTerm.asc(row.localCreatedAt)]))
              .get();

      for (final operation in candidates) {
        if (operation.nextAttemptAt?.isAfter(now) ?? false) continue;
        final dependencies = _decodeDependencies(operation);
        var waiting = false;
        var blocked = false;
        for (final dependencyId in dependencies) {
          final dependency =
              await (_db.select(_db.syncOutbox)..where(
                    (row) =>
                        row.operationId.equals(dependencyId) &
                        row.userId.equals(scope.userId) &
                        row.storeId.equals(scope.storeId),
                  ))
                  .getSingleOrNull();
          if (dependency == null ||
              dependency.syncStatus == 'conflict' ||
              dependency.syncStatus == 'blocked' ||
              dependency.syncStatus == 'cancelled') {
            blocked = true;
            break;
          }
          if (dependency.syncStatus != 'acknowledged') waiting = true;
        }
        if (blocked) {
          await (_db.update(_db.syncOutbox)
                ..where((row) => row.operationId.equals(operation.operationId)))
              .write(
                const SyncOutboxCompanion(
                  syncStatus: Value('blocked'),
                  failureClass: Value('dependency'),
                  lastError: Value('Dependency tidak dapat disinkronkan'),
                ),
              );
          await _setAggregateSyncStatus(
            scope,
            operation.aggregateId,
            'blocked',
          );
          continue;
        }
        if (waiting) continue;

        await (_db.update(_db.syncOutbox)..where(
              (row) =>
                  row.operationId.equals(operation.operationId) &
                  row.syncStatus.equals('queued'),
            ))
            .write(
              SyncOutboxCompanion(
                syncStatus: const Value('syncing'),
                leaseOwner: Value(leaseOwner),
                leaseExpiresAt: Value(now.add(leaseDuration)),
                firstAttemptAt: Value(operation.firstAttemptAt ?? now),
                lastAttemptAt: Value(now),
              ),
            );
        await _setAggregateSyncStatus(scope, operation.aggregateId, 'syncing');
        return (_db.select(_db.syncOutbox)
              ..where((row) => row.operationId.equals(operation.operationId)))
            .getSingle();
      }
      return null;
    });
  }

  Future<void> retryOperation(
    SavedOrderScope scope, {
    required String operationId,
    required DateTime now,
    required DateTime nextAttemptAt,
    required String failureClass,
    required String error,
  }) {
    return _db.transaction(() async {
      final operation = await _requireOperation(scope, operationId);
      if (operation.syncStatus != 'syncing') {
        throw StateError(
          'Operation $operationId harus syncing sebelum dijadwalkan ulang',
        );
      }
      await (_db.update(
        _db.syncOutbox,
      )..where((row) => row.operationId.equals(operationId))).write(
        SyncOutboxCompanion(
          syncStatus: const Value('queued'),
          retryCount: Value(operation.retryCount + 1),
          lastError: Value(error),
          failureClass: Value(failureClass),
          nextAttemptAt: Value(nextAttemptAt),
          lastAttemptAt: Value(now),
          leaseOwner: const Value(null),
          leaseExpiresAt: const Value(null),
        ),
      );
      await _setAggregateSyncStatus(scope, operation.aggregateId, 'retry');
    });
  }

  Future<void> makeQueuedDue(SavedOrderScope scope) {
    return (_db.update(_db.syncOutbox)..where(
          (row) =>
              row.userId.equals(scope.userId) &
              row.storeId.equals(scope.storeId) &
              row.syncStatus.equals('queued'),
        ))
        .write(const SyncOutboxCompanion(nextAttemptAt: Value(null)));
  }

  Future<void> markTerminal(
    SavedOrderScope scope, {
    required String operationId,
    required String status,
    required String failureClass,
    required String error,
  }) {
    return _db.transaction(() async {
      if (status != 'conflict' && status != 'blocked') {
        throw ArgumentError.value(
          status,
          'status',
          'Status terminal tidak valid',
        );
      }
      final operation = await _requireOperation(scope, operationId);
      if (operation.syncStatus != 'syncing') {
        throw StateError(
          'Operation $operationId harus syncing sebelum menjadi $status',
        );
      }
      await (_db.update(
        _db.syncOutbox,
      )..where((row) => row.operationId.equals(operationId))).write(
        SyncOutboxCompanion(
          syncStatus: Value(status),
          failureClass: Value(failureClass),
          lastError: Value(error),
          leaseOwner: const Value(null),
          leaseExpiresAt: const Value(null),
          nextAttemptAt: const Value(null),
        ),
      );
      await _setAggregateSyncStatus(scope, operation.aggregateId, status);
    });
  }

  Future<void> acknowledgeOperation(
    SavedOrderScope scope, {
    required String operationId,
    required String payloadHash,
    required String aggregateId,
    required int aggregateVersion,
    required DateTime serverAckAt,
  }) {
    return _db.transaction(() async {
      final operation = await _requireOperation(scope, operationId);
      if (operation.syncStatus != 'syncing') {
        throw StateError(
          'Operation $operationId harus syncing sebelum acknowledged',
        );
      }
      if (operation.payloadHash != payloadHash) {
        throw StateError('Payload hash acknowledgement tidak cocok');
      }
      await (_db.update(
        _db.syncOutbox,
      )..where((row) => row.operationId.equals(operationId))).write(
        SyncOutboxCompanion(
          syncStatus: const Value('acknowledged'),
          serverAckAt: Value(serverAckAt),
          serverReferenceId: Value(aggregateId),
          leaseOwner: const Value(null),
          leaseExpiresAt: const Value(null),
          nextAttemptAt: const Value(null),
          failureClass: const Value(null),
          lastError: const Value(null),
        ),
      );
      await _enrichDirectDependents(
        scope,
        parent: operation,
        serverId: aggregateId,
        serverVersion: aggregateVersion,
      );
      final outstandingStatus = await _outstandingAggregateStatus(
        scope,
        operation.aggregateId,
      );
      await (_db.update(_db.localSavedOrders)..where(
            (row) =>
                row.localId.equals(operation.aggregateId) &
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId),
          ))
          .write(
            LocalSavedOrdersCompanion(
              serverId: Value(aggregateId),
              serverVersion: Value(aggregateVersion),
              syncStatus: Value(outstandingStatus ?? 'acknowledged'),
            ),
          );
    });
  }

  Future<void> savePending(
    SavedOrderScope scope,
    SavedOrder order, {
    required String operationId,
  }) async {
    final now = DateTime.now().toUtc();
    final pending = order.copyWith(
      syncStatus: SavedOrderSyncStatus.queued,
      updatedAt: now,
    );
    final payload = _payload(scope, pending);

    await _db.transaction(() async {
      final previous = await _latestActiveOperation(scope, pending.id);
      var dependencyIds = const <String>[];
      if (previous != null) {
        if (previous.syncStatus == 'queued' &&
            previous.firstAttemptAt == null) {
          await (_db.update(_db.syncOutbox)..where(
                (row) =>
                    row.operationId.equals(previous.operationId) &
                    row.userId.equals(scope.userId) &
                    row.storeId.equals(scope.storeId),
              ))
              .write(
                const SyncOutboxCompanion(
                  syncStatus: Value('cancelled'),
                  leaseOwner: Value(null),
                  leaseExpiresAt: Value(null),
                ),
              );
        } else if (previous.syncStatus == 'queued' ||
            previous.syncStatus == 'syncing') {
          dependencyIds = [previous.operationId];
        }
      }
      await _db
          .into(_db.localSavedOrders)
          .insertOnConflictUpdate(_orderCompanion(scope, pending));
      await _db
          .into(_db.syncOutbox)
          .insertOnConflictUpdate(
            _outboxCompanion(
              scope: scope,
              order: pending,
              operationId: operationId,
              operationType: 'saved_order.upsert',
              payload: payload,
              occurredAt: now,
              dependencyIds: dependencyIds,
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
      await (_db.update(_db.syncOutbox)..where(
            (row) =>
                row.operationId.equals(operationId) &
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId),
          ))
          .write(
            SyncOutboxCompanion(
              syncStatus: const Value('acknowledged'),
              leaseOwner: const Value(null),
              leaseExpiresAt: const Value(null),
              serverAckAt: Value(DateTime.now().toUtc()),
              serverReferenceId: Value(serverOrder.serverId ?? serverOrder.id),
              lastError: const Value(null),
              failureClass: const Value(null),
            ),
          );
      final operation = await _requireOperation(scope, operationId);
      final serverId = serverOrder.serverId ?? serverOrder.id;
      await _enrichDirectDependents(
        scope,
        parent: operation,
        serverId: serverId,
        serverVersion: serverOrder.version,
      );
      final outstandingStatus = await _outstandingAggregateStatus(
        scope,
        localId,
      );
      if (outstandingStatus == null) {
        final acknowledged = serverOrder.copyWith(
          id: localId,
          serverId: serverId,
          syncStatus: SavedOrderSyncStatus.acknowledged,
          createdAt: existing.createdAt,
        );
        await _db
            .into(_db.localSavedOrders)
            .insertOnConflictUpdate(_orderCompanion(scope, acknowledged));
      } else {
        await (_db.update(_db.localSavedOrders)..where(
              (row) =>
                  row.localId.equals(localId) &
                  row.userId.equals(scope.userId) &
                  row.storeId.equals(scope.storeId),
            ))
            .write(
              LocalSavedOrdersCompanion(
                serverId: Value(serverId),
                serverVersion: Value(serverOrder.version),
                syncStatus: Value(outstandingStatus),
              ),
            );
      }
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
      final previous = await _latestActiveOperation(scope, localId);

      if (existing.serverId == null &&
          (previous == null ||
              (previous.syncStatus == 'queued' &&
                  previous.firstAttemptAt == null))) {
        await _deleteLocalAggregate(scope, localId);
        return;
      }

      final now = DateTime.now().toUtc();
      final deleted = existing.copyWith(
        status: 'deleted',
        syncStatus: SavedOrderSyncStatus.queued,
        updatedAt: now,
      );
      await _db
          .into(_db.localSavedOrders)
          .insertOnConflictUpdate(_orderCompanion(scope, deleted));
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
              occurredAt: now,
              dependencyIds: previous == null
                  ? const []
                  : [previous.operationId],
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
      await (_db.update(_db.syncOutbox)..where(
            (row) =>
                row.operationId.equals(operationId) &
                row.userId.equals(scope.userId) &
                row.storeId.equals(scope.storeId),
          ))
          .write(
            SyncOutboxCompanion(
              syncStatus: const Value('acknowledged'),
              serverAckAt: Value(DateTime.now().toUtc()),
              leaseOwner: const Value(null),
              leaseExpiresAt: const Value(null),
            ),
          );
      await _deleteLocalOrder(scope, localId);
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
    await (_db.update(_db.syncOutbox)..where(
          (row) =>
              row.userId.equals(scope.userId) &
              row.storeId.equals(scope.storeId) &
              row.aggregateId.equals(localId) &
              row.syncStatus.equals('queued') &
              row.firstAttemptAt.isNull(),
        ))
        .write(const SyncOutboxCompanion(syncStatus: Value('cancelled')));
    await _deleteLocalOrder(scope, localId);
  }

  Future<void> _deleteLocalOrder(SavedOrderScope scope, String localId) async {
    await (_db.delete(_db.localSavedOrders)..where(
          (row) =>
              row.localId.equals(localId) &
              row.userId.equals(scope.userId) &
              row.storeId.equals(scope.storeId),
        ))
        .go();
  }

  Future<SyncOutboxData?> _latestActiveOperation(
    SavedOrderScope scope,
    String aggregateId,
  ) {
    final query = _db.select(_db.syncOutbox)
      ..where(
        (row) =>
            row.userId.equals(scope.userId) &
            row.storeId.equals(scope.storeId) &
            row.aggregateId.equals(aggregateId) &
            row.syncStatus.isIn(const ['queued', 'syncing']),
      )
      ..orderBy([(row) => OrderingTerm.desc(row.localCreatedAt)])
      ..limit(1);
    return query.getSingleOrNull();
  }

  Future<SyncOutboxData> _requireOperation(
    SavedOrderScope scope,
    String operationId,
  ) async {
    final operation =
        await (_db.select(_db.syncOutbox)..where(
              (row) =>
                  row.operationId.equals(operationId) &
                  row.userId.equals(scope.userId) &
                  row.storeId.equals(scope.storeId),
            ))
            .getSingleOrNull();
    if (operation == null) {
      throw StateError('Operation tidak ditemukan pada scope aktif');
    }
    return operation;
  }

  List<String> _decodeDependencies(SyncOutboxData operation) {
    final decoded = jsonDecode(operation.dependencyIdsJson);
    if (decoded is! List<dynamic>) {
      throw StateError('Dependency operation harus berupa JSON array');
    }
    return decoded.map((value) => value.toString()).toList(growable: false);
  }

  Future<void> _enrichDirectDependents(
    SavedOrderScope scope, {
    required SyncOutboxData parent,
    required String serverId,
    required int serverVersion,
  }) async {
    final candidates =
        await (_db.select(_db.syncOutbox)..where(
              (row) =>
                  row.userId.equals(scope.userId) &
                  row.storeId.equals(scope.storeId) &
                  row.aggregateId.equals(parent.aggregateId) &
                  row.syncStatus.equals('queued') &
                  row.firstAttemptAt.isNull(),
            ))
            .get();
    for (final candidate in candidates) {
      if (!_decodeDependencies(candidate).contains(parent.operationId)) {
        continue;
      }
      final decoded = jsonDecode(candidate.payloadJson);
      if (decoded is! Map<String, dynamic>) {
        throw StateError('Payload operation harus berupa JSON object');
      }
      decoded['server_id'] = serverId;
      decoded['expected_version'] = serverVersion;
      final payload = jsonEncode(decoded);
      await (_db.update(
        _db.syncOutbox,
      )..where((row) => row.operationId.equals(candidate.operationId))).write(
        SyncOutboxCompanion(
          payloadJson: Value(payload),
          payloadHash: Value(sha256.convert(utf8.encode(payload)).toString()),
        ),
      );
    }
  }

  Future<String?> _outstandingAggregateStatus(
    SavedOrderScope scope,
    String aggregateId,
  ) async {
    final query = _db.select(_db.syncOutbox)
      ..where(
        (row) =>
            row.userId.equals(scope.userId) &
            row.storeId.equals(scope.storeId) &
            row.aggregateId.equals(aggregateId) &
            row.syncStatus.isIn(const [
              'queued',
              'syncing',
              'conflict',
              'blocked',
            ]),
      )
      ..orderBy([(row) => OrderingTerm.desc(row.localCreatedAt)])
      ..limit(1);
    return (await query.getSingleOrNull())?.syncStatus;
  }

  Future<void> _setAggregateSyncStatus(
    SavedOrderScope scope,
    String aggregateId,
    String status,
  ) {
    return (_db.update(_db.localSavedOrders)..where(
          (row) =>
              row.localId.equals(aggregateId) &
              row.userId.equals(scope.userId) &
              row.storeId.equals(scope.storeId),
        ))
        .write(LocalSavedOrdersCompanion(syncStatus: Value(status)));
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
    required DateTime occurredAt,
    required List<String> dependencyIds,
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
      syncStatus: 'queued',
      localCreatedAt: occurredAt,
      occurredAt: occurredAt,
      deviceId: Value(order.deviceId),
      dependencyIdsJson: Value(jsonEncode(dependencyIds)),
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

  String _payload(SavedOrderScope _, SavedOrder order) {
    return jsonEncode({
      'local_id': order.id,
      'server_id': order.serverId,
      'table_name': order.tableName,
      'items': order.items.map((item) => item.toJson()).toList(),
      'total_amount': order.totalAmount,
      'expected_version': order.serverId == null ? null : order.version,
    });
  }
}
