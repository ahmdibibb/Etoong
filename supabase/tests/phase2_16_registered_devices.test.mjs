// PK-06c Fase A: perangkat terdaftar, masuk nama + PIN, kunci otomatis.
//
// Kontrak ada di docs/PK06C_DESIGN.md. PGlite = PostgreSQL asli (WASM);
// REVOKE/RLS hanya ditegakkan saat test berpindah role.
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  createPhase2Database,
  expectError,
  seedPin,
  seedStore,
} from './phase2_helpers.mjs';

const HASH_A = 'a'.repeat(64);
const HASH_B = 'b'.repeat(64);
const HASH_C = 'c'.repeat(64);
const SESSION_1 = '40000000-0000-0000-0000-000000000001';
const SESSION_2 = '40000000-0000-0000-0000-000000000002';
const SESSION_REVOKED_DEVICE = '40000000-0000-0000-0000-000000000003';
const INTERNAL_EMAIL = 'kasir@etoong.internal';

async function createDb() {
  const result = await createPhase2Database({
    beforeMigrations: async (db) => {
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
    },
  });
  await result.db.exec(
    `GRANT SELECT, UPDATE ON public.stores, public.store_members TO authenticated;`,
  );
  return result;
}

const { db } = await createDb();
const ids = await seedStore(db);
await db.query('UPDATE auth.users SET email = $1 WHERE id = $2', [
  INTERNAL_EMAIL,
  ids.cashier,
]);

await db.query(
  `INSERT INTO auth.users (id, email, email_confirmed_at)
   VALUES ($1, $2, NOW()), ($3, $4, NOW()) ON CONFLICT (id) DO NOTHING;`,
  [
    '50000000-0000-0000-0000-000000000001',
    'owner2@example.com',
    '50000000-0000-0000-0000-000000000002',
    'owner3@example.com',
  ],
);
await db.query(
  `INSERT INTO public.profiles (id, full_name, email)
   VALUES ($1, 'Pemilik Dua', 'owner2@example.com'),
          ($2, 'Pemilik Tiga', 'owner3@example.com')
   ON CONFLICT (id) DO NOTHING;`,
  [
    '50000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000002',
  ],
);
await db.query(
  `INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
   VALUES ($1, 'Toko Dua', $2, TRUE, 'ready') ON CONFLICT (id) DO NOTHING;`,
  ['10000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000001'],
);
await db.query(
  `INSERT INTO public.store_members (store_id, user_id, role, is_active)
   VALUES ($1, $2, 'cashier', TRUE)
   ON CONFLICT (store_id, user_id) DO UPDATE SET is_active = TRUE;`,
  ['10000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000002'],
);

await seedPin(db, ids.owner);
await seedPin(db, ids.manager);
await seedPin(db, ids.cashier, '135790');
await seedPin(db, '50000000-0000-0000-0000-000000000001');
await seedPin(db, '50000000-0000-0000-0000-000000000002');

/** Set auth.uid() dan klaim JWT (termasuk amr/session bila diminta). */
async function actAs(
  db,
  userId,
  { sessionId = null, amrAgeSeconds = null, email = null } = {},
) {
  const claims = { sub: userId };
  if (sessionId) claims.session_id = sessionId;
  if (email) claims.email = email;
  if (amrAgeSeconds !== null) {
    claims.amr = [
      { method: 'password', timestamp: Date.now() / 1000 - amrAgeSeconds },
    ];
  }
  await db.query(
    `SELECT set_config('request.jwt.claim.sub', $1, false),
            set_config('request.jwt.claims', $2, false);`,
    [userId, JSON.stringify(claims)],
  );
}

async function registerDevice(userId, name, hash = HASH_A) {
  await actAs(db, userId, { amrAgeSeconds: 10 });
  const result = await db.query(
    `SELECT public.register_device($1, $2) AS payload;`,
    [name, hash],
  );
  return result.rows[0].payload;
}

async function deviceId(hash = HASH_A) {
  const result = await db.query(
    `SELECT id FROM public.registered_devices WHERE token_hash = $1;`,
    [hash],
  );
  return result.rows[0]?.id;
}

/** Simulasikan penolakan hak `DELETE auth.sessions` selama `fn` berjalan. */
async function withDeniedSessionDelete(fn) {
  await db.exec(`
    CREATE FUNCTION public.reject_session_delete() RETURNS TRIGGER
    LANGUAGE plpgsql AS $$
    BEGIN
      RAISE EXCEPTION 'permission denied for table sessions' USING ERRCODE = '42501';
    END;
    $$;
    CREATE TRIGGER reject_session_delete BEFORE DELETE ON auth.sessions
      FOR EACH ROW EXECUTE FUNCTION public.reject_session_delete();
  `);
  try {
    await fn();
  } finally {
    await db.exec(
      'DROP TRIGGER reject_session_delete ON auth.sessions; DROP FUNCTION public.reject_session_delete();',
    );
  }
}

// ─── 1. Skema dan grant ─────────────────────────────────────────────────────

test('skema: tabel ada, RLS aktif, tanpa grant klien', async () => {
  const tables = await db.query(
    `SELECT c.relname, c.relrowsecurity
     FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public'
       AND c.relname IN ('registered_devices', 'registered_device_sessions',
                         'security_rate_limits')
     ORDER BY c.relname;`,
  );
  assert.equal(tables.rows.length, 3);
  for (const row of tables.rows) {
    assert.equal(row.relrowsecurity, true, `${row.relname} RLS`);
    const grants = await db.query(
      `SELECT grantee FROM information_schema.role_table_grants
       WHERE table_schema = 'public' AND table_name = $1
         AND grantee IN ('anon', 'authenticated', 'PUBLIC');`,
      [row.relname],
    );
    assert.equal(grants.rows.length, 0, `${row.relname} tanpa grant klien`);
  }
});

test('ACL: pencatatan sesi hanya untuk service_role; RPC klien dihapus', async () => {
  const { rows } = await db.query(`
    SELECT to_regprocedure('public.bind_device_session(text)') IS NULL AS old_removed,
      has_function_privilege('anon', rpc, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', rpc, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', rpc, 'EXECUTE') AS service
    FROM (VALUES ('public.private_device_bind_session(uuid,uuid,uuid)')) f(rpc);
  `);
  assert.deepEqual(rows, [{ old_removed: true, anon: false, authenticated: false, service: true }]);
});

test('skema: token_hash unik, nama aktif unik per toko, nama 1-60', async () => {
  await registerDevice(ids.owner, 'Kasir Depan');
  const id = await deviceId(HASH_A);
  assert.ok(id);

  await expectError(
    () =>
      db.query(
        `INSERT INTO public.registered_devices (store_id, name, token_hash)
         VALUES ($1, 'Lain', $2);`,
        [ids.store, HASH_A],
      ),
    /duplicate key|unique/i,
  );
  await expectError(
    () => registerDevice(ids.owner, 'kasir depan ', HASH_B),
    /duplicate key|unique/i,
  );
  await expectError(
    () =>
      db.query(
        `INSERT INTO public.registered_devices (store_id, name, token_hash)
         VALUES ($1, '', $2);`,
        [ids.store, HASH_C],
      ),
    /check constraint|violates/i,
  );
});

// ─── 2. Pendaftaran ─────────────────────────────────────────────────────────

test('register: Pemilik dengan amr password lolos', async () => {
  const payload = await registerDevice(ids.owner, 'Kasir Belakang', HASH_B);
  assert.ok(payload.device_id);
  assert.equal(payload.name, 'Kasir Belakang');
});

test('register: bukan Pemilik ditolak 42501', async () => {
  await actAs(db, ids.cashier, { amrAgeSeconds: 10 });
  await expectError(
    () =>
      db.query(`SELECT public.register_device('HP Kasir', $1);`, [
        'd'.repeat(64),
      ]),
    /Hanya Pemilik/,
  );
});

test('register: tanpa amr atau amr basi ditolak, skew -5 detik diterima', async () => {
  await actAs(db, ids.owner);
  await expectError(
    () =>
      db.query(`SELECT public.register_device('Tanpa Sandi', $1);`, [
        'e'.repeat(64),
      ]),
    /Masuk ulang dengan kata sandi/,
  );

  await actAs(db, ids.owner, { amrAgeSeconds: 400 });
  await expectError(
    () =>
      db.query(`SELECT public.register_device('Basi', $1);`, ['f'.repeat(64)]),
    /Masuk ulang dengan kata sandi/,
  );

  await actAs(db, ids.owner, { amrAgeSeconds: 304 });
  const ok = await db.query(
    `SELECT public.register_device('Skew', $1) AS payload;`,
    ['1'.repeat(64)],
  );
  assert.ok(ok.rows[0].payload.device_id);
});

test('register: batas 10 aksi admin per jam per toko', async () => {
  await db.query(
    `DELETE FROM public.security_rate_limits WHERE kind = 'admin';`,
  );
  for (let i = 0; i < 10; i += 1) {
    await registerDevice(
      ids.owner,
      `Massal ${i}`,
      `${String(i).padStart(2, '0')}`.repeat(32),
    );
  }
  await expectError(
    () => registerDevice(ids.owner, 'Massal 11', '2'.repeat(64)),
    /Terlalu banyak aksi perangkat/,
  );
  await db.query(
    `DELETE FROM public.security_rate_limits WHERE kind = 'admin';`,
  );
});

// ─── 3. Daftar dan cabut ────────────────────────────────────────────────────

test('list_devices: Pemilik melihat perangkat aktif, Kasir ditolak', async () => {
  await actAs(db, ids.owner);
  const list = await db.query(`SELECT * FROM public.list_devices();`);
  assert.ok(list.rows.length >= 2);
  assert.ok(!list.rows.some((row) => 'token_hash' in row));

  await actAs(db, ids.cashier);
  await expectError(
    () => db.query(`SELECT * FROM public.list_devices();`),
    /Hanya Pemilik/,
  );
});

test('revoke_device: menandai perangkat dan sesi, pencabutan kedua ditolak seragam', async () => {
  const id = await deviceId(HASH_B);
  await actAs(db, ids.owner, { amrAgeSeconds: 10 });
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id)
     VALUES ($1, $2, $3) ON CONFLICT (session_id) DO NOTHING;`,
    [id, ids.cashier, SESSION_REVOKED_DEVICE],
  );
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1);`, [
    SESSION_REVOKED_DEVICE,
  ]);

  const payload = await db.query(
    `SELECT public.revoke_device($1) AS payload;`,
    [id],
  );
  assert.equal(payload.rows[0].payload.ok, true);
  assert.equal(payload.rows[0].payload.sessions_deleted, true);

  const rows = await db.query(
    `SELECT d.revoked_at, rds.revoked_at AS session_revoked_at
     FROM public.registered_devices d
     JOIN public.registered_device_sessions rds ON rds.device_id = d.id
     WHERE d.id = $1;`,
    [id],
  );
  assert.ok(rows.rows[0].revoked_at);
  assert.ok(rows.rows[0].session_revoked_at);
  const authSession = await db.query(
    `SELECT id FROM auth.sessions WHERE id = $1;`,
    [SESSION_REVOKED_DEVICE],
  );
  assert.equal(authSession.rows.length, 0);

  await assert.rejects(
    () => db.query(`SELECT public.revoke_device($1);`, [id]),
    { code: '42501', message: 'Hanya Pemilik yang boleh mencabut perangkat' },
  );
});

test('revoke_device: tanpa amr ditolak', async () => {
  const id = await deviceId();
  await actAs(db, ids.owner);
  await expectError(
    () => db.query(`SELECT public.revoke_device($1);`, [id]),
    /Masuk ulang dengan kata sandi/,
  );
});

test('revoke_device: hapus auth.sessions ditolak tetap mencabut lokal', async () => {
  const SESSION_KEEP = '40000000-0000-0000-0000-000000000004';
  const payload = await registerDevice(ids.owner, 'Kasir Tahan', '3'.repeat(64));
  const id = payload.device_id;

  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1);`, [SESSION_KEEP]);
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id)
     VALUES ($1, $2, $3);`,
    [id, ids.cashier, SESSION_KEEP],
  );

  await db.exec(`
    CREATE OR REPLACE FUNCTION public.deny_session_delete() RETURNS TRIGGER
    LANGUAGE plpgsql AS $$
    BEGIN
      RAISE EXCEPTION 'permission denied for table sessions'
        USING ERRCODE = '42501';
    END;
    $$;
    CREATE TRIGGER deny_session_delete
      BEFORE DELETE ON auth.sessions
      FOR EACH ROW EXECUTE FUNCTION public.deny_session_delete();
  `);

  try {
    await actAs(db, ids.owner, { amrAgeSeconds: 10 });
    const result = await db.query(
      `SELECT public.revoke_device($1) AS payload;`,
      [id],
    );
    assert.equal(result.rows[0].payload.ok, true);
    assert.equal(result.rows[0].payload.sessions_deleted, false);

    const device = await db.query(
      `SELECT revoked_at FROM public.registered_devices WHERE id = $1;`,
      [id],
    );
    assert.ok(device.rows[0].revoked_at);

    const session = await db.query(
      `SELECT revoked_at FROM public.registered_device_sessions
       WHERE session_id = $1;`,
      [SESSION_KEEP],
    );
    assert.ok(session.rows[0].revoked_at);

    const still = await db.query(
      `SELECT id FROM auth.sessions WHERE id = $1;`,
      [SESSION_KEEP],
    );
    assert.equal(still.rows.length, 1);
  } finally {
    await db.exec(`
      DROP TRIGGER IF EXISTS deny_session_delete ON auth.sessions;
      DROP FUNCTION IF EXISTS public.deny_session_delete();
    `);
  }
});

// ─── 4. Sesi ────────────────────────────────────────────────────────────────

test('private_device_bind_session: login membuat tepat satu catatan aktif', async () => {
  const id = await deviceId(HASH_A);
  const before = await db.query(
    `SELECT last_used_at FROM public.registered_devices WHERE id = $1;`,
    [id],
  );
  assert.equal(before.rows[0].last_used_at, null);

  const bound = await db.query(
    `SELECT public.private_device_bind_session($1, $2, $3) AS payload;`,
    [id, ids.cashier, SESSION_1],
  );
  assert.equal(bound.rows[0].payload.ok, true);

  const rows = await db.query(
    `SELECT device_id, user_id, revoked_at FROM public.registered_device_sessions
     WHERE session_id = $1;`,
    [SESSION_1],
  );
  assert.equal(rows.rows.length, 1);
  assert.equal(rows.rows[0].device_id, id);
  assert.equal(rows.rows[0].user_id, ids.cashier);
  assert.equal(rows.rows[0].revoked_at, null);

  const used = await db.query(
    `SELECT last_used_at FROM public.registered_devices WHERE id = $1;`,
    [id],
  );
  assert.ok(used.rows[0].last_used_at);
});

test('private_device_bind_session: ganti pengguna mencabut sesi lama', async () => {
  const id = await deviceId(HASH_A);
  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1), ($2);`, [
    SESSION_1,
    SESSION_2,
  ]);

  await db.query(
    `SELECT public.private_device_bind_session($1, $2, $3);`,
    [id, ids.manager, SESSION_2],
  );

  const old = await db.query(
    `SELECT revoked_at FROM public.registered_device_sessions
     WHERE session_id = $1;`,
    [SESSION_1],
  );
  assert.ok(old.rows[0].revoked_at);

  const oldAuth = await db.query(
    `SELECT id FROM auth.sessions WHERE id = $1;`,
    [SESSION_1],
  );
  assert.equal(oldAuth.rows.length, 0);

  const current = await db.query(
    `SELECT revoked_at FROM public.registered_device_sessions
     WHERE session_id = $1;`,
    [SESSION_2],
  );
  assert.equal(current.rows[0].revoked_at, null);
  const currentAuth = await db.query(
    `SELECT id FROM auth.sessions WHERE id = $1;`,
    [SESSION_2],
  );
  assert.equal(currentAuth.rows.length, 1);
});

test('private_device_bind_session: token perangkat dicabut ditolak', async () => {
  const revokedId = await deviceId(HASH_B);
  await expectError(
    () =>
      db.query(
        `SELECT public.private_device_bind_session($1, $2, $3);`,
        [revokedId, ids.cashier, '40000000-0000-0000-0000-0000000000aa'],
      ),
    /Perangkat tidak ditemukan/,
  );
});

test('assert_session_active: tak tercatat lolos, aktif lolos, dicabut 42501', async () => {
  await actAs(db, ids.cashier, { sessionId: '40000000-0000-0000-0000-0000000000ff' });
  await db.query(`SELECT public.private_assert_session_active();`);

  await actAs(db, ids.cashier, { sessionId: SESSION_2 });
  await db.query(`SELECT public.private_assert_session_active();`);

  await actAs(db, ids.cashier, { sessionId: SESSION_1 });
  await expectError(
    () => db.query(`SELECT public.private_assert_session_active();`),
    /Sesi perangkat sudah dicabut/,
  );

  await actAs(db, ids.cashier);
  await db.query(`SELECT public.private_assert_session_active();`);
});

test('trigger sesi: tulis terjaga ditolak untuk sesi internal tanpa catatan', async () => {
  for (const sessionId of ['40000000-0000-0000-0000-0000000000fe', null]) {
    await actAs(db, ids.cashier, { sessionId, email: INTERNAL_EMAIL });
    await assert.rejects(
      db.query(`UPDATE public.stores SET auto_lock_minutes = 2 WHERE id = $1;`, [ids.store]),
      { code: '42501', message: 'Sesi perangkat tidak aktif' },
    );
  }
});

test('assert_session_active: sesi internal tercatat aktif lolos', async () => {
  await actAs(db, ids.manager, {
    sessionId: SESSION_2,
    email: 'manager-internal@etoong.internal',
  });
  await db.query(`SELECT public.private_assert_session_active();`);
});

test('assert_session_active: internal dengan amr password tanpa catatan lolos', async () => {
  await actAs(db, ids.cashier, {
    sessionId: '40000000-0000-0000-0000-0000000000fd',
    email: 'kasir-internal@etoong.internal',
    amrAgeSeconds: 10,
  });
  await db.query(`SELECT public.private_assert_session_active();`);
});

test('assert_session_active: akun email tanpa catatan lolos', async () => {
  await actAs(db, ids.cashier, {
    sessionId: '40000000-0000-0000-0000-0000000000fc',
    email: 'kasir-01@example.com',
  });
  await db.query(`SELECT public.private_assert_session_active();`);
});

test('assert_session_active: internal tercatat dicabut tetap 42501', async () => {
  await actAs(db, ids.cashier, {
    sessionId: SESSION_1,
    email: INTERNAL_EMAIL,
    amrAgeSeconds: 10,
  });
  await expectError(
    () => db.query(`SELECT public.private_assert_session_active();`),
    /Sesi perangkat sudah dicabut/,
  );
});

test('ganti pengguna: hapus sesi Auth ditolak, login tetap berhasil dan sesi lama dicabut', async () => {
  const oldSession = '40000000-0000-0000-0000-0000000000e1';
  const newSession = '40000000-0000-0000-0000-0000000000e2';
  const payload = await registerDevice(ids.owner, 'Kasir Ganti', 'e'.repeat(64));
  const id = payload.device_id;

  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1), ($2);`, [
    oldSession,
    newSession,
  ]);
  await db.query(
    `SELECT public.private_device_bind_session($1, $2, $3);`,
    [id, ids.cashier, oldSession],
  );

  await withDeniedSessionDelete(async () => {
    const result = await db.query(
      `SELECT public.private_device_bind_session($1, $2, $3) AS payload;`,
      [id, ids.manager, newSession],
    );
    assert.equal(result.rows[0].payload.ok, true);
    assert.equal(result.rows[0].payload.sessions_deleted, false);

    const old = await db.query(
      `SELECT revoked_at FROM public.registered_device_sessions
       WHERE session_id = $1;`,
      [oldSession],
    );
    assert.ok(old.rows[0].revoked_at);

    const stillThere = await db.query(
      `SELECT id FROM auth.sessions WHERE id = $1;`,
      [oldSession],
    );
    assert.equal(stillThere.rows.length, 1);

    await actAs(db, ids.cashier, {
      sessionId: oldSession,
      email: INTERNAL_EMAIL,
    });
    await expectError(
      () => db.query(`SELECT public.private_assert_session_active();`),
      /Sesi perangkat sudah dicabut/,
    );

    await actAs(db, ids.manager, { sessionId: newSession });
    await db.query(`SELECT public.private_assert_session_active();`);
  });
});

test('ganti pengguna berulang: hapus sesi Auth ditolak, hanya satu catatan aktif', async () => {
  const first = '40000000-0000-0000-0000-0000000000f1';
  const second = '40000000-0000-0000-0000-0000000000f2';
  const third = '40000000-0000-0000-0000-0000000000f3';
  const payload = await registerDevice(ids.owner, 'Kasir Berulang', 'f'.repeat(64));
  const id = payload.device_id;

  await db.query(`INSERT INTO auth.sessions (id) VALUES ($1), ($2), ($3);`, [
    first,
    second,
    third,
  ]);

  const activeSession = async () => {
    const { rows } = await db.query(
      `SELECT session_id FROM public.registered_device_sessions
       WHERE device_id = $1 AND revoked_at IS NULL;`,
      [id],
    );
    assert.equal(rows.length, 1);
    return rows[0].session_id;
  };

  await withDeniedSessionDelete(async () => {
    const one = await db.query(
      `SELECT public.private_device_bind_session($1, $2, $3) AS payload;`,
      [id, ids.cashier, first],
    );
    assert.equal(one.rows[0].payload.sessions_deleted, true);
    assert.equal(await activeSession(), first);

    const two = await db.query(
      `SELECT public.private_device_bind_session($1, $2, $3) AS payload;`,
      [id, ids.manager, second],
    );
    assert.equal(two.rows[0].payload.ok, true);
    assert.equal(two.rows[0].payload.sessions_deleted, false);
    assert.equal(await activeSession(), second);

    const three = await db.query(
      `SELECT public.private_device_bind_session($1, $2, $3) AS payload;`,
      [id, ids.cashier, third],
    );
    assert.equal(three.rows[0].payload.ok, true);
    assert.equal(three.rows[0].payload.sessions_deleted, false);
    assert.equal(await activeSession(), third);

    const revoked = await db.query(
      `SELECT session_id FROM public.registered_device_sessions
       WHERE device_id = $1 AND revoked_at IS NOT NULL
       ORDER BY session_id;`,
      [id],
    );
    assert.deepEqual(
      revoked.rows.map((row) => row.session_id),
      [first, second],
    );
  });
});

test('trigger sesi: tulis tabel terjaga ditolak setelah sesi dicabut', async () => {
  await actAs(db, ids.cashier, { sessionId: SESSION_1 });
  await expectError(
    () =>
      db.query(
        `UPDATE public.stores SET auto_lock_minutes = 2 WHERE id = $1;`,
        [ids.store],
      ),
    /Sesi perangkat sudah dicabut/,
  );
});

test('identitas ikatan sesi tidak berubah saat pencatatan diulang', async () => {
  const id = await deviceId(HASH_A);
  const previous = await db.query(
    `SELECT id, device_id, user_id, created_at
     FROM public.registered_device_sessions WHERE session_id = $1;`,
    [SESSION_2],
  );
  await db.query(
    `SELECT public.private_device_bind_session($1, $2, $3);`,
    [id, ids.manager, SESSION_2],
  );
  const current = await db.query(
    `SELECT id, device_id, user_id, created_at
     FROM public.registered_device_sessions WHERE session_id = $1;`,
    [SESSION_2],
  );
  assert.deepEqual(current.rows, previous.rows);
});

// ─── 5. Kunci massal dan buka blokir ────────────────────────────────────────

test('private_device_failure: blokir pada 15 kegagalan', async () => {
  const id = await deviceId();
  let payload;
  for (let i = 0; i < 15; i += 1) {
    const result = await db.query(
      `SELECT public.private_device_failure($1, $2) AS payload;`,
      [id, ids.cashier],
    );
    payload = result.rows[0].payload;
    assert.equal(payload.blocked, i === 14);
  }
  assert.equal(payload.blocked, true);
  assert.equal(payload.retry_after, 900);

  const blocked = await db.query(
    `SELECT public.private_device_blocked($1) AS payload;`,
    [id],
  );
  assert.equal(blocked.rows[0].payload.blocked, true);
});

test('private_device_failure: 10 akun berbeda memblokir walau gagal sedikit', async () => {
  const id = await deviceId();
  await actAs(db, ids.owner, { amrAgeSeconds: 10 });
  await db.query(`SELECT public.unlock_device($1);`, [id]);
  await db.query(`DELETE FROM public.security_rate_limits WHERE kind = 'device_fail';`);
  let payload;
  for (let i = 0; i < 10; i += 1) {
    const result = await db.query(
      `SELECT public.private_device_failure($1, $2) AS payload;`,
      [id, `70000000-0000-0000-0000-0000000000${String(i).padStart(2, '0')}`],
    );
    payload = result.rows[0].payload;
  }
  assert.equal(payload.blocked, true);
});

test('unlock_device: Pemilik mengosongkan hitungan; non-Pemilik ditolak', async () => {
  const id = await deviceId();
  await actAs(db, ids.cashier, { amrAgeSeconds: 10 });
  await expectError(
    () => db.query(`SELECT public.unlock_device($1);`, [id]),
    /Hanya Pemilik/,
  );

  await actAs(db, ids.owner, { amrAgeSeconds: 10 });
  await db.query(`SELECT public.unlock_device($1);`, [id]);
  const left = await db.query(
    `SELECT count(*)::int AS n FROM public.security_rate_limits
     WHERE kind IN ('device', 'device_fail');`,
  );
  assert.equal(left.rows[0].n, 0);
});

// ─── 6. Subjek login dan daftar nama ────────────────────────────────────────

test('login subject: anggota lolos, bukan anggota ditolak', async () => {
  const id = await deviceId();
  const ok = await db.query(
    `SELECT public.private_device_login_subject($1, $2) AS payload;`,
    [id, ids.cashier],
  );
  assert.equal(ok.rows[0].payload.eligible, true);
  assert.ok(ok.rows[0].payload.email);

  const denied = await db.query(
    `SELECT public.private_device_login_subject($1, $2) AS payload;`,
    [id, '50000000-0000-0000-0000-000000000001'],
  );
  assert.equal(denied.rows[0].payload.eligible, false);
});

test('login subject: multi-cabang menyelaraskan profiles.store_id', async () => {
  const id = await deviceId();
  const other = '50000000-0000-0000-0000-000000000001';

  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'manager', TRUE)
     ON CONFLICT (store_id, user_id) DO UPDATE SET is_active = TRUE;`,
    [ids.store, other],
  );
  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [
    '10000000-0000-0000-0000-000000000002',
    other,
  ]);

  const subject = await db.query(
    `SELECT public.private_device_login_subject($1, $2) AS payload;`,
    [id, other],
  );
  assert.equal(subject.rows[0].payload.eligible, true);

  await db.query(`SELECT public.private_device_align_store($1, $2);`, [id, other]);
  const profile = await db.query(
    `SELECT store_id FROM public.profiles WHERE id = $1;`,
    [other],
  );
  assert.equal(profile.rows[0].store_id, ids.store);
});

test('daftar nama: tanpa email, menandai terkunci, perangkat dicabut kosong', async () => {
  const id = await deviceId();
  const list = await db.query(
    `SELECT * FROM public.private_device_employees($1);`,
    [id],
  );
  const names = list.rows.map((row) => row.name);
  assert.ok(names.includes('cashier 01'));
  assert.ok(!names.some((name) => name.includes('@')));
  assert.equal(typeof list.rows[0].locked, 'boolean');

  const revokedId = await deviceId(HASH_B);
  const empty = await db.query(
    `SELECT * FROM public.private_device_employees($1);`,
    [revokedId],
  );
  assert.equal(empty.rows.length, 0);
});

// ─── 7. Batas laju generik ──────────────────────────────────────────────────

test('rate limit: kenaikan atomik, batas, retry_after, pembersihan', async () => {
  const first = await db.query(
    `SELECT public.private_rate_limit_hit('ip', 'kunci', 300, 2) AS payload;`,
  );
  assert.equal(first.rows[0].payload.allowed, true);
  assert.equal(first.rows[0].payload.count, 1);

  await db.query(
    `SELECT public.private_rate_limit_hit('ip', 'kunci', 300, 2);`,
  );
  const third = await db.query(
    `SELECT public.private_rate_limit_hit('ip', 'kunci', 300, 2) AS payload;`,
  );
  assert.equal(third.rows[0].payload.allowed, false);
  assert.ok(third.rows[0].payload.retry_after > 0);

  await db.query(
    `INSERT INTO public.security_rate_limits (kind, key, window_start, count)
     VALUES ('ip', 'kunci', now() - INTERVAL '3 hours', 9);`,
  );
  await db.query(
    `SELECT public.private_rate_limit_hit('ip', 'kunci', 300, 2);`,
  );
  const stale = await db.query(
    `SELECT count(*)::int AS n FROM public.security_rate_limits
     WHERE kind = 'ip' AND key = 'kunci'
       AND window_start < now() - INTERVAL '2 hours';`,
  );
  assert.equal(stale.rows[0].n, 0);
});

test('cleanup_security_records: hapus bukti dan hitungan lama', async () => {
  await db.query(
    `INSERT INTO public.pin_proofs (user_id, purpose, expires_at)
     VALUES ($1, 'void_transaction', now() - INTERVAL '3 hours');`,
    [ids.owner],
  );
  await db.query(
    `INSERT INTO public.security_rate_limits (kind, key, window_start, count)
     VALUES ('ip', 'basi', now() - INTERVAL '5 hours', 1);`,
  );
  await db.query(`SELECT public.cleanup_security_records();`);

  const proof = await db.query(
    `SELECT count(*)::int AS n FROM public.pin_proofs
     WHERE expires_at < now() - INTERVAL '1 hour';`,
  );
  const limit = await db.query(
    `SELECT count(*)::int AS n FROM public.security_rate_limits
     WHERE key = 'basi';`,
  );
  assert.equal(proof.rows[0].n, 0);
  assert.equal(limit.rows[0].n, 0);
});

test('batas per jam dan per lima menit menyimpan hitungan terpisah', async () => {
  for (const seconds of [3600, 300]) {
    const { rows } = await db.query(
      `SELECT public.private_rate_limit_hit('store', 'jadwal', $1, 25) AS payload;`,
      [seconds],
    );
    assert.equal(rows[0].payload.count, 1);
  }
  const { rows } = await db.query(
    `SELECT window_seconds, count FROM public.security_rate_limits
     WHERE kind = 'store' AND key = 'jadwal' ORDER BY window_seconds;`,
  );
  assert.deepEqual(rows, [
    { window_seconds: 300, count: 1 },
    { window_seconds: 3600, count: 1 },
  ]);
});

// ─── 8. Kunci otomatis ──────────────────────────────────────────────────────

test('auto_lock_minutes: default 5, nilai sah, di luar daftar 23514', async () => {
  const row = await db.query(
    `SELECT auto_lock_minutes FROM public.stores WHERE id = $1;`,
    [ids.store],
  );
  assert.equal(row.rows[0].auto_lock_minutes, 5);

  await db.query(`UPDATE public.stores SET auto_lock_minutes = 15 WHERE id = $1;`, [
    ids.store,
  ]);
  await expectError(
    () =>
      db.query(`UPDATE public.stores SET auto_lock_minutes = 7 WHERE id = $1;`, [
        ids.store,
      ]),
    /check constraint/i,
  );
});

test('auto_lock_minutes: trigger mencatat perubahan ke log', async () => {
  await actAs(db, ids.owner, { sessionId: null });
  await db.query(`UPDATE public.stores SET auto_lock_minutes = 2 WHERE id = $1;`, [
    ids.store,
  ]);
  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'store.settings_updated'
     ORDER BY created_at DESC LIMIT 1;`,
    [ids.store],
  );
  assert.ok(log.rows[0].detail.changed.includes('auto_lock_minutes'));
});

test('auto_lock_minutes: peran tanpa store.settings tidak punya izin', async () => {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at)
     VALUES ('50000000-0000-0000-0000-000000000003', 'outsider@example.com', NOW())
     ON CONFLICT (id) DO NOTHING;`,
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email)
     VALUES ('50000000-0000-0000-0000-000000000003', 'Luar', 'outsider@example.com')
     ON CONFLICT (id) DO NOTHING;`,
  );
  await actAs(db, '50000000-0000-0000-0000-000000000003');
  const allowed = await db.query(
    `SELECT public.has_store_permission($1, 'store.settings') AS allowed;`,
    [ids.store],
  );
  assert.equal(allowed.rows[0].allowed, false);
  await db.exec('ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;');
  await db.exec('SET ROLE authenticated;');
  try {
    const update = await db.query(
      `UPDATE public.stores SET auto_lock_minutes = 10 WHERE id = $1 RETURNING id;`,
      [ids.store],
    );
    assert.equal(update.rows.length, 0);
  } finally {
    await db.exec('RESET ROLE;');
  }
});
