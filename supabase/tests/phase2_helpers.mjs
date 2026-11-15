// Helper integration test Phase 2: baseline schema + migration aditif.
// PGlite = PostgreSQL asli (WASM) yang berjalan lokal; tidak menyentuh
// project Supabase staging/produksi.
import { readFile, readdir } from 'node:fs/promises';

import { PGlite } from '@electric-sql/pglite';

const migrationsUrl = new URL('../migrations/', import.meta.url);
const baselineUrl = new URL('./fixtures/phase2_baseline.sql', import.meta.url);

/**
 * Enforce adalah migration aktif terakhir dan sudah diterapkan ke hosted.
 * Database test default merepresentasikan state final itu.
 *
 * Test yang memang menguji perilaku transisi fase Expand (legacy mutator masih
 * hidup, telemetry legacy, compatibility trigger) memakai `expandOnly: true`
 * agar tetap menguji kontrak yang dimaksud, bukan state produksi.
 */
export const PHASE3_ENFORCE_FILE =
  '20261112000100_phase3_register_enforce.sql';

/** Jalankan seluruh migration aktif berurutan di atas baseline. */
export async function createPhase2Database(options = {}) {
  const db = new PGlite();
  await db.exec(await readFile(baselineUrl, 'utf8'));
  // PGlite tidak membundel pgcrypto; Supabase menyediakannya di schema extensions.
  await db.exec(`
    CREATE SCHEMA IF NOT EXISTS extensions;
    CREATE OR REPLACE FUNCTION extensions.crypt(text, text) RETURNS text
      LANGUAGE sql AS 'SELECT $1';
    CREATE OR REPLACE FUNCTION extensions.gen_salt(text) RETURNS text
      LANGUAGE sql AS 'SELECT ''shim''';
    CREATE OR REPLACE FUNCTION extensions.gen_salt(text, integer) RETURNS text
      LANGUAGE sql AS 'SELECT ''shim''';
  `);

  if (options.beforeMigrations) {
    await options.beforeMigrations(db);
  }

  const files = (await readdir(migrationsUrl))
    .filter(
      (f) =>
        (/^\d{14}_phase2_/.test(f) ||
          /^\d{14}_phase3_/.test(f) ||
          /^\d{14}_phase4_/.test(f) ||
          /^\d{14}_phase5_/.test(f) ||
          /^\d{14}_phase0_/.test(f) ||
          /^\d{14}_phase1b_/.test(f)) &&
        f.endsWith('.sql'),
    )
    .sort();

  const applied = [];
  for (const file of files) {
    if (file === PHASE3_ENFORCE_FILE && options.expandOnly) continue;
    const sql = await readFile(new URL(file, migrationsUrl), 'utf8');
    try {
      await db.exec(sql);
    } catch (error) {
      throw new Error(`Migration ${file} gagal: ${error.message}`);
    }
    applied.push(file);
  }

  return { db, files: applied };
}


/** Bertindak sebagai user tertentu (auth.uid()). */
export async function actAs(db, userId) {
  await db.exec(
    `SELECT set_config('request.jwt.claim.sub', '${userId ?? ''}', false);`,
  );
}

export async function expectError(fn, matcher) {
  try {
    await fn();
  } catch (error) {
    if (matcher && !matcher.test(error.message)) {
      throw new Error(
        `Error tidak sesuai harapan. Diharapkan ${matcher}, diterima: ${error.message}`,
      );
    }
    return error;
  }
  throw new Error('Operasi seharusnya ditolak, tetapi berhasil.');
}

export async function openDefaultRegisterShift(
  db,
  ids,
  { openingCash = 0, notes = null, key = `open-${crypto.randomUUID()}` } = {},
) {
  return db.query(
    `SELECT public.open_cash_shift_v2($1, $2, $3, $4) AS payload;`,
    [ids.store, openingCash, notes, key],
  );
}

export async function checkoutV2(
  db,
  ids,
  {
    registerId = ids.store,
    invoice = null,
    totalAmount = null,
    method = 'Cash',
    cashierId = ids.cashier,
    items = [{ product_id: ids.productTracked, quantity: 1 }],
    discountAmount = 0,
    isTaxExempt = false,
    taxExemptReason = null,
    key = `sale-${crypto.randomUUID()}`,
  } = {},
) {
  return db.query(
    `SELECT public.create_transaction_with_items_v2(
       $1, $2, $3, $4, $5, $6::jsonb, $7, $8, $9, $10
     ) AS payload;`,
    [
      registerId,
      invoice ?? `INV-${key}`,
      totalAmount,
      method,
      cashierId,
      JSON.stringify(items),
      discountAmount,
      isTaxExempt,
      taxExemptReason,
      key,
    ],
  );
}

export async function closeShiftV2(
  db,
  shiftId,
  {
    closingCash,
    differenceReason = null,
    closingNotes = null,
    key = `close-${crypto.randomUUID()}`,
    managerOverrideReason = null,
  },
) {
  return db.query(
    `SELECT public.close_cash_shift_v2($1, $2, $3, $4, $5, $6) AS payload;`,
    [
      shiftId,
      closingCash,
      differenceReason,
      closingNotes,
      key,
      managerOverrideReason,
    ],
  );
}

export async function recordCashMovementV2(
  db,
  shiftId,
  type,
  amount,
  reason,
  key = `movement-${crypto.randomUUID()}`,
) {
  return db.query(
    `SELECT public.record_cash_movement_v2($1, $2, $3, $4, $5) AS payload;`,
    [shiftId, type, amount, reason, key],
  );
}

/** Seed satu toko dengan pemilik + produk, mengembalikan id-id penting. */
export async function seedStore(db, options = {}) {
  const suffix = options.suffix ?? '01';
  const ids = {
    owner: `00000000-0000-0000-0000-0000000000${suffix}`,
    manager: `00000000-0000-0000-0000-0000000001${suffix}`,
    cashier: `00000000-0000-0000-0000-0000000002${suffix}`,
    warehouse: `00000000-0000-0000-0000-0000000003${suffix}`,
    staff: `00000000-0000-0000-0000-0000000004${suffix}`,
    store: `10000000-0000-0000-0000-0000000000${suffix}`,
    productTracked: `20000000-0000-0000-0000-0000000000${suffix}`,
    productService: `20000000-0000-0000-0000-0000000001${suffix}`,
    productUntracked: `20000000-0000-0000-0000-0000000002${suffix}`,
    productTracked2: `20000000-0000-0000-0000-0000000003${suffix}`,
  };

  const users = [
    [ids.owner, 'owner'],
    [ids.manager, 'manager'],
    [ids.cashier, 'cashier'],
    [ids.warehouse, 'warehouse'],
    [ids.staff, 'staff'],
  ];

  for (const [id, label] of users) {
    await db.query(
      `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
       VALUES ($1, $2, NOW(), $3) ON CONFLICT (id) DO NOTHING;`,
      [id, `${label}-${suffix}@example.com`, JSON.stringify({ full_name: label })],
    );
    await db.query(
      `INSERT INTO public.profiles (id, full_name, email)
       VALUES ($1, $2, $3) ON CONFLICT (id) DO NOTHING;`,
      [id, `${label} ${suffix}`, `${label}-${suffix}@example.com`],
    );
  }

  await db.query(
    `INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
     VALUES ($1, $2, $3, TRUE, 'ready') ON CONFLICT (id) DO NOTHING;`,
    [ids.store, `Toko ${suffix}`, ids.owner],
  );

  for (const [id, label] of users) {
    await db.query(
      `UPDATE public.profiles SET store_id = $1 WHERE id = $2;`,
      [ids.store, id],
    );
    if (label !== 'owner') {
      await db.query(
        `INSERT INTO public.store_members (store_id, user_id, role, is_active)
         VALUES ($1, $2, $3, TRUE)
         ON CONFLICT (store_id, user_id) DO UPDATE SET role = EXCLUDED.role, is_active = TRUE;`,
        [ids.store, id, label],
      );
    }
  }

  const products = [
    [ids.productTracked, 'Kopi Susu', 18000, 10, true, false],
    [ids.productService, 'Jasa Servis', 50000, 0, false, true],
    [ids.productUntracked, 'Es Teh', 5000, 0, false, false],
    [ids.productTracked2, 'Gula Aren', 7000, 4, true, false],
  ];
  for (const [id, name, price, stock, track, isService] of products) {
    await db.query(
      `INSERT INTO public.products
         (id, name, category, price, store_id, current_stock, track_stock, is_service)
       VALUES ($1, $2, 'Umum', $3, $4, $5, $6, $7)
       ON CONFLICT (id) DO NOTHING;`,
      [id, name, price, ids.store, stock, track, isService],
    );
  }

  return ids;
}
