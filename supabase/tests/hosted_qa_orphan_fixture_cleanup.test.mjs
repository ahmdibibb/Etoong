import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  cleanupFixtures, cliQuery, formatFailure, validateScopeCatalog,
} from './hosted_qa_orphan_fixture_cleanup.mjs';

const fixtures = ['password', 'baru', 'lama', 'owner'].map((slot, index) => ({
  id: `a000000${index}-0000-4000-8000-000000000000`,
  slot,
  devices: [],
  employees: [],
}));

function inventory(fixture) {
  const runId = fixture.slot === 'owner' ? 'qa_h3_test_12345678' : 'qa_h2_test_12345678';
  return {
    runId,
    marker: runId,
    ownerInWindow: true,
    storeNameMatches: true,
    store: [fixture.id, fixture.id, fixture.id],
    organizationCreator: fixture.id,
    storeMatches: 1,
    organizationMatches: 1,
    outside: false,
    devices: [],
    employees: [],
    transactions: 0,
    cashShifts: 0,
    ledger: 0,
  };
}

for (const [label, change, error] of [
  ['marker salah', { marker: 'wrong' }, /penanda/i],
  ['ID toko beda', { store: ['wrong', fixtures[3].id, fixtures[3].id] }, /toko/i],
  ['ada transaksi', { transactions: 1 }, /append-only/i],
  ['anggota lintas fixture', { outside: true }, /luar fixture/i],
]) {
  test(`${label} pada fixture terakhir menolak seluruh batch sebelum DELETE`, async () => {
    const writes = [];
    await assert.rejects(
      cleanupFixtures({
        fixtures,
        apply: true,
        approval: '1',
        readFixture: async (fixture) =>
          ({ ...inventory(fixture), ...(fixture.slot === 'owner' ? change : {}) }),
        deletePublic: async () => writes.push('DELETE public'),
        deleteAuth: async () => writes.push('DELETE Auth'),
      }),
      error,
    );
    assert.deepEqual(writes, []);
  });
}

test('dry-run default memeriksa semua fixture tanpa DELETE', async () => {
  const reads = [];
  const results = await cleanupFixtures({
    fixtures,
    readFixture: async (fixture) => {
      reads.push(fixture.slot);
      return inventory(fixture);
    },
    deletePublic: async () => assert.fail('DELETE public pada dry-run'),
    deleteAuth: async () => assert.fail('DELETE Auth pada dry-run'),
  });
  assert.equal(results.length, 4);
  assert.deepEqual(reads, ['password', 'baru', 'lama', 'owner']);
});

test('apply tanpa persetujuan berhenti sebelum koneksi', async () => {
  await assert.rejects(cleanupFixtures({
    fixtures,
    apply: true,
    readFixture: async () => assert.fail('membaca hosted sebelum persetujuan'),
  }), /APPROVE_SMOKE_TULIS/);
});

for (const [label, payload] of [
  ['array tingkat atas', [{ n: 1 }]],
  ['objek rows', { rows: [{ n: 1 }] }],
]) {
  test(`cliQuery menerima ${label}`, () => {
    const rows = cliQuery('SELECT 1 AS n', {
      runCli: () => JSON.stringify(payload),
    });
    assert.deepEqual(rows, [{ n: 1 }]);
  });
}

test('cliQuery menolak format yang tidak dikenal', () => {
  assert.throws(
    () => cliQuery('SELECT 1 AS n', { runCli: () => '{"rows":{}}' }),
    { name: 'GuardFailure', message: 'Bentuk output CLI tidak dikenal.' },
  );
});

for (const row of [
  { name: 'stores', columns: '{organization_id}' },
  { name: 'stores', columns: ['owner_id'] },
  { name: 'stores;drop', columns: ['store_id'] },
]) {
  test(`validasi katalog menolak ${JSON.stringify(row)}`, () => {
    assert.throws(
      () => validateScopeCatalog([row]),
      { name: 'GuardFailure' },
    );
  });
}

test('diagnostik error tak terduga hanya memberi nama, kode, pesan aman, dan satu frame', () => {
  const id = 'a0000000-0000-4000-8000-000000000000';
  const email = 'fixture@example.invalid';
  const key = 'test-key-value';
  const error = Object.assign(new TypeError(`Invalid response: ${id} ${email} ${key}\nSQL SELECT 1`), {
    code: 'ERR_INVALID_ARG_TYPE',
  });
  const diagnostic = formatFailure(error);
  assert.equal(diagnostic.exitCode, 2);
  assert.match(diagnostic.line, /^TypeError \[ERR_INVALID_ARG_TYPE\]: /);
  assert.match(diagnostic.line, /\(hosted_qa_orphan_fixture_cleanup\.test\.mjs:\d+\)$/);
  assert.doesNotMatch(diagnostic.line, /\r|\n|SELECT/);
  for (const sensitive of [id, email, key]) assert.ok(!diagnostic.line.includes(sensitive));
});

test('setelah DELETE Auth gagal, tidak mengulang atau meneruskan DELETE', async () => {
  const calls = [];
  await assert.rejects(cleanupFixtures({
    fixtures,
    apply: true,
    approval: '1',
    readFixture: async (fixture) => inventory(fixture),
    deletePublic: async () => calls.push('public'),
    deleteAuth: async (id) => {
      calls.push(id);
      if (id === fixtures[1].id) throw new Error('Auth gagal');
    },
    readRemainingAuth: async () => fixtures.slice(1).map((fixture) => fixture.id),
  }), {
    name: 'GuardFailure',
    message: /publik sudah terhapus, Auth sebagian tersisa.*a0000001, a0000002, a0000003/,
  });
  assert.deepEqual(calls, ['public', fixtures[0].id, fixtures[1].id]);
});
