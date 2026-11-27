import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { createPhase2Database, grantPinProof, seedStore } from './phase2_helpers.mjs';

test('Edge 2bf7bc4 membuat karyawan dan NIP dengan delapan named argument lama', async () => {
  const { db } = await createPhase2Database();
  try {
    const { owner, store } = await seedStore(db, { suffix: '79' });
    await db.query(
      "UPDATE public.organizations SET name = 'Laci Uji' WHERE id = (SELECT organization_id FROM public.stores WHERE id = $1)",
      [store],
    );
    const employee = randomUUID();
    const user = randomUUID();
    const email = `emp-${employee}@etoong.internal`;
    await db.query(`
      INSERT INTO auth.users (id, email, raw_app_meta_data)
      VALUES ($1, $2, '{"etoong_internal": true}')`, [user, email]);
    await db.query(`
      INSERT INTO public.profiles (id, full_name, email)
      VALUES ($1, 'Karyawan uji', $2) ON CONFLICT (id) DO NOTHING`, [user, email]);
    await grantPinProof(db, owner, 'reset_pin');

    await db.exec('SET ROLE service_role');
    try {
      await db.query(`
        SELECT public.create_employee_account(
          p_actor => $1, p_store_id => $2, p_name => 'Karyawan uji', p_role => 'staff',
          p_employee_id => $3, p_auth_user_id => $4, p_initial_pin_hash => 'hashed',
          p_is_default => false
        )`, [owner, store, employee, user]);
    } finally {
      await db.exec('RESET ROLE');
    }

    const { rows } = await db.query(`
      SELECT user_id, position, phone, employee_number, contact_email
      FROM public.employees WHERE id = $1`, [employee]);
    const { rows: [{ yy }] } = await db.query(
      "SELECT to_char(transaction_timestamp() AT TIME ZONE 'Asia/Jakarta', 'YY') AS yy",
    );
    assert.deepEqual(rows, [{
      user_id: user, position: null, phone: null, employee_number: `LA${yy}0001`, contact_email: null,
    }]);
  } finally {
    await db.close();
  }
});
