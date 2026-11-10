import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';

import { createPhase2Database } from './phase2_helpers.mjs';

const cleanupSqlPath = new URL('../scripts/cleanup_qa_fixtures_mw82fdwq.sql', import.meta.url);

async function seedBusinessAndQaFixtures(db) {
  // 1. Seed 4 Business Accounts
  const bizOrgs = [
    { id: '1cb36612-6083-4e2c-8c95-944c21108888', name: 'Bengkel Yanto', email: 'bibob7609@gmail.com' },
    { id: 'a8e933ba-0e78-42a8-b7a1-268ab1b87a44', name: "bob's cafe", email: 'bob@mail.com' },
    { id: '7cc6f14e-d795-4580-b958-5b13efbd10e5', name: 'retail yahaha', email: 'bibibb1009@gmail.com' },
    { id: 'a0b21adb-52c7-444b-9e54-a71a8ee90c20', name: 'Toko baru', email: 'bib@mail.com' },
  ];

  for (const b of bizOrgs) {
    await db.query(`INSERT INTO auth.users (id, email) VALUES ($1, $2);`, [b.id, b.email]);
    await db.query(`INSERT INTO public.profiles (id, full_name, email) VALUES ($1, $2, $3);`, [b.id, b.name, b.email]);
    await db.query(`INSERT INTO public.organizations (id, name, created_by) VALUES ($1, $2, $1);`, [b.id, b.name]);
    await db.query(`INSERT INTO public.stores (id, name, organization_id, owner_id) VALUES ($1, $2, $1, $1);`, [b.id, b.name]);
    await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $1;`, [b.id]);
    await db.query(`INSERT INTO public.organization_members (organization_id, user_id, role, is_active) VALUES ($1, $1, 'owner', true) ON CONFLICT DO NOTHING;`, [b.id]);
    // Note: store_members is automatically inserted by trigger trg_ensure_store_owner_membership
  }

  // Seed 7 business products
  const bizProducts = [
    { id: '451f8b4c-f599-4826-8530-38b7da60d323', store_id: bizOrgs[1].id, name: 'a', price: 22222 },
    { id: '4f89b8a0-32a4-4993-92e4-5cde55ba9818', store_id: bizOrgs[1].id, name: 'a', price: 22222 },
    { id: '6d7773b0-5a8c-4e50-8374-4aea15d40200', store_id: bizOrgs[0].id, name: 'test', price: 110000 },
    { id: '6db4aeae-4d77-4497-887b-29b97e10fbdc', store_id: bizOrgs[0].id, name: 'ya', price: 15000 },
    { id: '85196d63-fd9b-47cf-bb32-cae387301224', store_id: bizOrgs[1].id, name: 'd', price: 123123 },
    { id: '931914e6-848c-48dc-abb0-b9a0649d940b', store_id: bizOrgs[1].id, name: 'a', price: 22222 },
    { id: 'bac8853a-dc47-4e7b-8860-5788ef3b1274', store_id: bizOrgs[1].id, name: 'y', price: 32123 },
  ];
  for (const p of bizProducts) {
    await db.query(
      `INSERT INTO public.products (id, store_id, name, price, current_stock, track_stock)
       VALUES ($1, $2, $3, $4, 0, false);`,
      [p.id, p.store_id, p.name, p.price]
    );
  }

  // Seed 2 business transactions & 7 items
  const tx1Id = '71f28068-0045-46aa-907a-5ed8800639d3';
  const tx2Id = 'ffa8f306-7746-435e-9aff-8b7576f772cf';
  await db.query(
    `INSERT INTO public.transactions (id, store_id, invoice_number, total_amount, payment_method, cashier_id, status)
     VALUES ($1, $2, 'INV-20261101-020100-3421', 221912, 'Cash', $2, 'completed');`,
    [tx1Id, bizOrgs[1].id]
  );
  await db.query(
    `INSERT INTO public.transactions (id, store_id, invoice_number, total_amount, payment_method, cashier_id, status)
     VALUES ($1, $2, 'INV-20261101-100952-7748', 125000, 'EDC', $2, 'completed');`,
    [tx2Id, bizOrgs[0].id]
  );

  const bizItems = [
    { id: '1665b203-2e17-419c-93e6-5619a9e6b23b', tx: tx1Id, prod: bizProducts[0].id, name: 'a', price: 22222 },
    { id: '3a3a4649-38a3-4d35-bfdc-ee1d98504700', tx: tx1Id, prod: bizProducts[1].id, name: 'a', price: 22222 },
    { id: '44802011-0fa6-4be2-ae46-41ff54641860', tx: tx1Id, prod: bizProducts[6].id, name: 'y', price: 32123 },
    { id: '99df618d-49a1-4573-9a71-6ca9395078e7', tx: tx1Id, prod: bizProducts[4].id, name: 'd', price: 123123 },
    { id: 'c2747b7a-6e93-4379-a6ba-21b008fdcac4', tx: tx1Id, prod: bizProducts[5].id, name: 'a', price: 22222 },
    { id: 'bbd9eedc-bacf-4ace-be7b-02501e16b21a', tx: tx2Id, prod: bizProducts[3].id, name: 'ya', price: 15000 },
    { id: 'd81b0615-6c5b-4f02-829c-7d6a29f1c072', tx: tx2Id, prod: bizProducts[2].id, name: 'test', price: 110000 },
  ];
  for (const it of bizItems) {
    await db.query(
      `INSERT INTO public.transaction_items (id, transaction_id, product_id, product_name, product_price, quantity, subtotal)
       VALUES ($1, $2, $3, $4, $5, 1, $5);`,
      [it.id, it.tx, it.prod, it.name, it.price]
    );
  }

  // 2. Seed Exact QA Fixtures (Run mw82fdwq)
  const qaUsers = [
    { id: '531b1945-6dbe-4ae4-a772-6ca5834a06cd', email: 'qa_owner_a_mw82fdwq@etoong.test', name: 'QA Owner Alpha' },
    { id: '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', email: 'qa_cashier_a_mw82fdwq@etoong.test', name: 'QA Cashier Alpha' },
    { id: '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', email: 'qa_owner_b_mw82fdwq@etoong.test', name: 'QA Owner Beta' },
    { id: '6b1a32fc-b556-4965-9aee-09f5318e13ee', email: 'qa_cashier_b_mw82fdwq@etoong.test', name: 'QA Cashier Beta' },
  ];

  for (const u of qaUsers) {
    await db.query(`INSERT INTO auth.users (id, email) VALUES ($1, $2);`, [u.id, u.email]);
    await db.query(`INSERT INTO public.profiles (id, full_name, email) VALUES ($1, $2, $3);`, [u.id, u.name, u.email]);
  }

  // Orgs and Stores
  const orgA = '531b1945-6dbe-4ae4-a772-6ca5834a06cd';
  const orgB = '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4';
  const orgCA = '732e4734-f314-49d4-8ef9-d0ab5ecc5f58';
  const orgCB = '6b1a32fc-b556-4965-9aee-09f5318e13ee';

  await db.query(`INSERT INTO public.organizations (id, name, created_by) VALUES ($1, 'QA Org Alpha (Approval #4)', $1);`, [orgA]);
  await db.query(`INSERT INTO public.organizations (id, name, created_by) VALUES ($1, 'QA Org Beta (Approval #4)', $1);`, [orgB]);
  await db.query(`INSERT INTO public.organizations (id, name, created_by) VALUES ($1, 'Toko baru', $1);`, [orgCA]);
  await db.query(`INSERT INTO public.organizations (id, name, created_by) VALUES ($1, 'Toko baru', $1);`, [orgCB]);

  await db.query(`INSERT INTO public.stores (id, name, organization_id, owner_id) VALUES ($1, 'QA Store Alpha Branch 1', $1, $1);`, [orgA]);
  await db.query(`INSERT INTO public.stores (id, name, organization_id, owner_id) VALUES ($1, 'QA Store Beta Branch 1', $1, $1);`, [orgB]);
  await db.query(`INSERT INTO public.stores (id, name, organization_id, owner_id) VALUES ($1, 'Toko baru', $1, $1);`, [orgCA]);
  await db.query(`INSERT INTO public.stores (id, name, organization_id, owner_id) VALUES ($1, 'Toko baru', $1, $1);`, [orgCB]);

  await db.query(`UPDATE public.profiles SET store_id = '${orgA}' WHERE id IN ('${orgA}', '${orgCA}');`);
  await db.query(`UPDATE public.profiles SET store_id = '${orgB}' WHERE id IN ('${orgB}', '${orgCB}');`);

  // Organization members
  await db.query(`INSERT INTO public.organization_members (organization_id, user_id, role, is_active) VALUES
    ('${orgA}', '${orgA}', 'owner', true),
    ('${orgB}', '${orgB}', 'owner', true),
    ('${orgCA}', '${orgCA}', 'owner', true),
    ('${orgCB}', '${orgCB}', 'owner', true)
    ON CONFLICT (organization_id, user_id) DO NOTHING;`);

  // Update trigger-generated store_members IDs to exact fixture IDs, and insert cashier memberships
  await db.query(`UPDATE public.store_members SET id = 'd4e857db-d17e-4d56-a4a5-2fcaa5026501' WHERE store_id = '${orgA}' AND user_id = '${orgA}';`);
  await db.query(`UPDATE public.store_members SET id = '4bcb37c1-3c59-4c47-809e-3e9bf5eac303' WHERE store_id = '${orgB}' AND user_id = '${orgB}';`);
  await db.query(`UPDATE public.store_members SET id = '267d0785-d9b5-422f-aaa9-61f3e4e51548' WHERE store_id = '${orgCA}' AND user_id = '${orgCA}';`);
  await db.query(`UPDATE public.store_members SET id = '502511a9-6912-4ab0-ab1d-53b109e29ee3' WHERE store_id = '${orgCB}' AND user_id = '${orgCB}';`);

  await db.query(`INSERT INTO public.store_members (id, store_id, user_id, role, is_active) VALUES
    ('349addf5-1be6-41da-a61a-a68f2e44627c', '${orgA}', '${orgCA}', 'cashier', true),
    ('e05f9df6-eb24-489d-9ac1-2df9a160e0b5', '${orgB}', '${orgCB}', 'cashier', true);`);

  // Products
  const prodA = '7a71e852-a364-45e5-a061-8303dca227e0';
  const prodB = '9ebc848b-c944-46ff-83a7-13e88fcc86c2';
  await db.query(`INSERT INTO public.products (id, store_id, name, category, price, current_stock, track_stock, created_by) VALUES
    ('${prodA}', '${orgA}', 'Kopi Susu QA Alpha', 'Minuman', 20000, 8, true, '${orgA}'),
    ('${prodB}', '${orgB}', 'Teh Tarik QA Beta', 'Minuman', 15000, 10, true, '${orgB}');`);

  // Cash shift
  const shiftA = '26234c14-b1d1-4c59-990a-12e829846b01';
  await db.query(`INSERT INTO public.cash_shifts (id, store_id, shift_number, status, opening_cash, notes, opened_by) VALUES
    ('${shiftA}', '${orgA}', 'SHIFT-QA-01', 'open', 50000, 'Shift QA Alpha mw82fdwq', '${orgCA}');`);

  // Activity log
  await db.query(`INSERT INTO public.store_activity_log (id, store_id, actor_id, action, target_type, target_id) VALUES
    ('cffc5709-7368-4bb4-8041-f45881375131', '${orgA}', '${orgCA}', 'shift.opened', 'cash_shift', '${shiftA}');`);

  // RPC Idempotency
  await db.query(`INSERT INTO public.rpc_idempotency (id, store_id, scope, idempotency_key, response) VALUES
    ('664e96a4-6aa7-4708-96a6-5d3b389d650e', '${orgA}', 'open_cash_shift', 'shift-idemp-qa-alpha-mw82fdwq', '{}'::jsonb),
    ('d4705480-d3f5-4c80-8217-f6b33ca796bb', '${orgA}', 'create_transaction', 'tx-qa-idemp-mw82fdwq', '{}'::jsonb);`);

  // Transaction
  const qaTx = 'bd6f8068-9593-49b2-a524-f4c02d934b00';
  await db.query(`INSERT INTO public.transactions (id, store_id, invoice_number, total_amount, payment_method, cashier_id, shift_id, status) VALUES
    ('${qaTx}', '${orgA}', 'INV-QA-A-mw82fdwq', 40000, 'Cash', '${orgCA}', '${shiftA}', 'completed');`);

  await db.query(`INSERT INTO public.transaction_items (id, transaction_id, product_id, product_name, product_price, quantity, subtotal) VALUES
    ('808b2b4e-2c3f-41b4-91ce-4354e1a2bd50', '${qaTx}', '${prodA}', 'Kopi Susu QA Alpha', 20000, 2, 40000);`);

  // In hosted database, trg_record_product_opening_stock created the 2 opening_balance rows,
  // and create_transaction_with_items created the 1 sale row.
  // Update the trigger-generated opening balance IDs to match the exact hosted IDs:
  await db.query(`UPDATE public.stock_movements SET id = '266e550e-62a1-4768-8f38-ddf8594938fd' WHERE product_id = '${prodA}' AND movement_type = 'opening_balance';`);
  await db.query(`UPDATE public.stock_movements SET id = 'd20cee5d-5eea-497e-addf-ab2c3f700e75' WHERE product_id = '${prodB}' AND movement_type = 'opening_balance';`);

  // Insert the 1 sale movement corresponding to the transaction:
  await db.query(`INSERT INTO public.stock_movements (id, store_id, product_id, movement_type, quantity_delta, balance_after, source_type, source_id, notes) VALUES
    ('f36e8d5f-0f98-4af7-a40b-6eb714a9b04e', '${orgA}', '${prodA}', 'sale', -2, 8, 'transaction', '${qaTx}', NULL);`);

  // Saved order
  const savedOrderId = 'b3704c13-7e38-4362-98c5-f37ba81d75c4';
  await db.query(`INSERT INTO public.saved_orders (id, store_id, created_by, table_name, total_amount, status, version) VALUES
    ('${savedOrderId}', '${orgA}', '${orgCA}', 'Meja QA 1', 20000, 'cancelled', 2);`);

  // Saved order sync operations
  await db.query(`INSERT INTO public.saved_order_sync_operations (user_id, store_id, operation_id, operation_type, payload, payload_hash, occurred_at, client_schema_version, device_id, outcome, aggregate_id, aggregate_version) VALUES
    ('${orgCA}', '${orgA}', 'sync-op-qa-mw82fdwq', 'saved_order.upsert', '{}'::jsonb, 'h1', now(), 1, 'dev1', 'acknowledged', '${savedOrderId}', 1),
    ('${orgCA}', '${orgA}', 'sync-op-qa-mw82fdwq-conflict', 'saved_order.upsert', '{}'::jsonb, 'h2', now(), 1, 'dev1', 'conflict', '${savedOrderId}', 1),
    ('${orgCA}', '${orgA}', 'sync-op-qa-mw82fdwq-del', 'saved_order.delete', '{}'::jsonb, 'h3', now(), 1, 'dev1', 'acknowledged', '${savedOrderId}', 2);`);
}

test('QA Fixture Cleanup: cleans all mw82fdwq fixtures and leaves business data 100% intact', async () => {
  const { db } = await createPhase2Database();
  await seedBusinessAndQaFixtures(db);

  // Baseline assertion before cleanup
  const preCounts = await db.query(`
    SELECT
      (SELECT count(*) FROM public.organizations)::int as orgs,
      (SELECT count(*) FROM public.stores)::int as stores,
      (SELECT count(*) FROM public.profiles)::int as profiles,
      (SELECT count(*) FROM public.products)::int as products,
      (SELECT count(*) FROM public.transactions)::int as txs,
      (SELECT count(*) FROM public.transaction_items)::int as items;
  `);
  assert.deepEqual(preCounts.rows[0], {
    orgs: 8,
    stores: 8,
    profiles: 8,
    products: 9,
    txs: 3,
    items: 8,
  });

  // Execute cleanup script (contains BEGIN; ... COMMIT;)
  const cleanupSql = await readFile(cleanupSqlPath, 'utf8');
  await db.exec(cleanupSql);

  // Post-cleanup assertion
  const postCounts = await db.query(`
    SELECT
      (SELECT count(*) FROM public.organizations)::int as orgs,
      (SELECT count(*) FROM public.stores)::int as stores,
      (SELECT count(*) FROM public.profiles)::int as profiles,
      (SELECT count(*) FROM public.organization_members)::int as org_members,
      (SELECT count(*) FROM public.store_members)::int as store_members,
      (SELECT count(*) FROM public.products)::int as products,
      (SELECT count(*) FROM public.transactions)::int as txs,
      (SELECT count(*) FROM public.transaction_items)::int as items,
      (SELECT count(*) FROM public.stock_movements)::int as stock_movements,
      (SELECT count(*) FROM public.cash_shifts)::int as cash_shifts,
      (SELECT count(*) FROM public.saved_orders)::int as saved_orders,
      (SELECT count(*) FROM public.saved_order_sync_operations)::int as sync_ops,
      (SELECT count(*) FROM public.rpc_idempotency)::int as rpc_idemp,
      (SELECT count(*) FROM public.store_activity_log)::int as activity_log;
  `);

  assert.deepEqual(postCounts.rows[0], {
    orgs: 4,
    stores: 4,
    profiles: 4,
    org_members: 4,
    store_members: 4,
    products: 7,
    txs: 2,
    items: 7,
    stock_movements: 0,
    cash_shifts: 0,
    saved_orders: 0,
    sync_ops: 0,
    rpc_idemp: 0,
    activity_log: 0,
  });

  // Assert exact business organization IDs
  const bizOrgs = await db.query(`SELECT id, name FROM public.organizations ORDER BY name;`);
  assert.equal(bizOrgs.rows.length, 4);
  assert.equal(bizOrgs.rows[0].name, 'Bengkel Yanto');
  assert.equal(bizOrgs.rows[1].name, 'Toko baru');
  assert.equal(bizOrgs.rows[2].name, "bob's cafe");
  assert.equal(bizOrgs.rows[3].name, 'retail yahaha');
});

test('QA Fixture Cleanup: aborts and rolls back if an expected fixture is missing or row count mismatches', async () => {
  const { db } = await createPhase2Database();
  await seedBusinessAndQaFixtures(db);

  // Intentionally delete one fixture item beforehand to cause a count mismatch in precheck
  await db.query(`DELETE FROM public.transaction_items WHERE id = '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50';`);

  const cleanupSql = await readFile(cleanupSqlPath, 'utf8');

  let failed = false;
  try {
    await db.exec(cleanupSql);
  } catch (err) {
    failed = true;
    await db.exec(`ROLLBACK;`);
    assert.match(err.message, /Precheck failed/);
  }
  assert.equal(failed, true, 'Cleanup must fail if precheck fails');

  // Verify that abort resulted in rollback: remaining fixtures and business data untouched
  const afterAbortOrgs = await db.query(`SELECT count(*)::int as count FROM public.organizations;`);
  assert.equal(afterAbortOrgs.rows[0].count, 8, 'Organizations count must be rolled back to 8');
});
