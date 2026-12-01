// Smoke tulis hosted H1 (PIN bawaan 123456) pada Etoong Dev.
//
// JANGAN dijalankan tanpa approval tertulis PO dan APPROVE_SMOKE_TULIS=1:
//   $env:APPROVE_SMOKE_TULIS='1'
//   node hosted_h1_smoke_test.mjs run <path-manifest>
//   node hosted_h1_smoke_test.mjs cleanup <path-manifest>
//
// Kunci diambil dari lingkungan lokal (`H1_ANON_KEY`, `H1_SERVICE_ROLE_KEY`),
// tidak pernah lewat command line atau manifest.
//
// Yang diuji: ensure_owner_default_pin idempoten; tambah karyawan tanpa PIN
// awal; tolak PIN lemah dan terima PIN kuat; reset bawaan dan reset pilihan;
// tolak change_my_pin lemah; log pin.default_used; Owner selalu tampil (H4).
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

import {
  requiredAfterStoreTables,
  storeChildDeleteOrder,
} from './hosted_h1_cleanup_order.mjs';

const project = 'yxqfxlcduvbfbfyrpvbg';
const base = `https://${project}.supabase.co`;
const weakMessage = 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.';
const [command = 'run', suppliedPath] = process.argv.slice(2);
if (
  process.env.APPROVE_SMOKE_TULIS !== '1' ||
  !['run', 'cleanup'].includes(command) ||
  (command === 'cleanup' && !suppliedPath)
) {
  console.error('Butuh persetujuan PO dan APPROVE_SMOKE_TULIS=1. Mode: run <manifest> | cleanup <manifest>.');
  process.exit(2);
}

const anon = process.env.H1_ANON_KEY ?? process.env.SUPABASE_ANON_KEY;
const service = process.env.H1_SERVICE_ROLE_KEY ?? process.env.SUPABASE_SERVICE_ROLE_KEY;
assert.ok(anon && service, 'Sediakan H1_ANON_KEY dan H1_SERVICE_ROLE_KEY lewat lingkungan lokal.');

const runId = `qa_h1_${Date.now().toString(36)}_${crypto.randomUUID().slice(0, 8)}`;
const file = resolve(suppliedPath ?? join(tmpdir(), `${runId}.json`));
assert.equal(existsSync(file), command === 'cleanup', 'Manifest baru tidak boleh menimpa run lama.');
const manifest = command === 'cleanup'
  ? JSON.parse(readFileSync(file, 'utf8'))
  : { project, runId, employees: [], baseline: null };
assert.equal(manifest.project, project);
assert.match(manifest.runId, /^qa_h1_[a-z0-9]+_[a-f0-9]{8}$/);

function save() {
  const temp = `${file}.tmp`;
  writeFileSync(temp, JSON.stringify(manifest, null, 2), { mode: 0o600 });
  renameSync(temp, file);
}

async function http(path, { method = 'GET', key = anon, jwt, body } = {}) {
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
  const data = await response.json().catch(() => null);
  return { status: response.status, ok: response.ok, data };
}

const admin = (path, options = {}) => http(path, { ...options, key: service, jwt: service });
const rpc = (jwt, fn, body) => http(`/rest/v1/rpc/${fn}`, { method: 'POST', jwt, body });
const invoke = (jwt, name, body) => http(`/functions/v1/${name}`, { method: 'POST', jwt, body });
const table = (name, filters) => `/rest/v1/${name}?${new URLSearchParams(filters)}`;

function ok(result, label) {
  assert.ok(result.ok, `${label}: HTTP ${result.status}, kode ${result.data?.code ?? '-'}`);
  return result.data;
}

function denies(result, status, detail, label) {
  assert.equal(result.ok, false, `${label}: seharusnya ditolak, tapi HTTP ${result.status}`);
  assert.equal(result.status, status, label);
  if (detail) assert.equal(result.data?.error ?? result.data?.message, detail, label);
}

// Hapus akun Auth fixture. 404 dianggap sukses supaya `cleanup` dapat dijalankan
// ulang pada manifest yang sudah bersih.
async function deleteAuthUser(id, label) {
  const result = await admin(`/auth/v1/admin/users/${id}`, { method: 'DELETE' });
  assert.ok(result.ok || result.status === 404, `${label}: HTTP ${result.status}`);
}

async function lookup(name, filters) {
  const rows = ok(await admin(table(name, filters)), `baca ${name}`);
  assert.ok(Array.isArray(rows), `baca ${name}`);
  return rows;
}

async function count(name) {
  const response = await fetch(`${base}/rest/v1/${name}?select=*&limit=1`, {
    headers: { apikey: service, Authorization: `Bearer ${service}`, Prefer: 'count=exact' },
    signal: AbortSignal.timeout(30_000),
  });
  const total = Number((response.headers.get('content-range') ?? '').split('/')[1]);
  assert.ok(Number.isFinite(total), `hitung ${name}`);
  return total;
}

const tracked = ['user_pins', 'pin_proofs', 'stores', 'store_activity_log', 'registers'];
async function snapshot() {
  return Object.fromEntries(await Promise.all(tracked.map(async (name) => [name, await count(name)])));
}

async function signIn(email, password) {
  const login = ok(await http('/auth/v1/token?grant_type=password', {
    method: 'POST', body: { email, password },
  }), 'masuk fixture');
  assert.ok(login.access_token);
  return login.access_token;
}

async function createAuthUser(email, fullName) {
  const password = `Qa!${crypto.randomUUID()}`;
  const created = ok(await admin('/auth/v1/admin/users', {
    method: 'POST', body: {
      email, password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
    },
  }), 'buat akun fixture');
  return { id: created.id ?? created.user?.id, password };
}

const sha256Hex = (value) => crypto.createHash('sha256').update(value).digest('hex');

async function addEmployee(owner, storeId, role, name, pin) {
  const employeeId = crypto.randomUUID();
  const body = {
    store_id: storeId, employee_id: employeeId, full_name: name, role,
    branch_ids: [storeId],
    ...(pin === undefined ? {} : { initial_pin: pin }),
  };
  const response = await invoke(owner.jwt, 'create-employee', body);
  if (!response.ok) return { employeeId, response };
  const [employeeRow] = await lookup('employees', { id: `eq.${employeeId}` });
  assert.ok(employeeRow?.user_id, 'baris karyawan tanpa user_id');
  const record = { employeeId, authUserId: employeeRow.user_id };
  manifest.employees.push(record);
  save();
  return { ...record, response };
}

const deviceLogin = (deviceToken, authUserId, pin) => invoke(null, 'device-login', {
  device_token: deviceToken, employee_id: authUserId, pin,
});

async function pinProof(owner) {
  const proof = ok(await rpc(owner.jwt, 'verify_my_pin', {
    p_pin: '123456', p_purpose: 'reset_pin',
  }), 'buat bukti PIN');
  assert.equal(proof.ok, true);
}

async function cleanup() {
  if (!manifest.storeId) return;
  ok(await admin(table('stores', {
    id: `eq.${manifest.storeId}`, owner_id: `eq.${manifest.ownerAuthId}`,
    show_owner_in_pos: 'eq.false',
  }), { method: 'PATCH', body: { show_owner_in_pos: true } }), 'pulihkan show_owner_in_pos fixture');
  for (const employee of manifest.employees) {
    const rows = await lookup('employees', { id: `eq.${employee.employeeId}` });
    for (const row of rows) {
      assert.equal(row.store_id, manifest.storeId, `karyawan di luar fixture: ${row.id}`);
      assert.equal(row.user_id, employee.authUserId, `user_id berubah: ${row.id}`);
      ok(await admin(table('employees', {
        id: `eq.${row.id}`, store_id: `eq.${manifest.storeId}`,
      }), { method: 'DELETE' }), 'hapus karyawan');
    }
    assert.deepEqual(await lookup('employees', { id: `eq.${employee.employeeId}` }), []);
    for (const [name, column] of [['user_pins', 'user_id'], ['pin_proofs', 'user_id']]) {
      const scoped = await lookup(name, { [column]: `eq.${employee.authUserId}` });
      for (const row of scoped) {
        ok(await admin(table(name, { [column]: `eq.${row[column]}` }), { method: 'DELETE' }), `hapus ${name}`);
      }
      assert.deepEqual(await lookup(name, { [column]: `eq.${employee.authUserId}` }), []);
    }
    const rows2 = await lookup('profiles', { id: `eq.${employee.authUserId}` });
    for (const row of rows2) {
      ok(await admin(table('profiles', { id: `eq.${row.id}` }), {
        method: 'PATCH', body: { store_id: null },
      }), 'lepas profil karyawan');
    }
    await deleteAuthUser(employee.authUserId, 'hapus akun Auth karyawan');
  }

  for (const row of await lookup('employee_branch_assignments', { store_id: `eq.${manifest.storeId}` })) {
    assert.ok(manifest.employees.some((e) => e.employeeId === row.employee_id), `penugasan di luar fixture: ${row.id}`);
    ok(await admin(table('employee_branch_assignments', { id: `eq.${row.id}` }), { method: 'DELETE' }), 'hapus penugasan');
  }
  for (const row of await lookup('store_members', { store_id: `eq.${manifest.storeId}` })) {
    assert.ok(row.user_id === manifest.ownerAuthId ||
      manifest.employees.some((e) => e.authUserId === row.user_id), `anggota di luar fixture: ${row.user_id}`);
    ok(await admin(table('store_members', {
      store_id: `eq.${manifest.storeId}`, user_id: `eq.${row.user_id}`,
    }), { method: 'DELETE' }), 'hapus anggota');
  }
  for (const row of await lookup('store_activity_log', { store_id: `eq.${manifest.storeId}` })) {
    ok(await admin(table('store_activity_log', { id: `eq.${row.id}` }), { method: 'DELETE' }), 'hapus log toko');
  }
  for (const name of ['user_pins', 'pin_proofs']) {
    for (const row of await lookup(name, { user_id: `eq.${manifest.ownerAuthId}` })) {
      ok(await admin(table(name, { user_id: `eq.${row.user_id}` }), { method: 'DELETE' }), `hapus ${name} pemilik`);
    }
  }
  const ipBaseline = new Set(manifest.ipBaseline ?? []);
  // Baris `ip` dihapus bila tidak ada di baseline. Jendela yang sama dengan run
  // lain pada menit yang beririsan ikut terhapus; baseline diambil di `main()`
  // sebelum mutasi pertama.
  for (const row of await lookup('security_rate_limits', { kind: 'eq.ip' })) {
    if (ipBaseline.has(`${row.key}|${row.window_start}`)) continue;
    ok(await admin(table('security_rate_limits', {
      kind: 'eq.ip', key: `eq.${row.key}`, window_start: `eq.${row.window_start}`,
    }), { method: 'DELETE' }), 'hapus batas laju ip');
  }
  for (const key of [manifest.storeId, manifest.deviceId].filter(Boolean)) {
    for (const row of await lookup('security_rate_limits', { key: `eq.${key}` })) {
      ok(await admin(table('security_rate_limits', {
        key: `eq.${row.key}`, kind: `eq.${row.kind}`,
        ...(row.window_start ? { window_start: `eq.${row.window_start}` } : {}),
      }), { method: 'DELETE' }), 'hapus batas laju');
    }
  }
  for (const row of await lookup('registered_device_sessions', { device_id: `eq.${manifest.deviceId}` })) {
    ok(await admin(table('registered_device_sessions', { id: `eq.${row.id}` }), { method: 'DELETE' }), 'hapus sesi perangkat');
  }
  for (const row of await lookup('registered_devices', { id: `eq.${manifest.deviceId}` })) {
    assert.equal(row.store_id, manifest.storeId, 'perangkat di luar fixture');
    ok(await admin(table('registered_devices', { id: `eq.${row.id}` }), { method: 'DELETE' }), 'hapus perangkat');
  }
  for (const row of await lookup('profiles', { id: `eq.${manifest.ownerAuthId}` })) {
    ok(await admin(table('profiles', { id: `eq.${row.id}` }), {
      method: 'PATCH', body: { store_id: null },
    }), 'lepas profil pemilik');
  }
  // Hanya `registers` memakai ON DELETE RESTRICT ke `stores`
  // (phase3_register_foundation.sql:7); anak-anaknya lebih dulu.
  assert.deepEqual(
    await lookup('cash_shifts', { store_id: `eq.${manifest.storeId}` }), [],
    'ada cash_shift pada cabang fixture',
  );
  assert.deepEqual(
    await lookup('transactions', { store_id: `eq.${manifest.storeId}` }), [],
    'ada transaksi pada cabang fixture',
  );
  for (const name of storeChildDeleteOrder) {
    for (const row of await lookup(name, { store_id: `eq.${manifest.storeId}` })) {
      ok(await admin(table(name, {
        id: `eq.${row.id}`, store_id: `eq.${manifest.storeId}`,
      }), { method: 'DELETE' }), `hapus ${name}`);
    }
  }
  for (const row of await lookup('product_categories', { organization_id: `eq.${manifest.organizationId}` })) {
    ok(await admin(table('product_categories', { id: `eq.${row.id}` }), { method: 'DELETE' }), 'hapus kategori');
  }
  for (const row of await lookup('organization_members', { organization_id: `eq.${manifest.organizationId}` })) {
    ok(await admin(table('organization_members', {
      organization_id: `eq.${row.organization_id}`, user_id: `eq.${row.user_id}`,
    }), { method: 'DELETE' }), 'hapus anggota organisasi');
  }
  for (const row of await lookup('stores', { id: `eq.${manifest.storeId}` })) {
    assert.equal(row.owner_id, manifest.ownerAuthId, 'toko di luar fixture');
    ok(await admin(table('stores', {
      id: `eq.${manifest.storeId}`, owner_id: `eq.${manifest.ownerAuthId}`,
    }), { method: 'DELETE' }), 'hapus toko');
  }
  const scope = (name) => name === 'product_categories'
    ? { organization_id: `eq.${manifest.organizationId}` }
    : { store_id: `eq.${manifest.storeId}` };
  for (const name of requiredAfterStoreTables) {
    assert.deepEqual(await lookup(name, scope(name)), [], `sisa ${name} pada cabang fixture`);
  }
  for (const row of await lookup('organizations', { id: `eq.${manifest.organizationId}` })) {
    assert.equal(row.created_by, manifest.ownerAuthId, 'organisasi di luar fixture');
    ok(await admin(table('organizations', {
      id: `eq.${manifest.organizationId}`, created_by: `eq.${manifest.ownerAuthId}`,
    }), { method: 'DELETE' }), 'hapus organisasi');
  }
  await deleteAuthUser(manifest.ownerAuthId, 'hapus akun Auth pemilik');

  assert.deepEqual(await lookup('stores', { id: `eq.${manifest.storeId}` }), []);
  assert.deepEqual(await lookup('organizations', { id: `eq.${manifest.organizationId}` }), []);
  assert.deepEqual(await lookup('registered_devices', { id: `eq.${manifest.deviceId}` }), []);
  assert.deepEqual(await lookup('store_activity_log', { store_id: `eq.${manifest.storeId}` }), []);
  assert.deepEqual(await lookup('user_pins', { user_id: `eq.${manifest.ownerAuthId}` }), []);
  const after = await snapshot();
  const baseline = manifest.baseline;
  for (const name of tracked) {
    assert.equal(after[name], baseline[name], `row count ${name} tidak kembali ke baseline`);
  }
  let residue = 0;
  for (const employee of manifest.employees) {
    residue += (await lookup('employees', { id: `eq.${employee.employeeId}` })).length;
    residue += (await lookup('profiles', { id: `eq.${employee.authUserId}` })).length;
  }
  assert.equal(residue, 0, 'residu karyawan fixture');
  console.log('PASS cleanup: fixture H1 terhapus, row count kembali ke baseline');
}

async function main() {
  manifest.baseline = await snapshot();
  save();
  manifest.ipBaseline = (await lookup('security_rate_limits', { kind: 'eq.ip' }))
    .map((row) => `${row.key}|${row.window_start}`);
  save();
  const email = `${manifest.runId}_owner@example.com`;
  const created = await createAuthUser(email, 'Owner QA H1');
  manifest.ownerAuthId = created.id;
  save();
  const owner = { id: created.id, jwt: await signIn(email, created.password) };
  const [store] = await lookup('stores', { id: `eq.${owner.id}` });
  assert.ok(store?.id === owner.id, 'toko pemilik tidak dibuat');
  manifest.storeId = store.id;
  manifest.organizationId = store.organization_id;
  save();
  ok(await admin(table('stores', { id: `eq.${owner.id}` }), {
    method: 'PATCH', body: { onboarding_state: 'ready', inventory_enabled: true },
  }), 'siapkan toko');

  const deviceToken = crypto.randomBytes(32).toString('base64url');
  const device = ok(await rpc(owner.jwt, 'register_device', {
    p_name: `Perangkat QA H1 ${runId}`, p_token_hash: sha256Hex(deviceToken),
  }), 'daftar perangkat');
  manifest.deviceId = device.device_id;
  save();

  // a. ensure_owner_default_pin idempoten.
  const first = ok(await rpc(owner.jwt, 'ensure_owner_default_pin', {}), 'ensure pertama');
  assert.equal(first.created, true, 'ensure pertama harus mengisi PIN');
  const status = ok(await rpc(owner.jwt, 'get_my_pin_status', {}), 'status PIN');
  assert.deepEqual(
    [status.has_pin, status.is_default, status.must_change], [true, true, false], 'status PIN bawaan',
  );
  const [pinRow] = await lookup('user_pins', { user_id: `eq.${owner.id}` });
  const second = ok(await rpc(owner.jwt, 'ensure_owner_default_pin', {}), 'ensure kedua');
  assert.equal(second.created, false, 'ensure kedua tidak boleh mengisi ulang');
  const [pinRow2] = await lookup('user_pins', { user_id: `eq.${owner.id}` });
  assert.equal(pinRow2.pin_hash, pinRow.pin_hash, 'hash PIN berubah pada ensure kedua');
  console.log('PASS a ensure_owner_default_pin idempoten');

  // b. Karyawan tanpa PIN awal masuk dengan 123456.
  await pinProof(owner);
  const defaulted = await addEmployee(owner, store.id, 'cashier', 'Kasir QA H1', undefined);
  assert.equal(defaulted.response.status, 200, `tambah karyawan bawaan: ${defaulted.response.status}`);
  const loginDefault = ok(await deviceLogin(deviceToken, defaulted.authUserId, '123456'), 'login PIN bawaan');
  assert.deepEqual([loginDefault.must_change_pin, loginDefault.pin_is_default], [false, true], 'login PIN bawaan');
  const employees = ok(await invoke(null, 'device-employees', { device_token: deviceToken }), 'daftar perangkat');
  const listed = employees.employees.find((row) => row.employee_id === defaulted.authUserId);
  assert.equal(listed?.pin_is_default, true, 'pin_is_default karyawan bawaan');
  console.log('PASS b karyawan tanpa PIN awal memakai 123456');

  // c. PIN lemah ditolak, PIN kuat diterima.
  await pinProof(owner);
  const weak = await addEmployee(owner, store.id, 'warehouse', 'Gudang QA H1 lemah', '111111');
  denies(weak.response, 400, weakMessage, 'tolak PIN lemah');
  await pinProof(owner);
  const strong = await addEmployee(owner, store.id, 'warehouse', 'Gudang QA H1 kuat', '482915');
  assert.equal(strong.response.status, 200, `tambah PIN kuat: ${strong.response.status}`);
  const [strongRow] = await lookup('user_pins', { user_id: `eq.${strong.authUserId}` });
  assert.equal(strongRow.is_default, false, 'PIN kuat harus bukan bawaan');
  const loginStrong = ok(await deviceLogin(deviceToken, strong.authUserId, '482915'), 'login PIN kuat');
  assert.deepEqual([loginStrong.must_change_pin, loginStrong.pin_is_default], [false, false], 'login PIN kuat');
  console.log('PASS c PIN lemah ditolak, PIN kuat diterima');

  // d. Reset bawaan dan reset pilihan.
  await pinProof(owner);
  const resetDefault = ok(await rpc(owner.jwt, 'reset_user_pin', {
    p_user_id: defaulted.authUserId, p_new_pin: null,
  }), 'reset bawaan');
  assert.deepEqual([resetDefault.is_default, resetDefault.must_change], [true, true], 'reset bawaan');
  const loginAfterDefault = ok(await deviceLogin(deviceToken, defaulted.authUserId, '123456'), 'login setelah reset bawaan');
  assert.deepEqual(
    [loginAfterDefault.must_change_pin, loginAfterDefault.pin_is_default], [true, true], 'login setelah reset bawaan',
  );
  await pinProof(owner);
  const resetStrong = ok(await rpc(owner.jwt, 'reset_user_pin', {
    p_user_id: defaulted.authUserId, p_new_pin: '513790',
  }), 'reset kuat');
  assert.deepEqual([resetStrong.is_default, resetStrong.must_change], [false, true], 'reset kuat');
  const loginAfterStrong = ok(await deviceLogin(deviceToken, defaulted.authUserId, '513790'), 'login setelah reset kuat');
  assert.deepEqual(
    [loginAfterStrong.must_change_pin, loginAfterStrong.pin_is_default], [true, false], 'login setelah reset kuat',
  );
  console.log('PASS d reset bawaan dan reset pilihan wajib ganti');

  // e. change_my_pin ke PIN lemah ditolak 23514.
  const changed = await rpc(owner.jwt, 'change_my_pin', { p_old_pin: '123456', p_new_pin: '222222' });
  denies(changed, 400, weakMessage, 'tolak ganti PIN lemah');
  assert.equal(changed.data?.code, '23514', 'kode tolak ganti PIN');
  console.log('PASS e change_my_pin lemah ditolak 23514');

  // f. Penggunaan PIN bawaan tercatat di log cabang fixture.
  const logs = await lookup('store_activity_log', { store_id: `eq.${store.id}` });
  const defaultUsed = logs.filter((row) => row.action === 'pin.default_used');
  assert.ok(defaultUsed.length >= 1, 'log pin.default_used tidak ada');
  for (const row of defaultUsed) {
    assert.equal(row.actor_id, owner.id, 'actor log bawaan');
    assert.equal(row.target_id, owner.id, 'target log bawaan');
    assert.equal(row.detail?.used_default_pin, true, 'detail log bawaan');
  }
  console.log(`PASS f log pin.default_used ${defaultUsed.length} baris`);

  // K46 (phase2_32): Pemilik tidak tampil di roster perangkat dan ditolak login perangkat.
  const [disabled] = ok(await http(table('stores', { id: `eq.${store.id}` }), {
    method: 'PATCH', jwt: owner.jwt, body: { show_owner_in_pos: false },
  }), 'set show_owner_in_pos ke FALSE');
  assert.equal(disabled?.show_owner_in_pos, false);
  const rosterWhenOff = ok(await invoke(null, 'device-employees', { device_token: deviceToken }), 'daftar saat FALSE');
  assert.equal(rosterWhenOff.employees.some((row) => row.employee_id === owner.id), false, 'Owner masih tampil saat show_owner_in_pos FALSE');
  const [enabled] = ok(await http(table('stores', { id: `eq.${store.id}` }), {
    method: 'PATCH', jwt: owner.jwt, body: { show_owner_in_pos: true },
  }), 'pulihkan show_owner_in_pos ke TRUE');
  assert.equal(enabled?.show_owner_in_pos, true);
  const rosterWhenOn = ok(await invoke(null, 'device-employees', { device_token: deviceToken }), 'daftar saat TRUE');
  assert.equal(rosterWhenOn.employees.some((row) => row.employee_id === owner.id), false, 'Owner masih tampil saat show_owner_in_pos TRUE');
  const ownerDeviceDenied = await deviceLogin(deviceToken, owner.id, '123456');
  assert.equal(ownerDeviceDenied.status, 401, 'Owner harus ditolak seragam pada device-login');
  console.log('PASS g Owner keluar dari roster dan ditolak pada device-login (K46)');

  console.log(`\nHasil H1 hosted selesai; manifest ${file}`);
}

try {
  if (command === 'cleanup') await cleanup();
  else await main();
} finally {
  if (command !== 'cleanup' && process.env.KEEP_FIXTURE !== '1') {
    await cleanup();
  } else if (process.env.KEEP_FIXTURE === '1') {
    console.log('KEEP_FIXTURE=1: fixture dibiarkan untuk pemeriksaan.');
  }
}
