import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const migrationUrl = new URL(
  '../migrations/20261108000000_phase2_07_security_forward_fix.sql',
  import.meta.url,
);

async function seedHostedSecurityDrift(db) {
  await db.exec(`
    ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;

    CREATE POLICY "Store can create transactions"
      ON public.transactions FOR INSERT TO authenticated
      WITH CHECK (store_id = public.current_store_id());
    CREATE POLICY "Store can update transactions"
      ON public.transactions FOR UPDATE TO authenticated
      USING (store_id = public.current_store_id())
      WITH CHECK (store_id = public.current_store_id());
    CREATE POLICY "Store can insert transaction items"
      ON public.transaction_items FOR INSERT TO authenticated
      WITH CHECK (EXISTS (
        SELECT 1 FROM public.transactions t
        WHERE t.id = transaction_id
          AND t.store_id = public.current_store_id()
      ));
    CREATE POLICY "Store can create own store"
      ON public.stores FOR INSERT TO authenticated
      WITH CHECK (owner_id = auth.uid());
    CREATE POLICY "Store can update own store"
      ON public.stores FOR UPDATE TO authenticated
      USING (owner_id = auth.uid())
      WITH CHECK (owner_id = auth.uid());

    GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
      ON public.transactions, public.transaction_items TO anon, authenticated;

    ALTER TABLE public.attendance_records
      ADD COLUMN IF NOT EXISTS date DATE NOT NULL DEFAULT CURRENT_DATE,
      ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'Hadir';

    CREATE INDEX IF NOT EXISTS idx_transaction_items_tx
      ON public.transaction_items (transaction_id);
  `);
}

async function createHostedDriftDatabase() {
  return createPhase2Database({ beforeMigrations: seedHostedSecurityDrift });
}

async function effectiveTablePrivilege(db, role, table, privilege) {
  const result = await db.query(
    `SELECT has_table_privilege($1, $2, $3) AS allowed;`,
    [role, `public.${table}`, privilege],
  );
  return result.rows[0].allowed;
}

async function effectiveFunctionPrivilege(db, role, signature) {
  const result = await db.query(
    `SELECT has_function_privilege($1, $2, 'EXECUTE') AS allowed;`,
    [role, signature],
  );
  return result.rows[0].allowed;
}

test('security forward-fix: direct transaction writes ditutup, RPC sale tetap atomik', async () => {
  const { db } = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '91' });

  for (const role of ['anon', 'authenticated']) {
    for (const table of ['transactions', 'transaction_items']) {
      assert.equal(
        await effectiveTablePrivilege(db, role, table, 'SELECT'),
        role === 'authenticated',
        `${role} SELECT ${table}`,
      );
      for (const privilege of [
        'INSERT',
        'UPDATE',
        'DELETE',
        'TRUNCATE',
        'REFERENCES',
        'TRIGGER',
      ]) {
        assert.equal(
          await effectiveTablePrivilege(db, role, table, privilege),
          false,
          `${role} ${privilege} ${table}`,
        );
      }
    }
  }

  const writePolicies = await db.query(`
    SELECT tablename, policyname, cmd
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('transactions', 'transaction_items')
      AND cmd <> 'SELECT'
    ORDER BY tablename, policyname;
  `);
  assert.deepEqual(writePolicies.rows, []);

  await db.exec(`
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '${ids.cashier}', false);
  `);

  try {
    const shift = await db.query(
      `SELECT public.open_cash_shift_v2(
         $1, 100000, 'Security test', 'security-shift-91'
       ) AS payload;`,
      [ids.store],
    );
    const items = JSON.stringify([
      { product_id: ids.productTracked, quantity: 1, discount_amount: 0 },
    ]);
    const params = [ids.store, ids.cashier, items];
    const saleSql = `
      SELECT public.create_transaction_with_items_v2(
        $1, 'INV-SEC-91', NULL, 'Cash', $2, $3::jsonb,
        0, FALSE, NULL, 'security-sale-91'
      ) AS payload;
    `;
    const first = await db.query(saleSql, params);
    const replay = await db.query(saleSql, params);
    const transactionId = first.rows[0].payload.id;

    assert.equal(replay.rows[0].payload.id, transactionId);
    assert.equal(first.rows[0].payload.shift_id, shift.rows[0].payload.id);

    await expectError(
      () =>
        db.query(
          `INSERT INTO public.transactions
             (invoice_number, total_amount, payment_method, cashier_id, store_id)
           VALUES ('DIRECT-INSERT', 1, 'Cash', $1, $2);`,
          [ids.cashier, ids.store],
        ),
      /permission denied|row-level security/i,
    );
    await expectError(
      () =>
        db.query(
          `UPDATE public.transactions SET status = 'voided' WHERE id = $1;`,
          [transactionId],
        ),
      /permission denied|row-level security/i,
    );
    await expectError(
      () =>
        db.query(
          `INSERT INTO public.transaction_items
             (transaction_id, product_id, product_name, product_price, quantity, subtotal)
           VALUES ($1, $2, 'Bypass', 1, 1, 1);`,
          [transactionId, ids.productTracked],
        ),
      /permission denied|row-level security/i,
    );
  } finally {
    await db.exec('RESET ROLE;');
  }

  const state = await db.query(
    `SELECT
       (SELECT count(*)::INT FROM public.transactions WHERE store_id = $1) AS transactions,
       (SELECT count(*)::INT FROM public.transaction_items ti
        JOIN public.transactions t ON t.id = ti.transaction_id
        WHERE t.store_id = $1) AS items,
       (SELECT current_stock FROM public.products WHERE id = $2) AS stock,
       (SELECT count(*)::INT FROM public.stock_movements
        WHERE product_id = $2 AND movement_type = 'sale') AS sale_movements;`,
    [ids.store, ids.productTracked],
  );
  assert.deepEqual(state.rows[0], {
    transactions: 1,
    items: 1,
    stock: 9,
    sale_movements: 1,
  });
});

test('security forward-fix: organization RPC dan table grants least-privilege', async () => {
  const { db } = await createHostedDriftDatabase();

  const functions = [
    'public.update_organization_profile(uuid,text)',
    'public.update_branch_profile(uuid,text,text,text,text,boolean,text,text,boolean)',
    'public.set_branch_active(uuid,boolean)',
    'public.upsert_organization_member(uuid,text,text)',
    'public.deactivate_organization_member(uuid,uuid)',
  ];
  for (const signature of functions) {
    assert.equal(
      await effectiveFunctionPrivilege(db, 'anon', signature),
      false,
      `anon EXECUTE ${signature}`,
    );
    assert.equal(
      await effectiveFunctionPrivilege(db, 'authenticated', signature),
      true,
      `authenticated EXECUTE ${signature}`,
    );
  }

  for (const table of ['organizations', 'organization_members']) {
    assert.equal(
      await effectiveTablePrivilege(db, 'authenticated', table, 'SELECT'),
      true,
    );
    for (const privilege of [
      'INSERT',
      'UPDATE',
      'DELETE',
      'TRUNCATE',
      'REFERENCES',
      'TRIGGER',
    ]) {
      assert.equal(
        await effectiveTablePrivilege(db, 'authenticated', table, privilege),
        false,
        `authenticated ${privilege} ${table}`,
      );
    }
  }

  for (const role of ['anon', 'authenticated']) {
    for (const privilege of [
      'SELECT',
      'INSERT',
      'UPDATE',
      'DELETE',
      'TRUNCATE',
      'REFERENCES',
      'TRIGGER',
    ]) {
      assert.equal(
        await effectiveTablePrivilege(
          db,
          role,
          'organization_backfill_issues',
          privilege,
        ),
        false,
      );
    }
  }

  const directColumnGrants = await db.query(`
    SELECT c.relname AS table_name, a.attname AS column_name, a.attacl
    FROM pg_attribute a
    JOIN pg_class c ON c.oid = a.attrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname IN (
        'organizations', 'organization_members', 'organization_backfill_issues'
      )
      AND a.attnum > 0
      AND NOT a.attisdropped
      AND a.attacl IS NOT NULL;
  `);
  assert.deepEqual(directColumnGrants.rows, []);
});

test('security forward-fix: helper authorization tidak dapat mem-probe user lain', async () => {
  const { db } = await createHostedDriftDatabase();
  const a = await seedStore(db, { suffix: '92' });
  const b = await seedStore(db, { suffix: '93' });

  await db.exec(`
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '${a.cashier}', false);
  `);
  try {
    const own = await db.query(
      `SELECT public.store_role_of($1, $2) AS role,
              public.can_access_store($1, $2) AS can_access,
              public.has_store_permission($1, 'pos.sell', $2) AS can_sell;`,
      [a.store, a.cashier],
    );
    assert.deepEqual(own.rows[0], {
      role: 'cashier',
      can_access: true,
      can_sell: true,
    });

    const probe = await db.query(
      `SELECT public.organization_role_of($1, $2) AS organization_role,
              public.store_role_of($3, $2) AS store_role,
              public.can_access_store($3, $2) AS can_access,
              public.has_store_permission($3, 'store.settings', $2) AS can_manage;`,
      [b.owner, b.owner, b.store],
    );
    assert.deepEqual(probe.rows[0], {
      organization_role: null,
      store_role: null,
      can_access: false,
      can_manage: false,
    });

    await expectError(
      () =>
        db.query(`SELECT public.private_can_access_store($1, $2);`, [
          b.store,
          b.owner,
        ]),
      /permission denied/i,
    );

    for (const helperQuery of [
      `SELECT public.private_organization_role_of('${b.owner}', '${b.owner}');`,
      `SELECT public.private_can_access_store('${b.store}', '${b.owner}');`,
      `SELECT public.private_store_role_of('${b.store}', '${b.owner}');`,
      `SELECT public.private_has_store_permission('${b.store}', 'pos.sell', '${b.owner}');`,
    ]) {
      await expectError(() => db.query(helperQuery), /permission denied/i);
    }
  } finally {
    await db.exec('RESET ROLE;');
  }

  // Verify anon also denied execution on private helpers
  await db.exec('SET ROLE anon;');
  try {
    for (const helperQuery of [
      `SELECT public.private_organization_role_of('${b.owner}', '${b.owner}');`,
      `SELECT public.private_can_access_store('${b.store}', '${b.owner}');`,
      `SELECT public.private_store_role_of('${b.store}', '${b.owner}');`,
      `SELECT public.private_has_store_permission('${b.store}', 'pos.sell', '${b.owner}');`,
    ]) {
      await expectError(() => db.query(helperQuery), /permission denied/i);
    }
  } finally {
    await db.exec('RESET ROLE;');
  }
});

test('security forward-fix: branch deactivation merelokasi multi-member dan izin org konsisten', async () => {
  const { db } = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '97' });

  await actAs(db, ids.owner);
  const branch2 = await db.query(
    `SELECT public.create_branch('Cabang Dua 97') AS payload;`,
  );
  const branch2Id = branch2.rows[0].payload.id;

  const member1Id = '00000000-0000-0000-0000-000000009711';
  const member2Id = '00000000-0000-0000-0000-000000009712';
  await db.exec(`
    INSERT INTO auth.users (id, email, email_confirmed_at)
    VALUES
      ('${member1Id}', 'shared97@example.com', NOW()),
      ('${member2Id}', 'only97@example.com', NOW());
    INSERT INTO public.profiles (id, full_name, email, store_id)
    VALUES
      ('${member1Id}', 'Shared Member', 'shared97@example.com', '${branch2Id}'),
      ('${member2Id}', 'Only2 Member', 'only97@example.com', '${branch2Id}');
    INSERT INTO public.store_members (store_id, user_id, role, is_active)
    VALUES
      ('${ids.store}', '${member1Id}', 'cashier', TRUE),
      ('${branch2Id}', '${member1Id}', 'cashier', TRUE),
      ('${branch2Id}', '${member2Id}', 'cashier', TRUE);
  `);

  let profs = await db.query(
    `SELECT id, store_id FROM public.profiles WHERE id IN ($1, $2) ORDER BY id;`,
    [member1Id, member2Id],
  );
  assert.equal(profs.rows[0].store_id, branch2Id);
  assert.equal(profs.rows[1].store_id, branch2Id);

  await actAs(db, ids.owner);
  const deact = await db.query(
    `SELECT public.set_branch_active($1, FALSE) AS payload;`,
    [branch2Id],
  );
  assert.equal(deact.rows[0].payload.is_active, false);

  profs = await db.query(
    `SELECT id, store_id FROM public.profiles WHERE id IN ($1, $2) ORDER BY id;`,
    [member1Id, member2Id],
  );
  assert.equal(profs.rows[0].store_id, ids.store, 'shared member relocated to store 1');
  assert.equal(profs.rows[1].store_id, null, 'store2-only member has null store');

  await actAs(db, member1Id);
  const perm = await db.query(
    `SELECT public.store_role_of($1) AS role,
            public.can_access_store($1) AS can_access,
            public.has_store_permission($1, 'pos.sell') AS can_sell;`,
    [ids.store],
  );
  assert.deepEqual(perm.rows[0], {
    role: 'cashier',
    can_access: true,
    can_sell: true,
  });

  const permDeact = await db.query(
    `SELECT public.store_role_of($1) AS role,
            public.can_access_store($1) AS can_access;`,
    [branch2Id],
  );
  assert.deepEqual(permDeact.rows[0], {
    role: null,
    can_access: false,
  });

  await actAs(db, ids.owner);
  const orgMember = await db.query(
    `SELECT public.upsert_organization_member($1, 'shared97@example.com', 'admin') AS payload;`,
    [ids.owner],
  );
  assert.equal(orgMember.rows[0].payload.role, 'admin');

  await actAs(db, member1Id);
  const orgRole = await db.query(
    `SELECT public.organization_role_of($1) AS role;`,
    [ids.owner],
  );
  assert.equal(orgRole.rows[0].role, 'admin');
});

test('security forward-fix: policy store legacy hilang dan RPC management tetap bekerja', async () => {
  const { db } = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '94' });

  const legacyPolicies = await db.query(`
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'stores'
      AND policyname IN ('Store can create own store', 'Store can update own store')
    ORDER BY policyname;
  `);
  assert.deepEqual(legacyPolicies.rows, []);

  await db.exec(`
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '${ids.owner}', false);
  `);
  try {
    const branch = await db.query(
      `SELECT public.create_branch('Cabang Security') AS payload;`,
    );
    const branchId = branch.rows[0].payload.id;
    const updated = await db.query(
      `SELECT public.update_branch_profile(
         $1, 'Cabang Aman', NULL, NULL, 'other', FALSE
       ) AS payload;`,
      [branchId],
    );
    assert.equal(updated.rows[0].payload.name, 'Cabang Aman');
    await db.query(`SELECT public.set_branch_active($1, FALSE);`, [branchId]);
  } finally {
    await db.exec('RESET ROLE;');
  }
});

test('security forward-fix: constraint kritis, attendance compatibility, dan index equivalence', async () => {
  const { db } = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '95' });

  const constraints = await db.query(`
    SELECT conname
    FROM pg_constraint
    WHERE conrelid IN (
      'public.stores'::regclass,
      'public.transactions'::regclass,
      'public.transaction_items'::regclass
    )
      AND conname IN (
        'stores_tax_rate_range',
        'transactions_discount_non_negative',
        'transactions_payment_method_check',
        'transactions_status_check',
        'transaction_items_discount_non_negative'
      )
      AND convalidated
    ORDER BY conname;
  `);
  assert.deepEqual(
    constraints.rows.map((row) => row.conname),
    [
      'stores_tax_rate_range',
      'transaction_items_discount_non_negative',
      'transactions_discount_non_negative',
      'transactions_payment_method_check',
      'transactions_status_check',
    ],
  );

  await expectError(
    () => db.query(`UPDATE public.stores SET tax_rate = 101 WHERE id = $1;`, [ids.store]),
    /stores_tax_rate_range|check constraint/i,
  );

  const attendanceColumns = await db.query(`
    SELECT column_name
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'attendance_records'
      AND column_name IN ('date', 'status')
    ORDER BY column_name;
  `);
  assert.deepEqual(attendanceColumns.rows, [
    { column_name: 'date' },
    { column_name: 'status' },
  ]);

  const employee = await db.query(
    `INSERT INTO public.employees (name, pin_hash, store_id)
     VALUES ('Security Employee', 'hash', $1)
     RETURNING id;`,
    [ids.store],
  );
  await db.query(
    `INSERT INTO public.attendance_records (employee_id, store_id, clock_in)
     VALUES ($1, $2, '2026-11-08T01:00:00Z');`,
    [employee.rows[0].id, ids.store],
  );
  await expectError(
    () =>
      db.query(
        `INSERT INTO public.attendance_records (employee_id, store_id, clock_in)
         VALUES ($1, $2, '2026-11-08T08:00:00Z');`,
        [employee.rows[0].id, ids.store],
      ),
    /idx_attendance_one_per_day|unique constraint/i,
  );

  const equivalentIndexes = await db.query(`
    SELECT count(*)::INT AS total
    FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'transaction_items'
      AND indexdef ~ '\\(transaction_id\\)$';
  `);
  assert.equal(equivalentIndexes.rows[0].total, 1);
});

test('security forward-fix: tanggal pengeluaran ditetapkan server dan update ditolak', async () => {
  const { db } = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '96' });
  await actAs(db, ids.owner);

  const category = await db.query(
    `SELECT public.create_expense_category_v1('Operasional', NULL) AS payload;`,
  );
  // Test ini sengaja menguji trigger tanggal/update tingkat rendah, bukan
  // pintu input produk. Guard RPC dibuka lokal hanya untuk INSERT fixture.
  await db.query(`SELECT set_config('etoong.expense_rpc', 'on', false);`);
  const inserted = await db.query(
    `INSERT INTO public.daily_expenses
       (expense_date, category_id, amount, created_by, store_id)
     VALUES ('2000-01-01', $1, 1000, $2, $3)
     RETURNING expense_date,
       (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE AS jakarta_today;`,
    [category.rows[0].payload.id, ids.owner, ids.store],
  );
  await db.query(`SELECT set_config('etoong.expense_rpc', 'off', false);`);
  assert.deepEqual(
    inserted.rows[0].expense_date,
    inserted.rows[0].jakarta_today,
  );

  await expectError(
    () =>
      db.query(
         `UPDATE public.daily_expenses SET amount = 2000
          WHERE category_id = $1;`,
        [category.rows[0].payload.id],
      ),
    /Pengeluaran tidak bisa diubah/,
  );
});

test('security forward-fix migration replay aman', async () => {
  // 20261208000000 mengganti signature update_branch_profile (6 arg -> 9 arg)
  // untuk menghindari overload ambigu di PostgREST; pemutaran ulang migration
  // lama 20261108000000 diuji pada state sebelum penggantian signature itu.
  const { db } = await createPhase2Database({
    beforeMigrations: seedHostedSecurityDrift,
    skipFiles: ['20261208000000_phase2_34_update_branch_region.sql'],
  });
  const migration = await readFile(migrationUrl, 'utf8');
  await db.exec(migration);

  const policies = await db.query(`
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND policyname IN (
        'Store can create transactions',
        'Store can update transactions',
        'Store can insert transaction items',
        'Store can create own store',
        'Store can update own store'
      );
  `);
  assert.deepEqual(policies.rows, []);
});
