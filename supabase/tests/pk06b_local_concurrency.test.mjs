import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';

const port = Number(process.env.PK06B_TEST_PG_PORT);
const driver = process.env.PK06B_TEST_PG_DRIVER;
const enabled = port > 1024 && port <= 65535 && Boolean(driver);

test('PK06b: deactivation menunggu perubahan role lalu membaca role terbaru', {
  timeout: 20000,
  skip: !enabled && 'Memerlukan PostgreSQL lokal multi-koneksi disposable (PK06B_TEST_PG_PORT & PK06B_TEST_PG_DRIVER)',
}, async (t) => {
  const { default: { Client } } = await import(pathToFileURL(driver));
  const owner = '00000000-0000-0000-0000-000000000001';
  const manager = '00000000-0000-0000-0000-000000000002';
  const target = '00000000-0000-0000-0000-000000000003';
  const store = '10000000-0000-0000-0000-000000000001';
  const employee = '20000000-0000-0000-0000-000000000001';
  const connect = async () => {
    const client = new Client({
      host: '127.0.0.1', port, user: 'postgres', database: 'pk06b_concurrency',
      ssl: false, statement_timeout: 8000, connectionTimeoutMillis: 2000,
    });
    await client.connect();
    t.after(() => client.end());
    return client;
  };
  const [observer, editor, deactivator] = await Promise.all([connect(), connect(), connect()]);
  const schema = await observer.query(`SELECT to_regclass('public.stores') AS stores`);
  assert.equal(schema.rows[0].stores, null, 'Database tes harus kosong');
  await observer.query(`
    CREATE ROLE anon NOLOGIN;
    CREATE ROLE authenticated NOLOGIN;
    CREATE ROLE service_role NOLOGIN;
    CREATE SCHEMA auth;
    CREATE SCHEMA extensions;
    CREATE TABLE auth.users (
      id UUID PRIMARY KEY, email TEXT, email_confirmed_at TIMESTAMPTZ,
      raw_user_meta_data JSONB DEFAULT '{}', raw_app_meta_data JSONB DEFAULT '{}',
      created_at TIMESTAMPTZ DEFAULT now()
    );
    CREATE FUNCTION auth.uid() RETURNS UUID LANGUAGE sql STABLE
      AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::UUID';
  `);
  await observer.query(await readFile(new URL('../complete_fresh_setup.sql', import.meta.url), 'utf8'));
  await observer.query(`GRANT USAGE ON SCHEMA auth TO authenticated, service_role`);
  for (const [id, email, internal] of [
    [owner, 'owner@example.test', false],
    [manager, 'manager@example.test', false],
    [target, 'employee@etoong.internal', true],
  ]) {
    await observer.query(
      `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data, raw_app_meta_data)
       VALUES ($1, $2, now(), $3, $4)`,
      [id, email, { full_name: 'Fixture', etoong_internal: String(internal) }, { etoong_internal: internal }],
    );
  }
  await observer.query(`INSERT INTO public.stores (id, name, owner_id, onboarding_state)
                        VALUES ($1, 'PK06b Test', $2, 'ready')`, [store, owner]);
  await observer.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2`, [store, owner]);
  await observer.query(`INSERT INTO public.store_members (store_id, user_id, role, is_active)
                        VALUES ($1, $2, 'manager', TRUE), ($1, $3, 'staff', TRUE)`, [store, manager, target]);
  await observer.query(
    `INSERT INTO public.employees (id, name, store_id, organization_id, user_id, is_active)
     SELECT $1, 'Fixture', id, organization_id, $2, TRUE FROM public.stores WHERE id = $3`,
    [employee, target, store],
  );

  await editor.query('BEGIN; SET LOCAL ROLE authenticated');
  await editor.query(`SELECT set_config('request.jwt.claim.sub', $1, true)`, [owner]);
  await editor.query(`SELECT public.update_employee_access($1, $2, 'manager')`, [employee, store]);
  await deactivator.query('SET ROLE service_role');
  const deactivation = deactivator.query(
    `SELECT public.deactivate_employee_account($1, $2, $3)`, [manager, employee, store],
  ).then(() => null, (error) => error.code);

  try {
    let blockers = [];
    for (let attempt = 0; attempt < 100 && blockers.length === 0; attempt++) {
      const status = await observer.query(`SELECT pg_blocking_pids($1) AS blockers`, [deactivator.processID]);
      blockers = status.rows[0].blockers;
      if (blockers.length === 0) await delay(20);
    }
    assert.deepEqual(blockers, [editor.processID], 'Kedua transaksi benar-benar tumpang tindih');
  } finally {
    await editor.query('COMMIT');
  }
  assert.equal(await deactivation, '42501', 'Manajer harus membaca role terbaru sebelum menonaktifkan');
  const result = await observer.query(
    `SELECT role, is_active FROM public.store_members WHERE store_id = $1 AND user_id = $2`, [store, target],
  );
  assert.deepEqual(result.rows, [{ role: 'manager', is_active: true }]);
});
