# Paket Review `db push` — PK-02 (M2E) Laporan Tutup Kasir, PIN tutup kasir, cetak, gate Buka Kasir

Status: **Fase A selesai dan terverifikasi lokal** pada 17 November 2026.
Hosted `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) **tidak disentuh sama sekali** di
Fase A. Status yang boleh diklaim: `implemented` dan `verified locally`.
Bukan `device tested`, `UAT passed`, atau `production ready`.

Dokumen ini disiapkan sebagai bahan approval **Fase B** (`db push`) dan belum
menjalankan satu pun perintah yang menulis ke hosted.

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

## 9. Skrip hosted yang diubah (belum dijalankan)

Syarat PO butir 6: skrip hosted yang menguji perilaku v2 diubah menjadi uji
bahwa v2 **ditolak dengan `0A000`**, dan skrip smoke Fase B men-set PIN fixture
lewat RPC lebih dulu.

| Berkas | Perubahan |
|---|---|
| `supabase/tests/hosted_v2_register_test.mjs` | 4 panggilan v2 → uji `0A000`; alur v3 menyiapkan PIN lewat `set_my_pin` lalu `verify_my_pin(p_purpose)` |
| `supabase/tests/hosted_phase3_enforce_test.mjs` | 1 panggilan v2 → uji `0A000` + v3 dengan PIN |

Keduanya **belum dijalankan** karena hosted tidak disentuh di Fase A. Fase B
wajib menjalankannya dengan approval "approve smoke tulis".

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

## 12. Keterbatasan

- **PGlite memakai shim** `extensions.crypt(text, text) → $1` dan
  `gen_salt → 'shim'`, sehingga test membuktikan logika hitungan, kunci, TTL,
  dan konsumsi bukti — **bukan** kekuatan bcrypt.
- **PGlite hanya satu koneksi**, sehingga konkurensi nyata (dua penutupan
  paralel, dua pemakaian bukti PIN paralel, trigger guard terhadap
  `service_role` sungguhan) hanya dapat dibuktikan di hosted.
- Skrip hosted yang diubah **belum dijalankan**.
- Belum ada uji perangkat nyata: printer thermal 58/80 mm, dialog PDF, dan
  perilaku Android nyata belum diverifikasi.
- Shift yang ditutup sebelum PK-02 tidak punya `close_report`; UI menyatakan
  itu secara jujur dan tidak mencoba merekonstruksi laporan.
- Status tetap `implemented` + `verified locally`.

## 13. Rencana Fase B (belum dijalankan)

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
   constraint baru, 5 fungsi baru, trigger baru, ACL, row count 33 tabel lama
   tidak berubah.
7. Smoke tulis hosted hanya setelah PO menulis "approve smoke tulis":
   `hosted_v2_register_test.mjs` (v2 `0A000` + v3 dengan PIN) dan
   `hosted_phase3_enforce_test.mjs`, lalu fixture dibersihkan ke baseline.
8. **Urutan pemasangan: database dulu, build aplikasi baru sesudahnya**, karena
   klien lama memanggil `close_cash_shift_v2` yang kini menjadi stub `0A000`.

## 14. Temuan di luar lingkup (tidak dikerjakan di PK-02)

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
