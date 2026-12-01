// Smoke tulis D20: satu toko QA permanen di Etoong Dev. Jangan jalankan sebelum
// approval PO. Pakai rahasia fixture yang sama dari H3R_QA_SECRET atau
// %LOCALAPPDATA%\Etoong\qa\h3r_qa_secret. Jangan masukkan ke log atau manifest.
import { execFileSync } from 'node:child_process';
import { createHash, createHmac, randomUUID } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

if (process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error('Butuh approval PO dan APPROVE_SMOKE_TULIS=1.');
  process.exit(2);
}
let secret = process.env.H3R_QA_SECRET ?? '';
if (!secret && process.env.LOCALAPPDATA) {
  try {
    secret = readFileSync(join(process.env.LOCALAPPDATA, 'Etoong', 'qa', 'h3r_qa_secret'), 'utf8').trim();
  } catch {
    console.error('File rahasia fixture H3R tidak dapat dibaca.');
    process.exit(2);
  }
}
if (!/^[A-Za-z0-9_-]{43}$/.test(secret) || Buffer.from(secret, 'base64url').length !== 32) {
  console.error('Rahasia fixture H3R harus berisi 32 byte acak dalam bentuk base64url.');
  process.exit(2);
}

const project = 'yxqfxlcduvbfbfyrpvbg';
const storeName = 'QA Laci Bersama';
const ownerEmail = 'qa-laci-bersama-owner@example.com';
const marker = 'h3r_shared_register';
const runId = `H3R-${randomUUID()}`;
const workdir = mkdtempSync(join(tmpdir(), 'etoong-h3r-'));
mkdirSync(join(workdir, 'supabase'));
const path = resolve(process.argv[2] ?? join(workdir, 'manifest.json'));
const manifest = { project, runId, storeName, status: 'running', passed: [] };
const proofIds = new Set();
const sessions = [];
const derive = (label) => createHmac('sha256', Buffer.from(secret, 'base64url'))
  .update(`${project}:${marker}:${label}`).digest();
const password = `Qa!${derive('owner-password').toString('base64url')}`;
const deviceToken = derive('device').toString('base64url');
const deviceHash = createHash('sha256').update(deviceToken).digest('hex');
const deviceName = 'Perangkat QA Laci Bersama';
let keys, baseline, step;

class SmokeError extends Error {}

function check(condition, label) {
  if (!condition) throw new SmokeError(label);
}

function save() {
  writeFileSync(`${path}.tmp`, `${JSON.stringify(manifest, null, 2)}\n`, { mode: 0o600, flag: 'wx' });
  renameSync(`${path}.tmp`, path);
}

function pass(label) {
  manifest.passed.push(label);
  save();
  console.log(`PASS ${label}`);
}

function cli(args, label) {
  try {
    return JSON.parse(execFileSync(process.env.SUPABASE_EXE ?? 'supabase', [
      ...args, '--workdir', workdir,
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 60_000 }));
  } catch {
    throw new SmokeError(label);
  }
}

const sql = (query) => cli([
  'db', 'query', `--remote=${project}`, '--read-only', '--output-format', 'json', query,
], 'Kueri hosted baca-saja gagal.').rows;

function getKeys() {
  const rows = cli(['projects', 'api-keys', '--project-ref', project, '-o', 'json'],
    'Gagal membaca api-keys.');
  const anon = rows.find((row) => row.name === 'anon')?.api_key;
  const service = rows.find((row) => row.name === 'service_role')?.api_key;
  check(anon && service, 'Kunci anon dan service_role tidak ditemukan.');
  return { anon, service };
}

async function request(url, { method = 'GET', body, jwt, service = false } = {}) {
  const response = await fetch(`https://${project}.supabase.co${url}`, {
    method,
    headers: {
      apikey: service ? keys.service : keys.anon,
      ...(jwt || service ? { Authorization: `Bearer ${jwt ?? keys.service}` } : {}),
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      Prefer: 'return=representation',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  return { ok: response.ok, status: response.status, data: await response.json().catch(() => null) };
}

function ok(response, label) {
  const code = typeof response.data?.code === 'string' && /^[0-9A-Z]{5}$/.test(response.data.code)
    ? ` ${response.data.code}` : '';
  check(response.ok, `${label}: HTTP ${response.status}${code}`);
  return response.data;
}

const admin = (url, options) => request(url, { ...options, service: true });
const call = (jwt, name, body = {}) => request(`/rest/v1/rpc/${name}`, { method: 'POST', jwt, body });
const rpc = async (jwt, name, body) => ok(await call(jwt, name, body), name);
const edge = async (name, jwt, body) => ok(await request(`/functions/v1/${name}`, {
  method: 'POST', jwt, body,
}), name);
const eq = (value) => `eq.${value}`;
const table = (name, filters) => `/rest/v1/${name}?${new URLSearchParams(filters)}`;
const rows = async (name, filters) => ok(await admin(table(name, filters)), `baca ${name}`);
const remove = async (name, filters) => ok(await admin(table(name, filters), { method: 'DELETE' }),
  `bersihkan ${name}`);
function uuid(value) {
  check(typeof value === 'string' && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(value),
    'ID fixture atau sesi tidak valid.');
  return value;
}

function pin(label) {
  for (let i = 0; ; i++) {
    const value = String(100000 + derive(`${label}:${i}`).readUInt32BE(0) % 900000);
    if (!/^(\d)\1{5}$/.test(value) &&
      !'0123456789'.includes(value) && !'9876543210'.includes(value)) return value;
  }
}

function rememberSession(jwt, userId) {
  check(typeof jwt === 'string' && jwt.split('.').length === 3, 'JWT sesi QA tidak tersedia.');
  const claims = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString());
  check(claims.sub === userId, 'JWT tidak cocok dengan aktor QA.');
  sessions.push({ jwt, id: uuid(claims.session_id), userId });
  return jwt;
}

async function prove(jwt, value, purpose) {
  const result = await rpc(jwt, 'verify_my_pin', { p_pin: value, p_purpose: purpose });
  check(result.ok === true, `Bukti ${purpose} tidak diterbitkan.`);
  proofIds.add(uuid(result.proof_id));
}

function verifyCatalog() {
  const expected = {
    close_cash_shift_v3: ['uuid, integer, text, text, text, text', true],
    create_transaction_with_items_internal: ['uuid, uuid, uuid, uuid, text, integer, text, uuid, jsonb, integer, boolean, text', false],
    enforce_phase3_transaction_context: ['', false],
    get_active_cash_shift_v2: ['uuid', true],
    get_cash_shift_summary_v2: ['uuid', true],
    get_shift_close_report: ['uuid', true],
    guard_expense_drawer_refund: ['', false],
    open_cash_shift_v2: ['uuid, integer, text, text', true],
    preview_shift_close: ['uuid, integer', true],
    record_cash_movement_v2: ['uuid, text, integer, text, text', true],
    record_expense_v1: ['uuid, integer, text, text, text, text, uuid', true],
    resolve_active_shift_v2: ['uuid, uuid, uuid', false],
    resolve_correction_shift: ['uuid, uuid, uuid', false],
    resolve_expense_shift: ['uuid, uuid, uuid', false],
  };
  const [state] = sql(`SELECT
    EXISTS (SELECT FROM supabase_migrations.schema_migrations WHERE version='20261128000000') AS migrated,
    to_regclass('public.idx_cash_shifts_one_open_per_cashier') IS NULL AS no_person_index,
    EXISTS (SELECT FROM pg_index
      WHERE indexrelid=to_regclass('public.idx_cash_shifts_one_open_per_register')
        AND indisunique AND indisvalid) AS register_index;`);
  check(state?.migrated && state.no_person_index && state.register_index, 'History atau indeks D20 belum sesuai.');
  const functions = sql(`
    SELECT proname AS name, oidvectortypes(proargtypes) AS types, pronargdefaults AS defaults,
      pg_get_userbyid(proowner) AS owner, prosecdef AS definer,
      has_function_privilege('anon', oid, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', oid, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', oid, 'EXECUTE') AS service,
      coalesce(to_jsonb(ARRAY(SELECT CASE WHEN grantee=0 THEN 'PUBLIC' ELSE pg_get_userbyid(grantee) END
            FROM aclexplode(coalesce(proacl, acldefault('f', proowner)))
            WHERE privilege_type='EXECUTE' ORDER BY 1)), '[]'::jsonb) AS grants
    FROM pg_proc WHERE pronamespace='public'::regnamespace
      AND proname IN (${Object.keys(expected).map((name) => `'${name}'`).join(',')});`);
  check(functions.length === Object.keys(expected).length &&
    new Set(functions.map(({ name }) => name)).size === functions.length, 'Jumlah signature D20 keliru.');
  for (const f of functions) {
    const [types, client] = expected[f.name];
    check(Array.isArray(f.grants), `Daftar grant ${f.name} bukan larik.`);
    check(f.types === types && f.owner === 'postgres' && f.definer && !f.anon &&
      f.authenticated === client && f.service === client &&
      f.grants.join(',') === (client ? 'authenticated,postgres,service_role' : 'postgres'),
    `Signature atau ACL ${f.name} tidak cocok.`);
    if (f.name === 'record_expense_v1' || f.name === 'resolve_expense_shift') {
      check(f.defaults === (client ? 2 : 1), `Parameter opsional ${f.name} tidak cocok.`);
    }
  }
  pass('g. signature, ACL, dan indeks D20');
}

async function ensureStore() {
  const found = sql(`SELECT u.id, u.raw_user_meta_data->>'qa_fixture' = '${marker}' AS qa
    FROM auth.users u WHERE lower(u.email)='${ownerEmail}';`);
  const named = await rows('stores', { name: eq(storeName), select: 'id,owner_id' });
  check(found.length <= 1 && named.length <= 1, 'Toko atau akun QA ambigu.');
  let ownerId;
  if (found.length) {
    check(found[0].qa, 'Email QA digunakan akun tanpa penanda fixture.');
    ownerId = uuid(found[0].id);
  } else {
    check(named.length === 0, 'Toko QA sudah ada dengan pemilik berbeda.');
    const user = ok(await admin('/auth/v1/admin/users', {
      method: 'POST', body: { email: ownerEmail, password, email_confirm: true,
        user_metadata: { full_name: `Pemilik ${storeName}`, qa_fixture: marker } },
    }), 'buat akun pemilik QA');
    ownerId = uuid(user.id ?? user.user?.id);
  }
  check(named.length === 0 || (named[0].id === ownerId && named[0].owner_id === ownerId),
    'Toko bertanda QA tidak dimiliki akun fixture.');
  const scope = { id: eq(ownerId), owner_id: eq(ownerId) };
  const stores = await rows('stores', { ...scope, select: 'id,name,onboarding_state,tax_enabled' });
  check(stores.length === 1 && [storeName, 'Toko baru'].includes(stores[0].name),
    'Toko bootstrap QA tidak cocok.');
  if (!named.length || stores[0].onboarding_state !== 'ready') {
    ok(await admin(table('stores', scope), { method: 'PATCH',
      body: { name: storeName, onboarding_state: 'ready', tax_enabled: false } }), 'siapkan toko QA');
  } else {
    check(stores[0].tax_enabled === false, 'Konfigurasi pajak fixture berubah.');
  }
  manifest.storeId = ownerId;
  save();
  const result = ok(await request('/auth/v1/token?grant_type=password', {
    method: 'POST', body: { email: ownerEmail, password },
  }), 'login pemilik QA');
  return rememberSession(result.access_token, ownerId);
}

async function ensureEmployee(owner, store, label, role) {
  const name = `${label} ${storeName}`;
  let found = await rows('employees', { store_id: eq(store), name: eq(name), select: 'id,user_id,is_active' });
  if (found.length === 0) {
    await prove(owner, pin('owner'), 'reset_pin');
    const id = randomUUID();
    await edge('create-employee', owner, {
      store_id: store, employee_id: id, full_name: name, role, initial_pin: pin(label), branch_ids: [store],
    });
    found = await rows('employees', { store_id: eq(store), id: eq(id), select: 'id,user_id,is_active' });
  }
  check(found.length === 1 && found[0].is_active, `Fixture ${label} tidak tunggal atau tidak aktif.`);
  const userId = uuid(found[0].user_id);
  const membership = await rows('store_members', { store_id: eq(store), user_id: eq(userId),
    select: 'role,is_active' });
  check(membership.length === 1 && membership[0].role === role && membership[0].is_active,
    `Peran fixture ${label} tidak cocok.`);
  return userId;
}

async function login(label, userId) {
  const result = await edge('device-login', null, { device_token: deviceToken, employee_id: userId, pin: pin(label) });
  check(result.must_change !== true, `Fixture ${label} diwajibkan mengganti PIN.`);
  return rememberSession(result.access_token, userId);
}

function residue(store) {
  const [data] = sql(`SELECT
    (SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'source_type',source_type,'source_id',source_id,
      'shift_id',shift_id,'account',account,'direction',direction,'amount',amount) ORDER BY id),'[]')
      FROM public.financial_ledger_entries WHERE store_id='${store}') AS ledger,
    (SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'invoice_number',invoice_number,
      'shift_id',shift_id,'cashier_id',cashier_id,'total_amount',total_amount) ORDER BY id),'[]')
      FROM public.transactions WHERE store_id='${store}') AS transactions;`);
  return data;
}

function recordResidue() {
  if (!baseline) return;
  const after = residue(manifest.storeId);
  manifest.added = {};
  for (const key of ['ledger', 'transactions']) {
    const existing = new Set(baseline[key].map((row) => row.id));
    manifest.added[key] = after[key].filter((row) => !existing.has(row.id));
  }
  manifest.addedCounts = { ledger: manifest.added.ledger.length, transactions: manifest.added.transactions.length };
  save();
  console.log(`Residu ${runId}: ${JSON.stringify(manifest.addedCounts)}; baris: ${JSON.stringify(manifest.added)}`);
}

const bucketId = (row) => `${row.kind}/${row.key}/${row.window_seconds}/${row.window_start}`;
async function qaBuckets(store, device) {
  return rows('security_rate_limits', {
    or: `(and(kind.eq.store,key.eq.${store}),and(kind.in.(device,device_fail),key.eq.${device}))`,
    select: 'kind,key,window_seconds,window_start',
  });
}

async function cleanup(store, device, oldBuckets) {
  for (const session of [...sessions].reverse()) {
    const [exists] = sql(`SELECT EXISTS (SELECT FROM auth.sessions WHERE id='${session.id}'
      AND user_id='${session.userId}') AS present;`);
    if (exists.present) {
      ok(await request('/auth/v1/logout?scope=local', { method: 'POST', jwt: session.jwt }), 'logout sesi QA');
    }
    if (session.userId !== store) {
      await remove('registered_device_sessions', { device_id: eq(device), user_id: eq(session.userId),
        session_id: eq(session.id) });
    }
  }
  let removedProofs = 0;
  for (const id of proofIds) {
    removedProofs += (await remove('pin_proofs', { id: eq(id) })).length;
  }
  const ids = sessions.map(({ id }) => `'${id}'`).join(',');
  const [remaining] = sql(`SELECT
    (SELECT count(*)::int FROM auth.sessions WHERE id IN (${ids})) AS auth_sessions,
    (SELECT count(*)::int FROM public.registered_device_sessions
      WHERE session_id IN (${ids})) AS device_sessions;`);
  check(remaining.auth_sessions === 0 && remaining.device_sessions === 0, 'Sesi QA masih tersisa.');
  const previous = new Set(oldBuckets.map(bucketId));
  let bucketCount = 0;
  for (const row of await qaBuckets(store, device)) {
    if (previous.has(bucketId(row))) continue;
    await remove('security_rate_limits', Object.fromEntries(
      Object.entries(row).map(([key, value]) => [key, eq(value)])));
    bucketCount++;
  }
  // Hash bucket IP tidak dapat diatribusikan dari respons gateway; jangan
  // menghapus bucket global hanya karena muncul pada waktu run yang sama.
  manifest.cleanup = { pinProofsDeleted: removedProofs, sessionsRemaining: 0, bucketsDeleted: bucketCount,
    ipBuckets: 'tidak dihapus tanpa atribusi pasti ke toko QA' };
}

const closeBody = (shift, cash, label) => ({
  p_shift_id: shift, p_closing_cash: cash, p_difference_reason: null, p_closing_notes: runId,
  p_idempotency_key: `${runId}:${label}`, p_manager_override_reason: null,
});

async function run() {
  step = 'katalog D20';
  verifyCatalog();
  step = 'fixture permanen';
  keys = getKeys();
  const owner = await ensureStore();
  const store = manifest.storeId;
  baseline = residue(store);
  const ownerPin = await rpc(owner, 'get_my_pin_status');
  if (!ownerPin.has_pin) await rpc(owner, 'set_my_pin', { p_new_pin: pin('owner') });
  else if (ownerPin.is_default) {
    const changed = await rpc(owner, 'change_my_pin', { p_old_pin: '123456', p_new_pin: pin('owner') });
    check(changed.ok === true, 'PIN awal pemilik QA tidak dapat diganti.');
  }
  const aId = await ensureEmployee(owner, store, 'Kasir A', 'cashier');
  const bId = await ensureEmployee(owner, store, 'Kasir B', 'cashier');
  const warehouseId = await ensureEmployee(owner, store, 'Gudang', 'warehouse');
  const [register] = await rows('registers', { store_id: eq(store), code: 'eq.REG-01', select: 'id,is_active' });
  check(register?.is_active, 'REG-01 fixture tidak aktif.');
  const reg = uuid(register.id);
  const second = await rows('registers', { store_id: eq(store), code: 'eq.REG-02', select: 'id,is_active' });
  check(second.length <= 1 && (!second.length || second[0].is_active), 'REG-02 fixture ambigu atau tidak aktif.');
  const reg2 = uuid(second[0]?.id ?? (await rpc(owner, 'create_register', {
    p_code: 'REG-02', p_name: 'Laci Kedua QA',
  })).id);
  check(reg2 !== reg, 'Kedua register fixture harus berbeda.');
  const devices = await rows('registered_devices', { store_id: eq(store), name: eq(deviceName),
    revoked_at: 'is.null', select: 'id,token_hash' });
  check(devices.length <= 1 && (!devices.length || devices[0].token_hash === deviceHash),
    'Perangkat QA tidak cocok dengan rahasia fixture.');
  const device = uuid(devices[0]?.id ?? (await rpc(owner, 'register_device', {
    p_name: deviceName, p_token_hash: deviceHash,
  })).device_id);
  const oldBuckets = await qaBuckets(store, device);
  const productName = 'Produk QA Laci Bersama';
  const products = await rows('products', { store_id: eq(store), name: eq(productName),
    select: 'id,price,track_stock' });
  check(products.length <= 1 && (!products.length || (products[0].price === 2000 && !products[0].track_stock)),
    'Produk QA tidak cocok.');
  const product = uuid(products[0]?.id ?? (ok(await admin('/rest/v1/products', {
    method: 'POST', body: { store_id: store, name: productName, category: 'QA', price: 2000,
      created_by: store, track_stock: false, current_stock: 0 },
  }), 'buat produk QA'))[0]?.id);
  const categories = await rows('expense_categories', { store_id: eq(store), name: eq(storeName), select: 'id' });
  check(categories.length <= 1, 'Kategori pengeluaran QA tidak tunggal.');
  const category = uuid(categories[0]?.id ?? (await rpc(owner, 'create_expense_category_v1', {
    p_name: storeName,
  })).id);
  Object.assign(manifest, { registerId: reg, register2Id: reg2, deviceId: device, productId: product, categoryId: category,
    actorIds: { a: aId, b: bId, warehouse: warehouseId } });
  save();

  step = 'pulihkan laci QA dari run sebelumnya';
  const open = await rows('cash_shifts', { store_id: eq(store), status: 'eq.open', select: 'id,register_id,notes' });
  check(open.every((shift) => [reg, reg2].includes(shift.register_id) &&
    /^H3R-[0-9a-f-]{36}$/.test(shift.notes ?? '')), 'Ditemukan laci terbuka yang bukan milik run smoke D20.');
  for (const shift of open) {
    const id = uuid(shift.id);
    const preview = await rpc(owner, 'preview_shift_close', { p_shift_id: id, p_closing_cash: 0 });
    check(Number.isSafeInteger(preview.expected_cash) && preview.expected_cash >= 0,
      'Kas QA lama tidak dapat ditutup otomatis tanpa selisih.');
    await prove(owner, pin('owner'), 'close_shift');
    const closed = await rpc(owner, 'close_cash_shift_v3', closeBody(id, preview.expected_cash, `recover:${id}`));
    check(closed.status === 'closed', 'Laci QA lama belum ditutup.');
    (manifest.recoveredShiftIds ??= []).push(id);
    save();
  }

  step = 'a. Kasir A membuka laci';
  const a = await login('Kasir A', aId);
  const opened = await rpc(a, 'open_cash_shift_v2', { p_register_id: reg, p_opening_cash: 0,
    p_notes: runId, p_idempotency_key: `${runId}:open` });
  check(opened.opened_by === aId && opened.register_id === reg, 'Atribusi pembuka tidak cocok.');
  const shift = uuid(opened.id);
  manifest.shiftId = shift;
  save();

  step = 'h. REG-01 menolak pembukaan kedua tanpa menulis ledger';
  const beforeDuplicate = residue(store).ledger.map(({ id }) => id).join(',');
  const duplicate = await call(a, 'open_cash_shift_v2', { p_register_id: reg, p_opening_cash: 1,
    p_notes: runId, p_idempotency_key: `${runId}:duplicate-reg01` });
  check(!duplicate.ok && duplicate.data?.code === 'P0001' &&
    duplicate.data.message?.startsWith('Kasir sudah terbuka di laci ini'),
  'Pembukaan kedua pada REG-01 tidak ditolak dengan alasan laci terbuka.');
  check(residue(store).ledger.map(({ id }) => id).join(',') === beforeDuplicate,
    'Pembukaan yang ditolak mengubah daftar entri ledger.');
  manifest.duplicateOpenLedgerAdded = 0;
  pass(step);

  step = 'i. Kasir A membuka dan menutup REG-02 sementara REG-01 tetap terbuka';
  const opened2 = await rpc(a, 'open_cash_shift_v2', { p_register_id: reg2, p_opening_cash: 1,
    p_notes: runId, p_idempotency_key: `${runId}:open-reg02` });
  const shift2 = uuid(opened2.id);
  manifest.reg02ShiftId = shift2;
  save();
  check(shift2 !== shift && opened2.opened_by === aId && opened2.register_id === reg2,
    'Pembukaan atau atribusi REG-02 tidak cocok.');
  const openTogether = await rows('cash_shifts', { store_id: eq(store), status: 'eq.open', select: 'id,opened_by' });
  check(openTogether.length === 2 && [shift, shift2].every((id) =>
    openTogether.some((row) => row.id === id && row.opened_by === aId)), 'Dua laci tidak terbuka bersamaan oleh Kasir A.');
  await prove(a, pin('Kasir A'), 'close_shift');
  const closed2 = await rpc(a, 'close_cash_shift_v3', closeBody(shift2, 1, 'close-reg02'));
  check(closed2.status === 'closed' && closed2.cash_difference === 0 &&
    closed2.close_report?.shift?.closed_by === aId, 'Penutupan resmi REG-02 tidak cocok.');
  const secondLedger = residue(store).ledger.filter((row) => row.shift_id === shift2);
  check(secondLedger.length === 1 && secondLedger[0].source_type === 'shift_open' &&
    secondLedger[0].account === 'opening_cash' && secondLedger[0].amount === 1,
  'REG-02 harus menambah tepat satu entri modal awal Rp1.');
  manifest.reg02LedgerIds = secondLedger.map(({ id }) => id);
  pass(step);

  const saleBody = (actor, label) => ({
    p_register_id: reg, p_invoice_number: `${runId}-${label}`, p_total_amount: 2000,
    p_payment_method: 'Cash', p_cashier_id: actor, p_items: [{ product_id: product, quantity: 1 }],
    p_discount_amount: 0, p_is_tax_exempt: false, p_tax_exempt_reason: null,
    p_idempotency_key: `${runId}:${label}`,
  });
  const movementBody = (label) => ({ p_shift_id: shift, p_type: 'cash_in',
    p_amount: 300, p_reason: runId, p_idempotency_key: `${runId}:${label}` });
  const expenses = [['register', 100, { p_register_id: reg }], ['legacy', 200, {}]];
  const expenseBody = (label, amount, registerArgs, actor) => ({
    p_category_id: category, p_amount: amount, p_fund_source: 'drawer',
    p_idempotency_key: `${runId}:expense:${actor}:${label}`, p_description: `${runId} ${label}`,
    p_fund_source_note: null, ...registerArgs,
  });
  const otherOpener = 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.';
  const checkOpenerDenied = (result, code, action) => check(
    !result.ok && result.data?.code === code && result.data.message === otherOpener,
    `Kasir B harus ditolak saat ${action} di laci Kasir A.`,
  );

  step = 'Kasir A menjual dan mencatat kas masuk di lacinya';
  const sold = await rpc(a, 'create_transaction_with_items_v2', saleBody(aId, 'sale'));
  check(sold.shift_id === shift && sold.cashier_id === aId && sold.total_amount === 2000,
    'Penjualan tidak teratribusi ke laci dan Kasir A.');
  const movement = await rpc(a, 'record_cash_movement_v2', movementBody('cash-in'));
  check(movement.shift_id === shift && movement.amount === 300, 'Kas masuk tidak cocok.');

  step = 'Kasir A mencatat pengeluaran dengan dan tanpa register';
  const active = await rows('cash_shifts', { store_id: eq(store), status: 'eq.open', select: 'id' });
  check(active.length === 1 && active[0].id === shift, 'Laci Kasir A harus tetap terbuka.');
  const expenseIds = [];
  for (const [label, amount, registerArgs] of expenses) {
    const expense = await rpc(a, 'record_expense_v1', expenseBody(label, amount, registerArgs, 'a'));
    check(expense.shift_id === shift && expense.register_id === reg && expense.cash_movement_id,
      `Pengeluaran ${label} tidak masuk laci yang benar.`);
    expenseIds.push(uuid(expense.id));
  }
  check(expenseIds[0] !== expenseIds[1], 'Kedua pengeluaran harus tercatat terpisah.');

  step = 'e. Gudang tidak punya izin jual atau tutup';
  const warehouse = await login('Gudang', warehouseId);
  for (const [name, body, permission] of [
    ['create_transaction_with_items_v2', saleBody(warehouseId, 'wh-sale'), 'pos.sell'],
    ['close_cash_shift_v3', closeBody(shift, 0, 'wh-close'), 'shift.close'],
  ]) {
    const denied = await call(warehouse, name, body);
    check(!denied.ok && denied.data?.code === '42501' && denied.data.message?.includes(permission),
      `Gudang tidak ditolak dengan izin ${permission}.`);
  }
  pass(step);
  step = 'a. Kasir A berhasil menjual, Kasir B ditolak';
  const b = await login('Kasir B', bId);
  checkOpenerDenied(await call(b, 'create_transaction_with_items_v2', saleBody(bId, 'b-sale')),
    'P0001', 'menjual');
  pass(step);

  step = 'b. Kasir A berhasil mencatat kas masuk, Kasir B ditolak';
  checkOpenerDenied(await call(b, 'record_cash_movement_v2', movementBody('b-cash-in')),
    '42501', 'mencatat kas masuk');
  pass(step);

  step = 'c. Kasir A berhasil mencatat pengeluaran, Kasir B ditolak dengan dan tanpa register';
  for (const [label, amount, registerArgs] of expenses) {
    checkOpenerDenied(await call(b, 'record_expense_v1', expenseBody(label, amount, registerArgs, 'b')),
      'P0001', `mencatat pengeluaran ${label}`);
  }
  pass(step);

  step = 'd. Ringkasan aktif lengkap dan tidak basi';
  const summary = await rpc(b, 'get_active_cash_shift_v2', { p_register_id: reg });
  check(summary?.id === shift && summary.opened_by === aId && summary.is_stale === false &&
    summary.expected_cash === 2000 && summary.cash_sales === 2000 &&
    summary.cash_in_total === 300 && summary.cash_out_total === 300, 'Angka ringkasan aktif tidak cocok.');
  pass(step);

  step = 'f. Kasir B pratinjau dan tutup, ledger seimbang';
  const preview = await rpc(b, 'preview_shift_close', { p_shift_id: shift, p_closing_cash: 2000 });
  check(preview.expected_cash === 2000 && preview.cash_difference === 0, 'Angka pratinjau tidak cocok.');
  await prove(b, pin('Kasir B'), 'close_shift');
  const closed = await rpc(b, 'close_cash_shift_v3', closeBody(shift, 2000, 'close'));
  check(closed.status === 'closed' && closed.close_report?.shift?.opened_by === aId &&
    closed.close_report.shift.closed_by === bId && closed.cash_difference === 0, 'Atribusi laporan tutup tidak cocok.');
  const report = await rpc(owner, 'get_shift_close_report', { p_shift_id: shift });
  check(report.ledger_check?.balanced === true && report.post_close_corrections?.count === 0,
    'Ledger tidak seimbang atau ada koreksi setelah tutup yang tak diharapkan.');
  pass(step);
  step = 'cleanup sesi, bukti PIN, dan bucket QA baru';
  await cleanup(store, device, oldBuckets);
  recordResidue();
  check(manifest.added.transactions.length === 1 && manifest.added.transactions[0].id === sold.id &&
    manifest.added.ledger.length > 0 && manifest.passed.length === 9,
  'Jumlah atau atribusi residu transaksi smoke tidak cocok.');
  manifest.status = 'passed';
  save();
}

writeFileSync(path, `${JSON.stringify(manifest, null, 2)}\n`, { mode: 0o600, flag: 'wx' });
console.log(`Manifest D20: ${path}`);
try {
  await run();
} catch (error) {
  // Catat hanya jenis dan pesan; jangan cetak respons Auth/RPC mentah (token, PIN,
  // bukti) dan jangan pernah tulis isi rahasia fixture ke manifest atau log.
  manifest.status = 'failed';
  manifest.failedStep = step;
  const detail = `${error?.name ?? 'Error'}: ${error?.message ?? String(error)}`;
  manifest.failure = (secret ? detail.split(secret).join('[rahasia]') : detail).slice(0, 400);
  try {
    save();
    recordResidue();
  } catch {
    console.error('Gagal mencatat residu; periksa lewat kueri baca-saja.');
  }
  console.error(`FAIL ${step ?? 'inisialisasi'}: ${manifest.failure}. Tidak ada perbaikan otomatis.`);
  process.exitCode = 1;
}
