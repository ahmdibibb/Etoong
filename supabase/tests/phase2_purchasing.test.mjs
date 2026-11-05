import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

async function createInvoice(db, ids, { quantity = 5, unitCost = 12000 } = {}) {
  const supplier = await db.query(
    `SELECT public.upsert_supplier(NULL, 'PT Sumber Kopi', '0811', NULL, NULL, NULL) AS payload;`,
  );
  const supplierId = supplier.rows[0].payload.id;

  const invoice = await db.query(
    `SELECT public.save_purchase_invoice(
       NULL, $1, $2, CURRENT_DATE, NULL, 'Uji faktur', $3::jsonb
     ) AS payload;`,
    [
      supplierId,
      `INV-${Math.random().toString(36).slice(2, 8)}`,
      JSON.stringify([
        { product_id: ids.productTracked, quantity, unit_cost: unitCost },
      ]),
    ],
  );

  const items = await db.query(
    `SELECT id, quantity, received_quantity FROM public.purchase_invoice_items
     WHERE invoice_id = $1 ORDER BY line_no;`,
    [invoice.rows[0].payload.id],
  );

  return { supplierId, invoice: invoice.rows[0].payload, items: items.rows };
}

async function balance(db, productId) {
  const rows = await db.query(
    `SELECT current_stock FROM public.products WHERE id = $1;`,
    [productId],
  );
  return rows.rows[0].current_stock;
}

test('P2-04/05 pembelian: draft tidak menambah stok, penerimaan parsial tepat sekali', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '41' });
  await actAs(db, ids.warehouse);

  const { invoice, items } = await createInvoice(db, ids, { quantity: 5 });

  await t.test('faktur draft tidak mengubah stok', async () => {
    assert.equal(invoice.status, 'draft');
    assert.equal(invoice.stock_changed, false);
    assert.equal(await balance(db, ids.productTracked), 10);

    const ledger = await db.query(
      `SELECT count(*)::int AS n FROM public.stock_movements
       WHERE product_id = $1 AND movement_type = 'purchase_receipt';`,
      [ids.productTracked],
    );
    assert.equal(ledger.rows[0].n, 0);
  });

  await t.test('penerimaan parsial menambah stok sesuai qty diterima', async () => {
    const result = await db.query(
      `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-1', NULL) AS payload;`,
      [
        invoice.id,
        JSON.stringify([{ invoice_item_id: items[0].id, quantity_received: 2 }]),
      ],
    );

    assert.equal(result.rows[0].payload.invoice_status, 'partial');
    assert.equal(result.rows[0].payload.remaining_quantity, 3);
    assert.equal(await balance(db, ids.productTracked), 12);
  });

  await t.test('retry penerimaan dengan key sama tidak menggandakan stok (T11/T15)', async () => {
    const first = await db.query(
      `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-1', NULL) AS payload;`,
      [
        invoice.id,
        JSON.stringify([{ invoice_item_id: items[0].id, quantity_received: 2 }]),
      ],
    );
    assert.equal(first.rows[0].payload.receipt_id !== null, true);
    assert.equal(await balance(db, ids.productTracked), 12);
  });

  await t.test('penerimaan melebihi sisa ditolak', async () => {
    await expectError(
      () =>
        db.query(
          `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-2', NULL);`,
          [
            invoice.id,
            JSON.stringify([
              { invoice_item_id: items[0].id, quantity_received: 4 },
            ]),
          ],
        ),
      /melebihi sisa pesanan/,
    );
    assert.equal(await balance(db, ids.productTracked), 12);
  });

  await t.test('baris ganda dalam satu penerimaan ditolak', async () => {
    await expectError(
      () =>
        db.query(
          `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-dup', NULL);`,
          [
            invoice.id,
            JSON.stringify([
              { invoice_item_id: items[0].id, quantity_received: 1 },
              { invoice_item_id: items[0].id, quantity_received: 1 },
            ]),
          ],
        ),
      /tidak boleh dikirim dua kali/,
    );
  });

  await t.test('penerimaan penuh mengubah status dan harga beli produk', async () => {
    const result = await db.query(
      `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-3', NULL) AS payload;`,
      [
        invoice.id,
        JSON.stringify([{ invoice_item_id: items[0].id, quantity_received: 3 }]),
      ],
    );
    assert.equal(result.rows[0].payload.invoice_status, 'received');
    assert.equal(await balance(db, ids.productTracked), 15);

    const product = await db.query(
      `SELECT purchase_price FROM public.products WHERE id = $1;`,
      [ids.productTracked],
    );
    assert.equal(product.rows[0].purchase_price, 12000);

    await expectError(
      () =>
        db.query(
          `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-4', NULL);`,
          [
            invoice.id,
            JSON.stringify([{ invoice_item_id: items[0].id, quantity_received: 1 }]),
          ],
        ),
      /tidak dapat menerima barang/,
    );
  });

  await t.test('ledger penerimaan tercatat satu event per penerimaan', async () => {
    const rows = await db.query(
      `SELECT quantity_delta, balance_after FROM public.stock_movements
       WHERE product_id = $1 AND movement_type = 'purchase_receipt'
       ORDER BY sequence;`,
      [ids.productTracked],
    );
    assert.deepEqual(
      rows.rows.map((r) => r.quantity_delta),
      [2, 3],
    );
    assert.deepEqual(
      rows.rows.map((r) => r.balance_after),
      [12, 15],
    );
  });
});

test('P2-04/05 pembelian: otorisasi & koreksi', async (t) => {
  const { db } = await createPhase2Database();
  const ids = await seedStore(db, { suffix: '42' });

  await actAs(db, ids.warehouse);
  const { invoice, items } = await createInvoice(db, ids, { quantity: 4 });

  await t.test('kasir tidak boleh membuat faktur maupun menerima barang', async () => {
    await actAs(db, ids.cashier);
    await expectError(
      () =>
        db.query(
          `SELECT public.upsert_supplier(NULL, 'Supplier Nakal');`,
        ),
      /Akses ditolak/,
    );
    await expectError(
      () =>
        db.query(
          `SELECT public.post_goods_receipt($1, $2::jsonb, 'x-1', NULL);`,
          [
            invoice.id,
            JSON.stringify([
              { invoice_item_id: items[0].id, quantity_received: 1 },
            ]),
          ],
        ),
      /Akses ditolak/,
    );
  });

  await t.test('produk toko lain ditolak pada faktur', async () => {
    const other = await seedStore(db, { suffix: '43' });
    await actAs(db, ids.warehouse);

    const supplier = await db.query(
      `SELECT public.upsert_supplier(NULL, 'PT Lintas') AS payload;`,
    );

    await expectError(
      () =>
        db.query(
          `SELECT public.save_purchase_invoice(NULL, $1, 'INV-X', CURRENT_DATE, NULL, NULL, $2::jsonb);`,
          [
            supplier.rows[0].payload.id,
            JSON.stringify([{ product_id: other.productTracked, quantity: 1, unit_cost: 1000 }]),
          ],
        ),
      /bukan milik toko ini/,
    );
  });

  await t.test('pembalik penerimaan mengembalikan stok dan tidak menghapus ledger', async () => {
    await actAs(db, ids.warehouse);
    const receipt = await db.query(
      `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-rev', NULL) AS payload;`,
      [
        invoice.id,
        JSON.stringify([{ invoice_item_id: items[0].id, quantity_received: 4 }]),
      ],
    );
    assert.equal(await balance(db, ids.productTracked), 14);

    await db.query(
      `SELECT public.reverse_goods_receipt($1, 'Salah input supplier');`,
      [receipt.rows[0].payload.receipt_id],
    );
    assert.equal(await balance(db, ids.productTracked), 10);

    const ledger = await db.query(
      `SELECT movement_type, quantity_delta FROM public.stock_movements
       WHERE product_id = $1 ORDER BY sequence;`,
      [ids.productTracked],
    );
    const types = ledger.rows.map((r) => r.movement_type);
    assert.deepEqual(types, ['opening_balance', 'purchase_receipt', 'receipt_reversal']);
    assert.equal(ledger.rows[2].quantity_delta, -4);

    await expectError(
      () =>
        db.query(`SELECT public.reverse_goods_receipt($1, 'Dua kali');`, [
          receipt.rows[0].payload.receipt_id,
        ]),
      /sudah dibalik/,
    );
  });

  await t.test('faktur dengan penerimaan tidak bisa dibatalkan', async () => {
    await actAs(db, ids.warehouse);
    await db.query(
      `SELECT public.post_goods_receipt($1, $2::jsonb, 'rcpt-partial', NULL);`,
      [
        invoice.id,
        JSON.stringify([{ invoice_item_id: items[0].id, quantity_received: 1 }]),
      ],
    );

    await actAs(db, ids.owner);
    await expectError(
      () =>
        db.query(`SELECT public.cancel_purchase_invoice($1, 'Batal');`, [
          invoice.id,
        ]),
      /sudah memiliki penerimaan/,
    );
  });
});
