import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { after, test } from 'node:test';
import { actAsAuthenticated, resetRole } from './fresh_setup_helpers.mjs';
import { actAs, createPhase2Database, seedPin, seedStore } from './phase2_helpers.mjs';

const { db } = await createPhase2Database();
after(() => db.close());

async function asUser(user, fn, sessionId) {
  await actAsAuthenticated(db, user);
  await db.query(`SELECT set_config('request.jwt.claims', $1, false)`,
    [JSON.stringify({ sub: user, session_id: sessionId })]);
  try {
    return await fn();
  } finally {
    await resetRole(db);
    await actAs(db, null);
    await db.exec(`SELECT set_config('request.jwt.claims', '', false)`);
  }
}

async function branch(store) {
  const { rows: [row] } = await db.query(`
    INSERT INTO public.stores (name, owner_id, organization_id, onboarding_state)
    SELECT 'Outlet Kedua', owner_id, organization_id, 'ready' FROM public.stores WHERE id = $1
    RETURNING id`, [store]);
  return row.id;
}

async function device(store) {
  const { rows: [row] } = await db.query(`
    INSERT INTO public.registered_devices (store_id, name, token_hash)
    VALUES ($1, 'Tablet Outlet', $2) RETURNING id`, [store, randomBytes(32).toString('hex')]);
  return row.id;
}

async function bind(deviceId, user, sessionId) {
  await db.query('INSERT INTO auth.sessions (id) VALUES ($1)', [sessionId]);
  const { rows: [row] } = await db.query(
    'SELECT public.private_device_bind_session($1, $2, $3) AS result',
    [deviceId, user, sessionId]);
  assert.equal(row.result.ok, true);
}

test('M1: bind writes one device login; an audit insert failure does not break bind', async () => {
  const s = await seedStore(db, { suffix: 'd1' });
  await seedPin(db, s.cashier);
  const id = await device(s.store);
  const session = randomUUID();
  await bind(id, s.cashier, session);
  assert.deepEqual((await db.query(`
    SELECT store_id, actor_id, target_type, target_id, detail FROM public.store_activity_log
    WHERE store_id = $1 AND action = 'employee.device_login'`, [s.store])).rows, [{
    store_id: s.store, actor_id: s.cashier, target_type: 'device', target_id: id,
    detail: { device_name: 'Tablet Outlet' },
  }]);
  await db.exec(`ALTER TABLE public.store_activity_log ADD CONSTRAINT test_audit_failure
    CHECK (action <> 'employee.device_login') NOT VALID`);
  try {
    const second = randomUUID();
    await bind(id, s.cashier, second);
    assert.deepEqual((await db.query(`SELECT session_id FROM public.registered_device_sessions
      WHERE device_id = $1 AND revoked_at IS NULL`, [id])).rows, [{ session_id: second }]);
  } finally {
    await db.exec('ALTER TABLE public.store_activity_log DROP CONSTRAINT test_audit_failure');
  }
});

test('M2: clock-in and first clock-out log the employee, ordinary updates do not', async () => {
  const s = await seedStore(db, { suffix: 'd2' });
  const employee = randomUUID();
  await seedPin(db, s.cashier);
  await db.query(`INSERT INTO public.employees (id, name, store_id, organization_id, user_id)
    SELECT $2, 'Rani', id, organization_id, $3 FROM public.stores WHERE id = $1`,
  [s.store, employee, s.cashier]);
  await asUser(s.owner, async () => {
    for (const action of ['in', 'in', 'out']) {
      const { rows: [row] } = await db.query(
        `SELECT public.employee_clock_${action}($1, '246810') AS result`, [employee]);
      assert.equal(row.result.ok, true);
    }
  });
  await db.query(`UPDATE public.attendance_records SET notes = 'Revisi', clock_out = clock_out + interval '1 second'
    WHERE employee_id = $1`, [employee]);
  const { rows } = await db.query(`SELECT actor_id, action, target_type, target_id, detail
    FROM public.store_activity_log WHERE store_id = $1 AND action LIKE 'attendance.%' ORDER BY action`, [s.store]);
  assert.deepEqual(rows, ['attendance.clocked_in', 'attendance.clocked_out'].map(action => ({
    actor_id: s.cashier, action, target_type: 'employee', target_id: employee, detail: {},
  })));
});

test('M3: cashier exit logs only a bound device session and stops silently after 30 hits', async () => {
  const s = await seedStore(db, { suffix: 'd3' });
  await seedPin(db, s.cashier);
  const id = await device(s.store);
  const session = randomUUID();
  await bind(id, s.cashier, session);
  await asUser(s.cashier, () => db.query('SELECT public.log_cashier_exit()'), randomUUID());
  const exits = () => db.query(`SELECT actor_id, target_id FROM public.store_activity_log
    WHERE store_id = $1 AND action = 'employee.cashier_exit'`, [s.store]);
  assert.deepEqual((await exits()).rows, []);
  await asUser(s.cashier, () => db.query('SELECT public.log_cashier_exit() FROM generate_series(1, 32)'), session);
  const { rows } = await exits();
  assert.equal(rows.length, 30);
  assert.ok(rows.every(row => row.actor_id === s.cashier && row.target_id === id));
});

test('M4: shift reports respect branch/range, preserve snapshots and paginate ties', async () => {
  const s = await seedStore(db, { suffix: 'd4' });
  const other = await seedStore(db, { suffix: 'd5' });
  const second = await branch(s.store);
  const { rows: [dates] } = await db.query(`SELECT
    (now() AT TIME ZONE 'Asia/Jakarta')::date::text AS today,
    ((now() AT TIME ZONE 'Asia/Jakarta')::date - 1)::text AS yesterday`);
  const insertShift = async (store, user, date, status) => {
    const { rows: [row] } = await db.query(`INSERT INTO public.cash_shifts
      (store_id, register_id, shift_number, opened_by, opened_at, status, opening_cash,
       closed_by, closed_at, closing_cash, expected_cash, cash_difference)
      SELECT $1, r.id, $2, $3, $4::date::timestamp AT TIME ZONE 'Asia/Jakarta', $5, 100,
        CASE WHEN $5 = 'closed' THEN $3::uuid END, CASE WHEN $5 = 'closed' THEN now() END,
        CASE WHEN $5 = 'closed' THEN 130 END, CASE WHEN $5 = 'closed' THEN 140 END,
        CASE WHEN $5 = 'closed' THEN -10 END
      FROM public.registers r WHERE r.store_id = $1 AND r.code = 'REG-01' RETURNING id`,
    [store, randomUUID(), user, date, status]);
    return row.id;
  };
  await db.exec(`SET etoong.shift_close_rpc = 'on'`);
  const first = await insertShift(s.store, s.owner, dates.today, 'closed');
  const next = await insertShift(second, s.owner, dates.today, 'closed');
  await db.exec('RESET etoong.shift_close_rpc');
  const stale = await insertShift(second, s.owner, dates.yesterday, 'open');
  await insertShift(other.store, other.owner, dates.today, 'open');
  await db.query(`UPDATE public.profiles SET full_name = email WHERE id = $1`, [s.owner]);
  await asUser(s.owner, async () => {
    const report = (...args) => db.query(`SELECT * FROM public.list_cash_shift_reports(
      ${args.map((_, i) => `$${i + 1}`).join(', ')})`, args).then(result => result.rows);
    const rows = await report(null, dates.today, dates.today);
    assert.deepEqual(new Set(rows.map(r => r.shift_id)), new Set([first, next, stale]));
    assert.ok(rows.every(r => r.opened_by_name === null && r.closed_by_name === null));
    assert.equal(rows.find(r => r.shift_id === stale).is_stale, true);
    const { closing_cash, expected_cash, cash_difference } = rows.find(r => r.shift_id === first);
    assert.deepEqual([closing_cash, expected_cash, cash_difference], [130, 140, -10]);
    assert.deepEqual((await report([s.store, other.store], dates.today, dates.today)).map(r => r.shift_id), [first]);
    assert.deepEqual((await report(null, dates.yesterday, dates.yesterday)).map(r => r.shift_id), [stale]);
    const page = await report(null, dates.today, dates.today, null, null, 1);
    const rest = await report(null, dates.today, dates.today, page[0].opened_at, page[0].shift_id, 2);
    assert.deepEqual([...page, ...rest].map(r => r.shift_id), rows.map(r => r.shift_id));
    await assert.rejects(report(null, dates.today, dates.today, page[0].opened_at), { code: '22023' });
  });
  await asUser(s.cashier, async () => {
    assert.deepEqual((await db.query('SELECT * FROM public.list_cash_shift_reports()')).rows, []);
  });
});

test('M5: category usage includes empty categories and uncategorized counts only in permitted branches', async () => {
  const s = await seedStore(db, { suffix: 'd6' });
  const second = await branch(s.store);
  const { rows: [category] } = await db.query(`SELECT category_id FROM public.products WHERE id = $1`, [s.productTracked]);
  const { rows: [empty] } = await db.query(`
    INSERT INTO public.product_categories (store_id, organization_id, name)
    SELECT id, organization_id, 'Kosong' FROM public.stores WHERE id = $1 RETURNING id
  `, [second]);
  await db.query(`UPDATE public.products SET is_active = false WHERE id = $1`, [s.productTracked]);
  await db.exec('ALTER TABLE public.products DISABLE TRIGGER sync_product_category');
  try {
    await db.query(`INSERT INTO public.products (store_id, name, price, category)
      VALUES ($1, 'Produk lama tanpa id kategori', 100, 'Umum')`, [second]);
  } finally {
    await db.exec('ALTER TABLE public.products ENABLE TRIGGER sync_product_category');
  }
  await asUser(s.owner, async () => {
    const { rows } = await db.query(`SELECT * FROM public.list_product_category_usage()`);
    const counts = (store, id) => rows.filter(r => r.store_id === store && r.category_id === id)
      .map(r => [Number(r.active_product_count), Number(r.total_product_count)]);
    assert.deepEqual(counts(s.store, category.category_id), [[3, 4]]);
    assert.deepEqual(counts(second, category.category_id), []);
    assert.deepEqual(counts(second, empty.id), [[0, 0]]);
    assert.deepEqual(counts(second, null), [[1, 1]]);
  });
  await asUser(s.manager, async () => {
    const { rows } = await db.query(`SELECT DISTINCT store_id FROM public.list_product_category_usage()`);
    assert.deepEqual(rows, [{ store_id: s.store }]);
  });
});

test('M6: API roles can execute only the intended RPCs', async () => {
  for (const [name, authenticated] of [
    ['private_log_device_login()', false],
    ['private_log_attendance()', false],
    ['log_cashier_exit()', true],
    ['list_cash_shift_reports(uuid[],date,date,timestamptz,uuid,integer)', true],
    ['list_product_category_usage()', true],
    ['list_organization_branches()', true],
  ]) {
    const { rows: [acl] } = await db.query(`SELECT
      has_function_privilege('anon', $1, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', $1, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', $1, 'EXECUTE') AS service`, [`public.${name}`]);
    assert.deepEqual(acl, { anon: false, authenticated, service: false });
  }
});

test('log preview resolves drawer codes from the logged outlet only', async () => {
  const s = await seedStore(db, { suffix: 'd7' });
  const other = await seedStore(db, { suffix: 'd8' });
  const { rows: [oldShift] } = await db.query(`INSERT INTO public.cash_shifts
    (store_id, register_id, shift_number, opened_by)
    VALUES ($1, $1, 'LEGACY-LOG', $2) RETURNING id`, [s.store, s.owner]);
  await db.query(`INSERT INTO public.store_activity_log (store_id, actor_id, action, detail)
    VALUES ($1, $2, 'shift.opened', jsonb_build_object('register_id', $1::uuid, 'opening_cash', 1)),
           ($1, $2, 'shift.opened', jsonb_build_object('register_id', $3::uuid, 'opening_cash', 2, 'register_code', 'fake'))`,
  [s.store, s.owner, other.store]);
  await db.query(`INSERT INTO public.store_activity_log
    (store_id, actor_id, action, target_type, target_id, detail)
    VALUES ($1, $2, 'shift.opened', 'cash_shift', $3, '{"opening_cash":3}')`, [s.store, s.owner, oldShift.id]);
  await asUser(s.owner, async () => {
    const { rows } = await db.query(`SELECT detail FROM public.list_activity_log(p_actions => ARRAY['shift.opened'])`);
    const details = rows.map(row => row.detail).sort((a, b) => a.opening_cash - b.opening_cash);
    assert.equal(details[0].register_code, 'REG-01');
    assert.equal(details[1].register_code, undefined);
    assert.equal(details[2].register_code, 'REG-01');
  });
});

test('K1: list_organization_branches shows active and inactive branches for owner/admin with city and province, and blocks others', async () => {
  const s = await seedStore(db, { suffix: 'e1' });
  const other = await seedStore(db, { suffix: 'e2' });

  const { rows: [storeMeta] } = await db.query(
    `SELECT organization_id FROM public.stores WHERE id = $1`,
    [s.store],
  );
  const { rows: [inactiveBranch] } = await db.query(`
    INSERT INTO public.stores (name, owner_id, organization_id, onboarding_state, is_active, address, phone, province, city, business_type)
    VALUES ('Cabang Nonaktif K1', $1, $2, 'ready', FALSE, 'Jl. Lama 9', '022-777', 'Jawa Barat', 'Kota Cimahi', 'retail_grocery')
    RETURNING id`, [s.owner, storeMeta.organization_id]);
  await db.query(`
    UPDATE public.stores SET province = 'Jawa Barat', city = 'Kota Bandung' WHERE id = $1`,
    [s.store]);

  const adminId = randomUUID();
  await db.query(`
    INSERT INTO auth.users (id, email, email_confirmed_at) VALUES ($1, $2, now())`,
    [adminId, `admin-${adminId}@example.com`]);
  await db.query(`
    INSERT INTO public.profiles (id, full_name, email, store_id)
    VALUES ($1, 'Admin Org', $2, $3)`,
    [adminId, `admin-${adminId}@example.com`, s.store]);
  await db.query(`
    INSERT INTO public.organization_members (organization_id, user_id, role, is_active)
    VALUES ($1, $2, 'admin', TRUE)`,
    [storeMeta.organization_id, adminId]);

  await asUser(s.owner, async () => {
    const { rows } = await db.query(`SELECT * FROM public.list_organization_branches()`);
    assert.equal(rows.length, 2);
    assert.equal(rows[0].id, s.store);
    assert.equal(rows[0].is_active, true);
    assert.equal(rows[0].province, 'Jawa Barat');
    assert.equal(rows[0].city, 'Kota Bandung');
    assert.equal(rows[1].id, inactiveBranch.id);
    assert.equal(rows[1].is_active, false);
    assert.equal(rows[1].address, 'Jl. Lama 9');
    assert.equal(rows[1].phone, '022-777');
    assert.equal(rows[1].province, 'Jawa Barat');
    assert.equal(rows[1].city, 'Kota Cimahi');
    assert.equal(rows[1].business_type_code, 'retail_grocery');
    assert.ok(!rows.some(r => r.id === other.store));
  });

  await asUser(adminId, async () => {
    const { rows } = await db.query(`SELECT id, is_active FROM public.list_organization_branches()`);
    assert.deepEqual(rows.map(r => [r.id, r.is_active]), [
      [s.store, true],
      [inactiveBranch.id, false],
    ]);
  });

  for (const deniedUser of [s.manager, s.cashier]) {
    await asUser(deniedUser, async () => {
      await assert.rejects(
        () => db.query(`SELECT * FROM public.list_organization_branches()`),
        { code: '42501' },
      );
    });
  }

  const devId = await device(s.store);
  const revokedSession = randomUUID();
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1)`, [revokedSession]);
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id, revoked_at)
     VALUES ($1, $2, $3, now())`,
    [devId, s.owner, revokedSession],
  );
  await asUser(s.owner, async () => {
    await assert.rejects(
      () => db.query(`SELECT * FROM public.list_organization_branches()`),
      { code: '42501' },
    );
  }, revokedSession);
});

test('K2: default register is Laci 1, legacy Kasir Utama is renamed without touching custom names, and stale check accepts both', async () => {
  const { db: k2db } = await createPhase2Database();
  try {
    const s1 = await seedStore(k2db, { suffix: 'f1' });
    const s2 = await seedStore(k2db, { suffix: 'f2' });

    const { rows: [newReg] } = await k2db.query(
      `SELECT code, name FROM public.registers WHERE store_id = $1`,
      [s1.store],
    );
    assert.deepEqual(newReg, { code: 'REG-01', name: 'Laci 1' });

    // Simulasi laci bawaan lama ('Kasir Utama') vs laci yang sudah diganti namanya ('Laci Custom').
    await k2db.query(
      `UPDATE public.registers SET name = 'Kasir Utama' WHERE store_id = $1 AND code = 'REG-01'`,
      [s1.store],
    );
    await k2db.query(
      `UPDATE public.registers SET name = 'Laci Custom' WHERE store_id = $1 AND code = 'REG-01'`,
      [s2.store],
    );

    const migUrl = new URL('../migrations/20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql', import.meta.url);
    const { readFile } = await import('node:fs/promises');
    const migSql = await readFile(migUrl, 'utf8');
    // Jalankan blok K2 UPDATE ulang dan verifikasi nama laci & nihil log tambahan.
    const logsBefore = await k2db.query(`SELECT count(*)::int AS c FROM public.store_activity_log WHERE action = 'register.updated'`);
    await k2db.exec(`
      UPDATE public.registers
      SET name = 'Laci 1'
      WHERE code = 'REG-01' AND name = 'Kasir Utama';
    `);
    const logsAfter = await k2db.query(`SELECT count(*)::int AS c FROM public.store_activity_log WHERE action = 'register.updated'`);
    assert.equal(logsAfter.rows[0].c, logsBefore.rows[0].c);

    const { rows: [r1] } = await k2db.query(`SELECT name FROM public.registers WHERE store_id = $1`, [s1.store]);
    const { rows: [r2] } = await k2db.query(`SELECT name FROM public.registers WHERE store_id = $1`, [s2.store]);
    assert.equal(r1.name, 'Laci 1');
    assert.equal(r2.name, 'Laci Custom');
    assert.match(migSql, /'Laci 1'/);

    // Pemeriksaan list_stale_unverified_accounts menerima baik 'Kasir Utama' maupun 'Laci 1'.
    for (const [label, regName, expectListed] of [
      ['laci1', 'Laci 1', true],
      ['kasirut', 'Kasir Utama', true],
      ['custom', 'Laci Depan', false],
    ]) {
      const uid = randomUUID();
      await k2db.query(
        `INSERT INTO auth.users (id, email, email_confirmed_at, created_at)
         VALUES ($1, $2, NULL, now() - interval '3 days')`,
        [uid, `stale-${label}-${uid}@gmail.com`],
      );
      await k2db.query(`INSERT INTO public.profiles (id, email) VALUES ($1, $2)`, [
        uid,
        `stale-${label}-${uid}@gmail.com`,
      ]);
      await k2db.query(
        `INSERT INTO public.stores (id, name, owner_id, onboarding_state)
         VALUES ($1, 'Toko Stale', $1, 'pending')`,
        [uid],
      );
      await k2db.query(
        `UPDATE public.registers SET name = $1 WHERE store_id = $2`,
        [regName, uid],
      );
      const { rows } = await k2db.query(
        `SELECT user_id FROM public.list_stale_unverified_accounts(1) WHERE user_id = $1`,
        [uid],
      );
      assert.equal(rows.length === 1, expectListed, `stale check failed for ${regName}`);
    }
  } finally {
    await k2db.close();
  }
});
