// H1: PIN bawaan 123456 (PGlite lokal, tanpa hosted).
//
// PGlite tidak memakai bcrypt nyata: shim `crypt` mengembalikan input, jadi
// hash di test sama dengan PIN. Uji ini membuktikan aturan dan penanda, bukan
// kekuatan hash. Verifikasi hosted ada di Fase B.
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  grantPinProof,
  seedPin,
  seedStore,
} from './phase2_helpers.mjs';

const DEFAULT_PIN = '123456';
const TYPED_PIN = '246810';
const WEAK_PINS = [
  '123456', '000000', '111111', '012345', '456789', '987654', '543210',
];

async function seedUser(db, id, { storeId, role = 'staff', name = 'Pengguna' }) {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{}'::JSONB) ON CONFLICT (id) DO NOTHING;`,
    [id, `${id}@example.com`],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email, store_id)
     VALUES ($1, $2, $3, $4) ON CONFLICT (id) DO UPDATE
     SET store_id = EXCLUDED.store_id;`,
    [id, name, `${id}@example.com`, storeId],
  );
  if (role !== 'owner') {
    await db.query(
      `INSERT INTO public.store_members (store_id, user_id, role, is_active)
       VALUES ($1, $2, $3, TRUE)
       ON CONFLICT (store_id, user_id) DO UPDATE
       SET role = EXCLUDED.role, is_active = TRUE;`,
      [storeId, id, role],
    );
  }
}

async function createAccount(db, {
  actorId,
  storeId,
  employeeId,
  authUserId,
  pin,
  isDefault,
}) {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{}'::JSONB) ON CONFLICT (id) DO NOTHING;`,
    [authUserId, `${authUserId}@etoong.internal`],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email)
     VALUES ($1, $2, $3) ON CONFLICT (id) DO NOTHING;`,
    [authUserId, `Karyawan ${employeeId.slice(-2)}`, `${authUserId}@etoong.internal`],
  );
  const result = await db.query(
    `SELECT public.create_employee_account(
       $1, $2, $3, $4, $5, $6, $7, $8
     ) AS payload;`,
    [actorId, storeId, 'Karyawan Baru', 'cashier', employeeId, authUserId, pin, isDefault],
  );
  return result.rows[0].payload;
}

async function verifyProof(db, userId, pin, purpose) {
  await actAs(db, userId);
  const result = await db.query(
    `SELECT public.verify_my_pin($1, $2) AS payload;`,
    [pin, purpose],
  );
  return result.rows[0].payload;
}

async function pinStatus(db, userId) {
  await actAs(db, userId);
  const result = await db.query(
    `SELECT public.get_my_pin_status() AS payload;`,
  );
  return result.rows[0].payload;
}

async function accountPin(db, userId) {
  const result = await db.query(
    `SELECT pin_hash, must_change, is_default
     FROM public.user_pins WHERE user_id = $1;`,
    [userId],
  );
  return result.rows[0];
}

async function checkPin(db, userId, pin) {
  const result = await db.query(
    `SELECT public.private_check_pin('account', $1, $2) AS payload;`,
    [userId, pin],
  );
  return result.rows[0].payload;
}

async function clockIn(db, employeeId, pin) {
  const result = await db.query(
    `SELECT public.employee_clock_in($1, $2) AS payload;`,
    [employeeId, pin],
  );
  return result.rows[0].payload;
}

async function setAmrPassword(db) {
  const claims = {
    amr: [{ method: 'password', timestamp: Math.floor(Date.now() / 1000) }],
  };
  await db.query(
    `SELECT set_config('request.jwt.claims', $1, false);`,
    [JSON.stringify(claims)],
  );
}

async function seedAuthUser(db, authUserId, name = 'Karyawan Uji') {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), '{}'::JSONB) ON CONFLICT (id) DO NOTHING;`,
    [authUserId, `${authUserId}@etoong.internal`],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email)
     VALUES ($1, $2, $3) ON CONFLICT (id) DO NOTHING;`,
    [authUserId, name, `${authUserId}@etoong.internal`],
  );
}

test('H1.T3 karyawan baru tanpa PIN: 123456, must_change salah, is_default benar', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '71' });
  const authId = '31000000-0000-0000-0000-000000000071';
  const employeeId = '30000000-0000-0000-0000-000000000071';

  await grantPinProof(db, a.owner, 'reset_pin');
  const result = await createAccount(db, {
    actorId: a.owner,
    storeId: a.store,
    employeeId,
    authUserId: authId,
    pin: DEFAULT_PIN,
    isDefault: true,
  });
  assert.equal(result.must_change_pin, false);

  const stored = await accountPin(db, authId);
  assert.equal(stored.must_change, false);
  assert.equal(stored.is_default, true);

  const status = await pinStatus(db, authId);
  assert.equal(status.must_change, false);
  assert.equal(status.is_default, true);

  const verified = await verifyProof(db, authId, DEFAULT_PIN, null);
  assert.equal(verified.ok, true);
});

test('H1.T3 karyawan baru dengan PIN ketikan Owner: must_change salah', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '72' });
  const authId = '31000000-0000-0000-0000-000000000072';
  const employeeId = '30000000-0000-0000-0000-000000000072';

  await grantPinProof(db, a.owner, 'reset_pin');
  await createAccount(db, {
    actorId: a.owner,
    storeId: a.store,
    employeeId,
    authUserId: authId,
    pin: TYPED_PIN,
    isDefault: false,
  });

  const stored = await accountPin(db, authId);
  assert.equal(stored.must_change, false);
  assert.equal(stored.is_default, false);

  const status = await pinStatus(db, authId);
  assert.equal(status.must_change, false);
  assert.equal(status.is_default, false);
  assert.equal((await checkPin(db, authId, TYPED_PIN)).ok, true);
});

test('H1.T2 setiap pola PIN lemah ditolak saat memilih PIN baru', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '73' });
  const authId = '31000000-0000-0000-0000-000000000073';
  await seedUser(db, authId, { storeId: a.store, role: 'cashier' });

  await actAs(db, authId);
  for (const pin of WEAK_PINS) {
    const error = await expectError(
      () => db.query(`SELECT public.set_my_pin($1);`, [pin]),
      /terlalu mudah/i,
    );
    assert.equal(error.code, '23514');
  }

  await db.query(`SELECT public.set_my_pin($1);`, [TYPED_PIN]);
  const stored = await accountPin(db, authId);
  assert.equal(stored.is_default, false);
  assert.equal(stored.must_change, false);
});

test('H1.T2 ganti dan pulihkan PIN menolak PIN lemah', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '74' });
  const authId = '31000000-0000-0000-0000-000000000074';
  await seedUser(db, authId, { storeId: a.store, role: 'cashier' });
  await seedPin(db, authId, TYPED_PIN);

  await actAs(db, authId);
  await expectError(
    () => db.query(`SELECT public.change_my_pin($1, '111111');`, [TYPED_PIN]),
    /terlalu mudah/i,
  );

  await setAmrPassword(db);
  await expectError(
    () => db.query(`SELECT public.recover_my_pin('123456');`),
    /terlalu mudah/i,
  );
});

test('H1.T2 create_employee menolak PIN lemah dan memakai 123456 bila kosong', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '75' });

  await actAs(db, a.owner);
  const error = await expectError(
    () => db.query(`SELECT public.create_employee('Lemah', '123456');`),
    /terlalu mudah/i,
  );
  assert.equal(error.code, '23514');

  const created = await db.query(
    `SELECT public.create_employee('Bawaan', NULL) AS payload;`,
  );
  const employee = created.rows[0].payload;
  assert.equal((await clockIn(db, employee.id, DEFAULT_PIN)).ok, true);
  assert.equal((await clockIn(db, employee.id, TYPED_PIN)).ok, false);
});

test('H1.T3 ganti PIN mematikan is_default', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '76' });
  const authId = '31000000-0000-0000-0000-000000000076';
  await seedUser(db, authId, { storeId: a.store, role: 'cashier' });
  await seedPin(db, authId, DEFAULT_PIN);
  await db.query(
    `UPDATE public.user_pins SET is_default = TRUE, must_change = FALSE
     WHERE user_id = $1;`,
    [authId],
  );

  await actAs(db, authId);
  await db.query(
    `SELECT public.change_my_pin($1, $2);`,
    [DEFAULT_PIN, TYPED_PIN],
  );

  const stored = await accountPin(db, authId);
  assert.equal(stored.is_default, false);
  assert.equal(stored.must_change, false);
  assert.equal((await checkPin(db, authId, TYPED_PIN)).ok, true);
});

test('H1.T5 reset akun: PIN kosong, must_change benar, is_default benar', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '77' });
  await seedPin(db, a.cashier, TYPED_PIN);
  await seedPin(db, a.owner, TYPED_PIN);

  const proof = await verifyProof(db, a.owner, TYPED_PIN, 'reset_pin');
  assert.equal(proof.ok, true);
  await db.query(
    `SELECT public.reset_user_pin($1, NULL);`,
    [a.cashier],
  );

  const stored = await accountPin(db, a.cashier);
  assert.equal(stored.pin_hash, DEFAULT_PIN);
  assert.equal(stored.must_change, true);
  assert.equal(stored.is_default, true);

  const status = await pinStatus(db, a.cashier);
  assert.equal(status.must_change, true);
  assert.equal(status.is_default, true);
  assert.equal((await checkPin(db, a.cashier, '999999')).ok, false);
});

test('H1.T5 reset karyawan tanpa akun: PIN kosong menjadi 123456 dan wajib ganti', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '78' });
  await seedPin(db, a.owner, TYPED_PIN);

  await actAs(db, a.owner);
  const created = await db.query(
    `SELECT public.create_employee('Budi', $1) AS payload;`,
    [TYPED_PIN],
  );
  const employee = created.rows[0].payload;

  await verifyProof(db, a.owner, TYPED_PIN, 'reset_pin');
  const result = await db.query(
    `SELECT public.set_employee_pin($1, '') AS payload;`,
    [employee.id],
  );
  assert.equal(result.rows[0].payload.is_default, true);

  const stored = await db.query(
    `SELECT pin_hash, pin_must_change FROM public.employees WHERE id = $1;`,
    [employee.id],
  );
  assert.equal(stored.rows[0].pin_hash, DEFAULT_PIN);
  assert.equal(stored.rows[0].pin_must_change, true);
  assert.equal((await clockIn(db, employee.id, DEFAULT_PIN)).ok, true);
  assert.equal((await clockIn(db, employee.id, '999999')).ok, false);
});

test('H1.T5 reset_user_pin NULL dan string kosong memakai 123456', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '83' });
  await seedPin(db, a.cashier, TYPED_PIN);

  await actAs(db, a.owner);
  for (const pin of [null, '']) {
    await grantPinProof(db, a.owner, 'reset_pin');
    await db.query(
      `SELECT public.reset_user_pin($1, $2);`,
      [a.cashier, pin],
    );
    const stored = await accountPin(db, a.cashier);
    assert.equal(stored.pin_hash, DEFAULT_PIN);
    assert.equal(stored.must_change, true);
    assert.equal(stored.is_default, true);
  }

  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'reset_user_pin'
     ORDER BY created_at DESC LIMIT 1;`,
    [a.store],
  );
  assert.equal(log.rows[0].detail.is_default, true);
});

test('H1.T5 reset_user_pin dengan PIN kuat memakai PIN itu', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '84' });
  const strongPin = '864209';
  await seedPin(db, a.cashier, TYPED_PIN);

  await actAs(db, a.owner);
  await grantPinProof(db, a.owner, 'reset_pin');
  const result = await db.query(
    `SELECT public.reset_user_pin($1, $2) AS payload;`,
    [a.cashier, strongPin],
  );
  assert.equal(result.rows[0].payload.is_default, false);

  const stored = await accountPin(db, a.cashier);
  assert.equal(stored.pin_hash, strongPin);
  assert.equal(stored.must_change, true);
  assert.equal(stored.is_default, false);
  assert.equal((await checkPin(db, a.cashier, strongPin)).ok, true);

  const status = await pinStatus(db, a.cashier);
  assert.equal(status.must_change, true);
  assert.equal(status.is_default, false);

  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'reset_user_pin'
     ORDER BY created_at DESC LIMIT 1;`,
    [a.store],
  );
  assert.equal(log.rows[0].detail.is_default, false);
});

test('H1.T5 reset_user_pin menolak PIN lemah atau bukan 6 digit', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '85' });

  await actAs(db, a.owner);
  await grantPinProof(db, a.owner, 'reset_pin');
  for (const [pin, message] of [['123456', /terlalu mudah/i], ['86420', /6 digit/i]]) {
    const error = await expectError(
      () => db.query(`SELECT public.reset_user_pin($1, $2);`, [a.cashier, pin]),
      message,
    );
    assert.equal(error.code, '23514');
  }
});

test('H1.T5 set_employee_pin menolak PIN lemah atau bukan 6 digit', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '87' });
  await actAs(db, a.owner);
  const created = await db.query(
    `SELECT public.create_employee('Lemah', $1) AS payload;`,
    [TYPED_PIN],
  );
  const employee = created.rows[0].payload;

  await grantPinProof(db, a.owner, 'reset_pin');
  for (const [pin, message] of [['000000', /terlalu mudah/i], ['86420', /6 digit/i]]) {
    const error = await expectError(
      () => db.query(`SELECT public.set_employee_pin($1, $2);`, [employee.id, pin]),
      message,
    );
    assert.equal(error.code, '23514');
  }
});

test('H1.T5 set_employee_pin memakai PIN kuat dan mencatat is_default salah', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '88' });
  await actAs(db, a.owner);
  const created = await db.query(
    `SELECT public.create_employee('Budi', $1) AS payload;`,
    [TYPED_PIN],
  );
  const { id } = created.rows[0].payload;

  await grantPinProof(db, a.owner, 'reset_pin');
  const result = await db.query(
    `SELECT public.set_employee_pin($1, $2) AS payload;`,
    [id, '864209'],
  );
  assert.deepEqual(result.rows[0].payload, { ok: true, must_change: true, is_default: false });
  assert.equal((await clockIn(db, id, '864209')).ok, true);

  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'employee.pin_set' AND target_id = $2;`,
    [a.store, id],
  );
  assert.equal(log.rows[0].detail.is_default, false);
});

test('Edge lama: named notation tanpa p_is_default tetap berhasil', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '86' });
  const authId = '31000000-0000-0000-0000-000000000086';
  const employeeId = '30000000-0000-0000-0000-000000000086';
  await seedAuthUser(db, authId);

  await grantPinProof(db, a.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  const created = await db.query(
    `SELECT public.create_employee_account(
       p_actor => $1,
       p_store_id => $2,
       p_name => 'Tanpa Penanda',
       p_role => 'cashier',
       p_employee_id => $3,
       p_auth_user_id => $4,
       p_initial_pin_hash => $5
     ) AS payload;`,
    [a.owner, a.store, employeeId, authId, 'hashed-lama'],
  );
  await db.exec('RESET ROLE;');
  assert.equal(created.rows[0].payload.employee_id, employeeId);
  const { rows: [details] } = await db.query(`
    SELECT position, phone, employee_number, contact_email
    FROM public.employees WHERE id = $1`, [employeeId]);
  assert.deepEqual(
    [details.position, details.phone, details.contact_email],
    [null, null, null],
  );
  assert.match(details.employee_number, /^TO[0-9]{2}0001$/);
  const stored = await accountPin(db, authId);
  assert.equal(stored.pin_hash, 'hashed-lama');
  assert.equal(stored.must_change, false);
  assert.equal(stored.is_default, false);

  const linkAuthId = '31000000-0000-0000-0000-000000000087';
  await seedAuthUser(db, linkAuthId);
  await actAs(db, a.owner);
  const legacy = await db.query(
    `SELECT public.create_employee('Lama', $1) AS payload;`,
    [TYPED_PIN],
  );
  await grantPinProof(db, a.owner, 'reset_pin');
  await db.exec('SET ROLE service_role;');
  const linked = await db.query(
    `SELECT public.link_employee_account(
       p_actor => $1,
       p_employee_id => $2,
       p_auth_user_id => $3,
       p_pin_hash => $4,
       p_store_id => $5
     ) AS payload;`,
    [a.owner, legacy.rows[0].payload.id, linkAuthId, 'hashed-taut', a.store],
  );
  await db.exec('RESET ROLE;');
  assert.equal(linked.rows[0].payload.linked, true);
  const linkedPin = await accountPin(db, linkAuthId);
  assert.equal(linkedPin.pin_hash, 'hashed-taut');
  assert.equal(linkedPin.must_change, false);
  assert.equal(linkedPin.is_default, false);
});

async function ensureOwnerPin(db) {
  const { rows: [{ payload }] } = await db.query(
    `SELECT public.ensure_owner_default_pin() AS payload;`,
  );
  return payload;
}

async function defaultPinLogs(db, storeId) {
  const { rows } = await db.query(
    `SELECT actor_id, target_type, target_id FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'pin.default_created';`,
    [storeId],
  );
  return rows;
}

test('H1.T4 Owner dengan hash kosong mendapat PIN bawaan', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '90' });
  await db.query(
    `INSERT INTO public.user_pins (user_id, pin_hash, must_change, failed_count, locked_until, updated_at)
     VALUES ($1, '', TRUE, 5, now() + INTERVAL '15 minutes', '2000-01-01');`,
    [a.owner],
  );

  await actAs(db, a.owner);
  assert.deepEqual(await ensureOwnerPin(db), { ok: true, created: true });
  assert.deepEqual(await pinStatus(db, a.owner), {
    has_pin: true, is_default: true, must_change: false, locked_until: null,
  });
  const { rows: [pin] } = await db.query(
    `SELECT failed_count, updated_at > '2000-01-01' AS refreshed
     FROM public.user_pins WHERE user_id = $1;`,
    [a.owner],
  );
  assert.deepEqual(pin, { failed_count: 0, refreshed: true });
  assert.equal((await checkPin(db, a.owner, DEFAULT_PIN)).ok, true);
  const first = await accountPin(db, a.owner);
  assert.deepEqual(await ensureOwnerPin(db), { ok: true, created: false });
  assert.deepEqual(await accountPin(db, a.owner), first);
  assert.deepEqual(await defaultPinLogs(db, a.store), [
    { actor_id: a.owner, target_type: 'user', target_id: a.owner },
  ]);
});

test('H1.T4 panggilan kedua tidak mengubah hash atau menambah log', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '91' });
  await actAs(db, a.owner);
  assert.deepEqual(await ensureOwnerPin(db), { ok: true, created: true });
  const first = await accountPin(db, a.owner);
  assert.deepEqual(await ensureOwnerPin(db), { ok: true, created: false });
  assert.deepEqual(await accountPin(db, a.owner), first);
  assert.deepEqual(await defaultPinLogs(db, a.store), [
    { actor_id: a.owner, target_type: 'user', target_id: a.owner },
  ]);
});

test('H1.T4 PIN pilihan Owner tidak ditimpa atau dicatat sebagai PIN bawaan', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '92' });
  await seedPin(db, a.owner, TYPED_PIN);
  const original = await accountPin(db, a.owner);

  await actAs(db, a.owner);
  assert.deepEqual(await ensureOwnerPin(db), { ok: true, created: false });
  assert.deepEqual(await accountPin(db, a.owner), original);
  assert.deepEqual(await defaultPinLogs(db, a.store), []);
});

test('H1.T4 Owner tanpa baris mendapat PIN bawaan dan non-Owner ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '79' });

  await actAs(db, a.owner);
  assert.equal(await accountPin(db, a.owner), undefined);
  assert.deepEqual(await ensureOwnerPin(db), { ok: true, created: true });
  const created = await accountPin(db, a.owner);
  assert.equal(created.pin_hash, DEFAULT_PIN);
  assert.equal(created.is_default, true);
  assert.equal(created.must_change, false);

  await seedPin(db, a.cashier, '');
  await actAs(db, a.cashier);
  await assert.rejects(() => ensureOwnerPin(db), { code: '42501' });
  assert.equal((await accountPin(db, a.cashier)).pin_hash, '');
});

test('H1.T6 daftar perangkat membawa pin_is_default dan mengeluarkan Pemilik', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '80' });
  const device = '90000000-0000-0000-0000-000000000080';
  await db.query(
    `INSERT INTO public.registered_devices (id, store_id, name, token_hash)
     VALUES ($1, $2, 'HP Uji', $3);`,
    [device, a.store, 'a'.repeat(64)],
  );
  await seedPin(db, a.cashier, DEFAULT_PIN);
  await db.query(
    `UPDATE public.user_pins SET is_default = TRUE, must_change = FALSE
     WHERE user_id = $1;`,
    [a.cashier],
  );
  await seedPin(db, a.manager, TYPED_PIN);
  await seedPin(db, a.owner, TYPED_PIN);

  const list = await db.query(
    `SELECT * FROM public.private_device_employees($1);`,
    [device],
  );
  const cashier = list.rows.find((row) => row.employee_id === a.cashier);
  const manager = list.rows.find((row) => row.employee_id === a.manager);
  const owner = list.rows.find((row) => row.employee_id === a.owner);
  assert.equal(cashier.pin_is_default, true);
  assert.equal(manager.pin_is_default, false);
  assert.equal(owner, undefined);

  const subject = await db.query(
    `SELECT public.private_device_login_subject($1, $2) AS payload;`,
    [device, a.cashier],
  );
  assert.equal(subject.rows[0].payload.pin_is_default, true);

  await db.query(
    `UPDATE public.stores SET show_owner_in_pos = TRUE WHERE id = $1;`,
    [a.store],
  );
  const roster = await db.query(
    `SELECT * FROM public.private_device_employees($1);`,
    [device],
  );
  assert.equal(roster.rows.some((row) => row.employee_id === a.owner), false);
  assert.equal(roster.rows.some((row) => row.employee_id === a.cashier), true);
});

test('H1.T7 void dengan PIN bawaan menulis used_default_pin', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '81' });
  const transactionId = '60000000-0000-0000-0000-000000000081';
  await seedPin(db, a.owner, DEFAULT_PIN);
  await db.query(
    `UPDATE public.user_pins SET is_default = TRUE, must_change = FALSE
     WHERE user_id = $1;`,
    [a.owner],
  );
  // Fixture: transaksi uji tidak melewati alur register/shift; yang diuji
  // hanya penulisan log saat bukti PIN bawaan dikonsumsi.
  await db.exec(
    `ALTER TABLE public.transactions
       DISABLE TRIGGER trg_enforce_phase3_transaction_context;`,
  );
  await db.query(
    `INSERT INTO public.transactions
       (id, invoice_number, total_amount, payment_method, store_id, status)
     VALUES ($1, 'INV-UJI-81', 1000, 'Cash', $2, 'completed');`,
    [transactionId, a.store],
  );
  await db.exec(
    `ALTER TABLE public.transactions
       ENABLE TRIGGER trg_enforce_phase3_transaction_context;`,
  );

  const proof = await verifyProof(db, a.owner, DEFAULT_PIN, 'void_transaction');
  assert.equal(proof.ok, true);
  await db.query(
    `SELECT public.void_transaction_v2($1, 'salah input');`,
    [transactionId],
  );

  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'pin.default_used'
     ORDER BY created_at DESC LIMIT 1;`,
    [a.store],
  );
  assert.equal(log.rows.length, 1);
  assert.equal(log.rows[0].detail.used_default_pin, true);
  assert.equal(log.rows[0].detail.purpose, 'void_transaction');
});

test('H1.T7 bukti PIN menyimpan store_id dan PIN non-bawaan tidak menulis log', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '82' });
  await seedPin(db, a.owner, TYPED_PIN);

  const proof = await verifyProof(db, a.owner, TYPED_PIN, 'reset_pin');
  assert.equal(proof.ok, true);
  const row = await db.query(
    `SELECT store_id, used_default_pin FROM public.pin_proofs
     WHERE id = $1;`,
    [proof.proof_id],
  );
  assert.equal(row.rows[0].store_id, a.store);
  assert.equal(row.rows[0].used_default_pin, false);

  await db.query(
    `SELECT public.private_consume_pin_proof($1, 'reset_pin');`,
    [a.owner],
  );
  const log = await db.query(
    `SELECT 1 FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'pin.default_used';`,
    [a.store],
  );
  assert.equal(log.rows.length, 0);
});

// PGlite tidak meniru default privilege Supabase, jadi test ini hanya menutup
// jalur PUBLIC (grant default PostgreSQL); bukti bahwa `anon` tidak punya
// EXECUTE eksplisit diambil read-only di hosted.
test('H1.T8 ensure_owner_default_pin hanya authenticated', async () => {
  const { db } = await createPhase2Database();
  const { rows: [acl] } = await db.query(`
    SELECT
      has_function_privilege('anon', 'public.ensure_owner_default_pin()', 'EXECUTE')
        AS anon_execute,
      has_function_privilege('authenticated', 'public.ensure_owner_default_pin()', 'EXECUTE')
        AS authenticated_execute;
  `);
  assert.equal(acl.anon_execute, false, 'anon tidak boleh punya EXECUTE');
  assert.equal(acl.authenticated_execute, true, 'authenticated harus punya EXECUTE');
});

test('H1.T7 kegagalan log PIN bawaan memberi warning tanpa membatalkan reset', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '89' });
  await seedPin(db, a.owner, DEFAULT_PIN);
  await db.query(`UPDATE public.user_pins SET is_default = TRUE WHERE user_id = $1;`, [a.owner]);
  await db.exec(`
    ALTER TABLE public.store_activity_log
      ADD CONSTRAINT reject_default_pin_log CHECK (action <> 'pin.default_used');
  `);

  const proof = await verifyProof(db, a.owner, DEFAULT_PIN, 'reset_pin');
  assert.equal(proof.ok, true);
  const notices = [];
  const result = await db.query(
    `SELECT public.reset_user_pin($1, NULL) AS payload;`,
    [a.cashier],
    { onNotice: (notice) => notices.push(notice) },
  );

  assert.equal(result.rows[0].payload.ok, true);
  assert.equal((await accountPin(db, a.cashier)).must_change, true);
  assert.equal(
    (await db.query(`SELECT consumed_at IS NOT NULL AS consumed FROM public.pin_proofs WHERE id = $1;`,
      [proof.proof_id])).rows[0].consumed,
    true,
  );
  const warning = notices.find((notice) => notice.severity === 'WARNING');
  assert.match(warning?.message ?? '', /pin\.default_used.*23514.*reject_default_pin_log/);
});
