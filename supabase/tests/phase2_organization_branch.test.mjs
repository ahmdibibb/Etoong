import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';

import {
  actAs,
  createPhase2Database,
  expectError,
  seedStore,
} from './phase2_helpers.mjs';

const ownerId = '00000000-0000-0000-0000-000000009901';
const storeAId = '10000000-0000-0000-0000-000000009901';
const storeBId = '10000000-0000-0000-0000-000000009902';

async function seedLegacyOwnerWithTwoStores(db) {
  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at)
     VALUES ($1, 'legacy-owner@example.com', NOW());`,
    [ownerId],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email, store_id)
     VALUES ($1, 'Legacy Owner', 'legacy-owner@example.com', NULL);`,
    [ownerId],
  );
  await db.query(
    `INSERT INTO public.stores
       (id, name, owner_id, onboarding_state, created_at)
     VALUES
       ($1, 'Cabang Pertama', $3, 'ready', '2025-01-01T00:00:00Z'),
       ($2, 'Cabang Kedua', $3, 'ready', '2025-02-01T00:00:00Z');`,
    [storeAId, storeBId, ownerId],
  );
  await db.query(
    `UPDATE public.profiles SET store_id = $1 WHERE id = $2;`,
    [storeAId, ownerId],
  );
  await db.query(
    `INSERT INTO public.products (name, category, price, store_id)
     VALUES ('Produk Lama', 'Umum', 12000, $1);`,
    [storeBId],
  );
}

test('Phase 2 organization: legacy stores milik owner yang sama memakai satu organization tanpa memindahkan data', async () => {
  const { db } = await createPhase2Database({
    beforeMigrations: seedLegacyOwnerWithTwoStores,
  });

  const organizations = await db.query(
    `SELECT id, name FROM public.organizations ORDER BY id;`,
  );
  assert.deepEqual(organizations.rows, [
    { id: ownerId, name: 'Cabang Pertama' },
  ]);

  const branches = await db.query(
    `SELECT id, organization_id FROM public.stores
     WHERE id IN ($1, $2) ORDER BY id;`,
    [storeAId, storeBId],
  );
  assert.deepEqual(branches.rows, [
    { id: storeAId, organization_id: ownerId },
    { id: storeBId, organization_id: ownerId },
  ]);

  const product = await db.query(
    `SELECT store_id FROM public.products WHERE name = 'Produk Lama';`,
  );
  assert.equal(product.rows[0].store_id, storeBId);
});

test('Phase 2 branch: owner membuat dan memilih branch, role branch lain tetap dibatasi', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '31' });
  const b = await seedStore(db, { suffix: '32' });

  await actAs(db, a.owner);
  const created = await db.query(
    `SELECT public.create_branch(
       'Cabang Bandung', 'Jl. Asia Afrika', '022-123', 'retail_store', TRUE
     ) AS branch;`,
  );
  const branchId = created.rows[0].branch.id;
  assert.match(branchId, /^[0-9a-f-]{36}$/);
  assert.equal(created.rows[0].branch.name, 'Cabang Bandung');

  const ownerBranches = await db.query(
    `SELECT id, name, role, is_active, is_current
     FROM public.list_authorized_branches();`,
  );
  assert.deepEqual(
    ownerBranches.rows.map((row) => row.name).sort(),
    ['Cabang Bandung', 'Toko 31'],
  );
  assert.equal(ownerBranches.rows.every((row) => row.role === 'owner'), true);

  const switched = await db.query(
    `SELECT public.switch_active_branch($1) AS branch;`,
    [branchId],
  );
  assert.equal(switched.rows[0].branch.id, branchId);
  const active = await db.query(
    `SELECT store_id FROM public.profiles WHERE id = $1;`,
    [a.owner],
  );
  assert.equal(active.rows[0].store_id, branchId);

  await actAs(db, a.manager);
  await expectError(
    () => db.query(`SELECT public.switch_active_branch($1);`, [branchId]),
    /Akses branch ditolak/,
  );

  await actAs(db, b.owner);
  await expectError(
    () => db.query(`SELECT public.switch_active_branch($1);`, [a.store]),
    /Akses branch ditolak/,
  );
});

test('Phase 2 security: profile pointer, revocation, dan RLS tetap default-deny', async (t) => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '41' });
  const b = await seedStore(db, { suffix: '42' });

  await t.test('client authenticated tidak dapat mengubah profiles.store_id', async () => {
    await db.exec(`
      SET ROLE authenticated;
      SELECT set_config('request.jwt.claim.sub', '${a.cashier}', false);
    `);
    await expectError(
      () => db.query(`UPDATE public.profiles SET store_id = $1 WHERE id = $2;`, [
        b.store,
        a.cashier,
      ]),
      /permission denied|column .*store_id/i,
    );
    await db.exec('RESET ROLE;');
  });

  await t.test('membership tidak dapat dipalsukan lewat INSERT langsung', async () => {
    await db.exec(`
      SET ROLE authenticated;
      SELECT set_config('request.jwt.claim.sub', '${a.cashier}', false);
    `);
    await expectError(
      () => db.query(
        `INSERT INTO public.store_members (store_id, user_id, role)
         VALUES ($1, $2, 'manager');`,
        [b.store, a.cashier],
      ),
      /permission denied/i,
    );
    await db.exec('RESET ROLE;');
  });

  await t.test('revocation membuat current_store_id null walau pointer profile masih sama', async () => {
    await actAs(db, a.owner);
    await db.query(`SELECT public.deactivate_store_member($1);`, [a.manager]);
    await actAs(db, a.manager);
    const scope = await db.query(
      `SELECT public.current_store_id() AS current_store,
              public.can_access_store($1) AS can_access;`,
      [a.store],
    );
    assert.equal(scope.rows[0].current_store, null);
    assert.equal(scope.rows[0].can_access, false);
  });

  await t.test('RLS tidak menampilkan produk organisasi lain', async () => {
    await db.exec('GRANT SELECT ON public.products TO authenticated;');
    await db.exec(`
      SET ROLE authenticated;
      SELECT set_config('request.jwt.claim.sub', '${a.cashier}', false);
    `);
    const rows = await db.query(
      `SELECT store_id FROM public.products WHERE store_id = $1;`,
      [b.store],
    );
    assert.equal(rows.rows.length, 0);
    await db.exec('RESET ROLE;');
  });
});

test('Phase 2 membership: Kasir lintas cabang diperbolehkan (D15/H6a) dan backfill replay tidak duplikat', async () => {
  // PK-05 mengubah tipe balikan list_authorized_branches, jadi pemutaran ulang
  // migration lama sesudahnya memang ditolak PostgreSQL. Replay diuji pada
  // database sebelum PK-05 supaya kontrak aslinya tetap terbukti.
  const { db } = await createPhase2Database({
    skipFiles: ['20261122000000_phase2_18_business_types.sql', '20261209000000_phase2_35_outlet_isolation.sql'],
  });
  const a = await seedStore(db, { suffix: '51' });
  const b = await seedStore(db, { suffix: '52' });

  await actAs(db, b.owner);
  const res = await db.query(
    `SELECT public.upsert_store_member('cashier-51@example.com', 'cashier') AS payload;`,
  );
  assert.equal(res.rows[0].payload.role, 'cashier');
  assert.equal(res.rows[0].payload.store_id, b.store);

  const migration = await readFile(
    new URL('../migrations/20261106000200_phase2_organization_multibranch.sql', import.meta.url),
    'utf8',
  );
  await db.exec(migration);

  const duplicateCheck = await db.query(
    `SELECT organization_id, user_id, count(*)::INT AS total
     FROM public.organization_members
     GROUP BY organization_id, user_id
     HAVING count(*) > 1;`,
  );
  assert.equal(duplicateCheck.rows.length, 0);

  const organizations = await db.query(
    `SELECT count(*)::INT AS total FROM public.organizations
     WHERE id IN ($1, $2);`,
    [a.owner, b.owner],
  );
  assert.equal(organizations.rows[0].total, 2);
});

test('Phase 2 management: hanya owner organisasi mengubah profil dan status branch', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '61' });

  await actAs(db, a.owner);
  const created = await db.query(
    `SELECT public.create_branch('Cabang Lama') AS branch;`,
  );
  const branchId = created.rows[0].branch.id;

  const updated = await db.query(
    `SELECT public.update_branch_profile(
       $1, 'Cabang Baru', 'Alamat Baru', '0812', 'services', FALSE
     ) AS branch;`,
    [branchId],
  );
  assert.equal(updated.rows[0].branch.name, 'Cabang Baru');
  // Kode lama diterima dan disimpan sebagai kode baru sejak PK-05.
  assert.equal(updated.rows[0].branch.business_type, 'service_other');
  const projected = await db.query(
    `SELECT business_type, business_type_code
     FROM public.list_authorized_branches() WHERE id = $1;`,
    [branchId],
  );
  assert.equal(projected.rows[0].business_type, 'services');
  assert.equal(projected.rows[0].business_type_code, 'service_other');

  const organization = await db.query(
    `SELECT public.update_organization_profile($1, 'Usaha Nusantara') AS organization
     FROM public.stores WHERE id = $2;`,
    [a.owner, a.store],
  );
  assert.equal(organization.rows[0].organization.name, 'Usaha Nusantara');

  await actAs(db, a.manager);
  await expectError(
    () => db.query(
      `SELECT public.update_branch_profile(
         $1, 'Diambil Alih', NULL, NULL, 'other', FALSE
       );`,
      [a.store],
    ),
    /Akses organisasi ditolak/,
  );

  await actAs(db, a.owner);
  await db.query(`SELECT public.set_branch_active($1, FALSE);`, [branchId]);
  await expectError(
    () => db.query(`SELECT public.switch_active_branch($1);`, [branchId]),
    /Akses branch ditolak/,
  );
});

test('Phase 2 staff bootstrap: assignment aman membuka branch siap tanpa owner onboarding', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '71' });
  const staffId = '00000000-0000-0000-0000-000000007199';
  const placeholderId = '10000000-0000-0000-0000-000000007199';

  await db.query(
    `INSERT INTO auth.users (id, email, email_confirmed_at)
     VALUES ($1, 'new-staff@example.com', NOW());`,
    [staffId],
  );
  await db.query(
    `INSERT INTO public.profiles (id, full_name, email)
     VALUES ($1, 'New Staff', 'new-staff@example.com');`,
    [staffId],
  );
  await db.query(
    `INSERT INTO public.stores
       (id, name, owner_id, onboarding_state, business_type)
     VALUES ($1, 'Toko baru', $2, 'needs_business_type', NULL);`,
    [placeholderId, staffId],
  );
  await db.query(
    `UPDATE public.profiles SET store_id = $1 WHERE id = $2;`,
    [placeholderId, staffId],
  );

  await actAs(db, a.owner);
  await db.query(
    `SELECT public.upsert_store_member('new-staff@example.com', 'cashier');`,
  );

  const pointer = await db.query(
    `SELECT store_id FROM public.profiles WHERE id = $1;`,
    [staffId],
  );
  assert.equal(pointer.rows[0].store_id, a.store);

  await actAs(db, staffId);
  const onboarding = await db.query(
    `SELECT public.get_business_onboarding() AS state;`,
  );
  assert.equal(onboarding.rows[0].state.store_id, a.store);
  assert.equal(onboarding.rows[0].state.onboarding_state, 'ready');
});

test('Phase 2 organization membership: owner dapat menunjuk admin tanpa self-escalation', async () => {
  const { db } = await createPhase2Database();
  const a = await seedStore(db, { suffix: '81' });

  await actAs(db, a.owner);
  const assigned = await db.query(
    `SELECT public.upsert_organization_member(
       $1, 'manager-81@example.com', 'admin'
     ) AS membership;`,
    [a.owner],
  );
  assert.equal(assigned.rows[0].membership.role, 'admin');

  await actAs(db, a.manager);
  const created = await db.query(
    `SELECT public.create_branch('Cabang oleh Admin') AS branch;`,
  );
  assert.equal(created.rows[0].branch.name, 'Cabang oleh Admin');

  await expectError(
    () => db.query(
      `SELECT public.upsert_organization_member(
         $1, 'manager-81@example.com', 'owner'
       );`,
      [a.owner],
    ),
    /Hanya owner organisasi/,
  );

  await actAs(db, a.owner);
  await db.query(
    `SELECT public.deactivate_organization_member($1, $2);`,
    [a.owner, a.manager],
  );
  await actAs(db, a.manager);
  const revoked = await db.query(
    `SELECT public.can_access_store($1) AS other_branch_access;`,
    [created.rows[0].branch.id],
  );
  assert.equal(revoked.rows[0].other_branch_access, false);
});
