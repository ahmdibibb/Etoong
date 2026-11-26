import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, test } from 'node:test';

import {
  actAs,
  checkoutV2,
  closeShiftV3,
  createPhase2Database,
  getCloseReport,
  openDefaultRegisterShift,
  previewClose,
  recordCashMovementV2,
  seedPin,
  seedStore,
  voidTransactionV2,
} from './phase2_helpers.mjs';

const migration = '20261128000000_phase2_24_shared_register_shift.sql';
const openerGuard = '20261129000000_phase2_25_register_opener_guard.sql';
const otherOpener = 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.';
const pin = '246810';
const { db } = await createPhase2Database();
after(() => db.close());

const payload = (result) => result.rows[0].payload;
const rpc = async (sql, args) => payload(await db.query(`SELECT ${sql} AS payload`, args));

async function fixture(suffix) {
  const ids = await seedStore(db, { suffix });
  ids.cashierB = crypto.randomUUID();
  await db.query(`
    INSERT INTO auth.users (id, email) VALUES ($1, $2)`,
    [ids.cashierB, `${ids.cashierB}@example.com`]);
  await db.query(`
    INSERT INTO public.profiles (id, full_name, email, store_id)
    VALUES ($1, 'Kasir B', $2, $3)
    ON CONFLICT (id) DO UPDATE SET store_id = EXCLUDED.store_id`,
    [ids.cashierB, `${ids.cashierB}@example.com`, ids.store]);
  await db.query(`
    INSERT INTO public.store_members (store_id, user_id, role, is_active)
    VALUES ($1, $2, 'cashier', TRUE)`, [ids.store, ids.cashierB]);
  ids.reg2 = (await db.query(`
    INSERT INTO public.registers (store_id, code, name)
    VALUES ($1, 'REG-02', 'Laci kedua') RETURNING id`, [ids.store])).rows[0].id;
  return ids;
}

async function open(ids, actor = ids.cashier, registerId = ids.store, openingCash = 50000) {
  await actAs(db, actor);
  return payload(await openDefaultRegisterShift(db, ids, { registerId, openingCash }));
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

const verify = (purpose) => rpc('public.verify_my_pin($1, $2)', [pin, purpose]);
const close = (id, cash, override = null) => rpc(
  'public.close_cash_shift_v3($1, $2, NULL, NULL, $3, $4)',
  [id, cash, `close-${crypto.randomUUID()}`, override],
);
const summary = (id) => rpc('public.get_cash_shift_summary_v2($1)', [id]);
const active = (id) => rpc('public.get_active_cash_shift_v2($1)', [id]);

async function category(ids) {
  await actAs(db, ids.owner);
  return (await rpc('public.create_expense_category_v1($1, NULL)', ['Operasional'])).id;
}

function recordExpense(categoryId, registerId, key = `expense-${crypto.randomUUID()}`) {
  const args = [categoryId, 1000, 'Bensin', 'drawer', key, null];
  if (registerId === undefined) return rpc('public.record_expense_v1($1,$2,$3,$4,$5,$6)', args);
  return rpc('public.record_expense_v1($1,$2,$3,$4,$5,$6,$7)', [...args, registerId]);
}

test('a. Kasir B ditolak di laci Kasir A; penjualan pembuka tetap mencatat identitas', async () => {
  const ids = await fixture('a1');
  const shift = await open(ids);
  await asClient(ids.cashierB, async () => {
    await assert.rejects(() => checkoutV2(db, ids, { cashierId: ids.cashierB }),
      { code: 'P0001', message: otherOpener });
    await assert.rejects(() => checkoutV2(db, ids, { cashierId: ids.cashier }),
      { code: 'P0001', message: /cashier_id/ });
  });
  await asClient(ids.cashier, async () => {
    const sale = payload(await checkoutV2(db, ids));
    assert.equal(sale.shift_id, shift.id);
    assert.equal(sale.register_id, ids.store);
    assert.equal(sale.cashier_id, ids.cashier);
  });
});

test('b. Orang yang sama dapat membuka dua laci, tetapi satu laci hanya boleh buka sekali', async () => {
  const ids = await fixture('a2');
  const first = await open(ids);
  const second = await open(ids, ids.cashier, ids.reg2);
  assert.equal(first.opened_by, second.opened_by);
  assert.equal(second.register_id, ids.reg2);
  await assert.rejects(() => open(ids, ids.cashierB),
    { code: 'P0001', message: 'Kasir sudah terbuka di laci ini. Muat ulang untuk melihatnya.' });
  await assert.rejects(() => db.query(`
    INSERT INTO public.cash_shifts (store_id, register_id, shift_number, status, opened_by)
    VALUES ($1, $1, 'DUPLICATE', 'open', $2)`, [ids.store, ids.cashierB]),
    { code: '23505', constraint: 'idx_cash_shifts_one_open_per_register' });
});

test('c. Kasir lain ditolak saat mencatat kas masuk dan keluar', async () => {
  const ids = await fixture('a3');
  const shift = await open(ids);
  await asClient(ids.cashierB, async () => {
    for (const type of ['cash_in', 'cash_out']) {
      await assert.rejects(() => recordCashMovementV2(db, shift.id, type, 500, 'Uang laci'),
        { code: '42501', message: otherOpener });
    }
  });
  await asClient(ids.cashier, async () => {
    for (const [type, amount] of [['cash_in', 2000], ['cash_out', 500]]) {
      await recordCashMovementV2(db, shift.id, type, amount, 'Uang laci');
    }
  });
  assert.deepEqual((await db.query(`
    SELECT created_by, movement_type, amount FROM public.cash_shift_movements
    WHERE shift_id = $1 ORDER BY movement_type`, [shift.id])).rows, [
    { created_by: ids.cashier, movement_type: 'cash_in', amount: 2000 },
    { created_by: ids.cashier, movement_type: 'cash_out', amount: 500 },
  ]);
});

test('d. Kasir tanpa shift.manage mempratinjau, menutup, dan mencetak laporan laci kasir lain', async () => {
  const ids = await fixture('a4');
  const shift = await open(ids);
  await seedPin(db, ids.cashierB, pin);
  await asClient(ids.cashierB, async () => {
    assert.equal(await rpc("public.has_store_permission($1, 'shift.manage')", [ids.store]), false);
    const preview = payload(await previewClose(db, shift.id, 50000));
    assert.equal(preview.expected_cash, 50000);
    assert.equal(preview.status, 'open');
    assert.equal((await verify('close_shift')).ok, true);
    const report = (await close(shift.id, 50000)).close_report;
    assert.equal(report.shift.opened_by, ids.cashier);
    assert.equal(report.shift.closed_by, ids.cashierB);
    const reprint = payload(await getCloseReport(db, shift.id));
    assert.deepEqual(reprint.close_report, report);
    assert.equal(reprint.ledger_check, null);
  });
  const audit = await rpc(`(SELECT detail FROM public.store_activity_log
    WHERE target_id = $1 AND action = 'shift.closed')`, [shift.id]);
  assert.equal(audit.pin_purpose, 'close_shift');
  assert.equal(audit.manager_override_reason, null);
});

test('d2. Pengeluaran yang masuk sebelum kunci tutup bukan koreksi setelah tutup', async () => {
  const ids = await fixture('b4');
  const shift = await open(ids);
  const cat = await category(ids);
  await seedPin(db, ids.cashierB, pin);
  await asClient(ids.cashierB, () => verify('close_shift'));

  // Satu transaksi PGlite menirukan urutan saat tutup sudah dimulai,
  // tetapi baru memperoleh kunci setelah pengeluaran tercatat.
  await db.exec('BEGIN');
  try {
    await asClient(ids.cashier, () => recordExpense(cat, ids.store));
    const result = await asClient(ids.cashierB, () => close(shift.id, 49000));
    assert.equal(result.close_report.cash.cash_out_total, 1000);
    const report = await asClient(ids.owner, async () => payload(await getCloseReport(db, shift.id)));
    assert.equal(report.post_close_corrections.count, 0);
    assert.equal(report.ledger_check.balanced, true);
  } finally {
    await db.exec('ROLLBACK');
  }
});

test('e. Bukti force_close_shift dan alasan lama diterima saat bukti close_shift tidak ada', async () => {
  const ids = await fixture('a5');
  const shift = await open(ids);
  await seedPin(db, ids.cashierB, pin);
  await asClient(ids.cashierB, async () => {
    assert.equal((await verify('force_close_shift')).ok, true);
    assert.equal((await close(shift.id, 50000, 'Ambil alih')).status, 'closed');
  });
  const audit = await rpc(`(SELECT detail FROM public.store_activity_log
    WHERE target_id = $1 AND action = 'shift.closed')`, [shift.id]);
  assert.equal(audit.pin_purpose, 'force_close_shift');
  assert.equal(audit.manager_override_reason, 'Ambil alih');
});

test('e2. Bila dua bukti berlaku, server hanya memakai close_shift', async () => {
  const ids = await fixture('b5');
  const shift = await open(ids);
  await seedPin(db, ids.cashier, pin);
  const proofs = await asClient(ids.cashier, async () => {
    const normal = await verify('close_shift');
    const legacy = await verify('force_close_shift');
    await close(shift.id, 50000);
    return [normal.proof_id, legacy.proof_id];
  });
  assert.deepEqual((await db.query(`
    SELECT purpose, consumed_at IS NOT NULL AS used FROM public.pin_proofs
    WHERE id IN ($1, $2) ORDER BY purpose`, proofs)).rows, [
    { purpose: 'close_shift', used: true }, { purpose: 'force_close_shift', used: false },
  ]);
});

test('f1. Tanpa register Kasir hanya memakai laci yang ia buka', async () => {
  const ids = await fixture('a6');
  const cat = await category(ids);
  await asClient(ids.cashierB, async () => {
    await assert.rejects(() => recordExpense(cat), {
      code: 'P0001', message: 'Buka kasir dulu sebelum mencatat pengeluaran.',
    });
  });
  const shift = await open(ids);
  await asClient(ids.cashierB, async () => {
    await assert.rejects(() => recordExpense(cat), { code: 'P0001', message: otherOpener });
  });
  await asClient(ids.cashier, async () => {
    assert.equal((await recordExpense(cat)).shift_id, shift.id);
  });
});

test('f2. Register eksplisit menentukan laci dan menjadi bagian dari kunci ulang pengeluaran', async () => {
  const ids = await fixture('b6');
  const cat = await category(ids);
  const first = await open(ids);
  await asClient(ids.cashierB, async () => {
    await assert.rejects(() => recordExpense(cat, ids.reg2), {
      code: 'P0001', message: 'Buka kasir dulu di laci ini sebelum mencatat pengeluaran.',
    });
  });
  const second = await open(ids, ids.cashier, ids.reg2);
  await asClient(ids.manager, () => assert.rejects(() => recordExpense(cat, ids.reg2),
    { code: 'P0001', message: otherOpener }));
  await asClient(ids.cashier, async () => {
    await assert.rejects(() => recordExpense(cat), {
      code: 'P0001',
      message: 'Ada lebih dari satu laci terbuka. Catat pengeluaran dari perangkat di laci yang dimaksud.',
    });
    const expense = await recordExpense(cat, ids.reg2, 'chosen-drawer');
    assert.equal(expense.shift_id, second.id);
    assert.equal(expense.register_id, ids.reg2);
    assert.deepEqual(await recordExpense(cat, ids.reg2, 'chosen-drawer'), expense);
    await assert.rejects(() => recordExpense(cat, ids.store, 'chosen-drawer'), { code: '23505' });
    assert.equal((await recordExpense(cat, ids.store)).shift_id, first.id);
  });
});

test('g. Penghapusan oleh orang lain mengembalikan kas ke laci asal meski laci lain juga buka', async () => {
  const ids = await fixture('a7');
  const cat = await category(ids);
  const original = await open(ids);
  const expense = await recordExpense(cat);
  await closeShiftV3(db, original.id, { closingCash: 49000 });
  const replacement = await open(ids, ids.cashierB);
  await open(ids, ids.owner, ids.reg2);
  await asClient(ids.owner, () => rpc('public.delete_expense_v1($1)', [expense.id]));
  assert.deepEqual((await db.query(`
    SELECT shift_id, amount, created_by FROM public.cash_shift_movements
    WHERE expense_id = $1 AND movement_type = 'cash_in'`, [expense.id])).rows, [
    { shift_id: replacement.id, amount: 1000, created_by: ids.owner },
  ]);
});

test('h. Void pasca-tutup masuk ke laci transaksi, bukan laci yang dibuka pelaku void', async () => {
  const ids = await fixture('a8');
  const original = await open(ids);
  const sale = payload(await checkoutV2(db, ids));
  const closed = payload(await closeShiftV3(db, original.id, { closingCash: 68000 }));
  const replacement = await open(ids, ids.cashierB);
  await open(ids, ids.owner, ids.reg2);
  await voidTransactionV2(db, sale.id);
  assert.equal((await summary(replacement.id)).prior_shift_void_cash, 18000);
  assert.equal(await rpc('(SELECT void_shift_id FROM public.transactions WHERE id = $1)', [sale.id]),
    replacement.id);
  const reprint = payload(await getCloseReport(db, original.id));
  assert.deepEqual(reprint.close_report, closed.close_report);
});

test('i. Ringkasan lengkap untuk Kasir lain; is_stale mengikuti tanggal Jakarta dari server', async () => {
  const ids = await fixture('a9');
  const shift = await open(ids);
  const today = await asClient(ids.cashierB, () => active(ids.store));
  assert.equal(today.id, shift.id);
  assert.equal(today.opened_by, ids.cashier);
  assert.equal(today.is_stale, false);
  assert.equal(today.expected_cash, 50000);
  await db.query(`
    UPDATE public.cash_shifts
    SET opened_at = (date_trunc('day', now() AT TIME ZONE 'Asia/Jakarta')
      - interval '1 second') AT TIME ZONE 'Asia/Jakarta' WHERE id = $1`, [shift.id]);
  await asClient(ids.cashierB, async () => {
    const yesterday = await active(ids.store);
    assert.equal(yesterday.is_stale, true);
    assert.equal(yesterday.status, 'open');
    assert.equal(yesterday.transaction_count, 0);
    assert.equal((await summary(shift.id)).expected_cash, 50000);
  });
  await asClient(ids.warehouse, async () => {
    assert.equal((await active(ids.store)).expected_cash, undefined);
    await assert.rejects(() => summary(shift.id), { code: '42501' });
  });
});

test('j. Penjualan tetap memeriksa izin, cabang, dan register aktif', async () => {
  const ids = await fixture('aa');
  const other = await fixture('ab');
  const shift = await open(ids);
  await open(other);
  for (const actor of [ids.warehouse, ids.staff]) {
    await asClient(actor, async () => {
      await assert.rejects(() => checkoutV2(db, ids, { cashierId: actor }),
        { code: '42501', message: /pos\.sell/ });
    });
  }
  await asClient(ids.cashier, async () => {
    await assert.rejects(() => checkoutV2(db, ids, { registerId: other.store }),
      { code: '42501' });
    await assert.rejects(() => checkoutV2(db, ids, { registerId: ids.reg2 }),
      { code: 'P0001', message: 'Buka kasir dulu di laci ini.' });
  });
  await assert.rejects(() => db.query(`
    INSERT INTO public.transactions (
      invoice_number, subtotal, discount_amount, tax_amount, total_amount,
      payment_method, cashier_id, store_id, status, shift_id, register_id
    ) VALUES ('INV-SALAH-LACI', 1, 0, 0, 1, 'Cash', $1, $2, 'completed', $3, $4)`,
  [ids.cashier, ids.store, shift.id, ids.reg2]), {
    code: '23514', message: 'Laci transaksi tidak valid atau kasir sudah ditutup',
  });
  await db.query('UPDATE public.registers SET is_active = FALSE WHERE id = $1', [ids.store]);
  await asClient(ids.cashier, async () => {
    await assert.rejects(() => checkoutV2(db, ids),
      { code: '23514', message: 'Register tidak aktif' });
  });
});

test('k. Hak EXECUTE sama sebelum dan sesudah, dan tidak ada overload pengeluaran lama', async (t) => {
  const { db: before } = await createPhase2Database({ skipFiles: [migration, openerGuard] });
  t.after(() => before.close());
  const names = [
    'resolve_active_shift_v2', 'create_transaction_with_items_internal',
    'enforce_phase3_transaction_context', 'open_cash_shift_v2', 'preview_shift_close',
    'close_cash_shift_v3', 'record_cash_movement_v2', 'resolve_expense_shift',
    'record_expense_v1', 'guard_expense_drawer_refund', 'resolve_correction_shift',
    'get_active_cash_shift_v2', 'get_cash_shift_summary_v2', 'get_shift_close_report',
  ];
  const queryAcl = async (database) => (await database.query(`
    SELECT proname::text, prosecdef,
           ARRAY(SELECT grantee::text || ':' || privilege_type || ':' || is_grantable
                 FROM aclexplode(coalesce(proacl, acldefault('f', proowner)))
                 ORDER BY grantee, privilege_type) AS acl,
           has_function_privilege('anon', oid, 'EXECUTE') AS anon,
           has_function_privilege('authenticated', oid, 'EXECUTE') AS authenticated,
           has_function_privilege('service_role', oid, 'EXECUTE') AS service_role
    FROM pg_proc WHERE pronamespace = 'public'::regnamespace AND proname = ANY($1::text[])
    ORDER BY proname`, [names])).rows;
  const acl = await queryAcl(db);
  assert.equal(acl.length, names.length);
  assert.deepEqual(acl, await queryAcl(before));
  const internal = acl.find(({ proname }) => proname === 'resolve_expense_shift');
  assert.equal(internal.acl.some((entry) => entry.startsWith('0:')), false);
  assert.equal(internal.anon, false);
  assert.equal(internal.authenticated, false);
  assert.equal(internal.service_role, false);
  const signatures = await rpc(`jsonb_build_array(
    to_regprocedure('public.resolve_expense_shift(uuid,uuid)') IS NULL,
    to_regprocedure('public.resolve_expense_shift(uuid,uuid,uuid)') IS NOT NULL,
    to_regprocedure('public.record_expense_v1(uuid,integer,text,text,text,text)') IS NULL,
    to_regprocedure('public.record_expense_v1(uuid,integer,text,text,text,text,uuid)') IS NOT NULL
  )`);
  assert.deepEqual(signatures, [true, true, true, true]);
  const sql = await readFile(new URL(`../migrations/${migration}`, import.meta.url), 'utf8');
  const ids = await seedStore(before, { suffix: 'ac' });
  await actAs(before, ids.owner);
  const cat = payload(await before.query(
    `SELECT public.create_expense_category_v1('Kategori lama', NULL) AS payload`)).id;
  await actAs(before, ids.cashier);
  const legacyShift = payload(await openDefaultRegisterShift(before, ids));
  const oldExpense = () => before.query(`
    SELECT public.record_expense_v1($1, 1000, 'Bensin', 'drawer', 'upgrade-replay') AS payload`, [cat]);
  const receipt = payload(await oldExpense());
  await before.exec(sql);
  assert.deepEqual(await queryAcl(before), acl);
  await closeShiftV3(before, legacyShift.id, { closingCash: 0, differenceReason: 'Uji replay' });
  assert.deepEqual(payload(await oldExpense()), receipt);
  await before.exec(sql);
  assert.deepEqual(await queryAcl(before), acl);
});

test('l. Unik per laci, bukan per pembuka kasir', async () => {
  assert.deepEqual(await rpc(`jsonb_build_array(
    to_regclass('public.idx_cash_shifts_one_open_per_cashier') IS NULL,
    to_regclass('public.idx_cash_shifts_one_open_per_register') IS NOT NULL
  )`), [true, true]);
});
