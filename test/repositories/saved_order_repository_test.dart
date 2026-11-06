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
  SavedOrderSyncStatus syncStatus = SavedOrderSyncStatus.pending,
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
    expect(orders.single.syncStatus, 'pending');
    expect(outbox, hasLength(1));
    expect(outbox.single.operationId, 'save-1');
    expect(outbox.single.aggregateId, 'local-1');
  });

  test(
    'upsert terbaru menggantikan outbox pending untuk order yang sama',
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
      expect(outbox, hasLength(1));
      expect(outbox.single.operationId, 'save-2');
      expect(outbox.single.payloadJson, contains('Meja Baru'));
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
    expect(visible.single.syncStatus, SavedOrderSyncStatus.pending);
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
    expect(await db.select(db.syncOutbox).get(), isEmpty);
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
      expect(stored.single.syncStatus, 'pending');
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
      visible.every(
        (value) => value.syncStatus == SavedOrderSyncStatus.pending,
      ),
      isTrue,
    );
  });
}
