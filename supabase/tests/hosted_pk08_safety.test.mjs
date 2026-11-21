import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('hosted_pk08_smoke_test.mjs', import.meta.url));
const uid = '10000000-0000-0000-0000-000000000001';
const runId = 'qa_pk08_test_12345678';
const email = `${runId}_dasar_owner@example.com`;

function run(args, respond, extra = {}, allowWrites = false) {
  const setup = `const respond = (${respond});
    const state = {};
    globalThis.fetch = async (url, options) => {
      if (options.method !== 'GET' && !${allowWrites}) throw Error('UNEXPECTED_MUTATION');
      return Response.json(respond(new URL(url), options.method, state));
    };`;
  return spawnSync(process.execPath, ['--import', `data:text/javascript,${encodeURIComponent(setup)}`, script, ...args], {
    encoding: 'utf8',
    env: { ...process.env, APPROVE_SMOKE_TULIS: '1', PK08_ANON_KEY: 'mock', PK08_SERVICE_ROLE_KEY: 'mock', ...extra },
  });
}

test('mode penjualan harus terikat ke satu path manifest', () => {
  const result = run(['run-with-sale'], () => { throw Error('UNEXPECTED_READ'); }, {
    PK08_APPROVE_ONE_SALE: '1',
  });
  assert.equal(result.status, 2, result.stderr);
  assert.doesNotMatch(result.stderr, /UNEXPECTED_READ|UNEXPECTED_MUTATION/);
});

test('manifest penjualan yang sudah ada tidak boleh memulai percobaan kedua', (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'pk08-sale-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, 'approved.json');
  writeFileSync(file, '{}');
  const result = run(['run-with-sale', file], () => { throw Error('UNEXPECTED_READ'); }, {
    PK08_APPROVE_ONE_SALE: file,
  });
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Manifest baru tidak boleh menimpa run lama/);
  assert.doesNotMatch(result.stderr, /UNEXPECTED_READ|UNEXPECTED_MUTATION/);
});

test('cleanup berhenti sebelum mutasi jika menemukan produk di luar manifest', (t) => {
  const dir = mkdtempSync(join(tmpdir(), 'pk08-safety-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, `${runId}.json`);
  writeFileSync(file, JSON.stringify({
    project: 'yxqfxlcduvbfbfyrpvbg',
    runId,
    groups: [{ name: 'dasar', users: [{ id: uid, email, owner: true }], branches: [], organizations: [] }],
    operations: [],
  }));
  const result = run(['cleanup', file], (url) => {
    const uid = '10000000-0000-0000-0000-000000000001';
    switch (url.pathname) {
      case '/auth/v1/admin/users':
        return { users: [{ id: uid, email: 'qa_pk08_test_12345678_dasar_owner@example.com' }] };
      case '/rest/v1/stores':
        return [{ id: uid, owner_id: uid, name: 'Toko baru' }];
      case '/rest/v1/products':
        return [{ id: '20000000-0000-0000-0000-000000000002', store_id: uid, name: 'Bukan fixture' }];
      default:
        return [];
    }
  });
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Di luar manifest: products/);
  assert.doesNotMatch(result.stderr, /UNEXPECTED_MUTATION/);
});

test('cleanup memakai ID produk persis dan dapat berjalan lagi setelah hasil kosong', (t) => {
  const productId = '20000000-0000-0000-0000-000000000002';
  const dir = mkdtempSync(join(tmpdir(), 'pk08-cleanup-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, `${runId}.json`);
  writeFileSync(file, JSON.stringify({
    project: 'yxqfxlcduvbfbfyrpvbg', runId,
    groups: [{ name: 'dasar', users: [{ id: uid, email, owner: true, role: 'owner' }], branches: [], organizations: [] }],
    operations: [{ method: 'POST', path: '/rest/v1/products', id: productId, name: `${runId}_produk` }],
  }));
  const result = run(['cleanup', file], (url, method, state) => {
    const uid = '10000000-0000-0000-0000-000000000001';
    const id = '20000000-0000-0000-0000-000000000002';
    const name = url.pathname.split('/').at(-1);
    if (method === 'GET') {
      if (name === 'users') return { users: state.users ? [] : [{ id: uid, email: 'qa_pk08_test_12345678_dasar_owner@example.com' }] };
      if (name === 'stores') return state.stores ? [] : [{ id: uid, owner_id: uid, name: 'Toko baru' }];
      if (name === 'products') return state.products ? [] : [{ id, store_id: uid, name: 'qa_pk08_test_12345678_produk' }];
      return [];
    }
    if (method === 'PATCH' && name === 'profiles') return [];
    if (method !== 'DELETE') throw Error(`UNEXPECTED_MUTATION ${method} ${url.pathname}`);
    if (name === 'products' && url.searchParams.get('id') === `eq.${id}` && url.searchParams.get('store_id') === `eq.${uid}`) state.products = true;
    else if (name === 'stores' && url.searchParams.get('id') === `eq.${uid}` && url.searchParams.get('owner_id') === `eq.${uid}`) state.stores = true;
    else if (url.pathname === `/auth/v1/admin/users/${uid}`) state.users = true;
    else throw Error(`UNEXPECTED_MUTATION ${url}`);
    return [];
  }, {}, true);
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /PASS cleanup dasar/);
  const rerun = run(['cleanup', file], () => ({ users: [] }));
  assert.equal(rerun.status, 0, rerun.stderr);
  assert.match(rerun.stdout, /PASS cleanup dasar/);
});
