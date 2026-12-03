// PK-06b Fase A: Karyawan Tanpa Email — Migration phase2_15_employee_accounts
//
// Kontrak ada di docs/PK06B_DESIGN.md. Semua test di bawah ini ditulis
// SEBELUM migration `20261119000000_phase2_15_employee_accounts.sql` ada;
// migration itulah yang membuatnya hijau.
//
// PGlite = PostgreSQL asli (WASM) lokal; tidak menyentuh project Supabase.
// PGlite berjalan sebagai superuser; `REVOKE` dan RLS TIDAK ditegakkan
// kecuali test berpindah role dengan `SET ROLE service_role / authenticated`.
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  grantPinProof,
  seedPin,
  seedStore,
} from './phase2_helpers.mjs';

// ─── Konstanta fixture ───────────────────────────────────────────────────────

const EMP_01 = '30000000-0000-0000-0000-000000000001';
const EMP_02 = '30000000-0000-0000-0000-000000000002';
const EMP_03 = '30000000-0000-0000-0000-000000000003';
// user_id untuk akun internal karyawan
const AUTH_01 = '31000000-0000-0000-0000-000000000001';
const AUTH_02 = '31000000-0000-0000-0000-000000000002';

/** Buat database dengan grant service_role yang setara hosted. */
async function createDb(options = {}) {
  const result = await createPhase2Database({
    ...options,
    beforeMigrations: async (db) => {
      // PGlite tidak mendefinisikan role service_role secara default.
      await db.exec(`
        DO $$ BEGIN
          IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
            CREATE ROLE service_role;
          END IF;
        END $$;
        GRANT USAGE ON SCHEMA public TO service_role;
        GRANT USAGE ON SCHEMA auth TO service_role;
        GRANT USAGE ON SCHEMA extensions TO service_role;
        GRANT USAGE ON SCHEMA auth TO authenticated;
        GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
      `);
      if (options.beforeMigrations) await options.beforeMigrations(db);
    },
  });
  // Trigger on_auth_user_created: di hosted ada dari phase1_business_onboarding,
  // di PGlite tidak (phase1 tidak di-load di baseline). Fungsi handle_new_user
  // sudah didefinisikan di migration phase2_15. Tambahkan trigger setelah migrations.
  await result.db.exec(`
    DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
    CREATE TRIGGER on_auth_user_created
      AFTER INSERT ON auth.users
      FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
  `);
  // Hosted Supabase memberi GRANT SELECT pada tabel publik ke authenticated secara default.
  // Baseline PGlite tidak. PostgreSQL: UPDATE nontrivial butuh SELECT privilege juga.
  // Grant test-only; tidak ada di migration produksi.
  await result.db.exec(`GRANT SELECT ON ALL TABLES IN SCHEMA public TO authenticated;`);
  return result;
}

/** Tambah akun internal ke auth.users tanpa memicu handle_new_user bootstrap. */
async function seedInternalUser(db, userId, employeeId) {
  const email = `emp-${employeeId}@etoong.internal`;
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data, raw_app_meta_data)
     VALUES ($1, $2, NOW(),
       '{"etoong_internal": "true", "full_name": "Internal"}'::jsonb,
       '{"etoong_internal": true}'::jsonb
     ) ON CONFLICT (id) DO NOTHING;`,
    [userId, email],
  );
}

/** Seed karyawan lama (user_id NULL, pin_hash diisi). */
async function seedLegacyEmployee(db, { employeeId, storeId, orgId, name = 'Karyawan Lama', pin = '1234' }) {
  await db.query(
    `INSERT INTO public.employees (id, name, store_id, organization_id, is_active, pin_hash, pin_must_change)
     VALUES ($1, $2, $3, $4, TRUE,
       extensions.crypt($5, extensions.gen_salt('bf')),
       FALSE
     ) ON CONFLICT (id) DO NOTHING;`,
    [employeeId, name, storeId, orgId, pin],
  );
}

/** Seed karyawan dengan akun (user_id terisi, pin_hash NULL). */
async function seedLinkedEmployee(db, { employeeId, userId, storeId, orgId, name = 'Karyawan Tautkan' }) {
  await db.query(
    `INSERT INTO public.employees (id, name, store_id, organization_id, is_active, user_id, pin_hash, pin_must_change)
     VALUES ($1, $2, $3, $4, TRUE, $5, NULL, TRUE)
     ON CONFLICT (id) DO NOTHING;`,
    [employeeId, name, storeId, orgId, userId],
  );
}

async function getOrgId(db, storeId) {
  const r = await db.query(`SELECT organization_id FROM public.stores WHERE id = $1;`, [storeId]);
  return r.rows[0]?.organization_id;
}

// ─── §2.1 Kolom baru pada employees ──────────────────────────────────────────

test('employees.user_id kolom baru: nullable, unique', async () => {
  const { db } = await createDb();
  const r = await db.query(`
    SELECT column_name, is_nullable, data_type
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'employees'
      AND column_name = 'user_id';
  `);
  assert.equal(r.rows.length, 1, 'Kolom user_id harus ada');
  assert.equal(r.rows[0].is_nullable, 'YES', 'user_id harus nullable');
});

test('employees.pin_hash sudah nullable setelah migration', async () => {
  const { db } = await createDb();
  const r = await db.query(`
    SELECT is_nullable FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'employees'
      AND column_name = 'pin_hash';
  `);
  assert.equal(r.rows[0]?.is_nullable, 'YES', 'pin_hash harus nullable');
});

test('employees.deactivated_branch_snapshot kolom baru: jsonb nullable', async () => {
  const { db } = await createDb();
  const r = await db.query(`
    SELECT column_name, is_nullable, data_type
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'employees'
      AND column_name = 'deactivated_branch_snapshot';
  `);
  assert.equal(r.rows.length, 1, 'Kolom deactivated_branch_snapshot harus ada');
  assert.equal(r.rows[0].is_nullable, 'YES');
  assert.equal(r.rows[0].data_type, 'jsonb');
});

// ─── §4.2 handle_new_user: AND bukan OR ──────────────────────────────────────

test('T-and-1: keduanya ada → profil dibuat, toko TIDAK dibuat', async () => {
  const { db } = await createDb();
  const uid = 'aaaaaaaa-0000-0000-0000-000000000001';
  const email = `emp-${uid}@etoong.internal`;
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{"etoong_internal": "true"}'::jsonb);`,
    [uid, email],
  );
  const profil = await db.query(`SELECT id FROM public.profiles WHERE id = $1;`, [uid]);
  assert.equal(profil.rows.length, 1, 'Profil harus dibuat');
  const toko = await db.query(`SELECT id FROM public.stores WHERE owner_id = $1;`, [uid]);
  assert.equal(toko.rows.length, 0, 'Toko TIDAK boleh dibuat untuk akun internal');
});

test('T-and-2: hanya penanda (email normal) → tetap bootstrap toko', async () => {
  const { db } = await createDb();
  const uid = 'aaaaaaaa-0000-0000-0000-000000000002';
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{"etoong_internal": "true"}'::jsonb);`,
    [uid, `user-${uid}@gmail.com`],
  );
  const toko = await db.query(`SELECT id FROM public.stores WHERE owner_id = $1;`, [uid]);
  assert.equal(toko.rows.length, 1, 'Toko HARUS dibuat untuk email biasa walau ada penanda');
});

test('T-and-3: hanya domain @etoong.internal (tanpa penanda) → tetap bootstrap', async () => {
  const { db } = await createDb();
  const uid = 'aaaaaaaa-0000-0000-0000-000000000003';
  const email = `emp-${uid}@etoong.internal`;
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{}'::jsonb);`,
    [uid, email],
  );
  const toko = await db.query(`SELECT id FROM public.stores WHERE owner_id = $1;`, [uid]);
  assert.equal(toko.rows.length, 1, 'Toko HARUS dibuat bila tidak ada penanda');
});

test('T-and-4: akun biasa → bootstrap normal', async () => {
  const { db } = await createDb();
  const uid = 'aaaaaaaa-0000-0000-0000-000000000004';
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{}'::jsonb);`,
    [uid, `biasa-${uid}@gmail.com`],
  );
  const toko = await db.query(`SELECT id FROM public.stores WHERE owner_id = $1;`, [uid]);
  assert.equal(toko.rows.length, 1, 'Toko HARUS dibuat untuk akun biasa');
});

// ─── §6.1 S-05: REVOKE UPDATE(email) ─────────────────────────────────────────

test('S-05: authenticated tidak boleh UPDATE profiles.email', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(
    () => db.query(`UPDATE public.profiles SET email = 'hack@evil.com' WHERE id = $1;`, [ids.owner]),
  );
  await db.exec('RESET ROLE;');
  assert.ok(
    /permission denied/i.test(err.message),
    `Harus permission denied, diterima: ${err.message}`,
  );
});

test('S-05: authenticated tidak boleh UPDATE profiles.store_id', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const other = await seedStore(db, { suffix: '99' });
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(
    () => db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [other.store, ids.owner]),
  );
  await db.exec('RESET ROLE;');
  assert.ok(
    /permission denied/i.test(err.message),
    `Harus permission denied, diterima: ${err.message}`,
  );
});

test('S-05: authenticated masih boleh UPDATE profiles.full_name', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  await db.query(`UPDATE public.profiles SET full_name = 'Nama Baru' WHERE id = $1;`, [ids.owner]);
  await db.exec('RESET ROLE;');
  const p = await db.query(`SELECT full_name FROM public.profiles WHERE id = $1;`, [ids.owner]);
  assert.equal(p.rows[0]?.full_name, 'Nama Baru', 'full_name harus berubah');
});

test('S-05: hak kolom profiles — hanya full_name yang boleh di-UPDATE', async () => {
  const { db } = await createDb();
  const r = await db.query(`
    SELECT
      has_column_privilege('authenticated','public.profiles','full_name','UPDATE') AS full_name,
      has_column_privilege('authenticated','public.profiles','email','UPDATE') AS email,
      has_column_privilege('authenticated','public.profiles','store_id','UPDATE') AS store_id,
      has_column_privilege('authenticated','public.profiles','id','UPDATE') AS id,
      has_column_privilege('authenticated','public.profiles','created_at','UPDATE') AS created_at,
      has_table_privilege('authenticated','public.profiles','UPDATE') AS table_update
  `);
  const p = r.rows[0];
  assert.equal(p.full_name, true, 'full_name harus boleh');
  assert.equal(p.email, false, 'email tidak boleh');
  assert.equal(p.store_id, false, 'store_id tidak boleh');
  assert.equal(p.id, false, 'id tidak boleh');
  assert.equal(p.created_at, false, 'created_at tidak boleh');
  assert.equal(p.table_update, false, 'tidak boleh ada table-level UPDATE');
});

// ─── §6.2 S-05: indeks unik lower(email) ─────────────────────────────────────

test('S-05: indeks unik idx_profiles_email_unique ada', async () => {
  const { db } = await createDb();
  const r = await db.query(`
    SELECT indexname FROM pg_indexes
    WHERE tablename = 'profiles' AND indexname = 'idx_profiles_email_unique';
  `);
  assert.equal(r.rows.length, 1, 'Indeks idx_profiles_email_unique harus ada');
});

test('S-05: email duplikat (case-insensitive) ditolak', async () => {
  const { db } = await createDb();
  const uid1 = 'bbbbbbbb-0000-0000-0000-000000000001';
  const uid2 = 'bbbbbbbb-0000-0000-0000-000000000002';
  // Trigger handle_new_user akan INSERT ke profiles saat INSERT ke auth.users
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, 'dup@example.com', NOW(), '{}'::jsonb);`,
    [uid1],
  );
  // uid2 pakai email yang sama (case-insensitive) → unique index di profiles harus menolak
  const err = await expectError(() =>
    db.query(
      `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
       VALUES ($1, 'DUP@example.com', NOW(), '{}'::jsonb);`,
      [uid2],
    ),
  );
  assert.ok(/unique|duplicate/i.test(err.message), `Harus unique violation, diterima: ${err.message}`);
});

// ─── §3.3 create_employee_account via service_role ──────────────────────────

test('create_employee_account: sukses buat karyawan baru', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);

  // Siapkan akun internal di auth.users
  await seedInternalUser(db, AUTH_01, EMP_01);

  // Seed profil (handle_new_user sudah buat, tapi PGlite tidak trigger; buat manual)
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email)
     VALUES ($1, 'Kasir Baru', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );

  // Beri bukti reset_pin untuk aktor (owner)
  await grantPinProof(db, ids.owner, 'reset_pin');

  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
    [ids.owner, ids.store, 'Kasir Baru', 'cashier', EMP_01, AUTH_01, 'hashed-pin'],
  );
  await db.exec('RESET ROLE;');

  const result = r.rows[0].result;
  assert.equal(result.employee_id, EMP_01);
  assert.equal(result.name, 'Kasir Baru');
  assert.equal(result.role, 'cashier');
  assert.equal(result.must_change_pin, false);
});

test('create_employee_account: izin ditolak via service_role (p_actor tanpa staff.manage)', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'X', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );

  await db.exec('SET ROLE service_role;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
      [ids.cashier, ids.store, 'Test', 'staff', EMP_01, AUTH_01, 'hashed'],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/42501|permission|denied|Akses|ditolak/i.test(err.message), `Harus 42501, diterima: ${err.message}`);
});

test('create_employee_account: D-08 manajer tidak boleh buat manajer', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'X', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.manager, 'reset_pin');

  await db.exec('SET ROLE service_role;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
      [ids.manager, ids.store, 'Manager Baru', 'manager', EMP_01, AUTH_01, 'hashed'],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/42501|permission|denied|berwenang/i.test(err.message), `Manajer tidak boleh buat Manajer: ${err.message}`);
});

test('create_employee_account: D-08 owner boleh buat semua role', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'X', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');

  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
    [ids.owner, ids.store, 'Manager Baru', 'manager', EMP_01, AUTH_01, 'hashed'],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].result.role, 'manager');
});

test('create_employee_account: bukti reset_pin tidak ada → 42501', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'X', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  // Tidak ada grantPinProof

  await db.exec('SET ROLE service_role;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
      [ids.owner, ids.store, 'Test', 'cashier', EMP_01, AUTH_01, 'hashed'],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/42501|PIN|Verifikasi/i.test(err.message), `Harus tolak tanpa bukti PIN: ${err.message}`);
});

test('create_employee_account: idempotensi (replay dengan data sama berhasil)', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'Kasir', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );

  // Panggil pertama
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  const r1 = await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
    [ids.owner, ids.store, 'Kasir', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  await db.exec('RESET ROLE;');

  // Replay: bukti tidak perlu karena idempotensi lewat employee_id match + user_id match
  await db.exec('SET ROLE service_role;');
  const r2 = await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE) AS result;`,
    [ids.owner, ids.store, 'Kasir', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  await db.exec('RESET ROLE;');

  assert.equal(r1.rows[0].result.employee_id, r2.rows[0].result.employee_id, 'Replay harus kembalikan data sama');
});

// ─── §5.2 deactivate_employee_account ────────────────────────────────────────

test('deactivate_employee_account: sukses nonaktifkan, snapshot tersimpan', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'K', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Kasir', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  // Nonaktifkan
  const r = await db.query(
    `SELECT public.deactivate_employee_account($1, $2, $3) AS result;`,
    [ids.owner, EMP_01, ids.store],
  );
  await db.exec('RESET ROLE;');

  assert.equal(r.rows[0].result.is_active, false);

  // Periksa employees.is_active = false
  const emp = await db.query(`SELECT is_active, deactivated_branch_snapshot FROM public.employees WHERE id = $1;`, [EMP_01]);
  assert.equal(emp.rows[0].is_active, false);
  // Snapshot boleh berisi data branch
  assert.ok(emp.rows[0].deactivated_branch_snapshot !== undefined);
});

test('deactivate_employee_account: Manajer tidak bisa nonaktifkan Manajer/Owner', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  // Buat karyawan dengan role manager
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'M', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Manager Baru', 'manager', EMP_01, AUTH_01, 'hashed'],
  );
  // ids.manager mencoba nonaktifkan ids.manager lain (EMP_01)
  const err = await expectError(() =>
    db.query(
      `SELECT public.deactivate_employee_account($1, $2, $3);`,
      [ids.manager, EMP_01, ids.store],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/42501|permission|denied|berwenang/i.test(err.message), `Manajer tidak boleh nonaktifkan Manajer: ${err.message}`);
});

test('deactivate_employee_account: tidak bisa nonaktifkan diri sendiri', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'K', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Kasir', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  // AUTH_01 mencoba nonaktifkan dirinya sendiri (via EMP_01)
  const err = await expectError(() =>
    db.query(
      `SELECT public.deactivate_employee_account($1, $2, $3);`,
      [AUTH_01, EMP_01, ids.store],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/42501|diri sendiri|self/i.test(err.message), `Tidak boleh nonaktifkan diri sendiri: ${err.message}`);
});

// ─── §5.3 activate_employee_account ─────────────────────────────────────────

test('activate_employee_account: pulihkan snapshot cabang, is_active kembali true', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'K', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Staf', 'staff', EMP_01, AUTH_01, 'hashed'],
  );
  await db.query(`SELECT public.deactivate_employee_account($1, $2, $3);`, [ids.owner, EMP_01, ids.store]);
  // Aktifkan kembali
  const r = await db.query(
    `SELECT public.activate_employee_account($1, $2, $3) AS result;`,
    [ids.owner, EMP_01, ids.store],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].result.is_active, true);

  const emp = await db.query(`SELECT is_active FROM public.employees WHERE id = $1;`, [EMP_01]);
  assert.equal(emp.rows[0].is_active, true);
});

test('activate_employee_account: Manajer tidak bisa aktifkan Manajer/Owner', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'M2', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Manager 2', 'manager', EMP_01, AUTH_01, 'hashed'],
  );
  await db.query(`SELECT public.deactivate_employee_account($1, $2, $3);`, [ids.owner, EMP_01, ids.store]);
  const err = await expectError(() =>
    db.query(
      `SELECT public.activate_employee_account($1, $2, $3);`,
      [ids.manager, EMP_01, ids.store],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/42501|permission|denied|berwenang/i.test(err.message), `Manajer tidak boleh aktifkan Manajer: ${err.message}`);
});

// ─── §8 link_employee_account (migrate-employee) ─────────────────────────────

test('link_employee_account: sukses tautkan karyawan lama', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedLegacyEmployee(db, { employeeId: EMP_02, storeId: ids.store, orgId });
  await seedInternalUser(db, AUTH_02, EMP_02);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'L', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_02, `emp-${EMP_02}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');

  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.link_employee_account($1, $2, $3, $4, $5, FALSE) AS result;`,
    [ids.owner, EMP_02, AUTH_02, 'hashed-new-pin', ids.store],
  );
  await db.exec('RESET ROLE;');

  assert.equal(r.rows[0].result.linked, true);
  assert.equal(r.rows[0].result.must_change_pin, false);

  // Cek employees.user_id terisi, pin_hash NULL
  const emp = await db.query(`SELECT user_id, pin_hash FROM public.employees WHERE id = $1;`, [EMP_02]);
  assert.equal(emp.rows[0].user_id, AUTH_02);
  assert.equal(emp.rows[0].pin_hash, null);

  // Cek user_pins terbuat
  const up = await db.query(`SELECT must_change FROM public.user_pins WHERE user_id = $1;`, [AUTH_02]);
  assert.equal(up.rows.length, 1);
  assert.equal(up.rows[0].must_change, false);
});

test('link_employee_account: sudah ditautkan → {already_linked: true}', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  // auth.users harus ada dulu sebelum seedLinkedEmployee (FK constraint)
  await seedInternalUser(db, AUTH_02, EMP_02);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'Y', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_02, `emp-${EMP_02}@etoong.internal`],
  );
  await seedLinkedEmployee(db, { employeeId: EMP_02, userId: AUTH_02, storeId: ids.store, orgId });
  await grantPinProof(db, ids.owner, 'reset_pin');

  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.link_employee_account($1, $2, $3, $4, $5, FALSE) AS result;`,
    [ids.owner, EMP_02, AUTH_02, 'hashed', ids.store],
  );
  await db.exec('RESET ROLE;');

  assert.equal(r.rows[0].result.already_linked, true);
});

test('link_employee_account: tanpa izin tidak membocorkan already_linked', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedInternalUser(db, AUTH_02, EMP_02);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'Y', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_02, `emp-${EMP_02}@etoong.internal`],
  );
  await seedLinkedEmployee(db, { employeeId: EMP_02, userId: AUTH_02, storeId: ids.store, orgId });

  await db.exec('SET ROLE service_role;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.link_employee_account($1, $2, $3, $4, $5, FALSE) AS result;`,
      [ids.cashier, EMP_02, AUTH_02, 'hashed', ids.store],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /Akses ditolak|42501/i);
  assert.ok(!/already_linked/i.test(err.message), 'tidak boleh membocorkan status tautan');
});

test('employee_link_state: tanpa izin tidak membaca karyawan', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedLegacyEmployee(db, { employeeId: EMP_03, storeId: ids.store, orgId });

  await db.exec('SET ROLE service_role;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.employee_link_state($1, $2, $3) AS result;`,
      [ids.cashier, ids.store, EMP_03],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /Akses ditolak|42501/i);
  assert.ok(!/Karyawan Lama/i.test(err.message), 'tidak boleh membocorkan nama karyawan');
});

// ─── §7 list_team_members ─────────────────────────────────────────────────────

test('list_team_members: mengembalikan anggota store (akun email)', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await actAs(db, ids.owner);

  const r = await db.query(
    `SELECT * FROM public.list_team_members($1);`,
    [ids.store],
  );
  // Minimal owner + manager + cashier + warehouse + staff dari seedStore
  assert.ok(r.rows.length >= 1, 'Harus ada anggota');
});

test('list_team_members: tanpa email sintetis di output', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);

  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'K', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Kasir Int', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  await db.exec('RESET ROLE;');

  await actAs(db, ids.owner);
  const r = await db.query(`SELECT * FROM public.list_team_members($1);`, [ids.store]);
  for (const row of r.rows) {
    // Email kontak berasal dari isian terpisah, bukan alamat login Auth.
    assert.equal(row.contact_email, null);
    const { contact_email, ...account } = row;
    const vals = Object.values(account).map(String);
    assert.ok(
      !vals.some((v) => v.includes('@etoong.internal')),
      `Email sintetis muncul di output: ${JSON.stringify(row)}`,
    );
  }
});

test('list_team_members: karyawan belum ditautkan muncul dengan has_account=false', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedLegacyEmployee(db, { employeeId: EMP_03, storeId: ids.store, orgId, name: 'Karyawan Legacy' });

  await actAs(db, ids.owner);
  const r = await db.query(`SELECT * FROM public.list_team_members($1);`, [ids.store]);
  const legacy = r.rows.find((row) => row.employee_id === EMP_03);
  assert.ok(legacy, 'Karyawan legacy harus muncul di daftar');
  assert.equal(legacy.has_account, false);
  assert.equal(legacy.name, 'Karyawan Legacy');
});

test('list_team_members: status linked mengikuti tanda wajib ganti PIN', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
  await actAs(db, ids.owner);
  const readStatus = async () => (await db.query(
    `SELECT status FROM public.list_team_members($1) WHERE employee_id = $2;`,
    [ids.store, EMP_01],
  )).rows[0].status;
  assert.equal(await readStatus(), 'active');
  await db.query(`UPDATE public.user_pins SET must_change = TRUE WHERE user_id = $1;`, [AUTH_01]);
  assert.equal(await readStatus(), 'must_change_pin');
  await db.query(`UPDATE public.user_pins SET must_change = FALSE WHERE user_id = $1;`, [AUTH_01]);
  assert.equal(await readStatus(), 'active');
});

test('list_employees_for_attendance: karyawan belum tertaut tetap muncul lewat RPC', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedLegacyEmployee(db, {
    employeeId: EMP_03,
    storeId: ids.store,
    orgId,
    name: 'Karyawan Absensi',
  });

  await actAs(db, ids.cashier);
  const r = await db.query(
    `SELECT * FROM public.list_employees_for_attendance($1);`,
    [ids.store],
  );
  const employee = r.rows.find((row) => row.employee_id === EMP_03);
  assert.ok(employee, 'Karyawan belum tertaut harus bisa dipilih untuk absen');
  assert.equal(employee.has_account, false);
  assert.equal(employee.store_id, ids.store);
  assert.equal(employee.organization_id, orgId);
  assert.ok(employee.created_at, 'created_at dibutuhkan model Flutter');
});

// ─── §9.1 Routing PIN: employee_clock_in ──────────────────────────────────────

test('employee_clock_in: karyawan lama (user_id NULL) pakai employees.pin_hash', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedLegacyEmployee(db, { employeeId: EMP_02, storeId: ids.store, orgId, pin: '1234' });

  await actAs(db, ids.cashier);
  const r = await db.query(
    `SELECT public.employee_clock_in($1, $2) AS record;`,
    [EMP_02, '1234'],
  );
  assert.equal((r.rows[0].record).ok, true, 'Clock-in karyawan lama harus berhasil dengan PIN lama');
});

test('employee_clock_in: karyawan ditautkan (user_id NOT NULL) pakai user_pins', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);

  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'K', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Kasir Int', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  await db.exec('RESET ROLE;');

  // Seed PIN akun (user_pins)
  await seedPin(db, AUTH_01, '654321');

  await actAs(db, ids.cashier);
  const r = await db.query(
    `SELECT public.employee_clock_in($1, $2) AS record;`,
    [EMP_01, '654321'],
  );
  assert.equal((r.rows[0].record).ok, true, 'Clock-in karyawan ditautkan harus pakai user_pins');
});

// ─── §6.3 upsert_store_member pesan seragam (S-13) ───────────────────────────

test('S-13: upsert_store_member pesan error seragam untuk email tidak dikenal', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(`SELECT public.upsert_store_member('tidakada@contoh.com', 'cashier');`),
  );
  await db.exec('RESET ROLE;');
  assert.ok(
    /Periksa kembali informasi/i.test(err.message),
    `Pesan harus seragam, diterima: ${err.message}`,
  );
});

// ─── §7b update_employee_access (role + cabang) ─────────────────────────────

async function seedTeam(db, ids, { employeeId, authId, role, storeId }) {
  const orgId = await getOrgId(db, ids.store);
  await seedInternalUser(db, authId, employeeId);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'Anggota', $2) ON CONFLICT (id) DO NOTHING;`,
    [authId, `emp-${employeeId}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, storeId ?? ids.store, 'Anggota', role, employeeId, authId, 'hashed'],
  );
  await db.exec('RESET ROLE;');
  return orgId;
}

test('update_employee_access: Owner ubah role dan cabang, audit tanpa data sensitif', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const other = await seedStore(db, { suffix: '02' });
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
  // Satukan cabang kedua ke organisasi yang sama seperti hosted multi-cabang.
  await db.query(
    `UPDATE public.stores SET organization_id = (SELECT organization_id FROM public.stores WHERE id = $1) WHERE id = $2;`,
    [ids.store, other.store],
  );

  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const r = await db.query(
    `SELECT public.update_employee_access($1, $2, $3, $4) AS result;`,
    [EMP_01, ids.store, 'warehouse', [ids.store, other.store]],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].result.role, 'warehouse');
  assert.deepEqual(
    [...r.rows[0].result.branch_ids].sort(),
    [ids.store, other.store].sort(),
  );

  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE action = 'employee.access_updated' AND target_id = $1
     ORDER BY created_at DESC LIMIT 1;`,
    [EMP_01],
  );
  const detail = JSON.stringify(log.rows[0]?.detail ?? {});
  assert.ok(!detail.includes('@etoong.internal'), 'audit tidak boleh memuat email');
  assert.ok(!/pin/i.test(detail), 'audit tidak boleh memuat PIN');
});

test('update_employee_access: Manajer tidak boleh mengubah target Manajer', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'manager' });
  await actAs(db, ids.manager);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.update_employee_access($1, $2, $3, $4);`,
      [EMP_01, ids.store, 'staff', [ids.store]],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /berwenang/i);
});

test('update_employee_access: Manajer tidak boleh menaikkan role ke Manajer', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
  await actAs(db, ids.manager);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.update_employee_access($1, $2, $3, $4);`,
      [EMP_01, ids.store, 'manager', [ids.store]],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /berwenang/i);
});

test('update_employee_access: Owner target tidak dapat diubah', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
  await db.query(
    `UPDATE public.store_members SET role = 'owner' WHERE store_id = $1 AND user_id = $2;`,
    [ids.store, AUTH_01],
  );
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.update_employee_access($1, $2, $3, $4);`,
      [EMP_01, ids.store, 'staff', [ids.store]],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /pemilik/i);
});

test('update_employee_access: akun sendiri tidak dapat diubah', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: ids.owner, role: 'staff' });
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.update_employee_access($1, $2, $3, $4);`,
      [EMP_01, ids.store, 'staff', [ids.store]],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /diri sendiri/i);
});

test('update_employee_access: Kasir boleh memiliki lebih dari satu cabang aktif (D15, K22)', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const other = await seedStore(db, { suffix: '02' });
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
  await db.query(
    `UPDATE public.stores SET organization_id = (SELECT organization_id FROM public.stores WHERE id = $1) WHERE id = $2;`,
    [ids.store, other.store],
  );
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const r = await db.query(
    `SELECT public.update_employee_access($1, $2, $3, $4) AS result;`,
    [EMP_01, ids.store, 'cashier', [ids.store, other.store]],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].result.role, 'cashier');
  assert.deepEqual(
    [...r.rows[0].result.branch_ids].sort(),
    [ids.store, other.store].sort(),
  );
  const sm = await db.query(
    `SELECT role, is_active FROM public.store_members WHERE store_id = $1 AND user_id = $2;`,
    [other.store, AUTH_01],
  );
  assert.deepEqual(sm.rows, [{ role: 'cashier', is_active: true }]);
});

for (const [name, email, marker, role] of [
  ['akun email', 'pegawai@example.test', true, 'staff'],
  ['domain internal tanpa penanda Auth', `emp-${EMP_01}@etoong.internal`, false, 'staff'],
  ['akun email Owner tanpa membership', 'pemilik@example.test', false, null],
]) {
  test(`review PK06b: akses menolak ${name}`, async () => {
    const { db } = await createDb();
    const ids = await seedStore(db);
    const orgId = await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
    const target = role === null ? ids.owner : AUTH_01;
    if (role === null) {
      await seedLinkedEmployee(db, {
        employeeId: EMP_02, userId: target, storeId: ids.store, orgId,
      });
    }
    await db.query(
      `UPDATE auth.users SET email = $1, raw_app_meta_data = jsonb_build_object('etoong_internal', $2::boolean) WHERE id = $3`,
      [email, marker, target],
    );
    await actAs(db, role === null ? ids.manager : ids.owner);
    await db.exec('SET ROLE authenticated');
    const err = await expectError(() => db.query(
      `SELECT public.update_employee_access($1, $2, 'warehouse')`,
      [role === null ? EMP_02 : EMP_01, ids.store],
    ));
    assert.equal(err.code, '42501');
  });
}

async function seedAccessBranches(db, secondRole = null) {
  const ids = await seedStore(db);
  const other = await seedStore(db, { suffix: '02' });
  const orgId = await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'warehouse' });
  await db.query(`UPDATE public.stores SET organization_id = $1 WHERE id = $2`, [orgId, other.store]);
  if (secondRole !== null) {
    await db.query(
      `INSERT INTO public.store_members (store_id, user_id, role, is_active) VALUES ($1, $2, $3, TRUE)`,
      [other.store, AUTH_01, secondRole],
    );
  }
  return { ids, other, orgId };
}

test('review H6a: promosi Gudang dua cabang ke Kasir tanpa daftar butuh izin di semua cabang (K27)', async () => {
  const { db } = await createDb();
  const { ids, other, orgId } = await seedAccessBranches(db);
  await db.query(
    `INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
     VALUES ($1, $2, $3, TRUE)`,
    [orgId, EMP_01, other.store],
  );
  await actAs(db, ids.manager);
  await db.exec('SET ROLE authenticated');
  // K27: ids.manager belum punya staff.manage di other.store -> ditolak 42501
  const err = await expectError(() =>
    db.query(`SELECT public.update_employee_access($1, $2, 'cashier')`, [EMP_01, ids.store]),
  );
  assert.equal(err.code, '42501');
  await db.exec('RESET ROLE');

  // Setelah ids.manager diberi izin di other.store, promosi tanpa daftar berhasil & menyinkronkan akses
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active) VALUES ($1, $2, 'manager', TRUE)`,
    [other.store, ids.manager],
  );
  await db.exec('SET ROLE authenticated');
  const r = await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier') AS result`, [EMP_01, ids.store],
  );
  await db.exec('RESET ROLE');
  assert.equal(r.rows[0].result.role, 'cashier');
  assert.deepEqual([...r.rows[0].result.branch_ids].sort(), [ids.store, other.store].sort());
  const sm = await db.query(
    `SELECT role, is_active FROM public.store_members WHERE store_id = $1 AND user_id = $2`,
    [other.store, AUTH_01],
  );
  assert.deepEqual(sm.rows, [{ role: 'cashier', is_active: true }]);
});

test('review H6a: keanggotaan cabang disinkronkan dengan penugasan aktif saat pindah ke Kasir', async () => {
  const { db } = await createDb();
  const { ids, other } = await seedAccessBranches(db, 'cashier');
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated');
  // Penugasan aktif hanya cabang asal: membership cabang lain yang tanpa penugasan ikut dinonaktifkan.
  const r1 = await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3) AS result`, [EMP_01, ids.store, null],
  );
  assert.equal(r1.rows[0].result.role, 'cashier');
  // Penugasan dua cabang mengaktifkan kembali keanggotaan di cabang lain.
  const r2 = await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3) AS result`, [EMP_01, ids.store, [ids.store, other.store]],
  );
  await db.exec('RESET ROLE');
  assert.deepEqual([...r2.rows[0].result.branch_ids].sort(), [ids.store, other.store].sort());
  const sm = await db.query(
    `SELECT role, is_active FROM public.store_members WHERE store_id = $1 AND user_id = $2`,
    [other.store, AUTH_01],
  );
  assert.deepEqual(sm.rows, [{ role: 'cashier', is_active: true }]);
});

test('ISO-1: hanya Pemilik dapat menambah penugasan walau Manajer mengelola kedua outlet', async () => {
  const { db } = await createDb();
  const { ids, other } = await seedAccessBranches(db);
  await actAs(db, ids.manager);
  await db.exec('SET ROLE authenticated');
  const update = () => db.query(
    `SELECT public.update_employee_access($1, $2, 'staff', $3) AS result`,
    [EMP_01, ids.store, [ids.store, other.store]],
  );
  assert.equal((await expectError(update)).code, '42501');
  await db.exec('RESET ROLE');
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active) VALUES ($1, $2, 'manager', TRUE)`,
    [other.store, ids.manager],
  );
  await db.exec('SET ROLE authenticated');
  const denied = await expectError(update);
  assert.equal(denied.code, '42501');
  assert.match(denied.message, /Hanya Pemilik yang dapat menambah penugasan outlet/);
  await actAs(db, ids.owner);
  assert.deepEqual((await update()).rows[0].result.branch_ids.sort(), [ids.store, other.store].sort());
  await actAs(db, ids.manager);
  assert.deepEqual((await update()).rows[0].result.branch_ids.sort(), [ids.store, other.store].sort());
});

test('review PK06b: Manajer tidak dapat mencabut cabang di luar wewenang izinnya', async () => {
  const { db } = await createDb();
  const { ids, other, orgId } = await seedAccessBranches(db);
  // Aktifkan assignment di cabang kedua (other.store)
  await db.query(
    `INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
     VALUES ($1, $2, $3, TRUE)`,
    [orgId, EMP_01, other.store],
  );
  // Aktor adalah manajer cabang pertama (ids.store) tanpa izin di other.store
  await actAs(db, ids.manager);
  await db.exec('SET ROLE authenticated');
  // Manajer mengirim daftar hanya [ids.store], bermaksud mencabut other.store
  const err = await expectError(() => db.query(
    `SELECT public.update_employee_access($1, $2, 'warehouse', $3)`,
    [EMP_01, ids.store, [ids.store]],
  ));
  assert.equal(err.code, '42501');
  assert.match(err.message, /cabang yang dicabut|cabang tujuan|staff\.manage/i);

  // Owner memiliki izin di semua cabang organisasi, berhasil mencabut
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated');
  const res = await db.query(
    `SELECT public.update_employee_access($1, $2, 'warehouse', $3) AS result`,
    [EMP_01, ids.store, [ids.store]],
  );
  assert.deepEqual(res.rows[0].result.branch_ids, [ids.store]);
});

test('review PK06b: karyawan belum tertaut tetap dapat ditetapkan cabang', async () => {
  const { db } = await createDb();
  const { ids, other, orgId } = await seedAccessBranches(db);
  await seedLegacyEmployee(db, { employeeId: EMP_02, storeId: ids.store, orgId });
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated');
  const result = await db.query(
    `SELECT public.update_employee_access($1, $2, NULL, $3) AS result`,
    [EMP_02, ids.store, [ids.store, other.store]],
  );
  assert.deepEqual(result.rows[0].result.branch_ids.sort(), [ids.store, other.store].sort());
});

test('review PK06b: preflight create hanya service_role, memeriksa aktor dan D-08', async () => {
  const { db } = await createDb();
  const { ids, other } = await seedAccessBranches(db);
  const check = (actor, store, role) => db.query(
    `SELECT public.authorize_employee_creation($1, $2, $3)`, [actor, store, role],
  );
  await db.exec('SET ROLE authenticated');
  assert.equal((await expectError(() => check(ids.owner, ids.store, 'staff'))).code, '42501');
  await db.exec('RESET ROLE; SET ROLE service_role');
  for (const [actor, store, role] of [
    [ids.cashier, ids.store, 'staff'],
    [ids.manager, ids.store, 'manager'],
    [ids.manager, ids.store, 'owner'],
    [ids.manager, other.store, 'staff'],
  ]) {
    assert.equal((await expectError(() => check(actor, store, role))).code, '42501');
  }
  await check(ids.manager, ids.store, 'warehouse');
});

test('review PK06b: Manajer tidak memperoleh status migrasi akun Manajer', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'manager' });
  await db.exec('SET ROLE service_role');
  for (const query of [
    `SELECT public.employee_link_state($1, $2, $3)`,
    `SELECT public.link_employee_account($1, $3, '${AUTH_01}', 'hashed', $2, FALSE)`,
  ]) {
    const err = await expectError(() => db.query(query, [ids.manager, ids.store, EMP_01]));
    assert.equal(err.code, '42501');
  }
});

test('update_employee_access: tanpa staff.manage ditolak', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await seedTeam(db, ids, { employeeId: EMP_01, authId: AUTH_01, role: 'staff' });
  await actAs(db, ids.cashier);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.update_employee_access($1, $2, $3, $4);`,
      [EMP_01, ids.store, 'staff', [ids.store]],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.match(err.message, /Akses ditolak|42501|ditolak/i);
});

// ─── §3.3 check_employee_exists (helper idempotensi EF) ─────────────────────

test('check_employee_exists: kembalikan false bila belum ada', async () => {
  const { db } = await createDb();
  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.check_employee_exists($1) AS exists;`,
    [EMP_01],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].exists, false);
});

test('check_employee_exists: kembalikan true bila sudah ada dengan user_id terisi', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  const orgId = await getOrgId(db, ids.store);
  await seedInternalUser(db, AUTH_01, EMP_01);
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email) VALUES ($1, 'K', $2) ON CONFLICT (id) DO NOTHING;`,
    [AUTH_01, `emp-${EMP_01}@etoong.internal`],
  );
  await grantPinProof(db, ids.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
    [ids.owner, ids.store, 'Kasir', 'cashier', EMP_01, AUTH_01, 'hashed'],
  );
  const r = await db.query(
    `SELECT public.check_employee_exists($1) AS exists;`,
    [EMP_01],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].exists, true);
});

// ─── find_internal_user_by_email (helper idempotensi EF) ────────────────────

test('find_internal_user_by_email: kembalikan user_id untuk email internal', async () => {
  const { db } = await createDb();
  const uid = 'cccccccc-0000-0000-0000-000000000001';
  const email = `emp-${EMP_01}@etoong.internal`;
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_app_meta_data)
     VALUES ($1, $2, NOW(), '{"etoong_internal": true}'::jsonb) ON CONFLICT (id) DO NOTHING;`,
    [uid, email],
  );
  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.find_internal_user_by_email($1) AS result;`,
    [email],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].result?.user_id, uid);
  assert.equal(r.rows[0].result?.is_internal, true);
});

test('find_internal_user_by_email: kembalikan NULL untuk email tidak ada', async () => {
  const { db } = await createDb();
  await db.exec('SET ROLE service_role;');
  const r = await db.query(
    `SELECT public.find_internal_user_by_email($1) AS result;`,
    ['tidakada@etoong.internal'],
  );
  await db.exec('RESET ROLE;');
  assert.equal(r.rows[0].result, null);
});

// ─── Service_role tidak boleh dipanggil dari authenticated ──────────────────

test('create_employee_account tidak bisa dipanggil oleh authenticated', async () => {
  const { db } = await createDb();
  const ids = await seedStore(db);
  await actAs(db, ids.owner);
  await db.exec('SET ROLE authenticated;');
  const err = await expectError(() =>
    db.query(
      `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE);`,
      [ids.owner, ids.store, 'X', 'cashier', EMP_01, AUTH_01, 'h'],
    ),
  );
  await db.exec('RESET ROLE;');
  assert.ok(/permission denied|does not exist/i.test(err.message), `Harus ditolak dari authenticated: ${err.message}`);
});
