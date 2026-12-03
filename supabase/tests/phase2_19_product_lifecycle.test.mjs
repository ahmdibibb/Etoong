import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

import {
  actAsAuthenticated,
  createFreshSetupDatabase,
  resetRole,
} from './fresh_setup_helpers.mjs';
import {
  actAs,
  checkoutV2,
  openDefaultRegisterShift,
  seedStore,
} from './phase2_helpers.mjs';

const roles = ['owner', 'manager', 'warehouse', 'cashier', 'staff'];
const management = roles.slice(0, 3);
const migration = new URL('../migrations/20261123000000_phase2_19_product_lifecycle.sql', import.meta.url);

async function setup(t) {
  const db = await createFreshSetupDatabase();
  t.after(() => db.close());
  const ids = await seedStore(db, { suffix: '71' });
  return { db, ids };
}

async function query(db, sql, params) {
  return (await db.query(sql, params)).rows;
}

async function rpc(db, signature, params = []) {
  const [row] = await query(db, `SELECT public.${signature} AS value`, params);
  return row.value;
}

async function runAs(db, id, action) {
  await actAsAuthenticated(db, id);
  try {
    return await action();
  } finally {
    await resetRole(db);
    await actAs(db, null);
  }
}

async function product(db, ids, options = {}) {
  const id = crypto.randomUUID();
  await db.query(
    `INSERT INTO public.products(id, name, category, price, store_id, track_stock, current_stock, is_service)
     VALUES ($1,$2,$3,5000,$4,$5,$6,$7)`,
    [id, `qa_pk08_${id}`, options.category ?? 'Umum', options.store ?? ids.store,
      options.track ?? false, options.stock ?? 0, options.service ?? false],
  );
  return id;
}

function denied(code, detail) {
  return (error) => error.code === code && (detail === undefined || error.detail === detail);
}

test('PK-08 kategori: setiap mutasi memakai izin efektif, tenant dan audit', async (t) => {
  const { db, ids } = await setup(t);
  const outsider = await seedStore(db, { suffix: '72' });
  for (const role of management) {
    await runAs(db, ids[role], async () => {
      const row = await rpc(db, 'create_product_category_v1($1)', [`  Kategori ${role}  `]);
      assert.equal(row.name, `Kategori ${role}`);
      const [p] = await query(db, `SELECT pg_catalog.has_table_privilege(current_user,'public.product_categories','INSERT') AS allowed`);
      assert.equal(p.allowed, false);
      await assert.rejects(
        rpc(db, 'create_product_category_v1($1)', [`kategori ${role}`]),
        denied('23505'),
      );
      assert.equal((await rpc(db, 'rename_product_category_v1($1,$2)', [row.id, `Baru ${role}`])).name, `Baru ${role}`);
      assert.equal((await rpc(db, 'set_product_category_active_v1($1,$2)', [row.id, false])).is_active, false);
      assert.equal((await rpc(db, 'set_product_category_active_v1($1,$2)', [row.id, true])).is_active, true);
      await rpc(db, 'set_product_category_active_v1($1,$2)', [row.id, true]);
    });
  }
  const [{ id: target }] = await query(db, `SELECT id FROM product_categories WHERE name='Baru owner'`);
  for (const id of [ids.cashier, ids.staff]) {
    await runAs(db, id, async () => {
      await assert.rejects(rpc(db, 'create_product_category_v1($1)', ['Ditolak']), denied('42501'));
      await assert.rejects(rpc(db, 'rename_product_category_v1($1,$2)', [target, 'Ditolak']), denied('42501'));
      await assert.rejects(rpc(db, 'set_product_category_active_v1($1,$2)', [target, false]), denied('42501'));
    });
  }
  await runAs(db, outsider.manager, async () => {
    await assert.rejects(rpc(db, 'rename_product_category_v1($1,$2)', [target, 'Ditolak']), denied('P0002'));
    await assert.rejects(rpc(db, 'set_product_category_active_v1($1,$2)', [target, false]), denied('P0002'));
    assert.equal((await rpc(db, 'create_product_category_v1($1)', ['Baru owner'])).name, 'Baru owner');
  });
  await db.exec('SET ROLE anon');
  try {
    await assert.rejects(rpc(db, 'create_product_category_v1($1)', ['Ditolak']), denied('42501'));
    await assert.rejects(rpc(db, 'rename_product_category_v1($1,$2)', [target, 'Ditolak']), denied('42501'));
    await assert.rejects(rpc(db, 'set_product_category_active_v1($1,$2)', [target, false]), denied('42501'));
  } finally {
    await resetRole(db);
  }
  const logs = await query(db, `SELECT action, actor_id, detail FROM store_activity_log
    WHERE store_id=$1 AND target_type='product_category'`, [ids.store]);
  assert.equal(logs.length, 12);
  assert.deepEqual(new Set(logs.map((r) => r.actor_id)), new Set(management.map((role) => ids[role])));
  assert.ok(logs.every(({ detail }) => detail.organization_id && detail.product_count === 0 && detail.branch_count === 0));
});

test('PK-08 rename memperbarui cermin outlet saja tanpa harga, stok atau audit harga', async (t) => {
  const { db, ids } = await setup(t);
  const [{ organization_id: org }] = await query(db, 'SELECT organization_id FROM stores WHERE id=$1', [ids.store]);
  const branch = crypto.randomUUID();
  await db.query('INSERT INTO stores (id, name, owner_id, organization_id) VALUES ($1,$2,$3,$4)', [branch, 'qa_pk08_cabang', ids.owner, org]);
  const otherProduct = await product(db, ids, { store: branch });
  const [{ id: category }] = await query(db, 'SELECT id FROM product_categories WHERE store_id=$1 AND name=$2', [ids.store, 'Umum']);
  const invariant = () => query(db, `SELECT id, category_id, price, purchase_price, current_stock
    FROM products WHERE category_id=$1 ORDER BY id`, [category]);
  const before = await invariant();
  assert.equal(before.length, 4);
  const counts = async () => query(db, `SELECT
    (SELECT count(*) FROM stock_movements) AS stock,
    (SELECT count(*) FROM store_activity_log WHERE action='product.price_changed') AS prices`);
  const oldCounts = await counts();
  await runAs(db, ids.warehouse, async () => {
    const catalog = () => query(db, `SELECT product_count FROM list_product_categories_v1() WHERE id=$1`, [category]);
    assert.equal(Number((await catalog())[0].product_count), 4);
    await assert.rejects(rpc(db, 'rename_product_category_v1($1,$2)', [category, '\t\n ']), denied('23514'));
    await assert.rejects(rpc(db, 'rename_product_category_v1($1,$2)', [category, 'a'.repeat(81)]), denied('23514'));
    await rpc(db, 'create_product_category_v1($1)', ['Lain']);
    await assert.rejects(rpc(db, 'rename_product_category_v1($1,$2)', [category, ' lain ']), denied('23505'));
    await rpc(db, 'rename_product_category_v1($1,$2)', [category, 'Umum Baru']);
  });
  assert.deepEqual(await invariant(), before);
  assert.deepEqual(await query(db, 'SELECT DISTINCT category FROM products WHERE category_id=$1', [category]), [{ category: 'Umum Baru' }]);
  assert.deepEqual(await counts(), oldCounts);
  const [{ detail }] = await query(db, `SELECT detail FROM store_activity_log WHERE action='product_category.renamed' AND target_id=$1`, [category]);
  assert.deepEqual([detail.organization_id, detail.product_count, detail.branch_count], [org, 4, 1]);
  const [{ category_id: otherCategory, category: otherName }] = await query(
    db, 'SELECT category_id, category FROM products WHERE id=$1', [otherProduct],
  );
  assert.equal(otherName, 'Umum');
  assert.notEqual(otherCategory, category);
  await db.query('UPDATE profiles SET store_id=$1 WHERE id=$2', [branch, ids.owner]);
  await runAs(db, ids.owner, async () => {
    const [row] = await query(db, 'SELECT product_count FROM list_product_categories_v1() WHERE id=$1', [otherCategory]);
    assert.equal(Number(row.product_count), 1);
  });
});

test('PK-08 kategori nonaktif: penugasan baru ditolak, kategori lama bisa dipertahankan', async (t) => {
  const { db, ids } = await setup(t);
  const [{ category_id: older }] = await query(db, 'SELECT category_id FROM products WHERE id=$1', [ids.productTracked]);
  await runAs(db, ids.warehouse, async () => {
    await rpc(db, 'set_product_category_active_v1($1,$2)', [older, false]);
    await db.query(`UPDATE products SET name='Nama Baru' WHERE id=$1`, [ids.productTracked]);
    await db.query(`UPDATE products SET category='  UMUM  ' WHERE id=$1`, [ids.productTracked]);
    await assert.rejects(product(db, ids, { category: ' umum ' }), denied('23514'));
    await assert.rejects(db.query(
      `INSERT INTO products(name,category,category_id,price,store_id) VALUES ('ID','Umum',$1,1000,$2)`,
      [older, ids.store],
    ), denied('23514'));
    const moved = await product(db, ids, { category: 'Dibuat dari teks' });
    await assert.rejects(db.query('UPDATE products SET category=$1 WHERE id=$2', ['Umum', moved]), denied('23514'));
    await db.query('UPDATE products SET category=$1 WHERE id=$2', ['Kategori baru saat edit', moved]);
    const [{ category }] = await query(db, 'SELECT category FROM products WHERE id=$1', [moved]);
    assert.equal(category, 'Kategori baru saat edit');
    await rpc(db, 'set_product_category_active_v1($1,$2)', [older, true]);
    await product(db, ids);
  });
});

test('PK-08 perubahan status produk hanya untuk owner/manager, edit biasa tetap', async (t) => {
  const { db, ids } = await setup(t);
  for (const role of ['owner', 'manager', 'warehouse', 'cashier', 'staff']) {
    await runAs(db, ids[role], async () => {
      const toggle = (active) => query(db, 'UPDATE products SET is_active=$1 WHERE id=$2 RETURNING is_active', [active, ids.productUntracked]);
      if (role === 'owner' || role === 'manager') {
        assert.deepEqual(await toggle(false), [{ is_active: false }]);
        assert.deepEqual(await toggle(true), [{ is_active: true }]);
      } else if (role === 'warehouse') {
        await assert.rejects(toggle(false), denied('42501'));
        await assert.rejects(db.query(`INSERT INTO products(name,category,store_id,price,is_active)
          VALUES ('qa_pk08_coba','Umum',$1,1,false)`, [ids.store]), denied('42501'));
        assert.deepEqual(await toggle(true), [{ is_active: true }]);
      } else {
        assert.deepEqual(await toggle(false), []);
      }
    });
  }
  await runAs(db, ids.owner, () => db.query('UPDATE products SET is_active=false WHERE id=$1', [ids.productUntracked]));
  const edited = await runAs(db, ids.warehouse, () => query(db,
    `UPDATE products SET name='Produk Lama', sku='SKUPK08',barcode='8123001' WHERE id=$1
     RETURNING name,sku,barcode,is_active`, [ids.productUntracked]));
  assert.deepEqual(edited, [{ name: 'Produk Lama', sku: 'SKUPK08', barcode: '8123001', is_active: false }]);
  const logs = await query(db, `SELECT action FROM store_activity_log WHERE target_id=$1`, [ids.productUntracked]);
  assert.equal(logs.filter(({ action }) => action === 'product.deactivated').length, 3);
  assert.equal(logs.filter(({ action }) => action === 'product.reactivated').length, 2);
});

test('PK-08 checkout menolak item nonaktif dari setiap jenis secara atomik', async (t) => {
  const { db, ids } = await setup(t);
  await runAs(db, ids.cashier, () => openDefaultRegisterShift(db, ids, { key: 'qa_pk08_open' }));
  const counts = () => query(db, `SELECT
    (SELECT count(*) FROM transactions) AS transactions,
    (SELECT count(*) FROM transaction_items) AS items,
    (SELECT count(*) FROM stock_movements) AS stock,
    (SELECT count(*) FROM financial_ledger_entries) AS ledger,
    (SELECT count(*) FROM rpc_idempotency) AS receipts`);
  for (const productId of [ids.productTracked, ids.productService, ids.productUntracked]) {
    await runAs(db, ids.owner, () => db.query('UPDATE products SET is_active=false WHERE id=$1', [productId]));
    const before = await counts();
    const [{ current_stock: balance }] = await query(db, 'SELECT current_stock FROM products WHERE id=$1', [ids.productTracked2]);
    await runAs(db, ids.cashier, () => assert.rejects(checkoutV2(db, ids, {
      key: `qa_pk08_no_${productId}`,
      items: [
        { product_id: ids.productTracked2, quantity: 1 },
        { product_id: productId, quantity: 1 },
      ],
    }), (error) => (
      denied('23514', `PK08_PRODUCT_INACTIVE:${productId}`)(error) &&
      error.message === 'Produk ini nonaktif. Keluarkan dari keranjang.'
    )));
    assert.deepEqual(await counts(), before);
    assert.deepEqual(await query(db, 'SELECT current_stock FROM products WHERE id=$1', [ids.productTracked2]), [{ current_stock: balance }]);
  }
  await runAs(db, ids.owner, async () => {
    const [{ category_id: id }] = await query(db, 'SELECT category_id FROM products WHERE id=$1', [ids.productTracked2]);
    await rpc(db, 'set_product_category_active_v1($1,$2)', [id, false]);
  });
  const sale = await runAs(db, ids.cashier, () => checkoutV2(db, ids, {
    key: 'qa_pk08_sale', items: [{ product_id: ids.productTracked2, quantity: 1 }],
  }));
  assert.equal(sale.rows[0].payload.total_amount, 7000);
  assert.equal(sale.rows[0].payload.transaction_items[0].product_id, ids.productTracked2);
});

test('PK-08 hapus permanen: izin, rujukan sale/saldo awal/pesanan, audit', async (t) => {
  const { db, ids } = await setup(t);
  const outsider = await seedStore(db, { suffix: '72' });
  const used = denied('23514', 'PK08_PRODUCT_IN_USE');
  const unused = await product(db, ids);
  const saved = await product(db, ids);
  const nested = await product(db, ids);
  const sold = await product(db, ids);
  const remove = (id) => rpc(db, 'delete_product_v1($1)', [id]);
  for (const role of ['warehouse', 'cashier', 'staff']) {
    await runAs(db, ids[role], () => assert.rejects(remove(unused), denied('42501')));
  }
  await runAs(db, outsider.owner, () => assert.rejects(remove(unused), denied('P0002')));
  await runAs(db, ids.cashier, async () => {
    await openDefaultRegisterShift(db, ids, { key: 'qa_pk08_dopen' });
    await checkoutV2(db, ids, { key: 'qa_pk08_sold', items: [{ product_id: sold, quantity: 1 }] });
    await rpc(db, 'save_held_order($1,$2,$3)', [
      'qa_pk08_draf', JSON.stringify([{ product_id: saved }, { product: { id: nested } }]), 10000,
    ]);
  });
  await runAs(db, ids.owner, async () => {
    await assert.rejects(db.query('DELETE FROM products WHERE id=$1', [unused]), denied('42501'));
    for (const id of [ids.productTracked, sold, saved, nested]) {
      await assert.rejects(remove(id), used);
    }
  });
  await db.query(`UPDATE saved_orders SET status='cancelled' WHERE store_id=$1`, [ids.store]);
  await runAs(db, ids.manager, async () => {
    await remove(saved);
    await remove(nested);
    await remove(unused);
    await assert.rejects(remove(unused), denied('P0002'));
  });
  assert.deepEqual(await query(db, 'SELECT product_id FROM transaction_items WHERE product_id=$1', [sold]), [{ product_id: sold }]);
  const logs = await query(db, `SELECT target_id,actor_id FROM store_activity_log WHERE action='product.deleted' AND store_id=$1`, [ids.store]);
  assert.deepEqual(new Set(logs.map((r) => r.target_id)), new Set([saved, nested, unused]));
  assert.ok(logs.every((r) => r.actor_id === ids.manager));
});

test('PK-08 ACL, izin dan replay tidak merusak FK atau produk yang sudah ada', async (t) => {
  const { db, ids } = await setup(t);
  const inventory = () => query(db, 'SELECT * FROM products WHERE store_id=$1 ORDER BY id', [ids.store]);
  const before = await inventory();
  const [tab] = await query(db, `SELECT
    has_table_privilege('authenticated','products','DELETE') AS product_delete,
    has_table_privilege('authenticated','product_categories','SELECT') AS category_select,
    has_table_privilege('authenticated','product_categories','INSERT') AS category_insert,
    has_table_privilege('authenticated','product_categories','UPDATE') AS category_update,
    has_column_privilege('authenticated','product_categories','name','UPDATE') AS category_name,
    has_column_privilege('authenticated','products','is_active','UPDATE') AS active_update`);
  assert.deepEqual(tab, { product_delete: false, category_select: true, category_insert: false, category_update: false, category_name: false, active_update: true });
  const sql = await readFile(migration, 'utf8');
  await db.exec(sql);
  await db.exec(sql);
  assert.deepEqual(await inventory(), before);
  const signatures = [
    'create_product_category_v1(text)', 'rename_product_category_v1(uuid,text)',
    'set_product_category_active_v1(uuid,boolean)', 'list_product_categories_v1()',
    'delete_product_v1(uuid)',
  ];
  for (const signature of signatures) {
    const [row] = await query(db, `SELECT
      has_function_privilege('anon',$1,'EXECUTE') AS anon,
      has_function_privilege('authenticated',$1,'EXECUTE') AS authenticated`, [`public.${signature}`]);
    assert.deepEqual(row, { anon: false, authenticated: true });
  }
  assert.deepEqual(await query(db, `SELECT role FROM store_role_permissions WHERE permission='products.delete' ORDER BY role`),
    [{ role: 'manager' }, { role: 'owner' }]);
  const fk = await query(db, `SELECT conrelid::regclass::text AS name, confdeltype AS action
    FROM pg_constraint WHERE contype='f' AND confrelid='public.products'::regclass ORDER BY 1`);
  assert.deepEqual(fk, [
    { name: 'goods_receipt_items', action: 'r' },
    { name: 'purchase_invoice_items', action: 'r' },
    { name: 'stock_movements', action: 'r' },
    { name: 'stock_opname_items', action: 'r' },
    { name: 'transaction_items', action: 'n' },
  ]);
});

test('PK-08 blokir tiap FK pembelian/penerimaan/opname dan izinkan setelah draf dilepas', async (t) => {
  const { db, ids } = await setup(t);
  const draft = await product(db, ids);
  const receipt = await product(db, ids);
  const opname = await product(db, ids, { track: true });
  const used = denied('23514', 'PK08_PRODUCT_IN_USE');
  const [supplier] = await query(db, `
    INSERT INTO suppliers(store_id,name) VALUES ($1,'qa_pk08_pemasok') RETURNING id`, [ids.store]);
  const invoice = await runAs(db, ids.warehouse, () => rpc(
    db, `save_purchase_invoice(NULL,$1,'qa_pk08_faktur',CURRENT_DATE,NULL,NULL,$2::jsonb)`,
    [supplier.id, JSON.stringify([{ product_id: draft, quantity: 1, unit_cost: 50 }])],
  ));
  const [{ id: line }] = await query(db, 'SELECT id FROM purchase_invoice_items WHERE invoice_id=$1', [invoice.id]);
  const [receiptRow] = await query(db, `
    INSERT INTO goods_receipts(store_id,invoice_id,receipt_number)
    VALUES ($1,$2,'qa_pk08_receive') RETURNING id`, [ids.store, invoice.id]);
  // Give the receipt its own product to exercise that FK independently.
  await db.query(`INSERT INTO goods_receipt_items(receipt_id,invoice_item_id,product_id,quantity_received,unit_cost)
    VALUES ($1,$2,$3,1,50)`, [receiptRow.id, line, receipt]);
  await runAs(db, ids.warehouse, async () => {
    const session = await rpc(db, `create_stock_opname_session(NULL,'qa_pk08_opname',NULL)`);
    await rpc(db, 'start_stock_opname_session($1)', [session.id]);
  });
  assert.equal((await query(db, 'SELECT * FROM stock_opname_items WHERE product_id=$1', [opname])).length, 1);
  const remove = (id) => rpc(db, 'delete_product_v1($1)', [id]);
  await runAs(db, ids.owner, async () => {
    for (const id of [draft, receipt, opname]) await assert.rejects(remove(id), used);
  });
  await db.query('DELETE FROM goods_receipts WHERE id=$1', [receiptRow.id]);
  await db.query('DELETE FROM purchase_invoices WHERE id=$1', [invoice.id]);
  await runAs(db, ids.owner, async () => {
    assert.equal((await remove(draft)).id, draft);
    assert.equal((await remove(receipt)).id, receipt);
  });
});

test('PK-08 cleanup fresh tetap dapat menghapus transaksi historis, produk, toko dan akun fixture', async (t) => {
  const db = await createFreshSetupDatabase();
  t.after(() => db.close());
  const owner = crypto.randomUUID();
  const email = `qa_pk08_${owner}@example.com`;
  await db.query('INSERT INTO auth.users(id,email,email_confirmed_at) VALUES ($1,$2,now())', [owner, email]);
  const [{ id: store, organization_id: org }] = await query(db, 'SELECT id,organization_id FROM stores WHERE owner_id=$1', [owner]);
  const item = await product(db, { store });
  const [{ id: transaction }] = await query(db,
    `INSERT INTO transactions(store_id,cashier_id,invoice_number,total_amount,payment_method,status)
     VALUES ($1,$2,'qa_pk08_voided',5000,'Cash','voided') RETURNING id`, [store, owner]);
  await db.query(`INSERT INTO transaction_items(transaction_id,product_id,product_name,product_price,quantity,subtotal)
    VALUES ($1,$2,'Fixture',5000,1,5000)`, [transaction, item]);
  await db.query('DELETE FROM transactions WHERE id=$1 AND store_id=$2', [transaction, store]);
  assert.deepEqual(await query(db, 'SELECT 1 FROM transaction_items WHERE transaction_id=$1', [transaction]), []);
  await db.query('DELETE FROM products WHERE id=$1 AND store_id=$2', [item, store]);
  await db.query('DELETE FROM registers WHERE store_id=$1', [store]);
  await db.query('UPDATE profiles SET store_id=NULL WHERE id=$1 AND store_id=$2', [owner, store]);
  await db.query('DELETE FROM stores WHERE id=$1 AND owner_id=$2', [store, owner]);
  await db.query('DELETE FROM organizations WHERE id=$1 AND created_by=$2', [org, owner]);
  await db.query('DELETE FROM auth.users WHERE id=$1 AND email=$2', [owner, email]);
  assert.deepEqual(await query(db, `SELECT
    EXISTS(SELECT 1 FROM public.stores WHERE id=$1) AS store,
    EXISTS(SELECT 1 FROM public.product_categories WHERE organization_id=$2) AS category,
    EXISTS(SELECT 1 FROM public.profiles WHERE id=$3) AS profile,
    EXISTS(SELECT 1 FROM auth.users WHERE id=$3) AS owner`, [store, org, owner]),
  [{ store: false, category: false, profile: false, owner: false }]);
});
