import assert from 'node:assert/strict';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

test('P2-01 RBAC: matriks izin ditegakkan server', async (t) => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '11' });

  await t.test('pemilik mendapat izin owner eksplisit', async () => {
    await actAs(db, a.owner);
    const rows = await db.query(
      `SELECT public.store_role_of($1) AS role,
              public.has_store_permission($1, 'staff.manage') AS manage,
              public.has_store_permission($1, 'pos.void') AS void`,
      [a.store],
    );
    assert.equal(rows.rows[0].role, 'owner');
    assert.equal(rows.rows[0].manage, true);
    assert.equal(rows.rows[0].void, true);
  });

  await t.test('kasir ditolak untuk void, approve opname, dan kelola staf', async () => {
    await actAs(db, a.cashier);
    const rows = await db.query(
      `SELECT public.has_store_permission($1, 'pos.sell') AS sell,
              public.has_store_permission($1, 'pos.void') AS void,
              public.has_store_permission($1, 'opname.approve') AS approve,
              public.has_store_permission($1, 'staff.manage') AS staff`,
      [a.store],
    );
    assert.equal(rows.rows[0].sell, true);
    assert.equal(rows.rows[0].void, false);
    assert.equal(rows.rows[0].approve, false);
    assert.equal(rows.rows[0].staff, false);
  });

  await t.test('manager boleh operasi dan kelola staf, tetapi tidak boleh ubah pajak', async () => {
    await actAs(db, a.manager);
    const rows = await db.query(
      `SELECT public.has_store_permission($1, 'purchasing.receive') AS receive,
              public.has_store_permission($1, 'opname.post') AS post,
              public.has_store_permission($1, 'store.tax') AS tax,
              public.has_store_permission($1, 'staff.manage') AS staff`,
      [a.store],
    );
    assert.equal(rows.rows[0].receive, true);
    assert.equal(rows.rows[0].post, true);
    assert.equal(rows.rows[0].tax, false);
    assert.equal(rows.rows[0].staff, true);
  });

  await t.test('gudang boleh terima barang, tidak boleh jual/void', async () => {
    await actAs(db, a.warehouse);
    const rows = await db.query(
      `SELECT public.has_store_permission($1, 'purchasing.receive') AS receive,
              public.has_store_permission($1, 'pos.sell') AS sell,
              public.has_store_permission($1, 'pos.void') AS void`,
      [a.store],
    );
    assert.equal(rows.rows[0].receive, true);
    assert.equal(rows.rows[0].sell, false);
    assert.equal(rows.rows[0].void, false);
  });

  await t.test('RPC require_store_permission menolak kasir', async () => {
    await actAs(db, a.cashier);
    const error = await expectError(
      () =>
        db.query(
          `SELECT public.require_store_permission($1, 'opname.approve');`,
          [a.store],
        ),
      /Akses ditolak/,
    );
    assert.match(error.message, /opname\.approve/);
  });

  await t.test('kasir tidak dapat menaikkan peran sendiri lewat RPC', async () => {
    await actAs(db, a.cashier);
    await expectError(
      () =>
        db.query(`SELECT public.upsert_store_member('manager-11@example.com', 'manager');`),
      /Akses ditolak/,
    );
  });

  await t.test('owner dapat menetapkan peran anggota dan tidak bisa menjadikan owner', async () => {
    await actAs(db, a.owner);
    const result = await db.query(
      `SELECT public.upsert_store_member('staff-11@example.com', 'cashier') AS payload;`,
    );
    assert.equal(result.rows[0].payload.role, 'cashier');

    await expectError(
      () =>
        db.query(`SELECT public.upsert_store_member('staff-11@example.com', 'owner');`),
      /Peran tidak valid/,
    );
  });

  await t.test('anggota nonaktif kehilangan seluruh izin', async () => {
    await actAs(db, a.owner);
    await db.query(`SELECT public.deactivate_store_member($1);`, [a.warehouse]);
    await actAs(db, a.warehouse);
    const rows = await db.query(
      `SELECT public.has_store_permission($1, 'purchasing.receive') AS receive;`,
      [a.store],
    );
    assert.equal(rows.rows[0].receive, false);
  });
});

test('P2-01 RBAC: isolasi lintas toko', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '21' });
  const b = await seedStore(db, { suffix: '22' });

  await actAs(db, a.owner);
  const ownerA = await db.query(
    `SELECT public.has_store_permission($1, 'pos.sell') AS cross_store,
            public.has_store_permission($2, 'pos.sell') AS own_store;`,
    [b.store, a.store],
  );
  assert.equal(ownerA.rows[0].cross_store, false);
  assert.equal(ownerA.rows[0].own_store, true);

  await actAs(db, b.owner);
  const ownerB = await db.query(
    `SELECT public.has_store_permission($1, 'pos.sell') AS other_owner_in_a;`,
    [a.store],
  );
  assert.equal(ownerB.rows[0].other_owner_in_a, false);

  // Pemilik toko B hanya bisa menambah anggota ke toko B; keanggotaan
  // tersebut tidak memberi izin apa pun di toko A.
  await db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [
    b.store,
    b.owner,
  ]);
  await db.query(
    `SELECT public.upsert_store_member('staff-21@example.com', 'manager');`,
  );

  const membership = await db.query(
    `SELECT store_id, role FROM public.store_members
     WHERE user_id = $1 AND store_id = $2;`,
    [a.staff, b.store],
  );
  assert.equal(membership.rows.length, 1);
  assert.equal(membership.rows[0].role, 'manager');

  await actAs(db, a.staff);
  const denied = await db.query(
    `SELECT public.has_store_permission($1, 'staff.manage') AS in_store_a,
            public.has_store_permission($1, 'opname.approve') AS approve_a;`,
    [a.store],
  );
  assert.equal(denied.rows[0].in_store_a, false);
  assert.equal(denied.rows[0].approve_a, false);
});
