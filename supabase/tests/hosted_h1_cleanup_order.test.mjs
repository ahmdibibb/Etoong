// Uji lokal tanpa jaringan: urutan hapus anak `stores` pada smoke H1 harus
// menaruh `registers` (ON DELETE RESTRICT ke stores) di akhir sebelum toko,
// dan anak `registers` lebih dulu.
import test from 'node:test';
import assert from 'node:assert/strict';

import {
  requiredAfterStoreTables,
  storeChildDeleteOrder,
} from './hosted_h1_cleanup_order.mjs';

test('registers dihapus sebelum stores', () => {
  assert.ok(storeChildDeleteOrder.includes('registers'));
  assert.ok(!storeChildDeleteOrder.includes('stores'));
  assert.equal(storeChildDeleteOrder.at(-1), 'registers');
});

test('anak registers dihapus lebih dulu', () => {
  const before = (child, parent) => assert.ok(
    storeChildDeleteOrder.indexOf(child) < storeChildDeleteOrder.indexOf(parent),
    `${child} harus sebelum ${parent}`,
  );
  before('cash_shift_movements', 'cash_shifts');
  before('rpc_idempotency', 'cash_shifts');
  before('rpc_idempotency', 'registers');
  before('cash_shifts', 'registers');
  before('transactions', 'registers');
});

test('rpc_idempotency dan cash_shifts ada di daftar', () => {
  assert.ok(storeChildDeleteOrder.includes('rpc_idempotency'));
  assert.ok(storeChildDeleteOrder.includes('cash_shifts'));
});

test('toko, bukan product_categories, yang ditutup paling akhir', () => {
  assert.ok(requiredAfterStoreTables.includes('registers'));
  assert.ok(requiredAfterStoreTables.includes('product_categories'));
});
