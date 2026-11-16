# Paket Review `db push` — PK-06a PIN per Akun di Server

Status: **deployed ke hosted `Etoong Dev` dan terverifikasi read-only** pada
16 November 2026, lalu **smoke tulis hosted dijalankan dengan approval PO** dan
lulus. Status yang boleh diklaim: `implemented`, `verified locally`, dan
`deployed`. Bukan `device tested`, `UAT passed`, atau `production ready`.

## 1. Berkas migration

| Berkas | Baris | SHA-256 |
|---|---:|---|
| `supabase/migrations/20261116000000_phase2_12_pin_server_side.sql` | 747 | `560cbb4d3214169d0f31c34ec98811c3f863b30f846cb699c3de8c35a2ef0fbd` |

Tepat satu migration baru. Seluruh migration lama tidak diubah.
`complete_fresh_setup.sql` diregenerasi dari 40 sumber.

Berkas pendukung Fase A:

| Berkas | Baris | SHA-256 |
|---|---:|---|
| `supabase/tests/phase2_pin_server.test.mjs` | 729 | `a122c0d43f64e49393673e00defebfbfbcf76694f8df97240456435c1a7ee7a9` |
| `lib/features/pin/widgets/pin_pad.dart` | 295 | `f3f50b86f3bd543d5503077184f017d4697fd5ced36d0eb9d67016e2b50da1ce` |
| `lib/features/pin/screens/set_pin_screen.dart` | 120 | `2080d2b832b7470b477a3395f17fbf72a9f0861243369593e29a1d0ba35121e2` |
| `lib/features/pin/widgets/pin_settings_sheets.dart` | 331 | `5849eb3d62a0c9e21decff6626fe2f7db2f3982c230cf79f25e1e84a3e294e31` |
| `lib/features/pin/repositories/pin_repository.dart` | 57 | `9deac393514ff7d4cc3473040c95d10dc3e268b50bea5bce73edf76a84926916` |
| `lib/features/pin/models/pin_models.dart` | 79 | `b189a0ac532c2f1a22f931b9bd22034837b1bc70012a5556f01387dd2b88a688` |
| `lib/features/pin/providers/pin_providers.dart` | 14 | `78c1a53e4b42e43de9ce03c5d872e4fdd0731bddf141bb17dd521664ac7359e0` |
| `test/features/pin/pin_flow_test.dart` | 521 | `035ee19ceae0879da2e5517ed93f12e5c5753f13cd951034fa6557f52e76790b` |

## 2. Lingkup perubahan

### 2.1 Objek baru

| Objek | Jenis | Isi |
|---|---|---|
| `public.user_pins` | tabel | PK `user_id` → `auth.users`; `pin_hash`, `must_change`, `failed_count`, `locked_until`, `updated_at`. RLS aktif, tanpa grant klien. |
| `public.pin_proofs` | tabel | `id`, `user_id`, `purpose`, `expires_at`, `consumed_at`; indeks `idx_pin_proofs_lookup (user_id, purpose, expires_at)`. RLS aktif, tanpa grant klien. |
| `public.private_check_pin(text, uuid, text)` | fungsi internal | Pemeriksaan atomik: `SELECT ... FOR UPDATE`, hitungan, kunci, perbandingan bcrypt. |
| `public.private_consume_pin_proof(uuid, text)` | fungsi internal | Mengambil dan menandai bukti sekali pakai; gagal `42501` bila tidak ada. |
| `public.get_my_pin_status()` | RPC | `{has_pin, must_change, locked_until}` milik `auth.uid()`. |
| `public.set_my_pin(text)` | RPC | Membuat PIN pertama; menolak bila PIN sudah ada. |
| `public.change_my_pin(text, text)` | RPC | Ganti PIN sendiri dengan PIN lama. |
| `public.verify_my_pin(text, text)` | RPC | Verifikasi PIN; menerbitkan bukti bila `purpose` diisi. |
| `public.recover_my_pin(text)` | RPC | Pemulihan setelah masuk ulang dengan kata sandi. |
| `public.reset_user_pin(uuid, text)` | RPC | Reset PIN pengguna lain di toko yang sama. |
| `public.set_employee_pin(uuid, text)` | RPC (diganti) | Set PIN karyawan; sekarang wajib bukti `reset_pin` milik pelaku. |
| `public.employee_clock_in(uuid, text)` | RPC (diganti) | Clock-in dengan PIN target. |
| `public.employee_clock_out(uuid, text)` | RPC (diganti) | Clock-out record hari ini milik karyawan di toko aktif. |

### 2.2 Objek yang diubah

- `public.employees` mendapat kolom `pin_failed_count` (default 0),
  `pin_locked_until`, dan `pin_must_change` (default FALSE).
- Baris karyawan yang sudah memiliki `pin_hash` diisi `pin_must_change = TRUE`
  agar PIN lama 4-6 digit wajib diganti.
- `public.create_employee(text, text)` sekarang mewajibkan PIN `^[0-9]{6}$` dan
  menulis `pin_must_change = FALSE` untuk PIN baru.
- `public.set_employee_pin(uuid, text)` dan `employee_clock_in/out` dibuat ulang
  dengan isi baru (lihat 3).

### 2.3 Objek yang dihapus

- `public.verify_employee_pin(uuid, text)` — verifikasi tanpa hitungan dan tanpa
  kunci; tidak boleh ada jalur verifikasi PIN di luar `private_check_pin`.
- `public.employee_clock_in(uuid)` dan `public.employee_clock_out(uuid)` —
  signature lama tanpa PIN. Penggantinya 2 argumen.

Tidak ada tabel, kolom bisnis, atau baris yang dihapus. Tidak ada backfill
selain penanda `pin_must_change` untuk baris yang sudah punya hash.

## 3. Kontrak akses final

### 3.1 Tabel

- `user_pins` dan `pin_proofs`: `REVOKE ALL` dari `PUBLIC`, `anon`, dan
  `authenticated`; hanya `SECURITY DEFINER` yang menyentuhnya.
- `employees`: grant PK-03 dipertahankan (`id`, `name`, `is_active`,
  `created_at`, `store_id`, `organization_id` untuk SELECT; `name`, `is_active`
  untuk UPDATE). Tiga kolom PIN baru dicabut dari `anon` dan `authenticated`.
  `pin_hash` tetap tanpa grant.

### 3.2 Hasil verifikasi PIN

Semua verifikasi PIN mengembalikan `jsonb`:

```json
{ "ok": false, "reason": "wrong_pin", "remaining_attempts": 4, "locked_until": null }
```

- `reason`: `no_pin`, `wrong_pin`, atau `locked`.
- `locked_until` terisi saat kunci aktif.
- `proof_id` hanya muncul pada `verify_my_pin` yang berhasil dengan `purpose`.
- Exception hanya untuk otorisasi (`42501`), validasi (`23514`), dan data tidak
  ditemukan (`P0002`). PIN salah bukan exception, sehingga hitungan tidak hilang
  karena rollback.

### 3.3 Hitungan dan kunci

- Baris subjek dikunci `FOR UPDATE`, sehingga hitungan naik dalam statement yang
  sama dengan pemeriksaan.
- Saat terkunci: `reason = 'locked'`, hitungan **tidak** naik, PIN tidak
  dibandingkan.
- Setelah kunci lewat: hitungan mulai dari nol.
- PIN benar: hitungan nol dan kunci dibersihkan.
- PIN salah: hitungan +1; pada hitungan ke-5 baris dikunci 15 menit dan
  `remaining_attempts = 0`.

### 3.4 PIN akun

- `set_my_pin`: hanya bila belum ada PIN; PIN baru wajib 6 digit.
- `change_my_pin`: PIN lama diverifikasi lebih dulu; PIN lama salah
  mengembalikan hasil biasa tanpa mengubah hash.
- `verify_my_pin(p_pin, p_purpose)`: `purpose` wajib salah satu `reset_pin`,
  `close_shift`, `force_close_shift`, `void_transaction`; tanpa `purpose` tidak
  menerbitkan bukti. Bukti berumur 60 detik dan sekali pakai.
- `recover_my_pin`: hanya bila klaim `amr` memuat metode `password` dengan
  timestamp maksimal 15 menit lalu; selain itu `42501` "Masuk ulang dengan kata
  sandi".
- `reset_user_pin`: Pemilik boleh mereset semua anggota toko; Manajer hanya
  Kasir, Gudang, Staf; tidak boleh diri sendiri; PIN Pemilik tidak dapat
  direset orang lain. Hasil `must_change = TRUE` dan
  `store_activity_log` mencatat aksi tanpa PIN. Wajib bukti `reset_pin`.

### 3.5 PIN karyawan tanpa akun

- `create_employee`: PIN baru 6 digit; PIN awal tidak wajib ganti.
- `set_employee_pin`: wajib `attendance.manage` **dan** bukti `reset_pin` milik
  pelaku; hasil `pin_must_change = TRUE`, hitungan dan kunci dibersihkan.
- `employee_clock_in/out(p_employee_id, p_pin)`: wajib `attendance.clock`; PIN
  target diverifikasi dengan hitungan dan kunci yang sama; hanya karyawan aktif
  di organisasi dan cabang aktif.
- `employee_clock_out` menutup record hari ini (Asia/Jakarta) milik karyawan di
  toko aktif; record yang sudah tertutup ditolak `P0002`.

### 3.6 Grant fungsi

- `EXECUTE` untuk `authenticated` hanya pada sepuluh RPC publik di atas.
- `private_check_pin` dan `private_consume_pin_proof` tidak memiliki `EXECUTE`
  untuk `PUBLIC`, `anon`, maupun `authenticated`.
- `anon` tidak dapat memanggil RPC PIN mana pun.

## 4. Dampak ke data dan kompatibilitas

- Tidak ada rewrite atau penghapusan baris. Penambahan kolom memakai default
  sehingga aman untuk tabel besar.
- Klien lama yang memanggil `verify_employee_pin`, `employee_clock_in(uuid)`,
  atau `employee_clock_out(uuid)` akan gagal karena fungsi sudah dihapus.
  Flutter aktif sudah memakai signature baru; `build:fresh` memverifikasi tidak
  ada RPC yang dipanggil `lib/` tanpa definisi.
- PIN karyawan lama (4-6 digit) tetap dapat diverifikasi agar absensi tidak
  langsung rusak, tetapi ditandai `pin_must_change`. Router belum menggerbang
  `must_change`; itu keputusan PK-06b/PK-06c.
- Pemilik yang belum punya PIN akan diarahkan ke `/set-pin` setelah device siap.
  `appAccessProvider` menambah state `needsPin`.
- `service_role` tidak diubah.
- Tabel baru tidak menambah row count tabel lama.

## 5. Bukti Fase A lokal

### 5.1 Test merah

Dengan migration baru disembunyikan, `node --test phase2_pin_server.test.mjs`
menghasilkan **pass 0, fail 23**. Seluruh perilaku baru benar-benar gagal tanpa
migration.

### 5.2 Test final

- `phase2_pin_server.test.mjs`: **23/23 lulus**.
- `test:phase2`: **155/155 lulus**.
- `test:pglite`: **233/233 lulus** (baseline PK-03 210/210).
- `flutter analyze`: **0 isu**.
- `flutter test`: **511/511 lulus** (baseline PK-03 500/500), termasuk
  `test/features/pin/pin_flow_test.dart` 10 test dan
  `test/config/app_access_test.dart` 6 test.
- `build:fresh`: **40 sumber, 35 tabel, 139 fungsi**; assertion PK-06a lulus.
- `smoke:fresh`: lulus untuk register, shift, penjualan, Saved Order, stok, dan
  ledger.
- `tool/verify.sh` melalui Git Bash: lulus; analyze, redaction guard, dan 511
  test Flutter hijau.
- `git diff --check`: lulus.

### 5.3 Cakupan test PIN

Hitungan dan kunci: 5 salah mengunci 15 menit; percobaan saat terkunci tidak
menambah; PIN benar saat terkunci tetap ditolak; kunci lewat memulai dari nol;
PIN benar mereset hitungan; PIN salah tersimpan meski fungsi mengembalikan hasil
biasa; 10 percobaan salah paralel berhenti di 5.

Format: PIN selain 6 digit ditolak di `create_employee`, `set_employee_pin`,
`set_my_pin`, `change_my_pin`, `reset_user_pin`, dan `recover_my_pin`.

PIN akun: status awal, buat PIN sekali, ganti PIN, hash tidak pernah kembali;
`verify_my_pin` tanpa `purpose` tidak menerbitkan bukti; `purpose` di luar daftar
putih ditolak.

Bukti: sekali pakai, kedaluwarsa, tujuan berbeda, dan milik pengguna lain.

Pemulihan: tanpa klaim `amr`, klaim lebih dari 15 menit, metode selain
`password` ditolak; klaim yang sah berhasil.

Reset: Pemilik mereset Kasir dengan `must_change` dan audit tanpa PIN; batas
peran Manajer; larangan reset Pemilik; larangan reset diri sendiri; tanpa bukti,
lintas toko, dan `anon` ditolak.

Karyawan: `set_employee_pin` butuh bukti; clock-in/out PIN benar, salah, dan
terkunci; signature lama hilang; isolasi toko dan karyawan nonaktif.

Grant dan replay: tabel serta kolom PIN tertutup dari klien; migration dapat
dijalankan dua kali tanpa error.

### 5.4 Test lama yang diubah

- `supabase/tests/phase5_employees_attendance.test.mjs`: PIN 6 digit dan
  signature 2-arg; 11/11 lulus.
- `supabase/tests/phase2_data_hardening.test.mjs`: PIN 6 digit,
  `set_employee_pin` tanpa bukti ditolak, `verify_employee_pin` hilang,
  clock-in/out 2-arg, dan shim `extensions.gen_salt(text, integer)`.
- `supabase/tests/phase2_helpers.mjs`: shim `gen_salt(text, integer)`.
- `supabase/tests/migration_integrity.test.mjs`: daftar migration resmi ditambah
  `20261116000000_phase2_12_pin_server_side.sql`.
- `supabase/tests/build_fresh_setup.mjs`: tabel, fungsi, dan assertion grant/PIN
  baru, termasuk `legacy_verify_gone`.
- `supabase/tests/package.json`: `phase2_pin_server.test.mjs` masuk
  `test:phase2` dan `test:pglite`.

### 5.5 Keterbatasan bukti lokal

- PGlite tidak membundel pgcrypto. Shim `extensions.crypt(text, text)`
  mengembalikan input dan `gen_salt` mengembalikan `'shim'`. Test membuktikan
  logika hitungan, kunci, bukti, dan kontrak grant, **bukan** kekuatan bcrypt.
- PGlite menyerialisasi statement dalam satu koneksi. Test 10 percobaan paralel
  membuktikan batas akhir 5, bukan perilaku dua koneksi nyata. Uji konkurensi
  sesungguhnya sudah dijalankan pada Fase B (smoke tulis hosted, bagian 14.2):
  bcrypt asli dan dua koneksi nyata.
- `recover_my_pin` diuji dengan klaim `request.jwt.claims` buatan, bukan token
  Auth nyata. Pada Fase B, smoke hosted memakai JWT hasil login sandi nyata dan
  membuktikan klaim `amr` metode `password` ada (bagian 14.2).
- `must_change` tersimpan dan dikembalikan `get_my_pin_status`, tetapi router
  hanya menggerbang `!hasPin`. Karyawan lama belum dimigrasi ke akun.
- Bukti PIN belum dipasang pada void, tutup kasir, dan tutup paksa (paket
  PK-02/PK-04).

## 6. Rencana Fase B

Fase B hanya dijalankan setelah approval PO berurutan. Setiap gate berhenti dan
melapor. Status per 16 November 2026: **Gate 0–3 lulus, push dijalankan,
verifikasi pasca-push lulus, dan smoke tulis hosted lulus.**

1. **Gate 0 — lokal:** ✅ lulus. SHA-256 cocok; 25 migration lokal, latest
   `20261116000000`; `flutter analyze` 0 isu, `flutter test` 511/511,
   `test:pglite` 233/233, `build:fresh` 40/35/139, `smoke:fresh` lulus,
   `tool/verify.sh` lulus, `git diff --check` lulus.
2. **Gate 1 — target dan state, read-only:** ✅ lulus. Target `Etoong Dev`
   (`yxqfxlcduvbfbfyrpvbg`), hosted 24 migration latest `20261115000000`,
   lokal 25, selisih hanya `20261116000000_phase2_12_pin_server_side.sql`.
   `user_pins`/`pin_proofs` belum ada; signature lama masih ada; ACL kolom
   `employees` sesuai kontrak PK-03; baseline row count tercatat di bagian 10.
3. **Gate 2 — backup:** ✅ lulus. `D:\Etoong-db-backups\20261115_221352`,
   manifest 221 file, checksum 221/221, row count 33/33, snapshot ACL
   `catalog\relacl_before.csv` 724 baris. Backup lama tidak ditimpa.
4. **Gate 3 — dry-run, read-only:** ✅ lulus. Tepat satu migration
   `20261116000000_phase2_12_pin_server_side.sql`, `seeds: []`, `roles: []`.
5. **Berhenti dan tunggu approval push dari PO.** ✅ approval diterima, push
   dilanjutkan.
6. **Push:** ✅ dijalankan `supabase db push --remote --yes`, tepat satu
   migration `20261116000000_phase2_12_pin_server_side.sql`. Database dulu,
   build aplikasi baru sesudahnya (bagian 11).
7. **Verifikasi pasca-push, read-only:** ✅ lulus; rincian di bagian 13.
8. **Smoke hosted:** ✅ dijalankan dengan approval PO; rincian di bagian 14.
   Skrip konkurensi memeriksa klaim `amr` dari JWT nyata; itu satu-satunya cara
   memverifikasi `recover_my_pin` di hosted karena query read-only tidak dapat
   menerbitkan token Auth.

## 7. Risiko dan mitigasi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| `verify_employee_pin` dan signature lama dihapus | Klien lama gagal | Flutter sudah memakai signature baru; `build:fresh` memverifikasi semua RPC di `lib/` ada; push hanya setelah dry-run menunjukkan satu migration |
| Hitungan gagal hilang bila memakai exception | Kunci bisa dilewati | Verifikasi mengembalikan `jsonb`; `FOR UPDATE` membuat hitungan atomik |
| Bukti PIN bocor atau dipakai ulang | Step-up bisa dipalsukan | Bukti 60 detik, sekali pakai, `purpose` terbatas, tanpa grant klien |
| `amr` tidak tersedia di JWT hosted | `recover_my_pin` selalu menolak | Terbukti ada: smoke hosted membaca `amr` metode `password` dari JWT nyata dan `recover_my_pin` diterima server |
| Kolom baru tanpa grant | Data hitungan bocor | Grant dicabut eksplisit; assertion `has_column_privilege` di test dan fresh build |
| `must_change` tidak menggerbang router | PIN lama tetap dipakai | Dicatat sebagai keterbatasan; dikerjakan PK-06b/PK-06c |
| Karyawan lama belum dimigrasi | PIN lama 4-6 digit tetap ada | Ditandai `pin_must_change`; migrasi di PK-06b |

## 8. Temuan di luar lingkup

1. `must_change` belum menggerbang router; hanya `!hasPin` yang diarahkan ke
   `/set-pin`.
2. Bukti PIN belum dipasang pada `void_transaction`, tutup kasir, dan tutup
   paksa.
3. Karyawan lama tanpa akun belum dimigrasi; `pin_must_change` baru penanda.
4. `reset_user_pin` memakai `attendance.manage`; pemisahan izin reset khusus
   menunggu PK-04.
5. ~~Shim bcrypt PGlite membuat kekuatan hashing dan konkurensi koneksi nyata
   belum terbukti sampai Fase B.~~ **Sudah dibuktikan pada smoke hosted Fase B**
   (bagian 14.2): dua koneksi nyata, bcrypt asli, hitungan berhenti di 5 dan
   bukti PIN sekali pakai.
6. Layar Pengaturan → Akun menampilkan Ganti PIN dan Lupa PIN; item "Perangkat"
   belum ada (PK-06c).
7. ~~`supabase/tests/hosted_phase45_attendance_test.mjs` masih memanggil
   `verify_employee_pin` dan signature lama.~~ **Sudah diperbarui** ke signature
   baru dan lulus 29/29 pada smoke hosted (bagian 14.1).

## 9. Hasil gate Fase A

| Gate | Hasil |
|---|---|
| Test merah PK-06a | 0/23 lulus, 23/23 gagal tanpa migration |
| Test final PK-06a | 23/23 lulus |
| Phase 2 | 155/155 lulus |
| Flutter analyze | 0 isu |
| Flutter test | 511/511 lulus |
| PGlite | 233/233 lulus |
| Fresh build | 40 sumber, 35 tabel, 139 fungsi |
| Fresh smoke | lulus |
| `tool/verify.sh` | lulus; redaction guard OK |
| `git diff --check` | lulus |

## 10. Hasil Gate Fase B 0–3, 16 November 2026

Target: `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg`, region `ap-southeast-1`,
PostgreSQL 17.11, status `ACTIVE_HEALTHY`. Gate 0–3 dijalankan sebelum push;
`db push` kemudian dijalankan dengan approval PO (bagian 13).

| Gate | Status | Bukti |
|---|---|---|
| Gate 0, lokal ulang | PASS | SHA-256 migration `560cbb4d3214169d0f31c34ec98811c3f863b30f846cb699c3de8c35a2ef0fbd` cocok dengan bagian 1; 25 migration lokal dan latest `20261116000000`; `flutter analyze` 0 isu; `flutter test` 511/511; `test:pglite` 233/233; `build:fresh` 40 sumber, 35 tabel, 139 fungsi; `smoke:fresh` lulus; `tool/verify.sh` lulus melalui Git Bash; `git diff --check` lulus. |
| Gate 1, target dan state | PASS | Hosted 24 migration, latest `20261115000000`; lokal 25; satu-satunya selisih `20261116000000_phase2_12_pin_server_side.sql`. `user_pins` dan `pin_proofs` belum ada (`42P01`); objek PIN baru 0; `public` 33 tabel; 6 policy pada tiga tabel absensi. `verify_employee_pin(p_employee_id uuid, p_pin text)`, `employee_clock_in(p_employee_id uuid)`, dan `employee_clock_out(p_record_id uuid)` masih ada; `set_employee_pin(p_employee_id uuid, p_pin text)` versi lama masih ada. `anon` tidak punya hak kolom apa pun pada `employees`; `authenticated` hanya `id`, `store_id`, `name`, `is_active`, `created_at`, `organization_id` untuk SELECT dan `name`/`is_active` untuk UPDATE; `pin_hash` tertutup. |
| Gate 2, backup | PASS | Backup baru `D:\Etoong-db-backups\20261115_221352`; 174 file schema, data 33 tabel, 14 berkas katalog termasuk snapshot ACL efektif `catalog\relacl_before.csv` (724 baris, SHA-256 `8fc0602fb7da4966fde5d91b58701442b20d7213c26d1dfd91bdbefc877889b6`); manifest 221 file; checksum 221/221 cocok; validasi encoding, row count, dan JSON masing-masing 0 masalah; history backup 24 versi dan latest `20261115000000`. Backup lama tidak ditimpa. |
| Gate 3, dry-run | PASS | `supabase db push --dry-run --remote` melaporkan tepat satu migration: `20261116000000_phase2_12_pin_server_side.sql`; `seeds: []`, `roles: []`. |

Baseline row count sebelum push:

| Tabel | Baris |
|---|---:|
| `organizations` | 5 |
| `stores` | 5 |
| `profiles` | 7 |
| `auth.users` | 7 |
| `products` | 8 |
| `product_categories` | 15 |
| `employees` | 0 |
| `attendance_records` | 0 |
| `employee_branch_assignments` | 0 |
| `transactions` | 4 |
| `transaction_items` | 9 |
| `cash_shifts` | 2 |
| `registers` | 5 |
| `store_activity_log` | 11 |

`user_pins` dan `pin_proofs` belum ada saat Gate 1, sehingga baseline-nya 0
baris secara definisi. Sesudah push keduanya ada dengan 0 baris.

Saat Gate 0–3 dijalankan tidak ada DDL atau DML pada hosted. Seluruh query
katalog dan data memakai transaksi read-only; dry-run tidak menerapkan
migration. Tidak ada commit atau push Git pada sesi ini.

## 11. Urutan pemasangan dan dampak replay

**Urutan pemasangan wajib: database dulu, baru build aplikasi baru.**

1. `db push` migration `20261116000000` lebih dulu. ✅ Sudah dilakukan
   16 November 2026.
2. Baru setelah verifikasi pasca-push lulus, build/release aplikasi Flutter yang
   memakai `employee_clock_in/out(p_employee_id, p_pin)` dan alur PIN baru.
   ← **belum dilakukan**.
3. Alasannya: migration menghapus `verify_employee_pin`,
   `employee_clock_in(uuid)`, dan `employee_clock_out(uuid)`. Build lama yang
   masih memanggil signature lama akan gagal setelah push. Sebaliknya, build
   baru yang dijalankan sebelum push juga gagal karena RPC 2-arg belum ada.
   Karena itu jendela antara push dan rilis build baru harus seminimal mungkin
   dan hanya boleh berisi build yang sudah diverifikasi lokal.
4. Rollback tidak disediakan sebagai migration balik. Bila push bermasalah,
   jalur pemulihan adalah backup Gate 2 di atas dan migration forward-fix.

**Replay migration menandai `pin_must_change` pada karyawan yang sudah ada.**

Migration memuat:

```sql
UPDATE public.employees
SET pin_must_change = TRUE
WHERE pin_hash IS NOT NULL AND pin_hash <> '';
```

Konsekuensi yang harus dicatat:

- Baris karyawan yang sudah punya `pin_hash` (PIN lama 4-6 digit) akan ditandai
  wajib ganti setiap kali migration dijalankan, termasuk pada replay.
- Karena migration replay-safe dan idempoten, menjalankan ulang tidak merusak
  data, tetapi **penanda `pin_must_change = TRUE` akan muncul kembali** untuk
  baris yang punya hash. Bila suatu saat `set_employee_pin` sudah dipakai dan
  penanda sengaja dibersihkan, replay akan mengembalikannya ke TRUE.
- Baseline hosted saat ini `employees` = 0 baris, sehingga push pertama tidak
  mengubah baris apa pun. Dampak ini baru terasa pada database yang sudah
  berisi karyawan, dan itu alasan tambahan mengapa replay tidak boleh dipakai
  sebagai jalur pemeliharaan rutin.
- Karyawan lama tanpa akun belum dimigrasi; `pin_must_change` hanya penanda,
  belum menggerbang router.

## 12. Skrip hosted yang diperbarui dan dijalankan

Kedua skrip disiapkan pada sesi Gate 0–3 dan **dijalankan** pada sesi push ini
setelah verifikasi pasca-push lulus.

| Berkas | Baris | SHA-256 | Isi |
|---|---:|---|---|
| `supabase/tests/hosted_phase45_attendance_test.mjs` | 828 | `f3c288de585dfdd1dd9ea6e1895cc1cbaf4a7c17955d0163f6ca561280835a52` | Diperbarui ke signature baru |
| `supabase/tests/hosted_pk06a_concurrency_test.mjs` | 537 | `111f1ff764439b153360ad2bce4251a2013d7c3310a093a580010c29b6dd7c5a` | Smoke konkurensi baru |
| `supabase/tests/hosted_pk06a_cleanup_ids.mjs` | 91 | `ab7e8ad03f959ebcccae4d583c418f0d6fce5a2aa8267effbad6fceb54a2da8d` | Pembersih fixture per ID |

### 12.1 `hosted_phase45_attendance_test.mjs`

Perubahan ke kontrak baru:

- PIN fixture menjadi 6 digit: `123451`, `567891`, `876543`, `246810`,
  `999999`.
- `verify_employee_pin` dihapus dari semua pemanggilan. Verifikasi PIN
  karyawan dibuktikan lewat `employee_clock_in/out(p_employee_id, p_pin)`.
- `set_employee_pin` diuji menolak tanpa bukti, lalu berhasil setelah
  `set_my_pin` + `verify_my_pin(purpose 'reset_pin')`.
- `employee_clock_out` memakai `(p_employee_id, p_pin)`, bukan `p_record_id`.
- Dua check baru: signature RPC PIN/absensi sesuai kontrak (termasuk
  `verify_employee_pin` hilang dan `private_*` tanpa EXECUTE klien), serta tabel
  `user_pins`/`pin_proofs` dan kolom PIN karyawan tertutup dari klien.
- `safeResult()` membuang `proof_id` dari pesan assertion agar bukti PIN tidak
  pernah tercetak.

### 12.2 `hosted_pk06a_concurrency_test.mjs`

Interlock: skrip menolak berjalan kecuali `APPROVE_SMOKE_TULIS=1`. Tanpa
variabel itu keluar dengan kode 2 dan pesan penolakan; perilaku ini sudah
diuji, bukan diasumsikan.

Cakupan sesuai permintaan PO:

1. **10 PIN salah paralel pada karyawan non-akun** lewat `employee_clock_in`:
   tepat 5 `wrong_pin` lalu 5 `locked`, `pin_failed_count` berhenti di 5,
   `pin_locked_until` terisi.
2. **10 PIN salah paralel pada akun email** lewat `verify_my_pin`: tepat 5
   `wrong_pin` lalu 5 `locked`, `user_pins.failed_count` berhenti di 5.
3. **PIN benar saat terkunci ditolak** untuk kedua jenis subjek
   (`reason = 'locked'`, `locked_until` terisi, tidak ada catatan absensi).
4. **Bukti PIN sekali pakai dengan dua pemanggil paralel**: satu
   `verify_my_pin(reset_pin)`, lalu dua `set_employee_pin` bersamaan; tepat satu
   berhasil, satu ditolak `42501` "Verifikasi PIN diperlukan", dan hanya satu
   karyawan menerima PIN. Pemakaian ulang setelah habis juga diuji.
5. **Clock-in tepat satu catatan**: dua pemanggil paralel dengan PIN benar
   menghasilkan satu baris `attendance_records`. Skrip menerima dua jalur sah
   (record sama, atau satu ditolak unique index
   `idx_attendance_one_per_day`) dan gagal bila ada dua baris.
6. **Klaim `amr` dibaca dari JWT setelah login sandi**: payload JWT di-decode
   lokal, `amr` harus memuat `method = 'password'` dengan timestamp ≤ 15 menit,
   lalu `recover_my_pin` harus diterima server. Log hanya mencetak daftar
   metode dan umur klaim; **token tidak pernah dicetak**.

Aturan bukti pada kedua skrip: PIN, hash, `proof_id`, dan token tidak masuk log
atau pesan assertion. Fixture memakai `runId` unik dan dibersihkan di akhir
kecuali `KEEP_FIXTURE=1`, lalu baseline row count dibandingkan.

### 12.3 `hosted_pk06a_cleanup_ids.mjs`

Skrip bantu baru (91 baris) untuk membersihkan fixture berdasarkan ID. Dibuat
karena cleanup pertama kali gagal: trigger `handle_new_user` membuat
`registers` default yang mereferensikan store, sehingga `DELETE stores` ditolak
`23503`. Cleanup di skrip konkurensi sudah diperbaiki (menghapus `registers`,
`store_members`, dan tabel store-scoped lebih dulu); skrip bantu ini hanya untuk
sisa fixture yang sudah terlanjur tertinggal.

## 13. Push dan verifikasi pasca-push

`supabase db push --remote --yes` menerapkan tepat satu migration:
`20261116000000_phase2_12_pin_server_side.sql`. `seeds: []`, `roles: []`.
Tidak ada DDL/DML lain pada hosted dalam sesi ini.

| Pemeriksaan | Hasil |
|---|---|
| History migration | PASS: remote **25**, lokal **25**, latest `20261116000000` di keduanya, `missingRemote` 0, `extraRemote` 0, `nameMismatch` 0. |
| `user_pins` / `pin_proofs` ada | PASS: keduanya ada; `public` 35 tabel (naik dari 33). |
| RLS tabel PIN | PASS: `relrowsecurity = true` untuk keduanya. |
| Hak tabel PIN | PASS: `anon` dan `authenticated` `SELECT`/`INSERT`/`UPDATE`/`DELETE` semuanya `false` untuk kedua tabel. |
| Hak kolom tabel PIN | PASS: 0 hak kolom untuk `anon` dan 0 untuk `authenticated` (`user_pins` 6 kolom, `pin_proofs` 5 kolom). |
| Kolom baru `employees` | PASS: `pin_failed_count`, `pin_locked_until`, `pin_must_change` → SELECT `false` dan UPDATE `false` untuk `authenticated`; `anon` SELECT `false`. `pin_hash` tetap tertutup. Grant lama PK-03 tidak berubah. |
| Signature lama | PASS: `verify_employee_pin` **0 baris**; `employee_clock_in(p_employee_id uuid)` **0**; `employee_clock_out(p_record_id uuid)` **0**. |
| Signature baru | PASS: `employee_clock_in(p_employee_id uuid, p_pin text)` 1 baris; `employee_clock_out(p_employee_id uuid, p_pin text)` 1 baris. |
| EXECUTE RPC baru | PASS: `get_my_pin_status`, `set_my_pin`, `change_my_pin`, `verify_my_pin`, `recover_my_pin`, `reset_user_pin`, `set_employee_pin`, `employee_clock_in`, `employee_clock_out`, `create_employee` → `anon` `false`, `authenticated` `true`, `service_role` `true`. Semua `SECURITY DEFINER`. |
| `private_*` | PASS: `private_check_pin` dan `private_consume_pin_proof` → `authenticated` `false`, `anon` `false`; ACL hanya `postgres` dan `service_role`. |
| Row count tabel lama | PASS: 33 tabel lama identik dengan baseline backup Gate 2, mismatch 0. Dua tabel baru (`user_pins`, `pin_proofs`) 0 baris. |
| Objek lain | PASS: 139 fungsi publik (sama dengan `build:fresh`), 45 policy, 35/35 tabel RLS aktif, `idx_attendance_one_per_day` masih ada. |

## 14. Smoke tulis hosted

Dijalankan setelah verifikasi pasca-push lulus dan setelah PO menulis
`approve smoke tulis`. Fixture memakai `runId` unik dan dibersihkan sendiri.

### 14.1 `hosted_phase45_attendance_test.mjs` — 29/29 lulus

Check PK-06a yang relevan:

- `PK-06a: signature RPC PIN dan absensi sesuai kontrak baru` — PASS.
- `PK-06a: tabel PIN dan kolom PIN karyawan tertutup dari klien` — PASS.
- `karyawan: PIN benar diterima, PIN salah ditolak dengan sisa percobaan` —
  PASS (`remaining_attempts` 4 setelah satu PIN salah).
- `karyawan: set_employee_pin butuh bukti reset_pin milik pelaku` — PASS
  (tanpa bukti `42501`; dengan bukti berhasil, `must_change` TRUE, PIN lama
  ditolak, PIN baru diterima).
- `absensi: clock-in idempoten per hari Jakarta` — PASS (satu catatan).
- `absensi: clock-out hanya sekali` — PASS.
- `absensi: karyawan nonaktif tidak bisa clock-in` — PASS.
- `assignment: clock-in di cabang kedua memakai store cabang itu` — PASS.
- Isolasi tenant, RLS, grant DELETE, matriks izin, dan invariant fixture — PASS.

Baseline sebelum dan sesudah identik:
`{assignments:0, attendance:0, categories:15, employees:0, organizations:5, products:8, profiles:7, registers:5, stores:5, transactions:4}`.

### 14.2 `hosted_pk06a_concurrency_test.mjs` — 9/9 lulus

| Check | Hasil | Bukti |
|---|---|---|
| `amr` dari JWT setelah login sandi | PASS | `amr methods=password umur=0s`; payload JWT di-decode lokal, token tidak dicetak |
| `recover_my_pin` diterima server | PASS | `ok: true`; `get_my_pin_status` → `has_pin: true`, `must_change: false` |
| Clock-in paralel tepat satu catatan | PASS | dua pemanggil, satu baris `attendance_records` |
| 10 PIN salah paralel, karyawan non-akun | PASS | `{wrong_pin:5, locked:5, no_pin:0, ok:0, other:0}`; `pin_failed_count` = 5, `pin_locked_until` terisi |
| PIN benar saat terkunci, karyawan non-akun | PASS | `reason = locked`, 0 catatan absensi |
| 10 PIN salah paralel, akun email | PASS | `{wrong_pin:5, locked:5, no_pin:0, ok:0, other:0}`; `user_pins.failed_count` = 5 |
| PIN benar saat terkunci, akun email | PASS | `reason = locked`; status melaporkan `locked_until` |
| Bukti PIN sekali pakai, dua pemanggil paralel | PASS | tepat satu `set_employee_pin` berhasil, satu `42501`; hanya satu karyawan `pin_must_change` |
| Pemakaian ulang bukti setelah habis | PASS | `42501` "Verifikasi PIN diperlukan" |

Hasil ini membuktikan perilaku **dua koneksi nyata** yang tidak dapat dibuktikan
PGlite: hitungan berhenti tepat di 5 walau 10 permintaan dikirim bersamaan, dan
satu bukti hanya dapat dipakai satu kali.

### 14.3 Sisa data fixture

- Run pertama: 9/9 check lulus, tetapi cleanup gagal karena `registers` default
  belum dihapus. Sisa: 2 organization, 2 store, 2 profile, 2 auth user,
  2 `user_pins`, 1 `pin_proof`.
- Sisa itu dibersihkan memakai `hosted_pk06a_cleanup_ids.mjs`.
- Cleanup di skrip konkurensi diperbaiki, lalu skrip dijalankan ulang: 9/9 lulus
  dengan `Sesudah` identik dengan `Sebelum`.
- Baseline hosted final (read-only): organizations 5, stores 5, profiles 7,
  auth users 7, products 8, product_categories 15, employees 0,
  attendance_records 0, employee_branch_assignments 0, transactions 4,
  transaction_items 9, cash_shifts 2, registers 5, store_activity_log 11,
  `user_pins` 0, `pin_proofs` 0, store_members 7, organization_members 5.
  **Tidak ada sisa data fixture.**

## 15. Yang belum dijalankan

- Tidak ada commit atau push Git pada sesi ini.
- Belum: build aplikasi baru dirilis ke perangkat nyata, real-device smoke, UAT,
  printer.
- Belum: pemasangan bukti PIN pada void, tutup kasir, dan tutup paksa (PK-02/PK-04).
- Belum: migrasi karyawan lama tanpa akun ke akun (PK-06b).
