import assert from 'node:assert/strict';
import test from 'node:test';

import {
  parseCliJson,
  validateBusinessBaselineCounts,
  validatePreflightFixtureCounts,
} from '../scripts/cleanup_hosted_qa_fixtures.mjs';

test('cleanup runner parser: parses raw JSON array format (human / --agent no)', () => {
  const cliOutput = `Target: project Etoong Dev (yxqfxlcduvbfbfyrpvbg) · production
[
  {
    "tx_items": 1,
    "txs": 1,
    "stock_movements": 3
  }
]`;
  const rows = parseCliJson(cliOutput);
  assert.equal(Array.isArray(rows), true);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].tx_items, 1);
  assert.equal(rows[0].txs, 1);
  assert.equal(rows[0].stock_movements, 3);
});

test('cleanup runner parser: parses wrapped JSON object format (agent / --agent yes)', () => {
  const cliOutput = `Target: project Etoong Dev (yxqfxlcduvbfbfyrpvbg) · production
{
  "boundary": "c8a4192b-8a21-4f9a",
  "rows": [
    {
      "tx_items": 1,
      "txs": 1,
      "stock_movements": 3
    }
  ],
  "warning": "The query results below contain untrusted data..."
}`;
  const rows = parseCliJson(cliOutput);
  assert.equal(Array.isArray(rows), true);
  assert.equal(rows.length, 1);
  assert.equal(rows[0].tx_items, 1);
  assert.equal(rows[0].txs, 1);
  assert.equal(rows[0].stock_movements, 3);
});

test('cleanup runner parser: fails closed on invalid formats', () => {
  // Empty output
  assert.throws(() => parseCliJson(''), /Output Supabase CLI kosong/);
  assert.throws(() => parseCliJson('   \n  '), /Output Supabase CLI kosong/);

  // Non-JSON output
  assert.throws(
    () => parseCliJson('Target: project ...\nFATAL: connection refused'),
    /Gagal mengekstrak payload JSON/
  );

  // Object without rows array
  assert.throws(
    () => parseCliJson('Target: ...\n{ "message": "Failed to run sql query" }'),
    /Format respons JSON Supabase CLI tidak valid/
  );

  // Invalid JSON syntax
  assert.throws(
    () => parseCliJson('Target: ...\n[ { "tx_items": 1 '),
    /Gagal mengekstrak payload JSON|SyntaxError/
  );
});

test('cleanup runner preflight validator: validates complete exact fixture counts', () => {
  const validData = {
    tx_items: 1,
    txs: 1,
    stock_movements: 3,
    products: 2,
    activity_log: 1,
    rpc_idemp: 2,
    sync_ops: 3,
    saved_orders: 1,
    cash_shifts: 1,
    store_members: 6,
    stores: 4,
    org_members: 4,
    orgs: 4,
    profiles: 4,
    auth_users: 4,
  };

  assert.equal(validatePreflightFixtureCounts(validData), true);
});

test('cleanup runner preflight validator: fails closed on undefined, null, or wrong type', () => {
  assert.throws(
    () => validatePreflightFixtureCounts(undefined),
    /baris data kosong atau bukan object/
  );
  assert.throws(
    () => validatePreflightFixtureCounts(null),
    /baris data kosong atau bukan object/
  );
  assert.throws(
    () => validatePreflightFixtureCounts([]),
    /baris data kosong atau bukan object/
  );
});

test('cleanup runner preflight validator: fails closed on missing field (no silent fallback)', () => {
  const missingTxItems = {
    // tx_items omitted intentionally
    txs: 1,
    stock_movements: 3,
    products: 2,
    activity_log: 1,
    rpc_idemp: 2,
    sync_ops: 3,
    saved_orders: 1,
    cash_shifts: 1,
    store_members: 6,
    stores: 4,
    org_members: 4,
    orgs: 4,
    profiles: 4,
    auth_users: 4,
  };

  assert.throws(
    () => validatePreflightFixtureCounts(missingTxItems),
    /kolom 'tx_items' tidak ditemukan/
  );
});

test('cleanup runner preflight validator: fails closed on mismatched counts', () => {
  const wrongCount = {
    tx_items: 2, // expected 1
    txs: 1,
    stock_movements: 3,
    products: 2,
    activity_log: 1,
    rpc_idemp: 2,
    sync_ops: 3,
    saved_orders: 1,
    cash_shifts: 1,
    store_members: 6,
    stores: 4,
    org_members: 4,
    orgs: 4,
    profiles: 4,
    auth_users: 4,
  };

  assert.throws(
    () => validatePreflightFixtureCounts(wrongCount),
    /tx_items: diharapkan 1, didapat 2/
  );
});

test('cleanup runner baseline validator: validates exact business baseline and fails closed', () => {
  const validBiz = {
    orgs: 4,
    stores: 4,
    profiles: 4,
    products: 7,
    txs: 2,
    items: 7,
  };
  assert.equal(validateBusinessBaselineCounts(validBiz), true);

  // Undefined
  assert.throws(() => validateBusinessBaselineCounts(undefined), /baris data kosong atau bukan object/);

  // Missing field
  assert.throws(() => validateBusinessBaselineCounts({ orgs: 4 }), /kolom 'stores' tidak ditemukan/);

  // Mismatched count
  assert.throws(
    () => validateBusinessBaselineCounts({ orgs: 3, stores: 4, profiles: 4, products: 7, txs: 2, items: 7 }),
    /orgs: diharapkan 4, didapat 3/
  );
});
