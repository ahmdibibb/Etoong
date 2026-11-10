import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/local/app_database.dart';
import 'package:etoong/models/saved_order.dart';
import 'package:etoong/models/saved_order_sync.dart';
import 'package:etoong/repositories/saved_order_repository.dart';
import 'package:etoong/services/saved_order_remote_data_source.dart';
import 'package:etoong/services/saved_order_sync_engine.dart';

const scope = SavedOrderScope(userId: 'user-a', storeId: 'store-a');
const otherScope = SavedOrderScope(userId: 'user-b', storeId: 'store-b');

SavedOrder savedOrder(String id) => SavedOrder(
  id: id,
  tableName: 'Meja 1',
  items: const [],
  totalAmount: 18000,
  syncStatus: SavedOrderSyncStatus.queued,
  createdAt: DateTime.utc(2026, 11, 6),
  updatedAt: DateTime.utc(2026, 11, 6),
);

SavedOrderSyncReceipt acknowledged(
  SavedOrderSyncRequest request, {
  String aggregateId = 'server-order-1',
}) => SavedOrderSyncReceipt(
  operationId: request.operationId,
  payloadHash: request.payloadHash,
  outcome: SavedOrderSyncOutcome.acknowledged,
  aggregateId: aggregateId,
  aggregateVersion: 1,
  serverTime: DateTime.utc(2026, 11, 6, 9),
);

class FakeSyncRemote implements SavedOrderSyncRemoteDataSource {
  FakeSyncRemote(this.handler);

  final Future<SavedOrderSyncReceipt> Function(SavedOrderSyncRequest request)
  handler;
  int calls = 0;

  @override
  Future<SavedOrderSyncReceipt> syncOperation(
    SavedOrderSyncRequest request,
  ) async {
    calls++;
    return handler(request);
  }
}

void main() {
  late AppDatabase db;
  late SavedOrderRepository repository;
  late DateTime now;

  setUp(() {
    db = AppDatabase.forTesting();
    repository = SavedOrderRepository(db);
    now = DateTime.utc(2026, 11, 6, 9);
  });

  tearDown(() => db.close());

  SavedOrderSyncEngine engine(
    SavedOrderSyncRemoteDataSource remote, {
    SavedOrderScope? Function()? activeScope,
  }) => SavedOrderSyncEngine(
    repository: repository,
    remote: remote,
    clock: () => now,
    jitter: (_) => Duration.zero,
    workerId: 'test-worker',
    activeScope: activeScope ?? () => scope,
  );

  test(
    'ack tervalidasi mengubah operation dan aggregate menjadi synced',
    () async {
      await repository.savePending(
        scope,
        savedOrder('local-success'),
        operationId: 'operation-success',
      );
      final remote = FakeSyncRemote((request) async => acknowledged(request));

      await engine(remote).drain(scope);

      final operation = await db.select(db.syncOutbox).getSingle();
      final aggregate = await db.select(db.localSavedOrders).getSingle();
      expect(operation.syncStatus, 'acknowledged');
      expect(operation.serverReferenceId, 'server-order-1');
      expect(aggregate.syncStatus, 'acknowledged');
      expect(aggregate.serverId, 'server-order-1');
    },
  );

  test(
    'timeout setelah commit diretry dengan operation identity yang sama',
    () async {
      await repository.savePending(
        scope,
        savedOrder('local-timeout'),
        operationId: 'operation-timeout',
      );
      SavedOrderSyncRequest? firstRequest;
      var attempts = 0;
      final remote = FakeSyncRemote((request) async {
        attempts++;
        firstRequest ??= request;
        if (attempts == 1) {
          throw const SavedOrderSyncRemoteException(
            SavedOrderSyncFailureKind.timeout,
            'response lost',
          );
        }
        expect(request.operationId, firstRequest!.operationId);
        expect(request.payloadHash, firstRequest!.payloadHash);
        expect(request.payload, firstRequest!.payload);
        return acknowledged(request, aggregateId: 'server-after-timeout');
      });

      await engine(remote).drain(scope);
      var operation = await db.select(db.syncOutbox).getSingle();
      expect(operation.syncStatus, 'queued');
      expect(operation.retryCount, 1);

      now = now.add(const Duration(seconds: 2));
      await engine(remote).drain(scope);

      operation = await db.select(db.syncOutbox).getSingle();
      expect(operation.syncStatus, 'acknowledged');
      expect(operation.serverReferenceId, 'server-after-timeout');
    },
  );

  test(
    'ack dengan identity salah menjadi blocked tanpa false synced',
    () async {
      await repository.savePending(
        scope,
        savedOrder('local-bad-ack'),
        operationId: 'operation-bad-ack',
      );
      final remote = FakeSyncRemote(
        (request) async => SavedOrderSyncReceipt(
          operationId: 'operation-lain',
          payloadHash: request.payloadHash,
          outcome: SavedOrderSyncOutcome.acknowledged,
          aggregateId: 'server-bad-ack',
          aggregateVersion: 1,
          serverTime: now,
        ),
      );

      await engine(remote).drain(scope);

      final operation = await db.select(db.syncOutbox).getSingle();
      final aggregate = await db.select(db.localSavedOrders).getSingle();
      expect(operation.syncStatus, 'blocked');
      expect(operation.failureClass, 'invalid_acknowledgement');
      expect(aggregate.syncStatus, 'blocked');
      expect(aggregate.serverId, isNull);
    },
  );

  test('server conflict terminal dan tidak diretry', () async {
    await repository.savePending(
      scope,
      savedOrder('local-conflict'),
      operationId: 'operation-conflict',
    );
    final remote = FakeSyncRemote(
      (request) async => SavedOrderSyncReceipt(
        operationId: request.operationId,
        payloadHash: request.payloadHash,
        outcome: SavedOrderSyncOutcome.conflict,
        aggregateId: 'server-conflict',
        aggregateVersion: 4,
        serverTime: now,
        conflictCode: 'stale_version',
      ),
    );
    final sync = engine(remote);

    await sync.drain(scope);
    await sync.drain(scope);

    final operation = await db.select(db.syncOutbox).getSingle();
    expect(operation.syncStatus, 'conflict');
    expect(operation.failureClass, 'stale_version');
    expect(remote.calls, 1);
  });

  test('dua trigger drain bersamaan berbagi satu worker', () async {
    await repository.savePending(
      scope,
      savedOrder('local-concurrent'),
      operationId: 'operation-concurrent',
    );
    final response = Completer<SavedOrderSyncReceipt>();
    final remote = FakeSyncRemote((request) => response.future);
    final sync = engine(remote);

    final startup = sync.drain(scope);
    final reconnect = sync.drain(scope);
    await Future<void>.delayed(Duration.zero);
    expect(remote.calls, 1);
    final request = SavedOrderSyncRequest.fromOutbox(
      await db.select(db.syncOutbox).getSingle(),
    );
    response.complete(acknowledged(request));
    await Future.wait([startup, reconnect]);

    expect(
      (await db.select(db.syncOutbox).getSingle()).syncStatus,
      'acknowledged',
    );
  });

  test('scope switch sebelum response mencegah ack diterapkan', () async {
    await repository.savePending(
      scope,
      savedOrder('local-scope-switch'),
      operationId: 'operation-scope-switch',
    );
    var currentScope = scope;
    final response = Completer<SavedOrderSyncReceipt>();
    final remote = FakeSyncRemote((request) => response.future);
    final sync = engine(remote, activeScope: () => currentScope);

    final draining = sync.drain(scope);
    await Future<void>.delayed(Duration.zero);
    currentScope = otherScope;
    final request = SavedOrderSyncRequest.fromOutbox(
      await db.select(db.syncOutbox).getSingle(),
    );
    response.complete(acknowledged(request));
    await draining;

    final operation = await db.select(db.syncOutbox).getSingle();
    expect(operation.syncStatus, 'syncing');
    expect(operation.serverAckAt, isNull);
    expect(operation.userId, scope.userId);
    expect(operation.storeId, scope.storeId);
    expect(operation.operationId, request.operationId);
    expect(operation.payloadHash, request.payloadHash);
    expect(
      await repository.loadVisible(otherScope),
      isEmpty,
      reason: 'ack scope A tidak boleh membuat aggregate pada scope B',
    );
  });

  test('authorization error blocked dan tidak infinite retry', () async {
    await repository.savePending(
      scope,
      savedOrder('local-auth'),
      operationId: 'operation-auth',
    );
    final remote = FakeSyncRemote((_) async {
      throw const SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.authorization,
        'permission denied',
      );
    });
    final sync = engine(remote);

    await sync.drain(scope);
    await sync.drain(scope);

    final operation = await db.select(db.syncOutbox).getSingle();
    expect(operation.syncStatus, 'blocked');
    expect(operation.failureClass, 'authorization');
    expect(remote.calls, 1);
  });

  test('payload mismatch menjadi conflict dan tidak false synced', () async {
    await repository.savePending(
      scope,
      savedOrder('local-payload-mismatch'),
      operationId: 'operation-payload-mismatch',
    );
    final remote = FakeSyncRemote((_) async {
      throw const SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.payloadMismatch,
        'operation id dipakai untuk payload lain',
      );
    });

    await engine(remote).drain(scope);

    final operation = await db.select(db.syncOutbox).getSingle();
    final aggregate = await db.select(db.localSavedOrders).getSingle();
    expect(operation.syncStatus, 'conflict');
    expect(operation.failureClass, 'payload_mismatch');
    expect(aggregate.syncStatus, 'conflict');
    expect(aggregate.serverId, isNull);
  });
}
