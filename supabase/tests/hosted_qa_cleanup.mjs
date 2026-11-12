// Bersihkan fixture QA yang tertinggal dari hosted_v2_register_test.mjs.
// Hanya menyentuh user dengan email qa_*_<runId>@etoong.test.
//
// Jalankan: node hosted_qa_cleanup.mjs
import { execFileSync } from 'node:child_process';

const supabaseExe = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const projectRef = 'yxqfxlcduvbfbfyrpvbg';
const baseUrl = `https://${projectRef}.supabase.co`;
const QA_EMAIL = /^qa_.+@etoong\.test$/;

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

const serviceKey = getApiKeys();

async function listQaUsers() {
  const found = [];
  for (let page = 1; page <= 20; page += 1) {
    const res = await request(`/auth/v1/admin/users?page=${page}&per_page=200`);
    if (!res.ok) throw new Error(`Gagal list user: ${JSON.stringify(res.data)}`);
    const users = res.data.users ?? res.data;
    if (!Array.isArray(users) || users.length === 0) break;
    found.push(...users.filter((user) => QA_EMAIL.test(user.email ?? '')));
    if (users.length < 200) break;
  }
  return found;
}

async function main() {
  const users = await listQaUsers();
  if (users.length === 0) {
    console.log('Tidak ada fixture QA tertinggal.');
    return;
  }
  console.log(`Fixture QA ditemukan: ${users.map((u) => u.email).join(', ')}`);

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
  ];

  for (const user of users) {
    const id = user.id;
    for (const table of storeScoped) {
      const res = await request(`/rest/v1/${table}?store_id=eq.${id}`, { method: 'DELETE' });
      if (!res.ok) console.log(`  ${table} ${id}: ${JSON.stringify(res.data)}`);
    }
    const members = await request(
      `/rest/v1/organization_members?organization_id=eq.${id}`,
      { method: 'DELETE' },
    );
    if (!members.ok) console.log(`  members ${id}: ${JSON.stringify(members.data)}`);
    const store = await request(`/rest/v1/stores?id=eq.${id}`, { method: 'DELETE' });
    if (!store.ok) console.log(`  store ${id}: ${JSON.stringify(store.data)}`);
    const org = await request(`/rest/v1/organizations?id=eq.${id}`, { method: 'DELETE' });
    if (!org.ok) console.log(`  org ${id}: ${JSON.stringify(org.data)}`);
  }

  for (const user of users) {
    const res = await request(`/auth/v1/admin/users/${user.id}`, { method: 'DELETE' });
    if (!res.ok) console.log(`  user ${user.id}: ${JSON.stringify(res.data)}`);
  }
  console.log('Cleanup selesai.');
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
