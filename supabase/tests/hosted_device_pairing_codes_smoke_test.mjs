// Smoke tulis hosted device-pairing-codes (H5).
//
// Suite ini butuh ~40 menit dan menunggu beberapa jendela pairing. Jalankan di
// latar belakang dengan batas waktu panjang, bukan lewat perintah interaktif
// berbatas waktu. Setiap ID yang dibuat dicatat ke
// %LOCALAPPDATA%\Etoong\qa\runs\<runId>.json (tanpa kode/token) agar residu
// dapat dibersihkan bila run terinterupsi:
//   APPROVE_SMOKE_TULIS=1 node hosted_device_pairing_codes_smoke_test.mjs --cleanup-run=<runId>
// SIGINT/SIGTERM menjalankan cleanup sebelum keluar.
import { execFileSync } from 'node:child_process';
import { createHash, createHmac, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as wait } from 'node:timers/promises';
import { isDeepStrictEqual } from 'node:util';
import { bucketId, newPairIpKeys, windowSeconds } from './device_pairing_bucket_filter.mjs';
import { initRunState, readRunState, recordRunState } from './hosted_run_state.mjs';

const args = process.argv.slice(2);
const cleanupRunId = args.find((arg) => arg.startsWith('--cleanup-run='))?.slice('--cleanup-run='.length);
const dryRun = args.length === 1 && args[0] === '--dry-run';
if (cleanupRunId) {
  if (args.length !== 1 || process.env.APPROVE_SMOKE_TULIS !== '1') {
    console.error('Mode --cleanup-run=<runId> butuh APPROVE_SMOKE_TULIS=1 dan tanpa argumen lain.');
    process.exit(2);
  }
} else if (!dryRun && (args.length || process.env.APPROVE_SMOKE_TULIS !== '1')) {
  console.error('Jalankan dengan --dry-run atau setelah persetujuan PO dengan APPROVE_SMOKE_TULIS=1.');
  process.exit(2);
}
const runId = randomUUID();

const project = 'yxqfxlcduvbfbfyrpvbg';
const ownerEmail = 'qa-laci-bersama-owner@example.com';
const version = '20261201000000';
const anonKey = 'ETOONG_PAIR_SMOKE_ANON_KEY';
const serviceKey = 'ETOONG_PAIR_SMOKE_SERVICE_KEY';
const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const invalidBody = '{"error":"Kode pasang tidak valid atau sudah tidak berlaku"}';
const passwordGuard = 'Masuk ulang dengan kata sandi';
const workdir = mkdtempSync(join(tmpdir(), 'etoong-pairing-smoke-'));
mkdirSync(join(workdir, 'supabase'));
const sessions = [];
const issued = new Set();
const tokens = new Set();
let fixture, owner, runStarted, bucketBaseline, pairBaseline, lastPairWindow;
let step = 'preflight';
let pairRequests = 0;
let windowWaits = 0;
let runBegan = 0;

class SmokeError extends Error {}
function check(condition, message) {
  if (!condition) throw new SmokeError(message);
}
function uuid(value) {
  check(/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(value), 'ID hosted tidak valid.');
  return value;
}
const digest = (value) => createHash('sha256').update(value).digest('hex');
const sqlList = (values) => [...values].map((value) => `'${value}'`).join(',') || 'NULL';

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

function loadKeys() {
  const rows = cli(['projects', 'api-keys', '--project-ref', project, '-o', 'json'],
    'Kunci proyek tidak dapat dibaca.');
  const anon = rows.find((key) => key.name === 'anon')?.api_key;
  const service = rows.find((key) => key.name === 'service_role')?.api_key;
  check(anon && service, 'Kunci anon atau service_role tidak tersedia.');
  process.env[anonKey] = anon;
  process.env[serviceKey] = service;
}

async function request(path, { method = 'POST', body, raw, actor, service = false, headers = {} } = {}) {
  const key = process.env[service ? serviceKey : anonKey];
  const jwt = actor?.jwt ?? (service ? key : undefined);
  const payload = raw ?? (body === undefined ? undefined : JSON.stringify(body));
  const response = await fetch(`https://${project}.supabase.co${path}`, {
    method,
    headers: {
      apikey: key,
      ...(jwt ? { Authorization: `Bearer ${jwt}` } : {}),
      ...(payload === undefined ? {} : { 'Content-Type': 'application/json' }),
      Prefer: 'return=representation',
      ...headers,
    },
    body: payload,
    signal: AbortSignal.timeout(30_000),
  });
  const text = await response.text();
  let data = null;
  try { data = JSON.parse(text); } catch {}
  return { status: response.status, ok: response.ok, retry: response.headers.get('Retry-After'), text, data };
}
function ok(response, label) {
  check(response.ok, `${label}: HTTP ${response.status}`);
  return response.data;
}
const rpc = (actor, name, body) => request(`/rest/v1/rpc/${name}`, { actor, body });
const edge = (name, body) => request(`/functions/v1/${name}`, { body });
const eq = (value) => `eq.${value}`;
const remove = (table, filters) => request(`/rest/v1/${table}?${new URLSearchParams(filters)}`,
  { method: 'DELETE', service: true });

function credentials() {
  let secret = process.env.H3R_QA_SECRET;
  if (!secret && process.env.LOCALAPPDATA) {
    secret = readFileSync(join(process.env.LOCALAPPDATA, 'Etoong', 'qa', 'h3r_qa_secret'), 'utf8').trim();
  }
  check(/^[A-Za-z0-9_-]{43}$/.test(secret ?? ''), 'Rahasia fixture QA tidak valid.');
  const derive = (label) => createHmac('sha256', Buffer.from(secret, 'base64url'))
    .update(`${project}:h3r_shared_register:${label}`).digest();
  const pin = (label) => {
    for (let i = 0; ; i++) {
      const value = String(100000 + derive(`${label}:${i}`).readUInt32BE(0) % 900000);
      if (!/^(\d)\1{5}$/.test(value) && !'0123456789'.includes(value) && !'9876543210'.includes(value)) {
        return value;
      }
    }
  };
  return {
    password: `Qa!${derive('owner-password').toString('base64url')}`,
    ownerPin: pin('owner'), cashierPin: pin('Kasir A'),
    token: derive('device').toString('base64url'),
  };
}

function findFixture(token) {
  // `db query` memakai peran baca-saja tanpa EXECUTE fungsi privat, jadi peran
  // dibuktikan lewat kolom pemilik toko dan keanggotaan, bukan RPC.
  const rows = sql(`SELECT s.id AS store, u.id AS owner, e.user_id AS cashier, d.id AS device,
      EXISTS (SELECT FROM supabase_migrations.schema_migrations WHERE version='${version}') AS migrated
    FROM public.stores s
    JOIN auth.users u ON u.id=s.owner_id
    JOIN public.employees e ON e.store_id=s.id AND e.name='Kasir A QA Laci Bersama' AND e.is_active
    JOIN public.store_members sm ON sm.store_id=s.id AND sm.user_id=e.user_id
      AND sm.role='cashier' AND sm.is_active
    JOIN public.registered_devices d ON d.store_id=s.id AND d.name='Perangkat QA Laci Bersama'
      AND d.revoked_at IS NULL AND d.token_hash='${digest(token)}'
    WHERE s.name='QA Laci Bersama' AND s.is_active AND s.onboarding_state='ready'
      AND lower(u.email)='${ownerEmail}' AND u.email_confirmed_at IS NOT NULL
      AND u.raw_user_meta_data->>'qa_fixture'='h3r_shared_register'
      AND (SELECT count(*) FROM public.user_pins p WHERE p.user_id IN (u.id,e.user_id)
        AND NOT p.must_change AND (p.locked_until IS NULL OR p.locked_until <= now()))=2`);
  check(rows.length === 1, 'Toko, aktor, PIN siap, atau hash perangkat QA tidak cocok.');
  const { store, owner, cashier, device, migrated } = rows[0];
  return { store: uuid(store), owner: uuid(owner), cashier: uuid(cashier), device: uuid(device), migrated };
}

function remember(auth, user, device = null) {
  const jwt = auth?.access_token;
  check(typeof jwt === 'string' && jwt.split('.').length === 3, 'Sesi QA tidak tersedia.');
  const claims = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
  check(claims.sub === user, 'Sesi QA tidak cocok dengan aktor.');
  const session = {
    jwt, user, device, id: uuid(claims.session_id), amr: claims.amr ?? [],
    refreshToken: typeof auth?.refresh_token === 'string' ? auth.refresh_token : null,
    closed: false,
  };
  sessions.push(session);
  recordRunState(runId, { sessions: [session.id] });
  return session;
}

function claimsOf(jwt) {
  return JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
}

async function refreshOwner() {
  check(owner?.refreshToken, 'Refresh token Pemilik tidak tersedia.');
  const sub = owner.user;
  const auth = ok(await request('/auth/v1/token?grant_type=refresh_token',
    { body: { refresh_token: owner.refreshToken } }), 'refresh sesi Pemilik');
  check(typeof auth?.access_token === 'string' && auth.access_token.split('.').length === 3 &&
    claimsOf(auth.access_token).sub === sub, 'Subjek berubah setelah refresh sesi Pemilik.');
  check(typeof auth?.refresh_token === 'string', 'Refresh token baru tidak diterbitkan.');
  owner.jwt = auth.access_token;
  owner.refreshToken = auth.refresh_token;
  return owner;
}

async function closeSession(actor, label) {
  if (!actor || actor.closed) return;
  const [row] = sql(`SELECT EXISTS (SELECT FROM auth.sessions
    WHERE id='${actor.id}' AND user_id='${actor.user}') AS present`);
  if (row.present) ok(await request('/auth/v1/logout?scope=local', { actor }), `logout ${label}`);
  if (actor.device) {
    ok(await remove('registered_device_sessions', {
      session_id: eq(actor.id), device_id: eq(actor.device), user_id: eq(actor.user),
    }), `hapus binding ${label}`);
  }
  actor.closed = true;
}

async function deviceLogin(user, pin, token) {
  const auth = ok(await edge('device-login', { device_token: token, employee_id: user, pin }), 'device-login QA');
  const actor = remember(auth, user, fixture.device);
  const [binding] = sql(`SELECT EXISTS (SELECT FROM public.registered_device_sessions
    WHERE session_id='${actor.id}' AND device_id='${fixture.device}' AND user_id='${user}'
      AND revoked_at IS NULL) AS active`);
  check(auth.store_id === fixture.store && !auth.must_change_pin && binding.active &&
    !actor.amr.some((entry) => entry.method === 'password'), 'Sesi perangkat QA tidak valid.');
  return actor;
}

const storeBody = () => ({ p_store_id: fixture.store });
const create = (actor) => rpc(actor, 'create_pairing_code', storeBody());
const list = (actor) => rpc(actor, 'list_pairing_codes', storeBody());
const revoke = (actor, id) => rpc(actor, 'revoke_pairing_code', { p_code_id: id });
function denied(response, code, message) {
  check(!response.ok && response.data?.code === code && response.data?.message === message,
    `Guard tidak cocok: ${message} (HTTP ${response.status}).`);
}
async function issue() {
  const started = Date.now();
  const row = ok(await create(owner), 'create_pairing_code');
  const codeId = uuid(row?.id);
  issued.add(codeId);
  recordRunState(runId, { codes: [codeId] });
  const expires = Date.parse(row.expires_at) - started;
  check(row.store_id === fixture.store && /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{3}-[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{3}$/.test(row.code)
    && Math.abs(expires - 48 * 3600_000) < 120_000, 'Format atau masa berlaku kode tidak cocok.');
  return row;
}

const audit = (target) => sql(`SELECT action, detail FROM public.store_activity_log
  WHERE store_id='${fixture.store}' AND target_id='${uuid(target)}'`);
const auditsOf = (id, action) => audit(id).filter((row) => row.action === action);
const pass = (label) => console.log(`PASS ${label}`);

async function pairing(raw, headers) {
  pairRequests++;
  return request('/functions/v1/device-pair', { raw, headers });
}
const redeem = (code, tokenHash) => pairing(JSON.stringify({ code, device_token_hash: tokenHash }));
function invalid(response) {
  check(response.status === 400 && response.text === invalidBody,
    `Penolakan kode tidak seragam (HTTP ${response.status}).`);
}
function newToken() {
  const token = randomBytes(32).toString('base64url');
  tokens.add(digest(token));
  return token;
}
const devices = () => sql(`SELECT id, name, token_hash FROM public.registered_devices
  WHERE store_id='${fixture.store}' AND token_hash IN (${sqlList(tokens)})`);

function checkPaired(response, codeId, token) {
  const row = ok(response, 'device-pair');
  const id = uuid(row?.device_id);
  recordRunState(runId, { devices: [id] });
  const device = devices().find((device) => device.id === id);
  const registered = auditsOf(id, 'device.registered');
  const consumed = auditsOf(codeId, 'pairing_code.consumed');
  check(response.status === 200 && row.store_id === fixture.store && /^Perangkat [1-9]\d* · .+/.test(row.name) &&
    device?.name === row.name && device.token_hash === digest(token), 'Perangkat hasil tukar tidak cocok.');
  check(registered.length === 1 && registered[0].detail?.path === 'pairing_code' &&
    consumed.length === 1 && consumed[0].detail?.device_id === id, 'Audit hasil tukar tidak tunggal atau keliru.');
}

const sharedBuckets = () => sql(`SELECT kind,key,window_seconds,window_start,count
  FROM public.security_rate_limits WHERE kind IN ('ip','pair_ip','pair_global')`);
const bucketCounts = (rows) => new Map(rows.map((row) => [bucketId(row), row.count]));
const qaBuckets = () => sql(`SELECT kind,key,window_seconds,window_start,count
  FROM public.security_rate_limits WHERE (kind IN ('store','admin') AND key='${fixture.store}')
    OR (kind IN ('device','device_fail') AND (key='${fixture.device}' OR
      split_part(key,':',1) IN (SELECT id::text FROM public.registered_devices
        WHERE store_id='${fixture.store}' AND token_hash IN (${sqlList(tokens)}))))`);

function recordBuckets() {
  if (!bucketBaseline || !pairBaseline) return;
  const rows = [
    ...qaBuckets().filter((row) => !bucketBaseline.has(bucketId(row))),
    ...sharedBuckets().filter((row) => !pairBaseline.has(bucketId(row))),
  ];
  recordRunState(runId, {
    buckets: rows.map(({ kind, key, window_seconds, window_start }) =>
      ({ kind, key, window_seconds, window_start })),
  });
}

function windowState() {
  const [row] = sql(`WITH clock AS (
    SELECT extract(epoch FROM clock_timestamp())::double precision AS t
  ) SELECT floor(t/${windowSeconds})::int AS slot,
    (floor(t/${windowSeconds})+1)*${windowSeconds}-t AS remaining,
    coalesce((SELECT count FROM public.security_rate_limits WHERE kind='pair_global' AND key='global'
      AND window_seconds=${windowSeconds}
      AND window_start=to_timestamp(floor(t/${windowSeconds})*${windowSeconds})),0) AS hits FROM clock`);
  return row;
}

async function pairGroup(label, count, exercise) {
  await refreshOwner();
  let current = windowState();
  if (current.slot === lastPairWindow || current.hits !== 0 || current.remaining < 180) {
    console.log(`Menunggu jendela pairing berikutnya: ${label}.`);
    windowWaits++;
    await wait(Math.ceil(current.remaining * 1000) + 2000);
    current = windowState();
  }
  check(current.slot !== lastPairWindow && current.hits === 0 && current.remaining >= 180,
    `Jendela pairing tidak tersedia: ${label}.`);
  lastPairWindow = current.slot;
  await exercise(current.slot);
  const after = windowState();
  check(after.slot === current.slot && after.hits === count, `Jendela atau hit global berubah: ${label}.`);
  console.log(`pair_global ${label}: ${after.hits} hit.`);
  recordBuckets();
}

async function exercise({ password, ownerPin, cashierPin, token }) {
  const [preflight] = sql(`SELECT
    clock_timestamp() AS started_at,
    EXISTS (SELECT FROM public.device_pairing_codes WHERE store_id='${fixture.store}'
      AND consumed_at IS NULL AND revoked_at IS NULL AND expires_at>now()) AS has_codes,
    EXISTS (SELECT FROM public.registered_device_sessions d JOIN auth.sessions a ON a.id=d.session_id
      WHERE d.device_id='${fixture.device}' AND d.revoked_at IS NULL) AS has_session,
    coalesce((SELECT count FROM public.security_rate_limits WHERE kind='admin' AND key='${fixture.store}'
      AND window_seconds=3600 AND window_start=to_timestamp(floor(extract(epoch FROM now())/3600)*3600)),0)
      AS admin_hits`);
  check(!preflight.has_codes && !preflight.has_session && preflight.admin_hits <= 4,
    'Fixture QA sedang dipakai atau jatah admin tidak cukup.');
  runStarted = new Date(preflight.started_at).toISOString();
  initRunState({ runId, suite: 'device-pairing-codes', startedAt: runStarted });
  bucketBaseline = bucketCounts(qaBuckets());
  pairBaseline = bucketCounts(sharedBuckets());

  owner = remember(ok(await request('/auth/v1/token?grant_type=password',
    { body: { email: ownerEmail, password } }), 'login password Pemilik QA'), fixture.owner);
  check(owner.amr.some(({ method, timestamp }) =>
    method === 'password' && Math.abs(Date.now() / 1000 - timestamp) <= 300), 'Klaim password tidak segar.');

  step = 'a. buat, list, dan penyimpanan kode';
  const first = await issue();
  const listed = ok(await list(owner), 'list_pairing_codes');
  const [stored] = sql(`SELECT to_jsonb(c) AS row FROM public.device_pairing_codes c
    WHERE id='${first.id}' AND store_id='${fixture.store}'`);
  const normalized = first.code.replace('-', '');
  const persisted = JSON.stringify([stored?.row, audit(first.id), listed]);
  check(listed.length === 1 && listed[0].id === first.id &&
    Object.keys(listed[0]).sort().join(',') === 'created_at,expires_at,id' &&
    stored?.row?.code_hash === digest(normalized) && !persisted.includes(first.code) &&
    !persisted.includes(normalized), 'List, hash, atau penyimpanan kode tidak cocok.');
  pass(step);

  step = 'b. Pemilik tidak dapat masuk perangkat (K46)';
  const ownerDevice = await edge('device-login', {
    device_token: token, employee_id: fixture.owner, pin: ownerPin,
  });
  check(ownerDevice.status === 401 && ownerDevice.data?.error === 'Permintaan masuk ditolak',
    'Login perangkat Pemilik harus ditolak seragam 401 (K46).');
  const [ownerSession] = sql(`SELECT count(*)::int AS c FROM public.registered_device_sessions
    WHERE user_id='${fixture.owner}' AND device_id='${fixture.device}' AND revoked_at IS NULL`);
  check(ownerSession.c === 0, 'Sesi perangkat Pemilik tidak boleh tercatat (K46).');
  pass(step);

  step = 'c. Kasir sesi perangkat ditolak';
  const cashier = await deviceLogin(fixture.cashier, cashierPin, token);
  denied(await create(cashier), '42501', passwordGuard);
  denied(await list(cashier), '42501', 'Hanya Pemilik yang boleh melihat kode pasang');
  denied(await revoke(cashier, first.id), '42501', 'Kode pasang tidak dapat dicabut');
  pass(step);

  await closeSession(cashier, 'Kasir sesi perangkat');

  step = 'd. lima kode aktif';
  const pool = [first];
  for (let i = 0; i < 4; i++) pool.push(await issue());
  check(ok(await list(owner), 'list lima kode').length === 5, 'Daftar tidak memuat lima kode.');
  denied(await create(owner), '23514', 'Maksimal 5 kode pasang aktif');
  pass(step);

  step = 'e. cabut idempoten';
  for (let i = 0; i < 2; i++) {
    check(ok(await revoke(owner, first.id), 'revoke_pairing_code')?.ok === true, 'Pencabutan gagal.');
  }
  check(auditsOf(first.id, 'pairing_code.revoked').length === 1 &&
    !ok(await list(owner), 'list setelah cabut').some(({ id }) => id === first.id),
  'Pencabutan tidak idempoten.');
  const replacement = await issue();
  const active = ok(await list(owner), 'list kode pengganti');
  check(active.length === 5 && active.some(({ id }) => id === replacement.id), 'Slot kode tidak tersedia lagi.');
  const adminHits = qaBuckets().filter((row) => row.kind === 'admin').reduce((total, row) =>
    total + row.count - (bucketBaseline.get(bucketId(row)) ?? 0), 0);
  console.log(`Admin QA: ${adminHits}/10 hit baru (6 create, 0 register_device).`);
  check(adminHits === 6, 'Hit admin tidak cocok.');

  const [, valid, race, duplicate] = pool;
  const rawToken = newToken();
  await pairGroup('e/f/h', 4, async () => {
    invalid(await redeem(first.code, digest(newToken())));
    pass(step);

    step = 'f. tukar kode dan baca roster cabang';
    checkPaired(await redeem(valid.code.toLowerCase().replace('-', ' '), digest(rawToken)), valid.id, rawToken);
    const roster = ok(await edge('device-employees', { device_token: rawToken }), 'device-employees');
    const reference = ok(await edge('device-employees', { device_token: token }), 'roster perangkat QA');
    const names = ({ employees }) => employees.map(({ employee_id, name }) => `${employee_id}:${name}`).sort();
    check(roster.store_id === fixture.store && reference.store_id === fixture.store &&
      roster.employees.some((row) => row.employee_id === fixture.cashier && row.name === 'Kasir A QA Laci Bersama') &&
      isDeepStrictEqual(names(roster), names(reference)), 'Roster tidak cocok dengan cabang QA.');
    pass(step);

    step = 'h. dua penukaran serentak';
    const pairTokens = [newToken(), newToken()];
    const attempts = await Promise.allSettled(pairTokens.map((raw) => redeem(race.code, digest(raw))));
    check(attempts.every(({ status }) => status === 'fulfilled'), 'Respons penukaran serentak tidak lengkap.');
    const results = attempts.map(({ value }) => value);
    const winner = results.findIndex(({ status }) => status === 200);
    check(winner >= 0, 'Tidak ada penukaran serentak yang berhasil.');
    invalid(results[1 - winner]);
    checkPaired(results[winner], race.id, pairTokens[winner]);
    check(devices().filter((row) => pairTokens.some((raw) => digest(raw) === row.token_hash)).length === 1,
      'Penukaran serentak menyisakan lebih dari satu perangkat.');
    pass(step);
  });

  step = 'g. penolakan seragam';
  const wrong = Array.from({ length: 6 }, () => alphabet[randomInt(alphabet.length)]).join('');
  check(sql(`SELECT id FROM public.device_pairing_codes WHERE code_hash='${digest(wrong)}'`).length === 0,
    'Kode negatif kebetulan ada; hentikan smoke.');
  await pairGroup('g', 5, async () => {
    const hash = digest(newToken());
    invalid(await redeem(valid.code, hash));
    invalid(await redeem(wrong, hash));
    invalid(await redeem('invalid-format', hash));
    invalid(await pairing('{'));
    invalid(await redeem(duplicate.code, digest(token)));
    check(ok(await list(owner), 'list sesudah penolakan').some(({ id }) => id === duplicate.id) &&
      auditsOf(duplicate.id, 'pairing_code.consumed').length === 0 && devices().length === 2,
    'Penolakan mengubah kode aktif atau membuat perangkat tambahan.');
    pass(step);
  });
  step = 'i. X-Forwarded-For palsu';
  const spoofBody = JSON.stringify({ code: 'invalid-format', device_token_hash: '0'.repeat(64) });
  await pairGroup('i', 3, async (slot) => {
    invalid(await pairing(spoofBody));
    invalid(await pairing(spoofBody, { 'X-Forwarded-For': '203.0.113.10' }));
    invalid(await pairing(spoofBody, { 'X-Forwarded-For': '198.51.100.20' }));
    const newKeys = newPairIpKeys(sharedBuckets(), pairBaseline, slot);
    if (newKeys.length === 1 && newKeys[0].count === 3) {
      pass('i. gateway menormalkan X-Forwarded-For menjadi satu kunci');
    } else if (newKeys.length > 1) {
      console.log('TEMUAN KEAMANAN: X-Forwarded-For dapat dipalsukan');
      pass('i. X-Forwarded-For terpecah menjadi beberapa kunci');
    } else {
      check(false, `Bucket pair_ip tak terduga: ${newKeys.length} kunci, hitungan ${newKeys[0]?.count}.`);
    }
  });

  step = 'j. batas IP';
  await pairGroup('j', 6, async () => {
    const hash = digest(newToken());
    for (let i = 0; i < 5; i++) invalid(await redeem('invalid-format', hash));
    const response = await redeem('invalid-format', hash);
    const retry = response.data?.retry_after;
    check(response.status === 429 && Number.isInteger(retry) && retry > 0 && retry <= 900 &&
      response.retry === String(retry), 'HTTP 429, retry_after, atau Retry-After tidak cocok.');
    pass(step);
  });
}

async function cleanup() {
  const errors = [];
  recordBuckets();
  const attempt = async (label, run) => {
    try { await run(); } catch { errors.push(label); }
  };
  if (owner) await attempt('refresh Owner sebelum cleanup', refreshOwner);
  await attempt('temukan kode run', async () => {
    // A create can commit even when the client does not receive its response.
    for (const { id } of sql(`SELECT id FROM public.device_pairing_codes WHERE store_id='${fixture.store}'
      AND created_by IN ('${fixture.owner}','${fixture.cashier}') AND created_at>='${runStarted}'`)) {
      issued.add(uuid(id));
    }
  });
  const targetIds = new Set(issued);
  if (owner) {
    await attempt('cabut kode aktif', async () => {
      for (const { id } of ok(await list(owner), 'list cleanup')) {
        if (!issued.has(id)) continue;
        await attempt('cabut kode run', async () =>
          check(ok(await revoke(owner, id), 'revoke cleanup')?.ok === true, 'Pencabutan cleanup gagal.'));
      }
    });
  }

  for (const actor of [...sessions].reverse()) {
    if (actor.closed) continue;
    await attempt('logout sesi', () => closeSession(actor, 'sesi QA'));
  }

  for (const row of qaBuckets()) {
    if (row.kind === 'admin' || bucketBaseline.has(bucketId(row))) continue;
    const { kind, key, window_seconds, window_start, count } = row;
    await attempt('hapus bucket khusus QA', async () => ok(await remove('security_rate_limits',
      { kind: eq(kind), key: eq(key), window_seconds: eq(window_seconds), window_start: eq(window_start),
        count: eq(count) }), 'hapus bucket QA'));
  }
  const paired = devices();
  const remainingBuckets = qaBuckets().filter((row) => !bucketBaseline.has(bucketId(row)));
  for (const { id, token_hash } of paired) {
    targetIds.add(uuid(id));
    await attempt('hapus perangkat', async () => ok(await remove('registered_devices',
      { id: eq(id), store_id: eq(fixture.store), token_hash: eq(token_hash) }), 'hapus perangkat run'));
  }
  const [privileges] = sql(`SELECT has_table_privilege('service_role','public.store_activity_log','DELETE') AS audit_delete`);
  if (privileges.audit_delete) {
    for (const id of targetIds) {
      await attempt('hapus audit', async () => {
        const response = await remove('store_activity_log', { target_id: eq(id), store_id: eq(fixture.store) });
        if (response.status !== 403) ok(response, 'hapus audit run');
      });
    }
  }

  const sessionIds = sqlList(sessions.map(({ id }) => id));
  const [remaining] = sql(`SELECT
    (SELECT count(*) FROM public.device_pairing_codes WHERE store_id='${fixture.store}'
      AND consumed_at IS NULL AND revoked_at IS NULL AND expires_at>now()) AS active_codes,
    (SELECT count(*) FROM public.device_pairing_codes WHERE id IN (${sqlList(issued)}) AND revoked_at IS NOT NULL) AS revoked_codes,
    (SELECT count(*) FROM public.device_pairing_codes WHERE id IN (${sqlList(issued)}) AND consumed_at IS NOT NULL) AS consumed_codes,
    (SELECT count(*) FROM public.device_pairing_codes WHERE id IN (${sqlList(issued)})
      AND expires_at<=now() AND consumed_at IS NULL AND revoked_at IS NULL) AS expired_codes,
    (SELECT count(*) FROM auth.sessions WHERE id IN (${sessionIds})) AS auth_sessions,
    (SELECT count(*) FROM public.registered_device_sessions WHERE session_id IN (${sessionIds})
      OR device_id IN (${sqlList(paired.map(({ id }) => id))})) AS bindings,
    (SELECT count(*) FROM public.store_activity_log WHERE store_id='${fixture.store}'
      AND target_id IN (${sqlList(targetIds)})) AS audit`);
  const bucketResidue = Object.fromEntries(
    ['admin', 'device', 'device_fail', 'ip', 'pair_global', 'pair_ip', 'store'].map((kind) => [kind, 0]),
  );
  for (const row of [...remainingBuckets, ...sharedBuckets().filter((row) => !pairBaseline.has(bucketId(row)))]) {
    bucketResidue[row.kind] = (bucketResidue[row.kind] ?? 0) + 1;
  }
  remaining.devices = devices().length;
  console.log(`Sisa cleanup: ${JSON.stringify({ ...remaining, bucketResidue, pairRequests })}`);
  check(errors.length === 0 && ['active_codes', 'auth_sessions', 'bindings', 'devices']
    .every((key) => Number(remaining[key]) === 0) &&
    ['store', 'device', 'device_fail'].every((kind) => bucketResidue[kind] === 0),
  `Cleanup belum bersih (${[...new Set(errors)].join(', ') || 'lihat hitungan sisa'}).`);
}

function deleteAuthSessions(ids) {
  if (!ids.length) return true;
  try {
    execFileSync(process.env.SUPABASE_EXE ?? 'supabase', [
      'db', 'query', `--remote=${project}`, '--workdir', workdir, '--yes',
      '--output-format', 'json',
      `DELETE FROM auth.sessions WHERE id IN (${sqlList(ids)}) RETURNING id;`,
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 60_000 });
    return true;
  } catch {
    console.log('Sesi Auth belum terhapus: database_write tidak tersedia atau sesi sudah hilang.');
    return false;
  }
}

async function cleanupRun(runIdToClean) {
  const state = readRunState(runIdToClean);
  check(Array.isArray(state.codes) && Array.isArray(state.devices) &&
    Array.isArray(state.sessions) && Array.isArray(state.buckets), 'Berkas keadaan run tidak lengkap.');
  loadKeys();
  for (const sessionId of state.sessions) {
    await remove('registered_device_sessions', { session_id: eq(sessionId) });
  }
  for (const deviceId of state.devices) {
    await remove('registered_device_sessions', { device_id: eq(deviceId) });
  }
  if (state.codes.length) {
    const qa = credentials();
    const auth = ok(await request('/auth/v1/token?grant_type=password',
      { body: { email: ownerEmail, password: qa.password } }), 'login Pemilik QA');
    for (const codeId of state.codes) {
      const [row] = sql(`SELECT consumed_at IS NULL AND revoked_at IS NULL AND expires_at>now() AS active
        FROM public.device_pairing_codes WHERE id='${uuid(codeId)}' AND store_id='${fixture.store}'`);
      if (row?.active) {
        ok(await rpc(auth.access_token, 'revoke_pairing_code', { p_code_id: codeId }), 'cabut kode run');
      }
    }
    await request('/auth/v1/logout?scope=local', { jwt: auth.access_token });
  }
  for (const deviceId of state.devices) {
    const [row] = sql(`SELECT token_hash, name FROM public.registered_devices
      WHERE id='${uuid(deviceId)}' AND store_id='${fixture.store}'`);
    if (!row || row.name === 'Perangkat QA Laci Bersama') continue;
    await remove('registered_devices', {
      id: eq(deviceId), store_id: eq(fixture.store), token_hash: eq(row.token_hash),
    });
  }
  for (const bucket of state.buckets) {
    if (bucket.kind === 'pair_global') continue;
    await remove('security_rate_limits', {
      kind: eq(bucket.kind), key: eq(bucket.key), window_seconds: eq(bucket.window_seconds),
      window_start: eq(bucket.window_start),
    });
  }
  const sessionsDeleted = deleteAuthSessions(state.sessions);
  const [left] = sql(`SELECT
    (SELECT count(*)::int FROM public.device_pairing_codes WHERE store_id='${fixture.store}'
      AND consumed_at IS NULL AND revoked_at IS NULL AND expires_at>now()) AS active_codes,
    (SELECT count(*)::int FROM public.registered_devices WHERE id IN (${sqlList(state.devices)})) AS devices,
    (SELECT count(*)::int FROM public.registered_device_sessions
      WHERE session_id IN (${sqlList(state.sessions)})) AS bindings`);
  console.log(`Sisa run ${runIdToClean}: ${JSON.stringify({ ...left, sessions_deleted: sessionsDeleted })}`);
  check(left.active_codes === 0 && left.devices === 0 && left.bindings === 0 && sessionsDeleted,
    'Cleanup run belum bersih.');
  console.log('PASS cleanup run');
}

let stopping = false;
async function onSignal(signal) {
  if (stopping) return;
  stopping = true;
  console.log(`Menerima ${signal}; menjalankan cleanup sebelum keluar...`);
  try { await cleanup(); } catch {}
  process.exit(signal === 'SIGINT' ? 130 : 143);
}
process.once('SIGINT', () => onSignal('SIGINT'));
process.once('SIGTERM', () => onSignal('SIGTERM'));

try {
  const qa = credentials();
  fixture = findFixture(qa.token);
  if (dryRun) {
    console.log(`PASS dry-run baca-saja: toko, Pemilik, Kasir, status PIN, dan hash perangkat QA cocok; migration ${version} ${fixture.migrated ? 'tercatat' : 'belum tercatat'}.`);
  } else if (cleanupRunId) {
    await cleanupRun(cleanupRunId);
  } else {
    check(fixture.migrated, 'Migration H5 belum tercatat.');
    const deployed = cli(['functions', 'list', `--remote=${project}`, '-o', 'json'], 'Daftar Edge gagal.');
    check(deployed.some(({ slug, status, verify_jwt }) => slug === 'device-pair' &&
      status === 'ACTIVE' && verify_jwt === false), 'device-pair belum aktif dengan verify_jwt=false.');
    loadKeys();
    runBegan = Date.now();
    console.log('Perkiraan durasi: maks 4 jendela pairing ditunggu (e/f/h, g, i, j), masing-masing <=900 dtk, total <=60 mnt ditambah waktu uji.');
    try {
      await exercise(qa);
    } finally {
      if (bucketBaseline && pairBaseline) {
        try { await cleanup(); pass('cleanup fixture QA'); } catch (error) {
          console.error(error instanceof SmokeError ? error.message : 'Cleanup fixture gagal.');
          process.exitCode = 1;
        }
      }
    }
  }
} catch (error) {
  console.error(`FAIL ${step}: ${error instanceof SmokeError ? error.message : 'Operasi smoke gagal.'}`);
  process.exitCode = 1;
} finally {
  if (runBegan) {
    console.log(`Durasi sebenarnya ${Math.round((Date.now() - runBegan) / 1000)} dtk; jendela ditunggu ${windowWaits}.`);
  }
  delete process.env[anonKey];
  delete process.env[serviceKey];
  rmSync(workdir, { recursive: true, force: true });
}
