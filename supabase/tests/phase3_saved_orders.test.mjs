import test from 'node:test';
import assert from 'node:assert/strict';

import {
  createPhase2Database,
  seedStore,
  actAs,
  expectError,
  openDefaultRegisterShift,
} from './phase2_helpers.mjs';

test('P3-02 saved orders: multi-device, version concurrency, and convert-to-sale', async (t) => {
  // Menguji kontrak legacy `convert_held_order_to_sale(UUID, UUID)` yang sudah
  // ditutup oleh Enforce; state final diuji di phase3_enforce.test.mjs.
  const { db } = await createPhase2Database({ expandOnly: true });
  const a = await seedStore(db, { suffix: '11' });
  const b = await seedStore(db, { suffix: '12' });

  await t.test('kasir HP membuat saved order -> tersimpan di server', async () => {
    await actAs(db, a.cashier);

    const items = JSON.stringify([
      { product_id: a.productTracked, name: 'Kopi Susu', price: 18000, quantity: 2 },
    ]);

    const res = await db.query(
      `SELECT public.save_held_order($1, $2::jsonb, $3, NULL, NULL, 'hp-device-01') AS val;`,
      ['Meja 05', items, 36000],
    );

    const saved = res.rows[0].val;
    assert.equal(saved.table_name, 'Meja 05');
    assert.equal(saved.status, 'held');
    assert.equal(saved.version, 1);
    assert.equal(saved.device_id, 'hp-device-01');
  });

  await t.test('tablet melihat saved order yang sama pada outlet yang sama', async () => {
    // Act as manager or another cashier on store A
    await actAs(db, a.manager);

    const res = await db.query(
      `SELECT * FROM public.saved_orders WHERE store_id = $1 AND status = 'held';`,
      [a.store],
    );

    assert.equal(res.rows.length, 1);
    assert.equal(res.rows[0].table_name, 'Meja 05');
    assert.equal(Number(res.rows[0].total_amount), 36000);
  });

  await t.test('isolasi tenant: outlet B tidak dapat mengakses saved order outlet A', async () => {
    await actAs(db, b.cashier);

    const hasPerm = (
      await db.query(
        `SELECT public.has_store_permission($1, 'pos.sell', $2) AS has_perm;`,
        [a.store, b.cashier],
      )
    ).rows[0].has_perm;
    assert.equal(hasPerm, false);

    // Kasir B tidak dapat memodifikasi pesanan milik toko A
    const orderA = (
      await db.query(`SELECT id, version FROM public.saved_orders WHERE store_id = $1 LIMIT 1;`, [a.store])
    ).rows[0];

    await expectError(
      () =>
        db.query(
          `SELECT public.save_held_order($1, '[]'::jsonb, 0, $2, $3, 'b-device');`,
          ['Meja Hijack', orderA.id, orderA.version],
        ),
      /Toko tidak ditemukan|Akses ditolak|tidak ditemukan/i,
    );
  });

  await t.test('tablet mengedit item (versi 1 -> 2)', async () => {
    await actAs(db, a.manager);

    const existing = (
      await db.query(`SELECT id, version FROM public.saved_orders WHERE store_id = $1 LIMIT 1;`, [a.store])
    ).rows[0];

    const updatedItems = JSON.stringify([
      { product_id: a.productTracked, name: 'Kopi Susu', price: 18000, quantity: 3 },
    ]);

    const res = await db.query(
      `SELECT public.save_held_order($1, $2::jsonb, $3, $4, $5, 'tablet-01') AS val;`,
      ['Meja 05 (VIP)', updatedItems, 54000, existing.id, existing.version],
    );

    const updated = res.rows[0].val;
    assert.equal(updated.table_name, 'Meja 05 (VIP)');
    assert.equal(updated.version, 2);
    assert.equal(Number(updated.total_amount), 54000);
  });

  await t.test('optimistic lock: HP mengedit dengan versi lama ditolak (conflict)', async () => {
    await actAs(db, a.cashier);

    const existing = (
      await db.query(`SELECT id FROM public.saved_orders WHERE store_id = $1 LIMIT 1;`, [a.store])
    ).rows[0];

    // HP still holds version 1
    const staleVersion = 1;
    const staleItems = JSON.stringify([
      { product_id: a.productTracked, name: 'Kopi Susu', price: 18000, quantity: 1 },
    ]);

    await expectError(
      () =>
        db.query(
          `SELECT public.save_held_order($1, $2::jsonb, $3, $4, $5, 'hp-device-01');`,
          ['Meja 05', staleItems, 18000, existing.id, staleVersion],
        ),
      /CONFLICT.*versi/i,
    );
  });

  await t.test('convert to sale: order ditandai converted dan tidak bisa dijual lagi', async () => {
    await actAs(db, a.cashier);

    const order = (
      await db.query(`SELECT id FROM public.saved_orders WHERE store_id = $1 LIMIT 1;`, [a.store])
    ).rows[0];

    const realTxId = '30000000-0000-0000-0000-000000000001';
    await db.query(
      `INSERT INTO public.transactions (id, store_id, cashier_id, invoice_number, total_amount, payment_method)
       VALUES ($1, $2, $3, 'INV-TEST-001', 36000, 'Cash')
       ON CONFLICT (id) DO NOTHING;`,
      [realTxId, a.store, a.cashier],
    );

    await db.query(
      `SELECT public.convert_held_order_to_sale($1, $2);`,
      [order.id, realTxId],
    );

    const check = (
      await db.query(`SELECT status, completed_transaction_id FROM public.saved_orders WHERE id = $1;`, [order.id])
    ).rows[0];

    assert.equal(check.status, 'converted');
    assert.equal(check.completed_transaction_id, realTxId);

    // Retry identik aman, tetapi transaksi lain tetap ditolak.
    await db.query(`SELECT public.convert_held_order_to_sale($1, $2);`, [order.id, realTxId]);
    await expectError(
      () =>
        db.query(`SELECT public.convert_held_order_to_sale($1, $2);`, [
          order.id,
          '30000000-0000-0000-0000-000000000002',
        ]),
      /CONFLICT.*sudah dibayar/i,
    );

    // Trying to edit converted order is rejected
    await expectError(
      () =>
        db.query(
          `SELECT public.save_held_order($1, '[]'::jsonb, 0, $2, NULL, 'tablet-01');`,
          ['Meja 05', order.id],
        ),
      /CONFLICT.*sudah dibayar/i,
    );
  });
});

test('P3-02 checkout saved order atomik dan idempoten', async () => {
  const { db } = await createPhase2Database();
  const store = await seedStore(db, { suffix: '13' });
  await actAs(db, store.cashier);
  await openDefaultRegisterShift(db, store, { key: 'held-open-13' });

  const items = JSON.stringify([
    {
      product_id: store.productTracked,
      product_name: 'Kopi Susu',
      product_price: 18000,
      quantity: 2,
      discount_amount: 0,
    },
  ]);
  const held = (
    await db.query(
      `SELECT public.save_held_order($1, $2::jsonb, $3, NULL, NULL, 'hp-01') AS val;`,
      ['Meja 07', items, 36000],
    )
  ).rows[0].val;

  const checkout = (key, invoice) =>
    db.query(
      `SELECT public.convert_held_order_to_sale_v2(
         $1, $2, $3, $4, 'Cash', $5, $6::jsonb, 0, FALSE, NULL, $7
       ) AS val;`,
      [store.store, held.id, invoice, 36000, store.cashier, items, key],
    );

  const first = (await checkout('held-sale-retry-13', 'INV-HELD-13-A')).rows[0].val;
  const retry = (await checkout('held-sale-retry-13', 'INV-HELD-13-A')).rows[0].val;
  assert.equal(retry.id, first.id, 'retry jaringan harus mengembalikan sale yang sama');

  await expectError(
    () => checkout('held-sale-device-13-b', 'INV-HELD-13-B'),
    /CONFLICT.*sudah dibayar/i,
  );

  const order = (
    await db.query(
      `SELECT status, completed_transaction_id, checkout_idempotency_key
       FROM public.saved_orders WHERE id = $1;`,
      [held.id],
    )
  ).rows[0];
  assert.equal(order.status, 'converted');
  assert.equal(order.completed_transaction_id, first.id);
  assert.equal(order.checkout_idempotency_key, 'held-sale-retry-13');

  const transactionCount = Number(
    (
      await db.query(
        `SELECT count(*) AS count FROM public.transactions
         WHERE store_id = $1 AND invoice_number LIKE 'INV-HELD-13-%';`,
        [store.store],
      )
    ).rows[0].count,
  );
  const itemCount = Number(
    (
      await db.query(
        `SELECT count(*) AS count FROM public.transaction_items
         WHERE transaction_id = $1;`,
        [first.id],
      )
    ).rows[0].count,
  );
  const stockMovementCount = Number(
    (
      await db.query(
        `SELECT count(*) AS count FROM public.stock_movements
         WHERE source_type = 'transaction' AND source_id = $1;`,
        [first.id],
      )
    ).rows[0].count,
  );
  const stock = Number(
    (
      await db.query(
        `SELECT current_stock FROM public.products WHERE id = $1;`,
        [store.productTracked],
      )
    ).rows[0].current_stock,
  );

  assert.equal(transactionCount, 1);
  assert.equal(itemCount, 1);
  assert.equal(stockMovementCount, 1);
  assert.equal(stock, 8);
});
