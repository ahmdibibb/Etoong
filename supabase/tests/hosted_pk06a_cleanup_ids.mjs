// Bersihkan sisa fixture dari run hosted_pk06a_concurrency_test.mjs yang gagal
// cleanup (register default belum dihapus sehingga store/organization/user
// tertinggal). Hanya menyentuh ID yang diberikan pada argumen.
//
// Jalankan: node hosted_pk06a_cleanup_ids.mjs <storeId> [<storeId> ...]
import { execFileSync } from 'node:child_process';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;

const ids = process.argv.slice(2).filter((id) => /^[0-9a-f-]{36}$/.test(id));
if (ids.length === 0) {
  console.error('Pakai: node hosted_pk06a_cleanup_ids.mjs <storeId> [<storeId> ...]');
  process.exit(2);
}

function getServiceKey() {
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

const serviceKey = getServiceKey();

async function request(path, { method = 'GET', body } = {}) {
  const headers = { apikey: serviceKey, Authorization: `Bearer ${serviceKey}` };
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

const storeScoped = [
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
  'attendance_records',
  'employee_branch_assignments',
  'employees',
];

async function main() {
  for (const id of ids) {
    for (const table of storeScoped) {
      const res = await request(`/rest/v1/${table}?store_id=eq.${id}`, { method: 'DELETE' });
      if (!res.ok) console.log(`  ${table} ${id}: ${JSON.stringify(res.data)}`);
    }
    const members = await request(`/rest/v1/organization_members?organization_id=eq.${id}`, {
      method: 'DELETE',
    });
    if (!members.ok) console.log(`  organization_members ${id}: ${JSON.stringify(members.data)}`);
    const store = await request(`/rest/v1/stores?id=eq.${id}`, { method: 'DELETE' });
    if (!store.ok) console.log(`  stores ${id}: ${JSON.stringify(store.data)}`);
    const org = await request(`/rest/v1/organizations?id=eq.${id}`, { method: 'DELETE' });
    if (!org.ok) console.log(`  organizations ${id}: ${JSON.stringify(org.data)}`);
    const user = await request(`/auth/v1/admin/users/${id}`, { method: 'DELETE' });
    if (!user.ok) console.log(`  auth user ${id}: ${JSON.stringify(user.data)}`);
  }
  console.log('Cleanup ID selesai.');
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
