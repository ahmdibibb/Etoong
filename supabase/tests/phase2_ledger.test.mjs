import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

async function sell(db, ids, { qty = 2, key = null, method = 'Cash' } = {}) {
  return db.query(
    `SELECT public.create_transaction_with_items(
       $1, NULL, $2, $3, $4::jsonb, 0, FALSE, NULL, $5
     ) AS payload;`,
    [
      `INV-${Math.random().toString(36).slice(2, 8)}`,
      method,
      ids.cashier,
      JSON.stringify([
        { product_id: ids.productTracked, quantity: qty, discount_amount: 0 },
      ]),
      key,
    ],
  );
}

async function balance(db, productId) {
  const rows = await db.query(
    `SELECT current_stock FROM public.products WHERE id = $1;`,
    [productId],
  );
  return rows.rows[0].current_stock;
}

async function movements(db, productId) {
  const rows = await db.query(
    `SELECT movement_type, quantity_delta, balance_after, source_type, idempotency_key
     FROM public.stock_movements WHERE product_id = $1 ORDER BY sequence;`,
    [productId],
  );
  return rows.rows;
}

test('P2-03 ledger: setiap checkout/void menghasilkan tepat satu event', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '31' });
  await actAs(db, ids.cashier);

  await t.test('saldo awal tercatat sebagai opening_balance', async () => {
    const rows = await movements(db, ids.productTracked);
    assert.equal(rows.length, 1);
    assert.equal(rows[0].movement_type, 'opening_balance');
    assert.equal(rows[0].quantity_delta, 10);
    assert.equal(rows[0].balance_after, 10);
  });

  await t.test('penjualan memotong stok dan menulis satu event sale', async () => {
    const result = await sell(db, ids, { qty: 2 });
    assert.equal(result.rows[0].payload.total_amount, 36000);
    assert.equal(await balance(db, ids.productTracked), 8);

    const rows = await movements(db, ids.productTracked);
    assert.equal(rows.length, 2);
    assert.equal(rows[1].movement_type, 'sale');
    assert.equal(rows[1].quantity_delta, -2);
    assert.equal(rows[1].balance_after, 8);
    assert.equal(rows[1].source_type, 'transaction');
  });

  await t.test('retry dengan idempotency key sama tidak menggandakan transaksi', async () => {
    const key = 'retry-key-1';
    const first = await sell(db, ids, { qty: 1, key });
    const second = await sell(db, ids, { qty: 1, key });

    assert.equal(first.rows[0].payload.id, second.rows[0].payload.id);
    assert.equal(await balance(db, ids.productTracked), 7);

    const count = await db.query(
      `SELECT count(*)::int AS n FROM public.transactions WHERE store_id = $1;`,
      [ids.store],
    );
    assert.equal(count.rows[0].n, 2);
  });

  await t.test('void mengembalikan stok dengan satu event void', async () => {
    const sale = await sell(db, ids, { qty: 3 });
    await actAs(db, ids.owner);
    const txnId = sale.rows[0].payload.id;
    assert.equal(await balance(db, ids.productTracked), 4);

    await db.query(`SELECT public.void_transaction($1, 'Salah input');`, [txnId]);
    assert.equal(await balance(db, ids.productTracked), 7);

    const rows = await movements(db, ids.productTracked);
    const voids = rows.filter((r) => r.movement_type === 'void');
    assert.equal(voids.length, 1);
    assert.equal(voids[0].quantity_delta, 3);

    await expectError(
      () => db.query(`SELECT public.void_transaction($1, 'Ulangi');`, [txnId]),
      /sudah dibatalkan/,
    );
  });

  await t.test('saldo ledger = opening + net movement', async () => {
    const rows = await movements(db, ids.productTracked);
    const net = rows.reduce((sum, r) => sum + r.quantity_delta, 0);
    assert.equal(net, await balance(db, ids.productTracked));
    assert.equal(rows[rows.length - 1].balance_after, net);
  });

  await t.test('produk jasa tidak menghasilkan mutasi stok', async () => {
    await actAs(db, ids.cashier);
    await db.query(
      `SELECT public.create_transaction_with_items(
         'INV-SVC', NULL, 'Cash', $1, $2::jsonb, 0, FALSE, NULL, NULL);`,
      [
        ids.cashier,
        JSON.stringify([{ product_id: ids.productService, quantity: 1 }]),
      ],
    );
    const rows = await movements(db, ids.productService);
    assert.equal(rows.length, 0);
  });
});

test('P2-03 ledger: otorisasi & penjagaan jalur tulis stok', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '32' });

  await t.test('kasir tidak boleh void (T06)', async () => {
    await actAs(db, ids.cashier);
    const sale = await sell(db, ids, { qty: 1 });
    await expectError(
      () =>
        db.query(`SELECT public.void_transaction($1, 'Coba kasir');`, [
          sale.rows[0].payload.id,
        ]),
      /Akses ditolak/,
    );
  });

  await t.test('staf tanpa izin pos.sell ditolak server', async () => {
    await actAs(db, ids.staff);
    await expectError(() => sell(db, ids, { qty: 1 }), /Akses ditolak/);
  });

  await t.test('UPDATE current_stock langsung ditolak trigger ledger', async () => {
    await actAs(db, ids.owner);
    await expectError(
      () =>
        db.query(`UPDATE public.products SET current_stock = 999 WHERE id = $1;`, [
          ids.productTracked,
        ]),
      /ledger stok/,
    );
  });

  await t.test('stok tidak cukup ditolak dan transaksi rollback penuh', async () => {
    await actAs(db, ids.cashier);
    const before = await balance(db, ids.productTracked);
    const beforeCount = (await db.query(`SELECT count(*)::int AS n FROM public.transactions WHERE store_id = $1;`, [ids.store])).rows[0].n;
    await expectError(() => sell(db, ids, { qty: 999 }), /Stok tidak cukup/);
    assert.equal(await balance(db, ids.productTracked), before);

    const txn = await db.query(
      `SELECT count(*)::int AS n FROM public.transactions WHERE store_id = $1;`,
      [ids.store],
    );
    assert.equal(txn.rows[0].n, beforeCount);
  });

  await t.test('penyesuaian manual lewat RPC tercatat sebagai adjustment', async () => {
    await actAs(db, ids.owner);
    const result = await db.query(
      `SELECT public.set_product_opening_stock($1, 12, 'Koreksi hitung awal') AS payload;`,
      [ids.productTracked],
    );
    assert.equal(result.rows[0].payload.balance, 12);

    const rows = await movements(db, ids.productTracked);
    const last = rows[rows.length - 1];
    assert.equal(last.movement_type, 'adjustment');
    assert.equal(last.quantity_delta, 12 - 9);
    assert.equal(last.balance_after, 12);
  });

  await t.test('kasir tidak boleh menyesuaikan stok manual', async () => {
    await actAs(db, ids.cashier);
    await expectError(
      () =>
        db.query(`SELECT public.set_product_opening_stock($1, 50, 'coba');`, [
          ids.productTracked,
        ]),
      /Akses ditolak/,
    );
  });
});
