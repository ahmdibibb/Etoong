import { execFileSync } from 'node:child_process';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { requiredAfterStoreTables, storeChildDeleteOrder } from './hosted_h1_cleanup_order.mjs';

const project = 'yxqfxlcduvbfbfyrpvbg';
const base = `https://${project}.supabase.co`;
const repo = fileURLToPath(new URL('../../', import.meta.url));
const [mode = 'run', suppliedPath] = process.argv.slice(2);
if (process.env.APPROVE_SMOKE_TULIS !== '1' ||
    !['run', 'cleanup'].includes(mode) || (mode === 'cleanup' && !suppliedPath)) {
  console.error('Butuh persetujuan PO dan APPROVE_SMOKE_TULIS=1. Mode: run <manifest> | cleanup <manifest>.');
  process.exit(2);
}

class SmokeFailure extends Error {}
function requireThat(condition, message) {
  if (!condition) throw new SmokeFailure(message);
}

const anon = process.env.H2_ANON_KEY ?? process.env.SUPABASE_ANON_KEY;
const service = process.env.H2_SERVICE_ROLE_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY;
const slots = ['password', 'baru', 'lama'];
const tracked = [
  'registered_devices', 'registered_device_sessions', 'store_activity_log',
  'stores', 'organizations', 'registers', 'user_pins', 'profiles', 'auth.users',
];
const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const runId = `qa_h2_${Date.now().toString(36)}_${randomUUID().slice(0, 8)}`;
const file = resolve(suppliedPath ?? join(tmpdir(), `${runId}.json`));
let manifest;
let step = 'validasi lingkungan dan manifest';

function save() {
  const temp = `${file}.tmp`;
  writeFileSync(temp, JSON.stringify(manifest, null, 2), { mode: 0o600, flag: 'wx' });
  renameSync(temp, file);
}

function sqlRows(sql) {
  try {
    const output = execFileSync('supabase', [
      'db', 'query', `--remote=${project}`, '--read-only', '--output-format', 'json', sql,
    ], { cwd: repo, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 60_000 });
    return JSON.parse(output).rows;
  } catch {
    throw new SmokeFailure('Kueri CLI baca saja gagal.');
  }
}

function snapshot() {
  const [row] = sqlRows(`SELECT ${tracked.map((name) => {
    const relation = name === 'auth.users' ? name : `public.${name}`;
    return `(SELECT count(*)::int FROM ${relation}) AS "${name}"`;
  }).join(', ')};`);
  requireThat(tracked.every((name) => Number.isSafeInteger(row?.[name]) && row[name] >= 0),
    'Row count tidak lengkap.');
  return row;
}

const sha256 = (value) => createHash('sha256').update(value).digest('hex');
const ipRowId = ({ key, window_seconds, window_start }) => `${key}|${window_seconds}|${window_start}`;

async function ipRows() {
  return (await lookup('security_rate_limits', { kind: 'eq.ip' },
    'key,window_seconds,window_start')).map(ipRowId);
}

async function request(path, { method = 'GET', key = anon, jwt, body } = {}) {
  const response = await fetch(`${base}${path}`, {
    method,
    headers: {
      apikey: key,
      ...(jwt ? { Authorization: `Bearer ${jwt}` } : {}),
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      Prefer: 'return=representation',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  return { ok: response.ok, status: response.status, data: await response.json().catch(() => null) };
}

function ok(result, label) {
  const code = result.data?.code;
  const detail = typeof code === 'string' && /^[0-9A-Z]{5}$/.test(code) ? `, ${code}` : '';
  requireThat(result.ok, `${label}: HTTP ${result.status}${detail}`);
  return result.data;
}

const admin = (path, options = {}) => request(path, { ...options, key: service, jwt: service });
const post = (path, body, jwt) => request(path, { method: 'POST', body, jwt });
const rpc = (jwt, name, body) => post(`/rest/v1/rpc/${name}`, body, jwt);
const edge = (name, body, jwt) => post(`/functions/v1/${name}`, body, jwt);
const eq = (value) => `eq.${value}`;
const table = (name, filters) => `/rest/v1/${name}?${new URLSearchParams(filters)}`;
const nameFor = (slot) => `${manifest.runId}_${slot}`;
const emailFor = (slot) => `${nameFor(slot)}@example.com`;

async function lookup(name, filters, select = 'id') {
  const rows = ok(await admin(table(name, { ...filters, select })), `baca ${name}`);
  requireThat(Array.isArray(rows), `Baris ${name} tidak tersedia.`);
  return rows;
}

async function remove(name, filters) {
  ok(await admin(table(name, filters), { method: 'DELETE' }), `hapus ${name}`);
}

async function deleteAuthUser(id) {
  const result = await admin(`/auth/v1/admin/users/${id}`, { method: 'DELETE' });
  requireThat(result.ok || result.status === 404, `hapus akun Auth: HTTP ${result.status}`);
}

function claims(token) {
  requireThat(typeof token === 'string' && token.split('.').length === 3, 'JWT sesi tidak tersedia.');
  return JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString('utf8'));
}

function verifyHelperAcl() {
  const [row] = sqlRows(`
    SELECT has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
           has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
           EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                   WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE') AS public
    FROM pg_proc p WHERE p.oid = to_regprocedure('public.private_has_fresh_password_amr(integer)');`);
  requireThat(row?.anon === false && row.authenticated === false && row.public === false,
    'Helper AMR hilang atau masih dapat dieksekusi anon, authenticated, atau PUBLIC.');
}

async function createOwner(slot, minutesAgo = 0) {
  const fixture = { slot, id: null, devices: [] };
  manifest.fixtures.push(fixture);
  save();
  const email = emailFor(slot);
  const password = `Qa!${randomUUID()}`;
  const created = ok(await admin('/auth/v1/admin/users', {
    method: 'POST',
    body: { email, password, email_confirm: true, user_metadata: {
      full_name: nameFor(slot), qa_h2_run: manifest.runId,
    } },
  }), 'buat akun fixture');
  fixture.id = created?.id ?? created?.user?.id;
  requireThat(uuid.test(fixture.id), 'ID akun fixture tidak valid.');
  save();

  const id = eq(fixture.id);
  const storeScope = { id, owner_id: id, organization_id: id };
  const orgScope = { id, created_by: id };
  requireThat((await lookup('stores', storeScope)).length === 1 &&
    (await lookup('organizations', orgScope)).length === 1, 'Toko dan usaha fixture tidak cocok.');
  const updatedOrg = ok(await admin(table('organizations', orgScope), {
    method: 'PATCH', body: { name: nameFor(slot) },
  }), 'namai usaha fixture');
  requireThat(updatedOrg?.length === 1, 'Nama usaha fixture tidak tersimpan.');
  const completedAt = new Date(Date.now() - minutesAgo * 60_000).toISOString();
  const updatedStore = ok(await admin(table('stores', storeScope), {
    method: 'PATCH', body: { name: nameFor(slot), onboarding_state: 'ready',
      onboarding_completed_at: completedAt },
  }), 'siapkan toko fixture');
  requireThat(updatedStore?.length === 1 &&
    Date.parse(updatedStore[0].onboarding_completed_at) === Date.parse(completedAt),
  'Waktu setup fixture tidak tersimpan.');
  requireThat((await lookup('registered_devices', { store_id: id, revoked_at: 'is.null' })).length === 0,
    'Usaha fixture sudah punya perangkat aktif.');
  return { fixture, email, password };
}

async function passwordSession({ email, password }) {
  const session = ok(await post('/auth/v1/token?grant_type=password', { email, password }), 'masuk dengan kata sandi');
  requireThat(typeof session?.access_token === 'string' && session.access_token.length > 0,
    'Sesi kata sandi tidak tersedia.');
  return session.access_token;
}

async function otpSession(email) {
  const link = ok(await admin('/auth/v1/admin/generate_link', {
    method: 'POST', body: { type: 'magiclink', email },
  }), 'buat magic link tanpa kirim surel');
  const otp = link?.email_otp;
  requireThat(typeof otp === 'string' && otp.length > 0, 'OTP magic link tidak tersedia.');
  return ok(await post('/auth/v1/verify', { type: 'email', email, token: otp }), 'verifikasi OTP')?.access_token;
}

function requireOtp(jwt, fixture, log) {
  const { sub, amr } = claims(jwt);
  requireThat(sub === fixture.id && Array.isArray(amr) && amr.length > 0 &&
    amr.every((entry) => /^[a-z_]+$/.test(entry?.method ?? '') &&
      entry.method !== 'password' && Number.isFinite(entry.timestamp)), 'Sesi OTP fixture tidak cocok.');
  if (log) console.log(`AMR OTP: ${JSON.stringify(amr.map(({ method, timestamp }) => ({ method, timestamp })))}`);
}

const newToken = () => randomBytes(32).toString('base64url');
const register = (jwt, token) => rpc(jwt, 'register_device', {
  p_name: null,
  p_token_hash: sha256(token),
});

async function registerAndCheck(jwt, fixture, number, path) {
  const token = newToken();
  const result = ok(await register(jwt, token), 'daftar perangkat otomatis');
  const device = result?.device_id;
  requireThat(uuid.test(device) && !fixture.devices.includes(device), 'ID perangkat baru tidak valid.');
  fixture.devices.push(device);
  save();
  const name = `Perangkat ${number} · ${nameFor(fixture.slot)}`;
  requireThat(result.name === name, `Nama otomatis Perangkat ${number} tidak cocok.`);
  const log = await lookup('store_activity_log', {
    store_id: eq(fixture.id), actor_id: eq(fixture.id),
    action: 'eq.device.registered', target_type: 'eq.registered_device', target_id: eq(device),
  }, 'detail');
  requireThat(log.length === 1 && log[0].detail?.name === name && log[0].detail.path === path,
    `Log device.registered tidak cocok untuk ${path}.`);
  return { id: device, token };
}

async function rejectsOtp(jwt) {
  const result = await register(jwt, newToken());
  requireThat(!result.ok && result.data?.code === '42501' &&
    result.data.message === 'Masuk ulang dengan kata sandi',
  `Harus ditolak 42501 dengan permintaan kata sandi, HTTP ${result.status}.`);
}

async function check(label, fn) {
  step = label;
  const result = await fn();
  console.log(`PASS ${label}`);
  return result;
}

async function run() {
  await check('g ACL helper AMR tertutup', verifyHelperAcl);
  step = 'ambil baseline sebelum fixture';
  manifest.baseline = snapshot();
  manifest.ipBaseline = await ipRows();
  save();
  console.log(`Manifest H2: ${file}`);

  step = 'a buat Owner dan sesi kata sandi';
  const owner = await createOwner('password');
  const jwt = await passwordSession(owner);
  const device = await check('a nama otomatis dan log password',
    () => registerAndCheck(jwt, owner.fixture, 1, 'password'));

  step = 'b buat Owner baru dan sesi OTP';
  const first = await createOwner('baru');
  const otp = await otpSession(first.email);
  requireOtp(otp, first.fixture, true);
  await check('b OTP pertama berhasil dan log first_device',
    () => registerAndCheck(otp, first.fixture, 1, 'first_device'));
  await check('c OTP yang sama tidak boleh menambah perangkat kedua', () => rejectsOtp(otp));

  step = 'd buat Owner dengan setup 31 menit lalu';
  const old = await createOwner('lama', 31);
  const expired = await otpSession(old.email);
  requireOtp(expired, old.fixture, false);
  await check('d OTP ditolak bila setup sudah 31 menit', () => rejectsOtp(expired));

  await check('f Owner tidak tampil dan ditolak perangkat; Kasir masuk PIN bawaan', async () => {
    const pin = ok(await rpc(jwt, 'ensure_owner_default_pin', {}), 'buat PIN bawaan');
    requireThat(pin?.created === true, 'PIN bawaan Owner tidak dibuat.');
    const proof = ok(await rpc(jwt, 'verify_my_pin', { p_pin: '123456', p_purpose: 'reset_pin' }), 'proofOwner');
    requireThat(proof?.ok === true, 'Bukti PIN Pemilik gagal.');
    const empId = crypto.randomUUID();
    const empRes = ok(await edge('create-employee', {
      store_id: owner.fixture.id, employee_id: empId, full_name: 'Kasir QA H2',
      role: 'cashier', branch_ids: [owner.fixture.id],
    }, jwt), 'create-employee QA H2');
    const cashierEmpId = empRes?.employee?.employee_id;
    requireThat(uuid.test(String(cashierEmpId)), 'employee_id Kasir H2 tidak valid.');
    const [cashier] = sqlRows(`SELECT user_id FROM public.employees WHERE id = '${cashierEmpId}'::uuid;`);
    const cashierUid = cashier?.user_id;
    requireThat(uuid.test(String(cashierUid)), 'user_id Kasir H2 tidak valid.');
    owner.fixture.employees = [{ id: cashierEmpId, user_id: cashierUid }];
    save();
    const users = ok(await edge('device-employees', { device_token: device.token }), 'daftar nama');
    requireThat(!users?.employees?.some((row) => row.employee_id === owner.fixture.id),
      'Pemilik tidak boleh tampil pada roster perangkat (K46).');
    requireThat(users?.employees?.some((row) =>
      row.employee_id === cashierUid && row.pin_is_default === true), 'Kasir dengan PIN bawaan tidak tampil.');
    const ownerDenied = await edge('device-login', {
      device_token: device.token, employee_id: owner.fixture.id, pin: '123456',
    });
    requireThat(ownerDenied.status === 401 && ownerDenied.data?.error === 'Permintaan masuk ditolak',
      'Login perangkat Pemilik harus ditolak seragam 401 (K46).');
    const login = ok(await edge('device-login', {
      device_token: device.token, employee_id: cashierUid, pin: '123456',
    }), 'masuk PIN Kasir');
    const session = claims(login?.access_token);
    requireThat(session.sub === cashierUid && uuid.test(session.session_id) &&
      login.store_id === owner.fixture.id && login.pin_is_default === true && login.must_change_pin === false,
    'Sesi PIN Kasir tidak cocok.');
    const active = await lookup('registered_device_sessions', {
      device_id: eq(device.id), user_id: eq(cashierUid),
      session_id: eq(session.session_id), revoked_at: 'is.null',
    });
    requireThat(active.length === 1, 'Sesi PIN belum tercatat pada perangkat.');
  });

  await check('e nomor 2 diberikan, nomor 1 dipakai lagi setelah dicabut', async () => {
    await registerAndCheck(jwt, owner.fixture, 2, 'password');
    const freshJwt = await passwordSession(owner);
    const revoked = ok(await rpc(freshJwt, 'revoke_device', { p_device_id: device.id }), 'cabut Perangkat 1');
    requireThat(revoked?.ok === true, 'Perangkat 1 tidak dicabut.');
    await registerAndCheck(freshJwt, owner.fixture, 1, 'password');
    const tooLong = await rpc(freshJwt, 'register_device', {
      p_name: 'x'.repeat(61), p_token_hash: sha256(newToken()),
    });
    requireThat(!tooLong.ok && tooLong.data?.code === '23514', 'Nama 61 karakter harus ditolak.');
  });
  console.log('Smoke H2: 7/7 lulus. Jalankan cleanup dengan manifest yang sama.');
}

async function verifyFixture(fixture) {
  const [auth] = sqlRows(`SELECT id, raw_user_meta_data->>'qa_h2_run' AS marker
    FROM auth.users WHERE email = '${emailFor(fixture.slot)}';`);
  requireThat(!auth || (uuid.test(auth.id) && auth.marker === manifest.runId &&
    (!fixture.id || auth.id === fixture.id)), 'Penanda atau ID akun Auth fixture tidak cocok.');
  const id = auth?.id ?? fixture.id;
  if (!id) return null;

  const stores = await lookup('stores', { or: `(id.eq.${id},organization_id.eq.${id},owner_id.eq.${id})` },
    'id,owner_id,organization_id');
  const [org] = await lookup('organizations', { id: eq(id) }, 'id,created_by');
  const [profile] = await lookup('profiles', { id: eq(id) }, 'id,email,store_id');
  requireThat(stores.length <= 1 &&
    stores.every((row) => row.id === id && row.owner_id === id && row.organization_id === id) &&
    (!org || org.created_by === id) &&
    (!profile || (profile.email === emailFor(fixture.slot) && [null, id].includes(profile.store_id))) &&
    (auth || (!stores.length && !org && !profile)), 'Ada toko, usaha, atau profil di luar fixture.');

  const storeScope = { store_id: eq(id) };
  const allowedUsers = new Set([id, ...(fixture.employees ?? []).map((row) => row.user_id)]);
  const devices = await lookup('registered_devices', storeScope, 'id,created_by');
  requireThat(devices.every((row) => row.created_by === id && fixture.devices.includes(row.id)),
    'Ada perangkat di luar manifest fixture.');
  for (const device of devices) {
    const sessions = await lookup('registered_device_sessions', { device_id: eq(device.id) }, 'user_id');
    requireThat(sessions.every((row) => allowedUsers.has(row.user_id)), 'Ada sesi perangkat di luar fixture.');
  }
  for (const [tableName, scope] of [
    ['store_members', storeScope],
    ['organization_members', { organization_id: eq(id) }],
  ]) {
    requireThat((await lookup(tableName, scope, 'user_id')).every((row) => allowedUsers.has(row.user_id)),
      `Ada anggota di luar fixture pada ${tableName}.`);
  }
  for (const tableName of ['cash_shifts', 'transactions']) {
    requireThat((await lookup(tableName, storeScope, '*')).length === 0,
      `Cleanup dihentikan: ada data ${tableName} pada toko fixture.`);
  }
  const allowedEmployees = new Set((fixture.employees ?? []).map((row) => row.id));
  requireThat((await lookup('employee_branch_assignments', storeScope, 'employee_id'))
    .every((row) => allowedEmployees.has(row.employee_id)),
  'Cleanup dihentikan: ada penugasan cabang di luar fixture.');
  return auth ? { id, fixture } : null;
}

async function cleanupIp() {
  // Kunci `ip` adalah hash SHA-256 dari cabang dan IP gateway, jadi tidak dapat
  // dicocokkan ke fixture tanpa IP. Hapus baris baru dibanding baseline; jendela
  // yang beririsan dengan run lain pada menit yang sama ikut terhapus.
  const baseline = new Set(manifest.ipBaseline);
  let removed = 0;
  for (const row of await lookup('security_rate_limits', { kind: 'eq.ip' },
    'key,window_seconds,window_start')) {
    if (baseline.has(ipRowId(row))) continue;
    await remove('security_rate_limits', {
      kind: 'eq.ip', key: eq(row.key),
      window_seconds: eq(row.window_seconds), window_start: eq(row.window_start),
    });
    removed++;
  }
  requireThat((await ipRows()).every((id) => baseline.has(id)),
    'Bucket IP di luar baseline masih tersisa.');
  console.log(removed
    ? `Bucket IP baru dihapus: ${removed}.`
    : 'Tidak ada bucket IP baru dibanding baseline.');
}

async function cleanup() {
  step = 'verifikasi penanda, ID, dan lingkup sebelum DELETE';
  requireThat(tracked.every((name) => Number.isSafeInteger(manifest.baseline?.[name]) &&
    manifest.baseline[name] >= 0), 'Baseline manifest tidak lengkap.');
  requireThat(Array.isArray(manifest.ipBaseline) &&
    manifest.ipBaseline.every((id) => typeof id === 'string' && id.includes('|')),
  'Baseline bucket IP tidak valid.');
  const verified = [];
  for (const fixture of manifest.fixtures) {
    const scope = await verifyFixture(fixture);
    if (scope) verified.push(scope);
  }

  for (const { id, fixture } of verified) {
    step = `cleanup fixture ${fixture.slot}`;
    const storeScope = { store_id: eq(id) };
    if (fixture.slot === 'password') await cleanupIp(id);
    for (const key of [id, ...fixture.devices]) {
      await remove('security_rate_limits', { key: eq(key), kind: 'in.(admin,device,device_fail,store)' });
    }
    for (const name of storeChildDeleteOrder) await remove(name, storeScope);
    const [profile] = await lookup('profiles', { id: eq(id) }, 'store_id');
    if (profile?.store_id === id) {
      ok(await admin(table('profiles', { id: eq(id), email: eq(emailFor(fixture.slot)), ...storeScope }), {
        method: 'PATCH', body: { store_id: null },
      }), 'lepas profil dari toko fixture');
    }
    await remove('stores', { id: eq(id), owner_id: eq(id), organization_id: eq(id) });
    await remove('organizations', { id: eq(id), created_by: eq(id) });
    for (const employee of fixture.employees ?? []) {
      await deleteAuthUser(employee.user_id);
      requireThat(sqlRows(`SELECT id FROM auth.users WHERE id = '${employee.user_id}'::uuid;`).length === 0,
        'Akun Auth karyawan fixture masih tersisa setelah cleanup.');
    }
    await deleteAuthUser(id);

    for (const name of requiredAfterStoreTables) {
      const scope = name === 'product_categories' ? { organization_id: eq(id) } : storeScope;
      requireThat((await lookup(name, scope, '*')).length === 0, `Masih ada residu ${name}.`);
    }
    requireThat(await verifyFixture({ ...fixture, id }) === null, 'Fixture masih tersisa setelah cleanup.');
    requireThat(sqlRows(`SELECT id FROM auth.users WHERE id = '${id}'::uuid;`).length === 0,
      'Akun Auth fixture masih tersisa setelah cleanup.');
  }

  step = 'bandingkan row count pasca-cleanup';
  const after = snapshot();
  for (const name of tracked) {
    requireThat(after[name] === manifest.baseline[name],
      `${name}: baseline ${manifest.baseline[name]}, sesudah cleanup ${after[name]}.`);
  }
  console.log('PASS cleanup H2: fixture hilang dan sembilan row count kembali ke baseline.');
}

try {
  requireThat(anon && service, 'Sediakan kunci anon dan service role lewat environment lokal.');
  requireThat(existsSync(file) === (mode === 'cleanup'), 'Manifest tidak ada atau sudah dipakai.');
  manifest = mode === 'cleanup' ? JSON.parse(readFileSync(file, 'utf8'))
    : { project, runId, fixtures: [], baseline: null };
  requireThat(manifest.project === project && /^qa_h2_[a-z0-9]+_[a-f0-9]{8}$/.test(manifest.runId) &&
    Array.isArray(manifest.fixtures) && manifest.fixtures.length <= slots.length &&
    new Set(manifest.fixtures.map((fixture) => fixture.slot)).size === manifest.fixtures.length &&
    manifest.fixtures.every((fixture) => slots.includes(fixture.slot) &&
      (fixture.id === null || uuid.test(fixture.id)) &&
      Array.isArray(fixture.devices) && fixture.devices.every((id) => uuid.test(id)) &&
      (fixture.employees === undefined ||
        (Array.isArray(fixture.employees) && fixture.employees.every((row) =>
          uuid.test(row.id) && uuid.test(row.user_id))))),
  'Manifest bukan fixture H2 Etoong Dev.');
  await (mode === 'cleanup' ? cleanup() : run());
} catch (error) {
  if (process.env.DEBUG_SMOKE) console.error(error);
  console.error(`STOP ${step}: ${error instanceof SmokeFailure ? error.message : 'galat lokal atau jaringan'}.`);
  if (manifest?.project === project && existsSync(file)) console.error(`Periksa manifest: ${file}`);
  process.exitCode = 1;
}
