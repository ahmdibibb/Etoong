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
    "NOT NULL CHECK (sync_status IN ('pending', 'acknowledged', 'failed'))",
  )();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {localId};
}

@TableIndex(
  name: 'idx_sync_outbox_scope_status',
  columns: {#userId, #storeId, #syncStatus, #localCreatedAt},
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
    "NOT NULL CHECK (sync_status IN ('pending', 'acknowledged', 'failed'))",
  )();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get localCreatedAt => dateTime()();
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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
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
