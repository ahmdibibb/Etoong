import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAsAuthenticated,
  createFreshSetupDatabase,
} from './fresh_setup_helpers.mjs';
import { expectError } from './phase2_helpers.mjs';

const ids = {
  ownerA: '00000000-0000-0000-0000-000000000091',
  cashierA: '00000000-0000-0000-0000-000000000092',
  ownerB: '00000000-0000-0000-0000-000000000093',
  storeA: '10000000-0000-0000-0000-000000000091',
  storeB: '10000000-0000-0000-0000-000000000092',
  productA: '20000000-0000-0000-0000-000000000091',
  insertedProduct: '20000000-0000-0000-0000-000000000092',
};

async function seedTwoStores(db) {
  for (const [id, label] of [
    [ids.ownerA, 'owner-a'],
    [ids.cashierA, 'cashier-a'],
    [ids.ownerB, 'owner-b'],
  ]) {
    await db.query(
      `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
       VALUES ($1, $2, NOW(), $3);`,
      [id, `${label}@example.com`, JSON.stringify({ full_name: label })],
    );
  }

  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
     VALUES ($1, 'Toko A', $2, TRUE, 'ready'),
            ($3, 'Toko B', $4, TRUE, 'ready');`,
    [ids.storeA, ids.ownerA, ids.storeB, ids.ownerB],
  );
  await db.query(
    `UPDATE public.profiles
     SET store_id = CASE
       WHEN id IN ($1::uuid, $2::uuid) THEN $3::uuid
       ELSE $4::uuid
     END
     WHERE id IN ($1::uuid, $2::uuid, $5::uuid);`,
    [ids.ownerA, ids.cashierA, ids.storeA, ids.storeB, ids.ownerB],
  );
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'cashier', TRUE);`,
    [ids.storeA, ids.cashierA],
  );
  await db.query(
    `INSERT INTO public.products
       (id, name, category, price, store_id, created_by, current_stock, track_stock)
     VALUES ($1, 'Produk A', 'Minuman', 10000, $2, $3, 0, FALSE);`,
    [ids.productA, ids.storeA, ids.ownerA],
  );
}

test('Phase 0 security: tenant binding profil tidak dapat diubah client', async () => {
  const db = await createFreshSetupDatabase();
  await seedTwoStores(db);
  await actAsAuthenticated(db, ids.cashierA);

  await expectError(
    () =>
      db.query(
        `UPDATE public.profiles SET store_id = $1 WHERE id = $2;`,
        [ids.storeB, ids.cashierA],
      ),
    /permission denied|row-level security/i,
  );

  const current = await db.query(`SELECT public.current_store_id() AS store_id;`);
  assert.equal(current.rows[0].store_id, ids.storeA);

  const profile = await db.query(
    `SELECT id, store_id FROM public.profiles WHERE id = $1;`,
    [ids.cashierA],
  );
  assert.deepEqual(profile.rows, [{ id: ids.cashierA, store_id: ids.storeA }]);

  const updated = await db.query(
    `UPDATE public.profiles SET full_name = 'Kasir Aman'
     WHERE id = $1 RETURNING full_name, store_id;`,
    [ids.cashierA],
  );
  assert.deepEqual(updated.rows, [
    { full_name: 'Kasir Aman', store_id: ids.storeA },
  ]);
});

test('Phase 0 security: kasir tidak dapat CRUD produk langsung', async (t) => {
  const db = await createFreshSetupDatabase();
  await seedTwoStores(db);
  await actAsAuthenticated(db, ids.cashierA);

  const catalog = await db.query(
    `SELECT id FROM public.products WHERE id = $1;`,
    [ids.productA],
  );
  assert.deepEqual(catalog.rows, [{ id: ids.productA }]);

  await t.test('INSERT ditolak', async () => {
    await expectError(
      () =>
        db.query(
          `INSERT INTO public.products
             (id, name, category, price, store_id, created_by)
           VALUES ($1, 'Produk Sisipan', 'Minuman', 5000, $2, $3);`,
          [ids.insertedProduct, ids.storeA, ids.cashierA],
        ),
      /row-level security|permission denied/i,
    );
  });

  await t.test('UPDATE ditolak', async () => {
    const result = await db.query(
      `UPDATE public.products SET name = 'Diubah' WHERE id = $1 RETURNING id;`,
      [ids.productA],
    );
    assert.equal(result.rows.length, 0);
  });

  await t.test('DELETE ditolak', async () => {
    await expectError(
      () => db.query(`DELETE FROM public.products WHERE id = $1 RETURNING id;`, [ids.productA]),
      /permission denied/i,
    );
    const result = await db.query(`SELECT id FROM public.products WHERE id = $1;`, [ids.productA]);
    assert.deepEqual(result.rows, [{ id: ids.productA }]);
  });
});
