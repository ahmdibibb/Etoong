// SPIKE PK-06S - SEKALI PAKAI, BUKAN KODE PRODUK.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';

import {
  actAs,
  createPhase2Database,
} from '../../tests/phase2_helpers.mjs';

const proposedSqlUrl = new URL(
  './handle_new_user_internal_proposed.sql',
  import.meta.url,
);

const ordinaryUserId = '60000000-0000-0000-0000-000000000001';
const internalUserId = '60000000-0000-0000-0000-000000000002';

async function count(db, sql, params = []) {
  const result = await db.query(sql, params);
  return Number(result.rows[0].count);
}

test('L1 akun biasa tetap membuat seluruh bootstrap dan akun internal hanya membuat profil', async () => {
  const { db } = await createPhase2Database();
  try {
    await db.exec(await readFile(proposedSqlUrl, 'utf8'));
    await db.exec(`
      DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
      CREATE TRIGGER on_auth_user_created
        AFTER INSERT ON auth.users
        FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
    `);

    await db.query(
      `INSERT INTO auth.users (
         id, email, email_confirmed_at, raw_user_meta_data
       ) VALUES ($1, $2, NOW(), $3);`,
      [
        ordinaryUserId,
        'ordinary-pk06s@example.invalid',
        JSON.stringify({ full_name: 'Ordinary PK-06S' }),
      ],
    );

    assert.equal(
      await count(db, 'SELECT count(*) FROM public.profiles WHERE id = $1', [
        ordinaryUserId,
      ]),
      1,
    );
    assert.equal(
      await count(db, 'SELECT count(*) FROM public.stores WHERE owner_id = $1', [
        ordinaryUserId,
      ]),
      1,
    );
    assert.equal(
      await count(
        db,
        'SELECT count(*) FROM public.organizations WHERE created_by = $1',
        [ordinaryUserId],
      ),
      1,
    );
    assert.equal(
      await count(
        db,
        `SELECT count(*)
         FROM public.registers r
         JOIN public.stores s ON s.id = r.store_id
         WHERE s.owner_id = $1`,
        [ordinaryUserId],
      ),
      1,
    );
    assert.equal(
      await count(
        db,
        `SELECT count(*)
         FROM public.product_categories c
         JOIN public.organizations o ON o.id = c.organization_id
         WHERE o.created_by = $1`,
        [ordinaryUserId],
      ),
      3,
    );

    await db.query(
      `INSERT INTO auth.users (
         id, email, email_confirmed_at, raw_user_meta_data
       ) VALUES ($1, $2, NOW(), $3);`,
      [
        internalUserId,
        'internal-pk06s@example.invalid',
        JSON.stringify({
          full_name: 'Internal PK-06S',
          etoong_internal: 'true',
        }),
      ],
    );

    assert.equal(
      await count(db, 'SELECT count(*) FROM public.profiles WHERE id = $1', [
        internalUserId,
      ]),
      1,
    );
    assert.equal(
      await count(db, 'SELECT count(*) FROM public.stores WHERE owner_id = $1', [
        internalUserId,
      ]),
      0,
    );
    assert.equal(
      await count(
        db,
        'SELECT count(*) FROM public.organizations WHERE created_by = $1',
        [internalUserId],
      ),
      0,
    );
    assert.equal(
      await count(
        db,
        `SELECT count(*)
         FROM public.registers r
         JOIN public.stores s ON s.id = r.store_id
         WHERE s.owner_id = $1`,
        [internalUserId],
      ),
      0,
    );
    assert.equal(
      await count(
        db,
        `SELECT count(*)
         FROM public.product_categories c
         JOIN public.organizations o ON o.id = c.organization_id
         WHERE o.created_by = $1`,
        [internalUserId],
      ),
      0,
    );

    await db.query(
      'UPDATE public.profiles SET store_id = $1 WHERE id = $2',
      [ordinaryUserId, internalUserId],
    );
    await db.query(
      `INSERT INTO public.store_members (
         store_id, user_id, role, is_active
       ) VALUES ($1, $2, 'cashier', TRUE);`,
      [ordinaryUserId, internalUserId],
    );
    await actAs(db, internalUserId);

    const permission = await db.query(
      `SELECT public.has_store_permission($1, 'pos.sell') AS allowed`,
      [ordinaryUserId],
    );
    assert.equal(permission.rows[0].allowed, true);

    const cleanupSafety = await db.query(
      `SELECT
         email_confirmed_at IS NOT NULL AS confirmed,
         raw_user_meta_data->>'etoong_internal' AS marker
       FROM auth.users
       WHERE id = $1`,
      [internalUserId],
    );
    assert.deepEqual(cleanupSafety.rows[0], {
      confirmed: true,
      marker: 'true',
    });
  } finally {
    await db.close();
  }
});

test('L2 UPDATE increment RETURNING tidak kehilangan kenaikan paralel', async () => {
  const { db } = await createPhase2Database();
  try {
    await db.exec(`
      CREATE TEMP TABLE spike_pk06s_attempts (
        account_id UUID PRIMARY KEY,
        failed INTEGER NOT NULL DEFAULT 0
      );
      INSERT INTO spike_pk06s_attempts (account_id)
      VALUES ('70000000-0000-0000-0000-000000000001');
    `);

    const increments = await Promise.all(
      Array.from({ length: 10 }, () =>
        db.query(
          `UPDATE spike_pk06s_attempts
           SET failed = failed + 1
           WHERE account_id = $1
           RETURNING failed`,
          ['70000000-0000-0000-0000-000000000001'],
        ),
      ),
    );
    const returned = increments
      .map((result) => Number(result.rows[0].failed))
      .sort((a, b) => a - b);

    assert.deepEqual(returned, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    assert.equal(
      await count(
        db,
        'SELECT failed AS count FROM spike_pk06s_attempts WHERE account_id = $1',
        ['70000000-0000-0000-0000-000000000001'],
      ),
      10,
    );
  } finally {
    await db.close();
  }
});

test('L2 metadata read-modify-write dapat kehilangan satu kenaikan', () => {
  const metadataAtStart = { failed: 0 };
  const requestA = { ...metadataAtStart, failed: metadataAtStart.failed + 1 };
  const requestB = { ...metadataAtStart, failed: metadataAtStart.failed + 1 };

  let stored = metadataAtStart;
  stored = requestA;
  stored = requestB;

  assert.equal(stored.failed, 1);
});
