# Review DB push: Pemilik keluar dari perangkat outlet dan Ringkasan Usaha (K44–K50)

Fase A mencakup C1–C5 dan D1–D3. Koreksi D1 menambah bagian 5 di migration yang sama; bagian 1–4 tetap.

- Migration forward-only: [`20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql`](../supabase/migrations/20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql)
- SHA-256: `0703D5FCCCB32FF57ACE201D3DAB922110AED31A1F31F1A03601BCFA52F60EC3`
- Edge Function diubah: [`create-employee/handler.ts`](../supabase/functions/create-employee/handler.ts) (`allowedRoles` menghapus `'staff'`; `migrate-employee` dan `link_employee_account` tidak diubah dan tetap memakai `'staff'` sebagai peran sementara sebelum diisi di Pengaturan Tim)
- Hitungan `build:fresh`: `60` file sumber -> **`43` tabel publik | `223` fungsi publik** (naik +1 dari `222` berkat `public.get_business_overview`).

## Ringkasan perubahan S1–S4 dan S7

| Butir | Objek | Perubahan |
|---|---|---|
| S1 | `public.private_device_employees(uuid)` | Dibangun ulang (`DROP FUNCTION` + `CREATE FUNCTION` dari definisi terakhir di `phase2_25:586`) dengan mengecualikan subjek yang memiliki `public.private_store_role_of(v_store_id, p.id) = 'owner'` (mencakup `stores.owner_id`, `organization_members` `owner`/`admin`, dan `store_members` `owner`). Signature & kolom keluaran tetap `(employee_id, name, locked, pin_is_default, can_supervise, locked_until)` sehingga Edge `device-employees` tidak berubah. ACL tetap `REVOKE ALL FROM PUBLIC, anon, authenticated; GRANT EXECUTE TO service_role`. |
| S2 | `public.private_device_login_subject(uuid, uuid)` | Didefinisikan ulang dari definisi terakhir di `phase2_20:897`. Mengembalikan `eligible = FALSE` bila `public.private_store_role_of(v_store_id, p_user_id) = 'owner'`. Dengan demikian Edge `device-login` dan `private_device_align_store` menolak Pemilik dengan respons seragam `401 {"error":"Permintaan masuk ditolak"}` / `42501` tanpa membocorkan bahwa akun tersebut adalah Pemilik. ACL tetap hanya `service_role`. |
| S3 | Blok `DO` pencabutan sesi perangkat Pemilik | Mengidentifikasi setiap `registered_device_sessions` aktif (`revoked_at IS NULL`) yang `private_store_role_of(d.store_id, rds.user_id) = 'owner'`, memanggil helper `private_revoke_user_device_sessions(user_id, store_ids, NULL)` agar baris `registered_device_sessions` dicabut dan baris `auth.sessions` ikut terhapus, dengan cadangan pengisian `revoked_at` langsung. Idempoten (menjalankan ulang saat sudah 0 sesi Pemilik aktif tetap aman tanpa perubahan baris). Sesi perangkat karyawan non-Pemilik tidak tersentuh. |
| S4 | `public.get_business_overview(integer DEFAULT 7)` | RPC baru `STABLE SECURITY DEFINER`, `SET search_path = pg_catalog, public`. Memanggil `private_assert_session_active()`, menolak `auth.uid() IS NULL` (`42501`), mengunci `organization_id = current_organization_id()` pada cabang aktif yang memenuhi `can_access_store` + `has_store_permission('reports.view')`. `p_days` dijepit ke `1..31`, rentang dihitung dari jam server zona `Asia/Jakarta`. Definisi penjualan bersih identik dengan `get_daily_summaries` (`subtotal - discount_amount`, void dibalik pada `timezone('Asia/Jakarta', voided_at)::date`), `open_shift_count`/`stale_open_shift_count` identik dengan `list_open_shifts`, dan `low_stock_count` identik dengan `Product.isLowStock` (`is_active AND track_stock AND current_stock <= min_stock`). Tanpa nominal kas laci. ACL: `REVOKE ALL FROM PUBLIC, anon, authenticated, service_role; GRANT EXECUTE TO authenticated`. |
| S7 | Edge `create-employee` | Menghapus `'staff'` dari `allowedRoles` (`['manager', 'cashier', 'warehouse']`). Permintaan dengan `role: 'staff'` kini ditolak HTTP 400 tanpa panggilan Auth admin. `migrate-employee` dan `link_employee_account` tidak diubah (pekerjaan lanjutan jika peran `'staff'` akan dihapus dari basis data). |

## Koreksi D1: perangkat lintas cabang

- `list_devices(p_store_id UUID DEFAULT NULL)` menampilkan perangkat belum dicabut di cabang aktif organisasi saat ini yang dimiliki pemanggil. Filter cabang di luar cakupan ditolak. Build lama tetap dapat memanggil RPC tanpa argumen dan mengabaikan kolom tambahan `store_id`/`store_name`.
- `revoke_device(uuid)` dan `unlock_device(uuid)` memeriksa peran Pemilik di cabang perangkat. ID asing, ID tidak dikenal, dan perangkat yang sudah dicabut mendapat penolakan seragam `42501`. Keduanya tetap memerlukan sesi aktif dan AMR kata sandi 300 detik; pencabutan tetap memakai batas laju `admin` per cabang perangkat dan mencabut sesi perangkat.
- Smoke menambah perangkat sementara yang dicabut dari cabang lain; manifest mencatat ID dan cleanup juga menemukan perangkat dari nama fixture run.

## Dampak dan risiko

- **Dampak operasional langsung setelah migration diterapkan:**
  1. Akun Pemilik (`stores.owner_id`, `organization_members` `owner`/`admin`, `store_members` `owner`) keluar dari daftar nama perangkat outlet.
  2. Setiap sesi perangkat bertoken milik Pemilik yang sedang aktif di tablet/HP akan dicabut oleh blok S3 (termasuk penghapusan baris `auth.sessions`), sehingga tablet yang sedang masuk sebagai Pemilik akan diminta memilih karyawan atau melepas perangkat.
  3. Build aplikasi lama (`< K44–K50`) yang mengandalkan masuk PIN Pemilik di perangkat bertoken tidak dapat lagi masuk sebagai Pemilik.
  4. Pemilik pada perangkat tanpa token (HP email login) tidak terkena pencabutan S3, dan PIN Pemilik tetap berfungsi untuk bukti aksi (`void`, `close_shift`, `reset_pin`, konfirmasi tambah karyawan) serta layar kunci lokal.
- **Risiko dan mitigasi:**
  - Migration forward-only (rollback = migration perbaikan baru).
  - Risiko outlet hanya memiliki Pemilik saat pemakaian pertama disiasati di klien (`R1.b`) dengan pre-check minimal 1 karyawan PIN aktif non-Pemilik sebelum mengizinkan tombol `"Jadikan perangkat ini kasir outlet"`, dan di layar `/device-login` (`R1.c`) dengan tombol keluar perangkat Pemilik apabila daftar karyawan kosong atau Pemilik baru saja keluar dari roster.
- Uji PGlite (`654/654`) dan unit handler Edge (`95/95`) sudah memverifikasi kesesuaian ACL, idempotensi pencabutan, dan paritas hitung `get_business_overview` terhadap `get_daily_summaries` + `list_open_shifts`.

## Urutan rilis Fase B (wajib berurutan, menunggu approval PO)

1. **Database migration** (`20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql`) -> verifikasi katalog & smoke baca/tulis.
2. **Deploy Edge Function `create-employee`** (dan verifikasi penolakan `'staff'` serta pesan seragam `device-login`).
3. **Build dan rilis aplikasi Flutter** yang memuat R1–R4.

## Bukti Fase B: terhenti di B1 (2 Desember 2026)

PO memberi persetujuan di percakapan. Preflight baca-saja ke `yxqfxlcduvbfbfyrpvbg`
gagal dengan HTTP 400 / SQLSTATE `42501`: `permission denied for function
private_store_role_of`. Karena satu kueri mencakup hitungan sesi perangkat
Pemilik, kueri itu tidak mengembalikan hasil. Jumlah sesi Pemilik belum diketahui.

Kueri status baca-saja mengonfirmasi 44 migration, terakhir `20261205000000`,
43 tabel publik, 221 nama fungsi publik, `get_business_overview(integer)` belum
ada, dan `list_devices()` lama masih ada. `has_function_privilege` menunjukkan
role kueri tidak punya `EXECUTE` pada helper tersebut.

Kedua perintah hosted yang dijalankan adalah `supabase db query
--remote=yxqfxlcduvbfbfyrpvbg --read-only -o json $q`, dengan `$q` masing-masing:

```sql
SELECT
  (SELECT count(*)::int FROM supabase_migrations.schema_migrations) AS migrations,
  (SELECT max(version) FROM supabase_migrations.schema_migrations) AS latest,
  (SELECT count(DISTINCT p.proname)::int FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public') AS public_function_names,
  EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'get_business_overview') AS overview_exists,
  (SELECT count(*)::int FROM public.registered_device_sessions s JOIN public.registered_devices d ON d.id = s.device_id WHERE s.revoked_at IS NULL AND public.private_store_role_of(d.store_id, s.user_id) = 'owner') AS active_owner_device_sessions,
  (SELECT count(*)::int FROM public.stores WHERE name = 'QA Laci Bersama') AS permanent_qa_stores,
  (SELECT count(*)::int FROM public.profiles p JOIN public.stores st ON st.id = p.store_id WHERE st.name = 'QA Laci Bersama') AS permanent_qa_profiles,
  (SELECT count(*)::int FROM public.profiles p JOIN public.stores st ON st.id = p.store_id WHERE st.name = 'QA Laci Bersama' AND st.owner_id = p.id) AS permanent_qa_owner_in_store;
```

```sql
SELECT
  (SELECT count(*)::int FROM supabase_migrations.schema_migrations) AS migrations,
  (SELECT max(version) FROM supabase_migrations.schema_migrations) AS latest,
  (SELECT count(DISTINCT p.proname)::int FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public') AS public_function_names,
  (SELECT count(*)::int FROM pg_tables WHERE schemaname = 'public') AS public_tables,
  to_regprocedure('public.get_business_overview(integer)') IS NOT NULL AS overview_exists,
  to_regprocedure('public.list_devices()') IS NOT NULL AS old_list_devices_exists,
  has_function_privilege(current_user, 'public.private_store_role_of(uuid,uuid)', 'EXECUTE') AS can_execute_role_helper;
```

B2–B7 belum dijalankan: belum ada backup, dry-run, push migration, deploy,
smoke, regresi, atau rekonsiliasi. Tidak ada fixture baru dari paket ini.
Build 6, instalasi, dan push Git belum dijalankan.

## Rencana perintah Fase B yang belum dijalankan

### Tahap B1: Backup, preflight baca-saja, dan dry-run (harus tepat 1 migration)

```powershell
# 1. Backup skema & katalog pra-push
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg

# 2. Dry-run: WAJIB hanya menampilkan tepat 1 berkas:
#    20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql
supabase db push --dry-run --remote=yxqfxlcduvbfbfyrpvbg
```

### Tahap B2: Push migration dan deploy Edge `create-employee` (approval terpisah)

```powershell
# 1. Push migration ke hosted
supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes

# 2. Deploy Edge Function create-employee (--no-verify-jwt sesuai CLIENT_ROLLOUT_RUNBOOK §3)
supabase functions deploy create-employee --project-ref yxqfxlcduvbfbfyrpvbg --no-verify-jwt
```

### Tahap B3: Smoke hosted dan regresi berurutan (approval tulis QA)

```powershell
# Dry-run baca-saja terlebih dahulu:
node supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs --dry-run

# Setelah approval tulis QA:
$env:APPROVE_SMOKE_TULIS = '1'
npm --prefix supabase/tests run test:hosted:open-shifts-activity-log
npm --prefix supabase/tests run test:hosted:pk06c
npm --prefix supabase/tests run test:hosted:shared-register-shift
npm --prefix supabase/tests run test:hosted:h2
npm --prefix supabase/tests run test:hosted:h3
npm --prefix supabase/tests run test:hosted:h1
npm --prefix supabase/tests run test:hosted:pk06a
npm --prefix supabase/tests run test:hosted:employee-profile-details
npm --prefix supabase/tests run test:hosted:employee-multi-branch-access
npm --prefix supabase/tests run test:hosted:branch-wizard-catalog-copy
npm --prefix supabase/tests run test:hosted:device-pairing-codes
npm --prefix supabase/tests run test:hosted:open-shifts-activity-log
# Lalu pk04a pada jendela 07:00-23:30 WIB sesuai jadwal:
npm --prefix supabase/tests run test:hosted:pk04a
```
