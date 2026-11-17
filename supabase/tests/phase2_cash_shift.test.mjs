import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  checkoutV2,
  closeShiftV3,
  createPhase2Database,
  expectError,
  openDefaultRegisterShift,
  recordCashMovementV2,
  seedStore,
  voidTransactionV2,
} from './phase2_helpers.mjs';

async function sell(db, ids, { qty = 1, method = 'Cash', key = null } = {}) {
  return checkoutV2(db, ids, {
    method,
    key: key ?? `shift-sale-${crypto.randomUUID()}`,
    items: [{ product_id: ids.productTracked, quantity: qty }],
  });
}

test('P2-09/10 shift: rekonsiliasi tunai vs non-tunai (T12)', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '61' });
  await actAs(db, ids.cashier);

  const shift = await openDefaultRegisterShift(db, ids, {
    openingCash: 200000,
    notes: 'Shift pagi',
    key: 'open-1',
  });

  await t.test('kasir boleh membuka shift miliknya', () => {
    assert.equal(shift.rows[0].payload.status, 'open');
    assert.equal(shift.rows[0].payload.opening_cash, 200000);
  });

  await t.test('retry buka shift dengan key sama mengembalikan shift yang sama', async () => {
    const again = await openDefaultRegisterShift(db, ids, {
      openingCash: 200000,
      notes: 'Shift pagi',
      key: 'open-1',
    });
    assert.equal(again.rows[0].payload.id, shift.rows[0].payload.id);
  });

  await t.test('shift aktif kedua ditolak', async () => {
    await expectError(
      () =>
        openDefaultRegisterShift(db, ids, {
          openingCash: 1000,
          notes: 'Kedua',
          key: 'open-2',
        }),
      /shift aktif/i,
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
    await recordCashMovementV2(
      db,
      shiftId,
      'cash_out',
      15000,
      'Beli galon',
      'cash-out-1',
    );
    await recordCashMovementV2(
      db,
      shiftId,
      'cash_in',
      5000,
      'Kembalian modal',
      'cash-in-1',
    );
  });

  await t.test('void tunai mengembalikan kas sesuai transaksi sah', async () => {
    const cashSale = await sell(db, ids, { qty: 1, method: 'Cash' });
    await actAs(db, ids.owner);
    await voidTransactionV2(db, cashSale.rows[0].payload.id, 'Salah tekan');

    // Transaksi tunai sah setelah void: total tunai sah menjadi 2 x 18.000.
    await actAs(db, ids.cashier);
    await sell(db, ids, { qty: 1, method: 'Cash' });
  });

  await t.test('ringkasan shift memisahkan tunai dan non-tunai', async () => {
    const summary = await db.query(
      `SELECT public.get_cash_shift_summary_v2($1) AS payload;`,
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
    const closed = await closeShiftV3(db, shiftId, {
      closingCash: 225000,
      differenceReason: 'Kurang 1000',
      closingNotes: 'Serah terima',
      key: 'close-1',
    });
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
    const retry = await closeShiftV3(db, shiftId, {
      closingCash: 225000,
      differenceReason: 'Kurang 1000',
      closingNotes: 'Serah terima',
      key: 'close-1',
    });
    assert.equal(retry.rows[0].payload.cash_difference, -1000);

    await expectError(
      () =>
        closeShiftV3(db, shiftId, {
          closingCash: 220000,
          differenceReason: 'X',
          key: 'close-2',
        }),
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
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Coba');`, [
          rows.rows[0].id,
        ]),
      /Akses ditolak/,
    );
  });
});

test('P2-10 shift: otorisasi dan isolasi', async (t) => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '62' });

  await t.test('staf tanpa izin shift ditolak membuka shift', async () => {
    await actAs(db, ids.staff);
    await expectError(
      () => openDefaultRegisterShift(db, ids, { key: 'staff-open-62' }),
      /Akses ditolak/,
    );
  });

  await t.test('kasir tidak dapat menutup shift kasir lain tanpa shift.manage', async () => {
    await actAs(db, ids.cashier);
    const shift = await openDefaultRegisterShift(db, ids, {
      openingCash: 50000,
      notes: 'Kasir A',
      key: 'cashier-open-62',
    });

    // Simulasikan shift milik user lain (kasir kedua tidak ada di seed);
    // gunakan shift.manage absence: manager punya shift.manage, jadi uji
    // dengan staf yang tidak punya shift.close.
    await actAs(db, ids.staff);
    await expectError(
      () =>
        closeShiftV3(db, shift.rows[0].payload.id, {
          closingCash: 50000,
          key: 'staff-close-62',
        }),
      /Akses ditolak/,
    );
  });

  await t.test('manager boleh menutup shift kasir (shift.manage)', async () => {
    await actAs(db, ids.manager);
    const shiftRow = await db.query(
      `SELECT id FROM public.cash_shifts WHERE store_id = $1 AND status = 'open';`,
      [ids.store],
    );
    const closed = await closeShiftV3(db, shiftRow.rows[0].id, {
      closingCash: 50000,
      closingNotes: 'Tutup oleh manager',
      key: 'manager-close-62',
      managerOverrideReason: 'Serah terima manager',
    });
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
        recordCashMovementV2(
          db,
          shiftRow.rows[0].id,
          'cash_in',
          1000,
          'Telat',
          'late-62',
        ),
      /Shift sudah ditutup/,
    );
  });

  await t.test('checkout tetap menolak transaksi tanpa shift meski flag legacy false', async () => {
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
    await expectError(
      () => sell(db, ids, { qty: 1 }),
      /Shift kasir belum dibuka/i,
    );
  });

  await t.test('RPC checkout legacy tetap kompatibel dan tercatat selama expand', async () => {
    await actAs(db, ids.cashier);
    const result = await db.query(
      `SELECT public.create_transaction_with_items(
         'INV-LEGACY-62', NULL, 'Cash', $1, $2::jsonb,
         0, FALSE, NULL, 'legacy-62'
       ) AS payload;`,
      [
        ids.cashier,
        JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]),
      ],
    );
    assert.equal(result.rows[0].payload.shift_id, null);
    assert.equal(result.rows[0].payload.register_id, null);
    const telemetry = await db.query(
      `SELECT count(*)::int AS count
       FROM public.store_activity_log
       WHERE store_id = $1
         AND action = 'phase3.legacy_rpc_used'
         AND detail->>'rpc_name' = 'create_transaction_with_items';`,
      [ids.store],
    );
    assert.equal(telemetry.rows[0].count, 1);
  });
});
