#!/usr/bin/env node
// Pembersih akun tak terverifikasi (P-02). Selalu mode kering kecuali
// `--apply` diberikan bersamaan dengan APPROVE_DELETE_UNVERIFIED=1.
//
// Kandidat dibaca ulang dari RPC `list_stale_unverified_accounts` tepat sebelum
// setiap penghapusan, sehingga akun yang sudah tidak memenuhi kriteria tidak
// ikut terhapus. Log hanya memuat id dan jumlah, bukan email.

const SUPABASE_URL = process.env.SUPABASE_URL;
const SERVICE_ROLE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY;

function fail(message) {
  console.error(`GAGAL: ${message}`);
  process.exit(1);
}

const args = process.argv.slice(2);
const apply = args.includes('--apply');
const minAgeArg = args.find((arg) => arg.startsWith('--min-age-days='));
const minAgeDays = minAgeArg ? Number(minAgeArg.split('=')[1]) : 7;

if (!SUPABASE_URL || !SERVICE_ROLE_KEY) {
  fail('SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY wajib diisi di environment.');
}
if (!Number.isInteger(minAgeDays) || minAgeDays < 1) {
  fail('--min-age-days harus bilangan bulat minimal 1.');
}
if (apply && process.env.APPROVE_DELETE_UNVERIFIED !== '1') {
  fail(
    'Penghapusan butuh persetujuan. Jalankan tanpa --apply untuk mode kering, ' +
      'atau set APPROVE_DELETE_UNVERIFIED=1 bila sudah disetujui.',
  );
}

const headers = {
  apikey: SERVICE_ROLE_KEY,
  Authorization: `Bearer ${SERVICE_ROLE_KEY}`,
  'Content-Type': 'application/json',
};

async function fetchCandidates() {
  const response = await fetch(
    `${SUPABASE_URL}/rest/v1/rpc/list_stale_unverified_accounts`,
    {
      method: 'POST',
      headers,
      body: JSON.stringify({ p_min_age_days: minAgeDays }),
    },
  );
  if (!response.ok) {
    fail(`RPC kandidat menolak permintaan (${response.status}).`);
  }
  const rows = await response.json();
  if (!Array.isArray(rows)) fail('RPC kandidat tidak mengembalikan daftar.');
  return rows;
}

async function deleteUser(userId) {
  const response = await fetch(
    `${SUPABASE_URL}/auth/v1/admin/users/${userId}`,
    { method: 'DELETE', headers },
  );
  return response;
}

async function main() {
  const candidates = await fetchCandidates();
  console.log(`Mode: ${apply ? 'hapus' : 'kering'}`);
  console.log(`Umur minimal: ${minAgeDays} hari`);
  console.log(`Kandidat: ${candidates.length}`);

  if (!apply) {
    for (const row of candidates) {
      const age = row.created_at ? ` sejak ${row.created_at}` : '';
      console.log(`- ${row.user_id}${age}`);
    }
    console.log('Tidak ada yang dihapus. Jalankan dengan --apply untuk menghapus.');
    return;
  }

  let deleted = 0;
  let skipped = 0;
  for (const candidate of candidates) {
    const fresh = await fetchCandidates();
    if (!fresh.some((row) => row.user_id === candidate.user_id)) {
      skipped += 1;
      console.log(`- ${candidate.user_id} dilewati, tidak lagi memenuhi kriteria`);
      continue;
    }
    const response = await deleteUser(candidate.user_id);
    if (!response.ok) {
      console.log(
        `Selesai sebagian: ${deleted} dihapus, ${skipped} dilewati, ` +
          `berhenti pada ${candidate.user_id} (${response.status}).`,
      );
      process.exit(1);
    }
    deleted += 1;
    console.log(`- ${candidate.user_id} dihapus`);
  }
  console.log(`Selesai: ${deleted} dihapus, ${skipped} dilewati.`);
}

main().catch((error) => fail(error instanceof Error ? error.message : 'galat tak dikenal'));