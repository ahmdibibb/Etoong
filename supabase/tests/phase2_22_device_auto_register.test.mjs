// H2 Fase A: perangkat terhubung otomatis (register_device tanpa kata sandi).
//
// Kontrak ada di docs/H2_DB_PUSH_REVIEW.md dan docs/PLAN_ALUR_PRODUK.md (H2).
// PGlite = PostgreSQL asli (WASM); grant/ACL hanya terlihat saat role diuji.
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const ORG = '60000000-0000-0000-0000-000000000001';
const ORG_NAME = 'Usaha Uji';
const BRANCH_2 = '10000000-0000-0000-0000-000000000002';
const ORG_2 = '60000000-0000-0000-0000-000000000002';
const BRANCH_3 = '10000000-0000-0000-0000-000000000003';
const ORG_3 = '60000000-0000-0000-0000-000000000003';
const BRANCH_4 = '10000000-0000-0000-0000-000000000004';
const ORG_4 = '60000000-0000-0000-0000-000000000004';

const _tokens = new Map();
const hash = (label) => {
  if (!_tokens.has(label)) {
    const hex = [...label]
      .map((char) => char.codePointAt(0).toString(16))
      .join('');
    _tokens.set(label, hex.padEnd(64, '0').slice(0, 64));
  }
  return _tokens.get(label);
};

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

async function actAs(userId, { amrAgeSeconds = null } = {}) {
  const claims = { sub: userId };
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

async function register(name, tokenHash, { user = ids.owner, amr = 10 } = {}) {
  await actAs(user, { amrAgeSeconds: amr });
  const result = await db.query(
    `SELECT public.register_device($1, $2) AS payload;`,
    [name, tokenHash],
  );
  return result.rows[0].payload;
}

async function seedOrganization(storeId, orgId, orgName, minutesAgo) {
  await db.query(
    `INSERT INTO public.organizations (id, name, created_by)
     VALUES ($1, $2, $3)
     ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name;`,
    [orgId, orgName, ids.owner],
  );
  await db.query(
    `UPDATE public.stores
        SET organization_id = $1,
            onboarding_completed_at = now() - ($2 * interval '1 minute')
      WHERE id = $3;`,
    [orgId, minutesAgo, storeId],
  );
}

async function createBranch(storeId, name) {
  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
     VALUES ($1, $2, $3, TRUE, 'ready')
     ON CONFLICT (id) DO NOTHING;`,
    [storeId, name, ids.owner],
  );
}

async function setActiveStore(storeId, userId = ids.owner) {
  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [
    storeId,
    userId,
  ]);
}

async function reset() {
  await db.exec(`
    DELETE FROM public.registered_devices;
    DELETE FROM public.store_activity_log;
    DELETE FROM public.security_rate_limits;
  `);
  await db.query(`DELETE FROM public.registers WHERE store_id <> $1;`, [
    ids.store,
  ]);
  await db.query(`DELETE FROM public.stores WHERE id <> $1;`, [ids.store]);
  await db.query(
    `INSERT INTO public.organizations (id, name, created_by)
     VALUES ($1, $2, $3)
     ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name;`,
    [ORG, ORG_NAME, ids.owner],
  );
  await db.query(
    `UPDATE public.stores
        SET organization_id = $1,
            onboarding_completed_at = now() - interval '10 minutes'
      WHERE id = $2;`,
    [ORG, ids.store],
  );
  await db.query(`UPDATE public.organizations SET name = $1 WHERE id = $2;`, [
    ORG_NAME,
    ORG,
  ]);
  await setActiveStore(ids.store);
  await db.exec(
    `SELECT set_config('request.jwt.claims', '', false),
            set_config('request.jwt.claim.sub', '', false);`,
  );
}

test('a. kata sandi segar dicatat sebagai path password', async () => {
  await reset();
  const payload = await register(null, hash('a'), { amr: 10 });
  assert.deepEqual(payload, {
    device_id: payload.device_id,
    name: `Perangkat 1 · ${ORG_NAME}`,
  });

  const { rows } = await db.query(
    `SELECT detail FROM public.store_activity_log
      WHERE store_id = $1 AND action = 'device.registered';`,
    [ids.store],
  );
  assert.deepEqual(rows.map((row) => row.detail), [
    { name: `Perangkat 1 · ${ORG_NAME}`, path: 'password' },
  ]);
});

test('b. tanpa amr segar: usaha tanpa perangkat dan setup 10 menit lalu', async () => {
  await reset();
  const payload = await register(null, hash('b'), { amr: null });
  assert.equal(payload.name, `Perangkat 1 · ${ORG_NAME}`);

  const { rows } = await db.query(
    `SELECT detail FROM public.store_activity_log
      WHERE store_id = $1 AND action = 'device.registered';`,
    [ids.store],
  );
  assert.deepEqual(rows.map((row) => row.detail), [
    { name: `Perangkat 1 · ${ORG_NAME}`, path: 'first_device' },
  ]);
});

test('c. tanpa amr segar dan setup 31 menit lalu ditolak', async () => {
  await reset();
  await db.query(
    `UPDATE public.stores
        SET onboarding_completed_at = now() - interval '31 minutes'
      WHERE id = $1;`,
    [ids.store],
  );
  const error = await expectError(
    () => register(null, hash('c'), { amr: null }),
    /Masuk ulang dengan kata sandi/,
  );
  assert.equal(error.code, '42501');
});

test('d. perangkat aktif di cabang lain menutup pengecualian (K14)', async () => {
  await reset();
  await register(null, hash('d1'), { amr: 10 });

  await createBranch(BRANCH_2, 'Cabang Dua');
  await seedOrganization(BRANCH_2, ORG, ORG_NAME, 5);
  await setActiveStore(BRANCH_2);

  const error = await expectError(
    () => register(null, hash('d2'), { amr: null }),
    /Masuk ulang dengan kata sandi/,
  );
  assert.equal(error.code, '42501');
});

test('e. semua perangkat dicabut: pengecualian berlaku lagi', async () => {
  await reset();
  await register(null, hash('e1'), { amr: 10 });
  await db.query(
    `UPDATE public.registered_devices
        SET revoked_at = now()
      WHERE store_id = $1;`,
    [ids.store],
  );
  await db.query(
    `UPDATE public.stores
        SET onboarding_completed_at = now() - interval '10 minutes'
      WHERE id = $1;`,
    [ids.store],
  );

  const payload = await register(null, hash('e2'), { amr: null });
  assert.equal(payload.name, `Perangkat 1 · ${ORG_NAME}`);
});

test('f. non-Owner ditolak seperti sebelumnya', async () => {
  await reset();
  const error = await expectError(
    () => register(null, hash('f'), { user: ids.cashier, amr: 10 }),
    /Hanya Pemilik yang boleh mendaftarkan perangkat/,
  );
  assert.equal(error.code, '42501');
});

test('g. penomoran otomatis mengisi nomor kosong terkecil', async () => {
  await reset();
  const names = [];
  names.push((await register(null, hash('g1'))).name);
  names.push((await register(null, hash('g2'))).name);

  await db.query(
    `UPDATE public.registered_devices SET revoked_at = now()
      WHERE token_hash = $1;`,
    [hash('g1')],
  );
  names.push((await register(null, hash('g3'))).name);
  names.push((await register(`Perangkat 3 · ${ORG_NAME}`, hash('g4'))).name);
  names.push((await register(null, hash('g5'))).name);

  assert.deepEqual(names, [
    `Perangkat 1 · ${ORG_NAME}`,
    `Perangkat 2 · ${ORG_NAME}`,
    `Perangkat 1 · ${ORG_NAME}`,
    `Perangkat 3 · ${ORG_NAME}`,
    `Perangkat 4 · ${ORG_NAME}`,
  ]);
});

test('h. nama usaha panjang dan emoji tidak melewati 60 karakter', async () => {
  await reset();
  await seedOrganization(ids.store, ORG_2, 'X'.repeat(80), 10);
  const long = [
    (await register(null, hash('h1'))).name,
    (await register(null, hash('h2'))).name,
  ];
  for (const name of long) {
    assert.ok([...name].length <= 60, name);
  }
  assert.notEqual(long[0], long[1]);

  await seedOrganization(ids.store, ORG_3, '😀'.repeat(60), 10);
  const emoji = (await register(null, hash('h3'))).name;
  assert.ok([...emoji].length <= 60);
  assert.ok(!emoji.includes('\uFFFD'), emoji);
  assert.ok(emoji.startsWith('Perangkat 1 · '), emoji);
});

test('i. dua cabang dengan nama usaha sama masing-masing Perangkat 1', async () => {
  await reset();
  await createBranch(BRANCH_3, 'Cabang Tiga');
  await seedOrganization(BRANCH_3, ORG_4, 'Usaha Kembar', 10);
  await seedOrganization(ids.store, ORG_4, 'Usaha Kembar', 10);

  const first = await register(null, hash('i1'));
  await setActiveStore(BRANCH_3);
  const second = await register(null, hash('i2'));

  assert.equal(first.name, 'Perangkat 1 · Usaha Kembar');
  assert.equal(second.name, 'Perangkat 1 · Usaha Kembar');
});

test('j. log device.registered memuat path dan nama tersimpan', async () => {
  await reset();
  await register('Kasir Depan', hash('j1'), { amr: 10 });
  const { rows } = await db.query(
    `SELECT action, target_type, detail FROM public.store_activity_log
      WHERE store_id = $1 ORDER BY created_at;`,
    [ids.store],
  );
  assert.deepEqual(rows, [
    {
      action: 'device.registered',
      target_type: 'registered_device',
      detail: { name: 'Kasir Depan', path: 'password' },
    },
  ]);
});

test('k. ACL: fungsi privat tertutup, register_device tetap authenticated', async () => {
  await reset();
  const { rows } = await db.query(`
    SELECT
      has_function_privilege(
        'anon', 'public.private_has_fresh_password_amr(integer)', 'EXECUTE'
      ) AS anon_private,
      has_function_privilege(
        'authenticated', 'public.private_has_fresh_password_amr(integer)', 'EXECUTE'
      ) AS auth_private,
      has_function_privilege(
        'authenticated', 'public.register_device(text,text)', 'EXECUTE'
      ) AS auth_register;
  `);
  assert.deepEqual(rows[0], {
    anon_private: false,
    auth_private: false,
    auth_register: true,
  });
});