# Paket Review `db push` — PK-02 (M2E) Laporan Tutup Kasir, PIN tutup kasir, cetak, gate Buka Kasir

Status: **Fase A dan Fase B selesai** pada 17 November 2026. Migration PK-02
sudah **Deployed ke Etoong Dev** (`yxqfxlcduvbfbfyrpvbg`) dan smoke tulis hosted
lulus **18/18**. Status yang boleh diklaim: `implemented`, `verified locally`,
dan `hosted smoke verified`. Bukan `device tested`, `UAT passed`, atau
`production ready`. Build aplikasi baru **belum dirilis**.

Fase A (lokal, hosted tidak disentuh) selesai lebih dulu; Fase B dijalankan
setelah PO memberi tiga approval tertulis sekaligus: "approve Fase B PK-02",
"approve push", dan "approve smoke tulis". Bagian 1–11 di bawah adalah isi paket
yang disetujui; bagian 12–18 adalah hasil eksekusi Fase B dengan angka sebenarnya.

## 1. Berkas migration

| Berkas | Baris | SHA-256 |
|---|---:|---|
| `supabase/migrations/20261117000000_phase2_13_shift_close_report.sql` | 906 | `80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9` |

Tepat satu migration baru. Ke-25 migration lama tidak diubah; migration terakhir
sebelumnya adalah `20261116000000_phase2_12_pin_server_side.sql`
(SHA-256 `560cbb4d3214169d0f31c34ec98811c3f863b30f846cb699c3de8c35a2ef0fbd`,
sudah deployed). `supabase/complete_fresh_setup.sql` diregenerasi dari **41
sumber** (35 tabel, 144 fungsi).

## 2. Lingkup perubahan

### 2.1 Kolom baru pada tabel lama

| Kolom | Jenis | Catatan |
|---|---|---|
| `public.cash_shifts.close_report` | `jsonb` | Laporan beku (`schema_version` 1). `NULL` untuk shift yang ditutup sebelum PK-02. Ditulis sekali saat tutup. |
| `public.cash_shifts.close_report_version` | `integer` | `NULL` atau `>= 1` (constraint `cash_shifts_close_report_version_check`). |

Tidak ada tabel baru. Tidak ada baris dihapus. Tidak ada backfill: shift lama
tetap `NULL` dan dilaporkan jujur sebagai "laporan tidak tersedia".

### 2.2 Fungsi baru

| Fungsi | Sifat | Isi |
|---|---|---|
| `public.private_build_shift_close_report(uuid, integer, text, text, uuid, timestamptz)` | `STABLE SECURITY DEFINER`, tanpa EXECUTE klien | Satu-satunya penyusun isi laporan: kas, pendapatan per metode (selalu tiga metode), pengeluaran per sumber dana + rincian, kas masuk/keluar, pembatalan, barang & jasa terjual, pesanan tersimpan tersinkron, pajak, catatan. |
| `public.guard_shift_close_rpc()` | fungsi trigger | Menolak INSERT `status='closed'` dan UPDATE penutupan di luar RPC (GUC `etoong.shift_close_rpc`). **Tidak memeriksa role**: `service_role` dan `postgres` juga terkena. |
| `public.close_cash_shift_v3(uuid, integer, text, text, text, text)` | `SECURITY DEFINER`, EXECUTE `authenticated` | Satu-satunya jalur penutupan. |
| `public.preview_shift_close(uuid, integer)` | `SECURITY DEFINER`, EXECUTE `authenticated` | Pratinjau read-only, tanpa PIN, tanpa menulis apa pun. |
| `public.get_shift_close_report(uuid)` | `SECURITY DEFINER`, EXECUTE `authenticated` | Cetak ulang: laporan beku + blok koreksi setelah tutup terpisah. |

### 2.3 Fungsi yang dibuat ulang

- `public.verify_my_pin(text, text)` — TTL per tujuan dan satu bukti hidup per
  pengguna+tujuan.
- `public.guard_closed_cash_shift()` — daftar kolom beku ditambah
  `close_report` dan `close_report_version`.
- `public.report_phase3_client_capability(text)` — daftar putih kini 5 nama,
  termasuk `close_cash_shift_v3`.
- `public.close_cash_shift(uuid, integer, text, text, text)` — wrapper 5-arg
  menjadi stub `0A000`.
- `public.close_cash_shift_v2(uuid, integer, text, text, text, text)` — stub
  `0A000` (grant dipertahankan agar klien lama menerima pesan jelas, bukan
  "fungsi tidak ada").

### 2.4 Trigger baru

`trg_guard_shift_close_rpc` — `BEFORE INSERT OR UPDATE ON public.cash_shifts
FOR EACH ROW`. Didaftarkan ulang dengan `DROP TRIGGER IF EXISTS` supaya replay
aman.

## 3. Kontrak `close_cash_shift_v3`

Masukan: `p_shift_id`, `p_closing_cash`, `p_difference_reason`,
`p_closing_notes`, `p_idempotency_key`, `p_manager_override_reason`.

Urutan eksekusi (angka kas dihitung **sekali**):

1. `require_store_permission(store, 'shift.close')` dan
   `report_phase3_client_capability('close_cash_shift_v3')`.
2. Validasi bentuk: `p_closing_cash >= 0` dan idempotency key tidak kosong
   (`23514`).
3. `pg_advisory_xact_lock` pada `(store, key)`; cek `rpc_idempotency` scope
   `close_cash_shift_v3` dengan `payload_hash`. Hash sama → replay; hash beda →
   `23505`.
4. Ambil shift `FOR UPDATE` pada toko aktif (`P0002` bila tidak ada).
5. Tentukan tujuan PIN: pemilik shift → `shift.close` + `close_shift`; selain
   itu → `shift.manage` + alasan override wajib + `force_close_shift`.
6. `v_closed_at := now()` lalu **bangun laporan** lewat
   `private_build_shift_close_report(...)` → `v_report`. Ini satu-satunya tempat
   angka kas dihitung.
7. Baca `expected_cash` dan `cash_difference` **dari `v_report`** (tidak ada
   SELECT agregat terpisah di RPC).
8. **Validasi yang bisa gagal dijalankan sebelum bukti PIN dikonsumsi**: alasan
   selisih wajib bila `cash_difference <> 0` (`23514`, memakai nilai
   `v_report`).
9. `private_consume_pin_proof(actor, purpose)` — `42501
   'Verifikasi PIN diperlukan'` bila bukti tidak ada, kedaluwarsa, sudah
   terpakai, atau milik pengguna/tujuan lain.
10. Satu UPDATE `status='closed'` dengan **seluruh kolom snapshot diambil dari
    `v_report->'cash'`** (`cash_sales`, `non_cash_sales`, `voided_cash_total`,
    `prior_shift_void_cash`, `cash_in_total`, `cash_out_total`,
    `transaction_count`, `expected_cash`, `cash_difference`), plus
    `close_report` dan `close_report_version = 1`, dengan
    `set_config('etoong.shift_close_rpc', 'on', TRUE)` transaksi-lokal.
11. Tulis `rpc_idempotency` dan kembalikan respons yang juga memakai angka dari
    `v_report`.

Rumus `expected_cash` tidak berubah:
`opening_cash + cash_sales + cash_in_total − cash_out_total −
prior_shift_void_cash`. Karena snapshot dan `close_report.cash` sama-sama berasal
dari `v_report`, keduanya mustahil berbeda. Bukti: test **B8b** membandingkan
setiap kolom snapshot `cash_shifts` dengan `close_report.cash` (angka nol dan
bukan nol, termasuk void lokal + void dari shift lain).

Alasan urutan 8 sebelum 9: bukti PIN tidak boleh habis untuk permintaan yang
pasti gagal; pengguna tidak dipaksa memverifikasi PIN ulang hanya karena selisih
uang belum beralasan. Bukti: test **B8c** memastikan bukti PIN tetap
`consumed_at = NULL` setelah penolakan `23514`, lalu terpakai tepat sekali pada
penutupan berikutnya.

## 4. Replay idempotency

- Scope unik `(store_id, scope, idempotency_key)` di `rpc_idempotency`, dengan
  `actor_id`, `register_id`, `shift_id`, dan `payload_hash`.
- Replay mengembalikan **respons tersimpan apa adanya**, lalu menambahkan
  `idempotent_replay = true` lewat `jsonb_set` **pada salinan**. Respons
  tersimpan tidak pernah ditulis ulang.
- Bukti: test **C12** (`PK-02 C12: replay mengembalikan idempotent_replay tanpa
  mengubah respons tersimpan`) membandingkan isi `rpc_idempotency.response`
  sebelum dan sesudah replay dan memastikan hanya salinan yang berubah.
- Payload berbeda dengan kunci sama → `23505` (test C13).

## 5. Penutupan jalur lama (6 jalur)

| Jalur | Perilaku sekarang | Bukti |
|---|---|---|
| `close_cash_shift_v3` | Satu-satunya jalur sah | A1–A7, B8–B11, C12–C15, D16–D20 |
| `close_cash_shift_v2` | Stub `0A000`, grant dipertahankan | E21 |
| `close_cash_shift(uuid, integer, text, text, text)` (wrapper 5-arg) | `0A000` | E22 |
| `close_cash_shift_legacy_internal` | Tetap tanpa grant klien | E23 |
| `UPDATE cash_shifts SET status='closed'` langsung | Ditolak trigger `guard_shift_close_rpc` (`42501`) | E24 |
| `INSERT cash_shifts (... status='closed')` langsung | Ditolak trigger yang sama | E25 |
| `service_role` / `postgres` | **Tetap kena trigger**; hanya RLS dan grant yang dilewati | kode trigger + E24/E25 (dijalankan sebagai `postgres` di PGlite) |

Satu-satunya pengecualian adalah GUC transaksi-lokal
`etoong.shift_close_rpc = 'on'` yang hanya dipasang di dalam RPC penutupan dan di
`restore_rehearsal.mjs` (jalur pemulihan backup). Bukti: E25b menjalankan GUC di
dalam `db.transaction` dan memastikan efeknya hilang setelah transaksi.

## 6. Audit tulis langsung `cash_shifts`

Syarat PO butir 1: cari semua fixture/skrip yang INSERT/UPDATE `cash_shifts`
ke `status='closed'` lewat SQL langsung.

| Berkas | Baris | Sifat | Status |
|---|---|---|---|
| `supabase/tests/phase3_multi_register.test.mjs` | 193 | INSERT `status='open'` (menyiapkan shift uji) | **Aman**, bukan penutupan |
| `supabase/tests/phase2_shift_correction.test.mjs` | 200–205 | UPDATE snapshot shift tertutup | **Sengaja**: menguji guard, tetap `0A000` |
| `supabase/tests/restore_rehearsal.mjs` | INSERT generik `jsonb_populate_record` | Memulihkan baris `cash_shifts` dari backup | Diubah: dibungkus `db.transaction` + `set_config('etoong.shift_close_rpc','on',TRUE)` |
| Skrip hosted (`hosted_*.mjs`) | — | Tidak ada INSERT/UPDATE `cash_shifts` langsung | Tidak perlu diubah |

Catatan `restore_rehearsal.mjs`: GUC dipasang transaksi-lokal, sehingga rehearsal
pemulihan backup tetap bisa menulis baris shift tertutup tanpa membuka celah
permanen. Jalur pemulihan backup tidak memakai `service_role` sebagai alasan
untuk melemahkan trigger.

## 7. Bukti test merah (T2)

Dengan migration `20261117000000` **disembunyikan** dan
`complete_fresh_setup.sql` dibangun ulang tanpa berkas itu:

```text
tests 39
pass 2
fail 37
```

Dua yang lulus adalah E23 (`close_cash_shift_legacy_internal` tanpa grant) dan
E25b (GUC transaksi-lokal) karena keduanya menguji perilaku yang sudah ada
sebelum PK-02. Setelah migration dikembalikan: **42/42 lulus**.

Cakupan 42 test (grup A–G):

- **A (PIN):** tanpa bukti `42501`; PIN salah tidak menerbitkan bukti dan
  menaikkan `failed_count`; bukti tujuan lain ditolak; bukti kedaluwarsa
  ditolak; bukti milik pengguna lain ditolak; TTL 600 vs 60 detik; **satu bukti
  hidup per pengguna+tujuan**; bukti sekali pakai.
- **B (laporan beku):** tutup sukses mengisi `close_report`; **B8b** — setiap
  kolom snapshot `cash_shifts` sama dengan `close_report.cash`; **B8c** —
  penolakan alasan selisih setelah laporan dibangun tidak mengonsumsi bukti PIN,
  lalu bukti yang sama terpakai tepat sekali; `get_shift_close_report` identik
  dua kali; cetak ulang setelah koreksi tidak mengubah laporan; `close_report`
  tidak dapat ditimpa.
- **C (idempotency):** replay `idempotent_replay=true` tanpa mengubah respons
  tersimpan; payload beda `23505`; dua penutupan paralel hanya satu menutup;
  dua penutupan dengan key sama menjadi satu replay.
- **D (otorisasi):** shift orang lain tanpa `shift.manage` ditolak;
  `shift.manage` tanpa alasan override `23514`; tutup paksa mencatat
  `pin_purpose='force_close_shift'`; izin `get_shift_close_report` tiga arah;
  beda toko `P0002`.
- **E (jalur lama):** E21–E26 seperti tabel bagian 5.
- **F (isi laporan):** tiga metode bayar; pengeluaran laci vs non-laci;
  barang/jasa terjual hanya transaksi `completed` dan digabung per nama; void
  lokal vs void dari shift lain; pajak dari `transactions.tax_amount`; pesanan
  tersimpan hanya yang tersinkron; `transaction_count`; pratinjau tidak menulis
  dan angkanya sama dengan final; penanda alasan selisih wajib; pratinjau shift
  tertutup `0A000`.
- **G (replay migration):** migration PK-02 dapat dijalankan dua kali; shift
  lama tanpa `close_report` tetap terbaca.

## 8. Test lama yang disesuaikan

| Berkas | Perubahan | Hasil |
|---|---|---|
| `phase2_helpers.mjs` | `closeShiftV2` dihapus; ditambah `asFixtureOwner`, `seedPin`, `grantPinProof`, `closeShiftV3`, `previewClose`, `getCloseReport` | — |
| `phase2_cash_shift.test.mjs` | 6 panggilan → `closeShiftV3` | hijau |
| `phase2_financial_ledger.test.mjs` | 2 panggilan → `closeShiftV3` | hijau |
| `phase2_data_hardening.test.mjs` | 2 panggilan → `closeShiftV3` | hijau |
| `phase2_shift_correction.test.mjs` | helper 1 → `closeShiftV3` | hijau |
| `phase3_multi_register.test.mjs` | 4 SQL langsung `close_cash_shift_v2` → `closeShiftV3` | 21/21 |
| `migration_integrity.test.mjs` | daftar `expected` + migration baru | 8/8 |
| `build_fresh_setup.mjs` | `expectFns` + 5 fungsi baru | PASS |
| `package.json` | `test:pglite` memuat `phase2_shift_close_report.test.mjs` | 275/275 |
| `restore_rehearsal.mjs` | GUC di dalam `db.transaction` | — |

Gabungan `phase2_cash_shift` + `phase2_financial_ledger` +
`phase2_data_hardening` + `phase2_shift_correction`: **74/74 lulus**.

## 9. Skrip hosted yang diubah (sudah dijalankan di Fase B)

Syarat PO butir 6: skrip hosted yang menguji perilaku v2 diubah menjadi uji
bahwa v2 **ditolak dengan `0A000`**, dan skrip smoke Fase B men-set PIN fixture
lewat RPC lebih dulu.

| Berkas | Perubahan |
|---|---|
| `supabase/tests/hosted_v2_register_test.mjs` | 4 panggilan v2 → uji `0A000`; alur v3 menyiapkan PIN lewat `set_my_pin` lalu `verify_my_pin(p_purpose)` |
| `supabase/tests/hosted_phase3_enforce_test.mjs` | 1 panggilan v2 → uji `0A000` + v3 dengan PIN |

Keduanya belum dijalankan di Fase A. Pada Fase B keduanya **sudah dijalankan**
dengan approval "approve smoke tulis" dan lulus: `hosted_phase3_enforce_test.mjs`
**9/9** dan `hosted_v2_register_test.mjs` **21/21** (bagian 17).

## 10. Perubahan Flutter

| Berkas | Isi |
|---|---|
| `lib/features/cash_shift/models/shift_close_report.dart` | DTO laporan + sub-blok, `fromJson` toleran (kunci hilang → 0/null), `ShiftClosePreview`, `ShiftCloseReportEnvelope`, `PostCloseCorrectionsView` |
| `lib/features/cash_shift/screens/shift_close_flow_sheet.dart` | Alur 4 langkah PIN → hitung uang → konfirmasi → pratinjau; syarat PO 3 |
| `lib/features/cash_shift/widgets/shift_close_report_view.dart` | Satu tampilan untuk pratinjau dan cetak ulang |
| `lib/features/cash_shift/widgets/open_shift_sheet.dart` | `OpenShiftForm`/`OpenShiftSheet` dipakai kartu Shift Kasir dan gate POS |
| `lib/features/cash_shift/repositories/cash_shift_repository.dart` | `close_cash_shift_v3`, `previewClose`, `fetchCloseReport` |
| `lib/features/cash_shift/providers/cash_shift_providers.dart` | `ShiftCloseFailureKind`, `ShiftCloseOutcome`, `closeShiftDetailed`, `previewClose`, `shiftCloseReportProvider` |
| `lib/features/cash_shift/screens/cash_shift_screen.dart` | `_CloseShiftSheet` lama (273 baris) dihapus; `_OpenShiftCard` jadi wrapper `OpenShiftForm`; `_ShiftDetailSheet` + blok cetak ulang |
| `lib/screens/pos/widgets/open_shift_gate.dart` | `evaluateOpenShiftGate` (fungsi murni) + `OpenShiftGate` (overlay) |
| `lib/screens/pos/pos_screen.dart` | `_gateState()` + overlay gate |
| `lib/services/receipt/thermal_text_utils.dart` | Helper teks thermal bersama struk + laporan |
| `lib/services/receipt/shift_close_report_printer.dart` | Thermal 58/80 mm: laporan, barang terjual, blok koreksi |
| `lib/services/shift_close_report_pdf_service.dart` | PDF A4 `build`/`export`/`exportItemsSold` |
| `lib/services/receipt/receipt_bluetooth_printer.dart` | Refactor ke helper bersama (perilaku struk tidak berubah) |

Perilaku yang dijaga (syarat PO 3):

- Cetak dari **respons final** (`close_report` v3), bukan pratinjau.
- Final ≠ pratinjau → pemberitahuan berisi angka pratinjau dan angka final.
- Server minta alasan selisih yang tadinya tidak perlu (`23514`) → kembali ke
  langkah hitung uang.
- Final menolak bukti PIN (`42501`) → kembali ke langkah PIN **tanpa menghapus**
  angka, alasan, dan catatan.

Peran yang dapat mengakses POS: **owner, manager, cashier** (`pos.sell`).
Gate "Buka Kasir" hanya mengunci peran ber-`shift.open` (owner, manager,
cashier). `warehouse` dan `staff` tidak punya `shift.open`, sehingga POS tidak
terkunci untuk mereka; server tetap menolak penjualan tanpa shift.

## 11. Gate lokal (angka pasti)

| Gate | Hasil |
|---|---|
| `flutter analyze` | **0 isu** |
| `flutter test` | **533/533 lulus** (baseline PK-06a 511/511) |
| `npm --prefix supabase/tests run test:pglite` | **275/275 lulus** (baseline 233/233) |
| `npm --prefix supabase/tests run build:fresh` | PASS — **41 sumber, 35 tabel, 144 fungsi** |
| `npm --prefix supabase/tests run smoke:fresh` | PASS |
| `tool/verify.sh` (Git Bash) | **exit 0** — analyze 0 isu, redaction guard OK, 533 test hijau |

Gate dijalankan ulang penuh setelah perbaikan "hitung angka kas sekali"
(migration 906 baris, SHA-256
`80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9`). Semua gate
dijalankan **berurutan**, bukan paralel, agar tidak ada artefak konkurensi.

Test Flutter baru:

| Berkas | Jumlah | Isi |
|---|---:|---|
| `test/features/cash_shift/shift_close_flow_test.dart` | 10 | Alur 4 langkah, tujuan PIN, cetak dari respons final, final ≠ pratinjau, `23514`, `42501`, offline |
| `test/screens/pos/pos_open_shift_gate_test.dart` | 12 | `evaluateOpenShiftGate` untuk peran ber- dan tanpa `shift.open` |
| `test/features/cash_shift/cash_shift_screen_test.dart` | 19 | Disesuaikan ke alur PIN baru; layout HP/tablet portrait/landscape × skala 1.0/1.5/2.0 |

Regresi layout yang ditemukan lewat test dan diperbaiki **di kode produksi**:
`ShiftCloseFlowSheet` memakai `Flexible(child: ListView)` di dalam `Column`
sehingga pada 390 px + skala 2.0 `PinPad` tidak pernah dibangun; label "Langkah
x dari 4" juga tidak fleksibel (overflow 6 px). Perbaikan: satu
`SingleChildScrollView`, tiap langkah menjadi `Column mainAxisSize.min`, dan
label langkah dibungkus `Flexible`.

## 11.1 Keterbatasan

- **PGlite memakai shim** `extensions.crypt(text, text) → $1` dan
  `gen_salt → 'shim'`, sehingga test membuktikan logika hitungan, kunci, TTL,
  dan konsumsi bukti — **bukan** kekuatan bcrypt.
- **PGlite hanya satu koneksi**, sehingga konkurensi nyata (dua penutupan
  paralel, dua pemakaian bukti PIN paralel, trigger guard terhadap
  `service_role` sungguhan) hanya dapat dibuktikan di hosted. Keterbatasan ini
  sudah **terjawab di Fase B**: konkurensi nyata dibuktikan hosted (bagian 17).
- Skrip hosted yang diubah **belum dijalankan** pada saat Fase A; seluruhnya
  sudah dijalankan di Fase B (bagian 17).
- Belum ada uji perangkat nyata: printer thermal 58/80 mm, dialog PDF, dan
  perilaku Android nyata belum diverifikasi.
- Shift yang ditutup sebelum PK-02 tidak punya `close_report`; UI menyatakan
  itu secara jujur dan tidak mencoba merekonstruksi laporan.
- Status saat Fase A: `implemented` + `verified locally`. Status akhir setelah
  Fase B: ditambah `hosted smoke verified`.

## 11.2 Rencana Fase B (sudah dieksekusi)

Rencana di bawah disusun di Fase A dan **seluruhnya sudah dijalankan** pada
17 November 2026; hasil aktualnya ada di bagian 12–18.

1. Gate 0 lokal ulang: SHA-256 migration, seluruh gate bagian 11.
2. Gate 1 read-only hosted: konfirmasi history 25 versi, `close_report` belum
   ada, `close_cash_shift_v2` masih v2 asli.
3. Gate 2: backup baru + verifikasi checksum + snapshot ACL + row count
   baseline (organizations 5, stores 5, profiles 7, auth.users 7, products 8,
   categories 15, employees 0, attendance 0, assignments 0, transactions 4,
   cash_shifts 2, `user_pins` 0, `pin_proofs` 0).
4. Gate 3: `db push --dry-run --remote` — harus tepat satu migration,
   `seeds: []`, `roles: []`.
5. `db push --remote --yes` hanya setelah PO menulis "approve Fase B PK-02".
6. Verifikasi pasca-push read-only: history 26/26 tanpa mismatch, kolom dan
   constraint baru, 5 fungsi baru, trigger baru, ACL, row count 35 tabel lama
   tidak berubah.
7. Smoke tulis hosted hanya setelah PO menulis "approve smoke tulis":
   `hosted_pk02_shift_close_test.mjs` (baru), lalu regresi
   `hosted_phase45_attendance_test.mjs`, `hosted_pk06a_concurrency_test.mjs`,
   `hosted_phase3_enforce_test.mjs`, dan `hosted_v2_register_test.mjs`; fixture
   dibersihkan sejauh mungkin.
8. **Urutan pemasangan: database dulu, build aplikasi baru sesudahnya**, karena
   klien lama memanggil `close_cash_shift_v2` yang kini menjadi stub `0A000`.

## 12. Gate 0 — verifikasi lokal ulang (Fase B)

Dijalankan berurutan, bukan paralel, tepat sebelum menyentuh hosted.

| Pemeriksaan | Hasil |
|---|---|
| SHA-256 migration PK-02 | `80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9` — **cocok** dengan yang disetujui |
| SHA-256 migration PK-06a | `560cbb4d3214169d0f31c34ec98811c3f863b30f846cb699c3de8c35a2ef0fbd` — **tidak berubah** |
| Jumlah migration lokal | **26** (25 lama + 1 baru) |
| `flutter analyze` | **0 isu** |
| `flutter test` | **533/533 lulus** |
| `npm --prefix supabase/tests run test:pglite` | **275/275 lulus** |
| `npm --prefix supabase/tests run build:fresh` | PASS — **41 sumber, 35 tabel, 144 fungsi** |
| `npm --prefix supabase/tests run smoke:fresh` | PASS |
| `tool/verify.sh` (Git Bash) | **exit 0** |

## 13. Gate 1 — keadaan hosted read-only sebelum push

Semua perintah memakai `--remote --read-only`. Tidak ada DDL/DML.

| Pemeriksaan | Hasil |
|---|---|
| `migration list --remote` | **25 terapan + 1 pending** (`20261117000000`); tidak ada history hosted lain sampai `20261116000000` |
| Tabel publik | **35** tabel |
| Row count baseline | organizations 5, stores 5, profiles 7, auth.users 7, products 8, product_categories 15, transactions 4, cash_shifts 2, employees 0, attendance_records 0, organization_members 5, registers 5, rpc_idempotency 7, store_activity_log 11, store_members 7, store_role_permissions 70, financial_ledger_entries 14, transaction_items 9, cash_shift_movements 1, daily_expenses 1, stock_opname_sessions 1, `user_pins` 0, `pin_proofs` 0, sisanya 0 |
| Shift `status='open'` | **1 shift** — id `2c969903-a908-4b96-8c1b-74476905354c`, store/register `58c3489d-7f9e-4884-8088-0956beddb8ce`, `opened_by` `b375ca09-6520-405a-9a6b-0485738b6e29`, `SH-20261115-DF823`, `opened_at` `2026-11-15 11:11:01.758797+00` |
| Hak EXECUTE "sebelum" | `close_cash_shift_v2` auth=true/svc=true/anon=false; `close_cash_shift` 5-arg auth=true/svc=true/anon=false; `verify_my_pin` auth=true/svc=true/anon=false; `close_cash_shift_legacy_internal` anon/auth/svc **semua false** |
| Kolom `close_report` / `close_report_version` | **belum ada** (0 baris) |
| Trigger `cash_shifts` | hanya `trg_guard_closed_cash_shift`, `trg_ledger_shift_close`, `trg_ledger_shift_insert` — trigger guard RPC **belum ada** |
| Jumlah fungsi publik | 139 |

**Shift `status='open'` yang ditemukan:** satu shift lama milik `b375ca09-…`
di store/register `58c3489d-…` (`SH-20261115-DF823`, dibuka 15 November 2026).
Tindakan yang disarankan: **tidak ditutup dalam paket ini** karena berada di luar
fixture dan bukan bagian PK-02; pemiliknya perlu menutupnya lewat
`close_cash_shift_v3` dari aplikasi, atau PO memutuskan penutupan administratif
sebagai paket terpisah dengan persetujuan baru. Shift ini tidak menghalangi
migration maupun smoke (smoke memakai register dan pengguna baru).

## 14. Gate 2 — backup pra-push

| Item | Nilai |
|---|---|
| Path backup | `D:\Etoong-db-backups\20261116_151208_pra_PK02` |
| Berkas | **232** berkas (231 dari skrip backup + `catalog/relacl_before.csv`) |
| Isi | `schema/` (183 berkas DDL), `data/` (35 tabel CSV), `catalog/` (columns, roles, rls_status, tables, row_counts_exact, `relacl_before.csv`), `migration_history.csv`, `manifest.json`, `checksums.sha256`, `backup.log` |
| Validasi skrip backup | encoding **0 masalah**, row count **0 masalah**, JSON **0 masalah** |
| Verifikasi checksum manifest | **0 salah, 0 hilang** dari 232 berkas |
| `catalog/relacl_before.csv` | **756 baris** (ACL tabel publik sebelum push) |

Backup dibuat dengan `supabase/scripts/backup_staging.ps1` (tanpa Docker:
`db schema declarative generate` + `db query --remote --read-only`). Pola sama
dengan backup `20261115_221352`.

## 15. Gate 3 — dry-run

```text
DRY RUN: migrations will *not* be pushed to the database.
Would push these migrations:
 • 20261117000000_phase2_13_shift_close_report.sql
{"upToDate":false,"dryRun":true,
 "migrations":["20261117000000_phase2_13_shift_close_report.sql"],
 "seeds":[],"roles":[]}
```

Tepat satu migration, `seeds: []`, `roles: []` — sesuai syarat.

## 16. Push dan verifikasi pasca-push

`supabase db push --remote --yes` menerapkan tepat satu migration:

```text
Applying migration 20261117000000_phase2_13_shift_close_report.sql...
{"upToDate":false,"dryRun":false,
 "migrations":["20261117000000_phase2_13_shift_close_report.sql"],
 "seeds":[],"roles":[]}
```

Tidak ada error. (Exit code 1 pada PowerShell hanya artefak pembacaan banner
stderr "Target: project …"; keberhasilan dibuktikan dari JSON keluaran dan
verifikasi di bawah.)

| Pemeriksaan | Hasil |
|---|---|
| History migration | **26/26 terapan, 0 pending, 0 mismatch**; latest `20261117000000` |
| Kolom baru | `close_report` **jsonb** nullable, `close_report_version` **integer** nullable — keduanya ada |
| Baris lama | **2 baris** `cash_shifts`, `close_report` dan `close_report_version` tetap **NULL** (tanpa backfill) |
| Fungsi baru | `close_cash_shift_v3`(6 arg), `preview_shift_close`(2), `get_shift_close_report`(1), `private_build_shift_close_report`(6), `private_consume_pin_proof`(2) — semua ada |
| Stub jalur lama | `close_cash_shift_v2` dan `close_cash_shift` 5-arg mengandung `0A000` di definisinya |
| Trigger | `trg_guard_shift_close_rpc` **terpasang** bersama `trg_guard_closed_cash_shift`, `trg_ledger_shift_close`, `trg_ledger_shift_insert` |
| ACL fungsi baru | `close_cash_shift_v3`, `preview_shift_close`, `get_shift_close_report`, `verify_my_pin`, `report_phase3_client_capability` → authenticated **true**, anon **false** |
| ACL internal | `private_build_shift_close_report`, `guard_shift_close_rpc`, `close_cash_shift_legacy_internal` → anon/auth/svc **semua false** |
| ACL tabel | `relacl_after.csv` **756 baris**, `Compare-Object` sebelum vs sesudah **kosong** (tidak ada perubahan ACL tabel) |
| TTL `verify_my_pin` | `INTERVAL '10 minutes'` untuk `close_shift`/`force_close_shift`, `ELSE INTERVAL '60 seconds'` |
| Row count 35 tabel | **identik** dengan baseline Gate 1 (`SEMUA ROW COUNT IDENTIK`) |

## 17. Smoke tulis hosted (Fase B)

Skrip baru: `supabase/tests/hosted_pk02_shift_close_test.mjs` — **1083 baris**,
SHA-256 `eb8e2358578e8af1e31f1b225c3c32bda18e650f08884395b12189d3b8da1da6`.
Skrip bantu cleanup: `supabase/tests/hosted_pk02_cleanup_ids.mjs` — **178 baris**,
SHA-256 `0d4dfb1c629f92f381e31eb4d800f1b7cc78bc77182d84575ebd01c5d47333ba`.

Interlock: skrip **berhenti dengan exit 2** bila `APPROVE_SMOKE_TULIS !== '1'`
(diuji ulang: `DITOLAK: smoke tulis hosted hanya berjalan dengan
APPROVE_SMOKE_TULIS=1 …`). Fixture memakai runId unik berawalan
`pk02-smoke-<timestamp>` dengan pengguna, toko, register, dan produk **baru**;
PIN dibuat saat runtime lewat `set_my_pin` dan **tidak ditulis di berkas**;
`proof_id`, token, dan kunci API tidak pernah dicetak.

Hasil: **18/18 check lulus** (tiga run berturut-turut, termasuk run terakhir
dengan PIN acak).

| # | Skenario | Hasil | Bukti angka |
|---|---|---|---|
| 1 | PIN salah tidak menerbitkan bukti | PASS | `reason=wrong_pin`, `proof_baru=0`, `user_pins.failed_count=1` |
| 2a | Tujuan verifikasi tidak dikenal | PASS | `23514` "Tujuan verifikasi PIN tidak dikenal" |
| 2b | Tanpa bukti PIN tutup shift | PASS | `42501` "Verifikasi PIN diperlukan"; shift tetap `open`, `close_report` NULL |
| 2c | Bukti tujuan lain (`reset_pin`) untuk tutup shift | PASS | `42501` — bukti tujuan lain tidak dipakai |
| 3 | Alasan selisih hilang | PASS | `23514` "Alasan selisih kas wajib diisi (selisih 5000)"; bukti hidup `1 → 1` (tidak terpakai); shift tetap open; penutupan berikutnya memakai bukti yang sama dan berhasil |
| 4 | Tutup benar + snapshot = `close_report.cash` | PASS | `opening_cash=100000`, `cash_sales=40000`, `expected=140000`, `closing=140000`, `diff=0`, `transaction_count=1`, 10 pasangan kolom snapshot vs laporan identik |
| 5 | Cetak ulang identik + koreksi pasca-tutup terpisah | PASS | Dua kali `get_shift_close_report` → `close_report` `deepEqual`; setelah void: `post_close_corrections.count=1`, `cash_effect=-40000`, laporan beku tidak berubah |
| 6 | Replay idempotency | PASS | `idempotent_replay=true`, isi respons tersimpan identik, receipt `1`, respons tersimpan tetap `false`, tidak ada bukti baru |
| 6b | Replay payload berbeda | PASS | `23505` "CONFLICT: idempotency key dipakai dengan scope atau payload berbeda" |
| 7 | Dua penutupan paralel | PASS | `sukses=1 gagal=1`, receipt `1`, satu baris `closed_at`, pemenang kasir; yang kalah ditolak |
| 8 | Dua pemakai satu bukti PIN paralel | PASS | `sukses=1 gagal=1`, receipt `1`, bukti tersisa `0` |
| 9a | Kasir menutup shift orang lain | PASS | `42501` "Akses ditolak: shift bukan milik pengguna aktif"; shift tetap open; owner menutup normal |
| 9b | Tutup paksa manajer | PASS | `store_activity_log.detail->>'pin_purpose' = force_close_shift`, alasan override tercatat |
| 10a | Stub `0A000` (v2 & wrapper 5-arg) | PASS | Keduanya `0A000` "Upgrade aplikasi diperlukan … close_cash_shift_v3"; shift tetap open |
| 10b | UPDATE `close_report` shift tertutup | PASS | `0A000` "snapshot bersifat beku"; `expected_cash` tetap 140000 |
| 10c | UPDATE `status='closed'` langsung | PASS | `42501` "Tutup shift wajib lewat close_cash_shift_v3"; shift tetap open |
| 11 | TTL bukti + satu bukti hidup | PASS | `close_shift=599s`, `force_close_shift=599s`, `void_transaction=59s`; bukti hidup `1`; bukti lama `consumed_at` terisi |
| 12 | Penjualan bersamaan tutup shift | PASS (teruji) | Penjualan menang balapan: `transaction_count=1`, `cash_sales=40000`, baris transaksi `1`; tidak ada penjualan yang hilang dari laporan |

Catatan skenario 12: pada run ini penjualan berhasil lebih dulu dan **masuk**
laporan. Cabang alternatif (penutupan menang, penjualan ditolak sebelum
tersimpan) juga diimplementasikan dan diverifikasi konsisten (`transaction_count=0`
dan tidak ada baris transaksi), sehingga tidak ada keadaan "penjualan tersimpan
tetapi tidak terhitung".

Regresi hosted lain dijalankan dengan interlock yang sama:

| Skrip | Hasil |
|---|---|
| `hosted_phase45_attendance_test.mjs` | **29/29 lulus** |
| `hosted_pk06a_concurrency_test.mjs` | **8/9 lulus**; satu-satunya kegagalan adalah check klaim `amr` yang tidak menyentuh PK-02 (lihat 17.1) |
| `hosted_phase3_enforce_test.mjs` | **9/9 lulus** — termasuk `close v2` ditolak `0A000` dan `close v3` menutup dengan laporan beku |
| `hosted_v2_register_test.mjs` | **21/21 lulus** — termasuk `close v2` ditolak `0A000`, `close v3` replay idempoten, key baru untuk shift tertutup ditolak, dan tidak ada shift aktif tersisa |

### 17.1 Kegagalan `hosted_pk06a_concurrency_test.mjs` yang bukan regresi PK-02

Check `amr: klaim password terbaca dari JWT tanpa mencetak token` gagal dengan
`AssertionError: timestamp amr di masa depan: -2s`, berulang pada dua run
berturut-turut. Penyebabnya **skew jam**, bukan perilaku `verify_my_pin`:
pengukuran langsung `now()` server vs jam lokal menunjukkan selisih **+1 sampai
+2 detik** (server lebih maju), dan assertion mensyaratkan `ageSeconds >= 0`
terhadap jam lokal. Delapan check lain — termasuk `recover_my_pin`, dua uji PIN
salah paralel, PIN benar saat terkunci, bukti PIN sekali pakai dua pemanggil
paralel, dan pemakaian ulang bukti — **lulus**, sehingga `verify_my_pin` versi
PK-02 terbukti tidak merusak PK-06a. Skrip tidak diubah di paket ini; perbaikan
toleransi skew adalah paket terpisah.

### 17.2 Sisa fixture

Cleanup otomatis berhasil menghapus seluruh baris non-finansial (register,
produk, transaksi, item, shift, `rpc_idempotency`, `store_activity_log`,
`store_members`, `product_categories`, `organization_members`, `pin_proofs`,
`user_pins`). Yang **tidak bisa** dibersihkan adalah baris yang ditahan
`financial_ledger_entries` append-only: trigger `trg_financial_ledger_immutable`
menolak DELETE/UPDATE (`0A000`), sehingga `DELETE stores` (cascade ke ledger)
dan `DELETE auth.users` (memicu `SET NULL` pada `financial_ledger_entries.actor_id`)
ikut ditolak. `organizations.created_by` (RESTRICT) juga menahan organisasi
selama profile pemiliknya belum bisa dihapus.

Sisa per run (identitas persis). Tiga run berasal dari smoke PK-02, dua run
berikutnya berasal dari regresi hosted Fase A yang memang membuat transaksi:

| Run | Store = Organization | Profile owner | Profile kasir | Ledger |
|---|---|---|---:|---:|
| `pk02-smoke-20261116083745-7c30bd` | `d1b51979-e936-494f-9762-8c28dc20a930` (`PK02 Smoke 20261116083745`) | `d1b51979-e936-494f-9762-8c28dc20a930` `pk02-smoke-20261116083745-7c30bd-owner@etoong.test` | `56e4da34-8b7d-4735-979b-f3b77fbfd634` `…-cashier@etoong.test` | 8 |
| `pk02-smoke-20261116084733-cce3ae` | `c50355c6-452a-4677-9da4-38ca850a00c2` (`PK02 Smoke 20261116084733`) | `c50355c6-452a-4677-9da4-38ca850a00c2` `…-owner@etoong.test` | `3e459aec-2cad-4e1f-8137-2eb949195050` `…-cashier@etoong.test` | 8 |
| `pk02-smoke-20261116084850-d757e2` | `9ae9cc3e-0a13-4573-a7cd-54ad29f994f7` (`PK02 Smoke 20261116084850`) | `9ae9cc3e-0a13-4573-a7cd-54ad29f994f7` `…-owner@etoong.test` | `5d3f2367-010b-4fcb-b0ec-c2602d634773` `…-cashier@etoong.test` | 8 |
| `hosted_phase3_enforce_test.mjs` | `aa2c8513-9926-4b4b-bcff-edb2064fb5ad` (`Toko baru`) | `aa2c8513-9926-4b4b-bcff-edb2064fb5ad` `qa_enforce_mwj48jn78555be@etoong.test` | — (hanya 1 akun) | 3 |
| `hosted_v2_register_test.mjs` | `e020f1ec-0b2f-4a0a-bdaa-0378837d3b06` (`Toko baru`) | `e020f1ec-0b2f-4a0a-bdaa-0378837d3b06` `qa_owner_a_mwj48vvuef55b5@etoong.test` | — (owner B dan kasir sudah terhapus) | 8 |

Komposisi 35 entri ledger yang tersisa:

- 24 entri dari 3 run PK-02 — tiap run: `shift_open/opening_cash 100000`,
  `sale/payment_receipt 40000` (×2), `sale/sales_revenue 0` (×2),
  `sale_void/payment_receipt -40000`, `sale_void/sales_revenue 0`,
  `shift_close/cash_variance -40000`.
- 3 entri dari `hosted_phase3_enforce_test.mjs`: `shift_open/opening_cash
  100000`, `sale/payment_receipt 20000`, `sale/sales_revenue 0`.
- 8 entri dari `hosted_v2_register_test.mjs`: `shift_open/opening_cash 100000`,
  `cash_movement/cash_in 50000`, `sale/payment_receipt 20000` (×2),
  `sale/payment_receipt 40000`, `sale/sales_revenue 0` (×3).

Row count akhir vs baseline Gate 1 (35 tabel publik; 31 tabel publik lain identik):

| Tabel | Baseline | Akhir | Selisih |
|---|---:|---:|---:|
| `financial_ledger_entries` | 14 | 49 | +35 |
| `stores` | 5 | 10 | +5 |
| `organizations` | 5 | 10 | +5 |
| `profiles` | 7 | 15 | +8 |
| `auth.users` | 7 | 15 | +8 |
| `product_categories` | 15 | 15 | 0 |
| `organization_members` | 5 | 5 | 0 |
| `user_pins` | 0 | 0 | 0 |
| `pin_proofs` | 0 | 0 | 0 |
| `cash_shifts` | 2 | 2 | 0 |
| `transactions` | 4 | 4 | 0 |
| 31 tabel publik lain | — | — | 0 |

Catatan: `auth.users` bukan bagian dari 35 tabel publik, tetapi ikut dilaporkan
karena naik 7 → 15 (8 akun fixture yang tidak bisa dihapus).

Shift `status='open'` akhir tetap **1** (shift lama `2c969903-…`, bukan fixture).
`user_pins` dan `pin_proofs` kembali **0**, jadi tidak ada kredensial uji
tertinggal. Sisa di atas hanya jejak finansial append-only yang memang tidak
boleh dihapus; pencatatan ini disengaja agar angka hosted jujur.

## 18. Penyimpangan dan catatan Fase B

1. **Exit code PowerShell.** `supabase db push` mengembalikan exit code 1 karena
   PowerShell membaca banner stderr sebagai error. Keberhasilan dibuktikan dari
   JSON (`upToDate:false`, satu migration, tanpa error) dan verifikasi pasca-push,
   bukan dari exit code.
2. **`relacl_before.csv`/`relacl_after.csv`.** `backup_staging.ps1` tidak menulis
   berkas ACL; keduanya ditambahkan lewat query read-only dan manifest/checksum
   diperbarui manual (232 berkas).
3. **Cleanup tidak penuh.** Ledger append-only menahan **5 store** fixture (3
   store smoke PK-02 + 1 store `hosted_phase3_enforce_test.mjs` + 1 store
   `hosted_v2_register_test.mjs`). Tidak ada upaya mematikan trigger, mengubah
   `session_replication_role`, atau menghapus entri ledger — sesuai larangan
   "jangan memperbaiki sendiri di hosted".
4. **Smoke dijalankan tiga kali.** Run pertama memakai PIN statis dan cleanup
   yang belum lengkap; skrip lalu diperbaiki (PIN runtime, urutan FK benar) dan
   dijalankan dua kali lagi. Ketiga run 18/18 lulus; residu ketiganya dilaporkan
   di 17.2.
5. **`hosted_pk06a_concurrency_test.mjs` 8/9.** Kegagalan murni skew jam pada
   assertion `amr`, bukan regresi PK-02 (bukti di 17.1). Tidak diperbaiki di paket
   ini karena di luar lingkup.
6. **Shift open lama tidak ditutup.** Shift `2c969903-…` milik pengguna lain
   dibiarkan apa adanya; lihat rekomendasi Gate 1.
7. **Bukan device tested.** Semua bukti berasal dari SQL/HTTP langsung ke hosted
   dan PGlite; printer thermal, PDF, dan perangkat Android nyata belum diuji.
   Build aplikasi baru belum dirilis, sehingga klien lama akan menerima pesan
   `0A000` "Upgrade aplikasi diperlukan" saat menutup shift.
8. **Residu dari regresi hosted.** `hosted_phase3_enforce_test.mjs` (9/9) dan
   `hosted_v2_register_test.mjs` (21/21) juga membuat transaksi, sehingga
   masing-masing meninggalkan 1 store/organisasi + 1 profile + 3/8 entri ledger.
   Keduanya dibersihkan sejauh mungkin dengan
   `hosted_pk02_cleanup_ids.mjs` dan sisanya dilaporkan di 17.2. Skrip regresi
   itu sendiri **tidak diubah** di paket ini.
9. **SHA skrip tidak berubah setelah perbaikan cleanup.** Perbaikan urutan
   cleanup dan PIN runtime dilakukan **sebelum** run 2 dan 3; SHA-256 yang
   tercatat di atas (`eb8e2358…1da6` / `0d4dfb1c…33ba`) adalah versi final yang
   dipakai pada run terakhir dan pada cleanup residu.

## 19. Temuan di luar lingkup (tidak dikerjakan di PK-02)

- `must_change` belum menggerbang router.
- Bukti PIN belum diwajibkan di `void_transaction`.
- Karyawan lama belum dimigrasi ke PIN 6 digit.
- `reset_user_pin` masih memakai izin `attendance.manage` (seharusnya
  `staff.manage` dengan batas role, PK-04).
- Item "Perangkat" di Pengaturan belum ada (PK-06c).
- `docs/SESSION_MEMORY.md` belum diperbarui.
- Rehearsal restore backup belum dijalankan.
- Build aplikasi baru belum dirilis.
- Hapus pengeluaran masih DELETE langsung dari klien (bukan RPC).
- **RPC penjualan vs baris shift (temuan baru, di luar lingkup PK-02).** Hasil
  pengecekan kode: `create_transaction_with_items_v2` → `resolve_active_shift_v2`
  **sudah** mengunci baris shift (`FOR UPDATE OF cs`) saat memeriksa
  `cs.status = 'open'`, dan `create_transaction_with_items_internal` mengulang
  `FOR UPDATE OF cs` sebelum `INSERT INTO transactions`. Jadi pola "transaksi
  masuk ke shift yang sudah ditutup" **tidak terbukti** pada jalur v2; keduanya
  serial terhadap `close_cash_shift_v3` yang memakai `FOR UPDATE`.
  Sisa risiko yang masih terbuka: (a) `resolve_active_shift` (versi legacy 1-arg)
  hanya `STABLE` tanpa kunci, tetapi ia hanya dipakai
  `create_transaction_with_items` legacy yang kini menjadi stub `0A000`;
  (b) trigger `enforce_phase3_transaction_context` memeriksa `status='open'`
  tanpa mengunci baris, sehingga pengaman terakhirnya bergantung pada kunci di
  RPC — jalur tulis langsung ke `transactions` sudah ditutup grant/RLS
  (`security_forward_fix`); (c) `record_cash_movement_v2` dan
  `record_expense_v1` juga memakai `FOR UPDATE`, sedangkan
  `convert_held_order_to_sale_v2` mengunci `saved_orders` lalu memanggil v2.
  Catatan: pembuktian isolasi antar koneksi nyata hanya bisa dilakukan di hosted
  (PGlite satu koneksi). Tidak ada perubahan kode untuk temuan ini di PK-02.
