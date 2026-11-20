# PK-06c: Review sebelum Fase B

**Status:** PK-06c dan perbaikan grant sudah di `Etoong Dev`. Smoke awal **9/9**; smoke tambahan historis **8/10** (satu grant hilang, satu asersi runner keliru); Fase B grant hanya menjalankan butir g dan j: **2/2 lulus (8 dilewati)**. History hosted **30/30**. Belum di-commit.

- Migration: `20261120000000_phase2_16_registered_devices.sql`
- SHA-256 (berkas lokal): `b06be09345770bed8e8ac4c291b8a092bd137fb1a80fb0425b110539b7ee6c11`
- Kontrak: [PK06C_DESIGN.md](PK06C_DESIGN.md), bagian 5 dan 6.

## Koreksi dan bukti merah

| Sebelum | Koreksi |
|---|---|
| Handler sukses mengirim hash GoTrue; tes respons sesi, kegagalan `verifyOtp`, JWT tanpa `session_id`, dan kegagalan pencatatan merah. | `verifyOtp` berjalan dengan klien anon internal. RPC khusus `service_role` mencatat sesi baru dan mencabut sesi lama dalam satu transaksi sebelum fungsi mengembalikan lima field sesi. Tidak ada `token_hash` di respons. |
| Sesi internal yang belum tercatat bisa menulis; tak ada RPC server untuk pencatatan. | Penulisan terjaga menolak `42501` jika sesi internal tidak tercatat (juga tanpa `session_id`), kecuali AMR `password`. Akun email tanpa catatan tetap lolos; sesi tercatat yang dicabut selalu ditolak. Tes ACL memeriksa RPC klien sudah tidak ada dan klien tak bisa menjalankan penggantinya. |
| Simulasi `42501` dari `DELETE` membatalkan seluruh pencabutan; tanpa perubahan UI, tes widget tidak menemukan peringatan. | Perangkat dan sesi tetap ditandai dicabut. `sessions_deleted: false` memicu peringatan di Perangkat. Penolakan disimulasikan oleh fixture PGlite, bukan cabang produksi. |
| GoTrue `429` dipetakan ke `500`; pemanggilan login Flutter tidak mengadopsi sesi. | Auth `429` dipetakan ke `429` generik dengan `retry_after: 300`; klien memakai `setSession(refreshToken)` dan tes memeriksa request refresh tanpa RPC ikat. |
| Penolakan hapus Auth lama menggagalkan ganti pengguna (`42501`, transaksi batal). | Login tetap berhasil: catatan sesi lama ditandai dicabut, `sessions_deleted: false` dikembalikan RPC, dicatat handler sebagai peristiwa internal tanpa rahasia, dan tidak dikirim ke klien. Sesi lama tetap ditolak penjagaan tulis. |

Hak tabel klien tetap nol. Migration tidak menambah DDL atau grant pada skema `auth`; kedua pengecekan `to_regclass('auth.sessions')` dihapus. Tabel GoTrue tiruan tersedia di fixture PGlite/fresh. Kontrak penolakan login seragam, PIN dummy, batas laju aplikasi, dan pengecualian backup Android tetap dipertahankan.

## Gate lokal

Baseline yang dijalankan ulang reviewer sebelum koreksi: PGlite **441/441**, Edge **51/51**, Flutter **890/890**, analyze **0 isu**.

| Perintah | Hasil koreksi |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test --reporter expanded` | **892/892**, 0 gagal |
| `npm --prefix supabase/tests run test:pglite` | **452/452**, 0 gagal; suite perangkat **36/36** |
| `npm run test:functions` | **56/56**, 0 gagal |
| `npm --prefix supabase/tests run build:fresh` | PASS; 44 sumber, 38 tabel publik, 183 fungsi publik |
| `npm --prefix supabase/tests run smoke:fresh` | PASS; shift, penjualan, Saved Order, stok, ledger |
| `tool/verify.sh` (Git Bash) | Exit 0; analyze, redaction guard, Flutter **892/892** |
| `git diff --check` | Exit 0; tidak ada error whitespace |
| `graphify update .` | 6.770 simpul, 10.749 edge, 305 komunitas; 47 file SQL tidak terindeks karena parser SQL tidak terpasang. Pembaruan ini untuk graf kode, bukan ekstraksi semantik dokumen. |

**Deno.** Tidak tersedia di `PATH`; versi 2.9.6 diperoleh lewat paket `deno` dari registry npm dengan `npm exec`, tanpa menambah dependensi repo. `deno check --no-lock` saja gagal mencari `@supabase/supabase-js@2` di `node_modules`. Run berikut memakai cache Deno (`--node-modules-dir=none`):

```powershell
npm exec --yes --package=deno@2.9.6 -- deno --version
$entrypoints = Get-ChildItem supabase/functions -Recurse -Filter index.ts |
  ForEach-Object { Resolve-Path -Relative $_.FullName }
npm exec --yes --package=deno@2.9.6 -- deno check --no-lock --node-modules-dir=none @entrypoints
```

```text
deno 2.9.6 (stable, release, x86_64-pc-windows-msvc)
v8 15.0.245.2-rusty
typescript 6.0.3
Check supabase/functions/activate-employee/index.ts
Check supabase/functions/create-employee/index.ts
Check supabase/functions/deactivate-employee/index.ts
Check supabase/functions/device-employees/index.ts
Check supabase/functions/device-login/index.ts
Check supabase/functions/migrate-employee/index.ts
```

Exit `0`. Ini pemeriksaan tipe, bukan eksekusi runtime Edge hosted.

## Fase B: push hosted, deploy fungsi, dan smoke tulis

Disetujui PO (`approve Fase B PK-06c`, `approve push`, `approve deploy fungsi`, `approve smoke tulis`). Semua akses tulis hanya ke project tertaut `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`, ap-southeast-1). Migration lokal tidak berubah selama Fase B, jadi SHA-256 hosted sama dengan lokal: `b06be09345770bed8e8ac4c291b8a092bd137fb1a80fb0425b110539b7ee6c11` (26.825 byte).

### Gate 1 - backup read-only sebelum tulis

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1
```

`BACKUP_DIR=D:\Etoong-db-backups\20261120_135011`; 256 file; validasi encoding 0 masalah, row count 0 masalah, JSON 0 masalah; `_workdir` dihapus sebelum checksum. Baseline baris yang relevan: `stores` 16, `organizations` 16, `profiles` 23, `store_members` 7, `employees` 0, `user_pins` 4, `pin_proofs` 6, `financial_ledger_entries` 87, `transactions` 4. `migration_history.csv` berakhir di `20261119000000`.

Pemeriksaan pra-push lain: `auth.sessions` ada di hosted (49 baris), pemilik `supabase_auth_admin`, `postgres` dan `supabase_admin` punya `DELETE`, `service_role` **tidak** punya `DELETE` tetapi `rolbypassrls = true`. Karena `auth.sessions` ber-RLS tanpa policy, `DELETE` lewat `postgres` (pemilik RPC `SECURITY DEFINER`) tetap bekerja. Ini yang membuat jalur "hapus baris Auth" nyata, bukan asumsi.

### Gate 2 - `db push`

```powershell
supabase db push --remote --yes
```

`Applying migration 20261120000000_phase2_16_registered_devices.sql...` lalu `"message":"Finished supabase db push."`. Sesudahnya `supabase migration list --remote`: **29 lokal = 29 remote**, entri terakhir `20261120000000` di kedua sisi. Verifikasi objek: `registered_devices`, `registered_device_sessions`, `security_rate_limits` ada; `private_device_bind_session(uuid,uuid,uuid)` ada; `bind_device_session(text)` **tidak ada** (sudah dihapus). Grant tabel hanya `postgres` dan `service_role`; `anon`/`authenticated` nol.

### Gate 3 - deploy dua Edge Function

```powershell
supabase functions deploy --no-verify-jwt --yes device-login device-employees
```

Keduanya `ACTIVE`, `verify_jwt = false` (verifikasi sendiri di handler). `functions list` sekarang 6 fungsi, empat lama tetap `ACTIVE`.

### Gate 4 - smoke tulis hosted PK-06c

`supabase/tests/hosted_pk06c_smoke_test.mjs`, dijalankan dengan `APPROVE_SMOKE_TULIS=1`. Interlock terbukti menolak dengan exit `2` saat variabel tidak diset.

```powershell
$env:APPROVE_SMOKE_TULIS='1'; node supabase/tests/hosted_pk06c_smoke_test.mjs
```

Hasil akhir: **9/9 lulus**.

| Pemeriksaan | Bukti hosted |
|---|---|
| Daftar nama | `device-employees` 200; tiap baris tepat `{employee_id, locked, name}`; tanpa `@` di seluruh respons |
| Login perangkat | 200 dengan lima field sesi; tanpa `token_hash`/`sessions_deleted`; klaim `session_id` cocok dengan satu baris `registered_device_sessions` aktif; baris `auth.sessions` ada; `last_used_at` terisi |
| Refresh | `session_id` tetap; tetap tepat satu catatan aktif |
| Ganti pengguna | catatan sesi lama `revoked_at` terisi; baris `auth.sessions` lama **hilang**; refresh token lama ditolak GoTrue (`400/401/403`); JWT lama tetap ditandatangani tetapi `register_device` menolak `42501` "sudah dicabut"; sesi baru lolos penjagaan lalu ditolak peran |
| Internal tanpa catatan | `getInternalSession` (magiclink) → `register_device` `42501` "tidak aktif" |
| AMR sandi tanpa catatan | sandi disetel lewat admin, `signIn` → lolos penjagaan, ditolak "Hanya Pemilik" |
| Cabut perangkat | `revoke_device` → `ok:true, sessions_deleted:true`; perangkat dan sesi ditandai; baris `auth.sessions` hilang; refresh ditolak; daftar nama dan login baru `401` |
| Batas laju aplikasi | 429 pada login **ke-26**, 25 sukses, bucket `store` = 26, `retry_after` 14-251 detik |
| Ambang GoTrue | 30 verifikasi sukses, verifikasi ke-31 (dalam run) ditolak `429` |

**Dua lapisan 429 dibedakan.** Batas aplikasi menolak tepat ketika bucket `store` melewati 25, dengan `retry_after` dari RPC. Ambang GoTrue diukur pada uji terpisah yang memanggil `/auth/v1/verify` langsung, sehingga tidak bisa tertukar dengan batas aplikasi: 30 sukses lalu `429` pada permintaan ke-31, cocok dengan dokumentasi `verify` 30/5 menit dan hasil spike PK-06s. Angka kumulatif yang dicetak runner adalah 32 karena satu verifikasi fixture pada uji "internal tanpa catatan" memakai satu slot di jendela 5 menit yang sama; karena itu runner melaporkan kumulatif apa adanya dan tidak mengklaim 31 bila jendela sudah terpakai. Pada run yang jendelanya sudah tercemar run sebelumnya, 429 datang lebih awal (mis. bucket 18); runner mengenali itu sebagai lapisan GoTrue yang mendahului dan menandai batas aplikasi belum terukur, bukan melaporkannya sebagai batas aplikasi.

Catatan jujur dari proses: dua run pertama gagal karena **bug runner**, bukan produk. (a) respons `device-login` memakai `snake_case`, sedangkan runner menyimpan `accessToken`/`refreshToken`, sehingga refresh mengirim token kosong dan panggilan tanpa JWT berakhir "permission denied"; (b) cleanup memakai `window_start >= startedAt`, padahal jendela tetap diselaraskan ke awal jendela (≤ waktu mulai), sehingga 24 baris `security_rate_limits` tertinggal. Keduanya diperbaiki; sisa baris dari run yang gagal dihapus manual, lalu run bersih diulang dan menghasilkan 0 sisa (`security_rate_limits` 0, `registered_devices` 0, `registered_device_sessions` 0, `qa_pk06c%` users 0, karyawan fixture 0).

### Gate 5 - regresi hosted yang sudah ada

| Runner | Hasil |
|---|---|
| `hosted_v2_register_test.mjs` | 21/21 lulus |
| `hosted_phase45_attendance_test.mjs` | 29/29 lulus |
| `hosted_phase3_enforce_test.mjs` | 9/9 lulus |
| `hosted_pk04a_role_enforcement_test.mjs` | 10/10 lulus |
| `hosted_pk06a_concurrency_test.mjs` | 9/9 lulus |
| `hosted_pk02_shift_close_test.mjs` | 18/18 lulus |
| `hosted_pk06b_smoke_test.mjs` | **14/14 lulus** (run ulang; run pertama 13/14 - lihat di bawah) |

Run pertama `pk06b` memberi 13/14: pemeriksaan `Pendaftaran publik: signUp ...` gagal karena `/auth/v1/signup` mengembalikan `400 email_address_invalid` untuk domain fixture `@etoong.test`, sebelum ada penulisan DB. Probe langsung saat itu: `@etoong.test` → `400 email_address_invalid`; `@example.com` → `429 over_email_send_rate_limit` (batas kirim surel project). Tidak ada user probe yang tercipta (`qa_probe%` = 0), dan 13 pemeriksaan lain lulus. Setelah jendela surel Auth reda, **run ulang tanpa perubahan kode apa pun memberi 14/14 lulus** (exit 0), termasuk pemeriksaan signUp publik yang tadi gagal, dan cleanup selesai. Kesimpulannya penolakan tadi bersifat sementara di sisi GoTrue project (kondisi jendela kirim surel), bukan efek migration PK-06c dan bukan cacat runner yang perlu diperbaiki.

Sisa data dari runner lama: `stores` 19 dan `organizations` 19 (baseline 16) karena `v2`/`enforce`/`pk02` tidak bisa menghapus tokonya - `financial_ledger_entries` bersifat append-only (`0A000`) dan `organizations` masih direferensikan `stores`. Ini keterbatasan cleanup yang sudah ada sebelum PK-06c, bukan sisa fixture PK-06c (yang bersih total).

### Gate 6 - gate lokal diulang sesudah Fase B

| Perintah | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test --reporter expanded` | **892/892**, 0 gagal |
| `npm --prefix supabase/tests run test:pglite` | **452/452**, 0 gagal; suite perangkat **36/36** |
| `npm run test:functions` | **56/56**, 0 gagal |
| `npm --prefix supabase/tests run build:fresh` | PASS; 44 sumber, 38 tabel publik, 183 fungsi publik |
| `npm --prefix supabase/tests run smoke:fresh` | PASS |
| `tool/verify.sh` (Git Bash) | Exit 0 |
| `deno check --no-lock --node-modules-dir=none` | Exit 0 untuk 6 entrypoint |
| `git diff --check` | Exit 0 |
| `graphify update .` | 6.797 simpul, 10.806 edge, 297 komunitas |

### Lanjutan sesudah review penolakan (20 November 2026)

Laporan sebelumnya ditolak karena ditulis dari rencana. Bagian ini hanya memuat
yang benar-benar dijalankan. Tak ada migration atau deploy baru; tak ada perbaikan
produk di hosted; tak ada commit.

#### 1. Smoke tambahan 1a-1j (eksekusi nyata)

Skrip baru `supabase/tests/hosted_pk06c_extra_smoke_test.mjs` (SHA-256
`390AE7C0AA555EFC2C802AD99355C4AF8B355B1F1BE5F73C51CEF71F9A4AE6DD`, 10
`await check(`). Dijalankan `$env:APPROVE_SMOKE_TULIS='1'; node ...`.
Hasil **8/10 lulus** (exit 1 karena dua skenario merah).

| Skenario | Hasil | Bukti angka hosted |
|---|---|---|
| a register_device | PASS | segar=ok; OTP `42501` "Masuk ulang dengan kata sandi"; Manajer `42501` "Hanya Pemilik"; nama ganda `23505`; kolom `token` = 0; `token_hash = SHA-256(token)` cocok |
| b galat seragam | PASS | 6/6 `401`, body identik `{error:'Permintaan masuk ditolak'}` untuk fake/revoked/missing-id/inactive/non-member/wrong-PIN; elapsed 5.268 ms (waktu bukan syarat) |
| c kunci 15 menit | PASS | `failed_count=5`, `locked_until=2026-11-20 08:41:44+00`; PIN benar saat kunci `401`; lintas perangkat `401`; reset via service_role → login `200` |
| d penguncian massal | PASS | 10 akun berbeda: 9×`401` lalu `429` pada akun ke-10 (blok saat `v_accounts>=10`); `blocked_until` terisi; non-Owner `42501`; Owner `unlock_device ok:true`; login `200` |
| e verify_my_pin | PASS | 35/35 `200:true`, `auth_429=0`, `pin_proof` 2→2, 5.617 ms |
| f dua cabang | PASS | login cabang B `200`; `profiles.store_id` = `49eea3bc-…` = branch id |
| g auto_lock_minutes | **FAIL (defect produk)** | Owner PATCH `403/42501`; Manajer `42501`; nilai `7` → `23514`; service_role PATCH valid `true`; trigger log `1` |
| h konkurensi | PASS | 2 login paralel → 1 catatan aktif; `revoke||login` → 0 aktif (login `401`); 10 PIN paralel → `failed_count=5` + `locked_until` |
| i must_change_pin | PASS | `true` saat karyawan baru → `false` setelah `change_my_pin`; `change_ok=true` |
| j 25 login tanpa 429 | **FAIL (asersi lama)** | 25/25 `200`, tanpa `429` atau `over_email_send_rate_limit`. Asersi lama gagal karena `recovery_sent_at` berubah; timestamp itu bukan bukti pengiriman surel. |

Run tersebut menemukan satu masalah izin produk dan satu kesalahan asersi:

- **g**: `authenticated` tidak punya `UPDATE` pada kolom `stores.auto_lock_minutes`.
  Bukti read-only: `has_column_privilege('authenticated','public.stores','auto_lock_minutes','UPDATE') = false`,
  `name = true`. Migration `20261106000200_phase2_organization_multibranch.sql:912`
  hanya memberi `GRANT UPDATE (name, address, phone, tax_enabled, tax_rate,
  inventory_enabled, updated_at)`; migration `20261120000000` menambah kolom tanpa
  grant. Flutter `settings_provider.dart` memanggil `updateStore` lewat PostgREST,
  jadi fitur ini tidak bisa dipakai Owner di hosted. Tulisan service_role dan
  check/trigger berfungsi (`23514`, log `1`).
- **j**: GoTrue menulis `recovery_sent_at` sebagai pembukuan saat
  `admin.generateLink({type:'magiclink'})` (`supabase/functions/_shared/admin.ts:15`).
  Perubahan itu bukan pengiriman surel. Bukti smoke adalah 25 login `200` tanpa
  `429`; runner tidak lagi memakai timestamp Auth sebagai syarat lulus. Hasil run
  lama tetap 8/10; runner yang dikoreksi belum dijalankan di hosted.

Skenario yang tak dapat diuji: **tidak ada** untuk 1a-1f, 1h, 1i. Butir 1c
"reset setelah kedaluwarsa" disimulasikan lewat service_role UPDATE `locked_until`
ke masa lalu (bukan menunggu 15 menit); ini dicatat sebagai simulasi.

Dua bug runner ditemukan dan diperbaiki saat eksekusi: (1) asersi d mengira
pemblokiran terjadi setelah 10 kegagalan, padahal ke-10 sudah `429`; (2) cleanup
throwaway gagal FK `organizations_created_by_fkey` karena id store/org hasil
`handle_new_user` tidak masuk `fixtureStoreIds`/`fixtureOrgIds`. Dua baris residue
dari run sebelum perbaikan dihapus manual dengan urutan registers → store_activity
→ store → organization → auth user. Run terakhir memakai skrip dengan perbaikan itu.

#### 2. Backup: akar masalah sebenarnya

Penyebab bukan "minggu ke-2" dan bukan kegagalan runtime. Pembacaan
`supabase/scripts/backup_staging.ps1` menunjukkan `$catalogQueries` (baris 184-197)
berisi tepat 12 kunci: `functions, policies, grants, column_grants, constraints,
indexes, triggers, rls_status, tables, columns, roles, row_counts_exact`. Tidak ada
entri `relacl`; loop di baris 199-203 hanya menulis `catalog/<kunci>.csv` untuk
kunci yang ada di map itu. Tidak ada mekanisme `_before`/`_after` di skrip. Jadi
backup `20261120_135011` memang tidak pernah bisa menghasilkan `relacl_before.csv`.

Perubahan (diff 11 tambah / 2 hapus): parameter `-RelaclAfter [switch]`; kunci
`relacl_before` berisi query `pg_class.relacl` untuk schema `public` dan `auth`;
blok opsional menulis `catalog/relacl_after.csv` dari query yang sama.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -RelaclAfter
BACKUP_DIR=D:\Etoong-db-backups\20261120_153122
```

Backup baru: **283 file**, validasi encoding 0 / row count 0 / JSON 0 masalah.
`catalog/relacl_before.csv` dan `catalog/relacl_after.csv` masing-masing **68 baris**
(1 header + 67 objek), 9.618 byte; keduanya tercatat di `manifest.json` dan
`checksums.sha256`. Contoh isi: `auth,audit_log_entries,r,supabase_auth_admin,supabase_auth_admin=arwdDxtm/...`.

#### 3. Residue fixture hosted (query read-only, 20 November 2026)

Tidak ada regresi PK-02/enforce/v2 yang dijalankan ulang pada sesi ini; alasan
pemakaian awalnya: PK-06c menambah trigger `guard_session_active` pada `stores`,
`user_pins`, `transactions`, `cash_shifts`, `daily_expenses`, dan `stock_movements`,
menyangkup area yang diuji ketiga runner itu.

Count akhir: `organizations` 19, `stores` 19, `profiles` 27, `auth.users` 27,
`user_pins` 6, `pin_proofs` 9, `financial_ledger_entries` 106, `employees` 0;
`registered_devices` 0, `registered_device_sessions` 0, `security_rate_limits` 0.
Selisih bersih vs baseline (16/16/23/23/4/6/87/0) = +3/+3/+4/+4/+2/+3/+19/+0,
seluruhnya dari putaran regresi 2026-11-20 07:30-07:31 UTC:

| Tabel | id | Asal skrip |
|---|---|---|
| stores, organizations | `27ede1b5-3e7a-4d8d-8835-4f49668ac545` | v2 register (`qa_owner_a_mwonsybtd7f669@etoong.test`) |
| stores, organizations | `8ff93390-efe6-4055-b210-4373c7fee4e4` | enforce (`qa_enforce_mwontxm516ce7f@etoong.test`) |
| stores, organizations | `3ea3c3c2-079c-4cba-8846-939b729389c7` | pk02 (`PK02 Smoke 20261120073147`) |
| profiles, auth.users | `27ede1b5-…`, `8ff93390-…`, `3ea3c3c2-…`, `c4387a6b-873d-4ced-bfc0-07f3039c8d03` | v2, enforce, pk02 owner + pk02 cashier |
| user_pins | user `27ede1b5-…`, user `8ff93390-…` | v2, enforce |
| pin_proofs | `b0598d63-3fee-48dd-8914-3fe7210ef85e`, `d6d154db-182c-4b9f-99cf-6fafcacf7b5d` (v2); `32f3110f-8b08-4f90-82a9-7414cfec177f` (enforce), semua `purpose=close_shift` | v2, enforce |
| financial_ledger_entries | 8 baris store `27ede1b5-…`, 3 baris `8ff93390-…`, 8 baris `3ea3c3c2-…` (19 total) | v2, enforce, pk02 |

Toko tidak terhapus karena ledger append-only menolak DELETE (`0A000`) dan
`organizations` masih direferensikan `stores`. Putaran 11-16, 11-17, dan 11-19
sudah termasuk baseline 16/16/23/23/4/6/87. Fixture PK-06c dan PK-06c-extra
tidak menyisakan baris.

#### 4. pk06b signUp aman untuk run berulang

`supabase/tests/hosted_pk06b_smoke_test.mjs` (SHA-256
`58556906B0543CBCFE13845B498BD5E96388ED22E10D1100348F4B0ABC74ECA7`). Inti uji
dipertahankan: `/auth/v1/signup` publik, email biasa `@etoong.test`, dan
`data: { etoong_internal: 'true' }` pada spoof; fallback `admin.createUser` yang
melemahkan uji dihapus. Ditambah `SkipScenario`: bila Auth memberi `429` batas
kirim surel, skenario tercatat **"dilewati"**, bukan gagal, dan tidak ada user
dibuat. Eksekusi: **13/13 lulus (1 dilewati)**, exit 0; alasan skip persis:
"Auth 429 batas kirim surel pada signup spoof". Tidak ada surel nyata yang
dikirim ulang pada run ini.

### PK-06c-grant: Fase A lokal

`20261121000000_phase2_17_auto_lock_grant.sql` hanya memberi `UPDATE` pada
`stores.auto_lock_minutes` kepada `authenticated`. Policy `store.settings`
tetap membatasi baris yang boleh diubah. Migration lama, policy, hak tingkat
tabel, dan skema Auth tidak diubah.

Tes PK-06c lama memasang `GRANT SELECT, UPDATE ON public.stores` sesudah
migration. Tes nilai dan log juga menjalankan `UPDATE` sebagai pemilik database
PGlite, bukan sebagai role `authenticated`. Karena itu tes tersebut tidak bisa
mendeteksi grant kolom yang hilang. Tes baru memakai snapshot seluruh migration,
dengan tambahan `SELECT` untuk meniru hak baca Supabase dan tanpa grant `UPDATE`
dari fixture.

Sebelum migration baru, tes mendapati grant `auto_lock_minutes` = `false` dan
`UPDATE` Owner ditolak `42501`. Sesudah migration, daftar kolom yang bisa
diubah persis tujuh kolom lama ditambah `auto_lock_minutes`, tanpa `UPDATE`
tingkat tabel. Owner mengubah 5 ke 10 dan menghasilkan satu log; nilai 7
ditolak `23514`; Manajer dapat membaca nilai 10 tetapi `UPDATE` mengubah nol
baris karena tidak punya `store.settings`.

### PK-06c-grant: Fase B hosted (20 November 2026)

Disetujui PO: `approve Fase B PK-06c-grant`, `approve push`, `approve smoke tulis`.
Hanya satu migration di-push. Tidak ada deploy Edge Function, tidak ada regresi
PK-02/enforce/v2, tidak ada commit.

**Gate 1 - backup read-only.** Skrip yang sudah diperbaiki menulis kedua berkas
ACL:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -RelaclAfter
```

`BACKUP_DIR=D:\Etoong-db-backups\20261120_160131`; 283 file; validasi encoding
0 / row count 0 / JSON 0 masalah. `catalog/relacl_before.csv` dan
`catalog/relacl_after.csv` masing-masing **68 baris** (1 header + 67 objek),
9.618 byte, SHA-256 `264beffecc8ac9287536ec404150e6548299ebd09e9c9b1be70292f4abe1fdf1`.
Baseline baris dari `catalog/row_counts_exact.csv`: `organizations` 19, `stores`
19, `profiles` 27, `auth.users` 27, `user_pins` 6, `pin_proofs` 9,
`financial_ledger_entries` 106, `employees` 0, `registered_devices` 0,
`registered_device_sessions` 0, `security_rate_limits` 0. ACL tabel `public.stores`
sebelum: `postgres=arwdDxtm/postgres;anon=rDxtm/postgres;authenticated=rDxtm/postgres;service_role=arwdDxtm/postgres`.
ACL kolom `auto_lock_minutes` sebelum: kosong.

**Gate 2 - dry-run.** `db push --dry-run --remote` menyebut tepat satu migration:
`20261121000000_phase2_17_auto_lock_grant.sql`. Tanpa `--remote`, CLI menunjuk
stack lokal `127.0.0.1:54322` dan gagal `ECONNREFUSED` tanpa menyentuh hosted.

**Gate 3 - push.** `db push --remote --yes` (mode agen menolak tanpa `--yes`;
percobaan pertama berhenti dengan `HostedMutationConsentRequiredError` dan
"Nothing was changed"). Hasil: `"migrations":["20261121000000_phase2_17_auto_lock_grant.sql"]`,
exit 0.

**Verifikasi pasca-push (read-only).**

| Pemeriksaan | Hasil |
|---|---|
| history `supabase_migrations.schema_migrations` | **30/30**, versi maksimum `20261121000000` |
| `has_column_privilege('authenticated','public.stores','auto_lock_minutes','UPDATE')` | `true` |
| `tax_rate` | `true` |
| `owner_id`, `organization_id`, `is_active`, `onboarding_state` | `false` semua |
| `has_table_privilege('authenticated','public.stores','UPDATE')` | `false` |
| daftar kolom `UPDATE` | `address, auto_lock_minutes, inventory_enabled, name, phone, tax_enabled, tax_rate, updated_at` (8 kolom) |
| ACL tabel `public`+`auth` vs `relacl_before.csv` | **0 baris berbeda** dari 67 objek |
| diff ACL kolom `stores` | hanya `auto_lock_minutes`: `''` → `{authenticated=w/postgres}` |

**Gate 4 - smoke hanya g dan j.** Runner kini punya seleksi eksplisit
`ONLY_SCENARIOS=g,j`; butir lain dicetak `SKIP` dan fixture-nya tidak dibuat.
Skrip: SHA-256 `97e0230d1f858a056d8e00ac8e83ae6a3a1278f4dee2405f4b7c1111cfb6350a`,
10 `await check(`. Hasil **2/2 lulus (8 dilewati)**, exit 0.

| Butir | Hasil | Bukti hosted |
|---|---|---|
| g | PASS | Owner PATCH `200`, `rows=1`, nilai tersimpan 10; Manajer `200` tetapi `rows=0` (RLS `store.settings`); nilai 7 `23514`; service_role valid `true`; `trigger_log=1`; `final_value=10` |
| j | PASS | 25/25 login `200`, `http_429=0`, satu status unik `200` |

Asersi g yang lama (`Manajer harus 42501`) keliru untuk keadaan sesudah grant:
penolakan baris oleh RLS muncul sebagai `200` + array kosong, bukan `42501`.
Asersi diganti menjadi efeknya (`rows=0`, nilai akhir tetap 10). Ringkasan juga
diperbaiki agar `SKIP` tidak dihitung sebagai gagal.

**Row count dan sisa fixture sesudah smoke (query read-only, bukan tulisan tangan):**
`organizations` 19, `stores` 19, `profiles` 27, `auth.users` 27, `user_pins` 6,
`pin_proofs` 9, `financial_ledger_entries` 106, `employees` 0,
`registered_devices` 0, `registered_device_sessions` 0, `security_rate_limits` 0,
`store_activity_log` 11, history 30. User `qa_x%` **0** dan `qa_pk06c%` **0**.
Tidak ada baris bertambah dibanding backup Gate 1; fixture g/j dibersihkan.

### Yang belum dibuktikan

- Smoke 1a-1f, 1h, 1i **tidak dijalankan ulang** pada Fase B ini sesuai instruksi
  (hanya g dan j). Hasil 8/10 historis tetap berlaku untuk butir lainnya.
- `OPS-ROLLOUT.T1`: JWT expiry 900 detik masih butir rollout, bukan migration.
- Jalur "hapus `auth.sessions` ditolak" tidak dapat dipicu di hosted: `postgres` memang punya `DELETE`, jadi `sessions_deleted: false` hanya terbukti di fixture PGlite, bukan di hosted. Yang terbukti di hosted adalah jalur suksesnya (`sessions_deleted: true` dan baris Auth benar-benar hilang).
- Smoke perangkat Android/iOS, waktu bcrypt nyata, dan UAT belum dijalankan.
- Penjagaan tulis tidak mencakup semua aksi: baca, laporan, DELETE, dan replay baca-tanpa-tulis tetap di luar cakupan.
