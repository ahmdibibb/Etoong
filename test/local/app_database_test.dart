import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:etoong/local/app_database.dart';

void createVersionOneDatabase(File file) {
  final legacy = sqlite3.open(file.path);
  final createdAt = DateTime.utc(2026, 11, 6).millisecondsSinceEpoch ~/ 1000;
  legacy.execute('''
    PRAGMA user_version = 1;
    CREATE TABLE local_saved_orders (
      local_id TEXT NOT NULL PRIMARY KEY,
      server_id TEXT UNIQUE,
      user_id TEXT NOT NULL,
      store_id TEXT NOT NULL,
      table_name TEXT NOT NULL,
      items_json TEXT NOT NULL,
      total_amount INTEGER NOT NULL,
      status TEXT NOT NULL CHECK (status IN ('held', 'resumed', 'deleted', 'converted')),
      server_version INTEGER,
      sync_status TEXT NOT NULL CHECK (sync_status IN ('pending', 'acknowledged', 'failed')),
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
    CREATE TABLE sync_outbox (
      operation_id TEXT NOT NULL PRIMARY KEY,
      user_id TEXT NOT NULL,
      store_id TEXT NOT NULL,
      aggregate_type TEXT NOT NULL,
      aggregate_id TEXT NOT NULL,
      operation_type TEXT NOT NULL CHECK (operation_type IN ('saved_order.upsert', 'saved_order.delete')),
      payload_json TEXT NOT NULL,
      payload_hash TEXT NOT NULL,
      sync_status TEXT NOT NULL CHECK (sync_status IN ('pending', 'acknowledged', 'failed')),
      retry_count INTEGER NOT NULL DEFAULT 0,
      last_error TEXT,
      local_created_at INTEGER NOT NULL,
      server_ack_at INTEGER,
      server_reference_id TEXT
    );
  ''');
  legacy.execute(
    'INSERT INTO local_saved_orders VALUES (?, NULL, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?)',
    [
      'legacy-local-1',
      'user-a',
      'store-a',
      'Meja Legacy',
      '[]',
      18000,
      'held',
      'pending',
      createdAt,
      createdAt,
    ],
  );
  legacy.execute(
    'INSERT INTO sync_outbox VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, NULL)',
    [
      'legacy-operation-1',
      'user-a',
      'store-a',
      'saved_order',
      'legacy-local-1',
      'saved_order.upsert',
      '{"saved_order":{"id":"legacy-local-1"}}',
      'legacy-hash-1',
      'pending',
      2,
      'offline',
      createdAt,
    ],
  );
  legacy.close();
}

void main() {
  test(
    'database lokal dapat ditutup dan dibuka kembali tanpa kehilangan data',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'etoong-local-db-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File(
        '${directory.path}${Platform.pathSeparator}etoong.sqlite',
      );

      var db = AppDatabase.forFile(file);
      await db
          .into(db.localSavedOrders)
          .insert(
            LocalSavedOrdersCompanion.insert(
              localId: 'local-1',
              userId: 'user-a',
              storeId: 'store-a',
              displayName: 'Meja 1',
              itemsJson: '[]',
              totalAmount: 0,
              status: 'held',
              syncStatus: 'queued',
              createdAt: DateTime.utc(2026, 11, 6),
              updatedAt: DateTime.utc(2026, 11, 6),
            ),
          );
      await db.close();

      db = AppDatabase.forFile(file);
      addTearDown(db.close);
      final rows = await db.select(db.localSavedOrders).get();

      expect(rows, hasLength(1));
      expect(rows.single.localId, 'local-1');
      expect(rows.single.userId, 'user-a');
      expect(db.schemaVersion, 2);
    },
  );

  test('constraint sync status menolak nilai yang tidak dikenal', () async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);

    await expectLater(
      db
          .into(db.localSavedOrders)
          .insert(
            LocalSavedOrdersCompanion.insert(
              localId: 'local-invalid',
              userId: 'user-a',
              storeId: 'store-a',
              displayName: 'Meja 1',
              itemsJson: '[]',
              totalAmount: 0,
              status: 'held',
              syncStatus: 'bukan-status-valid',
              createdAt: DateTime.utc(2026, 11, 6),
              updatedAt: DateTime.utc(2026, 11, 6),
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('migration v1 ke v2 mempertahankan order dan metadata retry', () async {
    final directory = await Directory.systemTemp.createTemp('etoong-v1-db-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(
      '${directory.path}${Platform.pathSeparator}etoong-v1.sqlite',
    );
    createVersionOneDatabase(file);

    final db = AppDatabase.forFile(file);
    addTearDown(db.close);

    final orders = await db
        .customSelect('SELECT local_id, sync_status FROM local_saved_orders')
        .get();
    final operations = await db.customSelect('''
      SELECT operation_id, sync_status, retry_count, occurred_at,
             client_schema_version, dependency_ids_json, lease_owner,
             lease_expires_at, next_attempt_at, failure_class
      FROM sync_outbox
    ''').get();

    expect(db.schemaVersion, 2);
    expect(orders.single.data, {
      'local_id': 'legacy-local-1',
      'sync_status': 'queued',
    });
    expect(operations.single.data, {
      'operation_id': 'legacy-operation-1',
      'sync_status': 'queued',
      'retry_count': 2,
      'occurred_at': isNotNull,
      'client_schema_version': 1,
      'dependency_ids_json': '[]',
      'lease_owner': null,
      'lease_expires_at': null,
      'next_attempt_at': null,
      'failure_class': null,
    });
  });
}
