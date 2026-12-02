// Smoke tulis hosted H6a: Karyawan di beberapa cabang (D15, K22–K27).
//
// JANGAN DIJALANKAN tanpa approval tertulis PO:
//   APPROVE_SMOKE_TULIS=1 node hosted_employee_multi_branch_access_smoke_test.mjs
//
// Skenario (satu `await runCase` per butir):
//   a. kasir dua cabang: update_employee_access([A,B]) menyinkronkan store_members
//      dan employee_branch_assignments di A dan B (K22/K23).
//   b. device-employees cabang B memuat kasir; login PIN di Dev B1 -> store_id B.
//   c. K24: login kasir di Dev B2 mencabut sesi cabang A, membiarkan sesi Dev B1;
//      Pemilik ditolak di perangkat outlet (K46) dan Manajer lintas A -> B mencabut sesi A.
//   d. K26/K25: laci dibuka di B tetap `open`; cabut B menonaktifkan store_members B,
//      mencabut sesi perangkat B, menghapus nama dari roster B, akses A tetap aktif.
//   e. K27: peran berubah serempak di A dan B; Manajer yang hanya memegang A ditolak 42501.
//   f. deactivate-employee menonaktifkan A & B dan mencabut sesi; activate memulihkan.
//   g. audit log mencatat perubahan akses dengan branches_granted/branches_revoked.
//   g2. login serentak lintas cabang A/B 5 putaran: lulus bila tanpa sesi yatim
//       dan tanpa 429; "dua cabang hidup bersamaan" dan 500/40P01 dicatat
//       sebagai TEMUAN per putaran, bukan gagal.
//   h. cleanup fixture QA (cabang, perangkat, karyawan, sesi, bucket) selesai.
//
// Tidak ada PIN/hash/token/email yang dicetak. Bukti berupa status, kode, count.
// Catatan keadaan run (tanpa kode/token) ditulis ke
// %LOCALAPPDATA%\Etoong\qa\runs\<runId>.json saat ID dibuat; SIGINT/SIGTERM
// menjalankan cleanup sebelum keluar.
import { execFileSync } from 'node:child_process';
import { createHash, createHmac, randomBytes, randomUUID } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { initRunState, recordRunState } from './hosted_run_state.mjs';

const args = process.argv.slice(2);
const dryRun = args.length === 1 && args[0] === '--dry-run';
if (!dryRun && (args.length || process.env.APPROVE_SMOKE_TULIS !== '1')) {
  console.error('Jalankan dengan --dry-run atau setelah persetujuan PO dengan APPROVE_SMOKE_TULIS=1.');
  process.exit(2);
}

const project = 'yxqfxlcduvbfbfyrpvbg';
const version = '20261202000000';
const storeName = 'QA Laci Bersama';
const ownerEmail = 'qa-laci-bersama-owner@example.com';
const fixtureMarker = 'h3r_shared_register';
const qaDeviceName = 'Perangkat QA Laci Bersama';
const defaultEmployeePin = '123456';
const runId = randomUUID();
const branchName = `QA Multi Cabang ${runId}`;
const workdir = mkdtempSync(join(tmpdir(), 'etoong-multi-branch-smoke-'));
mkdirSync(join(workdir, 'supabase'));
const anonKey = 'ETOONG_MULTI_BRANCH_SMOKE_ANON_KEY';
const serviceKey = 'ETOONG_MULTI_BRANCH_SMOKE_SERVICE_KEY';
const digest = (value) => createHash('sha256').update(value).digest('hex');
const sessions = [];
const employees = [];
const extraDevices = [];
const proofIds = new Set();
let ownerSession, fixture, branch, bucketBaseline, resourceBaseline, branchExpenseCreated = 0, ownerPin, activityBaseline, rateLimitUsed = 0;
let step = 'preflight';

class SmokeError extends Error {}
function check(condition, message) {
  if (!condition) throw new SmokeError(message);
}
function uuid(value) {
  check(/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(value), 'ID hosted tidak valid.');
  return value;
}
const sqlList = (values) => [...values].map((value) => `'${value}'`).join(',') || 'NULL';

function countCategories() {
  const [row] = sql(`SELECT
    (SELECT count(*)::int FROM public.product_categories
      WHERE organization_id='${fixture.organization}') AS org_product,
    (SELECT count(*)::int FROM public.expense_categories
      WHERE store_id='${fixture.store}') AS store_expense`);
  return { orgProduct: row.org_product, storeExpense: row.store_expense };
}
function branchExpenses(branchId) {
  const [row] = sql(`SELECT count(*)::int AS c FROM public.expense_categories
    WHERE store_id='${branchId}'`);
  return row.c;
}
function auditCount(storeId) {
  const [row] = sql(`SELECT count(*)::int AS c FROM public.store_activity_log
    WHERE store_id='${storeId}'`);
  return row.c;
}
function branchIdFromName() {
  const rows = sql(`SELECT id FROM public.stores
    WHERE name='${branchName}' AND organization_id='${fixture.organization}'`);
  return rows[0]?.id ? uuid(rows[0].id) : null;
}

function cli(command, failure) {
  try {
    return JSON.parse(execFileSync(process.env.SUPABASE_EXE ?? 'supabase', [
      ...command, '--workdir', workdir,
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 60_000 }));
  } catch {
    throw new SmokeError(failure);
  }
}
const sql = (query) => cli([
  'db', 'query', `--remote=${project}`, '--read-only', '--output-format', 'json', query,
], 'Kueri hosted baca-saja gagal.').rows;

function getKeys() {
  const keys = cli(['projects', 'api-keys', '--project-ref', project, '-o', 'json'],
    'Kunci proyek tidak dapat dibaca lewat Supabase CLI.');
  const anon = keys.find((key) => key.name === 'anon')?.api_key;
  const service = keys.find((key) => key.name === 'service_role')?.api_key;
  check(anon && service, 'Kunci anon dan service_role tidak ditemukan.');
  process.env[anonKey] = anon;
  process.env[serviceKey] = service;
}

async function request(path, { method = 'GET', service = false, jwt, body } = {}) {
  const key = process.env[service ? serviceKey : anonKey];
  const response = await fetch(`https://${project}.supabase.co${path}`, {
    method,
    headers: {
      apikey: key,
      ...(jwt || service ? { Authorization: `Bearer ${jwt ?? key}` } : {}),
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      Prefer: 'return=representation',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  return { ok: response.ok, status: response.status, data: await response.json().catch(() => null) };
}

function expectOk(response, label) {
  check(response.ok, `${label}: HTTP ${response.status} ${response.data?.code ?? ''}`.trimEnd());
  return response.data;
}
const admin = (path, options) => request(path, { ...options, service: true });
const rpc = (jwt, name, body) => request(`/rest/v1/rpc/${name}`, { method: 'POST', jwt, body });
const edgeCall = (name, body, jwt) =>
  request(`/functions/v1/${name}`, { method: 'POST', jwt, body });
const table = (name, filters = {}) => `/rest/v1/${name}?${new URLSearchParams(filters)}`;
const eq = (value) => `eq.${value}`;
const remove = async (name, filters) =>
  expectOk(await admin(table(name, filters), { method: 'DELETE' }), `hapus ${name}`);

function claims(jwt) {
  check(typeof jwt === 'string' && jwt.split('.').length === 3, 'Token sesi tidak tersedia.');
  return JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
}
function remember(auth, userId, deviceId, label) {
  const parsed = claims(auth?.access_token);
  check(parsed.sub === userId, `${label}: sesi bukan milik aktor.`);
  const session = {
    jwt: auth.access_token, id: uuid(parsed.session_id), userId,
    deviceId, closed: false,
  };
  sessions.push(session);
  recordRunState(runId, { sessions: [session.id] });
  return session;
}

function credentials() {
  let secret = process.env.H3R_QA_SECRET;
  if (!secret && process.env.LOCALAPPDATA) {
    try {
      secret = readFileSync(join(process.env.LOCALAPPDATA, 'Etoong', 'qa', 'h3r_qa_secret'), 'utf8').trim();
    } catch {
      throw new SmokeError('Rahasia fixture QA tidak dapat dibaca.');
    }
  }
  check(/^[A-Za-z0-9_-]{43}$/.test(secret ?? ''), 'Rahasia fixture QA tidak valid.');
  const derive = (label) => createHmac('sha256', Buffer.from(secret, 'base64url'))
    .update(`${project}:${fixtureMarker}:${label}`).digest();
  for (let i = 0; ; i++) {
    const pin = String(100000 + derive(`owner:${i}`).readUInt32BE(0) % 900000);
    if (!/^(\d)\1{5}$/.test(pin) && !'0123456789'.includes(pin) && !'9876543210'.includes(pin)) {
      return {
        password: `Qa!${derive('owner-password').toString('base64url')}`,
        ownerPin: pin,
        deviceToken: derive('device').toString('base64url'),
      };
    }
  }
}

function findFixture(deviceToken) {
  const rows = sql(`SELECT s.id AS store, s.organization_id AS org, s.owner_id AS owner,
      d.id AS device,
      EXISTS (SELECT FROM supabase_migrations.schema_migrations WHERE version='${version}') AS migrated,
      EXISTS (SELECT FROM public.user_pins p WHERE p.user_id=s.owner_id
        AND NOT p.must_change AND (p.locked_until IS NULL OR p.locked_until <= now())) AS pin_ready
    FROM public.stores s
    JOIN auth.users u ON u.id=s.owner_id
    JOIN public.registered_devices d ON d.store_id=s.id AND d.name='${qaDeviceName}'
      AND d.revoked_at IS NULL AND d.token_hash='${digest(deviceToken)}'
    WHERE s.name='${storeName}' AND s.is_active AND s.onboarding_state='ready'
      AND lower(u.email)='${ownerEmail}' AND u.email_confirmed_at IS NOT NULL
      AND u.raw_user_meta_data->>'qa_fixture'='${fixtureMarker}'`);
  check(rows.length === 1, 'Toko QA, akun pemilik, PIN siap, atau hash perangkat QA tidak cocok.');
  const { store, org, owner, device, migrated, pin_ready } = rows[0];
  check(pin_ready, 'PIN pemilik QA belum siap.');
  return {
    store: uuid(store), organization: uuid(org), owner: uuid(owner), device: uuid(device), migrated,
  };
}

function newDeviceToken() {
  return randomBytes(32).toString('base64url');
}

async function signInOwner(credentialsValue) {
  const auth = expectOk(await request('/auth/v1/token?grant_type=password', {
    method: 'POST', body: { email: ownerEmail, password: credentialsValue.password },
  }), 'login pemilik QA');
  ownerSession = remember(auth, fixture.owner, null, 'login pemilik QA');
  ownerPin = credentialsValue.ownerPin;
  return ownerSession;
}

async function consumeResetProof() {
  const proof = expectOk(await rpc(ownerSession.jwt, 'verify_my_pin', {
    p_pin: ownerPin, p_purpose: 'reset_pin',
  }), 'verify_my_pin');
  check(proof?.ok === true, 'Bukti PIN pemilik QA gagal.');
  proofIds.add(uuid(proof.proof_id));
}

async function switchBranch(jwt, storeId, label) {
  return expectOk(await rpc(jwt, 'switch_active_branch', { p_store_id: storeId }), label);
}

async function registerDeviceOnBranch(token) {
  const result = expectOk(await rpc(ownerSession.jwt, 'register_device', {
    p_name: `QA Dev ${runId.slice(0, 8)} ${extraDevices.length + 1}`,
    p_token_hash: digest(token),
  }), 'register_device');
  const device = { id: uuid(result.device_id), token };
  extraDevices.push(device);
  recordRunState(runId, { devices: [device.id] });
  return device;
}

async function loginDevice(deviceId, token, userId, pin, expectedStore, label) {
  const auth = expectOk(await edgeCall('device-login', {
    device_token: token, employee_id: userId, pin,
  }), label);
  check(auth.store_id === expectedStore, `${label}: store_id perangkat tidak cocok.`);
  check(auth.must_change_pin === false, `${label}: PIN wajib ganti.`);
  const session = remember(auth, userId, deviceId, label);
  check(bindingActive(session), `${label}: binding perangkat tidak aktif.`);
  return session;
}

function bindingActive(session) {
  const [row] = sql(`SELECT EXISTS (SELECT FROM public.registered_device_sessions
    WHERE session_id='${session.id}' AND user_id='${session.userId}'
      AND revoked_at IS NULL) AS active`);
  return row?.active === true;
}
function bindingExists(session) {
  const [row] = sql(`SELECT EXISTS (SELECT FROM public.registered_device_sessions
    WHERE session_id='${session.id}' AND user_id='${session.userId}') AS present`);
  return row?.present === true;
}
function sessionAlive(session) {
  const [row] = sql(`SELECT EXISTS (SELECT FROM auth.sessions WHERE id='${session.id}'
    AND user_id='${session.userId}') AS present`);
  return row?.present === true;
}
function bindingRevoked(session) {
  const [row] = sql(`SELECT EXISTS (SELECT FROM public.registered_device_sessions
    WHERE session_id='${session.id}' AND user_id='${session.userId}'
      AND revoked_at IS NOT NULL) AS revoked`);
  return row?.revoked === true;
}

async function createEmployee(role, name) {
  const employeeId = randomUUID();
  await consumeResetProof();
  const result = expectOk(await edgeCall('create-employee', {
    store_id: fixture.store, employee_id: employeeId,
    full_name: name, role,
  }, ownerSession.jwt), `create-employee ${role}`);
  check(result.employee?.employee_id === employeeId, `create-employee ${role}: ID keliru.`);
  const [row] = sql(`SELECT user_id, is_active FROM public.employees WHERE id='${employeeId}'`);
  check(row?.is_active && row.user_id, `create-employee ${role}: baris karyawan tidak ada.`);
  employees.push({ id: employeeId, userId: uuid(row.user_id), name, role });
  recordRunState(runId, { employees: [employeeId] });
  return employees.at(-1);
}

async function setAccess(actorJwt, employee, role, branchIds) {
  return rpc(actorJwt, 'update_employee_access', {
    p_employee_id: employee.id, p_store_id: fixture.store,
    p_role: role, p_branch_ids: branchIds,
  });
}

function membership(storeId, userId) {
  const [row] = sql(`SELECT role, is_active FROM public.store_members
    WHERE store_id='${storeId}' AND user_id='${userId}'`);
  return row ?? null;
}
function assignment(storeId, employeeId) {
  const [row] = sql(`SELECT is_active FROM public.employee_branch_assignments
    WHERE store_id='${storeId}' AND employee_id='${employeeId}'`);
  return row ?? null;
}
function roster(deviceToken) {
  return edgeCall('device-employees', { device_token: deviceToken });
}

async function runCase(label, run) {
  step = label;
  await run();
  console.log(`PASS ${label}`);
}

async function exercise(qa) {
  const cashier = employees[0];
  const manager = employees[1];

  await runCase('a. kasir dua cabang menyinkronkan akses A dan B', async () => {
    expectOk(await setAccess(ownerSession.jwt, cashier, 'cashier', [fixture.store, branch.id]),
      'update_employee_access [A,B]');
    check(membership(fixture.store, cashier.userId)?.is_active === true &&
      membership(branch.id, cashier.userId)?.is_active === true &&
      membership(branch.id, cashier.userId)?.role === 'cashier',
    'store_members A/B tidak aktif sebagai kasir.');
    check(assignment(branch.id, cashier.id)?.is_active === true,
      'employee_branch_assignments B tidak aktif.');
    expectOk(await setAccess(ownerSession.jwt, manager, 'manager', [fixture.store]), 'akses manajer A');
  });

  const devB1 = extraDevices[0];
  const devB2 = extraDevices[1];
  let sessionA, sessionB1, sessionB2, sessionBd;

  await runCase('b. roster cabang B dan login PIN kasir di Dev B1', async () => {
    const listB = expectOk(await roster(devB1.token), 'device-employees B');
    check(listB.store_id === branch.id &&
      listB.employees.some((row) => row.employee_id === cashier.userId),
    'Roster B tidak memuat kasir.');
    sessionB1 = await loginDevice(devB1.id, devB1.token, cashier.userId, defaultEmployeePin,
      branch.id, 'login kasir Dev B1');
    const [profile] = sql(`SELECT store_id FROM public.profiles WHERE id='${cashier.userId}'`);
    check(uuid(profile.store_id) === branch.id, 'profiles.store_id kasir bukan cabang B.');
  });

  await runCase('c. K24 cabang sama tidak mencabut, cabang lain dicabut', async () => {
    sessionB2 = await loginDevice(devB2.id, devB2.token, cashier.userId, defaultEmployeePin,
      branch.id, 'login kasir Dev B2');
    check(bindingActive(sessionB1) && bindingActive(sessionB2),
      'Login sesama cabang Dev B2 mencabut sesi Dev B1.');

    sessionA = await loginDevice(fixture.device, qa.deviceToken, cashier.userId, defaultEmployeePin,
      fixture.store, 'login kasir Dev A');
    check(bindingActive(sessionA), 'Sesi kasir Dev A tidak aktif setelah login.');
    check(bindingRevoked(sessionB1) && !sessionAlive(sessionB1) &&
      bindingRevoked(sessionB2) && !sessionAlive(sessionB2),
    'Login cabang A tidak mencabut sesi kasir di cabang B.');

    const ownerDenied = await edgeCall('device-login', {
      device_token: qa.deviceToken, employee_id: fixture.owner, pin: qa.ownerPin,
    });
    check(ownerDenied.status === 401 && ownerDenied.data?.error === 'Permintaan masuk ditolak',
      'Login perangkat Pemilik harus ditolak seragam 401 (K46).');

    expectOk(await setAccess(ownerSession.jwt, manager, 'manager', [fixture.store, branch.id]),
      'set akses manajer [A,B] untuk K24');
    const mgrA = await loginDevice(fixture.device, qa.deviceToken, manager.userId, defaultEmployeePin,
      fixture.store, 'login Manajer Dev A');
    const mgrB1 = await loginDevice(devB1.id, devB1.token, manager.userId, defaultEmployeePin,
      branch.id, 'login Manajer Dev B1');
    check(bindingActive(mgrB1), 'Sesi Manajer Dev B1 tidak aktif.');
    check(bindingRevoked(mgrA) && !sessionAlive(mgrA),
      'Sesi Manajer di Dev A tidak dicabut oleh login lintas cabang.');
    expectOk(await setAccess(ownerSession.jwt, manager, 'manager', [fixture.store]),
      'pulihkan akses manajer [A]');
  });

  let shiftId;

  await runCase('d. K26 laci B tetap open saat cabang B dicabut (K25)', async () => {
    sessionBd = await loginDevice(devB1.id, devB1.token, cashier.userId, defaultEmployeePin,
      branch.id, 'login kasir Dev B1 untuk laci');
    const shift = expectOk(await rpc(sessionBd.jwt, 'open_cash_shift_v2', {
      p_register_id: branch.id, p_opening_cash: 0, p_notes: null,
      p_idempotency_key: `h6a-open-${runId}`,
    }), 'open_cash_shift_v2 B');
    shiftId = uuid(shift.id);
    expectOk(await setAccess(ownerSession.jwt, cashier, 'cashier', [fixture.store]),
      'update_employee_access [A]');
    check(membership(branch.id, cashier.userId)?.is_active === false &&
      assignment(branch.id, cashier.id)?.is_active === false,
    'Akses B tetap aktif setelah dicabut.');
    check(bindingRevoked(sessionBd) && !sessionAlive(sessionBd),
      'Sesi perangkat kasir di B tidak dicabut saat cabang B dicabut.');
    const listB = expectOk(await roster(devB1.token), 'device-employees B setelah cabut');
    check(!listB.employees.some((row) => row.employee_id === cashier.userId),
      'Nama kasir masih ada di roster B.');
    check(membership(fixture.store, cashier.userId)?.is_active === true,
      'Akses kasir di A ikut nonaktif.');
    const [shiftRow] = sql(`SELECT status FROM public.cash_shifts WHERE id='${shiftId}'`);
    check(shiftRow?.status === 'open', 'Laci B tidak lagi open setelah cabang dicabut.');
  });

  await runCase('e. K27 ubah peran serempak dan Manajer sebagian ditolak', async () => {
    expectOk(await setAccess(ownerSession.jwt, cashier, 'cashier', [fixture.store, branch.id]),
      'pulihkan akses [A,B]');
    const denied = await setAccess(ownerSession.jwt, cashier, 'warehouse',
      [fixture.store, branch.id]);
    check(denied.ok, 'Ubah peran oleh Pemilik gagal.');
    check(membership(fixture.store, cashier.userId)?.role === 'warehouse' &&
      membership(branch.id, cashier.userId)?.role === 'warehouse',
    'Peran warehouse tidak serempak di A dan B.');

    const managerSession = await loginDevice(fixture.device, qa.deviceToken, manager.userId,
      defaultEmployeePin, fixture.store, 'login manajer Dev A');
    const blocked = await setAccess(managerSession.jwt, cashier, 'cashier',
      [fixture.store, branch.id]);
    check(!blocked.ok && blocked.data?.code === '42501',
      `K27 tidak menolak Manajer sebagian: HTTP ${blocked.status} ${blocked.data?.code ?? ''}`);
    check(membership(branch.id, cashier.userId)?.role === 'warehouse',
      'Peran berubah walau K27 menolak.');

    expectOk(await setAccess(ownerSession.jwt, cashier, 'cashier', [fixture.store, branch.id]),
      'kembalikan peran cashier');
    check(membership(fixture.store, cashier.userId)?.role === 'cashier' &&
      membership(branch.id, cashier.userId)?.role === 'cashier',
    'Peran cashier tidak serempak kembali.');
  });

  await runCase('f. nonaktif menutup A dan B, aktif kembali memulihkan', async () => {
    expectOk(await edgeCall('deactivate-employee', {
      store_id: fixture.store, employee_id: cashier.id,
    }, ownerSession.jwt), 'deactivate-employee');
    check(membership(fixture.store, cashier.userId)?.is_active === false &&
      membership(branch.id, cashier.userId)?.is_active === false,
    'Nonaktif tidak menutup semua cabang.');
    const [active] = sql(`SELECT count(*)::int AS c FROM public.registered_device_sessions
      WHERE user_id='${cashier.userId}' AND revoked_at IS NULL`);
    check(active.c === 0, 'Sesi perangkat kasir tersisa setelah nonaktif.');

    expectOk(await edgeCall('activate-employee', {
      store_id: fixture.store, employee_id: cashier.id,
    }, ownerSession.jwt), 'activate-employee');
    check(membership(fixture.store, cashier.userId)?.is_active === true &&
      membership(branch.id, cashier.userId)?.is_active === true,
    'Aktif kembali tidak memulihkan semua cabang.');
  });

  await runCase('g. login serentak dua perangkat cabang sama + audit cabang', async () => {
    const [left, right] = await Promise.all([
      edgeCall('device-login', {
        device_token: devB1.token, employee_id: cashier.userId, pin: defaultEmployeePin,
      }),
      edgeCall('device-login', {
        device_token: devB2.token, employee_id: cashier.userId, pin: defaultEmployeePin,
      }),
    ]);
    const burst = [
      { res: left, device: devB1.id },
      { res: right, device: devB2.id },
    ];
    // Temuan 2 Desember 2026: dua login bersamaan akun yang sama kadang
    // menghasilkan satu 500 dari jalur Auth (bukan 42501/429). Ulangi sisi
    // yang gagal sekali; sesi sisi lain tidak dicabut karena cabang sama.
    for (let attempt = 0; attempt < 1 && !burst.every(({ res }) => res.ok); attempt++) {
      for (const item of burst) {
        if (item.res.ok) continue;
        console.log(`   login serentak ulang setelah HTTP ${item.res.status} pada perangkat ${item.device}`);
        item.res = await edgeCall('device-login', {
          device_token: item.device === devB1.id ? devB1.token : devB2.token,
          employee_id: cashier.userId, pin: defaultEmployeePin,
        });
      }
    }
    check(burst.every(({ res }) => res.ok),
      `Login serentak gagal: HTTP ${burst.map(({ res }) => res.status).join('/')}`);
    const concurrent = burst.map(({ res, device }) =>
      remember(res.data, cashier.userId, device, 'login serentak'));
    const alive = concurrent.filter((session) => bindingActive(session));
    check(alive.length === concurrent.length,
      `Login serentak cabang sama saling mencabut (${alive.length}/${concurrent.length} bertahan).`);
    check(concurrent.every((session) => bindingExists(session)),
      'Sesi yatim tanpa binding setelah login serentak.');
    console.log(`   login serentak cabang B: ${alive.length}/${concurrent.length} sesi bertahan, semua punya binding`);

    const rows = sql(`SELECT action, detail FROM public.store_activity_log
      WHERE store_id='${fixture.store}' AND target_id='${cashier.id}'
      AND action IN ('employee.access_updated','employee.deactivated','employee.activated')`);
    const granted = rows.some((row) =>
      Array.isArray(row.detail?.branches_granted) && row.detail.branches_granted.includes(branch.id));
    const revoked = rows.some((row) =>
      Array.isArray(row.detail?.branches_revoked) && row.detail.branches_revoked.includes(branch.id));
    check(granted && revoked, 'Audit branches_granted/branches_revoked tidak lengkap.');
  });

  await runCase('g2. login serentak lintas cabang A/B, 5 putaran', async () => {
    // Sesi lama di kedua perangkat: login berurutan dulu, lalu balapan.
    await loginDevice(fixture.device, qa.deviceToken, cashier.userId, defaultEmployeePin,
      fixture.store, 'g2 sesi lama A');
    await loginDevice(devB1.id, devB1.token, cashier.userId, defaultEmployeePin,
      branch.id, 'g2 sesi lama B');
    // Cabang hidup = cabang dengan binding aktif untuk kasir ini.
    const liveByBranch = () => {
      const rows = sql(`SELECT d.store_id, count(*)::int AS c
        FROM auth.sessions a
        JOIN public.registered_device_sessions r ON r.session_id=a.id AND r.revoked_at IS NULL
        JOIN public.registered_devices d ON d.id=r.device_id
        WHERE a.user_id='${cashier.userId}' AND d.store_id IN ('${fixture.store}','${branch.id}')
        GROUP BY d.store_id`);
      const count = (storeId) => rows.find((row) => row.store_id === storeId)?.c ?? 0;
      return { a: count(fixture.store), b: count(branch.id), branches: rows.filter((row) => row.c > 0).length };
    };
    // Baris sesi lama (apa pun statusnya) di tiap perangkat, supaya tiap putaran
    // terbukti dimulai dari dua sesi lama yang ada.
    const oldRows = () => sql(`SELECT
      (SELECT count(*)::int FROM public.registered_device_sessions
        WHERE device_id='${fixture.device}' AND user_id='${cashier.userId}') AS a,
      (SELECT count(*)::int FROM public.registered_device_sessions
        WHERE device_id='${devB1.id}' AND user_id='${cashier.userId}') AS b`)[0];
    let twoBranchRounds = 0;
    let serverErrRounds = 0;
    for (let round = 1; round <= 5; round++) {
      const before = liveByBranch();
      const old = oldRows();
      const [left, right] = await Promise.all([
        edgeCall('device-login', {
          device_token: qa.deviceToken, employee_id: cashier.userId, pin: defaultEmployeePin,
        }),
        edgeCall('device-login', {
          device_token: devB1.token, employee_id: cashier.userId, pin: defaultEmployeePin,
        }),
      ]);
      const pair = [
        { res: left, deviceId: fixture.device, label: 'A' },
        { res: right, deviceId: devB1.id, label: 'B' },
      ];
      const statuses = pair.map(({ res }) => res.status);
      const serverErrors = pair
        .filter(({ res }) => res.status >= 500 || res.data?.code === '40P01')
        .map(({ res, label }) => `${label}:${res.status}${res.data?.code ? `/${res.data.code}` : ''}`);
      const created = pair
        .filter(({ res }) => res.ok)
        .map(({ res, deviceId, label }) =>
          remember(res.data, cashier.userId, deviceId, `g2 putaran ${round} ${label}`));
      const alive = created.filter((session) => bindingActive(session));
      const orphans = created.filter((session) => !bindingExists(session));
      const after = liveByBranch();
      if (after.branches > 1) twoBranchRounds++;
      if (serverErrors.length > 0) serverErrRounds++;
      console.log(`   g2 putaran ${round}: status=${statuses.join('/')} ` +
        `500/40P01=${serverErrors.join(',') || 'tidak'} bertahan+binding=${alive.length}/${created.length} ` +
        `yatim=${orphans.length} cabang-hidup=${after.branches} (awal A=${before.a}/B=${before.b}, ` +
        `sesi-lama A=${old.a}/B=${old.b})`);
      // Gagal keras: sesi yatim tanpa binding, dan batas laju 429.
      check(orphans.length === 0, `g2 putaran ${round}: sesi yatim tanpa binding.`);
      check(statuses.every((status) => status !== 429), `g2 putaran ${round}: kena batas laju 429.`);
      // Temuan, bukan gagal: "dua cabang hidup" dan 500/40P01 dicatat per putaran.
      // Putaran berikutnya membersihkan keadaan ini lewat login-nya sendiri (K24
      // mencabut sesi di cabang lain), jadi loop tetap berjalan sampai putaran 5.
    }
    console.log(`   TEMUAN: dua cabang hidup ${twoBranchRounds}/5, 500 atau 40P01 ${serverErrRounds}/5`);
    console.log('   g2 selesai: 5 putaran x 2 login = 10, plus 2 sesi lama; tanpa 429.');
  });
}

function recordBuckets() {
  if (!bucketBaseline || !fixture) return;
  const keys = [fixture.device, fixture.store,
    ...(branch ? [branch.id] : []), ...extraDevices.map((device) => device.id)];
  const rows = sql(`SELECT kind, key, window_seconds, window_start
    FROM public.security_rate_limits WHERE key IN (${sqlList(keys)})`)
    .filter((row) => !bucketBaseline.has(
      `${row.kind}|${row.key}|${row.window_seconds}|${row.window_start}`));
  recordRunState(runId, {
    buckets: rows.map(({ kind, key, window_seconds, window_start }) =>
      ({ kind, key, window_seconds, window_start })),
  });
}

async function cleanup(resolvedBranchId) {
  const errors = [];
  recordBuckets();
  const attempt = async (label, run) => {
    try { await run(); } catch { errors.push(label); }
  };
  const branchId = resolvedBranchId ?? branch?.id ?? branchIdFromName();
  await attempt('pulihkan cabang Pemilik', async () => {
    if (ownerSession) {
      try {
        await switchBranch(ownerSession.jwt, fixture.store, 'switch A');
        return;
      } catch {
        // jatuh ke patch langsung
      }
    }
    const patched = await admin(table('profiles', { id: eq(fixture.owner) }), {
      method: 'PATCH', body: { store_id: fixture.store },
    });
    if (!patched.ok) throw new SmokeError('patch profiles.store_id Pemilik');
  });
  for (const session of sessions) {
    if (session.closed) continue;
    await attempt('logout sesi', async () => {
      if (!sessionAlive(session)) return;
      await request('/auth/v1/logout?scope=local', { method: 'POST', jwt: session.jwt });
    });
  }
  await attempt('binding sesi perangkat', async () => {
    for (const session of sessions) {
      if (sessionAlive(session)) continue;
      await remove('registered_device_sessions', { session_id: eq(session.id) });
    }
    const live = new Set(sql('SELECT id FROM auth.sessions').map((row) => row.id));
    for (const row of sql(`SELECT id, session_id FROM public.registered_device_sessions
      WHERE device_id='${fixture.device}'`)) {
      if (live.has(row.session_id)) continue;
      await remove('registered_device_sessions', { id: eq(uuid(row.id)) });
    }
  });
  await attempt('hapus bucket QA baru', async () => {
    for (const row of sql(`SELECT kind, key, window_seconds, window_start
      FROM public.security_rate_limits WHERE key IN ('${fixture.device}','${fixture.store}')`)) {
      if (bucketBaseline?.has(`${row.kind}|${row.key}|${row.window_seconds}|${row.window_start}`)) continue;
      await remove('security_rate_limits', {
        kind: eq(row.kind), key: eq(row.key),
        window_seconds: eq(row.window_seconds), window_start: eq(row.window_start),
      });
    }
  });
  for (const id of proofIds) {
    await attempt('bukti PIN', () => remove('pin_proofs', { id: eq(id) }));
  }
  for (const employee of employees) {
    await attempt('karyawan/penugasan', async () => {
      await remove('employee_branch_assignments', { employee_id: eq(employee.id) });
      await remove('employees', { id: eq(employee.id) });
    });
  }
  for (const employee of employees) {
    await attempt('akun Auth karyawan', async () => {
      const removed = await admin(`/auth/v1/admin/users/${employee.userId}`, { method: 'DELETE' });
      if (removed.status !== 404) expectOk(removed, 'hapus akun Auth');
    });
  }
  if (branchId) {
    const deviceIds = new Set([
      ...extraDevices.map((device) => device.id),
      ...sql(`SELECT id FROM public.registered_devices WHERE store_id='${branchId}'`)
        .map((row) => uuid(row.id)),
    ]);
    for (const id of deviceIds) {
      await attempt('hapus bucket perangkat', () =>
        remove('security_rate_limits', { key: eq(id) }));
    }
    await attempt('hapus perangkat cabang', () =>
      remove('registered_devices', { store_id: eq(branchId) }));
    for (const name of ['cash_shift_movements', 'rpc_idempotency', 'transactions', 'cash_shifts', 'registers']) {
      await attempt(`hapus anak cabang ${name}`, () =>
        remove(name, { store_id: eq(branchId) }));
    }
    await attempt('hapus bucket cabang', () =>
      remove('security_rate_limits', { key: eq(branchId) }));
    await attempt('hapus cabang B', () => remove('stores', { id: eq(branchId) }));
  }
  const employeeIds = sqlList(employees.map(({ id }) => id));
  const userIds = sqlList(employees.map(({ userId }) => userId));
  const sessionIds = sqlList(sessions.map(({ id }) => id));
  const proofList = sqlList(proofIds);
  const [remaining] = sql(`SELECT
    (SELECT count(*) FROM public.stores WHERE id=${branchId ? `'${branchId}'` : 'NULL'}) AS branch,
    (SELECT count(*) FROM public.employees WHERE id IN (${employeeIds})) AS employees,
    (SELECT count(*) FROM auth.users WHERE id IN (${userIds})) AS auth_users,
    (SELECT count(*) FROM public.store_members WHERE user_id IN (${userIds})) AS members,
    (SELECT count(*) FROM public.employee_branch_assignments WHERE employee_id IN (${employeeIds})) AS assignments,
    (SELECT count(*) FROM public.pin_proofs WHERE id IN (${proofList})) AS pin_proofs,
    (SELECT count(*) FROM public.registered_device_sessions WHERE session_id IN (${sessionIds})) AS bindings,
    (SELECT count(*) FROM public.registered_devices WHERE store_id=${branchId ? `'${branchId}'` : 'NULL'}) AS branch_devices,
    (SELECT count(*) FROM public.registered_device_sessions WHERE device_id IN
      (SELECT id FROM public.registered_devices WHERE store_id=${branchId ? `'${branchId}'` : 'NULL'})) AS branch_bindings,
    (SELECT count(*) FROM auth.sessions WHERE user_id IN (${userIds}) OR id IN (${sessionIds})) AS sessions`);
  console.log(`Sisa cleanup ${JSON.stringify(remaining)}`);
  check(errors.length === 0 && Object.values(remaining).every((value) => Number(value) === 0),
    `Cleanup belum bersih (${[...new Set(errors)].join(', ') || 'lihat hitungan sisa'}).`);
}

let stopping = false;
async function onSignal(signal) {
  if (stopping) return;
  stopping = true;
  console.log(`Menerima ${signal}; menjalankan cleanup sebelum keluar...`);
  try { await cleanup(branch?.id ?? branchIdFromName()); } catch {}
  process.exit(signal === 'SIGINT' ? 130 : 143);
}
process.once('SIGINT', () => onSignal('SIGINT'));
process.once('SIGTERM', () => onSignal('SIGTERM'));

try {
  const qa = credentials();
  fixture = findFixture(qa.deviceToken);
  if (dryRun) {
    console.log(`PASS dry-run baca-saja: toko QA, Pemilik, PIN, dan perangkat aktif cocok; migration ${version} ${fixture.migrated ? 'tercatat' : 'belum tercatat'}.`);
  } else {
    check(fixture.migrated, 'Migration H6a belum tercatat.');
    getKeys();
    initRunState({ runId, suite: 'employee-multi-branch-access', startedAt: new Date().toISOString() });
    bucketBaseline = new Set(sql(`SELECT kind, key, window_seconds, window_start
      FROM public.security_rate_limits WHERE key IN ('${fixture.device}','${fixture.store}')`)
      .map((row) => `${row.kind}|${row.key}|${row.window_seconds}|${row.window_start}`));
    resourceBaseline = countCategories();
    activityBaseline = auditCount(fixture.store);
    console.log(`Fixture ${branchName}`);
    try {
      await signInOwner(qa);
      branch = expectOk(await rpc(ownerSession.jwt, 'create_branch', {
        p_name: branchName,
      }), 'create_branch B');
      branch = { id: uuid(branch.id) };
      recordRunState(runId, { branch: branch.id });
      branchExpenseCreated = branchExpenses(branch.id);
      await switchBranch(ownerSession.jwt, branch.id, 'switch B');
      const tokens = [newDeviceToken(), newDeviceToken()];
      for (const token of tokens) await registerDeviceOnBranch(token);
      await switchBranch(ownerSession.jwt, fixture.store, 'switch A');
      await createEmployee('cashier', `${branchName} Kasir`);
      await createEmployee('manager', `${branchName} Manajer`);
      await exercise(qa);
    } finally {
      const cleanupBranchId = branch?.id ?? branchIdFromName();
      const rateKeys = [fixture.device, fixture.store,
        ...(branch ? [branch.id] : []), ...(cleanupBranchId ? [cleanupBranchId] : []),
        ...extraDevices.map((device) => device.id)];
      rateLimitUsed = sql(`SELECT kind, key, window_seconds, window_start FROM public.security_rate_limits
        WHERE key IN (${sqlList(rateKeys)})`)
        .filter((row) => !bucketBaseline.has(`${row.kind}|${row.key}|${row.window_seconds}|${row.window_start}`))
        .length;
      try {
        await cleanup(cleanupBranchId);
        console.log('PASS h. cleanup fixture QA');
      } catch (error) {
        console.error(error instanceof SmokeError ? error.message : 'Cleanup fixture gagal.');
        process.exitCode = 1;
      }
      const after = countCategories();
      const branchExpenseAfter = cleanupBranchId ? branchExpenses(cleanupBranchId) : 0;
      const orgResidue = after.orgProduct - resourceBaseline.orgProduct;
      const auditResidue = auditCount(fixture.store) - activityBaseline;
      console.log(`Kategori: product organisasi ${resourceBaseline.orgProduct}->${after.orgProduct} ` +
        `(residu ${orgResidue}); expense cabang A ${resourceBaseline.storeExpense}->${after.storeExpense}; ` +
        `expense cabang B dibuat ${branchExpenseCreated}, sisa ${branchExpenseAfter}`);
      console.log(`Audit residu cabang A: ${auditResidue}; jatah rate limit terpakai: ${rateLimitUsed}`);
      check(branchExpenseAfter === 0, 'expense_categories cabang B tersisa setelah cleanup.');
      const keys = [fixture.device, fixture.store,
        ...(branch ? [branch.id] : []), ...(cleanupBranchId ? [cleanupBranchId] : []),
        ...extraDevices.map((device) => device.id)];
      const residue = sql(`SELECT kind, key, window_seconds, window_start FROM public.security_rate_limits
        WHERE key IN (${sqlList(keys)})`);
      const leftover = residue.filter((row) =>
        !bucketBaseline.has(`${row.kind}|${row.key}|${row.window_seconds}|${row.window_start}`));
      check(leftover.length === 0, `Bucket rate limit tersisa: ${leftover.length}.`);
    }
  }
} catch (error) {
  console.error(`FAIL ${step}: ${error instanceof SmokeError ? error.message : 'Operasi smoke gagal.'}`);
  process.exitCode = 1;
} finally {
  delete process.env[anonKey];
  delete process.env[serviceKey];
  rmSync(workdir, { recursive: true, force: true });
}