// Cleanup residu regresi device-pairing-codes yang terinterupsi.
//
// Mode bawaan baca-saja: membaca hosted dan mencetak kandidat (ID, tipe,
// status, waktu). Tidak ada mutasi tanpa izin tertulis PO:
//   APPROVE_SMOKE_TULIS=1 node hosted_device_pairing_codes_orphan_cleanup.mjs --apply
//
// Cakupan ketat: toko QA "QA Laci Bersama" dan Pemilik QA, hanya baris yang
// dibuat sejak run terinterupsi. Tidak mencetak kode, token, atau hash.
import { execFileSync } from 'node:child_process';
import { createHmac } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const args = process.argv.slice(2);
const apply = args.includes('--apply');
const option = (name) => {
  const hit = args.find((arg) => arg.startsWith(`--${name}=`));
  return hit ? hit.slice(name.length + 3) : undefined;
};
for (const arg of args) {
  if (arg !== '--apply' && !arg.startsWith('--log=') && !arg.startsWith('--run-start=')) {
    console.error(`Argumen tidak dikenal: ${arg}`);
    process.exit(2);
  }
}
if (apply && process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error('DITOLAK: set APPROVE_SMOKE_TULIS=1 setelah approval tertulis PO.');
  process.exit(2);
}

const project = 'yxqfxlcduvbfbfyrpvbg';
const storeName = 'QA Laci Bersama';
const qaDeviceName = 'Perangkat QA Laci Bersama';
const ownerEmail = 'qa-laci-bersama-owner@example.com';
const fixtureMarker = 'h3r_shared_register';
const logPath = option('log') ?? process.env.PAIRING_RUN_LOG ??
  join(process.env.LOCALAPPDATA ?? '', 'Temp', 'opencode', 'h6a-regress', 'device-pairing-codes.log');
const runStartOverride = option('run-start');
const anonKey = 'ETOONG_ORPHAN_ANON_KEY';
const serviceKey = 'ETOONG_ORPHAN_SERVICE_KEY';
const workdir = mkdtempSync(join(tmpdir(), 'etoong-orphan-cleanup-'));
mkdirSync(join(workdir, 'supabase'));
const eq = (value) => `eq.${value}`;
const sqlList = (values) => [...values].map((value) => `'${value}'`).join(',') || 'NULL';

class CleanupError extends Error {}
function check(condition, message) {
  if (!condition) throw new CleanupError(message);
}

function cli(command, failure) {
  try {
    return JSON.parse(execFileSync(process.env.SUPABASE_EXE ?? 'supabase', [
      ...command, '--workdir', workdir,
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 60_000 }));
  } catch {
    throw new CleanupError(failure);
  }
}
const sql = (query) => cli([
  'db', 'query', `--remote=${project}`, '--read-only', '--output-format', 'json', query,
], 'Kueri hosted baca-saja gagal.').rows;

function loadKeys() {
  const rows = cli(['projects', 'api-keys', '--project-ref', project, '-o', 'json'],
    'Kunci proyek tidak dapat dibaca.');
  const anon = rows.find((key) => key.name === 'anon')?.api_key;
  const service = rows.find((key) => key.name === 'service_role')?.api_key;
  check(anon && service, 'Kunci anon atau service_role tidak tersedia.');
  process.env[anonKey] = anon;
  process.env[serviceKey] = service;
}

async function request(path, { method = 'POST', jwt, service = false, body } = {}) {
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
  const text = await response.text();
  let data = null;
  try { data = JSON.parse(text); } catch {}
  return { ok: response.ok, status: response.status, data };
}
function ok(response, label) {
  check(response.ok, `${label}: HTTP ${response.status}`);
  return response.data;
}
const rpc = (jwt, name, body) => request(`/rest/v1/rpc/${name}`, { jwt, body });
const remove = (table, filters) =>
  request(`/rest/v1/${table}?${new URLSearchParams(filters)}`, { method: 'DELETE', service: true });

function ownerPassword() {
  let secret = process.env.H3R_QA_SECRET;
  if (!secret && process.env.LOCALAPPDATA) {
    secret = readFileSync(join(process.env.LOCALAPPDATA, 'Etoong', 'qa', 'h3r_qa_secret'), 'utf8').trim();
  }
  check(/^[A-Za-z0-9_-]{43}$/.test(secret ?? ''), 'Rahasia fixture QA tidak valid.');
  const derive = (label) => createHmac('sha256', Buffer.from(secret, 'base64url'))
    .update(`${project}:${fixtureMarker}:${label}`).digest();
  return `Qa!${derive('owner-password').toString('base64url')}`;
}

function findQa() {
  const [row] = sql(`SELECT s.id AS store, s.owner_id AS owner, s.organization_id AS org
    FROM public.stores s
    JOIN auth.users u ON u.id=s.owner_id
    WHERE s.name='${storeName}' AND u.raw_user_meta_data->>'qa_fixture'='${fixtureMarker}'`);
  check(row, 'Toko QA "QA Laci Bersama" tidak ditemukan.');
  return row;
}

function logBirth() {
  try {
    return statSync(logPath).birthtime.toISOString();
  } catch {
    return null;
  }
}

function resolveRunStart(qa) {
  const logStart = logBirth();
  let dbStart = null;
  if (logStart) {
    const floor = sql(`SELECT (timestamptz '${logStart}' - interval '120 seconds')::text AS t`)[0].t;
    dbStart = sql(`SELECT min(created_at)::text AS first FROM public.device_pairing_codes
      WHERE store_id='${qa.store}' AND created_by='${qa.owner}' AND created_at >= '${floor}'`)[0].first;
  } else {
    dbStart = sql(`SELECT min(created_at)::text AS first FROM public.device_pairing_codes
      WHERE store_id='${qa.store}' AND created_by='${qa.owner}'
        AND created_at >= now() - interval '1 day'`)[0].first;
  }
  const runStart = runStartOverride ?? dbStart ?? logStart;
  check(runStart, 'Waktu mulai run tidak dapat ditentukan. Berikan --run-start=<ISO>.');
  // Login Pemilik terjadi sedikit sebelum kode pertama; pakai awal log bila ada.
  const sessionFloor = logStart ?? sql(
    `SELECT (timestamptz '${runStart}' - interval '120 seconds')::text AS t`)[0].t;
  return { logStart, dbStart, runStart, sessionFloor };
}

function buildPlan(qa, start) {
  const runStart = start.runStart;
  const codes = sql(`SELECT id, created_at::text, CASE
      WHEN consumed_at IS NOT NULL THEN 'used'
      WHEN revoked_at IS NOT NULL THEN 'revoked'
      WHEN expires_at <= now() THEN 'expired'
      ELSE 'active' END AS status
    FROM public.device_pairing_codes
    WHERE store_id='${qa.store}' AND created_by='${qa.owner}' AND created_at >= '${runStart}'
    ORDER BY created_at`);
  const devices = sql(`SELECT d.id, d.created_at::text, d.token_hash
    FROM public.registered_devices d
    WHERE d.store_id='${qa.store}' AND d.created_at >= '${runStart}'
      AND EXISTS (SELECT 1 FROM public.store_activity_log l
        WHERE l.action='device.registered' AND l.store_id=d.store_id
          AND l.target_id=d.id AND l.detail->>'path'='pairing_code')
    ORDER BY d.created_at`);
  const deviceIds = devices.map((row) => row.id);
  const bindings = deviceIds.length ? sql(`SELECT id, session_id, device_id, user_id, created_at::text,
      revoked_at IS NOT NULL AS revoked
    FROM public.registered_device_sessions
    WHERE device_id IN (${sqlList(deviceIds)}) ORDER BY created_at`) : [];
  const deviceSessions = bindings.length ? sql(`SELECT id, user_id, created_at::text
    FROM auth.sessions WHERE id IN (${sqlList(bindings.map((row) => row.session_id))})
    ORDER BY created_at`) : [];
  const ownerSessions = sql(`SELECT id, created_at::text
    FROM auth.sessions WHERE user_id='${qa.owner}' AND created_at >= '${start.sessionFloor}'
    ORDER BY created_at`);
  const [ownerTotal] = sql(`SELECT count(*)::int AS c FROM auth.sessions WHERE user_id='${qa.owner}'`);
  const storeDeviceIds = sql(`SELECT id::text AS id FROM public.registered_devices
    WHERE store_id='${qa.store}'`).map((row) => row.id);
  const buckets = sql(`SELECT kind, key, window_seconds, window_start::text, count
    FROM public.security_rate_limits
    WHERE kind IN ('pair_ip','pair_global','store','device','admin')
      AND window_start + make_interval(secs => window_seconds) > '${runStart}'
      AND (kind IN ('pair_ip','pair_global') OR key='${qa.store}'
        OR key IN (${sqlList(storeDeviceIds)}))
    ORDER BY window_start, kind, key`);
  return {
    codes, devices, bindings, deviceSessions, ownerSessions, ownerTotal: ownerTotal.c, buckets,
  };
}

const maskedKey = (row) => row.kind === 'pair_ip' ? '(hash)' : row.key;

function printPlan(qa, start, plan) {
  console.log('=== Rencana cleanup residu device-pairing-codes (baca-saja) ===');
  console.log(`Toko QA       : ${qa.store}`);
  console.log(`Mulai dari log: ${start.logStart ?? 'tidak ada'}`);
  console.log(`DB terawal    : ${start.dbStart ?? 'tidak ada'}`);
  console.log(`runStart      : ${start.runStart}`);
  console.log('');
  console.log(`Kode pasang (${plan.codes.length}) - ID, status, waktu:`);
  for (const row of plan.codes) console.log(`  ${row.id}  ${row.status}  ${row.created_at}`);
  console.log('');
  console.log(`Perangkat hasil pasang (${plan.devices.length}) - ID, waktu:`);
  for (const row of plan.devices) console.log(`  ${row.id}  ${row.created_at}`);
  console.log('');
  console.log(`Binding perangkat (${plan.bindings.length}) - ID, sesi, perangkat, dicabut:`);
  for (const row of plan.bindings) {
    console.log(`  ${row.id}  sesi=${row.session_id}  perangkat=${row.device_id}  revoked=${row.revoked}`);
  }
  console.log('');
  console.log(`Sesi Auth perangkat (${plan.deviceSessions.length}) - ID, user, waktu:`);
  for (const row of plan.deviceSessions) console.log(`  ${row.id}  user=${row.user_id}  ${row.created_at}`);
  console.log('');
  console.log(`Sesi Auth Pemilik QA sejak run (${plan.ownerSessions.length} dari ${plan.ownerTotal}) - ID, waktu:`);
  for (const row of plan.ownerSessions) console.log(`  ${row.id}  ${row.created_at}`);
  console.log('');
  console.log(`Bucket (${plan.buckets.length}) - kind, kunci, jendela, hit:`);
  for (const row of plan.buckets) {
    const shared = row.kind === 'pair_global' ? '  (bersama, biarkan habis)' : '';
    console.log(`  ${row.kind}  ${maskedKey(row)}  w=${row.window_seconds}s  mulai=${row.window_start}  hit=${row.count}${shared}`);
  }
  console.log('');
  console.log('Tidak ada mutasi. Baseline H5/H6a tidak menyimpan kunci bucket,');
  console.log('jadi kandidat bucket dibatasi ke jendela yang masih terbuka saat runStart.');
  console.log('Minta approval tertulis PO: "approve cleanup residu device-pairing-codes".');
}

async function applyPlan(qa, start, plan) {
  loadKeys();
  console.log('=== Mulai cleanup yang disetujui ===');
  const auth = ok(await request('/auth/v1/token?grant_type=password', {
    body: { email: ownerEmail, password: ownerPassword() },
  }), 'login Pemilik QA');
  const ownerJwt = auth.access_token;
  check(typeof ownerJwt === 'string', 'Sesi Pemilik QA tidak tersedia.');

  for (const row of plan.codes.filter((code) => code.status === 'active')) {
    ok(await rpc(ownerJwt, 'revoke_pairing_code', { p_code_id: row.id }), `cabut kode ${row.id}`);
  }
  console.log(`Kode aktif dicabut: ${plan.codes.filter((code) => code.status === 'active').length}`);

  const [fixtureDevice] = sql(`SELECT id FROM public.registered_devices
    WHERE store_id='${qa.store}' AND name='${qaDeviceName}'`);
  for (const device of plan.devices) {
    const [audit] = sql(`SELECT count(*)::int AS c FROM public.store_activity_log
      WHERE store_id='${qa.store}' AND target_id='${device.id}'
        AND action='device.registered' AND detail->>'path'='pairing_code'`);
    const isFixture = device.id === fixtureDevice?.id;
    console.log(`Perangkat ${device.id}: fixture=${isFixture} audit_pairing_code=${audit.c >= 1}`);
    check(!isFixture, 'Kandidat perangkat adalah perangkat fixture.');
    check(audit.c >= 1, `Audit device.registered path=pairing_code tidak ada untuk ${device.id}.`);
  }
  for (const device of plan.devices) {
    ok(await remove('registered_device_sessions', { device_id: eq(device.id) }), `hapus binding ${device.id}`);
    ok(await remove('registered_devices', {
      id: eq(device.id), store_id: eq(qa.store), token_hash: eq(device.token_hash),
    }), `hapus perangkat ${device.id}`);
  }
  console.log(`Perangkat dihapus: ${plan.devices.length}`);

  if (plan.ownerSessions.length === plan.ownerTotal && plan.ownerTotal > 0) {
    ok(await request('/auth/v1/logout?scope=global', { jwt: ownerJwt }), 'logout global Pemilik QA');
    console.log(`Sesi Auth Pemilik dihapus: ${plan.ownerTotal}`);
  } else {
    console.log(`Sesi Auth Pemilik dilewati: ${plan.ownerSessions.length} kandidat dari ${plan.ownerTotal} total.`);
  }

  let bucketDeleted = 0;
  for (const row of plan.buckets) {
    if (row.kind === 'pair_global') continue;
    ok(await remove('security_rate_limits', {
      kind: eq(row.kind), key: eq(row.key), window_seconds: eq(row.window_seconds),
      window_start: eq(row.window_start),
    }), `hapus bucket ${row.kind}`);
    bucketDeleted++;
  }
  console.log(`Bucket dihapus: ${bucketDeleted} (pair_global dibiarkan)`);

  const [left] = sql(`SELECT
    (SELECT count(*)::int FROM public.device_pairing_codes
      WHERE store_id='${qa.store}' AND consumed_at IS NULL AND revoked_at IS NULL AND expires_at>now()) AS active_codes,
    (SELECT count(*)::int FROM public.registered_devices d
      WHERE d.store_id='${qa.store}' AND d.created_at >= '${start.runStart}'
        AND EXISTS (SELECT 1 FROM public.store_activity_log l
          WHERE l.action='device.registered' AND l.store_id=d.store_id
            AND l.target_id=d.id AND l.detail->>'path'='pairing_code')) AS devices,
    (SELECT count(*)::int FROM auth.sessions WHERE user_id='${qa.owner}') AS owner_sessions,
    (SELECT count(*)::int FROM public.registered_device_sessions
      WHERE device_id IN (${sqlList(plan.devices.map((row) => row.id))})) AS bindings,
    (SELECT count(*)::int FROM public.security_rate_limits
      WHERE kind IN ('pair_ip','store','device','admin')
        AND window_start + make_interval(secs => window_seconds) > '${start.runStart}'
        AND (kind IN ('pair_ip') OR key='${qa.store}'
          OR key IN (SELECT id::text FROM public.registered_devices WHERE store_id='${qa.store}'))) AS buckets`);
  const baselineDevices = sql(`SELECT id FROM public.registered_devices
    WHERE store_id='${qa.store}' AND created_at < '${start.runStart}' AND revoked_at IS NULL
    ORDER BY id`).map((row) => row.id);
  const activeDevices = sql(`SELECT id, name FROM public.registered_devices
    WHERE store_id='${qa.store}' AND revoked_at IS NULL ORDER BY created_at`);
  const activeIds = activeDevices.map((row) => row.id);
  const devicesBaseline = activeIds.length === baselineDevices.length &&
    activeIds.every((id) => baselineDevices.includes(id));
  console.log(`Sisa: ${JSON.stringify(left)}`);
  console.log(`Perangkat aktif QA: ${activeDevices.map((row) => `${row.id} (${row.name})`).join(', ') || 'tidak ada'}`);
  console.log(`Perangkat aktif = baseline: ${devicesBaseline}`);
  const clean = left.active_codes === 0 && left.devices === 0 && left.bindings === 0 &&
    left.owner_sessions === 0 && left.buckets === 0 && devicesBaseline;
  console.log(clean ? 'PASS cleanup residu' : `FAIL cleanup residu ${JSON.stringify(left)}`);
  if (!clean) process.exitCode = 1;
}

try {
  const qa = findQa();
  const start = resolveRunStart(qa);
  const plan = buildPlan(qa, start);
  printPlan(qa, start, plan);
  if (apply) await applyPlan(qa, start, plan);
} catch (error) {
  console.error(`GAGAL: ${error instanceof CleanupError ? error.message : 'Operasi cleanup gagal.'}`);
  process.exitCode = 1;
} finally {
  delete process.env[anonKey];
  delete process.env[serviceKey];
  rmSync(workdir, { recursive: true, force: true });
}