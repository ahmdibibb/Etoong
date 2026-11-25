// Smoke tulis hosted PK-06b pada Etoong Dev (Edge Functions & RPC Karyawan).
//
// JANGAN DIJALANKAN tanpa approval tertulis dari PO:
//   APPROVE_SMOKE_TULIS=1 node hosted_pk06b_smoke_test.mjs
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keepFixture = process.env.KEEP_FIXTURE === '1';

if (process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error('DITOLAK: set APPROVE_SMOKE_TULIS=1 setelah approval tertulis PO.');
  process.exit(2);
}

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const match = stdout.match(/\[[\s\S]*\]/);
  if (!match) throw new Error('Gagal membaca api-keys JSON');
  const keys = JSON.parse(match[0]);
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

const invokeFn = (jwt, anon, name, body) =>
  request(`/functions/v1/${name}`, { method: 'POST', jwt, key: anon, body });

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

async function getInternalSession(email, service, anon) {
  const resLink = await request('/auth/v1/admin/generate_link', {
    method: 'POST',
    key: service,
    jwt: service,
    body: { type: 'magiclink', email },
  });
  assert.equal(resLink.ok, true, `Gagal generate link ${email}: ${JSON.stringify(resLink.data)}`);
  const otp = resLink.data.email_otp;
  assert.ok(otp, `email_otp kosong untuk ${email}`);

  const resVerify = await request('/auth/v1/verify', {
    method: 'POST',
    key: anon,
    body: { type: 'email', email, token: otp },
  });
  assert.equal(resVerify.ok, true, `Gagal verify OTP ${email}: ${JSON.stringify(resVerify.data)}`);
  return {
    accessToken: resVerify.data.access_token,
    refreshToken: resVerify.data.refresh_token,
  };
}

const results = [];

/** Skenario dilewati: batas kirim surel Auth tercapai, bukan kegagalan uji. */
class SkipScenario extends Error {}

async function check(name, fn) {
  try {
    await fn();
    results.push({ name, ok: true });
    console.log(`PASS  ${name}`);
  } catch (error) {
    if (error instanceof SkipScenario) {
      results.push({ name, skipped: true, reason: error.message });
      console.log(`SKIP  ${name} (dilewati: ${error.message})`);
      return;
    }
    results.push({ name, ok: false, error });
    console.log(`FAIL  ${name}`);
    console.log(String(error?.stack ?? error));
  }
}

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });

  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  // PIN fixture harus kuat sejak phase2_20 (aturan PIN lemah H1).
  const pinOwner = '580274';

  const emailOwner = `qa_pk06b_owner_${runId}@etoong.test`;

  const createdAuthUserIds = [];
  const fixtureStores = [];
  const fixtureOrgs = [];
  const fixtureEmployees = [];

  console.log(`Target ${projectRef} runId ${runId}`);

  try {
    // 1. Siapkan satu toko utama dan satu owner per run
    const ownerId = await createAuthUser(service, emailOwner, password, 'Owner QA PK06b');
    createdAuthUserIds.push(ownerId);
    fixtureStores.push(ownerId);
    fixtureOrgs.push(ownerId);

    // Setup toko owner
    const patchStore = await adminCall(`/rest/v1/stores?id=eq.${ownerId}`, {
      method: 'PATCH',
      body: { onboarding_state: 'ready', inventory_enabled: true },
    });
    assert.equal(patchStore.ok, true);

    const jwtOwner = await signIn(emailOwner, password, anon);

    // Set PIN owner
    const setPinOwner = await rpc(jwtOwner, anon, 'set_my_pin', { p_new_pin: pinOwner });
    assert.equal(setPinOwner.ok, true, `Gagal set PIN owner: ${JSON.stringify(setPinOwner.data)}`);

    // Buat cabang kedua di organisasi yang sama
    const branchRes = await rpc(jwtOwner, anon, 'create_branch', {
      p_name: `Cabang Dua ${runId}`,
      p_address: 'Jalan Cabang Dua',
    });
    assert.equal(branchRes.ok, true, `Gagal membuat cabang: ${JSON.stringify(branchRes.data)}`);
    const branchTwoId = branchRes.data.id;
    fixtureStores.push(branchTwoId);

    // ── Test 1: Edge Function OPTIONS & 401 unauthenticated ───────────────
    await check('Edge Function: OPTIONS 200 dan tanpa auth 401', async () => {
      const opt = await request('/functions/v1/create-employee', { method: 'OPTIONS' });
      assert.equal(opt.status, 200);

      const unauth = await invokeFn(null, anon, 'create-employee', {});
      assert.equal(unauth.status, 401);
    });

    // ── Test 2: Preflight check_employee_creation & role limits ───────────
    let preflightCashierEmpId = crypto.randomUUID();
    let preflightManagerEmpId = crypto.randomUUID();
    await check('create-employee preflight: otorisasi aktor dan batas peran D-08', async () => {
      // Owner buat kasir dulu untuk dapatkan sesi tanpa staff.manage
      const proof1 = await rpc(jwtOwner, anon, 'verify_my_pin', {
        p_pin: pinOwner,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof1.ok, true);

      const createCashier = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: preflightCashierEmpId,
        full_name: 'Cashier Preflight',
        role: 'cashier',
        initial_pin: '530918',
        branch_ids: [ownerId],
      });
      assert.equal(createCashier.status, 200);
      fixtureEmployees.push(preflightCashierEmpId);

      const cashierEmail = `emp-${preflightCashierEmpId}@etoong.internal`;
      const cashierSession = await getInternalSession(cashierEmail, service, anon);

      // (a) Kasir panggil create-employee: ditolak 403 (tanpa staff.manage)
      const resCashierCall = await invokeFn(cashierSession.accessToken, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: crypto.randomUUID(),
        full_name: 'Staf Ilegal',
        role: 'staff',
        initial_pin: '647291',
      });
      assert.equal(resCashierCall.status, 403);

      // (b) Owner buat manager
      const proof2 = await rpc(jwtOwner, anon, 'verify_my_pin', {
        p_pin: pinOwner,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof2.ok, true);

      const createMgr = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: preflightManagerEmpId,
        full_name: 'Manager Preflight',
        role: 'manager',
        initial_pin: '530918',
        branch_ids: [ownerId],
      });
      assert.equal(createMgr.status, 200);
      fixtureEmployees.push(preflightManagerEmpId);

      const mgrEmail = `emp-${preflightManagerEmpId}@etoong.internal`;
      const mgrSession = await getInternalSession(mgrEmail, service, anon);

      // (c) Manager panggil create-employee dengan target Manager: ditolak 403 (D-08)
      const resMgrCall = await invokeFn(mgrSession.accessToken, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: crypto.randomUUID(),
        full_name: 'Manager Baru',
        role: 'manager',
        initial_pin: '647291',
      });
      assert.equal(resMgrCall.status, 403);
    });

    // ── Test 3: createUser tidak mengirim surel (1.b) ─────────────────────
    await check('createUser tidak mengirim surel: confirmation_sent_at NULL & email_confirmed_at terisi', async () => {
      const rows = readOnlySql(`
        SELECT confirmation_sent_at, email_confirmed_at, email
        FROM auth.users
        WHERE email = 'emp-${preflightCashierEmpId}@etoong.internal';
      `);
      assert.equal(rows.length, 1);
      assert.equal(rows[0].confirmation_sent_at, null, 'confirmation_sent_at wajib NULL');
      assert.ok(rows[0].email_confirmed_at, 'email_confirmed_at wajib terisi');

      // Periksa auth.audit_log_entries jika ada
      const auditRows = readOnlySql(`
        SELECT count(*)::int AS count
        FROM auth.audit_log_entries
        WHERE payload->>'email' = 'emp-${preflightCashierEmpId}@etoong.internal';
      `);
      console.log(`    audit_log_entries count: ${auditRows[0]?.count ?? 0}`);
    });

    // ── Test 4: profiles.email tidak bisa diubah klien (1.d) ──────────────
    await check('profiles.email tidak bisa diubah klien (UPDATE: 42501) dan full_name bisa', async () => {
      // Authenticated UPDATE email ditolak 403 / 42501
      const patchEmail = await request(`/rest/v1/profiles?id=eq.${ownerId}`, {
        method: 'PATCH',
        jwt: jwtOwner,
        key: anon,
        body: { email: 'hacked_email@etoong.test' },
      });
      assert.equal(patchEmail.status, 403);
      assert.equal(patchEmail.data?.code, '42501');

      // Authenticated UPDATE full_name berhasil 200/204
      const patchName = await request(`/rest/v1/profiles?id=eq.${ownerId}`, {
        method: 'PATCH',
        jwt: jwtOwner,
        key: anon,
        prefer: 'return=representation',
        body: { full_name: 'Owner QA PK06b Renamed' },
      });
      assert.equal(patchName.status, 200);
      assert.equal(patchName.data[0]?.full_name, 'Owner QA PK06b Renamed');
    });

    // ── Test 5: Pendaftaran publik (1.e) ──────────────────────────────────
    await check('Pendaftaran publik: signUp dengan etoong_internal=true tetap bootstrap toko', async () => {
      const spoofEmail = `qa_pk06b_spoof_${runId}@etoong.test`;
      const normalEmail = `qa_pk06b_norm_${runId}@etoong.test`;

      let spoofId = null;
      let normId = null;

      // Inti uji dipertahankan: endpoint publik /auth/v1/signup, email biasa
      // (@etoong.test), dan data.etoong_internal='true' pada spoof. Fallback
      // admin.createUser dihapus karena mengabaikan jalur signup publik.
      // Bila Auth menolak karena kuota kirim surel, scenario dilewati penuh
      // agar run berulang tidak mengirim surel nyata.
      const emailLimit = (res) => res.status === 429 &&
        /email|rate/i.test(`${JSON.stringify(res.data)} ${res.retryAfter ?? ''}`);

      const spoofRes = await request('/auth/v1/signup', {
        method: 'POST',
        key: anon,
        body: {
          email: spoofEmail,
          password,
          data: { etoong_internal: 'true' },
        },
      });
      if (emailLimit(spoofRes)) {
        throw new SkipScenario('Auth 429 batas kirim surel pada signup spoof');
      }
      assert.equal(spoofRes.ok, true, `signup spoof gagal: status=${spoofRes.status} body=${JSON.stringify(spoofRes.data)}`);
      spoofId = spoofRes.data.user?.id ?? spoofRes.data.id;
      createdAuthUserIds.push(spoofId);
      fixtureStores.push(spoofId);
      fixtureOrgs.push(spoofId);

      const normRes = await request('/auth/v1/signup', {
        method: 'POST',
        key: anon,
        body: { email: normalEmail, password },
      });
      if (emailLimit(normRes)) {
        throw new SkipScenario('Auth 429 batas kirim surel pada signup normal');
      }
      assert.equal(normRes.ok, true, `signup normal gagal: status=${normRes.status}`);
      normId = normRes.data.user?.id ?? normRes.data.id;
      createdAuthUserIds.push(normId);
      fixtureStores.push(normId);
      fixtureOrgs.push(normId);

      // Verifikasi kedua user memiliki baris toko di public.stores (AND logic mencegah spoofing)
      const stores = readOnlySql(`
        SELECT id FROM public.stores WHERE id IN ('${spoofId}', '${normId}');
      `);
      assert.equal(stores.length, 2, 'Keduanya wajib membuat toko bootstrap');
    });

    // ── Test 6: Replay idempoten create-employee ──────────────────────────
    await check('create-employee: replay idempoten berhasil tanpa duplikasi', async () => {
      const res = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: preflightCashierEmpId,
        full_name: 'Cashier Preflight',
        role: 'cashier',
        initial_pin: '530918',
        branch_ids: [ownerId],
      });
      assert.equal(res.status, 200);
      assert.equal(res.data.employee?.already_exists, true);
    });

    // ── Test 7: DB check karyawan internal ────────────────────────────────
    await check('DB check: karyawan internal must_change dan metadata aman', async () => {
      const rows = readOnlySql(`
        SELECT e.id, e.name, e.is_active, e.pin_must_change,
               up.must_change AS pin_must_change_up,
               up.is_default AS pin_is_default_up,
               u.email, u.raw_app_meta_data->>'etoong_internal' AS is_internal
        FROM public.employees e
        JOIN auth.users u ON u.id = e.user_id
        JOIN public.user_pins up ON up.user_id = e.user_id
        WHERE e.id = '${preflightCashierEmpId}';
      `);
      assert.equal(rows.length, 1);
      assert.equal(rows[0].is_active, true);
      // PIN awal yang diketik tidak wajib diganti sejak H1 (K1, phase2_20).
      assert.equal(rows[0].pin_must_change, false);
      assert.equal(rows[0].pin_must_change_up, false);
      assert.equal(rows[0].pin_is_default_up, false);
      assert.equal(rows[0].is_internal, 'true');
    });

    // ── Test 8: Absen karyawan tertaut (1.c) ──────────────────────────────
    const attEmpId = crypto.randomUUID();
    let attInternalUid = null;
    await check('Absen karyawan: clock in/out, salah PIN 5x kunci 15 mnt, must_change tidak blokir', async () => {
      const proof = await rpc(jwtOwner, anon, 'verify_my_pin', {
        p_pin: pinOwner,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof.ok, true);

      const createAtt = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: attEmpId,
        full_name: 'Staf Absensi QA',
        role: 'staff',
        initial_pin: '205817',
        branch_ids: [ownerId],
      });
      assert.equal(createAtt.status, 200);
      fixtureEmployees.push(attEmpId);

      const attRows = readOnlySql(`SELECT user_id FROM public.employees WHERE id = '${attEmpId}';`);
      attInternalUid = attRows[0].user_id;

      // Salah PIN 5 kali
      for (let i = 1; i <= 4; i++) {
        const wrong = await rpc(jwtOwner, anon, 'employee_clock_in', {
          p_employee_id: attEmpId,
          p_pin: '901247',
        });
        assert.equal(wrong.data.ok, false);
        assert.equal(wrong.data.reason, 'wrong_pin');
        assert.equal(wrong.data.remaining_attempts, 5 - i);
      }
      const wrong5 = await rpc(jwtOwner, anon, 'employee_clock_in', {
        p_employee_id: attEmpId,
        p_pin: '901247',
      });
      assert.equal(wrong5.data.ok, false);
      assert.equal(wrong5.data.reason, 'wrong_pin');
      assert.equal(wrong5.data.remaining_attempts, 0);
      assert.ok(wrong5.data.locked_until, 'locked_until wajib terisi');

      // PIN benar saat terkunci: ditolak
      const lockedCorrect = await rpc(jwtOwner, anon, 'employee_clock_in', {
        p_employee_id: attEmpId,
        p_pin: '205817',
      });
      assert.equal(lockedCorrect.data.ok, false);
      assert.equal(lockedCorrect.data.reason, 'locked');

      // Buka kunci via REST service_role
      const resetLock = await adminCall(`/rest/v1/user_pins?user_id=eq.${attInternalUid}`, {
        method: 'PATCH',
        body: { locked_until: null, failed_count: 0 },
      });
      assert.equal(resetLock.ok, true);

      // Absen masuk dengan PIN benar: sukses dan respons memuat must_change_pin: false
      const inRes = await rpc(jwtOwner, anon, 'employee_clock_in', {
        p_employee_id: attEmpId,
        p_pin: '205817',
      });
      assert.equal(inRes.ok, true);
      assert.equal(inRes.data.ok, true);
      // PIN awal yang diketik tidak wajib diganti sejak H1 (K1, phase2_20).
      assert.equal(inRes.data.must_change_pin, false);

      // Absen keluar dengan PIN benar: sukses dan respons memuat must_change_pin: false
      const outRes = await rpc(jwtOwner, anon, 'employee_clock_out', {
        p_employee_id: attEmpId,
        p_pin: '205817',
      });
      assert.equal(outRes.ok, true);
      assert.equal(outRes.data.ok, true);
      assert.equal(outRes.data.must_change_pin, false);
    });

    // ── Test 9: update_employee_access aturan satu cabang Kasir & izin cabut
    await check('update_employee_access: aturan satu cabang Kasir & izin pencabutan', async () => {
      // (a) Kasir memiliki dua cabang ditolak 23514
      const resKasirDua = await rpc(jwtOwner, anon, 'update_employee_access', {
        p_employee_id: preflightCashierEmpId,
        p_store_id: ownerId,
        p_role: 'cashier',
        p_branch_ids: [ownerId, branchTwoId],
      });
      assert.equal(resKasirDua.ok, false);
      assert.equal(resKasirDua.data?.code, '23514');

      // (b) Owner assign gudang ke dua cabang berhasil
      const assignWh = await rpc(jwtOwner, anon, 'update_employee_access', {
        p_employee_id: preflightCashierEmpId,
        p_store_id: ownerId,
        p_role: 'warehouse',
        p_branch_ids: [ownerId, branchTwoId],
      });
      assert.equal(assignWh.ok, true);

      // (c) Manager (hanya punya izin di ownerId) coba cabut branchTwoId: ditolak 42501
      const mgrSession = await getInternalSession(`emp-${preflightManagerEmpId}@etoong.internal`, service, anon);
      const resMgrCabut = await rpc(mgrSession.accessToken, anon, 'update_employee_access', {
        p_employee_id: preflightCashierEmpId,
        p_store_id: ownerId,
        p_role: 'warehouse',
        p_branch_ids: [ownerId],
      });
      assert.equal(resMgrCabut.ok, false);
      assert.equal(resMgrCabut.data?.code, '42501');

      // (d) Targeted employee dengan email non-internal ditolak 42501
      const insertLegacy = await adminCall('/rest/v1/employees', {
        method: 'POST',
        prefer: 'return=representation',
        body: {
          name: 'Legacy Mock',
          store_id: ownerId,
          organization_id: ownerId,
          user_id: ownerId,
          is_active: true,
        },
      });
      assert.equal(insertLegacy.ok, true);
      const legacyId = insertLegacy.data[0].id;

      const resLegacy = await rpc(jwtOwner, anon, 'update_employee_access', {
        p_employee_id: legacyId,
        p_store_id: ownerId,
        p_role: 'staff',
      });
      assert.equal(resLegacy.ok, false);
      assert.equal(resLegacy.data?.code, '42501');

      await adminCall(`/rest/v1/employees?id=eq.${legacyId}`, { method: 'DELETE' });
    });

    // ── Test 10: Akun Auth yatim (1.f) ────────────────────────────────────
    const orphanEmpId = crypto.randomUUID();
    let orphanAuthUid = null;
    await check('Akun Auth yatim: dipakai ulang dan tidak membuat akun kedua', async () => {
      const orphanEmail = `emp-${orphanEmpId}@etoong.internal`;
      const createOrphanAuth = await adminCall('/auth/v1/admin/users', {
        method: 'POST',
        body: {
          email: orphanEmail,
          password: 'Password123!',
          email_confirm: true,
          app_metadata: { etoong_internal: true },
          user_metadata: { etoong_internal: 'true', full_name: 'Orphan Emp' },
        },
      });
      assert.equal(createOrphanAuth.ok, true);
      orphanAuthUid = createOrphanAuth.data.id ?? createOrphanAuth.data.user?.id;

      // Verifikasi bukti PIN owner
      const proof = await rpc(jwtOwner, anon, 'verify_my_pin', {
        p_pin: pinOwner,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof.ok, true);

      // Panggil create-employee dengan employee_id yang sama
      const res = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: orphanEmpId,
        full_name: 'Orphan Reused',
        role: 'staff',
        initial_pin: '391562',
        branch_ids: [ownerId],
      });
      assert.equal(res.status, 200);
      fixtureEmployees.push(orphanEmpId);

      // Verifikasi user_id yang tertaut adalah akun yatim yang ada, tidak membuat akun kedua
      const rows = readOnlySql(`SELECT user_id FROM public.employees WHERE id = '${orphanEmpId}';`);
      assert.equal(rows[0].user_id, orphanAuthUid);

      const countUsers = readOnlySql(`
        SELECT count(*)::int AS count FROM auth.users WHERE email = '${orphanEmail}';
      `);
      assert.equal(countUsers[0].count, 1);
    });

    // ── Test 11: Kompensasi create-employee (1.g) ─────────────────────────
    await check('Kompensasi: gagal tanpa bukti PIN menghapus user baru, menjaga akun yatim', async () => {
      // (a) Akun baru tanpa bukti PIN: auth user terhapus
      const freshEmpId = crypto.randomUUID();
      const freshEmail = `emp-${freshEmpId}@etoong.internal`;

      // JANGAN panggil verify_my_pin (bukti reset_pin tidak ada)
      const resFail = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: freshEmpId,
        full_name: 'Fresh Failed Comp',
        role: 'staff',
        initial_pin: '418073',
      });
      assert.equal(resFail.status, 403);

      const checkFreshAuth = readOnlySql(`
        SELECT count(*)::int AS count FROM auth.users WHERE email = '${freshEmail}';
      `);
      assert.equal(checkFreshAuth[0].count, 0, 'Auth user baru wajib terhapus via kompensasi');

      // (b) Akun yatim pra-ada tanpa bukti PIN: akun yatim TIDAK dihapus
      const orphanEmp2Id = crypto.randomUUID();
      const orphanEmail2 = `emp-${orphanEmp2Id}@etoong.internal`;
      const createOrphan2 = await adminCall('/auth/v1/admin/users', {
        method: 'POST',
        body: {
          email: orphanEmail2,
          password: 'Password123!',
          email_confirm: true,
          app_metadata: { etoong_internal: true },
          user_metadata: { etoong_internal: 'true', full_name: 'Orphan 2' },
        },
      });
      assert.equal(createOrphan2.ok, true);
      const orphan2Uid = createOrphan2.data.id ?? createOrphan2.data.user?.id;
      createdAuthUserIds.push(orphan2Uid);

      // Panggil create-employee tanpa bukti PIN
      const resFailOrphan = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: orphanEmp2Id,
        full_name: 'Orphan 2 Failed',
        role: 'staff',
        initial_pin: '418073',
      });
      assert.equal(resFailOrphan.status, 403);

      const checkOrphanAuth = readOnlySql(`
        SELECT count(*)::int AS count FROM auth.users WHERE email = '${orphanEmail2}';
      `);
      assert.equal(checkOrphanAuth[0].count, 1, 'Akun yatim pra-ada tidak boleh terhapus');
    });

    // ── Test 12: migrate-employee ─────────────────────────────────────────
    const migrateEmpId = crypto.randomUUID();
    await check('migrate-employee: menautkan karyawan lama ke akun internal baru', async () => {
      const insertUnlinked = await adminCall('/rest/v1/employees', {
        method: 'POST',
        prefer: 'return=representation',
        body: {
          id: migrateEmpId,
          name: 'Staf Migrasi Unlinked',
          store_id: ownerId,
          organization_id: ownerId,
          user_id: null,
          is_active: true,
        },
      });
      assert.equal(insertUnlinked.ok, true);
      fixtureEmployees.push(migrateEmpId);

      const proof = await rpc(jwtOwner, anon, 'verify_my_pin', {
        p_pin: pinOwner,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof.ok, true);

      const res = await invokeFn(jwtOwner, anon, 'migrate-employee', {
        store_id: ownerId,
        employee_id: migrateEmpId,
        initial_pin: '724905',
      });
      assert.equal(res.status, 200);
      assert.equal(res.data.employee?.linked, true);

      const rows = readOnlySql(`
        SELECT e.user_id, e.pin_hash, up.must_change, up.is_default,
               u.email, u.raw_app_meta_data->>'etoong_internal' AS is_internal
        FROM public.employees e
        JOIN auth.users u ON u.id = e.user_id
        JOIN public.user_pins up ON up.user_id = e.user_id
        WHERE e.id = '${migrateEmpId}';
      `);
      assert.equal(rows.length, 1);
      assert.equal(rows[0].pin_hash, null);
      // PIN awal yang diketik tidak wajib diganti sejak H1 (K1, phase2_20).
      assert.equal(rows[0].must_change, false);
      assert.equal(rows[0].is_default, false);
      assert.equal(rows[0].is_internal, 'true');
    });

    // ── Test 13: Deaktivasi dan pencabutan sesi (1.a) ──────────────────────
    const deactEmpId = crypto.randomUUID();
    await check('Sesudah nonaktifkan: JWT ditolak/0 baris, refresh gagal, login baru ditolak', async () => {
      const proof = await rpc(jwtOwner, anon, 'verify_my_pin', {
        p_pin: pinOwner,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof.ok, true);

      const createRes = await invokeFn(jwtOwner, anon, 'create-employee', {
        store_id: ownerId,
        employee_id: deactEmpId,
        full_name: 'Target Deaktif QA',
        role: 'staff',
        initial_pin: '836140',
        branch_ids: [ownerId],
      });
      assert.equal(createRes.status, 200);
      fixtureEmployees.push(deactEmpId);

      const deactEmail = `emp-${deactEmpId}@etoong.internal`;
      const deactSession = await getInternalSession(deactEmail, service, anon);
      const oldJwt = deactSession.accessToken;
      const oldRefresh = deactSession.refreshToken;

      // Nonaktifkan karyawan
      const deactRes = await invokeFn(jwtOwner, anon, 'deactivate-employee', {
        store_id: ownerId,
        employee_id: deactEmpId,
      });
      assert.equal(deactRes.status, 200);

      // (i) JWT lama ditolak untuk RPC berizin dan pembacaan tabel
      const resRole = await rpc(oldJwt, anon, 'current_store_role', {});
      assert.equal(resRole.data, null, 'current_store_role harus null');

      const resTeam = await rpc(oldJwt, anon, 'list_team_members', { p_store_id: ownerId });
      assert.equal(resTeam.ok, false, 'list_team_members harus ditolak');
      assert.equal(resTeam.data?.code, '42501');

      const resShift = await rpc(oldJwt, anon, 'get_active_cash_shift_v2', { p_register_id: ownerId });
      assert.ok(
        resShift.data === null || resShift.data?.code === '42501',
        `get_active_cash_shift_v2 harus null atau 42501 (didapat: ${JSON.stringify(resShift.data)})`,
      );

      const resProd = await request('/rest/v1/products', { key: anon, jwt: oldJwt });
      assert.deepEqual(resProd.data, [], 'products harus menghasilkan 0 baris');

      const resTx = await request('/rest/v1/transactions', { key: anon, jwt: oldJwt });
      assert.deepEqual(resTx.data, [], 'transactions harus menghasilkan 0 baris');

      // (ii) Refresh token gagal (user banned)
      const resRefresh = await request('/auth/v1/token?grant_type=refresh_token', {
        method: 'POST',
        key: anon,
        body: { refresh_token: oldRefresh },
      });
      assert.equal(resRefresh.status, 400);
      assert.equal(resRefresh.data?.error_code, 'user_banned');

      // (iii) Login baru lewat generateLink + verifyOtp gagal untuk akun yang diban
      const resGen = await adminCall('/auth/v1/admin/generate_link', {
        method: 'POST',
        body: { type: 'magiclink', email: deactEmail },
      });
      assert.equal(resGen.ok, true);
      const newOtp = resGen.data.email_otp;
      const resVerifyBanned = await request('/auth/v1/verify', {
        method: 'POST',
        key: anon,
        body: { type: 'email', email: deactEmail, token: newOtp },
      });
      assert.equal(resVerifyBanned.status, 403);
      assert.equal(resVerifyBanned.data?.error_code, 'user_banned');

      // Aktifkan kembali karyawan
      const actRes = await invokeFn(jwtOwner, anon, 'activate-employee', {
        store_id: ownerId,
        employee_id: deactEmpId,
      });
      assert.equal(actRes.status, 200);
    });

    // ── Test 14: Konkurensi hasil akhir konsisten (1.h) ───────────────────
    await check('Konkurensi: mutasi peran dan status simultan menghasilkan keadaan akhir valid', async () => {
      const concEmpId = preflightCashierEmpId;

      // Jalankan 5 putaran konkurensi paralel update & deactivate/activate
      for (let round = 1; round <= 5; round++) {
        const p1 = rpc(jwtOwner, anon, 'update_employee_access', {
          p_employee_id: concEmpId,
          p_store_id: ownerId,
          p_role: 'cashier',
          p_branch_ids: [ownerId],
        });
        const p2 = invokeFn(jwtOwner, anon, 'deactivate-employee', {
          store_id: ownerId,
          employee_id: concEmpId,
        });
        const p3 = rpc(jwtOwner, anon, 'update_employee_access', {
          p_employee_id: concEmpId,
          p_store_id: ownerId,
          p_role: 'staff',
          p_branch_ids: [ownerId, branchTwoId],
        });
        const p4 = invokeFn(jwtOwner, anon, 'activate-employee', {
          store_id: ownerId,
          employee_id: concEmpId,
        });

        await Promise.allSettled([p1, p2, p3, p4]);

        // Verifikasi invariant integritas data di DB:
        const rows = readOnlySql(`
          SELECT e.is_active, sm.role, sm.is_active AS member_active,
                 (SELECT count(*)::int FROM public.employee_branch_assignments eba WHERE eba.employee_id = e.id AND eba.is_active) AS active_branch_count
          FROM public.employees e
          JOIN public.store_members sm ON sm.store_id = e.store_id AND sm.user_id = e.user_id
          WHERE e.id = '${concEmpId}';
        `);
        assert.equal(rows.length, 1);
        const row = rows[0];

        // Invariant 1: Jika karyawan nonaktif, member harus nonaktif
        if (!row.is_active) {
          assert.equal(row.member_active, false, 'Akun nonaktif tidak boleh memiliki membership aktif');
        }

        // Invariant 2: Jika role Kasir, branch aktif maksimal 1
        if (row.role === 'cashier' && row.is_active) {
          assert.ok(row.active_branch_count <= 1, `Kasir tidak boleh punya >1 cabang aktif (didapat ${row.active_branch_count})`);
        }
      }
    });

  } finally {
    if (!keepFixture) {
      console.log('Cleanup semua fixture PK-06b...');
      // 1. Attendance records
      for (const empId of fixtureEmployees) {
        await adminCall(`/rest/v1/attendance_records?employee_id=eq.${empId}`, { method: 'DELETE' });
      }

      // 2. Employee assignments & employees
      for (const storeId of fixtureStores) {
        await adminCall(`/rest/v1/employee_branch_assignments?store_id=eq.${storeId}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/employees?store_id=eq.${storeId}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/store_members?store_id=eq.${storeId}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/store_activity_log?store_id=eq.${storeId}`, { method: 'DELETE' });
      }

      // 3. Registers
      for (const storeId of fixtureStores) {
        await adminCall(`/rest/v1/registers?store_id=eq.${storeId}`, { method: 'DELETE' });
      }

      // 4. Profiles unbind store & delete stores
      for (const uid of createdAuthUserIds) {
        await adminCall(`/rest/v1/profiles?id=eq.${uid}`, {
          method: 'PATCH',
          body: { store_id: null },
        });
      }
      for (const storeId of fixtureStores) {
        await adminCall(`/rest/v1/stores?id=eq.${storeId}`, { method: 'DELETE' });
      }

      // 5. Organizations
      for (const orgId of fixtureOrgs) {
        await adminCall(`/rest/v1/product_categories?organization_id=eq.${orgId}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/organization_members?organization_id=eq.${orgId}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/organizations?id=eq.${orgId}`, { method: 'DELETE' });
      }

      // 6. Profiles & User pins
      for (const uid of createdAuthUserIds) {
        await adminCall(`/rest/v1/pin_proofs?user_id=eq.${uid}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/user_pins?user_id=eq.${uid}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/profiles?id=eq.${uid}`, { method: 'DELETE' });
      }

      // 7. Cari semua akun internal emp-* yang dibuat pada run ini dan hapus
      const allUsersRes = await adminCall('/auth/v1/admin/users');
      const allAuthUsers = allUsersRes.data?.users || [];
      const internalToDelete = allAuthUsers.filter((u) => {
        if (!u.email?.endsWith('@etoong.internal')) return false;
        return fixtureEmployees.some((empId) => u.email === `emp-${empId}@etoong.internal`);
      });

      for (const u of internalToDelete) {
        await adminCall(`/rest/v1/pin_proofs?user_id=eq.${u.id}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/user_pins?user_id=eq.${u.id}`, { method: 'DELETE' });
        await adminCall(`/rest/v1/profiles?id=eq.${u.id}`, { method: 'DELETE' });
        await adminCall(`/auth/v1/admin/users/${u.id}`, { method: 'DELETE' });
      }

      // 8. Hapus auth users non-internal yang dibuat pada run ini
      for (const uid of createdAuthUserIds) {
        await adminCall(`/auth/v1/admin/users/${uid}`, { method: 'DELETE' });
      }

      console.log('Cleanup selesai.');
    }
  }

  const active = results.filter((r) => !r.skipped);
  const passed = active.filter((r) => r.ok).length;
  const skipped = results.length - active.length;
  console.log(
    `\nHasil PK-06b hosted: ${passed}/${active.length} lulus` +
      (skipped ? ` (${skipped} dilewati)` : ''),
  );
  if (passed !== active.length) process.exit(1);
}

main().catch((err) => {
  console.error('Fatal error:', err);
  process.exit(1);
});
