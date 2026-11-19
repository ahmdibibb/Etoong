// Integritas migration untuk Supabase CLI dan fresh snapshot.
// Gagal bila ada versi duplikat, nama tidak valid, atau urutan dependency rusak.
import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile, readdir } from 'node:fs/promises';

const root = new URL('../', import.meta.url);
const migrationsUrl = new URL('migrations/', root);
const deferredUrl = new URL('deferred_migrations/', root);
const legacyUrl = new URL('archive/legacy_sql/', root);

const VALID_NAME = /^\d{14}_[a-z0-9_]+\.sql$/;

async function migrationFiles() {
  return (await readdir(migrationsUrl))
    .filter((f) => f.endsWith('.sql'))
    .sort();
}

async function deferredMigrationFiles() {
  return (await readdir(deferredUrl)).filter((f) => f.endsWith('.sql')).sort();
}

test('setiap migration memakai versi 14 digit dan nama valid', async () => {
  const files = await migrationFiles();
  const invalid = files.filter((f) => !VALID_NAME.test(f));
  assert.deepEqual(invalid, [], `Nama migration tidak valid: ${invalid.join(', ')}`);
});

test('versi migration unik (tidak ada collision untuk Supabase CLI)', async () => {
  const files = await migrationFiles();
  const versions = files.map((f) => f.slice(0, 14));
  const seen = new Set();
  const duplicates = new Set();
  for (const v of versions) {
    if (seen.has(v)) duplicates.add(v);
    seen.add(v);
  }
  assert.deepEqual([...duplicates], [], `Versi duplikat: ${[...duplicates].join(', ')}`);
});

test('legacy SQL tidak lagi berada di folder migrations', async () => {
  const files = await migrationFiles();
  const invalid = files.filter((f) => !VALID_NAME.test(f));
  assert.equal(invalid.length, 0, `File legacy terdeteksi: ${invalid.join(', ')}`);
});

test('urutan migration sesuai dependency yang terverifikasi', async () => {
  const files = await migrationFiles();
  const expected = [
    '20261102000000_phase1_business_onboarding.sql',
    '20261102000100_phase1_require_legacy_business_profile.sql',
    '20261103000000_phase2_01_rbac.sql',
    '20261103000100_phase2_01b_member_backfill.sql',
    '20261103000200_phase2_02_product_metadata.sql',
    '20261103000300_phase2_03_stock_ledger.sql',
    '20261103000400_phase2_04_purchasing.sql',
    '20261103000500_phase2_05_stock_opname.sql',
    '20261103000600_phase2_06_cash_shift.sql',
    '20261104000000_phase3_01_saved_orders.sql',
    '20261105000000_phase3_02_saved_order_checkout_hardening.sql',
    '20261106000000_phase0_security_readiness.sql',
    '20261106000100_phase1b_saved_order_sync.sql',
    '20261106000200_phase2_organization_multibranch.sql',
    '20261108000000_phase2_07_security_forward_fix.sql',
    '20261109000000_phase3_register_foundation.sql',
    '20261109000100_phase3_register_expand.sql',
    '20261111000000_phase4_product_categories.sql',
    '20261112000000_phase5_employees_attendance.sql',
    '20261112000100_phase3_register_enforce.sql',
    '20261113000000_phase2_08_financial_ledger.sql',
    '20261113000100_phase2_09_financial_reports.sql',
    '20261114000000_phase2_10_shift_correction_and_expense_source.sql',
    '20261115000000_phase2_11_data_hardening.sql',
    '20261116000000_phase2_12_pin_server_side.sql',
    '20261117000000_phase2_13_shift_close_report.sql',
    '20261118000000_phase2_14_role_enforcement.sql',
    '20261119000000_phase2_15_employee_accounts.sql',
    '20261120000000_phase2_16_registered_devices.sql',
  ];
  assert.deepEqual(files, expected);

  const index = (name) => files.indexOf(name);
  const assertAfter = (later, earlier) => {
    assert.ok(
      index(later) > index(earlier),
      `${later} harus berjalan setelah ${earlier}`,
    );
  };

  assertAfter(
    '20261105000000_phase3_02_saved_order_checkout_hardening.sql',
    '20261104000000_phase3_01_saved_orders.sql',
  );
  assertAfter(
    '20261106000100_phase1b_saved_order_sync.sql',
    '20261104000000_phase3_01_saved_orders.sql',
  );
  assertAfter(
    '20261103000400_phase2_04_purchasing.sql',
    '20261103000300_phase2_03_stock_ledger.sql',
  );
  assertAfter(
    '20261106000200_phase2_organization_multibranch.sql',
    '20261103000000_phase2_01_rbac.sql',
  );
  assertAfter(
    '20261108000000_phase2_07_security_forward_fix.sql',
    '20261106000200_phase2_organization_multibranch.sql',
  );
  assertAfter(
    '20261102000100_phase1_require_legacy_business_profile.sql',
    '20261102000000_phase1_business_onboarding.sql',
  );
  assertAfter(
    '20261115000000_phase2_11_data_hardening.sql',
    '20261114000000_phase2_10_shift_correction_and_expense_source.sql',
  );
  assertAfter(
    '20261118000000_phase2_14_role_enforcement.sql',
    '20261117000000_phase2_13_shift_close_report.sql',
  );
});

test('enforce berjalan setelah dependency register dan sebelum migration ledger', async () => {
  const active = await migrationFiles();
  const deferred = await deferredMigrationFiles();
  assert.deepEqual(deferred, [], 'tidak boleh ada migration deferred yang tertinggal');
  assert.ok(
    active.includes('20261112000100_phase3_register_enforce.sql'),
    'Enforce harus berada di migrations/ sebagai migration tercatat',
  );
  assert.ok(
    active.indexOf('20261112000100_phase3_register_enforce.sql') >
      active.indexOf('20261112000000_phase5_employees_attendance.sql'),
    'Enforce harus berjalan setelah Phase 5',
  );
  for (const ledger of [
    '20261113000000_phase2_08_financial_ledger.sql',
    '20261113000100_phase2_09_financial_reports.sql',
  ]) {
    assert.ok(
      active.indexOf(ledger) >
        active.indexOf('20261112000100_phase3_register_enforce.sql'),
      `${ledger} harus berjalan setelah Enforce agar ledger membaca state final`,
    );
  }
});

test('setiap migration tidak kosong dan tidak memakai placeholder', async () => {
  for (const file of await migrationFiles()) {
    const sql = await readFile(new URL(file, migrationsUrl), 'utf8');
    assert.ok(sql.trim().length > 0, `${file} kosong`);
    assert.ok(!/TODO_MIGRATION|__PLACEHOLDER__/.test(sql), `${file} masih placeholder`);
  }
});

test('legacy SQL terarsip lengkap dan bukan migration', async () => {
  const legacy = (await readdir(legacyUrl)).filter((f) => f.endsWith('.sql')).sort();
  assert.equal(legacy.length, 14, `Jumlah legacy SQL: ${legacy.length}`);
  const forbidden = legacy.filter((f) => VALID_NAME.test(f));
  assert.deepEqual(forbidden, [], `Legacy berformat migration: ${forbidden.join(', ')}`);
});

test('build fresh mereferensikan seluruh migration dan legacy yang ada', async () => {
  const generator = await readFile(new URL('tests/build_fresh_setup.mjs', root), 'utf8');
  for (const file of await migrationFiles()) {
    const explicit = generator.includes(`migrations/${file}`);
    const discovered =
      generator.includes('readdir(migDir)') &&
      (/^\d{14}_phase2_\d/.test(file) ||
        /^\d{14}_phase3_/.test(file) ||
        /^\d{14}_phase4_/.test(file) ||
        /^\d{14}_phase5_/.test(file) ||
        /^\d{14}_phase0_/.test(file) ||
        /^\d{14}_phase1b_/.test(file) ||
        /^\d{14}_phase2_organization_/.test(file));
    assert.ok(explicit || discovered, `Generator tidak memuat migration ${file}`);
  }
  const legacy = (await readdir(legacyUrl)).filter((f) => f.endsWith('.sql'));
  for (const file of legacy) {
    assert.ok(
      generator.includes(file) && generator.includes('archive/legacy_sql/'),
      `Generator tidak memuat legacy ${file}`,
    );
  }
  for (const file of await deferredMigrationFiles()) {
    assert.ok(
      generator.includes(`deferred_migrations/${file}`),
      `Generator tidak memverifikasi deferred migration ${file}`,
    );
  }
});
