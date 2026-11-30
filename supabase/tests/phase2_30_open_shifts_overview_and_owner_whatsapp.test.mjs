import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { after, test } from 'node:test';
import { actAsAuthenticated, createFreshSetupDatabase, resetRole } from './fresh_setup_helpers.mjs';
import { actAs, seedStore } from './phase2_helpers.mjs';

const oldUser = randomUUID();
const db = await createFreshSetupDatabase({
  beforeMigration: '20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql',
  seed: async (database) => {
    await database.query(`INSERT INTO auth.users (id, email) VALUES ($1, 'legacy@example.test')`, [oldUser]);
  },
});
after(() => db.close());

async function asUser(user, fn, claims = {}) {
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

async function signUp(metadata = {}, domain = 'example.test') {
  const id = randomUUID();
  await db.query(`INSERT INTO auth.users (id, email, raw_user_meta_data)
    VALUES ($1, $2, $3::jsonb)`, [id, `${id}@${domain}`, JSON.stringify(metadata)]);
  return id;
}

const list = async (storeIds = null) =>
  (await db.query('SELECT * FROM public.list_open_shifts($1::uuid[])', [storeIds])).rows;

test('list_open_shifts hanya dapat dieksekusi authenticated dan menolak UID kosong', async () => {
  const { rows } = await db.query(`
    SELECT role, has_function_privilege(role, 'public.list_open_shifts(uuid[])', 'EXECUTE') AS allowed
    FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS roles(role)
  `);
  assert.deepEqual(rows.map((row) => row.allowed), [false, true, false]);
  await asUser(null, () => assert.rejects(() => list(), { code: '42501' }));
});

test('daftar laci menyaring izin, cabang aktif, organisasi dan status; mengurutkan menurut hari Jakarta', async (t) => {
  const main = await seedStore(db, { suffix: '31' });
  const foreign = await seedStore(db, { suffix: '32' });
  const branch = randomUUID();
  const inactive = randomUUID();
  const secondaryRegister = randomUUID();
  await db.query(`
    INSERT INTO public.stores (id, name, owner_id, organization_id, onboarding_state)
    SELECT branch.id, branch.name, s.owner_id, s.organization_id, 'ready'
    FROM public.stores s CROSS JOIN (VALUES ($2::uuid, 'Alfa'), ($3::uuid, 'Nonaktif')) AS branch(id, name)
    WHERE s.id = $1
  `, [main.store, branch, inactive]);
  await db.query(`UPDATE public.stores SET is_active = false WHERE id = $1`, [inactive]);
  await db.query(`INSERT INTO public.registers (id, store_id, code, name)
    VALUES ($1, $2, 'REG-02', 'Laci dua')`, [secondaryRegister, main.store]);
  // Akses ke organisasi kedua pun tidak memperluas lingkup organisasi aktif.
  await db.query(`INSERT INTO public.store_members (store_id, user_id, role)
    VALUES ($1, $2, 'manager')`, [foreign.store, main.owner]);
  await db.query(`
    INSERT INTO public.employees (name, store_id, user_id)
    VALUES ('Nama di daftar karyawan', $1, $2)
  `, [main.store, main.manager]);
  const thirdRegister = randomUUID();
  await db.query(`INSERT INTO public.registers (id, store_id, code, name)
    VALUES ($1, $2, 'REG-03', 'Laci tiga')`, [thirdRegister, main.store]);
  await db.query(`UPDATE public.profiles SET full_name = email WHERE id = $1`, [main.cashier]);

  const checkTime = new Date('2026-12-04T17:01:00Z');
  t.mock.timers.enable({ apis: ['Date'], now: checkTime });
  await db.exec('BEGIN');
  try {
    assert.equal((await db.query('SELECT now() AS now')).rows[0].now.toISOString(), checkTime.toISOString());
    const insertShift = (storeId, registerId, suffix, opener, utcOffset, status = 'open') =>
      db.query(`
        INSERT INTO public.cash_shifts
          (store_id, register_id, shift_number, opened_by, opened_at, status, opening_cash, notes)
        VALUES ($1, $2, $3, $4,
          (((now() AT TIME ZONE 'Asia/Jakarta')::date - 1)::timestamp AT TIME ZONE 'UTC') + $5::interval,
          $6, 987654, 'catatan rahasia')
      `, [storeId, registerId, suffix, opener, utcOffset, status]);
    await insertShift(main.store, main.store, 'lama utama', main.manager, '16:59');
    await insertShift(branch, branch, 'lama alfa', main.staff, '16:59');
    await insertShift(main.store, secondaryRegister, 'tepat tengah malam', main.warehouse, '17:00');
    await insertShift(main.store, thirdRegister, 'hari ini 00:01', main.cashier, '17:01');
    await insertShift(foreign.store, foreign.store, 'organisasi lain', foreign.owner, '17:01');
    await insertShift(inactive, inactive, 'nonaktif', null, '17:01');
    await db.exec(`SET LOCAL etoong.shift_close_rpc = 'on'`);
    await insertShift(main.store, secondaryRegister, 'sudah tutup', main.owner, '17:01', 'closed');

    await asUser(main.owner, async () => {
      const rows = (await db.query('SELECT * FROM public.list_open_shifts()')).rows;
      assert.deepEqual(rows.map((row) => [row.shift_number, row.is_stale, row.opener_name]), [
        ['lama alfa', true, 'staff'],
        ['lama utama', true, 'Nama di daftar karyawan'],
        ['tepat tengah malam', false, 'warehouse'],
        ['hari ini 00:01', false, null],
      ]);
      assert.deepEqual(Object.keys(rows[0]).sort(), [
        'is_stale', 'opened_at', 'opened_by', 'opener_name', 'register_code', 'register_id',
        'register_name', 'shift_id', 'shift_number', 'store_id', 'store_name',
      ]);
      assert.doesNotMatch(JSON.stringify(rows), /@example\.com|987654|catatan rahasia/);
      assert.deepEqual((await list([branch, foreign.store, inactive, randomUUID()]))
        .map((row) => row.store_id), [branch]);
      assert.deepEqual(await list([]), []);
    });
    await asUser(main.manager, async () => {
      assert.deepEqual((await list()).map((row) => row.store_id), [main.store, main.store, main.store]);
      assert.deepEqual(await list([branch, foreign.store]), []);
    });
    await asUser(main.cashier, async () => assert.deepEqual(await list(), []));
  } finally {
    await db.exec('ROLLBACK');
    t.mock.timers.reset();
  }
});

test('sesi perangkat dicabut tidak dapat membaca laci', async () => {
  const { store, manager } = await seedStore(db, { suffix: '33' });
  const sessionId = randomUUID();
  await db.query(`
    WITH device AS (
      INSERT INTO public.registered_devices (store_id, name, token_hash)
      VALUES ($1, 'Perangkat uji', repeat('a', 64)) RETURNING id
    )
    INSERT INTO public.registered_device_sessions (device_id, user_id, session_id, revoked_at)
    SELECT id, $2, $3, now() FROM device
  `, [store, manager, sessionId]);
  await asUser(manager, () => assert.rejects(() => list(), /Sesi perangkat sudah dicabut/), {
    session_id: sessionId,
  });
});

test('daftar menormalkan WhatsApp, menerima metadata buruk dan mempertahankan akun lama serta internal', async () => {
  const valid = await signUp({ whatsapp: ' +62 812-3456-7890 ' });
  const invalid = await signUp({ whatsapp: '0812-ABC-4567' });
  const empty = await signUp({ whatsapp: '  ' });
  const missing = await signUp({ full_name: 'Nama dari build lama' });
  const internal = await signUp({ etoong_internal: true, whatsapp: '081234567890' }, 'etoong.internal');
  const { rows } = await db.query(`
    SELECT id, full_name, whatsapp, store_id
    FROM public.profiles WHERE id = ANY($1::uuid[])
  `, [[oldUser, valid, invalid, empty, missing, internal]]);
  const profiles = new Map(rows.map((row) => [row.id, row]));
  assert.equal(profiles.get(valid).whatsapp, '+6281234567890');
  assert.equal(profiles.get(valid).full_name, '');
  for (const id of [oldUser, invalid, empty, missing, internal]) {
    assert.equal(profiles.get(id).whatsapp, null);
  }
  assert.equal(profiles.get(missing).full_name, 'Nama dari build lama');
  assert.equal(profiles.get(internal).store_id, null);
  assert.equal(profiles.get(invalid).store_id, invalid);
  assert.equal(profiles.get(empty).store_id, empty);
  assert.equal(profiles.get(missing).store_id, missing);

  for (const value of [
    '08123',
    '0812-3456-7890',
    ' 08123456789',
    '08123456789 ',
    '',
    '0812ABC5678',
    '0812345678901234',
  ]) {
    await assert.rejects(() => db.query(`UPDATE public.profiles SET whatsapp = $1 WHERE id = $2`,
      [value, valid]), { code: '23514', constraint: 'profiles_whatsapp_format' });
  }
});

test('private_normalize_indonesian_phone tertutup untuk peran API dan UPDATE full_name tetap berhasil', async () => {
  const { rows } = await db.query(`
    SELECT role, has_function_privilege(role, 'public.private_normalize_indonesian_phone(text)', 'EXECUTE') AS allowed
    FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS roles(role)
  `);
  assert.deepEqual(rows.map((row) => row.allowed), [false, false, false]);

  const owner = await signUp({ whatsapp: '081234567890' });
  await asUser(owner, async () => {
    await assert.rejects(
      () => db.query(`SELECT public.private_normalize_indonesian_phone('081234567890')`),
      { code: '42501' },
    );
    const updated = await db.query(
      `UPDATE public.profiles SET full_name = 'Nama Diperbarui' WHERE id = $1 RETURNING full_name, whatsapp`,
      [owner],
    );
    assert.deepEqual(updated.rows, [{ full_name: 'Nama Diperbarui', whatsapp: '081234567890' }]);
  });
});

test('RLS menjaga WhatsApp dan setup mengisi nama pemilik yang kosong saat daftar', async () => {
  const owner = await signUp({ whatsapp: '08 123-456-789' });
  const manager = await signUp();
  const worker = await signUp({ etoong_internal: true }, 'etoong.internal');
  await db.query(`UPDATE auth.users SET email_confirmed_at = now() WHERE id = $1`, [owner]);
  await db.query(`INSERT INTO public.store_members (store_id, user_id, role)
    VALUES ($1, $2, 'manager'), ($1, $3, 'cashier')`, [owner, manager, worker]);
  for (const member of [manager, worker]) {
    await asUser(member, async () => {
      const { rows } = await db.query(`SELECT whatsapp FROM public.profiles WHERE id = $1`, [owner]);
      assert.deepEqual(rows, []);
    });
  }
  await asUser(owner, async () => {
    const profile = () => db.query(`SELECT full_name, whatsapp FROM public.profiles WHERE id = $1`, [owner]);
    assert.deepEqual((await profile()).rows, [{ full_name: '', whatsapp: '08123456789' }]);
    await assert.rejects(() => db.query(`UPDATE public.profiles SET whatsapp = '081234567890' WHERE id = $1`,
      [owner]), { code: '42501' });
    await assert.rejects(() => db.query(`SELECT public.save_business_info('', 'Warung', 'fnb_cafe')`),
      /Nama pemilik wajib diisi/);
    await db.query(`SELECT public.save_business_info('  Nama Pemilik  ', 'Warung', 'fnb_cafe')`);
    assert.deepEqual((await profile()).rows, [{ full_name: 'Nama Pemilik', whatsapp: '08123456789' }]);
  });
});
