// Phase 4 M2A: kategori produk per organization.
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

test('Phase 4 kategori: organization baru hanya berisi kategori dari produknya', async () => {
  // Sejak PK-05 trigger trg_seed_product_categories dilepas; kategori awal
  // berasal dari template saat onboarding, bukan dari pembuatan organization.
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '41' });
  const org = await orgOf(db, a.store);

  const rows = await db.query(
    `SELECT name FROM public.product_categories
     WHERE organization_id = $1 ORDER BY name;`,
    [org],
  );
  assert.deepEqual(rows.rows.map((row) => row.name), ['Umum']);
});

test('Phase 4 kategori: onboarding kelompok kuliner menambah tiga kategori template', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '46' });
  const org = await orgOf(db, a.store);
  await db.query(
    `UPDATE public.stores
     SET onboarding_state = 'needs_business_type', business_type = NULL
     WHERE id = $1;`,
    [a.store],
  );

  await actAs(db, a.owner);
  await db.query(
    `SELECT public.save_business_info(
       'Pemilik 46', 'Warung 46', 'fnb_food_stall', 'Bali', 'Kota Denpasar', NULL, NULL
     );`,
  );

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

test('kategori: nama unik per outlet, case-insensitive', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '43' });
  const org = await orgOf(db, a.store);

  await expectError(
    () =>
      db.query(
        `INSERT INTO public.product_categories (organization_id, store_id, name)
         VALUES ($1, $2, 'UMUM');`,
        [org, a.store],
      ),
    /idx_product_categories_store_name_unique|duplicate key/,
  );
});

test('Phase 4 kategori: produk menolak kategori milik organization lain', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '44' });
  const b = await seedStore(db, { suffix: '45' });

  const foreign = await db.query(
    `SELECT c.id FROM public.product_categories c
     WHERE c.organization_id = $1 AND c.name = 'Umum';`,
    [await orgOf(db, b.store)],
  );

  await expectError(
    () =>
      db.query(
        `INSERT INTO public.products (name, category, category_id, price, store_id)
         VALUES ('Produk Silang', 'Umum', $1, 1000, $2);`,
        [foreign.rows[0].id, a.store],
      ),
    /bukan milik outlet ini/,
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
