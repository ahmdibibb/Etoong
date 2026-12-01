import assert from 'node:assert/strict';
import { after, test } from 'node:test';

import { createPhase2Database, seedPin, seedStore } from './phase2_helpers.mjs';

const { db } = await createPhase2Database();
after(() => db.close());
const ids = await seedStore(db);
for (const role of ['owner', 'manager', 'cashier', 'warehouse', 'staff']) {
  await seedPin(db, ids[role]);
}
const device = '23000000-0000-0000-0000-000000000001';
await db.query(
  `INSERT INTO public.registered_devices (id, store_id, name, token_hash, created_by)
   VALUES ($1, $2, 'Perangkat uji', repeat('a', 64), $3)`,
  [device, ids.store, ids.owner],
);

const roster = async () =>
  (await db.query('SELECT * FROM public.private_device_employees($1)', [device])).rows;

test('roster perangkat membedakan pengawas dari peran lain di cabang perangkat (tanpa Pemilik)', async () => {
  assert.deepEqual(
    Object.fromEntries((await roster()).map((row) => [row.employee_id, row.can_supervise])),
    {
      [ids.manager]: true, [ids.cashier]: false,
      [ids.warehouse]: false, [ids.staff]: false,
    },
  );
});

test('Pemilik tetap keluar dari roster meski show_owner_in_pos diubah; urutan nama karyawan tetap', async () => {
  await db.query('UPDATE public.stores SET show_owner_in_pos = false WHERE id = $1', [ids.store]);
  assert.deepEqual(
    (await roster()).map((row) => row.employee_id),
    [ids.cashier, ids.manager, ids.staff, ids.warehouse],
  );
});

test('fungsi roster tetap hanya bisa dipakai server', async () => {
  const { rows: [acl] } = await db.query(`
    SELECT has_function_privilege('anon', oid, 'EXECUTE') AS anon,
           has_function_privilege('authenticated', oid, 'EXECUTE') AS authenticated,
           has_function_privilege('service_role', oid, 'EXECUTE') AS service_role
    FROM pg_proc WHERE oid = 'public.private_device_employees(uuid)'::regprocedure`);
  assert.deepEqual(acl, { anon: false, authenticated: false, service_role: true });
});
