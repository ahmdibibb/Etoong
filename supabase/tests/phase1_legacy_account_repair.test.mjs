import assert from 'node:assert/strict';
import { readdir, readFile } from 'node:fs/promises';
import test from 'node:test';

import { PGlite } from '@electric-sql/pglite';

const migrationsUrl = new URL('../migrations/', import.meta.url);

const ids = {
  linkedOwner: '00000000-0000-0000-0000-000000000001',
  linkedStore: '10000000-0000-0000-0000-000000000001',
  linkedProduct: '20000000-0000-0000-0000-000000000001',
  linkedTransaction: '30000000-0000-0000-0000-000000000001',
  emptyOwner: '00000000-0000-0000-0000-000000000002',
  ambiguousOwner: '00000000-0000-0000-0000-000000000003',
  ambiguousStoreA: '10000000-0000-0000-0000-000000000003',
  ambiguousStoreB: '10000000-0000-0000-0000-000000000004',
  operator: '00000000-0000-0000-0000-000000000004',
  otherOwner: '00000000-0000-0000-0000-000000000005',
  otherStore: '10000000-0000-0000-0000-000000000005',
  operatorTransaction: '30000000-0000-0000-0000-000000000004',
  unownedLinkedOwner: '00000000-0000-0000-0000-000000000006',
  unownedLinkedStore: '10000000-0000-0000-0000-000000000006',
};

async function createLegacyDatabase() {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA auth;
    CREATE ROLE anon NOLOGIN;
    CREATE ROLE authenticated NOLOGIN;
    CREATE ROLE service_role NOLOGIN;

    CREATE FUNCTION auth.uid()
    RETURNS UUID
    LANGUAGE sql
    STABLE
    AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::UUID';

    CREATE TABLE auth.users (
      id UUID PRIMARY KEY,
      email TEXT,
      email_confirmed_at TIMESTAMPTZ,
      raw_user_meta_data JSONB NOT NULL DEFAULT '{}'::JSONB
    );

    CREATE TABLE public.profiles (
      id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
      full_name TEXT NOT NULL DEFAULT '',
      email TEXT NOT NULL DEFAULT '',
      store_id UUID,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    CREATE TABLE public.stores (
      id UUID PRIMARY KEY,
      name TEXT NOT NULL DEFAULT 'Toko',
      owner_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
      address TEXT,
      phone TEXT,
      tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
      tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 0,
      inventory_enabled BOOLEAN NOT NULL DEFAULT FALSE,
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );

    ALTER TABLE public.profiles
      ADD CONSTRAINT fk_profiles_store
      FOREIGN KEY (store_id) REFERENCES public.stores(id) ON DELETE SET NULL;

    CREATE TABLE public.products (
      id UUID PRIMARY KEY,
      store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
      created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL
    );

    CREATE TABLE public.transactions (
      id UUID PRIMARY KEY,
      store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
      cashier_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL
    );
  `);

  await db.exec(`
    INSERT INTO auth.users (id, email, email_confirmed_at, raw_user_meta_data)
    VALUES
      ('${ids.linkedOwner}', 'linked@example.com', NOW(), '{"full_name":"Linked Owner"}'),
      ('${ids.emptyOwner}', 'empty@example.com', NOW(), '{"full_name":"Empty Owner"}'),
      ('${ids.ambiguousOwner}', 'ambiguous@example.com', NOW(), '{"full_name":"Ambiguous Owner"}'),
      ('${ids.operator}', 'operator@example.com', NOW(), '{"full_name":"Operator"}'),
      ('${ids.otherOwner}', 'other@example.com', NOW(), '{"full_name":"Other Owner"}'),
      ('${ids.unownedLinkedOwner}', 'unowned@example.com', NOW(), '{"full_name":"Unowned Link"}');

    INSERT INTO public.profiles (id, full_name, email)
    VALUES
      ('${ids.linkedOwner}', 'Linked Owner', 'linked@example.com'),
      ('${ids.ambiguousOwner}', 'Ambiguous Owner', 'ambiguous@example.com'),
      ('${ids.operator}', 'Operator', 'operator@example.com'),
      ('${ids.otherOwner}', 'Other Owner', 'other@example.com'),
      ('${ids.unownedLinkedOwner}', 'Unowned Link', 'unowned@example.com');

    INSERT INTO public.stores (id, name, owner_id, address)
    VALUES
      ('${ids.linkedStore}', 'Linked Store', '${ids.linkedOwner}', NULL),
      ('${ids.ambiguousStoreA}', 'Ambiguous A', '${ids.ambiguousOwner}', NULL),
      ('${ids.ambiguousStoreB}', 'Ambiguous B', '${ids.ambiguousOwner}', NULL),
      ('${ids.otherStore}', 'Other Store', '${ids.otherOwner}', 'Jl. Lama'),
      ('${ids.unownedLinkedStore}', 'Unowned Store', NULL, NULL);

    UPDATE public.profiles
    SET store_id = '${ids.unownedLinkedStore}'
    WHERE id = '${ids.unownedLinkedOwner}';

    INSERT INTO public.products (id, store_id, created_by)
    VALUES ('${ids.linkedProduct}', '${ids.linkedStore}', '${ids.linkedOwner}');

    INSERT INTO public.transactions (id, store_id, cashier_id)
    VALUES
      ('${ids.linkedTransaction}', '${ids.linkedStore}', '${ids.linkedOwner}'),
      ('${ids.operatorTransaction}', '${ids.otherStore}', '${ids.operator}');
  `);
  return db;
}

async function scalar(db, sql, params = []) {
  const result = await db.query(sql, params);
  return Object.values(result.rows[0])[0];
}

async function applyPhase1Migrations(db) {
  const filenames = (await readdir(migrationsUrl))
    .filter((name) => name.startsWith('20261102_phase1_') && name.endsWith('.sql'))
    .sort();
  for (const filename of filenames) {
    const sql = await readFile(new URL(filename, migrationsUrl), 'utf8');
    await db.exec(sql);
  }
}

test('repairs legacy account links without moving operational data', async () => {
  const db = await createLegacyDatabase();

  try {
    await applyPhase1Migrations(db);

    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.profiles WHERE id = $1',
        [ids.linkedOwner],
      ),
      ids.linkedStore,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.transactions WHERE id = $1',
        [ids.linkedTransaction],
      ),
      ids.linkedStore,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.products WHERE id = $1',
        [ids.linkedProduct],
      ),
      ids.linkedStore,
    );

    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.profiles WHERE id = $1',
        [ids.emptyOwner],
      ),
      ids.emptyOwner,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT onboarding_state FROM public.stores WHERE id = $1',
        [ids.emptyOwner],
      ),
      'needs_business_type',
    );

    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.profiles WHERE id = $1',
        [ids.ambiguousOwner],
      ),
      null,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT reason FROM public.legacy_account_repair_issues WHERE auth_user_id = $1',
        [ids.ambiguousOwner],
      ),
      'multiple_owned_stores',
    );

    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.profiles WHERE id = $1',
        [ids.operator],
      ),
      null,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT reason FROM public.legacy_account_repair_issues WHERE auth_user_id = $1',
        [ids.operator],
      ),
      'operational_data_without_owned_store',
    );
    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.transactions WHERE id = $1',
        [ids.operatorTransaction],
      ),
      ids.otherStore,
    );

    assert.equal(
      await scalar(
        db,
        'SELECT owner_id::TEXT FROM public.stores WHERE id = $1',
        [ids.unownedLinkedStore],
      ),
      ids.unownedLinkedOwner,
    );

    const storeCount = await scalar(db, 'SELECT COUNT(*)::INT FROM public.stores');
    const issueCount = await scalar(
      db,
      'SELECT COUNT(*)::INT FROM public.legacy_account_repair_issues',
    );

    await applyPhase1Migrations(db);

    assert.equal(
      await scalar(db, 'SELECT COUNT(*)::INT FROM public.stores'),
      storeCount,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT COUNT(*)::INT FROM public.legacy_account_repair_issues',
      ),
      issueCount,
    );
  } finally {
    await db.close();
  }
});

test('requires incomplete legacy stores to complete business onboarding', async () => {
  const db = await createLegacyDatabase();

  try {
    await applyPhase1Migrations(db);

    assert.equal(
      await scalar(
        db,
        'SELECT onboarding_state FROM public.stores WHERE id = $1',
        [ids.linkedStore],
      ),
      'needs_business_type',
    );
    assert.equal(
      await scalar(
        db,
        'SELECT business_type FROM public.stores WHERE id = $1',
        [ids.linkedStore],
      ),
      null,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT onboarding_completed_at FROM public.stores WHERE id = $1',
        [ids.linkedStore],
      ),
      null,
    );
    assert.equal(
      await scalar(
        db,
        'SELECT store_id::TEXT FROM public.transactions WHERE id = $1',
        [ids.linkedTransaction],
      ),
      ids.linkedStore,
    );

    assert.equal(
      await scalar(
        db,
        'SELECT onboarding_state FROM public.stores WHERE id = $1',
        [ids.otherStore],
      ),
      'ready',
    );
  } finally {
    await db.close();
  }
});

test('completed legacy onboarding remains ready on migration rerun', async () => {
  const db = await createLegacyDatabase();

  try {
    await applyPhase1Migrations(db);
    await db.query(
      "SELECT set_config('request.jwt.claim.sub', $1, false)",
      [ids.linkedOwner],
    );
    await db.query(
      `UPDATE public.stores
       SET name = 'Usaha Lama',
           business_type = 'retail_store',
           onboarding_state = 'needs_initial_sync'
       WHERE id = $1`,
      [ids.linkedStore],
    );

    await db.query('SELECT public.complete_business_onboarding()');

    assert.notEqual(
      await scalar(
        db,
        'SELECT business_profile_confirmed_at FROM public.stores WHERE id = $1',
        [ids.linkedStore],
      ),
      null,
    );

    await applyPhase1Migrations(db);

    assert.equal(
      await scalar(
        db,
        'SELECT onboarding_state FROM public.stores WHERE id = $1',
        [ids.linkedStore],
      ),
      'ready',
    );
  } finally {
    await db.close();
  }
});
