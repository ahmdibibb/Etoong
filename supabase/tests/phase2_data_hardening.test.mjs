import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile, readdir } from 'node:fs/promises';

import { PGlite } from '@electric-sql/pglite';

import {
  closeShiftV3,
  expectError,
  openDefaultRegisterShift,
  recordCashMovementV2,
  seedStore,
} from './phase2_helpers.mjs';

const hardeningFile = '20261115000000_phase2_11_data_hardening.sql';
const hardeningUrl = new URL(`../migrations/${hardeningFile}`, import.meta.url);
const migrationsUrl = new URL('../migrations/', import.meta.url);
const baselineUrl = new URL('./fixtures/phase2_baseline.sql', import.meta.url);

const roles = ['owner', 'manager', 'cashier', 'warehouse', 'staff'];

async function seedHostedDataHardeningDrift(db) {
  await db.exec(`
    ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.stock_opname_sessions ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.stock_opname_items ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.cash_shifts ENABLE ROW LEVEL SECURITY;
    ALTER TABLE public.cash_shift_movements ENABLE ROW LEVEL SECURITY;

    CREATE POLICY "Hosted drift employees can read secrets"
      ON public.employees FOR SELECT TO authenticated USING (TRUE);
    CREATE POLICY "Hosted drift opname sessions insert"
      ON public.stock_opname_sessions FOR INSERT TO authenticated
      WITH CHECK (store_id = public.current_store_id());
    CREATE POLICY "Hosted drift opname sessions update"
      ON public.stock_opname_sessions FOR UPDATE TO authenticated
      USING (store_id = public.current_store_id())
      WITH CHECK (store_id = public.current_store_id());
    CREATE POLICY "Hosted drift opname sessions delete"
      ON public.stock_opname_sessions FOR DELETE TO authenticated
      USING (store_id = public.current_store_id());
    CREATE POLICY "Hosted drift opname items write"
      ON public.stock_opname_items FOR ALL TO authenticated
      USING (TRUE) WITH CHECK (TRUE);
    CREATE POLICY "Hosted drift attendance direct write"
      ON public.attendance_records FOR ALL TO authenticated
      USING (TRUE) WITH CHECK (TRUE);
    CREATE POLICY "Hosted drift all store transactions"
      ON public.transactions FOR SELECT TO authenticated
      USING (store_id = public.current_store_id());
    CREATE POLICY "Hosted drift all store transaction items"
      ON public.transaction_items FOR SELECT TO authenticated
      USING (EXISTS (
        SELECT 1 FROM public.transactions t
        WHERE t.id = transaction_id
          AND t.store_id = public.current_store_id()
      ));
    CREATE POLICY "Hosted drift shift open sees every shift"
      ON public.cash_shifts FOR SELECT TO authenticated
      USING (
        store_id = public.current_store_id()
        AND public.has_store_permission(store_id, 'shift.open')
      );
    CREATE POLICY "Hosted drift shift open sees every movement"
      ON public.cash_shift_movements FOR SELECT TO authenticated
      USING (
        store_id = public.current_store_id()
        AND public.has_store_permission(store_id, 'shift.open')
      );

    GRANT ALL ON TABLE
      public.employees,
      public.stock_opname_sessions,
      public.stock_opname_items,
      public.attendance_records,
      public.transactions,
      public.transaction_items,
      public.cash_shifts,
      public.cash_shift_movements
    TO anon, authenticated, service_role;
  `);
}

async function createHostedDriftDatabase({ applyHardening = true } = {}) {
  const db = new PGlite();
  await db.exec(await readFile(baselineUrl, 'utf8'));
  await db.exec(`
    CREATE SCHEMA IF NOT EXISTS extensions;
    CREATE OR REPLACE FUNCTION extensions.crypt(text, text) RETURNS text
      LANGUAGE sql AS 'SELECT $1';
    CREATE OR REPLACE FUNCTION extensions.gen_salt(text) RETURNS text
      LANGUAGE sql AS 'SELECT ''shim''';
    CREATE OR REPLACE FUNCTION extensions.gen_salt(text, integer) RETURNS text
      LANGUAGE sql AS 'SELECT ''shim''';
  `);

  const files = (await readdir(migrationsUrl))
    .filter(
      (file) =>
        file !== hardeningFile &&
        (/^\d{14}_phase2_/.test(file) ||
          /^\d{14}_phase3_/.test(file) ||
          /^\d{14}_phase4_/.test(file) ||
          /^\d{14}_phase5_/.test(file) ||
          /^\d{14}_phase0_/.test(file) ||
          /^\d{14}_phase1b_/.test(file)) &&
        file.endsWith('.sql'),
    )
    .sort();

  for (const file of files) {
    await db.exec(await readFile(new URL(file, migrationsUrl), 'utf8'));
  }

  await seedHostedDataHardeningDrift(db);

  if (applyHardening) {
    try {
      await db.exec(await readFile(hardeningUrl, 'utf8'));
    } catch (error) {
      if (error?.code !== 'ENOENT') throw error;
    }
  }

  return db;
}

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

async function addCashier(db, ids, suffix) {
  const id = `00000000-0000-0000-0000-0000000005${suffix}`;
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at)
     VALUES ($1, $2, NOW());`,
    [id, `cashier-b-${suffix}@example.com`],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email, store_id)
     VALUES ($1, $2, $3, $4);`,
    [id, `cashier b ${suffix}`, `cashier-b-${suffix}@example.com`, ids.store],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'cashier', TRUE);`,
    [ids.store, id],
  );
  return id;
}

async function createEmployee(db, actorId, name, pin) {
  return asAuthenticated(db, actorId, async () => {
    const result = await db.query(
      `SELECT public.create_employee($1, $2) AS employee;`,
      [name, pin],
    );
    return result.rows[0].employee;
  });
}

async function directWritesDenied(db, userId, statements) {
  await asAuthenticated(db, userId, async () => {
    for (const { sql, params = [] } of statements) {
      await expectError(
        () => db.query(sql, params),
        /permission denied|row-level security|column .*permission/i,
      );
    }
  });
}

test('PK-03 S-01: pin_hash tertutup dan RPC karyawan tetap bekerja', async () => {
  const db = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '71' });
  const employee = await createEmployee(db, ids.owner, 'Budi 71', '123471');

  for (const role of roles) {
    const userId = ids[role];
    await asAuthenticated(db, userId, async () => {
      await expectError(
        () => db.query(`SELECT pin_hash FROM public.employees;`),
        /permission denied|column .*pin_hash/i,
      );
      await expectError(
        () => db.query(`SELECT * FROM public.employees;`),
        /permission denied|column .*pin_hash/i,
      );

      const visible = await db.query(
        `SELECT id, name, is_active, created_at, store_id, organization_id
         FROM public.employees WHERE id = $1;`,
        [employee.id],
      );
      assert.equal(visible.rows.length, 1, `${role} dapat membaca kolom aman`);

      await expectError(
        () =>
          db.query(
            `INSERT INTO public.employees (name, pin_hash, store_id)
             VALUES ('Bypass', '0000', $1);`,
            [ids.store],
          ),
        /permission denied|row-level security/i,
      );
      await expectError(
        () =>
          db.query(`UPDATE public.employees SET pin_hash = '9999' WHERE id = $1;`, [
            employee.id,
          ]),
        /permission denied|column .*pin_hash/i,
      );
    });
  }

  await asAuthenticated(db, ids.manager, async () => {
    const updated = await db.query(
      `UPDATE public.employees
       SET name = 'Budi Baru', is_active = FALSE
       WHERE id = $1
       RETURNING name, is_active;`,
      [employee.id],
    );
    assert.deepEqual(updated.rows[0], {
      name: 'Budi Baru',
      is_active: false,
    });

    await expectError(
      () =>
        db.query(`SELECT public.employee_clock_in($1, $2);`, [
          employee.id,
          '123471',
        ]),
      /nonaktif/,
    );

    await expectError(
      () =>
        db.query(`SELECT public.set_employee_pin($1, $2);`, [
          employee.id,
          '567871',
        ]),
      /Verifikasi PIN diperlukan/,
    );
    await expectError(
      () =>
        db.query(`SELECT public.verify_employee_pin($1, $2);`, [
          employee.id,
          '567871',
        ]),
      /does not exist|permission denied/i,
    );

    await db.query(
      `UPDATE public.employees SET is_active = TRUE WHERE id = $1;`,
      [employee.id],
    );
  });

  await asAuthenticated(db, ids.cashier, async () => {
    const clocked = await db.query(
      `SELECT public.employee_clock_in($1, $2) AS payload;`,
      [employee.id, '123471'],
    );
    assert.equal(clocked.rows[0].payload.ok, true);
    assert.equal(clocked.rows[0].payload.employee_id, employee.id);
  });

  const second = await createEmployee(db, ids.manager, 'Sari 71', '246871');
  assert.equal(second.name, 'Sari 71');

  for (const role of ['anon', 'authenticated']) {
    const tableSelect = await db.query(
      `SELECT has_column_privilege($1, 'public.employees', 'pin_hash', 'SELECT') AS select_pin,
              has_column_privilege($1, 'public.employees', 'pin_hash', 'UPDATE') AS update_pin;`,
      [role],
    );
    assert.deepEqual(tableSelect.rows[0], {
      select_pin: false,
      update_pin: false,
    });
  }
});

test('PK-03 S-02: opname read-only dari klien dan alur RPC penuh tetap bekerja', async () => {
  const db = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '72' });
  const other = await seedStore(db, { suffix: '73' });

  const created = await asAuthenticated(db, ids.warehouse, async () => {
    const result = await db.query(
      `SELECT public.create_stock_opname_session(
         'PK-03', 'SO-PK03-72', NULL
       ) AS payload;`,
    );
    const sessionId = result.rows[0].payload.id;
    await db.query(`SELECT public.start_stock_opname_session($1);`, [sessionId]);
    return sessionId;
  });

  const item = (
    await db.query(
      `SELECT id FROM public.stock_opname_items
       WHERE session_id = $1 ORDER BY id LIMIT 1;`,
      [created],
    )
  ).rows[0];

  const statements = [
    {
      sql: `INSERT INTO public.stock_opname_sessions
              (store_id, created_by, notes)
            VALUES ($1, $2, 'bypass');`,
      params: [ids.store, ids.owner],
    },
    {
      sql: `UPDATE public.stock_opname_sessions
            SET notes = 'bypass' WHERE id = $1;`,
      params: [created],
    },
    {
      sql: `DELETE FROM public.stock_opname_sessions WHERE id = $1;`,
      params: [created],
    },
    {
      sql: `INSERT INTO public.stock_opname_items
              (session_id, product_id, product_name, system_stock)
            VALUES ($1, $2, 'bypass', 0);`,
      params: [created, ids.productTracked],
    },
    {
      sql: `UPDATE public.stock_opname_items
            SET physical_count = 999 WHERE id = $1;`,
      params: [item.id],
    },
    {
      sql: `DELETE FROM public.stock_opname_items WHERE id = $1;`,
      params: [item.id],
    },
  ];

  for (const role of roles) {
    await directWritesDenied(db, ids[role], statements);
  }

  await asAuthenticated(db, ids.staff, async () => {
    const sessions = await db.query(
      `SELECT id FROM public.stock_opname_sessions WHERE id = $1;`,
      [created],
    );
    const items = await db.query(
      `SELECT id FROM public.stock_opname_items WHERE session_id = $1;`,
      [created],
    );
    assert.equal(sessions.rows.length, 1);
    assert.ok(items.rows.length > 0);
  });

  await asAuthenticated(db, other.staff, async () => {
    const sessions = await db.query(
      `SELECT id FROM public.stock_opname_sessions WHERE id = $1;`,
      [created],
    );
    const items = await db.query(
      `SELECT id FROM public.stock_opname_items WHERE session_id = $1;`,
      [created],
    );
    assert.equal(sessions.rows.length, 0);
    assert.equal(items.rows.length, 0);
  });

  await asAnon(db, async () => {
    await expectError(
      () => db.query(`SELECT id FROM public.stock_opname_sessions;`),
      /permission denied/i,
    );
    await expectError(
      () => db.query(`SELECT id FROM public.stock_opname_items;`),
      /permission denied/i,
    );
  });

  const allItems = await db.query(
    `SELECT id, system_stock, count_version
     FROM public.stock_opname_items WHERE session_id = $1;`,
    [created],
  );
  await asAuthenticated(db, ids.warehouse, async () => {
    for (const row of allItems.rows) {
      await db.query(
        `SELECT public.record_opname_count($1, $2, $3, $4, NULL, NULL);`,
        [created, row.id, row.system_stock, row.count_version],
      );
    }
    await db.query(
      `SELECT public.submit_opname_for_approval($1, FALSE, NULL);`,
      [created],
    );
  });
  await asAuthenticated(db, ids.owner, async () => {
    await db.query(`SELECT public.approve_opname($1);`, [created]);
    const posted = await db.query(
      `SELECT public.post_stock_opname($1, 'pk03-post-72') AS payload;`,
      [created],
    );
    assert.equal(posted.rows[0].payload.status, 'posted');
  });
});

test('PK-03 S-03: attendance_records hanya ditulis lewat RPC', async () => {
  const db = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '74' });
  const employee = await createEmployee(db, ids.owner, 'Rina 74', '123474');
  const bypassEmployee = await createEmployee(db, ids.owner, 'Dodi 74', '567874');

  const record = await asAuthenticated(db, ids.cashier, async () => {
    const result = await db.query(
      `SELECT public.employee_clock_in($1, $2) AS payload;`,
      [employee.id, '123474'],
    );
    return result.rows[0].payload;
  });

  const statements = [
    {
      sql: `INSERT INTO public.attendance_records (employee_id, store_id)
            VALUES ($1, $2);`,
      params: [bypassEmployee.id, ids.store],
    },
    {
      sql: `UPDATE public.attendance_records
            SET notes = 'bypass' WHERE id = $1;`,
      params: [record.id],
    },
    {
      sql: `DELETE FROM public.attendance_records WHERE id = $1;`,
      params: [record.id],
    },
  ];
  for (const role of roles) {
    await directWritesDenied(db, ids[role], statements);
  }

  await asAuthenticated(db, ids.staff, async () => {
    const visible = await db.query(
      `SELECT id FROM public.attendance_records WHERE id = $1;`,
      [record.id],
    );
    assert.equal(visible.rows.length, 1);
  });

  await asAuthenticated(db, ids.cashier, async () => {
    const closed = await db.query(
      `SELECT public.employee_clock_out($1, $2) AS payload;`,
      [employee.id, '123474'],
    );
    assert.ok(closed.rows[0].payload.clock_out);
  });

  await asAnon(db, async () => {
    await expectError(
      () => db.query(`SELECT id FROM public.attendance_records;`),
      /permission denied/i,
    );
  });
});

test('PK-03 S-04: transaksi dan ringkasan mengikuti reports.view atau kasir hari ini', async () => {
  const db = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '75' });
  const other = await seedStore(db, { suffix: '76' });
  const cashierB = await addCashier(db, ids, '75');

  const tx = {
    cashierToday: '30000000-0000-0000-0000-000000000751',
    cashierYesterday: '30000000-0000-0000-0000-000000000752',
    cashierBToday: '30000000-0000-0000-0000-000000000753',
    otherStore: '30000000-0000-0000-0000-000000000754',
  };

  await db.exec(`
    ALTER TABLE public.transactions
      DISABLE TRIGGER trg_enforce_phase3_transaction_context;
    INSERT INTO public.transactions
      (id, invoice_number, subtotal, total_amount, payment_method,
       cashier_id, store_id, status, created_at)
    VALUES
      ('${tx.cashierToday}', 'PK03-A-TODAY', 100, 100, 'Cash',
       '${ids.cashier}', '${ids.store}', 'completed', NOW()),
      ('${tx.cashierYesterday}', 'PK03-A-YESTERDAY', 300, 300, 'Cash',
       '${ids.cashier}', '${ids.store}', 'completed', NOW() - INTERVAL '1 day'),
      ('${tx.cashierBToday}', 'PK03-B-TODAY', 200, 200, 'Cash',
       '${cashierB}', '${ids.store}', 'completed', NOW()),
      ('${tx.otherStore}', 'PK03-OTHER', 400, 400, 'Cash',
       '${other.cashier}', '${other.store}', 'completed', NOW());
    ALTER TABLE public.transactions
      ENABLE TRIGGER trg_enforce_phase3_transaction_context;

    INSERT INTO public.transaction_items
      (transaction_id, product_id, product_name, product_price, quantity, subtotal)
    VALUES
      ('${tx.cashierToday}', '${ids.productTracked}', 'A Today', 100, 1, 100),
      ('${tx.cashierYesterday}', '${ids.productTracked}', 'A Yesterday', 300, 1, 300),
      ('${tx.cashierBToday}', '${ids.productTracked}', 'B Today', 200, 1, 200),
      ('${tx.otherStore}', '${other.productTracked}', 'Other', 400, 1, 400);

    ALTER TABLE public.daily_expenses DISABLE TRIGGER USER;
    INSERT INTO public.daily_expenses
      (expense_date, amount, description, created_by, store_id, fund_source)
    VALUES (
      (NOW() AT TIME ZONE 'Asia/Jakarta')::date,
      50,
      'PK-03 expense',
      '${ids.owner}',
      '${ids.store}',
      'non_drawer'
    );
    ALTER TABLE public.daily_expenses ENABLE TRIGGER USER;
  `);

  const expectations = [
    [ids.owner, 3],
    [ids.manager, 3],
    [ids.cashier, 1],
    [cashierB, 1],
    [ids.warehouse, 0],
    [ids.staff, 0],
  ];
  for (const [userId, count] of expectations) {
    await asAuthenticated(db, userId, async () => {
      const transactions = await db.query(
        `SELECT id FROM public.transactions ORDER BY id;`,
      );
      const items = await db.query(
        `SELECT id FROM public.transaction_items ORDER BY id;`,
      );
      assert.equal(transactions.rows.length, count);
      assert.equal(items.rows.length, count);
    });
  }

  await asAuthenticated(db, ids.cashier, async () => {
    const rows = await db.query(`SELECT id FROM public.transactions;`);
    assert.equal(rows.rows[0].id, tx.cashierToday);
    await expectError(
      () =>
        db.query(
          `INSERT INTO public.transactions
             (invoice_number, total_amount, payment_method, cashier_id, store_id)
           VALUES ('BYPASS', 1, 'Cash', $1, $2);`,
          [ids.cashier, ids.store],
        ),
      /permission denied|row-level security/i,
    );
  });

  let ownerPayload;
  await asAuthenticated(db, ids.owner, async () => {
    ownerPayload = (
      await db.query(`SELECT public.get_daily_summaries(2) AS payload;`)
    ).rows[0].payload;
  });
  await asAuthenticated(db, ids.manager, async () => {
    const managerPayload = (
      await db.query(`SELECT public.get_daily_summaries(2) AS payload;`)
    ).rows[0].payload;
    assert.deepEqual(managerPayload, ownerPayload);
  });

  const today = ownerPayload[0];
  assert.equal(today.total_income, 300);
  assert.equal(today.transaction_count, 2);
  assert.equal(today.total_expenses, 50);
  assert.equal(today.net_profit, 250);

  await asAuthenticated(db, ids.cashier, async () => {
    const payload = (
      await db.query(`SELECT public.get_daily_summaries(7) AS payload;`)
    ).rows[0].payload;
    assert.equal(payload.length, 1);
    assert.equal(payload[0].total_income, 100);
    assert.equal(payload[0].transaction_count, 1);
    assert.equal(payload[0].total_expenses, 0);
    assert.equal(payload[0].net_profit, 100);
  });

  for (const userId of [ids.warehouse, ids.staff]) {
    await asAuthenticated(db, userId, async () => {
      const error = await expectError(
        () => db.query(`SELECT public.get_daily_summaries(7);`),
        /Akses ditolak/,
      );
      assert.equal(error.code, '42501');
    });
  }

  await asAuthenticated(db, other.owner, async () => {
    const rows = await db.query(`SELECT id FROM public.transactions;`);
    assert.deepEqual(rows.rows.map((row) => row.id), [tx.otherStore]);
    const payload = (
      await db.query(`SELECT public.get_daily_summaries(1) AS payload;`)
    ).rows[0].payload;
    assert.equal(payload[0].total_income, 400);
  });

  await asAnon(db, async () => {
    await expectError(
      () => db.query(`SELECT id FROM public.transactions;`),
      /permission denied/i,
    );
    await expectError(
      () => db.query(`SELECT id FROM public.transaction_items;`),
      /permission denied/i,
    );
  });
});

test('PK-03 S-11: kasir hanya membaca shift dan movement miliknya', async () => {
  const db = await createHostedDriftDatabase();
  const ids = await seedStore(db, { suffix: '77' });
  const cashierB = await addCashier(db, ids, '77');

  let shiftA;
  await asAuthenticated(db, ids.cashier, async () => {
    shiftA = (
      await openDefaultRegisterShift(db, ids, {
        openingCash: 1000,
        key: 'pk03-open-a-77',
      })
    ).rows[0].payload;
    await recordCashMovementV2(
      db,
      shiftA.id,
      'cash_in',
      100,
      'Modal tambahan',
      'pk03-move-a-77',
    );
    const active = await db.query(
      `SELECT public.get_active_cash_shift_v2($1) AS payload;`,
      [ids.store],
    );
    assert.equal(active.rows[0].payload.id, shiftA.id);
    const summary = await db.query(
      `SELECT public.get_cash_shift_summary_v2($1) AS payload;`,
      [shiftA.id],
    );
    assert.equal(summary.rows[0].payload.cash_in_total, 100);
    await closeShiftV3(db, shiftA.id, {
      closingCash: 1100,
      key: 'pk03-close-a-77',
    });
  });

  let shiftB;
  await asAuthenticated(db, cashierB, async () => {
    shiftB = (
      await openDefaultRegisterShift(db, ids, {
        openingCash: 2000,
        key: 'pk03-open-b-77',
      })
    ).rows[0].payload;
    await recordCashMovementV2(
      db,
      shiftB.id,
      'cash_out',
      200,
      'Keperluan kasir',
      'pk03-move-b-77',
    );
  });

  const visibility = [
    [ids.cashier, [shiftA.id]],
    [cashierB, [shiftB.id]],
    [ids.manager, [shiftA.id, shiftB.id]],
    [ids.owner, [shiftA.id, shiftB.id]],
  ];
  for (const [userId, expectedShiftIds] of visibility) {
    await asAuthenticated(db, userId, async () => {
      const shifts = await db.query(
        `SELECT id FROM public.cash_shifts ORDER BY opened_at, id;`,
      );
      const movements = await db.query(
        `SELECT shift_id FROM public.cash_shift_movements ORDER BY created_at, id;`,
      );
      assert.deepEqual(
        shifts.rows.map((row) => row.id).sort(),
        [...expectedShiftIds].sort(),
      );
      assert.deepEqual(
        movements.rows.map((row) => row.shift_id).sort(),
        [...expectedShiftIds].sort(),
      );
    });
  }

  await asAuthenticated(db, cashierB, async () => {
    const otherShift = await db.query(
      `SELECT id FROM public.cash_shifts WHERE id = $1;`,
      [shiftA.id],
    );
    assert.equal(otherShift.rows.length, 0);
    await closeShiftV3(db, shiftB.id, {
      closingCash: 1800,
      key: 'pk03-close-b-77',
    });
  });
});

test('PK-03 audit: policy dan grant tepat, tanpa policy hosted permisif tersisa', async () => {
  const db = await createHostedDriftDatabase();
  const policies = await db.query(`
    SELECT tablename, policyname, cmd
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN (
        'employees',
        'stock_opname_sessions',
        'stock_opname_items',
        'attendance_records',
        'transactions',
        'transaction_items',
        'cash_shifts',
        'cash_shift_movements'
      )
    ORDER BY tablename, cmd, policyname;
  `);
  assert.deepEqual(policies.rows, [
    {
      tablename: 'attendance_records',
      policyname: 'PK03 attendance view',
      cmd: 'SELECT',
    },
    {
      tablename: 'cash_shift_movements',
      policyname: 'PK03 cash movement view',
      cmd: 'SELECT',
    },
    {
      tablename: 'cash_shifts',
      policyname: 'PK03 cash shift view',
      cmd: 'SELECT',
    },
    {
      tablename: 'employees',
      policyname: 'PK03 employee view',
      cmd: 'SELECT',
    },
    {
      tablename: 'employees',
      policyname: 'PK03 employee update safe columns',
      cmd: 'UPDATE',
    },
    {
      tablename: 'stock_opname_items',
      policyname: 'PK03 opname item view',
      cmd: 'SELECT',
    },
    {
      tablename: 'stock_opname_sessions',
      policyname: 'PK03 opname session view',
      cmd: 'SELECT',
    },
    {
      tablename: 'transaction_items',
      policyname: 'PK03 transaction item view',
      cmd: 'SELECT',
    },
    {
      tablename: 'transactions',
      policyname: 'PK03 transaction view',
      cmd: 'SELECT',
    },
  ]);

  const readOnlyTables = [
    'stock_opname_sessions',
    'stock_opname_items',
    'attendance_records',
    'transactions',
    'transaction_items',
    'cash_shifts',
    'cash_shift_movements',
  ];
  for (const table of readOnlyTables) {
    for (const role of ['anon', 'authenticated']) {
      assert.equal(
        (
          await db.query(
            `SELECT has_table_privilege($1, $2, 'SELECT') AS allowed;`,
            [role, `public.${table}`],
          )
        ).rows[0].allowed,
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
          (
            await db.query(
              `SELECT has_table_privilege($1, $2, $3) AS allowed;`,
              [role, `public.${table}`, privilege],
            )
          ).rows[0].allowed,
          false,
          `${role} ${privilege} ${table}`,
        );
      }
    }
  }

  assert.deepEqual(
    (
      await db.query(
        `SELECT has_table_privilege(
           'authenticated', 'public.employees', 'SELECT'
         ) AS allowed;`,
      )
    ).rows[0].allowed,
    false,
  );
  for (const column of [
    'id',
    'name',
    'is_active',
    'created_at',
    'store_id',
    'organization_id',
  ]) {
    assert.equal(
      (
        await db.query(
          `SELECT has_column_privilege(
             'authenticated', 'public.employees', $1, 'SELECT'
           ) AS allowed;`,
          [column],
        )
      ).rows[0].allowed,
      true,
      `authenticated SELECT employees.${column}`,
    );
  }
  assert.deepEqual(
    (
      await db.query(
        `SELECT has_column_privilege(
           'authenticated', 'public.employees', 'name', 'UPDATE'
         ) AS name_update,
         has_column_privilege(
           'authenticated', 'public.employees', 'is_active', 'UPDATE'
         ) AS active_update,
         has_column_privilege(
           'authenticated', 'public.employees', 'pin_hash', 'SELECT'
         ) AS pin_select,
         has_column_privilege(
           'authenticated', 'public.employees', 'pin_hash', 'UPDATE'
         ) AS pin_update;`,
      )
    ).rows[0],
    {
      name_update: true,
      active_update: true,
      pin_select: false,
      pin_update: false,
    },
  );
});

test('PK-03 replay: migration dapat dijalankan ulang tanpa error', async () => {
  const db = await createHostedDriftDatabase();
  const migration = await readFile(hardeningUrl, 'utf8');
  await db.exec(migration);
  await db.exec(migration);
});
