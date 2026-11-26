// PK-01 (M2D): angka shift dari server, shift tertutup beku, koreksi setelah
// tutup, dan sumber dana pengeluaran. Kontrak ada di docs/PRODUCT_BLUEPRINT.md
// Lampiran F dan G. Semua angka dihitung dari harga produk yang di-seed.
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

const KOPI = 18000;

async function openShift(db, ids, userId, openingCash, key) {
  await actAs(db, userId);
  const result = await openDefaultRegisterShift(db, ids, {
    openingCash,
    key,
  });
  return result.rows[0].payload;
}

async function cashSale(db, ids, key, { qty = 1, method = 'Cash' } = {}) {
  await actAs(db, ids.cashier);
  const result = await checkoutV2(db, ids, {
    method,
    key,
    items: [{ product_id: ids.productTracked, quantity: qty }],
  });
  return result.rows[0].payload;
}

async function summary(db, shiftId, userId) {
  await actAs(db, userId);
  const result = await db.query(
    `SELECT public.get_cash_shift_summary_v2($1) AS payload;`,
    [shiftId],
  );
  return result.rows[0].payload;
}

async function activeShift(db, ids, userId) {
  await actAs(db, userId);
  const result = await db.query(
    `SELECT public.get_active_cash_shift_v2($1) AS payload;`,
    [ids.store],
  );
  return result.rows[0].payload;
}

async function reconciliation(db, shiftId, ids) {
  await actAs(db, ids.owner);
  const result = await db.query(
    `SELECT public.get_shift_ledger_reconciliation($1) AS payload;`,
    [shiftId],
  );
  return result.rows[0].payload;
}

function check(payload, name) {
  return payload.checks.find((c) => c.name === name);
}

async function voidTx(db, userId, transactionId, reason = 'Salah input') {
  await actAs(db, userId);
  await voidTransactionV2(db, transactionId, reason);
}

async function closeShift(db, userId, shiftId, closingCash, key) {
  await actAs(db, userId);
  const result = await closeShiftV3(db, shiftId, { closingCash, key });
  return result.rows[0].payload;
}

async function expenseCategory(db, ids, name = 'Operasional') {
  await actAs(db, ids.owner);
  const rows = await db.query(
    `SELECT public.create_expense_category_v1($1, NULL) AS payload;`,
    [name],
  );
  return rows.rows[0].payload.id;
}

async function recordExpense(
  db,
  userId,
  categoryId,
  amount,
  fundSource,
  key,
  description = 'Pengeluaran uji',
  fundSourceNote = null,
) {
  await actAs(db, userId);
  const result = await db.query(
    `SELECT public.record_expense_v1($1, $2, $3, $4, $5, $6) AS payload;`,
    [categoryId, amount, description, fundSource, key, fundSourceNote],
  );
  return result.rows[0].payload;
}

async function addRegister(db, ids, code) {
  return (
    await db.query(
      `INSERT INTO public.registers (store_id, code, name, created_by)
       VALUES ($1, $2, $2, $3) RETURNING id;`,
      [ids.store, code, ids.owner],
    )
  ).rows[0].id;
}

async function openShiftAt(db, userId, registerId, openingCash, key) {
  await actAs(db, userId);
  return (
    await db.query(
      `SELECT public.open_cash_shift_v2($1, $2, NULL, $3) AS payload;`,
      [registerId, openingCash, key],
    )
  ).rows[0].payload;
}

async function jakartaToday(db) {
  const rows = await db.query(
    `SELECT (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE::text AS day;`,
  );
  return rows.rows[0].day;
}

test('M2D angka shift: get_active_cash_shift_v2 memuat angka server (P-08)', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '91' });
  const shift = await openShift(db, ids, ids.cashier, 100000, 'm2d-open-91');
  await cashSale(db, ids, 'm2d-sale-91-a'); // 18.000 tunai
  await cashSale(db, ids, 'm2d-sale-91-b', { qty: 2, method: 'EDC' }); // 36.000
  await actAs(db, ids.cashier);
  await recordCashMovementV2(db, shift.id, 'cash_in', 5000, 'Tambah modal', 'm2d-in-91');
  await recordCashMovementV2(db, shift.id, 'cash_out', 2000, 'Beli plastik', 'm2d-out-91');

  const active = await activeShift(db, ids, ids.cashier);
  assert.equal(active.id, shift.id);
  assert.equal(active.opening_cash, 100000);
  assert.equal(active.cash_sales, KOPI);
  assert.equal(active.non_cash_sales, KOPI * 2);
  assert.equal(active.cash_in_total, 5000);
  assert.equal(active.cash_out_total, 2000);
  assert.equal(active.transaction_count, 2);
  assert.equal(active.prior_shift_void_cash, 0);
  assert.equal(active.expected_cash, 100000 + KOPI + 5000 - 2000);
  assert.equal(active.post_close_corrections, null);

  const viaSummary = await summary(db, shift.id, ids.cashier);
  assert.equal(viaSummary.expected_cash, active.expected_cash);
});

test('M2D angka shift: kasir lain melihat angka, Gudang hanya melihat identitas', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '92' });
  await openShift(db, ids, ids.manager, 40000, 'm2d-open-92');
  const seenByCashier = await activeShift(db, ids, ids.cashier);
  assert.equal(seenByCashier.opening_cash, 40000);
  assert.equal(seenByCashier.expected_cash, 40000);
  assert.equal(seenByCashier.cash_sales, 0);
  const seenByWarehouse = await activeShift(db, ids, ids.warehouse);
  assert.equal(seenByWarehouse.expected_cash, undefined);
  assert.equal(seenByWarehouse.cash_sales, undefined);
});

test('M2D rekonsiliasi: shift yang pernah punya void sebelum tutup tetap seimbang', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '93' });
  const shift = await openShift(db, ids, ids.cashier, 50000, 'm2d-open-93');
  const first = await cashSale(db, ids, 'm2d-sale-93-a');
  await cashSale(db, ids, 'm2d-sale-93-b');
  await voidTx(db, ids.owner, first.id);

  const closed = await closeShift(db, ids.cashier, shift.id, 50000 + KOPI, 'm2d-close-93');
  assert.equal(closed.transaction_count, 1);
  assert.equal(closed.cash_difference, 0);

  const recon = await reconciliation(db, shift.id, ids);
  assert.equal(check(recon, 'transaction_count').matches, true);
  assert.equal(recon.balanced, true);
  assert.equal(recon.post_close_corrections.count, 0);
});

test('M2D shift beku: kolom snapshot shift tertutup tidak dapat diubah', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '94' });
  const shift = await openShift(db, ids, ids.cashier, 10000, 'm2d-open-94');
  await cashSale(db, ids, 'm2d-sale-94');
  await closeShift(db, ids.cashier, shift.id, 10000 + KOPI, 'm2d-close-94');

  for (const statement of [
    `UPDATE public.cash_shifts SET cash_sales = 1 WHERE id = $1;`,
    `UPDATE public.cash_shifts SET expected_cash = 1 WHERE id = $1;`,
    `UPDATE public.cash_shifts SET closing_cash = 1 WHERE id = $1;`,
    `UPDATE public.cash_shifts SET transaction_count = 9 WHERE id = $1;`,
    `UPDATE public.cash_shifts SET closed_at = NOW() WHERE id = $1;`,
    `UPDATE public.cash_shifts SET status = 'open' WHERE id = $1;`,
  ]) {
    await expectError(
      () => db.query(statement, [shift.id]),
      /beku|tertutup|closed/i,
    );
  }

  await db.query(`UPDATE public.cash_shifts SET notes = 'catatan' WHERE id = $1;`, [
    shift.id,
  ]);
  const frozen = await summary(db, shift.id, ids.cashier);
  assert.equal(frozen.cash_sales, KOPI);
  assert.equal(frozen.expected_cash, 10000 + KOPI);
});

test('M2D koreksi setelah tutup: void pasca-tutup dibukukan tanpa mengubah snapshot', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '95' });
  const s1 = await openShift(db, ids, ids.cashier, 100000, 'm2d-open-95-1');
  const tx1 = await cashSale(db, ids, 'm2d-sale-95-1');
  const tx2 = await cashSale(db, ids, 'm2d-sale-95-2');
  await closeShift(db, ids.cashier, s1.id, 100000 + KOPI * 2, 'm2d-close-95-1');

  await t.test('tanpa shift terbuka: masuk shift terakhir sebagai koreksi', async () => {
    await voidTx(db, ids.owner, tx1.id, 'Refund setelah tutup');

    const closed = await summary(db, s1.id, ids.owner);
    assert.equal(closed.cash_sales, KOPI * 2, 'snapshot tidak berubah');
    assert.equal(closed.expected_cash, 100000 + KOPI * 2);
    assert.equal(closed.closing_cash, 100000 + KOPI * 2);
    assert.equal(closed.transaction_count, 2);
    assert.equal(closed.post_close_corrections.count, 1);
    assert.equal(closed.post_close_corrections.cash_effect, -KOPI);

    const recon = await reconciliation(db, s1.id, ids);
    assert.equal(recon.balanced, true);
    assert.equal(recon.post_close_corrections.count, 1);
    assert.equal(recon.post_close_corrections.cash_effect, -KOPI);

    const row = await db.query(
      `SELECT void_shift_id FROM public.transactions WHERE id = $1;`,
      [tx1.id],
    );
    assert.equal(row.rows[0].void_shift_id, s1.id);

    const entries = await db.query(
      `SELECT e.shift_id, e.occurred_at > s.closed_at AS after_close
       FROM public.financial_ledger_entries e
       JOIN public.cash_shifts s ON s.id = e.shift_id
       WHERE e.source_type = 'sale_void' AND e.source_id = $1;`,
      [tx1.id],
    );
    assert.ok(entries.rows.length > 0);
    for (const entry of entries.rows) {
      assert.equal(entry.shift_id, s1.id);
      assert.equal(entry.after_close, true);
    }
  });

  await t.test('shift terbuka milik register yang sama: mengurangi kas shift itu', async () => {
    const s2 = await openShift(db, ids, ids.cashier, 50000, 'm2d-open-95-2');
    await voidTx(db, ids.owner, tx2.id, 'Refund kemarin');

    const active = await activeShift(db, ids, ids.cashier);
    assert.equal(active.id, s2.id);
    assert.equal(active.prior_shift_void_cash, KOPI);
    assert.equal(active.expected_cash, 50000 - KOPI);

    const s1After = await summary(db, s1.id, ids.owner);
    assert.equal(s1After.post_close_corrections.count, 1, 'shift lama tidak bertambah koreksi');
    assert.equal(s1After.cash_sales, KOPI * 2);

    await cashSale(db, ids, 'm2d-sale-95-3');
    const closed = await closeShift(db, ids.cashier, s2.id, 50000, 'm2d-close-95-2');
    assert.equal(closed.prior_shift_void_cash, KOPI);
    assert.equal(closed.expected_cash, 50000);
    assert.equal(closed.cash_difference, 0);

    const recon2 = await reconciliation(db, s2.id, ids);
    assert.equal(recon2.balanced, true);
    assert.equal(check(recon2, 'prior_shift_void_cash').matches, true);
    const recon1 = await reconciliation(db, s1.id, ids);
    assert.equal(recon1.balanced, true);

    // Laporan yang difilter per shift tetap seimbang walau pembatalan
    // dibukukan ke shift yang berbeda dari shift asal transaksi.
    await actAs(db, ids.owner);
    const day = await jakartaToday(db);
    for (const shiftId of [s1.id, s2.id]) {
      const report = await db.query(
        `SELECT public.get_financial_report(
           $1::date, $1::date, 'store', $2, NULL, $3, NULL
         ) AS payload;`,
        [day, ids.store, shiftId],
      );
      assert.equal(
        report.rows[0].payload.reconciliation.balanced,
        true,
        `laporan shift ${shiftId} harus seimbang`,
      );
    }
  });
});

test('M2D koreksi setelah tutup: void saat shift asal masih terbuka tetap di shift itu', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '96' });
  const shift = await openShift(db, ids, ids.cashier, 20000, 'm2d-open-96');
  const tx = await cashSale(db, ids, 'm2d-sale-96');
  await voidTx(db, ids.manager, tx.id);

  const row = await db.query(
    `SELECT void_shift_id FROM public.transactions WHERE id = $1;`,
    [tx.id],
  );
  assert.equal(row.rows[0].void_shift_id, shift.id);
  const active = await activeShift(db, ids, ids.cashier);
  assert.equal(active.prior_shift_void_cash, 0);
  assert.equal(active.cash_sales, 0);
  assert.equal(active.expected_cash, 20000);
});

test('M2D pengeluaran: semua sumber tercatat ke shift, hanya drawer mengurangi kas', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '97' });
  const shift = await openShift(db, ids, ids.cashier, 200000, 'm2d-open-97');
  await cashSale(db, ids, 'm2d-sale-97', { qty: 2 }); // 36.000 tunai
  const category = await expenseCategory(db, ids);

  const drawer = await recordExpense(db, ids.cashier, category, 22000, 'drawer', 'm2d-exp-97-a', 'Es');
  assert.equal(drawer.fund_source, 'drawer');
  assert.equal(drawer.shift_id, shift.id);
  assert.ok(drawer.cash_movement_id);

  const afterDrawer = await summary(db, shift.id, ids.cashier);
  assert.equal(afterDrawer.cash_out_total, 22000);
  assert.equal(afterDrawer.expected_cash, 200000 + KOPI * 2 - 22000);

  const nonDrawer = await recordExpense(
    db,
    ids.owner,
    category,
    200000,
    'non_drawer',
    'm2d-exp-97-b',
    'Service AC',
    'transfer BCA',
  );
  assert.equal(nonDrawer.fund_source, 'non_drawer');
  assert.equal(nonDrawer.fund_source_note, 'transfer BCA');
  assert.equal(nonDrawer.shift_id, shift.id);
  assert.equal(nonDrawer.register_id, shift.register_id);
  assert.equal(nonDrawer.cash_movement_id, null);
  const afterNon = await summary(db, shift.id, ids.cashier);
  assert.equal(afterNon.expected_cash, afterDrawer.expected_cash, 'non_drawer tidak menyentuh laci');

  const ledger = await db.query(
    `SELECT account, register_id, shift_id, cash_impact,
       metadata ->> 'fund_source' AS fund_source,
       metadata ->> 'fund_source_note' AS fund_source_note,
       metadata ->> 'shift_id' AS metadata_shift_id,
       metadata ->> 'register_id' AS metadata_register_id
     FROM public.financial_ledger_entries
     WHERE source_type = 'expense' ORDER BY amount;`,
  );
  assert.equal(ledger.rows.length, 2);
  for (const row of ledger.rows) {
    assert.equal(row.account, 'operating_expense');
    assert.equal(row.register_id, null);
    assert.equal(row.shift_id, null);
    assert.equal(row.cash_impact, 0, 'kas keluar dicatat sekali, oleh pergerakan kas');
    assert.equal(row.metadata_shift_id, shift.id);
    assert.equal(row.metadata_register_id, shift.register_id);
  }
  assert.deepEqual(ledger.rows.map((r) => r.fund_source), ['drawer', 'non_drawer']);
  assert.equal(ledger.rows[1].fund_source_note, 'transfer BCA');

  const closed = await closeShift(
    db, ids.cashier, shift.id, 200000 + KOPI * 2 - 22000, 'm2d-close-97',
  );
  assert.equal(closed.cash_difference, 0);
  const recon = await reconciliation(db, shift.id, ids);
  assert.equal(recon.balanced, true);
});

test('M2D pengeluaran: menghapus pengeluaran drawer mengembalikan kas lewat kas masuk', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '98' });
  const shift = await openShift(db, ids, ids.cashier, 100000, 'm2d-open-98');
  const category = await expenseCategory(db, ids);
  const expense = await recordExpense(db, ids.cashier, category, 15000, 'drawer', 'm2d-exp-98', 'Bensin');
  assert.equal((await summary(db, shift.id, ids.cashier)).expected_cash, 85000);

  await actAs(db, ids.owner);
  await db.query(`SELECT public.delete_expense_v1($1);`, [expense.id]);

  const restored = await summary(db, shift.id, ids.cashier);
  assert.equal(restored.expected_cash, 100000);
  assert.equal(restored.cash_in_total, 15000);
  assert.equal(restored.cash_out_total, 15000);

  const voided = await db.query(
    `SELECT metadata ->> 'fund_source' AS fund_source
     FROM public.financial_ledger_entries WHERE source_type = 'expense_void';`,
  );
  assert.equal(voided.rows.length, 1);
  assert.equal(voided.rows[0].fund_source, 'drawer');

  const closed = await closeShift(db, ids.cashier, shift.id, 100000, 'm2d-close-98');
  assert.equal(closed.cash_difference, 0);
  assert.equal((await reconciliation(db, shift.id, ids)).balanced, true);
});

test('M2D pengeluaran: pengembalian kas perlu expenses.manage, bukan menjadi pembuka laci', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '86' });
  const cashierB = ids.staff;
  await db.query(
    `UPDATE public.store_members SET role = 'cashier'
     WHERE store_id = $1 AND user_id = $2;`,
    [ids.store, cashierB],
  );

  const shift = await openShift(db, ids, ids.cashier, 100000, 'm2d-open-86');
  const category = await expenseCategory(db, ids);
  const expenses = [];
  for (const [index, amount] of [1000, 2000, 3000].entries()) {
    expenses.push(
      await recordExpense(
        db,
        ids.cashier,
        category,
        amount,
        'drawer',
        `m2d-exp-86-${index}`,
      ),
    );
  }
  assert.equal((await summary(db, shift.id, ids.cashier)).expected_cash, 94000);

  await actAs(db, cashierB);
  const denied = await expectError(
    () => db.query(`SELECT public.delete_expense_v1($1);`, [expenses[0].id]),
    /expenses\.manage/,
  );
  assert.equal(denied.code, '42501');

  const afterDenied = await db.query(
    `SELECT
       (SELECT count(*)::int FROM public.daily_expenses WHERE id = $1) AS expense_count,
       (SELECT count(*)::int FROM public.cash_shift_movements
        WHERE shift_id = $2 AND movement_type = 'cash_in') AS cash_in_count;`,
    [expenses[0].id, shift.id],
  );
  assert.equal(afterDenied.rows[0].expense_count, 1);
  assert.equal(afterDenied.rows[0].cash_in_count, 0);
  assert.equal((await summary(db, shift.id, ids.cashier)).expected_cash, 94000);

  for (const [actor, expense, expectedCash] of [
    [ids.manager, expenses[0], 95000],
    [ids.owner, expenses[1], 97000],
    [ids.manager, expenses[2], 100000],
  ]) {
    await actAs(db, actor);
    await db.query(`SELECT public.delete_expense_v1($1);`, [expense.id]);
    assert.equal((await summary(db, shift.id, ids.cashier)).expected_cash, expectedCash);
  }
});

test('M2D pengeluaran: aturan shift dan izin untuk sumber dana laci', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '99' });
  const category = await expenseCategory(db, ids);

  await t.test('tanpa shift terbuka kedua sumber ditolak', async () => {
    for (const source of ['drawer', 'non_drawer']) {
      await expectError(
        () =>
          recordExpense(
            db,
            ids.cashier,
            category,
            5000,
            source,
            `m2d-exp-99-no-shift-${source}`,
          ),
        /Buka kasir dulu sebelum mencatat pengeluaran/i,
      );
    }
  });

  await t.test('Kasir dapat memakai satu laci terbuka yang dibuka Manajer', async () => {
    const managerShift = await openShift(db, ids, ids.manager, 30000, 'm2d-open-99');
    for (const source of ['drawer', 'non_drawer']) {
      const expense = await recordExpense(
        db, ids.cashier, category, 5000, source, `m2d-exp-99-other-${source}`,
      );
      assert.equal(expense.shift_id, managerShift.id);
      assert.equal(expense.register_id, ids.store);
    }
    const byOwner = await recordExpense(db, ids.owner, category, 5000, 'drawer', 'm2d-exp-99-d');
    assert.equal(byOwner.shift_id, managerShift.id);
    const byManager = await recordExpense(db, ids.manager, category, 2000, 'drawer', 'm2d-exp-99-e');
    assert.equal(byManager.shift_id, managerShift.id);
  });

  await t.test('peran tanpa shift.cash_movement ditolak untuk drawer', async () => {
    await expectError(
      () => recordExpense(db, ids.warehouse, category, 1000, 'drawer', 'm2d-exp-99-f'),
      /ditolak|izin|permission/i,
    );
  });

  await t.test('retry idempoten dan payload berbeda memakai kunci sama ditolak', async () => {
    const first = await recordExpense(db, ids.owner, category, 3000, 'drawer', 'm2d-exp-99-g');
    const replay = await recordExpense(db, ids.owner, category, 3000, 'drawer', 'm2d-exp-99-g');
    assert.equal(replay.id, first.id);
    const count = await db.query(
      `SELECT
         (SELECT count(*)::int FROM public.daily_expenses WHERE amount = 3000) AS expenses,
         (SELECT count(*)::int FROM public.cash_shift_movements WHERE amount = 3000) AS movements;`,
    );
    assert.equal(count.rows[0].expenses, 1);
    assert.equal(count.rows[0].movements, 1);
    await expectError(
      () => recordExpense(db, ids.owner, category, 3500, 'drawer', 'm2d-exp-99-g'),
      /CONFLICT/i,
    );
  });

  await t.test('sumber dana dan nominal divalidasi', async () => {
    await expectError(
      () => recordExpense(db, ids.owner, category, 1000, 'bank', 'm2d-exp-99-h'),
      /sumber dana|fund/i,
    );
    await expectError(
      () => recordExpense(db, ids.owner, category, 0, 'drawer', 'm2d-exp-99-i'),
      /nominal|amount/i,
    );
  });

  await t.test('insert langsung ditolak untuk kedua sumber', async () => {
    await actAs(db, ids.owner);
    const day = await jakartaToday(db);
    for (const source of ['drawer', 'non_drawer']) {
      await expectError(
        () =>
          db.query(
            `INSERT INTO public.daily_expenses
               (expense_date, category_id, amount, description, created_by, store_id, fund_source)
             VALUES ($1, $2, 8000, 'insert langsung', $3, $4, $5);`,
            [day, category, ids.owner, ids.store, source],
          ),
        /semua pengeluaran hanya dapat dicatat lewat record_expense_v1/i,
      );
    }
  });

  await t.test('lebih dari satu laci terbuka mewajibkan register, termasuk untuk pembuka', async () => {
    const register2 = await addRegister(db, ids, 'REG-02');
    await openShiftAt(db, ids.cashier, register2, 10000, 'm2d-open-99-2');
    await expectError(
      () =>
        recordExpense(
          db,
          ids.cashier,
          category,
          1000,
          'non_drawer',
          'm2d-exp-99-multiple',
        ),
      /Ada lebih dari satu laci terbuka\. Catat pengeluaran dari perangkat di laci yang dimaksud\./i,
    );
  });
});

test('M2D pengeluaran: shift tertutup tidak menjadi fallback pencatatan atau pengembalian kas', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '90' });
  const shift = await openShift(db, ids, ids.cashier, 60000, 'm2d-open-90');
  await closeShift(db, ids.cashier, shift.id, 60000, 'm2d-close-90');
  const category = await expenseCategory(db, ids);

  for (const source of ['drawer', 'non_drawer']) {
    await expectError(
      () =>
        recordExpense(
          db,
          ids.owner,
          category,
          10000,
          source,
          `m2d-exp-90-${source}`,
        ),
      /Buka kasir dulu sebelum mencatat pengeluaran/i,
    );
  }

  const reopened = await openShift(db, ids, ids.cashier, 60000, 'm2d-open-90-2');
  const expense = await recordExpense(
    db,
    ids.cashier,
    category,
    10000,
    'drawer',
    'm2d-exp-90-delete',
  );
  await closeShift(db, ids.cashier, reopened.id, 50000, 'm2d-close-90-2');
  await actAs(db, ids.owner);
  await expectError(
    () => db.query(`SELECT public.delete_expense_v1($1);`, [expense.id]),
    /Buka kasir dulu/i,
  );
});

test('M2D ringkasan harian: sumber, catatan, sisa kas, dan sinkron laporan', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '89' });
  const shift = await openShift(db, ids, ids.cashier, 100000, 'm2d-open-89');
  await cashSale(db, ids, 'm2d-sale-89', { qty: 5 }); // 90.000 tunai
  const category = await expenseCategory(db, ids);
  await recordExpense(db, ids.cashier, category, 22000, 'drawer', 'm2d-exp-89-a', 'Es');
  await recordExpense(db, ids.cashier, category, 20000, 'drawer', 'm2d-exp-89-b', 'Gas');
  await recordExpense(db, ids.cashier, category, 15000, 'drawer', 'm2d-exp-89-c', 'Bensin');
  await recordExpense(
    db,
    ids.owner,
    category,
    200000,
    'non_drawer',
    'm2d-exp-89-d',
    'Service AC',
    'uang pemilik',
  );
  await expectError(
    () =>
      recordExpense(
        db,
        ids.owner,
        category,
        1000,
        'non_drawer',
        'm2d-exp-89-long-note',
        'Uji batas',
        'x'.repeat(101),
      ),
    /maksimal 100 karakter|fund_source_note/i,
  );

  await actAs(db, ids.owner);
  const day = await jakartaToday(db);
  const result = await db.query(
    `SELECT public.get_financial_day_summary($1::date) AS payload;`,
    [day],
  );
  const payload = result.rows[0].payload;
  assert.equal(payload.totals.cash_receipts, KOPI * 5);
  assert.equal(payload.totals.drawer_expenses, 57000);
  assert.equal(payload.totals.non_drawer_expenses, 200000);
  assert.equal(payload.totals.cash_remaining, KOPI * 5 - 57000);
  assert.equal(payload.totals.expenses, 257000);
  assert.equal(payload.totals.operating_result, KOPI * 5 - 257000);
  assert.equal(payload.reconciliation.balanced, true);
  assert.equal(
    payload.expenses.find((expense) => expense.fund_source === 'non_drawer')
      .fund_source_note,
    'uang pemilik',
  );

  const sources = payload.expenses.map((e) => e.fund_source).sort();
  assert.deepEqual(sources, ['drawer', 'drawer', 'drawer', 'non_drawer']);

  const report = (
    await db.query(
      `SELECT public.get_financial_report(
         $1::date, $1::date, 'store', $2, NULL, NULL, NULL
       ) AS payload;`,
      [day, ids.store],
    )
  ).rows[0].payload;
  assert.equal(report.totals.expenses, payload.totals.expenses);
  assert.equal(report.totals.drawer_expenses, payload.totals.drawer_expenses);
  assert.equal(
    report.totals.non_drawer_expenses,
    payload.totals.non_drawer_expenses,
  );
  assert.equal(report.totals.cash_remaining, payload.totals.cash_remaining);

  const open = await summary(db, shift.id, ids.cashier);
  assert.equal(open.expected_cash, 100000 + KOPI * 5 - 57000);
});

test('M2D laporan per shift memuat pengeluaran shift itu dan tetap seimbang', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '86' });
  const category = await expenseCategory(db, ids);
  const first = await openShift(db, ids, ids.cashier, 50000, 'm2d-open-86-1');
  await cashSale(db, ids, 'm2d-sale-86-1');
  await recordExpense(
    db,
    ids.cashier,
    category,
    3000,
    'drawer',
    'm2d-exp-86-1',
    'Plastik',
  );
  await recordExpense(
    db,
    ids.owner,
    category,
    4000,
    'non_drawer',
    'm2d-exp-86-2',
    'Transfer kurir',
    'transfer BCA',
  );
  await closeShift(db, ids.cashier, first.id, 50000 + KOPI - 3000, 'm2d-close-86-1');

  const second = await openShift(db, ids, ids.cashier, 20000, 'm2d-open-86-2');
  await recordExpense(
    db,
    ids.cashier,
    category,
    9000,
    'drawer',
    'm2d-exp-86-3',
    'Bensin',
  );

  await actAs(db, ids.owner);
  const day = await jakartaToday(db);
  const report = (
    await db.query(
      `SELECT public.get_financial_report(
         $1::date, $1::date, 'store', $2, NULL, $3, NULL
       ) AS payload;`,
      [day, ids.store, first.id],
    )
  ).rows[0].payload;

  assert.equal(report.meta.expenses_included, true);
  assert.equal(report.meta.expenses_scope, 'shift_filtered');
  assert.equal(report.totals.expenses, 7000);
  assert.equal(report.totals.drawer_expenses, 3000);
  assert.equal(report.totals.non_drawer_expenses, 4000);
  assert.equal(report.totals.cash_remaining, KOPI - 3000);
  assert.deepEqual(
    report.expenses.map((expense) => expense.amount).sort((a, b) => a - b),
    [3000, 4000],
  );
  assert.equal(report.expenses[1].fund_source_note, 'transfer BCA');
  assert.equal(report.daily[0].expenses, 7000);
  assert.equal(report.reconciliation.balanced, true);
  assert.notEqual(second.id, first.id);
});

test('M2D isolasi: pengeluaran dan kas toko lain tidak terbaca', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '87' });
  const b = await seedStore(db, { suffix: '88' });
  await openShift(db, a, a.cashier, 10000, 'm2d-open-87');
  await openShift(db, b, b.cashier, 20000, 'm2d-open-88');
  const categoryA = await expenseCategory(db, a);
  await recordExpense(db, a.cashier, categoryA, 4000, 'drawer', 'm2d-exp-87');

  await actAs(db, b.owner);
  const day = await jakartaToday(db);
  const summaryB = (
    await db.query(`SELECT public.get_financial_day_summary($1::date) AS payload;`, [day])
  ).rows[0].payload;
  assert.equal(summaryB.totals.drawer_expenses, 0);
  assert.equal(summaryB.expenses.length, 0);

  const activeB = await activeShift(db, b, b.cashier);
  assert.equal(activeB.cash_out_total, 0);
  assert.equal(activeB.expected_cash, 20000);

  await expectError(
    () => recordExpense(db, b.owner, categoryA, 1000, 'non_drawer', 'm2d-exp-88-x'),
    /kategori|category|tidak ditemukan/i,
  );
});
