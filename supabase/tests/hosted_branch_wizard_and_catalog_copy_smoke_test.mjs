import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash, createHmac, randomBytes, randomUUID } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { isIP } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { initRunState, readRunState, recordRunState } from './hosted_run_state.mjs';

const project = 'yxqfxlcduvbfbfyrpvbg';
const version = '20261209000000';
const suite = 'branch-wizard-catalog-copy';
const uuidPattern = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const [mode, ...extraArgs] = process.argv.slice(2);
const dryRun = mode === '--dry-run';
const cleanupId = mode?.startsWith('--cleanup-run=') ? mode.slice(14) : null;
if (extraArgs.length || (mode !== undefined && !dryRun && !uuidPattern.test(cleanupId ?? '')) ||
    (!dryRun && (process.env.APPROVE_SMOKE_TULIS !== '1' || !process.env.LOCALAPPDATA))) {
  console.error(`project_ref=${project}: gunakan --dry-run atau approval PO dengan APPROVE_SMOKE_TULIS=1.`);
  process.exit(2);
}

class SmokeError extends Error {}
function check(condition, message) {
  if (!condition) throw new SmokeError(message);
}
function same(actual, expected, message) {
  try { assert.deepEqual(actual, expected); } catch { throw new SmokeError(message); }
}
function uuid(value) {
  check(typeof value === 'string' && uuidPattern.test(value),
    'ID fixture tidak valid.');
  return value;
}
const literal = (value) => `'${String(value).replaceAll("'", "''")}'`;
const idList = (ids) => ids.map((id) => literal(uuid(id))).join(', ') || 'NULL';
const sha256 = (value) => createHash('sha256').update(value).digest('hex');
const prefixOf = (id) => `QA Branch Wizard ${uuid(id)}`;
const ownerEmail = 'qa-laci-bersama-owner@example.com';
const branchLabels = ['Lama', 'Profil', 'Sumber', 'Berisi', 'Sumber Kosong', 'Ulangan',
  'Serentak', 'Ditolak', 'Pengaman'];
const plannedLogins = 2;
const loginLimits = { 300: 25, 3600: 300 };
const runId = cleanupId ?? randomUUID();
console.log(`project_ref=${project}${dryRun ? ' mode=dry-run' : ` run=${runId}`}`);
const workdir = mkdtempSync(join(tmpdir(), 'etoong-branch-wizard-'));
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
    ], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 60_000,
      maxBuffer: 16 * 1024 * 1024 });
    check(result.status === 0 && result.stderr.split(/\r?\n/)
      .some((line) => line.includes('Target:') && line.includes(project)), 'Target CLI tidak cocok.');
    return JSON.parse(result.stdout).rows;
  } catch {
    throw new SmokeError(`Kueri ${write ? 'cleanup' : 'baca-saja'} gagal (project_ref=${project}).`);
  }
}

async function request(path, { jwt, body } = {}) {
  ensureRunning();
  check(!dryRun && process.env.APPROVE_SMOKE_TULIS === '1', 'HTTP tulis belum disetujui.');
  const key = process.env.SUPABASE_ANON_KEY;
  check(key, 'Isi SUPABASE_ANON_KEY di env proses.');
  const response = await fetch(`https://${project}.supabase.co${path}`, {
    method: 'POST',
    headers: {
      apikey: key,
      ...(jwt ? { Authorization: `Bearer ${jwt}` } : {}),
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  return { ok: response.ok, status: response.status, data: await response.json().catch(() => null) };
}
const rpc = (jwt, name, body) => request(`/rest/v1/rpc/${name}`, { jwt, body });
const edge = (name, body, jwt) => request(`/functions/v1/${name}`, { jwt, body });

function ok(response, label) {
  const { data, status } = response;
  if (response.ok) return data;

  const prefix = `${label}: HTTP ${status}`;
  if (typeof data?.code === 'string' && /^[A-Z0-9]{5,8}$/.test(data.code)) {
    throw new SmokeError(`${prefix} ${data.code}.`);
  }

  const errorCode = [data?.error_code, data?.code].find((value) =>
    typeof value === 'string' && /^(?!sb_)[a-z][a-z0-9_]{0,39}$/.test(value));
  const rawMessage = [data?.msg, data?.message].find((value) => typeof value === 'string') ?? '';
  const message = rawMessage
    .replace(/\b(?:access[_ ]token|refresh[_ ]token|api[_ ]?key|password|pin|secret)\s*[:=]\s*["']?[^"'\s,;]+/gi, '[disamarkan]')
    .replace(/\bbearer\s+[^\s,;"']+/gi, '[disamarkan]')
    .replace(/[^\s<>"'(),;]+@[^\s<>"'(),;]+/g, '[email]')
    .replace(/\b(?:eyJ[\w-]+\.[\w-]+\.[\w-]+|sb_(?:secret|publishable)_[\w-]+|[\w-]{32,}|\d{6})\b/g, '[disamarkan]')
    .replace(/[\s\u0000-\u001f\u007f]+/g, ' ').trim().slice(0, 80);
  throw new SmokeError(`${prefix}${errorCode ? ` ${errorCode}` : ''}.${message ? ` ${message}` : ''}`);
}
function denied(response, code, message, label) {
  check(!response.ok && response.data?.code === code && response.data?.message === message,
    `${label}: diharapkan ${code} ${message}; HTTP ${response.status}.`);
}
function record(patch) {
  recordRunState(runId, patch);
  const saved = readRunState(runId);
  for (const [key, value] of Object.entries(patch)) {
    if (Array.isArray(value)) {
      const entries = saved[key].map((item) => JSON.stringify(item));
      check(value.every((item) => entries.includes(JSON.stringify(item))), 'Catatan run gagal disimpan.');
    } else {
      same(saved[key], value, 'Catatan run gagal disimpan.');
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
  check(/^[A-Za-z0-9_-]{43}$/.test(secret),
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
      p.store_id AS owner_store, s.inventory_enabled, s.tax_enabled,
      s.tax_rate::float8 AS tax_rate,
      ARRAY(SELECT bt.code FROM public.business_types bt WHERE bt.code IN ('other','retail_grocery')
        AND NOT EXISTS (SELECT FROM public.business_template_product_categories t
          WHERE t.group_code=bt.group_code AND NOT EXISTS (SELECT FROM public.product_categories c
            WHERE c.organization_id=s.organization_id AND lower(btrim(c.name))=lower(btrim(t.name)))
        ) ORDER BY bt.code) AS ready_types,
      EXISTS (SELECT FROM supabase_migrations.schema_migrations WHERE version='${version}') AS migrated,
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

function remember(auth, userId) {
  const jwt = auth?.access_token;
  check(typeof jwt === 'string' && jwt.split('.').length === 3, 'Respons sesi tidak lengkap.');
  const claims = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
  check(claims.sub === userId, 'Aktor sesi tidak cocok.');
  const id = uuid(claims.session_id);
  record({ sessions: [id] });
  return jwt;
}

function counts() {
  return cli(`SELECT
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(c)::text),'' ORDER BY c.id),''))
      FROM public.product_categories c WHERE organization_id='${fixture.org}') AS product_categories,
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(c)::text),'' ORDER BY c.id),''))
      FROM public.expense_categories c WHERE store_id='${fixture.store}') AS expense_categories,
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(a)::text),'' ORDER BY a.id),''))
      FROM public.store_activity_log a WHERE store_id='${fixture.store}') AS audit`)[0];
}

async function runCase(label, action) {
  ensureRunning();
  step = label;
  await action();
  ensureRunning();
  console.log(`PASS ${label}`);
}

function storeInfo(id) {
  return cli(`SELECT name, address, phone, business_type, inventory_enabled,
    tax_enabled, tax_rate::float8 AS tax_rate, province, city, is_active
    FROM public.stores WHERE id='${uuid(id)}'`)[0];
}

function productRows(id) {
  return cli(`SELECT name, price, description, is_active, category_id, category, sku, barcode,
      track_stock, is_service, unit, purchase_price, min_stock, image_url,
      current_stock, created_by, id, md5(to_jsonb(p)::text) AS row_hash
    FROM public.products p WHERE store_id='${uuid(id)}' ORDER BY name, sku, barcode, id`);
}

function copyAudit(id) {
  return cli(`SELECT detail FROM public.store_activity_log
    WHERE store_id='${uuid(id)}' AND action='catalog.copied' ORDER BY id`).map((row) => row.detail);
}

async function exercise(qa, state) {
  const oldArgs = {
    p_address: 'Jalan Uji', p_phone: '081200000000', p_business_type: 'minimarket',
    p_inventory_enabled: fixture.inventory_enabled,
  };
  const auth = ok(await request('/auth/v1/token?grant_type=password', {
    body: { email: ownerEmail, password: qa.password },
  }), 'login Pemilik QA');
  const owner = remember(auth, fixture.owner);
  const create = (label, args = oldArgs) => rpc(owner, 'create_branch', {
    p_name: `  ${prefixOf(runId)} ${label}  `, ...args,
  });
  const branch = async (label, args) => uuid(ok(await create(label, args), `create_branch ${label}`).id);
  const copy = (from, to, jwt = owner) => rpc(jwt, 'copy_catalog', {
    p_from_store: uuid(from), p_to_store: uuid(to),
  });
  const switchBranch = async (id) =>
    ok(await rpc(owner, 'switch_active_branch', { p_store_id: uuid(id) }), 'pilih cabang QA');
  const seed = async (id, store, index, { isActive = true, stock = 0, service = false } = {}) => {
    const category = cli(`SELECT id, name FROM public.product_categories
      WHERE store_id='${uuid(store)}' AND is_active ORDER BY id LIMIT 1`)[0];
    check(category, 'Kategori aktif outlet fixture tidak tersedia.');
    const name = `${prefixOf(runId)} Produk ${index}`;
    const code = `${runId}-${index}`;
    ok(await request('/rest/v1/products', { jwt: owner, body: {
      id, store_id: store, created_by: fixture.owner, name,
      category_id: category.id, category: category.name,
      price: 17000 + index, purchase_price: 9000, description: `Fixture katalog ${index}`,
      sku: `SKU-${code}`, barcode: `BAR-${code}`, unit: 'pcs',
      image_url: 'https://example.com/etoong-fixture.png',
      is_active: isActive, track_stock: stock > 0, is_service: service,
      current_stock: stock, min_stock: stock > 0 ? 2 : 0,
    } }), 'buat produk fixture');
  };
  let legacy, target;

  await runCase('a. create_branch 5 argumen, pajak, stok, REG-01 dan Pemilik', async () => {
    legacy = await branch('Lama');
    record({ branch: legacy });
    const data = storeInfo(legacy);
    same([data?.tax_enabled, data?.tax_rate, data?.inventory_enabled],
      [fixture.tax_enabled, fixture.tax_rate, fixture.inventory_enabled], 'Default pajak atau stok cabang berbeda.');
    same(data.business_type, 'retail_grocery', 'Alias jenis usaha lama tidak dipetakan.');
    const [ready] = cli(`SELECT
      EXISTS (SELECT FROM public.registers WHERE store_id='${legacy}' AND code='REG-01') AS register,
      EXISTS (SELECT FROM public.store_members WHERE store_id='${legacy}'
        AND user_id='${fixture.owner}' AND role='owner' AND is_active) AS member`);
    check(ready.register && ready.member, 'REG-01 atau anggota Pemilik belum dibuat.');
  });

  await runCase('b. create_branch 9 argumen, validasi lokasi dan pajak, D5', async () => {
    const business = 'other';
    const args = {
      ...oldArgs, p_address: ' Jalan Uji ', p_phone: ' 081200000000 ',
      p_business_type: business, p_inventory_enabled: !fixture.inventory_enabled,
      p_province: '  Jawa Barat ', p_city: ' Kota Bandung  ',
      p_tax_enabled: !fixture.tax_enabled, p_tax_rate: 7.5,
    };
    target = await branch('Profil', args);
    const data = storeInfo(target);
    same([data?.name, data?.address, data?.phone],
      [`${prefixOf(runId)} Profil`, 'Jalan Uji', '081200000000'], 'Spasi profil tidak dipangkas.');
    same([data?.business_type, data?.inventory_enabled, data?.province, data?.city, data?.tax_enabled, data?.tax_rate],
      [business, !fixture.inventory_enabled, 'Jawa Barat', 'Kota Bandung', !fixture.tax_enabled, 7.5],
      'Profil cabang tidak menyimpan pengaturan eksplisit.');
    for (const [patch, message] of [
      [{ p_tax_rate: 101 }, 'Tarif pajak harus antara 0 dan 100'],
      [{ p_tax_rate: 7.125 }, 'Tarif pajak maksimal 2 desimal'],
      [{ p_province: null }, 'Pilih provinsi sebelum mengisi kota'],
    ]) {
      denied(await create('Profil', { ...args, ...patch }), '22023', message, 'validasi create_branch');
    }
  });

  await runCase('c. Manajer dan Kasir device-login ditolak create dan copy', async () => {
    await switchBranch(legacy);
    const token = randomBytes(32).toString('base64url');
    const registered = ok(await rpc(owner, 'register_device', {
      p_name: prefixOf(runId), p_token_hash: sha256(token),
    }), 'register_device fixture');
    const device = uuid(registered.device_id);
    record({ devices: [device] });
    const users = [];
    for (const [index, role] of ['manager', 'cashier'].entries()) {
      const id = state.employees[index];
      const proof = ok(await rpc(owner, 'verify_my_pin', { p_pin: qa.pin, p_purpose: 'reset_pin' }), 'bukti PIN QA');
      check(proof?.ok === true, 'Bukti PIN QA tidak siap.');
      const saved = readRunState(runId);
      record({ resources: { ...saved.resources, proofs: [...saved.resources.proofs, uuid(proof.proof_id)] } });
      const created = ok(await edge('create-employee', {
        store_id: legacy, employee_id: id, full_name: `${prefixOf(runId)} ${role}`, role,
      }, owner), 'create-employee fixture');
      check(created.employee?.employee_id === id, 'ID karyawan berbeda.');
      const [employee] = cli(`SELECT user_id FROM public.employees WHERE id='${id}' AND store_id='${legacy}'`);
      users.push(uuid(employee?.user_id));
    }
    const budget = startLoginBudget(legacy, device);
    for (const userId of users) {
      const logged = await edge('device-login', { device_token: token, employee_id: userId, pin: '123456' });
      const result = ok(logged, 'device-login fixture');
      const jwt = remember(result, userId);
      check(result.store_id === legacy && result.must_change_pin === false, 'Sesi perangkat QA tidak aktif di cabang uji.');
      const latest = readRunState(runId).sessions.at(-1);
      const [binding] = cli(`SELECT EXISTS(SELECT FROM public.registered_device_sessions
        WHERE session_id='${uuid(latest)}' AND user_id='${userId}' AND device_id='${device}'
        AND revoked_at IS NULL) AS active`);
      check(binding.active, 'Binding perangkat QA tidak aktif.');
      denied(await rpc(jwt, 'create_branch', { p_name: `${prefixOf(runId)} Ditolak`, ...oldArgs }),
        '42501', 'Akses organisasi ditolak', 'non-Pemilik create_branch');
      denied(await copy(legacy, target, jwt),
        '42501', 'Hanya Pemilik yang boleh menyalin katalog', 'non-Pemilik copy_catalog');
    }
    verifyLoginBudget(budget, legacy, device);
  });

  let sourceStore, source, seedCount;
  await runCase('d. salin atribut, stok nol, sumber utuh dan audit tanpa nama', async () => {
    sourceStore = await branch('Sumber', { ...oldArgs, p_inventory_enabled: true });
    await switchBranch(sourceStore);
    for (const [index, id] of state.resources.products.slice(0, 3).entries()) {
      await seed(id, sourceStore, index, { isActive: index !== 1, stock: index === 2 ? 6 : 0, service: index === 1 });
    }
    source = productRows(sourceStore);
    seedCount = source.length;
    check(seedCount === 3 && source.some((row) => row.current_stock === 6), 'Produk fixture sumber tidak lengkap.');
    same(ok(await copy(sourceStore, target), 'copy_catalog target'),
      { ok: true, copied: seedCount, already_copied: false }, 'Jumlah salinan pertama keliru.');
    const comparable = (rows) => rows.map(({ row_hash, current_stock, id, created_by, category_id, ...row }) => row)
      .map((row) => JSON.stringify(row)).sort();
    const copied = productRows(target);
    same(comparable(copied), comparable(source), 'Harga, status, kategori, SKU, barcode, atau track_stock berubah.');
    const sourceIds = new Set(source.map((row) => row.id));
    check(copied.every((row) => row.current_stock === 0 && row.created_by === fixture.owner && !sourceIds.has(row.id)),
      'Stok, ID atau pembuat produk salinan tidak cocok.');
    const categories = cli(`SELECT id, name FROM public.product_categories WHERE store_id='${target}'`);
    check(copied.every((row) => categories.some((c) => c.id === row.category_id && c.name === row.category) &&
      !source.some((p) => p.category_id === row.category_id)), 'Produk salinan harus memakai kategori outlet tujuan.');
    const [movements] = cli(`SELECT count(*)::int AS count FROM public.stock_movements WHERE store_id='${target}'`);
    check(movements.count === 0, 'Salinan membuat mutasi stok.');
    same(productRows(sourceStore), source, 'Baris katalog sumber berubah.');
    same(copyAudit(target), [{ from_store: sourceStore, count: seedCount }], 'Detail audit salinan tidak cocok.');
    const [audit] = cli(`SELECT count(*)::int AS count FROM public.store_activity_log
      WHERE store_id='${target}' AND action LIKE 'product.%'`);
    check(audit.count === 0, 'Trigger salinan menulis audit per produk.');
  });

  await runCase('e. replay, tujuan berisi, dan sumber kosong kemudian diisi', async () => {
    same(ok(await copy(sourceStore, target), 'replay copy_catalog'),
      { ok: true, copied: 0, already_copied: true }, 'Replay tidak idempoten.');
    check(productRows(target).length === seedCount && copyAudit(target).length === 1, 'Replay menggandakan salinan atau audit.');
    const occupied = await branch('Berisi');
    await switchBranch(occupied);
    await seed(state.resources.products[3], occupied, 3);
    denied(await copy(sourceStore, occupied), '23514', 'Katalog cabang tujuan sudah berisi produk', 'target berisi');
    const empty = await branch('Sumber Kosong');
    const replayTarget = await branch('Ulangan');
    same(ok(await copy(empty, replayTarget), 'copy_catalog sumber kosong'),
      { ok: true, copied: 0, already_copied: false }, 'Respons sumber kosong berbeda.');
    same(copyAudit(replayTarget), [], 'Sumber kosong menulis audit.');
    await switchBranch(empty);
    await seed(state.resources.products[4], empty, 4);
    same(ok(await copy(empty, replayTarget), 'copy_catalog sumber diisi'),
      { ok: true, copied: 1, already_copied: false }, 'Sumber yang baru diisi gagal disalin.');
    check(productRows(replayTarget).length === 1, 'Hasil salinan dari sumber yang baru diisi tidak cocok.');
  });

  await runCase('f. dua penyalinan serentak ke tujuan yang sama', async () => {
    const concurrent = await branch('Serentak');
    const results = await Promise.allSettled([copy(sourceStore, concurrent), copy(sourceStore, concurrent)]);
    check(results.every((result) => result.status === 'fulfilled'), 'Koneksi penyalinan serentak terputus.');
    const responses = results.map((result) => ok(result.value, 'copy_catalog serentak'))
      .sort((left, right) => left.copied - right.copied);
    same(responses, [
      { ok: true, copied: 0, already_copied: true },
      { ok: true, copied: seedCount, already_copied: false },
    ], 'Dua penyalinan serentak tidak menghasilkan satu salinan dan satu replay.');
    check(productRows(concurrent).length === seedCount && copyAudit(concurrent).length === 1,
      'Produk atau audit penyalinan serentak berganda.');
    same(productRows(sourceStore), source, 'Katalog sumber berubah setelah salin serentak.');
  });

  await runCase('g. cabang nonaktif dan lintas organisasi bila fixture tersedia', async () => {
    ok(await rpc(owner, 'set_branch_active', { p_store_id: legacy, p_is_active: false }), 'nonaktifkan cabang uji');
    denied(await copy(sourceStore, legacy), '23514', 'Kedua cabang harus aktif', 'target nonaktif');
    denied(await copy(legacy, target), '23514', 'Kedua cabang harus aktif', 'sumber nonaktif');
    const [other] = cli(`SELECT s.id FROM public.stores s JOIN public.profiles p ON p.id=s.owner_id
      JOIN auth.users u ON u.id=p.id
      WHERE s.organization_id<>'${fixture.org}' AND s.is_active AND u.raw_user_meta_data ? 'qa_fixture'
      AND (s.owner_id='${fixture.owner}' OR EXISTS (SELECT FROM public.organization_members om
          WHERE om.organization_id=s.organization_id AND om.user_id='${fixture.owner}'
            AND om.role IN ('owner','admin') AND om.is_active) OR EXISTS (SELECT FROM public.store_members sm
          WHERE sm.store_id=s.id AND sm.user_id='${fixture.owner}' AND sm.role='owner' AND sm.is_active))
      ORDER BY s.id LIMIT 1`);
    if (other) {
      // Use an empty active source so a failing guard cannot copy data to the other QA store.
      const guardSource = await branch('Pengaman');
      denied(await copy(guardSource, other.id), '42501', 'Cabang harus dalam satu usaha', 'lintas organisasi');
    } else {
      const [foreign] = cli(`SELECT s.id FROM public.stores s JOIN auth.users u ON u.id=s.owner_id
        WHERE s.organization_id<>'${fixture.org}' AND s.is_active AND u.raw_user_meta_data ? 'qa_fixture'
        ORDER BY s.id LIMIT 1`);
      if (foreign) {
        const guardSource = await branch('Pengaman');
        denied(await copy(guardSource, foreign.id), '42501',
          'Hanya Pemilik yang boleh menyalin katalog', 'akses cabang organisasi lain');
      }
      console.log('SKIP guard sesama Pemilik lintas usaha hosted: fixture tidak tersedia; dicakup PGlite.');
    }
  });
}

function loginBuckets(store, device, ipKey) {
  return cli(`SELECT kind, key, window_seconds, window_start, count
    FROM public.security_rate_limits WHERE
    (kind='store' AND key=${literal(uuid(store))}) OR
    (kind='device' AND key=${literal(uuid(device))}) OR
    (kind='ip' AND key=${ipKey ? literal(ipKey) : 'NULL'})`);
}

function startLoginBudget(store, device) {
  const ip = process.env.H6B_SMOKE_CLIENT_IP;
  const ipKey = ip ? sha256(`${store}|${ip}`).slice(0, 32) : null;
  const resources = readRunState(runId).resources;
  record({ resources: { ...resources, ipKeys: ipKey ? [ipKey] : [] } });
  const before = loginBuckets(store, device, ipKey);
  check(before.length === 0, 'Bucket login cabang/perangkat sementara belum kosong.');
  check(plannedLogins < loginLimits[300] && plannedLogins < loginLimits[3600],
    'Rencana login melampaui jatah.');
  return ipKey;
}

function verifyLoginBudget(ipKey, store, device) {
  const rows = loginBuckets(store, device, ipKey);
  record({ buckets: rows.map(({ count, ...row }) => row) });
  const expected = [['store', 300], ['store', 3600], ['device', 300]];
  if (ipKey) expected.push(['ip', 300], ['ip', 3600]);
  for (const [kind, seconds] of expected) {
    const hits = rows.filter((row) => row.kind === kind && row.window_seconds === seconds)
      .reduce((sum, row) => sum + row.count, 0);
    check(hits === plannedLogins, `Bucket ${kind}/${seconds}: ${hits} hit, diharapkan ${plannedLogins}.`);
    console.log(`Jatah ${kind}/${seconds}s: ${hits}/${loginLimits[seconds]}.`);
  }
  if (!ipKey) console.log('Bucket IP tidak dapat diatribusikan tanpa H6B_SMOKE_CLIENT_IP; jendela rate limit akan kedaluwarsa.');
}

function cleanup() {
  cleaning = true;
  const state = readRunState(runId);
  const { resources } = state;
  check(state.runId === runId && state.suite === suite &&
    resources?.project === project && resources.store === fixture.store &&
    resources.owner === fixture.owner && resources.org === fixture.org,
  'Catatan run tidak cocok dengan fixture Etoong Dev.');
  const names = branchLabels.map((label) => literal(`${prefixOf(runId)} ${label}`)).join(',');
  const branchScope = `organization_id='${fixture.org}' AND owner_id='${fixture.owner}'
    AND id<>'${fixture.store}' AND name IN (${names})`;
  const branches = cli(`SELECT id FROM public.stores WHERE ${branchScope}`).map(({ id }) => uuid(id));
  const branchIds = idList([...new Set([...resources.branches, ...branches])]);
  const devices = cli(`SELECT id FROM public.registered_devices
    WHERE store_id IN (${branchIds}) AND name=${literal(prefixOf(runId))}`).map(({ id }) => uuid(id));
  const deviceIds = idList([...new Set([...state.devices, ...devices])]);
  const employeeIds = idList(state.employees);
  const emails = state.employees.map((id) => literal(`emp-${uuid(id)}@etoong.internal`)).join(',');
  const userEmails = `lower(email) IN (${emails})`;
  const userScope = `${userEmails} AND raw_user_meta_data->>'etoong_internal'='true'
    AND raw_user_meta_data->>'full_name' IN (${['manager', 'cashier']
      .map((role) => literal(`${prefixOf(runId)} ${role}`)).join(',')})`;
  const users = cli(`SELECT id FROM auth.users WHERE ${userScope}`).map(({ id }) => uuid(id));
  const userIds = idList([...new Set([...resources.users, ...users])]);
  const sessionIds = idList(state.sessions);
  const productIds = idList(resources.products);
  const proofIds = idList(resources.proofs);
  const ipKeys = resources.ipKeys.map((key) => {
    check(/^[0-9a-f]{32}$/.test(key), 'Identitas bucket tidak valid.');
    return literal(key);
  }).join(',') || 'NULL';
  const bucketScope = `(kind IN ('store','admin') AND key IN (${branchIds}))
    OR (kind IN ('device','device_fail') AND key IN (${deviceIds}))
    OR (kind='ip' AND key IN (${ipKeys}))`;
  record({ devices, resources: { ...resources,
    branches: [...new Set([...resources.branches, ...branches])],
    users: [...new Set([...resources.users, ...users])],
  } });

  cli(`DO $cleanup$
  BEGIN
    IF EXISTS (SELECT FROM public.stores WHERE id IN (${branchIds}) AND NOT (${branchScope}))
      OR EXISTS (SELECT FROM public.registered_devices WHERE id IN (${deviceIds})
        AND NOT (store_id IN (${branchIds}) AND name=${literal(prefixOf(runId))}))
      OR EXISTS (SELECT FROM auth.users WHERE id IN (${userIds}) AND NOT (${userScope}))
      OR EXISTS (SELECT FROM public.employees WHERE id IN (${employeeIds}) AND NOT (store_id IN (${branchIds})))
    THEN RAISE EXCEPTION 'Fixture cleanup di luar lingkup'; END IF;

    UPDATE public.profiles SET store_id='${fixture.store}'
      WHERE id='${fixture.owner}' AND store_id IN (${branchIds});
    DELETE FROM auth.sessions WHERE id IN (${sessionIds}) AND user_id='${fixture.owner}';
    DELETE FROM public.pin_proofs WHERE id IN (${proofIds}) AND user_id='${fixture.owner}' AND purpose='reset_pin';
    DELETE FROM public.security_rate_limits WHERE ${bucketScope};
    DELETE FROM public.employees WHERE id IN (${employeeIds}) AND store_id IN (${branchIds});
    DELETE FROM auth.users WHERE id IN (${userIds}) AND (${userScope});
    DELETE FROM public.stock_movements WHERE store_id IN (${branchIds});
    DELETE FROM public.products WHERE store_id IN (${branchIds});
    DELETE FROM public.registered_devices WHERE id IN (${deviceIds}) AND store_id IN (${branchIds});
    DELETE FROM public.registers WHERE store_id IN (${branchIds}) AND code='REG-01';
    DELETE FROM public.stores WHERE id IN (${branchIds}) AND ${branchScope};
  END;
  $cleanup$;`, { write: true });

  const [remaining] = cli(`SELECT
    (SELECT count(*)::int FROM public.stores WHERE ${branchScope}) AS branches,
    (SELECT count(*)::int FROM public.products WHERE store_id IN (${branchIds}) OR id IN (${productIds})) AS products,
    (SELECT count(*)::int FROM public.stock_movements WHERE store_id IN (${branchIds})) AS stock_movements,
    (SELECT count(*)::int FROM public.registers WHERE store_id IN (${branchIds})) AS registers,
    (SELECT count(*)::int FROM public.expense_categories WHERE store_id IN (${branchIds})) AS expense_categories,
    (SELECT count(*)::int FROM public.store_activity_log WHERE store_id IN (${branchIds})) AS audit,
    (SELECT count(*)::int FROM public.registered_devices WHERE store_id IN (${branchIds}) OR id IN (${deviceIds})) AS devices,
    (SELECT count(*)::int FROM public.registered_device_sessions
      WHERE session_id IN (${sessionIds}) OR device_id IN (${deviceIds})) AS device_sessions,
    (SELECT count(*)::int FROM public.employees WHERE id IN (${employeeIds}) OR store_id IN (${branchIds})) AS employees,
    (SELECT count(*)::int FROM public.store_members WHERE store_id IN (${branchIds}) OR user_id IN (${userIds})) AS members,
    (SELECT count(*)::int FROM public.employee_branch_assignments
      WHERE store_id IN (${branchIds}) OR employee_id IN (${employeeIds})) AS assignments,
    (SELECT count(*)::int FROM auth.users WHERE ${userEmails}) AS auth_users,
    (SELECT count(*)::int FROM auth.sessions WHERE id IN (${sessionIds}) OR user_id IN (${userIds})) AS auth_sessions,
    (SELECT count(*)::int FROM public.pin_proofs WHERE id IN (${proofIds})) AS pin_proofs,
    (SELECT count(*)::int FROM public.security_rate_limits WHERE ${bucketScope}) AS buckets,
    (SELECT count(*)::int FROM public.profiles WHERE id='${fixture.owner}' AND store_id='${fixture.store}') AS owner_restored`);
  console.log(`Sisa cleanup: ${JSON.stringify(remaining)}`);
  const { owner_restored, ...residue } = remaining;
  check(owner_restored === 1 && Object.values(residue).every((value) => value === 0), 'Cleanup belum bersih.');
  same(counts(), resources.baseline, 'Kategori atau audit toko QA berbeda dari sebelum run.');
  console.log('PASS h. cleanup fixture; kategori dan audit toko QA utuh.');
}

try {
  fixture = findFixture();
  if (cleanupId) {
    step = 'cleanup ulang';
    cleanup();
  } else {
    check(fixture.pin_ready && fixture.owner_store === fixture.store, 'Toko aktif atau PIN Pemilik QA belum siap.');
    same(fixture.ready_types, ['other', 'retail_grocery'], 'Template cabang akan menambah kategori bersama.');
    if (dryRun) {
      console.log(`PASS dry-run baca-saja: fixture siap; migration ${version} ${fixture.migrated ? 'tercatat' : 'belum tercatat'}.`);
    } else {
      check(fixture.migrated, 'Migration H6b belum tercatat.');
      check(process.env.SUPABASE_ANON_KEY, 'Isi SUPABASE_ANON_KEY di env proses.');
      const ip = process.env.H6B_SMOKE_CLIENT_IP;
      check(!ip || isIP(ip), 'H6B_SMOKE_CLIENT_IP tidak valid.');
      const qa = credentials();
      const baseline = counts();
      initRunState({ runId, suite, startedAt: new Date().toISOString() });
      console.log(`Lingkup cleanup run ${runId}: prefiks "${prefixOf(runId)}"; cabang uji ${branchLabels.join(', ')}; perangkat, karyawan, sesi, dan bucket hanya untuk run ini.`);
      record({
        employees: Array.from({ length: 2 }, () => randomUUID()),
        resources: { project, store: fixture.store, org: fixture.org, owner: fixture.owner, baseline,
          products: Array.from({ length: 5 }, () => randomUUID()), proofs: [], ipKeys: [], branches: [], users: [] },
      });
      try {
        await exercise(qa, readRunState(runId));
      } finally {
        try {
          cleanup();
        } catch (error) {
          console.error(`Cleanup dapat diulang dengan --cleanup-run=${runId}.`);
          throw error;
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
