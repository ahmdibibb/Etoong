# H2: paket review `db push` (perangkat terhubung otomatis)

**Fase B selesai 25 November 2026.** Migration sudah di-push ke `Etoong Dev`
(lihat [Hasil Fase B](#hasil-fase-b-25-november-2026)). Tidak ada commit atau
push git; perubahan hanya di berkas test `supabase/tests/`. Pola mengikuti
[H1_DB_PUSH_REVIEW.md](H1_DB_PUSH_REVIEW.md).

## Perubahan yang akan direview

| Item | Bukti Fase A |
|---|---|
| Migration | `supabase/migrations/20261126000000_phase2_22_device_auto_register.sql`. SHA-256 `6811be06ff8a0c043713f71427d5df0fb4211ad1e96aa2cf6f3069afa8ebb7b3`. Replay di PGlite lulus. Lihat [gate lokal H2](QUALITY.md#h2-perangkat-terhubung-otomatis-lokal-25-november-2026). |
| Fungsi baru | `private_has_fresh_password_amr(p_max_seconds INTEGER DEFAULT 300) RETURNS BOOLEAN`. `REVOKE ALL ... FROM PUBLIC, anon, authenticated` sebelum grant internal. |
| Fungsi ditulis ulang | `register_device(p_name TEXT, p_token_hash TEXT)` lewat `CREATE OR REPLACE`, sehingga signature dan ACL `authenticated` lama bertahan. Tidak ada overload baru. |
| Data | Tidak ada DML. Tidak ada backfill. Login/perangkat lama tidak disentuh. |
| Grant | Tidak ada grant tabel/kolom baru. `authenticated` tetap memegang `EXECUTE` `register_device` seperti sebelumnya. `private_has_fresh_password_amr` hanya untuk `postgres`/`service_role` (tanpa `anon`/`authenticated`). |
| Edge Function | Tidak berubah. H2 hanya mengubah server RPC dan klien Flutter. |

## Risiko dan mitigasi

1. **Jendela 30 menit K3/K14.** Selama 30 menit setelah setup cabang tujuan,
   sesi email Owner yang dicuri bisa mendaftarkan perangkat tanpa kata sandi
   bila usaha belum punya perangkat aktif. Perangkat aktif di cabang nonaktif
   pun menutup pengecualian (PO, 25 November 2026).
2. **Pendaftaran bersamaan.** `register_device` mengambil `FOR UPDATE` dengan
   urutan tetap: baris `organizations` bila ada, lalu baris `stores` cabang
   aktif. Kedua kunci diambil sebelum pemeriksaan AMR, K3/K14, batas laju, dan
   penomoran. Kunci usaha menjaga pengecualian lintas cabang; kunci cabang
   menjaga penomoran, dengan indeks unik sebagai pengaman tambahan. Kasus
   PGlite a–k lulus, tetapi tidak menguji transaksi paralel.
3. **Jeda migration → build klien.** `register_device` kini mengembalikan
   `{device_id, name}` (dulu `device_id` saja). Klien lama yang hanya membaca
   `device_id` tetap jalan; klien H2 memakai `name` dan perlu migration dulu.
4. **Pemanggil lama dengan kata sandi.** `DeviceSettingsScreen` tetap mengirim
   `p_name`; jalur kata sandi tidak berubah. Nama kosong kini menjadi nama
   otomatis server, bukan galat.
5. **Respons pendaftaran hilang.** Bila server sudah mencatat perangkat tetapi
   respons tidak sampai, token belum tersimpan di perangkat. Pendaftaran ulang
   meminta kata sandi jika tidak ada klaim kata sandi segar, karena perangkat
   yang tercatat sudah menutup pengecualian. Owner dapat mencabut perangkat
   yatim di Pengaturan > Perangkat.

## Gate 0. Lokal

1. `git status --short --branch`, `git diff --check`, dan
   `Get-FileHash -Algorithm SHA256 'supabase\migrations\20261126000000_phase2_22_device_auto_register.sql'`.
   SHA-256 harus sama dengan catatan di atas. Kerja Fase A boleh belum
   di-commit, tetapi tidak boleh ada perubahan tak terduga.
2. `supabase --version` dan target eksplisit pada setiap perintah. Jangan
   menjalankan `supabase db reset`, `migration repair`, atau mengedit migration
   lama.
3. Jalankan ulang gate Fase A pada pohon kerja yang sama: `flutter analyze`,
   `flutter test`, `test:pglite`, `build:fresh`, `smoke:fresh`,
   `test:functions`, dan `git diff --check`. Jangan menyalin angka dari laporan
   Fase A.

## Gate 1. Hosted read-only, sebelum push

Project `Etoong Dev` dari `supabase/.temp/project-ref`, target eksplisit,
hanya SELECT.

| Pemeriksaan | Harapan, harus diukur |
|---|---|
| History migration | Jumlah baris dan versi terakhir. Baseline sebelum menambah satu versi baru. Tidak boleh ada duplikat atau versi tak dikenal. |
| Katalog | Jumlah tabel dan fungsi hosted. Pastikan `private_has_fresh_password_amr` belum ada. Bila sudah ada, berhenti. |
| Signature lama | `register_device(text, text)` harus ada sebelum push, dengan ACL `authenticated`/`service_role`. Catat `proacl`. |
| Row count | Ukur `registered_devices`, `stores`, `organizations`, `store_activity_log`, `user_pins`, `auth.users`, dan tabel lain yang mungkin terdampak. Jangan mengasumsikan nol. |
| Data dilindungi | Fingerprint baris `registered_devices` dan `stores` (termasuk `onboarding_completed_at`). Tidak boleh berubah setelah push (tidak ada DML). |
| Trigger dan policy | Catat trigger/policy `registered_devices`, `stores`, `store_activity_log`, serta grant tabel/kolom `anon`, `authenticated`, `service_role`. |
| Edge Function | `supabase functions list`. Tidak men-deploy pada gate ini. |

## Gate 2. Backup

Pola paket sebelumnya: backup schema, history, data, katalog, row count, dan
ACL ke direktori di luar repo. Simpan kredensial dan log di luar git.
Verifikasi checksum dan sampel schema/data dapat dibaca.

## Gate 3. Dry-run dan push

```powershell
supabase db push --remote=<ref-etoong-dev> --dry-run
```

Harus tepat `20261126000000_phase2_22_device_auto_register.sql`, `seeds: []`,
`roles: []`, dan target yang benar. Jika daftar berbeda, jangan push.

Hanya setelah Gate 0–3 hijau dan approval PO tercatat:

```powershell
supabase db push --remote=<ref-etoong-dev> --yes
```

## Urutan rilis

1. Push migration `20261126000000_phase2_22_device_auto_register.sql`.
2. Verifikasi read-only setelah push (di bawah).
3. Rilis build aplikasi H2 **setelah** migration diterapkan, karena klien
   menunggu `name` dari respons `register_device` dan layar `/device-connect`
   bergantung pada pengecualian K3/K14 server.

Tidak ada Edge Function yang perlu di-deploy ulang untuk H2.

## Verifikasi read-only setelah push

- History bertambah tepat satu versi, tanpa duplikat.
- `register_device(text, text)` tetap ada dengan ACL `authenticated` seperti
  sebelum push (CREATE OR REPLACE tidak mengubah ACL).
- `private_has_fresh_password_amr(integer)` ada; `anon` dan `authenticated`
  tidak memegang EXECUTE.
- Row count dan fingerprint `registered_devices`, `stores`, `organizations`,
  `store_activity_log` sama dengan baseline (tidak ada DML).

## Smoke tulis setelah push (rencana)

Belum dijalankan. Rencana pemeriksaan lewat sesi nyata bila PO menyetujui Fase B:

- Owner baru setelah setup <30 menit dan usaha tanpa perangkat aktif: pendaftaran
  tanpa kata sandi berhasil, nama otomatis `Perangkat N · [usaha]`, dan log
  `device.registered` dengan `path = 'first_device'`.
- Owner pada usaha yang sudah punya perangkat aktif: tanpa kata sandi segar
  ditolak `42501` "Masuk ulang dengan kata sandi"; dengan kata sandi segar
  berhasil dan `path = 'password'`.
- `p_name` kosong memakai nama otomatis; `p_name` 61 karakter ditolak.

Bersihkan seluruh fixture dan pastikan row count kembali ke baseline.

## Hasil Fase B (25 November 2026)

Target `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`), CLI `3.0.0`. Urutan approval PO:
`approve backup dan dry-run H2`, `approve push dan smoke H2`, lalu
`approve regresi hosted dan dokumen H2` (opsi 2: `pk06c` tidak diulang hari itu
karena run pertama sudah lulus di jendela bersih). Tidak ada commit atau push
git; perubahan hanya di berkas test (`supabase/tests/hosted_h2_smoke_test.mjs`
dan `supabase/tests/package.json`).

### Gate 0-3

| Gate | Hasil |
|---|---|
| 0 Lokal | `flutter analyze` 0 isu; `flutter test` 1388 lulus/18 dilewati; `npm test` (Git Bash) exit 0, 1388/18; `test:pglite` 547/547; `test:functions` 62/62; `build:fresh` 50 sumber/42 tabel/206 fungsi PASS dan snapshot identik dengan repo; `smoke:fresh` PASS; `git diff --check` exit 0; SHA-256 migration `6811BE06FF8A0C043713F71427D5DF0FB4211AD1E96AA2CF6F3069AFA8EBB7B3` |
| 1 Read-only | history 34 (terakhir `20261125000000`, duplikat 0); 42 tabel/205 fungsi; `register_device(text,text)` ada dengan `proacl={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`; `private_has_fresh_password_amr` belum ada; baseline row count `registered_devices` 1, `registered_device_sessions` 0, `store_activity_log` 24, `stores` 21, `organizations` 20, `registers` 7, `user_pins` 9, `profiles` 29, `auth.users` 29; fingerprint `registered_devices` `2f1ebcb1faef5dd8b1a9f617fe2506c7`, `stores` `7048a217e217dffdcf87b00670b18ba7`, `organizations` `ee5ca816265c892390f046b70e757e09`, `store_activity_log` `7dcb2bfcbbc5910d69308ea142416a17`; 1 organisasi punya 1 perangkat aktif, 19 organisasi lain dan 1 grup tanpa organisasi 0 |
| 2 Backup | `D:\Etoong-db-backups\20261125_205459_pra_h2`: 312 berkas, checksum cocok 312/312, skema `public`+`auth`, 42 berkas data JSONL, 34 baris history, validasi encoding/row count/JSON bersih |
| 3 Dry-run | exit 0, tepat `["20261126000000_phase2_22_device_auto_register.sql"]`, `seeds: []`, `roles: []`, target benar; Vault dilewati (`--skip-vault`) |

### Push dan verifikasi read-only

`supabase db push --remote=yxqfxlcduvbfbfyrpvbg --skip-vault --yes` sekitar
21:19:00-21:19:22 (+07:00), exit 0, 1 migration diterapkan. Push ulang
mengembalikan `upToDate: true`. Tidak ada Edge Function yang di-deploy ulang.

| Pemeriksaan | Hasil |
|---|---|
| History | 34 → **35** versi, terakhir `20261126000000`, tanpa duplikat |
| Fungsi publik | **206** (205 + `private_has_fresh_password_amr`) |
| `register_device(text,text)` | `proacl={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`; anon=false, authenticated=true, service_role=true. Sama dengan pra-push (CREATE OR REPLACE tidak mengubah ACL) |
| `private_has_fresh_password_amr(integer)` | ada; `proacl={postgres=X/postgres,service_role=X/postgres}`; anon=false, authenticated=false, PUBLIC=false |
| Row count | sembilan tabel sama dengan baseline Gate 1 (tidak ada DML) |

Tidak ada deviasi grant seperti pada H1.

### Smoke tulis hosted

`node hosted_h2_smoke_test.mjs run <manifest>` (21:19:57-21:20:06, exit 0),
**7/7 lulus**:

- (g) ACL `private_has_fresh_password_amr` tertutup untuk anon/authenticated/PUBLIC.
- (a) Sesi kata sandi: nama otomatis `Perangkat 1 · [nama usaha]`, log
  `device.registered` dengan `path = 'password'`.
- (b) Owner baru tanpa perangkat, sesi OTP dari `admin generate_link` +
  `/auth/v1/verify` (tanpa endpoint kirim surel), `onboarding_completed_at` baru:
  pendaftaran berhasil dengan `path = 'first_device'`. AMR sesi otp tercatat
  `method:"otp"` (`timestamp 1795616405`) dan dibaca tanpa mencetak token.
- (c) Sesi OTP yang sama tidak boleh menambah perangkat kedua: `42501`.
- (d) Owner dengan setup 31 menit lalu: `42501`.
- (f) `device-employees` menampilkan Owner dengan PIN bawaan; `device-login`
  dengan PIN `123456` berhasil dan sesi PIN tercatat di `registered_device_sessions`.
- (e) Perangkat 2 terdaftar, Perangkat 1 dicabut, pendaftaran berikutnya kembali
  `Perangkat 1`; nama 61 karakter ditolak `23514`.

`cleanup <manifest>` exit 0: memeriksa penanda `qa_h2_run` dan ID sebelum DELETE,
memakai urutan H1 (`registers` sebelum `stores`), menghapus 2 baris bucket `ip`
baru dengan pola H1 (diff terhadap baseline sebelum fixture, karena kunci `ip`
adalah hash cabang+IP gateway), dan mengembalikan sembilan row count ke baseline.

### Regresi hosted

| Tes | Hasil |
|---|---|
| `test:hosted:pk06c` run 1 (jendela bersih, sesudah push) | exit 0, **9/9** — bukti regresi |
| `test:hosted:pk06c` run 2 (langsung sesudahnya) | exit 1, 8/9 — artefak kuota GoTrue: 429 pertama di login ke-19 (bucket toko 19) sebelum batas aplikasi ke-26. Assertion meminta jeda 5 menit. Bukan regresi; "ambang GoTrue PASS di kumulatif 9" tidak dihitung sebagai bukti |
| `test:hosted:h1` | exit 0, **7/7** + cleanup |
| `test:hosted:pk06a` | exit 0, **9/9** |
| `test:hosted:pk04a` | exit 0, **10/10** |
| `test:hosted:pk06b` | exit 1, **13/14** — `Pendaftaran publik: signUp ... @etoong.test` → `400 email_address_invalid`. Butir terbuka sama sejak H1; tidak diulang hari itu |

Perbaikan hanya di berkas test: kasus (e) smoke H2 login ulang dengan kata
sandi sebelum `revoke_device` karena `revoke_device` menuntut AMR kata sandi
segar; cleanup bucket `ip` memakai pola diff-baseline H1 sehingga tidak lagi
butuh `H2_SMOKE_CLIENT_IP`.

### Residu data

Read-only sesudah setiap suite dan sesudah seluruh regresi: sembilan row count
sama dengan baseline Gate 1; `security_rate_limits` 1 baris (baseline 1) dan
bucket `ip` 0. Fixture H2/H1/PK dibersihkan oleh masing-masing suite.

### Status

`implemented`, `verified locally`, `deployed ke Etoong Dev`, `hosted smoke`
(migration + smoke H2 7/7 + regresi). Bukan `device tested`, bukan `UAT passed`,
bukan `production ready`. **Build aplikasi H2 belum dirilis** dan wajib dirilis
setelah migration karena klien membaca `name` dari respons `register_device` dan
layar `/device-connect` bergantung pada pengecualian K3/K14 server.

## Status

Fase A: `implemented`, `verified locally`. Fase B (25 November 2026):
migration `20261126000000` sudah di `Etoong Dev`, smoke hosted 7/7, regresi
lulus (`pk06c` 9/9 run 1, `h1` 7/7, `pk06a` 9/9, `pk04a` 10/10, `pk06b` 13/14
dengan butir terbuka signup publik). Bukan `device tested`, bukan `UAT passed`,
bukan `production ready`. Build aplikasi H2 belum dirilis.
