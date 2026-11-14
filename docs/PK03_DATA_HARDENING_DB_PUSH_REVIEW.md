# Paket Review `db push` — PK-03 Hardening Data H1

Status: **implemented** dan **verified locally** pada 15 November 2026.
Migration belum diterapkan ke hosted. Fase B hanya boleh dimulai setelah PO
menulis **"approve Fase B"**; push membutuhkan approval terpisah
**"approve push"**.

## 1. Berkas migration

| Berkas | Baris | SHA-256 |
|---|---:|---|
| `supabase/migrations/20261115000000_phase2_11_data_hardening.sql` | 400 | `d819f9bc9d5e3a1725cda221b49ac57cb87931628dbb98c6d03fa4f2bb4bb5a0` |

Tepat satu migration baru. Migration PK-01
`20261114000000_phase2_10_shift_correction_and_expense_source.sql` dan seluruh
migration historis tidak diubah. `complete_fresh_setup.sql` diregenerasi dari
39 sumber.

## 2. Lingkup perubahan

Delapan tabel hardening:

- `employees`
- `stock_opname_sessions`
- `stock_opname_items`
- `attendance_records`
- `transactions`
- `transaction_items`
- `cash_shifts`
- `cash_shift_movements`

Migration:

1. Menghapus seluruh policy SELECT/INSERT/UPDATE/DELETE/ALL pada delapan tabel
   melalui iterasi `pg_policies` berdasarkan tabel dan perintah, bukan nama.
2. Mereset grant `PUBLIC`, `anon`, dan `authenticated`. Grant `service_role`
   sengaja tidak diubah.
3. Membuat sembilan policy bernama `PK03 ...` dan memberi
   `authenticated` hak minimum.
4. Mengganti `get_daily_summaries(INTEGER)` menjadi `SECURITY DEFINER` dengan
   pemeriksaan izin eksplisit.

Tidak ada tabel, kolom, indeks, constraint, trigger, atau baris bisnis baru.

## 3. Kontrak akses final

### S-01 — karyawan

- `employees.pin_hash` tidak memiliki SELECT atau UPDATE grant bagi role API.
- `authenticated` hanya boleh SELECT `id`, `name`, `is_active`, `created_at`,
  `store_id`, dan `organization_id`.
- UPDATE klien hanya untuk `name` dan `is_active`, tetap dibatasi
  `attendance.manage` dan scope organisasi/cabang.
- `create_employee`, `set_employee_pin`, `verify_employee_pin`, dan alur
  absensi tetap bekerja melalui RPC `SECURITY DEFINER`.

### S-02 dan S-03 — opname dan absensi

- `stock_opname_sessions`, `stock_opname_items`, dan `attendance_records`
  read-only bagi klien.
- INSERT/UPDATE/DELETE langsung dicabut; mutasi hanya melalui RPC yang ada.
- Verifikasi PIN absensi dan pembatasan percobaan tetap di luar lingkup PK-03
  dan dikerjakan pada PK-06a.

### S-04 — transaksi dan ringkasan

- `reports.view`: seluruh transaksi dan item transaksi dalam cabang.
- Tanpa `reports.view`: hanya transaksi sendiri pada hari Jakarta berjalan.
  Role tanpa `pos.sell` tetap mendapat nol baris.
- `get_daily_summaries`: `reports.view` mendapat angka cabang termasuk
  pengeluaran; `pos.sell` tanpa izin laporan hanya transaksi sendiri hari ini
  dengan pengeluaran 0; role lain ditolak `42501` / `Akses ditolak`.
- Layar Riwayat Transaksi tanpa `reports.view` menampilkan
  `Anda hanya melihat transaksi Anda hari ini` dan tidak menawarkan filter
  tanggal.

### S-11 — shift

- Kasir hanya membaca shift dan movement miliknya.
- `reports.view` atau `shift.manage` membaca seluruh shift dan movement dalam
  cabang.
- RPC buka, ringkasan, movement, dan tutup shift tetap berfungsi.

## 4. Dampak ke data dan kompatibilitas

- Tidak ada rewrite atau backfill data.
- Klien yang memakai `SELECT *` pada `employees` akan ditolak karena
  `pin_hash` tidak memiliki grant. Flutter aktif sudah memakai daftar kolom
  eksplisit.
- Klien lama yang menulis tabel opname atau absensi langsung akan ditolak.
  Flutter aktif memakai RPC untuk seluruh mutasi tersebut.
- Query transaksi langsung tetap berjalan, tetapi hasilnya mengikuti policy
  baru.
- Pengguna `reports.view` mempertahankan perilaku laporan lama.
- `service_role` tetap dapat menjalankan tugas administratif.

## 5. Bukti Fase A lokal

- Test merah awal PK-03: **0/7 lulus, 7/7 gagal**, membuktikan S-01, S-02,
  S-03, S-04, S-11, drift policy/grant, dan migration yang belum ada.
- Test PK-03 final: **7/7 lulus**, termasuk replay migration.
- Suite Phase 2: **132/132 lulus**.
- Test Riwayat Transaksi: **14/14 lulus**, meliputi HP/tablet,
  portrait/landscape, text scale 1.0/1.5/2.0.
- Test Shift Kasir: **19/19 lulus**, termasuk riwayat pendek/kosong Kasir dan
  matriks layout yang sama.
- `build:fresh`: 39 sumber, 33 tabel, 132 fungsi; assertion policy, grant,
  `pin_hash`, direct-write, dan `SECURITY DEFINER` PK-03 lulus.

Angka gate penuh Flutter/PGlite/smoke/verify dicatat setelah seluruh gate Fase A
selesai pada bagian 9.

## 6. Rencana Fase B

1. **Gate 0 — lokal:** cocokkan hash migration dengan bagian 1, pastikan hanya
   satu migration baru, lalu jalankan ulang seluruh gate Fase A.
2. **Gate 1 — target dan state, read-only:** konfirmasi target `Etoong Dev`;
   hosted tetap 23 migration dengan latest `20261114000000`; lokal 24 dan
   selisih hanya `20261115000000`. Jalankan preflight bagian 7.
3. **Gate 2 — backup:** buat backup schema/data baru beserta manifest row count
   dan checksum. Jangan menimpa backup lama.
4. **Gate 3 — dry-run, read-only:** `supabase db push --dry-run --remote` harus
   memuat tepat satu migration PK-03.
5. **Berhenti dan tunggu "approve push".**
6. **Push:** `supabase db push --remote --yes`, tepat satu migration.
7. **Verifikasi pasca-push, read-only:** history 24/24; policy/grant/fungsi
   sesuai bagian 3; row count seluruh tabel tidak berubah.
8. **Smoke autentikasi:** hanya bila kredensial pengguna uji yang sesuai
   tersedia. Jangan membuat atau mengubah data hosted tanpa approval tambahan.

## 7. Preflight read-only sebelum push

```sql
-- Policy existing yang akan diganti.
SELECT tablename, policyname, cmd, roles, permissive, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'employees', 'stock_opname_sessions', 'stock_opname_items',
    'attendance_records', 'transactions', 'transaction_items',
    'cash_shifts', 'cash_shift_movements'
  )
ORDER BY tablename, cmd, policyname;

-- Grant tabel dan kolom existing.
SELECT grantee, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name IN (
    'employees', 'stock_opname_sessions', 'stock_opname_items',
    'attendance_records', 'transactions', 'transaction_items',
    'cash_shifts', 'cash_shift_movements'
  )
ORDER BY table_name, grantee, privilege_type;

SELECT grantee, table_name, column_name, privilege_type
FROM information_schema.role_column_grants
WHERE table_schema = 'public'
  AND table_name = 'employees'
ORDER BY grantee, column_name, privilege_type;

-- Definisi dan ACL fungsi yang akan diganti.
SELECT p.oid::regprocedure, p.prosecdef, p.proacl,
       pg_get_functiondef(p.oid)
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname = 'get_daily_summaries';

-- Baseline integritas data; hasil disimpan di manifest backup.
SELECT
  (SELECT count(*) FROM public.employees) AS employees,
  (SELECT count(*) FROM public.stock_opname_sessions) AS opname_sessions,
  (SELECT count(*) FROM public.stock_opname_items) AS opname_items,
  (SELECT count(*) FROM public.attendance_records) AS attendance_records,
  (SELECT count(*) FROM public.transactions) AS transactions,
  (SELECT count(*) FROM public.transaction_items) AS transaction_items,
  (SELECT count(*) FROM public.cash_shifts) AS cash_shifts,
  (SELECT count(*) FROM public.cash_shift_movements) AS cash_shift_movements;
```

## 8. Verifikasi dan pemulihan

Verifikasi pasca-push wajib membuktikan:

- tepat sembilan policy `PK03 ...` pada delapan tabel;
- tidak ada policy hosted lama yang tersisa pada tabel tersebut;
- `authenticated` tidak dapat SELECT/UPDATE `employees.pin_hash`;
- hak kolom aman `employees` tersedia sesuai bagian 3;
- tujuh tabel read-only tidak memiliki grant mutasi untuk `PUBLIC`, `anon`,
  atau `authenticated`;
- `get_daily_summaries(INTEGER)` adalah `SECURITY DEFINER`, hanya executable
  oleh `authenticated`, dan role lain tidak mendapat EXECUTE;
- row count sama dengan baseline.

Migration berjalan sebagai satu berkas transaksional. Bila push gagal, jangan
memakai `db reset`, mengedit migration historis, atau menjalankan `migration
repair` tanpa bukti katalog. Bila verifikasi pasca-push gagal, hentikan akses
uji dan buat migration forward-fix; gunakan backup hanya sesuai runbook
pemulihan yang disetujui.

## 9. Hasil gate Fase A

| Gate | Hasil |
|---|---|
| Test merah PK-03 | 0/7 lulus, 7/7 gagal sesuai celah |
| Test final PK-03 | 7/7 lulus |
| Phase 2 | 132/132 lulus |
| Flutter analyze | 0 isu |
| Flutter test | 500/500 lulus |
| PGlite | 210/210 lulus |
| Fresh build | 39 sumber, 33 tabel, 132 fungsi |
| Fresh smoke | lulus |
| `tool/verify.sh` | lulus; redaction guard OK |
| `git diff --check` | lulus |

Status maksimal sebelum Fase B tetap `implemented` dan `verified locally`.
Tidak ada command hosted, commit, atau push yang dijalankan.
