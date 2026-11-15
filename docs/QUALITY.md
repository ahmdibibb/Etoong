# Quality Gates Etoong

## Arti status

- `implemented`: kode tersedia.
- `verified locally`: test lokal dari source yang sama lulus.
- `deployed`: perubahan sudah diterapkan ke environment target.
- `device tested`: workflow dijalankan pada perangkat nyata.
- `UAT passed`: aktor bisnis menyelesaikan acceptance journey.
- `production ready`: seluruh gate relevan lulus dan risiko sisa diterima.

Status tidak boleh dinaikkan hanya berdasarkan laporan lama.

## Gate lokal wajib

```powershell
flutter analyze
flutter test
npm --prefix supabase/tests install --ignore-scripts
npm --prefix supabase/tests test
npm --prefix supabase/tests run build:fresh
npm --prefix supabase/tests run smoke:fresh
flutter build apk --debug
```

Jalankan targeted test ketika mengubah satu domain, kemudian full suite sebelum completion claim.

## Gate database

- Nama dan versi migration valid serta unik.
- Dependency order lulus.
- Fresh build berjalan pada database kosong.
- `deferred_migrations/` kosong; Enforce aktif di migration resmi dan diverifikasi snapshot.
- RLS dan grants diuji untuk role positif serta negatif.
- Dua tenant digunakan untuk isolation test.
- Idempotency diuji dengan replay identik dan changed payload.
- Ledger count diperiksa agar retry tidak membuat double posting.
- Hosted concurrency memakai dua koneksi nyata bila kontrak bergantung pada locking.

## Gate Flutter

- Analyzer tanpa issue baru.
- Unit, provider, repository, dan widget tests lulus.
- Logout, account switch, dan branch switch tidak membocorkan state.
- Phone dan tablet layout tidak overflow pada text scale 1.0, 1.3, dan 2.0, diuji dengan data panjang. Test tidak boleh menelan exception overflow.
- Loading, empty, error, retry, blocked, conflict, dan disabled state tersedia.
- Permission ditolak server, bukan hanya disembunyikan di UI.
- Widget test bukan pengganti uji klik pada perangkat.

## Acceptance journey utama

1. Owner membuat atau memilih cabang dan mengelola akses.
2. Kasir membuka shift pada register sah.
3. Sale mengubah stok dan kas tepat satu kali.
4. Saved Order offline disinkronkan tanpa duplikasi.
5. Dua register dalam satu cabang memiliki kas terisolasi.
6. Tenant A gagal membaca atau memutasi tenant B.
7. Void membalik stok serta finansial tanpa menghapus sejarah.
8. Branch switch mengganti data aktif tanpa memindahkan pending scope.
9. Laporan menampilkan dataset yang sama dengan ekspor.
10. Offline operation bertahan setelah app kill dan restart.

## Gate hosted dan device

- Project reference diverifikasi.
- Backup baru dan checksum tersedia.
- Dry-run migration diperiksa.
- Hosted JWT, PostgREST role, RLS, dan two-connection tests lulus.
- Real Android phone dan tablet smoke lulus.
- Product Owner UAT dilakukan sebelum phase dinyatakan complete.

## Evidence hosted terbaru

Verifikasi tulis pada `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) tanggal 2026-11-11:

- `hosted_v2_register_test.mjs` — 20/20 lulus: dua tenant, tiga register, dua shift paralel, checkout v2, replay idempoten, konflik payload, cash movement, convert Saved Order, close shift, RLS, dan concurrency dua koneksi.
- `hosted_phase45_attendance_test.mjs` — 27/27 lulus: kategori produk per organization, trigger sinkronisasi `category`/`category_id`, penolakan kategori lintas organization, assignment cabang, clock-in idempoten per hari Jakarta, dan RLS absensi.
- `hosted_phase3_enforce_test.mjs` — 9/9 lulus: `open_cash_shift`, `create_transaction_with_items`, `convert_held_order_to_sale` ditolak `0A000`; jalur v2 (checkout, replay idempoten, close shift) tetap berfungsi; insert `completed` tanpa register/shift ditolak trigger.
- Status Enforce hosted: `all_require_shift=true`, `enforce_trigger=true`, `compat_trigger=false`, `compat_fns=0`.
- Fixture dibersihkan; baseline hosted final 4 organization, 4 store, 4 profile, 4 auth user, 7 produk, 12 kategori, 0 karyawan, 0 attendance, 0 assignment, 2 transaksi, 4 register.
- `supabase/tests/hosted_qa_cleanup.mjs` melaporkan "Tidak ada fixture QA tertinggal."

## Evidence lokal terbaru

Verifikasi dari source terkini pada 2026-11-12 (setelah M2C financial ledger dan M3 laporan/Excel):

- `flutter analyze` (termasuk `test/`): tidak ada issue.
- `flutter test`: 434/434 pass.
- `test/layout/report_screen_layout_test.dart`: 18/18 pass — 5 viewport (360×800, 430×932, 600×960, 800×1280, 1280×800) × 3 text scale (1.0, 1.5, 2.0), data panjang, nominal ratusan juta, banner rekonsiliasi, empty state, label definisi angka.
- `test/layout/phase3_responsive_test.dart`: 36/36 pass.
- `test/models/financial_report_test.dart`: 12/12; `test/services/report_excel_service_test.dart`: 11/11 (decode `.xlsx`); `test/screens/reports/report_dimension_filter_test.dart`: 5/5.
- Full PGlite: 180/180 pass, 0 fail (termasuk ledger, backfill, idempotency, concurrency, tenant, permission, tanggal Jakarta, rekonsiliasi).
- Fresh setup: 37 file sumber, 33 tabel, 124 fungsi, 52 RPC; snapshot memverifikasi "Phase 3 Enforce aktif di snapshot final"; smoke register, shift, sale, Saved Order, stok, serta ledger pass.
- `flutter build apk --debug`: berhasil.

### PK-01 M2D (13 November 2026)

Verifikasi source setelah layar shift memakai angka server, sumber dana pengeluaran, dan koreksi pasca-tutup. Migration M2D kemudian diterapkan ke `Etoong Dev` pada 15 November 2026; detail hosted ada di `PK01_M2D_DB_PUSH_REVIEW.md`.

- `flutter analyze`: 0 isu.
- `flutter test`: 484/484 lulus (baseline sebelum PK-01: 434/434).
- `test/features/cash_shift/cash_shift_screen_test.dart`: 17/17 — kartu, sheet tutup, sheet detail, dan 4 viewport × 3 text scale (1.0, 1.5, 2.0).
- Test Rekap Kas mencakup kedua sumber dana, catatan sumber, blokir Kasir tanpa shift, invalidasi provider, riwayat hanya pengeluaran, serta HP/tablet portrait/landscape pada text scale 1.0/1.5/2.0.
- `test:pglite`: 202/202 lulus. `build:fresh`: 38 file sumber, 33 tabel, 132 fungsi. `smoke:fresh`: lulus (shift, penjualan, saved order, stok, ledger).
- `tool/verify.sh` melalui Git Bash: lulus; redaction guard OK.
- Belum: perangkat nyata, UAT, printer, dan konkurensi void/close/expense bersamaan.

### PK-03 hardening data H1 (15 November 2026)

Status: **deployed ke `Etoong Dev`** pada 15 November 2026 setelah Gate 0
sampai Gate 3 dan approval push terpisah.

- Bukti merah awal: test PK-03 **0/7 lulus, 7/7 gagal** pada celah S-01, S-02,
  S-03, S-04, S-11, audit policy/grant, dan migration yang belum ada.
- Test PK-03 final: **7/7 lulus**; migration replay dua kali tanpa error.
- `test:phase2`: **132/132 lulus**.
- `flutter analyze`: **0 isu**.
- `flutter test`: **500/500 lulus** (baseline PK-01 484/484).
- Riwayat Transaksi: **14/14 lulus**; HP/tablet portrait/landscape pada text
  scale 1.0/1.5/2.0, termasuk batas Kasir hari ini dan filter tanggal.
- Shift Kasir: **19/19 lulus**; riwayat Kasir pendek/kosong dan matriks layout
  HP/tablet portrait/landscape pada text scale 1.0/1.5/2.0.
- `test:pglite`: **210/210 lulus** (baseline PK-01 203/203).
- `build:fresh`: **39 sumber, 33 tabel, 132 fungsi**; assertion policy/grant
  PK-03 lulus.
- `smoke:fresh`: lulus untuk register, shift, penjualan, Saved Order, stok, dan
  ledger.
- `tool/verify.sh`: lulus; analyze, redaction guard, dan Flutter test hijau.
- `git diff --check`: lulus.
- Coverage graph seluruh path bukti diperiksa. Parser SQL melaporkan rentang
  parsial pada migration baru; seluruh 400 baris kemudian dibaca langsung dan
  diverifikasi lewat PGlite/fresh build.

- Backup pra-PK-03:
  `D:\Etoong-db-backups\20261115_152401`, 221/221 checksum valid, termasuk
  `catalog\relacl_before.csv`.
- Push menerapkan tepat satu migration
  `20261115000000_phase2_11_data_hardening.sql`.
- History hosted **24/24**, mismatch 0, latest `20261115000000`.
- Hosted read-only: tepat sembilan policy `PK03 ...`, policy lama 0; hak tabel
  dan kolom `anon` 0/0; `employees.pin_hash` tanpa SELECT/UPDATE bagi
  `authenticated`; `get_daily_summaries(integer)` `SECURITY DEFINER` dengan
  EXECUTE non-owner hanya bagi `authenticated` dan `service_role`.
- Row count seluruh 33 tabel sama dengan baseline.
- Tidak dijalankan: smoke tulis dan uji JWT/RLS hosted dengan sesi pengguna.

Belum: perangkat nyata dan UAT. Status bukan `device tested`, `UAT passed`,
atau `production ready`. Paket review:
`PK03_DATA_HARDENING_DB_PUSH_REVIEW.md`.

### PK-06a PIN per akun di server - Fase A (16 November 2026)

Status: **Fase A selesai dan terverifikasi lokal**. `db push` Fase B belum
dijalankan dan menunggu approval PO.

- Bukti merah: dengan migration baru disembunyikan, 23 test
  `phase2_pin_server.test.mjs` gagal semua (**pass 0, fail 23**). Setelah
  migration ada, **23/23 lulus**.
- Test baru mencakup: 5 PIN salah mengunci 15 menit, percobaan saat terkunci
  tidak menambah hitungan, kunci lewat memulai dari nol, PIN benar mereset
  hitungan, 10 percobaan salah paralel berhenti di 5, format PIN 6 digit di
  semua RPC, status/buat/ganti PIN akun, `verify_my_pin` tanpa purpose tidak
  menerbitkan bukti, purpose di luar daftar putih ditolak, bukti sekali pakai,
  bukti kedaluwarsa, tujuan dan pemilik bukti yang salah, pemulihan dengan klaim
  `amr`, batas peran reset, isolasi tenant, grant tabel/kolom, dan replay
  migration.
- Test lama yang diubah: `phase5_employees_attendance.test.mjs` (11/11) ke PIN 6
  digit dan signature 2-arg; `phase2_data_hardening.test.mjs` (PIN 6 digit,
  `set_employee_pin` tanpa bukti ditolak, `verify_employee_pin` hilang,
  clock-in/out 2-arg, shim `gen_salt(text, integer)`);
  `migration_integrity.test.mjs` dan `build_fresh_setup.mjs` memuat objek baru.
- `flutter analyze`: **0 isu**.
- `flutter test`: **511/511 lulus** (baseline PK-03 500/500), termasuk
  `test/features/pin/pin_flow_test.dart` (10 test) dengan loop layout HP/tablet,
  portrait/landscape, text scale 1.0/1.5/2.0 untuk PIN pad, layar Buat PIN, dan
  lembar ganti/lupa PIN, serta `test/config/app_access_test.dart` untuk
  redirect `needsPin`.
- `test:pglite`: **233/233 lulus** (baseline PK-03 210/210).
- `build:fresh`: **40 sumber, 35 tabel, 139 fungsi**; assertion PK-06a
  (`user_pins`/`pin_proofs` tertutup, kolom PIN karyawan tertutup,
  `verify_employee_pin` hilang) lulus.
- `smoke:fresh`: lulus untuk register, shift, penjualan, Saved Order, stok, dan
  ledger.
- `tool/verify.sh` melalui Git Bash: lulus; analyze, redaction guard, dan 511
  test Flutter hijau.
- `git diff --check`: lulus.
- Keterbatasan: PGlite memakai shim `crypt(text, text)` yang mengembalikan input
  dan `gen_salt` yang mengembalikan `'shim'`, sehingga test membuktikan logika
  hitungan/kunci/bukti, bukan kekuatan bcrypt atau konkurensi koneksi nyata.
  Sepuluh percobaan paralel di PGlite diserialisasi. `must_change` belum
  menggerbang router; karyawan lama belum dimigrasi; bukti PIN pada void, tutup
  kasir, dan tutup paksa belum dipasang.
- Paket review: `docs/PK06A_PIN_SERVER_DB_PUSH_REVIEW.md`.

### PK-06a Fase B Gate 0–3 (16 November 2026)

Status: **Gate 0–3 lulus, `db push` belum dijalankan**, smoke tulis hosted belum
dijalankan.

- Gate 0 (lokal ulang): SHA-256 migration
  `560cbb4d3214169d0f31c34ec98811c3f863b30f846cb699c3de8c35a2ef0fbd` cocok;
  `flutter analyze` **0 isu**; `flutter test` **511/511**; `test:pglite`
  **233/233**; `build:fresh` **40 sumber, 35 tabel, 139 fungsi**;
  `smoke:fresh` lulus; `tool/verify.sh` lulus; `git diff --check` lulus.
- Gate 1 (read-only): target `Etoong Dev`; hosted **24** migration latest
  `20261115000000`; lokal **25**; selisih hanya `20261116000000`.
  `user_pins`/`pin_proofs` belum ada; `verify_employee_pin`,
  `employee_clock_in(uuid)`, dan `employee_clock_out(uuid)` masih ada;
  ACL kolom `employees` masih sesuai kontrak PK-03.
- Gate 2: backup `D:\Etoong-db-backups\20261115_221352`, **221/221** checksum
  cocok, row count **33/33**, snapshot ACL `catalog\relacl_before.csv` 724 baris.
- Gate 3: `db push --dry-run --remote` melaporkan tepat satu migration,
  `seeds: []`, `roles: []`.
- Skrip hosted disiapkan dan **belum dijalankan**:
  `hosted_phase45_attendance_test.mjs` (diperbarui ke signature 2-arg dan alur
  bukti `reset_pin`) serta `hosted_pk06a_concurrency_test.mjs` (baru, interlock
  `APPROVE_SMOKE_TULIS=1`). Keduanya lulus `node --check`.
- Urutan pemasangan: **database dulu, build aplikasi baru sesudahnya**. Replay
  migration menandai `pin_must_change = TRUE` pada karyawan yang sudah punya
  hash.

### Perbaikan overflow Rekap Kas dan Absensi

Test layout sebelumnya memakai `_drainOverflowExceptions` yang membuang exception overflow, sehingga diagnostic muncul tetapi test tetap hijau. Itu dihapus dan diganti `_expectNoOverflow` yang menggagalkan test.

Overflow hanya muncul dengan data realistis (nominal puluhan juta, nama karyawan panjang) dan text scale besar, jadi data uji memakai nilai panjang. Perbaikan dilakukan di kode produksi, bukan di test:

- `rekap_kas_screen.dart`: date nav pill, header hero card, label serta nominal Kas Masuk/Keluar, `_buildRowItem`, dan nominal pada tile pengeluaran dibungkus `Flexible`/`FittedBox`.
- `riwayat_screen.dart`: dua `Row` baris ringkasan diganti `Wrap`.
- `attendance_screen.dart`: header "Daftar Karyawan", banner KPI, dan tinggi sel grid yang kini tumbuh mengikuti `textScaler`.
- `employee_grid_item.dart`: tombol aksi, label tombol, dan baris status memakai `Flexible`.

Keterbatasan: ini widget test. Klik nyata pada perangkat Android belum dijalankan, sehingga belum ada status `device tested` maupun `UAT passed` untuk kedua modul.

## Evidence historis

Laporan sebelum konsolidasi mencatat Phase 3 database suite 138/138, targeted multi-register 21/21, responsive 43/43, dan fresh snapshot/smoke lulus. Flutter 319/319 serta analyzer bersih merupakan run sebelumnya dan telah digantikan oleh evidence lokal terbaru di atas.

## Technical debt aktif

- Laporan dan dashboard memakai RPC server-authoritative (`get_financial_report`, `get_financial_day_summary`); tidak ada agregasi angka uang di client.
- Rekap Kas membaca financial ledger melalui `get_financial_day_summary` (M2C).
- Migration M2C/M3 sudah terverifikasi lokal, sudah diterapkan ke hosted, dan smoke jalur tulis hosted sudah dijalankan; sisa data uji permanen karena ledger append-only.
- Kategori produk sudah universal, tetapi belum ada layar pengelolaan kategori (buat/nonaktifkan) di aplikasi.
- Android real-device smoke dan Product Owner UAT Phase 3, Absensi, serta Rekap Kas belum dilakukan.
- Test layout membuktikan tidak ada overflow pada widget tree, bukan pada perangkat nyata dengan font sistem berbeda.
- Gate Enforce untuk `Etoong Dev` memakai penyesuaian (tanpa observation window telemetry legacy) karena belum ada pengguna aktif; gate production harus tetap memakai syarat asli.

## Aturan completion

- Tampilkan command dan hasil aktual.
- Jangan menyatakan pass bila command tidak dijalankan pada perubahan terakhir.
- Catat blocker serta risiko sisa.
- Jangan mengubah hosted database, mengaktifkan Enforce, atau menghapus data operasional tanpa approval khusus.
- Jangan menyatakan UI lulus hanya karena widget test hijau bila masih ada diagnostic overflow.
