import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile, readdir } from 'node:fs/promises';

import { PGlite } from '@electric-sql/pglite';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const migrationsUrl = new URL('../migrations/', import.meta.url);
const baselineUrl = new URL('./fixtures/phase2_baseline.sql', import.meta.url);
const foundationName = '20261109000000_phase3_register_foundation.sql';
const rpcName = '20261109000100_phase3_register_rpc.sql';
const foundationUrl = new URL(`../migrations/${foundationName}`, import.meta.url);

async function createDatabaseBeforeRegisterFoundation() {
  const db = new PGlite();
  await db.exec(await readFile(baselineUrl, 'utf8'));
  const files = (await readdir(migrationsUrl))
    .filter(
      (file) =>
        /^\d{14}_(phase0|phase1b|phase2|phase3)_/.test(file) &&
        file.endsWith('.sql') &&
        file !== foundationName &&
        file !== rpcName,
    )
    .sort();
  for (const file of files) {
    await db.exec(await readFile(new URL(file, migrationsUrl), 'utf8'));
  }
  return db;
}

async function addRegister(db, storeId, actorId, code, name) {
  return (
    await db.query(
      `INSERT INTO public.registers (store_id, code, name, created_by)
       VALUES ($1, $2, $3, $4)
       RETURNING id, store_id, code, name;`,
      [storeId, code, name, actorId],
    )
  ).rows[0];
}

async function openShiftV2(db, registerId, openingCash, key, notes = null) {
  return (
    await db.query(
      `SELECT public.open_cash_shift_v2($1, $2, $3, $4) AS payload;`,
      [registerId, openingCash, notes, key],
    )
  ).rows[0].payload;
}

async function saleV2(
  db,
  ids,
  registerId,
  key,
  { productId = ids.productTracked, method = 'Cash', cashierId = ids.cashier } = {},
) {
  return (
    await db.query(
      `SELECT public.create_transaction_with_items_v2(
         $1, $2, NULL, $3, $4, $5::jsonb, 0, FALSE, NULL, $6
       ) AS payload;`,
      [
        registerId,
        `INV-${key}`,
        method,
        cashierId,
        JSON.stringify([{ product_id: productId, quantity: 1 }]),
        key,
      ],
    )
  ).rows[0].payload;
}

test('B1 register foundation: default register deterministik, code normalized, dan least privilege', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '71' });

  const defaults = await db.query(
    `SELECT id, store_id, code, name, is_active
     FROM public.registers WHERE store_id = $1;`,
    [ids.store],
  );
  assert.deepEqual(defaults.rows, [
    {
      id: ids.store,
      store_id: ids.store,
      code: 'REG-01',
      name: 'Kasir Utama',
      is_active: true,
    },
  ]);

  await db.query(
    `INSERT INTO public.registers (store_id, code, name, created_by)
     VALUES ($1, 'REG-02', 'Kasir Belakang', $2);`,
    [ids.store, ids.owner],
  );
  await expectError(
    () =>
      db.query(
        `INSERT INTO public.registers (store_id, code, name, created_by)
         VALUES ($1, ' reg-02 ', 'Duplikat', $2);`,
        [ids.store, ids.owner],
      ),
    /duplicate key|unique/i,
  );

  await db.exec(await readFile(foundationUrl, 'utf8'));
  const replay = await db.query(
    `SELECT count(*)::int AS count FROM public.registers WHERE store_id = $1;`,
    [ids.store],
  );
  assert.equal(replay.rows[0].count, 2);

  for (const role of ['anon', 'authenticated']) {
    for (const privilege of ['INSERT', 'UPDATE', 'DELETE']) {
      const result = await db.query(
        `SELECT has_table_privilege($1, 'public.registers', $2) AS allowed;`,
        [role, privilege],
      );
      assert.equal(result.rows[0].allowed, false, `${role} ${privilege}`);
    }
  }
  const authenticatedSelect = await db.query(
    `SELECT has_table_privilege('authenticated', 'public.registers', 'SELECT') AS allowed;`,
  );
  assert.equal(authenticatedSelect.rows[0].allowed, true);
});

test('B1 upgrade: shift existing dipertahankan dan transaksi tanpa bukti tetap unattributed', async () => {
  const db = await createDatabaseBeforeRegisterFoundation();
  const ids = await seedStore(db, { suffix: '72' });
  await actAs(db, ids.cashier);

  const unattributed = await db.query(
    `SELECT public.create_transaction_with_items(
       'INV-LEGACY-NULL', NULL, 'Cash', $1,
       $2::jsonb, 0, FALSE, NULL, 'legacy-null-72'
     ) AS payload;`,
    [ids.cashier, JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }])],
  );
  assert.equal(unattributed.rows[0].payload.shift_id, null);

  const shift = await db.query(
    `SELECT public.open_cash_shift(50000, 'Legacy open', 'legacy-open-72') AS payload;`,
  );
  const attributed = await db.query(
    `SELECT public.create_transaction_with_items(
       'INV-LEGACY-SHIFT', NULL, 'Cash', $1,
       $2::jsonb, 0, FALSE, NULL, 'legacy-shift-72'
     ) AS payload;`,
    [ids.cashier, JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }])],
  );

  await db.exec(await readFile(foundationUrl, 'utf8'));

  const upgradedShift = await db.query(
    `SELECT status, register_id FROM public.cash_shifts WHERE id = $1;`,
    [shift.rows[0].payload.id],
  );
  assert.deepEqual(upgradedShift.rows[0], {
    status: 'open',
    register_id: ids.store,
  });

  const transactions = await db.query(
    `SELECT id, shift_id, register_id
     FROM public.transactions
     WHERE id IN ($1, $2)
     ORDER BY invoice_number;`,
    [unattributed.rows[0].payload.id, attributed.rows[0].payload.id],
  );
  const legacyNull = transactions.rows.find(
    (row) => row.id === unattributed.rows[0].payload.id,
  );
  const legacyShift = transactions.rows.find(
    (row) => row.id === attributed.rows[0].payload.id,
  );
  assert.equal(legacyNull.shift_id, null);
  assert.equal(legacyNull.register_id, null);
  assert.equal(legacyShift.shift_id, shift.rows[0].payload.id);
  assert.equal(legacyShift.register_id, ids.store);
});

test('B2 shift v2: dua register independen, satu shift per kasir, dan scope tenant', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '73' });
  const other = await seedStore(db, { suffix: '74' });
  const registerB = await addRegister(
    db,
    ids.store,
    ids.owner,
    'REG-02',
    'Kasir Belakang',
  );

  await actAs(db, ids.cashier);
  const shiftA = await openShiftV2(db, ids.store, 100000, 'open-a-73');
  assert.equal(shiftA.register_id, ids.store);

  const replay = await openShiftV2(db, ids.store, 100000, 'open-a-73');
  assert.equal(replay.id, shiftA.id);
  await expectError(
    () => openShiftV2(db, ids.store, 110000, 'open-a-73'),
    /CONFLICT.*payload/i,
  );
  await expectError(
    () => openShiftV2(db, registerB.id, 50000, 'open-b-cashier-73'),
    /kasir.*shift aktif/i,
  );
  await expectError(
    () => openShiftV2(db, other.store, 50000, 'cross-tenant-73'),
    /register.*cabang|akses/i,
  );

  await actAs(db, ids.manager);
  const shiftB = await openShiftV2(db, registerB.id, 50000, 'open-b-73');
  assert.equal(shiftB.register_id, registerB.id);

  const openRows = await db.query(
    `SELECT register_id, opened_by FROM public.cash_shifts
     WHERE store_id = $1 AND status = 'open' ORDER BY register_id;`,
    [ids.store],
  );
  assert.equal(openRows.rows.length, 2);
  assert.deepEqual(
    new Set(openRows.rows.map((row) => row.opened_by)),
    new Set([ids.cashier, ids.manager]),
  );

  await actAs(db, ids.owner);
  await expectError(
    () =>
      db.query(
        `SELECT public.set_register_active($1, FALSE, 'Perawatan');`,
        [registerB.id],
      ),
    /shift.*aktif/i,
  );
});

test('B2 checkout v2: mandatory shift, actor guard, payload replay, dan legacy fail-closed', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '75' });
  const registerB = await addRegister(db, ids.store, ids.owner, 'REG-02', 'Kasir B');
  await actAs(db, ids.cashier);

  await expectError(
    () => saleV2(db, ids, registerB.id, 'no-shift-75'),
    /shift.*belum dibuka/i,
  );

  const shift = await openShiftV2(db, ids.store, 100000, 'open-75');
  const first = await saleV2(db, ids, ids.store, 'sale-75');
  assert.equal(first.register_id, ids.store);
  assert.equal(first.shift_id, shift.id);

  const replay = await saleV2(db, ids, ids.store, 'sale-75');
  assert.equal(replay.id, first.id);
  await expectError(
    () =>
      saleV2(db, ids, ids.store, 'sale-75', {
        productId: ids.productTracked2,
      }),
    /CONFLICT.*payload/i,
  );
  await expectError(
    () =>
      saleV2(db, ids, ids.store, 'wrong-cashier-75', {
        cashierId: ids.manager,
      }),
    /cashier_id.*tidak sesuai/i,
  );

  await db.query(
    `SELECT public.close_cash_shift_v2($1, 118000, NULL, NULL, $2, NULL);`,
    [shift.id, 'close-75'],
  );
  const replayAfterClose = await saleV2(db, ids, ids.store, 'sale-75');
  assert.equal(replayAfterClose.id, first.id);
  await expectError(
    () => saleV2(db, ids, ids.store, 'after-close-75'),
    /shift.*belum dibuka/i,
  );

  await expectError(
    () =>
      db.query(
        `SELECT public.create_transaction_with_items(
           'INV-LEGACY-BLOCKED', NULL, 'Cash', $1, $2::jsonb,
           0, FALSE, NULL, 'legacy-blocked-75'
         );`,
        [
          ids.cashier,
          JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]),
        ],
      ),
    /upgrade.*register/i,
  );
});

test('B2 saved-order checkout v2 memakai mandatory register dan shift yang sama', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '76' });
  await actAs(db, ids.cashier);
  await openShiftV2(db, ids.store, 0, 'open-76');
  const items = JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]);
  const held = (
    await db.query(
      `SELECT public.save_held_order($1, $2::jsonb, 18000, NULL, NULL, 'device-76') AS payload;`,
      ['Meja 76', items],
    )
  ).rows[0].payload;

  const checkout = async (key) =>
    (
      await db.query(
        `SELECT public.convert_held_order_to_sale_v2(
           $1, $2, $3, NULL, 'Cash', $4, $5::jsonb,
           0, FALSE, NULL, $6
         ) AS payload;`,
        [ids.store, held.id, `INV-${key}`, ids.cashier, items, key],
      )
    ).rows[0].payload;

  const first = await checkout('held-76');
  const replay = await checkout('held-76');
  assert.equal(replay.id, first.id);
  assert.equal(first.register_id, ids.store);
});

test('B3 reconciliation: kas per register terisolasi, movement idempotent, forced close teraudit', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '77' });
  const registerB = await addRegister(db, ids.store, ids.owner, 'REG-02', 'Kasir B');
  const productA = '27000000-0000-0000-0000-000000000077';
  const productB = '28000000-0000-0000-0000-000000000077';
  await db.query(
    `INSERT INTO public.products
       (id, name, category, price, store_id, track_stock, is_service)
     VALUES
       ($1, 'Produk A', 'Test', 20000, $3, FALSE, FALSE),
       ($2, 'Produk B', 'Test', 30000, $3, FALSE, FALSE);`,
    [productA, productB, ids.store],
  );

  await actAs(db, ids.cashier);
  const shiftA = await openShiftV2(db, ids.store, 100000, 'open-a-77');
  const cashSaleA = await saleV2(db, ids, ids.store, 'cash-a-77', {
    productId: productA,
  });
  await saleV2(db, ids, ids.store, 'edc-a-77', {
    productId: productA,
    method: 'EDC',
  });
  const movement = async (type, amount, reason, key) =>
    (
      await db.query(
        `SELECT public.record_cash_movement_v2($1, $2, $3, $4, $5) AS payload;`,
        [shiftA.id, type, amount, reason, key],
      )
    ).rows[0].payload;
  const cashIn = await movement('cash_in', 5000, 'Tambahan modal', 'in-77');
  assert.equal((await movement('cash_in', 5000, 'Tambahan modal', 'in-77')).id, cashIn.id);
  await expectError(
    () => movement('cash_in', 6000, 'Tambahan modal', 'in-77'),
    /CONFLICT.*payload/i,
  );
  await movement('cash_out', 2000, 'Belanja kecil', 'out-77');

  await actAs(db, ids.manager);
  const shiftB = await openShiftV2(db, registerB.id, 50000, 'open-b-77');
  await saleV2(db, ids, registerB.id, 'cash-b-77', {
    productId: productB,
    cashierId: ids.manager,
  });

  const summaryA = (
    await db.query(`SELECT public.get_cash_shift_summary_v2($1) AS payload;`, [
      shiftA.id,
    ])
  ).rows[0].payload;
  const summaryB = (
    await db.query(`SELECT public.get_cash_shift_summary_v2($1) AS payload;`, [
      shiftB.id,
    ])
  ).rows[0].payload;
  assert.equal(summaryA.cash_sales, 20000);
  assert.equal(summaryA.non_cash_sales, 20000);
  assert.equal(summaryA.expected_cash, 123000);
  assert.equal(summaryB.cash_sales, 30000);
  assert.equal(summaryB.expected_cash, 80000);

  await expectError(
    () =>
      db.query(
        `SELECT public.close_cash_shift_v2($1, 123000, NULL, NULL, $2, NULL);`,
        [shiftA.id, 'forced-close-77'],
      ),
    /alasan.*override|forced close/i,
  );
  await db.query(
    `SELECT public.close_cash_shift_v2($1, 123000, NULL, 'Dihitung manager', $2, $3);`,
    [shiftA.id, 'forced-close-77', 'Kasir berhalangan'],
  );

  const audit = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE target_id = $1 AND action = 'shift.closed'
     ORDER BY created_at DESC LIMIT 1;`,
    [shiftA.id],
  );
  assert.equal(audit.rows[0].detail.manager_override_reason, 'Kasir berhalangan');

  await actAs(db, ids.owner);
  await db.query(`SELECT public.void_transaction($1, 'Refund setelah tutup');`, [
    cashSaleA.id,
  ]);
  const closedSummary = (
    await db.query(`SELECT public.get_cash_shift_summary_v2($1) AS payload;`, [
      shiftA.id,
    ])
  ).rows[0].payload;
  assert.equal(closedSummary.cash_sales, 20000);
  assert.equal(closedSummary.expected_cash, 123000);
  const movementCount = await db.query(
    `SELECT count(*)::int AS count FROM public.cash_shift_movements
     WHERE shift_id = $1;`,
    [shiftA.id],
  );
  assert.equal(movementCount.rows[0].count, 2, 'void tidak membuat cash_out fiktif');
});
