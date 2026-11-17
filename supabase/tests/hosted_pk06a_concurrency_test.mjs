// Smoke konkurensi hosted PK-06a (PIN server-side) untuk project Etoong Dev.
//
// JANGAN DIJALANKAN tanpa approval tertulis dari PO ("approve smoke tulis").
// Skrip ini MENULIS data hosted: membuat dua auth user, dua store/organization,
// empat karyawan, dan catatan absensi; semuanya dihapus lagi di akhir kecuali
// KEEP_FIXTURE=1. Interlock: skrip berhenti bila APPROVE_SMOKE_TULIS !== '1'.
//
// Cakupan (sesuai permintaan PO):
//   1. 10 PIN salah paralel pada karyawan non-akun -> tepat 5 `wrong_pin`
//      lalu 5 `locked`, hitungan berhenti di 5.
//   2. 10 PIN salah paralel pada akun email (`verify_my_pin`) -> sama.
//   3. PIN benar saat terkunci tetap ditolak (`reason = 'locked'`), baik untuk
//      karyawan non-akun maupun akun email.
//   4. Bukti PIN sekali pakai: satu bukti `reset_pin`, dua pemanggil paralel
//      `set_employee_pin` -> tepat satu berhasil, satu ditolak `42501`.
//   5. Clock-in paralel dengan PIN benar -> tepat satu catatan absensi.
//   6. Klaim `amr` metode `password` dibaca dari JWT setelah login sandi,
//      tanpa pernah mencetak token.
//
// Aturan bukti: PIN/hash/bukti PIN tidak pernah dicetak. Log hanya memuat nama
// check, jumlah, dan status. Token JWT hanya dipakai sebagai header dan
// di-decode lokal untuk membaca klaim `amr`.
//
// Jalankan (hanya setelah approval):
//   APPROVE_SMOKE_TULIS=1 node hosted_pk06a_concurrency_test.mjs
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keepFixture = process.env.KEEP_FIXTURE === '1';

// PIN khusus fixture uji, bukan PIN pengguna nyata. PIN baru wajib 6 digit.
const PIN_OWNER_A = '135790';
const PIN_OWNER_B = '246813';
const PIN_EMPLOYEE = '112233';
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
  const message = JSON.stringify(safeResult(res.data));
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
  assert.equal(res.ok, true, `Gagal membuat user ${email}: ${JSON.stringify(safeResult(res.data))}`);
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

/** Decode payload JWT lokal. Token tidak pernah dicetak atau disimpan ke log. */
function decodeJwtPayload(token) {
  const parts = String(token ?? '').split('.');
  assert.equal(parts.length, 3, 'access token harus JWT tiga bagian');
  return JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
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
      const res = await adminCall(`/rest/v1/${table}?store_id=eq.${storeId}`, {
        method: 'DELETE',
      });
      if (!res.ok) console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(safeResult(res.data))}`);
    }
  }
  // `handle_new_user` membuat store, organization, profile, member, dan register
  // default. Semua tabel yang mereferensikan store harus dihapus lebih dulu.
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
      if (!res.ok) console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(safeResult(res.data))}`);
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
    if (!res.ok) console.log(`  cleanup store ${storeId}: ${JSON.stringify(safeResult(res.data))}`);
  }
  for (const orgId of orgIds) {
    const res = await adminCall(`/rest/v1/organizations?id=eq.${orgId}`, { method: 'DELETE' });
    if (!res.ok) console.log(`  cleanup org ${orgId}: ${JSON.stringify(safeResult(res.data))}`);
  }
  // user_pins dan pin_proofs ikut terhapus lewat ON DELETE CASCADE.
  for (const userId of userIds) {
    const res = await request(`/auth/v1/admin/users/${userId}`, {
      method: 'DELETE',
      key: service,
      jwt: service,
    });
    if (!res.ok) console.log(`  cleanup user ${userId}: ${JSON.stringify(safeResult(res.data))}`);
  }
}

const baselineSql = `
  SELECT
    (SELECT count(*)::int FROM public.organizations) AS organizations,
    (SELECT count(*)::int FROM public.stores) AS stores,
    (SELECT count(*)::int FROM public.profiles) AS profiles,
    (SELECT count(*)::int FROM public.employees) AS employees,
    (SELECT count(*)::int FROM public.attendance_records) AS attendance,
    (SELECT count(*)::int FROM public.user_pins) AS user_pins,
    (SELECT count(*)::int FROM public.pin_proofs) AS pin_proofs;
`;

function countReasons(list) {
  const counts = { wrong_pin: 0, locked: 0, no_pin: 0, ok: 0, other: 0 };
  for (const item of list) {
    if (item.ok === true) {
      counts.ok += 1;
    } else if (item.reason === 'wrong_pin') {
      counts.wrong_pin += 1;
    } else if (item.reason === 'locked') {
      counts.locked += 1;
    } else if (item.reason === 'no_pin') {
      counts.no_pin += 1;
    } else {
      counts.other += 1;
    }
  }
  return counts;
}

async function main() {
  const { anon, service } = getApiKeys();
  const adminCall = (path, options = {}) =>
    request(path, { ...options, key: service, jwt: service });

  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;

  const emailA = `qa_pin_owner_a_${runId}@etoong.test`;
  const emailB = `qa_pin_owner_b_${runId}@etoong.test`;

  const createdUsers = [];
  const fixtureStores = [];
  const fixtureOrgs = [];

  console.log(`Target ${projectRef} runId ${runId}`);
  const before = readOnlySql(baselineSql);
  console.log('Sebelum:', JSON.stringify(before[0]));

  try {
    const ownerA = await createAuthUser(service, emailA, password, 'QA PIN Owner Alpha');
    createdUsers.push(ownerA);
    const ownerB = await createAuthUser(service, emailB, password, 'QA PIN Owner Beta');
    createdUsers.push(ownerB);

    // Store default dibuat trigger handle_new_user dengan id = user id.
    fixtureStores.push(ownerA, ownerB);
    fixtureOrgs.push(ownerA, ownerB);
    console.log(`Fixture ownerA=${ownerA} ownerB=${ownerB}`);

    for (const storeId of [ownerA, ownerB]) {
      const patch = await adminCall(`/rest/v1/stores?id=eq.${storeId}`, {
        method: 'PATCH',
        body: { inventory_enabled: true, onboarding_state: 'ready' },
      });
      assert.equal(patch.ok, true, `Gagal menyiapkan store ${storeId}: ${JSON.stringify(patch.data)}`);
    }

    const jwtA = await signIn(emailA, password, anon);
    const jwtB = await signIn(emailB, password, anon);

    // ── 6. Klaim amr dari JWT setelah login sandi ──────────────────────────
    await check('amr: klaim password terbaca dari JWT tanpa mencetak token', async () => {
      const claims = decodeJwtPayload(jwtB);
      assert.equal(typeof claims.sub, 'string', 'klaim sub harus ada');
      const amr = Array.isArray(claims.amr) ? claims.amr : [];
      assert.ok(amr.length > 0, 'klaim amr harus ada pada access token');
      const passwordEntry = amr.find((entry) => entry?.method === 'password');
      assert.ok(passwordEntry, 'amr harus memuat metode password setelah login sandi');
      const timestamp = Number(passwordEntry.timestamp);
      assert.ok(Number.isFinite(timestamp), 'amr password harus punya timestamp');
      const ageSeconds = Math.floor(Date.now() / 1000) - timestamp;
      assert.ok(ageSeconds >= -5, `timestamp amr terlalu jauh di masa depan: ${ageSeconds}s`);
      assert.ok(
        ageSeconds <= 15 * 60,
        `amr password lebih dari 15 menit: ${ageSeconds}s`,
      );
      // Hanya metode dan umur yang dilaporkan; token tidak dicetak.
      console.log(
        `  amr methods=${amr.map((entry) => entry?.method).join(',')} umur=${ageSeconds}s`,
      );
    });

    await check('amr: recover_my_pin diterima server setelah login sandi', async () => {
      const res = await rpc(jwtB, anon, 'recover_my_pin', { p_new_pin: PIN_OWNER_B });
      assert.equal(res.ok, true, JSON.stringify(safeResult(res.data)));
      assert.equal(res.data.ok, true, JSON.stringify(safeResult(res.data)));
      const status = await rpc(jwtB, anon, 'get_my_pin_status', {});
      assert.equal(status.ok, true, JSON.stringify(status.data));
      assert.equal(status.data.has_pin, true);
      assert.equal(status.data.must_change, false);
    });

    // ── Fixture karyawan ───────────────────────────────────────────────────
    const employeeA1 = await rpc(jwtA, anon, 'create_employee', {
      p_name: `Absen Paralel ${runId}`,
      p_pin: PIN_EMPLOYEE,
    });
    assert.equal(employeeA1.ok, true, JSON.stringify(employeeA1.data));
    const employeeA2 = await rpc(jwtA, anon, 'create_employee', {
      p_name: `Kunci Paralel ${runId}`,
      p_pin: PIN_EMPLOYEE,
    });
    assert.equal(employeeA2.ok, true, JSON.stringify(employeeA2.data));
    const employeeB1 = await rpc(jwtB, anon, 'create_employee', {
      p_name: `Bukti Satu ${runId}`,
      p_pin: PIN_EMPLOYEE,
    });
    assert.equal(employeeB1.ok, true, JSON.stringify(employeeB1.data));
    const employeeB2 = await rpc(jwtB, anon, 'create_employee', {
      p_name: `Bukti Dua ${runId}`,
      p_pin: PIN_EMPLOYEE,
    });
    assert.equal(employeeB2.ok, true, JSON.stringify(employeeB2.data));

    // ── 5. Clock-in paralel dengan PIN benar -> tepat satu catatan ─────────
    await check('clock-in paralel: dua pemanggil menghasilkan satu catatan', async () => {
      const body = { p_employee_id: employeeA1.data.id, p_pin: PIN_EMPLOYEE };
      const [left, right] = await Promise.all([
        rpc(jwtA, anon, 'employee_clock_in', body),
        rpc(jwtA, anon, 'employee_clock_in', body),
      ]);

      // Dua jalur sah: keduanya mendapat record yang sama (yang kedua melihat
      // record yang sudah ada), atau yang kalah balapan ditolak unique index
      // `idx_attendance_one_per_day`. Yang tidak boleh: dua record.
      const succeeded = [left, right].filter(
        (res) => res.ok && res.data?.ok === true,
      );
      const rejected = [left, right].filter((res) => !res.ok);
      assert.ok(succeeded.length >= 1, `minimal satu clock-in harus berhasil: ${JSON.stringify([safeResult(left.data), safeResult(right.data)])}`);
      if (succeeded.length === 2) {
        assert.equal(
          left.data.id,
          right.data.id,
          'kedua pemanggil yang berhasil harus mendapat record yang sama',
        );
      } else {
        assert.equal(rejected.length, 1, 'tepat satu pemanggil boleh ditolak');
        assert.match(
          JSON.stringify(rejected[0].data),
          /duplicate key|unique|idx_attendance_one_per_day/i,
          'penolakan harus berasal dari unique index satu absensi per hari',
        );
      }

      const rows = readOnlySql(
        `SELECT count(*)::int AS total FROM public.attendance_records
         WHERE employee_id = '${employeeA1.data.id}';`,
      );
      assert.equal(Number(rows[0].total), 1, 'clock-in paralel tidak boleh membuat record ganda');
    });

    // ── 1. 10 PIN salah paralel pada karyawan non-akun ────────────────────
    await check('karyawan non-akun: 10 PIN salah paralel berhenti di 5 lalu terkunci', async () => {
      const body = { p_employee_id: employeeA2.data.id, p_pin: WRONG_PIN };
      const responses = await Promise.all(
        Array.from({ length: 10 }, () => rpc(jwtA, anon, 'employee_clock_in', body)),
      );
      for (const res of responses) {
        assert.equal(res.ok, true, `RPC harus mengembalikan jsonb, bukan error: ${JSON.stringify(safeResult(res.data))}`);
      }
      const counts = countReasons(responses.map((res) => res.data));
      console.log(`  hasil: ${JSON.stringify(counts)}`);
      assert.equal(counts.ok, 0, 'tidak boleh ada PIN salah yang lolos');
      assert.equal(counts.wrong_pin, 5, 'tepat 5 percobaan salah dihitung');
      assert.equal(counts.locked, 5, 'percobaan berikutnya harus melihat status terkunci');
      assert.equal(counts.no_pin, 0);
      assert.equal(counts.other, 0);

      const rows = readOnlySql(
        `SELECT pin_failed_count, pin_locked_until
         FROM public.employees WHERE id = '${employeeA2.data.id}';`,
      );
      assert.equal(Number(rows[0].pin_failed_count), 5, 'hitungan akhir harus 5');
      assert.ok(rows[0].pin_locked_until, 'pin_locked_until harus terisi');
    });

    // ── 3a. PIN benar saat terkunci ditolak (karyawan non-akun) ───────────
    await check('karyawan non-akun: PIN benar saat terkunci ditolak', async () => {
      const res = await rpc(jwtA, anon, 'employee_clock_in', {
        p_employee_id: employeeA2.data.id,
        p_pin: PIN_EMPLOYEE,
      });
      assert.equal(res.ok, true, JSON.stringify(safeResult(res.data)));
      assert.equal(res.data.ok, false, 'PIN benar tidak boleh lolos saat terkunci');
      assert.equal(res.data.reason, 'locked');
      assert.ok(res.data.locked_until, 'locked_until harus dilaporkan');
      const rows = readOnlySql(
        `SELECT count(*)::int AS total FROM public.attendance_records
         WHERE employee_id = '${employeeA2.data.id}';`,
      );
      assert.equal(Number(rows[0].total), 0, 'tidak boleh ada absensi saat terkunci');
    });

    // ── 2. 10 PIN salah paralel pada akun email ────────────────────────────
    await check('akun email: 10 PIN salah paralel berhenti di 5 lalu terkunci', async () => {
      const created = await rpc(jwtA, anon, 'set_my_pin', { p_new_pin: PIN_OWNER_A });
      assert.equal(created.ok, true, JSON.stringify(created.data));

      const responses = await Promise.all(
        Array.from({ length: 10 }, () =>
          rpc(jwtA, anon, 'verify_my_pin', { p_pin: WRONG_PIN })),
      );
      for (const res of responses) {
        assert.equal(res.ok, true, `RPC harus mengembalikan jsonb, bukan error: ${JSON.stringify(safeResult(res.data))}`);
      }
      const counts = countReasons(responses.map((res) => res.data));
      console.log(`  hasil: ${JSON.stringify(counts)}`);
      assert.equal(counts.ok, 0, 'tidak boleh ada PIN salah yang lolos');
      assert.equal(counts.wrong_pin, 5, 'tepat 5 percobaan salah dihitung');
      assert.equal(counts.locked, 5, 'percobaan berikutnya harus melihat status terkunci');
      assert.equal(counts.other, 0);

      const rows = readOnlySql(
        `SELECT failed_count, locked_until FROM public.user_pins
         WHERE user_id = '${ownerA}';`,
      );
      assert.equal(Number(rows[0].failed_count), 5, 'hitungan akhir harus 5');
      assert.ok(rows[0].locked_until, 'locked_until harus terisi');
    });

    // ── 3b. PIN benar saat terkunci ditolak (akun email) ──────────────────
    await check('akun email: PIN benar saat terkunci ditolak', async () => {
      const res = await rpc(jwtA, anon, 'verify_my_pin', { p_pin: PIN_OWNER_A });
      assert.equal(res.ok, true, JSON.stringify(safeResult(res.data)));
      assert.equal(res.data.ok, false, 'PIN benar tidak boleh lolos saat terkunci');
      assert.equal(res.data.reason, 'locked');
      assert.ok(res.data.locked_until, 'locked_until harus dilaporkan');
      const status = await rpc(jwtA, anon, 'get_my_pin_status', {});
      assert.equal(status.ok, true, JSON.stringify(status.data));
      assert.ok(status.data.locked_until, 'status harus melaporkan kunci aktif');
    });

    // ── 4. Bukti PIN sekali pakai dengan dua pemanggil paralel ─────────────
    await check('bukti PIN: dua pemanggil paralel, tepat satu berhasil', async () => {
      const proof = await rpc(jwtB, anon, 'verify_my_pin', {
        p_pin: PIN_OWNER_B,
        p_purpose: 'reset_pin',
      });
      assert.equal(proof.ok, true, JSON.stringify(safeResult(proof.data)));
      assert.equal(proof.data.ok, true, JSON.stringify(safeResult(proof.data)));
      assert.ok(proof.data.proof_id, 'bukti reset_pin harus diterbitkan');

      const [left, right] = await Promise.all([
        rpc(jwtB, anon, 'set_employee_pin', {
          p_employee_id: employeeB1.data.id,
          p_pin: PIN_EMPLOYEE,
        }),
        rpc(jwtB, anon, 'set_employee_pin', {
          p_employee_id: employeeB2.data.id,
          p_pin: PIN_EMPLOYEE,
        }),
      ]);

      const outcomes = [left, right];
      const success = outcomes.filter((res) => res.ok && res.data?.ok === true);
      const denied = outcomes.filter((res) => !res.ok);
      assert.equal(success.length, 1, `tepat satu pemanggil harus berhasil: ${JSON.stringify(outcomes.map((r) => r.status))}`);
      assert.equal(denied.length, 1, 'pemanggil kedua harus ditolak');
      assert.match(
        JSON.stringify(denied[0].data),
        /Verifikasi PIN diperlukan/,
        'penolakan harus karena bukti sudah dipakai',
      );
      assert.equal(success[0].data.must_change, true);

      const rows = readOnlySql(
        `SELECT count(*)::int AS total FROM public.employees
         WHERE organization_id = '${ownerB}'
           AND pin_must_change = TRUE;`,
      );
      assert.equal(
        Number(rows[0].total),
        1,
        'hanya satu karyawan yang boleh menerima PIN dari satu bukti',
      );
    });

    // ── Bukti tidak dapat dipakai ulang setelah habis ─────────────────────
    await check('bukti PIN: pemakaian ulang setelah habis ditolak', async () => {
      await expectRpcError(
        jwtB,
        anon,
        'set_employee_pin',
        { p_employee_id: employeeB1.data.id, p_pin: PIN_EMPLOYEE },
        /Verifikasi PIN diperlukan/,
      );
    });
  } finally {
    if (keepFixture) {
      console.log(`KEEP_FIXTURE=1, data dibiarkan: stores=${fixtureStores.join(',')}`);
    } else if (fixtureStores.length > 0) {
      console.log('Cleanup fixture...');
      await cleanupFixture(adminCall, service, fixtureStores, fixtureOrgs, createdUsers);
      const after = readOnlySql(baselineSql);
      console.log('Sesudah:', JSON.stringify(after[0]));
      assert.deepEqual(after[0], before[0], 'baseline hosted harus kembali seperti semula');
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
