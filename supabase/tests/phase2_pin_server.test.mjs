// PK-06a: PIN per akun di server (PGlite lokal, tanpa hosted).
//
// PGlite tidak membuktikan konkurensi koneksi ganda dan tidak memakai bcrypt
// nyata (shim `crypt` mengembalikan input). Uji ini membuktikan logika,
// hitungan, kunci, bukti sekali pakai, dan kontrak grant. Uji konkurensi nyata
// dilakukan di Fase B (smoke tulis hosted).
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const PIN = '246810';
const OTHER_PIN = '135791';

async function addMember(db, { userId, storeId, role, label }) {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{}'::JSONB) ON CONFLICT (id) DO NOTHING;`,
    [userId, `${label}@example.com`],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email, store_id)
     VALUES ($1, $2, $2, $3) ON CONFLICT (id) DO NOTHING;`,
    [userId, label, storeId],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, $3, TRUE)
     ON CONFLICT (store_id, user_id)
     DO UPDATE SET role = EXCLUDED.role, is_active = TRUE;`,
    [storeId, userId, role],
  );
  return userId;
}

async function createEmployee(db, name, pin) {
  const result = await db.query(
    `SELECT public.create_employee($1, $2) AS employee;`,
    [name, pin],
  );
  return result.rows[0].employee;
}

async function clockIn(db, employeeId, pin) {
  const result = await db.query(
    `SELECT public.employee_clock_in($1, $2) AS record;`,
    [employeeId, pin],
  );
  return result.rows[0].record;
}

async function clockOut(db, employeeId, pin) {
  const result = await db.query(
    `SELECT public.employee_clock_out($1, $2) AS record;`,
    [employeeId, pin],
  );
  return result.rows[0].record;
}

async function pinRow(db, employeeId) {
  const result = await db.query(
    `SELECT pin_failed_count, pin_locked_until, pin_must_change
     FROM public.employees WHERE id = $1;`,
    [employeeId],
  );
  return result.rows[0];
}

async function setClaims(db, claims) {
  await db.exec(
    `SELECT set_config('request.jwt.claims', ${
      claims === null ? 'NULL' : `'${JSON.stringify(claims).replace(/'/g, "''")}'`
    }, false);`,
  );
}

function proofClaims() {
  return {
    amr: [{ method: 'password', timestamp: Math.floor(Date.now() / 1000) }],
  };
}

async function verifyProof(db, pin, purpose) {
  const result = await db.query(
    `SELECT public.verify_my_pin($1, $2) AS result;`,
    [pin, purpose],
  );
  return result.rows[0].result;
}

async function accountStatus(db) {
  const result = await db.query(`SELECT public.get_my_pin_status() AS status;`);
  return result.rows[0].status;
}

// ── Hitungan dan kunci ──────────────────────────────────────────────────────

test('PK-06a hitungan: 5 PIN salah mengunci 15 menit dan percobaan terkunci tidak menambah', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '61' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Budi', PIN);

  for (let i = 1; i <= 5; i += 1) {
    const result = await clockIn(db, employee.id, '000000');
    assert.equal(result.ok, false);
    assert.equal(result.reason, 'wrong_pin');
    assert.equal(result.remaining_attempts, 5 - i);
  }

  const locked = await pinRow(db, employee.id);
  assert.equal(locked.pin_failed_count, 5);
  assert.ok(locked.pin_locked_until);

  const sixth = await clockIn(db, employee.id, '000000');
  assert.equal(sixth.reason, 'locked');
  assert.equal(sixth.remaining_attempts, 0);
  assert.ok(sixth.locked_until);

  const afterLocked = await pinRow(db, employee.id);
  assert.equal(afterLocked.pin_failed_count, 5);
});

test('PK-06a hitungan: PIN benar saat terkunci tetap ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '62' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Sari', PIN);

  for (let i = 0; i < 5; i += 1) {
    await clockIn(db, employee.id, '000000');
  }

  const correct = await clockIn(db, employee.id, PIN);
  assert.equal(correct.ok, false);
  assert.equal(correct.reason, 'locked');
});

test('PK-06a hitungan: kunci lewat memulai hitungan dari nol', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '63' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Andi', PIN);
  for (let i = 0; i < 5; i += 1) {
    await clockIn(db, employee.id, '000000');
  }

  await db.query(
    `UPDATE public.employees SET pin_locked_until = now() - INTERVAL '1 second'
     WHERE id = $1;`,
    [employee.id],
  );

  const afterExpiry = await clockIn(db, employee.id, '000000');
  assert.equal(afterExpiry.ok, false);
  assert.equal(afterExpiry.reason, 'wrong_pin');
  assert.equal(afterExpiry.remaining_attempts, 4);
});

test('PK-06a hitungan: PIN benar mereset hitungan', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '64' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Rina', PIN);

  await clockIn(db, employee.id, '000000');
  await clockIn(db, employee.id, '000000');
  assert.equal((await pinRow(db, employee.id)).pin_failed_count, 2);

  const ok = await clockIn(db, employee.id, PIN);
  assert.equal(ok.ok, true);
  assert.equal((await pinRow(db, employee.id)).pin_failed_count, 0);
});

test('PK-06a hitungan: PIN salah tersimpan meski fungsi mengembalikan hasil biasa', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '65' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Joko', PIN);

  const result = await clockIn(db, employee.id, '999999');
  assert.equal(result.ok, false);
  assert.equal(result.reason, 'wrong_pin');
  assert.equal(result.remaining_attempts, 4);

  const stored = await pinRow(db, employee.id);
  assert.equal(stored.pin_failed_count, 1);
});

test('PK-06a hitungan: 10 percobaan salah paralel berhenti di batas kunci', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '66' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Dewi', PIN);

  const results = await Promise.all(
    Array.from({ length: 10 }, () => clockIn(db, employee.id, '000000')),
  );
  const wrong = results.filter((r) => r.reason === 'wrong_pin').length;
  const locked = results.filter((r) => r.reason === 'locked').length;
  assert.equal(wrong + locked, 10);

  const stored = await pinRow(db, employee.id);
  assert.equal(stored.pin_failed_count, 5);
  assert.ok(stored.pin_locked_until);
  assert.equal(wrong, 5);
});

// ── Format PIN ──────────────────────────────────────────────────────────────

test('PK-06a format: PIN selain 6 digit ditolak di semua RPC', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '67' });

  await actAs(db, a.owner);

  await expectError(
    () => createEmployee(db, 'Pendek', '1234'),
    /PIN harus 6 digit angka/,
  );
  await expectError(
    () => db.query(`SELECT public.set_employee_pin($1, $2);`, [a.owner, '1234']),
    /PIN harus 6 digit angka/,
  );
  await expectError(
    () => db.query(`SELECT public.set_my_pin($1);`, ['12a456']),
    /PIN harus 6 digit angka/,
  );
  await expectError(
    () => db.query(`SELECT public.change_my_pin($1, $2);`, [PIN, '1234567']),
    /PIN harus 6 digit angka/,
  );
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, '123']),
    /PIN harus 6 digit angka/,
  );
  await expectError(
    () => db.query(`SELECT public.recover_my_pin($1);`, ['12345']),
    /PIN harus 6 digit angka/,
  );
});

// ── PIN akun ────────────────────────────────────────────────────────────────

test('PK-06a akun: status, buat PIN sekali, ganti PIN, hash tidak pernah kembali', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '68' });

  await actAs(db, a.owner);

  const initial = await accountStatus(db);
  assert.deepEqual(initial, {
    has_pin: false,
    must_change: false,
    locked_until: null,
  });

  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  const created = await accountStatus(db);
  assert.equal(created.has_pin, true);
  assert.equal(created.must_change, false);

  await expectError(
    () => db.query(`SELECT public.set_my_pin($1);`, [OTHER_PIN]),
    /PIN sudah ada/,
  );

  const wrongOld = await db.query(
    `SELECT public.change_my_pin($1, $2) AS result;`,
    ['000000', OTHER_PIN],
  );
  assert.equal(wrongOld.rows[0].result.ok, false);
  assert.equal(wrongOld.rows[0].result.reason, 'wrong_pin');
  assert.equal(wrongOld.rows[0].result.remaining_attempts, 4);

  const changed = await db.query(
    `SELECT public.change_my_pin($1, $2) AS result;`,
    [PIN, OTHER_PIN],
  );
  assert.equal(changed.rows[0].result.ok, true);

  const status = await db.query(`SELECT public.get_my_pin_status() AS status;`);
  assert.ok(!JSON.stringify(status.rows[0]).includes(OTHER_PIN));
});

test('PK-06a akun: verify_my_pin tanpa purpose tidak menerbitkan bukti', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '69' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);

  const result = await db.query(
    `SELECT public.verify_my_pin($1, NULL) AS result;`,
    [PIN],
  );
  assert.equal(result.rows[0].result.ok, true);
  assert.equal(result.rows[0].result.proof_id, undefined);

  const wrong = await db.query(
    `SELECT public.verify_my_pin($1, 'reset_pin') AS result;`,
    ['000000'],
  );
  assert.equal(wrong.rows[0].result.ok, false);
  assert.equal(wrong.rows[0].result.proof_id, undefined);
});

test('PK-06a akun: purpose di luar daftar putih ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '6a' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);

  await expectError(
    () => db.query(`SELECT public.verify_my_pin($1, 'buka_pintu');`, [PIN]),
    /Tujuan verifikasi PIN tidak dikenal/,
  );
});

// ── Bukti PIN ───────────────────────────────────────────────────────────────

test('PK-06a bukti: sekali pakai', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '6b' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);

  const proof = await verifyProof(db, PIN, 'reset_pin');
  assert.equal(proof.ok, true);
  assert.ok(proof.proof_id);

  await db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, OTHER_PIN]);

  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, OTHER_PIN]),
    /Verifikasi PIN diperlukan/,
  );
});

test('PK-06a bukti: kedaluwarsa ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '6c' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  const proof = await verifyProof(db, PIN, 'reset_pin');

  await db.query(
    `UPDATE public.pin_proofs SET expires_at = now() - INTERVAL '1 second'
     WHERE id = $1;`,
    [proof.proof_id],
  );

  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, OTHER_PIN]),
    /Verifikasi PIN diperlukan/,
  );
});

test('PK-06a bukti: tujuan berbeda dan milik pengguna lain ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '6d' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);

  await verifyProof(db, PIN, 'close_shift');
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, OTHER_PIN]),
    /Verifikasi PIN diperlukan/,
  );

  await verifyProof(db, PIN, 'reset_pin');
  await actAs(db, a.manager);
  await db.query(`SELECT public.set_my_pin($1);`, [OTHER_PIN]);

  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, PIN]),
    /Verifikasi PIN diperlukan/,
  );
});

// ── Pemulihan PIN akun ──────────────────────────────────────────────────────

test('PK-06a pemulihan: wajib klaim amr password dalam 15 menit', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '6e' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);

  await setClaims(db, null);
  await expectError(
    () => db.query(`SELECT public.recover_my_pin($1);`, [OTHER_PIN]),
    /Masuk ulang dengan kata sandi/,
  );

  await setClaims(db, {
    amr: [
      {
        method: 'password',
        timestamp: Math.floor(Date.now() / 1000) - 16 * 60,
      },
    ],
  });
  await expectError(
    () => db.query(`SELECT public.recover_my_pin($1);`, [OTHER_PIN]),
    /Masuk ulang dengan kata sandi/,
  );

  await setClaims(db, {
    amr: [{ method: 'otp', timestamp: Math.floor(Date.now() / 1000) }],
  });
  await expectError(
    () => db.query(`SELECT public.recover_my_pin($1);`, [OTHER_PIN]),
    /Masuk ulang dengan kata sandi/,
  );

  await setClaims(db, proofClaims());
  const recovered = await db.query(
    `SELECT public.recover_my_pin($1) AS result;`,
    [OTHER_PIN],
  );
  assert.equal(recovered.rows[0].result.ok, true);

  const status = await accountStatus(db);
  assert.equal(status.has_pin, true);
  assert.equal(status.must_change, false);

  const verified = await db.query(
    `SELECT public.verify_my_pin($1, NULL) AS result;`,
    [OTHER_PIN],
  );
  assert.equal(verified.rows[0].result.ok, true);
});

// ── Reset PIN pengguna oleh peran ───────────────────────────────────────────

test('PK-06a reset: Pemilik mereset Kasir, hasil must_change dan tercatat', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '6f' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  await verifyProof(db, PIN, 'reset_pin');

  const result = await db.query(
    `SELECT public.reset_user_pin($1, $2) AS result;`,
    [a.cashier, OTHER_PIN],
  );
  assert.equal(result.rows[0].result.ok, true);
  assert.equal(result.rows[0].result.must_change, true);

  const stored = await db.query(
    `SELECT must_change, failed_count, locked_until FROM public.user_pins
     WHERE user_id = $1;`,
    [a.cashier],
  );
  assert.equal(stored.rows[0].must_change, true);
  assert.equal(stored.rows[0].failed_count, 0);
  assert.equal(stored.rows[0].locked_until, null);

  const log = await db.query(
    `SELECT actor_id, action, target_id, detail::text AS detail
     FROM public.store_activity_log
     WHERE action = 'reset_user_pin' AND target_id = $1;`,
    [a.cashier],
  );
  assert.equal(log.rows.length, 1);
  assert.equal(log.rows[0].actor_id, a.owner);
  assert.ok(!log.rows[0].detail.includes(OTHER_PIN));

  await actAs(db, a.cashier);
  const status = await accountStatus(db);
  assert.equal(status.must_change, true);
});

test('PK-06a reset: batas peran Manajer dan larangan reset Pemilik', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '70' });
  const manager2 = await addMember(db, {
    userId: '00000000-0000-0000-0000-000000000177',
    storeId: a.store,
    role: 'manager',
    label: 'manager-dua',
  });

  await actAs(db, a.manager);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  await verifyProof(db, PIN, 'reset_pin');
  await db.query(`SELECT public.reset_user_pin($1, $2);`, [a.warehouse, OTHER_PIN]);

  const staffReset = await db.query(
    `SELECT must_change FROM public.user_pins WHERE user_id = $1;`,
    [a.warehouse],
  );
  assert.equal(staffReset.rows[0].must_change, true);

  await verifyProof(db, PIN, 'reset_pin');
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [manager2, OTHER_PIN]),
    /Tidak berwenang mereset PIN/,
  );

  await verifyProof(db, PIN, 'reset_pin');
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.owner, OTHER_PIN]),
    /PIN Pemilik hanya dapat dipulihkan sendiri/,
  );

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  await verifyProof(db, PIN, 'reset_pin');
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.owner, OTHER_PIN]),
    /Gunakan ganti PIN untuk akun sendiri/,
  );
});

test('PK-06a reset: tanpa bukti, pengguna lain, dan anon ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '71' });
  const b = await seedStore(db, { suffix: '72' });

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, OTHER_PIN]),
    /Verifikasi PIN diperlukan/,
  );

  await verifyProof(db, PIN, 'reset_pin');
  await expectError(
    () => db.query(`SELECT public.reset_user_pin($1, $2);`, [b.cashier, OTHER_PIN]),
    /bukan anggota toko ini/,
  );

  await db.exec(`SET ROLE anon;`);
  try {
    await expectError(
      () => db.query(`SELECT public.get_my_pin_status();`),
      /permission denied/,
    );
  } finally {
    await db.exec(`RESET ROLE;`);
  }
});

// ── PIN karyawan tanpa akun ─────────────────────────────────────────────────

test('PK-06a karyawan: set PIN butuh bukti, PIN baru wajib 6 digit', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '73' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Maya', PIN);

  await expectError(
    () =>
      db.query(`SELECT public.set_employee_pin($1, $2);`, [
        employee.id,
        OTHER_PIN,
      ]),
    /Verifikasi PIN diperlukan/,
  );

  await db.query(`SELECT public.set_my_pin($1);`, [PIN]);
  await expectError(
    () =>
      db.query(`SELECT public.set_employee_pin($1, $2);`, [
        employee.id,
        OTHER_PIN,
      ]),
    /Verifikasi PIN diperlukan/,
  );

  await verifyProof(db, PIN, 'reset_pin');
  const result = await db.query(
    `SELECT public.set_employee_pin($1, $2) AS result;`,
    [employee.id, OTHER_PIN],
  );
  assert.equal(result.rows[0].result.must_change, true);

  const stored = await pinRow(db, employee.id);
  assert.equal(stored.pin_must_change, true);
  assert.equal(stored.pin_failed_count, 0);

  const record = await clockIn(db, employee.id, OTHER_PIN);
  assert.equal(record.ok, true);
  assert.equal(record.employee_id, employee.id);
});

test('PK-06a karyawan: clock-in/out PIN benar, salah, terkunci', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '74' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Fajar', PIN);

  const wrong = await clockIn(db, employee.id, '000000');
  assert.equal(wrong.ok, false);
  const count = await db.query(
    `SELECT count(*)::int AS total FROM public.attendance_records
     WHERE employee_id = $1;`,
    [employee.id],
  );
  assert.equal(count.rows[0].total, 0);

  const entered = await clockIn(db, employee.id, PIN);
  assert.equal(entered.ok, true);

  const closed = await clockOut(db, employee.id, PIN);
  assert.equal(closed.ok, true);
  assert.ok(closed.clock_out);

  await expectError(() => clockOut(db, employee.id, PIN), /sudah clock out/);

  for (let i = 0; i < 5; i += 1) {
    await clockIn(db, employee.id, '000000');
  }
  const locked = await clockIn(db, employee.id, PIN);
  assert.equal(locked.ok, false);
  assert.equal(locked.reason, 'locked');
});

test('PK-06a karyawan: signature lama dan verify tanpa hitungan hilang', async () => {
  const { db } = await createPhase2Database();

  const signatures = await db.query(`
    SELECT p.oid::regprocedure::text AS signature,
           pg_get_function_identity_arguments(p.oid) AS args
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'employee_clock_in', 'employee_clock_out', 'verify_employee_pin',
        'set_employee_pin'
      );
  `);
  const byName = {};
  for (const row of signatures.rows) {
    (byName[row.signature.split('(')[0]] ??= []).push(row.args);
  }
  assert.deepEqual(byName.employee_clock_in, ['p_employee_id uuid, p_pin text']);
  assert.deepEqual(byName.employee_clock_out, ['p_employee_id uuid, p_pin text']);
  assert.deepEqual(byName.set_employee_pin, ['p_employee_id uuid, p_pin text']);
  assert.equal(byName.verify_employee_pin, undefined);
});

test('PK-06a karyawan: isolasi toko dan karyawan nonaktif', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '75' });
  const b = await seedStore(db, { suffix: '76' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Eko', PIN);

  await actAs(db, b.owner);
  await expectError(
    () => clockIn(db, employee.id, PIN),
    /ditemukan|nonaktif/,
  );

  await actAs(db, a.owner);
  await db.query(
    `UPDATE public.employees SET is_active = FALSE WHERE id = $1;`,
    [employee.id],
  );
  await expectError(() => clockIn(db, employee.id, PIN), /nonaktif/);
});

// ── Grant dan replay ────────────────────────────────────────────────────────

test('PK-06a grant: tabel PIN dan kolom baru tertutup dari klien', async () => {
  const { db } = await createPhase2Database();

  const grants = await db.query(`
    SELECT
      has_table_privilege('anon', 'public.user_pins', 'SELECT') AS anon_user_pins,
      has_table_privilege('authenticated', 'public.user_pins', 'SELECT') AS auth_user_pins,
      has_table_privilege('authenticated', 'public.user_pins', 'INSERT') AS auth_user_pins_insert,
      has_table_privilege('anon', 'public.pin_proofs', 'SELECT') AS anon_pin_proofs,
      has_table_privilege('authenticated', 'public.pin_proofs', 'SELECT') AS auth_pin_proofs,
      has_table_privilege('authenticated', 'public.pin_proofs', 'UPDATE') AS auth_pin_proofs_update,
      has_column_privilege('authenticated', 'public.employees', 'pin_failed_count', 'SELECT') AS c_failed_select,
      has_column_privilege('authenticated', 'public.employees', 'pin_failed_count', 'UPDATE') AS c_failed_update,
      has_column_privilege('authenticated', 'public.employees', 'pin_locked_until', 'SELECT') AS c_locked_select,
      has_column_privilege('authenticated', 'public.employees', 'pin_must_change', 'SELECT') AS c_must_select,
      has_column_privilege('authenticated', 'public.employees', 'name', 'SELECT') AS safe_name;
  `);
  const row = grants.rows[0];
  assert.equal(row.anon_user_pins, false);
  assert.equal(row.auth_user_pins, false);
  assert.equal(row.auth_user_pins_insert, false);
  assert.equal(row.anon_pin_proofs, false);
  assert.equal(row.auth_pin_proofs, false);
  assert.equal(row.auth_pin_proofs_update, false);
  assert.equal(row.c_failed_select, false);
  assert.equal(row.c_failed_update, false);
  assert.equal(row.c_locked_select, false);
  assert.equal(row.c_must_select, false);
  assert.equal(row.safe_name, true);
});

test('PK-06a replay: migration dapat dijalankan dua kali tanpa error', async () => {
  const { readFile } = await import('node:fs/promises');
  const { db } = await createPhase2Database();
  const sql = await readFile(
    new URL(
      '../migrations/20261116000000_phase2_12_pin_server_side.sql',
      import.meta.url,
    ),
    'utf8',
  );
  await db.exec(sql);
});
