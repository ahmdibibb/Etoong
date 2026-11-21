import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const project = 'yxqfxlcduvbfbfyrpvbg';
const base = `https://${project}.supabase.co`;
const [command = 'run', suppliedPath] = process.argv.slice(2);
const includeSale = command === 'run-with-sale';
if (process.env.APPROVE_SMOKE_TULIS !== '1' ||
    !['run', 'run-with-sale', 'cleanup'].includes(command) ||
    (command === 'cleanup' && !suppliedPath) ||
    (includeSale && (!suppliedPath ||
      process.env.PK08_APPROVE_ONE_SALE !== resolve(suppliedPath)))) {
  console.error('Butuh persetujuan PO dan APPROVE_SMOKE_TULIS=1. Mode: run, run-with-sale <manifest>, cleanup <manifest>.');
  process.exit(2);
}

const anon = process.env.PK08_ANON_KEY;
const service = process.env.PK08_SERVICE_ROLE_KEY;
assert.ok(anon && service, 'Sediakan key Etoong Dev lewat lingkungan sebelum menjalankan smoke.');
const runId = `qa_pk08_${Date.now().toString(36)}_${randomUUID().slice(0, 8)}`;
const file = resolve(suppliedPath ?? join(tmpdir(), `${runId}.json`));
assert.equal(existsSync(file), command === 'cleanup', 'Manifest baru tidak boleh menimpa run lama.');
const manifest = command === 'cleanup'
  ? JSON.parse(readFileSync(file, 'utf8'))
  : { project, runId, groups: [], operations: [] };
assert.equal(manifest.project, project);
assert.match(manifest.runId, /^qa_pk08_[a-z0-9]+_[a-f0-9]{8}$/);

function save() {
  const temp = `${file}.tmp`;
  writeFileSync(temp, JSON.stringify(manifest, null, 2), { mode: 0o600 });
  renameSync(temp, file);
}

async function http(path, { method = 'GET', key = anon, jwt, body } = {}) {
  const response = await fetch(`${base}${path}`, {
    method,
    headers: {
      apikey: key,
      ...(jwt ? { Authorization: `Bearer ${jwt}` } : {}),
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
      Prefer: 'return=representation',
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  const data = await response.json().catch(() => null);
  return { status: response.status, ok: response.ok, data };
}

function ok(result) {
  assert.ok(result.ok, `HTTP ${result.status}, kode ${result.data?.code ?? '-'}`);
  return result.data;
}

function denies(result, code, details) {
  assert.equal(result.ok, false, `HTTP ${result.status} seharusnya ditolak.`);
  if (code) assert.equal(result.data?.code, code);
  if (details) assert.equal(result.data?.details, details);
}

async function write(label, path, options) {
  const body = options.body ?? {};
  const operation = {
    label, path, method: options.method, id: body.id, email: body.email,
    name: body.name ?? body.p_name?.trim(), category: body.category,
    productId: body.p_product_id, invoice: body.p_invoice_number,
    items: body.p_items?.map((item) => item.product_id),
    key: body.p_idempotency_key,
  };
  manifest.operations.push(operation);
  save();
  const response = await http(path, options);
  operation.status = response.status;
  const rows = Array.isArray(response.data) ? response.data : [response.data?.user ?? response.data];
  operation.ids = response.ok ? rows.flatMap((row) => [row?.id, row?.movement_id].filter(Boolean)) : [];
  save();
  return response;
}

const admin = (path, options = {}) => http(path, { ...options, key: service, jwt: service });
const adminWrite = (label, path, options) => write(label, path, { ...options, key: service, jwt: service });
const table = (name, filters) => `/rest/v1/${name}?${new URLSearchParams(filters)}`;
async function lookup(name, column, value) {
  const rows = ok(await admin(table(name, { [column]: `eq.${value}`, limit: '100' })));
  assert.ok(Array.isArray(rows) && rows.length < 100, `Hasil ${name} terlalu besar untuk fixture.`);
  return rows;
}
const rpc = (jwt, fn, body) => write(fn, `/rest/v1/rpc/${fn}`, { method: 'POST', jwt, body });
const inUse = (result) => denies(result, '23514', 'PK08_PRODUCT_IN_USE');

async function user(group, role) {
  const local = `${manifest.runId}_${group.name}_${role}`;
  const owner = role === 'owner' || role === 'foreign';
  const email = `${local}@${owner ? 'example.com' : 'etoong.internal'}`;
  const row = { email, owner, role };
  group.users.push(row);
  const password = `Qa!${randomUUID()}`;
  const created = ok(await adminWrite('Buat akun fixture', '/auth/v1/admin/users', {
    method: 'POST', body: {
      email, password, email_confirm: true,
      user_metadata: { full_name: local, ...(owner ? {} : { etoong_internal: true }) },
      app_metadata: owner ? {} : { etoong_internal: true },
    },
  }));
  row.id = created.id ?? created.user?.id;
  assert.ok(row.id);
  save();
  const login = ok(await write('Masuk akun fixture', '/auth/v1/token?grant_type=password', {
    method: 'POST', body: { email, password },
  }));
  assert.ok(login.access_token);
  return { id: row.id, jwt: login.access_token };
}

function newGroup(name, keep = false) {
  const group = { name, keep, users: [], branches: [], organizations: [] };
  manifest.groups.push(group);
  save();
  return group;
}

async function addProduct(group, actor, label, options = {}) {
  const id = randomUUID();
  const body = {
    id, name: `${manifest.runId}_${label}`, category: `${manifest.runId}_umum`,
    price: 5000, current_stock: 0, created_by: actor.id, ...options,
  };
  const [row] = ok(await write('Tambah produk', '/rest/v1/products', { method: 'POST', jwt: actor.jwt, body }));
  assert.equal(row.id, id);
  assert.ok(group.users.some((user) => user.owner && user.id === row.store_id) ||
    group.branches.some((branch) => branch.id === row.store_id));
  return row;
}

const changeProduct = (actor, id, body) => write('Ubah produk', table('products', { id: `eq.${id}` }), {
  method: 'PATCH', jwt: actor.jwt, body,
});
const removeProduct = (actor, id) => rpc(actor?.jwt, 'delete_product_v1', { p_product_id: id });

async function layer2() {
  const group = newGroup('dasar');
  const owner = await user(group, 'owner');
  const foreign = await user(group, 'foreign');
  const [store] = await lookup('stores', 'id', owner.id);
  assert.equal(store.owner_id, owner.id);
  assert.ok(store.organization_id);
  group.organizations.push(store.organization_id);
  save();
  const members = { owner };
  for (const role of ['manager', 'warehouse', 'cashier', 'staff']) {
    const member = members[role] = await user(group, role);
    ok(await adminWrite('Tambah anggota fixture', '/rest/v1/store_members', {
      method: 'POST', body: { store_id: owner.id, user_id: member.id, role, is_active: true },
    }));
    ok(await adminWrite('Pilih cabang fixture', table('profiles', { id: `eq.${member.id}` }), {
      method: 'PATCH', body: { store_id: owner.id },
    }));
  }
  const branch = { id: randomUUID(), owner: owner.id, name: `${manifest.runId}_cabang` };
  group.branches.push(branch);
  ok(await adminWrite('Tambah cabang fixture', '/rest/v1/stores', {
    method: 'POST', body: {
      id: branch.id, owner_id: owner.id, organization_id: store.organization_id,
      name: branch.name, onboarding_state: 'ready',
    },
  }));

  let target;
  for (const role of ['owner', 'manager', 'warehouse']) {
    const actor = members[role];
    const name = `${manifest.runId}_${role}`;
    const created = ok(await rpc(actor.jwt, 'create_product_category_v1', { p_name: ` ${name} ` }));
    target = created.id;
    denies(await rpc(actor.jwt, 'create_product_category_v1', { p_name: name.toUpperCase() }), '23505');
    const linked = await addProduct(group, actor, `${role}_produk`, { category_id: target, category: name });
    let sibling;
    if (role === 'owner') {
      const [newRow] = ok(await adminWrite('Produk cabang fixture', '/rest/v1/products', {
        method: 'POST', body: {
          id: randomUUID(), name: `${manifest.runId}_lintas`, store_id: branch.id,
          category_id: target, category: name, price: 6000,
        },
      }));
      sibling = newRow;
    }
    const newName = `${name}_baru`;
    const linkedProducts = [linked, sibling].filter(Boolean);
    const priceAuditIds = async (id) => (await lookup('store_activity_log', 'target_id', id))
      .filter((row) => row.action === 'product.price_changed').map((row) => row.id).sort();
    const priceAuditsBefore = await Promise.all(linkedProducts.map((product) => priceAuditIds(product.id)));
    const renamed = ok(await rpc(actor.jwt, 'rename_product_category_v1', { p_category_id: target, p_name: newName }));
    assert.equal(renamed.name, newName);
    for (const previous of linkedProducts) {
      const [updated] = await lookup('products', 'id', previous.id);
      assert.deepEqual([updated.category, updated.category_id, updated.price, updated.current_stock],
        [newName, target, previous.price, previous.current_stock]);
    }
    assert.deepEqual(await Promise.all(linkedProducts.map((product) => priceAuditIds(product.id))), priceAuditsBefore);
    const audits = await lookup('store_activity_log', 'target_id', target);
    const rename = audits.find((row) => row.action === 'product_category.renamed');
    assert.deepEqual([rename.actor_id, rename.detail.organization_id, rename.detail.product_count, rename.detail.branch_count],
      [actor.id, store.organization_id, sibling ? 2 : 1, sibling ? 2 : 1]);
    assert.equal(ok(await rpc(actor.jwt, 'list_product_categories_v1', {})).find((c) => c.id === target).product_count, 1);
    for (const active of [false, true]) {
      assert.equal(ok(await rpc(actor.jwt, 'set_product_category_active_v1', { p_category_id: target, p_is_active: active })).is_active, active);
    }
    console.log(`PASS kategori ${role}`);
  }

  for (const actor of [members.cashier, members.staff, null, foreign]) {
    if (actor !== foreign) denies(await rpc(actor?.jwt, 'create_product_category_v1', { p_name: `${manifest.runId}_ditolak` }), '42501');
    denies(await rpc(actor?.jwt, 'rename_product_category_v1', { p_category_id: target, p_name: `${manifest.runId}_ditolak` }), actor === foreign ? 'P0002' : '42501');
    denies(await rpc(actor?.jwt, 'set_product_category_active_v1', { p_category_id: target, p_is_active: false }), actor === foreign ? 'P0002' : '42501');
  }
  denies(await write('INSERT kategori langsung', '/rest/v1/product_categories', {
    method: 'POST', jwt: owner.jwt, body: { organization_id: store.organization_id, name: `${manifest.runId}_ditolak` },
  }), '42501');
  denies(await write('UPDATE kategori langsung', table('product_categories', { id: `eq.${target}` }), {
    method: 'PATCH', jwt: owner.jwt, body: { is_active: false },
  }), '42501');

  const unused = await addProduct(group, owner, 'boleh_hapus');
  for (const role of ['owner', 'manager']) {
    for (const active of [false, true]) {
      const [changed] = ok(await changeProduct(members[role], unused.id, { is_active: active }));
      assert.equal(changed.is_active, active);
    }
  }
  denies(await changeProduct(members.warehouse, unused.id, { is_active: false }), '42501');
  for (const role of ['cashier', 'staff']) {
    const result = await changeProduct(members[role], unused.id, { is_active: false });
    if (result.ok) assert.deepEqual(result.data, []);
    else denies(result, '42501');
  }
  assert.equal((await lookup('products', 'id', unused.id))[0].is_active, true);
  for (const actor of [members.warehouse, members.cashier, members.staff, null, foreign]) {
    denies(await removeProduct(actor, unused.id), actor === foreign ? 'P0002' : '42501');
  }
  denies(await write('DELETE produk langsung', table('products', { id: `eq.${unused.id}` }), {
    method: 'DELETE', jwt: owner.jwt,
  }), '42501');
  assert.equal(ok(await removeProduct(members.manager, unused.id)).id, unused.id);
  assert.deepEqual(await lookup('products', 'id', unused.id), []);
  console.log('PASS izin status, hapus dan jalur langsung');

  const stock = await addProduct(group, owner, 'stok', { track_stock: true });
  const movement = ok(await rpc(owner.jwt, 'set_product_opening_stock', { p_product_id: stock.id, p_quantity: 3, p_reason: manifest.runId }));
  assert.ok(movement.movement_id);
  inUse(await removeProduct(owner, stock.id));
  const supplier = ok(await rpc(owner.jwt, 'upsert_supplier', { p_name: `${manifest.runId}_pemasok` }));
  const purchase = (id, name) => rpc(members.warehouse.jwt, 'save_purchase_invoice', {
    p_supplier_id: supplier.id, p_invoice_number: `${manifest.runId}_${name}`,
    p_items: [{ product_id: id, quantity: 1, unit_cost: 1000 }],
  });
  const bought = await addProduct(group, owner, 'dibeli');
  assert.ok(ok(await purchase(bought.id, 'faktur')).id);
  inUse(await removeProduct(owner, bought.id));
  const race = await addProduct(group, owner, 'balapan');
  const [deleted, purchased] = await Promise.all([
    removeProduct(owner, race.id), purchase(race.id, 'balapan'),
  ]);
  assert.notEqual(deleted.ok, purchased.ok, 'Tepat satu request harus berhasil.');
  if (purchased.ok) inUse(deleted);
  else assert.ok(['P0001', '23503'].includes(purchased.data?.code), 'Pembelian harus gagal karena produk telah dihapus.');
  assert.equal((await lookup('products', 'id', race.id)).length, Number(purchased.ok));
  assert.equal((await lookup('purchase_invoice_items', 'product_id', race.id)).length, Number(purchased.ok));
  console.log(`PASS pembelian/mutasi dan dua HTTP paralel: hapus=${deleted.status}, pembelian=${purchased.status}`);
}

async function layer3() {
  const group = newGroup('penjualan', true);
  const owner = await user(group, 'owner');
  const [register] = await lookup('registers', 'store_id', owner.id);
  assert.equal(register?.id, owner.id);
  const active = await addProduct(group, owner, 'jual_aktif');
  const inactive = await addProduct(group, owner, 'jual_nonaktif');
  ok(await changeProduct(owner, inactive.id, { is_active: false }));
  const shift = ok(await rpc(owner.jwt, 'open_cash_shift_v2', {
    p_register_id: register.id, p_opening_cash: 0, p_notes: manifest.runId, p_idempotency_key: `${manifest.runId}_buka`,
  }));
  assert.equal(shift.store_id, owner.id);
  assert.notEqual(shift.id, '2c969903-a908-4b96-8c1b-74476905354c');
  const sell = (product, suffix) => rpc(owner.jwt, 'create_transaction_with_items_v2', {
    p_register_id: register.id, p_cashier_id: owner.id, p_invoice_number: `${manifest.runId}_${suffix}`,
    p_items: [{ product_id: product.id, quantity: 1 }], p_payment_method: 'Cash',
    p_total_amount: 5000, p_idempotency_key: `${manifest.runId}_${suffix}`,
  });
  denies(await sell(inactive, 'ditolak'), '23514', `PK08_PRODUCT_INACTIVE:${inactive.id}`);
  const sale = ok(await sell(active, 'satu'));
  assert.equal(sale.shift_id, shift.id);
  inUse(await removeProduct(owner, active.id));
  console.log(`PASS satu sale: toko=${owner.id}, shift=${shift.id}, penjualan=${sale.id}`);
}

async function discoverUsers() {
  const wanted = new Set(manifest.groups.flatMap((group) => group.users.map((user) => user.email)));
  const found = new Map();
  for (let page = 1; ; page++) {
    const data = ok(await admin(`/auth/v1/admin/users?page=${page}&per_page=100`));
    for (const user of data.users) if (wanted.has(user.email)) found.set(user.email, user.id);
    if (data.users.length < 100) return found;
  }
}

const children = ['rpc_idempotency', 'store_activity_log', 'stock_movements', 'purchase_invoices', 'suppliers', 'products', 'registers'];
const emptyStoreTables = [
  'attendance_records', 'cash_shift_movements', 'cash_shifts', 'daily_expenses',
  'employee_branch_assignments', 'employees', 'expense_categories', 'financial_ledger_entries',
  'goods_receipts', 'organization_backfill_issues', 'registered_devices', 'saved_order_sync_operations',
  'saved_orders', 'stock_opname_sessions', 'transactions',
];
const emptyOrgTables = ['attendance_records', 'employee_branch_assignments', 'employees', 'financial_ledger_entries'];
const categoryWrites = [
  '/rest/v1/product_categories', '/rest/v1/rpc/create_product_category_v1',
  '/rest/v1/rpc/rename_product_category_v1',
];
const postTo = (path) => manifest.operations.filter((op) => op.path === path && op.method === 'POST');
const named = (op, name) => op.name === name && name?.startsWith(`${manifest.runId}_`);
const checked = (name, rows, allowed) => {
  for (const row of rows) assert.ok(allowed(row), `Di luar manifest: ${name} ${row.id ?? row.user_id}`);
  return rows;
};

async function cleanupPlan(stores, organizations, users) {
  const deletions = [];
  const productPosts = postTo('/rest/v1/products');
  const purchasePosts = postTo('/rest/v1/rpc/save_purchase_invoice');
  const stockPosts = postTo('/rest/v1/rpc/set_product_opening_stock');
  const supplierPosts = postTo('/rest/v1/rpc/upsert_supplier');
  const categoryOps = manifest.operations.filter((op) => categoryWrites.includes(op.path));
  const categoryIds = new Set();
  const userIds = new Set(users.map((user) => user.id));
  const storeIds = new Set(stores.map((store) => store.id));
  for (const organization of organizations) {
    await Promise.all(emptyOrgTables.map(async (name) =>
      assert.deepEqual(await lookup(name, 'organization_id', organization), [], `Di luar manifest: ${name}`)));
    checked('stores', await lookup('stores', 'organization_id', organization), (row) => storeIds.has(row.id));
    checked('organization_members', await lookup('organization_members', 'organization_id', organization),
      (row) => row.user_id === organization && userIds.has(row.user_id) && row.role === 'owner');
    for (const row of checked('product_categories', await lookup('product_categories', 'organization_id', organization),
      (row) => categoryOps.some((op) => named(op, row.name)) ||
        productPosts.some((op) => op.category === row.name && row.name.startsWith(`${manifest.runId}_`)))) {
      categoryIds.add(row.id);
      deletions.push(['product_categories', 'organization_id', organization, row.id]);
    }
  }
  for (const store of stores) {
    const { id } = store;
    const productRows = checked('products', await lookup('products', 'store_id', id),
      (row) => productPosts.some((op) => op.id === row.id && named(op, row.name)));
    const productIds = new Set(productRows.map((row) => row.id));
    await Promise.all(emptyStoreTables.map(async (name) =>
      assert.deepEqual(await lookup(name, 'store_id', id), [], `Di luar manifest: ${name}`)));
    checked('profiles', await lookup('profiles', 'store_id', id), (row) => userIds.has(row.id));
    checked('store_members', await lookup('store_members', 'store_id', id), (row) =>
      (row.user_id === store.owner_id && row.role === 'owner') ||
      (id === store.owner_id && users.some((user) => user.id === row.user_id && user.role === row.role && !user.owner)));
    const rules = {
      rpc_idempotency: () => false,
      store_activity_log: (row) => userIds.has(row.actor_id) && (
        (row.target_type === 'product_category' &&
          ['created', 'renamed', 'reactivated', 'deactivated'].some((action) => row.action === `product_category.${action}`) &&
          (categoryIds.has(row.target_id) || categoryOps.some((op) => named(op, row.detail?.name)) ||
            productPosts.some((op) => op.category === row.detail?.name))) ||
        (['product.price_changed', 'product.deleted', 'product.reactivated', 'product.deactivated'].includes(row.action) &&
          productPosts.some((op) => op.id === row.target_id)) ||
        (row.action === 'supplier.created' && supplierPosts.some((op) =>
          op.ids?.includes(row.target_id) || named(op, row.detail?.name)))),
      stock_movements: (row) => productIds.has(row.product_id) && row.notes === manifest.runId &&
        stockPosts.some((op) => op.productId === row.product_id),
      purchase_invoices: (row) => purchasePosts.some((op) => op.invoice === row.invoice_number),
      suppliers: (row) => supplierPosts.some((op) => named(op, row.name)),
      registers: (row) => row.id === id && row.code === 'REG-01' && row.created_by === store.owner_id,
    };
    for (const name of children) {
      const rows = name === 'products' ? productRows :
        checked(name, await lookup(name, 'store_id', id), rules[name]);
      for (const row of rows) {
        if (name === 'purchase_invoices') {
          const items = purchasePosts.find((op) => op.invoice === row.invoice_number).items;
          for (const item of checked('purchase_invoice_items', await lookup('purchase_invoice_items', 'invoice_id', row.id),
            (item) => items.includes(item.product_id) && productIds.has(item.product_id))) {
            deletions.unshift(['purchase_invoice_items', 'invoice_id', row.id, item.id]);
          }
        }
        deletions.push([name, 'store_id', id, row.id]);
      }
    }
    for (const product of productRows) {
      assert.deepEqual(await lookup('transaction_items', 'product_id', product.id), [], 'Di luar manifest: transaction_items');
    }
  }
  return deletions.sort(([a], [b]) =>
    (a === 'product_categories') - (b === 'product_categories'));
}

async function cleanup() {
  const found = await discoverUsers();
  for (const group of manifest.groups) {
    const users = group.users.flatMap((user) => {
      assert.ok(user.email === `${manifest.runId}_${group.name}_owner@example.com` ||
        user.email === `${manifest.runId}_${group.name}_foreign@example.com` ||
        ['manager', 'warehouse', 'cashier', 'staff'].some((r) => user.email === `${manifest.runId}_${group.name}_${r}@etoong.internal`));
      const id = found.get(user.email);
      if (id && user.id) assert.equal(id, user.id);
      return id ? [{ ...user, id }] : [];
    });
    const stores = [];
    const organizations = new Set(group.organizations);
    for (const user of users.filter((row) => row.owner)) {
      const [store] = await lookup('stores', 'id', user.id);
      if (!store) continue;
      assert.equal(store.owner_id, user.id);
      stores.push(store);
      if (store.organization_id) organizations.add(store.organization_id);
    }
    for (const branch of group.branches) {
      const [store] = await lookup('stores', 'id', branch.id);
      if (!store) continue;
      assert.equal(store.name, `${manifest.runId}_cabang`);
      assert.ok(stores.some((root) => root.id === store.owner_id && root.organization_id === store.organization_id));
      stores.unshift(store);
    }
    group.organizations = [...organizations];
    save();
    if (group.keep) {
      const ids = {};
      for (const store of stores) {
        for (const name of [...children, 'stores', 'store_members', 'cash_shifts', 'cash_shift_movements', 'transactions', 'financial_ledger_entries']) {
          ids[name] = (await lookup(name, name === 'stores' ? 'id' : 'store_id', store.id)).map((row) => row.id ?? `${row.store_id}:${row.user_id}`);
        }
        ids.transaction_items = (await Promise.all(ids.transactions.map((id) => lookup('transaction_items', 'transaction_id', id)))).flat().map((row) => row.id);
      }
      ids.organizations = [...organizations];
      ids.organization_members = (await Promise.all(ids.organizations.map((id) =>
        lookup('organization_members', 'organization_id', id)))).flat().map((row) => `${row.organization_id}:${row.user_id}`);
      ids.product_categories = (await Promise.all(ids.organizations.map((id) => lookup('product_categories', 'organization_id', id)))).flat().map((row) => row.id);
      ids['auth.users'] = users.map((row) => row.id);
      ids.profiles = users.map((row) => row.id);
      group.residue = ids;
      save();
      console.log('Residu Lapis 3:', JSON.stringify(
        Object.fromEntries(Object.entries(ids).map(([table, values]) => [table, { count: values.length, ids: values }])),
      ));
      continue;
    }
    const deletions = await cleanupPlan(stores, organizations, users);
    group.cleanupIds = deletions;
    save();
    for (const [name, scope, value, id] of deletions) {
      ok(await adminWrite(`Cleanup ${name}`, table(name, { [scope]: `eq.${value}`, id: `eq.${id}` }), { method: 'DELETE' }));
      assert.deepEqual(await lookup(name, 'id', id), []);
    }
    for (const store of stores) {
      for (const user of users) {
        ok(await adminWrite('Lepas profil fixture', table('profiles', { id: `eq.${user.id}`, store_id: `eq.${store.id}` }), {
          method: 'PATCH', body: { store_id: null },
        }));
      }
      ok(await adminWrite('Cleanup toko', table('stores', { id: `eq.${store.id}`, owner_id: `eq.${store.owner_id}` }), { method: 'DELETE' }));
      assert.deepEqual(await lookup('stores', 'id', store.id), []);
    }
    for (const id of organizations) {
      const [org] = await lookup('organizations', 'id', id);
      if (!org) continue;
      assert.ok(users.some((row) => row.owner && row.id === org.created_by));
      assert.deepEqual(await lookup('stores', 'organization_id', id), []);
      ok(await adminWrite('Cleanup organisasi', table('organizations', { id: `eq.${id}`, created_by: `eq.${org.created_by}` }), { method: 'DELETE' }));
      assert.deepEqual(await lookup('organizations', 'id', id), []);
      assert.deepEqual(await lookup('product_categories', 'organization_id', id), []);
    }
    for (const user of users) {
      assert.deepEqual(await lookup('stores', 'owner_id', user.id), []);
      assert.deepEqual(await lookup('store_members', 'user_id', user.id), []);
      assert.deepEqual(await lookup('organization_members', 'user_id', user.id), []);
      ok(await adminWrite('Cleanup Auth', `/auth/v1/admin/users/${user.id}`, { method: 'DELETE' }));
      assert.deepEqual(await lookup('profiles', 'id', user.id), []);
    }
    const remaining = await discoverUsers();
    assert.ok(group.users.every((user) => !remaining.has(user.email)));
    console.log(`PASS cleanup ${group.name}: akun, produk, kategori dan dependensi fixture tersisa 0`);
  }
}

console.log(`Target ${project}; manifest ${file}`);
if (command !== 'cleanup') {
  writeFileSync(file, JSON.stringify(manifest, null, 2), { flag: 'wx', mode: 0o600 });
}
try {
  if (command !== 'cleanup') {
    await layer2();
    if (includeSale) await layer3();
    else console.log('Lapis 3 tidak dijalankan.');
  }
} finally {
  await cleanup();
}
