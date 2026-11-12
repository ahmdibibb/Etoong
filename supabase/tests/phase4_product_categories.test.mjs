// Phase 4 M2A: kategori produk per organization.
// PGlite = PostgreSQL asli (WASM) lokal; tidak menyentuh project Supabase.
import assert from 'node:assert/strict';
import test from 'node:test';

import {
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

test('Phase 4 kategori: setiap organization mendapat Makanan, Minuman, Snack', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '41' });
  const org = await orgOf(db, a.store);

  const rows = await db.query(
    `SELECT name FROM public.product_categories
     WHERE organization_id = $1 ORDER BY name;`,
    [org],
  );
  assert.deepEqual(
    rows.rows.map((row) => row.name),
    ['Makanan', 'Minuman', 'Snack', 'Umum'],
  );
});

test('Phase 4 kategori: produk baru membuat kategori dan mengisi category_id', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '42' });
  const org = await orgOf(db, a.store);

  await db.query(
    `INSERT INTO public.products (name, category, price, store_id)
     VALUES ('Kopi Hitam', '  kopi  ', 15000, $1);`,
    [a.store],
  );

  const product = await db.query(
    `SELECT p.category, p.category_id, c.name AS category_name,
            c.organization_id
     FROM public.products p
     JOIN public.product_categories c ON c.id = p.category_id
     WHERE p.name = 'Kopi Hitam';`,
  );
  assert.equal(product.rows[0].category, 'kopi');
  assert.equal(product.rows[0].category_name, 'kopi');
  assert.equal(product.rows[0].organization_id, org);
});

test('Phase 4 kategori: nama unik per organization, case-insensitive', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '43' });
  const org = await orgOf(db, a.store);

  await expectError(
    () =>
      db.query(
        `INSERT INTO public.product_categories (organization_id, name)
         VALUES ($1, 'MAKANAN');`,
        [org],
      ),
    /idx_product_categories_org_name_unique|duplicate key/,
  );
});

test('Phase 4 kategori: produk menolak kategori milik organization lain', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '44' });
  const b = await seedStore(db, { suffix: '45' });

  const foreign = await db.query(
    `SELECT c.id FROM public.product_categories c
     WHERE c.organization_id = $1 AND c.name = 'Makanan';`,
    [await orgOf(db, b.store)],
  );

  await expectError(
    () =>
      db.query(
        `INSERT INTO public.products (name, category, category_id, price, store_id)
         VALUES ('Produk Silang', 'Makanan', $1, 1000, $2);`,
        [foreign.rows[0].id, a.store],
      ),
    /bukan milik organisasi toko ini/,
  );
});

test('Phase 4 kategori: soft deactivation tidak menghapus produk', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '46' });
  const org = await orgOf(db, a.store);

  await db.query(
    `UPDATE public.product_categories SET is_active = FALSE
     WHERE organization_id = $1 AND name = 'Umum';`,
    [org],
  );

  const product = await db.query(
    `SELECT p.id FROM public.products p
     JOIN public.product_categories c ON c.id = p.category_id
     WHERE p.store_id = $1 AND c.is_active = FALSE;`,
    [a.store],
  );
  assert.equal(product.rows.length > 0, true);

  const deleteGrant = await db.query(
    `SELECT has_table_privilege(
       'authenticated', 'public.product_categories', 'DELETE'
     ) AS allowed;`,
  );
  assert.equal(deleteGrant.rows[0].allowed, false);
});
