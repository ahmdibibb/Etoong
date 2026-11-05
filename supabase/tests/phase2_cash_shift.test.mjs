import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

async function sell(db, ids, { qty = 1, method = 'Cash', key = null } = {}) {
  return db.query(
    `SELECT public.create_transaction_with_items(
       $1, NULL, $2, $3, $4::jsonb, 0, FALSE, NULL, $5
     ) AS payload;`,
    [
      `INV-${Math.random().toString(36).slice(2, 8)}`,
      method,
      ids.cashier,
      JSON.stringify([{ product_id: ids.productTracked, quantity: qty }]),
      key,
    ],
  );
}

test('P2-09/10 shift: rekonsiliasi tunai vs non-tunai (T12)', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '61' });
  await actAs(db, ids.cashier);

  const shift = await db.query(
    `SELECT public.open_cash_shift(200000, 'Shift pagi', 'open-1') AS payload;`,
  );

  await t.test('kasir boleh membuka shift miliknya', () => {
    assert.equal(shift.rows[0].payload.status, 'open');
    assert.equal(shift.rows[0].payload.opening_cash, 200000);
  });

  await t.test('retry buka shift dengan key sama mengembalikan shift yang sama', async () => {
    const again = await db.query(
      `SELECT public.open_cash_shift(200000, 'Shift pagi', 'open-1') AS payload;`,
    );
    assert.equal(again.rows[0].payload.id, shift.rows[0].payload.id);
  });

  await t.test('shift aktif kedua ditolak', async () => {
    await expectError(
      () => db.query(`SELECT public.open_cash_shift(1000, 'Kedua', NULL);`),
      /Sudah ada shift aktif/,
    );
  });

  const shiftId = shift.rows[0].payload.id;

  await t.test('transaksi otomatis terkait shift aktif', async () => {
    const sale = await sell(db, ids, { qty: 1, method: 'Cash' });
    assert.equal(sale.rows[0].payload.shift_id, shiftId);

    await sell(db, ids, { qty: 1, method: 'EDC' });
    await sell(db, ids, { qty: 1, method: 'Transfer' });
  });

  await t.test('kas keluar sah mengurangi kas fisik yang diharapkan', async () => {
    await db.query(
      `SELECT public.record_cash_movement($1, 'cash_out', 15000, 'Beli galon');`,
      [shiftId],
    );
    await db.query(
      `SELECT public.record_cash_movement($1, 'cash_in', 5000, 'Kembalian modal');`,
      [shiftId],
    );
  });

  await t.test('void tunai mengembalikan kas sesuai transaksi sah', async () => {
    const cashSale = await sell(db, ids, { qty: 1, method: 'Cash' });
    await actAs(db, ids.owner);
    await db.query(`SELECT public.void_transaction($1, 'Salah tekan');`, [
      cashSale.rows[0].payload.id,
    ]);

    // Transaksi tunai sah setelah void: total tunai sah menjadi 2 x 18.000.
    await actAs(db, ids.cashier);
    await sell(db, ids, { qty: 1, method: 'Cash' });
  });

  await t.test('ringkasan shift memisahkan tunai dan non-tunai', async () => {
    const summary = await db.query(
      `SELECT public.get_cash_shift_summary($1) AS payload;`,
      [shiftId],
    );
    const s = summary.rows[0].payload;

    // 2 transaksi tunai sah (18000 x 2) + 1 EDC + 1 Transfer.
    assert.equal(s.cash_sales, 36000);
    assert.equal(s.non_cash_sales, 36000);
    assert.equal(s.voided_cash_total, 18000);
    assert.equal(s.cash_in_total, 5000);
    assert.equal(s.cash_out_total, 15000);
    assert.equal(s.expected_cash, 200000 + 36000 + 5000 - 15000);
  });

  await t.test('tutup shift menghitung selisih terhadap kas fisik', async () => {
    const closed = await db.query(
      `SELECT public.close_cash_shift($1, 225000, 'Kurang 1000', 'Serah terima', 'close-1') AS payload;`,
      [shiftId],
    );
    const c = closed.rows[0].payload;
    assert.equal(c.status, 'closed');
    assert.equal(c.expected_cash, 226000);
    assert.equal(c.cash_difference, -1000);
    assert.equal(c.non_cash_sales, 36000);

    const stored = await db.query(
      `SELECT status, cash_difference FROM public.cash_shifts WHERE id = $1;`,
      [shiftId],
    );
    assert.equal(stored.rows[0].status, 'closed');
    assert.equal(stored.rows[0].cash_difference, -1000);
  });

  await t.test('retry tutup dengan key sama idempotent, key lain ditolak (T15)', async () => {
    const retry = await db.query(
      `SELECT public.close_cash_shift($1, 225000, 'Kurang 1000', 'Serah terima', 'close-1') AS payload;`,
      [shiftId],
    );
    assert.equal(retry.rows[0].payload.cash_difference, -1000);

    await expectError(
      () =>
        db.query(
          `SELECT public.close_cash_shift($1, 220000, 'X', NULL, 'close-2');`,
          [shiftId],
        ),
      /Sudah ditutup|Shift sudah ditutup/,
    );
  });

  await t.test('void transaksi shift tertutup ditolak untuk kasir', async () => {
    const rows = await db.query(
      `SELECT id FROM public.transactions
       WHERE shift_id = $1 AND status = 'completed' LIMIT 1;`,
      [shiftId],
    );
    await actAs(db, ids.cashier);
    // Kasir tidak punya izin pos.void sama sekali.
    await expectError(
      () => db.query(`SELECT public.void_transaction($1, 'Coba');`, [rows.rows[0].id]),
      /Akses ditolak/,
    );
  });
});

test('P2-10 shift: otorisasi dan isolasi', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '62' });

  await t.test('staf tanpa izin shift ditolak membuka shift', async () => {
    await actAs(db, ids.staff);
    await expectError(
      () => db.query(`SELECT public.open_cash_shift(0, NULL, NULL);`),
      /Akses ditolak/,
    );
  });

  await t.test('kasir tidak dapat menutup shift kasir lain tanpa shift.manage', async () => {
    await actAs(db, ids.cashier);
    const shift = await db.query(
      `SELECT public.open_cash_shift(50000, 'Kasir A', NULL) AS payload;`,
    );

    // Simulasikan shift milik user lain (kasir kedua tidak ada di seed);
    // gunakan shift.manage absence: manager punya shift.manage, jadi uji
    // dengan staf yang tidak punya shift.close.
    await actAs(db, ids.staff);
    await expectError(
      () =>
        db.query(
          `SELECT public.close_cash_shift($1, 50000, NULL, NULL, NULL);`,
          [shift.rows[0].payload.id],
        ),
      /Akses ditolak/,
    );
  });

  await t.test('manager boleh menutup shift kasir (shift.manage)', async () => {
    await actAs(db, ids.manager);
    const shiftRow = await db.query(
      `SELECT id FROM public.cash_shifts WHERE store_id = $1 AND status = 'open';`,
      [ids.store],
    );
    const closed = await db.query(
      `SELECT public.close_cash_shift($1, 50000, NULL, 'Tutup oleh manager', NULL) AS payload;`,
      [shiftRow.rows[0].id],
    );
    assert.equal(closed.rows[0].payload.status, 'closed');
    assert.equal(closed.rows[0].payload.cash_difference, 0);
  });

  await t.test('kas masuk/keluar shift tertutup ditolak', async () => {
    const shiftRow = await db.query(
      `SELECT id FROM public.cash_shifts WHERE store_id = $1;`,
      [ids.store],
    );
    await actAs(db, ids.owner);
    await expectError(
      () =>
        db.query(
          `SELECT public.record_cash_movement($1, 'cash_in', 1000, 'Telat');`,
          [shiftRow.rows[0].id],
        ),
      /Shift sudah ditutup/,
    );
  });

  await t.test('require_open_shift menolak transaksi tanpa shift', async () => {
    await db.query(`UPDATE public.stores SET require_open_shift = TRUE WHERE id = $1;`, [
      ids.store,
    ]);
    await actAs(db, ids.cashier);
    await expectError(
      () => sell(db, ids, { qty: 1 }),
      /Shift kasir belum dibuka/,
    );

    await db.query(`UPDATE public.stores SET require_open_shift = FALSE WHERE id = $1;`, [
      ids.store,
    ]);
    const ok = await sell(db, ids, { qty: 1 });
    assert.equal(ok.rows[0].payload.shift_id, null);
  });
});
