// PK-04a Fase A: penegakan role di server (S-06, S-07, S-08, S-09, S-14)
// plus bukti PIN untuk void transaksi (T8).
//
// Kontrak ada di docs/PK04A_DESIGN.md §3–§11. Semua test di bawah ini
// ditulis SEBELUM migration `20261118000000_phase2_14_role_enforcement.sql`
// ada; migration itulah yang membuatnya hijau.
//
// PGlite = PostgreSQL asli (WASM) lokal; tidak menyentuh project Supabase.
// PGlite berjalan sebagai superuser, sehingga `REVOKE` dan RLS TIDAK
// ditegakkan kecuali test berpindah role dengan `SET ROLE authenticated`.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

import {
  actAs,
  checkoutV2,
  createPhase2Database,
  expectError,
  grantPinProof,
  openDefaultRegisterShift,
  seedPin,
  seedStore,
} from './phase2_helpers.mjs';

const MIGRATION_FILE = '20261118000000_phase2_14_role_enforcement.sql';
const migrationsUrl = new URL('../migrations/', import.meta.url);
const KOPI = 18000;

/**
 * Grant klien yang ADA di hosted tetapi TIDAK ada di baseline PGlite.
 *
 * Supaya test `REVOKE` benar-benar merah sebelum migration (dan hijau
 * sesudahnya), tabel pengeluaran diberi grant penuh lebih dulu. `auth`
 * schema juga diberi USAGE karena hosted memilikinya, sementara baseline
 * test tidak — tanpa itu `auth.uid()` gagal di dalam `SET ROLE authenticated`
 * sehingga test akan merah karena sebab yang salah.
 */
async function grantHostedLikeAcl(db) {
  await db.exec(`
    GRANT USAGE ON SCHEMA auth TO authenticated;
    GRANT USAGE ON SCHEMA public TO authenticated;
    GRANT SELECT, INSERT, UPDATE, DELETE
      ON public.daily_expenses, public.expense_categories
      TO authenticated;
  `);
}

async function createDb(options = {}) {
  return createPhase2Database({
    ...options,
    beforeMigrations: async (db) => {
      await grantHostedLikeAcl(db);
      if (options.beforeMigrations) await options.beforeMigrations(db);
    },
  });
}

/** Jalankan aksi sebagai role `authenticated` dengan JWT tertentu. */
async function asAuthenticated(db, userId, action) {
  await db.exec(`
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '${userId}', false);
  `);
  try {
    return await action();
  } finally {
    await db.exec('RESET ROLE;');
  }
}

async function asAnon(db, action) {
  await db.exec('SET ROLE anon;');
  try {
    return await action();
  } finally {
    await db.exec('RESET ROLE;');
  }
}

async function openShift(db, ids, userId, openingCash, key) {
  await actAs(db, userId);
  const result = await openDefaultRegisterShift(db, ids, {
    openingCash,
    key,
  });
  return result.rows[0].payload;
}

async function sale(db, ids, key, options = {}) {
  await actAs(db, ids.cashier);
  const result = await checkoutV2(db, ids, {
    key,
    items: [{ product_id: ids.productTracked, quantity: 1 }],
    ...options,
  });
  return result.rows[0].payload;
}

/** Kategori dibuat lewat RPC oleh pemilik (satu-satunya jalur tulis). */
async function categoryId(db, ids, name = 'Operasional') {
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
  category,
  amount,
  fundSource,
  key,
  description = 'Pengeluaran uji',
) {
  await actAs(db, userId);
  const result = await db.query(
    `SELECT public.record_expense_v1($1, $2, $3, $4, $5, NULL) AS payload;`,
    [category, amount, description, fundSource, key],
  );
  return result.rows[0].payload;
}

async function stock(db, productId) {
  const rows = await db.query(
    `SELECT current_stock FROM public.products WHERE id = $1;`,
    [productId],
  );
  return rows.rows[0].current_stock;
}

async function auditRows(db, action) {
  const rows = await db.query(
    `SELECT action, actor_id, target_id, detail
     FROM public.store_activity_log
     WHERE action = $1
     ORDER BY created_at;`,
    [action],
  );
  return rows.rows;
}

async function permissionRows(db) {
  const rows = await db.query(
    `SELECT role, permission FROM public.store_role_permissions
     ORDER BY role, permission;`,
  );
  return rows.rows;
}

// ── A. Pengeluaran (S-06) ───────────────────────────────────────────────────

test('PK-04a A: pengeluaran memakai izin expenses.record/expenses.manage', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '71' });
  await openShift(db, ids, ids.cashier, 100000, 'pk04a-open-71');
  const category = await categoryId(db, ids);

  await t.test('seed izin: kasir mencatat, hanya owner/manager mengelola', async () => {
    const rows = await permissionRows(db);
    const has = (role, permission) =>
      rows.some((r) => r.role === role && r.permission === permission);
    assert.equal(rows.length, 78, 'jumlah baris store_role_permissions');
    assert.equal(
      new Set(rows.map((r) => r.permission)).size,
      29,
      'jumlah izin unik',
    );
    assert.equal(has('owner', 'expenses.record'), true);
    assert.equal(has('owner', 'expenses.manage'), true);
    assert.equal(has('manager', 'expenses.record'), true);
    assert.equal(has('manager', 'expenses.manage'), true);
    assert.equal(has('cashier', 'expenses.record'), true);
    assert.equal(has('cashier', 'expenses.manage'), false);
    assert.equal(has('warehouse', 'expenses.record'), false);
    assert.equal(has('staff', 'expenses.record'), false);
  });

  await t.test('kasir boleh mencatat pengeluaran', async () => {
    const expense = await recordExpense(
      db,
      ids.cashier,
      category,
      5000,
      'non_drawer',
      'pk04a-exp-71a',
    );
    assert.equal(expense.amount, 5000);
    assert.equal(expense.fund_source, 'non_drawer');
  });

  await t.test('gudang dan staf ditolak mencatat pengeluaran', async () => {
    for (const [role, userId] of [
      ['gudang', ids.warehouse],
      ['staf', ids.staff],
    ]) {
      await expectError(
        () =>
          recordExpense(
            db,
            userId,
            category,
            1000,
            'non_drawer',
            `pk04a-exp-71-${role}`,
          ),
        /expenses\.record/,
      );
    }
  });

  await t.test('kasir tidak boleh menghapus pengeluaran', async () => {
    const expense = await recordExpense(
      db,
      ids.cashier,
      category,
      2000,
      'non_drawer',
      'pk04a-exp-71b',
    );
    await actAs(db, ids.cashier);
    await expectError(
      () => db.query(`SELECT public.delete_expense_v1($1);`, [expense.id]),
      /expenses\.manage/,
    );
  });

  await t.test('kasir tidak boleh membuat atau menghapus kategori', async () => {
    await actAs(db, ids.cashier);
    await expectError(
      () => db.query(`SELECT public.create_expense_category_v1('Kasir', NULL);`),
      /expenses\.manage/,
    );
    await expectError(
      () => db.query(`SELECT public.delete_expense_category_v1($1);`, [category]),
      /expenses\.manage/,
    );
  });

  await t.test('owner dan manager boleh menghapus pengeluaran hari ini', async () => {
    for (const [role, userId] of [
      ['owner', ids.owner],
      ['manager', ids.manager],
    ]) {
      const expense = await recordExpense(
        db,
        ids.cashier,
        category,
        3000,
        'non_drawer',
        `pk04a-exp-71-del-${role}`,
      );
      await actAs(db, userId);
      const result = await db.query(
        `SELECT public.delete_expense_v1($1) AS payload;`,
        [expense.id],
      );
      assert.equal(result.rows[0].payload.id, expense.id);
      assert.equal(result.rows[0].payload.amount, 3000);
    }
    const deleted = await auditRows(db, 'expense.deleted');
    assert.equal(deleted.length, 2);
    assert.equal(deleted[0].detail.amount, 3000);
    assert.equal(deleted[0].detail.category, 'Operasional');
  });

  await t.test('menghapus pengeluaran hari lain ditolak', async () => {
    // Baris kemarin tidak bisa dibuat lewat RPC (selalu hari ini) maupun INSERT
    // langsung (trigger memaksa hari ini), jadi fixture mematikan trigger
    // sementara — pola yang sama dipakai test lain untuk data historis.
    await db.exec(`ALTER TABLE public.daily_expenses DISABLE TRIGGER USER;`);
    const yesterday = (
      await db.query(
        `INSERT INTO public.daily_expenses
           (expense_date, category_id, amount, created_by, store_id, fund_source)
         VALUES (
           (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE - 1,
           $1, 4000, $2, $3, 'non_drawer'
         ) RETURNING id;`,
        [category, ids.owner, ids.store],
      )
    ).rows[0].id;
    await db.exec(`ALTER TABLE public.daily_expenses ENABLE TRIGGER USER;`);

    await actAs(db, ids.owner);
    await expectError(
      () => db.query(`SELECT public.delete_expense_v1($1);`, [yesterday]),
      /Hanya pengeluaran hari ini/,
    );
    const still = await db.query(
      `SELECT count(*)::int AS n FROM public.daily_expenses WHERE id = $1;`,
      [yesterday],
    );
    assert.equal(still.rows[0].n, 1, 'pengeluaran hari lain tidak terhapus');
  });

  await t.test('menghapus pengeluaran laci mengembalikan kas', async () => {
    const before = await db.query(
      `SELECT public.get_cash_shift_summary_v2(
         (SELECT id FROM public.cash_shifts WHERE store_id = $1 AND status = 'open')
       ) AS payload;`,
      [ids.store],
    );
    const expectedBefore = before.rows[0].payload.expected_cash;
    const cashInBefore = before.rows[0].payload.cash_in_total;
    const expense = await recordExpense(
      db,
      ids.cashier,
      category,
      6000,
      'drawer',
      'pk04a-exp-71-drawer',
    );
    await actAs(db, ids.owner);
    await db.query(`SELECT public.delete_expense_v1($1);`, [expense.id]);
    const after = await db.query(
      `SELECT public.get_cash_shift_summary_v2(
         (SELECT id FROM public.cash_shifts WHERE store_id = $1 AND status = 'open')
       ) AS payload;`,
      [ids.store],
    );
    assert.equal(after.rows[0].payload.expected_cash, expectedBefore);
    assert.equal(after.rows[0].payload.cash_in_total, cashInBefore + 6000);
    const refund = await db.query(
      `SELECT movement_type, amount FROM public.cash_shift_movements
       WHERE expense_id = $1 ORDER BY created_at;`,
      [expense.id],
    );
    assert.deepEqual(
      refund.rows.map((r) => r.movement_type),
      ['cash_out', 'cash_in'],
    );
  });

  await t.test('menghapus pengeluaran toko lain ditolak P0002', async () => {
    const other = await seedStore(db, { suffix: '72' });
    await openShift(db, other, other.cashier, 10000, 'pk04a-open-72');
    await actAs(db, other.owner);
    const otherCategory = await categoryId(db, other);
    const foreign = await recordExpense(
      db,
      other.cashier,
      otherCategory,
      1000,
      'non_drawer',
      'pk04a-exp-72-foreign',
    );
    await actAs(db, ids.owner);
    const error = await expectError(
      () => db.query(`SELECT public.delete_expense_v1($1);`, [foreign.id]),
      /tidak ditemukan/i,
    );
    assert.equal(error.code, 'P0002');
  });

  await t.test('hapus pengeluaran yang tidak ada ditolak P0002', async () => {
    await actAs(db, ids.owner);
    const error = await expectError(
      () =>
        db.query(
          `SELECT public.delete_expense_v1('00000000-0000-0000-0000-00000000dead');`,
        ),
      /tidak ditemukan/i,
    );
    assert.equal(error.code, 'P0002');
  });

  await t.test('kasir hanya melihat pengeluaran yang ia catat', async () => {
    const own = await recordExpense(
      db,
      ids.cashier,
      category,
      1111,
      'non_drawer',
      'pk04a-exp-71-own',
    );
    await actAs(db, ids.owner);
    const { rows: [second] } = await db.query(
      `SELECT public.create_register('REG-02', 'Laci Manajer') AS payload;`,
    );
    await actAs(db, ids.manager);
    await openDefaultRegisterShift(db, ids, { registerId: second.payload.id });
    const managerExpense = await recordExpense(
      db,
      ids.manager,
      category,
      2222,
      'non_drawer',
      'pk04a-exp-71-manager',
    );

    const visibleToCashier = await asAuthenticated(db, ids.cashier, async () => {
      const rows = await db.query(
        `SELECT id, amount FROM public.daily_expenses ORDER BY amount;`,
      );
      return rows.rows;
    });
    const amounts = visibleToCashier.map((r) => r.amount);
    assert.ok(amounts.includes(1111), 'pengeluaran sendiri terlihat');
    assert.ok(!amounts.includes(2222), 'pengeluaran manajer tidak terlihat');

    const owners = await db.query(
      `SELECT id, created_by FROM public.daily_expenses
       WHERE id IN ($1, $2);`,
      [own.id, managerExpense.id],
    );
    const byId = Object.fromEntries(owners.rows.map((r) => [r.id, r.created_by]));
    assert.equal(byId[own.id], ids.cashier);
    assert.equal(byId[managerExpense.id], ids.manager);

    const visibleToManager = await asAuthenticated(db, ids.manager, async () => {
      const rows = await db.query(
        `SELECT id, amount FROM public.daily_expenses ORDER BY amount;`,
      );
      return rows.rows;
    });
    assert.ok(
      visibleToManager.some((r) => r.amount === 1111),
      'manajer melihat seluruh pengeluaran toko',
    );
  });

  await t.test('RLS pengeluaran dan kategori menyala', async () => {
    const rows = await db.query(
      `SELECT relname, relrowsecurity FROM pg_class
       WHERE relname IN ('daily_expenses', 'expense_categories')
       ORDER BY relname;`,
    );
    assert.deepEqual(rows.rows, [
      { relname: 'daily_expenses', relrowsecurity: true },
      { relname: 'expense_categories', relrowsecurity: true },
    ]);
  });

  await t.test('INSERT dan DELETE langsung ditolak authenticated', async () => {
    await asAuthenticated(db, ids.cashier, async () => {
      await expectError(
        () =>
          db.query(
            `INSERT INTO public.daily_expenses
               (expense_date, category_id, amount, created_by, store_id)
             VALUES (CURRENT_DATE, $1, 100, $2, $3);`,
            [category, ids.cashier, ids.store],
          ),
        /permission denied/i,
      );
      await expectError(
        () => db.query(`DELETE FROM public.daily_expenses WHERE id = $1;`, [
          '00000000-0000-0000-0000-00000000dead',
        ]),
        /permission denied/i,
      );
      await expectError(
        () =>
          db.query(
            `INSERT INTO public.expense_categories (name, store_id)
             VALUES ('Langsung', $1);`,
            [ids.store],
          ),
        /permission denied/i,
      );
      await expectError(
        () => db.query(`DELETE FROM public.expense_categories WHERE id = $1;`, [
          category,
        ]),
        /permission denied/i,
      );
    });
    await asAnon(db, async () => {
      await expectError(
        () => db.query(`SELECT count(*)::int FROM public.daily_expenses;`),
        /permission denied/i,
      );
    });
  });

  await t.test('kategori: buat dan hapus lewat RPC, store_id terisi', async () => {
    await actAs(db, ids.manager);
    const created = await db.query(
      `SELECT public.create_expense_category_v1('Bahan Baku', 'box') AS payload;`,
    );
    const row = await db.query(
      `SELECT name, icon, store_id FROM public.expense_categories WHERE id = $1;`,
      [created.rows[0].payload.id],
    );
    assert.deepEqual(row.rows[0], {
      name: 'Bahan Baku',
      icon: 'box',
      store_id: ids.store,
    });
    const logs = (await auditRows(db, 'expense_category.created')).filter(
      (r) => r.detail.name === 'Bahan Baku',
    );
    assert.equal(logs.length, 1);
    assert.equal(logs[0].detail.name, 'Bahan Baku');

    await db.query(
      `SELECT public.delete_expense_category_v1($1);`,
      [created.rows[0].payload.id],
    );
    const gone = await db.query(
      `SELECT count(*)::int AS n FROM public.expense_categories WHERE id = $1;`,
      [created.rows[0].payload.id],
    );
    assert.equal(gone.rows[0].n, 0);
    const deletedLogs = await auditRows(db, 'expense_category.deleted');
    assert.equal(deletedLogs.length, 1);
    assert.equal(deletedLogs[0].detail.name, 'Bahan Baku');
  });

  await t.test('kategori: nama kosong ditolak dan kategori terpakai tidak bisa dihapus', async () => {
    await actAs(db, ids.owner);
    await expectError(
      () => db.query(`SELECT public.create_expense_category_v1('   ', NULL);`),
      /Nama kategori/i,
    );
    const used = await recordExpense(
      db,
      ids.cashier,
      category,
      1500,
      'non_drawer',
      'pk04a-exp-71-used',
    );
    assert.ok(used.id);
    await actAs(db, ids.owner);
    await expectError(
      () => db.query(`SELECT public.delete_expense_category_v1($1);`, [category]),
      /foreign key|violates/i,
    );
  });

  await t.test('grant RPC pengeluaran: authenticated boleh, anon ditolak', async () => {
    const grants = await db.query(
      `SELECT
         has_function_privilege('authenticated',
           'public.delete_expense_v1(uuid)', 'EXECUTE') AS del_auth,
         has_function_privilege('anon',
           'public.delete_expense_v1(uuid)', 'EXECUTE') AS del_anon,
         has_function_privilege('authenticated',
           'public.create_expense_category_v1(text,text)', 'EXECUTE') AS create_auth,
         has_function_privilege('anon',
           'public.create_expense_category_v1(text,text)', 'EXECUTE') AS create_anon,
         has_function_privilege('authenticated',
           'public.delete_expense_category_v1(uuid)', 'EXECUTE') AS delcat_auth;`,
    );
    assert.deepEqual(grants.rows[0], {
      del_auth: true,
      del_anon: false,
      create_auth: true,
      create_anon: false,
      delcat_auth: true,
    });
  });
});

// ── B. Diskon & bebas pajak (pos.discount) ──────────────────────────────────

test('PK-04a B: diskon dan bebas pajak memerlukan pos.discount', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '73' });
  await openShift(db, ids, ids.cashier, 50000, 'pk04a-open-73');

  // Ketiga peran pemegang pos.sell (owner/manager/cashier) juga memegang
  // pos.discount, jadi kasus negatif dicapai dengan mencabut seed sementara.
  async function withoutDiscount(fn) {
    await db.query(
      `DELETE FROM public.store_role_permissions
       WHERE role = 'cashier' AND permission = 'pos.discount';`,
    );
    try {
      return await fn();
    } finally {
      await db.query(
        `INSERT INTO public.store_role_permissions (role, permission)
         VALUES ('cashier', 'pos.discount') ON CONFLICT DO NOTHING;`,
      );
    }
  }

  await t.test('diskon transaksi tanpa izin ditolak', async () => {
    await actAs(db, ids.cashier);
    await withoutDiscount(async () => {
      await expectError(
        () =>
          checkoutV2(db, ids, {
            key: 'pk04a-disc-73a',
            discountAmount: 2000,
          }),
        /pos\.discount/,
      );
    });
  });

  await t.test('diskon item tanpa izin ditolak', async () => {
    await actAs(db, ids.cashier);
    await withoutDiscount(async () => {
      await expectError(
        () =>
          checkoutV2(db, ids, {
            key: 'pk04a-disc-73b',
            items: [
              {
                product_id: ids.productTracked,
                quantity: 1,
                discount_amount: 1000,
              },
            ],
          }),
        /pos\.discount/,
      );
    });
  });

  await t.test('bebas pajak tanpa izin ditolak', async () => {
    await actAs(db, ids.cashier);
    await withoutDiscount(async () => {
      await expectError(
        () =>
          checkoutV2(db, ids, {
            key: 'pk04a-disc-73c',
            isTaxExempt: true,
            taxExemptReason: 'Hadiah',
          }),
        /pos\.discount/,
      );
    });
  });

  await t.test('diskon nol tetap boleh tanpa izin', async () => {
    await actAs(db, ids.cashier);
    await withoutDiscount(async () => {
      const payload = (
        await checkoutV2(db, ids, { key: 'pk04a-disc-73d' })
      ).rows[0].payload;
      assert.equal(payload.discount_amount, 0);
      assert.equal(payload.total_amount, KOPI);
    });
  });

  await t.test('kasir pemegang pos.discount boleh memberi diskon dan bebas pajak', async () => {
    await actAs(db, ids.cashier);
    const discounted = (
      await checkoutV2(db, ids, {
        key: 'pk04a-disc-73e',
        discountAmount: 3000,
      })
    ).rows[0].payload;
    assert.equal(discounted.discount_amount, 3000);
    assert.equal(discounted.total_amount, KOPI - 3000);

    const exempt = (
      await checkoutV2(db, ids, {
        key: 'pk04a-disc-73f',
        isTaxExempt: true,
        taxExemptReason: 'Sampel',
      })
    ).rows[0].payload;
    assert.equal(exempt.is_tax_exempt, true);
  });

  await t.test('regresi: diskon negatif tetap ditolak', async () => {
    await actAs(db, ids.cashier);
    await expectError(
      () =>
        checkoutV2(db, ids, {
          key: 'pk04a-disc-73g',
          discountAmount: -1,
        }),
      /negatif/i,
    );
  });

  await t.test('grant: internal checkout tidak dapat dipanggil klien', async () => {
    const rows = await db.query(
      `SELECT has_function_privilege(
         'authenticated',
         'public.create_transaction_with_items_internal(uuid,uuid,uuid,uuid,text,integer,text,uuid,jsonb,integer,boolean,text)',
         'EXECUTE'
       ) AS allowed;`,
    );
    assert.equal(rows.rows[0].allowed, false);
  });
});

// ── C. Harga produk (products.price.edit) ──────────────────────────────────

test('PK-04a C: ubah harga produk memerlukan products.price.edit', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '74' });

  await t.test('gudang ubah harga ditolak', async () => {
    await actAs(db, ids.warehouse);
    const error = await expectError(
      () =>
        db.query(`UPDATE public.products SET price = 20000 WHERE id = $1;`, [
          ids.productTracked,
        ]),
      /products\.price\.edit/,
    );
    assert.equal(error.code, '42501');
    assert.equal(await stock(db, ids.productTracked), 10);
    const price = await db.query(
      `SELECT price FROM public.products WHERE id = $1;`,
      [ids.productTracked],
    );
    assert.equal(price.rows[0].price, KOPI);
  });

  await t.test('gudang ubah nama produk tetap boleh', async () => {
    await actAs(db, ids.warehouse);
    await db.query(`UPDATE public.products SET name = 'Kopi Susu Gula' WHERE id = $1;`, [
      ids.productTracked,
    ]);
    const row = await db.query(
      `SELECT name, price FROM public.products WHERE id = $1;`,
      [ids.productTracked],
    );
    assert.equal(row.rows[0].name, 'Kopi Susu Gula');
    assert.equal(row.rows[0].price, KOPI);
  });

  await t.test('gudang boleh membuat produk baru dengan harga', async () => {
    await actAs(db, ids.warehouse);
    const created = await db.query(
      `INSERT INTO public.products
         (name, category, price, store_id, current_stock, track_stock)
       VALUES ('Teh Baru', 'Umum', 9000, $1, 0, FALSE)
       RETURNING id, price;`,
      [ids.store],
    );
    assert.equal(created.rows[0].price, 9000);
  });

  await t.test('owner dan manager boleh mengubah harga', async () => {
    for (const [role, userId, price] of [
      ['owner', ids.owner, 19000],
      ['manager', ids.manager, 20000],
    ]) {
      await actAs(db, userId);
      await db.query(`UPDATE public.products SET price = $1 WHERE id = $2;`, [
        price,
        ids.productTracked,
      ]);
      const row = await db.query(
        `SELECT price FROM public.products WHERE id = $1;`,
        [ids.productTracked],
      );
      assert.equal(row.rows[0].price, price, role);
    }
    const logs = await auditRows(db, 'product.price_changed');
    assert.equal(logs.length, 2);
    assert.deepEqual(logs[0].detail, {
      product_name: 'Kopi Susu Gula',
      old_price: 18000,
      new_price: 19000,
    });
    assert.deepEqual(logs[1].detail, {
      product_name: 'Kopi Susu Gula',
      old_price: 19000,
      new_price: 20000,
    });
  });

  await t.test('GUC etoong.product_price_rpc meloloskan RPC sah', async () => {
    await actAs(db, ids.warehouse);
    // Sesi test tidak punya transaksi pembungkus, jadi GUC disetel
    // non-lokal (RPC sah menyetelnya transaksi-lokal di dalam fungsinya).
    await db.exec(`SELECT set_config('etoong.product_price_rpc', 'on', FALSE);`);
    await db.query(`UPDATE public.products SET price = 21000 WHERE id = $1;`, [
      ids.productTracked,
    ]);
    await db.exec(`SELECT set_config('etoong.product_price_rpc', 'off', FALSE);`);
    const row = await db.query(
      `SELECT price FROM public.products WHERE id = $1;`,
      [ids.productTracked],
    );
    assert.equal(row.rows[0].price, 21000);
  });

  await t.test('harga beli (purchase_price) tidak dijaga', async () => {
    await actAs(db, ids.warehouse);
    await db.query(
      `UPDATE public.products SET purchase_price = 12000 WHERE id = $1;`,
      [ids.productTracked],
    );
    const row = await db.query(
      `SELECT purchase_price FROM public.products WHERE id = $1;`,
      [ids.productTracked],
    );
    assert.equal(row.rows[0].purchase_price, 12000);
  });

  await t.test('update tanpa perubahan harga tidak menulis audit', async () => {
    const before = (await auditRows(db, 'product.price_changed')).length;
    await actAs(db, ids.warehouse);
    await db.query(
      `UPDATE public.products SET price = 21000, name = 'Kopi Susu' WHERE id = $1;`,
      [ids.productTracked],
    );
    const after = (await auditRows(db, 'product.price_changed')).length;
    assert.equal(after, before, 'tidak ada audit bila harga tidak berubah');
  });

  await t.test('service_role/postgres tanpa auth.uid() tetap boleh', async () => {
    await actAs(db, null);
    await db.query(`UPDATE public.products SET price = 22000 WHERE id = $1;`, [
      ids.productTracked,
    ]);
    const row = await db.query(
      `SELECT price FROM public.products WHERE id = $1;`,
      [ids.productTracked],
    );
    assert.equal(row.rows[0].price, 22000);
  });
});

// ── D. Pajak (store.tax) ────────────────────────────────────────────────────

test('PK-04a D: ubah pajak toko memerlukan store.tax', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '75' });

  await t.test('manager ubah tax_rate ditolak', async () => {
    await actAs(db, ids.manager);
    const error = await expectError(
      () =>
        db.query(
          `UPDATE public.stores SET tax_enabled = TRUE, tax_rate = 10 WHERE id = $1;`,
          [ids.store],
        ),
      /store\.tax/,
    );
    assert.equal(error.code, '42501');
    const row = await db.query(
      `SELECT tax_enabled, tax_rate FROM public.stores WHERE id = $1;`,
      [ids.store],
    );
    assert.equal(row.rows[0].tax_enabled, false);
  });

  await t.test('owner boleh mengubah pajak dan menulis audit', async () => {
    await actAs(db, ids.owner);
    await db.query(
      `UPDATE public.stores SET tax_enabled = TRUE, tax_rate = 11 WHERE id = $1;`,
      [ids.store],
    );
    const row = await db.query(
      `SELECT tax_enabled, tax_rate::float8 AS tax_rate
       FROM public.stores WHERE id = $1;`,
      [ids.store],
    );
    assert.deepEqual(row.rows[0], { tax_enabled: true, tax_rate: 11 });
    const logs = await auditRows(db, 'store.settings_updated');
    assert.equal(logs.length, 1);
    assert.ok(logs[0].detail.changed.includes('tax_rate'));
    assert.equal(Number(logs[0].detail.new.tax_rate), 11);
  });

  await t.test('ubah nama toko tidak terpengaruh guard pajak', async () => {
    await actAs(db, ids.manager);
    await db.query(`UPDATE public.stores SET name = 'Toko 75 Baru' WHERE id = $1;`, [
      ids.store,
    ]);
    const row = await db.query(
      `SELECT name FROM public.stores WHERE id = $1;`,
      [ids.store],
    );
    assert.equal(row.rows[0].name, 'Toko 75 Baru');
    const logs = await auditRows(db, 'store.settings_updated');
    assert.equal(logs.length, 2, 'audit kedua untuk perubahan nama');
  });

  await t.test('tidak ada audit bila tidak ada kolom yang berubah', async () => {
    const before = (await auditRows(db, 'store.settings_updated')).length;
    await actAs(db, ids.owner);
    await db.query(`UPDATE public.stores SET name = 'Toko 75 Baru' WHERE id = $1;`, [
      ids.store,
    ]);
    const after = (await auditRows(db, 'store.settings_updated')).length;
    assert.equal(after, before);
  });

  await t.test('tanpa auth.uid() (service_role/restore) tetap boleh', async () => {
    await actAs(db, null);
    await db.query(
      `UPDATE public.stores SET tax_enabled = FALSE, tax_rate = 0 WHERE id = $1;`,
      [ids.store],
    );
    const row = await db.query(
      `SELECT tax_enabled, tax_rate::float8 AS tax_rate
       FROM public.stores WHERE id = $1;`,
      [ids.store],
    );
    assert.deepEqual(row.rows[0], { tax_enabled: false, tax_rate: 0 });
  });
});

// ── E. Rekap absensi (attendance.report) ───────────────────────────────────

test('PK-04a E: rekap absensi lewat policy hari ini', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '76' });
  const org = (
    await db.query(`SELECT organization_id FROM public.stores WHERE id = $1;`, [
      ids.store,
    ])
  ).rows[0].organization_id;

  async function addEmployee(name) {
    await actAs(db, ids.owner);
    const created = await db.query(
      `SELECT public.create_employee($1, '246810') AS payload;`,
      [name],
    );
    return created.rows[0].payload;
  }

  async function insertAttendance(employeeId, dayOffset) {
    await db.query(
      `INSERT INTO public.attendance_records
         (employee_id, store_id, clock_in, date, organization_id, status)
       VALUES ($1, $2, now() + ($3 || ' days')::interval,
               (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE + $3::int,
               $4, 'Hadir');`,
      [employeeId, ids.store, String(dayOffset), org],
    );
  }

  const employee = await addEmployee('Budi Rekap');
  await insertAttendance(employee.id, 0);
  await insertAttendance(employee.id, -1);

  await t.test('kasir boleh membaca absensi hari ini', async () => {
    const rows = await asAuthenticated(db, ids.cashier, async () => {
      const result = await db.query(
        `SELECT count(*)::int AS n FROM public.attendance_records;`,
      );
      return result.rows[0].n;
    });
    assert.equal(rows, 1, 'hanya baris hari ini');
  });

  await t.test('kasir tidak melihat riwayat kemarin', async () => {
    const rows = await asAuthenticated(db, ids.cashier, async () => {
      const result = await db.query(
        `SELECT date::text AS day FROM public.attendance_records ORDER BY date;`,
      );
      return result.rows.map((r) => r.day);
    });
    const today = (
      await db.query(
        `SELECT (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE::text AS day;`,
      )
    ).rows[0].day;
    assert.deepEqual(rows, [today]);
  });

  await t.test('manager dan staf hari ini boleh, manager kemarin boleh', async () => {
    const managerToday = await asAuthenticated(db, ids.manager, async () => {
      const result = await db.query(
        `SELECT count(*)::int AS n FROM public.attendance_records;`,
      );
      return result.rows[0].n;
    });
    assert.equal(managerToday, 2, 'manager memegang attendance.report');

    const staffToday = await asAuthenticated(db, ids.staff, async () => {
      const result = await db.query(
        `SELECT count(*)::int AS n FROM public.attendance_records;`,
      );
      return result.rows[0].n;
    });
    assert.equal(staffToday, 1, 'staf hanya hari ini');
  });

  await t.test('policy attendance menyebut attendance.report', async () => {
    const rows = await db.query(
      `SELECT qual FROM pg_policies
       WHERE schemaname = 'public'
         AND tablename = 'attendance_records'
         AND policyname = 'PK03 attendance view';`,
    );
    assert.equal(rows.rows.length, 1);
    assert.match(rows.rows[0].qual, /attendance\.report/);
    assert.match(rows.rows[0].qual, /attendance\.view/);
  });

  await t.test('grant SELECT absensi tetap ada', async () => {
    const rows = await db.query(
      `SELECT has_table_privilege('authenticated','public.attendance_records','SELECT') AS sel;`,
    );
    assert.equal(rows.rows[0].sel, true);
  });

  await t.test('absensi tetap tidak bisa ditulis klien', async () => {
    await asAuthenticated(db, ids.cashier, async () => {
      await expectError(
        () =>
          db.query(
            `INSERT INTO public.attendance_records (employee_id, store_id)
             VALUES ($1, $2);`,
            [employee.id, ids.store],
          ),
        /permission denied/i,
      );
    });
  });
});

// ── F. Register (S-09) ─────────────────────────────────────────────────────

test('PK-04a F: mutasi register memerlukan store.settings', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '77' });

  await t.test('manager ditolak membuat register', async () => {
    await actAs(db, ids.manager);
    const error = await expectError(
      () => db.query(`SELECT public.create_register('R2', 'Register 2');`),
      /store\.settings/,
    );
    assert.equal(error.code, '42501');
  });

  await t.test('manager ditolak mengubah dan menonaktifkan register', async () => {
    await actAs(db, ids.owner);
    const created = await db.query(
      `SELECT public.create_register('R3', 'Register 3') AS payload;`,
    );
    const registerId = created.rows[0].payload.id;

    await actAs(db, ids.manager);
    await expectError(
      () =>
        db.query(
          `SELECT public.update_register($1, 'R3', 'Register Tiga');`,
          [registerId],
        ),
      /store\.settings/,
    );
    await expectError(
      () =>
        db.query(
          `SELECT public.set_register_active($1, FALSE, 'Perawatan');`,
          [registerId],
        ),
      /store\.settings/,
    );
  });

  await t.test('owner boleh membuat dan menonaktifkan register', async () => {
    await actAs(db, ids.owner);
    const created = await db.query(
      `SELECT public.create_register('R4', 'Register 4') AS payload;`,
    );
    const registerId = created.rows[0].payload.id;
    await db.query(
      `SELECT public.set_register_active($1, FALSE, 'Perawatan');`,
      [registerId],
    );
    const row = await db.query(
      `SELECT is_active FROM public.registers WHERE id = $1;`,
      [registerId],
    );
    assert.equal(row.rows[0].is_active, false);
  });

  await t.test('kasir tetap boleh melihat register dan membuka shift', async () => {
    await actAs(db, ids.cashier);
    const list = await db.query(
      `SELECT public.list_authorized_registers() AS payload;`,
    );
    assert.ok(Array.isArray(list.rows[0].payload));
    assert.ok(list.rows[0].payload.length >= 1);

    const shift = await openDefaultRegisterShift(db, ids, {
      openingCash: 10000,
      key: 'pk04a-open-77',
    });
    assert.equal(shift.rows[0].payload.status, 'open');
  });
});

// ── G. staff.manage dan D-08 ───────────────────────────────────────────────

test('PK-04a G: Manajer mengelola staf dengan batas target', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '78' });
  const extra = {
    secondManager: '00000000-0000-0000-0000-000000000578',
    secondCashier: '00000000-0000-0000-0000-000000000678',
  };

  async function addUser(id, email, role) {
    await db.query(
      `INSERT INTO auth.users (id, email, email_confirmed_at)
       VALUES ($1, $2, NOW()) ON CONFLICT (id) DO NOTHING;`,
      [id, email],
    );
    await db.query(
      `INSERT INTO public.profiles (id, full_name, email, store_id)
       VALUES ($1, $2, $3, $4) ON CONFLICT (id) DO NOTHING;`,
      [id, email, email, ids.store],
    );
    if (role) {
      await db.query(
        `INSERT INTO public.store_members (store_id, user_id, role, is_active)
         VALUES ($1, $2, $3, TRUE)
         ON CONFLICT (store_id, user_id) DO UPDATE
           SET role = EXCLUDED.role, is_active = TRUE;`,
        [ids.store, id, role],
      );
    }
    return id;
  }

  await addUser(extra.secondManager, 'manager-78b@example.com', 'manager');
  await addUser(extra.secondCashier, 'cashier-78b@example.com', 'cashier');

  await t.test('seed: manager sekarang memegang staff.manage', async () => {
    const rows = await db.query(
      `SELECT has_store_permission($1, 'staff.manage') AS manage;`,
      [ids.store],
    );
    await actAs(db, ids.manager);
    const own = await db.query(
      `SELECT public.has_store_permission($1, 'staff.manage') AS manage;`,
      [ids.store],
    );
    assert.equal(own.rows[0].manage, true);
    assert.equal(rows.rows[0].manage, false, 'sebelum actAs tidak ada aktor');
  });

  await t.test('manager boleh menambah kasir', async () => {
    await actAs(db, ids.manager);
    const result = await db.query(
      `SELECT public.upsert_store_member('staff-78@example.com', 'cashier') AS payload;`,
    );
    assert.equal(result.rows[0].payload.role, 'cashier');
    const log = (await auditRows(db, 'member.role_set')).at(-1);
    assert.equal(log.detail.actor_role, 'manager');
  });

  await t.test('manager tidak boleh menambah atau menaikkan ke manager', async () => {
    await actAs(db, ids.manager);
    const error = await expectError(
      () =>
        db.query(
          `SELECT public.upsert_store_member('staff-78@example.com', 'manager');`,
        ),
      /Manajer tidak berwenang/,
    );
    assert.equal(error.code, '42501');
  });

  await t.test('manager tidak boleh mengubah peran target manager', async () => {
    await actAs(db, ids.manager);
    await expectError(
      () =>
        db.query(
          `SELECT public.upsert_store_member('manager-78b@example.com', 'cashier');`,
        ),
      /Manajer tidak berwenang/,
    );
  });

  await t.test('manager tidak boleh menonaktifkan manager atau owner', async () => {
    await actAs(db, ids.manager);
    await expectError(
      () => db.query(`SELECT public.deactivate_store_member($1);`, [
        extra.secondManager,
      ]),
      /Manajer tidak berwenang/,
    );
    await expectError(
      () => db.query(`SELECT public.deactivate_store_member($1);`, [ids.owner]),
      /Manajer tidak berwenang/,
    );
  });

  await t.test('manager boleh menonaktifkan kasir', async () => {
    await actAs(db, ids.manager);
    await db.query(`SELECT public.deactivate_store_member($1);`, [
      extra.secondCashier,
    ]);
    const row = await db.query(
      `SELECT is_active FROM public.store_members
       WHERE store_id = $1 AND user_id = $2;`,
      [ids.store, extra.secondCashier],
    );
    assert.equal(row.rows[0].is_active, false);
    const log = (await auditRows(db, 'member.deactivated')).at(-1);
    assert.equal(log.detail.actor_role, 'manager');
  });

  await t.test('manager tidak bisa menaikkan peran sendiri', async () => {
    await actAs(db, ids.manager);
    await expectError(
      () =>
        db.query(
          `SELECT public.upsert_store_member('manager-78@example.com', 'cashier');`,
        ),
      /sendiri/,
    );
  });

  await t.test('owner tetap boleh mengelola manager', async () => {
    await actAs(db, ids.owner);
    const result = await db.query(
      `SELECT public.upsert_store_member('manager-78b@example.com', 'manager') AS payload;`,
    );
    assert.equal(result.rows[0].payload.role, 'manager');
  });

  await t.test('RPC karyawan memakai staff.manage', async () => {
    const rows = await db.query(
      `SELECT p.proname, pg_get_functiondef(p.oid) AS def
       FROM pg_proc p
       JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname = 'public'
         AND p.proname IN (
           'create_employee', 'set_employee_pin', 'assign_employee_branch',
           'reset_user_pin'
         )
       ORDER BY p.proname;`,
    );
    const byName = Object.fromEntries(rows.rows.map((r) => [r.proname, r.def]));
    assert.match(byName.create_employee, /staff\.manage/);
    assert.match(byName.set_employee_pin, /staff\.manage/);
    assert.match(byName.assign_employee_branch, /staff\.manage/);
    assert.match(
      byName.reset_user_pin,
      /attendance\.manage/,
      'D-13: reset_user_pin tetap attendance.manage',
    );
  });

  await t.test('reset_user_pin tetap dibatasi peran target', async () => {
    await actAs(db, ids.manager);
    await seedPin(db, ids.manager, '135790');
    await grantPinProof(db, ids.manager, 'reset_pin');
    await expectError(
      () =>
        db.query(`SELECT public.reset_user_pin($1, '246813');`, [
          extra.secondManager,
        ]),
      /Tidak berwenang mereset PIN/,
    );
  });
});

// ── H. Void + bukti PIN (T8) ───────────────────────────────────────────────

test('PK-04a H: void transaksi memerlukan bukti PIN', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '79' });
  await openShift(db, ids, ids.cashier, 100000, 'pk04a-open-79');
  await seedPin(db, ids.owner, '112233');

  await t.test('tanpa bukti PIN ditolak 42501', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79a');
    await actAs(db, ids.owner);
    const error = await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Salah input');`, [
          payload.id,
        ]),
      /Verifikasi PIN diperlukan/,
    );
    assert.equal(error.code, '42501');
    const row = await db.query(
      `SELECT status FROM public.transactions WHERE id = $1;`,
      [payload.id],
    );
    assert.equal(row.rows[0].status, 'completed', 'tidak ada perubahan');
  });

  await t.test('bukti untuk tujuan lain ditolak', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79b');
    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'reset_pin');
    await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Salah input');`, [
          payload.id,
        ]),
      /Verifikasi PIN diperlukan/,
    );
  });

  await t.test('bukti kedaluwarsa ditolak', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79c');
    await actAs(db, ids.owner);
    await db.query(
      `INSERT INTO public.pin_proofs (user_id, purpose, expires_at)
       VALUES ($1, 'void_transaction', now() - INTERVAL '1 second');`,
      [ids.owner],
    );
    await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Salah input');`, [
          payload.id,
        ]),
      /Verifikasi PIN diperlukan/,
    );
  });

  await t.test('bukti sah membatalkan transaksi dan mengembalikan stok', async () => {
    const before = await stock(db, ids.productTracked);
    const payload = await sale(db, ids, 'pk04a-void-79d');
    assert.equal(await stock(db, ids.productTracked), before - 1);

    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'void_transaction');
    const result = await db.query(
      `SELECT public.void_transaction_v2($1, 'Salah input') AS payload;`,
      [payload.id],
    );
    assert.equal(result.rows[0].payload.status, 'voided');
    assert.equal(await stock(db, ids.productTracked), before);

    const log = (await auditRows(db, 'transaction.void')).at(-1);
    assert.equal(log.detail.pin_purpose, 'void_transaction');
  });

  await t.test('bukti habis sekali pakai', async () => {
    const first = await sale(db, ids, 'pk04a-void-79e1');
    const second = await sale(db, ids, 'pk04a-void-79e2');
    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'void_transaction');
    await db.query(`SELECT public.void_transaction_v2($1, 'Salah input');`, [
      first.id,
    ]);
    await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Salah input');`, [
          second.id,
        ]),
      /Verifikasi PIN diperlukan/,
    );
    const row = await db.query(
      `SELECT status FROM public.transactions WHERE id = $1;`,
      [second.id],
    );
    assert.equal(row.rows[0].status, 'completed');
  });

  await t.test('transaksi sudah dibatalkan: bukti TIDAK terpakai', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79f');
    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'void_transaction');
    await db.query(`SELECT public.void_transaction_v2($1, 'Salah input');`, [
      payload.id,
    ]);

    // Bukti baru untuk percobaan kedua.
    await grantPinProof(db, ids.owner, 'void_transaction');
    await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Ulangi');`, [
          payload.id,
        ]),
      /sudah dibatalkan/,
    );
    const live = await db.query(
      `SELECT count(*)::int AS n FROM public.pin_proofs
       WHERE user_id = $1 AND purpose = 'void_transaction'
         AND consumed_at IS NULL;`,
      [ids.owner],
    );
    assert.equal(live.rows[0].n, 1, 'bukti tetap hidup karena tidak ada perubahan');
  });

  await t.test('transaksi tidak ada: bukti TIDAK terpakai', async () => {
    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'void_transaction');
    await expectError(
      () =>
        db.query(
          `SELECT public.void_transaction_v2('00000000-0000-0000-0000-00000000beef', 'X');`,
        ),
      /tidak ditemukan/i,
    );
    const live = await db.query(
      `SELECT count(*)::int AS n FROM public.pin_proofs
       WHERE user_id = $1 AND purpose = 'void_transaction'
         AND consumed_at IS NULL;`,
      [ids.owner],
    );
    assert.equal(live.rows[0].n, 1);
  });

  await t.test('transaksi toko lain: bukti TIDAK terpakai', async () => {
    const other = await seedStore(db, { suffix: '80' });
    await openShift(db, other, other.cashier, 10000, 'pk04a-open-80');
    const foreign = await sale(db, other, 'pk04a-void-80a');
    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'void_transaction');
    await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'X');`, [foreign.id]),
      /bukan milik toko ini/,
    );
    const live = await db.query(
      `SELECT count(*)::int AS n FROM public.pin_proofs
       WHERE user_id = $1 AND purpose = 'void_transaction'
         AND consumed_at IS NULL;`,
      [ids.owner],
    );
    assert.equal(live.rows[0].n, 1);
  });

  await t.test('kasir tanpa pos.void tetap 42501 sebelum PIN', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79g');
    await actAs(db, ids.cashier);
    await grantPinProof(db, ids.cashier, 'void_transaction');
    const error = await expectError(
      () =>
        db.query(`SELECT public.void_transaction_v2($1, 'Coba kasir');`, [
          payload.id,
        ]),
      /pos\.void/,
    );
    assert.equal(error.code, '42501');
  });

  await t.test('void_transaction lama menjadi stub 0A000', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79h');
    await actAs(db, ids.owner);
    const error = await expectError(
      () => db.query(`SELECT public.void_transaction($1, 'Lama');`, [payload.id]),
      /void_transaction_v2/,
    );
    assert.equal(error.code, '0A000');
    const row = await db.query(
      `SELECT status FROM public.transactions WHERE id = $1;`,
      [payload.id],
    );
    assert.equal(row.rows[0].status, 'completed');
  });

  await t.test('grant void_transaction_v2: authenticated boleh, anon tidak', async () => {
    const rows = await db.query(
      `SELECT has_function_privilege('authenticated',
                'public.void_transaction_v2(uuid,text)','EXECUTE') AS auth_ok,
              has_function_privilege('anon',
                'public.void_transaction_v2(uuid,text)','EXECUTE') AS anon_ok,
              has_function_privilege('authenticated',
                'public.void_transaction(uuid,text)','EXECUTE') AS legacy_ok;`,
    );
    assert.deepEqual(rows.rows[0], {
      auth_ok: true,
      anon_ok: false,
      legacy_ok: true,
    });
  });

  await t.test('alasan kosong ditolak sebelum bukti dipakai', async () => {
    const payload = await sale(db, ids, 'pk04a-void-79i');
    await actAs(db, ids.owner);
    await grantPinProof(db, ids.owner, 'void_transaction');
    await expectError(
      () => db.query(`SELECT public.void_transaction_v2($1, '   ');`, [payload.id]),
      /Alasan pembatalan/,
    );
    const live = await db.query(
      `SELECT count(*)::int AS n FROM public.pin_proofs
       WHERE user_id = $1 AND purpose = 'void_transaction'
         AND consumed_at IS NULL;`,
      [ids.owner],
    );
    assert.equal(live.rows[0].n, 1);
  });
});

// ── I. Audit S-14 / D-09 ───────────────────────────────────────────────────

test('PK-04a I: audit aksi yang belum tercatat', async (t) => {
  const { db } = await createDb();
  const ids = await seedStore(db, { suffix: '81' });

  await t.test('supplier created dan updated diaudit tanpa rahasia', async () => {
    await actAs(db, ids.owner);
    const created = await db.query(
      `SELECT public.upsert_supplier(NULL, 'PT Sumber', '0812', NULL, NULL, NULL) AS payload;`,
    );
    await db.query(
      `SELECT public.upsert_supplier($1, 'PT Sumber Jaya', '0812', NULL, NULL, NULL);`,
      [created.rows[0].payload.id],
    );
    const rows = await db.query(
      `SELECT action, detail FROM public.store_activity_log
       WHERE action IN ('supplier.created', 'supplier.updated')
       ORDER BY created_at;`,
    );
    assert.deepEqual(
      rows.rows.map((r) => r.action),
      ['supplier.created', 'supplier.updated'],
    );
    assert.equal(rows.rows[0].detail.name, 'PT Sumber');
    assert.equal(rows.rows[1].detail.name, 'PT Sumber Jaya');
  });

  await t.test('employee created, pin_set, branch_assigned diaudit tanpa PIN', async () => {
    await actAs(db, ids.owner);
    const created = await db.query(
      `SELECT public.create_employee('Sari', '246810') AS payload;`,
    );
    const employee = created.rows[0].payload;
    await seedPin(db, ids.owner, '998877');
    await grantPinProof(db, ids.owner, 'reset_pin');
    await db.query(`SELECT public.set_employee_pin($1, '864209');`, [employee.id]);
    await db.query(
      `SELECT public.assign_employee_branch($1, $2, TRUE);`,
      [employee.id, ids.store],
    );

    const rows = await db.query(
      `SELECT action, detail FROM public.store_activity_log
       WHERE action IN (
         'employee.created', 'employee.pin_set', 'employee.branch_assigned'
       )
       ORDER BY created_at;`,
    );
    assert.deepEqual(
      rows.rows.map((r) => r.action),
      ['employee.created', 'employee.pin_set', 'employee.branch_assigned'],
    );
    const serialized = JSON.stringify(rows.rows);
    assert.ok(!/246810|864209/.test(serialized), 'detail tidak memuat PIN');
    assert.equal(rows.rows[0].detail.name, 'Sari');
  });

  await t.test('audit organisasi dan cabang memuat actor_role', async () => {
    const org = (
      await db.query(`SELECT organization_id FROM public.stores WHERE id = $1;`, [
        ids.store,
      ])
    ).rows[0].organization_id;
    await actAs(db, ids.owner);
    await db.query(
      `SELECT public.update_organization_profile($1, 'Usaha PK04a');`,
      [org],
    );
    await db.query(
      `SELECT public.update_branch_profile($1, 'Toko 81 Baru', NULL, NULL, 'other', TRUE);`,
      [ids.store],
    );
    const rows = await db.query(
      `SELECT action, detail FROM public.store_activity_log
       WHERE action IN ('organization.profile_updated', 'branch.profile_updated')
       ORDER BY created_at;`,
    );
    assert.deepEqual(
      rows.rows.map((r) => r.action),
      ['organization.profile_updated', 'branch.profile_updated'],
    );
    for (const row of rows.rows) {
      assert.equal(row.detail.actor_role, 'owner');
    }
  });

  await t.test('audit cabang aktif/nonaktif memakai nama aksi terpisah', async () => {
    await actAs(db, ids.owner);
    const branch = await db.query(
      `SELECT public.create_branch('Cabang Dua', NULL, NULL, 'other', TRUE) AS payload;`,
    );
    const branchId = branch.rows[0].payload.id;
    await db.query(`SELECT public.set_branch_active($1, FALSE);`, [branchId]);
    const rows = await db.query(
      `SELECT action, detail FROM public.store_activity_log
       WHERE action IN ('branch.activated', 'branch.deactivated')
       ORDER BY created_at;`,
    );
    assert.ok(rows.rows.length >= 1);
    assert.equal(rows.rows.at(-1).action, 'branch.deactivated');
    assert.equal(rows.rows.at(-1).detail.actor_role, 'owner');
  });
});

// ── J. Replay migration + preflight ────────────────────────────────────────

test('PK-04a J: migration idempoten (replay dua kali) dan preflight aman', async () => {
  // Preflight PK-04a memakai jumlah izin dan signature pengeluaran saat itu.
  const { db } = await createDb({
    skipFiles: [
      '20261123000000_phase2_19_product_lifecycle.sql',
      '20261128000000_phase2_24_shared_register_shift.sql',
    ],
  });
  const migration = await readFile(new URL(MIGRATION_FILE, migrationsUrl), 'utf8');

  await db.exec(migration);
  await db.exec(migration);

  const rows = await db.query(
    `SELECT count(*)::int AS rows, count(DISTINCT permission)::int AS permissions
     FROM public.store_role_permissions;`,
  );
  assert.deepEqual(rows.rows[0], { rows: 76, permissions: 28 });

  const policies = await db.query(
    `SELECT count(*)::int AS n FROM pg_policies
     WHERE schemaname = 'public' AND tablename = 'attendance_records';`,
  );
  assert.equal(policies.rows[0].n, 1, 'policy tidak terduplikasi saat replay');

  const triggers = await db.query(
    `SELECT count(*)::int AS n FROM pg_trigger
     WHERE NOT tgisinternal
       AND tgname IN (
         'guard_store_tax_permission', 'log_store_settings_change',
         'guard_product_price_permission', 'log_product_price_change'
       );`,
  );
  assert.equal(triggers.rows[0].n, 4, 'trigger guard tidak terduplikasi');
});
