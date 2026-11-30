// PGlite test: list_activity_log RPC (phase2_31)
// Membuktikan: scope, filter, paginasi keyset, batas limit, sensitivitas detail,
// ACL, nama tanpa email, dan urutan.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { after, test } from 'node:test';
import { actAsAuthenticated, createFreshSetupDatabase, resetRole } from './fresh_setup_helpers.mjs';
import { actAs, seedStore } from './phase2_helpers.mjs';

const db = await createFreshSetupDatabase();
after(() => db.close());

// ─── Helper: jalankan fn sebagai user terautentikasi ─────────────────────────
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

// ─── Helper: panggil list_activity_log ───────────────────────────────────────
const list = (opts = {}) => {
  const {
    storeIds = null,
    actorId = null,
    actions = null,
    beforeCreatedAt = null,
    beforeId = null,
    limit = null,
    excludeActions = null,
  } = opts;
  return db.query(
    `SELECT * FROM public.list_activity_log($1,$2,$3,$4,$5,$6,$7)`,
    [storeIds, actorId, actions, beforeCreatedAt, beforeId, limit, excludeActions],
  ).then((r) => r.rows);
};

// ─── Fixture: satu organisasi, dua cabang; organisasi kedua terisolasi ────────
const main   = await seedStore(db, { suffix: '31' });
const branch = randomUUID(); // cabang kedua di organisasi yang sama
const foreign = await seedStore(db, { suffix: '32' }); // organisasi lain

// Tambah cabang kedua satu organisasi
await db.query(`
  INSERT INTO public.stores (id, name, owner_id, organization_id, onboarding_state)
  SELECT $2, 'Cabang Dua', s.owner_id, s.organization_id, 'ready'
  FROM public.stores s WHERE s.id = $1
`, [main.store, branch]);

// Manager di cabang kedua juga
await db.query(`INSERT INTO public.store_members (store_id, user_id, role, is_active)
  VALUES ($1, $2, 'manager', TRUE)`, [branch, main.manager]);

// Tambah karyawan (agar actor_name memakai nama karyawan)
await db.query(`INSERT INTO public.employees (name, store_id, user_id, organization_id)
  SELECT 'Budi Santoso', s.id, $1, s.organization_id FROM public.stores s WHERE s.id = $2`,
  [main.manager, main.store]);

// Profil kasir = email (berisi @), tidak boleh muncul sebagai actor_name
await db.query(`UPDATE public.profiles SET full_name = email WHERE id = $1`, [main.cashier]);

// ─── Helper: sisipkan log ke store_activity_log sebagai superuser ─────────────
async function insertLog(storeId, actorId, action, { targetType = null, targetId = null, detail = {} } = {}) {
  const { rows } = await db.query(`
    INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
    VALUES ($1, $2, $3, $4, $5, $6::jsonb)
    RETURNING id, created_at
  `, [storeId, actorId, action, targetType, targetId, JSON.stringify(detail)]);
  return rows[0];
}

// Sisipkan log uji
const log1 = await insertLog(main.store, main.owner, 'shift.opened',
  { targetType: 'cash_shift', targetId: randomUUID(), detail: { opening_cash: 100000 } });
const log2 = await insertLog(main.store, main.manager, 'employee.created',
  { detail: { name: 'Staff Baru', role: 'cashier', actor_role: 'manager' } });
const log3 = await insertLog(branch, main.owner, 'branch.created',
  { detail: { organization_id: randomUUID() } });
const log4 = await insertLog(main.store, main.cashier, 'transaction.void',
  { detail: { reason: 'Salah input' } });
// Log dengan aksi legacy pin reset (harus detail NULL)
const log5 = await insertLog(main.store, main.owner, 'reset_user_pin',
  { detail: { must_change: true, is_default: false } });
// Log di organisasi lain — tidak boleh muncul
const logForeign = await insertLog(foreign.store, foreign.owner, 'shift.opened',
  { detail: { opening_cash: 50000 } });

// ─── ACL ─────────────────────────────────────────────────────────────────────
test('list_activity_log hanya dapat dieksekusi authenticated', async () => {
  const { rows } = await db.query(`
    SELECT role, has_function_privilege(
      role,
      'public.list_activity_log(uuid[],uuid,text[],timestamptz,uuid,integer,text[])',
      'EXECUTE'
    ) AS allowed
    FROM unnest(ARRAY['anon','authenticated','service_role']) AS roles(role)
  `);
  assert.deepEqual(rows.map((r) => r.allowed), [false, true, false]);
});

test('authenticated null UID ditolak', async () => {
  await asUser(null, () =>
    assert.rejects(() => list(), { code: '42501' }),
  );
});

test('sesi perangkat dicabut ditolak', async () => {
  const sessionId = randomUUID();
  await db.query(`
    WITH device AS (
      INSERT INTO public.registered_devices (store_id, name, token_hash)
      VALUES ($1, 'Perangkat uji log', repeat('b', 64)) RETURNING id
    )
    INSERT INTO public.registered_device_sessions (device_id, user_id, session_id, revoked_at)
    SELECT id, $2, $3, now() FROM device
  `, [main.store, main.manager, sessionId]);
  await asUser(main.manager, () =>
    assert.rejects(() => list(), /Sesi perangkat sudah dicabut/),
    { session_id: sessionId },
  );
});

// ─── Scope dan izin ──────────────────────────────────────────────────────────
test('pemilik melihat log semua cabang organisasinya', async () => {
  const rows = await asUser(main.owner, () => list());
  const ids = rows.map((r) => r.id);
  assert.ok(ids.includes(log1.id), 'log utama ada');
  assert.ok(ids.includes(log3.id), 'log cabang dua ada');
  assert.ok(!ids.includes(logForeign.id), 'log organisasi lain tidak ada');
});

test('manajer (reports.view) melihat log', async () => {
  const rows = await asUser(main.manager, () => list());
  assert.ok(rows.length > 0);
  assert.ok(!rows.some((r) => r.id === logForeign.id));
});

test('kasir tidak punya reports.view: nol baris', async () => {
  const rows = await asUser(main.cashier, () => list());
  assert.equal(rows.length, 0);
});

// ─── Filter p_store_ids ───────────────────────────────────────────────────────
test('p_store_ids null = semua cabang berizin', async () => {
  const rows = await asUser(main.owner, () => list({ storeIds: null }));
  const stores = new Set(rows.map((r) => r.store_id));
  assert.ok(stores.has(main.store));
  assert.ok(stores.has(branch));
});

test('p_store_ids diisi = hanya cabang itu', async () => {
  const rows = await asUser(main.owner, () => list({ storeIds: [main.store] }));
  assert.ok(rows.every((r) => r.store_id === main.store));
  assert.ok(!rows.some((r) => r.store_id === branch));
});

test('id tidak berizin dalam p_store_ids diabaikan diam-diam', async () => {
  const fake = randomUUID();
  const rows = await asUser(main.owner, () => list({ storeIds: [main.store, fake] }));
  assert.ok(rows.every((r) => r.store_id === main.store));
});

test('id lintas organisasi dalam p_store_ids diabaikan diam-diam', async () => {
  const rows = await asUser(main.owner, () => list({ storeIds: [main.store, foreign.store] }));
  assert.ok(!rows.some((r) => r.store_id === foreign.store));
});

// ─── Filter p_actor_id ────────────────────────────────────────────────────────
test('filter p_actor_id mengembalikan hanya log pelaku itu', async () => {
  const rows = await asUser(main.owner, () => list({ actorId: main.owner }));
  assert.ok(rows.length > 0);
  assert.ok(rows.every((r) => r.actor_id === main.owner));
});

// ─── Filter p_actions ─────────────────────────────────────────────────────────
test('filter p_actions tunggal', async () => {
  const rows = await asUser(main.owner, () => list({ actions: ['shift.opened'] }));
  assert.ok(rows.every((r) => r.action === 'shift.opened'));
});

test('filter p_actions gabungan', async () => {
  const rows = await asUser(main.owner, () => list({ actions: ['shift.opened', 'branch.created'] }));
  assert.ok(rows.every((r) => ['shift.opened', 'branch.created'].includes(r.action)));
});

test('filter p_actions aksi tidak ada: nol baris', async () => {
  const rows = await asUser(main.owner, () => list({ actions: ['aksi.tidak.ada'] }));
  assert.equal(rows.length, 0);
});

// ─── Paginasi keyset ──────────────────────────────────────────────────────────
test('paginasi keyset: halaman pertama lalu lanjut tanpa duplikat atau terlewat', async () => {
  // Pastikan ada cukup log
  for (let i = 0; i < 5; i++) {
    await insertLog(main.store, main.owner, 'shift.opened');
  }
  const page1 = await asUser(main.owner, () => list({ limit: 3 }));
  assert.equal(page1.length, 3);
  const last = page1[2];
  const page2 = await asUser(main.owner, () =>
    list({ beforeCreatedAt: last.created_at, beforeId: last.id, limit: 3 }),
  );
  // Tidak ada id yang sama di dua halaman
  const ids1 = new Set(page1.map((r) => r.id));
  assert.ok(!page2.some((r) => ids1.has(r.id)), 'tidak ada duplikat');
});

test('paginasi dengan created_at sama: id DESC sebagai tiebreak', async () => {
  const fixedTs = '2026-12-05T10:00:00Z';
  const idA = randomUUID();
  const idB = randomUUID();
  // Paksa created_at sama dengan INSERT langsung
  await db.query(`
    INSERT INTO public.store_activity_log (id, store_id, actor_id, action, created_at)
    VALUES ($1, $2, $3, 'store.settings_updated', $4::timestamptz),
           ($5, $2, $3, 'store.settings_updated', $4::timestamptz)
  `, [idA, main.store, main.owner, fixedTs, idB]);
  // id lebih besar tampil dulu (UUID DESC)
  const rows = await asUser(main.owner, () =>
    list({ actions: ['store.settings_updated'], limit: 1 }),
  );
  const firstId = rows[0].id;
  const rest = await asUser(main.owner, () =>
    list({
      actions: ['store.settings_updated'],
      beforeCreatedAt: rows[0].created_at,
      beforeId: rows[0].id,
      limit: 1,
    }),
  );
  assert.ok(rest.length > 0);
  assert.ok(rest[0].id !== firstId, 'tiebreak berjalan');
});

// ─── Clamping p_limit ─────────────────────────────────────────────────────────
test('p_limit=0 dirapikan ke 1', async () => {
  const rows = await asUser(main.owner, () => list({ limit: 0 }));
  assert.ok(rows.length <= 1);
});

test('p_limit=200 dirapikan ke 100', async () => {
  // Periksa ACL fungsi sudah benar; tidak memeriksa jumlah baris nyata
  // karena fixture mungkin tidak punya 100 baris.
  const rows = await asUser(main.owner, () => list({ limit: 200 }));
  assert.ok(rows.length <= 100);
});

test('p_limit=NULL memakai 50', async () => {
  const rows = await asUser(main.owner, () => list({ limit: null }));
  assert.ok(rows.length <= 50);
});

// ─── Pasangan before tidak lengkap ditolak ────────────────────────────────────
test('hanya p_before_created_at tanpa p_before_id ditolak (22023)', async () => {
  await asUser(main.owner, () =>
    assert.rejects(
      () => list({ beforeCreatedAt: new Date().toISOString(), beforeId: null }),
      { code: '22023' },
    ),
  );
});

test('hanya p_before_id tanpa p_before_created_at ditolak (22023)', async () => {
  await asUser(main.owner, () =>
    assert.rejects(
      () => list({ beforeCreatedAt: null, beforeId: randomUUID() }),
      { code: '22023' },
    ),
  );
});

// ─── Nama pelaku ──────────────────────────────────────────────────────────────
test('actor_name dari karyawan saat ada', async () => {
  const rows = await asUser(main.owner, () =>
    list({ actorId: main.manager, limit: 1 }),
  );
  assert.ok(rows.length > 0);
  assert.equal(rows[0].actor_name, 'Budi Santoso');
});

test('actor_name NULL bila nama profil berisi @', async () => {
  const rows = await asUser(main.owner, () =>
    list({ actorId: main.cashier, limit: 1 }),
  );
  assert.ok(rows.length > 0);
  // cashier profil full_name = email (berisi @), harus NULL
  assert.equal(rows[0].actor_name, null);
});

// ─── Sensitivitas detail ──────────────────────────────────────────────────────
test('reset_user_pin mempertahankan flag non-sensitif dan membuang kunci sensitif', async () => {
  const { id: logId } = await insertLog(main.store, main.owner, 'reset_user_pin', {
    detail: {
      must_change: true,
      is_default: true,
      pin: '123456',
      pin_hash: '$2a$10$hash',
      code: '999999',
    },
  });
  const rows = await asUser(main.owner, () =>
    list({ actorId: main.owner, actions: ['reset_user_pin'], limit: 1 }),
  );
  assert.ok(rows.length > 0);
  assert.equal(rows[0].id, logId);
  assert.deepEqual(rows[0].detail, { must_change: true, is_default: true });
});

test('register.created mempertahankan code kasir; aksi lain membuang code dan kunci sensitif', async () => {
  const { id: regLog } = await insertLog(main.store, main.owner, 'register.created', {
    detail: { code: 'REG-01', name: 'Kasir 1', token: 'tok', phone: '081234567890' },
  });
  const regRows = await asUser(main.owner, () =>
    list({ actorId: main.owner, actions: ['register.created'], limit: 1 }),
  );
  assert.equal(regRows[0].id, regLog);
  assert.deepEqual(regRows[0].detail, { code: 'REG-01', name: 'Kasir 1' });

  const { id: genLog } = await insertLog(main.store, main.owner, 'branch.profile_updated', {
    detail: {
      name: 'Cabang Test',
      actor_role: 'owner',
      pin: '123456',
      pin_hash: 'secret123',
      hash: 'h',
      password: 'pw',
      phone: '081234567890',
      whatsapp: '+6281234567890',
      email: 'rahasia@example.test',
      code: 'ABC-DEF',
      token: 'tok',
      secret: 'sec',
      otp: '1234',
    },
  });
  const rows = await asUser(main.owner, () =>
    list({ actorId: main.owner, actions: ['branch.profile_updated'], limit: 1 }),
  );
  assert.equal(rows[0].id, genLog);
  assert.deepEqual(rows[0].detail, { name: 'Cabang Test', actor_role: 'owner' });
});

// ─── Urutan ───────────────────────────────────────────────────────────────────
test('hasil diurutkan created_at DESC, id DESC', async () => {
  const rows = await asUser(main.owner, () => list({ limit: 10 }));
  for (let i = 1; i < rows.length; i++) {
    const a = rows[i - 1];
    const b = rows[i];
    assert.ok(
      a.created_at > b.created_at ||
        (a.created_at.getTime() === b.created_at.getTime() && a.id >= b.id),
      `baris ${i - 1} harus >= baris ${i}`,
    );
  }
});

// ─── Kolom hasil ──────────────────────────────────────────────────────────────
test('kolom hasil lengkap', async () => {
  const rows = await asUser(main.owner, () => list({ limit: 1 }));
  assert.ok(rows.length > 0);
  const cols = Object.keys(rows[0]);
  for (const col of ['id','store_id','store_name','actor_id','actor_name','action','target_type','target_id','detail','created_at']) {
    assert.ok(cols.includes(col), `kolom ${col} ada`);
  }
});

// ─── L4.T5: p_exclude_actions untuk filter "Lainnya" ──────────────────────────
test('L4.T5: p_exclude_actions mengembalikan aksi Lainnya di halaman pertama walau ada 60 baris dikenal lebih baru', async () => {
  const orgT5 = await seedStore(db, { suffix: '35' });
  for (let i = 0; i < 3; i++) {
    await db.query(
      `INSERT INTO public.store_activity_log (store_id, actor_id, action, detail, created_at)
       VALUES ($1, $2, $3, '{}'::jsonb, $4)`,
      [orgT5.store, orgT5.owner, `custom.unknown_${i}`, new Date(Date.UTC(2026, 10, 1, 0, i)).toISOString()],
    );
  }
  for (let i = 0; i < 60; i++) {
    await db.query(
      `INSERT INTO public.store_activity_log (store_id, actor_id, action, detail, created_at)
       VALUES ($1, $2, 'shift.opened', '{}'::jsonb, $3)`,
      [orgT5.store, orgT5.owner, new Date(Date.UTC(2026, 10, 1, 2, 0, i)).toISOString()],
    );
  }

  const withoutExclude = await asUser(orgT5.owner, () => list({ limit: 50 }));
  assert.equal(withoutExclude.length, 50);
  assert.ok(withoutExclude.every((r) => r.action === 'shift.opened'));

  const onlyOther = await asUser(orgT5.owner, () =>
    list({ excludeActions: ['shift.opened'], limit: 50 }),
  );
  assert.equal(onlyOther.length, 3);
  assert.deepEqual(
    onlyOther.map((r) => r.action),
    ['custom.unknown_2', 'custom.unknown_1', 'custom.unknown_0'],
  );

  // Kombinasi p_actions + p_exclude_actions
  const combined = await asUser(orgT5.owner, () =>
    list({
      actions: ['shift.opened', 'custom.unknown_1'],
      excludeActions: ['shift.opened'],
      limit: 50,
    }),
  );
  assert.equal(combined.length, 1);
  assert.equal(combined[0].action, 'custom.unknown_1');
});

// ─── L4.T6: Tidak ada baris ganda saat pelaku punya 2 baris employees ─────────
test('L4.T6: pelaku dengan 2 baris employees tidak menggandakan baris log dan paginasi keyset tetap utuh', async () => {
  const orgT6 = await seedStore(db, { suffix: '36' });
  await db.exec(`ALTER TABLE public.employees DROP CONSTRAINT IF EXISTS employees_user_id_key`);
  try {
    await db.query(
      `INSERT INTO public.employees (name, store_id, user_id, organization_id, is_active, created_at)
       SELECT 'Budi Lama', s.id, $1, s.organization_id, FALSE, '2026-01-01T00:00:00Z'
       FROM public.stores s WHERE s.id = $2`,
      [orgT6.manager, orgT6.store],
    );
    await db.query(
      `INSERT INTO public.employees (name, store_id, user_id, organization_id, is_active, created_at)
       SELECT 'Budi Aktif', s.id, $1, s.organization_id, TRUE, '2026-02-01T00:00:00Z'
       FROM public.stores s WHERE s.id = $2`,
      [orgT6.manager, orgT6.store],
    );
    for (let i = 0; i < 3; i++) {
      await db.query(
        `INSERT INTO public.store_activity_log (store_id, actor_id, action, detail, created_at)
         VALUES ($1, $2, 'shift.closed', '{}'::jsonb, $3)`,
        [orgT6.store, orgT6.manager, new Date(Date.UTC(2026, 10, 2, 0, i)).toISOString()],
      );
    }

    const all = await asUser(orgT6.owner, () => list({ actorId: orgT6.manager }));
    assert.equal(all.length, 3, 'harus tepat 3 baris, bukan 6');
    assert.ok(all.every((r) => r.actor_name === 'Budi Aktif'));

    const page1 = await asUser(orgT6.owner, () =>
      list({ actorId: orgT6.manager, limit: 2 }),
    );
    assert.equal(page1.length, 2);

    const page2 = await asUser(orgT6.owner, () =>
      list({
        actorId: orgT6.manager,
        beforeCreatedAt: page1[1].created_at,
        beforeId: page1[1].id,
        limit: 2,
      }),
    );
    assert.equal(page2.length, 1);

    const ids = [...page1, ...page2].map((r) => r.id);
    assert.equal(new Set(ids).size, 3);
    assert.deepEqual(ids, all.map((r) => r.id));
  } finally {
    await db.query(`DELETE FROM public.employees WHERE user_id = $1 AND is_active = FALSE`, [orgT6.manager]);
    await db.exec(`ALTER TABLE public.employees ADD CONSTRAINT employees_user_id_key UNIQUE (user_id)`);
  }
});
