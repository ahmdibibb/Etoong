# Paket Review `db push` — PK-01 (M2D)

Status: **deployed ke Etoong Dev** pada 15 November 2026 setelah Gate 0-3 dan
approval push eksplisit. Status ini bukan `device tested`, `UAT passed`, atau
`production ready`.

## 1. Berkas migration

| Berkas | Baris | SHA-256 |
|---|---|---|
| `supabase/migrations/20261114000000_phase2_10_shift_correction_and_expense_source.sql` | 2001 | `223e8884213bbd8bc5ab9ed8a862ae92cf73adf2ade95d5c81ae87c85b67ba79` |

Hanya satu migration baru. Tidak ada migration historis yang diubah. Migration
bersifat forward-only dan additive; `complete_fresh_setup.sql` sudah
diregenerasi `build:fresh` (ikut berubah di working tree).

## 2. Objek yang dibuat atau diubah

Kolom dan indeks baru:

- `cash_shifts.prior_shift_void_cash INTEGER NOT NULL DEFAULT 0` + check ≥ 0.
- `transactions.void_shift_id UUID` (FK `cash_shifts` `ON DELETE SET NULL`) +
  index parsial `idx_transactions_void_shift`.
- `daily_expenses.fund_source TEXT NOT NULL DEFAULT 'non_drawer'` + check
  `drawer|non_drawer`, `fund_source_note` + check maksimal 100 karakter,
  `shift_id`, `register_id`, `cash_movement_id`.
- `cash_shift_movements.expense_id UUID` + unique parsial
  `(expense_id, movement_type)`.

Fungsi baru:

- `guard_closed_cash_shift` + trigger `trg_guard_closed_cash_shift`
  (BEFORE UPDATE `cash_shifts`) — menolak perubahan snapshot tertutup `0A000`.
- `resolve_correction_shift` — memilih "shift terakhir" untuk koreksi.
- `resolve_expense_shift` — memilih shift terbuka khusus pengeluaran tanpa
  fallback ke shift tertutup.
- `cash_shift_post_close_corrections`, `cash_shift_summary_payload`.
- `guard_expense_fund_source` + trigger pada `daily_expenses` (BEFORE INSERT).
- `guard_expense_drawer_refund` + trigger pada `daily_expenses` (BEFORE DELETE).
- `record_expense_v1` — RPC pengeluaran idempoten enam parameter; parameter
  catatan sumber default NULL menjaga kompatibilitas pemanggil lima parameter.

Fungsi yang **diganti definisinya**:

- `get_active_cash_shift_v2` — pengguna tanpa hak hanya menerima 8 kunci
  identitas; pemilik shift / `reports.view` / `shift.manage` menerima payload
  lengkap termasuk `expected_cash`, `prior_shift_void_cash`, dan koreksi.
- `get_cash_shift_summary_v2` — melempar `42501` bila tidak berhak.
- `close_cash_shift_v2` — ikut membekukan `prior_shift_void_cash`.
- `get_shift_ledger_reconciliation` — koreksi setelah tutup dipisah dari
  pembandingan snapshot.
- `void_transaction` — mengisi `void_shift_id` sesuai aturan "shift terakhir".
- `ledger_record_sale_void`, `ledger_record_expense`, `ledger_on_expense` —
  membawa `void_shift_id`, `fund_source`, `fund_source_note`, dan atribusi
  register/shift pengeluaran dalam metadata. Kolom register/shift ledger
  pengeluaran tetap NULL.
- `get_financial_report`, `get_financial_day_summary` — menambah
  `drawer_expenses`, `non_drawer_expenses`, `cash_remaining`, `fund_source`,
  `fund_source_note`, dan atribusi per item. Filter register/shift memuat
  pengeluaran yang tercatat pada dimensi tersebut. `get_daily_summaries`
  tidak diubah.

Tidak ada policy RLS baru atau perubahan grant tabel. Grant `EXECUTE` untuk
`authenticated` hanya pada `record_expense_v1`, `close_cash_shift_v2`,
`get_financial_report`, dan `get_financial_day_summary`; helper internal
dicabut dari semua role.

## 3. Dampak ke data existing

- Baris `daily_expenses` lama otomatis `fund_source = 'non_drawer'`, tanpa
  atribusi shift/register; kas laci historis tidak diubah dan tidak dihitung
  ulang. Baris ini tidak ikut saat filter register/shift aktif.
- `cash_shifts.prior_shift_void_cash` lama = 0; `transactions.void_shift_id`
  lama = NULL. Snapshot shift tertutup yang ada tidak berubah.
- Tidak ada backfill ledger. Entri ledger lama tetap seperti adanya.
- Perubahan perilaku setelah push:
  - plain INSERT ke `daily_expenses` untuk kedua sumber ditolak (`42501`);
    semua pengeluaran baru wajib melalui `record_expense_v1`;
  - semua sumber wajib shift terbuka. Shift milik pelaku dipilih lebih dulu;
    satu-satunya shift terbuka di toko dapat dipakai oleh pemegang
    `shift.manage`; tanpa shift atau dengan beberapa kandidat ditolak;
  - DELETE pengeluaran `drawer` membuat kas masuk pembalik pada shift asal
    bila masih terbuka atau shift terbuka hasil resolusi; tanpa shift terbuka
    ditolak. Pelaku wajib pemilik shift tujuan atau memiliki `shift.manage`.
    DELETE `non_drawer` tidak membuat kas masuk;
  - UPDATE pada shift tertutup ditolak `0A000`;
  - `get_active_cash_shift_v2` tetap mengirim 8 kunci seperti sebelumnya untuk
    pengguna tanpa hak. Pengguna berhak menerima kunci tambahan sebagai
    superset; klien lama tetap kompatibel.
- Volume data hosted saat ini kecil (baseline: 3 transaksi, 1 shift, 1
  movement, 1 pengeluaran, 10 entri ledger), tetapi tetap dihitung ulang di
  preflight.

## 4. Bukti test lokal

Source final 14 November 2026:

- `flutter analyze`: 0 isu.
- `flutter test`: 484/484 lulus (baseline sebelum PK-01: 434/434).
- `test/features/cash_shift/cash_shift_screen_test.dart`: 17/17; mencakup
  4 viewport × text scale 1.0/1.5/2.0.
- Test Rekap Kas mencakup kedua sumber, catatan sumber, Kasir tanpa shift,
  invalidasi ringkasan/riwayat shift, Rekap Kas khusus pengeluaran, dan layout
  HP/tablet portrait/landscape pada text scale 1.0/1.5/2.0.
- `npm --prefix supabase/tests run test:pglite`: 203/203 lulus, 0 gagal.
- `node --test phase2_shift_correction.test.mjs`: 23/23 lulus, termasuk cek
  pemilik shift tujuan saat pengembalian kas pengeluaran laci.
- `build:fresh`: 38 file sumber, 33 tabel, 132 fungsi.
- `smoke:fresh`: lulus.
- `tool/verify.sh` melalui Git Bash: lulus; redaction guard OK.

Test PGlite menjalankan migration pada database kosong dengan data seed.
Sebelum Fase B, migration hanya diuji pada database kosong dengan data seed dan
belum pernah diterapkan ke data hosted nyata. Target `Etoong Dev` adalah
database uji dengan data kecil. Uji pada salinan data tidak diwajibkan dan
risikonya diterima PO; backup dan dry-run tetap dijalankan sebelum push.

## 5. Rencana Fase B

Fase B hanya dimulai setelah PO menulis **"approve Fase B"**:

1. **Gate 0, lokal:** cocokkan SHA-256 migration dengan paket review, pastikan
   migration tidak berubah sejak laporan Fase A, lalu jalankan ulang gate lokal.
2. **Gate 1, target dan state (read-only):** konfirmasi project reference
   `Etoong Dev`; remote 22 versi dengan latest `20261113000100`; lokal 23 versi
   dan selisih hanya `20261114000000`; jalankan preflight bagian 6 dan catat
   baseline row count semua tabel.
3. **Gate 2, backup:** backup schema dan data ke
   `D:\Etoong-db-backups\<timestamp>_pra_M2D`, plus manifest row count dan
   checksum. Verifikasi checksum dan row count terhadap baseline. Backup lama
   tetap disimpan.
4. **Gate 3, dry-run (read-only):** `supabase db push --dry-run --remote`
   harus memuat tepat satu migration, yaitu `20261114000000`; bandingkan objek
   dengan bagian 2.
5. **Berhenti dan tunggu "approve push".** Jangan push tanpa approval kedua.
6. **Push:** `supabase db push --remote --yes`, tepat satu migration.
7. **Verifikasi pasca-push (read-only):**
   - migration history = 23 versi, latest `20261114000000`;
   - kolom, index, fungsi, dan trigger bagian 2 ada;
   - RLS `daily_expenses` dan grant tabel tidak berubah dari baseline;
   - `record_expense_v1` menjadi satu-satunya pintu insert kedua sumber;
   - kedua sumber ditolak tanpa shift terbuka;
   - shift tertutup menolak UPDATE `0A000`;
   - `get_cash_shift_summary_v2` mengembalikan `42501` untuk non-member;
   - row count tabel lain tidak berubah.
8. **Smoke baca:** jalankan hanya bila kredensial uji hosted sudah tersedia
   pada skrip yang ada; bila tidak, cukup verifikasi katalog. Smoke tulis
   bersifat opsional dan hanya setelah approval ketiga **"approve smoke tulis"**
   karena ledger append-only.

## 6. Preflight read-only (jalankan sebelum push)

```sql
-- Objek baru harus BELUM ada (harus false)
SELECT EXISTS (
  SELECT 1 FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'daily_expenses'
    AND column_name = 'fund_source'
) AS fund_source_ada;

-- Volume dan anomali data
SELECT
  (SELECT count(*) FROM public.transactions)         AS transactions,
  (SELECT count(*) FROM public.daily_expenses)       AS expenses,
  (SELECT count(*) FROM public.cash_shift_movements) AS cash_movements,
  (SELECT count(*) FROM public.cash_shifts)          AS cash_shifts,
  (SELECT count(*) FROM public.transactions WHERE shift_id IS NULL) AS tx_tanpa_shift;

SELECT count(*) AS expense_negatif FROM public.daily_expenses WHERE amount < 0;
SELECT count(*) AS shift_tutup_tanpa_expected
FROM public.cash_shifts WHERE status = 'closed' AND expected_cash IS NULL;
```

## 7. Rollback dan pemulihan

- Migration berjalan per berkas dalam transaksi; kegagalan membatalkan berkas.
- Bila verifikasi pasca-push gagal, jangan `db reset` dan jangan `migration
  repair`. Pulihkan dari backup langkah 5.1 atau buat migration forward-fix.
- Jangan menghapus baris `financial_ledger_entries` manual.

## 8. Risiko dan hal yang belum diverifikasi

- **RLS dan grant hosted belum diuji.** Baseline test lokal tidak menjalankan
  RLS `daily_expenses`; migration ini tidak menambah policy.
- Pagar semua insert pengeluaran memakai **trigger + GUC lokal
  `etoong.expense_rpc`**, bukan policy. GUC hanya diaktifkan lokal oleh RPC;
  test trigger tingkat rendah memakainya sebagai fixture dengan komentar.
  Policy INSERT lama di hosted **tidak diubah** oleh migration ini.
- **Konkurensi belum diuji**: void, close, dan record expense bersamaan dengan
  beberapa koneksi hanya dianalisis lewat advisory lock, bukan diuji hosted.
- Trigger `guard_expense_drawer_refund` memakai `auth.uid()`; hapus
  administratif tanpa sesi tidak membuat movement kas. Pengembalian laci
  gagal bila tidak ada shift terbuka yang sah.
- Baris pengeluaran lama tetap `non_drawer`, jadi kas laci historis tidak
  berubah. Ini keputusan sadar, bukan bug.
- Setelah push, insert langsung pengeluaran dari klien lama ditolak. Aplikasi
  versi baru wajib terpasang sebelum atau bersamaan dengan push.
- `get_active_cash_shift_v2` tetap mengirim 8 kunci lama kepada pengguna tanpa
  hak. Pengguna berhak menerima kunci tambahan sebagai superset; klien lama
  tidak rusak.
- Belum ada `device tested`, UAT, printer, uji konkurensi hosted, atau smoke
  JWT/RLS M2D dengan kredensial pengguna uji.

## 9. Hasil eksekusi Fase B, 15 November 2026

Target: `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg`.

| Tahap | Status | Bukti |
|---|---|---|
| Gate 0, lokal | PASS | SHA-256 `223e8884213bbd8bc5ab9ed8a862ae92cf73adf2ade95d5c81ae87c85b67ba79`, 2001 baris; analyze 0 isu; Flutter 484/484; PGlite 203/203; fresh 33 tabel/132 fungsi; smoke dan verify lulus. |
| Gate 1, target dan state | PASS | Remote 22 versi, latest `20261113000100`; lokal 23; selisih hanya `20261114000000`; objek baru belum ada; anomali preflight 0; baseline 33 tabel tercatat. |
| Gate 2, backup | PASS | `D:\Etoong-db-backups\20261114_002908_pra_M2D`; 212/212 checksum valid; row count 33/33 cocok; validasi encoding, row count, dan JSON 0 masalah. |
| Gate 3, dry-run | PASS | Tepat satu migration: `20261114000000_phase2_10_shift_correction_and_expense_source.sql`. |
| Push | PASS | `supabase db push --remote --yes` menerapkan tepat satu migration dan melaporkan `Finished supabase db push`. |
| History pasca-push | PASS | Local dan remote 23/23, latest `20261114000000`, mismatch 0. |
| Objek dan trigger | PASS | 8 kolom, 2 indeks, constraint, dan 18 fungsi sesuai paket; tiga trigger baru enabled `O`. |
| RLS, policy, dan grant | PASS | RLS `daily_expenses` tetap enabled/non-forced; empat policy tidak berubah; grant tabel untuk `anon`, `authenticated`, dan `service_role` tetap kosong. |
| EXECUTE fungsi | PASS | `authenticated` mendapat fungsi publik yang tercatat; `anon` tidak. Helper internal tidak executable oleh `anon` maupun `authenticated`. |
| Integritas data | PASS | Row count seluruh 33 tabel tidak berubah; satu pengeluaran lama menjadi `non_drawer` tanpa atribusi M2D; satu shift mendapat default koreksi 0; tiga transaksi lama tetap `void_shift_id = NULL`. |
| Smoke baca RPC | DILEWATI | Tidak ada kredensial pengguna uji hosted yang tersedia di skrip existing; verifikasi memakai katalog dan query read-only. |
| Smoke tulis | DILEWATI | Belum ada approval ketiga **"approve smoke tulis"**. Tidak ada data permanen baru dari smoke M2D. |
