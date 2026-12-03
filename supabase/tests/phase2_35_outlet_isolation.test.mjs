import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { after, test } from 'node:test';
import {
  actAs, createPhase2Database, seedStore,
} from './phase2_helpers.mjs';

const migration = '20261209000000_phase2_35_outlet_isolation.sql';
const { db } = await createPhase2Database({ skipFiles: [migration] });
after(() => db.close());
await db.exec(`
  GRANT SELECT ON public.stores TO authenticated;
  GRANT SELECT, INSERT ON public.products TO authenticated;
`);

const fixture = await seedStore(db);
const branch = randomUUID();
const garage = randomUUID();
const { rows: [main] } = await db.query(
  'SELECT organization_id FROM public.stores WHERE id = $1', [fixture.store],
);
await db.query(`
  INSERT INTO public.stores (id, organization_id, owner_id, name, business_type, created_at)
  VALUES ($1, $3, $4, 'Cabang ISO', 'fnb_cafe', now() + interval '1 day'),
         ($2, $3, $4, 'Bengkel ISO', 'service_automotive', now() + interval '2 days')
`, [branch, garage, main.organization_id, fixture.owner]);
await db.query(`
  INSERT INTO public.product_categories (organization_id, name)
  VALUES ($1, 'Belum Dipakai')
`, [main.organization_id]);
await db.query(`
  INSERT INTO public.products (store_id, name, category, price)
  VALUES ($1, 'Satu Outlet', 'Kopi', 1000),
         ($2, 'Lintas Outlet', 'Umum', 1000)
`, [fixture.store, branch]);
const { rows: oldCategories } = await db.query(
  'SELECT id, name FROM public.product_categories WHERE organization_id = $1',
  [main.organization_id],
);
const original = Object.fromEntries(oldCategories.map(({ id, name }) => [name, id]));
const { rows: before } = await db.query('SELECT id, category FROM public.products ORDER BY id');
const sql = await readFile(new URL(`../migrations/${migration}`, import.meta.url), 'utf8')
  .catch((error) => { if (error.code !== 'ENOENT') throw error; });
if (sql) await db.exec(sql);

async function asUser(userId, fn) {
  await actAs(db, userId);
  await db.exec('SET ROLE authenticated');
  try {
    return await fn();
  } finally {
    await db.exec('RESET ROLE');
    await actAs(db, null);
  }
}

test('backfill menjaga ID asli dan cermin teks, serta hanya memberi template otomotif ke bengkel kosong', async () => {
  const { rows } = await db.query(`
    SELECT c.id, c.store_id, c.name FROM public.product_categories c
    WHERE c.organization_id = $1 ORDER BY lower(c.name), c.store_id
  `, [main.organization_id]);
  for (const [name, id] of Object.entries(original)) {
    assert.equal(rows.find((row) => row.id === id)?.store_id, fixture.store);
  }
  const copy = rows.find((row) => row.store_id === branch && row.name === 'Umum');
  assert.ok(copy);
  assert.notEqual(copy.id, original.Umum);
  const { rows: [branchProduct] } = await db.query(
    'SELECT category_id FROM public.products WHERE store_id = $1', [branch],
  );
  assert.equal(branchProduct.category_id, copy.id);
  assert.deepEqual((await db.query('SELECT id, category FROM public.products ORDER BY id')).rows, before);
  assert.deepEqual(
    rows.filter((row) => row.store_id === garage).map((row) => row.name),
    ['Layanan', 'Suku Cadang atau Bahan'],
  );
});

test('RPC lama dan RLS mengisolasi kategori outlet; nama unik hanya dalam outlet', async () => {
  const { rows: [other] } = await db.query(`
    SELECT p.category_id FROM public.products p WHERE p.store_id = $1
  `, [branch]);
  await asUser(fixture.manager, async () => {
    const listed = await db.query('SELECT * FROM public.list_product_categories_v1()');
    assert.ok(listed.rows.every((row) => row.id !== other.category_id));
    assert.equal((await db.query(
      'SELECT id FROM public.product_categories WHERE id = $1', [other.category_id],
    )).rows.length, 0);
    await assert.rejects(db.query(
      'SELECT public.rename_product_category_v1($1, $2)', [other.category_id, 'Lintas'],
    ), { code: 'P0002' });
    await assert.rejects(db.query(
      'SELECT public.set_product_category_active_v1($1, false)', [other.category_id],
    ), { code: 'P0002' });
    await assert.rejects(db.query(`
      INSERT INTO public.products (store_id, name, category, category_id, price)
      VALUES ($1, 'Lintas', 'Umum', $2, 1000)
    `, [fixture.store, other.category_id]), { code: '22023' });
    await assert.rejects(db.query(`
      INSERT INTO public.product_categories (store_id, organization_id, name)
      VALUES ($1, $2, 'Lintas')
    `, [branch, main.organization_id]), { code: '42501' });
    await assert.rejects(db.query(`
      UPDATE public.product_categories SET name = 'Lintas' WHERE id = $1
    `, [other.category_id]), { code: '42501' });
    await assert.rejects(
      db.query("SELECT public.create_product_category_v1('  uMUM  ')"), { code: '23505' },
    );
    const { rows } = await db.query('SELECT * FROM public.list_product_category_usage()');
    assert.ok(rows.length > 0 && rows.every((row) => row.store_id === fixture.store));
  });
  await asUser(fixture.owner, async () => {
    const { rows } = await db.query(`
      SELECT store_id, category_id, category_name, active_product_count, total_product_count
      FROM public.list_product_category_usage() WHERE category_name = 'Umum'
    `);
    assert.equal(rows.length, 2);
    assert.deepEqual(new Set(rows.map((row) => row.store_id)), new Set([fixture.store, branch]));
    assert.equal(rows.reduce((sum, row) => sum + Number(row.total_product_count), 0), 5);
  });
});

test('template perubahan jenis dan salin katalog hanya menulis outlet tujuan', async () => {
  await asUser(fixture.owner, async () => {
    const { rows: [{ created }] } = await db.query(`
      SELECT public.create_branch('Outlet baru ISO', NULL, NULL, 'service_automotive', true) created
    `);
    const target = created.id;
    assert.ok(target);
    const names = () => db.query(`
      SELECT category_name FROM public.list_product_category_usage()
      WHERE store_id = $1 AND category_id IS NOT NULL ORDER BY category_name
    `, [target]);
    assert.deepEqual((await names()).rows.map((row) => row.category_name), ['Layanan', 'Suku Cadang atau Bahan']);
    const copy = () => db.query('SELECT public.copy_catalog($1, $2) copied', [fixture.store, target]);
    assert.ok((await copy()).rows[0].copied.copied > 0);
    assert.equal((await copy()).rows[0].copied.already_copied, true);
    assert.ok((await names()).rows.some((row) => row.category_name === 'Belum Dipakai'));
    await db.query('SELECT public.update_branch_profile($1, $2, NULL, NULL, $3, true)',
      [target, 'Outlet baru ISO', 'fnb_cafe']);
    await db.query('SELECT public.apply_business_template($1)', [target]);
    assert.ok((await names()).rows.some((row) => row.category_name === 'Makanan'));
    const outside = await db.query(`
      SELECT store_id FROM public.list_product_category_usage()
      WHERE category_name = 'Makanan' AND store_id <> $1
    `, [target]);
    assert.equal(outside.rows.length, 0);
  });
  const { rows: [bad] } = await db.query(`
    SELECT count(*) AS total FROM public.products p JOIN public.product_categories c ON c.id = p.category_id
    WHERE p.store_id <> c.store_id
  `);
  assert.equal(Number(bad.total), 0);
});

test('produk boleh disimpan tanpa kategori', async () => {
  const { rows: [row] } = await db.query(`
    INSERT INTO public.products (store_id, name, category, price)
    VALUES ($1, 'Belum dikategorikan', '', 1000)
    RETURNING category, category_id
  `, [fixture.store]);
  assert.deepEqual(row, { category: '', category_id: null });
});

test('daftar tim outlet tidak memuat karyawan dengan penugasan yang dicabut', async () => {
  const { rows: [{ id }] } = await db.query(`
    INSERT INTO public.employees (store_id, name) VALUES ($1, 'Karyawan outlet lain') RETURNING id
  `, [branch]);
  await db.query(`
    INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
    VALUES ($1, $2, $3, false)
    ON CONFLICT (employee_id, store_id) DO UPDATE SET is_active = false
  `, [main.organization_id, id, fixture.store]);
  const list = () => asUser(fixture.manager, () => db.query(
    'SELECT employee_id FROM public.list_team_members($1) WHERE employee_id = $2',
    [fixture.store, id],
  ));
  assert.equal((await list()).rows.length, 0);
  await assert.rejects(
    asUser(fixture.manager, () => db.query('SELECT public.list_employee_branches($1)', [id])),
    { code: '42501' },
  );
  await assert.rejects(
    asUser(fixture.manager, () => db.query('SELECT public.assign_employee_branch($1, $2, true)', [id, fixture.store])),
    { code: '42501' },
  );
  await db.query(`
    UPDATE public.employee_branch_assignments SET is_active = true
    WHERE employee_id = $1 AND store_id = $2
  `, [id, fixture.store]);
  assert.deepEqual((await list()).rows, [{ employee_id: id }]);
});
