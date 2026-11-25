// Smoke tulis hosted PK-04a pada Etoong Dev.
// Jalankan hanya setelah PO menyetujui push dan smoke tulis:
//   APPROVE_SMOKE_TULIS=1 node hosted_pk04a_role_enforcement_test.mjs
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;

if (process.env.APPROVE_SMOKE_TULIS !== '1') {
  console.error('DITOLAK: set APPROVE_SMOKE_TULIS=1 setelah approval tertulis PO.');
  process.exit(2);
}

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const match = stdout.match(/\[[\s\S]*\]/);
  if (!match) throw new Error('Gagal membaca api-keys JSON');
  const keys = JSON.parse(match[0]);
  const anon = keys.find((key) => key.name === 'anon' || key.tags === 'publishable')?.api_key;
  const service = keys.find(
    (key) => key.name === 'service_role' || key.tags === 'secret',
  )?.api_key;
  if (!anon || !service) throw new Error('anon/service key tidak ditemukan');
  return { anon, service };
}

async function request(path, { method = 'GET', jwt, key, body, prefer } = {}) {
  const headers = { apikey: key };
  if (jwt) headers.Authorization = `Bearer ${jwt}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (prefer) headers.Prefer = prefer;
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { ok: response.ok, status: response.status, data };
}

const rpc = (jwt, anon, name, body) =>
  request(`/rest/v1/rpc/${name}`, {
    method: 'POST',
    jwt,
    key: anon,
    body,
  });

async function createAuthUser(service, email, password, name) {
  const response = await request('/auth/v1/admin/users', {
    method: 'POST',
    jwt: service,
    key: service,
    body: {
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: name },
    },
  });
  assert.equal(response.ok, true, `Gagal membuat ${email}: ${JSON.stringify(response.data)}`);
  return response.data.id ?? response.data.user?.id;
}

async function signIn(anon, email, password) {
  const response = await request('/auth/v1/token?grant_type=password', {
    method: 'POST',
    key: anon,
    body: { email, password },
  });
  assert.equal(response.ok, true, `Gagal sign in ${email}`);
  return response.data.access_token;
}

function readOnlySql(sql) {
  const stdout = execFileSync(
    supabaseExe,
    ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const match = stdout.match(/\{[\s\S]*\}/);
  if (!match) throw new Error('Gagal membaca hasil SQL read-only');
  return JSON.parse(match[0]).rows;
}

const results = [];
async function check(name, action) {
  try {
    await action();
    results.push({ name, ok: true });
    console.log(`PASS  ${name}`);
  } catch (error) {
    results.push({ name, ok: false });
    console.log(`FAIL  ${name}`);
    console.log(String(error?.stack ?? error));
  }
}

function expectCode(response, code) {
  assert.equal(response.ok, false, `Seharusnya ditolak: ${JSON.stringify(response.data)}`);
  assert.equal(response.data?.code, code, JSON.stringify(response.data));
}

async function cleanup(admin, service, storeIds, orgIds, userIds) {
  const storeTables = [
    'attendance_records',
    'employee_branch_assignments',
    'employees',
    'daily_expenses',
    'expense_categories',
    'stock_movements',
    'rpc_idempotency',
    'saved_orders',
    'transactions',
    'cash_shift_movements',
    'cash_shifts',
    'registers',
    'products',
    'store_activity_log',
    'store_members',
  ];
  for (const storeId of storeIds) {
    for (const table of storeTables) {
      const response = await admin(`/rest/v1/${table}?store_id=eq.${storeId}`, {
        method: 'DELETE',
      });
      if (!response.ok) {
        console.log(`  cleanup ${table} ${storeId}: ${JSON.stringify(response.data)}`);
      }
    }
  }
  for (const orgId of orgIds) {
    for (const table of [
      'employee_branch_assignments',
      'employees',
      'organization_members',
      'product_categories',
    ]) {
      const response = await admin(
        `/rest/v1/${table}?organization_id=eq.${orgId}`,
        { method: 'DELETE' },
      );
      if (!response.ok) {
        console.log(`  cleanup ${table} ${orgId}: ${JSON.stringify(response.data)}`);
      }
    }
  }
  for (const storeId of storeIds) {
    await admin(`/rest/v1/stores?id=eq.${storeId}`, { method: 'DELETE' });
  }
  for (const orgId of orgIds) {
    await admin(`/rest/v1/organizations?id=eq.${orgId}`, { method: 'DELETE' });
  }
  for (const userId of userIds) {
    await request(`/auth/v1/admin/users/${userId}`, {
      method: 'DELETE',
      jwt: service,
      key: service,
    });
  }
}

async function main() {
  const { anon, service } = getApiKeys();
  const admin = (path, options = {}) =>
    request(path, { ...options, jwt: service, key: service });
  const runId = `${Date.now().toString(36)}${crypto.randomUUID().slice(0, 6)}`;
  const password = `Qa!${crypto.randomUUID().slice(0, 12)}`;
  const roles = ['owner', 'manager', 'cashier', 'warehouse'];
  const users = {};
  const emails = {};
  const userIds = [];
  const storeIds = [];
  const orgIds = [];

  console.log(`Target ${projectRef} runId ${runId}`);
  try {
    for (const role of roles) {
      emails[role] = `qa_pk04a_${role}_${runId}@etoong.test`;
      users[role] = await createAuthUser(
        service,
        emails[role],
        password,
        `QA PK04a ${role}`,
      );
      userIds.push(users[role]);
      storeIds.push(users[role]);
      orgIds.push(users[role]);
    }

    const ready = await admin(`/rest/v1/stores?id=eq.${users.owner}`, {
      method: 'PATCH',
      body: {
        inventory_enabled: true,
        onboarding_state: 'ready',
        tax_enabled: false,
      },
    });
    assert.equal(ready.ok, true, JSON.stringify(ready.data));

    for (const role of roles.slice(1)) {
      const profile = await admin(`/rest/v1/profiles?id=eq.${users[role]}`, {
        method: 'PATCH',
        body: { store_id: users.owner },
      });
      assert.equal(profile.ok, true, JSON.stringify(profile.data));
      const membership = await admin('/rest/v1/store_members', {
        method: 'POST',
        prefer: 'resolution=merge-duplicates,return=minimal',
        body: {
          store_id: users.owner,
          user_id: users[role],
          role,
          is_active: true,
        },
      });
      assert.equal(membership.ok, true, JSON.stringify(membership.data));
    }

    const tokens = {};
    for (const role of roles) {
      tokens[role] = await signIn(anon, emails[role], password);
    }

    const productResponse = await request('/rest/v1/products', {
      method: 'POST',
      jwt: tokens.owner,
      key: anon,
      prefer: 'return=representation',
      body: {
        name: `Produk PK04a ${runId}`,
        category: `Kategori PK04a ${runId}`,
        price: 12000,
        store_id: users.owner,
        current_stock: 5,
        track_stock: true,
        created_by: users.owner,
      },
    });
    assert.equal(productResponse.ok, true, JSON.stringify(productResponse.data));
    const productId = productResponse.data[0].id;

    const employeeResponse = await rpc(tokens.owner, anon, 'create_employee', {
      p_name: `Karyawan PK04a ${runId}`,
      p_pin: String(crypto.randomInt(100000, 999999)),
    });
    assert.equal(employeeResponse.ok, true, JSON.stringify(employeeResponse.data));
    const employeeId = employeeResponse.data.id;

    const today = new Date();
    const yesterday = new Date(today.getTime() - 86400000);
    const dateString = (date) => date.toISOString().slice(0, 10);
    for (const date of [yesterday, today]) {
      const attendance = await admin('/rest/v1/attendance_records', {
        method: 'POST',
        body: {
          employee_id: employeeId,
          store_id: users.owner,
          date: dateString(date),
          status: 'Hadir',
          clock_in: `${dateString(date)}T01:00:00.000Z`,
        },
      });
      assert.equal(attendance.ok, true, JSON.stringify(attendance.data));
    }

    await check('matrix hosted 29 izin dan 78 pasangan', async () => {
      // 29 izin/78 pasangan: `products.delete` untuk Owner dan Manajer
      // ditambahkan phase2_19_product_lifecycle.sql (PK-08).
      const [row] = readOnlySql(`
        SELECT count(*)::int AS rows, count(DISTINCT permission)::int AS permissions
        FROM public.store_role_permissions;
      `);
      assert.deepEqual(row, { rows: 78, permissions: 29 });
    });

    await check('Gudang tidak dapat mengubah harga melalui PostgREST', async () => {
      const responses = await Promise.all([
        request(`/rest/v1/products?id=eq.${productId}`, {
          method: 'PATCH',
          jwt: tokens.warehouse,
          key: anon,
          body: { price: 13000 },
        }),
        request(`/rest/v1/products?id=eq.${productId}`, {
          method: 'PATCH',
          jwt: tokens.warehouse,
          key: anon,
          body: { price: 14000 },
        }),
      ]);
      for (const response of responses) expectCode(response, '42501');
    });

    await check('Manajer tidak dapat mengubah pajak toko melalui PostgREST', async () => {
      const response = await request(`/rest/v1/stores?id=eq.${users.owner}`, {
        method: 'PATCH',
        jwt: tokens.manager,
        key: anon,
        prefer: 'return=representation',
        body: { tax_enabled: true },
      });
      assert.equal(response.ok, true, JSON.stringify(response.data));
      assert.deepEqual(response.data, [], 'RLS harus menyembunyikan baris dari UPDATE Manajer');
      const stored = await admin(
        `/rest/v1/stores?select=tax_enabled&id=eq.${users.owner}`,
      );
      assert.deepEqual(stored.data, [{ tax_enabled: false }]);
    });

    await check('Manajer tidak dapat menaikkan Kasir menjadi Manajer', async () => {
      const response = await rpc(tokens.manager, anon, 'upsert_store_member', {
        p_email: emails.cashier,
        p_role: 'manager',
      });
      expectCode(response, '42501');
    });

    await check('Kasir tidak dapat menghapus pengeluaran atau kategori', async () => {
      const expense = await rpc(tokens.cashier, anon, 'delete_expense_v1', {
        p_expense_id: crypto.randomUUID(),
      });
      expectCode(expense, '42501');
      const category = await rpc(
        tokens.cashier,
        anon,
        'delete_expense_category_v1',
        { p_category_id: crypto.randomUUID() },
      );
      expectCode(category, '42501');
    });

    await check('RPC void lama mengembalikan 0A000', async () => {
      const response = await rpc(tokens.owner, anon, 'void_transaction', {
        p_transaction_id: crypto.randomUUID(),
        p_reason: 'PK04a smoke',
      });
      expectCode(response, '0A000');
    });

    await check('Kasir hanya melihat absensi hari ini; Manajer melihat riwayat', async () => {
      const cashier = await request(
        `/rest/v1/attendance_records?select=date&store_id=eq.${users.owner}&order=date`,
        { jwt: tokens.cashier, key: anon },
      );
      assert.equal(cashier.ok, true, JSON.stringify(cashier.data));
      assert.deepEqual(cashier.data.map((row) => row.date), [dateString(today)]);

      const manager = await request(
        `/rest/v1/attendance_records?select=date&store_id=eq.${users.owner}&order=date`,
        { jwt: tokens.manager, key: anon },
      );
      assert.equal(manager.ok, true, JSON.stringify(manager.data));
      assert.deepEqual(
        manager.data.map((row) => row.date),
        [dateString(yesterday), dateString(today)],
      );
    });

    await check('Owner dapat membuat dan menghapus kategori lewat RPC', async () => {
      const created = await rpc(tokens.owner, anon, 'create_expense_category_v1', {
        p_name: `Kategori Pengeluaran ${runId}`,
        p_icon: '🧪',
      });
      assert.equal(created.ok, true, JSON.stringify(created.data));
      const deleted = await rpc(tokens.owner, anon, 'delete_expense_category_v1', {
        p_category_id: created.data.id,
      });
      assert.equal(deleted.ok, true, JSON.stringify(deleted.data));
    });

    await check('DML langsung kategori pengeluaran ditolak authenticated', async () => {
      const response = await request('/rest/v1/expense_categories', {
        method: 'POST',
        jwt: tokens.owner,
        key: anon,
        body: { name: `Direct ${runId}`, store_id: users.owner },
      });
      assert.equal(response.ok, false, 'INSERT langsung seharusnya ditolak');
      assert.match(JSON.stringify(response.data), /permission denied|42501/i);
    });

    await check('Owner mengubah harga dan pajak dengan audit', async () => {
      const price = await request(`/rest/v1/products?id=eq.${productId}`, {
        method: 'PATCH',
        jwt: tokens.owner,
        key: anon,
        body: { price: 15000 },
      });
      assert.equal(price.ok, true, JSON.stringify(price.data));
      const tax = await request(`/rest/v1/stores?id=eq.${users.owner}`, {
        method: 'PATCH',
        jwt: tokens.owner,
        key: anon,
        prefer: 'return=representation',
        body: { tax_enabled: true },
      });
      assert.equal(tax.ok, true, JSON.stringify(tax.data));
      assert.equal(tax.data[0].tax_enabled, true);

      const audit = await request(
        `/rest/v1/store_activity_log?select=action&store_id=eq.${users.owner}`
          + '&action=in.(product.price_changed,store.settings_updated)',
        { jwt: tokens.owner, key: anon },
      );
      assert.equal(audit.ok, true, JSON.stringify(audit.data));
      assert.deepEqual(
        new Set(audit.data.map((row) => row.action)),
        new Set(['product.price_changed', 'store.settings_updated']),
      );
    });
  } finally {
    await cleanup(admin, service, storeIds, orgIds, userIds);
  }

  const failed = results.filter((result) => !result.ok);
  console.log(`\nHasil PK-04a hosted: ${results.length - failed.length}/${results.length} lulus`);
  if (failed.length > 0) process.exitCode = 1;
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
