import { execFileSync } from 'node:child_process';
import { createHash, createHmac, randomUUID } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { storeChildDeleteOrder } from './hosted_h1_cleanup_order.mjs';

const args = process.argv.slice(2);
const dryRun = args.length === 1 && args[0] === '--dry-run';
if (!dryRun && (args.length || process.env.APPROVE_SMOKE_TULIS !== '1')) {
  console.error('Jalankan dengan --dry-run atau setelah persetujuan PO dengan APPROVE_SMOKE_TULIS=1.');
  process.exit(2);
}

const project = 'yxqfxlcduvbfbfyrpvbg';
const storeName = 'QA Laci Bersama';
const ownerEmail = 'qa-laci-bersama-owner@example.com';
const fixtureMarker = 'h3r_shared_register';
const deviceName = 'Perangkat QA Laci Bersama';
const defaultEmployeePin = '123456';
const runId = randomUUID();
const runName = `QA Detail Karyawan ${runId}`;
const initialContact = `qa-kasir-${runId}@example.test`;
const updatedContact = `qa-baru-${runId}@example.test`;
const contactEmails = `'${initialContact}','${updatedContact}'`;
const workdir = mkdtempSync(join(tmpdir(), 'etoong-employee-profile-smoke-'));
mkdirSync(join(workdir, 'supabase'));
const anonKey = 'ETOONG_EMPLOYEE_SMOKE_ANON_KEY';
const serviceKey = 'ETOONG_EMPLOYEE_SMOKE_SERVICE_KEY';
const employeeIds = new Map();
const proofIds = new Set();
const deviceSessions = [];
let ownerSession, fixture, operationalBaseline, ownerTemporaryId, deviceBucketBaseline;
let step = 'preflight';

class SmokeError extends Error {}
function check(condition, message) {
  if (!condition) throw new SmokeError(message);
}

function cli(cmd, failure) {
  try {
    return JSON.parse(execFileSync(process.env.SUPABASE_EXE ?? 'supabase', [
      ...cmd, '--workdir', workdir,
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
    'Kunci proyek tidak bisa dibaca lewat Supabase CLI.');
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

const dbCode = (response) =>
  /^[0-9A-Z]{5}$/.test(response.data?.code ?? '') ? response.data.code : '';
const responseStatus = (response, label) =>
  `${label}: HTTP ${response.status} ${dbCode(response)}`.trimEnd();

function expectOk(response, label) {
  check(response.ok, responseStatus(response, label));
  return response.data;
}

const admin = (path, options) => request(path, { ...options, service: true });
const rpc = (jwt, name, body) =>
  request(`/rest/v1/rpc/${name}`, { method: 'POST', jwt, body });
const table = (name, filters = {}) =>
  `/rest/v1/${name}?${new URLSearchParams(filters)}`;
const eq = (value) => `eq.${value}`;
const remove = async (name, filters) =>
  expectOk(await admin(table(name, filters), { method: 'DELETE' }), `hapus ${name}`);

function uuid(value) {
  check(/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(value), 'ID fixture tidak valid.');
  return value;
}

async function runCase(label, run) {
  step = label;
  await run();
  console.log(`PASS ${label}`);
}

function findFixture() {
  const rows = sql(`SELECT s.id, s.owner_id, s.organization_id,
    (u.raw_user_meta_data->>'qa_fixture' = '${fixtureMarker}' AND u.email_confirmed_at IS NOT NULL) AS marked,
    EXISTS (SELECT FROM public.user_pins p WHERE p.user_id=s.owner_id
      AND NOT p.must_change AND (p.locked_until IS NULL OR p.locked_until <= now())) AS pin_ready
    FROM public.stores s JOIN auth.users u ON u.id=s.owner_id
    WHERE s.name='${storeName}' AND lower(u.email)='${ownerEmail}' AND s.is_active
      AND s.onboarding_state='ready'`);
  check(rows.length === 1 && rows[0].marked && rows[0].pin_ready,
    'Toko QA aktif, akun pemilik bertanda fixture, atau PIN QA belum siap.');
  const { id, owner_id, organization_id } = rows[0];
  return { store: uuid(id), owner: uuid(owner_id), organization: uuid(organization_id) };
}

function qaCredentials() {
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
        pin,
        deviceToken: derive('device').toString('base64url'),
      };
    }
  }
}

function findQaDevice(store, deviceToken) {
  const devices = sql(`SELECT id, token_hash FROM public.registered_devices
    WHERE store_id='${store}' AND name='${deviceName}' AND revoked_at IS NULL`);
  check(devices.length > 0, 'Perangkat QA aktif tidak ditemukan di toko QA Laci Bersama.');
  check(devices.length === 1, 'Ada lebih dari satu perangkat QA aktif dengan nama fixture.');
  const expectedHash = createHash('sha256').update(deviceToken).digest('hex');
  check(devices[0].token_hash === expectedHash, 'Hash perangkat QA tidak cocok dengan rahasia fixture.');
  return uuid(devices[0].id);
}

function qaBuckets() {
  return sql(`SELECT kind, key, window_seconds, window_start FROM public.security_rate_limits
    WHERE (kind='store' AND key='${fixture.store}')
       OR (kind IN ('device','device_fail') AND key='${fixture.device}')`);
}

const bucketId = ({ kind, key, window_seconds, window_start }) =>
  `${kind}/${key}/${window_seconds}/${window_start}`;
const newQaBuckets = () =>
  deviceBucketBaseline ? qaBuckets().filter((row) => !deviceBucketBaseline.has(bucketId(row))) : [];

function session(data, user) {
  const jwt = data?.access_token;
  check(typeof jwt === 'string' && jwt.split('.').length === 3, 'Token sesi fixture tidak tersedia.');
  const claims = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
  check(claims.sub === user, 'Sesi Auth tidak cocok dengan aktor fixture.');
  return { jwt, id: uuid(claims.session_id) };
}

const internalEmail = (id) => `emp-${id}@etoong.internal`;

function reserveEmployee(role) {
  const id = randomUUID();
  const name = `${runName} ${role}`;
  employeeIds.set(id, name);
  return { id, name };
}

async function create(actor, target, role, fields) {
  if (actor) {
    const proof = expectOk(await rpc(actor.jwt, 'verify_my_pin', {
      p_pin: actor.pin, p_purpose: 'reset_pin',
    }), 'verify_my_pin');
    check(proof?.ok === true, 'Bukti PIN pemilik QA gagal.');
    proofIds.add(uuid(proof.proof_id));
  }
  return request('/functions/v1/create-employee', {
    method: 'POST', jwt: ownerSession.jwt, body: {
      store_id: fixture.store, branch_ids: [fixture.store], employee_id: target.id,
      full_name: target.name, role, ...fields,
    },
  });
}

function employee(id) {
  const [row] = sql(`SELECT e.id, e.user_id, e.store_id, e.name, e.position, e.phone, e.employee_number,
      e.contact_email, u.email AS auth_email, p.email AS profile_email
    FROM public.employees e
    LEFT JOIN auth.users u ON u.id=e.user_id LEFT JOIN public.profiles p ON p.id=e.user_id
    WHERE e.id='${uuid(id)}'`);
  check(row?.store_id === fixture.store, 'Karyawan yang dibuat tidak ditemukan di toko QA.');
  return row;
}

async function add(actor, role, fields) {
  const target = reserveEmployee(role);
  const result = expectOk(await create(actor, target, role, fields), `buat ${role}`);
  check(result.employee?.employee_id === target.id, 'ID respons create-employee keliru.');
  return employee(target.id);
}

async function insertEmployeeFixtureRow(id, userId = null) {
  expectOk(await admin(table('employees'), { method: 'POST', body: {
    id, name: employeeIds.get(id), store_id: fixture.store,
    organization_id: fixture.organization, user_id: userId,
  } }), 'buat baris employees uji');
}

function assertAbsent(id) {
  const [row] = sql(`SELECT
    EXISTS (SELECT FROM public.employees WHERE id='${uuid(id)}') AS employee,
    EXISTS (SELECT FROM auth.users WHERE lower(email)='${internalEmail(id)}') AS auth`);
  check(!row.employee && !row.auth, 'Karyawan gagal dibuat masih memiliki baris atau akun Auth.');
}

async function signInEmployeeOnQaDevice(target, deviceToken, label) {
  const userId = uuid(target.user_id);
  check(target.auth_email === internalEmail(target.id), 'Email Auth fixture internal tidak cocok.');
  const response = await request('/functions/v1/device-login', {
    method: 'POST', body: { device_token: deviceToken, employee_id: userId, pin: defaultEmployeePin },
  });
  const auth = expectOk(response, label);
  const signedIn = { ...session(auth, userId), userId };
  deviceSessions.push(signedIn);
  check(auth?.must_change_pin === false && auth.pin_is_default === true && auth.store_id === fixture.store,
    responseStatus(response, `${label} (status PIN atau toko)`));
  const [binding] = sql(`SELECT EXISTS (SELECT FROM public.registered_device_sessions
    WHERE session_id='${signedIn.id}' AND device_id='${fixture.device}' AND user_id='${userId}'
      AND revoked_at IS NULL) AS active`);
  check(binding.active, responseStatus(response, `${label} (binding perangkat)`));
  return signedIn;
}

async function logoutDeviceSession({ jwt, id, userId }) {
  const [session] = sql(`SELECT EXISTS (SELECT FROM auth.sessions WHERE id='${id}'
    AND user_id='${userId}') AS present`);
  if (session.present) {
    expectOk(await request('/auth/v1/logout?scope=local', { method: 'POST', jwt }), 'logout perangkat QA');
  }
}

async function profileRpc(jwt, name, payload) {
  const response = await rpc(jwt, name, payload);
  check(!/sesi perangkat/i.test(response.data?.message ?? ''), responseStatus(response, `${name} (guard sesi)`));
  return response;
}

const update = (jwt, id, fields) => profileRpc(jwt, 'update_employee_profile', {
  p_store_id: fixture.store, p_employee_id: id,
  p_position: null, p_phone: null, p_employee_number: null, p_contact_email: null, ...fields,
});
const listMembers = (jwt) => profileRpc(jwt, 'list_team_members', { p_store_id: fixture.store });

function expectDenied(response, code, prefix, label) {
  check(!response.ok && dbCode(response) === code &&
    typeof response.data?.message === 'string' && response.data.message.startsWith(prefix),
  responseStatus(response, label));
}

function operationalRows() {
  const columns = storeChildDeleteOrder.map((name) =>
    `(SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)::text), '[]')
      FROM public.${name} t WHERE store_id='${fixture.store}') AS ${name}`);
  return sql(`SELECT ${columns.join(',')}`)[0];
}

async function exercise(credentials) {
  const ownerAuth = expectOk(await request('/auth/v1/token?grant_type=password', {
    method: 'POST', body: { email: ownerEmail, password: credentials.password },
  }), 'login pemilik QA');
  ownerSession = session(ownerAuth, fixture.owner);
  const owner = { ...ownerSession, pin: credentials.pin };
  const manualNumber = `QA${randomUUID().replaceAll('-', '').slice(0, 12).toUpperCase()}`;
  let automatic, cashier;

  await runCase('a. create tanpa detail dan NIP otomatis', async () => {
    const [expected] = sql(`WITH qa AS (
        SELECT id, rpad(upper(regexp_replace(name COLLATE "C", '[^A-Za-z]', '', 'g')), 2, 'X') ||
          to_char(transaction_timestamp() AT TIME ZONE 'Asia/Jakarta', 'YY') AS prefix
        FROM public.organizations WHERE id='${fixture.organization}'
      )
      SELECT prefix, (SELECT coalesce(max(right(e.employee_number,4)::integer),0)+1
        FROM public.employees e WHERE e.organization_id=qa.id AND e.employee_number ~
          ('^' || qa.prefix || '[0-9]{4}$')) AS next FROM qa`);
    automatic = await add(owner, 'cashier');
    check(expected.next <= 9999 &&
      automatic.employee_number === `${expected.prefix}${String(expected.next).padStart(4, '0')}` &&
      automatic.position === null && automatic.phone === null && automatic.contact_email === null,
    'NIP otomatis atau default detail keliru.');
  });

  await runCase('b. create dengan detail ternormalisasi', async () => {
    cashier = await add(owner, 'cashier', {
      position: '  Kasir Sore  ', phone: '+62 812-3456-789',
      employee_number: ` ${manualNumber.toLowerCase()} `, contact_email: ` ${initialContact.toUpperCase()} `,
    });
    check(cashier.position === 'Kasir Sore' && cashier.phone === '+628123456789' &&
      cashier.employee_number === manualNumber && cashier.contact_email === initialContact,
    'Detail karyawan tersimpan dengan format keliru.');
  });

  await runCase('c. NIP ganda berbeda kapital tanpa akun yatim', async () => {
    const target = reserveEmployee('duplikat');
    const response = await create(owner, target, 'warehouse', { employee_number: manualNumber });
    check(response.status === 400 && response.data?.error === 'NIP sudah dipakai karyawan lain.',
      'SQLSTATE 23514 untuk NIP ganda tidak dipetakan ke HTTP 400 dan pesan NIP.');
    assertAbsent(target.id);
  });

  await runCase('d. ponsel, jabatan, dan email tidak valid ditolak', async () => {
    for (const [field, value, message] of [
      ['phone', '101234', 'Nomor HP'], ['position', 'P'.repeat(61), 'Jabatan'],
      ['contact_email', 'a@@example.test', 'Email kontak'],
    ]) {
      const target = reserveEmployee(field);
      const response = await create(null, target, 'warehouse', { [field]: value });
      check(response.status === 400 && response.data?.error?.startsWith(message),
        `Validasi ${field} tidak memberi HTTP 400 dan pesan field.`);
      assertAbsent(target.id);
    }
  });

  const staffManageDenied = 'Akses ditolak: tidak punya izin staff.manage';
  let managerAuth, cashierListResponse;
  await runCase('e. update mengikuti peran, diri sendiri, internal, dan toko', async () => {
    const manager = await add(owner, 'manager');
    const otherManager = await add(owner, 'manager');
    const warehouse = await add(owner, 'warehouse');
    deviceBucketBaseline = new Set(qaBuckets().map(bucketId));
    // Perangkat mengganti sesi sebelumnya saat karyawan lain masuk.
    const cashierAuth = await signInEmployeeOnQaDevice(cashier, credentials.deviceToken, 'login perangkat Kasir');
    expectDenied(await update(cashierAuth.jwt, automatic.id), '42501', staffManageDenied, 'aktor Kasir');
    cashierListResponse = await listMembers(cashierAuth.jwt);
    await logoutDeviceSession(cashierAuth);
    managerAuth = await signInEmployeeOnQaDevice(manager, credentials.deviceToken, 'login perangkat Manajer');

    for (const id of [manager.id, cashier.id]) {
      expectOk(await update(owner.jwt, id, { p_position: 'Tim QA', p_phone: '08123456789' }), 'update Owner');
      const stored = employee(id);
      check(stored.position === 'Tim QA' && stored.phone === '08123456789', 'Detail dari Owner tidak tersimpan.');
    }
    for (const id of [cashier.id, warehouse.id, automatic.id]) {
      const fields = id === cashier.id
        ? { p_position: 'Lapangan', p_phone: '+6281212345678', p_contact_email: initialContact }
        : { p_position: 'Lapangan' };
      expectOk(await update(managerAuth.jwt, id, fields), 'update Manager');
      check(employee(id).position === 'Lapangan', 'Jabatan baru tidak tersimpan.');
    }

    const owners = sql(`SELECT id FROM public.employees WHERE store_id='${fixture.store}'
      AND user_id='${fixture.owner}' ORDER BY id LIMIT 1`);
    const ownerEmployee = owners[0]?.id ?? (ownerTemporaryId = reserveEmployee('owner fixture').id);
    if (ownerTemporaryId) await insertEmployeeFixtureRow(ownerTemporaryId, fixture.owner);
    console.log(`Baris employees sementara Pemilik QA dibuat: ${ownerTemporaryId ? 'ya' : 'tidak'}`);

    const withoutRole = reserveEmployee('tanpa peran');
    await insertEmployeeFixtureRow(withoutRole.id);
    for (const [id, prefix, label] of [
      [otherManager.id, 'Manajer tidak berwenang mengelola akun Manajer', 'Manajer lain'],
      [withoutRole.id, 'Manajer hanya boleh', 'target tanpa peran'],
      [manager.id, 'Tidak dapat mengelola akun diri sendiri', 'diri sendiri'],
      [ownerEmployee, 'Data Pemilik', 'Pemilik'],
    ]) {
      expectDenied(await update(managerAuth.jwt, id), '42501', prefix, label);
    }
    expectOk(await admin(`/auth/v1/admin/users/${uuid(warehouse.user_id)}`, { method: 'PUT',
      body: { app_metadata: { etoong_internal: false } },
    }), 'tandai akun uji sebagai noninternal');
    expectDenied(await update(owner.jwt, warehouse.id), '42501', 'Data hanya dapat diubah', 'karyawan noninternal');

    // Gunakan detail yang sudah NULL agar permintaan tetap tanpa perubahan bila guard gagal.
    const [outside] = sql(`SELECT id FROM public.employees
      WHERE store_id <> '${fixture.store}'
        AND position IS NULL AND phone IS NULL AND contact_email IS NULL ORDER BY id LIMIT 1`);
    check(outside, 'Tidak ada target lintas toko dengan detail kosong untuk uji tanpa perubahan data.');
    expectDenied(await update(owner.jwt, uuid(outside.id)), 'P0002', 'Karyawan tidak ditemukan', 'lintas toko');
  });

  await runCase('f. list_team_members mengembalikan detail dan memerlukan staff.manage', async () => {
    for (const jwt of [owner.jwt, managerAuth.jwt]) {
      const data = expectOk(await listMembers(jwt), 'list_team_members');
      const member = data.find((row) => row.employee_id === cashier.id);
      check(member?.position === 'Lapangan' && member.phone === '+6281212345678' &&
        member.employee_number === manualNumber && member.contact_email === initialContact &&
        member.home_store_id === fixture.store, 'Detail atau cabang asal list_team_members keliru.');
    }
    expectDenied(cashierListResponse, '42501', staffManageDenied, 'list tanpa staff.manage');
  });

  await runCase('g. email kontak terpisah dari email Auth dan profil', async () => {
    expectOk(await update(owner.jwt, cashier.id, {
      p_contact_email: ` ${updatedContact.toUpperCase()} `,
    }), 'ubah email kontak');
    const stored = employee(cashier.id);
    const authEmail = internalEmail(cashier.id);
    const [leak] = sql(`SELECT EXISTS (SELECT FROM auth.users WHERE lower(email) IN (${contactEmails}))
      OR EXISTS (SELECT FROM public.profiles WHERE lower(email) IN (${contactEmails})) AS present`);
    check(stored.contact_email === updatedContact &&
      stored.auth_email === authEmail && stored.profile_email === authEmail && !leak.present,
    'Email kontak tercampur dengan email Auth atau profil.');
  });

  await runCase('h. audit update hanya menyimpan nama field', async () => {
    const rows = sql(`SELECT detail FROM public.store_activity_log WHERE store_id='${fixture.store}'
      AND target_id='${cashier.id}' AND action='employee.profile_updated'`);
    const changed = rows.flatMap(({ detail }) => detail?.changed_fields ?? []);
    check(rows.length >= 3 && rows.every(({ detail }) => Object.keys(detail ?? {}).join() === 'changed_fields' &&
      Array.isArray(detail.changed_fields) && detail.changed_fields.every((field) =>
        ['position', 'phone', 'employee_number', 'contact_email'].includes(field))) &&
      changed.includes('contact_email') && changed.includes('phone'), 'Detail audit tidak cocok.');
  });
}

async function cleanup() {
  const errors = [];
  const attempt = async (label, run) => {
    try { await run(); } catch { errors.push(label); }
  };
  for (const signedIn of deviceSessions) {
    await attempt('logout perangkat', () => logoutDeviceSession(signedIn));
    await attempt('binding sesi perangkat', () => remove('registered_device_sessions', {
      session_id: eq(signedIn.id), user_id: eq(signedIn.userId), device_id: eq(fixture.device),
    }));
  }
  await attempt('snapshot bucket QA', async () => {
    for (const row of newQaBuckets()) {
      await attempt('bucket QA baru', () => remove('security_rate_limits',
        Object.fromEntries(Object.entries(row).map(([key, value]) => [key, eq(value)]))));
    }
  });
  const ids = [...employeeIds.keys()];
  const idList = ids.map((id) => `'${id}'`).join(',') || 'NULL';
  const emailList = [...ids.map((id) => `'${internalEmail(id)}'`), contactEmails].join(',');
  const proofList = [...proofIds].map((id) => `'${id}'`).join(',') || 'NULL';
  const deviceSessionIds = deviceSessions.map(({ id }) => `'${id}'`).join(',') || 'NULL';
  const users = sql(`SELECT id, lower(email) AS email, raw_user_meta_data->>'full_name' AS name
    FROM auth.users WHERE lower(email) IN (${emailList})`);
  const userList = users.map(({ id }) => `'${uuid(id)}'`).join(',') || 'NULL';
  const after = operationalRows();
  for (const name of storeChildDeleteOrder) {
    if (JSON.stringify(after[name]) !== JSON.stringify(operationalBaseline[name])) errors.push(name);
  }

  for (const [id, name] of employeeIds) {
    await attempt('karyawan/penugasan', async () => {
      const [row] = sql(`SELECT name, store_id FROM public.employees WHERE id='${id}'`);
      check(!row || (row.name === name && row.store_id === fixture.store), 'Karyawan di luar cakupan uji.');
      await remove('employee_branch_assignments', { employee_id: eq(id), store_id: eq(fixture.store) });
      await remove('employees', { id: eq(id), store_id: eq(fixture.store), name: eq(name) });
      await remove('store_activity_log', { target_id: eq(id), store_id: eq(fixture.store) });
    });
  }
  for (const user of users) {
    await attempt('auth/profil/keanggotaan/PIN', async () => {
      const target = ids.find((id) => internalEmail(id) === user.email);
      const expectedName = target ? employeeIds.get(target) : `${runName} cashier`;
      check(user.name === expectedName, 'Akun Auth di luar cakupan uji.');
      const removed = await admin(`/auth/v1/admin/users/${uuid(user.id)}`, { method: 'DELETE' });
      if (removed.status !== 404) expectOk(removed, 'hapus Auth akun uji');
    });
  }
  for (const id of proofIds) {
    await attempt('bukti PIN', () => remove('pin_proofs', { id: eq(id), user_id: eq(fixture.owner) }));
  }
  if (ownerSession) {
    await attempt('logout Owner', async () => {
      expectOk(await request('/auth/v1/logout?scope=local', {
        method: 'POST', jwt: ownerSession.jwt,
      }), 'logout Owner');
    });
  }
  const [remaining] = sql(`SELECT
    (SELECT count(*) FROM public.employees WHERE id IN (${idList})) AS employees,
    (SELECT count(*) FROM public.employees WHERE id=${ownerTemporaryId ? `'${ownerTemporaryId}'` : 'NULL'})
      AS owner_temporary_employee,
    (SELECT count(*) FROM auth.users WHERE lower(email) IN (${emailList})) AS auth_users,
    (SELECT count(*) FROM public.profiles WHERE id IN (${userList})) AS profiles,
    (SELECT count(*) FROM public.store_members WHERE user_id IN (${userList})) AS store_members,
    (SELECT count(*) FROM public.organization_members WHERE user_id IN (${userList})) AS organization_members,
    (SELECT count(*) FROM public.user_pins WHERE user_id IN (${userList})) AS user_pins,
    (SELECT count(*) FROM public.pin_proofs WHERE id IN (${proofList}) OR user_id IN (${userList})) AS pin_proofs,
    (SELECT count(*) FROM public.employee_branch_assignments WHERE employee_id IN (${idList})) AS assignments,
    (SELECT count(*) FROM public.store_activity_log WHERE store_id='${fixture.store}' AND target_id IN (${idList})) AS audit,
    (SELECT count(*) FROM auth.sessions WHERE id=${ownerSession ? `'${ownerSession.id}'` : 'NULL'}
      OR id IN (${deviceSessionIds}) OR user_id IN (${userList})) AS sessions,
    (SELECT count(*) FROM public.registered_device_sessions WHERE session_id IN (${deviceSessionIds})
      OR user_id IN (${userList})) AS registered_device_sessions`);
  remaining.new_rate_limit_buckets = newQaBuckets().length;
  console.log(`Sisa cleanup ${JSON.stringify(remaining)}`);
  check(errors.length === 0 && Object.values(remaining).every((count) => Number(count) === 0),
    `Cleanup belum bersih (${[...new Set(errors)].join(', ') || 'lihat hitungan sisa'}).`);
}

try {
  fixture = findFixture();
  const credentials = qaCredentials();
  fixture.device = findQaDevice(fixture.store, credentials.deviceToken);
  if (dryRun) {
    console.log('PASS dry-run baca-saja: toko QA, Pemilik, PIN, dan perangkat aktif dengan hash cocok.');
  } else {
    const [schema] = sql(`SELECT EXISTS (SELECT FROM supabase_migrations.schema_migrations
      WHERE version='20261130000000') AS migrated`);
    check(schema.migrated, 'Migration Detail karyawan belum tercatat.');
    getKeys();
    operationalBaseline = operationalRows();
    console.log(`Fixture ${runName}`);
    try {
      await exercise(credentials);
    } finally {
      try {
        await cleanup();
        console.log('PASS i. cleanup fixture QA');
      } catch (error) {
        console.error(error instanceof SmokeError ? error.message : 'Cleanup fixture gagal.');
        process.exitCode = 1;
      }
    }
  }
} catch (error) {
  console.error(`FAIL ${step}: ${error instanceof SmokeError ? error.message : 'Operasi smoke gagal.'}`);
  process.exitCode = 1;
} finally {
  delete process.env[anonKey];
  delete process.env[serviceKey];
}
