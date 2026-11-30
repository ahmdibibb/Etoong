# Runbook rollout klien Etoong

Panduan untuk project klien baru dan upgrade berikutnya. Nilai yang perlu
dipilih dicatat di akhir. Bukti rilis Etoong Dev adalah acuan urutan kerja;
kelulusan di Etoong Dev tidak membuktikan kesiapan project klien.

## 1. Prasyarat per klien

- Siapkan project Supabase baru per klien. Satu project dapat memuat beberapa
  cabang; cabang dalam project yang sama dapat berbagi kuota Auth. Pisahkan
  project klien dari Etoong Dev (`docs/PK06C_DESIGN.md:125`,
  `docs/PRD.md:409–417`).
- **Keputusan PO:** nama dan region project, pemilik akun/organisasi Supabase,
  operator yang mendapat akses deploy dan pemulihan, serta lingkungan untuk
  rehearsal. Catat project ref dan commit aplikasi di catatan rilis tanpa
  menyimpan nilai kunci.

## 2. Pembuatan database

| Jalur | Kapan dipakai dan apa yang dibuktikan |
|---|---|
| `supabase/complete_fresh_setup.sql` | Rekomendasi untuk project Supabase baru yang kosong. Builder mengambil `schema.sql`, SQL legacy, dan migration aktif berurutan; snapshot diuji dari DB kosong di PGlite. Terapkan sekali dari commit rilis, bukan pada DB operasional (`supabase/tests/build_fresh_setup.mjs:12–55,82–125`, `docs/DATABASE.md:310–312`). |
| `db push` seluruh migration aktif | Jalur upgrade untuk database yang sudah memiliki baseline dan riwayat migration yang benar. Daftar migration saja tidak membuat baseline kosong: migration pertama langsung mengubah `public.stores`. Jangan menerapkan snapshot lalu me-replay semua migration di atasnya (`supabase/migrations/20261102000000_phase1_business_onboarding.sql:1–15`, `supabase/tests/build_fresh_setup.mjs:19–55`, `docs/H1_DB_PUSH_REVIEW.md:225–235`). |

Snapshot membangun schema aplikasi, termasuk tabel, RPC, RLS, trigger, dan seed
referensi seperti `business_types`. Ia memasang trigger pada `auth.users` dan
memuat `CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions`.
Project Supabase harus sudah menyediakan schema/role platform; shim Auth dan
`pgcrypto` dari tes lokal tidak ikut ke snapshot. Snapshot tidak membuat
bucket atau memulihkan objek Storage, tidak menjadwalkan cron, dan tidak
membuat riwayat `supabase_migrations`, akun Auth klien, deploy Edge, atau
pengaturan Auth. Fungsi pembersihan batas laju dicatat sebagai manual tanpa
`pg_cron` (`supabase/complete_fresh_setup.sql:159–165,2619,24395,24564–24590`,
`supabase/tests/build_fresh_setup.mjs:66–125`).

Fresh juga membawa objek dari baseline legacy yang berbeda dari Etoong Dev,
misalnya trigger `set_products_updated_at`; bandingkan signature, ACL, trigger,
dan baseline target masing-masing. Jangan menggunakan jumlah fungsi Etoong
Dev sebagai satu-satunya syarat fresh. **Keputusan PO:** setujui jalur
bootstrap; sebelum upgrade pertama, buktikan bagaimana versi dalam snapshot
dicatat di riwayat sampai dry-run hanya memuat migration baru. Prosedur
adopsi riwayat project klien belum diketahui; jangan menandai riwayat dengan
asumsi (`docs/ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md:150–155,198–210`).

## 3. Edge Function

Ketujuh fungsi berhenti bila loader tidak mendapatkan tiga nama ini:
`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ANON_KEY`. Tabel
menyebut pemakaian tiap kunci; nama yang tidak dipakai langsung oleh handler
tetap wajib bagi loader. Service-role hanya untuk runtime Edge. Tes Node
memakai dependensi palsu dan tidak membuktikan konfigurasi runtime hosted
(`supabase/functions/_shared/edge.ts:9–20,32–46,67–83`,
`supabase/functions/tests/handlers.test.mjs:629–640`,
`supabase/functions/tests/device_login.test.mjs:17–54`,
`supabase/functions/tests/device_pair.test.mjs:23–30`).

| Fungsi | Env yang dipakai | `verify_jwt` gateway dan bukti |
|---|---|---|
| `create-employee` | Ketiganya: URL dan anon untuk `verifyCaller`, service-role untuk admin. `supabase/functions/create-employee/index.ts:8–21` | `false`; `docs/PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md:111–116`, `docs/H1_DB_PUSH_REVIEW.md:230–235`. |
| `deactivate-employee` | Ketiganya: URL dan anon untuk `verifyCaller`, service-role untuk admin. `supabase/functions/deactivate-employee/index.ts:6–16` | `false`; `docs/PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md:111–116`. |
| `activate-employee` | Ketiganya: URL dan anon untuk `verifyCaller`, service-role untuk admin. `supabase/functions/activate-employee/index.ts:6–16` | `false`; `docs/PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md:111–116`. |
| `migrate-employee` | Ketiganya: URL dan anon untuk `verifyCaller`, service-role untuk admin. `supabase/functions/migrate-employee/index.ts:8–21` | `false`; `docs/H1_DB_PUSH_REVIEW.md:230–235`. |
| `device-employees` | URL dan service-role untuk admin; anon wajib bagi loader. `supabase/functions/device-employees/index.ts:5–9` | `false`; `docs/REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md:11,123`. |
| `device-login` | URL dan service-role untuk admin, anon untuk verifikasi OTP. `supabase/functions/device-login/index.ts:5–15` | `false`; `docs/PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md:83–88`. |
| `device-pair` | URL dan service-role untuk admin; anon wajib bagi loader. `supabase/functions/device-pair/index.ts:5–10` | `false`; `docs/DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md:155–156`. |

Repo tidak memiliki `supabase/config.toml`; bukti di atas berasal dari
catatan deploy, bukan inferensi dari `index.ts`. `verify_jwt=false` tidak
menonaktifkan verifikasi mandiri GoTrue di fungsi karyawan atau pemeriksaan
perangkat/kode di fungsi perangkat. Setelah database dan ACL lolos, deploy
empat fungsi karyawan, lalu `device-employees`, `device-login`, dan
`device-pair`. Iterasi dalam kelompok dibuat untuk memudahkan verifikasi,
bukan urutan dependensi yang terbukti. Periksa tujuh fungsi aktif dan nilai
`verify_jwt` pada target, lalu catat versi serta setting aktual di manifest
rilis tanpa nilai env. Aplikasi menyusul sesudah Edge
(`docs/PK06B_DESIGN.md:89–107`, `docs/PK06C_DESIGN.md:75–87,118–125`,
`docs/H1_DB_PUSH_REVIEW.md:119–123,230–235`,
`docs/H3_DB_PUSH_REVIEW.md:15–18`).

## 4. Pengaturan Auth per klien

| Pengaturan | Syarat atau keputusan |
|---|---|
| Konfirmasi email | D11 ditunda dan gate aplikasi masih mengandalkan verifikasi email. Pertahankan jalur konfirmasi yang diuji sampai PO menyetujui perubahan D11 tersendiri. Uji signup, resend, dan pemulihan dengan email uji nyata (`docs/PLAN_ALUR_PRODUK.md:520–530`, `lib/services/auth_service.dart:30–61`). |
| Site URL dan redirect | **Keputusan PO:** Site URL per klien. Daftarkan redirect yang dipakai build saat ini, `etoong://auth-callback` dan `etoong://reset-password`, lalu buktikan kedua tautan kembali ke build yang benar (`lib/services/auth_service.dart:7–8,30–61`). |
| SMTP dan kuota pengiriman | **Keputusan PO:** penyedia, pengirim, domain, dan kuota SMTP produksi. Catat batas kirim email bawaan Supabase yang berlaku pada project dan jangan mengasumsikannya cukup untuk produksi. Angka batas kirim tidak tercatat di repo; skip signup hosted karena email nyata dan batas Auth bukan tolok ukur SMTP (`docs/ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md:127–129,156–159`). |
| Kata sandi | Form daftar dan reset mensyaratkan minimal 8 karakter. Selaraskan pesan aplikasi dengan kebijakan hosted; syarat tambahan **Keputusan PO** (`lib/screens/auth/register_screen.dart:174–188`, `lib/screens/auth/reset_password_screen.dart:73–90`). |
| JWT expiry | Target rollout tercatat 900 detik, ditetapkan di pengaturan Auth per project dan bukan migration. Verifikasi setting target; catatan ini bukan bukti bahwa 900 detik telah diterapkan (`docs/PK06C_DESIGN.md:127–137,247–249`). |
| Token verifications dan batas laju | OPS-ROLLOUT.T2 meminta batas token verifications dinaikkan per klien: setiap login PIN memakai satu verifikasi GoTrue dari IP Edge. Ukur pergantian shift dan konkurensi lintas cabang, lalu tetapkan ambang hosted bersama PO. Bedakan batas aplikasi (25/5 menit per toko/perangkat/IP dan 300/jam per toko/IP bila tersedia), batas verifikasi GoTrue, batas refresh, dan batas kirim email. Angka uji Etoong Dev tidak menjadi nilai produksi (`docs/PLAN_ALUR_PRODUK.md:565–566`, `docs/PK06C_DESIGN.md:99–101,118–125,247`, `supabase/functions/device-login/handler.ts:169–188`). |

## 5. Build dan penandatanganan Android

1. Siapkan konfigurasi per klien dengan nama kunci `SUPABASE_URL` dan
   `SUPABASE_ANON_KEY`. Pakai `.env` atau file setara di luar repo dan
   `--dart-define-from-file=<file-klien>`. Build per project; service-role
   tidak masuk APK. Rekam commit, project ref, `applicationId`, nama versi,
   nomor build, ABI, dan sidik jari sertifikat, tanpa nilai env
   (`.env.example:1–10`, `lib/config/supabase_config.dart:3–25`,
   `android/app/build.gradle.kts:22–30`).
2. Contoh format build: `flutter build apk --release --split-per-abi --dart-define-from-file=<file-klien> --build-name=<versi> --build-number=<nomor>`.
   Tentukan nomor yang lebih tinggi dari artefak sebelumnya dan periksa
   `versionCode` aktual per ABI. Build 4 UAT memakai 2004 untuk ARM64 dan
   4004 untuk x86_64. `applicationId` saat ini `com.etoong.etoong`;
   instalasi berdampingan dan identitas tiap klien adalah **Keputusan PO**
   (`pubspec.yaml:4`, `android/app/build.gradle.kts:22–37`,
   `docs/PLAN_ALUR_PRODUK.md:678`).
3. PO membuat keystore sendiri setelah UAT. Di mesin tepercaya, pilih lokasi
   absolut di luar repo dan alias, jalankan format berikut, lalu jawab
   prompt kata sandi secara interaktif:

   ```text
   keytool -genkeypair -keystore "<path-absolut-di-luar-repo>.jks" -storetype JKS -alias "<alias>" -keyalg RSA -validity <hari>
   keytool -list -keystore "<path-absolut-di-luar-repo>.jks" -alias "<alias>"
   ```

   Tentukan masa berlaku sesuai kanal distribusi. Simpan cadangan keystore
   terenkripsi dengan akses terbatas, uji pemulihan dari salinan, dan simpan
   kata sandi di pengelola rahasia yang disetujui PO. Jangan memasukkan kata
   sandi ke repo, command line, atau chat. Ini langkah yang diusulkan untuk
   OPS-ROLLOUT.T3; saat ini Gradle memakai kunci debug untuk release lokal
   (`docs/PLAN_ALUR_PRODUK.md:559`, `android/app/build.gradle.kts:33–37`).
4. Format yang diusulkan untuk `android/key.properties` lokal, dengan path
   absolut (di Windows bisa ditulis dengan `/`):

   ```properties
   storeFile=<path-absolut-di-luar-repo>
   storePassword=<rahasia-lokal>
   keyAlias=<alias>
   keyPassword=<rahasia-lokal>
   ```

   Perubahan Gradle yang diperlukan: baca properties dari root Android,
   buat konfigurasi signing produksi dengan empat field tersebut, pilih di
   `buildTypes.release`, dan fallback ke konfigurasi debug bila file tidak
   ada. Jika file ada tetapi tidak lengkap, gagalkan build. Gate distribusi
   harus menolak artefak debug-signed meskipun fallback menghasilkan APK.
   Berkas lokal dan keystore dikecualikan oleh `.gitignore:54–59`.
5. **Peralihan tanda tangan setelah UAT.** APK dengan `applicationId` sama
   dan sertifikat berbeda tidak bisa menimpa APK debug-signed. Pada perangkat
   UAT, uninstall lebih dulu berarti data uji lokal hilang, termasuk sesi
   dan antrean yang belum terkirim. Selesaikan atau cadangkan data uji yang
   masih dibutuhkan sebelum peralihan. Bukti repo untuk upgrade tanpa
   uninstall hanya mencakup APK dengan sertifikat yang sama
   (`docs/QUALITY.md:1895–1900`).

## 6. Verifikasi minimum tanpa fixture Etoong Dev

1. **Baca-saja:** cocokkan project ref, daftar migration dengan baseline
   rilis, signature/ACL RPC, RLS, trigger, dan policy tenant. Cek tujuh fungsi
   aktif, flag JWT, serta pengaturan Auth. Gunakan katalog dan daftar rilis,
   bukan data QA Etoong Dev (`docs/ARCHITECTURE.md:49–58`,
   `docs/ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md:145–155`).
2. **Smoke tulis dengan approval terpisah:** buat usaha uji sementara dengan
   email yang dikendalikan operator. Cek signup, konfirmasi, reset, onboarding,
   perangkat, login PIN, ganti pengguna/pencabutan, dan isolasi peran/cabang.
   Jalankan satu alur laci, jual tunai, struk, void, tutup, dan cocokkan laporan
   dengan transaksi server. Catat cleanup dan residu ledger yang memang
   append-only. Gunakan checklist perangkat sebagai dasar manual, bukan
   bukti sudah lulus di klien (`docs/ARCHITECTURE.md:60–88,169–177`,
   `docs/QUALITY.md:1942–1968,1970–1984`).
3. **Bisa dipakai ulang lokal:** `test:pglite`, `build:fresh`, `smoke:fresh`,
   `npm run test:functions`, dan `restore:rehearsal` terhadap backup format yang
   didukung. `build:fresh` menulis ulang snapshot lokal; `smoke:fresh` memakai
   fixture sintetis PGlite, bukan GoTrue produksi (`supabase/tests/package.json:30–34`,
   `supabase/tests/build_fresh_setup.mjs:90–125`,
   `supabase/tests/smoke_fresh_setup.mjs:1–42`, `package.json:6`,
   `supabase/tests/restore_rehearsal.mjs:1–20`).
4. **Jangan jalankan suite hosted Etoong Dev apa adanya pada klien.** Contohnya
   `open-shifts-activity-log`, `branch-wizard-catalog-copy`, `device-pairing-codes`,
   dan `pk04a` mengunci ref Etoong Dev; beberapa juga bergantung pada toko
   QA, operator, perangkat, atau `H3R_QA_SECRET`. Pakai asersinya sebagai
   bahan smoke baru yang memeriksa target dan memiliki fixture/cleanup
   sendiri (`supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs:14–32,153–162,173–186`,
   `supabase/tests/hosted_branch_wizard_and_catalog_copy_smoke_test.mjs:10–15,126–129`,
   `supabase/tests/hosted_device_pairing_codes_smoke_test.mjs:34,145–156`,
   `supabase/tests/hosted_pk04a_role_enforcement_test.mjs:9–15`).

## 7. Upgrade, rollback, dan pemulihan

- Backup, preflight target dan riwayat, dry-run, approval, push, verifikasi
  database, deploy Edge yang relevan, baru rilis aplikasi. Migration
  forward-only; bila gagal di produksi, siapkan migration korektif terpisah,
  jangan edit migration yang telah diterapkan atau menjalankan snapshot
  penuh di atas data operasional (`docs/PLAN_ALUR_PRODUK.md:42–46`,
  `docs/ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md:131–137`,
  `docs/DATABASE.md:310–312`).
- `backup_staging.ps1` dapat dipakai hanya jika CLI bisa mengakses project
  target. Jika ada link lokal, ref harus cocok. Gunakan ref dan folder luar
  repo yang eksplisit; default skrip mengarah ke Etoong Dev. Verifikasi
  manifest, checksum, dan rehearsal pemulihan. Backup ini tidak mengekspor
  hash kata sandi atau token Auth, tidak mencakup file objek Storage, dan
  tidak menggantikan rencana pemulihan platform per klien
  (`supabase/scripts/backup_staging.ps1:12–45,253–293`,
  `supabase/tests/restore_rehearsal.mjs:1–20`).
- **Keputusan PO:** siapa yang boleh memulihkan, target waktu dan kehilangan
  data yang dapat diterima, retensi backup, serta kapan menghentikan trafik.
  Uji pemulihan terisolasi. Rollback APK/Edge hanya jika kompatibilitas dengan
  schema maju dan data lokal sudah terbukti.

## 8. Keputusan PO dan hal yang belum diketahui

**Keputusan PO**

1. R1: nama, region, pemilik project, operator, dan lingkungan rehearsal.
2. R2: setujui jalur bootstrap dan rencana adopsi riwayat setelah dibuktikan.
3. R3: D11, Site URL, SMTP, pengirim, dan kebijakan kata sandi per klien.
4. R4: kapasitas login saat pergantian shift dan batas Auth yang akan ditetapkan.
5. R5: identitas APK, kanal distribusi, pemilik kunci, dan jadwal pindah tanda tangan.
6. R6: siapa yang menyetujui smoke, backup, retensi, dan pemulihan.

**Belum diketahui**

1. RU1: prosedur riwayat migration untuk upgrade pertama setelah bootstrap via snapshot.
2. RU2: kuota email bawaan yang berlaku, timeout/batas Auth aktual, dan throughput PIN pada project klien.
3. RU3: kebutuhan bucket/cron/ekstensi tambahan klien dan cakupan pemulihan Auth/Storage di luar backup repo.
4. RU4: hasil smoke nyata pada project klien dan latihan pemulihan produksi.
