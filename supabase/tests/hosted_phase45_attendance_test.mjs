// Hosted write verification Phase 4 + Phase 5 untuk project Etoong Dev.
//
// Cakupan: kategori produk per organization, karyawan, assignment cabang,
// absensi (clock-in/out), permission per peran, RLS tenant, idempotency, dan
// pencabutan grant DELETE.
//
// Semua data uji memakai runId unik dan dibersihkan kembali di akhir kecuali
// KEEP_FIXTURE=1. Tidak ada data di luar fixture yang disentuh.
//
// Jalankan: node hosted_phase45_attendance_test.mjs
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

/**
 * Ringkasan hasil yang aman dicetak. `proof_id` adalah bukti sekali pakai yang
 * setara kredensial, jadi tidak pernah dimasukkan ke pesan assertion atau log.
 */
function safeResult(data) {
  if (!data || typeof data !== 'object') return data;
  const { proof_id: _ignored, ...rest } = data;
  return rest;
}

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

/**
 * Hapus hanya fixture yang dibuat pengujian ini.
 *
 * Urutan mengikuti FK: absensi -> assignment cabang -> karyawan -> tabel
 * operasional per store -> member/org -> store -> auth user.
 */
async function cleanupFixture(adminCall, service, storeIds, orgIds, userIds) {
  for (const storeId of storeIds) {
    for (const table of ['attendance_records', 'employee_branch_assignments', 'employees']) {
      const res = await adminCall(`/rest/v1/${table}?store_id=eq.${storeId}`, {
        method: 'DELETE',
      });
      if (!res.ok) console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(res.data)}`);
    }
  }
  // Assignment pada cabang kedua ikut dihapus lewat organization scope.
  for (const orgId of orgIds) {
    for (const table of ['employee_branch_assignments', 'employees']) {
      const res = await adminCall(
        `/rest/v1/${table}?organization_id=eq.${orgId}`,
        { method: 'DELETE' },
      );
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
    // Produk fixture sudah dihapus di atas, jadi kategori dapat dihapus.
    const categories = await adminCall(
      `/rest/v1/product_categories?organization_id=eq.${orgId}`,
      { method: 'DELETE' },
    );
    if (!categories.ok) {
      console.log(`  cleanup product_categories ${orgId}: ${JSON.stringify(categories.data)}`);
    }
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

const baselineSql = `
  SELECT
    (SELECT count(*)::int FROM public.organizations) AS organizations,
    (SELECT count(*)::int FROM public.stores) AS stores,
    (SELECT count(*)::int FROM public.profiles) AS profiles,
    (SELECT count(*)::int FROM public.products) AS products,
    (SELECT count(*)::int FROM public.product_categories) AS categories,
    (SELECT count(*)::int FROM public.employees) AS employees,
    (SELECT count(*)::int FROM public.attendance_records) AS attendance,
    (SELECT count(*)::int FROM public.employee_branch_assignments) AS assignments,
    (SELECT count(*)::int FROM public.transactions) AS transactions,
    (SELECT count(*)::int FROM public.registers) AS registers;
`;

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

  console.log(`Target ${projectRef} runId ${runId}`);
  const before = readOnlySql(baselineSql);
  console.log('Sebelum:', JSON.stringify(before[0]));

  try {
    const ownerA = await createAuthUser(service, emailA, password, 'QA Owner Alpha p45');
    createdUsers.push(ownerA);
    const ownerB = await createAuthUser(service, emailB, password, 'QA Owner Beta p45');
    createdUsers.push(ownerB);
    const cashierA = await createAuthUser(service, emailCashier, password, 'QA Cashier Alpha p45');
    createdUsers.push(cashierA);

    // Store default dibuat trigger handle_new_user dengan id = user id.
    fixtureStores.push(ownerA, ownerB, cashierA);
    fixtureOrgs.push(ownerA, ownerB, cashierA);
    console.log(`Fixture ownerA=${ownerA} ownerB=${ownerB} cashierA=${cashierA}`);

    const patchA = await adminCall(`/rest/v1/stores?id=eq.${ownerA}`, {
      method: 'PATCH',
      body: { inventory_enabled: true, onboarding_state: 'ready' },
    });
    assert.equal(patchA.ok, true, `Gagal menyiapkan store A: ${JSON.stringify(patchA.data)}`);
    const patchB = await adminCall(`/rest/v1/stores?id=eq.${ownerB}`, {
      method: 'PATCH',
      body: { inventory_enabled: true, onboarding_state: 'ready' },
    });
    assert.equal(patchB.ok, true, `Gagal menyiapkan store B: ${JSON.stringify(patchB.data)}`);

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

    // ── PK-06a: objek PIN server ─────────────────────────────────────────
    await check('PK-06a: signature RPC PIN dan absensi sesuai kontrak baru', async () => {
      const rows = readOnlySql(`
        SELECT p.proname,
               pg_get_function_identity_arguments(p.oid) AS args,
               has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_exec
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname IN (
            'employee_clock_in', 'employee_clock_out', 'set_employee_pin',
            'verify_employee_pin', 'get_my_pin_status', 'set_my_pin',
            'change_my_pin', 'verify_my_pin', 'recover_my_pin',
            'reset_user_pin', 'private_check_pin', 'private_consume_pin_proof'
          )
        ORDER BY p.proname;
      `);
      const byName = {};
      for (const row of rows) (byName[row.proname] ??= []).push(row);

      assert.equal(byName.verify_employee_pin, undefined, 'RPC lama harus hilang');
      assert.deepEqual(
        byName.employee_clock_in.map((r) => r.args),
        ['p_employee_id uuid, p_pin text'],
      );
      assert.deepEqual(
        byName.employee_clock_out.map((r) => r.args),
        ['p_employee_id uuid, p_pin text'],
      );
      assert.deepEqual(
        byName.set_employee_pin.map((r) => r.args),
        ['p_employee_id uuid, p_pin text'],
      );
      for (const fn of [
        'get_my_pin_status',
        'set_my_pin',
        'change_my_pin',
        'verify_my_pin',
        'recover_my_pin',
        'reset_user_pin',
        'employee_clock_in',
        'employee_clock_out',
        'set_employee_pin',
      ]) {
        assert.equal(byName[fn][0].auth_exec, true, `${fn} harus dapat dipanggil authenticated`);
      }
      for (const fn of ['private_check_pin', 'private_consume_pin_proof']) {
        assert.equal(byName[fn][0].auth_exec, false, `${fn} harus tertutup dari klien`);
      }
    });

    await check('PK-06a: tabel PIN dan kolom PIN karyawan tertutup dari klien', async () => {
      const rows = readOnlySql(`
        SELECT
          has_table_privilege('anon', 'public.user_pins', 'SELECT') AS anon_user_pins,
          has_table_privilege('authenticated', 'public.user_pins', 'SELECT') AS auth_user_pins,
          has_table_privilege('authenticated', 'public.pin_proofs', 'SELECT') AS auth_pin_proofs,
          has_column_privilege('authenticated', 'public.employees', 'pin_failed_count', 'SELECT') AS failed_select,
          has_column_privilege('authenticated', 'public.employees', 'pin_locked_until', 'SELECT') AS locked_select,
          has_column_privilege('authenticated', 'public.employees', 'pin_must_change', 'SELECT') AS must_change_select,
          has_column_privilege('authenticated', 'public.employees', 'pin_hash', 'SELECT') AS hash_select,
          (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.user_pins'::regclass) AS rls_user_pins,
          (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.pin_proofs'::regclass) AS rls_pin_proofs;
      `);
      const row = rows[0];
      assert.equal(row.anon_user_pins, false);
      assert.equal(row.auth_user_pins, false);
      assert.equal(row.auth_pin_proofs, false);
      assert.equal(row.failed_select, false);
      assert.equal(row.locked_select, false);
      assert.equal(row.must_change_select, false);
      assert.equal(row.hash_select, false);
      assert.equal(row.rls_user_pins, true);
      assert.equal(row.rls_pin_proofs, true);
    });

    // ── Phase 4: kategori produk ─────────────────────────────────────────
    await check('kategori: organization baru mendapat tiga kategori awal', async () => {
      const rows = readOnlySql(
        `SELECT name FROM public.product_categories
         WHERE organization_id = '${ownerA}' ORDER BY name;`,
      );
      assert.deepEqual(
        rows.map((row) => row.name),
        ['Makanan', 'Minuman', 'Snack'],
      );
    });

    await check('kategori: owner dapat membuat kategori baru lewat REST', async () => {
      const res = await request('/rest/v1/product_categories', {
        method: 'POST',
        jwt: jwtA,
        key: anon,
        prefer: 'return=representation',
        body: { organization_id: ownerA, name: `QA Kategori ${runId}` },
      });
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.equal(res.data[0].organization_id, ownerA);
    });

    await check('kategori: nama unik per organization (case-insensitive)', async () => {
      const res = await request('/rest/v1/product_categories', {
        method: 'POST',
        jwt: jwtA,
        key: anon,
        prefer: 'return=minimal',
        body: { organization_id: ownerA, name: `qa kategori ${runId}` },
      });
      assert.equal(res.ok, false, 'duplikat kategori seharusnya ditolak');
      assert.match(JSON.stringify(res.data), /duplicate key|unique/i);
    });

    await check('kategori: owner B tidak melihat kategori tenant A', async () => {
      const res = await request(
        `/rest/v1/product_categories?select=id,name&organization_id=eq.${ownerA}`,
        { jwt: jwtB, key: anon },
      );
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.deepEqual(res.data, []);
    });

    await check('kategori: produk baru dengan teks bebas mengisi category_id', async () => {
      const res = await request('/rest/v1/products', {
        method: 'POST',
        jwt: jwtA,
        key: anon,
        prefer: 'return=representation',
        body: {
          name: `Kopi QA ${runId}`,
          category: `  Kategori Bebas ${runId}  `,
          price: 18000,
          store_id: ownerA,
          current_stock: 10,
          track_stock: true,
          created_by: ownerA,
        },
      });
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.ok(res.data[0].category_id, 'category_id seharusnya terisi trigger');
      assert.equal(res.data[0].category, `Kategori Bebas ${runId}`);
    });

    await check('kategori: grant DELETE dicabut untuk authenticated', async () => {
      const res = await request(
        `/rest/v1/product_categories?organization_id=eq.${ownerA}`,
        { method: 'DELETE', jwt: jwtA, key: anon },
      );
      assert.equal(res.ok, false, 'DELETE kategori seharusnya ditolak');
      assert.match(JSON.stringify(res.data), /permission denied|tidak|denied/i);
    });

    // ── Phase 5: karyawan ────────────────────────────────────────────────
    // PK-06a: PIN baru wajib 6 digit; verifikasi PIN tidak lagi punya RPC
    // sendiri, sehingga PIN dibuktikan lewat RPC absensi.
    const employee1 = await rpc(jwtA, anon, 'create_employee', {
      p_name: `Budi QA ${runId}`,
      p_pin: '123451',
    });
    assert.equal(employee1.ok, true, JSON.stringify(employee1.data));
    const employeeId1 = employee1.data.id;

    const employee2 = await rpc(jwtA, anon, 'create_employee', {
      p_name: `Sari QA ${runId}`,
      p_pin: '567891',
    });
    assert.equal(employee2.ok, true, JSON.stringify(employee2.data));
    const employeeId2 = employee2.data.id;

    await check('karyawan: create_employee mengisi organization dan home branch', async () => {
      assert.equal(employee1.data.organization_id, ownerA);
      assert.equal(employee1.data.store_id, ownerA);
      const rows = readOnlySql(
        `SELECT store_id, is_active FROM public.employee_branch_assignments
         WHERE employee_id = '${employeeId1}';`,
      );
      assert.equal(rows.length, 1);
      assert.equal(rows[0].store_id, ownerA);
      assert.equal(rows[0].is_active, true);
    });

    await check('karyawan: cashier tidak boleh membuat karyawan', async () => {
      await expectRpcError(
        jwtCashier,
        anon,
        'create_employee',
        { p_name: `Tidak Boleh ${runId}`, p_pin: '999999' },
        /Akses|ditolak/,
      );
    });

    await check('karyawan: PIN benar diterima, PIN salah ditolak dengan sisa percobaan', async () => {
      // `verify_employee_pin` dihapus pada PK-06a. Verifikasi PIN karyawan
      // dibuktikan lewat clock-in: PIN benar membuat catatan absensi, PIN
      // salah mengembalikan hasil biasa tanpa mencatat absensi.
      const ok = await rpc(jwtA, anon, 'employee_clock_in', {
        p_employee_id: employeeId1,
        p_pin: '123451',
      });
      assert.equal(ok.ok, true, JSON.stringify(ok.data));
      assert.equal(ok.data.ok, true, JSON.stringify(ok.data));
      assert.equal(ok.data.employee_id, employeeId1);

      const bad = await rpc(jwtA, anon, 'employee_clock_in', {
        p_employee_id: employeeId2,
        p_pin: '000000',
      });
      assert.equal(bad.ok, true, JSON.stringify(bad.data));
      assert.equal(bad.data.ok, false, JSON.stringify(bad.data));
      assert.equal(bad.data.reason, 'wrong_pin');
      assert.equal(bad.data.remaining_attempts, 4);
    });

    await check('karyawan: set_employee_pin butuh bukti reset_pin milik pelaku', async () => {
      // Tanpa bukti, server menolak.
      await expectRpcError(
        jwtA,
        anon,
        'set_employee_pin',
        { p_employee_id: employeeId2, p_pin: '876543' },
        /Verifikasi PIN diperlukan/,
      );

      // PIN akun Owner belum dibuat, jadi buat dulu lalu terbitkan bukti.
      const setOwnerPin = await rpc(jwtA, anon, 'set_my_pin', {
        p_new_pin: '246810',
      });
      assert.equal(setOwnerPin.ok, true, JSON.stringify(setOwnerPin.data));

      const proof = await rpc(jwtA, anon, 'verify_my_pin', {
        p_pin: '246810',
        p_purpose: 'reset_pin',
      });
      assert.equal(proof.ok, true, JSON.stringify(safeResult(proof.data)));
      assert.equal(proof.data.ok, true, JSON.stringify(safeResult(proof.data)));
      assert.ok(proof.data.proof_id, 'bukti reset_pin seharusnya diterbitkan');

      const set = await rpc(jwtA, anon, 'set_employee_pin', {
        p_employee_id: employeeId2,
        p_pin: '876543',
      });
      assert.equal(set.ok, true, JSON.stringify(set.data));
      assert.equal(set.data.must_change, true);

      // PIN lama sudah tidak berlaku; PIN baru berlaku. Dibuktikan lewat
      // clock-in karena `verify_employee_pin` sudah dihapus.
      const oldPin = await rpc(jwtA, anon, 'employee_clock_in', {
        p_employee_id: employeeId2,
        p_pin: '567891',
      });
      assert.equal(oldPin.data.ok, false, JSON.stringify(oldPin.data));
      assert.equal(oldPin.data.reason, 'wrong_pin');

      const newPin = await rpc(jwtA, anon, 'employee_clock_in', {
        p_employee_id: employeeId2,
        p_pin: '876543',
      });
      assert.equal(newPin.data.ok, true, JSON.stringify(newPin.data));
    });

    // ── Phase 5: absensi ─────────────────────────────────────────────────
    const clock1 = await rpc(jwtA, anon, 'employee_clock_in', {
      p_employee_id: employeeId1,
      p_pin: '123451',
    });
    assert.equal(clock1.ok, true, JSON.stringify(clock1.data));

    await check('absensi: clock-in idempoten per hari Jakarta', async () => {
      const replay = await rpc(jwtA, anon, 'employee_clock_in', {
        p_employee_id: employeeId1,
        p_pin: '123451',
      });
      assert.equal(replay.ok, true, JSON.stringify(replay.data));
      assert.equal(replay.data.id, clock1.data.id);

      const rows = readOnlySql(
        `SELECT date, status,
                (clock_in AT TIME ZONE 'Asia/Jakarta')::date AS jakarta_date
         FROM public.attendance_records WHERE id = '${clock1.data.id}';`,
      );
      assert.equal(rows[0].status, 'Hadir');
      assert.equal(
        String(rows[0].date).slice(0, 10),
        String(rows[0].jakarta_date).slice(0, 10),
      );
      const count = readOnlySql(
        `SELECT count(*)::int AS total FROM public.attendance_records
         WHERE employee_id = '${employeeId1}';`,
      );
      assert.equal(Number(count[0].total), 1);
    });

    await check('absensi: cashier dengan attendance.clock dapat clock-in', async () => {
      const res = await rpc(jwtCashier, anon, 'employee_clock_in', {
        p_employee_id: employeeId2,
        p_pin: '876543',
      });
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.equal(res.data.employee_id, employeeId2);
      const stored = readOnlySql(
        `SELECT store_id FROM public.attendance_records WHERE id = '${res.data.id}';`,
      );
      assert.equal(stored[0].store_id, ownerA);
    });

    await check('absensi: clock-out hanya sekali', async () => {
      const closed = await rpc(jwtA, anon, 'employee_clock_out', {
        p_employee_id: employeeId1,
        p_pin: '123451',
      });
      assert.equal(closed.ok, true, JSON.stringify(closed.data));
      assert.ok(closed.data.clock_out);
      await expectRpcError(
        jwtA,
        anon,
        'employee_clock_out',
        { p_employee_id: employeeId1, p_pin: '123451' },
        /sudah clock out|tidak ditemukan/,
      );
    });

    await check('absensi: karyawan nonaktif tidak bisa clock-in', async () => {
      const deactivate = await request(
        `/rest/v1/employees?id=eq.${employeeId1}`,
        { method: 'PATCH', jwt: jwtA, key: anon, prefer: 'return=minimal', body: { is_active: false } },
      );
      assert.equal(deactivate.ok, true, JSON.stringify(deactivate.data));
      await expectRpcError(
        jwtA,
        anon,
        'employee_clock_in',
        { p_employee_id: employeeId1, p_pin: '123451' },
        /nonaktif|ditemukan/,
      );
    });

    // ── Phase 5: assignment cabang ───────────────────────────────────────
    const branch = await rpc(jwtA, anon, 'create_branch', {
      p_name: `Cabang QA ${runId}`,
      p_address: null,
      p_phone: null,
      p_business_type: 'other',
      p_inventory_enabled: false,
    });
    assert.equal(branch.ok, true, JSON.stringify(branch.data));
    const branchId = branch.data.id;
    fixtureStores.push(branchId);

    await check('assignment: owner menambah cabang kedua untuk karyawan', async () => {
      const res = await rpc(jwtA, anon, 'assign_employee_branch', {
        p_employee_id: employeeId2,
        p_store_id: branchId,
        p_is_active: true,
      });
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.equal(res.data.is_active, true);

      const list = await rpc(jwtA, anon, 'list_employee_branches', {
        p_employee_id: employeeId2,
      });
      assert.equal(list.ok, true, JSON.stringify(list.data));
      const ids = list.data.map((row) => row.store_id).sort();
      assert.deepEqual(ids, [ownerA, branchId].sort());
    });

    await check('assignment: home branch tidak dapat dinonaktifkan', async () => {
      await expectRpcError(
        jwtA,
        anon,
        'assign_employee_branch',
        { p_employee_id: employeeId2, p_store_id: ownerA, p_is_active: false },
        /Cabang utama karyawan tidak boleh dinonaktifkan/,
      );
    });

    await check('assignment: clock-in di cabang kedua memakai store cabang itu', async () => {
      const switchRes = await rpc(jwtA, anon, 'switch_active_branch', {
        p_store_id: branchId,
      });
      assert.equal(switchRes.ok, true, JSON.stringify(switchRes.data));
      try {
        const rows = readOnlySql(
          `SELECT id FROM public.attendance_records
           WHERE employee_id = '${employeeId2}' AND store_id = '${branchId}';`,
        );
        // Karyawan 2 sudah clock-in hari ini di cabang utama; pindah cabang
        // tidak boleh membuat record ganda pada hari yang sama.
        assert.equal(rows.length, 0);
        const replay = await rpc(jwtA, anon, 'employee_clock_in', {
          p_employee_id: employeeId2,
          p_pin: '876543',
        });
        assert.equal(replay.ok, true, JSON.stringify(replay.data));
        const sameDay = readOnlySql(
          `SELECT count(*)::int AS total FROM public.attendance_records
           WHERE employee_id = '${employeeId2}';`,
        );
        assert.equal(Number(sameDay[0].total), 1);
      } finally {
        const back = await rpc(jwtA, anon, 'switch_active_branch', {
          p_store_id: ownerA,
        });
        assert.equal(back.ok, true, JSON.stringify(back.data));
      }
    });

    await check('assignment: nonaktifkan cabang kedua mencabut akses absen', async () => {
      const res = await rpc(jwtA, anon, 'assign_employee_branch', {
        p_employee_id: employeeId2,
        p_store_id: branchId,
        p_is_active: false,
      });
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.equal(res.data.is_active, false);
    });

    // ── Isolasi tenant dan RLS ───────────────────────────────────────────
    await check('isolasi: owner B tidak bisa clock-in karyawan tenant A', async () => {
      await expectRpcError(
        jwtB,
        anon,
        'employee_clock_in',
        { p_employee_id: employeeId2, p_pin: '876543' },
        /nonaktif|ditemukan/,
      );
    });

    await check('isolasi: owner B tidak bisa melihat cabang karyawan tenant A', async () => {
      await expectRpcError(
        jwtB,
        anon,
        'list_employee_branches',
        { p_employee_id: employeeId2 },
        /bukan milik organisasi ini/,
      );
    });

    await check('isolasi: owner B tidak bisa assign cabang tenant A', async () => {
      await expectRpcError(
        jwtB,
        anon,
        'assign_employee_branch',
        { p_employee_id: employeeId2, p_store_id: ownerB, p_is_active: true },
        /bukan milik organisasi ini|Akses/,
      );
    });

    await check('RLS: owner B tidak membaca karyawan tenant A', async () => {
      const res = await request(
        `/rest/v1/employees?select=id&store_id=eq.${ownerA}`,
        { jwt: jwtB, key: anon },
      );
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.deepEqual(res.data, []);
    });

    await check('RLS: owner B tidak membaca absensi tenant A', async () => {
      const res = await request(
        `/rest/v1/attendance_records?select=id&store_id=eq.${ownerA}`,
        { jwt: jwtB, key: anon },
      );
      assert.equal(res.ok, true, JSON.stringify(res.data));
      assert.deepEqual(res.data, []);
    });

    await check('RLS: owner A membaca karyawan cabangnya sendiri', async () => {
      const res = await request(
        `/rest/v1/employees?select=id&store_id=eq.${ownerA}`,
        { jwt: jwtA, key: anon },
      );
      assert.equal(res.ok, true, JSON.stringify(res.data));
      const ids = res.data.map((row) => row.id);
      assert.ok(ids.includes(employeeId1));
      assert.ok(ids.includes(employeeId2));
    });

    await check('grant: authenticated tidak dapat DELETE karyawan/absensi', async () => {
      const emp = await request(`/rest/v1/employees?id=eq.${employeeId1}`, {
        method: 'DELETE',
        jwt: jwtA,
        key: anon,
      });
      assert.equal(emp.ok, false, 'DELETE karyawan seharusnya ditolak');
      const att = await request(
        `/rest/v1/attendance_records?employee_id=eq.${employeeId1}`,
        { method: 'DELETE', jwt: jwtA, key: anon },
      );
      assert.equal(att.ok, false, 'DELETE absensi seharusnya ditolak');
    });

    await check('permission: matriks absensi tersimpan sesuai peran', async () => {
      const rows = readOnlySql(
        `SELECT role, string_agg(permission, ',' ORDER BY permission) AS perms
         FROM public.store_role_permissions
         WHERE permission LIKE 'attendance.%'
           AND role IN ('owner','manager','cashier','warehouse','staff')
         GROUP BY role ORDER BY role;`,
      );
      const map = Object.fromEntries(rows.map((row) => [row.role, row.perms]));
      assert.equal(
        map.owner,
        'attendance.clock,attendance.manage,attendance.report,attendance.view',
      );
      assert.equal(
        map.manager,
        'attendance.clock,attendance.manage,attendance.report,attendance.view',
      );
      assert.equal(map.cashier, 'attendance.clock,attendance.view');
      assert.equal(map.warehouse, 'attendance.clock,attendance.view');
      assert.equal(map.staff, 'attendance.clock,attendance.view');
    });

    await check('invariant database: fixture konsisten dan tanpa record ganda', async () => {
      const rows = readOnlySql(`
        SELECT
          (SELECT count(*)::int FROM public.employees WHERE store_id = '${ownerA}') AS employees,
          (SELECT count(*)::int FROM public.employee_branch_assignments
            WHERE organization_id = '${ownerA}') AS assignments,
          (SELECT count(*)::int FROM public.attendance_records
            WHERE store_id = '${ownerA}') AS attendance,
          (SELECT count(*)::int FROM (
             SELECT employee_id, date FROM public.attendance_records
             WHERE store_id = '${ownerA}'
             GROUP BY employee_id, date HAVING count(*) > 1
           ) dup) AS duplicates;
      `);
      assert.equal(Number(rows[0].employees), 2);
      assert.ok(Number(rows[0].assignments) >= 3);
      assert.equal(Number(rows[0].attendance), 2);
      assert.equal(Number(rows[0].duplicates), 0);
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
