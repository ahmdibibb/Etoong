// Smoke hosted untuk laci terbuka, log aktivitas, dan pemantauan Pemilik:
// list_open_shifts + katalog profiles.whatsapp + list_activity_log.
// DILARANG menjalankan tanpa approval PO dan APPROVE_SMOKE_TULIS=1
// (kecuali --dry-run baca-saja untuk verifikasi pra-smoke).
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash, createHmac, randomBytes, randomUUID } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { isIP } from 'node:net';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { initRunState, readRunState, recordRunState } from './hosted_run_state.mjs';

const project = 'yxqfxlcduvbfbfyrpvbg';
const suite = 'open-shifts-activity-log';
const requiredMigrations = ['20261204000000', '20261205000000', '20261206000000', '20261207000000', '20261208000000', '20261209000000'];
const uuidPattern = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;

if (process.env.SUPABASE_PROJECT_REF && process.env.SUPABASE_PROJECT_REF !== project) {
  console.error(`Ditolak: project ref harus ${project}, bukan ${process.env.SUPABASE_PROJECT_REF}.`);
  process.exit(2);
}

const [mode, ...extraArgs] = process.argv.slice(2);
const dryRun = mode === '--dry-run';
const cleanupId = mode?.startsWith('--cleanup-run=') ? mode.slice(14) : null;
if (extraArgs.length || (mode !== undefined && !dryRun && !uuidPattern.test(cleanupId ?? ''))) {
  console.error(`Penggunaan: node hosted_open_shifts_and_activity_log_smoke_test.mjs [--dry-run|--cleanup-run=<uuid>]`);
  process.exit(2);
}
if (!dryRun && (process.env.APPROVE_SMOKE_TULIS !== '1' || !process.env.LOCALAPPDATA)) {
  console.error(`project_ref=${project}: butuh approval PO dengan APPROVE_SMOKE_TULIS=1 dan LOCALAPPDATA (atau --dry-run baca-saja).`);
  process.exit(2);
}

class SmokeError extends Error {}
const check = (condition, message) => {
  if (!condition) throw new SmokeError(message);
};
const same = (actual, expected, message) => {
  try {
    assert.deepEqual(actual, expected);
  } catch {
    throw new SmokeError(message);
  }
};
const uuid = (value) => {
  check(typeof value === 'string' && uuidPattern.test(value), 'ID fixture atau sesi tidak valid.');
  return value;
};
const literal = (value) => `'${String(value).replaceAll("'", "''")}'`;
const idList = (ids) => ids.map((id) => literal(uuid(id))).join(', ') || 'NULL';
const sha256 = (value) => createHash('sha256').update(value).digest('hex');

const ownerEmail = 'qa-laci-bersama-owner@example.com';
const branchLabels = ['Cabang A', 'Cabang B'];
const plannedLogins = 2;
const loginLimits = { 300: 25, 3600: 300 };
const runId = cleanupId ?? randomUUID();
const prefixOf = (id) => `QA L2L4 ${uuid(id)}`;
console.log(`project_ref=${project}${dryRun ? ' mode=dry-run' : ` run=${runId}`}`);

const workdir = mkdtempSync(join(tmpdir(), 'etoong-l2l4-'));
mkdirSync(join(workdir, 'supabase'));
let interrupted;
let cleaning = false;
let fixture;
let step = 'preflight';
for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, () => {
    if (!interrupted) console.log(`${signal}: berhenti setelah operasi berjalan, lalu cleanup.`);
    interrupted ??= signal;
  });
}

function ensureRunning() {
  if (interrupted && !cleaning) throw new SmokeError('Run dihentikan.');
}

function cli(query, { write = false } = {}) {
  ensureRunning();
  if (write) {
    check(cleaning && !dryRun && process.env.APPROVE_SMOKE_TULIS === '1',
      'SQL tulis hanya untuk cleanup yang disetujui.');
  }
  try {
    console.log(`project_ref=${project} db query ${write ? 'cleanup' : 'read-only'}`);
    const result = spawnSync(process.env.SUPABASE_EXE ?? 'supabase', [
      'db', 'query', `--remote=${project}`, '--workdir', workdir,
      write ? '--yes' : '--read-only', '--output-format', 'json', query,
    ], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
      timeout: 60_000,
      maxBuffer: 16 * 1024 * 1024,
    });
    check(result.status === 0 && result.stderr.split(/\r?\n/)
      .some((line) => line.includes('Target:') && line.includes(project)),
    'Target CLI tidak cocok.');
    return JSON.parse(result.stdout).rows;
  } catch {
    throw new SmokeError(`Kueri ${write ? 'cleanup' : 'baca-saja'} gagal (project_ref=${project}).`);
  }
}

function anonKey() {
  if (process.env.SUPABASE_ANON_KEY) return process.env.SUPABASE_ANON_KEY;
  const result = spawnSync(process.env.SUPABASE_EXE ?? 'supabase', [
    'projects', 'api-keys', '--project-ref', project, '--workdir', workdir, '-o', 'json',
  ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 60_000 });
  check(result.status === 0, 'Gagal membaca SUPABASE_ANON_KEY atau api-keys.');
  const key = JSON.parse(result.stdout).find((row) => row.name === 'anon')?.api_key;
  check(key, 'Kunci anon tidak ditemukan.');
  return key;
}

async function request(path, { jwt, body, anon } = {}) {
  ensureRunning();
  check(!dryRun && process.env.APPROVE_SMOKE_TULIS === '1', 'HTTP tulis belum disetujui.');
  const response = await fetch(`https://${project}.supabase.co${path}`, {
    method: 'POST',
    headers: {
      apikey: anon,
      ...(jwt ? { Authorization: `Bearer ${jwt}` } : {}),
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body ?? {}),
    signal: AbortSignal.timeout(30_000),
  });
  return { ok: response.ok, status: response.status, data: await response.json().catch(() => null) };
}

function ok(response, label) {
  const code = response.data?.code;
  check(response.ok, `${label}: HTTP ${response.status}${/^[A-Z0-9]{5,8}$/.test(code ?? '') ? ` ${code}` : ''}.`);
  return response.data;
}

function record(patch) {
  recordRunState(runId, patch);
  const saved = readRunState(runId);
  for (const [key, value] of Object.entries(patch)) {
    if (Array.isArray(value)) {
      const entries = saved[key].map((item) => JSON.stringify(item));
      check(value.every((item) => entries.includes(JSON.stringify(item))), 'Manifest run gagal disimpan.');
    } else {
      same(saved[key], value, 'Manifest run gagal disimpan.');
    }
  }
}

function credentials() {
  let secret = process.env.H3R_QA_SECRET ?? '';
  if (!secret && process.env.LOCALAPPDATA) {
    try {
      secret = readFileSync(join(process.env.LOCALAPPDATA, 'Etoong', 'qa', 'h3r_qa_secret'), 'utf8').trim();
    } catch {
      secret = '';
    }
  }
  check(/^[A-Za-z0-9_-]{43}$/.test(secret) && Buffer.from(secret, 'base64url').length === 32,
    'Isi H3R_QA_SECRET atau %LOCALAPPDATA%\\Etoong\\qa\\h3r_qa_secret (32 byte base64url).');
  const derive = (label) => createHmac('sha256', Buffer.from(secret, 'base64url'))
    .update(`${project}:h3r_shared_register:${label}`).digest();
  for (let i = 0; ; i++) {
    const pin = String(100000 + derive(`owner:${i}`).readUInt32BE(0) % 900000);
    if (!/^(\d)\1{5}$/.test(pin) && !'0123456789'.includes(pin) && !'9876543210'.includes(pin)) {
      return { password: `Qa!${derive('owner-password').toString('base64url')}`, pin };
    }
  }
}

function findFixture() {
  const rows = cli(`SELECT s.id AS store, s.organization_id AS org, s.owner_id AS owner,
      p.store_id AS owner_store, s.inventory_enabled,
      ARRAY(SELECT version FROM supabase_migrations.schema_migrations
        WHERE version IN (${requiredMigrations.map(literal).join(',')}) ORDER BY version) AS migrated,
      EXISTS (SELECT FROM public.user_pins pin WHERE pin.user_id=s.owner_id AND NOT pin.must_change
        AND (pin.locked_until IS NULL OR pin.locked_until <= now())) AS pin_ready
    FROM public.stores s JOIN auth.users u ON u.id=s.owner_id
    JOIN public.profiles p ON p.id=s.owner_id
    WHERE s.name='QA Laci Bersama' AND s.is_active AND s.onboarding_state='ready'
      AND lower(u.email)=${literal(ownerEmail)} AND u.email_confirmed_at IS NOT NULL
      AND u.raw_user_meta_data->>'qa_fixture'='h3r_shared_register'`);
  check(rows.length === 1, 'Toko QA dan akun Pemilik tidak cocok.');
  const row = rows[0];
  for (const name of ['store', 'org', 'owner']) uuid(row[name]);
  return row;
}

function verifyCatalog() {
  step = 'a. katalog baca-saja';
  const [cols] = cli(`SELECT
    EXISTS (SELECT FROM information_schema.columns
      WHERE table_schema='public' AND table_name='profiles' AND column_name='whatsapp'
        AND data_type='text' AND is_nullable='YES') AS has_whatsapp,
    (SELECT pg_get_constraintdef(c.oid) FROM pg_constraint c
      WHERE c.conrelid='public.profiles'::regclass AND c.conname='profiles_whatsapp_format') AS whatsapp_check;`);
  check(cols?.has_whatsapp === true, 'Kolom public.profiles.whatsapp tidak ditemukan.');
  check(typeof cols.whatsapp_check === 'string' &&
    cols.whatsapp_check.includes('^(08|[+]?62)[0-9]{8,13}$'),
  `CHECK profiles_whatsapp_format tidak sesuai: ${cols?.whatsapp_check}.`);

  const sigs = {
    list_open_shifts: { types: 'uuid[]', anon: false, authenticated: true, service: false },
    list_activity_log: {
      types: 'uuid[], uuid, text[], timestamp with time zone, uuid, integer, text[]',
      anon: false,
      authenticated: true,
      service: false,
    },
    private_normalize_indonesian_phone: { types: 'text', anon: false, authenticated: false, service: false },
  };
  const verifyLogTriggers = !dryRun || fixture.migrated.includes('20261207000000');
  if (verifyLogTriggers) {
    const privateTrigger = { types: '', anon: false, authenticated: false, service: false };
    sigs.private_log_device_login = privateTrigger;
    sigs.private_log_attendance = privateTrigger;
  }
  const procs = cli(`SELECT proname AS name, oidvectortypes(proargtypes) AS types,
      pg_get_userbyid(proowner) AS owner, prosecdef AS definer,
      has_function_privilege('anon', oid, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', oid, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', oid, 'EXECUTE') AS service
    FROM pg_proc WHERE pronamespace='public'::regnamespace
      AND proname IN (${Object.keys(sigs).map(literal).join(',')});`);
  same(procs.map((proc) => proc.name).sort(), Object.keys(sigs).sort(),
    'Fungsi target katalog belum lengkap atau duplikat.');
  for (const proc of procs) {
    const exp = sigs[proc.name];
    check(proc.types === exp.types && proc.owner === 'postgres', `Signature/pemilik ${proc.name} tidak sesuai: ${proc.types}.`);
    if (proc.name !== 'private_normalize_indonesian_phone') check(proc.definer === true, `${proc.name} harus SECURITY DEFINER.`);
    check(proc.anon === exp.anon && proc.authenticated === exp.authenticated && proc.service === exp.service,
      `ACL ${proc.name} keliru (anon=${proc.anon}, auth=${proc.authenticated}, service=${proc.service}).`);
  }
  console.log('PASS a. katalog profiles.whatsapp, CHECK, list_open_shifts, list_activity_log, dan ACL aman');

  if (verifyLogTriggers) {
    step = 'S3. katalog trigger log';
    const triggers = cli(`SELECT t.tgname AS name, c.relname AS relation,
        p.proname AS handler
      FROM pg_trigger t
      JOIN pg_class c ON c.oid=t.tgrelid
      JOIN pg_proc p ON p.oid=t.tgfoid
      WHERE NOT t.tgisinternal AND t.tgenabled IN ('O', 'A')
        AND p.pronamespace='public'::regnamespace
        AND t.tgrelid IN ('public.attendance_records'::regclass, 'public.registered_device_sessions'::regclass)
        AND t.tgname IN ('log_attendance_clock_in', 'log_attendance_clock_out', 'log_device_login')
      ORDER BY t.tgname`);
    same(triggers.map(({ name, relation, handler }) => [name, relation, handler]), [
      ['log_attendance_clock_in', 'attendance_records', 'private_log_attendance'],
      ['log_attendance_clock_out', 'attendance_records', 'private_log_attendance'],
      ['log_device_login', 'registered_device_sessions', 'private_log_device_login'],
    ], 'Trigger log tidak lengkap, tidak aktif, atau terpasang pada tabel/fungsi yang salah.');
    console.log(`PASS ${step} dan fungsi trigger tanpa EXECUTE klien`);
  }
}

function baselineCounts(store) {
  return cli(`SELECT
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(a)::text),'' ORDER BY a.id),''))
      FROM public.store_activity_log a WHERE store_id='${uuid(store)}') AS audit,
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(f)::text),'' ORDER BY f.id),''))
      FROM public.financial_ledger_entries f WHERE store_id='${uuid(store)}') AS ledger`)[0];
}

function remember(auth, userId) {
  const jwt = auth?.access_token;
  check(typeof jwt === 'string' && jwt.split('.').length === 3, 'Respons sesi tidak lengkap.');
  const claims = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
  check(claims.sub === userId, 'Aktor sesi tidak cocok.');
  record({ sessions: [uuid(claims.session_id)] });
  return jwt;
}

function loginBuckets(store, devices, ipKey) {
  return cli(`SELECT kind, key, window_seconds, window_start, count
    FROM public.security_rate_limits WHERE
    (kind='store' AND key=${literal(uuid(store))}) OR
    (kind='device' AND key IN (${idList(devices)})) OR
    (kind='ip' AND key=${ipKey ? literal(ipKey) : 'NULL'})`);
}

function startLoginBudget(store, devices) {
  const ip = process.env.H6B_SMOKE_CLIENT_IP;
  const ipKey = ip ? sha256(`${store}|${ip}`).slice(0, 32) : null;
  const resources = readRunState(runId).resources;
  record({ resources: { ...resources, ipKeys: ipKey ? [ipKey] : [] } });
  const before = loginBuckets(store, devices, ipKey);
  check(before.length === 0, 'Bucket login cabang/perangkat sementara belum kosong.');
  check(plannedLogins < loginLimits[300] && plannedLogins < loginLimits[3600], 'Rencana login melampaui jatah.');
  return ipKey;
}

function verifyLoginBudget(ipKey, store, devices) {
  const rows = loginBuckets(store, devices, ipKey);
  record({ buckets: rows.map(({ count, ...row }) => row) });
  for (const [kind, seconds] of [['store', 300], ['store', 3600], ...(ipKey ? [['ip', 300], ['ip', 3600]] : [])]) {
    const hits = rows.filter((r) => r.kind === kind && r.window_seconds === seconds).reduce((s, r) => s + r.count, 0);
    check(hits === plannedLogins, `Bucket ${kind}/${seconds}: ${hits} hit, diharapkan ${plannedLogins}.`);
  }
  for (const devId of devices) {
    const hits = rows.filter((r) => r.kind === 'device' && r.window_seconds === 300 && r.key === devId)
      .reduce((s, r) => s + r.count, 0);
    check(hits === 1, `Bucket device/300 (${devId}): ${hits} hit, diharapkan 1.`);
  }
}

async function exercise(qa, anon, state) {
  const rpc = (jwt, name, body) => request(`/rest/v1/rpc/${name}`, { jwt, body, anon });
  const edge = (name, body, jwt) => request(`/functions/v1/${name}`, { jwt, body, anon });
  const auth = ok(await request('/auth/v1/token?grant_type=password', {
    body: { email: ownerEmail, password: qa.password }, anon,
  }), 'login Pemilik QA');
  const owner = remember(auth, fixture.owner);

  const city = 'Bandung';
  const province = 'Jawa Barat';
  const createBranch = async (label) => {
    const created = ok(await rpc(owner, 'create_branch', {
      p_name: `${prefixOf(runId)} ${label}`,
      p_address: 'Jalan Uji',
      p_phone: '081200000000',
      p_city: city,
      p_province: province,
      p_business_type: 'other',
      p_inventory_enabled: fixture.inventory_enabled,
    }), `create_branch ${label}`);
    const id = uuid(created.id);
    const saved = readRunState(runId);
    record({ resources: { ...saved.resources, branches: [...saved.resources.branches, id] } });
    return id;
  };
  const switchBranch = (id) => rpc(owner, 'switch_active_branch', { p_store_id: uuid(id) })
    .then((r) => ok(r, 'switch_active_branch'));

  const branchA = await createBranch(branchLabels[0]);
  const branchB = await createBranch(branchLabels[1]);
  await switchBranch(branchA);

  step = 'S2. laci bawaan create_branch';
  const drawers = cli(`SELECT id, store_id, code, name FROM public.registers
    WHERE store_id IN (${idList([branchA, branchB])}) AND code='REG-01'`);
  same(drawers.map(({ store_id, code, name }) => [store_id, code, name]).sort(),
    [branchA, branchB].map((id) => [id, 'REG-01', 'Laci 1']).sort(),
    'Kedua cabang sementara harus memiliki REG-01 bernama Laci 1.');
  const regA1 = uuid(drawers.find((row) => row.store_id === branchA)?.id);
  const regB1 = uuid(drawers.find((row) => row.store_id === branchB)?.id);
  console.log(`PASS ${step} (REG-01, Laci 1)`);

  step = 'fixture perangkat dan pegawai';
  const makeDevice = async (suffix) => {
    const tok = randomBytes(32).toString('base64url');
    const dev = ok(await rpc(owner, 'register_device', {
      p_name: `${prefixOf(runId)} ${suffix}`, p_token_hash: sha256(tok),
    }), `register_device ${suffix}`);
    const id = uuid(dev.device_id);
    record({ devices: [...readRunState(runId).devices, id] });
    return { id, token: tok };
  };
  const devMgr = await makeDevice('dev-mgr');
  const devCash = await makeDevice('dev-cash');
  const deviceIds = [devMgr.id, devCash.id];
  const devToRevoke = await makeDevice('dev-revoke');

  const userIds = {};
  for (const [index, role] of ['manager', 'cashier'].entries()) {
    const empId = state.employees[index];
    const proof = ok(await rpc(owner, 'verify_my_pin', { p_pin: qa.pin, p_purpose: 'reset_pin' }), 'verify_my_pin');
    const saved = readRunState(runId);
    record({ resources: { ...saved.resources, proofs: [...saved.resources.proofs, uuid(proof.proof_id)] } });
    ok(await edge('create-employee', {
      store_id: branchA, employee_id: empId, full_name: `${prefixOf(runId)} ${role}`, role, branch_ids: [branchA],
    }, owner), `create-employee ${role}`);
    const [row] = cli(`SELECT user_id FROM public.employees WHERE id='${empId}' AND store_id='${branchA}'`);
    userIds[role] = uuid(row?.user_id);
  }

  const budget = startLoginBudget(branchA, deviceIds);
  const manager = remember(ok(await edge('device-login', {
    device_token: devMgr.token, employee_id: userIds.manager, pin: '123456',
  }), 'device-login manager'), userIds.manager);
  const cashier = remember(ok(await edge('device-login', {
    device_token: devCash.token, employee_id: userIds.cashier, pin: '123456',
  }), 'device-login cashier'), userIds.cashier);
  verifyLoginBudget(budget, branchA, deviceIds);

  step = 'S1. list_organization_branches';
  const setBranchBActive = async (isActive) => ok(await rpc(owner, 'set_branch_active', {
    p_store_id: branchB, p_is_active: isActive,
  }), 'set_branch_active Cabang B');
  await setBranchBActive(false);
  const branches = ok(await rpc(owner, 'list_organization_branches', {}), 'owner list_organization_branches');
  for (const [id, isActive] of [[branchA, true], [branchB, false]]) {
    const branch = branches.find((row) => row.id === id);
    check(branch?.is_active === isActive && branch.city === city && branch.province === province,
      `Cabang ${id} harus memiliki is_active=${isActive}, city=${city}, province=${province}.`);
  }
  for (const [role, jwt] of [['manager', manager], ['cashier', cashier]]) {
    const denied = await rpc(jwt, 'list_organization_branches', {});
    check(!denied.ok && denied.data?.code === '42501', `${role} harus ditolak dengan 42501.`);
  }
  await setBranchBActive(true);
  console.log(`PASS ${step} (aktif/nonaktif, kota/provinsi, Manajer/Kasir ditolak 42501)`);

  const [originalRegion] = cli(`SELECT province, city FROM public.stores WHERE id='${branchA}'`);
  const legacyProfile = {
    p_store_id: branchA,
    p_name: `${prefixOf(runId)} ${branchLabels[0]}`,
    p_address: 'Jalan Uji',
    p_phone: '081200000000',
    p_business_type: 'other',
    p_inventory_enabled: fixture.inventory_enabled,
  };
  const updateRegion = (jwt, patch = {}) => rpc(jwt, 'update_branch_profile', { ...legacyProfile, ...patch });
  const storedRegion = () => cli(`SELECT province, city FROM public.stores WHERE id='${branchA}'`)[0];
  const verifyRegion = (result, expected) => {
    same({ province: result.province, city: result.city }, expected, 'JSON wilayah tidak cocok.');
    same(storedRegion(), expected, 'Wilayah yang tersimpan tidak cocok.');
  };
  try {
    step = 'S4a. Pemilik menyimpan wilayah';
    const edited = { province: 'Jawa Timur', city: 'Surabaya' };
    verifyRegion(ok(await updateRegion(owner, {
      p_province: edited.province, p_city: edited.city, p_set_region: true,
    }), step), edited);
    console.log(`PASS ${step}`);

    step = 'S4b. klien lama mempertahankan wilayah';
    verifyRegion(ok(await updateRegion(owner), step), edited);
    console.log(`PASS ${step}`);

    step = 'S4c. Pemilik menghapus wilayah';
    const clear = { p_province: null, p_city: null, p_set_region: true };
    verifyRegion(ok(await updateRegion(owner, clear), step), { province: null, city: null });
    console.log(`PASS ${step}`);

    step = 'S4d. kota tanpa provinsi ditolak';
    const invalid = await updateRegion(owner, { ...clear, p_city: edited.city });
    check(!invalid.ok && invalid.data?.code === '22023', 'Wilayah tanpa provinsi harus ditolak 22023.');
    console.log(`PASS ${step}`);

    step = 'S4e. Manajer dan Kasir tidak boleh mengubah wilayah';
    for (const jwt of [manager, cashier]) {
      const denied = await updateRegion(jwt, clear);
      check(!denied.ok && denied.data?.code === '42501', 'Peran non-Pemilik harus ditolak 42501.');
    }
    console.log(`PASS ${step}`);
  } finally {
    const restored = ok(await updateRegion(owner, {
      p_province: originalRegion.province, p_city: originalRegion.city, p_set_region: true,
    }), 'pulihkan wilayah outlet fixture');
    verifyRegion(restored, originalRegion);
    console.log('PASS S4 cleanup wilayah fixture');
  }

  step = 'fixture shift';
  const regA2 = uuid(ok(await rpc(owner, 'create_register', { p_code: 'REG-02', p_name: 'Laci Dua QA' }), 'create_register REG-02').id);

  // Buka shift dengan nominal 0 agar tidak menulis financial_ledger_entries append-only.
  const openShift = async (jwt, regId, key) => {
    const s = ok(await rpc(jwt, 'open_cash_shift_v2', {
      p_register_id: regId, p_opening_cash: 0, p_notes: prefixOf(runId), p_idempotency_key: `${runId}:${key}`,
    }), `open_cash_shift_v2 ${key}`);
    const shiftId = uuid(s.id);
    const saved = readRunState(runId);
    record({ resources: { ...saved.resources, shifts: [...saved.resources.shifts, shiftId] } });
    return shiftId;
  };
  const shiftA1 = await openShift(cashier, regA1, 'open-a1');
  const shiftA2 = await openShift(owner, regA2, 'open-a2');
  const proofClose = ok(await rpc(owner, 'verify_my_pin', { p_pin: qa.pin, p_purpose: 'close_shift' }), 'verify_my_pin close');
  {
    const saved = readRunState(runId);
    record({ resources: { ...saved.resources, proofs: [...saved.resources.proofs, uuid(proofClose.proof_id)] } });
  }
  ok(await rpc(owner, 'close_cash_shift_v3', {
    p_shift_id: shiftA2, p_closing_cash: 0, p_difference_reason: null, p_closing_notes: runId,
    p_idempotency_key: `${runId}:close-a2`, p_manager_override_reason: null,
  }), 'close_cash_shift_v3 a2');

  await switchBranch(branchB);
  const shiftB1 = await openShift(owner, regB1, 'open-b1');

  step = 'b. list_open_shifts';
  const ownerOpen = ok(await rpc(owner, 'list_open_shifts', { p_store_ids: null }), 'owner list_open_shifts');
  const ownerShiftIds = new Set(ownerOpen.map((r) => r.shift_id));
  check(ownerShiftIds.has(shiftA1) && ownerShiftIds.has(shiftB1) && !ownerShiftIds.has(shiftA2),
    'Pemilik harus melihat shiftA1 & shiftB1 dan tidak melihat shiftA2 yang sudah tutup.');
  check(ownerOpen.every((r) => !String(r.opener_name ?? '').includes('@')), 'opener_name mengandung @.');

  const filteredOpen = ok(await rpc(owner, 'list_open_shifts', {
    p_store_ids: [branchA, randomUUID()],
  }), 'owner list_open_shifts filtered');
  same(filteredOpen.map((r) => r.shift_id), [shiftA1], 'Filter p_store_ids atau pengabaian ID asing tidak sesuai.');

  const managerOpen = ok(await rpc(manager, 'list_open_shifts', { p_store_ids: null }), 'manager list_open_shifts');
  check(managerOpen.some((r) => r.shift_id === shiftA1) && managerOpen.every((r) => r.store_id === branchA),
    'Manajer hanya boleh melihat cabang berizin (branchA).');

  const cashierOpen = ok(await rpc(cashier, 'list_open_shifts', { p_store_ids: null }), 'cashier list_open_shifts');
  same(cashierOpen, [], 'Kasir tanpa reports.view/shift.manage harus menerima 0 baris.');

  check(filteredOpen[0]?.is_stale === false, 'Shift yang baru dibuka harus is_stale=false.');
  const [staleDb] = cli(`SELECT cs.id FROM public.cash_shifts cs JOIN public.stores s ON s.id=cs.store_id
    WHERE s.organization_id='${fixture.org}' AND cs.status='open'
      AND (cs.opened_at AT TIME ZONE 'Asia/Jakarta')::date < (now() AT TIME ZONE 'Asia/Jakarta')::date LIMIT 1`);
  if (staleDb) {
    check(ownerOpen.find((r) => r.shift_id === staleDb.id)?.is_stale === true, 'Shift hari sebelumnya Jakarta harus is_stale=true.');
  } else {
    console.log('SKIP b. is_stale=true (hari sebelumnya Asia/Jakarta): tidak ada shift terbuka hari sebelumnya di organisasi QA tanpa memutar jam; dicakup PGlite.');
  }
  console.log('PASS b. list_open_shifts (lintas cabang, izin Manajer, Kasir 0 baris, filter p_store_ids)');

  step = 'c. list_activity_log';
  const bothStores = [branchA, branchB];
  const fullOwner = ok(await rpc(owner, 'list_activity_log', { p_store_ids: bothStores, p_limit: 100 }), 'owner list_activity_log');
  check(fullOwner.some((r) => r.store_id === branchA) && fullOwner.some((r) => r.store_id === branchB),
    'Pemilik harus melihat log dari kedua cabang.');

  const managerLog = ok(await rpc(manager, 'list_activity_log', { p_store_ids: null, p_limit: 100 }), 'manager list_activity_log');
  check(managerLog.length > 0 && managerLog.every((r) => r.store_id === branchA),
    'Manajer hanya boleh melihat log cabang berizin.');

  const cashierLog = ok(await rpc(cashier, 'list_activity_log', { p_store_ids: null }), 'cashier list_activity_log');
  same(cashierLog, [], 'Kasir tanpa reports.view harus menerima 0 baris.');

  const byAction = ok(await rpc(owner, 'list_activity_log', {
    p_store_ids: bothStores, p_actions: ['register.created', 'shift.closed'], p_limit: 50,
  }), 'filter p_actions');
  check(byAction.some((r) => r.action === 'register.created' && r.detail?.code === 'REG-02') &&
    byAction.some((r) => r.action === 'shift.closed') &&
    byAction.every((r) => ['register.created', 'shift.closed'].includes(r.action)),
  'Filter p_actions atau kode kasir pada register.created tidak cocok.');

  const excluded = [
    'branch.created', 'branch.switched', 'device.registered',
    'employee.created', 'employee.pin_set', 'pin.default_created', 'shift.opened',
  ];
  const byExclude = ok(await rpc(owner, 'list_activity_log', {
    p_store_ids: bothStores, p_exclude_actions: excluded, p_limit: 50,
  }), 'filter p_exclude_actions');
  check(byExclude.length >= 2 && byExclude.every((r) => !excluded.includes(r.action)),
    'Filter p_exclude_actions gagal mengecualikan aksi.');

  check(fullOwner.length >= 4, 'Baris log terlalu sedikit untuk uji paginasi keyset.');
  const page1 = ok(await rpc(owner, 'list_activity_log', { p_store_ids: bothStores, p_limit: 2 }), 'keyset page1');
  const page2 = ok(await rpc(owner, 'list_activity_log', {
    p_store_ids: bothStores,
    p_before_created_at: page1.at(-1).created_at,
    p_before_id: page1.at(-1).id,
    p_limit: 2,
  }), 'keyset page2');
  same([...page1, ...page2].map((r) => r.id), fullOwner.slice(0, 4).map((r) => r.id),
    'Paginasi keyset duplikat, melompat, atau urutannya salah.');

  const sensitiveKeys = new Set(['pin', 'pin_hash', 'hash', 'password', 'phone', 'whatsapp', 'email', 'token', 'secret', 'otp']);
  for (const row of fullOwner) {
    check(!String(row.actor_name ?? '').includes('@'), `actor_name mengandung @ pada aksi ${row.action}.`);
    if (row.detail && typeof row.detail === 'object') {
      for (const k of Object.keys(row.detail)) {
        check(!sensitiveKeys.has(k), `Kunci sensitif ${k} bocor pada aksi ${row.action}.`);
        if (k === 'code') check(['register.created', 'register.updated'].includes(row.action), `Kunci code bocor pada aksi ${row.action}.`);
      }
    }
  }
  console.log('PASS c. list_activity_log (lintas cabang, izin Manajer, Kasir 0 baris, filter/exclude, keyset, sanitasi detail)');

  step = 'c2. get_business_overview & roster tanpa Pemilik (K45/K46)';
  const rosterMgr = ok(await edge('device-employees', { device_token: devMgr.token }), 'device-employees K46');
  check(!rosterMgr.employees.some((r) => r.employee_id === fixture.owner),
    'Pemilik masih muncul pada daftar perangkat.');
  check(rosterMgr.employees.some((r) => r.employee_id === userIds.manager && r.can_supervise === true) &&
    rosterMgr.employees.some((r) => r.employee_id === userIds.cashier && r.can_supervise === false),
  'Manajer/Kasir tidak sesuai pada daftar perangkat.');
  const ownerDenied = await edge('device-login', {
    device_token: devMgr.token, employee_id: fixture.owner, pin: qa.pin,
  });
  check(ownerDenied.status === 401 && ownerDenied.data?.error === 'Permintaan masuk ditolak',
    'Login perangkat Pemilik harus ditolak seragam 401.');

  const overviewOwner = ok(await rpc(owner, 'get_business_overview', { p_days: 7 }), 'owner get_business_overview');
  check(overviewOwner.days === 7 && Array.isArray(overviewOwner.stores), 'Struktur get_business_overview tidak valid.');
  const ovA = overviewOwner.stores.find((s) => s.store_id === branchA);
  const ovB = overviewOwner.stores.find((s) => s.store_id === branchB);
  check(ovA && ovB && ovA.open_shift_count >= 1 && ovB.open_shift_count >= 1 &&
    ovA.low_stock_count >= 0 && ovA.daily.length === 7,
  'get_business_overview Pemilik belum memuat cabang aktif atau hitungan tidak valid.');

  const overviewMgr = ok(await rpc(manager, 'get_business_overview', { p_days: 7 }), 'manager get_business_overview');
  check(overviewMgr.stores.length === 1 && overviewMgr.stores[0].store_id === branchA,
    'get_business_overview Manajer harus terbatas pada cabang berizin.');

  const overviewCashier = ok(await rpc(cashier, 'get_business_overview', { p_days: 7 }), 'cashier get_business_overview');
  check(overviewCashier.stores.length === 0 && overviewCashier.totals.net_sales_today === 0,
    'get_business_overview Kasir tanpa reports.view harus kosong.');
  console.log('PASS c2. get_business_overview & K46 roster tanpa Pemilik');

  step = 'c3. Pemilik dengan cabang aktif berbeda mencabut perangkat cabang lain';
  const [active] = cli(`SELECT store_id FROM public.profiles WHERE id='${fixture.owner}'`);
  check(active?.store_id === branchB, 'Cabang aktif Pemilik harus berbeda dari cabang perangkat.');
  const listed = ok(await rpc(owner, 'list_devices', {}), 'list_devices tanpa argumen');
  check(listed.some((d) => d.id === devToRevoke.id && d.store_id === branchA && d.store_name),
    'Daftar perangkat pusat tidak memuat perangkat cabang lain.');
  const revoked = ok(await rpc(owner, 'revoke_device', { p_device_id: devToRevoke.id }), 'revoke_device lintas cabang');
  check(revoked.ok && revoked.sessions_deleted, 'Cabut perangkat lintas cabang gagal.');
  const afterRevoke = ok(await rpc(owner, 'list_devices', { p_store_id: branchA }), 'list_devices cabang A');
  check(!afterRevoke.some((d) => d.id === devToRevoke.id), 'Perangkat yang dicabut masih terdaftar.');
  console.log(`PASS ${step}`);

  step = 'c4. log login/keluar perangkat, riwayat laci dan penggunaan kategori lintas outlet';
  const loginAudit = ok(await rpc(owner, 'list_activity_log', {
    p_store_ids: [branchA], p_actor_id: userIds.cashier, p_actions: ['employee.device_login'],
  }), 'list_activity_log device_login');
  check(loginAudit.some((row) => row.target_id === devCash.id && row.detail?.device_name),
    'Login PIN tidak tercatat di outlet perangkat.');

  ok(await rpc(cashier, 'log_cashier_exit', {}), 'log_cashier_exit sebagai Kasir perangkat');
  ok(await rpc(owner, 'log_cashier_exit', {}), 'log_cashier_exit sebagai Pemilik email');
  const exitAudit = ok(await rpc(owner, 'list_activity_log', {
    p_store_ids: bothStores, p_actions: ['employee.cashier_exit'],
  }), 'list_activity_log cashier_exit');
  same(exitAudit.map((row) => [row.store_id, row.actor_id, row.target_id]),
    [[branchA, userIds.cashier, devCash.id]], 'Hanya sesi perangkat yang harus tercatat saat keluar.');

  const shiftReport = ok(await rpc(owner, 'list_cash_shift_reports', {
    p_store_ids: bothStores,
  }), 'list_cash_shift_reports');
  same(shiftReport.map((row) => row.shift_id).sort(), [shiftA1, shiftA2, shiftB1].sort(),
    'Riwayat harus memuat shift terbuka dan tertutup dari kedua outlet.');
  check(shiftReport.find((row) => row.shift_id === shiftA2)?.closing_cash === 0,
    'Kas akhir snapshot shift tertutup tidak cocok.');
  const usage = ok(await rpc(owner, 'list_product_category_usage', {}), 'list_product_category_usage');
  for (const id of bothStores) {
    check(usage.some((row) => row.store_id === id && row.category_id === null && Number(row.total_product_count) === 0),
      'Statistik kategori kosong harus tersedia di outlet fixture.');
  }
  console.log(`PASS ${step}`);

  step = 'd. signup WhatsApp (SKIP)';
  console.log('SKIP d. signup publik dengan WhatsApp: tidak dijalankan di hosted karena mengirim email konfirmasi dan memakan batas laju Auth (lihat pk06b); kontrak schema/CHECK/trigger dicek pada butir a dan diuji manual di UAT B & Q.');
}

function cleanup() {
  cleaning = true;
  const state = readRunState(runId);
  const { resources } = state;
  check(state.runId === runId && state.suite === suite &&
    resources?.project === project && resources.store === fixture.store &&
    resources.owner === fixture.owner && resources.org === fixture.org,
  'Manifest run tidak cocok dengan fixture Etoong Dev.');

  const names = branchLabels.map((label) => literal(`${prefixOf(runId)} ${label}`)).join(',');
  const branchScope = `organization_id='${fixture.org}' AND owner_id='${fixture.owner}'
    AND id<>'${fixture.store}' AND name IN (${names})`;
  const foundBranches = cli(`SELECT id FROM public.stores WHERE ${branchScope}`).map(({ id }) => uuid(id));
  const branchIds = idList([...new Set([...resources.branches, ...foundBranches])]);
  const deviceNames = ['', ' dev-mgr', ' dev-cash', ' dev-revoke']
    .map((suffix) => literal(`${prefixOf(runId)}${suffix}`)).join(',');
  const foundDevices = cli(`SELECT id FROM public.registered_devices
    WHERE store_id IN (${branchIds}) AND name IN (${deviceNames})`).map(({ id }) => uuid(id));
  const deviceIds = idList([...new Set([...state.devices, ...foundDevices])]);
  const employeeIds = idList(state.employees);
  const emails = state.employees.map((id) => literal(`emp-${uuid(id)}@etoong.internal`)).join(',');
  const userScope = `lower(email) IN (${emails}) AND raw_user_meta_data->>'etoong_internal'='true'
    AND raw_user_meta_data->>'full_name' IN (${['manager', 'cashier']
      .map((role) => literal(`${prefixOf(runId)} ${role}`)).join(',')})`;
  const foundUsers = cli(`SELECT id FROM auth.users WHERE ${userScope}`).map(({ id }) => uuid(id));
  const userIds = idList([...new Set([...resources.users, ...foundUsers])]);
  const sessionIds = idList(state.sessions);
  const proofIds = idList(resources.proofs);
  const ipKeys = resources.ipKeys.map((key) => {
    check(/^[0-9a-f]{32}$/.test(key), 'Identitas bucket tidak valid.');
    return literal(key);
  }).join(',') || 'NULL';
  const bucketScope = `(kind IN ('store','admin') AND key IN (${branchIds}))
    OR (kind IN ('device','device_fail') AND key IN (${deviceIds}))
    OR (kind='ip' AND key IN (${ipKeys}))
    OR (kind='cashier_exit' AND key IN (${userIds}))`;

  cli(`DO $cleanup$
  BEGIN
    IF EXISTS (SELECT FROM public.stores WHERE id IN (${branchIds}) AND NOT (${branchScope}))
      OR EXISTS (SELECT FROM public.registered_devices WHERE id IN (${deviceIds})
        AND NOT (store_id IN (${branchIds}) AND name IN (${deviceNames})))
      OR EXISTS (SELECT FROM auth.users WHERE id IN (${userIds}) AND NOT (${userScope}))
      OR EXISTS (SELECT FROM public.employees WHERE id IN (${employeeIds}) AND NOT (store_id IN (${branchIds})))
    THEN RAISE EXCEPTION 'Fixture cleanup di luar lingkup'; END IF;

    UPDATE public.profiles SET store_id='${fixture.store}'
      WHERE id='${fixture.owner}' AND store_id IN (${branchIds});
    DELETE FROM auth.sessions WHERE id IN (${sessionIds});
    DELETE FROM public.registered_device_sessions WHERE session_id IN (${sessionIds}) OR device_id IN (${deviceIds});
    DELETE FROM public.pin_proofs WHERE id IN (${proofIds}) AND user_id='${fixture.owner}';
    DELETE FROM public.security_rate_limits WHERE ${bucketScope};
    DELETE FROM public.rpc_idempotency WHERE store_id IN (${branchIds});
    DELETE FROM public.cash_shifts WHERE store_id IN (${branchIds});
    DELETE FROM public.employees WHERE id IN (${employeeIds}) AND store_id IN (${branchIds});
    DELETE FROM auth.users WHERE id IN (${userIds}) AND (${userScope});
    DELETE FROM public.registered_devices WHERE id IN (${deviceIds}) AND store_id IN (${branchIds});
    DELETE FROM public.registers WHERE store_id IN (${branchIds});
    DELETE FROM public.stores WHERE id IN (${branchIds}) AND ${branchScope};
  END;
  $cleanup$;`, { write: true });

  const [remaining] = cli(`SELECT
    (SELECT count(*)::int FROM public.stores WHERE ${branchScope}) AS branches,
    (SELECT count(*)::int FROM public.rpc_idempotency WHERE store_id IN (${branchIds})) AS idempotency,
    (SELECT count(*)::int FROM public.cash_shifts WHERE store_id IN (${branchIds})) AS shifts,
    (SELECT count(*)::int FROM public.registers WHERE store_id IN (${branchIds})) AS registers,
    (SELECT count(*)::int FROM public.store_activity_log WHERE store_id IN (${branchIds})) AS audit,
    (SELECT count(*)::int FROM public.financial_ledger_entries WHERE store_id IN (${branchIds})) AS ledger,
    (SELECT count(*)::int FROM public.registered_devices WHERE store_id IN (${branchIds}) OR id IN (${deviceIds})) AS devices,
    (SELECT count(*)::int FROM public.registered_device_sessions
      WHERE session_id IN (${sessionIds}) OR device_id IN (${deviceIds})) AS device_sessions,
    (SELECT count(*)::int FROM public.employees WHERE id IN (${employeeIds}) OR store_id IN (${branchIds})) AS employees,
    (SELECT count(*)::int FROM auth.users WHERE lower(email) IN (${emails})) AS auth_users,
    (SELECT count(*)::int FROM auth.sessions WHERE id IN (${sessionIds}) OR user_id IN (${userIds})) AS auth_sessions,
    (SELECT count(*)::int FROM public.pin_proofs WHERE id IN (${proofIds})) AS pin_proofs,
    (SELECT count(*)::int FROM public.security_rate_limits WHERE ${bucketScope}) AS buckets,
    (SELECT count(*)::int FROM public.profiles WHERE id='${fixture.owner}' AND store_id='${fixture.store}') AS owner_restored`);
  const { owner_restored, ...residue } = remaining;
  console.log(`e. Sisa residu setelah cleanup: ${JSON.stringify(residue)}; owner_restored=${owner_restored}; bucket IP tanpa H6B_SMOKE_CLIENT_IP kedaluwarsa otomatis.`);
  check(owner_restored === 1 && Object.values(residue).every((value) => value === 0), 'Cleanup belum bersih.');
  same(baselineCounts(fixture.store), resources.baseline, 'Audit atau ledger toko QA permanen berubah.');
  console.log('PASS e. cleanup fixture bersih dan baseline toko QA permanen utuh');
}

try {
  fixture = findFixture();
  if (cleanupId) {
    step = 'cleanup ulang';
    cleanup();
  } else {
    verifyCatalog();
    check(fixture.pin_ready && fixture.owner_store === fixture.store, 'Toko aktif atau PIN Pemilik QA belum siap.');
    if (dryRun) {
      console.log(`PASS dry-run baca-saja: migrated=${JSON.stringify(fixture.migrated)}.`);
    } else {
      same(fixture.migrated, requiredMigrations, 'Migration pemantauan Pemilik dan prasyaratnya belum lengkap di hosted.');
      const qa = credentials();
      const anon = anonKey();
      const baseline = baselineCounts(fixture.store);
      initRunState({ runId, suite, startedAt: new Date().toISOString() });
      record({
        employees: Array.from({ length: 2 }, () => randomUUID()),
        resources: {
          project, store: fixture.store, org: fixture.org, owner: fixture.owner, baseline,
          branches: [], proofs: [], shifts: [], ipKeys: [], users: [],
        },
      });
      let exerciseErr;
      try {
        await exercise(qa, anon, readRunState(runId));
      } catch (error) {
        exerciseErr = error;
        throw error;
      } finally {
        try {
          cleanup();
        } catch (error) {
          console.error(`Cleanup dapat diulang dengan --cleanup-run=${runId}.`);
          if (exerciseErr) {
            console.error(`Cleanup error: ${error instanceof SmokeError ? error.message : 'gagal'}`);
          } else {
            throw error;
          }
        }
      }
    }
  }
} catch (error) {
  console.error(`FAIL ${step}: ${error instanceof SmokeError ? error.message : 'operasi tidak selesai'}`);
  process.exitCode = 1;
} finally {
  rmSync(workdir, { recursive: true, force: true });
  if (interrupted) process.exitCode = interrupted === 'SIGINT' ? 130 : 143;
}
