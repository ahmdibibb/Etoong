// Phase 5 M2B: identitas karyawan, assignment cabang, dan absensi.
// PGlite = PostgreSQL asli (WASM) lokal; tidak menyentuh project Supabase.
import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

async function orgOf(db, storeId) {
  const result = await db.query(
    `SELECT organization_id FROM public.stores WHERE id = $1;`,
    [storeId],
  );
  return result.rows[0].organization_id;
}

/** Tambah cabang kedua dalam organisasi yang sama. */
async function addBranch(db, { id, ownerId, organizationId, name }) {
  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, organization_id, inventory_enabled, onboarding_state)
     VALUES ($1, $2, $3, $4, TRUE, 'ready');`,
    [id, name, ownerId, organizationId],
  );
  return id;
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

test('Phase 5 absensi: grant final hanya membuka mutasi yang aman', async () => {
  const { db } = await createPhase2Database();

  const grants = await db.query(`
    SELECT
      has_table_privilege('authenticated', 'public.employees', 'DELETE') AS employees_delete,
      has_table_privilege('authenticated', 'public.employees', 'UPDATE') AS employees_table_update,
      has_column_privilege('authenticated', 'public.employees', 'name', 'UPDATE') AS employees_name_update,
      has_column_privilege('authenticated', 'public.employees', 'pin_hash', 'UPDATE') AS employees_pin_update,
      has_table_privilege('authenticated', 'public.attendance_records', 'INSERT') AS attendance_insert,
      has_table_privilege('authenticated', 'public.attendance_records', 'UPDATE') AS attendance_update,
      has_table_privilege('authenticated', 'public.attendance_records', 'DELETE') AS attendance_delete,
      has_table_privilege('authenticated', 'public.employee_branch_assignments', 'DELETE') AS assignments_delete,
      has_table_privilege('authenticated', 'public.employee_branch_assignments', 'UPDATE') AS assignments_update;
  `);
  assert.equal(grants.rows[0].employees_delete, false);
  assert.equal(grants.rows[0].employees_table_update, false);
  assert.equal(grants.rows[0].employees_name_update, true);
  assert.equal(grants.rows[0].employees_pin_update, false);
  assert.equal(grants.rows[0].attendance_insert, false);
  assert.equal(grants.rows[0].attendance_update, false);
  assert.equal(grants.rows[0].attendance_delete, false);
  assert.equal(grants.rows[0].assignments_delete, false);
  assert.equal(grants.rows[0].assignments_update, true);
});

test('Phase 5 absensi: permission absensi terpasang per peran', async () => {
  const { db } = await createPhase2Database();

  const rows = await db.query(`
    SELECT role, permission FROM public.store_role_permissions
    WHERE permission LIKE 'attendance.%'
    ORDER BY role, permission;
  `);
  const map = {};
  for (const row of rows.rows) {
    (map[row.role] ??= []).push(row.permission);
  }
  assert.deepEqual(map.owner, [
    'attendance.clock',
    'attendance.manage',
    'attendance.report',
    'attendance.view',
  ]);
  assert.deepEqual(map.manager, [
    'attendance.clock',
    'attendance.manage',
    'attendance.report',
    'attendance.view',
  ]);
  assert.deepEqual(map.cashier, ['attendance.clock', 'attendance.view']);
});

test('Phase 5 absensi: create_employee mengisi organization dan home branch', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '51' });
  const org = await orgOf(db, a.store);

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Budi', '123451');

  assert.equal(employee.organization_id, org);
  assert.equal(employee.store_id, a.store);

  const assignments = await db.query(
    `SELECT store_id, is_active FROM public.employee_branch_assignments
     WHERE employee_id = $1;`,
    [employee.id],
  );
  assert.equal(assignments.rows.length, 1);
  assert.equal(assignments.rows[0].store_id, a.store);
  assert.equal(assignments.rows[0].is_active, true);
});

test('Phase 5 absensi: cashier boleh clock, tidak boleh kelola karyawan', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '52' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Sari', '432152');

  await actAs(db, a.cashier);
  await expectError(
    () => createEmployee(db, 'Tidak Boleh', '999952'),
    /Akses|ditolak/,
  );

  const record = await clockIn(db, employee.id, '432152');
  assert.equal(record.employee_id, employee.id);
  assert.equal(record.employees.name, 'Sari');
});

test('Phase 5 absensi: clock-in idempoten per hari dengan tanggal Jakarta', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '53' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Andi', '111153');

  const first = await clockIn(db, employee.id, '111153');
  const second = await clockIn(db, employee.id, '111153');
  assert.equal(second.id, first.id);

  const stored = await db.query(
    `SELECT date, status,
            (clock_in AT TIME ZONE 'Asia/Jakarta')::date AS jakarta_date
     FROM public.attendance_records WHERE id = $1;`,
    [first.id],
  );
  assert.equal(stored.rows[0].status, 'Hadir');
  assert.equal(
    stored.rows[0].date.toISOString().slice(0, 10),
    stored.rows[0].jakarta_date.toISOString().slice(0, 10),
  );

  const count = await db.query(
    `SELECT count(*)::int AS total FROM public.attendance_records
     WHERE employee_id = $1;`,
    [employee.id],
  );
  assert.equal(count.rows[0].total, 1);
});

test('Phase 5 absensi: clock-out hanya sekali', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '54' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Rina', '222254');
  await clockIn(db, employee.id, '222254');

  const closed = await clockOut(db, employee.id, '222254');
  assert.ok(closed.clock_out);

  await expectError(() => clockOut(db, employee.id, '222254'), /sudah clock out/);
});

test('Phase 5 absensi: karyawan nonaktif tidak bisa clock-in', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '55' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Joko', '333355');
  await db.query(
    `UPDATE public.employees SET is_active = FALSE WHERE id = $1;`,
    [employee.id],
  );

  await expectError(() => clockIn(db, employee.id, '333355'), /nonaktif/);
});

test('Phase 5 absensi: assignment cabang kedua dalam organisasi yang sama', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '56' });
  const org = await orgOf(db, a.store);
  const branch2 = `10000000-0000-0000-0000-000000000156`;
  await addBranch(db, {
    id: branch2,
    ownerId: a.owner,
    organizationId: org,
    name: 'Toko 56 Cabang',
  });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Maya', '444456');

  const assigned = await db.query(
    `SELECT public.assign_employee_branch($1, $2, TRUE) AS result;`,
    [employee.id, branch2],
  );
  assert.equal(assigned.rows[0].result.is_active, true);

  const branches = await db.query(
    `SELECT public.list_employee_branches($1) AS result;`,
    [employee.id],
  );
  const ids = branches.rows[0].result.map((row) => row.store_id).sort();
  assert.deepEqual(ids, [a.store, branch2].sort());

  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [
    branch2,
    a.owner,
  ]);
  const record = await clockIn(db, employee.id, '444456');
  assert.equal(record.employee_id, employee.id);

  await db.query(
    `SELECT public.assign_employee_branch($1, $2, FALSE);`,
    [employee.id, branch2],
  );
  await expectError(() => clockIn(db, employee.id, '444456'), /assignment aktif|ditemukan/);
});

test('Phase 5 absensi: assignment lintas organisasi ditolak', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '57' });
  const b = await seedStore(db, { suffix: '58' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Dewi', '555557');

  await expectError(
    () =>
      db.query(`SELECT public.assign_employee_branch($1, $2, TRUE);`, [
        employee.id,
        b.store,
      ]),
    /bukan milik organisasi ini/,
  );
});

test('Phase 5 absensi: cabang utama tidak boleh dinonaktifkan', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '59' });

  await actAs(db, a.owner);
  const employee = await createEmployee(db, 'Eko', '666659');

  await expectError(
    () =>
      db.query(`SELECT public.assign_employee_branch($1, $2, FALSE);`, [
        employee.id,
        a.store,
      ]),
    /Cabang utama karyawan tidak boleh dinonaktifkan/,
  );
});

test('Phase 5 absensi: isolasi tenant pada RPC dan RLS', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '5a' });
  const b = await seedStore(db, { suffix: '5b' });

  await actAs(db, a.owner);
  const employeeA = await createEmployee(db, 'Fajar', '777765');

  await actAs(db, b.owner);
  await expectError(() => clockIn(db, employeeA.id, '777765'), /ditemukan|nonaktif/);
  await expectError(
    () =>
      db.query(`SELECT public.list_employee_branches($1);`, [employeeA.id]),
    /bukan milik organisasi ini/,
  );

  await db.exec(`SET ROLE authenticated;`);
  try {
    await actAs(db, b.owner);
    const visible = await db.query(
      `SELECT id FROM public.employees WHERE id = $1;`,
      [employeeA.id],
    );
    assert.equal(visible.rows.length, 0);

    await actAs(db, a.owner);
    const own = await db.query(
      `SELECT id FROM public.employees WHERE id = $1;`,
      [employeeA.id],
    );
    assert.equal(own.rows.length, 1);
  } finally {
    await db.exec(`RESET ROLE;`);
  }
});
