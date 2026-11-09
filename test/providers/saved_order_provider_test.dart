import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:etoong/local/app_database.dart';
import 'package:etoong/models/profile.dart';
import 'package:etoong/models/saved_order_sync.dart';
import 'package:etoong/providers/auth_epoch_provider.dart';
import 'package:etoong/providers/auth_provider.dart';
import 'package:etoong/providers/saved_order_provider.dart';
import 'package:etoong/services/saved_order_remote_data_source.dart';

Map<String, dynamic> orderJson(String id) => {
  'id': id,
  'tableName': id,
  'items': <Map<String, dynamic>>[],
  'status': 'held',
  'version': 1,
  'createdAt': '2026-11-04T08:00:00.000Z',
  'updatedAt': '2026-11-04T08:00:00.000Z',
};

class FakeSavedOrderRemote
    implements SavedOrderRemoteDataSource, SavedOrderSyncRemoteDataSource {
  List<SavedOrder> snapshot = [];
  bool failFetch = false;
  bool failSave = false;
  bool failDelete = false;
  Completer<List<SavedOrder>>? fetchCompleter;
  final fetchesByStore = <String, Future<List<SavedOrder>>>{};
  Completer<SavedOrderSyncRequest>? syncStarted;
  Completer<void>? syncGate;
  int legacySaveCalls = 0;
  int syncCalls = 0;

  @override
  Future<List<SavedOrder>> fetchHeldOrders(String storeId) async {
    if (fetchesByStore[storeId] case final fetch?) return fetch;
    if (fetchCompleter != null) return fetchCompleter!.future;
    if (failFetch) throw Exception('offline');
    return snapshot;
  }

  @override
  Future<SavedOrder> saveHeldOrder(
    SavedOrder order, {
    int? expectedVersion,
  }) async {
    legacySaveCalls++;
    throw StateError('Provider Phase 1B tidak boleh memakai RPC historis');
  }

  @override
  Future<SavedOrderSyncReceipt> syncOperation(
    SavedOrderSyncRequest request,
  ) async {
    syncCalls++;
    final started = syncStarted;
    if (started != null && !started.isCompleted) started.complete(request);
    if (syncGate case final gate?) await gate.future;
    if (request.operationType == 'saved_order.delete' && failDelete) {
      throw const SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.network,
        'offline',
      );
    }
    if (failSave) {
      throw const SavedOrderSyncRemoteException(
        SavedOrderSyncFailureKind.network,
        'offline',
      );
    }
    final expectedVersion = request.payload['expected_version'] as int?;
    final aggregateId =
        request.payload['server_id'] as String? ??
        '11111111-1111-1111-1111-111111111111';
    final aggregateVersion = expectedVersion == null ? 1 : expectedVersion + 1;
    if (request.operationType == 'saved_order.delete') {
      snapshot = [];
    } else {
      snapshot = [
        SavedOrder(
          id: aggregateId,
          serverId: aggregateId,
          tableName: request.payload['table_name'] as String,
          items: const [],
          totalAmount: request.payload['total_amount'] as int,
          version: aggregateVersion,
          syncStatus: SavedOrderSyncStatus.acknowledged,
          createdAt: DateTime.utc(2026, 11, 6, 9),
          updatedAt: DateTime.utc(2026, 11, 6, 9),
        ),
      ];
    }
    return SavedOrderSyncReceipt(
      operationId: request.operationId,
      payloadHash: request.payloadHash,
      outcome: SavedOrderSyncOutcome.acknowledged,
      aggregateId: aggregateId,
      aggregateVersion: aggregateVersion,
      serverTime: DateTime.utc(2026, 11, 6, 9),
    );
  }

  @override
  Future<void> deleteHeldOrder(String serverId) async {
    if (failDelete) throw Exception('offline');
  }
}

ProviderContainer createContainer({
  required AppDatabase database,
  required FakeSavedOrderRemote remote,
  String userId = 'user-a',
  String storeId = 'store-a',
}) {
  return ProviderContainer(
    overrides: [
      currentUserIdProvider.overrideWithValue(userId),
      profileProvider.overrideWith(
        (ref) async => Profile(
          id: userId,
          fullName: 'Kasir',
          email: '$userId@example.com',
          storeId: storeId,
          createdAt: DateTime(2026, 1, 1),
        ),
      ),
      appDatabaseProvider.overrideWithValue(database),
      savedOrderRemoteDataSourceProvider.overrideWithValue(remote),
      savedOrderSyncRemoteDataSourceProvider.overrideWithValue(remote),
    ],
  );
}

Future<void> initialize(ProviderContainer container) async {
  await container.read(profileProvider.future);
  container.read(savedOrdersProvider);
  await Future<void>.delayed(const Duration(milliseconds: 80));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'cache lama scoped diimport satu kali dan scope lain tidak dibaca',
    () async {
      SharedPreferences.setMockInitialValues({
        'saved_orders': jsonEncode([orderJson('legacy-global')]),
        'u_user-a_saved_orders': jsonEncode([orderJson('legacy-user')]),
        'u_user-a_s_store-a_saved_orders': jsonEncode([
          orderJson('store-a-order'),
        ]),
        'u_user-a_s_store-b_saved_orders': jsonEncode([
          orderJson('store-b-order'),
        ]),
      });
      final database = AppDatabase.forTesting();
      final remote = FakeSavedOrderRemote()..failFetch = true;
      final container = createContainer(database: database, remote: remote);
      addTearDown(container.dispose);
      addTearDown(database.close);

      await initialize(container);

      expect(container.read(savedOrdersProvider).map((order) => order.id), [
        'store-a-order',
      ]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('saved_orders'), isFalse);
      expect(prefs.containsKey('u_user-a_saved_orders'), isFalse);
      expect(prefs.containsKey('u_user-a_s_store-a_saved_orders'), isFalse);
      expect(prefs.containsKey('u_user-a_s_store-b_saved_orders'), isTrue);
    },
  );

  test(
    'pending lokal pulih setelah provider dibuat ulang dan refresh kosong',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'etoong-provider-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File(
        '${directory.path}${Platform.pathSeparator}etoong.sqlite',
      );
      var database = AppDatabase.forFile(file);
      final offlineRemote = FakeSavedOrderRemote()..failSave = true;
      var container = createContainer(
        database: database,
        remote: offlineRemote,
      );
      await initialize(container);

      await container
          .read(savedOrdersProvider.notifier)
          .saveOrder('Meja Offline', const []);
      expect(container.read(savedOrdersProvider), hasLength(1));
      expect(
        container.read(savedOrdersProvider).single.syncStatus,
        SavedOrderSyncStatus.retry,
      );
      container.dispose();
      await database.close();

      database = AppDatabase.forFile(file);
      container = createContainer(
        database: database,
        remote: FakeSavedOrderRemote(),
      );
      addTearDown(container.dispose);
      addTearDown(database.close);
      await initialize(container);

      expect(container.read(savedOrdersProvider), hasLength(1));
      expect(
        container.read(savedOrdersProvider).single.tableName,
        'Meja Offline',
      );
      expect(await database.select(database.syncOutbox).get(), hasLength(1));
    },
  );

  test('local command dikirim engine dan receipt dipertahankan', () async {
    final database = AppDatabase.forTesting();
    final remote = FakeSavedOrderRemote();
    final container = createContainer(database: database, remote: remote);
    addTearDown(container.dispose);
    addTearDown(database.close);
    await initialize(container);

    final result = await container
        .read(savedOrdersProvider.notifier)
        .saveOrder('Meja Online', const []);

    expect(result.serverAcknowledged, isTrue);
    final saved = container.read(savedOrdersProvider).single;
    expect(saved.syncStatus, SavedOrderSyncStatus.acknowledged);
    expect(saved.serverId, '11111111-1111-1111-1111-111111111111');
    final receipt = await database.select(database.syncOutbox).getSingle();
    expect(receipt.syncStatus, 'acknowledged');
    expect(remote.syncCalls, 1);
    expect(remote.legacySaveCalls, 0);
  });

  test('manual retry menguras operation transient yang sudah due', () async {
    final database = AppDatabase.forTesting();
    final remote = FakeSavedOrderRemote()..failSave = true;
    final container = createContainer(database: database, remote: remote);
    addTearDown(container.dispose);
    addTearDown(database.close);
    await initialize(container);

    await container
        .read(savedOrdersProvider.notifier)
        .saveOrder('Meja Retry', const []);
    var operation = await database.select(database.syncOutbox).getSingle();
    expect(operation.syncStatus, 'queued');

    remote.failSave = false;
    await container.read(savedOrdersProvider.notifier).retrySync(force: true);

    operation = await database.select(database.syncOutbox).getSingle();
    expect(operation.syncStatus, 'acknowledged');
    expect(
      container.read(savedOrdersProvider).single.syncStatus,
      SavedOrderSyncStatus.acknowledged,
    );
  });

  test(
    'kegagalan local commit diteruskan dan state tidak menyatakan sukses',
    () async {
      final database = AppDatabase.forTesting();
      await database.customStatement('''
      CREATE TRIGGER reject_provider_outbox
      BEFORE INSERT ON sync_outbox
      BEGIN
        SELECT RAISE(ABORT, 'disk full simulation');
      END;
    ''');
      final container = createContainer(
        database: database,
        remote: FakeSavedOrderRemote(),
      );
      addTearDown(container.dispose);
      addTearDown(database.close);
      await initialize(container);

      await expectLater(
        container
            .read(savedOrdersProvider.notifier)
            .saveOrder('Meja Gagal', const []),
        throwsA(isA<SavedOrderPersistenceException>()),
      );
      expect(container.read(savedOrdersProvider), isEmpty);
    },
  );

  test('update order stale gagal agar cart tidak dianggap tersimpan', () async {
    final database = AppDatabase.forTesting();
    final container = createContainer(
      database: database,
      remote: FakeSavedOrderRemote(),
    );
    addTearDown(container.dispose);
    addTearDown(database.close);
    await initialize(container);

    await expectLater(
      container
          .read(savedOrdersProvider.notifier)
          .updateOrder('order-tidak-ada', const []),
      throwsA(isA<SavedOrderPersistenceException>()),
    );
    expect(await database.select(database.localSavedOrders).get(), isEmpty);
  });

  test('scope akun lain tidak melihat pending milik akun sebelumnya', () async {
    final database = AppDatabase.forTesting();
    final offlineRemote = FakeSavedOrderRemote()..failSave = true;
    var container = createContainer(database: database, remote: offlineRemote);
    await initialize(container);
    await container
        .read(savedOrdersProvider.notifier)
        .saveOrder('Rahasia A', const []);
    container.dispose();

    container = createContainer(
      database: database,
      remote: FakeSavedOrderRemote(),
      userId: 'user-b',
      storeId: 'store-b',
    );
    addTearDown(container.dispose);
    addTearDown(database.close);
    await initialize(container);

    expect(container.read(savedOrdersProvider), isEmpty);
  });

  test('hasil fetch scope lama tidak masuk ke state scope baru', () async {
    var userId = 'user-a';
    var storeId = 'store-a';
    final oldFetch = Completer<List<SavedOrder>>();
    final remote = FakeSavedOrderRemote()
      ..fetchesByStore['store-a'] = oldFetch.future
      ..fetchesByStore['store-b'] = Future.value(const []);
    final database = AppDatabase.forTesting();
    final container = ProviderContainer(
      overrides: [
        currentUserIdProvider.overrideWith((ref) => userId),
        profileProvider.overrideWith(
          (ref) async => Profile(
            id: userId,
            fullName: 'Kasir',
            email: '$userId@example.com',
            storeId: storeId,
            createdAt: DateTime(2026, 1, 1),
          ),
        ),
        appDatabaseProvider.overrideWithValue(database),
        savedOrderRemoteDataSourceProvider.overrideWithValue(remote),
        savedOrderSyncRemoteDataSourceProvider.overrideWithValue(remote),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(database.close);

    await initialize(container);
    userId = 'user-b';
    storeId = 'store-b';
    container.invalidate(currentUserIdProvider);
    container.invalidate(profileProvider);
    container.read(authEpochProvider.notifier).bump();
    expect(container.read(savedOrdersProvider), isEmpty);
    await container.read(profileProvider.future);
    container.read(savedOrdersProvider);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    oldFetch.complete([
      SavedOrder(
        id: 'server-a',
        serverId: 'server-a',
        tableName: 'Rahasia A',
        items: const [],
        status: 'held',
        syncStatus: SavedOrderSyncStatus.acknowledged,
        createdAt: DateTime.utc(2026, 11, 6),
      ),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(container.read(savedOrdersProvider), isEmpty);
  });

  test(
    'switch branch saat save in-flight mempertahankan outbox A tanpa mencemari B',
    () async {
      var storeId = 'store-a';
      final remote = FakeSavedOrderRemote()
        ..syncStarted = Completer<SavedOrderSyncRequest>()
        ..syncGate = Completer<void>()
        ..fetchesByStore['store-b'] = Future.value(const []);
      final database = AppDatabase.forTesting();
      final container = ProviderContainer(
        overrides: [
          currentUserIdProvider.overrideWithValue('user-a'),
          profileProvider.overrideWith(
            (ref) async => Profile(
              id: 'user-a',
              fullName: 'Kasir',
              email: 'user-a@example.com',
              storeId: storeId,
              createdAt: DateTime(2026, 1, 1),
            ),
          ),
          appDatabaseProvider.overrideWithValue(database),
          savedOrderRemoteDataSourceProvider.overrideWithValue(remote),
          savedOrderSyncRemoteDataSourceProvider.overrideWithValue(remote),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(database.close);
      await initialize(container);

      final pendingSave = container
          .read(savedOrdersProvider.notifier)
          .saveOrder('Pesanan Branch A', const []);
      final request = await remote.syncStarted!.future;
      final beforeSwitch = await database.select(database.syncOutbox).getSingle();
      expect(beforeSwitch.storeId, 'store-a');
      expect(beforeSwitch.operationId, request.operationId);

      storeId = 'store-b';
      container.invalidate(profileProvider);
      await container.read(profileProvider.future);
      container.read(authEpochProvider.notifier).bump();
      expect(container.read(savedOrdersProvider), isEmpty);

      remote.syncGate!.complete();
      final result = await pendingSave;
      await Future<void>.delayed(Duration.zero);

      expect(result.serverAcknowledged, isFalse);
      expect(container.read(savedOrdersProvider), isEmpty);
      final outbox = await database.select(database.syncOutbox).getSingle();
      expect(outbox.storeId, 'store-a');
    },
  );
}
