// Bersihkan sisa fixture dari run hosted_pk02_shift_close_test.mjs.
//
// Urutan hapus mengikuti FK yang sebenarnya:
//   rpc_idempotency.register_id -> registers  RESTRICT
//   rpc_idempotency.shift_id    -> cash_shifts RESTRICT
//   transactions.(store_id,register_id) -> registers RESTRICT
//   transactions.(shift_id,register_id) -> cash_shifts RESTRICT
//   cash_shifts.(store_id,register_id)  -> registers RESTRICT
//   registers -> stores RESTRICT
//   stores -> organizations RESTRICT
//
// `financial_ledger_entries` dijaga trigger `trg_financial_ledger_immutable`
// (BEFORE DELETE/UPDATE, 0A000 append-only), sehingga baris ledger tidak bisa
// dihapus dan store yang sudah punya entri ledger tidak bisa dihapus lewat
// cascade. Skrip ini karena itu menghapus semua baris non-finansial lebih dulu,
// lalu melaporkan sisa baris apa adanya (tidak memaksa, tidak mematikan trigger).
//
// Hanya menyentuh ID yang diberikan pada argumen.
//
// Jalankan: node hosted_pk02_cleanup_ids.mjs <storeId> [<userId> ...]
import { execFileSync } from 'node:child_process';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;

const args = process.argv.slice(2).filter((id) => /^[0-9a-f-]{36}$/.test(id));
if (args.length === 0) {
  console.error('Pakai: node hosted_pk02_cleanup_ids.mjs <storeId> [<userId> ...]');
  process.exit(2);
}
const [storeId, ...userIds] = args;

function getApiKeys() {
  const stdout = execFileSync(
    supabaseExe,
    ['projects', 'api-keys', '--project-ref', projectRef, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const jsonMatch = stdout.match(/\[[\s\S]*\]/);
  if (!jsonMatch) throw new Error('Gagal membaca api-keys JSON');
  const keys = JSON.parse(jsonMatch[0]);
  const service = keys.find((k) => k.name === 'service_role' || k.tags === 'secret')?.api_key;
  if (!service) throw new Error('service key tidak ditemukan');
  return service;
}

const service = getApiKeys();

async function request(path, { method = 'GET', body } = {}) {
  const headers = { apikey: service, Authorization: `Bearer ${service}` };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { status: res.status, ok: res.ok, data };
}

function readOnlySql(sql) {
  const stdout = execFileSync(
    supabaseExe,
    ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
    { cwd: 'D:\\Etoong', encoding: 'utf8' },
  );
  const json = stdout.match(/\{[\s\S]*\}/);
  if (!json) throw new Error('Gagal membaca hasil SQL read-only');
  return JSON.parse(json[0]).rows;
}

const failures = [];
async function del(table, filter, label) {
  const res = await request(`/rest/v1/${table}?${filter}`, { method: 'DELETE' });
  if (!res.ok) {
    failures.push(`${table} ${label}: ${JSON.stringify(res.data)}`);
    return false;
  }
  return true;
}

async function main() {
  console.log(`Bersihkan fixture store ${storeId}`);

  // 1. Bukti dan PIN fixture (tidak punya nilai finansial).
  for (const userId of userIds) {
    await del('pin_proofs', `user_id=eq.${userId}`, userId);
    await del('user_pins', `user_id=eq.${userId}`, userId);
  }

  // 2. Baris non-finansial milik store uji.
  for (const table of [
    'store_members',
    'store_activity_log',
    'rpc_idempotency',
    'saved_orders',
    'stock_movements',
    'cash_shift_movements',
    'daily_expenses',
  ]) {
    await del(table, `store_id=eq.${storeId}`, `store ${storeId}`);
  }

  // 3. Baris finansial: hanya berhasil bila tidak ada entri ledger yang
  //    menahan cascade. Kegagalan dicatat, bukan dipaksa.
  for (const [table, filter] of [
    ['transactions', `store_id=eq.${storeId}`],
    ['cash_shifts', `store_id=eq.${storeId}`],
    ['products', `store_id=eq.${storeId}`],
    ['registers', `store_id=eq.${storeId}`],
  ]) {
    await del(table, filter, `store ${storeId}`);
  }

  // 4. Katalog yang di-seed trigger `trg_seed_product_categories`, lalu
  //    keanggotaan organisasi (FK RESTRICT dari organizations.created_by baru
  //    lepas setelah profile bisa dihapus).
  await del('product_categories', `organization_id=eq.${storeId}`, `organization ${storeId}`);
  await del('organization_members', `organization_id=eq.${storeId}`, `organization ${storeId}`);

  // 5. Store lalu organisasi. Store ditahan trigger ledger append-only bila
  //    sudah ada entri ledger; organisasi ditahan organizations.created_by
  //    (RESTRICT) selama profile pemilik masih ada.
  await del('stores', `id=eq.${storeId}`, storeId);
  await del('organizations', `id=eq.${storeId}`, storeId);

  // 6. User auth fixture.
  for (const userId of userIds) {
    const res = await request(`/auth/v1/admin/users/${userId}`, { method: 'DELETE' });
    if (!res.ok) failures.push(`auth user ${userId}: ${JSON.stringify(res.data)}`);
  }

  if (failures.length > 0) {
    console.log('\nLangkah yang ditolak database:');
    for (const line of failures) console.log(`  - ${line}`);
  }

  const residue = readOnlySql(`
    SELECT 'organizations' AS tabel, count(*)::int AS n
      FROM public.organizations WHERE id = '${storeId}'
    UNION ALL SELECT 'organization_members', count(*)::int
      FROM public.organization_members WHERE organization_id = '${storeId}'
    UNION ALL SELECT 'stores', count(*)::int FROM public.stores WHERE id = '${storeId}'
    UNION ALL SELECT 'profiles', count(*)::int
      FROM public.profiles WHERE id = '${storeId}' OR store_id = '${storeId}'
    UNION ALL SELECT 'product_categories', count(*)::int
      FROM public.product_categories WHERE organization_id = '${storeId}'
    UNION ALL SELECT 'products', count(*)::int FROM public.products WHERE store_id = '${storeId}'
    UNION ALL SELECT 'registers', count(*)::int FROM public.registers WHERE store_id = '${storeId}'
    UNION ALL SELECT 'cash_shifts', count(*)::int FROM public.cash_shifts WHERE store_id = '${storeId}'
    UNION ALL SELECT 'transactions', count(*)::int FROM public.transactions WHERE store_id = '${storeId}'
    UNION ALL SELECT 'transaction_items', count(*)::int
      FROM public.transaction_items ti
      WHERE ti.transaction_id IN (SELECT id FROM public.transactions WHERE store_id = '${storeId}')
    UNION ALL SELECT 'financial_ledger_entries', count(*)::int
      FROM public.financial_ledger_entries WHERE store_id = '${storeId}'
    UNION ALL SELECT 'rpc_idempotency', count(*)::int FROM public.rpc_idempotency WHERE store_id = '${storeId}'
    UNION ALL SELECT 'store_activity_log', count(*)::int FROM public.store_activity_log WHERE store_id = '${storeId}'
    UNION ALL SELECT 'store_members', count(*)::int FROM public.store_members WHERE store_id = '${storeId}'
    ORDER BY 1;
  `);
  console.log('\nSisa baris fixture per tabel:');
  const remaining = residue.filter((row) => Number(row.n) > 0);
  if (remaining.length === 0) console.log('  tidak ada');
  else for (const row of remaining) console.log(`  ${row.tabel}: ${row.n}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
