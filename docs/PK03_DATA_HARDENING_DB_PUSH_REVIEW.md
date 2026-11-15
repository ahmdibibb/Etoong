# Paket Review `db push` — PK-03 Hardening Data H1

Status: **deployed ke hosted `Etoong Dev` dan terverifikasi read-only** pada
15 November 2026. Smoke tulis tidak dijalankan.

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
- `anon` tidak memiliki hak tabel maupun kolom apa pun pada seluruh delapan
  tabel, dibuktikan dengan `has_table_privilege` dan `has_column_privilege`;
- `get_daily_summaries(INTEGER)` adalah `SECURITY DEFINER`, hanya executable
  oleh `authenticated`, dan role lain tidak mendapat EXECUTE;
- row count sama dengan baseline.

Pemeriksaan `anon` wajib memakai daftar privilege lengkap dan menghasilkan
jumlah grant `0` pada kedua query berikut:

```sql
WITH target_tables(table_name) AS (
  VALUES
    ('employees'),
    ('stock_opname_sessions'),
    ('stock_opname_items'),
    ('attendance_records'),
    ('transactions'),
    ('transaction_items'),
    ('cash_shifts'),
    ('cash_shift_movements')
),
table_privileges(privilege_type) AS (
  VALUES
    ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'),
    ('TRUNCATE'), ('REFERENCES'), ('TRIGGER'), ('MAINTAIN')
)
SELECT count(*) AS anon_table_grants
FROM target_tables t
CROSS JOIN table_privileges p
WHERE has_table_privilege(
  'anon',
  format('public.%I', t.table_name),
  p.privilege_type
);

WITH target_tables(table_name) AS (
  VALUES
    ('employees'),
    ('stock_opname_sessions'),
    ('stock_opname_items'),
    ('attendance_records'),
    ('transactions'),
    ('transaction_items'),
    ('cash_shifts'),
    ('cash_shift_movements')
),
column_privileges(privilege_type) AS (
  VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')
)
SELECT count(*) AS anon_column_grants
FROM information_schema.columns c
JOIN target_tables t USING (table_name)
CROSS JOIN column_privileges p
WHERE c.table_schema = 'public'
  AND has_column_privilege(
    'anon',
    format('public.%I', c.table_name),
    c.column_name,
    p.privilege_type
  );
```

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

## 10. Hasil Gate Fase B 0–3, 15 November 2026

Target: `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg`, region
`ap-southeast-1`, PostgreSQL 17.11. Project dilaporkan
`ACTIVE_HEALTHY`.

| Gate | Status | Bukti |
|---|---|---|
| Gate 0, lokal | PASS | SHA-256 migration `d819f9bc9d5e3a1725cda221b49ac57cb87931628dbb98c6d03fa4f2bb4bb5a0`; 24 migration lokal dan latest `20261115000000`; analyze 0 isu; Flutter 500/500; PGlite 210/210; fresh 39 sumber, 33 tabel, 132 fungsi; fresh smoke lulus; `tool/verify.sh` lulus melalui Git Bash; `git diff --check` lulus. |
| Gate 1, target dan state | PASS | Hosted 23 migration dengan latest `20261114000000`; lokal 24; satu-satunya selisih `20261115000000`. Preflight menemukan 17 policy lama yang akan diganti. `get_daily_summaries(integer)` masih `SECURITY INVOKER` dengan EXECUTE untuk `authenticated` dan `service_role`. Baseline delapan tabel tercatat di bawah. |
| Gate 2, backup | PASS untuk integritas backup | Backup baru `D:\Etoong-db-backups\20261115_152401`; 174 file schema dan data 33 tabel; setelah snapshot ACL ditambahkan, manifest 221 file dan checksum 221/221 cocok; validasi encoding, row count, dan JSON masing-masing 0 masalah; history backup 23 versi dan latest `20261114000000`. Rehearsal restore tambahan gagal karena urutan eksekusi alat, dicatat pada bagian 12. |
| Gate 3, dry-run | PASS | `supabase db push --dry-run --remote` melaporkan tepat satu migration: `20261115000000_phase2_11_data_hardening.sql`; tidak ada seed atau role yang akan diterapkan. |

Baseline row count sebelum push:

| Tabel | Baris |
|---|---:|
| `employees` | 0 |
| `stock_opname_sessions` | 1 |
| `stock_opname_items` | 0 |
| `attendance_records` | 0 |
| `transactions` | 3 |
| `transaction_items` | 8 |
| `cash_shifts` | 1 |
| `cash_shift_movements` | 1 |

Query `has_table_privilege` dan `has_column_privilege` pada state sebelum push
juga berhasil dijalankan. Baseline masih menunjukkan 26 kombinasi hak tabel
dan 246 kombinasi hak kolom efektif untuk `anon`; kedua angka wajib menjadi
`0` setelah push.

Saat Gate 0–3 dijalankan, tidak ada DDL atau DML pada hosted. Query katalog
dan data memakai transaksi read-only. Dry-run tidak menerapkan migration.

## 11. Test lama yang diubah

Test atau harness verifikasi yang sudah ada sebelum PK-03 dan diubah:

- `supabase/tests/phase2_opname.test.mjs`: fixture mutasi langsung diganti
  memakai `record_opname_count`.
- `supabase/tests/phase5_employees_attendance.test.mjs`: assertion grant lama
  diselaraskan dengan kontrak RPC-only dan grant minimum PK-03.
- `supabase/tests/migration_integrity.test.mjs`: urutan migration resmi
  ditambah PK-03.
- `supabase/tests/build_fresh_setup.mjs`: assertion fresh untuk policy, grant,
  `pin_hash`, direct-write, dan fungsi definer ditambah.
- `test/features/cash_shift/cash_shift_screen_test.dart`: coverage riwayat
  Kasir pendek/kosong dan layout diperluas.

Wiring suite lama yang diubah:

- `supabase/tests/package.json`: `phase2_data_hardening.test.mjs` ditambahkan
  ke `test:phase2` dan `test:pglite`.

Test baru:

- `supabase/tests/phase2_data_hardening.test.mjs`.
- `test/screens/all_transactions_screen_test.dart`.

## 12. Temuan di luar lingkup

1. **Restore rehearsal gagal karena alat, bukan karena checksum atau row
   count backup.** `restore_rehearsal.mjs` mengelompokkan seluruh `CREATE
   TABLE` sebelum index. Akibatnya `cash_shifts` dibuat sebelum unique index
   `registers(store_id, id)` yang dibutuhkan foreign key, lalu enam tabel
   dependen ikut gagal. Export schema memuat index dan foreign key yang benar.
   Integritas berkas backup kini 221/221 dan row count 33/33, tetapi jalur
   restore PGlite perlu diperbaiki dan diuji ulang pada paket terpisah.
2. **`information_schema.role_table_grants` dan
   `role_column_grants` kosong untuk login read-only CLI.** Baseline ACL tetap
   berhasil dibaca langsung dari `pg_class.relacl` dengan `aclexplode`.
   Hasil itu mengonfirmasi grant lama yang akan dicabut, termasuk hak `anon`
   pada tabel opname dan shift.
3. **Resolusi shell Windows.** `bash` pada PATH menunjuk launcher WSL dan gagal
   membaca SDK Flutter Windows berformat CRLF. Gate `tool/verify.sh` lulus
   setelah dijalankan dengan `C:\Program Files\Git\bin\bash.exe`, sesuai
   lingkungan yang memang dituju script.
4. **State Git saat Gate B dimulai berbeda dari catatan handoff.** `HEAD`
   sudah berada pada commit `8458e78` (`pk3-faseA`) dan sama dengan
   `origin/master`; working tree bersih. Sesi Gate B ini tidak membuat commit
   atau push Git.

## 13. Hasil push dan verifikasi pasca-push

Sebelum push, ACL efektif pra-PK-03 disimpan melalui `pg_class.relacl` dan
`aclexplode`:

- berkas:
  `D:\Etoong-db-backups\20261115_152401\catalog\relacl_before.csv`;
- 188 baris;
- SHA-256:
  `182d43de0ddb33068d69a7d618f6ce2c1db626c9144bbc807a1ab6d2584fbc01`;
- manifest dan checksum backup diperbarui menjadi 221/221 dan diverifikasi
  tanpa mismatch.

`supabase db push --remote --yes` menerapkan tepat satu migration:
`20261115000000_phase2_11_data_hardening.sql`.

| Pemeriksaan | Hasil |
|---|---|
| History migration | PASS: lokal 24, remote 24, cocok 24, mismatch 0, latest `20261115000000`. |
| Policy | PASS: total 9, seluruhnya bernama `PK03 ...`, policy lama 0. |
| Hak tabel `anon` | PASS: `has_table_privilege` menemukan 0 grant efektif pada delapan tabel. |
| Hak kolom `anon` | PASS: `has_column_privilege` menemukan 0 grant efektif pada seluruh kolom delapan tabel. |
| `employees.pin_hash` | PASS: SELECT `false`, UPDATE `false` bagi `authenticated`; delapan grant kolom efektif sama persis dengan delapan grant yang diharapkan, tanpa grant hilang atau berlebih. INSERT, DELETE, dan TRUNCATE tabel juga `false`. |
| Tujuh tabel RPC/read-only | PASS: grant mutasi efektif `authenticated` 0; grant mutasi langsung `PUBLIC` 0. |
| `get_daily_summaries(integer)` | PASS: `SECURITY DEFINER`; `anon` tidak dapat EXECUTE; grantee non-owner hanya `authenticated` dan `service_role`. `postgres` tetap memiliki EXECUTE sebagai owner database. |
| Integritas data | PASS: 33 tabel sebelum dan sesudah push, mismatch row count 0. Delapan tabel PK-03 tetap pada baseline bagian 10. |

Seluruh verifikasi pasca-push memakai query read-only. Tidak ada data bisnis
yang ditulis dan smoke tulis tidak dijalankan karena memerlukan approval
terpisah.

Status kini `deployed ke Etoong Dev`, tetapi belum `device tested`, belum
`UAT passed`, dan belum `production ready`.
