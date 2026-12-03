import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { requiredAfterStoreTables, storeChildDeleteOrder } from './hosted_h1_cleanup_order.mjs';

const project = 'yxqfxlcduvbfbfyrpvbg';
const repo = fileURLToPath(new URL('../../', import.meta.url));
const protectedStore = 'ce49e89b-6f51-4204-a639-8c70e2b1f08e';
const slots = ['baru', 'lama', 'owner', 'password'];
const ownerWindow = [ '2026-11-27 13:54:57+00', '2026-11-27 13:55:07+00' ];
const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const bucketKinds = "('admin', 'device', 'device_fail', 'store')";
const expectedCounts = {
  password: { organization_members: 1, profiles: 1, registered_devices: 3, registers: 1, store_activity_log: 5, store_members: 1, stores: 1 },
  baru: { organization_members: 1, profiles: 1, registered_devices: 1, registers: 1, store_activity_log: 2, store_members: 1, stores: 1 },
  lama: { organization_members: 1, profiles: 1, registers: 1, store_activity_log: 1, store_members: 1, stores: 1 },
  owner: { employee_branch_assignments: 3, employees: 3, organization_members: 1, pin_proofs: 4, profiles: 4, registered_devices: 1, registers: 1, store_activity_log: 7, store_members: 4, stores: 1 },
};
const scopeCatalog = `
  SELECT c.table_name AS name, jsonb_agg(c.column_name ORDER BY c.column_name) AS columns
  FROM information_schema.columns c
  JOIN information_schema.tables t USING (table_catalog, table_schema, table_name)
  WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE'
    AND left(c.table_name, 8) <> 'private_' AND c.column_name IN ('store_id', 'organization_id')
  GROUP BY c.table_name ORDER BY c.table_name`;

class GuardFailure extends Error {
  name = 'GuardFailure';
}

export function formatFailure(error) {
  const names = ['GuardFailure', 'Error', 'TypeError', 'SyntaxError', 'ReferenceError', 'RangeError', 'AbortError'];
  const name = names.includes(error?.name) ? error.name : 'Error';
  const code = String(error?.code ?? '');
  const safeCode = /^(?:ERR_[A-Z_]{1,40}|E[A-Z]{2,18}|[0-9A-Z]{5}|[0-9]{1,3})$/.test(code);
  const rawMessage = String(error?.message ?? '');
  const safeTypeError = name === 'TypeError' &&
    /^(?:[a-zA-Z][a-zA-Z.]{0,30} is not a function|Cannot read properties of (?:null|undefined)(?: \(reading '[a-zA-Z][a-zA-Z_]{0,29}'\))?)$/.test(rawMessage);
  const message = error instanceof GuardFailure || safeTypeError
    ? rawMessage.replace(/[\r\n]+/g, ' ').slice(0, 200)
    : 'Pesan internal disamarkan.';
  const frame = /(?:^|[/\\( ])([a-z_][\w.-]*\.(?:mjs|cjs|js)):(\d+):\d+\)?$/im.exec(String(error?.stack ?? ''));
  return {
    exitCode: error instanceof GuardFailure ? 1 : 2,
    line: `${name}${safeCode ? ` [${code}]` : ''}: ${message}${frame ? ` (${frame[1]}:${frame[2]})` : ''}`,
  };
}

function requireThat(condition, message) {
  if (!condition) throw new GuardFailure(message);
}

function validateAllowlist(fixtures) {
  requireThat(Array.isArray(fixtures) && fixtures.length === 4 &&
    fixtures.map((item) => item?.slot).sort().join(',') === slots.join(','),
  'Allowlist wajib memuat tepat empat slot H2/H3.');
  const allIds = [];
  for (const fixture of fixtures) {
    requireThat(Array.isArray(fixture.devices) && Array.isArray(fixture.employees),
      'Allowlist perangkat atau karyawan tidak lengkap.');
    for (const employee of fixture.employees) {
      requireThat(typeof employee?.name === 'string' &&
        /^(Manajer|Kasir|Gudang) QA H[23]$/.test(employee.name), 'Nama karyawan fixture tidak valid.');
      allIds.push(employee.id, employee.userId);
    }
    allIds.push(fixture.id, ...fixture.devices);
  }
  requireThat(allIds.every((id) => typeof id === 'string' && uuid.test(id) && id !== protectedStore) &&
    allIds.length === new Set(allIds).size, 'Allowlist berisi ID salah, duplikat, atau toko permanen.');
}

function verifyFixture(fixture, row) {
  const prefix = fixture.slot === 'owner' ? 'qa_h3_' : 'qa_h2_';
  requireThat(row?.ownerInWindow === true && row.runId?.startsWith(prefix) && row.marker === row.runId,
    `Penanda atau waktu akun Auth tidak cocok (${fixture.slot}).`);
  requireThat(row.store?.length === 3 && row.store.every((id) => id === fixture.id) &&
    row.organizationCreator === fixture.id && row.storeNameMatches &&
    row.storeMatches === 1 && row.organizationMatches === 1,
  `ID, nama, atau kepemilikan toko/usaha tidak cocok (${fixture.slot}).`);
  requireThat(row.transactions === 0 && row.cashShifts === 0 && row.ledger === 0,
    `Ada data append-only pada fixture (${fixture.slot}).`);
  requireThat(row.outside === false &&
    JSON.stringify(row.devices?.slice().sort()) === JSON.stringify([...fixture.devices].sort()) &&
    JSON.stringify(row.employees?.slice().sort()) === JSON.stringify(fixture.employees.map((e) => e.id).sort()),
  `Anggota, penugasan, perangkat, atau sesi di luar fixture (${fixture.slot}).`);
}

export async function cleanupFixtures({
  fixtures, apply = false, approval, readFixture, deletePublic, deleteAuth, readRemainingAuth,
}) {
  requireThat(!apply || approval === '1', 'Mode --apply memerlukan APPROVE_SMOKE_TULIS=1.');
  validateAllowlist(fixtures);
  const verified = [];
  for (const fixture of fixtures) {
    const row = await readFixture(fixture);
    verifyFixture(fixture, row);
    verified.push(row);
  }
  if (apply) {
    await deletePublic(verified);
    const pending = [
      ...fixtures.flatMap((fixture) => fixture.employees.map((employee) => employee.userId)),
      ...fixtures.map((fixture) => fixture.id),
    ];
    while (pending.length) {
      try {
        await deleteAuth(pending[0]);
      } catch (error) {
        let remaining = pending;
        let qualifier = 'belum terverifikasi';
        try {
          remaining = await readRemainingAuth(pending);
          qualifier = 'terverifikasi';
        } catch {
          // No further DELETE after an ambiguous Admin API failure.
        }
        const shortIds = remaining.map((id) => id.slice(0, 8)).join(', ') || 'nihil';
        const reason = error instanceof GuardFailure ? ` ${error.message}` : '';
        throw new GuardFailure(`publik sudah terhapus, Auth sebagian tersisa (${qualifier}): ${shortIds}.${reason}`);
      }
      pending.shift();
    }
  }
  return verified;
}

const literal = (value) => `'${value.replaceAll("'", "''")}'`;
const identifier = (value) => `"${value.replaceAll('"', '""')}"`;
const ids = (values) => `ARRAY[${values.map(literal).join(',')}]::uuid[]`;
const usersFor = (fixture) => ids([fixture.id, ...fixture.employees.map((e) => e.userId)]);
const within = (field, [start, end]) => `${field} >= ${literal(start)}::timestamptz AND ${field} < ${literal(end)}::timestamptz`;

function runSupabase(args) {
  return execFileSync('supabase', args, {
    cwd: repo, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 60_000,
  });
}

export function cliQuery(sql, { write = false, runCli = runSupabase, onShape } = {}) {
  const preferred = join(process.env.LOCALAPPDATA ?? tmpdir(), 'Temp', 'opencode');
  const scratch = mkdtempSync(join(existsSync(preferred) ? preferred : tmpdir(), 'u3-qa-'));
  const file = join(scratch, 'query.sql');
  try {
    writeFileSync(file, sql, { mode: 0o600 });
    let output;
    try {
      output = runCli([
        'db', 'query', `--remote=${project}`, write ? '--yes' : '--read-only',
        '--output-format', 'json', '--file', file,
      ]);
    } catch (error) {
      const stderr = String(error.stderr ?? '');
      const guard = stderr.match(/U3-0: (snapshot_changed|public_residue|outside_reference|baseline_changed)/)?.[1];
      const failure = new GuardFailure(`Kueri ${write ? 'transaksi cleanup' : 'baca-saja'} gagal${guard ? ` (${guard})` : ''}.`);
      failure.code = stderr.match(/SQLSTATE\s+([0-9A-Z]{5})\b/)?.[1] ?? error.code ?? error.status;
      throw failure;
    }
    if (write) return;
    let payload;
    try {
      payload = JSON.parse(output);
    } catch {
      throw new GuardFailure('Output CLI bukan JSON valid.');
    }
    const rows = Array.isArray(payload) ? payload : payload?.rows;
    requireThat(Array.isArray(rows), 'Bentuk output CLI tidak dikenal.');
    onShape?.(Array.isArray(payload) ? 'array' : `objek dengan kunci: ${Object.keys(payload).join(', ')}`);
    return rows;
  } finally {
    rmSync(file, { force: true });
    rmdirSync(scratch);
  }
}

export function validateScopeCatalog(catalog) {
  requireThat(catalog.length > 0 && catalog.every((row) =>
    typeof row?.name === 'string' && /^[a-z][a-z0-9_]*$/.test(row.name) &&
    Array.isArray(row.columns) && row.columns.length > 0 &&
    row.columns.every((column) => column === 'store_id' || column === 'organization_id') &&
    new Set(row.columns).size === row.columns.length) &&
    new Set(catalog.map((row) => row.name)).size === catalog.length,
  'Nama tabel atau tipe kolom katalog tidak valid.');
}

function scopedCounts(catalog, fixtureId) {
  return `jsonb_build_object(${catalog.map(({ name, columns }) =>
    `${literal(name)}, (SELECT count(*) FROM public.${identifier(name)} WHERE ${
      columns.map((column) => `${identifier(column)} = ${literal(fixtureId)}::uuid`).join(' OR ')
    })`).join(', ')})`;
}

function snapshotSql(fixture, catalog) {
  const id = `${literal(fixture.id)}::uuid`;
  const users = usersFor(fixture);
  const employeeIds = ids(fixture.employees.map((e) => e.id));
  const deviceIds = ids(fixture.devices);
  const suffix = `_${fixture.slot}@example.com`;
  const runPattern = fixture.slot === 'owner' ? '^qa_h3_[a-z0-9]+_[0-9a-f]{8}$' : '^qa_h2_[a-z0-9]+_[0-9a-f]{8}$';
  const markerKey = fixture.slot === 'owner' ? 'qa_h3_run' : 'qa_h2_run';
  const runId = `left(u.email, length(u.email) - ${suffix.length})`;
  const verifiedEmployees = fixture.employees.length === 0 ? `'[]'::jsonb` : `(
    SELECT coalesce(jsonb_agg(e.id ORDER BY e.id), '[]')
    FROM (VALUES ${fixture.employees.map((e) =>
      `(${literal(e.id)}::uuid, ${literal(e.userId)}::uuid, ${literal(e.name)})`).join(', ')}) AS x(id, user_id, name)
    JOIN public.employees e ON e.id = x.id AND e.user_id = x.user_id
    JOIN auth.users a ON a.id = x.user_id
    WHERE e.store_id = ${id} AND e.organization_id = ${id} AND e.name = x.name
      AND ${within('a.created_at', ['2026-11-27 13:54:57+00', '2026-11-27 13:56:00+00'])}
      AND a.email = 'emp-' || x.id || '@etoong.internal'
      AND coalesce(a.raw_user_meta_data->>'etoong_internal', a.raw_app_meta_data->>'etoong_internal') = 'true'
      AND a.raw_user_meta_data->>'full_name' = x.name
  )`;
  return `SELECT jsonb_build_object(
    'runId', CASE WHEN right(u.email, ${suffix.length}) = ${literal(suffix)}
      AND ${runId} ~ ${literal(runPattern)} THEN ${runId} END,
    'marker', CASE WHEN u.raw_user_meta_data->>${literal(markerKey)} = ${runId} THEN ${runId} END,
    'ownerInWindow', ${within('u.created_at', ownerWindow)},
    'storeNameMatches', s.name = split_part(u.email, '@', 1) AND s.name <> 'QA Laci Bersama',
    'store', jsonb_build_array(s.id, s.owner_id, s.organization_id),
    'organizationCreator', o.created_by,
    'storeMatches', (SELECT count(*) FROM public.stores WHERE id = ${id} OR owner_id = ANY(${users}) OR organization_id = ${id}),
    'organizationMatches', (SELECT count(*) FROM public.organizations WHERE id = ${id} OR created_by = ANY(${users})),
    'outside', (
      EXISTS (SELECT 1 FROM public.store_members
        WHERE (store_id = ${id} AND user_id <> ALL(${users})) OR (user_id = ANY(${users}) AND store_id <> ${id}))
      OR EXISTS (SELECT 1 FROM public.organization_members
        WHERE (organization_id = ${id} AND user_id <> ALL(${users})) OR (user_id = ANY(${users}) AND organization_id <> ${id}))
      OR EXISTS (SELECT 1 FROM public.profiles
        WHERE (store_id = ${id} AND id <> ALL(${users})) OR (id = ANY(${users}) AND store_id <> ${id}))
      OR EXISTS (SELECT 1 FROM public.employees
        WHERE ((organization_id = ${id} OR store_id = ${id}) AND id <> ALL(${employeeIds}))
          OR (user_id = ANY(${users}) AND (store_id IS DISTINCT FROM ${id} OR organization_id IS DISTINCT FROM ${id})))
      OR EXISTS (SELECT 1 FROM public.employee_branch_assignments
        WHERE ((store_id = ${id} OR organization_id = ${id}) AND employee_id <> ALL(${employeeIds}))
          OR (employee_id = ANY(${employeeIds}) AND (store_id <> ${id} OR organization_id <> ${id})))
      OR EXISTS (SELECT 1 FROM public.registered_devices
        WHERE (store_id = ${id} AND (created_by IS DISTINCT FROM ${id} OR id <> ALL(${deviceIds})))
          OR ((created_by = ANY(${users}) OR revoked_by = ANY(${users})) AND store_id <> ${id}))
      OR EXISTS (SELECT 1 FROM public.registered_device_sessions
        WHERE (device_id = ANY(${deviceIds}) AND user_id <> ALL(${users}))
          OR (user_id = ANY(${users}) AND device_id <> ALL(${deviceIds})))
      OR EXISTS (SELECT 1 FROM public.pin_proofs WHERE store_id = ${id} AND user_id <> ALL(${users}))
      OR EXISTS (SELECT 1 FROM public.store_activity_log WHERE store_id = ${id} AND actor_id <> ALL(${users}))
    ),
    'devices', (SELECT coalesce(jsonb_agg(id ORDER BY id), '[]') FROM public.registered_devices WHERE store_id = ${id}),
    'employees', ${verifiedEmployees},
    'transactions', (SELECT count(*) FROM public.transactions WHERE store_id = ${id}),
    'cashShifts', (SELECT count(*) FROM public.cash_shifts WHERE store_id = ${id}),
    'ledger', (SELECT count(*) FROM public.financial_ledger_entries WHERE store_id = ${id} OR organization_id = ${id}),
    'counts', ${scopedCounts(catalog, fixture.id)}
  )
  FROM auth.users u LEFT JOIN public.stores s ON s.id = u.id
  LEFT JOIN public.organizations o ON o.id = u.id WHERE u.id = ${id}`;
}

const baselineSql = `SELECT jsonb_build_object(
  'stores', (SELECT count(*) FROM public.stores),
  'auth', (SELECT count(*) FROM auth.users),
  'migrations', (SELECT count(*) FROM supabase_migrations.schema_migrations),
  'tables', (SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  'functions', (SELECT count(DISTINCT p.proname) FROM pg_proc p JOIN pg_namespace n ON p.pronamespace = n.oid WHERE n.nspname = 'public'),
  'protected', (SELECT jsonb_build_object(
    'active', s.is_active, 'state', s.onboarding_state,
    'profiles', (SELECT count(*) FROM public.profiles WHERE store_id = s.id),
    'employees', (SELECT count(*) FROM public.employees WHERE store_id = s.id),
    'devices', (SELECT count(*) FROM public.registered_devices WHERE store_id = s.id)
  ) FROM public.stores s WHERE s.id = '${protectedStore}' AND s.name = 'QA Laci Bersama')
)`;

const bucketKeys = (fixture) => [fixture.id, ...fixture.devices, ...fixture.employees.map((e) => e.userId)];
const bucketScope = (fixture) => `key IN (${bucketKeys(fixture).map(literal).join(',')}) AND kind IN ${bucketKinds}`;
const hasScopeResidue = (fixture, catalog) => `
  EXISTS (SELECT 1 FROM jsonb_each(${scopedCounts(catalog, fixture.id)}) WHERE value <> '0')
  OR EXISTS (SELECT 1 FROM public.stores WHERE id = ${literal(fixture.id)})
  OR EXISTS (SELECT 1 FROM public.organizations WHERE id = ${literal(fixture.id)})
  OR EXISTS (SELECT 1 FROM public.registered_device_sessions WHERE device_id = ANY(${ids(fixture.devices)}))
  OR EXISTS (SELECT 1 FROM public.security_rate_limits WHERE ${bucketScope(fixture)})`;

function publicDeletion(fixtures, snapshots, catalog, baseline) {
  function deletion(fixture) {
    const id = literal(fixture.id);
    return `
      DELETE FROM public.security_rate_limits WHERE ${bucketScope(fixture)};
      ${storeChildDeleteOrder.map((table) => `DELETE FROM public.${table} WHERE store_id = ${id};`).join('\n')}
      DELETE FROM public.pin_proofs WHERE store_id = ${id} AND user_id = ANY(${usersFor(fixture)});
      DELETE FROM public.stores WHERE id = ${id} AND owner_id = ${id} AND organization_id = ${id};
      DELETE FROM public.organizations WHERE id = ${id} AND created_by = ${id};`;
  }
  const owners = ids(fixtures.map((f) => f.id));
  const allUsers = ids(fixtures.flatMap((f) => [f.id, ...f.employees.map((e) => e.userId)]));
  return `DO $cleanup$
  DECLARE ref record;
          residue boolean;
  BEGIN
    PERFORM id FROM auth.users WHERE id = ANY(${allUsers}) ORDER BY id FOR UPDATE NOWAIT;
    PERFORM id FROM public.organizations WHERE id = ANY(${owners}) ORDER BY id FOR UPDATE NOWAIT;
    PERFORM id FROM public.stores WHERE id = ANY(${owners}) ORDER BY id FOR UPDATE NOWAIT;
    IF (${baselineSql}) IS DISTINCT FROM ${literal(JSON.stringify(baseline))}::jsonb
      THEN RAISE EXCEPTION 'U3-0: baseline_changed'; END IF;
    ${fixtures.map((fixture, index) => `
      IF (${snapshotSql(fixture, catalog)}) IS DISTINCT FROM ${literal(JSON.stringify(snapshots[index]))}::jsonb
        THEN RAISE EXCEPTION 'U3-0: snapshot_changed'; END IF;`).join('\n')}
    ${fixtures.map(deletion).join('\n')}
    ${fixtures.map((fixture) => `
      IF ${hasScopeResidue(fixture, catalog)} THEN RAISE EXCEPTION 'U3-0: public_residue'; END IF;`).join('\n')}
    -- Abort the transaction if Admin delete would affect another public row through a foreign key.
    FOR ref IN
      SELECT ns.nspname AS schema, t.relname AS tab, a.attname AS col
      FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid
      JOIN pg_namespace ns ON ns.oid = t.relnamespace
      JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = ANY(c.conkey)
      WHERE c.contype = 'f' AND c.confrelid IN ('auth.users'::regclass, 'public.profiles'::regclass)
        AND ns.nspname = 'public' AND t.relname NOT IN ('profiles', 'user_pins')
    LOOP
      EXECUTE format('SELECT EXISTS (SELECT 1 FROM %I.%I WHERE %I = ANY($1))', ref.schema, ref.tab, ref.col)
        INTO residue USING ${allUsers};
      IF residue THEN RAISE EXCEPTION 'U3-0: outside_reference'; END IF;
    END LOOP;
  END $cleanup$;`;
}

function checkBaseline(row) {
  requireThat(row?.migrations === 46 && row.tables === 43 && row.functions === 228 &&
    row.protected?.active === true && row.protected.state === 'ready' &&
    row.protected.profiles === 5 && row.protected.employees === 4 && row.protected.devices === 1,
  'Baseline skema atau QA Laci Bersama tidak cocok.');
}

function serviceRoleKey() {
  let payload;
  try {
    // CLI 3.0.0 accepts --remote=<ref> as the project selector.
    payload = JSON.parse(runSupabase([
      'projects', 'api-keys', `--remote=${project}`, '--reveal',
      '--output-format', 'json', '--output', 'json',
    ]));
  } catch {
    throw new GuardFailure('Tidak dapat membaca kunci service role dari Supabase CLI.');
  }
  const keys = Array.isArray(payload) ? payload : payload?.keys;
  const key = keys?.find((entry) => entry.name === 'service_role')?.api_key;
  requireThat(typeof key === 'string' && /^eyJ[\w-]+\.[\w-]+\.[\w-]+$/.test(key),
    'Kunci service role tidak tersedia.');
  return key;
}

async function main(args) {
  const apply = args.includes('--apply');
  const files = args.filter((arg) => arg !== '--apply');
  requireThat(files.length === 1 && args.length === (apply ? 2 : 1) && !files[0].startsWith('-'),
    'Pemakaian: node hosted_qa_orphan_fixture_cleanup.mjs <allowlist.json> [--apply]');
  const approval = process.env.APPROVE_SMOKE_TULIS;
  requireThat(!apply || approval === '1', 'Mode --apply memerlukan APPROVE_SMOKE_TULIS=1.');
  const fixtures = JSON.parse(readFileSync(files[0], 'utf8'));
  validateAllowlist(fixtures);

  const catalog = cliQuery(scopeCatalog);
  validateScopeCatalog(catalog);
  requireThat(catalog.length === 29 && requiredAfterStoreTables.every((table) => catalog.some(({ name }) => name === table)),
    'Katalog tabel cleanup tidak lengkap.');
  const [before] = cliQuery(`${baselineSql} AS baseline`);
  checkBaseline(before?.baseline);
  requireThat(before.baseline.stores === 31 && before.baseline.auth === 50,
    'Jumlah toko atau akun Auth berbeda dari inventaris awal.');
  let key;
  async function admin(id, method) {
    let response;
    try {
      response = await fetch(`https://${project}.supabase.co/auth/v1/admin/users/${id}`, {
        method, headers: { apikey: key, Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(30_000),
      });
    } catch {
      throw new GuardFailure(`Admin API ${method} gagal terhubung.`);
    }
    await response.body?.cancel();
    requireThat(response.ok, `Admin API ${method} gagal: HTTP ${response.status}.`);
  }

  const checked = await cleanupFixtures({
    fixtures, apply, approval,
    readFixture: async (fixture) => {
      const row = cliQuery(`${snapshotSql(fixture, catalog)};`)[0]?.jsonb_build_object;
      const expected = expectedCounts[fixture.slot];
      requireThat(row?.counts && Object.keys(expected).every((table) => Object.hasOwn(row.counts, table)) &&
        catalog.every(({ name }) => row.counts[name] === (expected[name] ?? 0)),
      `Jumlah baris tidak sama dengan inventaris awal (${fixture.slot}).`);
      return row;
    },
    deletePublic: async (snapshots) => {
      key = serviceRoleKey();
      for (const fixture of fixtures) {
        await admin(fixture.id, 'GET');
        for (const employee of fixture.employees) await admin(employee.userId, 'GET');
      }
      cliQuery(publicDeletion(fixtures, snapshots, catalog, before.baseline), { write: true });
    },
    deleteAuth: (id) => admin(id, 'DELETE'),
    readRemainingAuth: async (pending) => cliQuery(`SELECT id FROM auth.users WHERE id = ANY(${ids(pending)});`)
      .map(({ id }) => id).filter((id) => pending.includes(id)),
  });
  const employees = fixtures.reduce((count, fixture) => count + fixture.employees.length, 0);
  if (!apply) {
    console.log(JSON.stringify({
      mode: 'dry-run', baseline: before.baseline, fixtures: fixtures.map((fixture, index) => ({
        slot: fixture.slot, id: `${fixture.id.slice(0, 8)}…`,
        employees: fixture.employees.length, devices: fixture.devices.length, counts: checked[index].counts,
      })),
    }));
    return;
  }

  for (const fixture of fixtures) {
    const [row] = cliQuery(`SELECT (${hasScopeResidue(fixture, catalog)}) AS residue,
      (SELECT count(*) FROM auth.users WHERE id = ANY(${usersFor(fixture)})) AS remaining_auth;`);
    requireThat(row?.residue === false && row.remaining_auth === 0, `Residu fixture ${fixture.slot}.`);
  }
  const [after] = cliQuery(`${baselineSql} AS baseline`);
  checkBaseline(after?.baseline);
  requireThat(before.baseline.stores - after.baseline.stores === 4 &&
    before.baseline.auth - after.baseline.auth === 4 + employees, 'Selisih toko atau Auth saat rekonsiliasi tidak cocok.');
  console.log(JSON.stringify({ mode: 'apply', before: before.baseline, after: after.baseline, fixtures: 4, employees, residue: 0 }));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    await main(process.argv.slice(2));
  } catch (error) {
    const failure = formatFailure(error);
    console.error(failure.line);
    process.exitCode = failure.exitCode;
  }
}
