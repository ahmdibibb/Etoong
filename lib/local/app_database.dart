import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

@TableIndex(
  name: 'idx_local_saved_orders_scope_status',
  columns: {#userId, #storeId, #syncStatus},
)
class LocalSavedOrders extends Table {
  TextColumn get localId => text()();
  TextColumn get serverId => text().nullable().unique()();
  TextColumn get userId => text()();
  TextColumn get storeId => text()();
  TextColumn get displayName => text().named('table_name')();
  TextColumn get itemsJson => text()();
  IntColumn get totalAmount => integer()();
  TextColumn get status => text().customConstraint(
    "NOT NULL CHECK (status IN ('held', 'resumed', 'deleted', 'converted'))",
  )();
  IntColumn get serverVersion => integer().nullable()();
  TextColumn get syncStatus => text().customConstraint(
    "NOT NULL CHECK (sync_status IN ('queued', 'syncing', 'acknowledged', 'retry', 'conflict', 'blocked'))",
  )();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {localId};
}

@TableIndex(
  name: 'idx_sync_outbox_scope_status',
  columns: {#userId, #storeId, #syncStatus, #nextAttemptAt, #localCreatedAt},
)
class SyncOutbox extends Table {
  TextColumn get operationId => text()();
  TextColumn get userId => text()();
  TextColumn get storeId => text()();
  TextColumn get aggregateType => text()();
  TextColumn get aggregateId => text()();
  TextColumn get operationType => text().customConstraint(
    "NOT NULL CHECK (operation_type IN ('saved_order.upsert', 'saved_order.delete'))",
  )();
  TextColumn get payloadJson => text()();
  TextColumn get payloadHash => text()();
  TextColumn get syncStatus => text().customConstraint(
    "NOT NULL CHECK (sync_status IN ('queued', 'syncing', 'acknowledged', 'conflict', 'blocked', 'cancelled'))",
  )();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get localCreatedAt => dateTime()();
  DateTimeColumn get occurredAt => dateTime()();
  IntColumn get clientSchemaVersion =>
      integer().withDefault(const Constant(1))();
  TextColumn get deviceId => text().nullable()();
  TextColumn get dependencyIdsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get leaseOwner => text().nullable()();
  DateTimeColumn get leaseExpiresAt => dateTime().nullable()();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  TextColumn get failureClass => text().nullable()();
  DateTimeColumn get firstAttemptAt => dateTime().nullable()();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();
  DateTimeColumn get serverAckAt => dateTime().nullable()();
  TextColumn get serverReferenceId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {operationId};
}

@DriftDatabase(tables: [LocalSavedOrders, SyncOutbox])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forFile(File file) : super(NativeDatabase(file));

  AppDatabase.forTesting() : super(NativeDatabase.memory());

  AppDatabase.withExecutor(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await customStatement(
          'ALTER TABLE local_saved_orders RENAME TO local_saved_orders_v1',
        );
        await customStatement(
          'ALTER TABLE sync_outbox RENAME TO sync_outbox_v1',
        );
        await migrator.createTable(localSavedOrders);
        await migrator.createTable(syncOutbox);
        await customStatement('''
          INSERT INTO local_saved_orders (
            local_id, server_id, user_id, store_id, table_name, items_json,
            total_amount, status, server_version, sync_status, created_at,
            updated_at
          )
          SELECT
            local_id, server_id, user_id, store_id, table_name, items_json,
            total_amount, status, server_version,
            CASE sync_status
              WHEN 'acknowledged' THEN 'acknowledged'
              ELSE 'queued'
            END,
            created_at, updated_at
          FROM local_saved_orders_v1
        ''');
        await customStatement('''
          INSERT INTO sync_outbox (
            operation_id, user_id, store_id, aggregate_type, aggregate_id,
            operation_type, payload_json, payload_hash, sync_status,
            retry_count, last_error, local_created_at, occurred_at,
            client_schema_version, device_id, dependency_ids_json,
            lease_owner, lease_expires_at, next_attempt_at, failure_class,
            first_attempt_at, last_attempt_at, server_ack_at,
            server_reference_id
          )
          SELECT
            operation_id, user_id, store_id, aggregate_type, aggregate_id,
            operation_type, payload_json, payload_hash,
            CASE sync_status
              WHEN 'acknowledged' THEN 'acknowledged'
              ELSE 'queued'
            END,
            retry_count, last_error, local_created_at, local_created_at,
            1, NULL, '[]', NULL, NULL, NULL, NULL, NULL, NULL,
            server_ack_at, server_reference_id
          FROM sync_outbox_v1
        ''');
        await customStatement('DROP TABLE local_saved_orders_v1');
        await customStatement('DROP TABLE sync_outbox_v1');
        await customStatement('''
          CREATE INDEX idx_local_saved_orders_scope_status
          ON local_saved_orders (user_id, store_id, sync_status)
        ''');
        await customStatement('''
          CREATE INDEX idx_sync_outbox_scope_status
          ON sync_outbox (
            user_id, store_id, sync_status, next_attempt_at, local_created_at
          )
        ''');
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationSupportDirectory();
    final file = File(path.join(directory.path, 'etoong_local.sqlite'));
    await file.parent.create(recursive: true);
    return NativeDatabase.createInBackground(file);
  });
}
