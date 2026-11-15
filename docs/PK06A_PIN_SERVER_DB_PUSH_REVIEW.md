# Paket Review `db push` — PK-06a PIN per Akun di Server

Status: **Fase A selesai dan terverifikasi lokal** pada 16 November 2026.
`db push` Fase B **belum dijalankan** dan menunggu approval PO yang berurutan.
Status yang boleh diklaim: `implemented` dan `verified locally`. Bukan
`deployed`, `device tested`, `UAT passed`, atau `production ready`.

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
  sesungguhnya baru dilakukan di Fase B (smoke tulis hosted).
- `recover_my_pin` diuji dengan klaim `request.jwt.claims` buatan, bukan token
  Auth nyata.
- `must_change` tersimpan dan dikembalikan `get_my_pin_status`, tetapi router
  hanya menggerbang `!hasPin`. Karyawan lama belum dimigrasi ke akun.
- Bukti PIN belum dipasang pada void, tutup kasir, dan tutup paksa (paket
  PK-02/PK-04).

## 6. Rencana Fase B

Fase B hanya dijalankan setelah approval PO berurutan. Setiap gate berhenti dan
melapor.

1. **Gate 0 — lokal:** cocokkan SHA-256 migration dengan bagian 1; pastikan hanya
   satu migration baru (lokal 25, latest `20261116000000`); jalankan ulang
   `flutter analyze`, `flutter test`, `test:pglite`, `build:fresh`,
   `smoke:fresh`, `tool/verify.sh`, dan `git diff --check`.
2. **Gate 1 — target dan state, read-only:** konfirmasi target `Etoong Dev`
   (`yxqfxlcduvbfbfyrpvbg`); hosted diharapkan 24 migration dengan latest
   `20261115000000`; lokal 25 dan selisih hanya
   `20261116000000_phase2_12_pin_server_side.sql`. Preflight read-only:
   - `supabase_migrations.schema_migrations` dan daftar versi remote;
   - keberadaan `user_pins`, `pin_proofs`, kolom baru `employees`, dan
     `verify_employee_pin`;
   - baseline row count seluruh tabel (khususnya `employees`,
     `attendance_records`, `auth.users`);
   - ACL efektif tabel dan kolom untuk `anon`/`authenticated`;
   - daftar fungsi `employee_clock_in`, `employee_clock_out`,
     `set_employee_pin`, dan `verify_employee_pin` beserta signature-nya.
3. **Gate 2 — backup:** backup schema/data baru beserta manifest row count dan
   checksum, termasuk snapshot ACL. Jangan menimpa backup lama.
4. **Gate 3 — dry-run, read-only:** `supabase db push --dry-run --remote` harus
   memuat tepat satu migration PK-06a dan tidak ada seed atau role.
5. **Berhenti dan tunggu `approve Fase B` dari PO.**
6. **Push:** `supabase db push --remote --yes`, tepat satu migration.
7. **Verifikasi pasca-push, read-only:** history 25/25 tanpa mismatch;
   `user_pins` dan `pin_proofs` ada dengan RLS aktif dan grant klien 0; kolom
   PIN karyawan tertutup; `verify_employee_pin` serta signature lama
   `employee_clock_in(uuid)`/`employee_clock_out(uuid)` tidak ada; signature
   2-arg ada; `private_*` tanpa `EXECUTE` klien; row count tabel lama tidak
   berubah.
8. **Smoke konkurensi hosted:** hanya dengan kredensial uji yang sah dan
   approval tambahan. Fokus: dua koneksi bersamaan pada PIN salah (batas 5),
   PIN benar saat terkunci, bukti sekali pakai pada dua request paralel, dan
   clock-in/out 2-arg. Jangan membuat atau mengubah data hosted tanpa approval.

## 7. Risiko dan mitigasi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| `verify_employee_pin` dan signature lama dihapus | Klien lama gagal | Flutter sudah memakai signature baru; `build:fresh` memverifikasi semua RPC di `lib/` ada; push hanya setelah dry-run menunjukkan satu migration |
| Hitungan gagal hilang bila memakai exception | Kunci bisa dilewati | Verifikasi mengembalikan `jsonb`; `FOR UPDATE` membuat hitungan atomik |
| Bukti PIN bocor atau dipakai ulang | Step-up bisa dipalsukan | Bukti 60 detik, sekali pakai, `purpose` terbatas, tanpa grant klien |
| `amr` tidak tersedia di JWT hosted | `recover_my_pin` selalu menolak | Gate 1 memeriksa klaim `amr` pada token uji sebelum push; bila tidak ada, pemulihan ditunda dan dilaporkan |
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
5. Shim bcrypt PGlite membuat kekuatan hashing dan konkurensi koneksi nyata
   belum terbukti sampai Fase B.
6. Layar Pengaturan → Akun menampilkan Ganti PIN dan Lupa PIN; item "Perangkat"
   belum ada (PK-06c).
7. `supabase/tests/hosted_phase45_attendance_test.mjs` masih memanggil
   `verify_employee_pin` dan `employee_clock_in/out` signature lama. Script
   hosted itu tidak termasuk gate Fase A; wajib diperbarui sebelum dijalankan
   setelah Fase B.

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

## 10. Gate Fase B

Belum dijalankan. Tidak ada DDL atau DML pada hosted dalam sesi Fase A ini.
