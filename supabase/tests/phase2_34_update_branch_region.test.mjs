// UI-4 / U4-3: perluas update_branch_profile untuk province, city, dan p_set_region.
import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { after, test } from 'node:test';

import {
  actAsAuthenticated,
  createFreshSetupDatabase,
  resetRole,
} from './fresh_setup_helpers.mjs';
import { actAs, seedStore } from './phase2_helpers.mjs';

const db = await createFreshSetupDatabase();
await db.exec(`
  DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
      CREATE ROLE service_role;
    END IF;
  END $$;
  GRANT SELECT ON public.stores, public.store_activity_log TO authenticated;
`);
after(() => db.close());

async function runAs(userId, fn) {
  await actAsAuthenticated(db, userId);
  try {
    return await fn();
  } finally {
    await resetRole(db);
    await actAs(db, null);
    await db.exec(`SELECT set_config('request.jwt.claims', '', false);`);
  }
}

test('update_branch_profile menolak sesi perangkat Pemilik yang sudah dicabut', async () => {
  const { owner, store } = await seedStore(db, { suffix: '97' });
  const device = randomUUID();
  const session = randomUUID();
  await db.query(`
    INSERT INTO public.registered_devices (id, store_id, name, token_hash, created_by)
    VALUES ($1, $2, 'Perangkat Uji', $3, $4)
  `, [device, store, createHash('sha256').update(device).digest('hex'), owner]);
  await db.query('INSERT INTO auth.sessions (id) VALUES ($1)', [session]);
  await db.query(`
    INSERT INTO public.registered_device_sessions (device_id, user_id, session_id, revoked_at)
    VALUES ($1, $2, $3, now())
  `, [device, owner, session]);

  await runAs(owner, async () => {
    await db.query("SELECT set_config('request.jwt.claims', $1, false)", [
      JSON.stringify({ sub: owner, session_id: session }),
    ]);
    await assert.rejects(db.query(`
      SELECT public.update_branch_profile($1, 'Toko Uji', NULL, NULL, 'other', false,
        'Jawa Barat', 'Kota Bandung', true)
    `, [store]), { code: '42501', message: /sesi perangkat sudah dicabut/i });
  });
});

test('hanya ada SATU overload update_branch_profile, ACL benar, dan jumlah fungsi publik tidak bertambah', async () => {
  const { rows: sigs } = await db.query(`
    SELECT pg_get_function_identity_arguments(p.oid) AS args,
      p.prosecdef AS sec_def,
      has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'update_branch_profile'
    ORDER BY args;
  `);
  assert.deepEqual(sigs, [
    {
      args: 'p_store_id uuid, p_name text, p_address text, p_phone text, p_business_type text, p_inventory_enabled boolean, p_province text, p_city text, p_set_region boolean',
      sec_def: true,
      anon: false,
      authenticated: true,
      service_role: false,
    },
  ]);

  const { rows: [{ fn_count: fnCount }] } = await db.query(`
    SELECT count(DISTINCT p.proname)::INT AS fn_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public';
  `);
  assert.equal(fnCount, 229);
});

test('Pemilik dan admin dapat mengubah, mengosongkan, dan mempertahankan wilayah cabang', async () => {
  const { owner, store, manager, cashier } = await seedStore(db, { suffix: '43' });
  const other = await seedStore(db, { suffix: '44' });

  // Tambah anggota admin di organisasi.
  const adminId = '00000000-0000-0000-0000-000000004309';
  await db.query(
    `INSERT INTO auth.users (id, email, raw_user_meta_data)
     VALUES ($1, 'admin-u43@example.com', '{"full_name":"Admin U43"}');`,
    [adminId],
  );
  await db.query(
    `INSERT INTO public.organization_members (organization_id, user_id, role, is_active)
     SELECT s.organization_id, $1, 'admin', TRUE FROM public.stores s WHERE s.id = $2;`,
    [adminId, store],
  );

  // 1. Pemilik set provinsi + kota (dengan spasi tepi untuk menguji btrim).
  const res1 = await runAs(owner, async () => {
    const { rows } = await db.query(
      `SELECT public.update_branch_profile(
         $1, 'Cabang Barat', 'Jl. Asia Afrika 1', '0811111111',
         'fnb_cafe', TRUE, '  Jawa Barat  ', '  Kota Bandung  ', TRUE
       ) AS payload;`,
      [store],
    );
    return rows[0].payload;
  });
  assert.equal(res1.province, 'Jawa Barat');
  assert.equal(res1.city, 'Kota Bandung');
  assert.equal(res1.name, 'Cabang Barat');

  // 2. Kota tanpa provinsi ditolak (22023).
  await assert.rejects(
    () =>
      runAs(owner, () =>
        db.query(
          `SELECT public.update_branch_profile(
             $1, 'Cabang Barat', NULL, NULL, 'fnb_cafe', TRUE, NULL, 'Kota Bandung', TRUE
           );`,
          [store],
        ),
      ),
    { code: '22023' },
  );

  // 3. Provinsi atau kota > 100 karakter ditolak (22023).
  const over100 = 'X'.repeat(101);
  await assert.rejects(
    () =>
      runAs(owner, () =>
        db.query(
          `SELECT public.update_branch_profile(
             $1, 'Cabang Barat', NULL, NULL, 'fnb_cafe', TRUE, $2, NULL, TRUE
           );`,
          [store, over100],
        ),
      ),
    { code: '22023' },
  );
  await assert.rejects(
    () =>
      runAs(owner, () =>
        db.query(
          `SELECT public.update_branch_profile(
             $1, 'Cabang Barat', NULL, NULL, 'fnb_cafe', TRUE, 'Jawa Barat', $2, TRUE
           );`,
          [store, over100],
        ),
      ),
    { code: '22023' },
  );

  // 4. p_set_region = FALSE mempertahankan wilayah lama meski p_province/p_city dikirim.
  const resKeep = await runAs(owner, async () => {
    const { rows } = await db.query(
      `SELECT public.update_branch_profile(
         $1, 'Cabang Barat Edit', 'Jl. Braga 2', '0822222222',
         'retail_store', FALSE, 'Provinsi Lain', 'Kota Lain', FALSE
       ) AS payload;`,
      [store],
    );
    return rows[0].payload;
  });
  assert.equal(resKeep.province, 'Jawa Barat');
  assert.equal(resKeep.city, 'Kota Bandung');
  assert.equal(resKeep.name, 'Cabang Barat Edit');

  // 5. Panggilan 6 argumen gaya klien lama tetap jalan dan mempertahankan wilayah lama.
  const resLegacy = await runAs(owner, async () => {
    const { rows } = await db.query(
      `SELECT public.update_branch_profile(
         $1, 'Cabang Barat Legacy', 'Jl. Dago 3', '0833333333', 'services', FALSE
       ) AS payload;`,
      [store],
    );
    return rows[0].payload;
  });
  assert.equal(resLegacy.business_type, 'service_other');
  assert.equal(resLegacy.province, 'Jawa Barat');
  assert.equal(resLegacy.city, 'Kota Bandung');

  // 6. Admin dapat mengubah provinsi+kota lalu mengosongkan (NULL, NULL, TRUE).
  const resAdmin = await runAs(adminId, async () => {
    const { rows } = await db.query(
      `SELECT public.update_branch_profile(
         $1, 'Cabang Admin', 'Jl. Sudirman', NULL,
         'fnb_cafe', TRUE, 'DKI Jakarta', 'Jakarta Pusat', TRUE
       ) AS payload;`,
      [store],
    );
    return rows[0].payload;
  });
  assert.equal(resAdmin.province, 'DKI Jakarta');
  assert.equal(resAdmin.city, 'Jakarta Pusat');

  const resClear = await runAs(adminId, async () => {
    const { rows } = await db.query(
      `SELECT public.update_branch_profile(
         $1, 'Cabang Admin', 'Jl. Sudirman', NULL,
         'fnb_cafe', TRUE, NULL, NULL, TRUE
       ) AS payload;`,
      [store],
    );
    return rows[0].payload;
  });
  assert.equal(resClear.province, null);
  assert.equal(resClear.city, null);

  // 7. Peran lain (Manajer, Kasir, Pemilik org lain) ditolak 42501.
  for (const forbidden of [manager, cashier, other.owner]) {
    await assert.rejects(
      () =>
        runAs(forbidden, () =>
          db.query(
            `SELECT public.update_branch_profile(
               $1, 'Ditolak', NULL, NULL, 'fnb_cafe', TRUE, 'Jawa Timur', 'Surabaya', TRUE
             );`,
            [store],
          ),
        ),
      { code: '42501' },
    );
  }

  // Log activity tetap tercatat dengan aksi 'branch.profile_updated'.
  const { rows: logs } = await db.query(
    `SELECT count(*)::INT AS total FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'branch.profile_updated';`,
    [store],
  );
  assert.equal(logs[0].total, 5);
});
