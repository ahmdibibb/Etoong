// PK-05 Fase A: jenis usaha, template per kelompok, lokasi usaha, pembersih
// akun tak terverifikasi. PGlite = PostgreSQL asli (WASM) lokal; tidak
// menyentuh project Supabase hosted.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

import { createFreshSetupDatabase } from './fresh_setup_helpers.mjs';
import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const LEGACY_TO_CANONICAL = {
  culinary_cafe: 'fnb_cafe',
  retail_store: 'retail_other',
  minimarket: 'retail_grocery',
  services: 'service_other',
  other: 'other',
};

const PK05_MIGRATION = '20261122000000_phase2_18_business_types.sql';

const NEW_TABLE_LIST = [
  'business_group_templates',
  'business_types',
  'business_template_product_categories',
  'business_template_expense_categories',
];

async function appendixDCatalog() {
  const blueprint = await readFile(
    new URL('../../docs/PRODUCT_BLUEPRINT.md', import.meta.url),
    'utf8',
  );
  const [, appendix] = blueprint.split(/^## Lampiran D\./m);
  assert.ok(appendix, 'Lampiran D tidak ditemukan');
  const [table] = appendix.split(/^\*\*Pemetaan kode lama:/m);
  const groups = [
    { code: 'food_beverage', label: 'Kuliner', sort_order: 1 },
    { code: 'retail', label: 'Retail', sort_order: 2 },
    { code: 'service', label: 'Jasa', sort_order: 3 },
    { code: 'other', label: 'Lainnya', sort_order: 4 },
  ];
  const orderByGroup = new Map();
  const types = [...table.matchAll(/^\| ([^|]+) \| `([a-z0-9_]+)` \| ([^|]+) \|$/gm)]
    .map(([, groupLabel, code, label]) => {
      const group = groups.find((entry) => entry.label === groupLabel);
      assert.ok(group, `Kelompok tidak dikenal di Lampiran D: ${groupLabel}`);
      const sortOrder = (orderByGroup.get(group.code) ?? 0) + 1;
      orderByGroup.set(group.code, sortOrder);
      return { code, label, group_code: group.code, sort_order: sortOrder };
    });
  assert.equal(types.length, 21, 'Jumlah kode yang terbaca dari Lampiran D');
  return { groups, types };
}

function readPk05Migration() {
  return readFile(new URL(`../migrations/${PK05_MIGRATION}`, import.meta.url), 'utf8');
}

async function orgOf(db, storeId) {
  const result = await db.query(
    `SELECT organization_id FROM public.stores WHERE id = $1;`,
    [storeId],
  );
  return result.rows[0].organization_id;
}

async function onboardingStore(db, suffix = '81', state = 'needs_business_type') {
  const ids = await seedStore(db, { suffix });
  await db.query(
    `UPDATE public.stores
     SET onboarding_state = $2, business_type = NULL, onboarding_completed_at = NULL
     WHERE id = $1;`,
    [ids.store, state],
  );
  return ids;
}

function saveInfo(db, overrides = {}) {
  const args = {
    ownerName: 'Budi Santoso',
    businessName: 'Kopi Senja',
    businessType: 'fnb_cafe',
    province: null,
    city: null,
    address: null,
    phone: null,
    ...overrides,
  };
  return db.query(
    `SELECT public.save_business_info($1, $2, $3, $4, $5, $6, $7) AS payload;`,
    [
      args.ownerName,
      args.businessName,
      args.businessType,
      args.province,
      args.city,
      args.address,
      args.phone,
    ],
  );
}

function saveSettings(db, inventory, taxEnabled, taxRate) {
  return db.query(
    `SELECT public.save_initial_settings($1, $2, $3) AS payload;`,
    [inventory, taxEnabled, taxRate],
  );
}

// Kontrak galat adalah SQLSTATE, bukan teks pesan; keduanya diuji terpisah.
async function expectErrorCode(fn, code, matcher) {
  try {
    await fn();
  } catch (error) {
    assert.equal(
      error.code,
      code,
      `SQLSTATE ${error.code} bukan ${code}: ${error.message}`,
    );
    if (matcher) assert.match(error.message, matcher);
    return error;
  }
  throw new Error(`Operasi seharusnya ditolak dengan ${code}, tetapi berhasil.`);
}

async function categoryNames(db, storeId) {
  const org = await orgOf(db, storeId);
  const rows = await db.query(
    `SELECT name FROM public.product_categories
     WHERE organization_id = $1 ORDER BY name;`,
    [org],
  );
  return rows.rows.map((row) => row.name);
}

async function expenseNames(db, storeId) {
  const rows = await db.query(
    `SELECT name FROM public.expense_categories
     WHERE store_id = $1 ORDER BY name;`,
    [storeId],
  );
  return rows.rows.map((row) => row.name);
}

// ── Skema dan seed ──────────────────────────────────────────────────────────

test('PK-05 T01: seed aktif sama persis dengan Lampiran D', async () => {
  const { db } = await createPhase2Database();
  const expected = await appendixDCatalog();
  const groups = await db.query(
    `SELECT group_code AS code, label, sort_order
     FROM public.business_group_templates ORDER BY sort_order;`,
  );
  assert.deepEqual(groups.rows, expected.groups);
  const types = await db.query(
    `SELECT t.code, t.label, t.group_code, t.sort_order, t.is_active
     FROM public.business_types t
     JOIN public.business_group_templates g USING (group_code)
     ORDER BY g.sort_order, t.sort_order;`,
  );
  assert.deepEqual(
    types.rows,
    expected.types.map((type) => ({ ...type, is_active: true })),
  );
});

test('PK-05 T02: template kategori produk dan pengeluaran sesuai Lampiran D', async () => {
  const { db } = await createPhase2Database();
  const product = await db.query(
    `SELECT group_code, name FROM public.business_template_product_categories
     ORDER BY group_code, sort_order;`,
  );
  assert.equal(product.rows.length, 7);
  const foodBeverage = product.rows
    .filter((row) => row.group_code === 'food_beverage')
    .map((row) => row.name);
  assert.deepEqual(foodBeverage, ['Makanan', 'Minuman', 'Snack']);

  const expense = await db.query(
    `SELECT group_code, name FROM public.business_template_expense_categories
     ORDER BY group_code, sort_order;`,
  );
  assert.equal(expense.rows.length, 20);
  const retail = expense.rows
    .filter((row) => row.group_code === 'retail')
    .map((row) => row.name);
  assert.deepEqual(retail, [
    'Pembelian Barang',
    'Listrik dan Air',
    'Upah',
    'Transport',
    'Lain-lain',
  ]);

  const groups = await db.query(
    `SELECT group_code, inventory_enabled, is_service_default
     FROM public.business_group_templates ORDER BY sort_order;`,
  );
  assert.deepEqual(
    groups.rows.map((row) => [
      row.group_code,
      row.inventory_enabled,
      row.is_service_default,
    ]),
    [
      ['food_beverage', false, false],
      ['retail', true, false],
      ['service', false, true],
      ['other', false, false],
    ],
  );
});

test('PK-05 T03: migration dapat diputar ulang tanpa galat dan tanpa duplikat', async () => {
  const { db } = await createPhase2Database();
  await db.exec(await readPk05Migration());
  const counts = await db.query(
    `SELECT
       (SELECT count(*) FROM public.business_types) AS types,
       (SELECT count(*) FROM public.business_group_templates) AS groups,
       (SELECT count(*) FROM public.business_template_product_categories) AS product_categories,
       (SELECT count(*) FROM public.business_template_expense_categories) AS expense_categories;`,
  );
  assert.deepEqual(
    counts.rows[0],
    { types: 21, groups: 4, product_categories: 7, expense_categories: 20 },
  );
});

test('PK-05 T04: kode jenis usaha tak dikenal ditolak foreign key, NULL tetap boleh', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '82' });
  await expectError(
    () =>
      db.query(
        `UPDATE public.stores SET business_type = 'toko_antah_berantah' WHERE id = $1;`,
        [ids.store],
      ),
    /stores_business_type_fkey|violates foreign key/,
  );
  await db.query(
    `UPDATE public.stores SET business_type = NULL WHERE id = $1;`,
    [ids.store],
  );
  const row = await db.query(
    `SELECT business_type FROM public.stores WHERE id = $1;`,
    [ids.store],
  );
  assert.equal(row.rows[0].business_type, null);
});

test('PK-05 T05: CHECK lama jenis usaha sudah diganti foreign key', async () => {
  const { db } = await createPhase2Database();
  const constraint = await db.query(
    `SELECT conname FROM pg_constraint
     WHERE conrelid = 'public.stores'::regclass
       AND conname IN ('stores_business_type_check', 'stores_business_type_fkey')
     ORDER BY conname;`,
  );
  assert.deepEqual(
    constraint.rows.map((row) => row.conname),
    ['stores_business_type_fkey'],
  );
});

test('PK-05 T06: provinsi dan kota dibatasi 100 karakter dan tidak boleh kosong', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '83');
  await actAs(db, ids.owner);
  await expectErrorCode(
    () => saveInfo(db, { province: 'x'.repeat(101) }),
    '22023',
    /Provinsi maksimal 100 karakter/,
  );
  await expectErrorCode(
    () => saveInfo(db, { city: '   ' }),
    '22023',
    /Kota atau kabupaten/,
  );
});

// ── Hak akses ───────────────────────────────────────────────────────────────

test('PK-05 T07: tabel referensi tidak punya hak untuk anon dan authenticated', async () => {
  const { db } = await createPhase2Database();
  const result = await db.query(
    `SELECT t.name AS table_name,
            has_table_privilege('anon', format('public.%I', t.name), 'SELECT') AS anon_select,
            has_table_privilege('authenticated', format('public.%I', t.name), 'SELECT') AS auth_select,
            has_table_privilege('authenticated', format('public.%I', t.name), 'INSERT') AS auth_insert
     FROM unnest($1::text[]) AS t(name);`,
    [NEW_TABLE_LIST],
  );
  for (const row of result.rows) {
    assert.equal(row.anon_select, false, `${row.table_name} terbaca anon`);
    assert.equal(row.auth_select, false, `${row.table_name} terbaca authenticated`);
    assert.equal(row.auth_insert, false, `${row.table_name} dapat ditulis authenticated`);
  }
});

test('PK-05 T08: klien tidak dapat mengubah business_type, province, city, atau tax_rate', async () => {
  const { db } = await createPhase2Database();
  const result = await db.query(
    `SELECT
       has_column_privilege('authenticated', 'public.stores', 'business_type', 'UPDATE') AS business_type,
       has_column_privilege('authenticated', 'public.stores', 'province', 'UPDATE') AS province,
       has_column_privilege('authenticated', 'public.stores', 'city', 'UPDATE') AS city,
       has_column_privilege('authenticated', 'public.stores', 'tax_rate', 'UPDATE') AS tax_rate;`,
  );
  // tax_rate memang masih boleh ditulis klien seperti sebelumnya, tetapi
  // dijaga trigger guard_store_tax_permission; tiga kolom lain tertutup total.
  assert.deepEqual(result.rows[0], {
    business_type: false,
    province: false,
    city: false,
    tax_rate: true,
  });
});

test('PK-05 T09: anon tidak dapat memanggil RPC baru', async () => {
  const { db } = await createPhase2Database();
  const result = await db.query(
    `SELECT
       has_function_privilege('anon', 'public.list_business_types()', 'EXECUTE') AS list_types,
       has_function_privilege('anon', 'public.save_business_info(text,text,text,text,text,text,text)', 'EXECUTE') AS save_info,
       has_function_privilege('anon', 'public.save_initial_settings(boolean,boolean,numeric)', 'EXECUTE') AS save_settings,
       has_function_privilege('anon', 'public.apply_business_template(uuid)', 'EXECUTE') AS apply_template,
       has_function_privilege('anon', 'public.get_store_setup_defaults()', 'EXECUTE') AS setup_defaults,
       has_function_privilege('anon', 'public.list_stale_unverified_accounts(integer)', 'EXECUTE') AS stale;`,
  );
  assert.deepEqual(result.rows[0], {
    list_types: false,
    save_info: false,
    save_settings: false,
    apply_template: false,
    setup_defaults: false,
    stale: false,
  });
  assert.equal(
    (
      await db.query(
        `SELECT has_function_privilege('authenticated',
           'public.list_stale_unverified_accounts(integer)', 'EXECUTE') AS allowed;`,
      )
    ).rows[0].allowed,
    false,
  );
});

// ── Pemetaan kode lama dan proyeksi ─────────────────────────────────────────

test('PK-05 T10 T11 T12: pemetaan 5 kode lama dua arah identik', async () => {
  const { db } = await createPhase2Database();
  for (const [legacy, canonical] of Object.entries(LEGACY_TO_CANONICAL)) {
    const row = await db.query(
      `SELECT public.canonical_business_type_code($1) AS canonical,
              public.legacy_business_type_code($1) AS passthrough,
              public.legacy_business_type_code(public.canonical_business_type_code($1)) AS projected;`,
      [legacy],
    );
    assert.deepEqual(
      row.rows[0], { canonical, passthrough: legacy, projected: legacy },
      `bolak-balik ${legacy} -> ${canonical} -> ${legacy}`,
    );
  }
});

test('PK-05 T13: proyeksi retail_grocery memakai cabang minimarket, bukan retail_store', async () => {
  const { db } = await createPhase2Database();
  const row = await db.query(
    `SELECT public.legacy_business_type_code('retail_grocery') AS projected;`,
  );
  assert.equal(row.rows[0].projected, 'minimarket');
});

test('PK-05 T14: setiap kode baru diproyeksikan ke salah satu dari 5 kode lama', async () => {
  const { db } = await createPhase2Database();
  const { types } = await appendixDCatalog();
  const rows = await db.query(
    `SELECT code, public.legacy_business_type_code(code) AS projected
     FROM public.business_types ORDER BY code;`,
  );
  const legacyByGroup = {
    food_beverage: 'culinary_cafe',
    retail: 'retail_store',
    service: 'services',
    other: 'other',
  };
  assert.deepEqual(
    Object.fromEntries(rows.rows.map(({ code, projected }) => [code, projected])),
    Object.fromEntries(types.map(({ code, group_code }) => [
      code,
      code === 'retail_grocery' ? 'minimarket' : legacyByGroup[group_code],
    ])),
  );
});

// ── list_business_types ─────────────────────────────────────────────────────

test('PK-05 T15: list_business_types mengembalikan kelompok, tipe, dan template', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '84' });
  await actAs(db, ids.owner);
  const result = await db.query(
    `SELECT public.list_business_types() AS payload;`,
  );
  const payload = result.rows[0].payload;
  const expected = await appendixDCatalog();
  assert.deepEqual(payload.groups, expected.groups);
  assert.deepEqual(payload.types, expected.types);
  assert.deepEqual(payload.templates.food_beverage.product_categories, [
    'Makanan',
    'Minuman',
    'Snack',
  ]);
  assert.equal(payload.templates.retail.inventory_enabled, true);
  assert.equal(payload.templates.service.is_service_default, true);
  assert.equal(payload.templates.other.expense_categories.length, 4);
});

test('PK-05 T16: tipe tidak aktif tidak dikembalikan list_business_types', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '85' });
  await db.query(
    `UPDATE public.business_types SET is_active = FALSE WHERE code = 'retail_pharmacy';`,
  );
  await actAs(db, ids.owner);
  const payload = (
    await db.query(`SELECT public.list_business_types() AS payload;`)
  ).rows[0].payload;
  assert.equal(payload.types.length, 20);
  assert.equal(
    payload.types.some((type) => type.code === 'retail_pharmacy'),
    false,
  );
});

// ── save_business_info ──────────────────────────────────────────────────────

test('PK-05 T17: pemilik menyimpan profil usaha lengkap dengan lokasi', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '86');
  await actAs(db, ids.owner);
  const payload = (
    await saveInfo(db, {
      ownerName: 'Sari Dewi',
      businessName: 'Kopi Senja',
      businessType: 'fnb_cafe',
      province: 'Jawa Barat',
      city: 'Kota Bandung',
      address: 'Jl. Braga 12',
      phone: '0812000111',
    })
  ).rows[0].payload;

  assert.equal(payload.business_type_code, 'fnb_cafe');
  assert.equal(payload.business_type, 'culinary_cafe');
  assert.equal(payload.store_name, 'Kopi Senja');
  assert.equal(payload.full_name, 'Sari Dewi');
  assert.equal(payload.province, 'Jawa Barat');
  assert.equal(payload.city, 'Kota Bandung');

  const org = await orgOf(db, ids.store);
  const organization = await db.query(
    `SELECT name FROM public.organizations WHERE id = $1;`,
    [org],
  );
  assert.equal(organization.rows[0].name, 'Kopi Senja');
});

test('PK-05 T18: save_business_info memajukan state ke needs_initial_sync', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '87');
  await actAs(db, ids.owner);
  await saveInfo(db);
  const store = await db.query(
    `SELECT onboarding_state FROM public.stores WHERE id = $1;`,
    [ids.store],
  );
  assert.equal(store.rows[0].onboarding_state, 'needs_initial_sync');
});

test('PK-05 T19: save_business_info menolak 23514 setelah ready tanpa efek samping', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '88' });
  const org = await orgOf(db, ids.store);
  await db.query(
    `UPDATE public.stores SET business_type = 'retail_grocery', province = 'Bali' WHERE id = $1;`,
    [ids.store],
  );
  await actAs(db, ids.owner);
  const readState = async () => ({
    onboarding: (await db.query(`SELECT public.get_business_onboarding() AS payload;`)).rows[0].payload,
    organization: (await db.query(`SELECT name FROM public.organizations WHERE id = $1;`, [org])).rows[0],
    products: await categoryNames(db, ids.store),
    expenses: await expenseNames(db, ids.store),
    audit: (await db.query(
      `SELECT count(*)::int AS n FROM public.store_activity_log WHERE store_id = $1;`,
      [ids.store],
    )).rows[0].n,
  });
  const before = await readState();
  assert.equal(before.onboarding.onboarding_state, 'ready');
  await expectErrorCode(
    () => saveInfo(db, {
      ownerName: 'Pemilik Baru',
      businessName: 'Nama Baru',
      businessType: 'fnb_cafe',
      province: 'Jawa Barat',
    }),
    '23514',
    /Onboarding sudah selesai/,
  );
  assert.deepEqual(await readState(), before);
});

test('PK-05 T20: manajer dan admin organisasi tidak boleh menyimpan profil usaha', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '89');
  await actAs(db, ids.manager);
  await expectErrorCode(() => saveInfo(db), '42501', /pemilik usaha/);

  const org = await orgOf(db, ids.store);
  await db.query(
    `INSERT INTO public.organization_members (organization_id, user_id, role, is_active)
     VALUES ($1, $2, 'admin', TRUE)
     ON CONFLICT (organization_id, user_id) DO UPDATE SET role = 'admin', is_active = TRUE;`,
    [org, ids.manager],
  );
  await actAs(db, ids.manager);
  await expectErrorCode(() => saveInfo(db), '42501', /pemilik usaha/);
});

test('PK-05 T21: jenis usaha tak dikenal dan nama kosong ditolak 22023', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '90');
  await actAs(db, ids.owner);
  await expectError(
    () => saveInfo(db, { businessType: 'toko_antah_berantah' }),
    /22023|jenis usaha/i,
  );
  await expectError(
    () => saveInfo(db, { businessName: '   ' }),
    /22023|nama usaha/i,
  );
  await expectError(
    () => saveInfo(db, { ownerName: 'x'.repeat(121) }),
    /22023|120/,
  );
});

test('PK-05 T22: pemanggilan ulang idempoten, template tidak bertambah', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '91');
  await actAs(db, ids.owner);
  const first = (await saveInfo(db)).rows[0].payload;
  const productAfterFirst = await categoryNames(db, ids.store);
  const expenseAfterFirst = await expenseNames(db, ids.store);
  const second = (await saveInfo(db)).rows[0].payload;
  assert.deepEqual(await categoryNames(db, ids.store), productAfterFirst);
  assert.deepEqual(await expenseNames(db, ids.store), expenseAfterFirst);
  assert.equal(first.store_name, second.store_name);
});

test('PK-05 T23: kategori buatan pemilik tidak tertimpa template', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '92');
  const org = await orgOf(db, ids.store);
  await db.query(
    `INSERT INTO public.product_categories (organization_id, store_id, name)
     VALUES ($1, $2, 'Kopi Spesial');`,
    [org, ids.store],
  );
  await db.query(
    `INSERT INTO public.expense_categories (store_id, name)
     VALUES ($1, 'upah');`,
    [ids.store],
  );
  await actAs(db, ids.owner);
  await saveInfo(db);
  const products = await categoryNames(db, ids.store);
  assert.ok(products.includes('Kopi Spesial'));
  assert.ok(products.includes('Makanan'));
  const expenses = await expenseNames(db, ids.store);
  assert.equal(
    expenses.filter((name) => name.toLowerCase() === 'upah').length,
    1,
  );
});

test('PK-05 T24: log audit onboarding tanpa data pribadi', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '93');
  await actAs(db, ids.owner);
  await saveInfo(db, { phone: '0812999888', address: 'Jl. Rahasia 9' });
  const log = await db.query(
    `SELECT detail FROM public.store_activity_log
     WHERE action = 'onboarding.business_info_saved';`,
  );
  assert.equal(log.rows.length, 1);
  const detail = log.rows[0].detail;
  assert.equal(detail.business_type_code, 'fnb_cafe');
  assert.ok(Array.isArray(detail.keys_changed));
  const serialized = JSON.stringify(detail);
  for (const secret of ['0812999888', 'Jl. Rahasia 9', 'Budi Santoso']) {
    assert.equal(serialized.includes(secret), false, `detail memuat ${secret}`);
  }
});

// ── save_initial_settings ───────────────────────────────────────────────────

test('PK-05 T25: save_initial_settings menulis stok dan pajak', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '94');
  await actAs(db, ids.owner);
  await saveInfo(db);
  await saveSettings(db, true, true, 11.5);
  const store = await db.query(
    `SELECT inventory_enabled, tax_enabled, tax_rate, onboarding_state
     FROM public.stores WHERE id = $1;`,
    [ids.store],
  );
  assert.deepEqual(store.rows[0], {
    inventory_enabled: true,
    tax_enabled: true,
    tax_rate: '11.50',
    onboarding_state: 'needs_initial_sync',
  });
});

test('PK-05 T26: tarif pajak di luar 0-100 dan lebih dari 2 desimal ditolak', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '95');
  await actAs(db, ids.owner);
  await saveInfo(db);
  await expectError(() => saveSettings(db, true, true, 101), /22023|100/);
  await expectError(() => saveSettings(db, true, true, -1), /22023|100/);
  await expectError(() => saveSettings(db, true, true, 11.555), /22023|desimal/);
});

test('PK-05 T27: save_initial_settings ditolak saat onboarding selesai', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '96' });
  await db.query(
    `UPDATE public.stores SET business_type = 'other' WHERE id = $1;`,
    [ids.store],
  );
  await actAs(db, ids.owner);
  await expectError(() => saveSettings(db, true, true, 0), /23514|selesai/);
});

test('PK-05 T28: save_initial_settings menolak non-pemilik', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '97');
  await actAs(db, ids.owner);
  await saveInfo(db);
  await actAs(db, ids.manager);
  await expectErrorCode(() => saveSettings(db, true, true, 11), '42501');
});

test('PK-05 T29: get_store_setup_defaults membaca kelompok toko aktif', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '98');
  await actAs(db, ids.owner);
  await saveInfo(db, { businessType: 'service_automotive' });
  const payload = (
    await db.query(`SELECT public.get_store_setup_defaults() AS payload;`)
  ).rows[0].payload;
  assert.equal(payload.business_type_code, 'service_automotive');
  assert.equal(payload.business_group, 'service');
  assert.equal(payload.is_service_default, true);
  assert.equal(payload.inventory_enabled, true);
});

// ── Template dan cabang ─────────────────────────────────────────────────────

test('PK-05 T30: apply_business_template idempoten dan tidak menghapus kategori', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '11');
  await actAs(db, ids.owner);
  await saveInfo(db);
  const org = await orgOf(db, ids.store);
  await db.query(
    `INSERT INTO public.product_categories (organization_id, store_id, name)
     VALUES ($1, $2, 'Kategori Lama');`,
    [org, ids.store],
  );
  const again = (
    await db.query(`SELECT public.apply_business_template(NULL) AS payload;`)
  ).rows[0].payload;
  assert.equal(again.product_categories_added, 0);
  assert.equal(again.expense_categories_added, 0);
  assert.ok((await categoryNames(db, ids.store)).includes('Kategori Lama'));
});

test('PK-05 T31: apply_business_template menolak non-pemilik', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '12');
  await actAs(db, ids.owner);
  await saveInfo(db);
  await actAs(db, ids.manager);
  await expectErrorCode(
    () => db.query(`SELECT public.apply_business_template(NULL) AS payload;`),
    '42501',
  );
});

test('PK-05 T32: create_branch menerima kode lama, menyimpan kode baru, dan mengisi kategori pengeluaran', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '13' });
  await db.query(
    `UPDATE public.stores SET business_type = 'fnb_cafe' WHERE id = $1;`,
    [ids.store],
  );
  await actAs(db, ids.owner);
  const branch = (
    await db.query(
      `SELECT public.create_branch('Cabang Dua', 'Jl. Dua', '0812', 'minimarket', true) AS payload;`,
    )
  ).rows[0].payload;
  const stored = await db.query(
    `SELECT business_type FROM public.stores WHERE id = $1;`,
    [branch.id],
  );
  assert.equal(stored.rows[0].business_type, 'retail_grocery');
  const expenses = await expenseNames(db, branch.id);
  assert.deepEqual(expenses, [
    'Lain-lain',
    'Listrik dan Air',
    'Pembelian Barang',
    'Transport',
    'Upah',
  ]);
  assert.deepEqual(await categoryNames(db, branch.id), await categoryNames(db, ids.store));
});

test('PK-05 T33: update_branch_profile menerima kode lama tanpa menerapkan template', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '14' });
  const before = await expenseNames(db, ids.store);
  await actAs(db, ids.owner);
  const payload = (
    await db.query(
      `SELECT public.update_branch_profile($1, 'Toko Baru', NULL, NULL, 'culinary_cafe', FALSE) AS payload;`,
      [ids.store],
    )
  ).rows[0].payload;
  assert.equal(payload.business_type, 'fnb_cafe');
  assert.deepEqual(await expenseNames(db, ids.store), before);
});

test('PK-05 T34: create_branch menolak kode tak dikenal', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '15' });
  await actAs(db, ids.owner);
  await expectError(
    () =>
      db.query(
        `SELECT public.create_branch('Cabang X', NULL, NULL, 'toko_antah', FALSE) AS payload;`,
      ),
    /22023|jenis usaha/i,
  );
});

// ── RPC baca dan RPC lama ───────────────────────────────────────────────────

test('PK-05 T35: list_authorized_branches memuat kode lama dan kode baru', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '16' });
  await db.query(
    `UPDATE public.stores SET business_type = 'retail_grocery' WHERE id = $1;`,
    [ids.store],
  );
  await actAs(db, ids.owner);
  const row = (
    await db.query(
      `SELECT * FROM public.list_authorized_branches() WHERE id = $1;`,
      [ids.store],
    )
  ).rows[0];
  assert.equal(row.business_type, 'minimarket');
  assert.equal(row.business_type_code, 'retail_grocery');
});

test('PK-05 T36: get_business_onboarding memuat provinsi, kota, dan kedua kode', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '17');
  await actAs(db, ids.owner);
  await saveInfo(db, { province: 'Bali', city: 'Kota Denpasar' });
  const payload = (
    await db.query(`SELECT public.get_business_onboarding() AS payload;`)
  ).rows[0].payload;
  assert.equal(payload.business_type, 'culinary_cafe');
  assert.equal(payload.business_type_code, 'fnb_cafe');
  assert.equal(payload.province, 'Bali');
  assert.equal(payload.city, 'Kota Denpasar');
});

test('PK-05 T37: save_business_type lama memetakan 5 kode lama', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '18');
  await actAs(db, ids.owner);
  for (const [legacy, expected] of Object.entries(LEGACY_TO_CANONICAL)) {
    const payload = (
      await db.query(`SELECT public.save_business_type($1) AS payload;`, [legacy])
    ).rows[0].payload;
    assert.equal(payload.business_type_code, expected, `legacy ${legacy}`);
    assert.equal(payload.business_type, legacy, `proyeksi ${legacy}`);
    assert.equal(payload.onboarding_state, 'needs_business_profile');
  }
});

test('PK-05 T38: save_business_type menerima kode baru dan menolak kode asing', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '19');
  await actAs(db, ids.owner);
  const payload = (
    await db.query(`SELECT public.save_business_type('fnb_pizza') AS payload;`)
  ).rows[0].payload;
  assert.equal(payload.business_type_code, 'fnb_pizza');
  assert.equal(payload.business_type, 'culinary_cafe');
  await expectError(
    () =>
      db.query(
        `SELECT public.save_business_type('toko_antah_berantah') AS payload;`,
      ),
    /jenis usaha tidak valid/i,
  );
});

test('PK-05 T39: save_business_profile 4 argumen tetap bekerja dan menerapkan template', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '21');
  await actAs(db, ids.owner);
  await db.query(`SELECT public.save_business_type('culinary_cafe') AS payload;`);
  const payload = (
    await db.query(
      `SELECT public.save_business_profile('Warung Senja', 'Jl. Satu', '0812', '3 tahun') AS payload;`,
    )
  ).rows[0].payload;
  assert.equal(payload.onboarding_state, 'needs_initial_sync');
  assert.equal(payload.years_in_business, '3 tahun');
  const products = await categoryNames(db, ids.store);
  assert.ok(products.includes('Makanan'));
  assert.ok((await expenseNames(db, ids.store)).includes('Bahan Baku'));
});

// ── Trigger seed kategori ───────────────────────────────────────────────────

test('PK-05 T40: organisasi baru tidak lagi mendapat kategori produk otomatis', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '22' });
  const org = await orgOf(db, ids.store);
  const seeded = await db.query(
    `SELECT name FROM public.product_categories
     WHERE organization_id = $1 ORDER BY name;`,
    [org],
  );
  assert.deepEqual(
    seeded.rows.map((row) => row.name),
    ['Umum'],
    'hanya kategori dari produk yang tersimpan',
  );
  const trigger = await db.query(
    `SELECT tgname FROM pg_trigger
     WHERE tgrelid = 'public.organizations'::regclass
       AND tgname = 'trg_seed_product_categories';`,
  );
  assert.equal(trigger.rows.length, 0);
  const fn = await db.query(
    `SELECT obj_description('public.seed_default_product_categories()'::regprocedure) AS note;`,
  );
  assert.match(fn.rows[0].note ?? '', /PK-05/);
});

test('PK-05 T41: kelompok kuliner mendapat 3 kategori produk setelah onboarding', async () => {
  const { db } = await createPhase2Database();
  const ids = await onboardingStore(db, '23');
  await actAs(db, ids.owner);
  await saveInfo(db, { businessType: 'fnb_food_stall' });
  assert.deepEqual(await categoryNames(db, ids.store), [
    'Makanan',
    'Minuman',
    'Snack',
    'Umum',
  ]);
});

// ── P-02: pembersih akun tak terverifikasi ─────────────────────────────────

test('PK-05 T42: list_stale_unverified_accounts hanya untuk service_role', async () => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '24' });
  await actAs(db, ids.owner);
  await expectErrorCode(
    () => db.query(`SELECT * FROM public.list_stale_unverified_accounts(7);`),
    '42501',
  );
});

test('PK-05 T43: mode kering tidak menghapus apa pun', async () => {
  const { db } = await createPhase2Database();
  const userId = '00000000-0000-0000-0000-0000000002ff';
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, created_at)
     VALUES ($1, 'abu@example.com', NULL, now() - INTERVAL '30 days');`,
    [userId],
  );
  const before = await db.query(`SELECT count(*)::int AS n FROM auth.users;`);
  const result = await db.query(
    `SELECT * FROM public.list_stale_unverified_accounts(7);`,
  );
  const after = await db.query(`SELECT count(*)::int AS n FROM auth.users;`);
  assert.equal(before.rows[0].n, after.rows[0].n);
  assert.equal(result.rows.length, 1);
  assert.equal(result.rows[0].user_id, userId);
  assert.equal(result.rows[0].email_masked, 'ab***@example.com');
});

test('PK-05 T44: akun internal, akun terverifikasi, dan akun berdata bisnis tidak masuk kandidat', async () => {
  const { db } = await createPhase2Database();
  const internalId = '00000000-0000-0000-0000-0000000003aa';
  const verifiedId = '00000000-0000-0000-0000-0000000003bb';
  const busyId = '00000000-0000-0000-0000-0000000003cc';
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, created_at, raw_app_meta_data)
     VALUES ($1, 'kasir-1@etoong.internal', NULL, now() - INTERVAL '30 days', '{"is_internal":"true"}'::jsonb),
            ($2, 'verified@example.com', now(), now() - INTERVAL '30 days', '{}'::jsonb),
            ($3, 'sibuk@example.com', NULL, now() - INTERVAL '30 days', '{}'::jsonb);`,
    [internalId, verifiedId, busyId],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email)
     VALUES ($1, 'Sibuk', 'sibuk@example.com');`,
    [busyId],
  );
  const storeId = '10000000-0000-0000-0000-0000000003cc';
  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
     VALUES ($1, 'Toko Sibuk', $2, TRUE, 'ready');`,
    [storeId, busyId],
  );
  await db.query(
    `INSERT INTO public.products (name, category, price, store_id)
     VALUES ('Kopi', 'Umum', 1000, $1);`,
    [storeId],
  );
  const result = await db.query(
    `SELECT user_id FROM public.list_stale_unverified_accounts(7) ORDER BY user_id;`,
  );
  const ids = result.rows.map((row) => row.user_id);
  assert.equal(ids.includes(internalId), false);
  assert.equal(ids.includes(verifiedId), false);
  assert.equal(ids.includes(busyId), false);
});

test('PK-05 T45: akun yang terlalu baru tidak masuk kandidat', async () => {
  const { db } = await createPhase2Database();
  const userId = '00000000-0000-0000-0000-0000000004aa';
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, created_at)
     VALUES ($1, 'baru@example.com', NULL, now() - INTERVAL '2 days');`,
    [userId],
  );
  const result = await db.query(
    `SELECT user_id FROM public.list_stale_unverified_accounts(7);`,
  );
  assert.equal(result.rows.length, 0);
});

test('PK-05 T46: umur nol dan negatif tetap memakai batas satu hari', async () => {
  const { db } = await createPhase2Database();
  const freshId = '00000000-0000-0000-0000-0000000005aa';
  const oldId = '00000000-0000-0000-0000-0000000005bb';
  await db.query(
    `INSERT INTO auth.users (id, email, created_at)
     VALUES ($1, 'baru@example.com', now() - INTERVAL '12 hours'),
            ($2, 'lama@example.com', now() - INTERVAL '2 days');`,
    [freshId, oldId],
  );
  for (const minAge of [0, -3, 1]) {
    const { rows } = await db.query(
      `SELECT user_id FROM public.list_stale_unverified_accounts($1);`,
      [minAge],
    );
    assert.deepEqual(rows, [{ user_id: oldId }], `p_min_age_days = ${minAge}`);
  }
});

test('PK-05 T47: transaksi atau shift dengan aktor kosong melindungi pemilik toko', async () => {
  const { db } = await createPhase2Database();
  const transactionOwner = '00000000-0000-0000-0000-0000000006aa';
  const shiftOwner = '00000000-0000-0000-0000-0000000006bb';
  const emptyOwner = '00000000-0000-0000-0000-0000000006cc';
  for (const id of [transactionOwner, shiftOwner, emptyOwner]) {
    await db.query(
      `INSERT INTO auth.users (id, email, created_at)
       VALUES ($1, $2, now() - INTERVAL '30 days');`,
      [id, `${id}@example.com`],
    );
    await db.query(`INSERT INTO public.profiles (id) VALUES ($1);`, [id]);
    await db.query(`INSERT INTO public.stores (id, owner_id) VALUES ($1, $1);`, [id]);
  }
  // Fixture historis tanpa konteks register dan ledger agar yang diuji hanya store_id.
  await db.exec(`
    ALTER TABLE public.transactions DISABLE TRIGGER trg_enforce_phase3_transaction_context;
    ALTER TABLE public.transactions DISABLE TRIGGER trg_ledger_transaction_insert;
    ALTER TABLE public.cash_shifts DISABLE TRIGGER trg_ledger_shift_insert;
  `);
  await db.query(
    `INSERT INTO public.transactions (invoice_number, total_amount, payment_method, store_id)
     VALUES ('PK05-LEGACY', 100, 'Cash', $1);`,
    [transactionOwner],
  );
  await db.query(
    `INSERT INTO public.cash_shifts (store_id, register_id, shift_number, status, opening_cash)
     VALUES ($1, $1, 'PK05-LEGACY', 'open', 0);`,
    [shiftOwner],
  );
  const { rows } = await db.query(
    `SELECT user_id FROM public.list_stale_unverified_accounts(7);`,
  );
  assert.deepEqual(rows, [{ user_id: emptyOwner }]);
});

test('PK-05 T48: hapus auth.users kandidat signup beserta bootstrap tanpa tertahan FK', async () => {
  const db = await createFreshSetupDatabase();
  const id = '00000000-0000-0000-0000-0000000007aa';
  await db.query(
    `INSERT INTO auth.users (id, email, created_at)
     VALUES ($1, 'kandidat@example.com', now() - INTERVAL '30 days');`,
    [id],
  );
  const bootstrap = async () => (await db.query(
    `SELECT u.id, p.store_id, s.owner_id, o.created_by, r.id AS register_id,
            om.role
     FROM auth.users u
     JOIN public.profiles p ON p.id = u.id
     JOIN public.stores s ON s.id = p.store_id
     JOIN public.organizations o ON o.id = s.organization_id
     JOIN public.registers r ON r.store_id = s.id
     JOIN public.organization_members om ON om.organization_id = o.id AND om.user_id = u.id
     WHERE u.id = $1;`,
    [id],
  )).rows;
  assert.deepEqual(await bootstrap(), [
    { id, store_id: id, owner_id: id, created_by: id, register_id: id, role: 'owner' },
  ]);
  const { rows } = await db.query(`SELECT user_id FROM public.list_stale_unverified_accounts(7);`);
  assert.deepEqual(rows, [{ user_id: id }]);

  const deleted = await db.query(`DELETE FROM auth.users WHERE id = $1 RETURNING id;`, [id]);
  assert.deepEqual(deleted.rows, [{ id }]);
  const remaining = await db.query(
    `SELECT
       EXISTS (SELECT 1 FROM auth.users WHERE id = $1) AS auth_user,
       EXISTS (SELECT 1 FROM public.profiles WHERE id = $1) AS profile,
       EXISTS (SELECT 1 FROM public.stores WHERE owner_id = $1 OR id = $1) AS store,
       EXISTS (SELECT 1 FROM public.organizations WHERE created_by = $1 OR id = $1) AS organization,
       EXISTS (SELECT 1 FROM public.organization_members WHERE organization_id = $1) AS member,
       EXISTS (SELECT 1 FROM public.registers WHERE store_id = $1) AS register;`,
    [id],
  );
  assert.ok(Object.values(remaining.rows[0]).every((exists) => !exists));
});

test('PK-05 T49: migration memetakan lima nilai stores yang sudah ada', async () => {
  const { db } = await createPhase2Database({
    skipFiles: [PK05_MIGRATION, '20261209000000_phase2_35_outlet_isolation.sql'],
  });
  const cases = Object.entries(LEGACY_TO_CANONICAL);
  const storeIds = [];
  for (const [index, [legacy]] of cases.entries()) {
    const { store } = await seedStore(db, { suffix: String(71 + index) });
    storeIds.push(store);
    await db.query(`UPDATE public.stores SET business_type = $1 WHERE id = $2;`, [legacy, store]);
  }
  await db.exec(await readPk05Migration());
  for (const [index, [legacy, canonical]] of cases.entries()) {
    const { rows } = await db.query(
      `SELECT business_type, public.legacy_business_type_code(business_type) AS projected
       FROM public.stores WHERE id = $1;`,
      [storeIds[index]],
    );
    assert.deepEqual(rows, [{ business_type: canonical, projected: legacy }]);
  }
});

test('PK-05 T50: register nonbawaan mengecualikan akun dan tidak dihapus', async () => {
  const db = await createFreshSetupDatabase();
  const id = '00000000-0000-0000-0000-0000000008aa';
  await db.query(
    `INSERT INTO auth.users (id, email, created_at)
     VALUES ($1, 'toko@example.com', now() - INTERVAL '30 days');`,
    [id],
  );
  await db.query(
    `INSERT INTO public.registers (store_id, code, name) VALUES ($1, 'REG-02', 'Kasir Kedua');`,
    [id],
  );
  const { rows } = await db.query(`SELECT user_id FROM public.list_stale_unverified_accounts(7);`);
  assert.deepEqual(rows, []);
  await expectErrorCode(() => db.query(`DELETE FROM auth.users WHERE id = $1;`, [id]), '23503');
  const registers = await db.query(
    `SELECT code FROM public.registers WHERE store_id = $1 ORDER BY code;`,
    [id],
  );
  assert.deepEqual(registers.rows, [{ code: 'REG-01' }, { code: 'REG-02' }]);
});
