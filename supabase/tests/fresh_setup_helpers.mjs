import { readFile } from 'node:fs/promises';

import { PGlite } from '@electric-sql/pglite';

const root = new URL('../', import.meta.url);

export async function createFreshSetupDatabase({ beforeMigration, seed } = {}) {
  const db = new PGlite();
  await db.exec(`
    CREATE SCHEMA IF NOT EXISTS auth;
    CREATE SCHEMA IF NOT EXISTS extensions;
    DO $$ BEGIN
      IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
        CREATE ROLE anon NOLOGIN;
      END IF;
      IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
        CREATE ROLE authenticated NOLOGIN;
      END IF;
      IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
        CREATE ROLE service_role NOLOGIN;
      END IF;
    END $$;
    CREATE TABLE IF NOT EXISTS auth.users (
      id UUID PRIMARY KEY,
      email TEXT,
      email_confirmed_at TIMESTAMPTZ,
      raw_user_meta_data JSONB DEFAULT '{}'::jsonb,
      raw_app_meta_data JSONB DEFAULT '{}'::jsonb,
      created_at TIMESTAMPTZ DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS auth.sessions (id UUID PRIMARY KEY);
    CREATE OR REPLACE FUNCTION auth.uid() RETURNS UUID LANGUAGE sql STABLE
      AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::UUID';
    CREATE OR REPLACE FUNCTION extensions.crypt(text, text) RETURNS text
      LANGUAGE sql AS 'SELECT $1';
    CREATE OR REPLACE FUNCTION extensions.gen_salt(text) RETURNS text
      LANGUAGE sql AS 'SELECT ''shim''';
  `);

  let snapshot = await readFile(new URL('complete_fresh_setup.sql', root), 'utf8');
  snapshot = snapshot
    .split('CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;')
    .join('-- pgcrypto disediakan Supabase; test memakai shim');
  const hostedAcl = `
    GRANT USAGE ON SCHEMA public, auth TO authenticated;
    GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles, public.products
      TO authenticated;
    GRANT SELECT ON public.stores TO authenticated;
  `;
  const pk08 = '\n-- ================= migrations/20261123000000_phase2_19_product_lifecycle.sql';
  const index = snapshot.indexOf(pk08);
  if (index < 0) {
    await db.exec(snapshot);
    await db.exec(hostedAcl);
  } else {
    // Simulate grants before their revocation in the migration under test.
    await db.exec(snapshot.slice(0, index));
    await db.exec(hostedAcl);
    const seedAt = beforeMigration == null ? -1 : snapshot.indexOf(`\n-- ================= migrations/${beforeMigration}`);
    if (seedAt < 0) {
      await db.exec(snapshot.slice(index));
      await seed?.(db);
    } else {
      await db.exec(snapshot.slice(index, seedAt));
      await seed(db);
      await db.exec(snapshot.slice(seedAt));
    }
  }

  return db;
}

export async function actAsAuthenticated(db, userId) {
  await db.exec(`
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '${userId}', false);
    SELECT set_config('request.jwt.claim.role', 'authenticated', false);
  `);
}

export async function resetRole(db) {
  await db.exec('RESET ROLE;');
}
