// Smoke tulis hosted PK-02 (M2E) Fase B pada project Etoong Dev.
//
// Membuktikan di database hosted (bukan PGlite) bahwa setelah migration
// 20261117000000_phase2_13_shift_close_report.sql terpasang:
//
//  1. PIN salah tidak menerbitkan bukti; tujuan verifikasi yang tidak dikenal
//     ditolak; bukti tujuan lain tidak dipakai untuk tutup shift.
//  2. Tanpa bukti PIN, close_cash_shift_v3 ditolak 42501 dan shift tetap open.
//  3. Alasan selisih yang hilang ditolak 23514 TANPA menghabiskan bukti PIN.
//  4. Tutup benar mengisi close_report dan setiap kolom snapshot sama dengan
//     close_report.cash (angka dihitung sekali).
//  5. Cetak ulang identik dua kali; koreksi pasca-tutup (void setelah tutup)
//     tercatat terpisah dan tidak mengubah laporan beku.
//  6. Replay idempotency mengembalikan respons tersimpan; payload berbeda
//     dengan key sama ditolak 23505.
//  7. Dua penutupan paralel: tepat satu yang menutup.
//  8. Dua pemakai satu bukti PIN paralel: bukti hanya terpakai sekali.
//  9. Tutup paksa oleh manajer + penolakan kasir atas shift orang lain.
// 10. Stub 0A000 (close_cash_shift_v2 & wrapper 5-arg) dan UPDATE langsung
//     pada cash_shifts ditolak trigger guard.
// 11. TTL bukti 10 menit untuk close_shift/force_close_shift, 60 detik untuk
//     tujuan lain, dan hanya satu bukti hidup per pengguna+tujuan.
// 12. Penjualan bersamaan dengan penutupan shift: tidak boleh ada penjualan
//     yang hilang dari laporan (atau dilaporkan tidak teruji).
//
// JANGAN DIJALANKAN tanpa approval tertulis dari PO ("approve smoke tulis").
// Interlock: skrip berhenti bila APPROVE_SMOKE_TULIS !== '1'.
//
// Semua data uji memakai runId unik berawalan `pk02-smoke-<timestamp>` dan
// dibersihkan sejauh mungkin di akhir (KEEP_FIXTURE=1 melewati cleanup).
// Ledger keuangan append-only: begitu ada entri ledger, store fixture tidak
// bisa dihapus lagi; sisa seperti itu dicetak apa adanya di akhir.
//
// Tidak ada PIN, hash PIN, proof_id, token, atau kunci API yang dicetak.
//
// Jalankan: APPROVE_SMOKE_TULIS=1 node hosted_pk02_shift_close_test.mjs
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keepFixture = process.env.KEEP_FIXTURE === '1';

// PIN fixture dibangkitkan saat runtime supaya tidak ada PIN di berkas.
// PIN akun wajib 6 digit; PIN salah sengaja tetap konstan.
const PIN_OWNER = String(crypto.randomInt(100000, 999999));
const PIN_CASHIER = String(crypto.randomInt(100000, 999999));
const WRONG_PIN = '000001';

if (process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error(
    'DITOLAK: smoke tulis hosted hanya berjalan dengan APPROVE_SMOKE_TULIS=1 '
      + 'setelah PO menulis "approve smoke tulis".',
  );
  process.exit(2);
}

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

/**
 * Ringkasan hasil yang aman dicetak. `proof_id` setara kredensial sekali pakai
 * dan token akses tidak pernah masuk log atau pesan assertion.
 */
function safeResult(data) {
  if (!data || typeof data !== 'object') return data;
  const {
    proof_id: _proofId,
    access_token: _accessToken,
    refresh_token: _refreshToken,
    ...rest
  } = data;
  return rest;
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
  assert.equal(
    res.ok,
    true,
    `Gagal membuat user ${email}: ${JSON.stringify(safeResult(res.data))}`,
  );
  return res.data.id ?? res.data.user?.id;
}

async function signIn(email, password, anon) {
  const res = await request('/auth/v1/token?grant_type=password', {
    method: 'POST',
    key: anon,
    body: { email, password },
  });
  assert.equal(res.ok, true, `Gagal sign in ${email}: ${JSON.stringify(safeResult(res.data))}`);
  return res.data.access_token;
}

// Jumlah baris seluruh tabel publik, dipakai untuk baseline dan sisa fixture.
const TABLE_COUNT_SQL = `
  SELECT table_name,
         (xpath('/row/c/text()',
           query_to_xml(format('SELECT count(*) AS c FROM public.%I', table_name),
             false, true, '')))[1]::text::bigint AS n
  FROM information_schema.tables
  WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
  ORDER BY table_name;
`;

function tableCounts() {
  const out = {};
  for (const row of readOnlySql(TABLE_COUNT_SQL)) {
    out[row.table_name] = Number(row.n);
  }
  return out;
}

function diffCounts(before, after) {
  const keys = new Set([...Object.keys(before), ...Object.keys(after)]);
  const diff = [];
  for (const key of [...keys].sort()) {
    const b = before[key] ?? 0;
    const a = after[key] ?? 0;
    if (a !== b) diff.push(`${key}: ${b} -> ${a}`);
  }
  return diff;
}

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });
  const rpc = (jwt, fn, body) =>
    request(`/rest/v1/rpc/${fn}`, { method: 'POST', jwt, key: anon, body });

  async function rpcOk(jwt, fn, body, label) {
    const res = await rpc(jwt, fn, body);
    assert.equal(
      res.ok,
      true,
      `${label ?? fn} gagal: ${JSON.stringify(safeResult(res.data))}`,
    );
    return res.data;
  }

  async function rpcError(jwt, fn, body, { code, pattern, label } = {}) {
    const res = await rpc(jwt, fn, body);
    assert.equal(res.ok, false, `${label ?? fn} seharusnya ditolak`);
    const text = JSON.stringify(safeResult(res.data));
    if (code) {
      assert.equal(res.data?.code, code, `${label ?? fn} SQLSTATE salah: ${text}`);
    }
    if (pattern) {
      assert.match(text, pattern, `${label ?? fn} pesan tidak sesuai: ${text}`);
    }
    return res;
  }

  const stamp = new Date().toISOString().replace(/[^0-9]/g, '').slice(0, 14);
  const runId = `pk02-smoke-${stamp}-${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  const emailOwner = `${runId}-owner@etoong.test`;
  const emailCashier = `${runId}-cashier@etoong.test`;

  const createdUsers = [];
  const before = tableCounts();

  console.log(`Target ${projectRef} runId ${runId}`);
  console.log(`Baseline tabel publik: ${Object.keys(before).length} tabel`);

  const owner = await createAuthUser(service, emailOwner, password, 'PK02 Smoke Owner');
  createdUsers.push(owner);
  const cashier = await createAuthUser(service, emailCashier, password, 'PK02 Smoke Kasir');
  createdUsers.push(cashier);

  // `handle_new_user` membuat profile + store (id = user id) + organization +
  // register default. Store milik owner dipakai sebagai cabang uji.
  const storeId = owner;
  const cashierOwnStoreId = cashier;
  const cashierOwnOrgId = cashier;
  console.log(`Fixture store=${storeId} owner=${owner} kasir=${cashier}`);

  const patchStore = await adminCall(`/rest/v1/stores?id=eq.${storeId}`, {
    method: 'PATCH',
    body: {
      name: `PK02 Smoke ${stamp}`,
      inventory_enabled: false,
      onboarding_state: 'ready',
    },
  });
  assert.equal(patchStore.ok, true, `Gagal menyiapkan store: ${JSON.stringify(patchStore.data)}`);

  const patchProfile = await adminCall(`/rest/v1/profiles?id=eq.${cashier}`, {
    method: 'PATCH',
    body: { store_id: storeId },
  });
  assert.equal(patchProfile.ok, true, `Gagal memindahkan profile kasir: ${JSON.stringify(patchProfile.data)}`);

  const membership = await adminCall('/rest/v1/store_members', {
    method: 'POST',
    prefer: 'resolution=merge-duplicates,return=minimal',
    body: { store_id: storeId, user_id: cashier, role: 'cashier', is_active: true },
  });
  assert.equal(membership.ok, true, `Gagal membuat store_members: ${JSON.stringify(membership.data)}`);

  const productId = crypto.randomUUID();
  const product = await adminCall('/rest/v1/products', {
    method: 'POST',
    prefer: 'return=minimal',
    body: {
      id: productId,
      name: `Kopi PK02 ${stamp}`,
      category: 'Minuman',
      price: 20000,
      store_id: storeId,
      current_stock: 50,
      track_stock: false,
      created_by: owner,
    },
  });
  assert.equal(product.ok, true, `Gagal membuat produk: ${JSON.stringify(product.data)}`);

  const jwtOwner = await signIn(emailOwner, password, anon);
  const jwtCashier = await signIn(emailCashier, password, anon);

  await rpcOk(jwtOwner, 'set_my_pin', { p_new_pin: PIN_OWNER }, 'set_my_pin owner');
  await rpcOk(jwtCashier, 'set_my_pin', { p_new_pin: PIN_CASHIER }, 'set_my_pin kasir');

  // Register: default (id = store) sudah ada; tambah tujuh register uji.
  const registers = [];
  for (let i = 1; i <= 7; i += 1) {
    const created = await rpcOk(jwtOwner, 'create_register', {
      p_code: `PK${i}-${runId.slice(-4)}`,
      p_name: `Kasir PK02 ${i}`,
    }, `create_register ${i}`);
    registers.push(created.id);
  }
  const defaultRegisterId = storeId;

  const pinProofStats = (userId, purpose) =>
    readOnlySql(`
      SELECT count(*)::int AS total,
             count(*) FILTER (WHERE consumed_at IS NULL)::int AS alive,
             COALESCE(EXTRACT(EPOCH FROM (max(expires_at) - now()))::int, 0) AS ttl_seconds
      FROM public.pin_proofs
      WHERE user_id = '${userId}' AND purpose = '${purpose}';
    `)[0];

  // ── 1. PIN salah tidak menerbitkan bukti ─────────────────────────────────
  await check('1. PIN salah tidak menerbitkan bukti dan menaikkan failed_count', async () => {
    const before = pinProofStats(cashier, 'close_shift');
    const res = await rpcOk(jwtCashier, 'verify_my_pin', {
      p_pin: WRONG_PIN,
      p_purpose: 'close_shift',
    });
    assert.equal(res.ok, false, 'PIN salah tidak boleh lolos');
    assert.equal(res.reason, 'wrong_pin');
    assert.equal(res.proof_id, undefined, 'PIN salah tidak boleh menerbitkan bukti');
    const after = pinProofStats(cashier, 'close_shift');
    assert.equal(after.total, before.total, 'tidak boleh ada baris pin_proofs baru');
    const pin = readOnlySql(
      `SELECT failed_count FROM public.user_pins WHERE user_id = '${cashier}';`,
    )[0];
    assert.equal(Number(pin.failed_count), 1, 'failed_count harus 1');
    console.log(`  failed_count=${pin.failed_count} proof_baru=${after.total - before.total}`);
  });

  // ── 2a. Tujuan verifikasi tidak dikenal ──────────────────────────────────
  await check('2a. Tujuan verifikasi PIN tidak dikenal ditolak 23514', async () => {
    await rpcError(jwtOwner, 'verify_my_pin', {
      p_pin: PIN_OWNER,
      p_purpose: 'tujuan_karangan',
    }, { code: '23514', pattern: /Tujuan verifikasi PIN tidak dikenal/ });
  });

  // ── S1: shift utama dengan satu penjualan tunai ──────────────────────────
  const shift1 = await rpcOk(jwtOwner, 'open_cash_shift_v2', {
    p_register_id: registers[0],
    p_opening_cash: 100000,
    p_notes: 'PK02 smoke shift utama',
    p_idempotency_key: `open-s1-${runId}`,
  }, 'open shift S1');
  const shift1Id = shift1.id;

  const sale = await rpcOk(jwtOwner, 'create_transaction_with_items_v2', {
    p_register_id: registers[0],
    p_invoice_number: `PK02-${runId}-S1`,
    p_total_amount: 40000,
    p_payment_method: 'Cash',
    p_cashier_id: owner,
    p_items: [{ product_id: productId, quantity: 2 }],
    p_discount_amount: 0,
    p_is_tax_exempt: false,
    p_tax_exempt_reason: null,
    p_idempotency_key: `sale-s1-${runId}`,
  }, 'sale S1');
  assert.equal(sale.total_amount, 40000);
  assert.equal(sale.shift_id, shift1Id);

  // ── 2b. Tanpa bukti PIN ──────────────────────────────────────────────────
  await check('2b. Tanpa bukti PIN close_cash_shift_v3 ditolak 42501, shift tetap open', async () => {
    await rpcError(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift1Id,
      p_closing_cash: 140000,
      p_difference_reason: null,
      p_closing_notes: 'tanpa bukti',
      p_idempotency_key: `close-noproof-${runId}`,
      p_manager_override_reason: null,
    }, { code: '42501', pattern: /Verifikasi PIN diperlukan/ });
    const row = readOnlySql(
      `SELECT status, close_report FROM public.cash_shifts WHERE id = '${shift1Id}';`,
    )[0];
    assert.equal(row.status, 'open');
    assert.equal(row.close_report, null);
  });

  // ── 2c. Bukti tujuan lain tidak dipakai untuk tutup shift ────────────────
  await check('2c. Bukti tujuan lain (reset_pin) tidak dipakai untuk tutup shift', async () => {
    const proof = await rpcOk(jwtOwner, 'verify_my_pin', {
      p_pin: PIN_OWNER,
      p_purpose: 'reset_pin',
    });
    assert.ok(proof.proof_id, 'bukti reset_pin harus terbit');
    await rpcError(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift1Id,
      p_closing_cash: 140000,
      p_difference_reason: null,
      p_closing_notes: 'bukti tujuan salah',
      p_idempotency_key: `close-wrongpurpose-${runId}`,
      p_manager_override_reason: null,
    }, { code: '42501', pattern: /Verifikasi PIN diperlukan/ });
  });

  // ── 10a. Stub jalur lama ─────────────────────────────────────────────────
  await check('10a. close_cash_shift_v2 dan wrapper 5-arg menjadi stub 0A000', async () => {
    const v2 = await rpcError(jwtOwner, 'close_cash_shift_v2', {
      p_shift_id: shift1Id,
      p_closing_cash: 140000,
      p_difference_reason: null,
      p_closing_notes: 'stub v2',
      p_idempotency_key: `close-stub-v2-${runId}`,
      p_manager_override_reason: null,
    }, { code: '0A000', pattern: /Upgrade aplikasi diperlukan/ });
    assert.match(JSON.stringify(v2.data), /close_cash_shift_v3/);
    await rpcError(jwtOwner, 'close_cash_shift', {
      p_shift_id: shift1Id,
      p_closing_cash: 140000,
      p_difference_reason: null,
      p_closing_notes: 'stub 5 arg',
      p_idempotency_key: `close-stub-5-${runId}`,
    }, { code: '0A000', pattern: /Upgrade aplikasi diperlukan/ });
    const row = readOnlySql(
      `SELECT status FROM public.cash_shifts WHERE id = '${shift1Id}';`,
    )[0];
    assert.equal(row.status, 'open', 'stub tidak boleh menutup shift');
  });

  // ── 11. TTL bukti + satu bukti hidup per pengguna+tujuan ────────────────
  await check('11. TTL 10 menit close_shift/force_close_shift, 60 detik tujuan lain, satu bukti hidup', async () => {
    const first = await rpcOk(jwtOwner, 'verify_my_pin', {
      p_pin: PIN_OWNER,
      p_purpose: 'close_shift',
    });
    const second = await rpcOk(jwtOwner, 'verify_my_pin', {
      p_pin: PIN_OWNER,
      p_purpose: 'close_shift',
    });
    assert.notEqual(first.proof_id, second.proof_id, 'bukti baru harus berbeda');

    const closeStats = pinProofStats(owner, 'close_shift');
    assert.equal(closeStats.alive, 1, 'hanya satu bukti hidup untuk close_shift');
    assert.ok(
      closeStats.ttl_seconds >= 590 && closeStats.ttl_seconds <= 600,
      `TTL close_shift harus ~600s, dapat ${closeStats.ttl_seconds}`,
    );
    const cancelled = readOnlySql(`
      SELECT count(*)::int AS n FROM public.pin_proofs
      WHERE user_id = '${owner}' AND purpose = 'close_shift' AND consumed_at IS NOT NULL;
    `)[0];
    assert.ok(Number(cancelled.n) >= 1, 'bukti lama harus dibatalkan');

    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'force_close_shift' });
    const forceStats = pinProofStats(owner, 'force_close_shift');
    assert.ok(
      forceStats.ttl_seconds >= 590 && forceStats.ttl_seconds <= 600,
      `TTL force_close_shift harus ~600s, dapat ${forceStats.ttl_seconds}`,
    );
    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'void_transaction' });
    const voidStats = pinProofStats(owner, 'void_transaction');
    assert.ok(
      voidStats.ttl_seconds >= 50 && voidStats.ttl_seconds <= 60,
      `TTL void_transaction harus ~60s, dapat ${voidStats.ttl_seconds}`,
    );
    console.log(
      `  ttl close_shift=${closeStats.ttl_seconds}s force=${forceStats.ttl_seconds}s void=${voidStats.ttl_seconds}s`,
    );
  });

  // ── 4. Tutup benar: snapshot = close_report.cash ─────────────────────────
  const close1Key = `close-s1-${runId}`;
  const closed1 = await rpcOk(jwtOwner, 'close_cash_shift_v3', {
    p_shift_id: shift1Id,
    p_closing_cash: 140000,
    p_difference_reason: null,
    p_closing_notes: 'Tutup benar PK02',
    p_idempotency_key: close1Key,
    p_manager_override_reason: null,
  }, 'close S1');
  const report1 = closed1.close_report;

  await check('4. Tutup benar: snapshot sama persis dengan close_report.cash', async () => {
    assert.equal(closed1.status, 'closed');
    assert.equal(closed1.close_report_version, 1);
    assert.equal(closed1.idempotent_replay, false);
    assert.equal(closed1.expected_cash, 140000);
    assert.equal(closed1.cash_difference, 0);
    assert.equal(report1.schema_version, 1);
    assert.equal(report1.cash.opening_cash, 100000);
    assert.equal(report1.cash.cash_sales, 40000);
    assert.equal(report1.cash.non_cash_sales, 0);
    assert.equal(report1.cash.expected_cash, 140000);
    assert.equal(report1.cash.closing_cash, 140000);
    assert.equal(report1.cash.cash_difference, 0);
    assert.equal(report1.cash.transaction_count, 1);
    assert.equal(report1.items_sold.line_count, 1);
    assert.equal(report1.items_sold.total_quantity, 2);
    assert.equal(report1.items_sold.total_subtotal, 40000);
    const cashMethod = report1.payments.methods.find((m) => m.method === 'Cash');
    assert.equal(cashMethod.count, 1);
    assert.equal(cashMethod.gross, 40000);
    assert.equal(report1.payments.methods.length, 3, 'tiga metode selalu ada');

    const row = readOnlySql(`
      SELECT cash_sales, non_cash_sales, voided_cash_total, prior_shift_void_cash,
             cash_in_total, cash_out_total, transaction_count, expected_cash,
             closing_cash, cash_difference, close_report_version,
             close_report->'cash'->>'cash_sales' AS r_cash_sales,
             close_report->'cash'->>'non_cash_sales' AS r_non_cash_sales,
             close_report->'cash'->>'voided_cash_total' AS r_voided,
             close_report->'cash'->>'prior_shift_void_cash' AS r_prior,
             close_report->'cash'->>'cash_in_total' AS r_in,
             close_report->'cash'->>'cash_out_total' AS r_out,
             close_report->'cash'->>'transaction_count' AS r_count,
             close_report->'cash'->>'expected_cash' AS r_expected,
             close_report->'cash'->>'closing_cash' AS r_closing,
             close_report->'cash'->>'cash_difference' AS r_difference
      FROM public.cash_shifts WHERE id = '${shift1Id}';
    `)[0];
    const pairs = [
      ['cash_sales', 'r_cash_sales'],
      ['non_cash_sales', 'r_non_cash_sales'],
      ['voided_cash_total', 'r_voided'],
      ['prior_shift_void_cash', 'r_prior'],
      ['cash_in_total', 'r_in'],
      ['cash_out_total', 'r_out'],
      ['transaction_count', 'r_count'],
      ['expected_cash', 'r_expected'],
      ['closing_cash', 'r_closing'],
      ['cash_difference', 'r_difference'],
    ];
    for (const [column, reportColumn] of pairs) {
      assert.equal(
        Number(row[column]),
        Number(row[reportColumn]),
        `${column} kolom (${row[column]}) != close_report.cash (${row[reportColumn]})`,
      );
    }
    assert.equal(Number(row.close_report_version), 1);
    console.log(
      `  snapshot: cash_sales=${row.cash_sales} expected=${row.expected_cash} closing=${row.closing_cash} diff=${row.cash_difference} tx=${row.transaction_count}`,
    );
  });

  // ── 6. Replay idempotency ────────────────────────────────────────────────
  await check('6. Replay idempotency mengembalikan respons tersimpan tanpa bukti baru', async () => {
    const proofsBefore = Number(pinProofStats(owner, 'close_shift').total);
    const replay = await rpcOk(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift1Id,
      p_closing_cash: 140000,
      p_difference_reason: null,
      p_closing_notes: 'Tutup benar PK02',
      p_idempotency_key: close1Key,
      p_manager_override_reason: null,
    }, 'replay close S1');
    assert.equal(replay.idempotent_replay, true);
    const { idempotent_replay: flagA, ...restA } = replay;
    const { idempotent_replay: flagB, ...restB } = closed1;
    assert.equal(flagA, true);
    assert.equal(flagB, false);
    assert.deepEqual(restA, restB, 'isi respons tersimpan tidak berubah');

    const receipts = readOnlySql(`
      SELECT count(*)::int AS n, max(response->>'idempotent_replay') AS stored_flag
      FROM public.rpc_idempotency
      WHERE store_id = '${storeId}' AND scope = 'close_cash_shift_v3';
    `)[0];
    assert.equal(Number(receipts.n), 1, 'tepat satu receipt close_cash_shift_v3');
    assert.equal(receipts.stored_flag, 'false', 'respons tersimpan tidak diubah');
    assert.equal(
      Number(pinProofStats(owner, 'close_shift').total),
      proofsBefore,
      'replay tidak boleh menerbitkan/mengonsumsi bukti baru',
    );
  });

  await check('6b. Replay dengan payload berbeda ditolak 23505', async () => {
    await rpcError(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift1Id,
      p_closing_cash: 139000,
      p_difference_reason: null,
      p_closing_notes: 'Tutup benar PK02',
      p_idempotency_key: close1Key,
      p_manager_override_reason: null,
    }, { code: '23505', pattern: /CONFLICT/ });
  });

  // ── 5. Cetak ulang identik + koreksi pasca-tutup ─────────────────────────
  await check('5. Cetak ulang identik; koreksi pasca-tutup tercatat terpisah', async () => {
    const first = await rpcOk(jwtOwner, 'get_shift_close_report', { p_shift_id: shift1Id });
    const second = await rpcOk(jwtOwner, 'get_shift_close_report', { p_shift_id: shift1Id });
    assert.deepEqual(first.close_report, second.close_report, 'cetak ulang harus identik');
    assert.equal(first.report_available, true);
    assert.equal(first.close_report_version, 1);
    assert.equal(first.post_close_corrections.count, 0);

    const voided = await rpcOk(jwtOwner, 'void_transaction_v2', {
      p_transaction_id: sale.id,
      p_reason: 'Koreksi setelah tutup (PK02 smoke)',
    });
    assert.equal(voided.status, 'voided');

    const after = await rpcOk(jwtOwner, 'get_shift_close_report', { p_shift_id: shift1Id });
    assert.deepEqual(after.close_report, first.close_report, 'laporan beku tidak boleh berubah');
    assert.ok(
      after.post_close_corrections.count > first.post_close_corrections.count,
      'koreksi pasca-tutup harus bertambah',
    );
    assert.ok(after.post_close_corrections.cash_effect < 0, 'efek kas koreksi harus negatif');
    console.log(
      `  koreksi count=${after.post_close_corrections.count} cash_effect=${after.post_close_corrections.cash_effect}`,
    );
  });

  // ── 10b. UPDATE langsung pada shift tertutup ─────────────────────────────
  await check('10b. UPDATE close_report shift tertutup ditolak trigger 0A000', async () => {
    const res = await adminCall(`/rest/v1/cash_shifts?id=eq.${shift1Id}`, {
      method: 'PATCH',
      body: { close_report: {} },
    });
    assert.equal(res.ok, false, 'UPDATE close_report harus ditolak');
    assert.equal(res.data?.code, '0A000', JSON.stringify(res.data));
    assert.match(JSON.stringify(res.data), /beku|tertutup/i);
    const row = readOnlySql(
      `SELECT close_report->'cash'->>'expected_cash' AS expected FROM public.cash_shifts WHERE id = '${shift1Id}';`,
    )[0];
    assert.equal(Number(row.expected), 140000, 'laporan beku tetap utuh');
  });

  // ── 3. Alasan selisih hilang + bukti tidak terpakai ──────────────────────
  await check('3. Alasan selisih hilang ditolak 23514 dan bukti PIN tidak terpakai', async () => {
    const shift = await rpcOk(jwtOwner, 'open_cash_shift_v2', {
      p_register_id: registers[1],
      p_opening_cash: 0,
      p_notes: 'PK02 smoke selisih',
      p_idempotency_key: `open-s2-${runId}`,
    }, 'open shift S2');

    const preview = await rpcOk(jwtOwner, 'preview_shift_close', {
      p_shift_id: shift.id,
      p_closing_cash: 5000,
    });
    assert.equal(preview.expected_cash, 0);
    assert.equal(preview.cash_difference, 5000);
    assert.equal(preview.difference_reason_required, true);

    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'close_shift' });
    const aliveBefore = pinProofStats(owner, 'close_shift').alive;
    assert.equal(aliveBefore, 1, 'harus ada satu bukti hidup sebelum penutupan');

    await rpcError(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift.id,
      p_closing_cash: 5000,
      p_difference_reason: null,
      p_closing_notes: 'lupa alasan',
      p_idempotency_key: `close-s2-fail-${runId}`,
      p_manager_override_reason: null,
    }, { code: '23514', pattern: /Alasan selisih kas wajib diisi/ });

    const aliveAfter = pinProofStats(owner, 'close_shift').alive;
    assert.equal(aliveAfter, 1, 'bukti PIN tidak boleh terpakai oleh permintaan yang gagal');
    const row = readOnlySql(
      `SELECT status FROM public.cash_shifts WHERE id = '${shift.id}';`,
    )[0];
    assert.equal(row.status, 'open', 'shift harus tetap open');

    // Bukti yang sama masih sah: penutupan berikutnya tidak minta PIN lagi.
    const closed = await rpcOk(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift.id,
      p_closing_cash: 0,
      p_difference_reason: null,
      p_closing_notes: 'selisih dibatalkan',
      p_idempotency_key: `close-s2-ok-${runId}`,
      p_manager_override_reason: null,
    }, 'close S2');
    assert.equal(closed.status, 'closed');
    assert.equal(closed.expected_cash, 0);
    assert.equal(closed.cash_difference, 0);
    assert.equal(pinProofStats(owner, 'close_shift').alive, 0, 'bukti terpakai sekali');
    console.log(`  alive sebelum=${aliveBefore} sesudah gagal=${aliveAfter} sesudah tutup=0`);
  });

  // ── 8. Dua pemakai satu bukti PIN paralel ────────────────────────────────
  await check('8. Dua pemakai satu bukti PIN paralel: bukti hanya terpakai sekali', async () => {
    const shift = await rpcOk(jwtOwner, 'open_cash_shift_v2', {
      p_register_id: registers[2],
      p_opening_cash: 0,
      p_notes: 'PK02 smoke bukti paralel',
      p_idempotency_key: `open-s3-${runId}`,
    }, 'open shift S3');
    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'close_shift' });
    assert.equal(pinProofStats(owner, 'close_shift').alive, 1);

    const [left, right] = await Promise.all([
      rpc(jwtOwner, 'close_cash_shift_v3', {
        p_shift_id: shift.id,
        p_closing_cash: 0,
        p_difference_reason: null,
        p_closing_notes: 'paralel A',
        p_idempotency_key: `close-s3-a-${runId}`,
        p_manager_override_reason: null,
      }),
      rpc(jwtOwner, 'close_cash_shift_v3', {
        p_shift_id: shift.id,
        p_closing_cash: 0,
        p_difference_reason: null,
        p_closing_notes: 'paralel B',
        p_idempotency_key: `close-s3-b-${runId}`,
        p_manager_override_reason: null,
      }),
    ]);
    const succeeded = [left, right].filter((res) => res.ok);
    const failed = [left, right].filter((res) => !res.ok);
    assert.equal(succeeded.length, 1, 'tepat satu pemakai bukti boleh berhasil');
    assert.equal(failed.length, 1, 'tepat satu pemakai bukti harus ditolak');
    assert.match(
      JSON.stringify(safeResult(failed[0].data)),
      /Verifikasi PIN diperlukan|sudah ditutup/i,
      `penolakan tidak sesuai: ${JSON.stringify(safeResult(failed[0].data))}`,
    );
    const rows = readOnlySql(`
      SELECT (SELECT status FROM public.cash_shifts WHERE id = '${shift.id}') AS status,
             (SELECT count(*)::int FROM public.rpc_idempotency
               WHERE shift_id = '${shift.id}' AND scope = 'close_cash_shift_v3') AS receipts,
             (SELECT count(*)::int FROM public.pin_proofs
               WHERE user_id = '${owner}' AND purpose = 'close_shift' AND consumed_at IS NULL) AS alive;
    `)[0];
    assert.equal(rows.status, 'closed');
    assert.equal(Number(rows.receipts), 1, 'tepat satu receipt penutupan');
    assert.equal(Number(rows.alive), 0, 'tidak ada bukti tersisa');
    console.log(`  sukses=${succeeded.length} gagal=${failed.length} receipts=${rows.receipts}`);
  });

  // ── 9. Penolakan kasir + tutup paksa oleh manajer ────────────────────────
  await check('9a. Kasir ditolak menutup shift milik pengguna lain (42501)', async () => {
    const shift = await rpcOk(jwtOwner, 'open_cash_shift_v2', {
      p_register_id: registers[3],
      p_opening_cash: 0,
      p_notes: 'PK02 smoke shift owner',
      p_idempotency_key: `open-s4-${runId}`,
    }, 'open shift S4');
    await rpcOk(jwtCashier, 'verify_my_pin', { p_pin: PIN_CASHIER, p_purpose: 'force_close_shift' });
    await rpcError(jwtCashier, 'close_cash_shift_v3', {
      p_shift_id: shift.id,
      p_closing_cash: 0,
      p_difference_reason: null,
      p_closing_notes: 'kasir coba tutup',
      p_idempotency_key: `close-s4-cashier-${runId}`,
      p_manager_override_reason: 'coba paksa',
    }, { code: '42501', pattern: /Akses ditolak|shift bukan milik pengguna aktif/ });
    const row = readOnlySql(
      `SELECT status FROM public.cash_shifts WHERE id = '${shift.id}';`,
    )[0];
    assert.equal(row.status, 'open', 'shift tetap open setelah penolakan');
    // Owner menutup normal (dia pembuka shift).
    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'close_shift' });
    const closed = await rpcOk(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift.id,
      p_closing_cash: 0,
      p_difference_reason: null,
      p_closing_notes: 'owner tutup normal',
      p_idempotency_key: `close-s4-owner-${runId}`,
      p_manager_override_reason: null,
    }, 'close S4');
    assert.equal(closed.status, 'closed');
  });

  await check('9b. Tutup paksa oleh manajer mencatat pin_purpose force_close_shift', async () => {
    const shift = await rpcOk(jwtCashier, 'open_cash_shift_v2', {
      p_register_id: registers[4],
      p_opening_cash: 0,
      p_notes: 'PK02 smoke shift kasir',
      p_idempotency_key: `open-s5-${runId}`,
    }, 'open shift S5');
    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'force_close_shift' });
    const closed = await rpcOk(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift.id,
      p_closing_cash: 0,
      p_difference_reason: null,
      p_closing_notes: 'tutup paksa manajer',
      p_idempotency_key: `close-s5-force-${runId}`,
      p_manager_override_reason: 'Kasir pulang lebih awal (smoke PK02)',
    }, 'force close S5');
    assert.equal(closed.status, 'closed');
    const log = readOnlySql(`
      SELECT detail->>'pin_purpose' AS purpose, detail->>'manager_override_reason' AS reason
      FROM public.store_activity_log
      WHERE store_id = '${storeId}' AND action = 'shift.closed'
        AND target_id = '${shift.id}';
    `)[0];
    assert.equal(log.purpose, 'force_close_shift');
    assert.match(log.reason, /Kasir pulang lebih awal/);
    console.log(`  pin_purpose=${log.purpose}`);
  });

  // ── 7. Dua penutupan paralel ─────────────────────────────────────────────
  await check('7. Dua penutupan paralel: tepat satu yang menutup', async () => {
    const shift = await rpcOk(jwtCashier, 'open_cash_shift_v2', {
      p_register_id: registers[5],
      p_opening_cash: 0,
      p_notes: 'PK02 smoke tutup paralel',
      p_idempotency_key: `open-s6-${runId}`,
    }, 'open shift S6');
    await rpcOk(jwtCashier, 'verify_my_pin', { p_pin: PIN_CASHIER, p_purpose: 'close_shift' });
    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'force_close_shift' });

    const [kasirRes, ownerRes] = await Promise.all([
      rpc(jwtCashier, 'close_cash_shift_v3', {
        p_shift_id: shift.id,
        p_closing_cash: 0,
        p_difference_reason: null,
        p_closing_notes: 'kasir tutup',
        p_idempotency_key: `close-s6-kasir-${runId}`,
        p_manager_override_reason: null,
      }),
      rpc(jwtOwner, 'close_cash_shift_v3', {
        p_shift_id: shift.id,
        p_closing_cash: 0,
        p_difference_reason: null,
        p_closing_notes: 'manajer tutup paksa',
        p_idempotency_key: `close-s6-owner-${runId}`,
        p_manager_override_reason: 'Tutup paksa paralel (smoke PK02)',
      }),
    ]);
    const succeeded = [kasirRes, ownerRes].filter((res) => res.ok);
    const failed = [kasirRes, ownerRes].filter((res) => !res.ok);
    assert.equal(succeeded.length, 1, 'tepat satu penutupan berhasil');
    assert.equal(failed.length, 1, 'tepat satu penutupan gagal');
    assert.match(
      JSON.stringify(safeResult(failed[0].data)),
      /sudah ditutup|Verifikasi PIN diperlukan|Akses ditolak/i,
      `penolakan tidak sesuai: ${JSON.stringify(safeResult(failed[0].data))}`,
    );
    const rows = readOnlySql(`
      SELECT (SELECT status FROM public.cash_shifts WHERE id = '${shift.id}') AS status,
             (SELECT count(*)::int FROM public.rpc_idempotency
               WHERE shift_id = '${shift.id}' AND scope = 'close_cash_shift_v3') AS receipts,
             (SELECT count(*)::int FROM public.cash_shifts WHERE id = '${shift.id}' AND closed_at IS NOT NULL) AS closed_rows;
    `)[0];
    assert.equal(rows.status, 'closed');
    assert.equal(Number(rows.receipts), 1);
    assert.equal(Number(rows.closed_rows), 1);
    const winner = succeeded[0].data;
    console.log(
      `  sukses=${succeeded.length} gagal=${failed.length} pemenang=${winner.close_report.shift.closed_by === owner ? 'owner' : 'kasir'} receipts=${rows.receipts}`,
    );
  });

  // ── 12. Penjualan bersamaan penutupan ────────────────────────────────────
  await check('12. Penjualan bersamaan tutup shift: tidak ada penjualan yang hilang', async () => {
    const shift = await rpcOk(jwtCashier, 'open_cash_shift_v2', {
      p_register_id: registers[6],
      p_opening_cash: 0,
      p_notes: 'PK02 smoke balapan jual-tutup',
      p_idempotency_key: `open-s7-${runId}`,
    }, 'open shift S7');
    await rpcOk(jwtCashier, 'verify_my_pin', { p_pin: PIN_CASHIER, p_purpose: 'close_shift' });

    const saleBody = {
      p_register_id: registers[6],
      p_invoice_number: `PK02-${runId}-RACE`,
      p_total_amount: 40000,
      p_payment_method: 'Cash',
      p_cashier_id: cashier,
      p_items: [{ product_id: productId, quantity: 2 }],
      p_discount_amount: 0,
      p_is_tax_exempt: false,
      p_tax_exempt_reason: null,
      p_idempotency_key: `sale-race-${runId}`,
    };
    const closeBody = {
      p_shift_id: shift.id,
      p_closing_cash: 0,
      p_difference_reason: 'Rekonsiliasi uji balapan jual-tutup',
      p_closing_notes: 'balapan',
      p_idempotency_key: `close-s7-${runId}`,
      p_manager_override_reason: null,
    };
    const [saleRes, closeRes] = await Promise.all([
      rpc(jwtCashier, 'create_transaction_with_items_v2', saleBody),
      rpc(jwtCashier, 'close_cash_shift_v3', closeBody),
    ]);

    assert.equal(closeRes.ok, true, `penutupan harus berhasil: ${JSON.stringify(safeResult(closeRes.data))}`);
    const report = closeRes.data.close_report;
    const counts = readOnlySql(`
      SELECT count(*)::int AS tx
      FROM public.transactions
      WHERE shift_id = '${shift.id}' AND status = 'completed';
    `)[0];
    const storedTx = Number(counts.tx);
    if (saleRes.ok) {
      assert.equal(report.cash.transaction_count, 1, 'penjualan yang menang balapan harus masuk laporan');
      assert.equal(report.cash.cash_sales, 40000);
      assert.equal(storedTx, 1);
      console.log('  hasil: penjualan menang balapan, masuk laporan (tx=1, cash_sales=40000)');
    } else {
      assert.match(
        JSON.stringify(safeResult(saleRes.data)),
        /sudah ditutup|tidak cocok/i,
        `penolakan penjualan tidak sesuai: ${JSON.stringify(safeResult(saleRes.data))}`,
      );
      assert.equal(report.cash.transaction_count, 0, 'laporan tidak boleh menghitung penjualan yang ditolak');
      assert.equal(storedTx, 0);
      console.log('  hasil: penutupan menang balapan, penjualan ditolak sebelum tersimpan (tx=0)');
    }
  });

  // ── 10c. UPDATE status closed langsung ───────────────────────────────────
  await check('10c. UPDATE status closed langsung pada shift open ditolak 42501', async () => {
    const shift = await rpcOk(jwtOwner, 'open_cash_shift_v2', {
      p_register_id: defaultRegisterId,
      p_opening_cash: 0,
      p_notes: 'PK02 smoke guard update',
      p_idempotency_key: `open-s8-${runId}`,
    }, 'open shift S8');
    const res = await adminCall(`/rest/v1/cash_shifts?id=eq.${shift.id}`, {
      method: 'PATCH',
      body: { status: 'closed', closed_at: new Date().toISOString() },
    });
    assert.equal(res.ok, false, 'UPDATE status closed harus ditolak');
    assert.equal(res.data?.code, '42501', JSON.stringify(res.data));
    assert.match(JSON.stringify(res.data), /close_cash_shift_v3/);
    const row = readOnlySql(
      `SELECT status, close_report FROM public.cash_shifts WHERE id = '${shift.id}';`,
    )[0];
    assert.equal(row.status, 'open');
    assert.equal(row.close_report, null);
    // Tutup lewat jalur resmi supaya tidak meninggalkan shift open.
    await rpcOk(jwtOwner, 'verify_my_pin', { p_pin: PIN_OWNER, p_purpose: 'close_shift' });
    const closed = await rpcOk(jwtOwner, 'close_cash_shift_v3', {
      p_shift_id: shift.id,
      p_closing_cash: 0,
      p_difference_reason: null,
      p_closing_notes: 'tutup setelah uji guard',
      p_idempotency_key: `close-s8-${runId}`,
      p_manager_override_reason: null,
    }, 'close S8');
    assert.equal(closed.status, 'closed');
  });

  // ── Cleanup ──────────────────────────────────────────────────────────────
  const cleanupNotes = [];
  if (keepFixture) {
    console.log('KEEP_FIXTURE=1, fixture dibiarkan.');
  } else {
    console.log('Cleanup fixture...');
    const adminDelete = async (table, filter, label) => {
      const res = await adminCall(`/rest/v1/${table}?${filter}`, { method: 'DELETE' });
      if (!res.ok) cleanupNotes.push(`${table} ${label}: ${JSON.stringify(safeResult(res.data))}`);
      return res.ok;
    };

    // 1. Bukti dan PIN fixture tidak punya nilai finansial: selalu dihapus.
    for (const userId of [owner, cashier]) {
      await adminDelete('pin_proofs', `user_id=eq.${userId}`, userId);
      await adminDelete('user_pins', `user_id=eq.${userId}`, userId);
    }

    // 2. Baris non-finansial store uji. `rpc_idempotency` wajib lebih dulu:
    //    kolom shift_id dan register_id memakai ON DELETE RESTRICT.
    for (const table of [
      'store_members',
      'store_activity_log',
      'rpc_idempotency',
      'saved_order_sync_operations',
      'saved_orders',
      'stock_movements',
      'cash_shift_movements',
      'daily_expenses',
    ]) {
      await adminDelete(table, `store_id=eq.${storeId}`, `store ${storeId}`);
    }

    // 3. Baris finansial: urut dari anak ke induk karena
    //    transactions.(store_id,register_id) dan cash_shifts.(store_id,register_id)
    //    memakai ON DELETE RESTRICT ke registers.
    await adminDelete('transactions', `store_id=eq.${storeId}`, `store ${storeId}`);
    await adminDelete('cash_shifts', `store_id=eq.${storeId}`, `store ${storeId}`);
    await adminDelete('products', `store_id=eq.${storeId}`, `store ${storeId}`);
    await adminDelete('registers', `store_id=eq.${storeId}`, `store ${storeId}`);

    // 4. Katalog organisasi yang di-seed trigger `trg_seed_product_categories`.
    await adminDelete(
      'product_categories',
      `organization_id=eq.${storeId}`,
      `organization ${storeId}`,
    );
    await adminDelete(
      'organization_members',
      `organization_id=eq.${storeId}`,
      `organization ${storeId}`,
    );

    // 5. Store/org/register bawaan user kasir (tanpa entri ledger) dihapus utuh.
    await adminDelete('registers', `id=eq.${cashierOwnStoreId}`, cashierOwnStoreId);
    await adminDelete('product_categories', `organization_id=eq.${cashierOwnOrgId}`, cashierOwnOrgId);
    await adminDelete('organization_members', `organization_id=eq.${cashierOwnOrgId}`, cashierOwnOrgId);
    await adminDelete('stores', `id=eq.${cashierOwnStoreId}`, cashierOwnStoreId);
    await adminDelete('organizations', `id=eq.${cashierOwnOrgId}`, cashierOwnOrgId);

    // 6. Store & organisasi owner: dihentikan trigger ledger append-only bila
    //    sudah ada entri ledger, dan `organizations.created_by` (RESTRICT)
    //    selama profile pemilik masih ada. Tidak dipaksa, hanya dicatat.
    await adminDelete('stores', `id=eq.${storeId}`, storeId);
    await adminDelete('organizations', `id=eq.${storeId}`, storeId);

    // 7. Akun auth fixture. Penghapusan profile memicu UPDATE pada
    //    financial_ledger_entries.actor_id (ON DELETE SET NULL), sehingga ikut
    //    ditolak 0A000 selama entri ledger masih ada.
    for (const [userId, label] of [[cashier, 'kasir'], [owner, 'owner']]) {
      const res = await request(`/auth/v1/admin/users/${userId}`, {
        method: 'DELETE',
        key: service,
        jwt: service,
      });
      if (!res.ok) {
        cleanupNotes.push(`auth user ${label} ${userId}: ${JSON.stringify(safeResult(res.data))}`);
      }
    }
    for (const note of cleanupNotes) console.log(`  cleanup dilewati -> ${note}`);
  }

  const after = tableCounts();
  const diff = diffCounts(before, after);
  console.log('\nSelisih row count tabel publik vs baseline:');
  if (diff.length === 0) console.log('  tidak ada selisih');
  else for (const line of diff) console.log(`  ${line}`);

  if (diff.length > 0) {
    console.log('\nSisa fixture yang tidak bisa dibersihkan (identitas baris):');
    const detail = readOnlySql(`
      SELECT 'organizations' AS tabel, id::text AS id, name AS label
        FROM public.organizations WHERE id = '${storeId}'
      UNION ALL SELECT 'organization_members', organization_id::text || ':' || user_id::text, role
        FROM public.organization_members WHERE organization_id = '${storeId}'
      UNION ALL SELECT 'stores', id::text, name FROM public.stores WHERE id = '${storeId}'
      UNION ALL SELECT 'profiles', id::text, email FROM public.profiles
        WHERE id IN ('${owner}','${cashier}') OR store_id = '${storeId}'
      UNION ALL SELECT 'auth.users', id::text, email FROM auth.users
        WHERE id IN ('${owner}','${cashier}')
      UNION ALL SELECT 'product_categories', id::text, name
        FROM public.product_categories WHERE organization_id = '${storeId}'
      UNION ALL SELECT 'products', id::text, name FROM public.products WHERE store_id = '${storeId}'
      UNION ALL SELECT 'cash_shifts', id::text, shift_number || ' (' || status || ')'
        FROM public.cash_shifts WHERE store_id = '${storeId}'
      UNION ALL SELECT 'transactions', id::text, invoice_number || ' (' || status || ')'
        FROM public.transactions WHERE store_id = '${storeId}'
      UNION ALL SELECT 'transaction_items', id::text, product_name
        FROM public.transaction_items ti
        WHERE ti.transaction_id IN (SELECT id FROM public.transactions WHERE store_id = '${storeId}')
      UNION ALL SELECT 'financial_ledger_entries', id::text, source_type || '/' || account || ' ' || cash_impact
        FROM public.financial_ledger_entries WHERE store_id = '${storeId}'
      UNION ALL SELECT 'rpc_idempotency', id::text, scope || ':' || idempotency_key
        FROM public.rpc_idempotency WHERE store_id = '${storeId}'
      UNION ALL SELECT 'store_activity_log', id::text, action
        FROM public.store_activity_log WHERE store_id = '${storeId}'
      UNION ALL SELECT 'store_members', store_id::text || ':' || user_id::text, role
        FROM public.store_members WHERE store_id = '${storeId}'
      ORDER BY 1, 2;
    `);
    const grouped = new Map();
    for (const row of detail) {
      if (!grouped.has(row.tabel)) grouped.set(row.tabel, []);
      grouped.get(row.tabel).push(`${row.id} (${row.label})`);
    }
    for (const [tabel, rows] of grouped) {
      console.log(`  ${tabel}: ${rows.length} baris -> ${rows.join(', ')}`);
    }
    if (detail.length === 0) console.log('  (tidak ada baris fixture tersisa untuk store uji)');
    if (cleanupNotes.length > 0) {
      console.log('  Alasan teknis:');
      for (const note of cleanupNotes) console.log(`    - ${note}`);
    }
  }

  const failed = results.filter((r) => !r.ok);
  console.log(`\n${results.length - failed.length}/${results.length} check lulus.`);
  console.log(`Run ID: ${runId}`);
  if (failed.length > 0) {
    for (const f of failed) console.log(`GAGAL: ${f.name}`);
    process.exitCode = 1;
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
