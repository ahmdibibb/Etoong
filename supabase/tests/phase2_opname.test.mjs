import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  checkoutV2,
  createPhase2Database,
  expectError,
  openDefaultRegisterShift,
  seedStore,
} from './phase2_helpers.mjs';

async function sell(db, ids, qty, { method = 'Cash', key = null } = {}) {
  return checkoutV2(db, ids, {
    method,
    key: key ?? `opname-sale-${crypto.randomUUID()}`,
    items: [{ product_id: ids.productTracked, quantity: qty }],
  });
}

async function balance(db, productId) {
  const rows = await db.query(
    `SELECT current_stock FROM public.products WHERE id = $1;`,
    [productId],
  );
  return rows.rows[0].current_stock;
}

async function startSession(db, ids) {
  await actAs(db, ids.warehouse);
  const created = await db.query(
    `SELECT public.create_stock_opname_session('Uji hitung', 'SO-TEST-${Date.now()}', NULL) AS payload;`,
  );
  const sessionId = created.rows[0].payload.id;
  await db.query(`SELECT public.start_stock_opname_session($1);`, [sessionId]);
  const items = await db.query(
    `SELECT id, product_id, count_version FROM public.stock_opname_items
     WHERE session_id = $1 ORDER BY product_name;`,
    [sessionId],
  );
  const tracked = items.rows.find((r) => r.product_id === ids.productTracked);
  return { sessionId, items: items.rows, tracked };
}

async function countRemainingItems(db, sessionId, excludedProductId = null) {
  const result = await db.query(
    `SELECT id, system_stock, count_version
     FROM public.stock_opname_items
     WHERE session_id = $1
       AND ($2::uuid IS NULL OR product_id <> $2)
       AND physical_count IS NULL
     ORDER BY id;`,
    [sessionId, excludedProductId],
  );

  for (const item of result.rows) {
    await db.query(
      `SELECT public.record_opname_count($1, $2, $3, $4, NULL, NULL);`,
      [sessionId, item.id, item.system_stock, item.count_version],
    );
  }
}

test('P2-07/T08: penjualan setelah hitung tidak dihapus oleh posting (delta)', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '51' });
  await actAs(db, ids.cashier);
  await openDefaultRegisterShift(db, ids, { key: 'opname-open-51' });

  await t.test('contoh 1: stok 10, jual 2 sebelum hitung, fisik 8, jual 1, posting -> 7', async () => {
    await actAs(db, ids.cashier);
    await sell(db, ids, 2);
    assert.equal(await balance(db, ids.productTracked), 8);

    const { sessionId, tracked } = await startSession(db, ids);
    assert.equal(tracked.product_id, ids.productTracked);

    await actAs(db, ids.warehouse);
    const counted = await db.query(
      `SELECT public.record_opname_count($1, $2, 8, $3, NULL, NULL) AS payload;`,
      [sessionId, tracked.id, tracked.count_version],
    );
    assert.equal(counted.rows[0].payload.expected_at_count, 8);
    assert.equal(counted.rows[0].payload.variance, 0);

    // Produk lain pada sesi dihitung sesuai sistem (variance 0) melalui RPC.
    await countRemainingItems(db, sessionId, ids.productTracked);

    // Penjualan SETELAH hitung tetapi SEBELUM posting.
    await actAs(db, ids.cashier);
    await sell(db, ids, 1);
    assert.equal(await balance(db, ids.productTracked), 7);

    await actAs(db, ids.manager);
    await db.query(`SELECT public.submit_opname_for_approval($1, FALSE, NULL);`, [
      sessionId,
    ]);

    await actAs(db, ids.owner);
    await db.query(`SELECT public.approve_opname($1);`, [sessionId]);
    const posted = await db.query(
      `SELECT public.post_stock_opname($1, 'post-1') AS payload;`,
      [sessionId],
    );

    assert.equal(posted.rows[0].payload.status, 'posted');
    assert.equal(
      await balance(db, ids.productTracked),
      7,
      'stok akhir harus 7 (bukan 8 = physical_count absolut)',
    );
  });

  await t.test('contoh 2: expected 8, fisik 7, jual 1 -> hasil posting 6', async () => {
    const before = await balance(db, ids.productTracked);
    const { sessionId, tracked } = await startSession(db, ids);

    await db.query(
      `SELECT public.record_opname_count($1, $2, $3, $4, NULL, 'Rusak di rak');`,
      [sessionId, tracked.id, before - 1, tracked.count_version],
    );

    await countRemainingItems(db, sessionId, ids.productTracked);

    await actAs(db, ids.cashier);
    await sell(db, ids, 1);
    assert.equal(await balance(db, ids.productTracked), before - 1);

    await actAs(db, ids.manager);
    await db.query(`SELECT public.submit_opname_for_approval($1, FALSE, NULL);`, [
      sessionId,
    ]);
    await actAs(db, ids.owner);
    await db.query(`SELECT public.approve_opname($1);`, [sessionId]);
    await db.query(`SELECT public.post_stock_opname($1, NULL);`, [sessionId]);

    assert.equal(await balance(db, ids.productTracked), before - 2);

    const ledger = await db.query(
      `SELECT movement_type, quantity_delta FROM public.stock_movements
       WHERE product_id = $1 AND movement_type = 'opname_adjustment'
       ORDER BY sequence DESC LIMIT 1;`,
      [ids.productTracked],
    );
    assert.equal(ledger.rows[0].quantity_delta, -1);
  });
});

test('P2-07/T09/T10: concurrency, approval, dan penolakan posting', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '52' });

  await actAs(db, ids.cashier);
  const { sessionId, tracked } = await startSession(db, ids);

  await t.test('T09: update dengan versi usang ditolak', async () => {
    await db.query(
      `SELECT public.record_opname_count($1, $2, 10, $3, NULL, NULL);`,
      [sessionId, tracked.id, tracked.count_version],
    );
    const error = await expectError(
      () =>
        db.query(
          `SELECT public.record_opname_count($1, $2, 9, $3, NULL, 'Perangkat lain');`,
          [sessionId, tracked.id, tracked.count_version],
        ),
      /sudah berubah/,
    );
    assert.equal(error.code, '40001');
  });

  await t.test('T10: posting diblokir saat masih ada item belum dihitung', async () => {
    await actAs(db, ids.manager);
    await expectError(
      () => db.query(`SELECT public.post_stock_opname($1, NULL);`, [sessionId]),
      /Masih ada item belum dihitung/,
    );
  });

  await t.test('T10: kasir tidak boleh approve/posting', async () => {
    await countRemainingItems(db, sessionId, ids.productTracked);
    await db.query(`SELECT public.submit_opname_for_approval($1, FALSE, NULL);`, [
      sessionId,
    ]);

    await actAs(db, ids.cashier);
    await expectError(
      () => db.query(`SELECT public.approve_opname($1);`, [sessionId]),
      /Akses ditolak/,
    );
    await expectError(
      () => db.query(`SELECT public.post_stock_opname($1, NULL);`, [sessionId]),
      /Akses ditolak/,
    );
  });

  await t.test('posting ganda hanya berhasil sekali', async () => {
    await actAs(db, ids.manager);
    await db.query(`SELECT public.approve_opname($1);`, [sessionId]);
    await db.query(`SELECT public.post_stock_opname($1, 'once');`, [sessionId]);

    await expectError(
      () => db.query(`SELECT public.post_stock_opname($1, 'twice');`, [sessionId]),
      /sudah diposting/,
    );

    const rows = await db.query(
      `SELECT count(*)::int AS n FROM public.stock_movements
       WHERE movement_type = 'opname_adjustment' AND source_id = $1;`,
      [sessionId],
    );
    assert.ok(rows.rows[0].n <= 1);
  });

  await t.test('T10: item belum dihitung diblokir tanpa izin pengecualian', async () => {
    await actAs(db, ids.warehouse);
    const second = await db.query(
      `SELECT public.create_stock_opname_session('Sesi kedua', 'SO-2', NULL) AS payload;`,
    );
    const secondId = second.rows[0].payload.id;
    await db.query(`SELECT public.start_stock_opname_session($1);`, [secondId]);

    await expectError(
      () =>
        db.query(`SELECT public.submit_opname_for_approval($1, FALSE, NULL);`, [
          secondId,
        ]),
      /Masih ada .* item belum dihitung/,
    );

    await expectError(
      () =>
        db.query(`SELECT public.submit_opname_for_approval($1, TRUE, 'Darurat');`, [
          secondId,
        ]),
      /Akses ditolak/,
    );

    await actAs(db, ids.owner);
    const submitted = await db.query(
      `SELECT public.submit_opname_for_approval($1, TRUE, 'Barang belum tiba') AS payload;`,
      [secondId],
    );
    assert.equal(submitted.rows[0].payload.status, 'awaiting_approval');
    assert.ok(submitted.rows[0].payload.uncounted_items > 0);
  });
});

test('P2-07 kompatibilitas: finalize_stock_opname klien lama tidak menghapus penjualan', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '54' });

  await actAs(db, ids.cashier);
  await openDefaultRegisterShift(db, ids, { key: 'opname-open-54' });
  await actAs(db, ids.warehouse);
  const { sessionId } = await startSession(db, ids);

  // Penjualan terjadi setelah sesi dimulai (klien lama tidak tahu expected).
  await actAs(db, ids.cashier);
  await sell(db, ids, 3);
  assert.equal(await balance(db, ids.productTracked), 7);

  // Hitungan tetap dicatat melalui RPC sebelum finalize kompatibilitas dipanggil.
  await actAs(db, ids.warehouse);
  const items = await db.query(
    `SELECT id, count_version FROM public.stock_opname_items
     WHERE session_id = $1 AND product_id = $2;`,
    [sessionId, ids.productTracked],
  );
  await db.query(
    `SELECT public.record_opname_count(
       $1, $2, 6, $3, NULL, 'Selisih fisik saat finalize kompatibilitas'
     );`,
    [sessionId, items.rows[0].id, items.rows[0].count_version],
  );
  await countRemainingItems(db, sessionId, ids.productTracked);

  await actAs(db, ids.owner);
  const result = await db.query(
    `SELECT public.finalize_stock_opname($1) AS payload;`,
    [sessionId],
  );

  assert.equal(result.rows[0].payload.status, 'posted');
  // Saldo disesuaikan ke hitungan fisik 6 (delta -1 dari saldo terkini 7),
  // bukan 6 - 3 = 3 (yang akan menghapus penjualan dua kali).
  assert.equal(await balance(db, ids.productTracked), 6);
});
