import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { after, test } from 'node:test';
import { createPhase2Database, seedStore } from './phase2_helpers.mjs';

const migration = '20261201000000_phase2_27_device_pairing_codes.sql';
const { db } = await createPhase2Database({ usePgcrypto: true });
after(() => db.close());

const sha = (value) => createHash('sha256').update(value).digest('hex');
const token = () => sha(randomUUID());
const codeHash = (pair) => sha(pair.code.replace('-', ''));

async function fixture(suffix, database = db) {
  const ids = await seedStore(database, { suffix });
  await database.query(`UPDATE public.stores SET onboarding_completed_at = now() WHERE id = $1`, [ids.store]);
  const { rows: [{ name }] } = await database.query(`
    SELECT COALESCE(o.name, s.name) AS name FROM public.stores s
    LEFT JOIN public.organizations o ON o.id = s.organization_id WHERE s.id = $1`, [ids.store]);
  return { ...ids, name };
}

async function asRole(role, actor, amrAge, run, database = db) {
  const claims = { sub: actor };
  if (amrAge !== null) claims.amr = [{ method: 'password', timestamp: Date.now() / 1000 - amrAge }];
  await database.query(`SELECT set_config('request.jwt.claim.sub', $1, false),
    set_config('request.jwt.claims', $2, false)`, [actor ?? '', JSON.stringify(claims)]);
  await database.exec(`SET ROLE ${role}`);
  try {
    return await run();
  } finally {
    await database.exec('RESET ROLE');
  }
}

async function rpc(database, name, args) {
  const params = args.map((_, i) => `$${i + 1}`).join(', ');
  const { rows: [{ result }] } = await database.query(`SELECT public.${name}(${params}) AS result`, args);
  return result;
}

const create = (ids, actor = ids.owner, amrAge = 10) =>
  asRole('authenticated', actor, amrAge, () => rpc(db, 'create_pairing_code', [ids.store]));
const list = (ids, actor = ids.owner) =>
  asRole('authenticated', actor, null, async () => (
    await db.query('SELECT * FROM public.list_pairing_codes($1)', [ids.store])
  ).rows);
const revoke = (id, actor) =>
  asRole('authenticated', actor, null, () => rpc(db, 'revoke_pairing_code', [id]));
const redeem = (hash, deviceTokenHash = token()) =>
  asRole('service_role', null, null, () => rpc(db, 'private_redeem_pairing_code', [hash, deviceTokenHash]));

const expire = (id) => db.query(`UPDATE public.device_pairing_codes
  SET created_at = now() - interval '49 hours', expires_at = now() - interval '1 hour'
  WHERE id = $1`, [id]);
const rejected = { ok: false };

test('Pemilik mendapat kode ABC-DEF sekali; tabel dan audit tidak menyimpan kode mentah', async () => {
  const ids = await fixture('81');
  const pair = await create(ids);
  assert.deepEqual(Object.keys(pair).sort(), ['code', 'expires_at', 'id', 'store_id']);
  assert.equal(pair.store_id, ids.store);
  assert.match(pair.code, /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{3}-[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{3}$/);
  const { rows: [stored] } = await db.query(`SELECT to_jsonb(pc) AS row,
    extract(epoch FROM expires_at - created_at)::int AS seconds
    FROM public.device_pairing_codes pc WHERE id = $1`, [pair.id]);
  assert.equal(stored.seconds, 48 * 3600);
  assert.equal(stored.row.code_hash, codeHash(pair));
  assert.equal(stored.row.created_by, ids.owner);
  assert.equal(stored.row.code, undefined);
  const { rows } = await db.query(
    `SELECT action, detail FROM public.store_activity_log WHERE target_id = $1`, [pair.id],
  );
  assert.deepEqual(rows, [{ action: 'pairing_code.created', detail: {} }]);
});

test('pembuatan butuh kata sandi segar, Pemilik cabang itu, dan cabang aktif', async () => {
  const ids = await fixture('82');
  const other = await fixture('83');
  for (const age of [null, 302]) {
    await assert.rejects(() => create(ids, ids.owner, age), {
      code: '42501', message: 'Masuk ulang dengan kata sandi',
    });
  }
  for (const actor of [ids.manager, ids.cashier, other.owner]) {
    await assert.rejects(() => create(ids, actor), { code: '42501' });
  }
  await db.query('UPDATE public.stores SET is_active = false WHERE id = $1', [ids.store]);
  await assert.rejects(() => create(ids), { code: '42501' });
});

test('batas lima kode aktif per cabang; dicabut, dipakai, dan kedaluwarsa membebaskan kuota', async () => {
  const ids = await fixture('84');
  const other = await fixture('85');
  const active = [];
  for (let i = 0; i < 5; i++) active.push(await create(ids));
  await assert.rejects(() => create(ids), { code: '23514', message: 'Maksimal 5 kode pasang aktif' });
  await create(other);
  await revoke(active[0].id, ids.owner);
  await expire(active[1].id);
  assert.equal((await redeem(codeHash(active[2]))).ok, true);
  for (let i = 0; i < 3; i++) await create(ids);
  assert.equal((await list(ids)).length, 5);
  await assert.rejects(() => create(ids), { code: '23514' });
});

test('pembuatan berbagi bucket admin per cabang dengan register_device', async () => {
  const ids = await fixture('86');
  const other = await fixture('87');
  await db.query(`INSERT INTO public.security_rate_limits (kind, key, window_seconds, window_start, count)
    VALUES ('admin', $1, 3600, date_trunc('hour', now()), 9)`, [ids.store]);
  await create(ids);
  await assert.rejects(() => create(ids), { code: '53400', message: 'Terlalu banyak aksi perangkat' });
  await assert.rejects(() => asRole('authenticated', ids.owner, 10,
    () => rpc(db, 'register_device', [null, token()])), { code: '53400' });
  await create(other);
});

test('daftar tanpa rahasia; pencabutan tanpa kata sandi hanya mencatat perubahan', async () => {
  const ids = await fixture('88');
  const other = await fixture('89');
  const first = await create(ids);
  const second = await create(ids);
  await db.query(`UPDATE public.device_pairing_codes
    SET expires_at = now() + interval '1 hour' WHERE id = $1`, [second.id]);
  const rows = await list(ids);
  assert.deepEqual(rows.map((row) => row.id), [second.id, first.id]);
  assert.deepEqual(Object.keys(rows[0]).sort(), ['created_at', 'expires_at', 'id']);
  for (const actor of [ids.manager, ids.cashier, other.owner]) {
    await assert.rejects(() => list(ids, actor), { code: '42501' });
    await assert.rejects(() => revoke(first.id, actor), { code: '42501' });
  }
  await revoke(first.id, ids.owner);
  await revoke(first.id, ids.owner);
  await expire(second.id);
  await revoke(second.id, ids.owner);
  assert.deepEqual(await list(ids), []);
  const { rows: audit } = await db.query(`SELECT target_id, actor_id, detail
    FROM public.store_activity_log WHERE action = 'pairing_code.revoked' AND store_id = $1`, [ids.store]);
  assert.deepEqual(audit, [{ target_id: first.id, actor_id: ids.owner, detail: {} }]);
});

test('penukaran membuat perangkat dan audit di cabang kode; percobaan kedua ditolak', async () => {
  const ids = await fixture('90');
  await asRole('authenticated', ids.owner, 10, () => rpc(db, 'register_device', [null, token()]));
  const pair = await create(ids);
  const deviceTokenHash = token();
  const result = await redeem(codeHash(pair), deviceTokenHash);
  assert.deepEqual(result, {
    ok: true, device_id: result.device_id, name: `Perangkat 2 · ${ids.name}`, store_id: ids.store,
  });
  assert.deepEqual(await redeem(codeHash(pair)), rejected);
  await revoke(pair.id, ids.owner);
  const { rows: [stored] } = await db.query(`SELECT d.created_by, d.token_hash, c.consumed_at,
    c.revoked_at, c.consumed_device_id FROM public.device_pairing_codes c
    JOIN public.registered_devices d ON d.id = c.consumed_device_id WHERE c.id = $1`, [pair.id]);
  assert.ok(stored.consumed_at);
  assert.equal(stored.revoked_at, null);
  assert.equal(stored.consumed_device_id, result.device_id);
  assert.equal(stored.token_hash, deviceTokenHash);
  assert.equal(stored.created_by, ids.owner);
  const { rows: audit } = await db.query(`SELECT action, detail FROM public.store_activity_log
    WHERE store_id = $1 AND target_id IN ($2,$3) ORDER BY action`, [ids.store, pair.id, result.device_id]);
  assert.deepEqual(audit, [
    { action: 'device.registered', detail: { name: result.name, path: 'pairing_code' } },
    { action: 'pairing_code.consumed', detail: { code_id: pair.id, device_id: result.device_id } },
    { action: 'pairing_code.created', detail: {} },
  ]);
});

test('kode salah, dicabut, kedaluwarsa, cabang mati, dan pembuat bukan Pemilik ditolak seragam', async () => {
  const ids = await fixture('91');
  const revoked = await create(ids);
  const expired = await create(ids);
  const inactive = await create(ids);
  const formerOwner = await create(ids);
  await revoke(revoked.id, ids.owner);
  await expire(expired.id);
  for (const hash of [token(), codeHash(revoked), codeHash(expired)]) {
    assert.deepEqual(await redeem(hash), rejected);
  }
  await db.query('UPDATE public.stores SET is_active = false WHERE id = $1', [ids.store]);
  assert.deepEqual(await redeem(codeHash(inactive)), rejected);
  await db.query('UPDATE public.stores SET is_active = true, owner_id = $2 WHERE id = $1', [ids.store, ids.manager]);
  await db.query(`UPDATE public.organization_members SET is_active = false
    WHERE user_id = $1`, [ids.owner]);
  await db.query(`UPDATE public.store_members SET is_active = false
    WHERE store_id = $1 AND user_id = $2`, [ids.store, ids.owner]);
  assert.deepEqual(await redeem(codeHash(formerOwner)), rejected);
  assert.equal((await db.query('SELECT id FROM public.registered_devices WHERE store_id = $1', [ids.store])).rows.length, 0);
});

test('token duplikat atau cacat ditolak seragam dan kode masih bisa ditukar', async () => {
  const ids = await fixture('92');
  const duplicate = token();
  await asRole('authenticated', ids.owner, 10, () => rpc(db, 'register_device', [null, duplicate]));
  const pair = await create(ids);
  assert.deepEqual(await redeem(codeHash(pair), duplicate), rejected);
  assert.deepEqual(await redeem(codeHash(pair), 'salah'), rejected);
  assert.equal((await redeem(codeHash(pair))).ok, true);
});

test('RLS, ACL RPC dan CHECK kind membatasi akses sesuai peran', async () => {
  const { rows: [acl] } = await db.query(`SELECT c.relrowsecurity AS rls,
    has_table_privilege('anon', c.oid, 'SELECT') AS anon,
    has_table_privilege('authenticated', c.oid, 'SELECT') AS authenticated
    FROM pg_class c WHERE c.oid = 'public.device_pairing_codes'::regclass`);
  assert.deepEqual(acl, { rls: true, anon: false, authenticated: false });
  for (const role of ['anon', 'authenticated']) {
    await asRole(role, null, null, () => assert.rejects(
      () => rpc(db, 'private_redeem_pairing_code', [token(), token()]), { code: '42501' },
    ));
  }
  for (const role of ['anon', 'authenticated', 'service_role']) {
    await asRole(role, null, null, () => assert.rejects(
      () => rpc(db, 'private_insert_registered_device', [null, null, token(), null, 'pairing_code']),
      { code: '42501' },
    ));
  }
  for (const [kind, limit] of [['pair_ip', 5], ['pair_global', 100]]) {
    const hit = () => asRole('service_role', null, null,
      () => rpc(db, 'private_rate_limit_hit', [kind, 'test', 900, limit]));
    assert.equal((await hit()).allowed, true);
  }
  await asRole('service_role', null, null, () => assert.rejects(
    () => rpc(db, 'private_rate_limit_hit', ['asing', 'test', 900, 1]),
    { code: '23514', constraint: 'security_rate_limits_kind_check' },
  ));
});

test('register_device mempertahankan hasil, audit, dan ACL untuk password dan first_device', async () => {
  const { db: before } = await createPhase2Database({ skipFiles: [migration] });
  try {
    async function capture(database, suffix, age, name) {
      const ids = await fixture(suffix, database);
      const payload = await asRole('authenticated', ids.owner, age,
        () => rpc(database, 'register_device', [name, token()]), database);
      const { rows: [audit] } = await database.query(`SELECT target_id, detail FROM public.store_activity_log
        WHERE store_id = $1 AND action = 'device.registered'`, [ids.store]);
      assert.equal(payload.device_id, audit.target_id);
      const { rows: [acl] } = await database.query(`SELECT proacl::text AS acl FROM pg_proc
        WHERE oid = 'public.register_device(text,text)'::regprocedure`);
      return { ...payload, device_id: '<id>', audit: audit.detail, acl };
    }
    for (const [suffix, age, name] of [['93', 10, '  Tablet  '], ['94', null, null]]) {
      assert.deepEqual(await capture(db, suffix, age, name), await capture(before, suffix, age, name));
    }
  } finally {
    await before.close();
  }
});
