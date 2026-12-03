// H6b-a Fase A: create_branch diperluas dan copy_catalog.
import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { after, test } from 'node:test';

import {
  actAsAuthenticated,
  createFreshSetupDatabase,
  resetRole,
} from './fresh_setup_helpers.mjs';
import { actAs, seedStore } from './phase2_helpers.mjs';

const sha = (value) => createHash('sha256').update(value).digest('hex');

const db = await createFreshSetupDatabase();
await db.exec(`
  DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
      CREATE ROLE service_role;
    END IF;
  END $$;
  GRANT USAGE ON SCHEMA public TO service_role;
  GRANT USAGE ON SCHEMA auth TO service_role;
  GRANT USAGE ON SCHEMA extensions TO service_role;
  GRANT USAGE ON SCHEMA auth TO authenticated;
  GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
  GRANT SELECT ON public.stores, public.products, public.product_categories,
    public.expense_categories, public.registers, public.store_members,
    public.store_activity_log, public.stock_movements TO authenticated;
`);
after(() => db.close());

async function runAs(userId, fn) {
  await actAsAuthenticated(db, userId);
  try {
    return await fn();
  } finally {
    await resetRole(db);
    await actAs(db, null);
    await db.exec(`SELECT set_config('request.jwt.claims', '', false);`);
  }
}

async function runAsWithClaims(userId, claims, fn) {
  await actAsAuthenticated(db, userId);
  await db.query(`SELECT set_config('request.jwt.claims', $1, false);`, [
    JSON.stringify({ sub: userId, ...claims }),
  ]);
  try {
    return await fn();
  } finally {
    await resetRole(db);
    await actAs(db, null);
    await db.exec(`SELECT set_config('request.jwt.claims', '', false);`);
  }
}

async function seedCleanOrg(suffix, { taxEnabled = true, taxRate = 11 } = {}) {
  const ids = await seedStore(db, { suffix });
  await db.query(
    `UPDATE public.stores
     SET business_type = 'fnb_cafe',
         tax_enabled = $1,
         tax_rate = $2
     WHERE id = $3;`,
    [taxEnabled, taxRate, ids.store],
  );
  const { rows: [{ organization_id: orgId }] } = await db.query(
    `SELECT organization_id FROM public.stores WHERE id = $1;`,
    [ids.store],
  );
  return { ...ids, orgId };
}

async function createEmptyBranch(owner, name, opts = {}) {
  return runAs(owner, async () => {
    const { rows: [branch] } = await db.query(
      `SELECT public.create_branch(
         p_name => $1,
         p_address => $2,
         p_phone => $3,
         p_business_type => $4,
         p_inventory_enabled => $5,
         p_province => $6,
         p_city => $7,
         p_tax_enabled => $8,
         p_tax_rate => $9
       ) AS payload;`,
      [
        name,
        opts.address ?? null,
        opts.phone ?? null,
        opts.businessType ?? 'fnb_cafe',
        opts.inventoryEnabled ?? true,
        opts.province ?? null,
        opts.city ?? null,
        opts.taxEnabled ?? null,
        opts.taxRate ?? null,
      ],
    );
    return branch.payload;
  });
}

test('ACL dan katalog FK: signature lama diganti, copy_catalog hanya authenticated, FK products tetap 5', async () => {
  const { rows: sigs } = await db.query(`
    SELECT pg_get_function_identity_arguments(p.oid) AS args,
      has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname IN ('create_branch', 'copy_catalog')
    ORDER BY p.proname, args;
  `);
  assert.deepEqual(sigs, [
    {
      args: 'p_from_store uuid, p_to_store uuid',
      anon: false,
      authenticated: true,
      service_role: false,
    },
    {
      args: 'p_name text, p_address text, p_phone text, p_business_type text, p_inventory_enabled boolean, p_province text, p_city text, p_tax_enabled boolean, p_tax_rate numeric',
      anon: false,
      authenticated: true,
      service_role: false,
    },
  ]);

  const { rows: helpers } = await db.query(`
    SELECT p.proname,
      has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
      has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
      has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('pk08_guard_product_status', 'sync_product_category')
    ORDER BY p.proname;
  `);
  assert.deepEqual(helpers, [
    { proname: 'pk08_guard_product_status', anon: false, authenticated: false, service_role: false },
    { proname: 'sync_product_category', anon: false, authenticated: false, service_role: false },
  ]);

  const { rows: fks } = await db.query(`
    SELECT c.relname AS table_name, a.attname AS column_name, fk.confdeltype AS on_delete
    FROM pg_constraint fk
    JOIN pg_class c ON c.oid = fk.conrelid
    JOIN pg_attribute a ON a.attrelid = fk.conrelid AND a.attnum = fk.conkey[1]
    WHERE fk.contype = 'f' AND fk.confrelid = 'public.products'::regclass
      AND c.relnamespace = 'public'::regnamespace
    ORDER BY c.relname;
  `);
  assert.deepEqual(fks, [
    { table_name: 'goods_receipt_items', column_name: 'product_id', on_delete: 'r' },
    { table_name: 'purchase_invoice_items', column_name: 'product_id', on_delete: 'r' },
    { table_name: 'stock_movements', column_name: 'product_id', on_delete: 'r' },
    { table_name: 'stock_opname_items', column_name: 'product_id', on_delete: 'r' },
    { table_name: 'transaction_items', column_name: 'product_id', on_delete: 'n' },
  ]);
});

test('create_branch: panggilan 5 named argument lama tetap bekerja dan mewarisi pajak cabang aktif', async () => {
  const ids = await seedCleanOrg('11', { taxEnabled: true, taxRate: 11.5 });

  const payload = await runAs(ids.owner, async () => {
    const { rows: [row] } = await db.query(
      `SELECT public.create_branch(
         p_name => 'Cabang Lama 5 Arg',
         p_address => 'Jl. Merdeka 1',
         p_phone => '0812345678',
         p_business_type => 'minimarket',
         p_inventory_enabled => TRUE
       ) AS payload;`,
    );
    return row.payload;
  });

  assert.match(payload.id, /^[0-9a-f-]{36}$/);
  assert.equal(payload.organization_id, ids.orgId);
  assert.equal(payload.name, 'Cabang Lama 5 Arg');
  assert.equal(payload.is_active, true);

  const { rows: [store] } = await db.query(
    `SELECT business_type, inventory_enabled, province, city, tax_enabled,
            tax_rate::float8 AS tax_rate, onboarding_state
     FROM public.stores WHERE id = $1;`,
    [payload.id],
  );
  assert.deepEqual(store, {
    business_type: 'retail_grocery',
    inventory_enabled: true,
    province: null,
    city: null,
    tax_enabled: true,
    tax_rate: 11.5,
    onboarding_state: 'ready',
  });

  // REG-01 otomatis, Pemilik sebagai anggota, template pengeluaran terisi, log branch.created.
  const { rows: regs } = await db.query(
    `SELECT code, name, is_active FROM public.registers WHERE store_id = $1;`,
    [payload.id],
  );
  assert.deepEqual(regs, [{ code: 'REG-01', name: 'Laci 1', is_active: true }]);

  const { rows: members } = await db.query(
    `SELECT role, is_active FROM public.store_members WHERE store_id = $1 AND user_id = $2;`,
    [payload.id, ids.owner],
  );
  assert.deepEqual(members, [{ role: 'owner', is_active: true }]);

  const { rows: expCats } = await db.query(
    `SELECT name FROM public.expense_categories WHERE store_id = $1 ORDER BY name;`,
    [payload.id],
  );
  assert.deepEqual(
    expCats.map((r) => r.name),
    ['Lain-lain', 'Listrik dan Air', 'Pembelian Barang', 'Transport', 'Upah'],
  );

  const { rows: logs } = await db.query(
    `SELECT action, detail FROM public.store_activity_log WHERE store_id = $1 ORDER BY created_at;`,
    [payload.id],
  );
  assert.deepEqual(logs.map((l) => l.action), ['branch.created']);
  assert.equal(logs[0].detail.business_type_code, 'retail_grocery');
  assert.equal(logs[0].detail.tax_enabled, true);
  assert.equal(Number(logs[0].detail.tax_rate), 11.5);
});

test('create_branch: pajak eksplisit, pewarisan parsial, provinsi/kota, dan validasi ditolak', async () => {
  const ids = await seedCleanOrg('12', { taxEnabled: true, taxRate: 10 });

  // Pajak eksplisit + lokasi dirapikan (D5: jenis usaha berbeda dari fnb_cafe -> service_beauty).
  const b1 = await createEmptyBranch(ids.owner, 'Cabang Salon', {
    businessType: 'service_beauty',
    inventoryEnabled: false,
    province: '  Jawa Barat  ',
    city: '  Kota Bandung  ',
    taxEnabled: false,
    taxRate: 5.25,
  });
  const { rows: [s1] } = await db.query(
    `SELECT business_type, province, city, tax_enabled, tax_rate::float8 AS tax_rate
     FROM public.stores WHERE id = $1;`,
    [b1.id],
  );
  assert.deepEqual(s1, {
    business_type: 'service_beauty',
    province: 'Jawa Barat',
    city: 'Kota Bandung',
    tax_enabled: false,
    tax_rate: 5.25,
  });

  // String kosong / spasi pada provinsi dan kota menjadi NULL; pajak parsial meniru cabang aktif.
  const b2 = await createEmptyBranch(ids.owner, 'Cabang Kosong', {
    province: '   ',
    city: '',
    taxEnabled: false,
    taxRate: null,
  });
  const { rows: [s2] } = await db.query(
    `SELECT province, city, tax_enabled, tax_rate::float8 AS tax_rate
     FROM public.stores WHERE id = $1;`,
    [b2.id],
  );
  assert.deepEqual(s2, {
    province: null,
    city: null,
    tax_enabled: false,
    tax_rate: 10,
  });

  // Pajak di luar rentang, >2 desimal, kota tanpa provinsi, >100 karakter, dan non-Pemilik ditolak.
  await runAs(ids.owner, async () => {
    await assert.rejects(
      db.query(`SELECT public.create_branch('X', p_tax_rate => -0.01);`),
      { code: '22023', message: 'Tarif pajak harus antara 0 dan 100' },
    );
    await assert.rejects(
      db.query(`SELECT public.create_branch('X', p_tax_rate => 100.01);`),
      { code: '22023', message: 'Tarif pajak harus antara 0 dan 100' },
    );
    await assert.rejects(
      db.query(`SELECT public.create_branch('X', p_tax_rate => 11.123);`),
      { code: '22023', message: 'Tarif pajak maksimal 2 desimal' },
    );
    await assert.rejects(
      db.query(`SELECT public.create_branch('X', p_province => NULL, p_city => 'Bandung');`),
      { code: '22023', message: 'Pilih provinsi sebelum mengisi kota' },
    );
    await assert.rejects(
      db.query(`SELECT public.create_branch('X', p_province => $1);`, ['a'.repeat(101)]),
      { code: '22023', message: 'Provinsi maksimal 100 karakter' },
    );
    await assert.rejects(
      db.query(`SELECT public.create_branch('X', p_province => 'Bali', p_city => $1);`, ['b'.repeat(101)]),
      { code: '22023', message: 'Kota maksimal 100 karakter' },
    );
  });

  for (const role of ['manager', 'cashier', 'warehouse', 'staff']) {
    await runAs(ids[role], () =>
      assert.rejects(
        db.query(`SELECT public.create_branch('Ditolak');`),
        { code: '42501', message: 'Akses organisasi ditolak' },
      ),
    );
  }
});

test('copy_catalog: salin lengkap (aktif & nonaktif), stok 0 tanpa stock_movements, image_url & kategori ikut, sumber utuh', async () => {
  const ids = await seedCleanOrg('13');

  // Tambah kategori aktif & nonaktif serta lengkapi produk di cabang sumber.
  await runAs(ids.owner, async () => {
    await db.query(`SELECT public.create_product_category_v1('Kopi Spesial');`);
    await db.query(`SELECT public.create_product_category_v1('Kategori Arsip');`);
  });
  const { rows: [catCoffee] } = await db.query(
    `SELECT id FROM public.product_categories WHERE organization_id = $1 AND name = 'Kopi Spesial';`,
    [ids.orgId],
  );
  const { rows: [catArchived] } = await db.query(
    `SELECT id FROM public.product_categories WHERE organization_id = $1 AND name = 'Kategori Arsip';`,
    [ids.orgId],
  );

  await db.query(
    `UPDATE public.products
     SET category_id = $1, category = 'Kopi Spesial',
         description = 'Arabika house blend', sku = 'KOP-01', barcode = '8991001001',
         unit = 'cup', purchase_price = 9000, min_stock = 5,
         image_url = 'https://cdn.example.com/kopi-susu.jpg'
     WHERE id = $2;`,
    [catCoffee.id, ids.productTracked],
  );

  // Produk nonaktif dengan kategori yang lalu dinonaktifkan di organisasi.
  const inactiveId = randomUUID();
  await db.query(
    `INSERT INTO public.products (
       id, store_id, category_id, name, category, price, description,
       current_stock, track_stock, sku, barcode, unit, purchase_price,
       is_service, min_stock, image_url, is_active, created_by
     ) VALUES (
       $1, $2, $3, 'Menu Lama Nonaktif', 'Kategori Arsip', 25000, 'Disimpan arsip',
       12, TRUE, 'ARC-01', '8991001999', 'porsi', 12000,
       FALSE, 2, 'https://cdn.example.com/arsip.png', FALSE, $4
     );`,
    [inactiveId, ids.store, catArchived.id, ids.owner],
  );
  await runAs(ids.owner, () =>
    db.query(`SELECT public.set_product_category_active_v1($1, FALSE);`, [catArchived.id]),
  );

  const sourceBefore = (
    await db.query(
      `SELECT id, name, category_id, category, price, current_stock, is_active,
              sku, barcode, unit, purchase_price, min_stock, image_url
       FROM public.products WHERE store_id = $1 ORDER BY id;`,
      [ids.store],
    )
  ).rows;
  const sourceMovementsBefore = (
    await db.query(`SELECT count(*)::int AS total FROM public.stock_movements WHERE store_id = $1;`, [
      ids.store,
    ])
  ).rows[0].total;

  const target = await createEmptyBranch(ids.owner, 'Cabang Tujuan');

  const res1 = await runAs(ids.owner, async () => {
    const { rows: [r] } = await db.query(
      `SELECT public.copy_catalog($1, $2) AS payload;`,
      [ids.store, target.id],
    );
    return r.payload;
  });
  assert.deepEqual(res1, { ok: true, copied: 5, already_copied: false });

  // Semua 5 produk tersalin (4 aktif + 1 nonaktif), stok 0, id baru, created_by = owner.
  const { rows: copiedRows } = await db.query(
    `SELECT id, store_id, category_id, name, category, price, description,
            current_stock, track_stock, created_by, sku, barcode, unit,
            purchase_price, is_service, min_stock, image_url, is_active
     FROM public.products WHERE store_id = $1 ORDER BY name;`,
    [target.id],
  );
  assert.equal(copiedRows.length, 5);
  assert.ok(copiedRows.every((r) => r.current_stock === 0), 'semua stok tujuan harus 0');
  assert.ok(copiedRows.every((r) => r.created_by === ids.owner), 'created_by harus pemanggil');
  assert.ok(
    copiedRows.every((r) => !sourceBefore.some((s) => s.id === r.id)),
    'id produk tujuan harus baru',
  );

  const kopi = copiedRows.find((r) => r.name === 'Kopi Susu');
  const { rows: destinationCategories } = await db.query(
    'SELECT id, name, is_active FROM public.product_categories WHERE store_id = $1', [target.id],
  );
  assert.notEqual(kopi.category_id, catCoffee.id);
  assert.equal(kopi.category_id, destinationCategories.find((row) => row.name === 'Kopi Spesial').id);
  assert.equal(kopi.category, 'Kopi Spesial');
  assert.equal(kopi.price, 18000);
  assert.equal(kopi.purchase_price, 9000);
  assert.equal(kopi.sku, 'KOP-01');
  assert.equal(kopi.barcode, '8991001001');
  assert.equal(kopi.unit, 'cup');
  assert.equal(kopi.min_stock, 5);
  assert.equal(kopi.track_stock, true);
  assert.equal(kopi.is_service, false);
  assert.equal(kopi.is_active, true);
  assert.equal(kopi.image_url, 'https://cdn.example.com/kopi-susu.jpg');

  const archived = copiedRows.find((r) => r.name === 'Menu Lama Nonaktif');
  assert.equal(archived.is_active, false);
  assert.notEqual(archived.category_id, catArchived.id);
  assert.equal(archived.category_id, destinationCategories.find((row) => row.name === 'Kategori Arsip').id);
  assert.equal(destinationCategories.find((row) => row.id === archived.category_id).is_active, false);
  assert.equal(archived.current_stock, 0);
  assert.equal(archived.image_url, 'https://cdn.example.com/arsip.png');

  // Nol baris stock_movements terbuat di cabang tujuan.
  const { rows: targetMovements } = await db.query(
    `SELECT count(*)::int AS total FROM public.stock_movements WHERE store_id = $1;`,
    [target.id],
  );
  assert.equal(targetMovements[0].total, 0);

  // Sumber tidak berubah sama sekali.
  const sourceAfter = (
    await db.query(
      `SELECT id, name, category_id, category, price, current_stock, is_active,
              sku, barcode, unit, purchase_price, min_stock, image_url
       FROM public.products WHERE store_id = $1 ORDER BY id;`,
      [ids.store],
    )
  ).rows;
  assert.deepEqual(sourceAfter, sourceBefore);
  const sourceMovementsAfter = (
    await db.query(`SELECT count(*)::int AS total FROM public.stock_movements WHERE store_id = $1;`, [
      ids.store,
    ])
  ).rows[0].total;
  assert.equal(sourceMovementsAfter, sourceMovementsBefore);

  // Audit di tujuan hanya branch.created + catalog.copied (tanpa nama produk / product.deactivated).
  const { rows: targetLogs } = await db.query(
    `SELECT action, detail FROM public.store_activity_log WHERE store_id = $1 ORDER BY created_at;`,
    [target.id],
  );
  assert.deepEqual(
    targetLogs.map((l) => l.action),
    ['branch.created', 'catalog.copied'],
  );
  assert.deepEqual(targetLogs[1].detail, { from_store: ids.store, count: 5 });

  // Panggilan kedua pasangan sama idempoten tanpa menggandakan.
  const res2 = await runAs(ids.owner, async () => {
    const { rows: [r] } = await db.query(
      `SELECT public.copy_catalog($1, $2) AS payload;`,
      [ids.store, target.id],
    );
    return r.payload;
  });
  assert.deepEqual(res2, { ok: true, copied: 0, already_copied: true });
  const { rows: [{ total: countAfterReplay }] } = await db.query(
    `SELECT count(*)::int AS total FROM public.products WHERE store_id = $1;`,
    [target.id],
  );
  assert.equal(countAfterReplay, 5);
  const { rows: [{ total: copyLogCount }] } = await db.query(
    `SELECT count(*)::int AS total FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'catalog.copied';`,
    [target.id],
  );
  assert.equal(copyLogCount, 1);
});

test('copy_catalog: target berisi ditolak, sumber kosong dapat disalin setelah diisi', async () => {
  const ids = await seedCleanOrg('14');
  const branchWithProduct = await createEmptyBranch(ids.owner, 'Cabang Berisi');
  const branchEmpty = await createEmptyBranch(ids.owner, 'Cabang Kosong');
  const branchEmptyTarget = await createEmptyBranch(ids.owner, 'Cabang Target Kosong');

  // Isi branchWithProduct dengan satu produk nonaktif (membuktikan cek termasuk nonaktif).
  await db.query(
    `INSERT INTO public.products (store_id, name, category, price, is_active)
     VALUES ($1, 'Produk Nonaktif', 'Umum', 5000, FALSE);`,
    [branchWithProduct.id],
  );

  await runAs(ids.owner, () =>
    assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [ids.store, branchWithProduct.id]),
      { code: '23514', message: 'Katalog cabang tujuan sudah berisi produk' },
    ),
  );

  const copy = () => runAs(ids.owner, async () => {
    const { rows: [row] } = await db.query(
      `SELECT public.copy_catalog($1, $2) AS payload;`,
      [branchEmpty.id, branchEmptyTarget.id],
    );
    return row.payload;
  });
  assert.deepEqual(await copy(), { ok: true, copied: 0, already_copied: false });

  const { rows: audit } = await db.query(
    `SELECT 1 FROM public.store_activity_log
     WHERE store_id = $1 AND action = 'catalog.copied';`,
    [branchEmptyTarget.id],
  );
  assert.deepEqual(audit, []);
  assert.deepEqual(await copy(), { ok: true, copied: 0, already_copied: false });

  await db.query(
    `INSERT INTO public.products (store_id, name, category, price)
     VALUES ($1, 'Produk Baru', 'Umum', 6000);`,
    [branchEmpty.id],
  );
  assert.deepEqual(await copy(), { ok: true, copied: 1, already_copied: false });
  const { rows: products } = await db.query(
    `SELECT name, price::int FROM public.products WHERE store_id = $1;`,
    [branchEmptyTarget.id],
  );
  assert.deepEqual(products, [{ name: 'Produk Baru', price: 6000 }]);
});

test('copy_catalog: otorisasi, lintas organisasi, cabang nonaktif, cabang sama, dan sesi perangkat Pemilik', async () => {
  const orgA = await seedCleanOrg('15');
  const orgB = await seedCleanOrg('16');
  const branchA2 = await createEmptyBranch(orgA.owner, 'Cabang A2');
  const branchA3 = await createEmptyBranch(orgA.owner, 'Cabang A3');
  const branchInactive = await createEmptyBranch(orgA.owner, 'Cabang Nonaktif');

  await runAs(orgA.owner, () =>
    db.query(`SELECT public.set_branch_active($1, FALSE);`, [branchInactive.id]),
  );

  // Jadikan manager orgA sebagai manager di branchA2 juga, tetap wajib ditolak (bukan owner).
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'manager', TRUE)
     ON CONFLICT (store_id, user_id) DO UPDATE SET role = 'manager', is_active = TRUE;`,
    [branchA2.id, orgA.manager],
  );

  // Jadikan orgA.owner juga sebagai owner di orgB.store untuk menguji guard lintas organisasi.
  const crossOrgTarget = await createEmptyBranch(orgB.owner, 'Cabang Org B');
  await db.query(
    `INSERT INTO public.store_members (store_id, user_id, role, is_active)
     VALUES ($1, $2, 'owner', TRUE)
     ON CONFLICT (store_id, user_id) DO UPDATE SET role = 'owner', is_active = TRUE;`,
    [crossOrgTarget.id, orgA.owner],
  );

  // Anon ditolak.
  await db.exec('SET ROLE anon;');
  await assert.rejects(
    db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, branchA2.id]),
    /permission denied/i,
  );
  await resetRole(db);

  // Non-Pemilik & Manajer ditolak.
  for (const actor of [orgA.manager, orgA.cashier, orgA.warehouse, orgA.staff]) {
    await runAs(actor, () =>
      assert.rejects(
        db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, branchA2.id]),
        { code: '42501', message: 'Hanya Pemilik yang boleh menyalin katalog' },
      ),
    );
  }

  // Pemilik orgB tidak punya akses ke orgA.
  await runAs(orgB.owner, () =>
    assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, branchA2.id]),
      { code: '42501', message: 'Hanya Pemilik yang boleh menyalin katalog' },
    ),
  );

  await runAs(orgA.owner, async () => {
    await assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, orgA.store]),
      { code: '22023', message: 'Cabang asal dan tujuan harus berbeda' },
    );
    await assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, null]),
      { code: '22023', message: 'Cabang asal dan tujuan wajib dipilih' },
    );
    await assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, branchInactive.id]),
      { code: '23514', message: 'Kedua cabang harus aktif' },
    );
    await assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [branchInactive.id, branchA2.id]),
      { code: '23514', message: 'Kedua cabang harus aktif' },
    );
    await assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, crossOrgTarget.id]),
      { code: '42501', message: 'Cabang harus dalam satu usaha' },
    );
  });

  const { activeSessionId, revokedSessionId } = await seedOwnerDeviceSessions(orgA);
  const deviceRes = await runAsWithClaims(
    orgA.owner,
    { session_id: activeSessionId },
    async () => {
      const { rows: [r] } = await db.query(
        `SELECT public.copy_catalog($1, $2) AS payload;`,
        [orgA.store, branchA3.id],
      );
      return r.payload;
    },
  );
  assert.deepEqual(deviceRes, { ok: true, copied: 4, already_copied: false });

  await runAsWithClaims(orgA.owner, { session_id: revokedSessionId }, () =>
    assert.rejects(
      db.query(`SELECT public.copy_catalog($1, $2);`, [orgA.store, branchA2.id]),
      { code: '42501', message: 'Sesi perangkat sudah dicabut' },
    ),
  );
});

async function seedOwnerDeviceSessions(org) {
  const deviceId = randomUUID();
  const activeSessionId = randomUUID();
  const revokedSessionId = randomUUID();
  await db.query(
    `INSERT INTO public.registered_devices (id, store_id, name, token_hash, created_by)
     VALUES ($1, $2, 'Perangkat Uji', $3, $4);`,
    [deviceId, org.store, sha(deviceId), org.owner],
  );
  await db.query(
    `INSERT INTO auth.sessions (id) VALUES ($1), ($2);`,
    [activeSessionId, revokedSessionId],
  );
  await db.query(
    `INSERT INTO public.registered_device_sessions (device_id, user_id, session_id, revoked_at)
     VALUES ($1, $2, $3, NULL), ($1, $2, $4, now());`,
    [deviceId, org.owner, activeSessionId, revokedSessionId],
  );
  return { activeSessionId, revokedSessionId };
}

test('create_branch: sesi perangkat Pemilik yang dicabut ditolak, sesi aktif lolos', async () => {
  const org = await seedCleanOrg('17');
  const { activeSessionId, revokedSessionId } = await seedOwnerDeviceSessions(org);
  const create = () => db.query(`SELECT public.create_branch('Outlet Sesi Uji') AS payload;`);

  await runAsWithClaims(org.owner, { session_id: revokedSessionId }, () =>
    assert.rejects(create, { code: '42501', message: 'Sesi perangkat sudah dicabut' }),
  );
  const { rows: [row] } = await runAsWithClaims(
    org.owner, { session_id: activeSessionId }, create,
  );
  assert.equal(row.payload.name, 'Outlet Sesi Uji');
  assert.equal(row.payload.organization_id, org.orgId);
});
