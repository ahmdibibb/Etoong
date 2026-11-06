import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const occurredAt = '2026-11-06T08:00:00.000Z';

function upsertPayload(overrides = {}) {
  return {
    local_id: 'local-order-01',
    server_id: null,
    table_name: 'Meja 01',
    items: [
      {
        product_id: '20000000-0000-0000-0000-000000000021',
        name: 'Kopi Susu',
        price: 18000,
        quantity: 1,
      },
    ],
    total_amount: 18000,
    expected_version: null,
    ...overrides,
  };
}

async function syncOperation(db, {
  operationId,
  operationType = 'saved_order.upsert',
  payload = upsertPayload(),
  payloadHash = 'sha256:payload-01',
  deviceId = 'phone-01',
} = {}) {
  const result = await db.query(
    `SELECT public.sync_saved_order_operation(
       $1, $2, $3::jsonb, $4, $5::timestamptz, 1, $6, ARRAY[]::text[]
     ) AS value;`,
    [
      operationId,
      operationType,
      JSON.stringify(payload),
      payloadHash,
      occurredAt,
      deviceId,
    ],
  );
  return result.rows[0].value;
}

async function actAsAuthenticated(db, userId) {
  await db.exec(`
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '${userId}', false);
    SELECT set_config('request.jwt.claim.role', 'authenticated', false);
  `);
}

test('Phase 1B sync: identical replay and timeout recovery return one durable receipt', async () => {
  const { db } = await createPhase2Database();
  const store = await seedStore(db, { suffix: '21' });
  await actAsAuthenticated(db, store.cashier);

  const first = await syncOperation(db, { operationId: 'saved-upsert-timeout-21' });
  const replayAfterLostResponse = await syncOperation(db, {
    operationId: 'saved-upsert-timeout-21',
  });

  assert.deepEqual(replayAfterLostResponse, first);
  assert.equal(first.operation_id, 'saved-upsert-timeout-21');
  assert.equal(first.payload_hash, 'sha256:payload-01');
  assert.equal(first.outcome, 'acknowledged');
  assert.equal(first.aggregate_version, 1);

  await db.exec('RESET ROLE;');
  const counts = await db.query(
    `SELECT
       (SELECT count(*)::int FROM public.saved_orders WHERE store_id = $1) AS orders,
       (SELECT count(*)::int FROM public.saved_order_sync_operations
          WHERE store_id = $1 AND operation_id = $2) AS receipts;`,
    [store.store, 'saved-upsert-timeout-21'],
  );
  assert.deepEqual(counts.rows[0], { orders: 1, receipts: 1 });
});

test('Phase 1B sync: operation id cannot be replayed with a different payload', async () => {
  const { db } = await createPhase2Database();
  const store = await seedStore(db, { suffix: '22' });
  await actAsAuthenticated(db, store.cashier);

  await syncOperation(db, { operationId: 'saved-upsert-mismatch-22' });
  await expectError(
    () => syncOperation(db, {
      operationId: 'saved-upsert-mismatch-22',
      payload: upsertPayload({ table_name: 'Payload berubah' }),
    }),
    /payload_mismatch/i,
  );
});

test('Phase 1B sync: concurrent identical requests create one order', async () => {
  const { db } = await createPhase2Database();
  const store = await seedStore(db, { suffix: '23' });
  await actAsAuthenticated(db, store.cashier);

  const [left, right] = await Promise.all([
    syncOperation(db, { operationId: 'saved-upsert-concurrent-23' }),
    syncOperation(db, { operationId: 'saved-upsert-concurrent-23' }),
  ]);

  assert.deepEqual(right, left);
  await db.exec('RESET ROLE;');
  const orderCount = await db.query(
    `SELECT count(*)::int AS count FROM public.saved_orders WHERE store_id = $1;`,
    [store.store],
  );
  assert.equal(orderCount.rows[0].count, 1);
});

test('Phase 1B sync: stale update produces a durable conflict receipt', async () => {
  const { db } = await createPhase2Database();
  const store = await seedStore(db, { suffix: '24' });
  await actAsAuthenticated(db, store.cashier);

  const created = await syncOperation(db, { operationId: 'saved-upsert-create-24' });
  await syncOperation(db, {
    operationId: 'saved-upsert-newer-24',
    payloadHash: 'sha256:payload-newer-24',
    payload: upsertPayload({
      server_id: created.aggregate_id,
      expected_version: 1,
      table_name: 'Meja 24 terbaru',
    }),
  });

  const stale = await syncOperation(db, {
    operationId: 'saved-upsert-stale-24',
    payloadHash: 'sha256:payload-stale-24',
    payload: upsertPayload({
      server_id: created.aggregate_id,
      expected_version: 1,
      table_name: 'Meja 24 stale',
    }),
  });
  const replay = await syncOperation(db, {
    operationId: 'saved-upsert-stale-24',
    payloadHash: 'sha256:payload-stale-24',
    payload: upsertPayload({
      server_id: created.aggregate_id,
      expected_version: 1,
      table_name: 'Meja 24 stale',
    }),
  });

  assert.equal(stale.outcome, 'conflict');
  assert.equal(stale.conflict_code, 'stale_version');
  assert.equal(stale.aggregate_version, 2);
  assert.deepEqual(replay, stale);
});

test('Phase 1B sync: delete is a replay-safe tombstone', async () => {
  const { db } = await createPhase2Database();
  const store = await seedStore(db, { suffix: '25' });
  await actAsAuthenticated(db, store.cashier);

  const created = await syncOperation(db, { operationId: 'saved-upsert-create-25' });
  const deletePayload = {
    local_id: 'local-order-01',
    server_id: created.aggregate_id,
    expected_version: 1,
  };
  const first = await syncOperation(db, {
    operationId: 'saved-delete-25',
    operationType: 'saved_order.delete',
    payload: deletePayload,
    payloadHash: 'sha256:delete-25',
  });
  const replay = await syncOperation(db, {
    operationId: 'saved-delete-25',
    operationType: 'saved_order.delete',
    payload: deletePayload,
    payloadHash: 'sha256:delete-25',
  });

  assert.equal(first.outcome, 'acknowledged');
  assert.deepEqual(replay, first);
  await db.exec('RESET ROLE;');
  const row = await db.query(
    `SELECT status, version FROM public.saved_orders WHERE id = $1;`,
    [created.aggregate_id],
  );
  assert.deepEqual(row.rows[0], { status: 'cancelled', version: 2 });
});

test('Phase 1B sync: authenticated access is permission and tenant isolated', async (t) => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '26' });
  const b = await seedStore(db, { suffix: '27' });

  await t.test('receipt table cannot be read directly', async () => {
    await actAsAuthenticated(db, a.cashier);
    await expectError(
      () => db.query('SELECT * FROM public.saved_order_sync_operations;'),
      /permission denied|row-level security/i,
    );
    await db.exec('RESET ROLE;');
  });

  await t.test('user without pos.sell cannot sync', async () => {
    await actAsAuthenticated(db, a.staff);
    await expectError(
      () => syncOperation(db, { operationId: 'saved-upsert-no-permission-26' }),
      /akses ditolak|permission/i,
    );
    await db.exec('RESET ROLE;');
  });

  await t.test('other tenant cannot update an aggregate by id', async () => {
    await actAsAuthenticated(db, a.cashier);
    const created = await syncOperation(db, { operationId: 'saved-upsert-tenant-a-26' });
    await db.exec('RESET ROLE;');

    await actAsAuthenticated(db, b.cashier);
    await expectError(
      () => syncOperation(db, {
        operationId: 'saved-upsert-tenant-b-27',
        payloadHash: 'sha256:tenant-b-27',
        payload: upsertPayload({
          server_id: created.aggregate_id,
          expected_version: 1,
        }),
      }),
      /pesanan tidak ditemukan|akses ditolak/i,
    );
  });
});
