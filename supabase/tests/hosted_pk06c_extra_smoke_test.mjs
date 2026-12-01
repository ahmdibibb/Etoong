// Smoke tambahan hosted PK-06c (butir 1a-1j) pada Etoong Dev.
//
// JANGAN DIJALANKAN tanpa approval tertulis:
//   APPROVE_SMOKE_TULIS=1 node hosted_pk06c_extra_smoke_test.mjs
//
// Skenario (satu `await check` per butir):
//   a register_device: klaim sandi segar / sesi OTP / Manajer / nama ganda /
//     token plaintext tidak tersimpan (token_hash = SHA-256(token)).
//   b enam galat seragam 401 + body identik (waktu dicatat, bukan syarat lulus).
//   c 5 PIN salah -> locked_until 15 menit; PIN benar saat kunci ditolak;
//     kunci lintas perangkat; reset setelah kedaluwarsa (simulasi service_role).
//   d 10 akun berbeda gagal -> perangkat 429; unlock_owner sukses; non-Owner 42501.
//   e 35 verify_my_pin sukses tanpa Auth 429.
//   f karyawan dua cabang login di perangkat cabang B -> profiles.store_id = B.
//   g auto_lock_minutes: Owner / Manajer / Kasir / nilai di luar himpunan / trigger log.
//   h konkurensi: 2 login, revoke||login, 10 PIN salah paralel.
//   i must_change_pin true saat karyawan baru, false setelah change_my_pin.
//   j 25 login sukses tanpa HTTP 429.
//
// Tidak ada PIN/hash/token/email yang dicetak. Bukti berupa status, kode, count.
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keepFixture = process.env.KEEP_FIXTURE === '1';

// Fase B grant hanya menjalankan butir tertentu:
//   ONLY_SCENARIOS=g,j node hosted_pk06c_extra_smoke_test.mjs
// Kosong berarti semua butir a-j. Butir yang tidak dipilih dicetak SKIP dan
// fixture khusus butir itu tidak dibuat.
const onlyScenarios = new Set(
  (process.env.ONLY_SCENARIOS ?? '')
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean),
);
const wants = (letter) => onlyScenarios.size === 0 || onlyScenarios.has(letter);

if (process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error('DITOLAK: set APPROVE_SMOKE_TULIS=1 setelah approval tertulis PO.');
  process.exit(2);
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Tidur sampai awal jendela 300s berikutnya + buffer 5s. */
async function freshWindow() {
  const epoch = Math.floor(Date.now() / 1000);
  const next = (Math.floor(epoch / 300) + 1) * 300;
  const waitMs = (next - epoch) * 1000 + 5000;
  console.log(`      info: tunggu ${Math.round(waitMs / 1000)}s ke jendela 300s berikutnya`);
  await sleep(waitMs);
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
  return { accessToken: res.data.access_token, refreshToken: res.data.refresh_token };
}

/** Sesi OTP (tanpa klaim amr sandi) lewat IP runner; dipakai uji butir a. */
async function getInternalSession(email, service, anon) {
  const link = await request('/auth/v1/admin/generate_link', {
    method: 'POST',
    key: service,
    jwt: service,
    body: { type: 'magiclink', email },
  });
  assert.equal(link.ok, true, `Gagal generate link: ${brief(link)}`);
  const otp = link.data.email_otp;
  assert.ok(otp, 'email_otp kosong');
  const verify = await request('/auth/v1/verify', {
    method: 'POST',
    key: anon,
    body: { type: 'email', email, token: otp },
  });
  assert.equal(verify.ok, true, `Gagal verify OTP: ${brief(verify)}`);
  return { accessToken: verify.data.access_token, refreshToken: verify.data.refresh_token };
}

const results = [];
async function check(letter, name, fn) {
  if (!wants(letter)) {
    results.push({ name, skipped: true });
    console.log(`SKIP  ${name}`);
    return;
  }
  try {
    await fn();
    results.push({ name, ok: true });
    console.log(`PASS  ${name}`);
  } catch (error) {
    results.push({ name, ok: false, error });
    console.log(`FAIL  ${name}`);
    console.log(String(error?.stack ?? error).split('\n').slice(0, 4).join('\n'));
  }
}

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });
  const quiet = async (path, options) => {
    try {
      await adminCall(path, options);
    } catch {
      // best effort
    }
  };

  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  const pin = '654321';

  const ownerAEmail = `qa_xa_${runId}@etoong.test`;
  const ownerBEmail = `qa_xb_${runId}@etoong.test`;
  const ownerDEmail = `qa_xd_${runId}@etoong.test`;
  const ownerFEmail = `qa_xf_${runId}@etoong.test`;
  const ownerJEmail = `qa_xj_${runId}@etoong.test`;

  const createdAuthUserIds = [];
  const fixtureUserIds = [];
  const fixtureStoreIds = [];
  const fixtureOrgIds = [];
  const fixtureDeviceIds = [];
  const fixtureEmployeeIds = [];

  const ipBaseline = new Set(
    sqlRows(`SELECT key, window_start FROM public.security_rate_limits WHERE kind = 'ip';`).map(
      (row) => `${row.key}|${row.window_start}`,
    ),
  );

  console.log(`Target ${projectRef} runId ${runId}`);

  async function createOwner(email, fullName) {
    const id = await createAuthUser(service, email, password, fullName);
    createdAuthUserIds.push(id);
    fixtureUserIds.push(id);
    fixtureStoreIds.push(id);
    fixtureOrgIds.push(id);
    const patched = await adminCall(`/rest/v1/stores?id=eq.${id}`, {
      method: 'PATCH',
      body: { onboarding_state: 'ready', inventory_enabled: true },
    });
    assert.equal(patched.ok, true, `Gagal menyiapkan toko: ${brief(patched)}`);
    const session = await signIn(email, password, anon);
    const setPin = await rpc(session.accessToken, anon, 'set_my_pin', { p_new_pin: pin });
    assert.equal(setPin.ok, true, `Gagal set PIN owner: ${brief(setPin)}`);
    return { id, session, email };
  }

  async function registerDeviceRaw(ownerSession, name) {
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

  const deviceLogin = (token, userId, pinValue) =>
    invokeFn(null, anon, 'device-login', {
      device_token: token,
      employee_id: userId,
      pin: pinValue,
    });

  async function makePinProof(ownerSession) {
    const proof = await rpc(ownerSession.accessToken, anon, 'verify_my_pin', {
      p_pin: pin,
      p_purpose: 'reset_pin',
    });
    assert.equal(proof.ok, true, `Gagal membuat bukti PIN: ${brief(proof)}`);
  }

  const authIdOf = (employeeRowId) => {
    const rows = sqlRows(`SELECT user_id FROM public.employees WHERE id = '${employeeRowId}';`);
    assert.equal(rows.length, 1, 'baris karyawan tidak ditemukan');
    return rows[0].user_id;
  };

  async function createStaff(ownerSession, storeId, role, initialPin, fullName) {
    const empId = crypto.randomUUID();
    await makePinProof(ownerSession);
    const res = await invokeFn(ownerSession.accessToken, anon, 'create-employee', {
      store_id: storeId,
      employee_id: empId,
      full_name: fullName,
      role,
      initial_pin: initialPin,
      branch_ids: [storeId],
    });
    assert.equal(res.status, 200, `Gagal membuat karyawan: ${brief(res)}`);
    fixtureEmployeeIds.push(empId);
    const userId = authIdOf(empId);
    fixtureUserIds.push(userId);
    const email = `emp-${empId}@etoong.internal`;
    const empPassword = `Qa!${crypto.randomUUID().slice(0, 12)}`;
    const upd = await adminCall(`/auth/v1/admin/users/${userId}`, {
      method: 'PUT',
      body: { password: empPassword },
    });
    assert.equal(upd.ok, true, `Gagal set sandi karyawan: ${brief(upd)}`);
    return { empId, userId, email, password: empPassword, pin: initialPin };
  }

  try {
    // Fixture hanya dibuat untuk butir yang dipilih. Butir a, b, e, g, h, i
    // memakai ownerA; a dan g memakai manager; c/d/f/j pemiliknya sendiri.
    const needsA = ['a', 'b', 'e', 'g', 'h', 'i'].some(wants);
    const ownerA = needsA ? await createOwner(ownerAEmail, 'Owner Extra A') : null;
    const ownerB = wants('c') ? await createOwner(ownerBEmail, 'Owner Extra B') : null;
    const ownerD = wants('d') ? await createOwner(ownerDEmail, 'Owner Extra D') : null;
    const ownerF = wants('f') ? await createOwner(ownerFEmail, 'Owner Extra F') : null;
    const ownerJ = wants('j') ? await createOwner(ownerJEmail, 'Owner Extra J') : null;
    const storeA = ownerA?.id;
    const storeD = ownerD?.id;
    const storeF = ownerF?.id;

    // managerSession dipakai butir a dan g, jadi dibuat di setup agar butir g
    // tetap sah saat dijalankan sendiri.
    const manager = ['a', 'g'].some(wants)
      ? await createStaff(ownerA.session, storeA, 'manager', '223344', 'Manajer Extra')
      : null;
    const managerSession = manager ? await signIn(manager.email, manager.password, anon) : null;

    // ── a. register_device ────────────────────────────────────────────────
    let devA;
    await check('a', 'a register_device: klaim sandi / OTP / peran / nama ganda / hash token', async () => {
      const fresh = await signIn(ownerAEmail, password, anon);
      const name = `Dev A ${runId}`;
      devA = await registerDeviceRaw(fresh, name);

      const otpSession = await getInternalSession(ownerAEmail, service, anon);
      const otpRes = await rpc(otpSession.accessToken, anon, 'register_device', {
        p_name: `OTP ${runId}`,
        p_token_hash: sha256Hex('o'.repeat(32)),
      });
      const mgrRes = await rpc(managerSession.accessToken, anon, 'register_device', {
        p_name: `Mgr ${runId}`,
        p_token_hash: sha256Hex('m'.repeat(32)),
      });
      const dupRes = await rpc(fresh.accessToken, anon, 'register_device', {
        p_name: name,
        p_token_hash: sha256Hex('d'.repeat(32)),
      });
      const tokenCol = sqlRows(
        `SELECT column_name FROM information_schema.columns
         WHERE table_schema='public' AND table_name='registered_devices'
           AND column_name='token';`,
      );
      const stored = sqlRows(
        `SELECT token_hash FROM public.registered_devices WHERE id='${devA.deviceId}';`,
      );

      assert.equal(otpRes.ok, false);
      assert.equal(otpRes.data?.code, '42501');
      assert.match(String(otpRes.data?.message), /Masuk ulang dengan kata sandi/);
      assert.equal(mgrRes.ok, false);
      assert.equal(mgrRes.data?.code, '42501');
      assert.match(String(mgrRes.data?.message), /Hanya Pemilik/);
      assert.equal(dupRes.ok, false);
      assert.equal(dupRes.data?.code, '23505');
      assert.equal(tokenCol.length, 0, 'kolom token plaintext tidak boleh ada');
      assert.equal(stored[0].token_hash, sha256Hex(devA.token), 'token_hash bukan SHA-256(token)');

      console.log(
        `      info: fresh=ok otp=${otpRes.data?.code} mgr=${mgrRes.data?.code} ` +
          `dup=${dupRes.data?.code} token_col=${tokenCol.length} hash_match=true`,
      );
    });

    // ── b. galat seragam ──────────────────────────────────────────────────
    await check('b', 'b enam galat seragam: 401 + body identik (waktu bukan syarat)', async () => {
      const cases = [];
      const t0 = Date.now();

      let res = await deviceLogin('f'.repeat(43), ownerA.id, pin);
      cases.push(['fake', res]);

      const revoked = await registerDeviceRaw(ownerA.session, `Revoked ${runId}`);
      const fresh = await signIn(ownerAEmail, password, anon);
      const revRes = await rpc(fresh.accessToken, anon, 'revoke_device', {
        p_device_id: revoked.deviceId,
      });
      assert.equal(revRes.ok, true, `revoke gagal: ${brief(revRes)}`);
      res = await deviceLogin(revoked.token, ownerA.id, pin);
      cases.push(['revoked', res]);

      res = await invokeFn(null, anon, 'device-login', {
        device_token: devA.token,
        pin,
      });
      cases.push(['missing-id', res]);

      const inactive = await createStaff(ownerA.session, storeA, 'warehouse', '334455', 'Nonaktif Extra');
      const deact = await adminCall(`/rest/v1/employees?id=eq.${inactive.empId}`, {
        method: 'PATCH',
        body: { is_active: false },
      });
      assert.equal(deact.ok, true, `deactivate gagal: ${brief(deact)}`);
      res = await deviceLogin(devA.token, inactive.userId, inactive.pin);
      cases.push(['inactive', res]);

      res = await deviceLogin(devA.token, crypto.randomUUID(), '123456');
      cases.push(['non-member', res]);
      res = await deviceLogin(devA.token, ownerA.id, pin);
      cases.push(['owner-rejected', res]);
      res = await deviceLogin(devA.token, manager.userId, '000000');
      cases.push(['wrong-pin', res]);

      const elapsed = Date.now() - t0;
      for (const [label, r] of cases) {
        assert.equal(r.status, 401, `${label}: ${brief(r)}`);
        assert.deepEqual(r.data, { error: 'Permintaan masuk ditolak' }, `${label} body`);
      }
      console.log(
        `      info: ${cases.length}/${cases.length} status=401 body=identik; ` +
          `waktu_kasus=${cases.map(([l, r]) => l + ':' + r.status).join(',')} ` +
          `elapsed=${elapsed}ms (timing bukan syarat lulus)`,
      );
    });

    // ── c. kunci akun 15 menit ───────────────────────────────────────────
    await check('c', 'c 5 PIN salah -> locked_until 15m; terkunci lintas perangkat; reset', async () => {
      const cashierB = await createStaff(ownerB.session, ownerB.id, 'cashier', '641827', 'Kasir Lock Extra');
      const d1 = await registerDeviceRaw(ownerB.session, `Lock1 ${runId}`);
      const d2 = await registerDeviceRaw(ownerB.session, `Lock2 ${runId}`);
      for (let i = 0; i < 5; i += 1) {
        const w = await deviceLogin(d1.token, cashierB.userId, '999999');
        assert.equal(w.status, 401, `wrong #${i + 1}: ${brief(w)}`);
      }
      const lockRow = sqlRows(
        `SELECT failed_count, locked_until FROM public.user_pins WHERE user_id='${cashierB.userId}';`,
      )[0];
      const lockedLogin = await deviceLogin(d1.token, cashierB.userId, cashierB.pin);
      const crossLogin = await deviceLogin(d2.token, cashierB.userId, cashierB.pin);
      const reset = await adminCall(`/rest/v1/user_pins?user_id=eq.${cashierB.userId}`, {
        method: 'PATCH',
        body: {
          locked_until: new Date(Date.now() - 60_000).toISOString(),
          failed_count: 0,
        },
        prefer: 'return=representation',
      });
      assert.equal(reset.ok, true, `reset simulasi gagal: ${brief(reset)}`);
      const okLogin = await deviceLogin(d1.token, cashierB.userId, cashierB.pin);

      assert.equal(lockRow.failed_count, 5);
      assert.ok(new Date(lockRow.locked_until).getTime() > Date.now(), 'locked_until tidak di masa depan');
      assert.equal(lockedLogin.status, 401);
      assert.equal(crossLogin.status, 401);
      assert.equal(okLogin.status, 200, `login setelah reset gagal: ${brief(okLogin)}`);
      console.log(
        `      info: failed_count=${lockRow.failed_count} locked_until=${lockRow.locked_until} ` +
          `locked_login=${lockedLogin.status} cross_device=${crossLogin.status} after_reset=${okLogin.status}`,
      );
    });

    // ── d. penguncian massal + unlock ───────────────────────────────────
    await check('d', 'd 10 akun gagal -> device 429; Owner unlock; non-Owner 42501', async () => {
      const dev = await registerDeviceRaw(ownerD.session, `Mass ${runId}`);
      const staffD = await createStaff(ownerD.session, storeD, 'warehouse', '556677', 'Gudang D Extra');
      const statuses = [];
      for (let i = 0; i < 10; i += 1) {
        const r = await deviceLogin(dev.token, crypto.randomUUID(), '123456');
        statuses.push(r.status);
      }
      const blocked = await deviceLogin(dev.token, staffD.userId, staffD.pin);
      const blockRow = sqlRows(
        `SELECT blocked_until FROM public.registered_devices WHERE id='${dev.deviceId}';`,
      )[0];

      const staffSession = await signIn(staffD.email, staffD.password, anon);
      const nonOwner = await rpc(staffSession.accessToken, anon, 'unlock_device', {
        p_device_id: dev.deviceId,
      });
      const fresh = await signIn(ownerDEmail, password, anon);
      const unlock = await rpc(fresh.accessToken, anon, 'unlock_device', {
        p_device_id: dev.deviceId,
      });
      const after = await deviceLogin(dev.token, staffD.userId, staffD.pin);

      // Akun ke-10 yang gagal langsung mengembalikan 429: private_device_failure
      // memblokir device saat v_accounts >= 10 pada tulisan ke-10 itu sendiri.
      assert.deepEqual(statuses, [
        401, 401, 401, 401, 401, 401, 401, 401, 401, 429,
      ], `statuses=${statuses.join(',')}`);
      assert.equal(blocked.status, 429, `blocked: ${brief(blocked)}`);
      assert.equal(blocked.data?.error, 'Terlalu banyak percobaan');
      assert.ok(blockRow.blocked_until, 'blocked_until kosong');
      assert.equal(nonOwner.ok, false);
      assert.equal(nonOwner.data?.code, '42501');
      assert.match(String(nonOwner.data?.message), /Hanya Pemilik/);
      assert.equal(unlock.ok, true, `unlock gagal: ${brief(unlock)}`);
      assert.equal(unlock.data.ok, true);
      assert.equal(after.status, 200, `login setelah unlock gagal: ${brief(after)}`);
      console.log(
        `      info: gagal=${statuses.filter((s) => s === 401).length} block=${blocked.status} ` +
          `non_owner=${nonOwner.data?.code} unlock=${unlock.data?.ok} after=${after.status}`,
      );
    });

    // ── e. verify_my_pin tanpa kuota Auth ────────────────────────────────
    await check('e', 'e 35 verify_my_pin sukses tanpa Auth 429', async () => {
      const before = sqlRows(
        `SELECT count(*)::int AS c FROM public.pin_proofs WHERE user_id='${ownerA.id}';`,
      )[0].c;
      const t0 = Date.now();
      const statuses = [];
      for (let i = 0; i < 35; i += 1) {
        const r = await rpc(ownerA.session.accessToken, anon, 'verify_my_pin', { p_pin: pin });
        statuses.push(`${r.status}:${r.data?.ok}`);
      }
      const after = sqlRows(
        `SELECT count(*)::int AS c FROM public.pin_proofs WHERE user_id='${ownerA.id}';`,
      )[0].c;
      const okCount = statuses.filter((s) => s === '200:true').length;
      assert.equal(okCount, 35, `ok=${okCount}, contoh=${statuses.slice(0, 5).join(',')}`);
      assert.equal(after, before, 'verify_my_pin tanpa purpose membuat pin_proof');
      console.log(
        `      info: ok=${okCount}/35 status=200 auth_429=0 pin_proof=${before}->${after} ` +
          `elapsed=${Date.now() - t0}ms`,
      );
    });

    // ── f. karyawan dua cabang ───────────────────────────────────────────
    await check('f', 'f karyawan dua cabang: login di perangkat cabang B -> store_id = B', async () => {
      const staffF = await createStaff(ownerF.session, storeF, 'warehouse', '667788', 'Gudang Dua Cabang');
      const branch = await rpc(ownerF.session.accessToken, anon, 'create_branch', {
        p_name: `Cabang B ${runId}`,
      });
      assert.equal(branch.ok, true, `create_branch gagal: ${brief(branch)}`);
      const branchId = branch.data.id;
      fixtureStoreIds.push(branchId);
      const orgF = sqlRows(`SELECT organization_id FROM public.stores WHERE id='${storeF}';`)[0]
        .organization_id;

      const mem = await adminCall('/rest/v1/store_members', {
        method: 'POST',
        body: {
          store_id: branchId,
          user_id: staffF.userId,
          role: 'warehouse',
          is_active: true,
          invited_by: ownerF.id,
        },
        prefer: 'return=representation',
      });
      assert.equal(mem.ok, true, `store_members gagal: ${brief(mem)}`);
      const eba = await adminCall('/rest/v1/employee_branch_assignments', {
        method: 'POST',
        body: {
          organization_id: orgF,
          employee_id: staffF.empId,
          store_id: branchId,
          is_active: true,
        },
        prefer: 'return=representation',
      });
      assert.equal(eba.ok, true, `branch assignment gagal: ${brief(eba)}`);

      const switched = await rpc(ownerF.session.accessToken, anon, 'switch_active_branch', {
        p_store_id: branchId,
      });
      assert.equal(switched.ok, true, `switch gagal: ${brief(switched)}`);
      const devB = await registerDeviceRaw(ownerF.session, `CabangB ${runId}`);
      const login = await deviceLogin(devB.token, staffF.userId, staffF.pin);
      const profile = sqlRows(
        `SELECT store_id FROM public.profiles WHERE id='${staffF.userId}';`,
      )[0];

      assert.equal(login.status, 200, `login cabang B gagal: ${brief(login)}`);
      assert.equal(profile.store_id, branchId, 'profiles.store_id tidak terselaraskan');
      console.log(
        `      info: login=${login.status} profile_store_id=${profile.store_id} branch_id=${branchId}`,
      );
    });

    // ── g. auto_lock_minutes ─────────────────────────────────────────────
    await check('g', 'g auto_lock_minutes: Owner / Manajer / nilai invalid / trigger log', async () => {
      const ownerPatch = await request(`/rest/v1/stores?id=eq.${storeA}`, {
        method: 'PATCH',
        jwt: ownerA.session.accessToken,
        key: anon,
        body: { auto_lock_minutes: 10 },
        prefer: 'return=representation',
      });
      const mgrPatch = await request(`/rest/v1/stores?id=eq.${storeA}`, {
        method: 'PATCH',
        jwt: managerSession.accessToken,
        key: anon,
        body: { auto_lock_minutes: 10 },
        prefer: 'return=representation',
      });
      const invalid = await adminCall(`/rest/v1/stores?id=eq.${storeA}`, {
        method: 'PATCH',
        body: { auto_lock_minutes: 7 },
        prefer: 'return=representation',
      });
      const svcValid = await adminCall(`/rest/v1/stores?id=eq.${storeA}`, {
        method: 'PATCH',
        body: { auto_lock_minutes: 10 },
        prefer: 'return=representation',
      });
      const logs = sqlRows(
        `SELECT count(*)::int AS c FROM public.store_activity_log
         WHERE store_id='${storeA}' AND action='store.settings_updated'
           AND detail::text LIKE '%auto_lock_minutes%';`,
      )[0].c;
      const finalRow = sqlRows(
        `SELECT auto_lock_minutes FROM public.stores WHERE id='${storeA}';`,
      )[0];
      // PostgREST membalas 200 dengan array kosong saat RLS menolak baris, bukan
      // 42501: hak kolom sudah ada, penolakan datang dari policy store.settings.
      const mgrRows = Array.isArray(mgrPatch.data) ? mgrPatch.data.length : null;
      const ownerRows = Array.isArray(ownerPatch.data) ? ownerPatch.data.length : null;

      console.log(
        `      info: owner=${brief(ownerPatch)} rows=${ownerRows} ` +
          `mgr_status=${mgrPatch.status} mgr_rows=${mgrRows} ` +
          `invalid=${invalid.data?.code ?? '-'} svc_valid=${svcValid.ok} ` +
          `trigger_log=${logs} final_value=${finalRow.auto_lock_minutes}`,
      );
      assert.equal(
        ownerPatch.status,
        200,
        `Owner PATCH auto_lock_minutes gagal: ${brief(ownerPatch)}`,
      );
      assert.equal(ownerRows, 1, `Owner harus mengubah 1 baris, dapat ${ownerRows}`);
      assert.equal(ownerPatch.data?.[0]?.auto_lock_minutes, 10, 'nilai Owner tidak tersimpan');
      assert.equal(mgrRows, 0, `Manajer tidak boleh mengubah baris, dapat ${mgrRows}`);
      assert.equal(invalid.data?.code, '23514', 'nilai 7 harus ditolak check constraint 23514');
      assert.equal(svcValid.ok, true, 'service_role PATCH valid gagal');
      assert.equal(finalRow.auto_lock_minutes, 10, 'nilai akhir bukan 10');
      assert.ok(logs >= 1, 'trigger log_store_auto_lock_change tidak mencatat perubahan');
    });

    // ── h. konkurensi ────────────────────────────────────────────────────
    await check('h', 'h konkurensi: 2 login / revoke||login / 10 PIN salah paralel', async () => {
      const cashierH = await createStaff(ownerA.session, storeA, 'cashier', '519274', 'Kasir Conc Extra');
      const dev1 = await registerDeviceRaw(ownerA.session, `Conc1 ${runId}`);
      const [l1, l2] = await Promise.all([
        deviceLogin(dev1.token, cashierH.userId, cashierH.pin),
        deviceLogin(dev1.token, cashierH.userId, cashierH.pin),
      ]);
      const active1 = sqlRows(
        `SELECT count(*)::int AS c FROM public.registered_device_sessions
         WHERE device_id='${dev1.deviceId}' AND revoked_at IS NULL;`,
      )[0].c;

      const dev2 = await registerDeviceRaw(ownerA.session, `Conc2 ${runId}`);
      await deviceLogin(dev2.token, cashierH.userId, cashierH.pin);
      const fresh = await signIn(ownerAEmail, password, anon);
      const [, loginDuringRevoke] = await Promise.all([
        rpc(fresh.accessToken, anon, 'revoke_device', { p_device_id: dev2.deviceId }),
        deviceLogin(dev2.token, cashierH.userId, cashierH.pin),
      ]);
      const active2 = sqlRows(
        `SELECT count(*)::int AS c FROM public.registered_device_sessions
         WHERE device_id='${dev2.deviceId}' AND revoked_at IS NULL;`,
      )[0].c;

      const throwEmail = `qa_x_thr_${runId}@etoong.test`;
      const throwId = await createAuthUser(service, throwEmail, password, 'Throwaway Extra');
      createdAuthUserIds.push(throwId);
      fixtureUserIds.push(throwId);
      // handle_new_user membuat store + organization ber-id = user id. Tanpa
      // pendaftaran ini, delete user gagal FK organizations_created_by_fkey.
      fixtureStoreIds.push(throwId);
      fixtureOrgIds.push(throwId);
      const throwSession = await signIn(throwEmail, password, anon);
      const setPin = await rpc(throwSession.accessToken, anon, 'set_my_pin', {
        p_new_pin: '333333',
      });
      assert.equal(setPin.ok, true, `set PIN throwaway gagal: ${brief(setPin)}`);
      await Promise.all(
        Array.from({ length: 10 }, () =>
          rpc(throwSession.accessToken, anon, 'verify_my_pin', { p_pin: '000000' }),
        ),
      );
      const pinRow = sqlRows(
        `SELECT failed_count, locked_until FROM public.user_pins WHERE user_id='${throwId}';`,
      )[0];

      assert.equal(l1.status, 200, `login paralel 1: ${brief(l1)}`);
      assert.equal(l2.status, 200, `login paralel 2: ${brief(l2)}`);
      assert.equal(active1, 1, `catatan aktif setelah 2 login = ${active1}`);
      assert.equal(active2, 0, `catatan aktif setelah revoke||login = ${active2}`);
      assert.equal(pinRow.failed_count, 5, `failed_count paralel = ${pinRow.failed_count}`);
      assert.ok(pinRow.locked_until, 'locked_until kosong setelah 10 PIN paralel');
      console.log(
        `      info: active_after_2login=${active1} login_during_revoke=${loginDuringRevoke.status} ` +
          `active_after_revoke=${active2} failed_count=${pinRow.failed_count}`,
      );
    });

    // ── i. must_change_pin ───────────────────────────────────────────────
    await check('i', 'i must_change_pin: true karyawan baru -> false setelah change_my_pin', async () => {
      const staff = await createStaff(ownerA.session, storeA, 'warehouse', '778899', 'Gudang MustChange');
      const login1 = await deviceLogin(devA.token, staff.userId, staff.pin);
      assert.equal(login1.status, 200, `login baru gagal: ${brief(login1)}`);
      const changed = await rpc(login1.data.access_token, anon, 'change_my_pin', {
        p_old_pin: staff.pin,
        p_new_pin: '889900',
      });
      assert.equal(changed.ok, true, `change_my_pin gagal: ${brief(changed)}`);
      const login2 = await deviceLogin(devA.token, staff.userId, '889900');
      assert.equal(login2.status, 200, `login setelah ganti gagal: ${brief(login2)}`);

      assert.equal(login1.data.must_change_pin, true, 'must_change_pin karyawan baru bukan true');
      assert.equal(login2.data.must_change_pin, false, 'must_change_pin setelah ganti bukan false');
      console.log(
        `      info: must_change_before=${login1.data.must_change_pin} ` +
          `must_change_after=${login2.data.must_change_pin} change_ok=${changed.data?.ok}`,
      );
    });

    // ── j. 25 login tanpa 429 ────────────────────────────────────────────
    await freshWindow();
    await check('j', 'j 25 login sukses tanpa HTTP 429', async () => {
      const cashierJ = await createStaff(ownerJ.session, ownerJ.id, 'cashier', '641827', 'Kasir 25x Extra');
      const dev = await registerDeviceRaw(ownerJ.session, `NoEmail ${runId}`);
      const statuses = [];
      for (let i = 0; i < 25; i += 1) {
        const r = await deviceLogin(dev.token, cashierJ.userId, cashierJ.pin);
        statuses.push(r.status);
        if (r.status !== 200) break;
      }
      const success = statuses.filter((s) => s === 200).length;
      const limited = statuses.filter((s) => s === 429).length;
      console.log(
        `      info: sukses=${success}/25 status_unik=${[...new Set(statuses)].join(',')} http_429=${limited}`,
      );
      assert.equal(limited, 0, `HTTP 429 teramati: ${statuses.join(',')}`);
      assert.equal(success, 25, `sukses=${success}, statuses=${statuses.join(',')}`);
    });
  } finally {
    if (!keepFixture) {
      console.log('Cleanup fixture PK-06c extra...');
      for (const deviceId of fixtureDeviceIds) {
        await quiet(`/rest/v1/security_rate_limits?key=like.${deviceId}:*`, { method: 'DELETE' });
        await quiet(`/rest/v1/security_rate_limits?key=eq.${deviceId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/registered_devices?id=eq.${deviceId}`, { method: 'DELETE' });
      }
      for (const storeId of fixtureStoreIds) {
        await quiet(
          `/rest/v1/security_rate_limits?key=eq.${storeId}&kind=in.(store,admin)`,
          { method: 'DELETE' },
        );
      }
      const ipNow = sqlRows(`SELECT kind, key, window_start FROM public.security_rate_limits WHERE kind='ip';`);
      for (const row of ipNow) {
        if (ipBaseline.has(`${row.key}|${row.window_start}`)) continue;
        await quiet(
          `/rest/v1/security_rate_limits?kind=eq.ip&key=eq.${row.key}` +
            `&window_start=eq.${encodeURIComponent(row.window_start)}`,
          { method: 'DELETE' },
        );
      }
      for (const storeId of fixtureStoreIds) {
        await quiet(`/rest/v1/employee_branch_assignments?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/employees?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/store_members?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/store_activity_log?store_id=eq.${storeId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/registers?store_id=eq.${storeId}`, { method: 'DELETE' });
      }
      for (const uid of fixtureUserIds) {
        await quiet(`/rest/v1/profiles?id=eq.${uid}`, {
          method: 'PATCH',
          body: { store_id: null },
        });
      }
      for (const storeId of fixtureStoreIds) {
        await quiet(`/rest/v1/stores?id=eq.${storeId}`, { method: 'DELETE' });
      }
      for (const orgId of fixtureOrgIds) {
        await quiet(`/rest/v1/product_categories?organization_id=eq.${orgId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/organization_members?organization_id=eq.${orgId}`, { method: 'DELETE' });
        await quiet(`/rest/v1/organizations?id=eq.${orgId}`, { method: 'DELETE' });
      }
      for (const uid of fixtureUserIds) {
        await quiet(`/rest/v1/pin_proofs?user_id=eq.${uid}`, { method: 'DELETE' });
        await quiet(`/rest/v1/user_pins?user_id=eq.${uid}`, { method: 'DELETE' });
        await quiet(`/rest/v1/profiles?id=eq.${uid}`, { method: 'DELETE' });
        await quiet(`/auth/v1/admin/users/${uid}`, { method: 'DELETE' });
      }
      for (const uid of createdAuthUserIds) {
        await quiet(`/auth/v1/admin/users/${uid}`, { method: 'DELETE' });
      }
      console.log('Cleanup selesai.');
    }
  }

  const active = results.filter((r) => !r.skipped);
  const passed = active.filter((r) => r.ok).length;
  const skipped = results.length - active.length;
  console.log(
    `\nHasil PK-06c extra hosted: ${passed}/${active.length} lulus` +
      (skipped ? ` (${skipped} dilewati)` : ''),
  );
  for (const r of results) {
    console.log(`  ${r.skipped ? 'SKIP' : r.ok ? 'PASS' : 'FAIL'} ${r.name}`);
  }
  if (passed !== active.length) process.exit(1);
}

main().catch((err) => {
  console.error('Fatal error:', err);
  process.exit(1);
});
