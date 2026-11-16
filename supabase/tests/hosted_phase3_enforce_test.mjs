// Hosted verification Phase 3 Enforce pada project Etoong Dev.
//
// Membuktikan bahwa setelah Enforce:
//  - mutator legacy ditolak dengan SQLSTATE 0A000,
//  - compatibility trigger sudah tidak ada,
//  - jalur v2 (register + shift) tetap berfungsi penuh,
//  - insert transaksi `completed` tanpa register/shift ditolak trigger.
//
// Semua data uji memakai runId unik dan dibersihkan kembali di akhir kecuali
// KEEP_FIXTURE=1.
//
// Jalankan: node hosted_phase3_enforce_test.mjs
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keepFixture = process.env.KEEP_FIXTURE === '1';

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const jsonMatch = stdout.match(/\[[\s\S]*\]/);
  if (!jsonMatch) throw new Error('Gagal membaca api-keys JSON');
  const keys = JSON.parse(jsonMatch[0]);
  const anon = keys.find((k) => k.name === 'anon' || k.tags === 'publishable')?.api_key;
  const service = keys.find((k) => k.name === 'service_role' || k.tags === 'secret')?.api_key;
  if (!anon || !service) throw new Error('anon/service key tidak ditemukan');
  return { anon, service };
}

async function request(path, { method = 'GET', jwt, key, body, prefer } = {}) {
  const headers = { apikey: key };
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (prefer) headers.Prefer = prefer;
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { status: res.status, ok: res.ok, data };
}

const rpc = (jwt, anon, fn, body) =>
  request(`/rest/v1/rpc/${fn}`, { method: 'POST', jwt, key: anon, body });

async function expectRpcError(jwt, anon, fn, body, pattern) {
  const res = await rpc(jwt, anon, fn, body);
  assert.equal(res.ok, false, `${fn} seharusnya ditolak`);
  const message = JSON.stringify(res.data);
  assert.match(message, pattern, `${fn} pesan error tidak sesuai: ${message}`);
  return res;
}

async function createAuthUser(service, email, password, fullName) {
  const res = await request('/auth/v1/admin/users', {
    method: 'POST',
    key: service,
    jwt: service,
    body: { email, password, email_confirm: true, user_metadata: { full_name: fullName } },
  });
  assert.equal(res.ok, true, `Gagal membuat user ${email}: ${JSON.stringify(res.data)}`);
  return res.data.id ?? res.data.user?.id;
}

async function signIn(email, password, anon) {
  const res = await request('/auth/v1/token?grant_type=password', {
    method: 'POST',
    key: anon,
    body: { email, password },
  });
  assert.equal(res.ok, true, `Gagal sign in ${email}: ${JSON.stringify(res.data)}`);
  return res.data.access_token;
}

function readOnlySql(sql) {
  const stdout = execFileSync(
    supabaseExe,
    ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const json = stdout.match(/\{[\s\S]*\}/);
  if (!json) throw new Error('Gagal membaca hasil SQL read-only');
  return JSON.parse(json[0]).rows;
}

const results = [];
async function check(name, fn) {
  try {
    await fn();
    results.push({ name, ok: true });
    console.log(`PASS  ${name}`);
  } catch (error) {
    results.push({ name, ok: false, error });
    console.log(`FAIL  ${name}`);
    console.log(String(error?.stack ?? error));
  }
}

async function cleanupFixture(adminCall, service, storeIds, orgIds, userIds) {
  for (const storeId of storeIds) {
    for (const table of ['attendance_records', 'employee_branch_assignments', 'employees']) {
      const res = await adminCall(`/rest/v1/${table}?store_id=eq.${storeId}`, { method: 'DELETE' });
      if (!res.ok) console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(res.data)}`);
    }
  }
  for (const orgId of orgIds) {
    for (const table of ['employee_branch_assignments', 'employees']) {
      const res = await adminCall(`/rest/v1/${table}?organization_id=eq.${orgId}`, { method: 'DELETE' });
      if (!res.ok) console.log(`  cleanup ${table} org ${orgId}: ${JSON.stringify(res.data)}`);
    }
  }
  const storeScoped = [
    'stock_movements',
    'rpc_idempotency',
    'saved_orders',
    'transactions',
    'cash_shift_movements',
    'cash_shifts',
    'registers',
    'products',
    'store_activity_log',
    'store_members',
  ];
  for (const storeId of storeIds) {
    for (const table of storeScoped) {
      const res = await adminCall(`/rest/v1/${table}?store_id=eq.${storeId}`, { method: 'DELETE' });
      if (!res.ok) console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(res.data)}`);
    }
  }
  for (const orgId of orgIds) {
    await adminCall(`/rest/v1/organization_members?organization_id=eq.${orgId}`, { method: 'DELETE' });
    await adminCall(`/rest/v1/product_categories?organization_id=eq.${orgId}`, { method: 'DELETE' });
  }
  for (const storeId of storeIds) {
    const res = await adminCall(`/rest/v1/stores?id=eq.${storeId}`, { method: 'DELETE' });
    if (!res.ok) console.log(`  cleanup store ${storeId}: ${JSON.stringify(res.data)}`);
  }
  for (const orgId of orgIds) {
    const res = await adminCall(`/rest/v1/organizations?id=eq.${orgId}`, { method: 'DELETE' });
    if (!res.ok) console.log(`  cleanup org ${orgId}: ${JSON.stringify(res.data)}`);
  }
  for (const userId of userIds) {
    await request(`/auth/v1/admin/users/${userId}`, { method: 'DELETE', key: service, jwt: service });
  }
}

const baselineSql = `
  SELECT
    (SELECT count(*)::int FROM public.organizations) AS organizations,
    (SELECT count(*)::int FROM public.stores) AS stores,
    (SELECT count(*)::int FROM public.profiles) AS profiles,
    (SELECT count(*)::int FROM public.products) AS products,
    (SELECT count(*)::int FROM public.product_categories) AS categories,
    (SELECT count(*)::int FROM public.transactions) AS transactions,
    (SELECT count(*)::int FROM public.registers) AS registers;
`;

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });

  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  const email = `qa_enforce_${runId}@etoong.test`;

  const createdUsers = [];
  const fixtureStores = [];
  const fixtureOrgs = [];

  console.log(`Target ${projectRef} runId ${runId}`);
  const before = readOnlySql(baselineSql);
  console.log('Sebelum:', JSON.stringify(before[0]));

  try {
    const owner = await createAuthUser(service, email, password, 'QA Enforce Owner');
    createdUsers.push(owner);
    fixtureStores.push(owner);
    fixtureOrgs.push(owner);

    const patch = await adminCall(`/rest/v1/stores?id=eq.${owner}`, {
      method: 'PATCH',
      body: { inventory_enabled: true, onboarding_state: 'ready' },
    });
    assert.equal(patch.ok, true, JSON.stringify(patch.data));

    const product = crypto.randomUUID();
    const insertProduct = await adminCall('/rest/v1/products', {
      method: 'POST',
      prefer: 'return=minimal',
      body: {
        id: product,
        name: `Kopi Enforce ${runId}`,
        category: 'Minuman',
        price: 20000,
        store_id: owner,
        current_stock: 20,
        track_stock: true,
        created_by: owner,
      },
    });
    assert.equal(insertProduct.ok, true, JSON.stringify(insertProduct.data));

    const jwt = await signIn(email, password, anon);

    // ── State Enforce ────────────────────────────────────────────────────
    await check('enforce: trigger aktif, compatibility trigger dan fungsinya hilang', async () => {
      const rows = readOnlySql(`
        SELECT
          EXISTS (
            SELECT 1 FROM pg_trigger
            WHERE tgname = 'trg_enforce_phase3_transaction_context'
              AND NOT tgisinternal
          ) AS enforce_trigger,
          EXISTS (
            SELECT 1 FROM pg_trigger
            WHERE tgname IN (
              'trg_assign_default_register_to_legacy_shift',
              'trg_assign_register_from_legacy_shift'
            ) AND NOT tgisinternal
          ) AS compat_trigger,
          (SELECT count(*)::int FROM pg_proc p
             JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public'
              AND p.proname IN (
                'assign_default_register_to_legacy_shift',
                'assign_register_from_legacy_shift'
              )) AS compat_functions,
          (SELECT bool_and(require_open_shift) FROM public.stores) AS all_require_shift;
      `);
      assert.equal(rows[0].enforce_trigger, true);
      assert.equal(rows[0].compat_trigger, false);
      assert.equal(Number(rows[0].compat_functions), 0);
      assert.equal(rows[0].all_require_shift, true);
    });

    // ── Legacy mutator ditolak ───────────────────────────────────────────
    await check('legacy: open_cash_shift ditolak dengan SQLSTATE 0A000', async () => {
      const res = await expectRpcError(
        jwt,
        anon,
        'open_cash_shift',
        { p_opening_cash: 0, p_notes: null, p_idempotency_key: `legacy-open-${runId}` },
        /Upgrade aplikasi diperlukan/,
      );
      assert.match(JSON.stringify(res.data), /0A000/);
    });

    await check('legacy: create_transaction_with_items ditolak 0A000', async () => {
      const res = await expectRpcError(
        jwt,
        anon,
        'create_transaction_with_items',
        {
          p_invoice_number: `QA-LEGACY-${runId}`,
          p_total_amount: 20000,
          p_payment_method: 'Cash',
          p_cashier_id: owner,
          p_items: [{ product_id: product, quantity: 1 }],
          p_discount_amount: 0,
          p_is_tax_exempt: false,
          p_tax_exempt_reason: null,
          p_idempotency_key: `legacy-sale-${runId}`,
        },
        /Upgrade aplikasi diperlukan/,
      );
      assert.match(JSON.stringify(res.data), /0A000/);
    });

    await check('legacy: convert_held_order_to_sale ditolak 0A000', async () => {
      const res = await expectRpcError(
        jwt,
        anon,
        'convert_held_order_to_sale',
        {
          p_order_id: crypto.randomUUID(),
          p_invoice_number: `QA-LEGACY-HELD-${runId}`,
          p_total_amount: 20000,
          p_payment_method: 'Cash',
          p_cashier_id: owner,
          p_items: [{ product_id: product, quantity: 1 }],
          p_discount_amount: 0,
          p_is_tax_exempt: false,
          p_tax_exempt_reason: null,
          p_idempotency_key: `legacy-held-${runId}`,
        },
        /Upgrade aplikasi diperlukan/,
      );
      assert.match(JSON.stringify(res.data), /0A000/);
    });

    // ── Jalur v2 tetap berfungsi ─────────────────────────────────────────
    const register = await rpc(jwt, anon, 'create_register', {
      p_code: `ENF-${runId.slice(-4)}`,
      p_name: 'Kasir Enforce',
    });
    assert.equal(register.ok, true, JSON.stringify(register.data));
    const registerId = register.data.id;

    const shift = await rpc(jwt, anon, 'open_cash_shift_v2', {
      p_register_id: registerId,
      p_opening_cash: 100000,
      p_notes: 'QA enforce shift',
      p_idempotency_key: `v2-open-${runId}`,
    });
    assert.equal(shift.ok, true, JSON.stringify(shift.data));
    const shiftId = shift.data.id;

    await check('v2: checkout dengan register dan shift tetap berhasil', async () => {
      const sale = await rpc(jwt, anon, 'create_transaction_with_items_v2', {
        p_register_id: registerId,
        p_invoice_number: `QA-ENF-${runId}-S1`,
        p_total_amount: 20000,
        p_payment_method: 'Cash',
        p_cashier_id: owner,
        p_items: [{ product_id: product, quantity: 1 }],
        p_discount_amount: 0,
        p_is_tax_exempt: false,
        p_tax_exempt_reason: null,
        p_idempotency_key: `v2-sale-${runId}`,
      });
      assert.equal(sale.ok, true, JSON.stringify(sale.data));
      assert.equal(sale.data.shift_id, shiftId);
      assert.equal(sale.data.register_id, registerId);
      assert.equal(sale.data.total_amount, 20000);
    });

    await check('v2: replay checkout idempoten setelah Enforce', async () => {
      const body = {
        p_register_id: registerId,
        p_invoice_number: `QA-ENF-${runId}-S1`,
        p_total_amount: 20000,
        p_payment_method: 'Cash',
        p_cashier_id: owner,
        p_items: [{ product_id: product, quantity: 1 }],
        p_discount_amount: 0,
        p_is_tax_exempt: false,
        p_tax_exempt_reason: null,
        p_idempotency_key: `v2-sale-${runId}`,
      };
      const replay = await rpc(jwt, anon, 'create_transaction_with_items_v2', body);
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      const rows = readOnlySql(
        `SELECT count(*)::int AS total FROM public.transactions
         WHERE store_id = '${owner}' AND status = 'completed';`,
      );
      assert.equal(Number(rows[0].total), 1);
    });

    await check('v2: tutup shift v2 ditolak 0A000, v3 menutup dengan laporan beku', async () => {
      const rejected = await expectRpcError(
        jwt,
        anon,
        'close_cash_shift_v2',
        {
          p_shift_id: shiftId,
          p_closing_cash: 120000,
          p_difference_reason: null,
          p_closing_notes: 'QA enforce close',
          p_idempotency_key: `v2-close-${runId}`,
          p_manager_override_reason: null,
        },
        /close_cash_shift_v3|Upgrade aplikasi diperlukan/,
      );
      assert.match(JSON.stringify(rejected.data), /0A000/);

      // PIN fixture diset lewat RPC resmi (tidak ada hash/PIN di log).
      const pin = '246810';
      const setPin = await rpc(jwt, anon, 'set_my_pin', { p_new_pin: pin });
      assert.equal(setPin.ok, true, JSON.stringify(setPin.data));
      const proof = await rpc(jwt, anon, 'verify_my_pin', {
        p_pin: pin,
        p_purpose: 'close_shift',
      });
      assert.equal(proof.data.ok, true, JSON.stringify(proof.data));

      const closed = await rpc(jwt, anon, 'close_cash_shift_v3', {
        p_shift_id: shiftId,
        p_closing_cash: 120000,
        p_difference_reason: null,
        p_closing_notes: 'QA enforce close',
        p_idempotency_key: `v3-close-${runId}`,
        p_manager_override_reason: null,
      });
      assert.equal(closed.ok, true, JSON.stringify(closed.data));
      assert.equal(closed.data.cash_difference, 0);
      assert.equal(closed.data.transaction_count, 1);
      assert.equal(closed.data.close_report_version, 1);
      assert.equal(closed.data.close_report.cash.expected_cash, 120000);
    });

    await check('enforce: insert completed tanpa register/shift ditolak trigger', async () => {
      const res = await adminCall('/rest/v1/transactions', {
        method: 'POST',
        prefer: 'return=minimal',
        body: {
          invoice_number: `QA-BYPASS-${runId}`,
          subtotal: 1,
          discount_amount: 0,
          tax_amount: 0,
          total_amount: 1,
          payment_method: 'Cash',
          cashier_id: owner,
          store_id: owner,
          status: 'completed',
        },
      });
      assert.equal(res.ok, false, 'insert bypass seharusnya ditolak');
      assert.match(JSON.stringify(res.data), /register.*shift|wajib/i);
    });

    await check('enforce: transaksi tersimpan memakai register dan shift v2', async () => {
      const rows = readOnlySql(
        `SELECT register_id, shift_id, status
         FROM public.transactions WHERE store_id = '${owner}' ORDER BY created_at;`,
      );
      assert.equal(rows.length, 1);
      assert.equal(rows[0].register_id, registerId);
      assert.equal(rows[0].shift_id, shiftId);
      assert.equal(rows[0].status, 'completed');
    });
  } finally {
    if (keepFixture) {
      console.log(`KEEP_FIXTURE=1, data dibiarkan: stores=${fixtureStores.join(',')}`);
    } else if (fixtureStores.length > 0) {
      console.log('Cleanup fixture...');
      await cleanupFixture(adminCall, service, fixtureStores, fixtureOrgs, createdUsers);
      const after = readOnlySql(baselineSql);
      console.log('Sesudah:', JSON.stringify(after[0]));
    }
  }

  const failed = results.filter((r) => !r.ok);
  console.log(`\n${results.length - failed.length}/${results.length} check lulus.`);
  if (failed.length > 0) process.exitCode = 1;
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
