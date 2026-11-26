import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { after, test } from 'node:test';

import {
  actAs,
  checkoutV2,
  closeShiftV3,
  createPhase2Database,
  openDefaultRegisterShift,
  previewClose,
  recordCashMovementV2,
  seedPin,
  seedStore,
  voidTransactionV2,
} from './phase2_helpers.mjs';

const migration = '20261129000000_phase2_25_register_opener_guard.sql';
const otherOpener = 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.';
const { db } = await createPhase2Database();
after(() => db.close());

const payload = (result) => result.rows[0].payload;
const rpc = async (sql, args) => payload(await db.query(`SELECT ${sql} AS payload`, args));

async function fixture(suffix) {
  const ids = await seedStore(db, { suffix });
  ids.cashierB = crypto.randomUUID();
  await db.query('INSERT INTO auth.users (id, email) VALUES ($1, $2)',
    [ids.cashierB, `${ids.cashierB}@example.com`]);
  await db.query(`INSERT INTO public.profiles (id, full_name, email, store_id)
    VALUES ($1, 'Kasir B', $2, $3)
    ON CONFLICT (id) DO UPDATE SET store_id = EXCLUDED.store_id`,
  [ids.cashierB, `${ids.cashierB}@example.com`, ids.store]);
  await db.query(`
    INSERT INTO public.store_members (store_id, user_id, role, is_active)
    VALUES ($1, $2, 'cashier', TRUE)`, [ids.store, ids.cashierB]);
  return ids;
}

async function asClient(actor, run) {
  await actAs(db, actor);
  await db.exec('SET ROLE authenticated');
  try {
    return await run();
  } finally {
    await db.exec('RESET ROLE');
  }
}

const open = (ids, actor = ids.cashier, registerId = ids.store) =>
  asClient(actor, async () => payload(await openDefaultRegisterShift(db, ids, {
    registerId, openingCash: 50000,
  })));

const category = (ids) => asClient(ids.owner, async () =>
  (await rpc("public.create_expense_category_v1('Operasional', NULL)")).id);

const expense = (categoryId, registerId) => {
  const args = [categoryId, `expense-${crypto.randomUUID()}`];
  return registerId === undefined
    ? rpc("public.record_expense_v1($1, 1000, 'Bensin', 'drawer', $2, NULL)", args)
    : rpc("public.record_expense_v1($1, 1000, 'Bensin', 'drawer', $2, NULL, $3)", [...args, registerId]);
};

const addRegister = (ids, code = 'REG-02') => asClient(ids.owner, async () =>
  (await rpc('public.create_register($1, $1)', [code])).id);

test('a. Hanya pembuka boleh menjual di laci yang terbuka', async () => {
  const ids = await fixture('a1');
  const shift = await open(ids);
  await asClient(ids.cashierB, () => assert.rejects(
    () => checkoutV2(db, ids, { cashierId: ids.cashierB }),
    { code: 'P0001', message: otherOpener },
  ));
  const sale = await asClient(ids.cashier, async () => payload(await checkoutV2(db, ids)));
  assert.equal(sale.shift_id, shift.id);
  assert.equal(sale.register_id, ids.store);
  assert.equal(sale.cashier_id, ids.cashier);

  const items = JSON.stringify([{ product_id: ids.productTracked, quantity: 1 }]);
  const held = await asClient(ids.cashierB, () => rpc(
    "public.save_held_order('Pesanan uji', $1::jsonb, 18000, NULL, NULL, 'perangkat-uji')", [items],
  ));
  const convert = (actor) => rpc(`public.convert_held_order_to_sale_v2(
    $1, $2, 'INV-PESANAN-UJI', NULL, 'Cash', $3, $4::jsonb, 0, FALSE, NULL, 'pesanan-uji'
  )`, [ids.store, held.id, actor, items]);
  await asClient(ids.cashierB, () => assert.rejects(() => convert(ids.cashierB),
    { code: 'P0001', message: otherOpener }));
  assert.equal(await rpc('(SELECT status FROM public.saved_orders WHERE id = $1)', [held.id]), 'held');
  assert.equal((await asClient(ids.cashier, () => convert(ids.cashier))).shift_id, shift.id);
});

test('a2. Fungsi penjualan internal dan trigger INSERT memeriksa pembuka', async () => {
  const ids = await fixture('a2');
  const shift = await open(ids);
  await actAs(db, ids.cashierB);
  await assert.rejects(() => db.query(`
    SELECT public.create_transaction_with_items_internal(
      $1, $2, $2, $3, 'INV-INTERNAL', NULL, 'Cash', $1,
      jsonb_build_array(jsonb_build_object('product_id', $4::uuid, 'quantity', 1)), 0, FALSE, NULL
    )`, [ids.cashierB, ids.store, shift.id, ids.productTracked]),
  { code: 'P0001', message: otherOpener });
  await assert.rejects(() => db.query(`
    INSERT INTO public.transactions (
      invoice_number, subtotal, discount_amount, tax_amount, total_amount,
      payment_method, cashier_id, store_id, status, shift_id, register_id
    ) VALUES ('INV-LACI-ORANG-LAIN', 1, 0, 0, 1, 'Cash', $1, $2, 'completed', $3, $2)`,
  [ids.cashierB, ids.store, shift.id]), { code: '23514' });
});

test('b. Kasir lain dan Manajer ditolak saat mencatat kas masuk atau keluar', async () => {
  const ids = await fixture('a3');
  const shift = await open(ids);
  for (const type of ['cash_in', 'cash_out']) {
    const record = () => recordCashMovementV2(db, shift.id, type, 1000, 'Uji kas');
    for (const actor of [ids.cashierB, ids.manager]) {
      await asClient(actor, () => assert.rejects(record, { code: '42501', message: otherOpener }));
    }
    await asClient(ids.cashier, record);
  }
  assert.deepEqual((await db.query(`
    SELECT movement_type, created_by FROM public.cash_shift_movements
    WHERE shift_id = $1 ORDER BY movement_type`, [shift.id])).rows, [
    { movement_type: 'cash_in', created_by: ids.cashier },
    { movement_type: 'cash_out', created_by: ids.cashier },
  ]);
});

test('c. Pengeluaran dengan register dan tanpa register hanya memakai laci pembuka', async () => {
  const ids = await fixture('a4');
  const cat = await category(ids);
  await asClient(ids.cashier, () => assert.rejects(() => expense(cat), {
    code: 'P0001', message: 'Buka kasir dulu sebelum mencatat pengeluaran.',
  }));
  const first = await open(ids);
  for (const register of [ids.store, undefined]) {
    await asClient(ids.cashierB, () => assert.rejects(() => expense(cat, register),
      { code: 'P0001', message: otherOpener }));
  }
  const second = await open(ids, ids.cashierB, await addRegister(ids));
  assert.equal((await asClient(ids.cashier, () => expense(cat, ids.store))).shift_id, first.id);
  assert.equal((await asClient(ids.cashier, () => expense(cat))).shift_id, first.id);
  assert.equal((await asClient(ids.cashierB, () => expense(cat))).shift_id, second.id);
  await open(ids, ids.cashier, await addRegister(ids, 'REG-03'));
  await asClient(ids.cashier, () => assert.rejects(() => expense(cat), {
    code: 'P0001', message: 'Ada lebih dari satu laci terbuka. Catat pengeluaran dari perangkat di laci yang dimaksud.',
  }));
});

test('d. Penghapusan pengeluaran mengembalikan kas ke laci asal dan mencatat Manajer', async () => {
  const ids = await fixture('a5');
  const cat = await category(ids);
  const shift = await open(ids);
  const recorded = await asClient(ids.cashier, () => expense(cat, ids.store));
  await asClient(ids.manager, () => rpc('public.delete_expense_v1($1)', [recorded.id]));
  assert.deepEqual((await db.query(`
    SELECT shift_id, amount, created_by FROM public.cash_shift_movements
    WHERE expense_id = $1 AND movement_type = 'cash_in'`, [recorded.id])).rows,
  [{ shift_id: shift.id, amount: 1000, created_by: ids.manager }]);
  assert.equal(await rpc(`(SELECT actor_id FROM public.store_activity_log
    WHERE target_id = $1 AND action = 'expense.deleted')`, [recorded.id]), ids.manager);
});

test('e. Void oleh Manajer masuk ke laci asal yang masih terbuka', async () => {
  const ids = await fixture('a6');
  const shift = await open(ids);
  await open(ids, ids.manager, await addRegister(ids));
  const sale = await asClient(ids.cashier, async () => payload(await checkoutV2(db, ids)));
  await asClient(ids.manager, () => voidTransactionV2(db, sale.id));
  assert.deepEqual((await db.query(`
    SELECT status, void_shift_id, voided_by FROM public.transactions WHERE id = $1`, [sale.id])).rows,
  [{ status: 'voided', void_shift_id: shift.id, voided_by: ids.manager }]);
});

test('f. Kasir B tetap boleh pratinjau dan menutup laci Kasir A', async () => {
  const ids = await fixture('a7');
  const shift = await open(ids);
  await asClient(ids.cashierB, async () => {
    assert.equal(payload(await previewClose(db, shift.id, 50000)).expected_cash, 50000);
    const closed = payload(await closeShiftV3(db, shift.id, { closingCash: 50000 }));
    assert.equal(closed.status, 'closed');
    assert.equal(closed.close_report.shift.closed_by, ids.cashierB);
  });
});

test('g. Satu orang tetap bisa membuka dua laci', async () => {
  const ids = await fixture('a8');
  const first = await open(ids);
  const second = await open(ids, ids.cashier, await addRegister(ids));
  assert.equal(second.opened_by, first.opened_by);
  assert.notEqual(second.register_id, first.register_id);
  assert.equal(await rpc("to_regclass('public.idx_cash_shifts_one_open_per_cashier') IS NULL"), true);
});

test('h. Cabang menyisakan satu laci aktif dan laci dapat diaktifkan lagi', async () => {
  const ids = await fixture('a9');
  await fixture('b9');
  const change = (id, active) => asClient(ids.owner, () =>
    rpc("public.set_register_active($1, $2, 'Perawatan')", [id, active]));
  const lastRegister = { code: '23514', message: 'Cabang harus punya minimal satu laci aktif.' };
  await assert.rejects(() => change(ids.store, false), lastRegister);
  const second = await addRegister(ids);
  assert.equal((await change(ids.store, false)).is_active, false);
  await assert.rejects(() => change(second, false), lastRegister);
  assert.equal((await change(ids.store, true)).is_active, true);
  assert.equal((await change(second, false)).is_active, false);
});

test('i. Pemilik selalu tampil dan hanya kunci PIN yang masih berlaku membawa batas waktu', async () => {
  const ids = await fixture('aa');
  await seedPin(db, ids.owner);
  await seedPin(db, ids.cashier);
  await seedPin(db, ids.manager);
  const device = crypto.randomUUID();
  await db.query('UPDATE public.stores SET show_owner_in_pos = FALSE WHERE id = $1', [ids.store]);
  await db.query(`INSERT INTO public.registered_devices (id, store_id, name, token_hash)
    VALUES ($1, $2, 'Perangkat uji', repeat('a', 64))`, [device, ids.store]);
  const future = (await db.query(`UPDATE public.user_pins SET locked_until = now() + interval '5 minutes'
    WHERE user_id = $1 RETURNING locked_until`, [ids.cashier])).rows[0].locked_until;
  await db.query(`UPDATE public.user_pins SET locked_until = now() - interval '5 minutes'
    WHERE user_id = $1`, [ids.manager]);
  const rows = (await db.query('SELECT * FROM public.private_device_employees($1)', [device])).rows;
  const entries = Object.fromEntries(rows.map(({ employee_id, locked, locked_until }) =>
    [employee_id, { locked, locked_until }]));
  assert.deepEqual(entries, {
    [ids.owner]: { locked: false, locked_until: null },
    [ids.cashier]: { locked: true, locked_until: future },
    [ids.manager]: { locked: false, locked_until: null },
  });
});

test('j. Signature, pemilik, dan ACL fungsi sama sebelum dan sesudah migration', async (t) => {
  if (!(await readdir(new URL('../migrations/', import.meta.url))).includes(migration)) {
    t.skip('Perbandingan ACL menunggu migration');
    return;
  }
  const { db: before } = await createPhase2Database({
    skipFiles: [migration],
    beforeMigrations: (database) => database.exec(`ALTER DEFAULT PRIVILEGES IN SCHEMA public
      GRANT EXECUTE ON FUNCTIONS TO anon, authenticated, service_role`),
  });
  t.after(() => before.close());
  const names = [
    'resolve_active_shift_v2', 'create_transaction_with_items_internal',
    'enforce_phase3_transaction_context', 'record_cash_movement_v2',
    'resolve_expense_shift', 'set_register_active', 'private_device_employees',
  ];
  const acl = async () => (await before.query(`
    SELECT proname::text, pg_get_function_identity_arguments(oid) AS args,
           pg_get_userbyid(proowner) AS owner, prosecdef,
           ARRAY(SELECT grantee::regrole::text || ':' || privilege_type || ':' || is_grantable
                 FROM aclexplode(coalesce(proacl, acldefault('f', proowner)))
                 ORDER BY grantee, privilege_type) AS grants,
           has_function_privilege('anon', oid, 'EXECUTE') AS anon,
           has_function_privilege('authenticated', oid, 'EXECUTE') AS authenticated,
           has_function_privilege('service_role', oid, 'EXECUTE') AS service_role
    FROM pg_proc WHERE pronamespace = 'public'::regnamespace AND proname = ANY($1::text[])
    ORDER BY proname`, [names])).rows;
  const original = await acl();
  assert.equal(original.length, names.length);
  const roster = original.find((row) => row.proname === 'private_device_employees');
  assert.deepEqual(roster.grants, ['postgres:EXECUTE:false', 'service_role:EXECUTE:false']);
  const sql = await readFile(new URL(`../migrations/${migration}`, import.meta.url), 'utf8');
  await before.exec(sql);
  assert.deepEqual(await acl(), original);
  await before.exec(sql);
  assert.deepEqual(await acl(), original);
});
