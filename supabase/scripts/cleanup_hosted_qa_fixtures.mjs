import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const EXPECTED_PROJECT_REF = 'yxqfxlcduvbfbfyrpvbg';
const EXPECTED_RUN_ID = 'mw82fdwq';
const SUPABASE_EXE = `${process.env.USERPROFILE}\\scoop\\shims\\supabase.exe`;
const BASE_URL = `https://${EXPECTED_PROJECT_REF}.supabase.co`;

// Exact Allowlist Manifest for Run mw82fdwq
const ALLOWLIST = {
  authUsers: [
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd', // Owner A
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', // Cashier A
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', // Owner B
    '6b1a32fc-b556-4965-9aee-09f5318e13ee', // Cashier B
  ],
  organizations: [
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd', // QA Org Alpha
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', // QA Org Beta
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', // Toko baru (Cashier A)
    '6b1a32fc-b556-4965-9aee-09f5318e13ee', // Toko baru (Cashier B)
  ],
  stores: [
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd', // QA Store Alpha Branch 1
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', // QA Store Beta Branch 1
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', // Toko baru (Cashier A)
    '6b1a32fc-b556-4965-9aee-09f5318e13ee', // Toko baru (Cashier B)
  ],
  products: [
    '7a71e852-a364-45e5-a061-8303dca227e0', // Kopi Susu QA Alpha
    '9ebc848b-c944-46ff-83a7-13e88fcc86c2', // Teh Tarik QA Beta
  ],
  transactions: [
    'bd6f8068-9593-49b2-a524-f4c02d934b00', // INV-QA-A-mw82fdwq
  ],
  transactionItems: [
    '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50',
  ],
  stockMovements: [
    '266e550e-62a1-4768-8f38-ddf8594938fd',
    'd20cee5d-5eea-497e-addf-ab2c3f700e75',
    'f36e8d5f-0f98-4af7-a40b-6eb714a9b04e',
  ],
  cashShifts: [
    '26234c14-b1d1-4c59-990a-12e829846b01', // Shift QA Alpha mw82fdwq
  ],
  savedOrders: [
    'b3704c13-7e38-4362-98c5-f37ba81d75c4', // Meja QA 1
  ],
  savedOrderSyncOps: [
    'sync-op-qa-mw82fdwq',
    'sync-op-qa-mw82fdwq-conflict',
    'sync-op-qa-mw82fdwq-del',
  ],
  rpcIdempotency: [
    '664e96a4-6aa7-4708-96a6-5d3b389d650e',
    'd4705480-d3f5-4c80-8217-f6b33ca796bb',
  ],
  storeActivityLog: [
    'cffc5709-7368-4bb4-8041-f45881375131',
  ],
  storeMembers: [
    'd4e857db-d17e-4d56-a4a5-2fcaa5026501',
    '267d0785-d9b5-422f-aaa9-61f3e4e51548',
    '4bcb37c1-3c59-4c47-809e-3e9bf5eac303',
    '502511a9-6912-4ab0-ab1d-53b109e29ee3',
    '349addf5-1be6-41da-a61a-a68f2e44627c',
    'e05f9df6-eb24-489d-9ac1-2df9a160e0b5',
  ],
};

function getApiKeys() {
  const stdout = execFileSync(
    SUPABASE_EXE,
    ['projects', 'api-keys', '--project-ref', EXPECTED_PROJECT_REF, '-o', 'json'],
    { cwd: 'D:\\Etoong', encoding: 'utf8' }
  );
  const jsonMatch = stdout.match(/\[[\s\S]*\]/);
  if (!jsonMatch) throw new Error('Gagal mengambil API keys Supabase CLI');
  const keys = JSON.parse(jsonMatch[0]);
  const anon = keys.find(k => k.name === 'anon' || k.tags === 'publishable')?.api_key;
  const service = keys.find(k => k.name === 'service_role' || k.tags === 'secret')?.api_key;
  if (!anon || !service) throw new Error('Anon atau service_role key tidak ditemukan');
  return { anon, service };
}

export function parseCliJson(stdout) {
  if (typeof stdout !== 'string' || stdout.trim().length === 0) {
    throw new Error('Output Supabase CLI kosong');
  }

  const firstBrace = stdout.indexOf('{');
  const firstBracket = stdout.indexOf('[');
  let jsonText = null;

  if (firstBracket !== -1 && (firstBrace === -1 || firstBracket < firstBrace)) {
    const lastBracket = stdout.lastIndexOf(']');
    if (lastBracket > firstBracket) {
      jsonText = stdout.slice(firstBracket, lastBracket + 1);
    }
  } else if (firstBrace !== -1) {
    const lastBrace = stdout.lastIndexOf('}');
    if (lastBrace > firstBrace) {
      jsonText = stdout.slice(firstBrace, lastBrace + 1);
    }
  }

  if (!jsonText) {
    throw new Error(`Gagal mengekstrak payload JSON dari output Supabase CLI:\n${stdout}`);
  }

  const parsed = JSON.parse(jsonText);
  if (Array.isArray(parsed)) {
    return parsed;
  }
  if (parsed && typeof parsed === 'object' && Array.isArray(parsed.rows)) {
    return parsed.rows;
  }

  throw new Error(`Format respons JSON Supabase CLI tidak valid (wajib Array atau Object dengan properti 'rows'):\n${jsonText}`);
}

export function runRemoteReadOnlySql(sql) {
  try {
    const stdout = execFileSync(
      SUPABASE_EXE,
      ['db', 'query', '--remote', '--read-only', '-o', 'json', sql],
      { cwd: 'D:\\Etoong', encoding: 'utf8' }
    );
    const rows = parseCliJson(stdout);
    if (!Array.isArray(rows)) {
      throw new Error('Parser Supabase CLI tidak mengembalikan array baris data');
    }
    return rows;
  } catch (err) {
    if (err.stdout) {
      try {
        const rows = parseCliJson(err.stdout);
        if (Array.isArray(rows)) return rows;
      } catch {
        // Abaikan parse error dari error stdout, re-throw error asli
      }
    }
    throw err;
  }
}

export function validatePreflightFixtureCounts(c) {
  if (!c || typeof c !== 'object' || Array.isArray(c)) {
    throw new Error('Hasil preflight tidak valid: baris data kosong atau bukan object');
  }

  const REQUIRED_FIELDS = [
    'tx_items',
    'txs',
    'stock_movements',
    'products',
    'activity_log',
    'rpc_idemp',
    'sync_ops',
    'saved_orders',
    'cash_shifts',
    'store_members',
    'stores',
    'org_members',
    'orgs',
    'profiles',
    'auth_users',
  ];

  for (const field of REQUIRED_FIELDS) {
    if (c[field] === undefined || c[field] === null) {
      throw new Error(`Hasil preflight tidak lengkap: kolom '${field}' tidak ditemukan pada data`);
    }
    const val = Number(c[field]);
    if (Number.isNaN(val)) {
      throw new Error(`Hasil preflight tidak valid: nilai kolom '${field}' bukan angka: ${c[field]}`);
    }
  }

  const expected = {
    tx_items: 1,
    txs: 1,
    stock_movements: 3,
    products: 2,
    activity_log: 1,
    rpc_idemp: 2,
    sync_ops: 3,
    saved_orders: 1,
    cash_shifts: 1,
    store_members: 6,
    stores: 4,
    org_members: 4,
    orgs: 4,
    profiles: 4,
    auth_users: 4,
  };

  const mismatches = [];
  for (const [key, expVal] of Object.entries(expected)) {
    const actVal = Number(c[key]);
    if (actVal !== expVal) {
      mismatches.push(`${key}: diharapkan ${expVal}, didapat ${actVal}`);
    }
  }

  if (mismatches.length > 0) {
    throw new Error(`Preflight validation failed: Ketidakcocokan fixture:\n- ${mismatches.join('\n- ')}`);
  }

  return true;
}

export function validateBusinessBaselineCounts(b) {
  if (!b || typeof b !== 'object' || Array.isArray(b)) {
    throw new Error('Baseline data bisnis tidak valid: baris data kosong atau bukan object');
  }

  const REQUIRED_FIELDS = ['orgs', 'stores', 'profiles', 'products', 'txs', 'items'];
  for (const field of REQUIRED_FIELDS) {
    if (b[field] === undefined || b[field] === null) {
      throw new Error(`Baseline data bisnis tidak lengkap: kolom '${field}' tidak ditemukan`);
    }
    const val = Number(b[field]);
    if (Number.isNaN(val)) {
      throw new Error(`Baseline data bisnis tidak valid: nilai kolom '${field}' bukan angka: ${b[field]}`);
    }
  }

  const expected = {
    orgs: 4,
    stores: 4,
    profiles: 4,
    products: 7,
    txs: 2,
    items: 7,
  };

  const mismatches = [];
  for (const [key, expVal] of Object.entries(expected)) {
    const actVal = Number(b[key]);
    if (actVal !== expVal) {
      mismatches.push(`${key}: diharapkan ${expVal}, didapat ${actVal}`);
    }
  }

  if (mismatches.length > 0) {
    throw new Error(`Preflight validation failed: Ketidakcocokan baseline bisnis:\n- ${mismatches.join('\n- ')}`);
  }

  return true;
}

export async function runPreflightAudit() {
  console.log('=== PREFLIGHT AUDIT: VERIFIKASI HOSTED FIXTURES (READ-ONLY) ===');
  console.log('Target Ref:', EXPECTED_PROJECT_REF);
  console.log('Run ID:    ', EXPECTED_RUN_ID);

  const sqlCheck = `
    SELECT
      (SELECT count(*) FROM public.transaction_items WHERE id = '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50') as tx_items,
      (SELECT count(*) FROM public.transactions WHERE id = 'bd6f8068-9593-49b2-a524-f4c02d934b00') as txs,
      (SELECT count(*) FROM public.stock_movements WHERE id IN ('266e550e-62a1-4768-8f38-ddf8594938fd', 'd20cee5d-5eea-497e-addf-ab2c3f700e75', 'f36e8d5f-0f98-4af7-a40b-6eb714a9b04e')) as stock_movements,
      (SELECT count(*) FROM public.products WHERE id IN ('7a71e852-a364-45e5-a061-8303dca227e0', '9ebc848b-c944-46ff-83a7-13e88fcc86c2')) as products,
      (SELECT count(*) FROM public.store_activity_log WHERE id = 'cffc5709-7368-4bb4-8041-f45881375131') as activity_log,
      (SELECT count(*) FROM public.rpc_idempotency WHERE id IN ('664e96a4-6aa7-4708-96a6-5d3b389d650e', 'd4705480-d3f5-4c80-8217-f6b33ca796bb')) as rpc_idemp,
      (SELECT count(*) FROM public.saved_order_sync_operations WHERE store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd' AND operation_id IN ('sync-op-qa-mw82fdwq', 'sync-op-qa-mw82fdwq-conflict', 'sync-op-qa-mw82fdwq-del')) as sync_ops,
      (SELECT count(*) FROM public.saved_orders WHERE id = 'b3704c13-7e38-4362-98c5-f37ba81d75c4') as saved_orders,
      (SELECT count(*) FROM public.cash_shifts WHERE id = '26234c14-b1d1-4c59-990a-12e829846b01') as cash_shifts,
      (SELECT count(*) FROM public.store_members WHERE id IN ('d4e857db-d17e-4d56-a4a5-2fcaa5026501', '267d0785-d9b5-422f-aaa9-61f3e4e51548', '4bcb37c1-3c59-4c47-809e-3e9bf5eac303', '502511a9-6912-4ab0-ab1d-53b109e29ee3', '349addf5-1be6-41da-a61a-a68f2e44627c', 'e05f9df6-eb24-489d-9ac1-2df9a160e0b5')) as store_members,
      (SELECT count(*) FROM public.stores WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as stores,
      (SELECT count(*) FROM public.organization_members WHERE organization_id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as org_members,
      (SELECT count(*) FROM public.organizations WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as orgs,
      (SELECT count(*) FROM public.profiles WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as profiles,
      (SELECT count(*) FROM auth.users WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as auth_users;
  `;

  const rows = runRemoteReadOnlySql(sqlCheck);
  if (!Array.isArray(rows) || rows.length === 0) {
    throw new Error('Preflight validation failed: Query fixture check tidak mengembalikan baris data');
  }

  const c = rows[0];
  validatePreflightFixtureCounts(c);

  console.log('Hasil preflight hosted exact match:');
  console.log(`- Transaction Items: ${c.tx_items} / 1`);
  console.log(`- Transactions:      ${c.txs} / 1`);
  console.log(`- Stock Movements:   ${c.stock_movements} / 3`);
  console.log(`- Products:          ${c.products} / 2`);
  console.log(`- Activity Log:      ${c.activity_log} / 1`);
  console.log(`- RPC Idempotency:   ${c.rpc_idemp} / 2`);
  console.log(`- Saved Order Sync:  ${c.sync_ops} / 3`);
  console.log(`- Saved Orders:      ${c.saved_orders} / 1`);
  console.log(`- Cash Shifts:       ${c.cash_shifts} / 1`);
  console.log(`- Store Members:     ${c.store_members} / 6`);
  console.log(`- Stores:            ${c.stores} / 4`);
  console.log(`- Org Members:       ${c.org_members} / 4`);
  console.log(`- Organizations:     ${c.orgs} / 4`);
  console.log(`- Profiles:          ${c.profiles} / 4`);
  console.log(`- Auth Users:        ${c.auth_users} / 4`);

  // Verifikasi baseline bisnis asli
  const qaUsersList = ALLOWLIST.authUsers.map(id => `'${id}'`).join(', ');
  const sqlBizBaseline = `
    SELECT
      (SELECT count(*) FROM public.organizations WHERE id NOT IN (${qaUsersList})) as orgs,
      (SELECT count(*) FROM public.stores WHERE id NOT IN (${qaUsersList})) as stores,
      (SELECT count(*) FROM public.profiles WHERE id NOT IN (${qaUsersList})) as profiles,
      (SELECT count(*) FROM public.products WHERE store_id NOT IN (${qaUsersList})) as products,
      (SELECT count(*) FROM public.transactions WHERE store_id NOT IN (${qaUsersList})) as txs,
      (SELECT count(*) FROM public.transaction_items WHERE transaction_id IN (SELECT id FROM public.transactions WHERE store_id NOT IN (${qaUsersList}))) as items;
  `;
  const bizRows = runRemoteReadOnlySql(sqlBizBaseline);
  if (!Array.isArray(bizRows) || bizRows.length === 0) {
    throw new Error('Preflight validation failed: Query baseline bisnis tidak mengembalikan baris data');
  }

  const b = bizRows[0];
  validateBusinessBaselineCounts(b);

  console.log('\nVerifikasi data bisnis asli (baseline):');
  console.log(`- Organizations: ${b.orgs} (harapan: 4)`);
  console.log(`- Stores:        ${b.stores} (harapan: 4)`);
  console.log(`- Profiles:      ${b.profiles} (harapan: 4)`);
  console.log(`- Products:      ${b.products} (harapan: 7)`);
  console.log(`- Transactions:  ${b.txs} (harapan: 2)`);
  console.log(`- Tx Items:      ${b.items} (harapan: 7)`);

  console.log('\n[PASS] Seluruh verifikasi preflight berhasil 100%.');
}

async function main() {
  const args = process.argv.slice(2);
  const isExecute = args.includes('--execute');
  const approvalArg = args.find(a => a.startsWith('--approval-id='));
  const approvalId = approvalArg ? approvalArg.split('=')[1] : null;

  console.log('===============================================================');
  console.log('ETOONG HOSTED QA FIXTURE CLEANUP RUNNER');
  console.log('===============================================================');

  // Preflight read-only check runs in ALL modes
  await runPreflightAudit();

  if (!isExecute) {
    console.log('\n---------------------------------------------------------------');
    console.log('[DRY-RUN MODE] Tidak ada mutasi yang dijalankan ke remote database.');
    console.log('Untuk mengeksekusi penghapusan, dibutuhkan persetujuan Product Owner:');
    console.log('  node cleanup_hosted_qa_fixtures.mjs --execute --approval-id=APPROVAL_5');
    console.log('---------------------------------------------------------------');
    return;
  }

  // Guard: Required Approval
  if (approvalId !== 'APPROVAL_5') {
    console.error('\n[DITOLAK] Flag --execute wajib menyertakan --approval-id=APPROVAL_5');
    console.error('PENTING: Flag --approval-id=APPROVAL_5 adalah programmatic latch, BUKAN pengganti persetujuan resmi Product Owner.');
    console.error('Eksekusi hanya boleh dijalankan setelah Product Owner memberikan persetujuan eksplisit.');
    process.exit(1);
  }

  console.log('\n[APPROVAL #5 TERDETEKSI] Menjalankan eksekusi cleanup berurutan...');
  console.log('Catatan Keamanan: Tidak menggunakan generic SQL-execution RPC, tidak membypass konfirmasi CLI (--yes tidak dipakai), dan credentials tidak dicetak.');
  const { service } = getApiKeys();

  // 1. Eksekusi Transactional Database Cleanup
  console.log('\n1. Menjalankan transactional cleanup SQL di schema public...');
  const sqlFile = path.join(__dirname, 'cleanup_qa_fixtures_mw82fdwq.sql');

  // Catatan: eksekusi remote SQL melalui Supabase CLI menggunakan -f (bukan raw arg, tanpa --yes)
  try {
    execFileSync(
      SUPABASE_EXE,
      ['db', 'query', '--remote', '-f', sqlFile],
      { cwd: 'D:\\Etoong', encoding: 'utf8', stdio: 'inherit' }
    );
    console.log('   SQL public schema cleanup berhasil dieksekusi.');
  } catch (err) {
    console.error('   Gagal mengeksekusi SQL cleanup. Database transaction di-rollback otomatis.');
    throw err;
  }

  // Verifikasi intermediate: pastikan public schema sudah bersih sebelum menyentuh GoTrue Admin API
  console.log('   Memverifikasi schema public sebelum memanggil GoTrue Admin API...');
  const intermediateCheck = runRemoteReadOnlySql(`
    SELECT
      (SELECT count(*) FROM public.organizations WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as orgs,
      (SELECT count(*) FROM public.profiles WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as profiles;
  `);
  if (!Array.isArray(intermediateCheck) || intermediateCheck.length === 0) {
    throw new Error('ABORT: Intermediate check tidak mengembalikan baris data. GoTrue Admin API TIDAK DIPANGGIL.');
  }
  const im = intermediateCheck[0];
  if (!im || typeof im !== 'object') {
    throw new Error('ABORT: Data intermediate check tidak valid. GoTrue Admin API TIDAK DIPANGGIL.');
  }
  if (Number(im.orgs) !== 0 || Number(im.profiles) !== 0) {
    throw new Error('ABORT: Schema public belum sepenuhnya bersih setelah eksekusi SQL. GoTrue Admin API TIDAK DIPANGGIL.');
  }
  console.log('   Schema public terverifikasi bersih 100%. Melanjutkan ke GoTrue Admin API.');

  // 2. Eksekusi GoTrue Admin API Deletion (Setelah DB Transaction COMMIT Terverifikasi)
  console.log('\n2. Menghapus 4 akun dummy di GoTrue Admin API...');
  for (const uid of ALLOWLIST.authUsers) {
    const res = await fetch(`${BASE_URL}/auth/v1/admin/users/${uid}`, {
      method: 'DELETE',
      headers: {
        apikey: service,
        Authorization: `Bearer ${service}`,
      },
    });
    if (!res.ok) {
      const errText = await res.text();
      throw new Error(`Gagal menghapus auth user ${uid}: ${res.status} ${errText}`);
    }
    console.log(`   Akun auth ${uid} berhasil dihapus.`);
  }

  // 3. Post-cleanup verification
  console.log('\n3. Menjalankan verifikasi post-cleanup...');
  const postCheck = runRemoteReadOnlySql(`
    SELECT
      (SELECT count(*) FROM public.transaction_items WHERE id = '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50') as tx_items,
      (SELECT count(*) FROM public.transactions WHERE id = 'bd6f8068-9593-49b2-a524-f4c02d934b00') as txs,
      (SELECT count(*) FROM public.products WHERE id IN ('7a71e852-a364-45e5-a061-8303dca227e0', '9ebc848b-c944-46ff-83a7-13e88fcc86c2')) as products,
      (SELECT count(*) FROM public.stores WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as stores,
      (SELECT count(*) FROM public.organizations WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as orgs,
      (SELECT count(*) FROM auth.users WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee')) as auth_users;
  `);

  if (!Array.isArray(postCheck) || postCheck.length === 0) {
    throw new Error('Post-cleanup verification failed: Query tidak mengembalikan baris data');
  }

  const p = postCheck[0];
  if (!p || typeof p !== 'object') {
    throw new Error('Post-cleanup verification failed: Format data baris tidak valid');
  }

  const allZero =
    Number(p.tx_items) === 0 &&
    Number(p.txs) === 0 &&
    Number(p.products) === 0 &&
    Number(p.stores) === 0 &&
    Number(p.orgs) === 0 &&
    Number(p.auth_users) === 0;

  if (!allZero) {
    throw new Error(`Post-cleanup verification failed: Masih ada record fixture yang tersisa! ${JSON.stringify(p)}`);
  }

  console.log('\n[SELESAI] Seluruh fixture QA mw82fdwq berhasil dihapus.');
  console.log('Database remote telah kembali bersih 100% ke kondisi produksi.');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main().catch(err => {
    console.error('\n[ERROR]', err.message);
    process.exit(1);
  });
}
