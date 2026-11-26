// Hosted write verification M1C untuk kontrak v2 (register, shift, checkout,
// Saved Order, RLS, idempotency, dan concurrency) pada project Etoong Dev.
//
// Semua data uji memakai runId unik. Setelah ledger ditulis, fixture itu
// dibiarkan utuh karena ledger append-only. Perlu persetujuan untuk residu v2,
// terpisah dari toko permanen smoke D20.
//
// Jalankan dengan APPROVE_SMOKE_TULIS=1 dan APPROVE_V2_LEDGER_RESIDUE=1.
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keepFixture = process.env.KEEP_FIXTURE === '1';

if (process.env.APPROVE_SMOKE_TULIS !== '1' || process.env.APPROVE_V2_LEDGER_RESIDUE !== '1') {
  console.error('Butuh approval smoke tulis dan persetujuan residu ledger fixture v2.');
  process.exit(2);
}

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] },
  );
  const jsonMatch = stdout.match(/\[[\s\S]*\]/);
  if (!jsonMatch) throw new Error('Gagal membaca api-keys JSON');
  let keys;
  try {
    keys = JSON.parse(jsonMatch[0]);
  } catch {
    throw new Error('Gagal membaca api-keys JSON');
  }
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
    body: {
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
    },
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
    ['db', 'query', `--remote=${projectRef}`, '--read-only', '--output-format', 'json', sql],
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
    throw error;
  }
}

/** Hapus hanya id fixture yang diberikan, dalam urutan aman terhadap FK. */
async function cleanupFixture(adminCall, service, storeIds, orgIds, userIds) {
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
      const res = await adminCall(`/rest/v1/${table}?store_id=eq.${storeId}`, {
        method: 'DELETE',
      });
      if (!res.ok) console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(res.data)}`);
    }
  }
  for (const orgId of orgIds) {
    const members = await adminCall(
      `/rest/v1/organization_members?organization_id=eq.${orgId}`,
      { method: 'DELETE' },
    );
    if (!members.ok) console.log(`  cleanup members ${orgId}: ${JSON.stringify(members.data)}`);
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
    const res = await request(`/auth/v1/admin/users/${userId}`, {
      method: 'DELETE',
      key: service,
      jwt: service,
    });
    if (!res.ok) console.log(`  cleanup user ${userId}: ${JSON.stringify(res.data)}`);
  }
}

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });

  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;

  const emailA = `qa_owner_a_${runId}@etoong.test`;
  const emailB = `qa_owner_b_${runId}@etoong.test`;
  const emailCashier = `qa_cashier_a_${runId}@etoong.test`;

  const createdUsers = [];
  const fixtureStores = [];
  const fixtureOrgs = [];
  let completed = false;

  console.log(`Target ${projectRef} runId ${runId}`);
  const before = readOnlySql(`
    SELECT
      (SELECT count(*) FROM public.transactions) AS transactions,
      (SELECT count(*) FROM public.stores) AS stores,
      (SELECT count(*) FROM public.registers) AS registers;
  `);
  console.log('Sebelum:', JSON.stringify(before[0]));

  try {
    const ownerA = await createAuthUser(service, emailA, password, 'QA Owner Alpha v2');
    createdUsers.push(ownerA);
    const ownerB = await createAuthUser(service, emailB, password, 'QA Owner Beta v2');
    createdUsers.push(ownerB);
    const cashierA = await createAuthUser(service, emailCashier, password, 'QA Cashier Alpha v2');
    createdUsers.push(cashierA);

    fixtureStores.push(ownerA, ownerB, cashierA);
    fixtureOrgs.push(ownerA, ownerB, cashierA);
    console.log(`Fixture ownerA=${ownerA} ownerB=${ownerB} cashierA=${cashierA}`);

    const productA = crypto.randomUUID();
    const productB = crypto.randomUUID();

    for (const [storeId, productId, name] of [
      [ownerA, productA, 'Kopi QA Alpha v2'],
      [ownerB, productB, 'Teh QA Beta v2'],
    ]) {
      const patch = await adminCall(`/rest/v1/stores?id=eq.${storeId}`, {
        method: 'PATCH',
        body: { inventory_enabled: true, onboarding_state: 'ready' },
      });
      assert.equal(patch.ok, true, `Gagal menyiapkan store ${storeId}`);
      const insert = await adminCall('/rest/v1/products', {
        method: 'POST',
        prefer: 'return=minimal',
        body: {
          id: productId,
          name,
          category: 'Minuman',
          price: 20000,
          store_id: storeId,
          current_stock: 50,
          track_stock: true,
          created_by: storeId,
        },
      });
      assert.equal(insert.ok, true, `Gagal membuat produk ${name}: ${JSON.stringify(insert.data)}`);
    }

    const profilePatch = await adminCall(`/rest/v1/profiles?id=eq.${cashierA}`, {
      method: 'PATCH',
      body: { store_id: ownerA },
    });
    assert.equal(profilePatch.ok, true, JSON.stringify(profilePatch.data));
    const membership = await adminCall('/rest/v1/store_members', {
      method: 'POST',
      prefer: 'resolution=merge-duplicates,return=minimal',
      body: { store_id: ownerA, user_id: cashierA, role: 'cashier', is_active: true },
    });
    assert.equal(membership.ok, true, JSON.stringify(membership.data));

    const jwtA = await signIn(emailA, password, anon);
    const jwtB = await signIn(emailB, password, anon);
    const jwtCashier = await signIn(emailCashier, password, anon);

    // ── Registers ────────────────────────────────────────────────────────
    const register1 = await rpc(jwtA, anon, 'create_register', {
      p_code: `QA1-${runId.slice(-4)}`,
      p_name: 'Kasir QA 1',
    });
    assert.equal(register1.ok, true, JSON.stringify(register1.data));
    const register2 = await rpc(jwtA, anon, 'create_register', {
      p_code: `QA2-${runId.slice(-4)}`,
      p_name: 'Kasir QA 2',
    });
    assert.equal(register2.ok, true, JSON.stringify(register2.data));
    const regA1 = register1.data.id;
    const regA2 = register2.data.id;

    await check('register: owner A melihat default + dua register baru', async () => {
      const list = await rpc(jwtA, anon, 'list_authorized_registers', {});
      assert.equal(list.ok, true, JSON.stringify(list.data));
      assert.equal(list.data.length, 3);
      assert.ok(list.data.some((r) => r.id === regA1));
      assert.ok(list.data.some((r) => r.id === regA2));
    });

    await check('register: owner B hanya melihat register cabangnya', async () => {
      const list = await rpc(jwtB, anon, 'list_authorized_registers', {});
      assert.equal(list.ok, true, JSON.stringify(list.data));
      assert.equal(list.data.length, 1);
      assert.equal(list.data[0].id, ownerB);
    });

    await check('RLS: owner B tidak membaca register tenant A', async () => {
      const res = await request(`/rest/v1/registers?select=id&store_id=eq.${ownerA}`, {
        jwt: jwtB,
        key: anon,
      });
      assert.equal(res.ok, true);
      assert.deepEqual(res.data, []);
    });

    await check('isolasi: owner B tidak bisa membuka shift register A', async () => {
      await expectRpcError(
        jwtB,
        anon,
        'open_cash_shift_v2',
        {
          p_register_id: regA1,
          p_opening_cash: 0,
          p_notes: null,
          p_idempotency_key: `cross-${runId}`,
        },
        /Register bukan milik cabang|Akses/,
      );
    });

    // ── Shifts ───────────────────────────────────────────────────────────
    const shift1 = await rpc(jwtA, anon, 'open_cash_shift_v2', {
      p_register_id: regA1,
      p_opening_cash: 100000,
      p_notes: 'QA shift 1',
      p_idempotency_key: `open-1-${runId}`,
    });
    assert.equal(shift1.ok, true, JSON.stringify(shift1.data));
    const shiftId1 = shift1.data.id;

    const shift2 = await rpc(jwtA, anon, 'open_cash_shift_v2', {
      p_register_id: regA2,
      p_opening_cash: 0,
      p_notes: 'QA shift 2',
      p_idempotency_key: `open-2-${runId}`,
    });
    assert.equal(shift2.ok, true, JSON.stringify(shift2.data));
    const shiftId2 = shift2.data.id;

    await check('laci: satu pembuka boleh membuka dua laci berbeda', async () => {
      assert.equal(shift1.data.opened_by, ownerA);
      assert.equal(shift2.data.opened_by, ownerA);
      assert.equal(shift1.data.register_id, regA1);
      assert.equal(shift2.data.register_id, regA2);
      assert.notEqual(shiftId1, shiftId2);
    });

    await check('shift: replay open dengan key sama mengembalikan shift yang sama', async () => {
      const replay = await rpc(jwtA, anon, 'open_cash_shift_v2', {
        p_register_id: regA1,
        p_opening_cash: 100000,
        p_notes: 'QA shift 1',
        p_idempotency_key: `open-1-${runId}`,
      });
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      assert.equal(replay.data.id, shiftId1);
    });

    await check('shift: key sama dengan payload berbeda ditolak CONFLICT', async () => {
      await expectRpcError(
        jwtA,
        anon,
        'open_cash_shift_v2',
        {
          p_register_id: regA1,
          p_opening_cash: 999,
          p_notes: 'payload lain',
          p_idempotency_key: `open-1-${runId}`,
        },
        /CONFLICT/,
      );
    });

    await check('laci: laci yang sudah terbuka menolak pembukaan kedua', async () => {
      const error = await expectRpcError(
        jwtCashier,
        anon,
        'open_cash_shift_v2',
        {
          p_register_id: regA2,
          p_opening_cash: 0,
          p_notes: null,
          p_idempotency_key: `open-dupe-${runId}`,
        },
        /Kasir sudah terbuka di laci ini/,
      );
      assert.equal(error.data.code, 'P0001');
    });

    const movement = await rpc(jwtA, anon, 'record_cash_movement_v2', {
      p_shift_id: shiftId1,
      p_type: 'cash_in',
      p_amount: 50000,
      p_reason: 'Modal tambahan QA',
      p_idempotency_key: `move-${runId}`,
    });
    assert.equal(movement.ok, true, JSON.stringify(movement.data));

    await check('kas: replay cash movement idempoten', async () => {
      const replay = await rpc(jwtA, anon, 'record_cash_movement_v2', {
        p_shift_id: shiftId1,
        p_type: 'cash_in',
        p_amount: 50000,
        p_reason: 'Modal tambahan QA',
        p_idempotency_key: `move-${runId}`,
      });
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      assert.equal(replay.data.id, movement.data.id);
    });

    // ── Sales ────────────────────────────────────────────────────────────
    const sale1Body = {
      p_register_id: regA1,
      p_invoice_number: `QA-${runId}-S1`,
      p_total_amount: 40000,
      p_payment_method: 'Cash',
      p_cashier_id: ownerA,
      p_items: [{ product_id: productA, quantity: 2 }],
      p_discount_amount: 0,
      p_is_tax_exempt: false,
      p_tax_exempt_reason: null,
      p_idempotency_key: `sale-1-${runId}`,
    };
    const sale1 = await rpc(jwtA, anon, 'create_transaction_with_items_v2', sale1Body);
    assert.equal(sale1.ok, true, JSON.stringify(sale1.data));
    assert.equal(sale1.data.total_amount, 40000);
    assert.equal(sale1.data.shift_id, shiftId1);

    await check('checkout v2: replay key sama mengembalikan transaksi sama', async () => {
      const replay = await rpc(jwtA, anon, 'create_transaction_with_items_v2', sale1Body);
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      assert.equal(replay.data.id, sale1.data.id);
    });

    await check('checkout v2: cashier_id berbeda dengan actor ditolak', async () => {
      await expectRpcError(
        jwtA,
        anon,
        'create_transaction_with_items_v2',
        {
          ...sale1Body,
          p_invoice_number: `QA-${runId}-BAD`,
          p_cashier_id: ownerB,
          p_idempotency_key: `sale-bad-${runId}`,
        },
        /cashier_id/,
      );
    });

    await check('concurrency: dua koneksi dengan key sama menghasilkan satu transaksi', async () => {
      const body = {
        p_register_id: regA1,
        p_invoice_number: `QA-${runId}-S2`,
        p_total_amount: 20000,
        p_payment_method: 'Cash',
        p_cashier_id: ownerA,
        p_items: [{ product_id: productA, quantity: 1 }],
        p_discount_amount: 0,
        p_is_tax_exempt: false,
        p_tax_exempt_reason: null,
        p_idempotency_key: `sale-2-${runId}`,
      };
      const [left, right] = await Promise.all([
        rpc(jwtA, anon, 'create_transaction_with_items_v2', body),
        rpc(jwtA, anon, 'create_transaction_with_items_v2', body),
      ]);
      assert.equal(left.ok, true, JSON.stringify(left.data));
      assert.equal(right.ok, true, JSON.stringify(right.data));
      assert.equal(left.data.id, right.data.id);
    });

    await check('RLS: owner B tidak melihat transaksi tenant A', async () => {
      const res = await request(`/rest/v1/transactions?select=id&store_id=eq.${ownerA}`, {
        jwt: jwtB,
        key: anon,
      });
      assert.equal(res.ok, true);
      assert.deepEqual(res.data, []);
    });

    await check('isolasi: owner B tidak bisa membaca summary shift A', async () => {
      await expectRpcError(
        jwtB,
        anon,
        'get_cash_shift_summary_v2',
        { p_shift_id: shiftId1 },
        /Shift tidak ditemukan|cabang/,
      );
    });

    // ── Saved Order ──────────────────────────────────────────────────────
    const orderId = crypto.randomUUID();
    const orderInsert = await adminCall('/rest/v1/saved_orders', {
      method: 'POST',
      prefer: 'return=minimal',
      body: {
        id: orderId,
        store_id: ownerA,
        created_by: ownerA,
        table_name: 'Meja QA',
        items: [{ product_id: productA, product_name: 'Kopi QA Alpha v2', quantity: 1 }],
        total_amount: 20000,
        status: 'held',
      },
    });
    assert.equal(orderInsert.ok, true, JSON.stringify(orderInsert.data));

    const convertBody = {
      p_register_id: regA1,
      p_order_id: orderId,
      p_invoice_number: `QA-${runId}-H1`,
      p_total_amount: 20000,
      p_payment_method: 'Cash',
      p_cashier_id: ownerA,
      p_items: [{ product_id: productA, quantity: 1 }],
      p_discount_amount: 0,
      p_is_tax_exempt: false,
      p_tax_exempt_reason: null,
      p_idempotency_key: `held-1-${runId}`,
    };
    const converted = await rpc(jwtA, anon, 'convert_held_order_to_sale_v2', convertBody);
    assert.equal(converted.ok, true, JSON.stringify(converted.data));

    await check('Saved Order: replay convert idempoten', async () => {
      const replay = await rpc(jwtA, anon, 'convert_held_order_to_sale_v2', convertBody);
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      assert.equal(replay.data.id, converted.data.id);
    });

    await check('Saved Order: key berbeda untuk order yang sudah dibayar ditolak', async () => {
      await expectRpcError(
        jwtA,
        anon,
        'convert_held_order_to_sale_v2',
        { ...convertBody, p_idempotency_key: `held-2-${runId}` },
        /sudah dibayar|CONFLICT/,
      );
    });

    await check('Saved Order: status tersimpan converted', async () => {
      const rows = readOnlySql(
        `SELECT status, completed_transaction_id FROM public.saved_orders WHERE id = '${orderId}';`,
      );
      assert.equal(rows[0].status, 'converted');
      assert.equal(rows[0].completed_transaction_id, converted.data.id);
    });

    // ── Close shifts ─────────────────────────────────────────────────────
    // PK-02: `close_cash_shift_v2` sudah menjadi stub `0A000`. Skrip ini dulu
    // menguji perilaku v2; sekarang yang diuji adalah penolakannya, lalu
    // penutupan resmi lewat `close_cash_shift_v3` dengan PIN fixture yang
    // diset lebih dulu lewat RPC (tidak ada hash/PIN yang ditulis ke log).
    const expectedCash1 = 100000 + 40000 + 20000 + 20000 + 50000;
    const closeBody = {
      p_shift_id: shiftId1,
      p_closing_cash: expectedCash1,
      p_difference_reason: null,
      p_closing_notes: 'QA tutup shift 1',
      p_idempotency_key: `close-1-${runId}`,
      p_manager_override_reason: null,
    };

    await check('close v2: ditolak dengan SQLSTATE 0A000', async () => {
      const res = await expectRpcError(
        jwtA,
        anon,
        'close_cash_shift_v2',
        closeBody,
        /close_cash_shift_v3|Upgrade aplikasi diperlukan/,
      );
      assert.match(JSON.stringify(res.data), /0A000/);
    });

    const pinA = '246810';
    const pinCashier = '135791';
    const setPinA = await rpc(jwtA, anon, 'set_my_pin', { p_new_pin: pinA });
    assert.equal(setPinA.ok, true, JSON.stringify(setPinA.data));
    const setPinCashier = await rpc(jwtCashier, anon, 'set_my_pin', {
      p_new_pin: pinCashier,
    });
    assert.equal(setPinCashier.ok, true, JSON.stringify(setPinCashier.data));

    const verifyA = await rpc(jwtA, anon, 'verify_my_pin', {
      p_pin: pinA,
      p_purpose: 'close_shift',
    });
    assert.equal(verifyA.ok, true, JSON.stringify(verifyA.data));
    assert.equal(verifyA.data.ok, true, 'PIN fixture owner A harus valid');
    assert.ok(verifyA.data.proof_id, 'bukti close_shift harus diterbitkan');

    const closed1 = await rpc(jwtA, anon, 'close_cash_shift_v3', {
      p_shift_id: shiftId1,
      p_closing_cash: expectedCash1,
      p_difference_reason: null,
      p_closing_notes: 'QA tutup shift 1',
      p_idempotency_key: `close-1-${runId}`,
      p_manager_override_reason: null,
    });
    assert.equal(closed1.ok, true, JSON.stringify(closed1.data));
    assert.equal(closed1.data.cash_difference, 0);
    assert.equal(closed1.data.transaction_count, 3);
    assert.equal(closed1.data.close_report_version, 1);
    assert.equal(closed1.data.close_report.cash.expected_cash, expectedCash1);

    await check('close v3: replay idempoten tanpa mengubah respons tersimpan', async () => {
      const replay = await rpc(jwtA, anon, 'close_cash_shift_v3', {
        p_shift_id: shiftId1,
        p_closing_cash: expectedCash1,
        p_difference_reason: null,
        p_closing_notes: 'QA tutup shift 1',
        p_idempotency_key: `close-1-${runId}`,
        p_manager_override_reason: null,
      });
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      assert.equal(replay.data.idempotent_replay, true);
      assert.equal(replay.data.expected_cash, expectedCash1);
    });

    await check('close v3: key baru untuk shift tertutup ditolak', async () => {
      const verifyAgain = await rpc(jwtA, anon, 'verify_my_pin', {
        p_pin: pinA,
        p_purpose: 'close_shift',
      });
      assert.equal(verifyAgain.data.ok, true, JSON.stringify(verifyAgain.data));
      await expectRpcError(
        jwtA,
        anon,
        'close_cash_shift_v3',
        { ...closeBody, p_idempotency_key: `close-again-${runId}` },
        /sudah ditutup/,
      );
    });

    const verifyCashier = await rpc(jwtCashier, anon, 'verify_my_pin', {
      p_pin: pinCashier,
      p_purpose: 'close_shift',
    });
    assert.equal(verifyCashier.data.ok, true, JSON.stringify(verifyCashier.data));
    const closed2 = await rpc(jwtCashier, anon, 'close_cash_shift_v3', {
      p_shift_id: shiftId2,
      p_closing_cash: 0,
      p_difference_reason: null,
      p_closing_notes: 'QA tutup shift 2',
      p_idempotency_key: `close-2-${runId}`,
      p_manager_override_reason: null,
    });
    assert.equal(closed2.ok, true, JSON.stringify(closed2.data));
    assert.equal(closed2.data.close_report.shift.opened_by, ownerA);
    assert.equal(closed2.data.close_report.shift.closed_by, cashierA);

    await check('shift: tidak ada shift aktif setelah semua ditutup', async () => {
      const active = await rpc(jwtA, anon, 'get_active_cash_shift_v2', { p_register_id: regA1 });
      assert.equal(active.ok, true);
      assert.equal(active.data, null);
    });

    await check('invariant database: transaksi, item, shift, dan stok sesuai', async () => {
      const rows = readOnlySql(`
        SELECT
          (SELECT count(*) FROM public.transactions WHERE store_id = '${ownerA}') AS tx,
          (SELECT count(*) FROM public.transaction_items ti
             JOIN public.transactions t ON t.id = ti.transaction_id
            WHERE t.store_id = '${ownerA}') AS items,
          (SELECT count(*) FROM public.cash_shifts WHERE store_id = '${ownerA}' AND status = 'closed') AS closed_shifts,
          (SELECT current_stock FROM public.products WHERE id = '${productA}') AS stock,
          (SELECT count(*) FROM public.rpc_idempotency WHERE store_id = '${ownerA}') AS receipts;
      `);
      assert.equal(Number(rows[0].tx), 3);
      assert.equal(Number(rows[0].items), 3);
      assert.equal(Number(rows[0].closed_shifts), 2);
      assert.equal(Number(rows[0].stock), 46);
      assert.ok(Number(rows[0].receipts) >= 5);
    });
    completed = true;
  } finally {
    if (fixtureStores.length > 0) {
      assert.ok(fixtureStores.every((id) => /^[0-9a-f-]{36}$/.test(id)));
      const stores = fixtureStores.map((id) => `'${id}'`).join(',');
      const [residue] = readOnlySql(`
        SELECT (SELECT count(*) FROM public.financial_ledger_entries
                  WHERE store_id IN (${stores}))::int AS ledger,
               (SELECT count(*) FROM public.transactions
                  WHERE store_id IN (${stores}))::int AS transactions;`);
      if (keepFixture || residue.ledger > 0) {
        console.log(`Fixture v2 dipertahankan: stores=${fixtureStores.join(',')} ledger=${residue.ledger} transaksi=${residue.transactions}`);
      } else if (completed) {
        await cleanupFixture(adminCall, service, fixtureStores, fixtureOrgs, createdUsers);
      }
      const after = readOnlySql(`
        SELECT
          (SELECT count(*) FROM public.transactions) AS transactions,
          (SELECT count(*) FROM public.stores) AS stores,
          (SELECT count(*) FROM public.registers) AS registers;
      `);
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
