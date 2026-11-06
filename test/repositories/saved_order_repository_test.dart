import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:etoong/local/app_database.dart';
import 'package:etoong/models/saved_order.dart';
import 'package:etoong/repositories/saved_order_repository.dart';

const scopeA = SavedOrderScope(userId: 'user-a', storeId: 'store-a');
const scopeB = SavedOrderScope(userId: 'user-b', storeId: 'store-b');

SavedOrder order(
  String id, {
  String? serverId,
  String name = 'Meja 1',
  SavedOrderSyncStatus syncStatus = SavedOrderSyncStatus.queued,
  int version = 1,
}) {
  return SavedOrder(
    id: id,
    serverId: serverId,
    tableName: name,
    items: const [],
    totalAmount: 0,
    status: 'held',
    version: version,
    syncStatus: syncStatus,
    createdAt: DateTime.utc(2026, 11, 6),
    updatedAt: DateTime.utc(2026, 11, 6),
  );
}

void main() {
  late AppDatabase db;
  late SavedOrderRepository repository;

  setUp(() {
    db = AppDatabase.forTesting();
    repository = SavedOrderRepository(db);
  });

  tearDown(() => db.close());

  test('save pending menulis saved order dan outbox secara atomik', () async {
    await repository.savePending(
      scopeA,
      order('local-1'),
      operationId: 'save-1',
    );

    final orders = await db.select(db.localSavedOrders).get();
    final outbox = await db.select(db.syncOutbox).get();
    expect(orders, hasLength(1));
    expect(orders.single.syncStatus, 'queued');
    expect(outbox, hasLength(1));
    expect(outbox.single.operationId, 'save-1');
    expect(outbox.single.aggregateId, 'local-1');
    expect(outbox.single.syncStatus, 'queued');
    expect(outbox.single.clientSchemaVersion, 1);
    expect(outbox.single.dependencyIdsJson, '[]');
    expect(outbox.single.occurredAt, isNotNull);
  });

  test(
    'upsert terbaru membatalkan operation lama yang belum pernah dicoba',
    () async {
      await repository.savePending(
        scopeA,
        order('local-1', name: 'Meja Lama'),
        operationId: 'save-1',
      );

      await repository.savePending(
        scopeA,
        order('local-1', name: 'Meja Baru', version: 2),
        operationId: 'save-2',
      );

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox, hasLength(2));
      expect(
        outbox.singleWhere((row) => row.operationId == 'save-1').syncStatus,
        'cancelled',
      );
      expect(
        outbox.singleWhere((row) => row.operationId == 'save-2').payloadJson,
        contains('Meja Baru'),
      );
    },
  );

  test(
    'kegagalan outbox me-rollback saved order dalam transaksi yang sama',
    () async {
      await db.customStatement('''
      CREATE TRIGGER reject_outbox
      BEFORE INSERT ON sync_outbox
      BEGIN
        SELECT RAISE(ABORT, 'outbox rejected');
      END;
    ''');

      await expectLater(
        repository.savePending(
          scopeA,
          order('local-rollback'),
          operationId: 'save-rollback',
        ),
        throwsA(anything),
      );

      expect(await db.select(db.localSavedOrders).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test('query selalu dibatasi pasangan user dan store', () async {
    await repository.savePending(
      scopeA,
      order('order-a'),
      operationId: 'save-a',
    );
    await repository.savePending(
      scopeB,
      order('order-b'),
      operationId: 'save-b',
    );

    expect((await repository.loadVisible(scopeA)).map((value) => value.id), [
      'order-a',
    ]);
    expect((await repository.loadVisible(scopeB)).map((value) => value.id), [
      'order-b',
    ]);
  });

  test('snapshot server kosong tidak menghapus pending lokal', () async {
    await repository.savePending(
      scopeA,
      order('local-pending'),
      operationId: 'save-pending',
    );

    await repository.mergeServerSnapshot(scopeA, const []);

    final visible = await repository.loadVisible(scopeA);
    expect(visible.map((value) => value.id), ['local-pending']);
    expect(visible.single.syncStatus, SavedOrderSyncStatus.queued);
  });

  test('ack server mempertahankan local id dan menyimpan server id', () async {
    await repository.savePending(
      scopeA,
      order('local-ack'),
      operationId: 'save-ack',
    );
    final serverOrder = order(
      'server-uuid',
      serverId: 'server-uuid',
      name: 'Meja Server',
      syncStatus: SavedOrderSyncStatus.acknowledged,
      version: 3,
    );

    await repository.acknowledgeSave(
      scopeA,
      localId: 'local-ack',
      operationId: 'save-ack',
      serverOrder: serverOrder,
    );

    final visible = await repository.loadVisible(scopeA);
    expect(visible, hasLength(1));
    expect(visible.single.id, 'local-ack');
    expect(visible.single.serverId, 'server-uuid');
    expect(visible.single.tableName, 'Meja Server');
    expect(visible.single.version, 3);
    expect(visible.single.syncStatus, SavedOrderSyncStatus.acknowledged);
    final receipt = await db.select(db.syncOutbox).getSingle();
    expect(receipt.syncStatus, 'acknowledged');
  });

  test(
    'delete pending menjadi tombstone dan tidak hidup kembali saat merge',
    () async {
      await repository.savePending(
        scopeA,
        order('local-delete'),
        operationId: 'save-delete',
      );
      await repository.acknowledgeSave(
        scopeA,
        localId: 'local-delete',
        operationId: 'save-delete',
        serverOrder: order(
          'server-delete',
          serverId: 'server-delete',
          syncStatus: SavedOrderSyncStatus.acknowledged,
        ),
      );
      await repository.markDeletePending(
        scopeA,
        localId: 'local-delete',
        operationId: 'delete-1',
      );

      await repository.mergeServerSnapshot(scopeA, [
        order(
          'server-delete',
          serverId: 'server-delete',
          syncStatus: SavedOrderSyncStatus.acknowledged,
        ),
      ]);

      expect(await repository.loadVisible(scopeA), isEmpty);
      final stored = await db.select(db.localSavedOrders).get();
      expect(stored.single.status, 'deleted');
      expect(stored.single.syncStatus, 'queued');
    },
  );

  test('batas 30 tidak membuang pending lokal', () async {
    for (var index = 0; index < 31; index++) {
      await repository.savePending(
        scopeA,
        order('pending-$index'),
        operationId: 'save-$index',
      );
    }

    final visible = await repository.loadVisible(scopeA);
    expect(visible, hasLength(31));
    expect(
      visible.every((value) => value.syncStatus == SavedOrderSyncStatus.queued),
      isTrue,
    );
  });

  test(
    'payload operation yang sudah dicoba immutable dan update menjadi child',
    () async {
      final now = DateTime.utc(2026, 11, 6, 9);
      await repository.savePending(
        scopeA,
        order('local-chain', name: 'Versi pertama'),
        operationId: 'chain-1',
      );
      final claimed = await repository.claimNext(
        scopeA,
        now: now,
        leaseOwner: 'worker-a',
        leaseDuration: const Duration(minutes: 1),
      );
      final attemptedPayload = claimed!.payloadJson;

      await repository.savePending(
        scopeA,
        order('local-chain', name: 'Versi kedua'),
        operationId: 'chain-2',
      );

      final rows = await db.select(db.syncOutbox).get();
      final parent = rows.singleWhere((row) => row.operationId == 'chain-1');
      final child = rows.singleWhere((row) => row.operationId == 'chain-2');
      expect(parent.payloadJson, attemptedPayload);
      expect(parent.syncStatus, 'syncing');
      expect(child.syncStatus, 'queued');
      expect(child.dependencyIdsJson, '["chain-1"]');
    },
  );

  test(
    'delete setelah upsert dicoba membuat tombstone child yang bergantung pada parent',
    () async {
      final now = DateTime.utc(2026, 11, 6, 9, 30);
      await repository.savePending(
        scopeA,
        order('local-delete-chain'),
        operationId: 'delete-chain-parent',
      );
      await repository.claimNext(
        scopeA,
        now: now,
        leaseOwner: 'worker-a',
        leaseDuration: const Duration(minutes: 1),
      );

      await repository.markDeletePending(
        scopeA,
        localId: 'local-delete-chain',
        operationId: 'delete-chain-child',
      );

      final aggregate = await db.select(db.localSavedOrders).getSingle();
      final operations = await db.select(db.syncOutbox).get();
      final child = operations.singleWhere(
        (row) => row.operationId == 'delete-chain-child',
      );
      expect(aggregate.status, 'deleted');
      expect(aggregate.syncStatus, 'queued');
      expect(child.operationType, 'saved_order.delete');
      expect(child.syncStatus, 'queued');
      expect(child.dependencyIdsJson, '["delete-chain-parent"]');
    },
  );

  test('ack parent memperkaya server id pada child delete', () async {
    final now = DateTime.utc(2026, 11, 6, 9, 45);
    await repository.savePending(
      scopeA,
      order('local-enrichment'),
      operationId: 'enrichment-parent',
    );
    final parent = await repository.claimNext(
      scopeA,
      now: now,
      leaseOwner: 'worker-a',
      leaseDuration: const Duration(minutes: 1),
    );
    await repository.markDeletePending(
      scopeA,
      localId: 'local-enrichment',
      operationId: 'enrichment-child',
    );
    final childBefore = await (db.select(
      db.syncOutbox,
    )..where((row) => row.operationId.equals('enrichment-child'))).getSingle();

    await repository.acknowledgeOperation(
      scopeA,
      operationId: parent!.operationId,
      payloadHash: parent.payloadHash,
      aggregateId: 'server-enrichment',
      aggregateVersion: 4,
      serverAckAt: now.add(const Duration(seconds: 1)),
    );

    final childAfter = await (db.select(
      db.syncOutbox,
    )..where((row) => row.operationId.equals('enrichment-child'))).getSingle();
    final payload = jsonDecode(childAfter.payloadJson) as Map<String, dynamic>;
    expect(payload['server_id'], 'server-enrichment');
    expect(payload['expected_version'], 4);
    expect(childAfter.payloadHash, isNot(childBefore.payloadHash));
    final claimedChild = await repository.claimNext(
      scopeA,
      now: now.add(const Duration(seconds: 2)),
      leaseOwner: 'worker-b',
      leaseDuration: const Duration(minutes: 1),
    );
    expect(claimedChild!.operationId, 'enrichment-child');
  });

  test(
    'ack parent tidak menandai aggregate synced saat child masih queued',
    () async {
      final now = DateTime.utc(2026, 11, 6, 9, 50);
      await repository.savePending(
        scopeA,
        order('local-newer-child', name: 'Versi parent'),
        operationId: 'newer-parent',
      );
      final parent = await repository.claimNext(
        scopeA,
        now: now,
        leaseOwner: 'worker-a',
        leaseDuration: const Duration(minutes: 1),
      );
      await repository.savePending(
        scopeA,
        order('local-newer-child', name: 'Versi child'),
        operationId: 'newer-child',
      );

      await repository.acknowledgeOperation(
        scopeA,
        operationId: parent!.operationId,
        payloadHash: parent.payloadHash,
        aggregateId: 'server-newer-child',
        aggregateVersion: 2,
        serverAckAt: now.add(const Duration(seconds: 1)),
      );

      final aggregate = await repository.findVisible(
        scopeA,
        'local-newer-child',
      );
      expect(aggregate!.tableName, 'Versi child');
      expect(aggregate.serverId, 'server-newer-child');
      expect(aggregate.version, 2);
      expect(aggregate.syncStatus, SavedOrderSyncStatus.queued);
    },
  );

  test('dua claim concurrent hanya memperoleh satu operation', () async {
    await repository.savePending(
      scopeA,
      order('local-claim'),
      operationId: 'claim-1',
    );
    final now = DateTime.utc(2026, 11, 6, 10);

    final claims = await Future.wait([
      repository.claimNext(
        scopeA,
        now: now,
        leaseOwner: 'worker-a',
        leaseDuration: const Duration(minutes: 1),
      ),
      repository.claimNext(
        scopeA,
        now: now,
        leaseOwner: 'worker-b',
        leaseDuration: const Duration(minutes: 1),
      ),
    ]);

    expect(claims.whereType<SyncOutboxData>(), hasLength(1));
    expect(claims.whereType<SyncOutboxData>().single.operationId, 'claim-1');
  });

  test(
    'transient retry menunggu next attempt dan lease expired dipulihkan',
    () async {
      final firstAttempt = DateTime.utc(2026, 11, 6, 11);
      await repository.savePending(
        scopeA,
        order('local-retry'),
        operationId: 'retry-1',
      );
      await repository.claimNext(
        scopeA,
        now: firstAttempt,
        leaseOwner: 'worker-a',
        leaseDuration: const Duration(minutes: 1),
      );
      await repository.retryOperation(
        scopeA,
        operationId: 'retry-1',
        now: firstAttempt,
        nextAttemptAt: firstAttempt.add(const Duration(minutes: 5)),
        failureClass: 'network',
        error: 'offline',
      );

      expect(
        await repository.claimNext(
          scopeA,
          now: firstAttempt.add(const Duration(minutes: 4)),
          leaseOwner: 'worker-b',
          leaseDuration: const Duration(minutes: 1),
        ),
        isNull,
      );
      final retried = await repository.claimNext(
        scopeA,
        now: firstAttempt.add(const Duration(minutes: 5)),
        leaseOwner: 'worker-b',
        leaseDuration: const Duration(minutes: 1),
      );
      expect(retried!.retryCount, 1);

      final recovered = await repository.claimNext(
        scopeA,
        now: firstAttempt.add(const Duration(minutes: 7)),
        leaseOwner: 'worker-c',
        leaseDuration: const Duration(minutes: 1),
      );
      expect(recovered!.operationId, 'retry-1');
      expect(recovered.leaseOwner, 'worker-c');
    },
  );

  test('ack dengan payload hash salah ditolak tanpa status synced', () async {
    final now = DateTime.utc(2026, 11, 6, 12);
    await repository.savePending(
      scopeA,
      order('local-invalid-ack'),
      operationId: 'invalid-ack-1',
    );
    final claimed = await repository.claimNext(
      scopeA,
      now: now,
      leaseOwner: 'worker-a',
      leaseDuration: const Duration(minutes: 1),
    );

    await expectLater(
      repository.acknowledgeOperation(
        scopeA,
        operationId: claimed!.operationId,
        payloadHash: 'hash-yang-berbeda',
        aggregateId: 'server-1',
        aggregateVersion: 1,
        serverAckAt: now,
      ),
      throwsStateError,
    );

    final stored = await (db.select(
      db.syncOutbox,
    )..where((row) => row.operationId.equals('invalid-ack-1'))).getSingle();
    expect(stored.syncStatus, 'syncing');
    expect(stored.serverAckAt, isNull);
  });

  test(
    'dependency conflict membuat child blocked dan scope lain tidak berubah',
    () async {
      final now = DateTime.utc(2026, 11, 6, 13);
      await repository.savePending(
        scopeA,
        order('local-dependent', name: 'Parent'),
        operationId: 'dependency-parent',
      );
      await repository.claimNext(
        scopeA,
        now: now,
        leaseOwner: 'worker-a',
        leaseDuration: const Duration(minutes: 1),
      );
      await repository.savePending(
        scopeA,
        order('local-dependent', name: 'Child'),
        operationId: 'dependency-child',
      );
      await repository.savePending(
        scopeB,
        order('scope-b-order'),
        operationId: 'scope-b-operation',
      );

      await repository.markTerminal(
        scopeA,
        operationId: 'dependency-parent',
        status: 'conflict',
        failureClass: 'stale_version',
        error: 'server lebih baru',
      );
      expect(
        await repository.claimNext(
          scopeA,
          now: now.add(const Duration(minutes: 2)),
          leaseOwner: 'worker-b',
          leaseDuration: const Duration(minutes: 1),
        ),
        isNull,
      );

      final child =
          await (db.select(db.syncOutbox)
                ..where((row) => row.operationId.equals('dependency-child')))
              .getSingle();
      final otherScope =
          await (db.select(db.syncOutbox)
                ..where((row) => row.operationId.equals('scope-b-operation')))
              .getSingle();
      expect(child.syncStatus, 'blocked');
      expect(child.failureClass, 'dependency');
      expect(otherScope.syncStatus, 'queued');
    },
  );
}
