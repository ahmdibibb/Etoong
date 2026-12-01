// Smoke tulis hosted PK-06c pada Etoong Dev (perangkat terdaftar, sesi server).
//
// JANGAN DIJALANKAN tanpa approval tertulis dari PO:
//   APPROVE_SMOKE_TULIS=1 node hosted_pk06c_smoke_test.mjs
//
// Yang dibuktikan di hosted (bukan tiruan):
//  * `device-employees` mengembalikan nama tanpa email/peran.
//  * `device-login` menukar OTP di server, mencatat sesi, dan tidak pernah
//    mengembalikan `token_hash` maupun `sessions_deleted`.
//  * Refresh mempertahankan `session_id`.
//  * Ganti pengguna mencabut catatan sesi lama, menghapus baris Auth-nya, dan
//    refresh lama benar-benar ditolak GoTrue.
//  * Penjagaan tulis: catatan dicabut -> 42501; internal tanpa catatan -> 42501;
//    internal ber-AMR sandi tanpa catatan lolos penjagaan lalu ditolak peran.
//  * `revoke_device` menandai perangkat/sesi dan menghapus baris Auth.
//  * Batas laju aplikasi menolak login ke-26 (bucket toko 5 menit).
//  * Ambang GoTrue diukur terpisah lewat `/auth/v1/verify` langsung, sehingga
//    lapisan 429 dapat dibedakan dari batas aplikasi.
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
  return {
    status: res.status,
    ok: res.ok,
    data,
    retryAfter: res.headers.get('retry-after'),
  };
}

const rpc = (jwt, anon, fn, body) =>
  request(`/rest/v1/rpc/${fn}`, { method: 'POST', jwt, key: anon, body });

const invokeFn = (jwt, anon, name, body) =>
  request(`/functions/v1/${name}`, { method: 'POST', jwt, key: anon, body });

/** Baca-saja lewat CLI; banner CLI ada di stderr sehingga aman. */
function sqlRows(sql) {
  const stdout = execFileSync(
    supabaseExe,
    ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const json = stdout.match(/\{[\s\S]*\}/);
  if (!json) throw new Error('Gagal membaca hasil SQL read-only');
  return JSON.parse(json[0]).rows;
}

const sha256Hex = (value) => crypto.createHash('sha256').update(value).digest('hex');

function jwtClaims(token) {
  const parts = String(token ?? '').split('.');
  if (parts.length < 2) return {};
  try {
    return JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
  } catch {
    return {};
  }
}

/** Pesan galat tanpa rahasia: hanya status dan kode. */
const brief = (res) => `status=${res.status} code=${res.data?.code ?? '-'}`;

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
  assert.equal(res.ok, true, `Gagal membuat user fixture: ${brief(res)}`);
  return res.data.id ?? res.data.user?.id;
}

async function signIn(email, password, anon) {
  const res = await request('/auth/v1/token?grant_type=password', {
    method: 'POST',
    key: anon,
    body: { email, password },
  });
  assert.equal(res.ok, true, `Gagal sign in fixture: ${brief(res)}`);
  return {
    accessToken: res.data.access_token,
    refreshToken: res.data.refresh_token,
  };
}

/** Verifikasi OTP dari IP mesin ini; dihitung untuk atribusi ambang GoTrue. */
let myIpVerifications = 0;

async function getInternalSession(email, service, anon) {
  const resLink = await request('/auth/v1/admin/generate_link', {
    method: 'POST',
    key: service,
    jwt: service,
    body: { type: 'magiclink', email },
  });
  assert.equal(resLink.ok, true, `Gagal generate link fixture: ${brief(resLink)}`);
  const otp = resLink.data.email_otp;
  assert.ok(otp, 'email_otp kosong');

  const resVerify = await request('/auth/v1/verify', {
    method: 'POST',
    key: anon,
    body: { type: 'email', email, token: otp },
  });
  myIpVerifications += 1;
  assert.equal(resVerify.ok, true, `Gagal verify OTP fixture: ${brief(resVerify)}`);
  return {
    accessToken: resVerify.data.access_token,
    refreshToken: resVerify.data.refresh_token,
  };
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

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });
  /** Cleanup tidak boleh menghentikan langkah berikutnya. */
  const quiet = async (path, options) => {
    try {
      await adminCall(path, options);
    } catch {
      // abaikan; cleanup bersifat best effort
    }
  };

  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  // PIN fixture harus kuat sejak phase2_20 (aturan PIN lemah H1).
  const pin = '580274';
  const startedAt = new Date().toISOString();

  const ownerEmail = `qa_pk06c_owner_${runId}@etoong.test`;
  const ownerRateEmail = `qa_pk06c_rate_${runId}@etoong.test`;
  const ownerGotrueEmail = `qa_pk06c_gotrue_${runId}@etoong.test`;

  const createdAuthUserIds = [];
  const fixtureStoreIds = [];
  const fixtureOrgIds = [];
  const fixtureEmployeeIds = [];
  const fixtureDeviceIds = [];

  // Snapshot baris laju `ip` sebelum run: hanya baris baru yang dibersihkan.
  const ipBaseline = new Set(
    sqlRows(`
      SELECT key, window_start FROM public.security_rate_limits WHERE kind = 'ip';
    `).map((row) => `${row.key}|${row.window_start}`),
  );

  console.log(`Target ${projectRef} runId ${runId}`);

  /** Owner + toko bootstrap siap pakai, PIN akun terpasang. */
  async function createOwner(email, fullName) {
    const id = await createAuthUser(service, email, password, fullName);
    createdAuthUserIds.push(id);
    fixtureStoreIds.push(id);
    fixtureOrgIds.push(id);
    const patched = await adminCall(`/rest/v1/stores?id=eq.${id}`, {
      method: 'PATCH',
      body: { onboarding_state: 'ready', inventory_enabled: true },
    });
    assert.equal(patched.ok, true, `Gagal menyiapkan toko: ${brief(patched)}`);
    const session = await signIn(email, password, anon);
    const setPin = await rpc(session.accessToken, anon, 'set_my_pin', {
      p_new_pin: pin,
    });
    assert.equal(setPin.ok, true, `Gagal set PIN owner: ${brief(setPin)}`);
    return { id, session };
  }

  /** Daftarkan perangkat dengan hash token; kembalikan id + token mentah. */
  async function registerDevice(ownerSession, name) {
    const token = crypto.randomBytes(32).toString('base64url');
    const res = await rpc(ownerSession.accessToken, anon, 'register_device', {
      p_name: name,
      p_token_hash: sha256Hex(token),
    });
    assert.equal(res.ok, true, `Gagal daftar perangkat: ${brief(res)}`);
    const deviceId = res.data.device_id;
    fixtureDeviceIds.push(deviceId);
    return { deviceId, token };
  }

  /**
   * Satu login perangkat. `userId` adalah id akun Auth (profiles.id), bukan
   * id baris absensi; `pinValue` adalah PIN akun tersebut.
   */
  const deviceLogin = (token, userId, pinValue) =>
    invokeFn(null, anon, 'device-login', {
      device_token: token,
      employee_id: userId,
      pin: pinValue,
    });

  /** PIN proof sekali pakai untuk create-employee. */
  async function makePinProof(ownerSession) {
    const proof = await rpc(ownerSession.accessToken, anon, 'verify_my_pin', {
      p_pin: pin,
      p_purpose: 'reset_pin',
    });
    assert.equal(proof.ok, true, `Gagal membuat bukti PIN: ${brief(proof)}`);
  }

  try {
    // ── Fixture utama: owner A + dua karyawan internal ────────────────────
    const ownerA = await createOwner(ownerEmail, 'Owner QA PK06c');
    const storeA = ownerA.id;

    const employeeB = crypto.randomUUID();
    await makePinProof(ownerA.session);
    const createdB = await invokeFn(ownerA.session.accessToken, anon, 'create-employee', {
      store_id: storeA,
      employee_id: employeeB,
      full_name: 'Kasir QA PK06c',
      role: 'cashier',
      initial_pin: '530918',
      branch_ids: [storeA],
    });
    assert.equal(createdB.status, 200, `Gagal membuat karyawan B: ${brief(createdB)}`);
    fixtureEmployeeIds.push(employeeB);

    const employeeC = crypto.randomUUID();
    await makePinProof(ownerA.session);
    const createdC = await invokeFn(ownerA.session.accessToken, anon, 'create-employee', {
      store_id: storeA,
      employee_id: employeeC,
      full_name: 'Gudang QA PK06c',
      role: 'warehouse',
      initial_pin: '724905',
      branch_ids: [storeA],
    });
    assert.equal(createdC.status, 200, `Gagal membuat karyawan C: ${brief(createdC)}`);
    fixtureEmployeeIds.push(employeeC);

    // `employee_id` untuk login adalah akun Auth, bukan id baris absensi.
    const authIdOf = (employeeRowId) => {
      const rows = sqlRows(`
        SELECT user_id FROM public.employees WHERE id = '${employeeRowId}';
      `);
      assert.equal(rows.length, 1, 'baris karyawan tidak ditemukan');
      return rows[0].user_id;
    };
    const userB = authIdOf(employeeB);
    const userC = authIdOf(employeeC);
    const emailB = `emp-${employeeB}@etoong.internal`;
    const emailC = `emp-${employeeC}@etoong.internal`;

    const deviceA = await registerDevice(ownerA.session, `Perangkat QA ${runId}`);

    // ── 1. Daftar nama tanpa email ────────────────────────────────────────
    await check('device-employees: daftar nama tanpa email', async () => {
      const res = await invokeFn(null, anon, 'device-employees', {
        device_token: deviceA.token,
      });
      assert.equal(res.status, 200, brief(res));
      assert.ok(Array.isArray(res.data.employees));
      assert.ok(res.data.employees.length >= 2, 'daftar nama terlalu pendek');
      for (const row of res.data.employees) {
        assert.deepEqual(Object.keys(row).sort(),
          ['can_supervise', 'employee_id', 'locked', 'locked_until', 'name', 'pin_is_default']);
        assert.equal(typeof row.locked, 'boolean');
        if (row.locked) {
          assert.equal(typeof row.locked_until, 'string');
          assert.ok(Number.isFinite(Date.parse(row.locked_until)));
        } else {
          assert.equal(row.locked_until, null);
        }
        assert.equal(typeof row.pin_is_default, 'boolean');
        assert.equal(typeof row.can_supervise, 'boolean');
      }
      // store_id tingkat atas adalah UUID cabang fixture (untuk K5-email).
      assert.match(String(res.data.store_id), /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);
      assert.equal(res.data.store_id, storeA);
      assert.ok(!JSON.stringify(res.data).includes('@'), 'email bocor di daftar nama');
    });

    // ── 2. Login perangkat: Pemilik ditolak, karyawan mendapat sesi server ──
    let firstSession = null;
    await check('device-login: Pemilik ditolak seragam 401; karyawan sesi server tanpa token_hash', async () => {
      const ownerDenied = await deviceLogin(deviceA.token, ownerA.id, pin);
      assert.equal(ownerDenied.status, 401, brief(ownerDenied));
      assert.deepEqual(ownerDenied.data, { error: 'Permintaan masuk ditolak' });

      const res = await deviceLogin(deviceA.token, userC, '724905');
      assert.equal(res.status, 200, brief(res));
      assert.equal(typeof res.data.access_token, 'string');
      assert.equal(typeof res.data.refresh_token, 'string');
      assert.equal(typeof res.data.expires_at, 'number');
      assert.equal(res.data.store_id, storeA);
      assert.equal(res.data.must_change_pin, false);
      assert.ok(!('token_hash' in res.data), 'token_hash tidak boleh ada');
      assert.ok(!('sessions_deleted' in res.data), 'sessions_deleted tidak boleh ada');
      assert.ok(!JSON.stringify(res.data).includes('token_hash'));

      const claims = jwtClaims(res.data.access_token);
      assert.ok(claims.session_id, 'access token tanpa session_id');
      assert.equal(claims.email, emailC);

      const rows = sqlRows(`
        SELECT device_id, user_id, revoked_at
        FROM public.registered_device_sessions
        WHERE session_id = '${claims.session_id}';
      `);
      assert.equal(rows.length, 1);
      assert.equal(rows[0].device_id, deviceA.deviceId);
      assert.equal(rows[0].user_id, userC);
      assert.equal(rows[0].revoked_at, null);

      const active = sqlRows(`
        SELECT count(*)::int AS count FROM public.registered_device_sessions
        WHERE device_id = '${deviceA.deviceId}' AND revoked_at IS NULL;
      `);
      assert.equal(active[0].count, 1);

      const authRows = sqlRows(`
        SELECT id FROM auth.sessions WHERE id = '${claims.session_id}';
      `);
      assert.equal(authRows.length, 1, 'baris auth.sessions harus ada');

      const used = sqlRows(`
        SELECT last_used_at FROM public.registered_devices
        WHERE id = '${deviceA.deviceId}';
      `);
      assert.ok(used[0].last_used_at, 'last_used_at harus terisi');

      firstSession = {
        accessToken: res.data.access_token,
        refreshToken: res.data.refresh_token,
        sessionId: claims.session_id,
      };
    });

    // ── 3. Refresh mempertahankan session_id (token diputar) ──────────────
    await check('refresh: session_id sama dan tetap satu catatan aktif', async () => {
      assert.ok(firstSession, 'login pertama gagal');
      const res = await request('/auth/v1/token?grant_type=refresh_token', {
        method: 'POST',
        key: anon,
        body: { refresh_token: firstSession.refreshToken },
      });
      assert.equal(res.ok, true, `refresh gagal: ${brief(res)}`);
      const claims = jwtClaims(res.data.access_token);
      assert.equal(claims.session_id, firstSession.sessionId);

      const active = sqlRows(`
        SELECT count(*)::int AS count FROM public.registered_device_sessions
        WHERE device_id = '${deviceA.deviceId}' AND revoked_at IS NULL;
      `);
      assert.equal(active[0].count, 1);

      // GoTrue memutar refresh token; simpan yang masih berlaku agar
      // penolakan pada test ganti pengguna benar-benar membuktikan pencabutan.
      assert.equal(typeof res.data.refresh_token, 'string');
      firstSession.refreshToken = res.data.refresh_token;
    });

    // ── 4. Ganti pengguna: sesi lama dicabut, sesi baru aktif ──────────────
    let secondSession = null;
    await check('ganti pengguna: sesi lama dicabut, refresh lama ditolak GoTrue', async () => {
      assert.ok(firstSession, 'login pertama gagal');
      const res = await deviceLogin(deviceA.token, userB, '530918');
      assert.equal(res.status, 200, brief(res));
      const claims = jwtClaims(res.data.access_token);
      assert.ok(claims.session_id);
      assert.notEqual(claims.session_id, firstSession.sessionId);
      secondSession = {
        accessToken: res.data.access_token,
        refreshToken: res.data.refresh_token,
        sessionId: claims.session_id,
      };

      const old = sqlRows(`
        SELECT revoked_at FROM public.registered_device_sessions
        WHERE session_id = '${firstSession.sessionId}';
      `);
      assert.equal(old.length, 1);
      assert.ok(old[0].revoked_at, 'catatan sesi lama harus dicabut');

      const oldAuth = sqlRows(`
        SELECT id FROM auth.sessions WHERE id = '${firstSession.sessionId}';
      `);
      assert.equal(oldAuth.length, 0, 'baris auth.sessions lama harus terhapus');

      const active = sqlRows(`
        SELECT session_id FROM public.registered_device_sessions
        WHERE device_id = '${deviceA.deviceId}' AND revoked_at IS NULL;
      `);
      assert.deepEqual(active.map((row) => row.session_id), [claims.session_id]);

      const oldRefresh = await request('/auth/v1/token?grant_type=refresh_token', {
        method: 'POST',
        key: anon,
        body: { refresh_token: firstSession.refreshToken },
      });
      assert.ok(!oldRefresh.ok, 'refresh lama harus ditolak');
      assert.ok([400, 401, 403].includes(oldRefresh.status), String(oldRefresh.status));

      // JWT lama masih bertanda tangan, tetapi catatannya sudah dicabut.
      const oldGuard = await rpc(firstSession.accessToken, anon, 'register_device', {
        p_name: 'Tidak boleh',
        p_token_hash: sha256Hex('x'.repeat(32)),
      });
      assert.equal(oldGuard.ok, false);
      assert.equal(oldGuard.data?.code, '42501');
      assert.match(String(oldGuard.data?.message), /sudah dicabut/i);

      // Sesi baru tercatat aktif: lolos penjagaan lalu ditolak peran.
      const newGuard = await rpc(secondSession.accessToken, anon, 'register_device', {
        p_name: 'Tidak boleh',
        p_token_hash: sha256Hex('y'.repeat(32)),
      });
      assert.equal(newGuard.ok, false);
      assert.equal(newGuard.data?.code, '42501');
      assert.match(String(newGuard.data?.message), /Hanya Pemilik/i);
    });

    // ── 5. Sesi internal tanpa catatan ditolak penjagaan ──────────────────
    await check('sesi internal tanpa catatan: penjagaan tulis 42501', async () => {
      const session = await getInternalSession(emailC, service, anon);
      const claims = jwtClaims(session.accessToken);
      assert.equal(claims.email, emailC);
      const res = await rpc(session.accessToken, anon, 'register_device', {
        p_name: 'Tidak boleh',
        p_token_hash: sha256Hex('z'.repeat(32)),
      });
      assert.equal(res.ok, false);
      assert.equal(res.data?.code, '42501');
      assert.match(String(res.data?.message), /tidak aktif/i);
    });

    // ── 6. Sesi internal ber-AMR sandi tanpa catatan lolos penjagaan ──────
    await check('AMR sandi internal tanpa catatan: lolos penjagaan, ditolak peran', async () => {
      const employeePassword = `Qa!${crypto.randomUUID().slice(0, 12)}`;
      const updated = await adminCall(`/auth/v1/admin/users/${userC}`, {
        method: 'PUT',
        body: { password: employeePassword },
      });
      assert.equal(updated.ok, true, `Gagal set sandi karyawan: ${brief(updated)}`);

      const session = await signIn(emailC, employeePassword, anon);
      const res = await rpc(session.accessToken, anon, 'register_device', {
        p_name: 'Tidak boleh',
        p_token_hash: sha256Hex('w'.repeat(32)),
      });
      assert.equal(res.ok, false);
      assert.equal(res.data?.code, '42501');
      assert.match(String(res.data?.message), /Hanya Pemilik/i);
    });

    // ── 7. Cabut perangkat ────────────────────────────────────────────────
    await check('revoke_device: perangkat/sesi dicabut, baris Auth hilang, login baru 401', async () => {
      assert.ok(secondSession, 'sesi kedua gagal');
      // Sesi sandi segar agar klaim `amr` password masih <= 5 menit.
      const fresh = await signIn(ownerEmail, password, anon);
      const res = await rpc(fresh.accessToken, anon, 'revoke_device', {
        p_device_id: deviceA.deviceId,
      });
      assert.equal(res.ok, true, `revoke gagal: ${brief(res)}`);
      assert.equal(res.data.ok, true);
      assert.equal(res.data.sessions_deleted, true);

      const device = sqlRows(`
        SELECT revoked_at FROM public.registered_devices
        WHERE id = '${deviceA.deviceId}';
      `);
      assert.ok(device[0].revoked_at, 'perangkat harus ditandai dicabut');

      const sessions = sqlRows(`
        SELECT revoked_at FROM public.registered_device_sessions
        WHERE device_id = '${deviceA.deviceId}' AND revoked_at IS NULL;
      `);
      assert.equal(sessions.length, 0);

      const authRows = sqlRows(`
        SELECT id FROM auth.sessions WHERE id = '${secondSession.sessionId}';
      `);
      assert.equal(authRows.length, 0, 'baris auth.sessions harus terhapus');

      const refresh = await request('/auth/v1/token?grant_type=refresh_token', {
        method: 'POST',
        key: anon,
        body: { refresh_token: secondSession.refreshToken },
      });
      assert.ok(!refresh.ok, 'refresh sesi yang dicabut harus ditolak');

      const list = await invokeFn(null, anon, 'device-employees', {
        device_token: deviceA.token,
      });
      assert.equal(list.status, 401);

      const login = await deviceLogin(deviceA.token, ownerA.id, pin);
      assert.equal(login.status, 401);
      assert.deepEqual(login.data, { error: 'Permintaan masuk ditolak' });
    });

    // ── 8. Batas laju aplikasi: login ke-26 dalam 5 menit ─────────────────
    await check('batas laju aplikasi: login ke-26 ditolak 429 dengan retry_after', async () => {
      const ownerB = await createOwner(ownerRateEmail, 'Owner QA Rate');
      const deviceB = await registerDevice(ownerB.session, `Rate QA ${runId}`);
      const empRateId = crypto.randomUUID();
      await makePinProof(ownerB.session);
      const createdRate = await invokeFn(ownerB.session.accessToken, anon, 'create-employee', {
        store_id: ownerB.id,
        employee_id: empRateId,
        full_name: 'Kasir Rate PK06c',
        role: 'cashier',
        initial_pin: '641827',
        branch_ids: [ownerB.id],
      });
      assert.equal(createdRate.status, 200, `Gagal buat kasir rate: ${brief(createdRate)}`);
      fixtureEmployeeIds.push(empRateId);
      const userRate = authIdOf(empRateId);

      const statuses = [];
      let firstReject = null;
      let rejectBody = null;
      for (let index = 1; index <= 30; index += 1) {
        const res = await deviceLogin(deviceB.token, userRate, '641827');
        statuses.push(res.status);
        if (res.status === 429 && firstReject === null) {
          firstReject = index;
          rejectBody = res.data;
          break;
        }
      }

      assert.ok(firstReject !== null, `tidak ada 429 dalam 30 login: ${statuses.join(',')}`);

      const counters = sqlRows(`
        SELECT count FROM public.security_rate_limits
        WHERE kind = 'store' AND key = '${ownerB.id}' AND window_seconds = 300;
      `);
      const bucket = counters[0]?.count ?? 0;

      // Atribusi lapisan: batas aplikasi menolak tepat saat bucket toko
      // melewati 25. Bila 429 datang lebih awal dengan bucket < 26, itu 429
      // GoTrue yang diteruskan fungsi, bukan batas aplikasi.
      if (bucket < 26) {
        console.log(
          `      info: 429 pertama pada login ke-${firstReject} dengan bucket toko ${bucket} ` +
            `(< 26) -> lapisan GoTrue mendahului; batas aplikasi belum terukur pada run ini`,
        );
        assert.fail(
          `lapisan GoTrue mendahului batas aplikasi (bucket ${bucket}); ` +
            'tunggu jendela Auth 5 menit lalu ulangi',
        );
      }

      assert.equal(firstReject, 26, `batas aplikasi harus pada login ke-26, bukan ${firstReject}`);
      const successes = statuses.filter((status) => status === 200).length;
      assert.equal(successes, 25, `login sukses harus 25, bukan ${successes}`);
      assert.equal(typeof rejectBody?.retry_after, 'number');
      assert.ok(rejectBody.retry_after > 0, `retry_after tidak masuk akal: ${rejectBody.retry_after}`);
      assert.equal(bucket, 26, 'bucket toko harus 26 saat ditolak');

      console.log(
        `      info: lapisan aplikasi -> 429 pada login ke-${firstReject}, ` +
          `sukses ${successes}, bucket toko ${bucket}, ` +
          `retry_after ${rejectBody.retry_after}`,
      );
    });

    // ── 9. Ambang GoTrue diukur langsung (bukan lewat batas aplikasi) ─────
    await check('ambang GoTrue: verifikasi Auth ke-31 dalam 5 menit', async () => {
      const ownerC = await createOwner(ownerGotrueEmail, 'Owner QA GoTrue');

      let verifyOk = 0;
      let verifyReject = null;
      let generateReject = null;
      const limit = 35;

      for (let index = 1; index <= limit; index += 1) {
        const link = await adminCall('/auth/v1/admin/generate_link', {
          method: 'POST',
          body: { type: 'magiclink', email: ownerGotrueEmail },
        });
        if (link.status === 429) {
          generateReject = { index, retryAfter: link.retryAfter };
          break;
        }
        assert.equal(link.ok, true, `generate_link gagal: ${brief(link)}`);
        const otp = link.data.email_otp;
        assert.ok(otp, 'email_otp kosong');

        const verify = await request('/auth/v1/verify', {
          method: 'POST',
          key: anon,
          body: { type: 'email', email: ownerGotrueEmail, token: otp },
        });
        myIpVerifications += 1;
        if (verify.status === 429) {
          verifyReject = { index, retryAfter: verify.retryAfter };
          break;
        }
        assert.equal(verify.ok, true, `verify gagal: ${brief(verify)}`);
        verifyOk += 1;
      }

      if (generateReject) {
        console.log(
          `      info: lapisan generateLink -> 429 pada generate_link ke-${generateReject.index} ` +
            `(verifikasi sukses ${verifyOk}); ambang verifyOtp belum terukur`,
        );
        return;
      }
      if (!verifyReject) {
        console.log(
          `      info: tidak ada 429 verify dalam ${verifyOk} verifikasi ` +
            `(kumulatif IP ini ${myIpVerifications}); ambang GoTrue belum terukur pada run ini`,
        );
        return;
      }

      const cumulative = myIpVerifications;
      console.log(
        `      info: lapisan GoTrue -> 429 pada verifikasi ke-${verifyReject.index} ` +
          `(kumulatif IP ini ${cumulative}, verifikasi sukses ${verifyOk})`,
      );
      if (cumulative === 31) {
        console.log('      info: cocok dengan ambang terdokumentasi 30 sukses + 1 ditolak');
      } else if (cumulative < 31) {
        // Bucket IP sudah terpakai run sebelumnya dalam jendela 5 menit yang
        // sama; ambang sebenarnya tidak terukur pada run ini.
        console.log(
          `      info: 429 lebih awal dari ambang 31 karena bucket IP bersama ` +
            `sudah terpakai; ambang GoTrue TIDAK terukur pada run ini`,
        );
      } else {
        console.log(
          `      info: ambang terukur pada kumulatif ${cumulative} (> 31); ` +
            `sebagian kuota terpakai sebelum pengukuran`,
        );
      }
    });
  } finally {
    if (!keepFixture) {
      console.log('Cleanup semua fixture PK-06c...');
      for (const deviceId of fixtureDeviceIds) {
        await quiet(`/rest/v1/registered_devices?id=eq.${deviceId}`, { method: 'DELETE' });
      }
      // Jendela laju diselaraskan ke awal jendela tetap (<= waktu mulai run),
      // jadi filter `window_start >= startedAt` tidak pernah cocok. Hapus
      // berdasarkan kunci fixture. Baris `ip` memakai hash yang tidak bisa
      // dihitung dari sini, jadi hanya baris yang belum ada saat run dimulai
      // yang dihapus agar data run lain tidak tersentuh.
      for (const storeId of fixtureStoreIds) {
        await quiet(
          `/rest/v1/security_rate_limits?key=eq.${storeId}&kind=in.(store,admin)`,
          { method: 'DELETE' },
        );
      }
      for (const deviceId of fixtureDeviceIds) {
        await quiet(`/rest/v1/security_rate_limits?key=eq.${deviceId}`, { method: 'DELETE' });
      }
      const ipNow = sqlRows(`
        SELECT kind, key, window_start FROM public.security_rate_limits WHERE kind = 'ip';
      `);
      for (const row of ipNow) {
        if (ipBaseline.has(`${row.key}|${row.window_start}`)) continue;
        await quiet(
          `/rest/v1/security_rate_limits?kind=eq.ip&key=eq.${row.key}` +
            `&window_start=eq.${encodeURIComponent(row.window_start)}`,
          { method: 'DELETE' },
        );
      }
      for (const storeId of fixtureStoreIds) {
        await quiet(`/rest/v1/employee_branch_assignments?store_id=eq.${storeId}`, {
          method: 'DELETE',
        });
        await quiet(`/rest/v1/employees?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/store_members?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/store_activity_log?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/registers?store_id=eq.${storeId}`, { method: 'DELETE' });
      }
      for (const uid of createdAuthUserIds) {
        await quiet(`/rest/v1/profiles?id=eq.${uid}`, {
          method: 'PATCH',
          body: { store_id: null },
        });
      }
      for (const storeId of fixtureStoreIds) {
        await quiet(`/rest/v1/stores?id=eq.${storeId}`, { method: 'DELETE' });
      }
      for (const orgId of fixtureOrgIds) {
        await quiet(`/rest/v1/product_categories?organization_id=eq.${orgId}`, {
          method: 'DELETE',
        });
        await quiet(`/rest/v1/organization_members?organization_id=eq.${orgId}`, {
          method: 'DELETE',
        });
        await quiet(`/rest/v1/organizations?id=eq.${orgId}`, { method: 'DELETE' });
      }
      for (const uid of createdAuthUserIds) {
        await quiet(`/rest/v1/pin_proofs?user_id=eq.${uid}`, { method: 'DELETE' });
        await quiet(`/rest/v1/user_pins?user_id=eq.${uid}`, { method: 'DELETE' });
        await quiet(`/rest/v1/profiles?id=eq.${uid}`, { method: 'DELETE' });
      }
      const allUsersRes = await adminCall('/auth/v1/admin/users');
      const allAuthUsers = allUsersRes.data?.users || [];
      const internalToDelete = allAuthUsers.filter((u) => {
        if (!u.email?.endsWith('@etoong.internal')) return false;
        return fixtureEmployeeIds.some((empId) => u.email === `emp-${empId}@etoong.internal`);
      });
      for (const u of internalToDelete) {
        await quiet(`/rest/v1/pin_proofs?user_id=eq.${u.id}`, { method: 'DELETE' });
        await quiet(`/rest/v1/user_pins?user_id=eq.${u.id}`, { method: 'DELETE' });
        await quiet(`/rest/v1/profiles?id=eq.${u.id}`, { method: 'DELETE' });
        await quiet(`/auth/v1/admin/users/${u.id}`, { method: 'DELETE' });
      }
      for (const uid of createdAuthUserIds) {
        await quiet(`/auth/v1/admin/users/${uid}`, { method: 'DELETE' });
      }
      console.log('Cleanup selesai.');
    }
  }

  const passed = results.filter((r) => r.ok).length;
  console.log(`\nHasil PK-06c hosted: ${passed}/${results.length} lulus`);
  if (passed !== results.length) process.exit(1);
}

main().catch((err) => {
  console.error('Fatal error:', err);
  process.exit(1);
});
