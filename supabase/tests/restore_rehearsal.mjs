// Restore rehearsal untuk backup Supabase Etoong Dev.
//
// Membangun database PostgreSQL terisolasi (PGlite) dari file backup, lalu
// memverifikasi objek dan jumlah baris. TIDAK menyentuh hosted/Etoong Dev.
//
// Urutan pemulihan (penting — export declarative ditulis per objek, bukan
// berurutan secara dependency):
//   0. shim Supabase (schema auth/extensions, role anon/authenticated/service_role,
//      auth.users, auth.uid())
//   1. tabel + index + ENABLE RLS + comment tabel/kolom
//   2. fungsi (public.functions/*.sql) — check_function_bodies dimatikan agar
//      body SQL yang mereferensikan fungsi lain tidak gagal karena urutan file
//   3. policy + trigger + comment policy/trigger (butuh fungsi di langkah 2)
//   4. GRANT/REVOKE + ALTER DEFAULT PRIVILEGES
//   5. foreign key (termasuk file *.fk.sql yang memutus siklus stores<->profiles)
//   6. data CSV
//   7. trigger auth.users -> public.handle_new_user (setelah data, agar shim
//      auth.users tidak memicu pembuatan profil duplikat)
//
// Jalankan: node restore_rehearsal.mjs <backup-dir>
import { readFile, readdir } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { createHash } from 'node:crypto';
import path from 'node:path';
import { PGlite } from '@electric-sql/pglite';

const backupDir = process.argv[2];
if (!backupDir) {
  console.error('Usage: node restore_rehearsal.mjs <backup-dir>');
  process.exit(2);
}

const schemaDir = path.join(backupDir, 'schema');
const dataDir = path.join(backupDir, 'data');
const catalogDir = path.join(backupDir, 'catalog');
const manifestPath = path.join(backupDir, 'manifest.json');

for (const p of [schemaDir, dataDir, manifestPath]) {
  if (!existsSync(p)) {
    console.error(`FAIL: tidak ditemukan ${p}`);
    process.exit(2);
  }
}

const readText = async (p) => (await readFile(p, 'utf8')).replace(/^\uFEFF/, '');

const manifest = JSON.parse(await readText(manifestPath));
const expectedCounts = manifest.row_counts ?? {};

// ── util: daftar file ────────────────────────────────────────────────────────
async function walkFiles(dir, ext) {
  const out = [];
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...(await walkFiles(full, ext)));
    else if (entry.name.endsWith(ext)) out.push(full);
  }
  return out.sort();
}

// ── util: pemecah statement SQL (menghormati dollar-quote, string, komentar) ──
function splitStatements(sql) {
  const stmts = [];
  let buf = '';
  let i = 0;
  let dollarTag = null;
  let inSingle = false;
  let inLineComment = false;
  let inBlockComment = false;

  while (i < sql.length) {
    const ch = sql[i];
    const next = sql[i + 1];

    if (inLineComment) {
      buf += ch;
      if (ch === '\n') inLineComment = false;
      i += 1;
      continue;
    }
    if (inBlockComment) {
      buf += ch;
      if (ch === '*' && next === '/') { buf += next; i += 2; inBlockComment = false; continue; }
      i += 1;
      continue;
    }
    if (dollarTag) {
      if (sql.startsWith(dollarTag, i)) {
        buf += dollarTag;
        i += dollarTag.length;
        dollarTag = null;
        continue;
      }
      buf += ch;
      i += 1;
      continue;
    }
    if (inSingle) {
      buf += ch;
      if (ch === "'" && next === "'") { buf += next; i += 2; continue; }
      if (ch === "'") inSingle = false;
      i += 1;
      continue;
    }

    if (ch === '-' && next === '-') { buf += ch; i += 1; inLineComment = true; continue; }
    if (ch === '/' && next === '*') { buf += ch + next; i += 2; inBlockComment = true; continue; }
    if (ch === "'") { buf += ch; inSingle = true; i += 1; continue; }
    if (ch === '$') {
      const m = /^\$[A-Za-z_0-9]*\$/.exec(sql.slice(i));
      if (m) { dollarTag = m[0]; buf += dollarTag; i += dollarTag.length; continue; }
    }
    if (ch === ';') {
      const s = buf.trim();
      if (s) stmts.push(s);
      buf = '';
      i += 1;
      continue;
    }
    buf += ch;
    i += 1;
  }
  const tail = buf.trim();
  if (tail) stmts.push(tail);
  return stmts;
}

// ── util: klasifikasi statement ke fase pemulihan ────────────────────────────
const PHASE = {
  TABLE: 'tables',
  FUNCTION: 'functions',
  POLICY: 'policies',
  GRANT: 'grants',
  FK: 'foreign_keys',
  AUTH_TRIGGER: 'auth_trigger',
};

function classify(stmt) {
  const s = stmt.replace(/^\s+/, '');
  const upper = s.toUpperCase();

  if (/^CREATE\s+TABLE\b/.test(upper)) return PHASE.TABLE;
  if (/^CREATE\s+(UNIQUE\s+)?INDEX\b/.test(upper)) return PHASE.TABLE;
  if (/^ALTER\s+TABLE\b/.test(upper) && /\b(ENABLE|FORCE)\s+ROW\s+LEVEL\s+SECURITY\b/.test(upper)) {
    return PHASE.TABLE;
  }
  if (/^ALTER\s+TABLE\b/.test(upper) && /\bADD\s+CONSTRAINT\b/.test(upper) && /\bFOREIGN\s+KEY\b/.test(upper)) {
    return PHASE.FK;
  }
  if (/^COMMENT\s+ON\s+(TABLE|COLUMN)\b/.test(upper)) return PHASE.TABLE;

  if (/^CREATE\s+(OR\s+REPLACE\s+)?FUNCTION\b/.test(upper)) return PHASE.FUNCTION;
  if (/^CREATE\s+(OR\s+REPLACE\s+)?PROCEDURE\b/.test(upper)) return PHASE.FUNCTION;

  if (/^CREATE\s+POLICY\b/.test(upper)) return PHASE.POLICY;
  if (/^CREATE\s+(OR\s+REPLACE\s+)?TRIGGER\b/.test(upper)) return PHASE.POLICY;
  if (/^COMMENT\s+ON\s+(POLICY|TRIGGER)\b/.test(upper)) return PHASE.POLICY;

  if (/^COMMENT\s+ON\s+FUNCTION\b/.test(upper)) return PHASE.GRANT;
  if (/^(GRANT|REVOKE)\b/.test(upper)) return PHASE.GRANT;
  if (/^ALTER\s+DEFAULT\s+PRIVILEGES\b/.test(upper)) return PHASE.GRANT;
  if (/^COMMENT\s+ON\s+SCHEMA\b/.test(upper)) return PHASE.GRANT;

  return PHASE.GRANT;
}

// ── kumpulkan statement dari schema tree ─────────────────────────────────────
const allSqlFiles = (await walkFiles(schemaDir, '.sql')).filter(
  (f) => !f.includes('_cluster' + path.sep + 'extensions'),
);
const extensionFiles = (await walkFiles(schemaDir, '.sql')).filter((f) =>
  f.includes('_cluster' + path.sep + 'extensions'),
);

const buckets = {
  [PHASE.TABLE]: [],
  [PHASE.FUNCTION]: [],
  [PHASE.POLICY]: [],
  [PHASE.GRANT]: [],
  [PHASE.FK]: [],
  [PHASE.AUTH_TRIGGER]: [],
};

// CREATE TABLE diekspor dengan FOREIGN KEY inline, sehingga tabel harus dibuat
// dalam urutan dependency. Statement lain pada fase tabel (index, ENABLE RLS,
// COMMENT) dijalankan setelah semua tabel ada.
const tableCreate = [];
const tableRest = [];

const skipped = [];

for (const file of allSqlFiles) {
  const rel = path.relative(schemaDir, file).replace(/\\/g, '/');
  const raw = await readText(file);
  const stmts = splitStatements(raw);
  for (const stmt of stmts) {
    // Trigger pada auth.users dipasang setelah data (lihat catatan di header).
    if (/\bON\s+auth\.users\b/i.test(stmt) && /^CREATE\s+(OR\s+REPLACE\s+)?TRIGGER/i.test(stmt)) {
      buckets[PHASE.AUTH_TRIGGER].push({ rel, stmt });
      continue;
    }
    buckets[classify(stmt)].push({ rel, stmt });
  }
}

// Pisahkan CREATE TABLE dari statement tabel lainnya, lalu urutkan tabel
// secara topologis berdasarkan referensi FOREIGN KEY ... REFERENCES.
const tableNameOf = (stmt) => {
  const m = /^CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?"?([A-Za-z_0-9]+)"?\s*\.\s*"?([A-Za-z_0-9]+)"?/i.exec(
    stmt.trim(),
  );
  return m ? `${m[1]}.${m[2]}`.toLowerCase() : null;
};

const referencesOf = (stmt) => {
  const refs = [];
  const re = /REFERENCES\s+"?([A-Za-z_0-9]+)"?\s*\.\s*"?([A-Za-z_0-9]+)"?/gi;
  let m;
  while ((m = re.exec(stmt)) !== null) refs.push(`${m[1]}.${m[2]}`.toLowerCase());
  return refs;
};

for (const item of buckets[PHASE.TABLE]) {
  if (/^CREATE\s+TABLE\b/i.test(item.stmt.trim())) tableCreate.push(item);
  else tableRest.push(item);
}

// Kahn topological sort. Referensi ke schema eksternal (auth.*, extensions.*)
// dianggap sudah tersedia karena shim dibuat lebih dulu.
const created = new Set(['auth.users', 'extensions.pgcrypto', 'extensions.uuid-ossp']);
const ordered = [];
const pending = [...tableCreate];
let guard = 0;
while (pending.length > 0) {
  let progressed = false;
  for (let i = 0; i < pending.length; i += 1) {
    const item = pending[i];
    const name = tableNameOf(item.stmt);
    const refs = referencesOf(item.stmt).filter((r) => !r.startsWith('auth.') && !r.startsWith('extensions.'));
    const blockers = refs.filter((r) => r !== name && !created.has(r));
    if (blockers.length === 0) {
      ordered.push(item);
      if (name) created.add(name);
      pending.splice(i, 1);
      progressed = true;
      break;
    }
  }
  if (!progressed) {
    // Siklus tak terputus: sisanya dijalankan apa adanya (FK siklus
    // stores<->profiles seharusnya sudah dipisah ke *.fk.sql).
    ordered.push(...pending);
    break;
  }
  guard += 1;
  if (guard > 500) break;
}

buckets[PHASE.TABLE] = [...ordered, ...tableRest];

// ── jalankan ────────────────────────────────────────────────────────────────
const db = new PGlite();
const failures = [];
const executed = { tables: 0, functions: 0, policies: 0, grants: 0, foreign_keys: 0, auth_trigger: 0 };

async function runPhase(phase, statements) {
  for (const { rel, stmt } of statements) {
    try {
      await db.exec(stmt);
      executed[phase] += 1;
    } catch (error) {
      failures.push({
        phase,
        file: rel,
        statement: stmt.replace(/\s+/g, ' ').slice(0, 120),
        error: error.message.split('\n')[0],
      });
    }
  }
}

// 0. Shim Supabase.
await db.exec(`
  SET check_function_bodies = false;
  CREATE SCHEMA IF NOT EXISTS auth;
  CREATE SCHEMA IF NOT EXISTS extensions;
  DO $$
  BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN CREATE ROLE anon NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
  END
  $$;
  CREATE TABLE IF NOT EXISTS auth.users (
    id uuid PRIMARY KEY,
    email text,
    raw_user_meta_data jsonb DEFAULT '{}'::jsonb,
    created_at timestamptz DEFAULT now()
  );
  CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE
    AS 'SELECT NULLIF(current_setting(''request.jwt.claim.sub'', true), '''')::uuid';
`);

// 0b. Extension Supabase: pgcrypto/uuid-ossp tidak tersedia di PGlite.
//     Dicatat sebagai keterbatasan, bukan kegagalan (fungsi yang memakai
//     crypt() hanya dipakai di dalam body plpgsql, tidak divalidasi saat DDL).
const extensionSkipped = [];
for (const file of extensionFiles) {
  extensionSkipped.push(path.basename(file, '.sql'));
}

// 1..5. DDL berlapis.
await runPhase(PHASE.TABLE, buckets[PHASE.TABLE]);
await runPhase(PHASE.FUNCTION, buckets[PHASE.FUNCTION]);
await runPhase(PHASE.POLICY, buckets[PHASE.POLICY]);
await runPhase(PHASE.GRANT, buckets[PHASE.GRANT]);
await runPhase(PHASE.FK, buckets[PHASE.FK]);

// ── 6. Data JSONL ───────────────────────────────────────────────────────────
// Setiap baris adalah objek JSON hasil `to_jsonb(t)::text` sehingga semua tipe
// (jsonb, array, numeric, timestamptz) pulih lossless via jsonb_populate_record.
const tables = (
  await db.query(`SELECT tablename FROM pg_tables WHERE schemaname='public' ORDER BY 1`)
).rows.map((r) => r.tablename);

const readJsonl = async (file) => {
  if (!existsSync(file)) return null;
  const out = [];
  for (const line of (await readText(file)).split('\n')) {
    const v = line.trim();
    if (!v) continue;
    try { out.push(JSON.parse(v)); } catch { out.push({ __parse_error: v.slice(0, 80) }); }
  }
  return out;
};

// Shim auth.users dari profiles (id + email saja; tanpa hash/token).
// Dibuat sebelum data agar FK profiles.id -> auth.users(id) valid.
let authShim = 0;
const profileRows = await readJsonl(path.join(dataDir, 'profiles.jsonl'));
if (profileRows) {
  for (const row of profileRows) {
    if (!row?.id || row.__parse_error) continue;
    try {
      await db.query(
        `INSERT INTO auth.users (id, email) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING`,
        [row.id, row.email ?? null],
      );
      authShim += 1;
    } catch { /* shim best-effort */ }
  }
}

const dataReport = [];
// FK stores<->profiles bersiklus sehingga urutan baris tidak dijamin. FK sudah
// dibuat; constraint trigger RI dinonaktifkan sementara, lalu integritas
// diperiksa ulang secara eksplisit setelah semua data masuk.
//
// Catatan PK-02: `session_replication_role = replica` mematikan trigger biasa,
// tetapi jalur pemulihan TIDAK boleh bergantung pada itu. `cash_shifts` yang
// dipulihkan dengan `status='closed'` dijaga `trg_guard_shift_close_rpc`, dan
// guard itu juga berlaku untuk `service_role`/`postgres`. Karena itu setiap
// INSERT baris `cash_shifts` dijalankan dalam transaksi eksplisit dengan GUC
// `etoong.shift_close_rpc=on` — jalur resmi yang sama seperti RPC v3. Dengan
// begitu rehearsal ini tetap benar bila `replica` tidak dipakai (mis. restore
// manual lewat SQL editor yang hanya punya `postgres`).
await db.exec('SET session_replication_role = replica;');
try {
  for (const table of tables) {
    const rows = await readJsonl(path.join(dataDir, `${table}.jsonl`));
    if (rows === null) { dataReport.push({ table, status: 'NO_FILE' }); continue; }
    let inserted = 0;
    const rowErrors = [];
    for (const row of rows) {
      if (row.__parse_error) { rowErrors.push(`JSON parse error: ${row.__parse_error}`); continue; }
      try {
        const insert = (tx) =>
          tx.query(
            `INSERT INTO public."${table}" SELECT * FROM jsonb_populate_record(null::public."${table}", $1::jsonb)`,
            [JSON.stringify(row)],
          );
        if (table === 'cash_shifts') {
          await db.transaction(async (tx) => {
            await tx.query(`SELECT set_config('etoong.shift_close_rpc', 'on', TRUE);`);
            await insert(tx);
          });
        } else {
          await insert(db);
        }
        inserted += 1;
      } catch (error) {
        rowErrors.push(error.message.split('\n')[0]);
      }
    }
    const entry = { table, file_rows: rows.length, inserted };
    if (rowErrors.length > 0) entry.errors = [...new Set(rowErrors)].slice(0, 3);
    dataReport.push(entry);
  }
} finally {
  await db.exec('SET session_replication_role = origin;');
}

// 7. Trigger auth.users (setelah data).
await runPhase(PHASE.AUTH_TRIGGER, buckets[PHASE.AUTH_TRIGGER]);

// ── Verifikasi ──────────────────────────────────────────────────────────────
const one = async (sql) => Number((await db.query(sql)).rows[0].c);

// Parser CSV minimal untuk file katalog (bukan data; data memakai JSONL).
function parseCsv(text) {
  const rows = [];
  let field = '';
  let row = [];
  let inQuotes = false;
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i];
    if (inQuotes) {
      if (ch === '"') {
        if (text[i + 1] === '"') { field += '"'; i += 1; }
        else inQuotes = false;
      } else field += ch;
    } else if (ch === '"') inQuotes = true;
    else if (ch === ',') { row.push(field); field = ''; }
    else if (ch === '\n') { row.push(field); rows.push(row); row = []; field = ''; }
    else if (ch !== '\r') field += ch;
  }
  if (field !== '' || row.length) { row.push(field); rows.push(row); }
  return rows.filter((r) => r.length > 1 || (r.length === 1 && r[0] !== ''));
}

const totalTables = await one(`SELECT count(*)::int AS c FROM pg_tables WHERE schemaname='public'`);
const fnCount = await one(`
  SELECT count(*)::int AS c FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname='public'`);
const policyCount = await one(`SELECT count(*)::int AS c FROM pg_policies WHERE schemaname='public'`);
const rlsEnabled = await one(`
  SELECT count(*)::int AS c FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname='public' AND c.relkind='r' AND c.relrowsecurity`);
// Gunakan pg_trigger (satu baris per trigger). information_schema.triggers
// mengembang menjadi satu baris per event sehingga tidak sebanding.
const triggerCount = await one(`
  SELECT count(*)::int AS c FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname='public' AND NOT t.tgisinternal`);
const fkCount = await one(`
  SELECT count(*)::int AS c FROM pg_constraint WHERE contype='f' AND connamespace='public'::regnamespace`);

const restoredCounts = {};
for (const table of tables) {
  restoredCounts[table] = await one(`SELECT count(*)::int AS c FROM public."${table}"`);
}

// Ekspektasi objek diambil dari katalog backup (bukan angka hardcoded).
async function catalogRows(name) {
  const file = path.join(catalogDir, `${name}.csv`);
  if (!existsSync(file)) return null;
  const parsed = parseCsv(await readText(file));
  return Math.max(0, parsed.length - 1);
}
const expectedObjects = {
  functions: await catalogRows('functions'),
  policies: await catalogRows('policies'),
  triggers: await catalogRows('triggers'),
  tables: await catalogRows('tables'),
};

const rowCountMismatches = [];
for (const [table, expected] of Object.entries(expectedCounts)) {
  const actual = restoredCounts[table] ?? -1;
  if (actual !== expected) rowCountMismatches.push({ table, expected, actual });
}

// Integritas FK diperiksa eksplisit karena data dimuat dengan
// session_replication_role = replica (constraint trigger RI tidak aktif).
const fkViolations = [];
const fkDefs = (await db.query(`
  SELECT conrelid::regclass::text AS child, confrelid::regclass::text AS parent,
         conname,
         (SELECT string_agg(a.attname, ',' ORDER BY k.ord)
            FROM unnest(conkey) WITH ORDINALITY AS k(attnum, ord)
            JOIN pg_attribute a ON a.attrelid = conrelid AND a.attnum = k.attnum) AS child_cols,
         (SELECT string_agg(a.attname, ',' ORDER BY k.ord)
            FROM unnest(confkey) WITH ORDINALITY AS k(attnum, ord)
            JOIN pg_attribute a ON a.attrelid = confrelid AND a.attnum = k.attnum) AS parent_cols
  FROM pg_constraint WHERE contype='f' AND connamespace='public'::regnamespace
`)).rows;

for (const fk of fkDefs) {
  if (!fk.child_cols || !fk.parent_cols) continue;
  const childCols = fk.child_cols.split(',').map((c) => `"${c}"`).join(', ');
  const parentCols = fk.parent_cols.split(',').map((c) => `"${c}"`).join(', ');
  try {
    const r = await db.query(`
      SELECT count(*)::int AS c FROM ${fk.child} ch
      WHERE (${childCols}) IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM ${fk.parent} pa WHERE (${parentCols}) = (${childCols}))
    `);
    if (Number(r.rows[0].c) > 0) {
      fkViolations.push({ constraint: fk.conname, child: fk.child, orphan_rows: Number(r.rows[0].c) });
    }
  } catch (error) {
    fkViolations.push({ constraint: fk.conname, status: 'CHECK_FAILED', error: error.message.split('\n')[0] });
  }
}

const objectMismatches = [];
for (const [key, expected] of Object.entries(expectedObjects)) {
  if (expected === null) continue;
  const actual = { functions: fnCount, policies: policyCount, triggers: triggerCount, tables: totalTables }[key];
  if (actual !== expected) objectMismatches.push({ object: key, expected, actual });
}

// ── Fidelity: bandingkan hash data backup vs data hasil restore ──────────────
// Untuk setiap tabel, hitung md5 dari agregat JSON kanonik (diurutkan menurut
// seluruh kolom) baik pada file backup maupun pada database hasil restore.
// Hash yang sama membuktikan pemulihan lossless untuk jsonb/array/numeric/
// timestamptz, bukan hanya jumlah baris.
const fidelityMismatches = [];
for (const table of tables) {
  const rows = await readJsonl(path.join(dataDir, `${table}.jsonl`));
  if (rows === null) continue;
  if (rows.length === 0) {
    const c = restoredCounts[table] ?? 0;
    if (c !== 0) fidelityMismatches.push({ table, reason: 'backup kosong tetapi restore tidak' });
    continue;
  }
  // Hash sisi backup: JSON kanonik per baris, diurutkan leksikografis.
  const backupLines = rows
    .filter((r) => !r.__parse_error)
    .map((r) => JSON.stringify(r, Object.keys(r).sort()))
    .sort();
  const backupHash = createHash('md5').update(backupLines.join('\n')).digest('hex');

  // Hash sisi restore: jsonb_populate_record round-trip, lalu to_jsonb.
  const restoredRows = (
    await db.query(`SELECT to_jsonb(t) AS r FROM public."${table}" t`)
  ).rows.map((x) => x.r);
  const restoredLines = restoredRows
    .map((r) => JSON.stringify(r, Object.keys(r).sort()))
    .sort();
  const restoredHash = createHash('md5').update(restoredLines.join('\n')).digest('hex');

  if (backupHash !== restoredHash) {
    fidelityMismatches.push({
      table,
      backup_rows: backupLines.length,
      restored_rows: restoredLines.length,
      backup_hash: backupHash,
      restored_hash: restoredHash,
    });
  }
}

const dataProblems = dataReport.filter((d) => d.status || d.inserted !== d.file_rows);

const report = {
  backup_dir: backupDir,
  method: 'PGlite isolated restore rehearsal',
  ddl_executed: executed,
  ddl_failed: failures.length,
  ddl_failures: failures.slice(0, 15),
  extensions_skipped: extensionSkipped,
  objects: {
    tables: totalTables,
    functions: fnCount,
    policies: policyCount,
    triggers: triggerCount,
    foreign_keys: fkCount,
    tables_with_rls: rlsEnabled,
    expected_from_catalog: expectedObjects,
    mismatches: objectMismatches,
  },
  auth_users_shim_rows: authShim,
  data_problems: dataProblems,
  row_counts: restoredCounts,
  row_count_mismatches: rowCountMismatches,
  fk_violations: fkViolations,
  fidelity_mismatches: fidelityMismatches,
};

console.log(JSON.stringify(report, null, 2));

const hardFail =
  failures.length > 0 ||
  totalTables === 0 ||
  objectMismatches.length > 0 ||
  rowCountMismatches.length > 0 ||
  dataProblems.length > 0 ||
  fkViolations.length > 0 ||
  fidelityMismatches.length > 0;

console.log(hardFail ? 'RESTORE REHEARSAL: FAIL' : 'RESTORE REHEARSAL: PASS (PGlite terisolasi)');
process.exit(hardFail ? 1 : 0);
