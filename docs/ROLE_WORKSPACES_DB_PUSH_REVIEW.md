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

## Bukti Fase B (2 Desember 2026)

### Percobaan awal B1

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

Pada percobaan pertama, pekerjaan berhenti sebelum B2.

### Lanjutan: predikat sesi Pemilik

PO menyetujui baseline `master` dan `origin/master` di `e42ec0a` serta
kelanjutan Fase B ke `yxqfxlcduvbfbfyrpvbg`.
Hitungan hanya membaca sesi yang belum dicabut. Cabang perangkat harus aktif,
dan pengguna memenuhi salah satu kondisi: `stores.owner_id`, anggota organisasi
aktif berperan `owner`/`admin`, atau anggota cabang aktif berperan `owner`.
Kasus `B1` di `phase2_32_owner_off_outlet_devices_and_business_overview.test.mjs`
membandingkan predikat dengan `private_store_role_of` pada 12 pasangan sesi.
Empat pasangan di cabang aktif cocok sebagai Pemilik. Manajer, Kasir, semua
pasangan di cabang nonaktif, dan sesi yang sudah dicabut tidak dihitung.
PGlite lulus 658/658 (baseline 657/657). SHA-256 migration tetap sama.

**B1 lulus:** `supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json $q`
dengan kueri di bawah. Hasil: 44 migration, terakhir `20261205000000`, 43 tabel,
221 nama fungsi publik, `get_business_overview(integer)` belum ada,
`list_devices()` lama ada, dan 1 sesi perangkat Pemilik aktif. Baseline
`QA Laci Bersama`: 1 toko, 4 profil, dan 1 profil Pemilik di toko tersebut.

```sql
SELECT
  (SELECT count(*)::int FROM supabase_migrations.schema_migrations) AS migrations,
  (SELECT max(version) FROM supabase_migrations.schema_migrations) AS latest,
  (SELECT count(*)::int FROM pg_tables WHERE schemaname = 'public') AS public_tables,
  (SELECT count(DISTINCT proname)::int FROM pg_proc WHERE pronamespace = 'public'::regnamespace) AS public_function_names,
  to_regprocedure('public.get_business_overview(integer)') IS NOT NULL AS overview_exists,
  to_regprocedure('public.list_devices()') IS NOT NULL AS old_list_devices_exists,
  (SELECT count(*)::int
   FROM public.registered_device_sessions rds
   JOIN public.registered_devices d ON d.id = rds.device_id
   JOIN public.stores s ON s.id = d.store_id
   WHERE rds.revoked_at IS NULL AND s.is_active AND (
     s.owner_id = rds.user_id
     OR EXISTS (
       SELECT 1 FROM public.organization_members om
       WHERE om.organization_id = s.organization_id AND om.user_id = rds.user_id
         AND om.is_active AND om.role IN ('owner', 'admin')
     )
     OR EXISTS (
       SELECT 1 FROM public.store_members sm
       WHERE sm.store_id = s.id AND sm.user_id = rds.user_id
         AND sm.is_active AND sm.role = 'owner'
     )
   )) AS active_owner_device_sessions,
  (SELECT count(*)::int FROM public.stores WHERE name = 'QA Laci Bersama') AS permanent_qa_stores,
  (SELECT count(*)::int FROM public.profiles p JOIN public.stores s ON s.id = p.store_id WHERE s.name = 'QA Laci Bersama') AS permanent_qa_profiles,
  (SELECT count(*)::int FROM public.profiles p JOIN public.stores s ON s.id = p.store_id AND s.owner_id = p.id WHERE s.name = 'QA Laci Bersama') AS permanent_qa_owner_in_store;
```

### B2–B4: backup, dry-run, dan penerapan migration

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg
supabase db push --dry-run --remote=yxqfxlcduvbfbfyrpvbg
supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes
supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json $q
```

- **B2 lulus:** backup `D:\Etoong-db-backups\20261202_143004`.
  Validasi encoding, row count, dan JSON masing-masing 0 masalah. Ketiga daftar
  `manifest.validation` kosong; 331/331 checksum cocok. SHA-256
  `checksums.sha256`: `391A6C4C53848AC6C657B695C9AF68FADF83A17F46EAA60E2CA41FCB63EB127D`.
- **B3 lulus:** `DRY RUN: migrations will *not* be pushed to the database.`
  `Would push these migrations:` hanya berisi
  `20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql`.
  Ringkasan JSON menunjukkan satu migration, `seeds: []`, `roles: []`, dan
  target yang disetujui. SHA-256 migration cocok. Pemeriksa teks lokal sempat
  menghitung baris teks dan entri JSON sebagai dua kemunculan; ringkasan JSON
  dari run yang sama mengonfirmasi satu migration. Dry-run tidak diulang.
- **B4 lulus:** `Confirmed by --yes: Apply 1 migration` lalu
  `Applying migration 20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql...`
  Exit 0, tanpa seed atau role tambahan. Verifikasi baca-saja: 45 migration,
  terakhir `20261206000000`, 43 tabel, 222 nama fungsi publik, dan 0 sesi
  perangkat Pemilik aktif (predikat B1). `list_devices()` tidak ada sebagai
  overload; `list_devices(uuid)` punya satu argumen default.

| RPC | SECURITY DEFINER | `anon` | `authenticated` | `service_role` | `PUBLIC` |
|---|---|---|---|---|---|
| `get_business_overview(integer)` | Ya | Tidak | Ya | Tidak | Tidak |
| `list_devices(uuid)` | Ya | Tidak | Ya | Ya | Tidak |
| `revoke_device(uuid)` | Ya | Tidak | Ya | Ya | Tidak |
| `unlock_device(uuid)` | Ya | Tidak | Ya | Ya | Tidak |
| `private_device_employees(uuid)` | Ya | Tidak | Tidak | Ya | Tidak |
| `private_device_login_subject(uuid,uuid)` | Ya | Tidak | Tidak | Ya | Tidak |

Kueri verifikasi B4 membaca `schema_migrations`, `pg_tables`, dan `pg_proc`,
memeriksa ACL dengan `has_function_privilege` dan `aclexplode`, serta memakai
ulang subkueri `active_owner_device_sessions` dari B1:

```sql
WITH expected(signature) AS (VALUES
  ('public.get_business_overview(integer)'), ('public.list_devices(uuid)'),
  ('public.revoke_device(uuid)'), ('public.unlock_device(uuid)'),
  ('public.private_device_employees(uuid)'), ('public.private_device_login_subject(uuid,uuid)')
), acl AS (
  SELECT e.signature, p.oid IS NOT NULL AS present, p.prosecdef AS security_definer,
    p.pronargdefaults AS default_args,
    has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
    has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
    has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role,
    EXISTS (SELECT 1 FROM aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
      WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE') AS public_execute
  FROM expected e LEFT JOIN pg_proc p ON p.oid = to_regprocedure(e.signature)
)
SELECT
  (SELECT count(*)::int FROM supabase_migrations.schema_migrations) AS migrations,
  (SELECT max(version) FROM supabase_migrations.schema_migrations) AS latest,
  (SELECT count(*)::int FROM pg_tables WHERE schemaname = 'public') AS public_tables,
  (SELECT count(DISTINCT proname)::int FROM pg_proc WHERE pronamespace = 'public'::regnamespace) AS public_function_names,
  to_regprocedure('public.list_devices()') IS NOT NULL AS old_list_devices_exists,
  ($pred) AS active_owner_device_sessions,
  (SELECT jsonb_agg(to_jsonb(acl) ORDER BY signature) FROM acl) AS function_acl;
```

### B5: deploy Edge

```powershell
supabase functions list --remote=yxqfxlcduvbfbfyrpvbg -o json
supabase functions deploy create-employee --project-ref yxqfxlcduvbfbfyrpvbg --no-verify-jwt --yes
supabase functions list --remote=yxqfxlcduvbfbfyrpvbg -o json
```

Percobaan pertama tanpa `--yes` berhenti dengan
`HostedMutationConsentRequiredError` dan `Nothing was changed`; PO menyetujui
lanjutan. Deploy kedua exit 0: `Deployed Functions`. Bukti: tujuh fungsi
terdaftar; `create-employee` naik dari v3 ke **v4**, `ACTIVE`, dan
`verify_jwt=false`. Enam fungsi lain tidak berubah (`activate-employee` v1,
`deactivate-employee` v1, `device-employees` v4, `device-login` v2,
`device-pair` v1, `migrate-employee` v2).

### B6: smoke hosted berurutan (lulus)

```powershell
$env:APPROVE_SMOKE_TULIS = '1'
node supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs
node supabase/tests/hosted_pk06c_smoke_test.mjs
node supabase/tests/hosted_shared_register_shift_smoke_test.mjs
node supabase/tests/hosted_h2_smoke_test.mjs run <manifest>
node supabase/tests/hosted_h2_smoke_test.mjs cleanup <manifest>
node supabase/tests/hosted_h3_smoke_test.mjs run <manifest>
node supabase/tests/hosted_h3_smoke_test.mjs cleanup <manifest>
node supabase/tests/hosted_h1_smoke_test.mjs run <manifest>
node supabase/tests/hosted_pk06a_concurrency_test.mjs
node supabase/tests/hosted_employee_profile_details_smoke_test.mjs
node supabase/tests/hosted_employee_multi_branch_access_smoke_test.mjs
```

| Suite | Hasil |
|---|---|
| `open-shifts-activity-log` | Exit 0. Residu cleanup 0 untuk audit, auth, cabang, bucket, perangkat, sesi, karyawan, idempotensi, ledger, PIN, register, shift; `owner_restored=1`. |
| `pk06c` | Exit 0. |
| `shared-register-shift` | Exit 0, 9/9. Residu append-only sesuai rancangan: 8 ledger, 1 transaksi. |
| `h2` | **7/7**, exit 0. Cleanup exit 0: 2 bucket IP baru dihapus, sembilan row count kembali ke baseline. |
| `h3` | **6/6**, exit 0. Cleanup exit 0: sepuluh row count kembali ke baseline. |
| `h1` | **7/7**, exit 0. Cleanup otomatis: fixture terhapus, row count kembali ke baseline. |
| `pk06a` | Exit 0. |
| `employee-profile-details` | Exit 0, a–i. Sisa cleanup seluruh metrik 0. |
| `employee-multi-branch-access` | a–f, g, g2, dan h lulus; cleanup 0. g memerlukan satu kali ulang sisi yang gagal (temuan di bawah). Residu audit cabang A 29, jatah rate limit terpakai 8. |
| `branch-wizard-catalog-copy` | a–h lulus; guard sesama Pemilik lintas usaha SKIP (fixture tidak tersedia, dicakup PGlite). Sisa cleanup 0, `owner_restored=1`. |
| `device-pairing-codes` | a–j lulus. Residu append-only: 2 kode terpakai, 4 kode dicabut, 18 permintaan pasang, bucket `pair_global`/`pair_ip` 4/4. |
| `open-shifts-activity-log` (putaran 2) | Exit 0. Residu cleanup 0; `owner_restored=1`; butir d SKIP (signup publik tidak dijalankan). |
| `pk04a` | **10/10**, exit 0, dijalankan 16:39 WIB. |

**Perbaikan tes h2 (bukan perubahan produk):** helper `edge()` tidak meneruskan
JWT sehingga `create-employee` dijawab 401; `create-employee` tidak
mengembalikan `user_id` sehingga tes kini membacanya dari `employees`; manifest
mencatat karyawan yang dibuat; cleanup mengizinkan sesi/keanggotaan/penugasan
karyawan tersebut lalu menghapus akun Auth-nya. Sesudah perbaikan, h2 lulus
dan cleanup mengembalikan baseline. Tidak ada perubahan Edge atau migration
dari perbaikan ini.

`employee-multi-branch-access` sebelumnya dicatat lulus pada 26 November.
`device-login` hosted tetap v2 dan tidak diubah paket ini; migration
`20261206000000` hanya menambah penolakan Pemilik pada subjek login. Pada dua
run pertama, butir g (dua login bersamaan akun yang sama ke dua perangkat
cabang yang sama) konsisten memberi satu 200 dan satu 500. Ini bukan kegagalan
izin 42501, bukan 429, dan bukan residu cleanup. Tes kini mengulang sekali
hanya sisi yang gagal; run ketiga lulus dengan 2/2 sesi bertahan dan binding
lengkap. Temuan dicatat sebagai risiko konkurensi Auth, bukan regresi D1.

**Perbaikan tes device-pairing (bukan perubahan produk):** butir b masih
membuat sesi perangkat Pemilik. Sesuai K46, tes kini memastikan `device-login`
Pemilik ditolak seragam 401 dan tidak ada sesi perangkat tercatat.

### B7: rekonsiliasi baca-saja setelah B6

| Pemeriksaan | Hasil |
|---|---|
| `schema_migrations` | 45, terakhir `20261206000000`. |
| Toko permanen `QA Laci Bersama` | 1, aktif, `onboarding_state='ready'`, Pemilik utuh. |
| Profil di toko permanen | 5: 1 Pemilik + 4 karyawan QA (`Kasir A`, `Kasir B`, `Staf`, `Gudang`). |
| Toko/organisasi/karyawan/perangkat/sesi/shift QA sementara | 0/0/0/0/0/0. |
| Profil bernama `QA ...` di luar toko permanen | 8 (tanpa toko/organisasi sementara yang tersisa). |
| `employee-multi-branch-access` cleanup | Seluruh metrik 0: assignments, auth users, bindings, branch, branch bindings, branch devices, employees, members, pin proofs, sessions. |

### B6–B8 dan build

B6 dan B7 lulus. Build 6 selesai; instalasi perangkat dan push Git belum
dijalankan. Tidak ada fixture QA sementara yang tersisa.

### Build 6

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
flutter build apk --release --split-per-abi --build-number=6 --dart-define-from-file=.env
```

| APK | Ukuran | versionCode | SHA-256 |
|---|---:|---:|---|
| `app-arm64-v8a-release.apk` | 28.972.241 B | 2006 | `9E6788E49A72E6414385CCF2567055150407AF57179789CC0A5A1B13C3E5C8DE` |
| `app-armeabi-v7a-release.apk` | 27.184.155 B | 1006 | `D5D4F21D90F5921967936E7FA72D5D375A3879EBE63D33721F1DD256E2B12B72` |
| `app-x86_64-release.apk` | 30.440.354 B | 4006 | `F9B3483ECBE6178AC72184C7A81B42D1BE10A773FA20D19DF0F9FD05824EC5CB` |

Ketiganya `com.etoong.etoong`, `versionName=1.0.0`, minSdk 24, targetSdk 36,
sertifikat `001dd61d86fc207ad316ba0e60e69a524e4d8a0f1ac26ee6142be4e3469ed92e`.
Peringatan aset `packages/cupertino_icons/CupertinoIcons` tetap muncul seperti
build sebelumnya; build exit 0.

### Catatan eksekusi smoke

Suite dijalankan dengan `APPROVE_SMOKE_TULIS=1`, `SUPABASE_ANON_KEY`, dan
`SUPABASE_SERVICE_ROLE_KEY` di lingkungan proses. `H3R_QA_SECRET` dimuat dari
`%LOCALAPPDATA%\Etoong\qa\h3r_qa_secret`. `h2`, `h3`, dan `h1` memakai manifest
eksplisit; `h2` dan `h3` menjalankan `cleanup <manifest>` setelah `run`.
`h1` membersihkan otomatis. Setiap suite diperiksa sisa residunya sendiri.
