// Smoke test fungsional: DB dibuat HANYA dari supabase/complete_fresh_setup.sql
// (bukan fixtures/phase2_baseline.sql), lalu menjalankan alur penjualan nyata.
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

const root = new URL('../', import.meta.url);
const db = new PGlite();
await db.exec(`
  CREATE SCHEMA IF NOT EXISTS auth; CREATE SCHEMA IF NOT EXISTS extensions;
  DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
  END $$;
  CREATE TABLE IF NOT EXISTS auth.users (id UUID PRIMARY KEY, email TEXT, email_confirmed_at TIMESTAMPTZ,
    raw_user_meta_data JSONB DEFAULT '{}'::jsonb, raw_app_meta_data JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW());
  CREATE OR REPLACE FUNCTION auth.uid() RETURNS UUID LANGUAGE sql STABLE
    AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::UUID';
  CREATE OR REPLACE FUNCTION extensions.crypt(text, text) RETURNS text LANGUAGE sql AS 'SELECT $1';
  CREATE OR REPLACE FUNCTION extensions.gen_salt(text) RETURNS text LANGUAGE sql AS 'SELECT ''shim''';
`);

let snap = await readFile(new URL('complete_fresh_setup.sql', root), 'utf8');
snap = snap.split('CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;').join('-- shim');
await db.exec(snap);
console.log('OK   DB dibangun dari complete_fresh_setup.sql saja');

const ids = {
  owner: '00000000-0000-0000-0000-000000000001',
  cashier: '00000000-0000-0000-0000-000000000002',
  store: '10000000-0000-0000-0000-000000000001',
  product: '20000000-0000-0000-0000-000000000001',
};

for (const [id, label] of [[ids.owner, 'owner'], [ids.cashier, 'cashier']]) {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
     VALUES ($1, $2, NOW(), $3);`,
    [id, `${label}@example.com`, JSON.stringify({ full_name: label })],
  );
  // profiles dibuat otomatis oleh trigger handle_new_user
}
await db.query(
  `INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
   VALUES ($1, 'Toko Smoke', $2, TRUE, 'ready');`,
  [ids.store, ids.owner],
);
for (const id of [ids.owner, ids.cashier]) {
  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [ids.store, id]);
}
await db.query(
  `INSERT INTO public.store_members (store_id, user_id, role, is_active) VALUES ($1, $2, 'cashier', TRUE);`,
  [ids.store, ids.cashier],
);
await db.query(
  `INSERT INTO public.products (id, name, category, price, store_id, current_stock, track_stock)
   VALUES ($1, 'Kopi Susu', 'Minuman', 18000, $2, 10, TRUE);`,
  [ids.product, ids.store],
);

await db.exec(`SELECT set_config('request.jwt.claim.sub', '${ids.cashier}', false);
               SELECT set_config('request.jwt.claim.role', 'authenticated', false);`);

const items = JSON.stringify([{ product_id: ids.product, quantity: 2 }]);
const shift = await db.query(
  `SELECT public.open_cash_shift_v2(
     $1, 100000, 'Smoke shift', 'smoke-shift-1'
   ) AS r;`,
  [ids.store],
);
console.log('OK   open_cash_shift_v2 ->', JSON.stringify(shift.rows[0].r).slice(0, 110));
const active = await db.query(
  `SELECT public.get_active_cash_shift_v2($1) AS r;`,
  [ids.store],
);
console.log('OK   get_active_cash_shift_v2 ->', JSON.stringify(active.rows[0].r).slice(0, 150));

const res = await db.query(
  `SELECT public.create_transaction_with_items_v2(
     $1, $2, $3, 'Cash', $4, $5::jsonb,
     0, FALSE, NULL, 'smoke-sale-1'
   ) AS r;`,
  [ids.store, 'INV-SMOKE-1', 36000, ids.cashier, items],
);
console.log('OK   create_transaction_with_items_v2 ->', JSON.stringify(res.rows[0].r).slice(0, 110));

const held = (
  await db.query(
    `SELECT public.save_held_order('Meja Smoke', $1::jsonb, 18000, NULL, NULL, 'smoke-device') AS r;`,
    [JSON.stringify([{ product_id: ids.product, quantity: 1 }])],
  )
).rows[0].r;
const heldSaleParams = [
  ids.store,
  held.id,
  'INV-SMOKE-HELD-1',
  18000,
  ids.cashier,
  JSON.stringify([{ product_id: ids.product, quantity: 1 }]),
  'smoke-held-retry-1',
];
const heldSale = (
  await db.query(
    `SELECT public.convert_held_order_to_sale_v2(
       $1, $2, $3, $4, 'Cash', $5, $6::jsonb, 0, FALSE, NULL, $7
     ) AS r;`,
    heldSaleParams,
  )
).rows[0].r;
const heldSaleRetry = (
  await db.query(
    `SELECT public.convert_held_order_to_sale_v2(
       $1, $2, $3, $4, 'Cash', $5, $6::jsonb, 0, FALSE, NULL, $7
     ) AS r;`,
    heldSaleParams,
  )
).rows[0].r;
console.log('OK   saved order checkout atomik ->', heldSale.id);

const stock = await db.query(`SELECT current_stock FROM public.products WHERE id = $1;`, [ids.product]);
const moves = await db.query(
  `SELECT movement_type, quantity_delta FROM public.stock_movements WHERE product_id = $1;`,
  [ids.product],
);
console.log(`      stok 10 -> ${stock.rows[0].current_stock}; ledger ${JSON.stringify(moves.rows)}`);

const stockAfterHeld = await db.query(
  `SELECT current_stock FROM public.products WHERE id = $1;`,
  [ids.product],
);
const heldOrder = await db.query(
  `SELECT status, completed_transaction_id FROM public.saved_orders WHERE id = $1;`,
  [held.id],
);
const okStock = Number(stock.rows[0].current_stock) === 7;
const saleDeltas = moves.rows
  .filter((movement) => movement.movement_type === 'sale')
  .map((movement) => Number(movement.quantity_delta))
  .sort((a, b) => a - b);
const okLedger = JSON.stringify(saleDeltas) === JSON.stringify([-2, -1]);
const okHeld =
  heldSale.id === heldSaleRetry.id &&
  heldOrder.rows[0].status === 'converted' &&
  heldOrder.rows[0].completed_transaction_id === heldSale.id &&
  Number(stockAfterHeld.rows[0].current_stock) === 7;
if (!okStock || !okLedger || !okHeld) {
  console.log('FAIL: stok/ledger tidak sesuai harapan');
  process.exit(1);
}
console.log('PASS snapshot fungsional: register shift, penjualan, saved order, stok, dan ledger valid.');
