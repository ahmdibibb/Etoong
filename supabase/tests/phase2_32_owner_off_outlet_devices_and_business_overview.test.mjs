// PGlite test: Pemilik keluar dari perangkat outlet & get_business_overview (phase2_32)
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { after, test } from 'node:test';
import { actAsAuthenticated, resetRole } from './fresh_setup_helpers.mjs';
import { actAs, createPhase2Database, seedPin, seedStore } from './phase2_helpers.mjs';

const MIGRATION =
  '20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql';

async function asUser(db, user, fn, claims = {}) {
  await actAsAuthenticated(db, user ?? '');
  await db.query(`SELECT set_config('request.jwt.claims', $1, false)`, [
    JSON.stringify({ sub: user, ...claims }),
  ]);
  try {
    return await fn();
  } finally {
    await resetRole(db);
    await actAs(db, null);
    await db.exec(`SELECT set_config('request.jwt.claims', '', false)`);
  }
}

async function seedDevice(db, storeId, { name = 'Tablet Outlet', tokenByte = 'a' } = {}) {
  const deviceId = randomUUID();
  await db.query(
    `INSERT INTO public.registered_devices (id, store_id, name, token_hash)
     VALUES ($1, $2, $3, $4)`,
    [deviceId, storeId, name, tokenByte.repeat(64 / tokenByte.length)],
  );
  return deviceId;
}

async function seedDeviceSession(db, { deviceId, userId }) {
  const sessionId = randomUUID();
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1)`, [sessionId]);
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id)
     VALUES ($1, $2, $3)`,
    [deviceId, userId, sessionId],
  );
  return sessionId;
}

// ─── Merah sebelum migration 20261206000000 ──────────────────────────────────
test('merah-sebelum-migration: get_business_overview belum ada dan Pemilik masih di roster', async (t) => {
  const { db } = await createPhase2Database({ skipFiles: [MIGRATION] });
  t.after(() => db.close());

  const s = await seedStore(db, { suffix: 'a0' });
  await seedPin(db, s.owner);
  await seedPin(db, s.cashier);
  const dev = await seedDevice(db, s.store, { tokenByte: '0' });

  const roster = (
    await db.query(`SELECT employee_id FROM public.private_device_employees($1)`, [dev])
  ).rows;
  assert.equal(roster.some((r) => r.employee_id === s.owner), true);

  const fn = await db.query(
    `SELECT to_regprocedure('public.get_business_overview(integer)') AS fn`,
  );
  assert.equal(fn.rows[0].fn, null);
});

// ─── Suite utama setelah migration ───────────────────────────────────────────
const { db } = await createPhase2Database();
after(() => db.close());

test('D1: Pemilik melihat perangkat aktif dari semua cabangnya dan bisa memfilter cabang', async () => {
  const s = await seedStore(db, { suffix: 'd1' });
  const foreign = await seedStore(db, { suffix: 'd2' });
  const branch = await seedDeviceBranch(db, s.store);
  const a = await seedDevice(db, s.store, { name: 'Tablet Utama', tokenByte: 'd1' });
  const b = await seedDevice(db, branch, { name: 'Tablet Kedua', tokenByte: 'd2' });
  const revoked = await seedDevice(db, branch, { name: 'Tablet Lama', tokenByte: 'd3' });
  await seedDevice(db, foreign.store, { tokenByte: 'd4' });
  await db.query('UPDATE public.registered_devices SET revoked_at = now() WHERE id = $1', [revoked]);

  await asUser(db, s.owner, async () => {
    const all = await db.query('SELECT id, store_id, store_name FROM public.list_devices()');
    const onlyBranch = await db.query('SELECT id, store_id, store_name FROM public.list_devices($1)', [branch]);
    const branchRow = { id: b, store_id: branch, store_name: 'Outlet Kedua' };
    assert.deepEqual(all.rows, [branchRow, { id: a, store_id: s.store, store_name: 'Toko d1' }]);
    assert.deepEqual(onlyBranch.rows, [branchRow]);
    await assert.rejects(
      db.query('SELECT * FROM public.list_devices($1)', [foreign.store]),
      { code: '42501', message: 'Hanya Pemilik yang boleh melihat perangkat' },
    );
  });
});

test('D1: Pemilik membuka blokir dan mencabut perangkat tanpa pindah cabang', async () => {
  const s = await seedStore(db, { suffix: 'd3' });
  const branch = await seedDeviceBranch(db, s.store);
  const device = await seedDevice(db, branch, { tokenByte: 'd5' });
  await db.query(`UPDATE public.registered_devices SET blocked_until = now() + interval '1 hour' WHERE id = $1`, [device]);
  const session = await seedDeviceSession(db, { deviceId: device, userId: s.cashier });

  await asUser(db, s.owner, async () => {
    assert.deepEqual((await db.query('SELECT public.unlock_device($1) AS result', [device])).rows[0].result,
      { ok: true });
    assert.deepEqual((await db.query('SELECT public.revoke_device($1) AS result', [device])).rows[0].result,
      { ok: true, sessions_deleted: true });
  }, passwordClaims());

  const { rows: [row] } = await db.query(`SELECT d.blocked_until, d.revoked_by, p.store_id AS active_store,
      (SELECT count(*)::int FROM auth.sessions WHERE id = $2) AS auth_sessions,
      (SELECT count(*)::int FROM public.security_rate_limits WHERE kind = 'admin' AND key = $3) AS branch_limits
    FROM public.registered_devices d JOIN public.profiles p ON p.id = d.revoked_by
    WHERE d.id = $1`, [device, session, branch]);
  assert.deepEqual(row, {
    blocked_until: null, revoked_by: s.owner, active_store: s.store, auth_sessions: 0, branch_limits: 1,
  });
});

test('D1: Manajer dan Pemilik asing mendapat penolakan yang sama dengan ID acak', async () => {
  const s = await seedStore(db, { suffix: 'd4' });
  const foreign = await seedStore(db, { suffix: 'd5' });
  const device = await seedDevice(db, s.store, { tokenByte: 'd6' });
  for (const user of [s.manager, foreign.owner]) {
    await asUser(db, user, async () => {
      for (const fn of ['revoke_device', 'unlock_device']) {
        for (const id of [device, randomUUID()]) {
          await assert.rejects(db.query(`SELECT public.${fn}($1)`, [id]), {
            code: '42501', message: 'Hanya Pemilik yang boleh mencabut perangkat',
          });
        }
      }
    }, passwordClaims());
  }
});

async function seedDeviceBranch(db, store) {
  const id = randomUUID();
  await db.query(`INSERT INTO public.stores (id, name, owner_id, organization_id, onboarding_state)
    SELECT $2, 'Outlet Kedua', owner_id, organization_id, 'ready'
    FROM public.stores WHERE id = $1`, [store, id]);
  return id;
}

function passwordClaims() {
  return { amr: [{ method: 'password', timestamp: Math.floor(Date.now() / 1000) }] };
}

test('B1: predikat sesi perangkat Pemilik setara dengan private_store_role_of', async () => {
  const s = await seedStore(db, { suffix: 'b1' });
  const inactiveBranch = await seedDeviceBranch(db, s.store);
  await db.query('UPDATE public.stores SET is_active = FALSE WHERE id = $1', [inactiveBranch]);

  const storeMemberOwner = randomUUID();
  await db.query('INSERT INTO auth.users (id, email) VALUES ($1, $2)', [
    storeMemberOwner, 'store-owner-b1@example.com',
  ]);
  await db.query(
    'INSERT INTO public.profiles (id, full_name, email, store_id) VALUES ($1, $2, $3, $4)',
    [storeMemberOwner, 'Pemilik anggota cabang', 'store-owner-b1@example.com', s.store],
  );
  await db.query(`
    INSERT INTO public.store_members (store_id, user_id, role, is_active)
    VALUES ($1, $2, 'owner', TRUE)
  `, [s.store, storeMemberOwner]);
  await db.query(`
    INSERT INTO public.organization_members (organization_id, user_id, role, is_active)
    SELECT organization_id, $2::uuid, 'owner', TRUE FROM public.stores WHERE id = $1
    UNION ALL
    SELECT organization_id, $3::uuid, 'admin', TRUE FROM public.stores WHERE id = $1
  `, [s.store, s.warehouse, s.staff]);

  const activeDevice = await seedDevice(db, s.store, { tokenByte: 'b1' });
  const inactiveDevice = await seedDevice(db, inactiveBranch, { tokenByte: 'b2' });
  const owners = [s.owner, s.warehouse, s.staff, storeMemberOwner];
  for (const deviceId of [activeDevice, inactiveDevice]) {
    for (const userId of [...owners, s.manager, s.cashier]) {
      await seedDeviceSession(db, { deviceId, userId });
    }
  }
  const revoked = await seedDeviceSession(db, { deviceId: activeDevice, userId: s.owner });
  await db.query('UPDATE public.registered_device_sessions SET revoked_at = now() WHERE session_id = $1', [revoked]);

  const { rows } = await db.query(`
    SELECT rds.device_id, rds.user_id,
      (public.private_store_role_of(s.id, rds.user_id) = 'owner') IS TRUE AS helper_owner,
      s.is_active AND (
        s.owner_id = rds.user_id
        OR EXISTS (
          SELECT 1 FROM public.organization_members om
          WHERE om.organization_id = s.organization_id AND om.user_id = rds.user_id
            AND om.is_active AND om.role IN ('owner', 'admin')
        )
        OR EXISTS (
          SELECT 1 FROM public.store_members sm
          WHERE sm.store_id = s.id AND sm.user_id = rds.user_id
            AND sm.is_active AND sm.role = 'owner'
        )
      ) AS predicate_owner
    FROM public.registered_device_sessions rds
    JOIN public.registered_devices d ON d.id = rds.device_id
    JOIN public.stores s ON s.id = d.store_id
    WHERE rds.revoked_at IS NULL AND d.id IN ($1, $2)
  `, [activeDevice, inactiveDevice]);

  assert.equal(rows.length, 12);
  for (const row of rows) {
    assert.equal(row.predicate_owner, row.helper_owner, JSON.stringify(row));
  }
  assert.deepEqual(
    rows.filter((row) => row.predicate_owner).map((row) => row.user_id).sort(),
    owners.sort(),
  );
});

test('S1: roster perangkat mengeluarkan Pemilik (stores.owner_id, org owner/admin, store_members owner)', async () => {
  const s = await seedStore(db, { suffix: 'a1' });
  const orgAdmin = randomUUID();
  const storeOwnerMember = randomUUID();
  for (const [id, email] of [
    [orgAdmin, 'orgadmin-s1@example.com'],
    [storeOwnerMember, 'storeowner-s1@example.com'],
  ]) {
    await db.query(
      `INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES ($1, $2, $3::jsonb)`,
      [id, email, JSON.stringify({ full_name: email })],
    );
    await db.query(
      `INSERT INTO public.profiles (id, full_name, email, store_id) VALUES ($1, $2, $3, $4)`,
      [id, email, email, s.store],
    );
    await seedPin(db, id);
  }
  const orgId = (
    await db.query(`SELECT organization_id FROM public.stores WHERE id = $1`, [s.store])
  ).rows[0].organization_id;
  await db.query(
    `INSERT INTO public.organization_members (organization_id, user_id, role, is_active)
     VALUES ($1, $2, 'admin', TRUE)`,
    [orgId, orgAdmin],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'owner', TRUE)`,
    [s.store, storeOwnerMember],
  );
  for (const uid of [s.owner, s.manager, s.cashier, s.warehouse, s.staff]) {
    await seedPin(db, uid);
  }
  const dev = await seedDevice(db, s.store, { tokenByte: '1' });

  const { rows } = await db.query(
    `SELECT employee_id FROM public.private_device_employees($1)`,
    [dev],
  );
  const ids = rows.map((r) => r.employee_id);
  assert.equal(ids.includes(s.owner), false, 'stores.owner_id tidak boleh tampil');
  assert.equal(ids.includes(orgAdmin), false, 'organization_members admin tidak boleh tampil');
  assert.equal(ids.includes(storeOwnerMember), false, 'store_members owner tidak boleh tampil');
  assert.equal(ids.includes(s.manager), true);
  assert.equal(ids.includes(s.cashier), true);
  assert.equal(ids.includes(s.warehouse), true);
  assert.equal(ids.includes(s.staff), true);
});

test('S2: private_device_login_subject menolak Pemilik dan meloloskan karyawan', async () => {
  const s = await seedStore(db, { suffix: 'a2' });
  await seedPin(db, s.owner);
  await seedPin(db, s.cashier);
  const dev = await seedDevice(db, s.store, { tokenByte: '2' });

  const ownerSubj = (
    await db.query(
      `SELECT public.private_device_login_subject($1, $2) AS payload`,
      [dev, s.owner],
    )
  ).rows[0].payload;
  assert.equal(ownerSubj.eligible, false);

  const cashierSubj = (
    await db.query(
      `SELECT public.private_device_login_subject($1, $2) AS payload`,
      [dev, s.cashier],
    )
  ).rows[0].payload;
  assert.equal(cashierSubj.eligible, true);

  await assert.rejects(
    () =>
      db.query(`SELECT public.private_device_align_store($1, $2)`, [dev, s.owner]),
    /42501|Akun tidak dapat masuk/,
  );
});

test('S3: blok pencabutan mencabut sesi perangkat aktif Pemilik, menjaga karyawan, dan idempoten', async () => {
  const { db: preDb } = await createPhase2Database({ skipFiles: [MIGRATION] });
  try {
    const s = await seedStore(preDb, { suffix: 'a3' });
    const dev = await seedDevice(preDb, s.store, { tokenByte: '3' });
    const ownerSess = await seedDeviceSession(preDb, { deviceId: dev, userId: s.owner });
    const cashierSess = await seedDeviceSession(preDb, { deviceId: dev, userId: s.cashier });

    const sql = await readFile(new URL(`../migrations/${MIGRATION}`, import.meta.url), 'utf8');
    await preDb.exec(sql);
    await preDb.exec(sql);

    const ownerRds = (
      await preDb.query(
        `SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`,
        [ownerSess],
      )
    ).rows[0];
    assert.ok(ownerRds.revoked_at, 'sesi Pemilik harus dicabut');
    const ownerAuth = (
      await preDb.query(`SELECT id FROM auth.sessions WHERE id = $1`, [ownerSess])
    ).rows;
    assert.equal(ownerAuth.length, 0, 'auth.sessions Pemilik harus dihapus');

    const cashierRds = (
      await preDb.query(
        `SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`,
        [cashierSess],
      )
    ).rows[0];
    assert.equal(cashierRds.revoked_at, null, 'sesi karyawan tidak boleh dicabut');
    const cashierAuth = (
      await preDb.query(`SELECT id FROM auth.sessions WHERE id = $1`, [cashierSess])
    ).rows;
    assert.equal(cashierAuth.length, 1, 'auth.sessions karyawan harus tetap ada');
  } finally {
    await preDb.close();
  }
});

test('S4: get_business_overview cocok dengan get_daily_summaries, list_open_shifts, Product.isLowStock, dan isolasi', async () => {
  const s = await seedStore(db, { suffix: 'a4' });
  const branch2 = randomUUID();
  const branchNoPerm = randomUUID();
  const foreign = await seedStore(db, { suffix: 'a5' });

  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, organization_id, onboarding_state)
     SELECT $2, 'Cabang Dua', s.owner_id, s.organization_id, 'ready'
     FROM public.stores s WHERE s.id = $1`,
    [s.store, branch2],
  );
  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, organization_id, onboarding_state)
     SELECT $2, 'Cabang Tanpa Izin', s.owner_id, s.organization_id, 'ready'
     FROM public.stores s WHERE s.id = $1`,
    [s.store, branchNoPerm],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'manager', TRUE), ($1, $3, 'cashier', TRUE)`,
    [branch2, s.manager, s.cashier],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'cashier', TRUE)`,
    [branchNoPerm, s.manager],
  );

  // Register & shifts: 1 stale di s.store, 1 hari ini di branch2 (REG-01 otomatis dibuat trigger store)
  const reg1 = (
    await db.query(`SELECT id FROM public.registers WHERE store_id = $1 AND code = 'REG-01'`, [s.store])
  ).rows[0].id;
  const reg2 = (
    await db.query(`SELECT id FROM public.registers WHERE store_id = $1 AND code = 'REG-01'`, [branch2])
  ).rows[0].id;
  const jakartaTodayMidnight = `timezone('Asia/Jakarta', date_trunc('day', timezone('Asia/Jakarta', now())))`;
  const shift1OpenedAt = `(${jakartaTodayMidnight} - interval '14 hours')`;
  const shift2OpenedAt = `(${jakartaTodayMidnight} + interval '5 minutes')`;
  const shift1 = randomUUID();
  const shift2 = randomUUID();
  await db.query(
    `INSERT INTO public.cash_shifts (id, store_id, register_id, shift_number, opened_by, status, opened_at)
     VALUES
       ($1, $2, $3, 'S-01', $4, 'open', ${shift1OpenedAt}),
       ($5, $6, $7, 'S-02', $4, 'open', ${shift2OpenedAt})`,
    [shift1, s.store, reg1, s.cashier, shift2, branch2, reg2],
  );

  const regForeign = (
    await db.query(`SELECT id FROM public.registers WHERE store_id = $1 AND code = 'REG-01'`, [foreign.store])
  ).rows[0].id;
  const shiftForeign = randomUUID();
  await db.query(
    `INSERT INTO public.cash_shifts (id, store_id, register_id, shift_number, opened_by, status, opened_at)
     VALUES ($1, $2, $3, 'S-F1', $4, 'open', now())`,
    [shiftForeign, foreign.store, regForeign, foreign.cashier],
  );

  const txYesterdayVoided = randomUUID();
  const txToday1 = randomUUID();
  const txToday2 = randomUUID();
  const todayMidnightUtc = `(${jakartaTodayMidnight} + interval '5 minutes')`;
  const yesterdayJakarta = `(${jakartaTodayMidnight} - interval '1 hour')`;
  await actAs(db, s.cashier);
  try {
    await db.query(
      `INSERT INTO public.transactions (id, store_id, register_id, shift_id, invoice_number, subtotal, discount_amount, tax_amount, total_amount, payment_method, cashier_id, status, created_at, voided_at, voided_by, void_reason)
       VALUES
         ($1, $2, $3, $4, 'INV-1', 20000, 0, 0, 20000, 'Cash', $5, 'voided', ${yesterdayJakarta}, ${todayMidnightUtc}, $6, 'Salah input'),
         ($7, $2, $3, $4, 'INV-2', 50000, 5000, 4500, 49500, 'Cash', $5, 'completed', ${todayMidnightUtc}, NULL, NULL, NULL),
         ($8, $9, $10, $11, 'INV-3', 30000, 0, 0, 30000, 'Cash', $5, 'completed', ${todayMidnightUtc}, NULL, NULL, NULL)`,
      [
        txYesterdayVoided,
        s.store,
        reg1,
        shift1,
        s.cashier,
        s.owner,
        txToday1,
        txToday2,
        branch2,
        reg2,
        shift2,
      ],
    );
    await actAs(db, foreign.cashier);
    await db.query(
      `INSERT INTO public.transactions (id, store_id, register_id, shift_id, invoice_number, subtotal, discount_amount, tax_amount, total_amount, payment_method, cashier_id, status, created_at)
       VALUES ($1, $2, $3, $4, 'INV-FOREIGN', 999000, 0, 0, 999000, 'Cash', $5, 'completed', ${todayMidnightUtc})`,
      [randomUUID(), foreign.store, regForeign, shiftForeign, foreign.cashier],
    );
  } finally {
    await actAs(db, null);
  }

  await db.query(
    `INSERT INTO public.products (id, store_id, name, category, price, current_stock, min_stock, track_stock, is_service, is_active)
     VALUES
       ($1, $2, 'Kopi Low', 'Minuman', 10000, 2, 5, TRUE, FALSE, TRUE),
       ($3, $2, 'Kopi Nonaktif', 'Minuman', 10000, 0, 5, TRUE, FALSE, FALSE),
       ($4, $2, 'Jasa', 'Jasa', 10000, 0, 5, TRUE, TRUE, TRUE),
       ($5, $2, 'Kopi Aman', 'Minuman', 10000, 10, 5, TRUE, FALSE, TRUE),
       ($6, $7, 'Teh Low 1', 'Minuman', 8000, 0, 0, TRUE, FALSE, TRUE),
       ($8, $7, 'Teh Low 2', 'Minuman', 8000, 3, 3, TRUE, FALSE, TRUE)`,
    [
      randomUUID(),
      s.store,
      randomUUID(),
      randomUUID(),
      randomUUID(),
      randomUUID(),
      branch2,
      randomUUID(),
    ],
  );

  const overview = await asUser(db, s.owner, async () => {
    const res = await db.query(`SELECT public.get_business_overview(7) AS ov`);
    return res.rows[0].ov;
  });

  assert.equal(overview.days, 7);
  assert.equal(overview.stores.length, 3, 'Pemilik melihat semua 3 cabang aktif organisasinya');

  for (const storeRow of overview.stores) {
    await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2`, [
      storeRow.store_id,
      s.owner,
    ]);
    const summaries = await asUser(db, s.owner, async () => {
      const res = await db.query(`SELECT public.get_daily_summaries(7) AS list`);
      return res.rows[0].list;
    });
    const todaySummary = summaries[0];
    assert.equal(storeRow.net_sales_today, todaySummary.total_income);
    assert.equal(storeRow.transaction_count_today, todaySummary.transaction_count);
    assert.equal(storeRow.voided_count_today, todaySummary.voided_count);
    assert.equal(storeRow.voided_amount_today, todaySummary.voided_amount);
    const rangeSum = summaries.reduce((sum, d) => sum + d.total_income, 0);
    assert.equal(storeRow.net_sales_range, rangeSum);
    assert.equal(storeRow.daily.length, 7);

    const shifts = await asUser(db, s.owner, async () => {
      const res = await db.query(`SELECT * FROM public.list_open_shifts($1::uuid[])`, [
        [storeRow.store_id],
      ]);
      return res.rows;
    });
    assert.equal(storeRow.open_shift_count, shifts.length);
    assert.equal(
      storeRow.stale_open_shift_count,
      shifts.filter((x) => x.is_stale).length,
    );
  }

  assert.deepEqual(overview.totals, {
    net_sales_today: 55000,
    transaction_count_today: 2,
    voided_count_today: 1,
    voided_amount_today: 20000,
    net_sales_range: 75000,
    open_shift_count: 2,
    stale_open_shift_count: 1,
    low_stock_count: 3,
  });

  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2`, [
    s.store,
    s.manager,
  ]);
  const mgrOverview = await asUser(db, s.manager, async () => {
    const res = await db.query(`SELECT public.get_business_overview(7) AS ov`);
    return res.rows[0].ov;
  });
  assert.deepEqual(
    mgrOverview.stores.map((x) => x.store_id).sort(),
    [s.store, branch2].sort(),
  );

  const clampedLow = await asUser(db, s.owner, async () =>
    (await db.query(`SELECT public.get_business_overview(0) AS ov`)).rows[0].ov,
  );
  assert.equal(clampedLow.days, 1);
  assert.equal(clampedLow.stores[0].daily.length, 1);

  const clampedHigh = await asUser(db, s.owner, async () =>
    (await db.query(`SELECT public.get_business_overview(99) AS ov`)).rows[0].ov,
  );
  assert.equal(clampedHigh.days, 31);
  assert.equal(clampedHigh.stores[0].daily.length, 31);

  const dev = await seedDevice(db, s.store, { tokenByte: '4' });
  const revSess = await seedDeviceSession(db, { deviceId: dev, userId: s.manager });
  await db.query(
    `UPDATE public.registered_device_sessions SET revoked_at = now() WHERE session_id = $1`,
    [revSess],
  );
  await assert.rejects(
    () =>
      asUser(
        db,
        s.manager,
        () => db.query(`SELECT public.get_business_overview(7)`),
        { session_id: revSess },
      ),
    /42501|dicabut/,
  );

  const { rows: [acl] } = await db.query(`
    SELECT
      has_function_privilege('anon', 'public.get_business_overview(integer)'::regprocedure, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', 'public.get_business_overview(integer)'::regprocedure, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', 'public.get_business_overview(integer)'::regprocedure, 'EXECUTE') AS service_role
  `);
  assert.deepEqual(acl, { anon: false, authenticated: true, service_role: false });
});
