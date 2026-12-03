import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, test } from 'node:test';
import { actAs, createPhase2Database, grantPinProof, seedStore } from './phase2_helpers.mjs';

const migration = '20261130000000_phase2_26_employee_profile_details.sql';
const outletIsolationMigration = '20261209000000_phase2_35_outlet_isolation.sql';
const sharedPhoneMigration = '20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql';
const createOld = 'public.create_employee_account(uuid,uuid,text,text,uuid,uuid,text,boolean)';
const createNew = 'public.create_employee_account(uuid,uuid,text,text,uuid,uuid,text,boolean,text,text,text,text)';
const list = 'public.list_team_members(uuid)';
const update = 'public.update_employee_profile(uuid,uuid,text,text,text,text)';
const generate = 'public.private_next_employee_number(uuid)';

const { db } = await createPhase2Database();
after(() => db.close());

async function asRole(role, actor, run, database = db) {
  await actAs(database, actor);
  await database.exec(`SET ROLE ${role}`);
  try {
    return await run();
  } finally {
    await database.exec('RESET ROLE');
  }
}

async function fixture(database, suffix, name) {
  const ids = await seedStore(database, { suffix });
  const { rows: [{ organization_id: organization }] } = await database.query(
    'SELECT organization_id FROM public.stores WHERE id = $1', [ids.store],
  );
  await database.query('UPDATE public.organizations SET name = $2 WHERE id = $1', [organization, name]);
  return { ...ids, organization };
}

const year = async (database = db) => (await database.query(
  "SELECT to_char(transaction_timestamp() AT TIME ZONE 'Asia/Jakarta', 'YY') AS year",
)).rows[0].year;

async function insert(ids, number = null) {
  const { rows: [employee] } = await db.query(`
    INSERT INTO public.employees (name, store_id, employee_number)
    VALUES ('Karyawan uji', $1, $2) RETURNING id, employee_number`,
  [ids.store, number]);
  return employee;
}

async function account(ids, role, details, employee = crypto.randomUUID()) {
  const user = crypto.randomUUID();
  const email = `emp-${employee}@etoong.internal`;
  await db.query(`
    INSERT INTO auth.users (id, email, raw_app_meta_data)
    VALUES ($1, $2, '{"etoong_internal": true}')`, [user, email]);
  await db.query(`
    INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'Karyawan uji', $2)
    ON CONFLICT (id) DO NOTHING`, [user, email]);
  await grantPinProof(db, ids.owner, 'reset_pin');
  const args = [ids.owner, ids.store, role, employee, user];
  const extra = details ? ', p_position => $6, p_phone => $7, p_employee_number => $8, p_contact_email => $9' : '';
  if (details) args.push(...[details[0] ?? null, details[1] ?? null, details[2] ?? null, details[3] ?? null]);
  await asRole('service_role', null, () => db.query(`
    SELECT public.create_employee_account(p_actor => $1, p_store_id => $2,
      p_name => 'Karyawan uji', p_role => $3, p_employee_id => $4, p_auth_user_id => $5,
      p_initial_pin_hash => 'hashed', p_is_default => FALSE ${extra})`, args));
  return { id: employee, user, email };
}

const change = (ids, actor, employee, fields = [null, null, null, null]) =>
  asRole('authenticated', actor, () => db.query(
    'SELECT public.update_employee_profile($1, $2, $3, $4, $5, $6)',
    [ids.store, employee, ...fields],
  ));

const profile = async (id) => (await db.query(`
  SELECT position, phone, employee_number, contact_email
  FROM public.employees WHERE id = $1`, [id])).rows[0];

test('NIP otomatis berurutan per organisasi dan prefiks tahun Jakarta', async () => {
  const a = await fixture(db, '61', 'Boga Pagi');
  const b = await fixture(db, '62', 'Boga Sore');
  const yy = await year();
  const previous = String((Number(yy) + 99) % 100).padStart(2, '0');
  await insert(a, `BO${previous}0320`);
  assert.equal((await insert(a)).employee_number, `BO${yy}0001`);
  assert.equal((await insert(a)).employee_number, `BO${yy}0002`);
  assert.equal((await insert(b)).employee_number, `BO${yy}0001`);
});

test('prefiks NIP mengabaikan angka dan simbol serta menambah X bila perlu', async () => {
  const yy = await year();
  for (const [suffix, name, prefix] of [
    ['63', 'A', 'AX'], ['64', '24! Kopi', 'KO'], ['65', '42!#', 'XX'], ['66', 'éÉ A', 'AX'],
  ]) {
    const ids = await fixture(db, suffix, name);
    assert.equal((await insert(ids)).employee_number, `${prefix}${yy}0001`);
  }
});

test('NIP manual berbenturan tanpa melihat kapital; NIP dalam urutan ikut dihitung', async () => {
  const ids = await fixture(db, '67', 'Boga');
  const prefix = `BO${await year()}`;
  const one = await account(ids, 'staff', [null, null, `${prefix.toLowerCase()}0025`, null]);
  assert.equal((await profile(one.id)).employee_number, `${prefix}0025`);
  await assert.rejects(() => account(ids, 'staff', [null, null, `${prefix}0025`, null]),
    { code: '23514', message: 'NIP sudah dipakai karyawan lain.' });
  const second = await insert(ids, 'CUSTOM123');
  await assert.rejects(() => change(ids, ids.owner, second.id, [null, null, `${prefix.toLowerCase()}0025`, null]),
    { code: '23514', message: 'NIP sudah dipakai karyawan lain.' });
  assert.equal((await profile(second.id)).employee_number, 'CUSTOM123');
  assert.equal((await insert(ids)).employee_number, `${prefix}0026`);
});

test('create lama dan baru sukses; nilai kontak dinormalisasi tanpa menyentuh email Auth', async () => {
  const ids = await fixture(db, '68', 'Boga');
  const yy = await year();
  const old = await account(ids, 'staff');
  const fresh = await account(ids, 'staff', ['  Pekerja Lepas  ', '+62 812-3456-789', ' ', '  HELLO@EXAMPLE.ID  ']);
  assert.deepEqual(await profile(old.id), {
    position: null, phone: null, employee_number: `BO${yy}0001`, contact_email: null,
  });
  assert.deepEqual(await profile(fresh.id), {
    position: 'Pekerja Lepas', phone: '+628123456789', employee_number: `BO${yy}0002`,
    contact_email: 'hello@example.id',
  });
  const { rows: [auth] } = await db.query(`
    SELECT u.email AS auth_email, p.email AS login_email
    FROM auth.users u JOIN public.profiles p ON p.id = u.id WHERE u.id = $1`, [fresh.user]);
  assert.deepEqual(auth, { auth_email: fresh.email, login_email: fresh.email });
});

test('pembuatan akun tidak menimpa baris karyawan dari usaha lain', async () => {
  const a = await fixture(db, '75', 'Boga');
  const b = await fixture(db, '76', 'Toko lain');
  const legacy = await insert(b, 'LAMA123');
  await assert.rejects(() => account(a, 'staff', ['Tidak boleh berubah'], legacy.id),
    { code: 'P0002' });
  assert.deepEqual(await profile(legacy.id), {
    position: null, phone: null, employee_number: 'LAMA123', contact_email: null,
  });
});

test('nomor otomatis berhenti di 9999; nomor manual tetap dapat dipakai', async () => {
  const ids = await fixture(db, '77', 'Boga');
  await insert(ids, `BO${await year()}9999`);
  await assert.rejects(() => insert(ids), {
    code: '23514', message: 'Nomor otomatis tahun ini habis. Isi NIP secara manual.',
  });
  assert.equal((await insert(ids, 'MANUAL10000')).employee_number, 'MANUAL10000');
});

test('CHECK dan RPC menolak posisi, ponsel, email, dan NIP yang salah', async () => {
  const ids = await fixture(db, '69', 'Boga');
  const { id } = await account(ids, 'staff');
  for (const [column, values] of [
    ['position', [' ', 'P'.repeat(61)]],
    ['phone', ['081234567', '+6281234567890123', '07123456789', '8123456789', '08a2345678']],
    ['employee_number', ['ABC', 'AB_123', 'AB '.repeat(8)]],
    ['contact_email', ['a@@contoh.id', 'a@contoh', 'a@.id', 'a@contoh..id', `${'a'.repeat(250)}@b.id`]],
  ]) {
    for (const value of values) {
      await assert.rejects(() => db.query(`UPDATE public.employees SET ${column} = $1 WHERE id = $2`, [value, id]),
        { code: '23514' });
    }
  }
  for (const [index, value, message] of [
    [0, 'P'.repeat(61), /Posisi/],
    [1, '081234567', /ponsel/],
    [2, 'ab-12', /NIP/],
    [3, 'a@@contoh.id', /Email/],
  ]) {
    const fields = [null, null, null, null];
    fields[index] = value;
    await assert.rejects(() => change(ids, ids.owner, id, fields), { code: '23514', message });
    await assert.rejects(() => account(ids, 'staff', fields), { code: '23514', message });
  }
  for (const phone of ['0812345678', '6212345678', '+621234567890123']) {
    await change(ids, ids.owner, id, ['P'.repeat(60), phone, 'Z'.repeat(20), 'a+b@contoh.id']);
    assert.equal((await profile(id)).phone, phone);
  }
});

test('update menjaga hak peran, cabang dan diri sendiri, serta mencatat nama field saja', async () => {
  const ids = await fixture(db, '70', 'Boga');
  const foreign = await fixture(db, '71', 'Usaha lain');
  const cashier = await account(ids, 'cashier');
  const manager = await account(ids, 'manager');
  const warehouse = await account(ids, 'warehouse');
  const staff = await account(ids, 'staff');
  const legacy = await insert(ids);
  for (const target of [cashier, manager, warehouse, staff, legacy]) {
    await change(ids, ids.owner, target.id, ['Tim toko', '08123456789', '', 'alt@contoh.id']);
  }
  for (const target of [cashier, warehouse, staff]) {
    await change(ids, manager.user, target.id, ['Lapangan', '0812-3456-789', null, 'BARU@CONTOH.ID']);
  }
  const ownerEmployee = await insert(ids);
  await db.query('UPDATE public.employees SET user_id = $1 WHERE id = $2', [ids.owner, ownerEmployee.id]);
  for (const [scope, actor, target, code] of [
    [ids, ids.manager, manager.id, '42501'], [ids, manager.user, manager.id, '42501'],
    [ids, ids.manager, legacy.id, '42501'], [ids, ids.cashier, staff.id, '42501'],
    [ids, ids.owner, ownerEmployee.id, '42501'],
    [foreign, foreign.owner, staff.id, 'P0002'],
  ]) {
    await assert.rejects(() => change(scope, actor, target), { code });
  }
  const nip = (await profile(cashier.id)).employee_number;
  await change(ids, ids.owner, cashier.id, ['', '', '   ', '']);
  assert.deepEqual(await profile(cashier.id), {
    position: null, phone: null, employee_number: nip, contact_email: null,
  });
  const { rows } = await db.query(`
    SELECT detail FROM public.store_activity_log WHERE action = 'employee.profile_updated'
    AND actor_id = $1 AND target_id = $2`, [manager.user, cashier.id]);
  assert.deepEqual(rows.map(({detail}) => detail), [{ changed_fields: ['position', 'contact_email'] }]);
});

test('backfill memakai tahun migration dan urutan created_at lalu ID; 4 baris terisi', async () => {
  // Migration yang lebih baru mendefinisikan ulang fungsi dari phase2_26.
  const { db: prior } = await createPhase2Database({
    skipFiles: [migration, '20261202000000_phase2_28_employee_multi_branch_access.sql',
      sharedPhoneMigration, outletIsolationMigration],
  });
  try {
    const a = await fixture(prior, '72', 'Boga');
    const b = await fixture(prior, '73', 'Boga');
    const employees = [
      ['90000000-0000-0000-0000-000000000003', a.store, '2024-01-01'],
      ['90000000-0000-0000-0000-000000000002', a.store, '2023-01-01'],
      ['90000000-0000-0000-0000-000000000001', a.store, '2023-01-01'],
      ['90000000-0000-0000-0000-000000000004', b.store, '2022-01-01'],
    ];
    for (const row of employees) {
      await prior.query(`INSERT INTO public.employees (id, store_id, name, created_at)
        VALUES ($1, $2, 'Karyawan lama', $3)`, row);
    }
    const yy = await year(prior);
    await prior.exec(await readFile(new URL(`../migrations/${migration}`, import.meta.url), 'utf8'));
    const { rows } = await prior.query('SELECT employee_number FROM public.employees ORDER BY id');
    assert.deepEqual(rows.map(row => row.employee_number), [1, 2, 3, 1].map(n => `BO${yy}000${n}`));
    assert.equal(Number((await prior.query(
      'SELECT count(employee_number) AS filled FROM public.employees',
    )).rows[0].filled), 4);
  } finally {
    await prior.close();
  }
});

test('daftar berizin membawa detail terisi dan menyisakan detail Pemilik kosong', async () => {
  const ids = await fixture(db, '74', 'Boga');
  const { id } = await account(ids, 'staff', ['Kurir', '0812345678', 'STF2026', 'staf@contoh.id']);
  const fetch = (actor) => asRole('authenticated', actor,
    () => db.query('SELECT * FROM public.list_team_members($1)', [ids.store]));
  for (const actor of [ids.owner, ids.manager]) {
    const { rows } = await fetch(actor);
    const member = rows.find(row => row.employee_id === id);
    const owner = rows.find(row => row.role === 'owner');
    for (const [key, value] of Object.entries({
      position: 'Kurir', phone: '0812345678', employee_number: 'STF2026', contact_email: 'staf@contoh.id',
    })) {
      assert.equal(member[key], value);
      assert.equal(owner[key], null);
    }
    assert.equal(member.home_store_id, ids.store);
    assert.equal(owner.home_store_id, null);
  }
  await assert.rejects(() => fetch(ids.cashier), { code: '42501' });
});

test('signature tunggal, ACL sebelum dan sesudah, kolom kontak tidak dibuka langsung', async () => {
  const prior = await createPhase2Database({
    skipFiles: [migration, sharedPhoneMigration, outletIsolationMigration],
  });
  try {
    const acl = async (database, signature) => (await database.query(`
      SELECT pg_get_userbyid(p.proowner) AS owner,
        EXISTS (
          SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
          WHERE grantee = 0 AND privilege_type = 'EXECUTE'
        ) AS public,
        has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
        has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
        has_function_privilege('service_role', p.oid, 'EXECUTE') AS service
      FROM pg_proc p WHERE p.oid = to_regprocedure($1)`, [signature])).rows[0];
    assert.equal(await acl(db, createOld), undefined);
    assert.deepEqual(await acl(db, createNew), await acl(prior.db, createOld));
    assert.deepEqual(await acl(db, list), await acl(prior.db, list));
    const createAcl = await acl(db, createNew);
    assert.deepEqual(createAcl, { owner: 'postgres', public: false, anon: false, authenticated: false, service: true });
    assert.deepEqual(await acl(db, update),
      { owner: 'postgres', public: false, anon: false, authenticated: true, service: false });
    assert.deepEqual(await acl(db, generate),
      { owner: 'postgres', public: false, anon: false, authenticated: false, service: false });
    for (const role of ['anon', 'authenticated']) {
      await asRole(role, null, () => assert.rejects(
        () => db.query('SELECT public.private_next_employee_number(NULL)'), { code: '42501' },
      ));
      for (const column of ['position', 'phone', 'employee_number', 'contact_email']) {
        for (const privilege of ['SELECT', 'INSERT', 'UPDATE']) {
          const { rows: [{ allowed }] } = await db.query(
            "SELECT has_column_privilege($1, 'public.employees', $2, $3) AS allowed",
            [role, column, privilege],
          );
          assert.equal(allowed, false, `${role} ${privilege} ${column}`);
        }
      }
    }
  } finally {
    await prior.db.close();
  }
});
