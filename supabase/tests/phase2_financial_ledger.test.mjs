// M2C financial ledger + M3 laporan keuangan.
//
// Setiap test menegakkan satu klaim di
// docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md. Tidak ada angka yang dikarang: semua
// ekspektasi dihitung dari harga produk yang benar-benar di-seed.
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

const KOPI_HARGA = 18000;

async function jakartaToday(db) {
  const rows = await db.query(
    `SELECT (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE::text AS day;`,
  );
  return rows.rows[0].day;
}

async function ledgerRows(db, storeId = null) {
  const rows = await db.query(
    `SELECT account, direction, amount, cash_impact, payment_method,
            source_type, register_id, shift_id, occurred_at,
            idempotency_key, reversal_of_group_id
     FROM public.financial_ledger_entries
     WHERE ($1::uuid IS NULL OR store_id = $1::uuid)
     ORDER BY recorded_at, account;`,
    [storeId],
  );
  return rows.rows;
}

async function sale(db, ids, options = {}) {
  return checkoutV2(db, ids, {
    method: 'Cash',
    key: `fin-sale-${crypto.randomUUID()}`,
    items: [
      { product_id: ids.productTracked, quantity: options.qty ?? 1 },
    ],
    ...options,
  });
}

async function report(db, start, end, extra = '') {
  const rows = await db.query(
    `SELECT public.get_financial_report($1::date, $2::date ${extra}) AS payload;`,
    [start, end],
  );
  return rows.rows[0].payload;
}

async function addExpense(db, ids, amount, description = 'Beli galon') {
  const day = await jakartaToday(db);
  // Kategori dibuat lewat RPC oleh pemilik (satu-satunya jalur tulis sejak
  // PK-04a); pencatatan pengeluaran tetap oleh kasir.
  const previous = await db.query(`SELECT auth.uid() AS uid;`);
  await actAs(db, ids.owner);
  const category = await db.query(
    `SELECT public.create_expense_category_v1('Operasional', NULL) AS payload;`,
  );
  await actAs(db, previous.rows[0].uid);
  await db.query(
    `SELECT public.record_expense_v1($1, $2, $3, 'non_drawer', $4);`,
    [
      category.rows[0].payload.id,
      amount,
      description,
      `fin-expense-${crypto.randomUUID()}`,
    ],
  );
  return day;
}

test('M2C ledger: penjualan menulis entri atomik dan void menulis pembalik', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '81' });
  await actAs(db, ids.cashier);
  const shift = await openDefaultRegisterShift(db, ids, {
    openingCash: 100000,
    key: 'fin-open-81',
  });
  const shiftId = shift.rows[0].payload.id;

  await t.test('buka shift menulis satu entri opening_cash', async () => {
    const rows = await ledgerRows(db, ids.store);
    assert.equal(rows.length, 1);
    assert.equal(rows[0].account, 'opening_cash');
    assert.equal(rows[0].amount, 100000);
    assert.equal(rows[0].cash_impact, 100000);
    assert.equal(rows[0].source_type, 'shift_open');
  });

  await t.test('penjualan tanpa pajak menulis penjualan + penerimaan', async () => {
    const result = await sale(db, ids, { qty: 2, key: 'fin-sale-81' });
    assert.equal(result.rows[0].payload.total_amount, 2 * KOPI_HARGA);

    const rows = await ledgerRows(db, ids.store);
    const saleRows = rows.filter((row) => row.source_type === 'sale');
    assert.equal(saleRows.length, 2);
    assert.deepEqual(
      saleRows.map((row) => row.account).sort(),
      ['payment_receipt', 'sales_revenue'],
    );

    const revenue = saleRows.find((row) => row.account === 'sales_revenue');
    const receipt = saleRows.find((row) => row.account === 'payment_receipt');
    assert.equal(revenue.amount, 36000);
    assert.equal(revenue.cash_impact, 0, 'penjualan bukan kas fisik');
    assert.equal(receipt.amount, 36000);
    assert.equal(receipt.cash_impact, 36000, 'hanya Cash yang menggeser laci');
    assert.equal(revenue.shift_id, shiftId);
    assert.equal(revenue.register_id, ids.store);
    assert.ok(revenue.idempotency_key.startsWith('sale:'));
  });

  await t.test('retry idempotency key sama tidak menggandakan entri ledger', async () => {
    const before = (await ledgerRows(db, ids.store)).length;
    await sale(db, ids, { qty: 2, key: 'fin-sale-81' });
    const after = await ledgerRows(db, ids.store);
    assert.equal(after.length, before);
  });

  await t.test('checkout gagal tidak menyisakan entri ledger', async () => {
    const before = (await ledgerRows(db, ids.store)).length;
    await expectError(
      () => sale(db, ids, { qty: 999, key: 'fin-sale-overstock' }),
      /stok|stock/i,
    );
    const after = await ledgerRows(db, ids.store);
    assert.equal(after.length, before);
  });

  await t.test('non-tunai tidak menambah kas fisik', async () => {
    const before = (await ledgerRows(db, ids.store)).length;
    await sale(db, ids, { method: 'EDC', key: 'fin-sale-edc' });
    await sale(db, ids, { method: 'Transfer', key: 'fin-sale-transfer' });
    const rows = await ledgerRows(db, ids.store);
    assert.equal(rows.length, before + 4);
    const nonCash = rows.filter(
      (row) => row.source_type === 'sale' && row.payment_method !== 'Cash',
    );
    assert.equal(nonCash.length, 4);
    assert.equal(
      nonCash.every((row) => row.cash_impact === 0),
      true,
      'EDC/Transfer tidak boleh menggeser kas fisik',
    );
  });

  await t.test('void menulis pembalik tanpa menghapus jejak asli', async () => {
    const target = await sale(db, ids, { qty: 1, key: 'fin-sale-void' });
    const transactionId = target.rows[0].payload.id;
    const before = await ledgerRows(db, ids.store);

    await actAs(db, ids.owner);
    await voidTransactionV2(db, transactionId, 'Salah tekan');

    const after = await ledgerRows(db, ids.store);
    assert.equal(after.length, before.length + 2);

    const originals = after.filter(
      (row) => row.source_type === 'sale' && row.direction === 'in',
    );
    const reversals = after.filter((row) => row.source_type === 'sale_void');
    assert.ok(originals.length >= 2, 'entri asli tetap ada');
    assert.equal(reversals.length, 2);
    assert.equal(
      reversals.every((row) => row.direction === 'out'),
      true,
    );
    const reversedGroup = reversals[0].reversal_of_group_id;
    assert.ok(reversedGroup);
    assert.equal(
      originals.some((row) => row.idempotency_key.startsWith('sale:')),
      true,
    );

    // Net efek void pada transaksi yang sama = 0.
    const net = after
      .filter((row) => row.source_type === 'sale' || row.source_type === 'sale_void')
      .filter((row) => row.idempotency_key.includes(transactionId))
      .reduce(
        (sum, row) => sum + (row.direction === 'in' ? row.amount : -row.amount),
        0,
      );
    assert.equal(net, 0);
  });

  await t.test('ledger tidak bisa diubah atau dihapus', async () => {
    await expectError(
      () =>
        db.query(
          `UPDATE public.financial_ledger_entries SET amount = 1;`,
        ),
      /append-only/i,
    );
    await expectError(
      () => db.query(`DELETE FROM public.financial_ledger_entries;`),
      /append-only/i,
    );
  });

  await t.test('idempotency key ganda tidak menulis baris kedua', async () => {
    const row = (
      await db.query(
        `SELECT * FROM public.financial_ledger_entries
         WHERE store_id = $1 LIMIT 1;`,
        [ids.store],
      )
    ).rows[0];
    const before = (await ledgerRows(db, ids.store)).length;
    await db.query(
      `SELECT public.ledger_append_entry(
         $1, $2, $3, $4, 'sale', $5, 'DUP', 'sales_revenue', 'in',
         1, 0, NULL, NULL, NOW(), $6
       );`,
      [
        row.store_id,
        row.register_id,
        row.shift_id,
        row.entry_group_id,
        row.source_id,
        row.idempotency_key,
      ],
    );
    const after = await ledgerRows(db, ids.store);
    assert.equal(after.length, before);
  });
});

test('M2C pajak: pajak terpisah dari penjualan dan penerimaan bruto', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '82' });
  await actAs(db, ids.owner);
  await db.query(
    `UPDATE public.stores SET tax_enabled = TRUE, tax_rate = 10 WHERE id = $1;`,
    [ids.store],
  );
  await actAs(db, ids.cashier);
  await openDefaultRegisterShift(db, ids, { key: 'fin-open-82' });

  const result = await sale(db, ids, { qty: 2, key: 'fin-sale-tax' });
  const payload = result.rows[0].payload;
  assert.equal(payload.subtotal, 36000);
  assert.equal(payload.tax_amount, 3600);
  assert.equal(payload.total_amount, 39600);

  const rows = await ledgerRows(db, ids.store);
  const revenue = rows.find((row) => row.account === 'sales_revenue');
  const tax = rows.find((row) => row.account === 'sales_tax');
  const receipt = rows.find((row) => row.account === 'payment_receipt');
  assert.equal(revenue.amount, 36000);
  assert.equal(tax.amount, 3600);
  assert.equal(receipt.amount, 39600);
  assert.equal(revenue.amount + tax.amount, receipt.amount);

  const day = await jakartaToday(db);
  await actAs(db, ids.owner);
  const payloadReport = await report(db, day, day);
  assert.equal(payloadReport.totals.net_sales, 36000, 'penjualan tanpa pajak');
  assert.equal(payloadReport.totals.tax, 3600);
  assert.equal(payloadReport.totals.gross_receipts, 39600);
  assert.equal(
    payloadReport.totals.net_sales + payloadReport.totals.tax,
    payloadReport.totals.gross_receipts,
  );
  assert.equal(payloadReport.reconciliation.balanced, true);
});

test('M2C pengeluaran: mengurangi hasil operasional, tidak menggeser kas laci', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '83' });
  await actAs(db, ids.cashier);
  const shift = await openDefaultRegisterShift(db, ids, {
    openingCash: 200000,
    key: 'fin-open-83',
  });
  const shiftId = shift.rows[0].payload.id;
  await sale(db, ids, { qty: 2, key: 'fin-sale-83' });

  const day = await addExpense(db, ids, 7000);

  await actAs(db, ids.owner);
  const payload = await report(db, day, day);
  assert.equal(payload.totals.expenses, 7000);
  assert.equal(payload.totals.net_sales, 36000);
  assert.equal(payload.totals.operating_result, 29000);
  assert.equal(payload.reconciliation.balanced, true);

  const expenseRow = (
    await db.query(
      `SELECT account, direction, amount, cash_impact, source_type
       FROM public.financial_ledger_entries
       WHERE source_type = 'expense';`,
    )
  ).rows[0];
  assert.equal(expenseRow.account, 'operating_expense');
  assert.equal(expenseRow.direction, 'out');
  assert.equal(expenseRow.amount, 7000);
  assert.equal(
    expenseRow.cash_impact,
    0,
    'pengeluaran non_drawer lewat RPC tidak menyentuh laci; sumber laci diuji di phase2_shift_correction.test.mjs',
  );

  await actAs(db, ids.cashier);
  const summary = await db.query(
    `SELECT public.get_cash_shift_summary_v2($1) AS payload;`,
    [shiftId],
  );
  assert.equal(
    summary.rows[0].payload.expected_cash,
    200000 + 36000,
    'expected_cash tidak dikurangi pengeluaran',
  );

  const closed = await closeShiftV3(db, shiftId, {
    closingCash: 236000,
    key: 'fin-close-83',
  });
  assert.equal(closed.rows[0].payload.cash_difference, 0);

  await actAs(db, ids.owner);
  const reconciliation = await db.query(
    `SELECT public.get_shift_ledger_reconciliation($1) AS payload;`,
    [shiftId],
  );
  assert.equal(reconciliation.rows[0].payload.balanced, true);
  assert.equal(
    reconciliation.rows[0].payload.checks.find(
      (check) => check.name === 'expected_cash',
    ).difference,
    0,
  );
});

test('M2C rekonsiliasi: ledger = sumber, selisih shift tercatat eksplisit', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '84' });
  await actAs(db, ids.cashier);
  const shift = await openDefaultRegisterShift(db, ids, {
    openingCash: 150000,
    key: 'fin-open-84',
  });
  const shiftId = shift.rows[0].payload.id;

  await sale(db, ids, { qty: 1, key: 'fin-sale-84-cash' });
  await sale(db, ids, { qty: 2, method: 'EDC', key: 'fin-sale-84-edc' });
  await recordCashMovementV2(db, shiftId, 'cash_in', 5000, 'Modal', 'fin-mv-84-in');
  await recordCashMovementV2(
    db,
    shiftId,
    'cash_out',
    15000,
    'Galon',
    'fin-mv-84-out',
  );

  await t.test('rekonsiliasi shift terbuka cocok dengan sumber', async () => {
    await actAs(db, ids.owner);
    const result = await db.query(
      `SELECT public.get_shift_ledger_reconciliation($1) AS payload;`,
      [shiftId],
    );
    const payload = result.rows[0].payload;
    assert.equal(payload.balanced, true);
    assert.equal(payload.status, 'open');
    const byName = Object.fromEntries(
      payload.checks.map((check) => [check.name, check]),
    );
    assert.equal(byName.cash_sales.ledger, 18000);
    assert.equal(byName.non_cash_sales.ledger, 36000);
    assert.equal(byName.cash_in_total.ledger, 5000);
    assert.equal(byName.cash_out_total.ledger, 15000);
    assert.equal(byName.transaction_count.ledger, 2);
    assert.equal(
      byName.expected_cash.ledger,
      150000 + 18000 + 5000 - 15000,
    );
    await actAs(db, ids.cashier);
  });

  await t.test('selisih kas tutup shift dicatat sebagai cash_variance', async () => {
    await closeShiftV3(db, shiftId, {
      closingCash: 157000,
      differenceReason: 'Kurang 1000',
      key: 'fin-close-84',
    });

    const variance = (
      await db.query(
        `SELECT account, direction, amount, cash_impact, source_type
         FROM public.financial_ledger_entries
         WHERE source_type = 'shift_close';`,
      )
    ).rows[0];
    assert.equal(variance.account, 'cash_variance');
    assert.equal(variance.direction, 'out');
    assert.equal(variance.amount, 1000);
    assert.equal(variance.cash_impact, -1000);

    await actAs(db, ids.owner);
    const reconciliation = await db.query(
      `SELECT public.get_shift_ledger_reconciliation($1) AS payload;`,
      [shiftId],
    );
    assert.equal(reconciliation.rows[0].payload.balanced, true);
  });

  await t.test('backfill dry-run tidak menulis apa pun', async () => {
    const before = (await ledgerRows(db, ids.store)).length;
    const dry = await db.query(
      `SELECT public.backfill_financial_ledger(NULL, TRUE) AS payload;`,
    );
    assert.equal(dry.rows[0].payload.dry_run, true);
    assert.equal(dry.rows[0].payload.applied.entries, 0);
    const after = (await ledgerRows(db, ids.store)).length;
    assert.equal(after, before);
  });
});

test('M2C backfill: idempoten dan tidak mengarang atribusi historis', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '85' });
  await actAs(db, ids.owner);

  // Transaksi historis tanpa register/shift: dibuat langsung dengan status
  // completed agar meniru data sebelum Phase 3. Trigger Enforce dimatikan
  // sementara HANYA untuk menyiapkan fixture historis ini.
  await db.exec(
    `ALTER TABLE public.transactions
       DISABLE TRIGGER trg_enforce_phase3_transaction_context;`,
  );
  const legacy = await db.query(
    `INSERT INTO public.transactions
       (invoice_number, subtotal, discount_amount, tax_amount, total_amount,
        payment_method, cashier_id, store_id, status, created_at)
     VALUES ('INV-HIST-85', 12000, 0, 0, 12000, 'Cash', $1, $2,
             'completed', NOW() - INTERVAL '2 days')
     RETURNING id;`,
    [ids.cashier, ids.store],
  );
  await db.exec(
    `ALTER TABLE public.transactions
       ENABLE TRIGGER trg_enforce_phase3_transaction_context;`,
  );

  await t.test('transaksi historis tidak mendapat register/shift karangan', async () => {
    const row = (
      await db.query(
        `SELECT register_id, shift_id, account, amount
         FROM public.financial_ledger_entries
         WHERE source_id = $1 AND source_type = 'sale';`,
        [legacy.rows[0].id],
      )
    ).rows;
    assert.equal(row.length, 2);
    assert.equal(
      row.every((entry) => entry.register_id === null && entry.shift_id === null),
      true,
    );
  });

  await t.test('backfill dua kali tidak menggandakan entri', async () => {
    // Hapus dulu entri yang dibuat trigger supaya backfill benar-benar bekerja.
    await db.exec(`ALTER TABLE public.financial_ledger_entries DISABLE TRIGGER trg_financial_ledger_immutable;`);
    await db.query(
      `DELETE FROM public.financial_ledger_entries WHERE source_id = $1;`,
      [legacy.rows[0].id],
    );
    await db.exec(`ALTER TABLE public.financial_ledger_entries ENABLE TRIGGER trg_financial_ledger_immutable;`);

    const first = await db.query(
      `SELECT public.backfill_financial_ledger($1, FALSE) AS payload;`,
      [ids.store],
    );
    assert.equal(first.rows[0].payload.dry_run, false);
    const afterFirst = (await ledgerRows(db, ids.store)).length;
    assert.ok(first.rows[0].payload.applied.entries >= 2);

    const second = await db.query(
      `SELECT public.backfill_financial_ledger($1, FALSE) AS payload;`,
      [ids.store],
    );
    assert.equal(second.rows[0].payload.applied.entries, 0);
    assert.equal((await ledgerRows(db, ids.store)).length, afterFirst);
    assert.equal(
      Object.values(second.rows[0].payload.pending).every((value) => value === 0),
      true,
    );
  });

  await t.test('backfill membalik transaksi void historis dengan net nol', async () => {
    const voided = await db.query(
      `INSERT INTO public.transactions
         (invoice_number, subtotal, discount_amount, tax_amount, total_amount,
          payment_method, cashier_id, store_id, status, created_at,
          voided_at, voided_by, void_reason)
       VALUES ('INV-HIST-VOID-85', 5000, 0, 0, 5000, 'Cash', $1, $2,
               'voided', NOW() - INTERVAL '3 days',
               NOW() - INTERVAL '3 days', $3, 'Salah input')
       RETURNING id;`,
      [ids.cashier, ids.store, ids.owner],
    );

    await db.query(
      `SELECT public.backfill_financial_ledger($1, FALSE);`,
      [ids.store],
    );

    const rows = (
      await db.query(
        `SELECT account, direction, amount
         FROM public.financial_ledger_entries
         WHERE source_id = $1;`,
        [voided.rows[0].id],
      )
    ).rows;
    const sale = rows.filter((row) => row.direction === 'in');
    const reversal = rows.filter((row) => row.direction === 'out');
    assert.equal(sale.length, 2);
    assert.equal(reversal.length, 2);
    for (const account of ['sales_revenue', 'payment_receipt']) {
      const debit = sale.find((row) => row.account === account).amount;
      const credit = reversal.find((row) => row.account === account).amount;
      assert.equal(debit, credit);
    }
  });
});

test('M3 laporan: batas tanggal Asia/Jakarta half-open', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '86' });
  await actAs(db, ids.cashier);
  const shift = await openDefaultRegisterShift(db, ids, { key: 'fin-open-86' });
  const shiftId = shift.rows[0].payload.id;

  // 2026-06-01 23:59 WIB == 2026-06-01T16:59Z
  // 2026-06-02 00:01 WIB == 2026-06-01T17:01Z
  for (const [invoice, createdAt] of [
    ['INV-JKT-LATE', '2026-06-01T16:59:00Z'],
    ['INV-JKT-EARLY', '2026-06-01T17:01:00Z'],
  ]) {
    await db.query(
      `INSERT INTO public.transactions
         (invoice_number, subtotal, discount_amount, tax_amount, total_amount,
          payment_method, cashier_id, store_id, status, created_at,
          register_id, shift_id)
       VALUES ($1, 10000, 0, 0, 10000, 'Cash', $2, $3, 'completed',
               $4::timestamptz, $3, $5);`,
      [invoice, ids.cashier, ids.store, createdAt, shiftId],
    );
  }

  await actAs(db, ids.owner);
  const dayOne = await report(db, '2026-06-01', '2026-06-01');
  assert.equal(dayOne.totals.net_sales, 10000);
  assert.equal(dayOne.totals.transaction_count, 1);
  assert.equal(dayOne.daily.length, 1);
  assert.equal(dayOne.daily[0].date, '2026-06-01');

  const dayTwo = await report(db, '2026-06-02', '2026-06-02');
  assert.equal(dayTwo.totals.net_sales, 10000);
  assert.equal(dayTwo.daily[0].date, '2026-06-02');

  const both = await report(db, '2026-06-01', '2026-06-02');
  assert.equal(both.totals.net_sales, 20000);
  assert.equal(both.daily.length, 2);
  assert.deepEqual(
    both.daily.map((row) => row.net_sales),
    [10000, 10000],
  );
});

test('M3 laporan: filter register/shift/metode dan rentang harian lengkap', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '87' });
  await actAs(db, ids.cashier);
  const shift = await openDefaultRegisterShift(db, ids, {
    openingCash: 50000,
    key: 'fin-open-87',
  });
  const shiftId = shift.rows[0].payload.id;
  await sale(db, ids, { method: 'Cash', qty: 1, key: 'fin-87-cash' });
  await sale(db, ids, { method: 'EDC', qty: 2, key: 'fin-87-edc' });

  const day = await jakartaToday(db);
  await actAs(db, ids.owner);
  const all = await report(db, day, day);
  assert.equal(all.totals.net_sales, 3 * KOPI_HARGA);
  assert.equal(all.totals.cash_receipts, KOPI_HARGA);
  assert.equal(all.totals.non_cash_receipts, 2 * KOPI_HARGA);
  assert.equal(all.meta.expenses_included, true);
  assert.equal(all.daily.length, 1);

  const cashOnly = await report(db, day, day, `, 'store', NULL, NULL, NULL, 'Cash'`);
  assert.equal(cashOnly.totals.net_sales, KOPI_HARGA);
  assert.equal(cashOnly.totals.non_cash_receipts, 0);
  assert.deepEqual(
    cashOnly.payment_methods.map((row) => row.method),
    ['Cash'],
  );

  const byShift = await report(db, day, day, `, 'store', NULL, NULL, '${shiftId}'`);
  assert.equal(byShift.totals.net_sales, 3 * KOPI_HARGA);
  assert.equal(byShift.meta.shift_id, shiftId);

  const multiDay = await report(db, '2026-01-01', '2026-01-05');
  assert.equal(multiDay.daily.length, 5);
  assert.equal(
    multiDay.daily.every((row) => row.net_sales === 0),
    true,
    'hari tanpa transaksi tetap muncul dengan nol',
  );
  assert.equal(multiDay.reconciliation.balanced, true);

  // M2D menyimpan atribusi shift/register untuk semua sumber pengeluaran.
  await actAs(db, ids.cashier);
  await addExpense(db, ids, 4000);
  await actAs(db, ids.owner);
  const withExpense = await report(db, day, day);
  assert.equal(withExpense.totals.expenses, 4000);
  assert.equal(withExpense.totals.operating_result, 3 * KOPI_HARGA - 4000);
  const shiftOnly = await report(db, day, day, `, 'store', NULL, NULL, '${shiftId}'`);
  assert.equal(shiftOnly.meta.expenses_included, true);
  assert.equal(shiftOnly.meta.expenses_scope, 'shift_filtered');
  assert.equal(shiftOnly.totals.expenses, 4000);
  assert.equal(shiftOnly.expenses.length, 1);
});

test('M3 laporan: Rekap Kas memakai definisi angka yang sama', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '88' });
  await actAs(db, ids.cashier);
  await openDefaultRegisterShift(db, ids, { key: 'fin-open-88' });
  await sale(db, ids, { qty: 2, key: 'fin-88-sale' });

  const day = await addExpense(db, ids, 5000);

  await actAs(db, ids.owner);
  const payload = await db.query(
    `SELECT public.get_financial_day_summary($1::date) AS payload;`,
    [day],
  );
  const summary = payload.rows[0].payload;
  assert.equal(summary.date, day);
  assert.equal(summary.totals.net_sales, 36000);
  assert.equal(summary.totals.expenses, 5000);
  assert.equal(summary.totals.operating_result, 31000);
  assert.equal(summary.expenses.length, 1);
  assert.equal(summary.expenses[0].amount, 5000);
  assert.equal(summary.expenses[0].category_name, 'Operasional');

  // M2D menambah tiga angka sumber dana. Pengeluaran RPC ini non_drawer.
  const reportPayload = await report(db, day, day);
  assert.deepEqual(summary.totals, reportPayload.totals);
  assert.equal(summary.totals.drawer_expenses, 0);
  assert.equal(summary.totals.non_drawer_expenses, 5000);
  assert.equal(
    summary.totals.cash_remaining,
    reportPayload.totals.cash_receipts,
  );

  const daily = await db.query(
    `SELECT public.get_daily_summaries(3) AS payload;`,
  );
  const today = daily.rows[0].payload.find((row) => row.date === day);
  assert.equal(today.total_income, 36000);
  assert.equal(today.total_discount, 0);
  assert.equal(today.gross_total, 36000);
  assert.equal(today.total_expenses, 5000);
  assert.equal(today.net_profit, 31000);
});

test('M3 izin & tenant: laporan ditolak lintas cabang dan tanpa reports.view', async (t) => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '89' });
  const b = await seedStore(db, { suffix: '90' });

  await actAs(db, a.cashier);
  await openDefaultRegisterShift(db, a, { key: 'fin-open-89' });
  await sale(db, a, { qty: 1, key: 'fin-89-sale' });
  const day = await jakartaToday(db);

  await t.test('kasir tanpa reports.view ditolak', async () => {
    await expectError(
      () => report(db, day, day),
      /reports\.view/i,
    );
    await expectError(
      () => db.query(`SELECT public.get_financial_day_summary($1::date);`, [day]),
      /reports\.view/i,
    );
  });

  await t.test('pemilik cabang lain tidak bisa membaca cabang ini', async () => {
    await actAs(db, b.owner);
    await expectError(
      () => report(db, day, day, `, 'store', '${a.store}'`),
      /Akses ditolak|reports\.view/i,
    );
    const own = await report(db, day, day);
    assert.equal(own.totals.net_sales, 0, 'laporan cabang sendiri tetap kosong');
    assert.deepEqual(own.meta.store_ids, [b.store]);
  });

  await t.test('RLS ledger menyembunyikan baris tenant lain', async () => {
    await db.exec(`
      SET ROLE authenticated;
      SELECT set_config('request.jwt.claim.sub', '${b.owner}', false);
    `);
    try {
      const rows = await db.query(
        `SELECT count(*)::int AS total FROM public.financial_ledger_entries;`,
      );
      assert.equal(rows.rows[0].total, 0);
    } finally {
      await db.exec('RESET ROLE;');
    }

    await db.exec(`
      SET ROLE authenticated;
      SELECT set_config('request.jwt.claim.sub', '${a.owner}', false);
    `);
    try {
      const rows = await db.query(
        `SELECT count(*)::int AS total FROM public.financial_ledger_entries;`,
      );
      assert.ok(rows.rows[0].total > 0);
      await expectError(
        () =>
          db.query(
            `UPDATE public.financial_ledger_entries SET amount = 1;`,
          ),
        /permission denied|append-only/i,
      );
      await expectError(
        () =>
          db.query(
            `INSERT INTO public.financial_ledger_entries
               (store_id, entry_group_id, source_type, source_id, account,
                direction, amount, occurred_at, idempotency_key)
             VALUES ($1, gen_random_uuid(), 'sale', gen_random_uuid(),
                     'sales_revenue', 'in', 1, NOW(), 'bypass');`,
            [a.store],
          ),
        /permission denied|row-level security/i,
      );
    } finally {
      await db.exec('RESET ROLE;');
    }
  });
});
