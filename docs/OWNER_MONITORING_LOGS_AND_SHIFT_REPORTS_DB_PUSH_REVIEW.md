# Review DB push: pemantauan Pemilik dan laporan laci

Migration `20261207000000` diterapkan ke Etoong Dev (`yxqfxlcduvbfbfyrpvbg`) pada 3 Desember 2026 WIB. Baseline hosted dari [review sebelumnya](ROLE_WORKSPACES_DB_PUSH_REVIEW.md#b7-rekonsiliasi-baca-saja-setelah-b6): 45 migration, terakhir `20261206000000`.

- Migration: [`20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql`](../supabase/migrations/20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql)
- SHA-256: `1A5F13C9026E5CB4690DEF922152563961C9B930D3F76E2D5E107B1C054D9907`
- `build:fresh`: 61 file sumber, 43 tabel publik, 229 nama fungsi publik (`93` RPC `lib/`, `23` `SupaTables`).

| Butir | Perubahan |
|---|---|
| M1 | `log_device_login` menulis satu log per binding sesi PIN baru. Jika log gagal, login tetap berjalan dan server mengeluarkan peringatan SQLSTATE. |
| M2 | `log_attendance_clock_in` dan `log_attendance_clock_out` mencatat masuk dan transisi pertama dari `NULL` ke waktu pulang, tanpa detail sensitif. Kesalahan log tidak membatalkan absensi. Trigger validasi cakupan absensi tetap aktif. |
| M3 | `log_cashier_exit()` hanya mencatat JWT yang terikat pada sesi perangkat aktif milik pemanggil. Batas tetap 30 per pengguna per jam, memakai bucket tersendiri. |
| M4 | `list_cash_shift_reports` mengiriskan outlet aktif satu organisasi dengan izin `reports.view` atau `shift.manage`. Rentang memakai tanggal buka WIB, termasuk laci lama yang masih terbuka bila rentang memuat hari ini. Nominal tertutup dari snapshot server; halaman berikut memakai pasangan waktu buka dan ID. |
| M5 | `list_product_category_usage` menghitung produk aktif dan total per kategori dan outlet berizin; `NULL` menandai kategori kosong dan pasangan tanpa produk menghasilkan 0. |
| U5 | `list_activity_log` (signature dan ACL tetap) menambahkan kode laci dari outlet yang sama pada aksi laci yang mengacu ke register atau shift lama. Tidak mempercayai `register_code` dari payload log. |
| K1 | `list_organization_branches()` mengembalikan seluruh cabang aktif dan nonaktif pada organisasi pemanggil (`id, name, address, phone, province, city, is_active, business_type_code, created_at`), urut aktif dulu lalu nonaktif. Wajib `private_assert_session_active()` dan `organization_role_of IN ('owner', 'admin')`; `EXECUTE` hanya `authenticated`; `list_authorized_branches` tidak diubah. |
| K2 | Mendefinisikan ulang `ensure_default_register_for_store()` memakai `'Laci 1'`, memperbarui `UPDATE public.registers SET name = 'Laci 1' WHERE code = 'REG-01' AND name = 'Kasir Utama'` (membiarkan laci yang sudah dinamai ulang), dan memperbarui `list_stale_unverified_accounts(INTEGER)` agar menerima `'Kasir Utama'` maupun `'Laci 1'`. ACL trigger dan `service_role` dipertahankan. Dampak log `UPDATE registers`: `0 * N = 0` entri `store_activity_log` karena tidak ada trigger `UPDATE` pada `public.registers`. |

Dampak: volume log bertambah setiap login PIN dan absen masuk/pulang, serta saat Keluar Kasir berhasil dicatat. Tidak ada backfill log untuk pergantian nama laci bawaan (`0` entri audit tambahan). Log keluar bisa tidak sampai saat luring atau saat permintaan habis waktu. Penambahan nilai pada CHECK `security_rate_limits` perlu lock singkat; `UPDATE public.registers` hanya menyentuh baris `code = 'REG-01' AND name = 'Kasir Utama'`. Perbaikan sesudah rilis memakai migration forward-only baru.

## Fase B: perintah setelah persetujuan PO

Catatan perintah penerapan awal, dari root repo. Migration sudah terpasang; lihat [hasil penerapan](#hasil-penerapan-fase-b). Tidak ada deploy Edge.

```powershell
Get-FileHash supabase/migrations/20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql -Algorithm SHA256
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg
$q = @'
SELECT count(*)::int AS migrations, max(version) AS latest,
  (SELECT count(*)::int FROM pg_tables WHERE schemaname = 'public') AS public_tables
FROM supabase_migrations.schema_migrations;
'@
supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json $q
supabase db push --dry-run --remote=yxqfxlcduvbfbfyrpvbg
```

Setelah persetujuan push terpisah:

```powershell
supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes
supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json $q
$acl = @'
SELECT p.oid::regprocedure::text AS signature, p.prosecdef,
  has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
  has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
  has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role
FROM pg_proc p WHERE p.pronamespace = 'public'::regnamespace
  AND p.proname IN ('private_log_device_login', 'private_log_attendance',
    'log_cashier_exit', 'list_cash_shift_reports', 'list_product_category_usage',
    'list_activity_log', 'list_organization_branches',
    'ensure_default_register_for_store', 'list_stale_unverified_accounts')
ORDER BY signature;
'@
supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json $acl
```

Harapan: 46 migration, terakhir `20261207000000`, 43 tabel, `0` laci `code = 'REG-01'` yang masih bernama `'Kasir Utama'`. Semua fungsi di kueri adalah security definer; `anon` tidak memiliki `EXECUTE`, `authenticated` hanya pada RPC publik (dan `list_stale_unverified_accounts` tetap hanya `service_role`).

Setelah persetujuan smoke tulis, dengan kredensial QA yang sama seperti [smoke sebelumnya](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md#urutan-tahap-eksekusi-masing-masing-butuh-approval-tertulis-po-terpisah):

```powershell
$env:APPROVE_SMOKE_TULIS = '1'
npm --prefix supabase/tests run test:hosted:open-shifts-activity-log
```

Butir `c4` memeriksa login PIN tercatat, Keluar Kasir dari sesi perangkat vs email, laporan laci lintas outlet, serta penggunaan kategori. Cleanup juga memeriksa bucket `cashier_exit` pengguna fixture. Bila proses terputus, gunakan ID run dari keluaran untuk cleanup:

```powershell
$runId = Read-Host 'ID run smoke'
node supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs "--cleanup-run=$runId"
```

## Hasil penerapan Fase B

- Backup pra-push: `D:\Etoong-db-backups\20261203_011258`; 332/332 checksum cocok pada verifikasi backup. Dry-run dan push awal mencakup satu migration, `20261207000000`. Tidak ada push DB di putaran regresi lanjutan.
- Rekonsiliasi baca-saja setelah regresi: 46 migration, 43 tabel publik, 228 nama fungsi publik (229 signature), dan satu CHECK `kind` tervalidasi dengan 8 nilai termasuk `cashier_exit`. Baris di luar CHECK: 0. Laci `REG-01` bernama `Kasir Utama`: 0. ACL 9 fungsi sesuai; `list_activity_log` tetap satu overload dengan 7 argumen.
- Putaran awal: smoke open shifts dan Log Aktivitas lulus S1–S3 dan pemeriksaan fungsional. Regresi `pk06c`, `shared-register-shift`, H2, H3, H1, `pk06a`, `employee-profile-details`, dan `employee-multi-branch-access` lulus sesuai asersi suite. HTTP 500 `40P01` pada g2 (lima login bersamaan) masuk backlog terpisah.

| Regresi lanjutan, 3 Desember 2026 WIB | Hasil |
|---|---|
| `branch-wizard-catalog-copy` | 8/8, exit 0; cleanup terverifikasi. Subkasus lintas usaha sesama Pemilik dilewati karena fixture hosted tidak tersedia; dicakup PGlite. |
| `device-pairing-codes` | a–j lulus, exit 0; 0 kode aktif, sesi Auth, binding, dan perangkat uji tersisa. |
| `open-shifts-activity-log` putaran kedua | S1–S3 dan pemeriksaan fungsional lulus, exit 0; cleanup terverifikasi. Subkasus shift lama dilewati karena tidak ada fixture; signup WhatsApp ditunda karena di luar lingkup. |
| `pk04a` | 10/10, exit 0; dijalankan dalam jendela 07:00–23:30 WIB. |

Tidak ada suite B5 dalam daftar lanjutan yang ditunda. `pk06b` tidak dijalankan. Cakupan role workspaces diverifikasi lewat c2/c3 smoke open shifts dan Log Aktivitas. Tampilan Pemilik = deployed ke Etoong Dev, belum diuji di perangkat.
