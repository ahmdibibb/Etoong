// H6a Fase A: Karyawan di beberapa cabang (D15, K22–K26)
// Menguji penghapusan guard Kasir satu cabang, sinkronisasi store_members,
// pencabutan sesi perangkat lintas cabang (K24 & K25), dan laci paralel (K26).
import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { after, test } from 'node:test';

import {
  actAs,
  checkoutV2,
  closeShiftV3,
  createPhase2Database,
  expectError,
  grantPinProof,
  openDefaultRegisterShift,
  seedPin,
  seedStore,
} from './phase2_helpers.mjs';

const sha = (value) => createHash('sha256').update(value).digest('hex');

const { db } = await createPhase2Database({
  beforeMigrations: async (database) => {
    await database.exec(`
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
  },
});
await db.exec(`GRANT SELECT ON ALL TABLES IN SCHEMA public TO authenticated;`);
after(() => db.close());

async function setupMultiBranchOrg(suffix) {
  const storeA = await seedStore(db, { suffix });
  const orgId = (
    await db.query(`SELECT organization_id FROM public.stores WHERE id = $1`, [storeA.store])
  ).rows[0].organization_id;

  // Buat cabang B dan C dalam organisasi yang sama melalui Pemilik cabang A.
  const storeBId = randomUUID();
  const storeCId = randomUUID();
  for (const [id, name] of [
    [storeBId, `Cabang B ${suffix}`],
    [storeCId, `Cabang C ${suffix}`],
  ]) {
    await db.query(
      `INSERT INTO public.stores (id, name, owner_id, organization_id, inventory_enabled, onboarding_state, is_active)
       VALUES ($1, $2, $3, $4, TRUE, 'ready', TRUE)`,
      [id, name, storeA.owner, orgId],
    );
    await db.query(
      `INSERT INTO public.store_members (store_id, user_id, role, is_active)
       VALUES ($1, $2, 'owner', TRUE)
       ON CONFLICT (store_id, user_id) DO UPDATE SET role = 'owner', is_active = TRUE`,
      [id, storeA.owner],
    );
    await db.query(
      `INSERT INTO public.products (id, name, category, price, store_id, current_stock, track_stock)
       VALUES ($1, 'Produk Uji', 'Umum', 18000, $2, 20, TRUE)`,
      [randomUUID(), id],
    );
  }

  const productB = (
    await db.query(`SELECT id FROM public.products WHERE store_id = $1 LIMIT 1`, [storeBId])
  ).rows[0].id;

  return {
    orgId,
    owner: storeA.owner,
    manager: storeA.manager,
    cashierDefault: storeA.cashier,
    storeA: storeA.store,
    storeB: storeBId,
    storeC: storeCId,
    productA: storeA.productTracked,
    productB,
  };
}

async function seedInternalEmployee({
  actor,
  storeId,
  name,
  role,
  pin = '246810',
}) {
  const employeeId = randomUUID();
  const userId = randomUUID();
  const email = `emp-${employeeId}@etoong.internal`;

  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data, raw_app_meta_data)
     VALUES ($1, $2, NOW(), '{"etoong_internal": "true"}'::jsonb, '{"etoong_internal": true}'::jsonb)`,
    [userId, email],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email, store_id)
     VALUES ($1, $2, $3, $4)
     ON CONFLICT (id) DO UPDATE SET full_name = EXCLUDED.full_name, store_id = EXCLUDED.store_id`,
    [userId, name, email, storeId],
  );

  await grantPinProof(db, actor, 'reset_pin');
  await db.exec('SET ROLE service_role');
  await db.query(
    `SELECT public.create_employee_account($1, $2, $3, $4, $5, $6, $7, FALSE)`,
    [actor, storeId, name, role, employeeId, userId, 'hashed-pin'],
  );
  await db.exec('RESET ROLE');

  await seedPin(db, userId, pin);
  return { employeeId, userId, email };
}

async function registerTestDevice(owner, storeId, name) {
  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2`, [storeId, owner]);
  await db.query(
    `SELECT set_config('request.jwt.claim.sub', $1, false),
            set_config('request.jwt.claims', $2, false)`,
    [
      owner,
      JSON.stringify({
        sub: owner,
        amr: [{ method: 'password', timestamp: Math.floor(Date.now() / 1000) - 5 }],
      }),
    ],
  );
  await db.exec('SET ROLE authenticated');
  const res = await db.query(
    `SELECT public.register_device($1, $2) AS payload`,
    [name, sha(randomUUID())],
  );
  await db.exec('RESET ROLE');
  return res.rows[0].payload.device_id;
}

async function bindSession(deviceId, userId) {
  const sessionId = randomUUID();
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1)`, [sessionId]);
  await db.exec('SET ROLE service_role');
  const res = await db.query(
    `SELECT public.private_device_bind_session($1, $2, $3) AS payload`,
    [deviceId, userId, sessionId],
  );
  await db.exec('RESET ROLE');
  return { sessionId, payload: res.rows[0].payload };
}

async function alignStore(deviceId, userId) {
  await db.exec('SET ROLE service_role');
  const res = await db.query(
    `SELECT public.private_device_align_store($1, $2) AS payload`,
    [deviceId, userId],
  );
  await db.exec('RESET ROLE');
  return res.rows[0].payload;
}

async function deviceRoster(deviceId) {
  await db.exec('SET ROLE service_role');
  const res = await db.query(
    `SELECT employee_id, name, locked FROM public.private_device_employees($1)`,
    [deviceId],
  );
  await db.exec('RESET ROLE');
  return res.rows;
}

async function loginSubject(deviceId, userId) {
  await db.exec('SET ROLE service_role');
  const res = await db.query(
    `SELECT public.private_device_login_subject($1, $2) AS payload`,
    [deviceId, userId],
  );
  await db.exec('RESET ROLE');
  return res.rows[0].payload;
}

test('ACL: fungsi privat baru dicabut dari semua role', async () => {
  const { rows } = await db.query(`
    SELECT rpc,
      has_function_privilege('anon', rpc, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', rpc, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', rpc, 'EXECUTE') AS service
    FROM (VALUES
      ('public.private_sync_employee_branch_access(uuid)'),
      ('public.private_revoke_user_device_sessions(uuid,uuid[],uuid)')
    ) f(rpc)
  `);
  for (const row of rows) {
    assert.deepEqual(
      { anon: row.anon, authenticated: row.authenticated, service: row.service },
      { anon: false, authenticated: false, service: false },
      `ACL ${row.rpc} harus REVOKE ALL termasuk service_role`,
    );
  }
});

test('Kasir multi-cabang: daftar perangkat B, login & align ke B, buka kasir & jual di B dan A', async () => {
  const env = await setupMultiBranchOrg('a1');
  const kasir = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir Dua Cabang',
    role: 'cashier',
  });
  const devA = await registerTestDevice(env.owner, env.storeA, 'Kasir Dev A');
  const devB = await registerTestDevice(env.owner, env.storeB, 'Kasir Dev B');

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  const updated = await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3) AS result`,
    [kasir.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');
  assert.equal(updated.rows[0].result.role, 'cashier');
  assert.deepEqual([...updated.rows[0].result.branch_ids].sort(), [env.storeA, env.storeB].sort());

  // store_members B aktif dengan role cashier & invited_by NULL (disinkronkan sistem)
  const smB = await db.query(
    `SELECT role, is_active, invited_by FROM public.store_members WHERE store_id = $1 AND user_id = $2`,
    [env.storeB, kasir.userId],
  );
  assert.deepEqual(smB.rows, [{ role: 'cashier', is_active: true, invited_by: null }]);

  // Muncul di daftar perangkat B & eligible login di B
  const rosterB = await deviceRoster(devB);
  assert.ok(rosterB.some((r) => r.employee_id === kasir.userId), 'Kasir harus muncul di daftar perangkat B');
  assert.equal((await loginSubject(devB, kasir.userId)).eligible, true);

  // Align menjadi B dan buka kasir + jual di B
  const alignedB = await alignStore(devB, kasir.userId);
  assert.equal(alignedB.store_id, env.storeB);
  const profB = await db.query(`SELECT store_id FROM public.profiles WHERE id = $1`, [kasir.userId]);
  assert.equal(profB.rows[0].store_id, env.storeB);

  await bindSession(devB, kasir.userId);
  await actAs(db, kasir.userId);
  await openDefaultRegisterShift(db, { store: env.storeB }, { openingCash: 50000, key: 'h6a-open-b' });
  const saleB = await checkoutV2(
    db,
    { store: env.storeB, productTracked: env.productB },
    { cashierId: kasir.userId, key: 'h6a-sale-b' },
  );
  assert.equal(saleB.rows[0].payload.store_id, env.storeB);

  // K26 & kembali ke A: laci terbuka di B tidak menghalangi Buka Kasir di A, dan Kasir tetap bisa bekerja di A
  const alignedA = await alignStore(devA, kasir.userId);
  assert.equal(alignedA.store_id, env.storeA);
  await bindSession(devA, kasir.userId);
  await actAs(db, kasir.userId);
  await openDefaultRegisterShift(db, { store: env.storeA }, { openingCash: 40000, key: 'h6a-open-a' });
  const saleA = await checkoutV2(
    db,
    { store: env.storeA, productTracked: env.productA },
    { cashierId: kasir.userId, key: 'h6a-sale-a' },
  );
  assert.equal(saleA.rows[0].payload.store_id, env.storeA);
});

test('K24: login di perangkat B mencabut sesi di perangkat A; perangkat lain di B tidak dicabut; berlaku per karyawan multi-cabang', async () => {
  const env = await setupMultiBranchOrg('a2');
  const kasir = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir K24',
    role: 'cashier',
  });
  const manajer = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Manajer K24',
    role: 'manager',
  });

  const devA = await registerTestDevice(env.owner, env.storeA, 'Dev A1');
  const devB1 = await registerTestDevice(env.owner, env.storeB, 'Dev B1');
  const devB2 = await registerTestDevice(env.owner, env.storeB, 'Dev B2');

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
    [kasir.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'manager', $3)`,
    [manajer.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');

  // Kasir punya sesi aktif di devA dan devB1, lalu login di devB2.
  const sKasirA = await bindSession(devA, kasir.userId);
  const sKasirB1 = await bindSession(devB1, kasir.userId);
  // Note: bindSession devB1 mencabut devA; re-bind devA agar test menguji devA + devB1 -> devB2.
  // Agar keduanya aktif bersamaan sebelum bind B2 (simulasi kondisi lama/paralel): bind devA lalu insert aktif devB1.
  const sKasirA2 = await bindSession(devA, kasir.userId);
  const sessB1Extra = randomUUID();
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1)`, [sessB1Extra]);
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id) VALUES ($1, $2, $3)`,
    [devB1, kasir.userId, sessB1Extra],
  );
  // Sekarang kasir punya sesi aktif di devA (sKasirA2) dan devB1 (sessB1Extra). Login di devB2:
  const sKasirB2 = await bindSession(devB2, kasir.userId);
  assert.equal(sKasirB2.payload.ok, true);
  assert.equal(sKasirB2.payload.sessions_deleted, true);

  const states = await db.query(
    `SELECT session_id, revoked_at FROM public.registered_device_sessions WHERE session_id = ANY($1::uuid[])`,
    [[sKasirA.sessionId, sKasirA2.sessionId, sKasirB1.sessionId, sessB1Extra, sKasirB2.sessionId]],
  );
  const byId = Object.fromEntries(states.rows.map((r) => [r.session_id, r.revoked_at]));
  assert.ok(byId[sKasirA2.sessionId], 'Sesi cabang lain (A) harus dicabut');
  assert.equal(byId[sessB1Extra], null, 'Perangkat lain di cabang yang sama (B1) tidak boleh dicabut');
  assert.equal(byId[sKasirB2.sessionId], null, 'Sesi baru di B2 harus aktif');

  const authLeft = await db.query(
    `SELECT id FROM auth.sessions WHERE id = ANY($1::uuid[])`,
    [[sKasirA2.sessionId, sessB1Extra, sKasirB2.sessionId]],
  );
  assert.deepEqual(authLeft.rows.map((r) => r.id).sort(), [sessB1Extra, sKasirB2.sessionId].sort());

  // Manajer multi-cabang juga mengikuti aturan K24; Pemilik ditolak di perangkat outlet (K46)
  const sManA = await bindSession(devA, manajer.userId);
  const sManB1 = await bindSession(devB1, manajer.userId);
  const checkManA = await db.query(
    `SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`,
    [sManA.sessionId],
  );
  assert.ok(checkManA.rows[0].revoked_at, 'Sesi Manajer di cabang A harus dicabut saat masuk di cabang B');
  const authManA = await db.query(`SELECT id FROM auth.sessions WHERE id = $1`, [sManA.sessionId]);
  assert.equal(authManA.rows.length, 0);
  const checkManB1 = await db.query(
    `SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`,
    [sManB1.sessionId],
  );
  assert.equal(checkManB1.rows[0].revoked_at, null);
  assert.equal((await loginSubject(devA, env.owner)).eligible, false);
});

test('K25: mencabut cabang B menonaktifkan membership B, mencabut sesi B, menghapus dari roster B, mempertahankan laci dan cabang A', async () => {
  const env = await setupMultiBranchOrg('a3');
  const kasir = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir K25',
    role: 'cashier',
  });
  const devA = await registerTestDevice(env.owner, env.storeA, 'Dev A K25');
  const devB = await registerTestDevice(env.owner, env.storeB, 'Dev B K25');

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
    [kasir.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');

  // Buka laci di B dengan sesi B, dan simpan sesi A secara terpisah agar bisa verifikasi A tidak tercabut oleh K25
  await alignStore(devB, kasir.userId);
  const sB = await bindSession(devB, kasir.userId);
  await actAs(db, kasir.userId);
  const shiftB = (await openDefaultRegisterShift(db, { store: env.storeB }, { openingCash: 30000, key: 'k25-open-b' })).rows[0].payload;
  const sA = await bindSession(devA, kasir.userId);
  // Buat lagi sesi B aktif (simulasi dua perangkat/cabang) sebelum pencabutan cabang B
  const sB2 = randomUUID();
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1)`, [sB2]);
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id) VALUES ($1, $2, $3)`,
    [devB, kasir.userId, sB2],
  );

  // Cabut cabang B
  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  const revRes = await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3) AS result`,
    [kasir.employeeId, env.storeA, [env.storeA]],
  );
  await db.exec('RESET ROLE');
  assert.deepEqual(revRes.rows[0].result.branch_ids, [env.storeA]);

  // store_members B nonaktif, A tetap aktif
  const smRows = await db.query(
    `SELECT store_id, is_active FROM public.store_members WHERE user_id = $1 AND store_id = ANY($2::uuid[])`,
    [kasir.userId, [env.storeA, env.storeB]],
  );
  const activeByStore = Object.fromEntries(smRows.rows.map((r) => [r.store_id, r.is_active]));
  assert.equal(activeByStore[env.storeA], true);
  assert.equal(activeByStore[env.storeB], false);

  // Sesi B2 dicabut; sesi A tetap aktif; hilang dari daftar perangkat B; laci terbuka B tetap ada
  const rdsB2 = await db.query(`SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`, [sB2]);
  assert.ok(rdsB2.rows[0].revoked_at, 'Sesi perangkat di cabang yang dicabut harus dicabut');
  const authB2 = await db.query(`SELECT id FROM auth.sessions WHERE id = $1`, [sB2]);
  assert.equal(authB2.rows.length, 0);

  const rdsA = await db.query(`SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`, [sA.sessionId]);
  assert.equal(rdsA.rows[0].revoked_at, null, 'Sesi cabang asal tidak boleh dicabut');

  assert.equal((await deviceRoster(devB)).some((r) => r.employee_id === kasir.userId), false);
  assert.equal((await loginSubject(devB, kasir.userId)).eligible, false);
  assert.equal((await deviceRoster(devA)).some((r) => r.employee_id === kasir.userId), true);

  const shiftRow = await db.query(`SELECT status FROM public.cash_shifts WHERE id = $1`, [shiftB.id]);
  assert.equal(shiftRow.rows[0].status, 'open', 'Laci terbuka di cabang B tetap ada (K25)');

  // Audit mencatat branches_granted dan branches_revoked tanpa email/PIN
  const audits = await db.query(
    `SELECT detail FROM public.store_activity_log WHERE target_id = $1 AND action = 'employee.access_updated' ORDER BY created_at`,
    [kasir.employeeId],
  );
  assert.ok(audits.rows[0].detail.branches_granted.includes(env.storeB));
  assert.ok(audits.rows[1].detail.branches_revoked.includes(env.storeB));
  assert.ok(!/pin|@etoong\.internal/i.test(JSON.stringify(audits.rows)));
  assert.ok(sB.sessionId);
});

test('Ubah peran menyinkron ke semua cabang; Manajer tetap berbatas di cabang B', async () => {
  const env = await setupMultiBranchOrg('a4');
  const staff = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Ubah Peran',
    role: 'staff',
  });
  const mgrB = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Manajer Cabang',
    role: 'manager',
  });

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
    [staff.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'manager', $3)`,
    [mgrB.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');

  // staff -> cashier di A dan B; ubah lagi ke warehouse -> semua jadi warehouse
  let roles = await db.query(
    `SELECT store_id, role FROM public.store_members WHERE user_id = $1 ORDER BY store_id`,
    [staff.userId],
  );
  assert.deepEqual(roles.rows.map((r) => r.role), ['cashier', 'cashier']);

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'warehouse', $3)`,
    [staff.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');
  roles = await db.query(
    `SELECT role FROM public.store_members WHERE user_id = $1 AND is_active`,
    [staff.userId],
  );
  assert.deepEqual(roles.rows.map((r) => r.role), ['warehouse', 'warehouse']);

  // Manajer yang ditugaskan ke B punya staff.manage di B
  const hasPermB = (
    await db.query(`SELECT public.private_has_store_permission($1, 'staff.manage', $2) AS ok`, [env.storeB, mgrB.userId])
  ).rows[0].ok;
  assert.equal(hasPermB, true);

  // Batas Manajer tetap berlaku: tidak boleh menaikkan staff ke manager atau menyentuh cabang C tanpa izin
  await actAs(db, mgrB.userId);
  await db.exec('SET ROLE authenticated');
  await assert.rejects(
    () => db.query(`SELECT public.update_employee_access($1, $2, 'manager', $3)`, [staff.employeeId, env.storeA, [env.storeA, env.storeB]]),
    { code: '42501' },
  );
  await assert.rejects(
    () => db.query(`SELECT public.update_employee_access($1, $2, 'cashier', $3)`, [staff.employeeId, env.storeA, [env.storeA, env.storeB, env.storeC]]),
    { code: '42501' },
  );
  // Manajer boleh menetapkan Kasir ke A dan B karena ia berizin di A dan B
  const okMgr = await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3) AS result`,
    [staff.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');
  assert.equal(okMgr.rows[0].result.role, 'cashier');
});

test('Nonaktifkan mematikan akses semua cabang & mencabut sesi; Aktifkan memulihkan Kasir multi-cabang', async () => {
  const env = await setupMultiBranchOrg('a5');
  const kasir = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir Toggle',
    role: 'cashier',
  });
  const devA = await registerTestDevice(env.owner, env.storeA, 'Dev A Toggle');
  const devB = await registerTestDevice(env.owner, env.storeB, 'Dev B Toggle');

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
    [kasir.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');

  const sessId = randomUUID();
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1)`, [sessId]);
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id) VALUES ($1, $2, $3)`,
    [devB, kasir.userId, sessId],
  );

  await db.exec('SET ROLE service_role');
  await db.query(
    `SELECT public.deactivate_employee_account($1, $2, $3)`,
    [env.owner, kasir.employeeId, env.storeA],
  );
  await db.exec('RESET ROLE');

  // Semua store_members nonaktif & sesi dicabut
  const smAfterDeact = await db.query(
    `SELECT store_id, is_active FROM public.store_members WHERE user_id = $1`,
    [kasir.userId],
  );
  assert.ok(smAfterDeact.rows.every((r) => r.is_active === false), 'Semua cabang harus nonaktif');
  assert.equal((await db.query(`SELECT id FROM auth.sessions WHERE id = $1`, [sessId])).rows.length, 0);
  assert.ok((await db.query(`SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`, [sessId])).rows[0].revoked_at);
  assert.equal((await deviceRoster(devA)).some((r) => r.employee_id === kasir.userId), false);
  assert.equal((await deviceRoster(devB)).some((r) => r.employee_id === kasir.userId), false);

  // Aktifkan kembali: kedua cabang kembali aktif untuk Kasir
  await db.exec('SET ROLE service_role');
  await db.query(
    `SELECT public.activate_employee_account($1, $2, $3)`,
    [env.owner, kasir.employeeId, env.storeA],
  );
  await db.exec('RESET ROLE');

  const smAfterAct = await db.query(
    `SELECT store_id, role, is_active FROM public.store_members WHERE user_id = $1 ORDER BY store_id`,
    [kasir.userId],
  );
  assert.equal(smAfterAct.rows.length, 2);
  assert.ok(smAfterAct.rows.every((r) => r.is_active === true && r.role === 'cashier'));
});

test('create_employee_account & upsert_store_member izinkan Kasir multi-cabang; lintas usaha ditolak; Pemilik & non-internal aman; backfill idempoten', async () => {
  const env = await setupMultiBranchOrg('a6');
  const otherOrg = await seedStore(db, { suffix: 'a9' });

  // upsert_store_member untuk user yang sudah cashier di cabang lain berhasil
  const emailCashier = (await db.query(`SELECT email FROM auth.users WHERE id = $1`, [env.cashierDefault])).rows[0].email;
  await actAs(db, env.owner);
  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2`, [env.storeB, env.owner]);
  await db.exec('SET ROLE authenticated');
  const upRes = await db.query(`SELECT public.upsert_store_member($1, 'cashier') AS payload`, [emailCashier]);
  await db.exec('RESET ROLE');
  assert.equal(upRes.rows[0].payload.role, 'cashier');

  // create_employee_account berhasil walau auth user sama pernah aktif cashier di store lain
  const kasir2 = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir Create Guard',
    role: 'cashier',
  });
  // Lintas organisasi tetap ditolak
  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  const crossErr = await expectError(() =>
    db.query(
      `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
      [kasir2.employeeId, env.storeA, [env.storeA, otherOrg.store]],
    ),
  );
  await db.exec('RESET ROLE');
  assert.equal(crossErr.code, '42501');

  // Backfill K23: simulasikan data penugasan lama tanpa store_members B & role lama berbeda
  await db.query(
    `INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
     VALUES ($1, $2, $3, TRUE), ($1, $2, $4, TRUE)
     ON CONFLICT (employee_id, store_id) DO UPDATE SET is_active = TRUE`,
    [env.orgId, kasir2.employeeId, env.storeB, env.storeC],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'staff', TRUE)
     ON CONFLICT (store_id, user_id) DO UPDATE SET role = 'staff', is_active = TRUE`,
    [env.storeC, kasir2.userId],
  );

  // Sinkronisasi sekali & dua kali -> idempoten, B dibuat cashier, C ditimpa menjadi cashier
  await db.query(`SELECT public.private_sync_employee_branch_access($1)`, [kasir2.employeeId]);
  await db.query(`SELECT public.private_sync_employee_branch_access($1)`, [kasir2.employeeId]);
  const synced = await db.query(
    `SELECT store_id, role, is_active FROM public.store_members WHERE user_id = $1 AND store_id = ANY($2::uuid[])`,
    [kasir2.userId, [env.storeA, env.storeB, env.storeC]],
  );
  assert.equal(synced.rows.length, 3);
  assert.ok(synced.rows.every((r) => r.role === 'cashier' && r.is_active === true));

  // Pemilik dan akun non-internal tidak pernah disentuh sinkron
  const nonInternalEmp = randomUUID();
  await db.query(
    `INSERT INTO public.employees (id, name, store_id, organization_id, is_active, user_id)
     VALUES ($1, 'Pemilik Baris', $2, $3, TRUE, $4)`,
    [nonInternalEmp, env.storeA, env.orgId, env.owner],
  );
  await db.query(
    `INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
     VALUES ($1, $2, $3, TRUE)`,
    [env.orgId, nonInternalEmp, env.storeB],
  );
  const revokedOwner = (
    await db.query(`SELECT public.private_sync_employee_branch_access($1) AS r`, [nonInternalEmp])
  ).rows[0].r;
  assert.deepEqual(revokedOwner, []);
  const ownerRoleB = (
    await db.query(`SELECT role FROM public.store_members WHERE store_id = $1 AND user_id = $2`, [env.storeB, env.owner])
  ).rows[0].role;
  assert.equal(ownerRoleB, 'owner');
});

test('K27: ubah peran wajib punya staff.manage di semua cabang tugas (p_branch_ids NULL dan diisi)', async () => {
  const env = await setupMultiBranchOrg('a7');
  const kasir = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir K27',
    role: 'cashier',
  });
  const mgrOnlyA = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Manajer A Saja',
    role: 'manager',
  });
  const mgrAB = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Manajer A dan B',
    role: 'manager',
  });

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
    [kasir.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'manager', $3)`,
    [mgrAB.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');

  // Manajer cabang A tanpa izin di B ditolak 42501 baik saat p_branch_ids NULL maupun diisi.
  await actAs(db, mgrOnlyA.userId);
  await db.exec('SET ROLE authenticated');
  for (const branchArgs of [null, [env.storeA, env.storeB]]) {
    const err = await expectError(() =>
      db.query(
        `SELECT public.update_employee_access($1, $2, 'warehouse', $3)`,
        [kasir.employeeId, env.storeA, branchArgs],
      ),
    );
    assert.equal(err.code, '42501');
    assert.equal(err.message, 'Akses ditolak: tidak punya izin staff.manage di cabang tujuan');
  }
  await db.exec('RESET ROLE');

  // Peran Kasir tetap tidak berubah di A dan B setelah kedua penolakan.
  const unchanged = await db.query(
    `SELECT store_id, role FROM public.store_members WHERE user_id = $1 ORDER BY store_id`,
    [kasir.userId],
  );
  assert.deepEqual(unchanged.rows.map((r) => r.role), ['cashier', 'cashier']);

  // Pemilik berhasil mengubah peran saat p_branch_ids NULL.
  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'warehouse', NULL)`,
    [kasir.employeeId, env.storeA],
  );
  await db.exec('RESET ROLE');
  const afterOwner = await db.query(
    `SELECT role FROM public.store_members WHERE user_id = $1 AND is_active`,
    [kasir.userId],
  );
  assert.deepEqual(afterOwner.rows.map((r) => r.role), ['warehouse', 'warehouse']);

  // Manajer yang berizin di A dan B berhasil mengubah peran kembali ke Kasir (p_branch_ids NULL).
  await actAs(db, mgrAB.userId);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', NULL)`,
    [kasir.employeeId, env.storeA],
  );
  await db.exec('RESET ROLE');
  const afterMgrAB = await db.query(
    `SELECT role FROM public.store_members WHERE user_id = $1 AND is_active`,
    [kasir.userId],
  );
  assert.deepEqual(afterMgrAB.rows.map((r) => r.role), ['cashier', 'cashier']);
});

test('Konsekuensi K24: buka laci di A lalu masuk di B mencabut sesi A; laci A tetap terbuka/stale, bisa ditutup shift.close, Kasir lain di A tetap ditolak jual', async () => {
  const env = await setupMultiBranchOrg('a8');
  const kasir = await seedInternalEmployee({
    actor: env.owner,
    storeId: env.storeA,
    name: 'Kasir K24 Laci',
    role: 'cashier',
  });
  const devA = await registerTestDevice(env.owner, env.storeA, 'Dev A Laci');
  const devB = await registerTestDevice(env.owner, env.storeB, 'Dev B Laci');

  await actAs(db, env.owner);
  await db.exec('SET ROLE authenticated');
  await db.query(
    `SELECT public.update_employee_access($1, $2, 'cashier', $3)`,
    [kasir.employeeId, env.storeA, [env.storeA, env.storeB]],
  );
  await db.exec('RESET ROLE');

  // Kasir login di perangkat A dan membuka laci di A.
  await alignStore(devA, kasir.userId);
  const sA = await bindSession(devA, kasir.userId);
  await actAs(db, kasir.userId);
  const shiftA = (await openDefaultRegisterShift(db, { store: env.storeA }, { openingCash: 50000, key: 'k24-open-a' })).rows[0].payload;

  // Lalu masuk di perangkat B -> sesi A dicabut (K24).
  await alignStore(devB, kasir.userId);
  await bindSession(devB, kasir.userId);

  const rdsA = await db.query(
    `SELECT revoked_at FROM public.registered_device_sessions WHERE session_id = $1`,
    [sA.sessionId],
  );
  assert.ok(rdsA.rows[0].revoked_at, 'Sesi perangkat di A harus dicabut saat masuk di B');
  assert.equal((await db.query(`SELECT id FROM auth.sessions WHERE id = $1`, [sA.sessionId])).rows.length, 0);

  // Jadikan laci A stale (kemarin menurut Jakarta) -> status tetap terbuka dan stale.
  await db.query(
    `UPDATE public.cash_shifts SET opened_at = opened_at - interval '1 day' WHERE id = $1`,
    [shiftA.id],
  );

  // Kasir lain di A tetap tidak dapat menjual di laci pembuka lain.
  await actAs(db, env.cashierDefault);
  await db.exec('SET ROLE authenticated');
  await assert.rejects(
    () => checkoutV2(db, { store: env.storeA, productTracked: env.productA }, { cashierId: env.cashierDefault, key: 'k24-other-cashier' }),
    { code: 'P0001', message: 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.' },
  );
  await db.exec('RESET ROLE');

  // Pemegang shift.close di A (Manajer A) melihat laci terbuka & stale, lalu bisa menutupnya.
  await actAs(db, env.manager);
  await db.exec('SET ROLE authenticated');
  const activeShiftA = (await db.query(
    `SELECT public.get_active_cash_shift_v2($1) AS payload`,
    [env.storeA],
  )).rows[0].payload;
  assert.equal(activeShiftA.status, 'open');
  assert.equal(activeShiftA.is_stale, true);
  await db.exec('RESET ROLE');

  await closeShiftV3(db, shiftA.id, {
    actor: env.manager,
    pin: '246810',
    closingCash: 50000,
    key: 'k24-close-a',
  });
  const finalShiftA = await db.query(`SELECT status FROM public.cash_shifts WHERE id = $1`, [shiftA.id]);
  assert.equal(finalShiftA.rows[0].status, 'closed');
});
