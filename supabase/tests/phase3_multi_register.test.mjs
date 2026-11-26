import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile, readdir } from 'node:fs/promises';

import { PGlite } from '@electric-sql/pglite';

import {
  actAs,
  closeShiftV3,
  createPhase2Database,
  expectError,
  seedStore,
  voidTransactionV2,
} from './phase2_helpers.mjs';

const migrationsUrl = new URL('../migrations/', import.meta.url);
const baselineUrl = new URL('./fixtures/phase2_baseline.sql', import.meta.url);
const enforceName = '20261112000100_phase3_register_enforce.sql';
const enforceUrl = new URL(`../migrations/${enforceName}`, import.meta.url);
const foundationName = '20261109000000_phase3_register_foundation.sql';
const expandName = '20261109000100_phase3_register_expand.sql';
const foundationUrl = new URL(`../migrations/${foundationName}`, import.meta.url);

async function seedLegacyTransactionReceipt(db, ids, key, suffix) {
  const transaction = (
    await db.query(
      `INSERT INTO public.transactions (
         invoice_number, subtotal, discount_amount, tax_amount, total_amount,
         payment_method, cashier_id, store_id, status
       ) VALUES ($1, 5000, 0, 0, 5000, 'Cash', $2, $3, 'completed')
       RETURNING *;`,
      [`INV-LEGACY-COLLISION-${suffix}`, ids.cashier, ids.store],
    )
  ).rows[0];

  const response = {
    ...transaction,
    transaction_items: [],
  };
  await db.query(
    `INSERT INTO public.rpc_idempotency (
       store_id, scope, idempotency_key, response
     ) VALUES ($1, 'create_transaction', $2, $3::jsonb);`,
    [ids.store, key, JSON.stringify(response)],
  );
  return transaction;
}

async function createDatabaseBeforeRegisterFoundation() {
  const db = new PGlite();
  await db.exec(await readFile(baselineUrl, 'utf8'));
  // Simulasikan database historis SEBELUM Phase 3 register foundation:
  // hanya migration yang versinya lebih lama dari foundation yang dijalankan.
  // Migration setelahnya (expand, enforce, ledger, laporan) memang belum ada
  // pada snapshot itu dan tidak boleh ikut, karena kolom register_id/shift_id
  // belum terbentuk.
  const files = (await readdir(migrationsUrl))
    .filter(
      (file) =>
        /^\d{14}_(phase0|phase1b|phase2|phase3)_/.test(file) &&
        file.endsWith('.sql') &&
        file < foundationName,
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
  {
    productId = ids.productTracked,
    method = 'Cash',
    cashierId = ids.cashier,
    invoice = `INV-${key}`,
  } = {},
) {
  return (
    await db.query(
      `SELECT public.create_transaction_with_items_v2(
         $1, $2, NULL, $3, $4, $5::jsonb, 0, FALSE, NULL, $6
       ) AS payload;`,
      [
        registerId,
        invoice,
        method,
        cashierId,
        JSON.stringify([{ product_id: productId, quantity: 1 }]),
        key,
      ],
    )
  ).rows[0].payload;
}

async function legacySale(db, ids, key, invoice, items = null) {
  const payloadItems =
    items ?? JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]);
  return (
    await db.query(
      `SELECT public.create_transaction_with_items(
         $1, NULL, 'Cash', $2, $3::jsonb, 0, FALSE, NULL, $4
       ) AS payload;`,
      [invoice, ids.cashier, payloadItems, key],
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

test('F-02 preflight menolak data shift melanggar dengan diagnosis dan tanpa auto-remediasi', async () => {
  const db = await createDatabaseBeforeRegisterFoundation();
  const storeA = await seedStore(db, { suffix: '92' });
  const storeB = await seedStore(db, { suffix: '93' });
  await db.exec('DROP INDEX IF EXISTS public.idx_cash_shifts_one_open_per_store;');
  await db.query(
    `INSERT INTO public.cash_shifts (
       store_id, shift_number, status, opening_cash, opened_by
     ) VALUES
       ($1, 'DRIFT-92-A', 'open', 0, $2),
       ($1, 'DRIFT-92-B', 'open', 0, $3),
       ($4, 'DRIFT-92-C', 'open', 0, $2);`,
    [storeA.store, storeA.cashier, storeA.manager, storeB.store],
  );

  const foundationSql = await readFile(foundationUrl, 'utf8');
  const error = await expectError(
    () => db.exec(foundationSql),
    /PREFLIGHT Phase 3 gagal/,
  );
  assert.match(error.message, /dua atau lebih shift open pada register yang sama/);
  assert.match(error.message, /satu kasir memegang lebih dari satu shift open/);

  const untouched = await db.query(
    `SELECT count(*)::int AS open,
            count(*) FILTER (WHERE closing_cash IS NOT NULL)::int AS auto_closed
     FROM public.cash_shifts WHERE status = 'open';`,
  );
  assert.deepEqual(untouched.rows[0], { open: 3, auto_closed: 0 });

  await db.query(
    `DELETE FROM public.cash_shifts
     WHERE shift_number IN ('DRIFT-92-B', 'DRIFT-92-C');`,
  );
  await db.exec(foundationSql);
  const backfilled = await db.query(
    `SELECT register_id FROM public.cash_shifts WHERE shift_number = 'DRIFT-92-A';`,
  );
  assert.equal(backfilled.rows[0].register_id, storeA.store);
});

test('REG-01 upgrade mempertahankan shift dan tidak mengarang atribusi transaksi historis', async () => {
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

test('B2 shift v2: satu kasir dapat membuka dua register independen; cabang tetap terisolasi', async () => {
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
    () => openShiftV2(db, other.store, 50000, 'cross-tenant-73'),
    /register.*cabang|akses/i,
  );

  const shiftB = await openShiftV2(db, registerB.id, 50000, 'open-b-73');
  assert.equal(shiftB.register_id, registerB.id);

  const openRows = await db.query(
    `SELECT register_id, opened_by FROM public.cash_shifts
     WHERE store_id = $1 AND status = 'open' ORDER BY register_id;`,
    [ids.store],
  );
  assert.equal(openRows.rows.length, 2);
  assert.deepEqual(
    openRows.rows.map((row) => row.opened_by),
    [ids.cashier, ids.cashier],
  );

  await actAs(db, ids.owner);
  await expectError(
    () =>
      db.query(
        `SELECT public.set_register_active($1, FALSE, 'Perawatan');`,
        [registerB.id],
      ),
    /Tutup kasir di laci ini sebelum menonaktifkannya\./,
  );
});

test('B2 checkout v2: mandatory shift, actor guard, dan payload replay', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '75' });
  const registerB = await addRegister(db, ids.store, ids.owner, 'REG-02', 'Kasir B');
  await actAs(db, ids.cashier);

  await expectError(
    () => saleV2(db, ids, registerB.id, 'no-shift-75'),
    /Buka kasir dulu di laci ini/i,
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

  await closeShiftV3(db, shift.id, {
    closingCash: 118000,
    key: 'close-75',
  });
  const replayAfterClose = await saleV2(db, ids, ids.store, 'sale-75');
  assert.equal(replayAfterClose.id, first.id);
  await expectError(
    () => saleV2(db, ids, ids.store, 'after-close-75'),
    /Buka kasir dulu di laci ini/i,
  );

});

test('P0-01 checkout v2 tidak mengadopsi receipt legacy dengan key phase3 yang bertabrakan', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '78' });
  const key = 'collision-78';
  const legacy = await seedLegacyTransactionReceipt(
    db,
    ids,
    `phase3:${key}`,
    '78',
  );
  await actAs(db, ids.cashier);

  await assert.rejects(
    () => saleV2(db, ids, ids.store, key, { productId: ids.productTracked2 }),
    /Buka kasir dulu di laci ini/i,
  );

  const state = (
    await db.query(
      `SELECT
         (SELECT count(*)::int FROM public.transactions WHERE store_id = $1) AS transactions,
         (SELECT count(*)::int FROM public.rpc_idempotency
          WHERE store_id = $1 AND scope = 'create_transaction_v2'
            AND idempotency_key = $2) AS v2_receipts,
         (SELECT register_id FROM public.transactions WHERE id = $3) AS legacy_register;`,
      [ids.store, key, legacy.id],
    )
  ).rows[0];
  assert.deepEqual(state, {
    transactions: 1,
    v2_receipts: 0,
    legacy_register: null,
  });
});

test('P0-02 saved order tidak dikonversi memakai receipt transaksi legacy', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '79' });
  await actAs(db, ids.cashier);
  const items = JSON.stringify([{ product_id: ids.productTracked2, quantity: 1 }]);
  const held = (
    await db.query(
      `SELECT public.save_held_order(
         'Collision 79', $1::jsonb, 7000, NULL, NULL, 'device-79'
       ) AS payload;`,
      [items],
    )
  ).rows[0].payload;
  const key = 'held-collision-79';
  const scopedKey = `held:${held.id}:${key}`;
  const legacy = await seedLegacyTransactionReceipt(
    db,
    ids,
    `phase3:${scopedKey}`,
    '79',
  );

  await assert.rejects(
    () =>
      db.query(
        `SELECT public.convert_held_order_to_sale_v2(
           $1, $2, 'INV-HELD-COLLISION-79', NULL, 'Cash', $3,
           $4::jsonb, 0, FALSE, NULL, $5
         );`,
        [ids.store, held.id, ids.cashier, items, key],
      ),
    /Buka kasir dulu di laci ini/i,
  );

  const state = (
    await db.query(
      `SELECT so.status, so.completed_transaction_id,
              (SELECT count(*)::int FROM public.rpc_idempotency
               WHERE store_id = $2 AND scope = 'create_transaction_v2'
                 AND idempotency_key = $3) AS v2_receipts
       FROM public.saved_orders so
       WHERE so.id = $1;`,
      [held.id, ids.store, scopedKey],
    )
  ).rows[0];
  assert.equal(state.status, 'held');
  assert.equal(state.completed_transaction_id, null);
  assert.equal(state.v2_receipts, 0);
  assert.notEqual(state.completed_transaction_id, legacy.id);
});

test('SEC-01 internal checkout tidak executable oleh API roles termasuk service_role', async () => {
  const { db } = await createPhase2Database({
    beforeMigrations: async (database) => {
      await database.exec(`
        ALTER DEFAULT PRIVILEGES IN SCHEMA public
          GRANT EXECUTE ON FUNCTIONS TO anon, authenticated, service_role;
      `);
    },
  });
  const functions = await db.query(
    `SELECT p.oid,
            EXISTS (
              SELECT 1
              FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
              WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
            ) AS public_execute,
            has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_execute,
            has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute,
            has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_execute,
            p.prosecdef AS security_definer,
            p.proconfig
     FROM pg_proc p
     JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname = 'create_transaction_with_items_internal';`,
  );
  assert.ok(functions.rows.length > 0, 'fungsi internal wajib ada');
  for (const fn of functions.rows) {
    assert.equal(fn.public_execute, false);
    assert.equal(fn.anon_execute, false);
    assert.equal(fn.authenticated_execute, false);
    assert.equal(fn.service_execute, false);
    assert.equal(fn.security_definer, true);
    assert.ok(fn.proconfig?.includes('search_path=pg_catalog, public'));
  }
});

test('SEC-02 authenticated tidak dapat memanggil legacy shift resolver lintas tenant', async () => {
  const { db } = await createPhase2Database({
    beforeMigrations: async (database) => {
      await database.exec(`
        ALTER DEFAULT PRIVILEGES IN SCHEMA public
          GRANT EXECUTE ON FUNCTIONS TO anon, authenticated, service_role;
      `);
    },
  });
  const tenantA = await seedStore(db, { suffix: '87' });
  const tenantB = await seedStore(db, { suffix: '88' });
  await actAs(db, tenantB.cashier);
  await openShiftV2(db, tenantB.store, 0, 'tenant-b-open-88');
  await actAs(db, tenantA.cashier);

  const acl = (
    await db.query(
      `SELECT
         EXISTS (
           SELECT 1
           FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
           WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
         ) AS public_execute,
         has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_execute,
         has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_execute,
         has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_execute
       FROM pg_proc p
       JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname = 'public' AND p.proname = 'resolve_active_shift';`,
    )
  ).rows[0];
  assert.deepEqual(acl, {
    public_execute: false,
    anon_execute: false,
    authenticated_execute: false,
    service_execute: false,
  });

  await db.exec('SET ROLE authenticated;');
  try {
    await expectError(
      () => db.query(`SELECT public.resolve_active_shift($1);`, [tenantB.store]),
      /permission denied.*resolve_active_shift/i,
    );
  } finally {
    await db.exec('RESET ROLE;');
  }
});

test('CUT-01 expand mempertahankan legacy checkout dengan telemetry sebelum enforce', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '80' });
  await actAs(db, ids.cashier);
  const shift = (
    await db.query(
      `SELECT public.open_cash_shift(10000, 'Legacy expand', 'legacy-open-80') AS payload;`,
    )
  ).rows[0].payload;
  const sale = (
    await db.query(
      `SELECT public.create_transaction_with_items(
         'INV-LEGACY-EXPAND-80', NULL, 'Cash', $1, $2::jsonb,
         0, FALSE, NULL, 'legacy-sale-80'
       ) AS payload;`,
      [ids.cashier, JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }])],
    )
  ).rows[0].payload;
  assert.equal(sale.shift_id, shift.id);
  assert.equal(sale.register_id, ids.store);

  const telemetry = await db.query(
    `SELECT action, detail->>'rpc_name' AS rpc_name
     FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'phase3.legacy_rpc_used'
     ORDER BY created_at;`,
    [ids.store],
  );
  assert.deepEqual(
    telemetry.rows.map((row) => row.rpc_name),
    ['open_cash_shift', 'create_transaction_with_items'],
  );
});

test('F-03 telemetry mencatat pemakaian v2 harian tanpa menyimpulkan klien legacy sudah upgrade', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '94' });
  await actAs(db, ids.cashier);
  await openShiftV2(db, ids.store, 0, 'v2-open-94');
  await saleV2(db, ids, ids.store, 'v2-sale-94');
  await saleV2(db, ids, ids.store, 'v2-sale-94b');

  const v2 = await db.query(
    `SELECT detail->>'rpc_name' AS rpc_name
     FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'phase3.v2_rpc_used'
     ORDER BY rpc_name;`,
    [ids.store],
  );
  assert.deepEqual(
    v2.rows.map((row) => row.rpc_name),
    ['create_transaction_with_items_v2', 'open_cash_shift_v2'],
  );

  const legacyIds = await seedStore(db, { suffix: '95' });
  await actAs(db, legacyIds.cashier);
  await db.query(`SELECT public.open_cash_shift(0, NULL, 'legacy-open-95');`);
  const legacyOnly = await db.query(
    `SELECT count(*)::int AS count FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'phase3.v2_rpc_used';`,
    [legacyIds.store],
  );
  assert.equal(legacyOnly.rows[0].count, 0);
});

test('P1-01 retry sale legacy ke v2 dengan identity sama tidak menggandakan financial writes', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '89' });
  await actAs(db, ids.cashier);
  await db.query(`SELECT public.open_cash_shift(0, NULL, 'legacy-open-89');`);
  const key = 'cross-version-sale-89';
  const invoice = 'INV-CROSS-VERSION-89';
  const first = await legacySale(db, ids, key, invoice);
  const retry = await saleV2(db, ids, ids.store, key, {
    productId: ids.productTracked,
    invoice,
  });

  assert.equal(retry.id, first.id);
  const state = (
    await db.query(
      `SELECT
         (SELECT count(*)::int FROM public.transactions WHERE store_id = $1) AS transactions,
         (SELECT count(*)::int FROM public.transaction_items WHERE transaction_id = $2) AS items,
         (SELECT count(*)::int FROM public.stock_movements
          WHERE store_id = $1 AND source_type = 'transaction') AS stock_movements,
         (SELECT count(*)::int FROM public.rpc_idempotency
          WHERE store_id = $1 AND scope = 'create_transaction'
            AND idempotency_key = $3) AS legacy_receipts,
         (SELECT count(*)::int FROM public.rpc_idempotency
          WHERE store_id = $1 AND scope = 'create_transaction_v2'
            AND idempotency_key = $3) AS v2_receipts;`,
      [ids.store, first.id, key],
    )
  ).rows[0];
  assert.deepEqual(state, {
    transactions: 1,
    items: 1,
    stock_movements: 1,
    legacy_receipts: 1,
    v2_receipts: 0,
  });
});

test('P1-02 retry lintas versi dengan invoice regenerasi ditolak tanpa financial write kedua', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '90' });
  await actAs(db, ids.cashier);
  await db.query(`SELECT public.open_cash_shift(0, NULL, 'legacy-open-90');`);
  const key = 'cross-version-sale-90';
  const first = await legacySale(db, ids, key, 'INV-CROSS-VERSION-90');

  await expectError(
    () =>
      db.query(
        `SELECT public.create_transaction_with_items_v2(
           $1, 'INV-REGENERATED-90', NULL, 'Cash', $2, $3::jsonb,
           0, FALSE, NULL, $4
         );`,
        [
          ids.store,
          ids.cashier,
          JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]),
          key,
        ],
      ),
    /CONFLICT.*(payload|rekonsiliasi)/i,
  );
  const state = (
    await db.query(
      `SELECT
         (SELECT count(*)::int FROM public.transactions WHERE store_id = $1) AS transactions,
         (SELECT count(*)::int FROM public.stock_movements
          WHERE store_id = $1 AND source_type = 'transaction') AS stock_movements,
         (SELECT count(*)::int FROM public.transaction_items WHERE transaction_id = $2) AS items;`,
      [ids.store, first.id],
    )
  ).rows[0];
  assert.deepEqual(state, { transactions: 1, stock_movements: 1, items: 1 });
});

test('P1-03 retry Saved Order legacy ke v2 mempertahankan satu conversion dan satu sale', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '91' });
  await actAs(db, ids.cashier);
  await db.query(`SELECT public.open_cash_shift(0, NULL, 'legacy-open-91');`);
  const items = JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]);
  const held = (
    await db.query(
      `SELECT public.save_held_order(
         'Cross version 91', $1::jsonb, 18000, NULL, NULL, 'device-91'
       ) AS payload;`,
      [items],
    )
  ).rows[0].payload;
  const first = (
    await db.query(
      `SELECT public.convert_held_order_to_sale(
         $1, 'INV-HELD-CROSS-91', NULL, 'Cash', $2, $3::jsonb,
         0, FALSE, NULL, 'held-cross-91'
       ) AS payload;`,
      [held.id, ids.cashier, items],
    )
  ).rows[0].payload;
  const retry = (
    await db.query(
      `SELECT public.convert_held_order_to_sale_v2(
         $1, $2, 'INV-HELD-CROSS-91', NULL, 'Cash', $3, $4::jsonb,
         0, FALSE, NULL, 'held-cross-91'
       ) AS payload;`,
      [ids.store, held.id, ids.cashier, items],
    )
  ).rows[0].payload;

  assert.equal(retry.id, first.id);
  const state = (
    await db.query(
      `SELECT so.status, so.completed_transaction_id, so.version,
              (SELECT count(*)::int FROM public.transactions WHERE store_id = $2) AS transactions,
              (SELECT count(*)::int FROM public.stock_movements
               WHERE store_id = $2 AND source_type = 'transaction') AS stock_movements
       FROM public.saved_orders so WHERE so.id = $1;`,
      [held.id, ids.store],
    )
  ).rows[0];
  assert.equal(state.status, 'converted');
  assert.equal(state.completed_transaction_id, first.id);
  assert.equal(state.transactions, 1);
  assert.equal(state.stock_movements, 1);
});

test('CUT-01 legacy shift selama expand terisolasi ke default register', async () => {
  const { db } = await createPhase2Database({ expandOnly: true });
  const ids = await seedStore(db, { suffix: '86' });
  const registerB = await addRegister(db, ids.store, ids.owner, 'REG-02', 'Kasir B');

  await actAs(db, ids.manager);
  const shiftB = await openShiftV2(db, registerB.id, 30000, 'v2-open-b-86');
  await actAs(db, ids.cashier);
  const beforeLegacyOpen = (
    await db.query(`SELECT public.get_active_cash_shift() AS payload;`)
  ).rows[0].payload;
  assert.equal(beforeLegacyOpen, null);

  const legacyShift = (
    await db.query(
      `SELECT public.open_cash_shift(10000, 'Legacy default', 'legacy-open-86') AS payload;`,
    )
  ).rows[0].payload;
  assert.equal(legacyShift.register_id, ids.store);

  const open = await db.query(
    `SELECT id, register_id FROM public.cash_shifts
     WHERE store_id = $1 AND status = 'open' ORDER BY register_id;`,
    [ids.store],
  );
  assert.equal(open.rows.length, 2);
  assert.deepEqual(
    new Set(open.rows.map((row) => row.id)),
    new Set([shiftB.id, legacyShift.id]),
  );
});

test('CUT-01 enforce memblokir legacy mutator, idempoten, dan mempertahankan jalur v2', async () => {
  // Enforce sudah menjadi migration aktif terakhir, jadi database default
  // berada pada state final. Menjalankan ulang file migration membuktikan
  // migration tetap idempoten pada database yang sudah ter-enforce.
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '81' });
  await actAs(db, ids.cashier);
  await db.exec(await readFile(enforceUrl, 'utf8'));

  const items = JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]);
  const legacyCalls = [
    () => db.query(`SELECT public.open_cash_shift(0, NULL, 'legacy-open-81');`),
    () =>
      db.query(
        `SELECT public.create_transaction_with_items(
           'INV-LEGACY-81', NULL, 'Cash', $1, $2::jsonb,
           0, FALSE, NULL, 'legacy-sale-81'
         );`,
        [ids.cashier, items],
      ),
    () =>
      db.query(
        `SELECT public.convert_held_order_to_sale(
           $1, 'INV-LEGACY-HELD-81', NULL, 'Cash', $2, $3::jsonb,
           0, FALSE, NULL, 'legacy-held-81'
         );`,
        ['81000000-0000-0000-0000-000000000081', ids.cashier, items],
      ),
  ];
  for (const call of legacyCalls) {
    await expectError(call, /upgrade.*register/i);
  }

  const shift = await openShiftV2(db, ids.store, 20000, 'v2-open-81');
  await expectError(
    () => db.query(`SELECT public.record_cash_movement($1, 'cash_in', 1, 'legacy');`, [shift.id]),
    /upgrade.*register|upgrade.*idempotency/i,
  );
  await expectError(
    () => db.query(`SELECT public.close_cash_shift($1, 20000, NULL, NULL, 'legacy-close-81');`, [shift.id]),
    /upgrade.*register/i,
  );

  const sale = await saleV2(db, ids, ids.store, 'v2-sale-81');
  assert.equal(sale.shift_id, shift.id);
  assert.equal(sale.register_id, ids.store);

  await expectError(
    () =>
      db.query(
        `INSERT INTO public.transactions (
           invoice_number, subtotal, discount_amount, tax_amount, total_amount,
           payment_method, cashier_id, store_id, status
         ) VALUES ('INV-BYPASS-81', 1, 0, 0, 1, 'Cash', $1, $2, 'completed');`,
        [ids.cashier, ids.store],
      ),
    /register.*shift|shift.*register|wajib/i,
  );

  const state = (
    await db.query(
      `SELECT s.require_open_shift,
              EXISTS (
                SELECT 1 FROM pg_trigger
                WHERE tgname IN (
                  'trg_assign_default_register_to_legacy_shift',
                  'trg_assign_register_from_legacy_shift'
                ) AND NOT tgisinternal
              ) AS compatibility_trigger_exists
       FROM public.stores s WHERE s.id = $1;`,
      [ids.store],
    )
  ).rows[0];
  assert.equal(state.require_open_shift, true);
  assert.equal(state.compatibility_trigger_exists, false);
});

test('P0-03 dan FIN-01 replay setelah shift tutup tidak menggandakan financial writes', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '82' });
  await actAs(db, ids.cashier);
  const shift = await openShiftV2(db, ids.store, 10000, 'open-82');
  const first = await saleV2(db, ids, ids.store, 'sale-82');

  const counts = async () =>
    (
      await db.query(
        `SELECT
           (SELECT count(*)::int FROM public.transactions WHERE store_id = $1) AS transactions,
           (SELECT count(*)::int FROM public.transaction_items WHERE transaction_id = $2) AS items,
           (SELECT count(*)::int FROM public.stock_movements
            WHERE source_type = 'transaction' AND source_id = $2) AS stock_movements,
           (SELECT count(*)::int FROM public.cash_shift_movements WHERE shift_id = $3) AS cash_movements,
           (SELECT count(*)::int FROM public.rpc_idempotency
            WHERE store_id = $1 AND scope = 'create_transaction_v2'
              AND idempotency_key = 'sale-82') AS receipts;`,
        [ids.store, first.id, shift.id],
      )
    ).rows[0];

  const beforeClose = await counts();
  await closeShiftV3(db, shift.id, { closingCash: 28000, key: 'close-82' });
  const replay = await saleV2(db, ids, ids.store, 'sale-82');
  assert.equal(replay.id, first.id);
  assert.deepEqual(await counts(), beforeClose);
  assert.deepEqual(beforeClose, {
    transactions: 1,
    items: 1,
    stock_movements: 1,
    cash_movements: 0,
    receipts: 1,
  });
});

test('P0-04 key sama dengan payload berbeda conflict tanpa transaksi kedua', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '83' });
  await actAs(db, ids.cashier);
  await openShiftV2(db, ids.store, 0, 'open-83');
  await saleV2(db, ids, ids.store, 'sale-83');
  await expectError(
    () => saleV2(db, ids, ids.store, 'sale-83', { productId: ids.productTracked2 }),
    /CONFLICT.*payload/i,
  );
  const counts = (
    await db.query(
      `SELECT
         (SELECT count(*)::int FROM public.transactions WHERE store_id = $1) AS transactions,
         (SELECT count(*)::int FROM public.rpc_idempotency
          WHERE store_id = $1 AND scope = 'create_transaction_v2'
            AND idempotency_key = 'sale-83') AS receipts;`,
      [ids.store],
    )
  ).rows[0];
  assert.deepEqual(counts, { transactions: 1, receipts: 1 });
});

test('checkout menolak lintas cabang dan laci yang dibuka orang lain', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '84' });
  const other = await seedStore(db, { suffix: '85' });
  const registerB = await addRegister(db, ids.store, ids.owner, 'REG-02', 'Kasir B');

  await actAs(db, ids.manager);
  const shift = await openShiftV2(db, registerB.id, 0, 'manager-open-84');
  await actAs(db, ids.cashier);
  await expectError(
    () => saleV2(db, ids, other.store, 'cross-tenant-sale-84'),
    /register.*cabang|akses/i,
  );
  await expectError(
    () => saleV2(db, ids, registerB.id, 'shared-register-84-denied'),
    /Laci ini dibuka oleh kasir lain/,
  );
  await actAs(db, ids.manager);
  const sale = await saleV2(db, ids, registerB.id, 'shared-register-84', { cashierId: ids.manager });
  assert.equal(sale.shift_id, shift.id);
  assert.equal(sale.cashier_id, ids.manager);

  const count = await db.query(
    `SELECT count(*) FILTER (WHERE store_id = $1)::int AS local,
            count(*) FILTER (WHERE store_id = $2)::int AS foreign
     FROM public.transactions;`,
    [ids.store, other.store],
  );
  assert.deepEqual(count.rows[0], { local: 1, foreign: 0 });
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

test('B3 reconciliation: kas per laci terisolasi, kas masuk idempoten, bukti PIN lama teraudit', async () => {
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
      closeShiftV3(db, shiftA.id, {
         closingCash: 123000,
         key: 'forced-close-77',
         pinPurpose: null,
       }),
    /Verifikasi PIN diperlukan/i,
  );
  await closeShiftV3(db, shiftA.id, {
    closingCash: 123000,
    closingNotes: 'Dihitung manager',
    key: 'forced-close-77',
    managerOverrideReason: 'Kasir berhalangan',
    pinPurpose: 'force_close_shift',
  });

  const audit = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE target_id = $1 AND action = 'shift.closed'
     ORDER BY created_at DESC LIMIT 1;`,
    [shiftA.id],
  );
  assert.equal(audit.rows[0].detail.manager_override_reason, 'Kasir berhalangan');
  assert.equal(audit.rows[0].detail.pin_purpose, 'force_close_shift');

  await actAs(db, ids.owner);
  await voidTransactionV2(db, cashSaleA.id, 'Refund setelah tutup');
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
