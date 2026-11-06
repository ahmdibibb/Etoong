import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:etoong/local/app_database.dart';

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
              syncStatus: 'pending',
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
      expect(db.schemaVersion, 1);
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
}
