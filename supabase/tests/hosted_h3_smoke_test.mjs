// Smoke tulis hosted H3 (sesi kasir: can_supervise + store_id) pada Etoong Dev.
//
// JANGAN dijalankan tanpa approval tertulis dari PO:
//   $env:APPROVE_SMOKE_TULIS='1'
//   node hosted_h3_smoke_test.mjs run <path-manifest>
//   node hosted_h3_smoke_test.mjs cleanup <path-manifest>
//
// Kunci anon dan service role diambil lewat `supabase projects api-keys` ke
// environment proses ini saja, tidak pernah dicetak ke log atau manifest.
//
// Yang dibuktikan di hosted (bukan tiruan):
//  a. Satu cabang fixture: Owner, Manajer, Kasir, Gudang (PIN kuat) + 1 perangkat.
//  b. `device-employees`: can_supervise TRUE untuk Owner/Manajer, FALSE untuk
//     Kasir/Gudang; `store_id` tingkat atas = UUID cabang fixture.
//  c. `show_owner_in_pos` FALSE: Pemilik tetap muncul, Manajer tetap pengawas.
//  d. Kasir menggantikan Manajer di perangkat yang sama dan mendapat bukti
//     PIN 'close_shift'. Skrip tidak membuka kasir untuk menghindari
//     residu ledger yang tidak dapat dibersihkan.
//  e. ACL read-only: `private_device_employees` tertutup untuk anon,
//     authenticated, dan PUBLIC; service_role bisa.
import { execFileSync } from 'node:child_process';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  requiredAfterStoreTables,
  storeChildDeleteOrder,
} from './hosted_h1_cleanup_order.mjs';

const project = 'yxqfxlcduvbfbfyrpvbg';
const base = `https://${project}.supabase.co`;
const repo = fileURLToPath(new URL('../../', import.meta.url));
const supabaseExe = process.env.SUPABASE_EXE ?? 'supabase';
const [mode = 'run', suppliedPath] = process.argv.slice(2);
if (
  process.env.APPROVE_SMOKE_TULIS !== '1' ||
  !['run', 'cleanup'].includes(mode) ||
  (mode === 'cleanup' && !suppliedPath)
) {
  console.error('Butuh persetujuan PO dan APPROVE_SMOKE_TULIS=1. Mode: run <manifest> | cleanup <manifest>.');
  process.exit(2);
}

class SmokeFailure extends Error {}
function requireThat(condition, message) {
  if (!condition) throw new SmokeFailure(message);
}

/** Ambil kunci lewat CLI; hanya ke environment proses ini, tidak pernah dicetak. */
function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', project, '-o', 'json'],
    { cwd: repo, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
  );
  const match = stdout.match(/\[[\s\S]*\]/);
  requireThat(match, 'Gagal membaca api-keys JSON.');
  const keys = JSON.parse(match[0]);
  const anon = keys.find((k) => k.name === 'anon' || k.tags === 'publishable')?.api_key;
  const service = keys.find((k) => k.name === 'service_role' || k.tags === 'secret')?.api_key;
  requireThat(anon && service, 'anon/service key tidak ditemukan.');
  return { anon, service };
}

let cachedKeys = null;
/** Kunci dari environment proses ini; bila kosong, ambil lewat CLI. */
function keys() {
  const envAnon = process.env.H3_ANON_KEY ?? process.env.SUPABASE_ANON_KEY;
  const envService = process.env.H3_SERVICE_ROLE_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!cachedKeys) cachedKeys = envAnon && envService
    ? { anon: envAnon, service: envService } : getApiKeys();
  return cachedKeys;
}
const anonKey = () => keys().anon;
const serviceKey = () => keys().service;

const tracked = [
  'registered_devices', 'registered_device_sessions', 'store_activity_log',
  'stores', 'organizations', 'registers', 'user_pins', 'profiles', 'auth.users',
  'store_members',
];
const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const runId = `qa_h3_${Date.now().toString(36)}_${randomUUID().slice(0, 8)}`;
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
    const output = execFileSync(supabaseExe, [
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
const eq = (value) => `eq.${value}`;
const table = (name, filters) => `/rest/v1/${name}?${new URLSearchParams(filters)}`;
const nameFor = (slot) => `${manifest.runId}_${slot}`;
const emailFor = (slot) => `${nameFor(slot)}@example.com`;

async function ipRows() {
  return (await lookup('security_rate_limits', { kind: eq('ip') },
    'key,window_seconds,window_start')).map(ipRowId);
}

async function request(path, { method = 'GET', key, jwt, body } = {}) {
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

const admin = (path, options = {}) => request(path, { ...options, key: serviceKey(), jwt: serviceKey() });
const post = (path, body, jwt) => request(path, { method: 'POST', body, jwt, key: anonKey() });
const rpc = (jwt, name, body) => post(`/rest/v1/rpc/${name}`, body, jwt);
// `create-employee` butuh JWT pemilik (verifikasi lewat GoTrue); device-login
// dan device-employees publik, jadi jwt = null.
const edge = (jwt, name, body) => post(`/functions/v1/${name}`, body, jwt);
const deviceLogin = (token, userId, pin) => edge(null, 'device-login', {
  device_token: token, employee_id: userId, pin,
});

function ok(result, label) {
  const code = result.data?.code;
  const detail = typeof code === 'string' && /^[0-9A-Z]{5}$/.test(code) ? `, ${code}` : '';
  requireThat(result.ok, `${label}: HTTP ${result.status}${detail}`);
  return result.data;
}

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

async function createOwner() {
  const fixture = { slot: 'owner', id: null };
  manifest.fixtures.push(fixture);
  save();
  const email = emailFor('owner');
  const password = `Qa!${randomUUID()}`;
  const created = ok(await admin('/auth/v1/admin/users', {
    method: 'POST',
    body: { email, password, email_confirm: true, user_metadata: {
      full_name: nameFor('owner'), qa_h3_run: manifest.runId,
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
  ok(await admin(table('organizations', orgScope), {
    method: 'PATCH', body: { name: nameFor('owner') },
  }), 'namai usaha fixture');
  ok(await admin(table('stores', storeScope), {
    method: 'PATCH', body: { name: nameFor('owner'), onboarding_state: 'ready' },
  }), 'siapkan toko fixture');
  requireThat((await lookup('registered_devices', { store_id: id, revoked_at: 'is.null' })).length === 0,
    'Usaha fixture sudah punya perangkat aktif.');
  const session = ok(await post('/auth/v1/token?grant_type=password', { email, password }),
    'masuk dengan kata sandi');
  requireThat(typeof session?.access_token === 'string' && session.access_token.length > 0,
    'Sesi kata sandi tidak tersedia.');
  return { fixture, email, session: session.access_token };
}

async function makePinProof(jwt, pin) {
  const proof = ok(await rpc(jwt, 'verify_my_pin', { p_pin: pin, p_purpose: 'reset_pin' }),
    'buat bukti PIN');
  requireThat(proof.ok === true, 'Bukti PIN reset_pin tidak diterbitkan.');
}

async function addEmployee(ownerJwt, storeId, role, fullName, pin) {
  const employeeId = randomUUID();
  await makePinProof(ownerJwt, manifest.pins.owner);
  const created = await edge(ownerJwt, 'create-employee', {
    store_id: storeId, employee_id: employeeId, full_name: fullName, role,
    initial_pin: pin, branch_ids: [storeId],
  });
  requireThat(created.status === 200, `create-employee ${role}: HTTP ${created.status}`);
  const [row] = await lookup('employees', { id: eq(employeeId) }, 'user_id');
  requireThat(uuid.test(row?.user_id), 'baris karyawan tanpa user_id.');
  const record = { slot: role, employeeId, authUserId: row.user_id, email: `emp-${employeeId}@etoong.internal` };
  manifest.employees.push(record);
  save();
  return record;
}

async function check(label, fn) {
  step = label;
  const result = await fn();
  console.log(`PASS ${label}`);
  return result;
}

async function run() {
  step = 'ambil baseline sebelum fixture';
  manifest.baseline = snapshot();
  manifest.ipBaseline = await ipRows();
  save();
  console.log(`Manifest H3: ${file}`);

  step = 'a buat Owner dan siapkan cabang';
  const owner = await createOwner();
  manifest.pins = { owner: '518263', manager: '704915', cashier: '326487', warehouse: '851042' };
  save();

  const ownerPin = manifest.pins.owner;
  ok(await rpc(owner.session, 'set_my_pin', { p_new_pin: ownerPin }), 'set PIN Owner');

  const deviceToken = randomBytes(32).toString('base64url');
  const device = ok(await rpc(owner.session, 'register_device', {
    p_name: `Perangkat QA ${runId}`, p_token_hash: sha256(deviceToken),
  }), 'daftar perangkat').device_id;
  manifest.deviceId = device;
  save();

  const manager = await addEmployee(owner.session, owner.fixture.id, 'manager',
    'Manajer QA H3', manifest.pins.manager);
  const cashier = await addEmployee(owner.session, owner.fixture.id, 'cashier',
    'Kasir QA H3', manifest.pins.cashier);
  const warehouse = await addEmployee(owner.session, owner.fixture.id, 'warehouse',
    'Gudang QA H3', manifest.pins.warehouse);

  step = 'b can_supervise dan store_id';
  await check('b can_supervise Manajer TRUE, Kasir/Gudang FALSE + Owner keluar roster + store_id', async () => {
    const res = await edge(null, 'device-employees', { device_token: deviceToken });
    ok(res, 'daftar nama');
    requireThat(res.data.store_id === owner.fixture.id && uuid.test(String(res.data.store_id)),
      'store_id bukan UUID cabang fixture.');
    const byId = new Map(res.data.employees.map((row) => [row.employee_id, row]));
    requireThat(!byId.has(owner.fixture.id), 'Owner tidak boleh tampil di roster perangkat (K46).');
    for (const [label, id, expected] of [
      ['Manajer', manager.authUserId, true],
      ['Kasir', cashier.authUserId, false],
      ['Gudang', warehouse.authUserId, false],
    ]) {
      const row = byId.get(id);
      requireThat(row, `${label} tidak ada di daftar.`);
      requireThat(Object.keys(row).sort().join(',') ===
        'can_supervise,employee_id,locked,locked_until,name,pin_is_default',
      `${label} memiliki kunci daftar yang berbeda.`);
      requireThat(row.locked
        ? typeof row.locked_until === 'string' && Number.isFinite(Date.parse(row.locked_until))
        : row.locked_until === null, `${label} memiliki batas waktu kunci yang tidak sesuai.`);
      requireThat(row.can_supervise === expected,
        `${label} can_supervise harus ${expected}, dapat ${row.can_supervise}.`);
    }
  });

  step = 'c saklar show_owner_in_pos';
  await check('c Pemilik tetap keluar dari roster saat show_owner_in_pos FALSE maupun TRUE', async () => {
    ok(await admin(table('stores', { id: eq(owner.fixture.id) }), {
      method: 'PATCH', body: { show_owner_in_pos: false },
    }), 'set pengaturan lama ke FALSE');
    const roster = ok(await edge(null, 'device-employees', { device_token: deviceToken }), 'daftar perangkat');
    requireThat(!roster.employees.some((row) => row.employee_id === owner.fixture.id),
      'Pemilik muncul saat show_owner_in_pos FALSE.');
    const mgr = roster.employees.find((row) => row.employee_id === manager.authUserId);
    requireThat(mgr?.can_supervise === true, 'Manajer harus tetap pengawas.');
    ok(await admin(table('stores', { id: eq(owner.fixture.id) }), {
      method: 'PATCH', body: { show_owner_in_pos: true },
    }), 'pulihkan pengaturan lama ke TRUE');
    const rosterTrue = ok(await edge(null, 'device-employees', { device_token: deviceToken }), 'daftar perangkat TRUE');
    requireThat(!rosterTrue.employees.some((row) => row.employee_id === owner.fixture.id),
      'Pemilik muncul saat show_owner_in_pos TRUE.');
  });

  step = 'd pergantian sesi dan PIN tutup kasir';
  await check('d Kasir menggantikan sesi Manajer dan mendapat bukti PIN tutup kasir', async () => {
    const managerLogin = ok(await deviceLogin(deviceToken, manager.authUserId, manifest.pins.manager),
      'masuk Manajer');
    const managerSessionId = claims(managerLogin.access_token).session_id;
    requireThat(uuid.test(managerSessionId), 'session_id Manajer tidak valid.');

    const cashierLogin = ok(await deviceLogin(deviceToken, cashier.authUserId, manifest.pins.cashier),
      'masuk Kasir');
    const cashierSessionId = claims(cashierLogin.access_token).session_id;
    requireThat(uuid.test(cashierSessionId) && managerSessionId !== cashierSessionId,
      'session_id Kasir harus baru.');

    const old = sqlRows(`SELECT revoked_at FROM public.registered_device_sessions
      WHERE session_id = '${managerSessionId}';`);
    requireThat(old.length === 1 && old[0].revoked_at, 'sesi Manajer harus dicabut.');
    requireThat(sqlRows(`SELECT id FROM auth.sessions WHERE id = '${managerSessionId}';`).length === 0,
      'baris auth.sessions Manajer harus terhapus.');

    const active = sqlRows(`SELECT session_id, user_id FROM public.registered_device_sessions
      WHERE device_id = '${device}' AND revoked_at IS NULL;`);
    requireThat(active.length === 1 && active[0].session_id === cashierSessionId &&
      active[0].user_id === cashier.authUserId, 'hanya sesi Kasir yang boleh aktif.');

    const proof = await rpc(cashierLogin.access_token, 'verify_my_pin', {
      p_pin: manifest.pins.cashier, p_purpose: 'close_shift',
    });
    requireThat(proof.ok === true && proof.data?.ok === true && uuid.test(String(proof.data?.proof_id)),
      'Kasir harus mendapat bukti PIN untuk Tutup Kasir.');
  });

  step = 'e ACL read-only roster';
  await check('e private_device_employees tertutup anon/authenticated/PUBLIC, service_role bisa', () => {
    const [acl] = sqlRows(`
      SELECT has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
             has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
             has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role,
             EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                     WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE') AS public
      FROM pg_proc p WHERE p.oid = to_regprocedure('public.private_device_employees(uuid)');`);
    requireThat(acl?.anon === false && acl.authenticated === false && acl.public === false,
      'roster masih dapat dieksekusi anon, authenticated, atau PUBLIC.');
    requireThat(acl.service_role === true, 'service_role harus bisa mengeksekusi roster.');
  });

  console.log('Smoke H3: 6/6 lulus. Jalankan cleanup dengan manifest yang sama.');
}

async function verifyOwnerAuth(record) {
  const [row] = sqlRows(`SELECT id, raw_user_meta_data->>'qa_h3_run' AS marker
    FROM auth.users WHERE email = '${record.email}';`);
  requireThat(row && uuid.test(row.id) && row.marker === manifest.runId &&
    (!record.authUserId || row.id === record.authUserId),
  `Penanda atau ID Auth Pemilik ${record.email} tidak cocok.`);
  return row.id;
}

async function verifyEmployeeAuth(record) {
  // `create-employee` tidak memasang penanda runId; penanda internalnya
  // `etoong_internal`, dan emailnya turunan `employee_id` di manifest.
  const [row] = sqlRows(`SELECT id,
    COALESCE(raw_user_meta_data->>'etoong_internal', raw_app_meta_data->>'etoong_internal') AS internal
    FROM auth.users WHERE email = '${record.email}';`);
  requireThat(row && uuid.test(row.id) && row.internal === 'true' &&
    (!record.authUserId || row.id === record.authUserId),
  `ID atau akun internal karyawan ${record.email} tidak cocok.`);
  return row.id;
}

async function cleanupIp() {
  // Kunci `ip` adalah hash SHA-256 cabang dan IP gateway, jadi hanya baris baru
  // dibanding baseline yang dihapus (pola H1).
  const baseline = new Set(manifest.ipBaseline);
  let removed = 0;
  for (const row of await lookup('security_rate_limits', { kind: eq('ip') },
    'key,window_seconds,window_start')) {
    if (baseline.has(ipRowId(row))) continue;
    await remove('security_rate_limits', {
      kind: eq('ip'), key: eq(row.key),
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
  const [ownerFixture] = manifest.fixtures;
  requireThat(ownerFixture?.slot === 'owner' && uuid.test(ownerFixture.id),
    'Fixture owner tidak valid.');
  const storeId = ownerFixture.id;

  const authIds = [];
  const ownerAuthId = await verifyOwnerAuth({
    email: emailFor('owner'), authUserId: ownerFixture.id,
  });
  authIds.push(ownerAuthId);
  for (const employee of manifest.employees) {
    const id = await verifyEmployeeAuth(employee);
    authIds.push(id);
    const rows = await lookup('employees', { id: eq(employee.employeeId) }, 'store_id, user_id');
    for (const row of rows) {
      requireThat(row.store_id === storeId && row.user_id === employee.authUserId,
        `karyawan ${employee.slot} di luar fixture.`);
    }
    await remove('employees', { id: eq(employee.employeeId), store_id: eq(storeId) });
    requireThat((await lookup('employees', { id: eq(employee.employeeId) })).length === 0,
      `sisa karyawan ${employee.slot}.`);
  }

  step = 'bersihkan anggota, log, sesi, dan batas laju';
  for (const [name, scope] of [
    ['employee_branch_assignments', { store_id: eq(storeId) }],
    ['store_members', { store_id: eq(storeId) }],
    ['store_activity_log', { store_id: eq(storeId) }],
  ]) {
    for (const row of await lookup(name, scope, '*')) {
      const owner = row.user_id ?? row.actor_id;
      requireThat(owner == null || authIds.includes(owner), `${name} di luar fixture.`);
      await remove(name, { id: eq(row.id) });
    }
  }
  if (manifest.deviceId) {
    for (const row of await lookup('registered_device_sessions', { device_id: eq(manifest.deviceId) }, '*')) {
      requireThat(authIds.includes(row.user_id), 'sesi perangkat di luar fixture.');
      await remove('registered_device_sessions', { id: eq(row.id) });
    }
    for (const row of await lookup('registered_devices', { id: eq(manifest.deviceId) }, '*')) {
      requireThat(row.store_id === storeId, 'perangkat di luar fixture.');
      await remove('registered_devices', { id: eq(row.id) });
    }
  }
  for (const key of [storeId, manifest.deviceId, ...authIds].filter(Boolean)) {
    for (const row of await lookup('security_rate_limits', { key: eq(key) },
      'key,kind,window_start')) {
      await remove('security_rate_limits', {
        key: eq(row.key), kind: eq(row.kind),
        ...(row.window_start ? { window_start: eq(row.window_start) } : {}),
      });
    }
  }
  await cleanupIp();

  step = 'hapus shift, register, dan cabang';
  for (const name of storeChildDeleteOrder) {
    for (const row of await lookup(name, { store_id: eq(storeId) })) {
      await remove(name, { id: eq(row.id), store_id: eq(storeId) });
    }
  }
  for (const id of authIds) {
    for (const row of await lookup('profiles', { id: eq(id) }, 'id, store_id')) {
      await admin(table('profiles', { id: eq(row.id) }), { method: 'PATCH', body: { store_id: null } });
    }
  }
  for (const name of ['user_pins', 'pin_proofs']) {
    for (const id of authIds) {
      for (const row of await lookup(name, { user_id: eq(id) }, '*')) {
        await remove(name, { user_id: eq(id), ...(row.id ? { id: eq(row.id) } : {}) });
      }
    }
  }
  // Ledger finansial append-only: bila ada baris untuk cabang fixture, toko
  // tidak bisa dihapus bersih. Berhenti dan laporkan, jangan coba menghapus.
  const [ledger] = sqlRows(`SELECT count(*)::int AS total FROM public.financial_ledger_entries
    WHERE store_id = '${storeId}';`);
  requireThat(ledger?.total === 0,
    `financial_ledger_entries cabang fixture = ${ledger?.total}; berhenti, ledger append-only.`);
  await remove('stores', { id: eq(storeId), owner_id: eq(storeId) });
  for (const row of await lookup('product_categories', { organization_id: eq(storeId) })) {
    await remove('product_categories', { id: eq(row.id) });
  }
  for (const row of await lookup('organization_members', { organization_id: eq(storeId) }, '*')) {
    await remove('organization_members', {
      organization_id: eq(row.organization_id), user_id: eq(row.user_id),
    });
  }
  await remove('organizations', { id: eq(storeId), created_by: eq(storeId) });

  step = 'hapus akun Auth fixture dan periksa residu';
  for (const id of authIds) await deleteAuthUser(id);
  for (const name of requiredAfterStoreTables) {
    const scope = name === 'product_categories'
      ? { organization_id: eq(storeId) } : { store_id: eq(storeId) };
    requireThat((await lookup(name, scope, '*')).length === 0, `Masih ada residu ${name}.`);
  }
  for (const [name, scope] of [
    ['employees', { store_id: eq(storeId) }],
    ['cash_shifts', { store_id: eq(storeId) }],
    ['stores', { id: eq(storeId) }],
    ['organizations', { id: eq(storeId) }],
  ]) {
    requireThat((await lookup(name, scope, '*')).length === 0, `Masih ada residu ${name}.`);
  }
  for (const id of authIds) {
    requireThat(sqlRows(`SELECT id FROM auth.users WHERE id = '${id}'::uuid;`).length === 0,
      'Akun Auth fixture masih tersisa.');
    requireThat((await lookup('user_pins', { user_id: eq(id) }, '*')).length === 0,
      'PIN fixture masih tersisa.');
  }

  step = 'bandingkan row count pasca-cleanup';
  const after = snapshot();
  for (const name of tracked) {
    requireThat(after[name] === manifest.baseline[name],
      `${name}: baseline ${manifest.baseline[name]}, sesudah cleanup ${after[name]}.`);
  }
  console.log('PASS cleanup H3: fixture hilang dan sepuluh row count kembali ke baseline.');
}

try {
  requireThat(existsSync(file) === (mode === 'cleanup'), 'Manifest tidak ada atau sudah dipakai.');
  manifest = mode === 'cleanup' ? JSON.parse(readFileSync(file, 'utf8'))
    : { project, runId, fixtures: [], employees: [], deviceId: null, baseline: null, ipBaseline: [] };
  requireThat(manifest.project === project && /^qa_h3_[a-z0-9]+_[a-f0-9]{8}$/.test(manifest.runId) &&
    Array.isArray(manifest.fixtures) && manifest.fixtures.length <= 1 &&
    manifest.fixtures.every((fixture) => fixture.slot === 'owner' &&
      (fixture.id === null || uuid.test(fixture.id))) &&
    Array.isArray(manifest.employees) &&
    (manifest.deviceId === null || uuid.test(manifest.deviceId)),
  'Manifest bukan fixture H3 Etoong Dev.');
  keys();
  await (mode === 'cleanup' ? cleanup() : run());
} catch (error) {
  console.error(`STOP ${step}: ${error instanceof SmokeFailure ? error.message : 'galat lokal atau jaringan'}.`);
  if (manifest?.project === project && existsSync(file)) console.error(`Periksa manifest: ${file}`);
  process.exitCode = 1;
}
