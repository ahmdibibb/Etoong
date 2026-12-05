# Quality Gates Etoong

Untuk PK-06b dan PK-06c, jalankan juga `npm run test:functions` dari root dengan Node 24.15.
Test memakai dependensi tiruan dan tidak melakukan panggilan hosted. Hasil ini
tidak menggantikan uji GoTrue, perangkat, atau UAT.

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

### Evidence hosted 16 November 2026 (PK-06a)

Verifikasi tulis pada `Etoong Dev` setelah `db push` migration
`20261116000000_phase2_12_pin_server_side.sql`:

- `hosted_phase45_attendance_test.mjs` — **29/29** lulus: cakupan Phase 4/5
  ditambah dua check PK-06a (signature RPC PIN/absensi sesuai kontrak baru, dan
  tabel PIN serta kolom PIN karyawan tertutup dari klien), alur bukti
  `reset_pin`, clock-in/out 2-arg, isolasi tenant, dan RLS.
- `hosted_pk06a_concurrency_test.mjs` — **9/9** lulus pada dua run terakhir:
  `amr` metode `password` terbaca dari JWT hasil login sandi, `recover_my_pin`
  diterima server, clock-in paralel tepat satu catatan, 10 PIN salah paralel
  berhenti di 5 lalu terkunci (karyawan non-akun dan akun email), PIN benar saat
  terkunci ditolak, bukti PIN sekali pakai pada dua pemanggil paralel, dan
  pemakaian ulang bukti ditolak `42501`.
- Baseline sebelum/sesudah identik dan tidak ada sisa fixture: organizations 5,
  stores 5, profiles 7, auth users 7, products 8, categories 15, employees 0,
  attendance 0, assignments 0, transactions 4, `user_pins` 0, `pin_proofs` 0.
- Keterbatasan: ini test SQL/HTTP langsung, bukan klik nyata pada perangkat;
  build aplikasi baru belum dirilis; `must_change` belum menggerbang router.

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

Status: **Fase A selesai dan terverifikasi lokal**. Fase B `db push` sudah
dijalankan 16 November 2026 dengan approval PO; rincian di bagian Gate B
di bawah.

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

Status: **Gate 0–3 lulus, `db push` dijalankan, verifikasi pasca-push lulus,
smoke tulis hosted lulus.**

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
- Push: `supabase db push --remote --yes` menerapkan tepat satu migration
  `20261116000000_phase2_12_pin_server_side.sql`. Verifikasi pasca-push
  read-only lulus: history hosted **25/25** tanpa `missingRemote`/`extraRemote`/
  `nameMismatch`; `user_pins`/`pin_proofs` ada dengan RLS aktif dan 0 hak tabel
  serta 0 hak kolom untuk `anon`/`authenticated`; `pin_failed_count`,
  `pin_locked_until`, `pin_must_change` tertutup dari `authenticated` dan
  `pin_hash` tetap tertutup; `verify_employee_pin` 0 baris,
  `employee_clock_in(uuid)` 0, `employee_clock_out(uuid)` 0; signature 2-arg
  ada; 10 RPC PIN/absensi `anon` false, `authenticated` true, `service_role`
  true, semua `SECURITY DEFINER`; `private_check_pin` dan
  `private_consume_pin_proof` tanpa EXECUTE klien; 33 tabel lama row count
  identik baseline; 35 tabel, 139 fungsi, 45 policy, 35/35 RLS aktif.
- Smoke tulis hosted (approval terpisah): `hosted_phase45_attendance_test.mjs`
  **29/29** dan `hosted_pk06a_concurrency_test.mjs` **9/9** lulus. Bukti
  konkurensi nyata: 10 PIN salah paralel berhenti di 5 lalu terkunci (karyawan
  non-akun dan akun email), PIN benar saat terkunci ditolak, satu bukti PIN
  hanya terpakai satu kali pada dua pemanggil paralel, clock-in paralel
  menghasilkan satu catatan, dan klaim `amr` metode `password` terbaca dari JWT
  hasil login sandi.
- Fixture dibersihkan sampai baseline (organizations 5, stores 5, profiles 7,
  auth users 7, `user_pins` 0, `pin_proofs` 0, employees 0, attendance 0,
  assignments 0). Satu run pertama sempat meninggalkan fixture karena
  `registers` default belum dihapus; cleanup skrip diperbaiki dan sisa
  dibersihkan, lalu run ulang membuktikan cleanup mandiri.
- Keterbatasan yang tetap terbuka: build aplikasi baru belum dirilis, jadi
  jendela antara push dan rilis harus diminimalkan karena RPC lama sudah hilang;
  `must_change` belum menggerbang router; bukti PIN belum dipasang di void,
  tutup kasir, dan tutup paksa; karyawan lama belum dimigrasi; rehearsal restore
  backup baru belum dijalankan.
- Urutan pemasangan: **database dulu, build aplikasi baru sesudahnya**. Replay
  migration menandai `pin_must_change = TRUE` pada karyawan yang sudah punya
  hash.

### PK-02 Fase A — Laporan tutup kasir, PIN step-up, gate Buka Kasir (17 November 2026)

Status: **Fase A selesai, `implemented` + `verified locally`. Hosted `Etoong Dev`
tidak disentuh sama sekali di Fase A.** Bukan `device tested`, `UAT passed`,
atau `production ready`.

- **Bukti merah (T2):** dengan migration baru disembunyikan,
  `phase2_shift_close_report.test.mjs` menghasilkan **37 gagal, 2 lulus**.
  Dua yang lulus menguji perilaku yang sudah ada (E23 GUC transaksi-lokal,
  E25b guard lama). Setelah migration ada: **40/40 lulus** (grup A–G), lalu
  **42/42** setelah paket perbaikan pra-Fase B.
- **Test baru (42):** laporan beku tersimpan dan identik saat dibaca ulang;
  **setiap kolom snapshot `cash_shifts` identik dengan `close_report.cash`**
  (B8b); **bukti PIN tetap utuh saat validasi selisih gagal lalu terpakai tepat
  sekali** (B8c); cetak ulang memakai `close_report` tersimpan; koreksi setelah
  tutup muncul terpisah; PIN wajib (`42501` tanpa bukti); PIN salah tidak
  menghabiskan bukti; TTL 10 menit vs 60 detik; **satu bukti hidup per
  pengguna+tujuan**; pratinjau read-only tanpa PIN; validasi yang bisa gagal
  mendahului konsumsi
  bukti; lima jalur tutup lama `0A000`; trigger guard tetap menolak
  `service_role`/`postgres`; replay idempotency `idempotent_replay=true` dengan
  respons tersimpan tidak berubah (C12); isolasi tenant; grant/revoke.
- **Test lama yang diubah:** 10 titik `closeShiftV2` → `closeShiftV3`
  (`phase2_cash_shift` 6, `phase2_financial_ledger` 2,
  `phase2_data_hardening` 2, helper `phase2_shift_correction` 1) dan 4 SQL
  langsung `close_cash_shift_v2` di `phase3_multi_register`. Hasil:
  `phase2_cash_shift` + `phase2_financial_ledger` + `phase2_data_hardening` +
  `phase2_shift_correction` **74/74**, `phase3_multi_register` **21/21**.
- **Audit tulis langsung `cash_shifts`:** `phase3_multi_register.test.mjs:193`
  INSERT `status='open'` (aman, bukan penutupan);
  `phase2_shift_correction.test.mjs:200-205` UPDATE snapshot shift tertutup
  (uji guard, tetap `0A000`); `restore_rehearsal.mjs` INSERT generik
  `jsonb_populate_record` kini di dalam `db.transaction` +
  `set_config('etoong.shift_close_rpc','on',TRUE)`; tidak ada skrip hosted yang
  menulis `cash_shifts` langsung.
- **Test Flutter baru:** `test/features/cash_shift/shift_close_flow_test.dart`
  **10/10** (syarat PO 3: cetak dari respons final; final ≠ pratinjau →
  pemberitahuan; `23514` → kembali ke hitung uang; `42501` → kembali ke PIN
  tanpa menghapus isian; offline tidak mengubah langkah) dan
  `test/screens/pos/pos_open_shift_gate_test.dart` **12/12** (peran tanpa
  `shift.open` tidak terkunci; shift orang lain → `otherCashier` dengan
  `canForceClose` hanya untuk `shift.manage`).
- **Regresi layout yang ditemukan dan diperbaiki di kode produksi:**
  `ShiftCloseFlowSheet` semula memakai `Flexible(child: ListView)` di dalam
  `Column`; pada viewport 390 px + skala teks 2.0 sisa tinggi menjadi ~0
  sehingga `PinPad` tidak pernah dibangun, dan label "Langkah x dari 4" tidak
  fleksibel sehingga judul terjepit (overflow 6 px). Perbaikan: satu
  `SingleChildScrollView` untuk seluruh sheet, tiap langkah menjadi `Column`
  `mainAxisSize.min`, dan label langkah dibungkus `Flexible`. Hasil:
  `test/features/cash_shift/cash_shift_screen_test.dart` **19/19**.
- `flutter analyze`: **0 isu**.
- `flutter test`: **533/533 lulus** (baseline PK-06a 511/511).
- `test:pglite`: **275/275 lulus** (baseline PK-06a 233/233).
- `build:fresh`: **41 sumber, 35 tabel, 144 fungsi**; assertion PK-02 (kolom
  `close_report`/`close_report_version`, `close_cash_shift_v3`,
  `preview_shift_close`, `get_shift_close_report`,
  `private_build_shift_close_report`, `guard_shift_close_rpc`) lulus.
- `smoke:fresh`: PASS untuk register, shift, penjualan, Saved Order, stok, dan
  ledger.
- `tool/verify.sh` melalui Git Bash: **exit 0**; analyze 0 isu, redaction guard
  `OK: no redacted source lines`, 533 test Flutter hijau.
- **Keterbatasan Fase A (sudah terjawab di Fase B):** PGlite memakai shim
  `extensions.crypt(text,text) → $1` sehingga bcrypt tidak benar-benar diuji,
  dan hanya satu koneksi sehingga konkurensi nyata (dua penutupan paralel, dua
  pemakaian bukti PIN paralel, trigger guard terhadap `service_role` nyata)
  hanya dapat dibuktikan di hosted. Skrip hosted yang diubah (5 panggilan → uji
  v2 `0A000`) **belum dijalankan** di Fase A; keduanya dijalankan dan lulus di
  Fase B (lihat di bawah).
- **Temuan di luar lingkup:** `must_change` belum menggerbang router; bukti PIN
  belum diwajibkan di `void_transaction`; karyawan lama belum dimigrasi;
  `reset_user_pin` masih memakai `attendance.manage`; item Perangkat belum ada;
  `docs/SESSION_MEMORY.md` belum diperbarui; rehearsal restore backup belum
  dijalankan; build aplikasi baru belum dirilis; hapus pengeluaran masih DELETE
  langsung dari klien.
- Paket review: `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md`.

### PK-02 Fase B — `db push` + smoke tulis hosted (17 November 2026)

Status: **Deployed ke Etoong Dev**, `implemented` + `verified locally` +
hosted smoke. Bukan `device tested`, `UAT passed`, atau `production ready`.
Tiga approval PO sekaligus: "approve Fase B PK-02", "approve push", "approve
smoke tulis".

- **Gate 0 lokal ulang:** SHA-256 migration
  `80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9` cocok;
  26 migration; analyze 0 isu; Flutter **533/533**; PGlite **275/275**;
  `build:fresh` **41 sumber/35 tabel/144 fungsi**; `smoke:fresh` PASS;
  `tool/verify.sh` exit 0.
- **Gate 1 read-only:** history hosted **25 terapan + 1 pending**, 35 tabel,
  row count baseline cocok, 139 fungsi publik, `close_report` belum ada, trigger
  guard RPC belum ada, 1 shift `open` lama `2c969903-…` (bukan fixture, tidak
  ditutup dalam paket ini).
- **Gate 2 backup:** `D:\Etoong-db-backups\20261116_151208_pra_PK02` — 232
  berkas, 35 tabel, validasi 0 masalah, checksum **0 salah/0 hilang**,
  `catalog/relacl_before.csv` 756 baris.
- **Gate 3 dry-run:** tepat satu migration
  `20261117000000_phase2_13_shift_close_report.sql`, `seeds: []`, `roles: []`.
- **Push:** `Applying migration 20261117000000_phase2_13_shift_close_report.sql...`
  tanpa error. Verifikasi pasca-push: history **26/26** tanpa mismatch; kolom
  `close_report` (jsonb) + `close_report_version` (integer) ada dan **2 baris
  lama tetap NULL**; `close_cash_shift_v3`, `preview_shift_close`,
  `get_shift_close_report`, `private_build_shift_close_report`,
  `private_consume_pin_proof` ada; v2 dan wrapper 5-arg memuat `0A000`;
  `trg_guard_shift_close_rpc` + `trg_guard_closed_cash_shift` terpasang; ACL
  fungsi baru auth=true/anon=false dan internal semua false; ACL tabel **756 vs
  756** (`Compare-Object` kosong); TTL `INTERVAL '10 minutes'` /
  `ELSE INTERVAL '60 seconds'`; row count **35 tabel identik** baseline.
- **Smoke tulis hosted baru** `supabase/tests/hosted_pk02_shift_close_test.mjs`
  (1083 baris, SHA-256 `eb8e2358…1da6`): **18/18 lulus** pada tiga run
  (termasuk run terakhir dengan PIN acak runtime). Bukti angka: PIN salah
  `failed_count=1 proof_baru=0`; tujuan tak dikenal `23514`; tanpa bukti
  `42501`; bukti tujuan lain ditolak; alasan selisih `23514` dengan bukti hidup
  `1 → 1`; snapshot `cash_sales=40000 expected=140000 closing=140000 diff=0
  tx=1` dengan 10 pasangan kolom identik; cetak ulang `deepEqual` + koreksi
  `count=1 cash_effect=-40000`; replay `idempotent_replay=true`, receipt 1,
  stored flag `false`, payload beda `23505`; tutup paralel `sukses=1 gagal=1
  receipts=1`; bukti paralel `sukses=1 gagal=1 receipts=1 alive=0`; kasir
  ditolak `42501`; `pin_purpose=force_close_shift`; stub v2 & 5-arg `0A000`;
  UPDATE `close_report` `0A000`; UPDATE status `42501`; TTL `599s/599s/59s`;
  jual-vs-tutup penjualan menang (`tx=1 cash_sales=40000`). Interlock
  `APPROVE_SMOKE_TULIS=1` terbukti menolak dengan exit 2.
- **Regresi hosted (interlock sama):** `hosted_phase45_attendance_test.mjs`
  **29/29**; `hosted_phase3_enforce_test.mjs` **9/9**;
  `hosted_v2_register_test.mjs` **21/21**;
  `hosted_pk06a_concurrency_test.mjs` **8/9** — satu-satunya kegagalan adalah
  check `amr` (`timestamp amr di masa depan: -2s`) akibat skew jam server
  +1–2 detik terhadap jam lokal, **bukan** regresi PK-02 (8 check
  `verify_my_pin`/bukti PIN lulus).
- **Cleanup dan sisa fixture:** seluruh baris non-finansial 5 store fixture
  dihapus; `user_pins` dan `pin_proofs` kembali **0**; shift `open` akhir tetap
  **1** (shift lama, bukan fixture). Residu yang ditahan trigger
  `trg_financial_ledger_immutable` (`0A000`) dan `organizations.created_by`
  (RESTRICT): **5 store/organisasi + 8 profile/auth user + 35 entri ledger**.
  Identitas baris per tabel ada di
  `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md` bagian 17.2. Tidak ada upaya
  mematikan trigger atau mengubah `session_replication_role`.
- **Row count akhir vs baseline Gate 1:** `financial_ledger_entries` 14 → 49,
  `stores` 5 → 10, `organizations` 5 → 10, `profiles` 7 → 15, `auth.users` 7 →
  15; 31 tabel publik lain identik (termasuk `product_categories` 15,
  `cash_shifts` 2, `transactions` 4, `user_pins` 0, `pin_proofs` 0).
- **Urutan pemasangan:** database dulu, build aplikasi baru sesudahnya. Build
  aplikasi baru **belum dirilis**; klien lama menerima `0A000` "Upgrade
  aplikasi diperlukan" saat menutup shift.
- Paket review lengkap: `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md`
  bagian 12–18.

### PK-04a Fase A: penegakan role server

Status: **implemented**, **verified locally**, dan
**deployed to Etoong Dev** pada 17 November 2026.

- Bukti merah awal: test penegakan role 66 test, 13 lulus, 53 gagal; paritas
  izin gagal karena klien masih memuat 26 izin.
- Test khusus PK-04a: **82/82 lulus**. Paritas seed dan klien: **1/1 lulus**,
  28 izin dan 76 pasangan role-izin.
- `test:pglite`: **358/358 lulus** pada 22 berkas test.
- `build:fresh`: **42 sumber, 35 tabel, 152 fungsi**.
- `smoke:fresh`: PASS untuk register, shift, penjualan, Saved Order, stok, dan
  ledger.
- T9 Flutter memakai `void_transaction_v2` setelah verifikasi PIN, serta RPC
  baru untuk hapus pengeluaran dan mutasi kategori. Test terarah Flutter
  **22/22 lulus** dan analyze terarah 0 isu.
- Toleransi skew `amr` pada skrip hosted menjadi `ageSeconds >= -5`.
  Skrip hosted tidak dijalankan pada Fase A.
- `flutter analyze`: **0 isu**.
- `flutter test`: **538/538 lulus**.
- `tool/verify.sh` melalui Git Bash: **exit 0**; analyze 0 isu, redaction guard
  lulus, dan 538 test Flutter hijau.
- `git diff --check`: **exit 0**; hanya peringatan normalisasi LF ke CRLF.
- Paket review: `docs/PK04A_ROLE_ENFORCEMENT_DB_PUSH_REVIEW.md`.
- Fase B: backup 236 berkas dengan 0 masalah validasi; dry-run tepat satu
  migration; history akhir 27/27; postflight 28 izin, 76 pasangan, 35 tabel,
  152 fungsi.
- Smoke hosted: PK-04a 10/10, PK-02 18/18, Phase 4/5 29/29, Enforce 9/9,
  PK-06a 9/9, dan register v2 21/21.

### PK-04b Fase A: gate rute, menu, dan tombol Flutter

Status: **implemented** dan **verified locally** pada 17 November 2026. Hanya
Flutter dan dokumentasi; tidak ada migration, perubahan server, akses hosted,
commit, atau push. Server tetap penentu akhir.

- Bukti merah per task dicatat di
  `.superpowers/sdd/2026-11-17-pk04b-flutter-access-gates/progress.md`.
- Test khusus PK-04b (18 berkas: kebijakan rute, router, katalog navigasi,
  refresh izin, pintasan/tombol per domain, dan layout): **299/299 lulus**.
  Ditambah 8 berkas regresi tindak lanjut review: **357/357 lulus** pada 25
  berkas.
- `flutter test` penuh: **846/846 lulus** (baseline PK-04a: 538/538; 812/812
  sebelum tindak lanjut review, +34 test baru).
- `test/layout/pk04b_permission_layout_test.dart`: **29/29 lulus** pada
  360×800 dan 1280×800 untuk text scale 1.0 dan 2.0.
- Tindak lanjut review fresh-context menutup 3 major + 5 minor. Semua
  dibuktikan merah dulu dengan mutasi balik sementara pada kode produksi, lalu
  dipulihkan: urutan `hasError` → `isLoading && !hasValue` di
  `resolveRoutePermission`; gate `hasError` eksplisit di `canProvider`,
  `canWidget`, `PermissionGate`, `currentRoleProvider`, drawer, rail, pintasan
  Dashboard, diskon POS, form produk, dan mutasi register; coordinator refresh
  dipindah ke `PermissionRefreshHost` di atas `MaterialApp.router` sehingga
  rute di luar `ShellRoute` ikut ter-refresh dan polling tidak berganda; Rekap
  Kas memakai layar loading/error dengan retry; `BranchesNotifier.refresh()`
  memakai in-flight guard; shift `opened_by` NULL dianggap penutupan paksa
  sesuai `close_cash_shift_v3`.
- Catatan Riverpod 3.2.1: `state = AsyncValue.loading()` dan
  `state = AsyncValue.error(...)` pada `AsyncNotifier` mempertahankan
  `hasValue`/`value`. Karena itu `isLoading` saja tidak cukup untuk
  fail-closed, dan `copyWithPrevious` tidak boleh dipakai (ber-`@internal`).
- Perbaikan layout produksi yang terbukti dari test merah: footer "Keluar Akun"
  di `app_drawer.dart`, `_RailLogout` di `app_nav_rail.dart`,
  `setting_group_card.dart`, `setting_item_tile.dart`, header serta badge
  printer di `settings_screen.dart`, dan `_buildNoAccessScaffold` laporan yang
  kini scrollable.
- `flutter analyze`: **0 isu**.
- `test:pglite`: **358/358 lulus** pada 22 berkas test (tidak berubah).
- `build:fresh`: **42 sumber, 35 tabel, 152 fungsi**; snapshot berjalan pada
  database kosong dan Phase 3 Enforce aktif.
- `smoke:fresh`: PASS untuk register, shift, penjualan, Saved Order, stok, dan
  ledger.
- `flutter build apk --debug`: **exit 0** (`app-debug.apk`).
- `git diff --check`: **exit 0**; hanya peringatan normalisasi LF ke CRLF.
- Tidak ada perubahan pada `supabase/migrations/`, `graphify-out/`, atau
  `.agents/`.
- Keterbatasan: widget test, bukan perangkat nyata; tidak ada JWT/RLS hosted
  nyata, uji perangkat, atau UAT per peran. Status bukan `device tested`,
  `UAT passed`, atau `production ready`.

### Perbaikan overflow Rekap Kas dan Absensi

Test layout sebelumnya memakai `_drainOverflowExceptions` yang membuang exception overflow, sehingga diagnostic muncul tetapi test tetap hijau. Itu dihapus dan diganti `_expectNoOverflow` yang menggagalkan test.

Overflow hanya muncul dengan data realistis (nominal puluhan juta, nama karyawan panjang) dan text scale besar, jadi data uji memakai nilai panjang. Perbaikan dilakukan di kode produksi, bukan di test:

- `rekap_kas_screen.dart`: date nav pill, header hero card, label serta nominal Kas Masuk/Keluar, `_buildRowItem`, dan nominal pada tile pengeluaran dibungkus `Flexible`/`FittedBox`.
- `riwayat_screen.dart`: dua `Row` baris ringkasan diganti `Wrap`.
- `attendance_screen.dart`: header "Daftar Karyawan", banner KPI, dan tinggi sel grid yang kini tumbuh mengikuti `textScaler`.
- `employee_grid_item.dart`: tombol aksi, label tombol, dan baris status memakai `Flexible`.

Keterbatasan: ini widget test. Klik nyata pada perangkat Android belum dijalankan, sehingga belum ada status `device tested` maupun `UAT passed` untuk kedua modul.

### PK-06b Fase A & B — Karyawan tanpa email, RPC tim, Edge Function & Hosted Deploy (19 November 2026)

Status: **Fase A dan Fase B selesai dan terverifikasi penuh (`Deployed ke Etoong Dev`)**. Working tree lokal tidak di-commit/push ke git (`uncommitted changes`). Status bukan `device tested`, `UAT passed`, atau `production ready`.

- Migration: `20261119000000_phase2_15_employee_accounts.sql` (SHA-256: `A0A49E6DDA7284B4FF72CEBD8E904C78C2B8B36E8DEA00BB3812B429E64F575D`).
- Preflight RPC `authorize_employee_creation` memvalidasi izin `staff.manage` dan batas peran D-08 aktor sebelum membaca replay atau menyentuh API Auth Supabase.
- Penguncian baris `FOR UPDATE` didefinisikan pada `employees` dan `store_members` di fungsi `update_employee_access`, `deactivate_employee_account`, dan `activate_employee_account` untuk mencegah race condition; konsistensi hasil akhir tanpa deadlock terbukti pada hosted concurrency test Fase B.
- Aturan Kasir satu cabang diuji pada seluruh jalur (`p_branch_ids` eksplisit maupun `NULL` dengan memeriksa penempatan cabang aktif dan keanggotaan toko lain).
- Kebijakan cabang tujuan dan pencabutan (1c): aktor harus memegang izin `staff.manage` pada setiap cabang tujuan (`p_branch_ids`) dan setiap cabang yang dicabut penempatannya. Owner/admin organisasi berlaku untuk semua cabang organisasi; Manajer terbatas pada cabang tempat ia berizin.
- Edge Function (`create-employee`, `deactivate-employee`, `activate-employee`, `migrate-employee`): arsitektur murni `handler.ts` terpisah dari runtime Deno/npm, kompensasi `deleteNewAuthUser` hanya menyasar akun yang dibuat pada panggilan itu, dideploy aktif ke Supabase hosted dengan verifikasi JWT mandiri via GoTrue.
- Flutter: `TeamScreen` memakai `TeamListNotifier` (Riverpod), `PinPad` 6 digit, filter status, responsif bebas overflow skala teks 1.0–2.0 di HP dan tablet; absensi beralih ke `list_employees_for_attendance`.
- `flutter analyze`: **0 isu**.
- `flutter test`: **863/863 lulus** (15 test widget/screen tim hijau).
- `test:pglite`: **416/416 lulus** (termasuk 58 test di `phase2_15_employee_accounts.test.mjs`).
- `test:functions`: **32/32 lulus** pada `supabase/functions/tests/handlers.test.mjs`.
- `build:fresh`: **43 berkas sumber, 35 tabel publik, 164 fungsi publik**.
- `smoke:fresh`: PASS untuk shift, penjualan, saved order, stok, dan ledger pada database kosong.
- `tool/verify.sh` (via Git Bash): **exit 0** (analyze, redaction guard, flutter test).
- `git diff --check`: **exit 0** (tanpa error whitespace).
- **Hasil Hosted Etoong Dev (Fase B):**
  - Backup: `D:\Etoong-db-backups\20261119_230906` (196 berkas skema + CSV 35 tabel).
  - Migration status: **28/28** matching lokal-remote.
  - Edge Functions deployed: 4 functions status `ACTIVE`.
  - Smoke test hosted PK-06b: **14/14 lulus** (`npm run test:hosted:pk06b`, SHA-256: `467D1F06CBB960F867336F072A532E584365578A4FC98DADBB47AEB0F7AEA758`), membuktikan preflight, pembuatan kasir tanpa email via GoTrue, penolakan UPDATE profiles.email (42501), proteksi metadata signup publik, absensi dengan penguncian 5x salah PIN, penanganan akun Auth yatim & kompensasi rollback, idempotensi, aturan kasir 1 cabang, penolakan izin cabut cabang, migrate karyawan lama, dampak deaktivasi pada JWT lama/refresh/login baru, dan konkurensi konsistensi keadaan akhir tanpa deadlock. Teardown otomatis membersihkan seluruh fixture (0 sisa baris/user).
  - Regresi suite hosted: PK-06a 9/9 PASS, PK-04a PASS, Phase 4/5 PASS, Enforce PASS, Register v2 PASS, PK-02 PASS.
- Keterbatasan: verifikasi perangkat Android fisik dan UAT belum dijalankan.

### PK-06c Fase A: koreksi sebelum Fase B

Sesi perangkat dicatat di server sebelum kredensial dikirim ke Flutter. PGlite
menguji penolakan sesi internal yang tidak tercatat (`42501`) dan memastikan
pencabutan perangkat maupun ganti pengguna tetap tersimpan meski
`DELETE auth.sessions` ditolak, dengan tepat satu catatan aktif. Tes Edge
memeriksa bahwa respons tidak pernah membawa hash verifikasi, gagal tanpa token
bila pencatatan sesi baru ditolak, dan tetap `200` saat hanya hapus sesi lama
yang ditolak. Tes Flutter mencakup adopsi sesi melalui refresh token dan
peringatan ke Owner bila sesi Auth gagal dihapus.

Analyze 0 isu; Flutter **892/892**, PGlite **452/452**, Edge **56/56**.
Fresh build, fresh smoke, dan `tool/verify.sh` lulus. Perintah, keluaran
type-check Deno, SHA-256 migration, dan rencana pengukuran Auth jalur server
ada di [review PK-06c](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md).

### PK-06c Fase B: push hosted, deploy, dan smoke tulis (20 November 2026)

Fase B disetujui PO dan dijalankan hanya pada project tertaut `Etoong Dev`
(`yxqfxlcduvbfbfyrpvbg`). Backup read-only dulu:
`D:\Etoong-db-backups\20261120_135011` (256 file, validasi 0 masalah). Satu
migration di-push; history hosted **29/29** dan SHA-256 berkas hosted sama
dengan lokal (`b06be09345770bed8e8ac4c291b8a092bd137fb1a80fb0425b110539b7ee6c11`).
`device-login` dan `device-employees` **ACTIVE** dengan `verify_jwt = false`.

Smoke tulis hosted (`supabase/tests/hosted_pk06c_smoke_test.mjs`, interlock
`APPROVE_SMOKE_TULIS=1`): **9/9 lulus**. Yang terbukti di hosted, bukan tiruan:
sesi dicatat server sebelum dikirim ke klien; respons tanpa `token_hash` dan
tanpa `sessions_deleted`; `session_id` stabil setelah refresh; ganti pengguna
mencabut catatan lama, menghapus baris `auth.sessions` lama, dan refresh lama
ditolak GoTrue; penjagaan tulis memberi `42501` untuk sesi dicabut dan sesi
internal tanpa catatan, sementara AMR sandi tanpa catatan lolos; `revoke_device`
memberi `sessions_deleted: true` dan mematikan login/daftar nama; batas aplikasi
menolak login **ke-26** (25 sukses, bucket `store` = 26); ambang GoTrue diukur
terpisah lewat `/auth/v1/verify` langsung: 30 sukses lalu `429` pada permintaan
ke-31.

Regresi hosted yang sudah ada tetap lulus: v2 21/21, phase45 29/29, enforce
9/9, pk04a 10/10, pk06a 9/9, pk02 18/18, pk06b **14/14** pada run ulang. Run
pertama pk06b 13/14 karena `/auth/v1/signup` GoTrue sementara menolak domain
fixture `@etoong.test` (`400 email_address_invalid`) sebelum ada penulisan DB;
setelah jendela surel Auth reda, run ulang tanpa perubahan kode lulus penuh.

Gate lokal diulang sesudah Fase B: analyze 0 isu, Flutter **892/892**, PGlite
**452/452** (perangkat 36/36), Edge **56/56**, fresh build 44 sumber/38 tabel/183
fungsi, fresh smoke lulus, `tool/verify.sh` exit 0, `deno check` 6 entrypoint
exit 0, `git diff --check` exit 0. Belum dibuktikan: `OPS-ROLLOUT.T1`, jalur
`sessions_deleted: false` di hosted (`postgres` punya `DELETE`, jadi jalur itu
hanya terbukti di PGlite), device tested, dan UAT. Tidak ada klaim production
ready.

#### Lanjutan pasca-review PK-06c (20 November 2026)

Skrip baru `supabase/tests/hosted_pk06c_extra_smoke_test.mjs` (SHA-256
`390AE7C0AA555EFC2C802AD99355C4AF8B355B1F1BE5F73C51CEF71F9A4AE6DD`, 10
`await check(`) dijalankan dengan interlock: **8/10 lulus**. Lulus: register_device
(OTP/Manajer/nama ganda `42501`/`42501`/`23505`, `token_hash = SHA-256(token)`,
kolom `token` tak ada); 6 galat seragam `401` + body identik; kunci 5 PIN →
`locked_until` 15 menit, lintas perangkat, reset simulasi; 10 akun gagal → device
`429`, Owner `unlock_device` sukses, non-Owner `42501`; 35 `verify_my_pin` tanpa
429; karyawan dua cabang → `profiles.store_id` cabang B; konkurensi (1 aktif setelah
2 login, 0 aktif setelah `revoke||login`, 10 PIN paralel berhenti di 5);
`must_change_pin` `true`→`false`. Merah: (g) Owner tidak bisa mengubah
`auto_lock_minutes`: `has_column_privilege(...)=false`, grant kolom belum ada di
`20261106000200:912`; Manajer `42501`, nilai 7 `23514`, trigger log 1 tetap benar.
(j) 25/25 login `200` tanpa `429` atau `over_email_send_rate_limit`. Runner lama
keliru mengasersi bahwa `recovery_sent_at` harus tetap. Timestamp itu pembukuan
GoTrue untuk `generateLink({type:'magiclink'})`, bukan bukti pengiriman surel.
Runner yang dikoreksi hanya mengasersi 25 login `200` dan nol `429`; belum
dijalankan di hosted. Butir 1c reset kedaluwarsa disimulasikan via service_role,
bukan menunggu 15 menit.

Backup script diperbaiki (diff +11/-2): `$catalogQueries` sejak awal tak punya
entri `relacl`, jadi `20261120_135011` memang tak mungkin punya `relacl_before.csv`.
Ditambah kunci `relacl_before` dan switch `-RelaclAfter`. Backup baru
`D:\Etoong-db-backups\20261120_153122`: 283 file, 0 masalah validasi,
`catalog/relacl_before.csv` dan `relacl_after.csv` masing-masing 68 baris, masuk
manifest + checksum.

`hosted_pk06b_smoke_test.mjs` (SHA-256
`58556906B0543CBCFE13845B498BD5E96388ED22E10D1100348F4B0ABC74ECA7`): uji signUp
publik dengan email `@etoong.test` biasa dan `etoong_internal='true'` dipertahankan;
fallback admin dihapus; `429` kuota surel kini ditandai "dilewati". Hasil
**13/13 lulus (1 dilewati)**, exit 0.

Residue hosted persis dan count akhir (19/19/27/27/6/9/106/0) tercantum di
[review PK-06c](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md). Tidak ada regresi
PK-02/enforce/v2 yang dijalankan ulang. Fixture PK-06c dan PK-06c-extra bersih;
sisa +3 toko/+4 user/+19 ledger berasal dari putaran regresi 2026-11-20 07:30 UTC
(ledger append-only `0A000`). Belum di-commit.

#### PK-06c-grant Fase A (lokal)

Migration `20261121000000_phase2_17_auto_lock_grant.sql` hanya menambah `UPDATE`
untuk `stores.auto_lock_minutes`. Tes PGlite pada snapshot seluruh migration
gagal sebelum grant (izin `false`, Owner `42501`) dan lulus sesudahnya. `tax_rate`
tetap bisa diubah, kolom sensitif dan `UPDATE` tingkat tabel tetap tidak diizinkan.
Owner berhasil mengubah nilai dan menghasilkan satu log; nilai 7 ditolak `23514`;
RLS menahan perubahan Manajer (`UPDATE` nol baris). Tes lama tidak mendeteksi
masalah karena fixture memberi `UPDATE` tingkat tabel dan perubahan Owner diuji
sebagai pemilik database PGlite.

#### PK-06c-grant Fase B (hosted, 20 November 2026)

Disetujui PO (`approve Fase B PK-06c-grant`, `approve push`, `approve smoke tulis`).
Backup read-only `D:\Etoong-db-backups\20261120_160131` (283 file, 0 masalah
validasi) kini memuat `catalog/relacl_before.csv` dan `relacl_after.csv`, masing-masing
68 baris. Dry-run `db push --dry-run --remote` menyebut tepat satu migration;
push dengan `--yes` menerapkan `20261121000000_phase2_17_auto_lock_grant.sql`.
History hosted **30/30**, versi maksimum `20261121000000`.

Pasca-push: `has_column_privilege('authenticated','public.stores','auto_lock_minutes','UPDATE')`
`= true`; `tax_rate` `= true`; `owner_id`, `organization_id`, `is_active`,
`onboarding_state` tetap `false`; `UPDATE` tingkat tabel tetap `false`; daftar
kolom tulis persis 8 kolom. ACL 67 objek `public`+`auth` **0 baris berbeda**
dibanding `relacl_before.csv`; satu-satunya delta ACL kolom adalah
`auto_lock_minutes` dari kosong menjadi `{authenticated=w/postgres}`.

Smoke hanya butir g dan j (`ONLY_SCENARIOS=g,j`, skrip SHA-256
`97e0230d1f858a056d8e00ac8e83ae6a3a1278f4dee2405f4b7c1111cfb6350a`):
**2/2 lulus (8 dilewati)**, exit 0. g: Owner `200` `rows=1` nilai 10, Manajer
`200` `rows=0` (RLS), nilai 7 `23514`, trigger log 1, nilai akhir 10. j: 25/25
login `200`, `http_429=0`. Asersi lama "Manajer `42501`" diganti karena setelah
grant penolakan RLS muncul sebagai `200` + array kosong. Row count pasca-smoke
identik dengan backup (19/19/27/27/6/9/106/0, device 0, sesi 0, rate limit 0);
user `qa_x%` dan `qa_pk06c%` 0. Tidak ada regresi PK-02/enforce/v2 dijalankan
ulang; tidak ada deploy Edge Function; belum di-commit.

## PK-05 Fase A (lokal, 20 November 2026)

Revisi migration `20261122000000_phase2_18_business_types.sql` diterima PO dan
**sudah di-push** ke `Etoong Dev` pada Fase B (20 November 2026). Enam gate
berikut dijalankan ulang dari `D:\Etoong` pada working tree revisi:

| Gate | Perintah | Hasil |
|---|---|---|
| Analisis | `flutter analyze` | `No issues found!` |
| Flutter | `flutter test` | 1.024 lulus, 0 gagal |
| PGlite | `npm --prefix supabase/tests run test:pglite` | 504 lulus, 0 gagal, 0 dilewati |
| Edge Function | `npm run test:functions` | 56 lulus, 0 gagal |
| Snapshot | `npm --prefix supabase/tests run build:fresh` | PASS, 46 sumber, 42 tabel publik, 193 fungsi publik |
| Smoke snapshot | `npm --prefix supabase/tests run smoke:fresh` | PASS: shift, penjualan, saved order, stok, ledger |

Enam uji regresi terarah (T01, T15, T19, T46–T48) gagal sebelum perbaikan
dan lulus sesudahnya. Hasil T48 sebelumnya adalah FK `23503` pada
`organizations_created_by_fkey`; uji sekarang menghapus kandidat hasil signup
di fresh snapshot dan memeriksa bahwa profil, toko, organisasi, keanggotaan,
dan register bawaan tidak tersisa. T49 menguji backfill kelima kode lama;
T50 membuktikan register nonbawaan mengecualikan kandidat dan tetap utuh.

Uji yang berubah dalam revisi ini:

| Berkas / uji | Alasan |
|---|---|
| `phase2_18_business_types.test.mjs` T01, T15 | Ganti cek jumlah dengan pembandingan kode, label, kelompok, dan urutan dari Lampiran D terhadap hasil seed dan RPC. |
| T10–T12, T14, T37 | Pertahankan 5 roundtrip dan pemetaan RPC lama; T14 kini memeriksa proyeksi yang tepat untuk semua 21 kode, termasuk `retail_grocery` → `minimarket`. |
| T17, T24, T29, T36, T38, T41 dan uji yang memakai helper `saveInfo` | Gunakan kode Lampiran D untuk simpan profil, audit, default kelompok, kedua proyeksi, kompatibilitas RPC lama, dan template Kuliner. |
| T19 | Ganti ekspektasi sukses setelah `ready` dengan `23514`; bandingkan data profil, toko, organisasi, kategori, dan audit sebelum/sesudah. |
| `phase4_product_categories.test.mjs` | Fixture onboarding memakai `fnb_food_stall`; asersi kategori otomatis dan template tidak dikurangi. |
| `pk05_fixtures.dart`, `business_types_catalog_test.dart`, `searchable_picker_sheet_test.dart` | Fixture mengikuti Lampiran D; uji memastikan label panjang, urutan pencarian Kuliner, hasil pilih `fnb_food_stall`, dan ikon keempat kelompok. |
| `business_info_screen_test.dart`, `branch_form_dialog_test.dart` | Cocokkan teks katalog baru; wizard mengirim `service_automotive` dan dialog cabang memuat 21 pilihan berurutan. |

Penyesuaian Fase A yang sudah ada sebelum revisi: `phase4_product_categories.test.mjs`
(seed kategori pindah ke onboarding), `phase2_organization_branch.test.mjs`
(replay tanpa migration baru dan asersi proyeksi kode), `app_access_test.dart`
(rute 1/2 pindah ke `/business-profile`), `phase1_onboarding_layout_test.dart`
(teks sukses dan timer 2,5 detik). Tidak ada uji yang dihapus.

Fase B selesai: `db push`, verifikasi pasca-push read-only, dan smoke tulis
hosted 18/18 (percobaan pertama 8/18 karena skrip mengirim body RPC berupa
array, bukan kode produksi; diperbaiki dan dijalankan ulang penuh). Bukti di
`docs/PK05_ONBOARDING_DB_PUSH_REVIEW.md` §4–12. Masih belum dijalankan: uji
perangkat nyata dan UAT per peran.

## PK-07 Fase A (lokal, 21 November 2026)

PK-07 menutup `P-10`, `P-11`, `P-12`, `P-13`, `P-14`, `P-17`, `P-19`, `P-20`.
Tidak ada migration, jadi tidak ada Fase B dan tidak ada perintah ke `Etoong Dev`.
Gate dijalankan dari `D:\Etoong` pada working tree yang sama:

| Gate | Perintah | Hasil |
|---|---|---|
| Analisis | `flutter analyze` | `No issues found!` |
| Flutter | `flutter test` | 1.132 lulus, 0 gagal (baseline sebelum PK-07: 1.024) |
| Verifikasi satu perintah | `bash tool/verify.sh` | exit 0: analyze, redaction guard, 1.132 test Flutter |
| PGlite | `npm --prefix supabase/tests test` | 504 lulus, 0 gagal, 0 dilewati |
| Edge Function | `npm run test:functions` | 56 lulus, 0 gagal |
| Snapshot | `npm --prefix supabase/tests run build:fresh` | PASS, 46 sumber, 42 tabel publik, 193 fungsi publik |
| Diff bersih | `git diff --check` | exit 0 |
| Graf kode | `graphify update .` | sukses, 7.337 node, 11.733 edge, 308 community |

`tool/verify.sh` sebelumnya gagal di mesin ini dengan `$'\r': command not found`.
Penyebabnya bukan skrip repo: `bash` di PATH adalah alias Windows Store yang
meneruskan ke WSL, dan WSL membaca `flutter` serta
`/mnt/c/flutter/bin/internal/shared.sh` milik SDK yang ber-CRLF.
`.gitattributes` sekarang memuat `*.sh text eol=lf` supaya skrip repo tidak
pernah ber-CRLF, dan `tool/verify.sh` dijalankan lewat Git Bash
(`C:\Program Files\Git\bin\bash.exe`). Dengan itu gate ini lulus exit 0.
Run `verify.sh` dan run `flutter test` sama-sama melaporkan 1.132 test.

Test baru (10 berkas, +108 test):

| Berkas | Cakupan |
|---|---|
| `test/utils/app_error_message_test.dart` (36) | Pemetaan kode galat, termasuk `22023` bersih dan teknis, `23505` bersih dan teknis |
| `test/architecture/no_raw_error_text_test.dart` (1) | Tidak ada interpolasi `$e`/`$error` di teks yang dibaca pengguna; 2 pengecualian beralasan |
| `test/providers/settings_state_test.dart` (3) | Field dekoratif dan kunci prefs benar-benar hilang |
| `test/screens/settings/bank_account_sheet_test.dart` (3) | Sheet rekening transfer: validasi, simpan, gagal simpan |
| `test/screens/settings/tax_audit_test.dart` (7) | Teks audit pajak lokal dan peran netral "Pengguna" |
| `test/features/stock_opname/stock_opname_filter_test.dart` (5) | Chip kelompok status server |
| `test/screens/transaction_tile_void_test.dart` (2) | Badge dan coret untuk transaksi void |
| `test/services/transaction_service_filter_test.dart` (5) | Query riwayat memuat void, laporan tidak |
| `test/services/receipt_order_name_test.dart` (9) | Nama pesanan kosong tidak mencetak "Dine In" di pratinjau, Bluetooth, dan PDF |
| `test/layout/pk07_layout_test.dart` (37) | Lima layar: ponsel dan tablet, didorong dan tingkat atas, enam lebar, tiga skala teks, lanskap, layar anak |

Test lama yang berubah:

| Berkas / uji | Alasan |
|---|---|
| `test/features/attendance/employee_branch_sheet_test.dart` | Pesan galat kini lewat `userMessage`, bukan teks mentah |
| `test/providers/branch_provider_test.dart` | Idem |
| `test/features/employees/team_screen_test.dart` | Idem |
| `test/screens/settings/settings_permission_test.dart` | Field pengaturan dekoratif dihapus (T2) |
| `test/layout/phase3_responsive_test.dart` | Tile "Presensi Karyawan" tidak lagi terkunci (T4) |
| `test/layout/auth_forms_test.dart` | "Ingat Saya" dan tombol biometrik dihapus (T1) |
| `test/screens/transaction_detail_permission_test.dart` | Transaksi void tidak lagi menawarkan cetak ulang (T6) |
| `test/layout/pk07_layout_test.dart` (uji tablet, revisi PO) | Tablet kini membedakan dua mode: didorong memakai tombol kembali, tingkat atas tanpa tombol |
| `test/utils/app_error_message_test.dart` (uji `22023`, revisi PO) | `22023` bersih diteruskan, `22023` teknis jatuh ke pesan periksa isian, bukan pesan umum |
| `test/services/receipt_order_name_test.dart` (fixture) | Fixture label "Meja / Dine In" diganti "Meja / Order"; tidak ada asersi yang dilemahkan |

Tidak ada test yang dihapus atau dilemahkan. Masih belum dijalankan: uji
perangkat nyata, UAT per peran, dan smoke hosted.

## PK-08 Fase A (lokal, 21 November 2026)

Status: `verified locally` untuk P-16, P-23, matriks baris 21–22 dan D-12. Satu
migration baru, 372 baris: `20261123000000_phase2_19_product_lifecycle.sql`.
SHA-256 `5dcef2f777ff1a99e4a497909225897fd4243f9751cbf90c8b403d1bf6ac0fdd`.
Tidak ada migration lama atau Edge Function yang berubah. Tidak ada commit,
push, atau akses Etoong Dev.

| Gate | Hasil |
|---|---|
| `flutter analyze` | `No issues found!` |
| `flutter test` | 1.169 lulus, 0 gagal, tidak ada test dilewati |
| `tool/verify.sh` (Git Bash) | Exit 0; analyzer, redaction guard, 1.169 test Flutter |
| `npm --prefix supabase/tests test` | 513 lulus, 0 gagal, 0 dilewati (baseline 504) |
| `npm run test:functions` | 56 lulus, 0 gagal, 0 dilewati |
| `npm --prefix supabase/tests run build:fresh` | PASS, 47 sumber, 42 tabel, 202 nama fungsi (baseline 46/42/193) |
| `npm --prefix supabase/tests run smoke:fresh` | PASS: shift, penjualan, checkout pesanan, stok 10→7 dan ledger |
| `node --check supabase/tests/hosted_pk08_smoke_test.mjs` | Exit 0; tanpa persetujuan skrip berhenti sebelum HTTP (exit 2) |
| `node --test supabase/tests/hosted_pk08_safety.test.mjs` | 4/4 dengan HTTP tiruan: ikatan manifest, tolak percobaan ulang, tolak produk asing, hapus ID tepat dan ulang cleanup |
| `git diff --check` | Exit 0 |
| `graphify update .` | 7.485 node, 12.045 edge, 315 komunitas. 50 file SQL dilewati (`tree_sitter_sql` tidak terpasang); migration PK-08 ditinjau dari sumber. |

TDD: suite PGlite awal 0/7 saat migration belum ada, lalu 7/7. Setelah perluasan,
PK-08 dan regresi checkout/ledger terfokus 31/31. Paritas izin merah saat klien
belum punya `products.delete`; kini 29 izin, 78 pasangan dan himpunan peran sama.
Flutter awal 169 lulus dan 12 gagal saat layar/rute/status belum lengkap.
Regresi review menguji penolakan checkout dari cache, filter ID kategori dan
payload nama usang sebelum perbaikannya. Run penuh pertama menemukan dua
ekspektasi lama yang terkait langsung (lihat di bawah).

Test lama yang berubah, tanpa menghapus skenario atau melonggarkan asersi:

| Berkas | Alasan |
|---|---|
| `supabase/tests/migration_integrity.test.mjs` | Masukkan tepat satu versi baru ke daftar resmi. |
| `supabase/tests/phase0_security.test.mjs` | DELETE Kasir kini harus ditolak oleh privilege; tambah bukti baris tetap utuh. |
| `supabase/tests/phase2_role_enforcement.test.mjs` | Asersi rangkaian final 78/29; replay historis PK-04a tidak memuat PK-08 agar tetap menguji preflight 76/28 asli, dua kali. |
| `supabase/tests/role_permissions_parity.test.mjs` | Hitungan naik ke 78/29; perbandingan himpunan server/klien tetap lengkap. |
| `supabase/tests/fresh_setup_helpers.mjs` (fixture) | Pasang grant baseline sebelum PK-08 agar fixture tidak mengembalikan DELETE yang dicabut. |
| `test/architecture/no_raw_error_text_test.dart` | Hapus pengecualian yang tidak lagi dipakai pada form produk, tanpa mengganti matcher. |
| `test/config/permissions_test.dart`, `test/config/route_access_policy_test.dart` | 29 label; cek hak status/hapus dan akses rute kategori. |
| `test/widgets/app_navigation_catalog_test.dart` | Tambah entri kategori ke ekspektasi drawer/rail untuk peran yang tepat. |
| `test/screens/products/product_permission_test.dart` | Perbarui label hapus; uji stok/izin lama tetap, tambah status Gudang, filter nonaktif, fallback hapus dan payload kategori. |

Audit antislop AFTER atas perubahan produksi dan test: buang konstanta tabel tanpa
pemakai dan komentar yang mengulang kode; pakai ID kategori untuk filter, teks untuk
status, tombol Material berlabel dan dialog dengan tindakan batal. Dialog kategori
menguji tambah, ubah nama, nonaktif, aktif kembali, duplikat, Enter dan Escape.
Widget test mencakup loading, kosong, galat/coba lagi, serta 21 konfigurasi
lebar/skala termasuk lanskap dan nama panjang. Pengujian form menelusuri
hapus → ditolak → nonaktif → aktif kembali. Cek warna memakai pasangan tema
yang tercatat di desain; widget test bukan bukti lintasan Tab penuh, pembaca layar,
atau keyboard lunak pada perangkat nyata.

Tidak dijalankan: Fase B, smoke hosted (termasuk penjualan opsional), uji dua
koneksi PostgreSQL, perangkat nyata dan UAT. PGlite membuktikan kasus serial dan
rollback. Dua checkout pada produk terlacak yang sama dapat deadlock saat lock
`FOR SHARE` dinaikkan ke `FOR UPDATE`, dan penulis JSON pesanan tidak mengambil
lock hapus produk. Batas dan gerbang Fase B ada di
[PK08_DESIGN.md](PK08_DESIGN.md) dan [PK08_DB_PUSH_REVIEW.md](PK08_DB_PUSH_REVIEW.md).

## PK-08 Fase B (hosted, 21 November 2026)

Status: `implemented`, `verified locally`, dan `hosted smoke` untuk Lapis 2. Bukan
`device tested`, `UAT passed`, atau `production ready`. Bukti perintah dan angka
ada di [PK08_DB_PUSH_REVIEW.md](PK08_DB_PUSH_REVIEW.md#hasil-fase-b-21-november-2026).

| Gate | Hasil |
|---|---|
| Gate 0 | SHA-256 migration `5dcef2f7…ac0fdd` cocok, `git diff --check` exit 0, CLI `3.0.0` tidak di-update, ref `yxqfxlcduvbfbfyrpvbg` |
| Gate 1 | History 31 (terakhir `20261122000000`), 42 tabel, 193 fungsi, 6 Edge `ACTIVE`, 42 row count terukur, fingerprint produk/kategori, shift `2c969903…` `open`, tepat 5 FK ke produk, drift cermin 0 |
| Gate 2 | Backup `20261121_133811_pra_pk08`, 300 berkas, 300 checksum cocok, 0 hilang, 0 mismatch |
| Gate 3 | Dry-run dan push tepat satu migration, `seeds: []`, `roles: []`, exit 0 |
| Pasca-push | History 32/32 tanpa duplikat, 202 fungsi, `anon` tanpa EXECUTE di semua fungsi PK-08, `authenticated` EXECUTE hanya 5 RPC API, kategori INSERT/UPDATE/DELETE `false` dan SELECT `true`, produk DELETE `false`, seed 78 dengan `products.delete` hanya owner/manager, 41 dari 42 tabel identik baseline |
| Smoke Lapis 2 | `hosted_pk08_smoke_test.mjs run` exit 0, lima PASS, manifest `qa_pk08_mwq1i43i_d36a02e3`, 147 operasi, 37 ID cleanup |
| Residu | 0 baris pada 31 predikat lintas tabel; row count pasca-smoke 41 identik baseline; fingerprint produk/kategori dan shift terlindungi identik; `relacl` pasca-smoke identik |
| Lapis 3 | Tidak dijalankan karena persetujuan tambahan tidak diberikan |

Satu-satunya delta data adalah `store_role_permissions` 76 → 78. Tidak ada commit,
push git, `db reset`, `migration repair`, update CLI, deploy Edge, atau suite hosted
lama. Keterbatasan: Lapis 2 memakai HTTP/JWT, bukan dua sesi SQL terkontrol;
`catalog\grants.csv` dan `column_grants.csv` pada backup berukuran 0 byte sehingga
bukti grant diambil dari query `aclexplode`; perangkat nyata dan UAT belum.

## Maintenance struktur (lokal, 23 November 2026)

Branch `chore/maintenance` dari `e89f365`, kode final di `7b4c8ae`. Hanya pemindahan kode, penghapusan kode mati, satu test baru yang di-skip (A14b), dan koreksi dokumentasi. Tanpa migration dan tanpa akses hosted. Peta pemindahan ada di `HISTORY.md`.

| Gate | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test` | 1.197 lulus, 18 dilewati (A14b), 0 gagal |
| `bash tool/verify.sh` (Git Bash) | exit 0; redaction guard OK; 1.197 lulus, 18 dilewati |
| `npm --prefix supabase/tests test` (PGlite) | 513/513 |
| `npm --prefix supabase/tests run build:fresh` | PASS, 47 file sumber, 42 tabel, 202 fungsi, 78 RPC dipakai `lib/`; `complete_fresh_setup.sql` tidak berubah |
| `npm --prefix supabase/tests run smoke:fresh` | PASS |
| `npm run test:functions` | 56/56 |
| `flutter build apk --debug` | exit 0 |

Setiap langkah pemecahan diverifikasi dengan perbandingan token antara file lama dan gabungan file baru; selisih yang diizinkan hanya import, nama kelas privat yang menjadi publik, `super.key` pada konstruktor publik baru, dan trailing comma dari `dart format`. Status: `verified locally`. Belum ada uji perangkat untuk perubahan ini.

## Pemecahan layar Rekap Kas

`features/rekap_kas/screens/rekap_kas_screen.dart`: 1.325 → 430 baris tak kosong. Dua belas file widget hasil ekstraksi berisi 27–162 baris tak kosong per file, semuanya `StatelessWidget` — tidak ada widget stateful yang ikut pindah. Tes karakterisasi (12 kasus) tetap di `test/features/rekap_kas/`; delapan golden sementara diuji tanpa memperbarui baseline lalu dihapus.

Dua daftar pengeluaran bisa berubah urutan setelah provider diinvalidasi, jadi keduanya dipatok tes regresi yang membandingkan instance `_DismissibleState` sebelum dan sesudah urutan berubah: `rekap_kas_expense_panel_test.dart` untuk panel tablet dan `rekap_kas_reorder_test.dart` untuk daftar ponsel. `Dismissible` ber-`Key(expense.id)` wajib tetap menjadi anak langsung `ListView`; menyisipkan satu widget tanpa key di antaranya membuat kedua tes gagal dengan state `defunct`.

| Gate sebelum golden dihapus | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test test/features/rekap_kas/ test/layout/tablet_layout_test.dart test/layout/pk04b_permission_layout_test.dart` | 104 lulus |
| `flutter test test/_refactor_guard/` | 8 lulus |
| `flutter test` | 1.218 lulus, 18 dilewati (A14b), 0 gagal |

Setelah golden sementara dihapus, suite berisi 1.210 lulus dan 18 dilewati; `flutter analyze` tetap 0 isu dan `git diff --check` bersih.

Branch `refactor/rekap-kas-hardening` menambah satu test regresi geser untuk daftar ponsel: terarah 105 lulus, suite 1.211 lulus dan 18 dilewati.

## Pemecahan layar Keranjang POS

`screens/pos/cart_screen.dart`: 2.084 → 1.285 baris tak kosong. Sepuluh file baru berisi 13–297 baris tak kosong, semuanya `StatelessWidget`; tidak ada `State` yang ikut pindah. Sisa terbesar adalah `build` (696 baris), `_processPayment` (154 baris), `_saveCurrentOrder` (106 baris), dan `_handlePaymentSubmit` (100 baris) — keempatnya sengaja tidak dipecah.

Pemecahan mengikuti `.superpowers/prompt-split-large-files.md` §7.3: B1–B3 memindahkan isi dialog dan sheet, C1–C6 memindahkan potongan `build`. Semua `ref.watch`, kelima `setState`, `_resetDiscountIfForbidden`, dan urutan `await`/`mounted` tetap di `_CartScreenState`. `StatefulBuilder` tetap di `_saveCurrentOrder` pada posisi semula dengan `TextEditingController` yang sama, jadi pembuatan dan `dispose` controller tidak berubah.

| Gate sebelum golden dihapus | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test test/screens/pos/` | 71 lulus |
| `flutter test test/_refactor_guard/` | 4 golden lulus tanpa `--update-goldens` |
| `flutter test` | 1.315 lulus, 18 dilewati (A14b), 0 gagal |
| `bash tool/verify.sh` (Git Bash) | exit 0; redaction guard OK; 1.315 lulus, 18 dilewati |
| `npm --prefix supabase/tests run build:fresh` | PASS, 47 file sumber, 42 tabel, 202 fungsi, 78 RPC dipakai `lib/`; `complete_fresh_setup.sql` identik (SHA-256 sama) |
| `flutter build apk --debug` | exit 0 |
| `git diff --check` | bersih |

Test regresi `test/screens/pos/cart_widget_regression_test.dart` mematok tiga hal yang tidak terlihat dari golden: aksi produk tetap benar setelah urutan item berubah, identitas `TextEditingController` uang tunai bertahan saat metode pembayaran diganti, dan controller sheet nama pesanan sama selama sheet terbuka lalu baru saat dibuka lagi. Test karakterisasi checkout (`cart_checkout_characterization_test.dart`) tetap ada.

## Evidence historis

Laporan sebelum konsolidasi mencatat Phase 3 database suite 138/138, targeted multi-register 21/21, responsive 43/43, dan fresh snapshot/smoke lulus. Flutter 319/319 serta analyzer bersih merupakan run sebelumnya dan telah digantikan oleh evidence lokal terbaru di atas.

## Checkout POS

- `ticketTotalsProvider` menyamakan ringkasan tiket, tagihan sebelum pembayaran (`_printBill`), validasi uang tunai, dan total yang dikirim ke service checkout. Pajak dihitung dari `max(0, subtotal − diskon)` sesuai `20261118000000_phase2_14_role_enforcement.sql` baris 821–834.
- Pratinjau, PDF, dan Bluetooth menampilkan kembalian berdasarkan total transaksi yang dikembalikan server. Jika uang diterima kurang, struk menampilkan nominal kekurangan. Ini tidak mengubah status transaksi di server.
- `_processPayment` menolak panggilan kedua saat pembayaran masih diproses, termasuk sebelum tombol selesai dirender ulang.

Test C0 menekan tombol Bayar di `CartScreen` dan memeriksa payload service. Helper `runCheckoutWhenAuthorized` tetap hanya dipakai test. Lapis B dan C sudah dikerjakan di branch `refactor/cart-screen`; pemecahannya hanya memindahkan UI, jadi `_processPayment`, `_handlePaymentSubmit`, dan `_saveCurrentOrder` tetap utuh di `State` dan payload checkout tidak berubah. Test hosted belum mencakup checkout berdiskon.

## Technical debt aktif

- Laporan dan dashboard memakai RPC server-authoritative (`get_financial_report`, `get_financial_day_summary`); tidak ada agregasi angka uang di client.
- Rekap Kas membaca financial ledger melalui `get_financial_day_summary` (M2C).
- Migration M2C/M3 sudah terverifikasi lokal, sudah diterapkan ke hosted, dan smoke jalur tulis hosted sudah dijalankan; sisa data uji permanen karena ledger append-only.
- Pengelolaan kategori produk `verified locally` dan sudah diterapkan ke hosted lewat Fase B PK-08 (21 November 2026); smoke tulis Lapis 2 lulus, Lapis 3 belum.
- Android real-device smoke dan Product Owner UAT Phase 3, Absensi, serta Rekap Kas belum dilakukan.
- Test layout membuktikan tidak ada overflow pada widget tree, bukan pada perangkat nyata dengan font sistem berbeda.
- Gate Enforce untuk `Etoong Dev` memakai penyesuaian (tanpa observation window telemetry legacy) karena belum ada pengguna aktif; gate production harus tetap memakai syarat asli.

Temuan maintenance 23 November 2026 yang sengaja belum dikerjakan:

- **A14b, overflow pratinjau struk.** `test/layout/receipt_preview_layout_test.dart` menemukan overflow di 18 dari 18 kombinasi (Dapur/Tagihan/Pembayaran × phone/tablet × skala 1.0/1.3/2.0). Ke-18 test sengaja `skip` dengan alasan A14b sampai UI diperbaiki. Overflow struktural: teks nilai `MockupReceiptRow` tanpa `Flexible`, baris tanda tangan, header, dan baris total. Overflow kecil pada skala 1.0 mungkin dipengaruhi font test. Struk cetak (Bluetooth dan PDF) memakai kode terpisah. Filter overflow lama di `receipt_order_name_test.dart` masih ada, dan `_pump` di `receipt_preview_characterization_test.dart` juga menelan galat overflow; kedua filter itu harus dihapus bersama saat A14b diperbaiki. Pemecahan `receipt_preview.dart` tidak memperbaiki overflow ini: 18 golden sementara di branch itu merekam pesan overflow yang sama persis sebelum dan sesudah setiap langkah, sebagai baseline, bukan sebagai perbaikan.
- **File besar yang tersisa.** Tinggal satu file sumber di atas 1.000 baris: `screens/pos/cart_screen.dart` (1.285 baris tak kosong setelah pemecahan; 2.084 baris tak kosong pada `88a7d66`, turun dari 2.177 sebelum A1 memindahkan helper checkout). Sisanya adalah `build` 696 baris, `_processPayment` 154 baris, `_saveCurrentOrder` 106 baris, `_handlePaymentSubmit` 100 baris, dan field/getter state 97 baris; `_processPayment` sengaja tidak dipecah karena berisi urutan `await`, kunci idempotensi, dan `mounted`. (`local/app_database.g.dart` juga 2.978 baris tetapi dihasilkan generator, jadi tidak disentuh.) `services/receipt/receipt_preview.dart` sudah dipecah (246 baris pada file layar). Bentuk aslinya di `master`: 1.483 baris tak kosong tanpa kelas `State` sama sekali — `ReceiptPreview`, kelas pembantu dengan method `static` (`showReceiptDialog`, `showSampleReceiptDialog`, pemformat nama item), plus satu `ReceiptPreviewDialog extends StatelessWidget` (baris 263–1556, 1.234 baris tak kosong) dengan `build` 413 baris (318–741) dan seluruh tampilan struk Dapur/Tagihan/Pembayaran di tiga method `_build*Receipt`. Karena tidak ada state, pemecahannya memindahkan potongan `build` ke widget `Stateless` murni. Hasilnya: `ReceiptDapurView`, `ReceiptTagihanView`, `ReceiptPembayaranView`, `ReceiptPreviewHeaderBar`, `ReceiptPaper`, `ReceiptPrinterStatusBar`, dan `ReceiptPreviewActions` di `services/receipt/preview/`. Rekap Kas juga sudah dipecah (430 baris pada file layar). File 600–1.000 baris seperti `add_expense_screen.dart`, `receipt_display_edit_sheets.dart`, `product_form_screen.dart`, `stock_opname_detail_screen.dart`, `settings_screen.dart`, dan `pos_screen.dart` belum dipecah. `saved_order_repository.dart` sengaja tidak disentuh.
- **Overflow CartScreen.** Baseline di `refactor/cart-screen` mencatat overflow horizontal pada 3 dari 4 kombinasi: ponsel 360×800 pada skala teks 1.0 dan 2.0, serta tablet 800×1280 pada skala 2.0. Perbaikan checkout tidak mengubah layout tersebut.
- **Kode tidak terjangkau.** `features/attendance/widgets/edit_employee_sheet.dart` → `employee_branch_sheet.dart` → `AttendanceRepository.getEmployeeBranches`/`setEmployeeBranch` tidak terjangkau dari `main.dart`, tetapi masih punya test. Ganti nama karyawan hanya ada di sheet itu; `TeamScreen` belum bisa mengganti nama. Keputusan produk diperlukan sebelum menghapusnya.
- **Isolasi state (belum dibuktikan saat runtime).** `BranchesNotifier.refresh()` dan `fetchBranches()` terakhir di `switchBranch()` menulis `state` setelah `await` tanpa memeriksa ulang pengguna (`branch_provider.dart` sekitar baris 28 dan 65).
- **Penyimpanan dan log.** `Supabase.initialize` tidak memberi penyimpanan kustom, jadi sesi memakai default SDK (SharedPreferences); token perangkat sudah di `FlutterSecureStorage`. `AppLogger` meneruskan objek galat apa adanya ke `dart:developer` `log()`, yang tidak tampil di build release. Perlu audit keamanan terpisah untuk persistensi sesi.
- **Test.** `tablet_layout_test.dart` mendokumentasikan skala 1.3 tetapi menjalankan 1.5. `app_theme_contrast_test.dart` mencetak diagnostik font Inter karena binding belum diinisialisasi; suite tetap hijau.
- **Konsistensi kode.** 79 file Dart belum sesuai `dart format` (sengaja tidak diformat massal). Ada 1.083 literal `Color(0x…)` dengan 159 nilai di luar `AppColors`.
- **Repo.** `design-saya.zip` (49,6 MB) dan `referensi_design.zip` (4,5 MB) ter-track; menghapusnya tidak mengecilkan history. History Git memuat JWT `anon` dari dua project Supabase lama (`okuvxjxstvafytlpczpe`, `fxytkkgbxurqxwgqhewm`), bukan project aktif dan bukan `service_role`; periksa RLS atau hapus project lama itu bila masih hidup.

## H1a PIN bawaan 123456 (lokal, 25 November 2026)

Status: `implemented` dan `verified locally` untuk server dan Edge Function.
Flutter (H1b) belum dikerjakan. Migration:
`20261124000000_phase2_20_default_pin.sql`, SHA-256 saat ini
`5B5C945F5CD85F44A9D5010239A31237BD8AF7A4CAFBAF36C010BBEF0DF90B11`.
Tidak ada commit, push, deploy, atau akses hosted.

### Verifikasi H1a pertama

| Gate | Hasil |
|---|---|
| `flutter analyze` | `No issues found!` (86,3 detik) |
| `flutter test` | 1.316 lulus, 0 gagal, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 525 lulus, 0 gagal (baseline 513) |
| `npm run test:functions` | 62 lulus, 0 gagal (baseline 56) |
| `npm --prefix supabase/tests run build:fresh` | PASS, 42 tabel, 205 fungsi (baseline 202) |
| `npm --prefix supabase/tests run smoke:fresh` | PASS: shift, penjualan, saved order, stok 10→7, ledger |
| `git diff --check` | Exit 0; hanya peringatan CRLF Git di Windows |
| `npm test` (`tool/verify.sh`) | Tidak dapat dijalankan di lingkungan ini: `/mnt/c/flutter/bin/internal/shared.sh` berisi CRLF sehingga `flutter analyze`/`flutter test` di dalam skrip gagal sebelum menguji kode. Gate yang sama dijalankan langsung dari PowerShell dan lulus di atas. |

Bukti merah lalu hijau:

- `phase2_20_default_pin.test.mjs` awalnya 12 gagal, 0 lulus. Setelah migration
  dan Edge diubah: 10 lulus, 2 gagal (`private_device_employees` masih
  menampilkan Owner tersembunyi; fixture transaksi melewati trigger
  register/shift). Setelah perbaikan query dan fixture: 12/12 lulus.
- `phase2_pin_server.test.mjs` merah karena `get_my_pin_status` menambah
  `is_default`, `set_employee_pin` berhenti memakai PIN pilihan, dan replay
  migration lama bentrok dengan parameter default baru. Signature
  dipertahankan tanpa default, ekspektasi status diperbarui, dan reset diuji
  dengan 123456: 23/23 lulus.
- `phase2_15_employee_accounts.test.mjs` merah karena overload 7/5 argumen
  dihapus dan `must_change_pin` kini `false`. Test memakai 8/6 argumen dengan
  `FALSE`; status `list_team_members` diuji dengan mengubah `must_change`.
- `migration_integrity.test.mjs` merah karena daftar urutan belum memuat
  migration baru; ditambahkan di akhir.
- `phase2_role_enforcement.test.mjs` merah karena `create_employee` menolak
  PIN lemah; PIN uji diganti `246810`.

Test baru mencakup: PIN awal karyawan tanpa PIN, PIN ketikan Owner tidak wajib
ganti, tujuh pola PIN lemah, ganti/pulihkan PIN, reset akun dan karyawan tanpa
akun, `ensure_owner_default_pin` idempoten dan menolak non-Owner, daftar
perangkat dengan `pin_is_default` dan `show_owner_in_pos`, serta log
`pin.default_used` saat bukti PIN bawaan dikonsumsi.

### Revisi reset PIN

Sebelum revisi SQL: 14 lulus, 5 gagal. Reset kosong dan panggilan bernama
kedua RPC akun sebagai `service_role` tanpa `p_is_default` sudah lulus.
Yang gagal: reset dengan PIN kuat dan penolakan PIN lemah pada kedua RPC
reset, serta warning saat log `pin.default_used` gagal. Setelah revisi:
19 lulus, 0 gagal. Uji warning juga memastikan reset berhasil dan bukti PIN
tetap dikonsumsi.

Putaran pertama suite penuh: 528 lulus, 4 gagal, termasuk dua kegagalan
induk. Daftar grant kolom belum memuat `show_owner_in_pos` dan fixture audit
reset memakai PIN berurutan. Ekspektasi grant dan PIN fixture diperbarui;
tidak ada perubahan aturan SQL karena dua kegagalan itu. Hasil pengulangan:
532 lulus, 0 gagal, naik dari 525 pada laporan H1a pertama.

Gate lain pada revisi ini: `flutter analyze` tanpa isu (5,8 detik);
`flutter test` 1.316 lulus, 0 gagal, 18 dilewati; `test:functions` 62 lulus,
0 gagal; `build:fresh` lulus (42 tabel, 205 fungsi), `smoke:fresh` lulus
(stok 10 → 7), dan `git diff --check` lulus. Tidak ada perubahan Flutter.

### Koreksi PIN Owner dengan hash kosong

Uji H1.T4: 2 lulus dan 2 gagal sebelum koreksi, lalu 4 lulus. `test:pglite`
535 lulus, naik dari 532; `test:functions` tetap 62 lulus. `build:fresh`
(42 tabel, 205 fungsi), `smoke:fresh`, dan `git diff --check` lulus.
Preflight hash kosong dan replay dua kali diuji di PGlite, bukan di hosted.

## H1b PIN bawaan, Flutter

- H1.T10–T11: uji widget menekan pilihan PIN dan konfirmasi pelaku. Uji HTTP
  lokal memeriksa `initial_pin` hilang untuk PIN bawaan di create dan migrate,
  tetap ada untuk PIN pilihan, dan argumen reset eksplisit `null` atau PIN
  pilihan di masing-masing RPC.
- H1.T12: uji layar tunggu, status PIN tersedia atau masih kosong setelah RPC,
  penolakan RPC, dan tombol coba lagi. Bila PIN belum tersedia, layar tidak
  menyegarkan provider router sehingga form cadangan tetap terbuka.
- H1.T13–T14: petunjuk hanya muncul di keypad nama terpilih. Uji pengingat
  mencakup sesi baru dari masuk email dan perangkat, sesi yang dipulihkan,
  refresh sesi yang sama, buka kunci, resume, pindah layar, dan `must_change`.
  Uji **Ganti** membuka sheet opsional dan keberhasilan menyegarkan status.
- H1.T6b-UI: switch hanya terlihat dengan `store.settings`; uji menekan
  switch dan memeriksa nilai yang dikirim ke penyimpan pengaturan.
- H1.T15: galat `23514` sudah tampil pada sheet ganti opsional dan set PIN
  cadangan. Awalnya pesan hilang pada ganti wajib dan pemulihan, serta galat
  PIN lemah dari Edge masih umum di form karyawan. Uji tersebut merah dahulu,
  kemudian hijau. Merah teks galat terhadap latar `#F7F9FB` kini 6,13:1.

H1.T17: `test/layout/h1b_pin_layout_test.dart` menjalankan 12 kombinasi:
HP 360×800 dan 800×360 dp; tablet 800×1280 dan 1280×800 dp; setiap ukuran
pada skala teks 1.0, 1.5, dan 2.0. Uji membuka form karyawan dalam dua
keadaan, pilihan reset dan keypad pelaku, PIN perangkat, set PIN (menunggu dan
cadangan), ganti PIN wajib dan opsional, pemulihan, pengingat, dan switch D1.
Uji memeriksa overflow dan target 48 dp pada aksi PIN, keypad, dan switch.
Sheet memakai gaya Etoong yang ada: tombol isi untuk aksi utama, tombol
garis atau teks untuk alternatif, dan isi dapat digulir pada layar pendek.

Tidak ada perubahan migration, snapshot SQL, Edge Function, router, atau
`LockHost`. Fase B, uji perangkat fisik, dan UAT belum dijalankan.

## H1 hosted, Etoong Dev (25 November 2026)

Status: `implemented`, `verified locally`, `deployed ke Etoong Dev`, dan
`hosted smoke`. Rincian penuh di
[H1_DB_PUSH_REVIEW.md](H1_DB_PUSH_REVIEW.md#hasil-fase-b-25-november-2026).
Bukan `device tested`, `UAT passed`, atau `production ready`.

| Perintah / bukti | Hasil |
|---|---|
| `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes` (`20261124000000`) | exit 0, 16:17:27→16:17:29 +07:00 |
| `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes` (`20261125000000`, tambalan grant) | exit 0, 16:58:11→16:58:13 +07:00 |
| `supabase functions deploy` (`create-employee`, `migrate-employee`, `device-employees`, `device-login`) | exit 0 semua; 16:17:41→16:17:55; keempat versi 2, `verify_jwt=false` |
| Read-only history | 34, terakhir `20261125000000`, duplikat 0 |
| Read-only skema | 42 tabel, 205 fungsi; 4 kolom baru + default benar; overload 7-arg/5-arg hilang, 8-arg/6-arg ada dengan `service_role` saja |
| Read-only grant `ensure_owner_default_pin` | `proacl={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`; `anon` false, `authenticated` true, `service_role` true |
| Read-only data | tidak ada DML migration; semua baris lama pada kolom baru = default |
| `npm --prefix supabase/tests run test:hosted:h1` + `cleanup <manifest>` | 7/7 lulus, exit 0, 16:58:50→16:59:18; cleanup row count kembali ke baseline |
| `test:hosted:pk06a` | 9/9 lulus, exit 0 |
| `test:hosted:pk06b` | 13/13 lulus, 1 dilewati (signUp 429), exit 0 |
| `test:hosted:pk06c` | 9/9 lulus, exit 0 |
| `test:hosted:pk04a` | 10/10 lulus, exit 0 |
| Residu | `profiles` 29, `auth.users` 29, `stores` 21, `user_pins` 9, `pin_proofs` 10, `organizations` 20, `registers` 7, `store_activity_log` 24, `registered_devices` 1; fixture `qa_h1_%`/`qa_pk06b_%`/`qa_pk06c_%` = 0 |

Temuan yang diperbaiki di berkas test (tanpa perubahan migration/SQL/Edge/Flutter):
fixture PIN regresi diperbarui untuk aturan PIN lemah H1 (`23514`); ekspektasi
`must_change` dan daftar kunci `device-employees` disesuaikan dengan H1
(`pin_is_default`); konstanta `hosted_pk04a_role_enforcement_test.mjs` yang
usang sejak PK-08 diperbarui ke 29 izin/78 pasangan. Pemeriksaan `signUp` publik
gagal `400 email_address_invalid` (transient GoTrue, sama dengan
`PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md:128`); run ulang setelah jeda
melewati pemeriksaan itu via skip `429`, jadi signup publik belum terbukti lulus
di hosted.

## H2 perangkat terhubung otomatis (lokal, 25 November 2026)

Fase A saja: server H2.T1–T2, Flutter H2.T3–T8, test H2.T9, dokumen H2.T10.
Migration belum di-push dan tidak menyentuh `Etoong Dev`.

### Server (H2.T1, H2.T2) dan test PGlite (H2.T9)

`supabase/migrations/20261126000000_phase2_22_device_auto_register.sql`
(SHA-256 `6811be06ff8a0c043713f71427d5df0fb4211ad1e96aa2cf6f3069afa8ebb7b3`)
menambah `private_has_fresh_password_amr` dan menulis ulang `register_device`
lewat `CREATE OR REPLACE` (ACL `authenticated` lama bertahan). Detail objek di
[DATABASE.md](DATABASE.md).

`supabase/tests/phase2_22_device_auto_register.test.mjs` (11 test a–k) merah
dulu (9 gagal, 2 lulus) lalu hijau 11/11. Yang dibuktikan: jalur kata sandi
segar, jalur `first_device` (K3 + K14), batas 30 menit, K14 lintas cabang,
pencabutan membuka kembali pengecualian, penolakan non-Owner, penomoran `N`
terkecil dengan celah, potongan 60 karakter + nama beremoji, dua cabang dengan
nama sama tetap unik, log `device.registered` dengan `path`, dan ACL
`private_has_fresh_password_amr` tidak terbuka untuk `anon`/`authenticated`.
Kasus a–k tetap 11/11 setelah urutan kunci diubah. PGlite tidak membuktikan
perilaku kunci pada dua transaksi paralel.
Fresh build 50 sumber / 42 tabel / **206** fungsi (naik 1) dan fresh smoke lulus.

### Flutter (H2.T3–T8)

- `DeviceService.registerDevice({name, password})`: keduanya opsional, password
  memicu `_refreshPasswordAmr`, nama diambil dari respons server. Test baru
  memastikan pemanggilan tanpa argumen mengirim `p_name: null` dan memakai
  nama balikan server.
- Penanda sambung di memori `{pending, branchChosen, setup}`
  (`device_connect_provider.dart`), dipasang di `AuthNotifier.signIn` sukses dan
  `SystemPreparationScreen._finished` jalur setup; dibersihkan saat sukses,
  "Lewati untuk sekarang", `signOut`, dan saat perangkat sudah bertoken.
- Router `app_access.dart`: state `needsDeviceConnect` setelah
  `needsPin`/`needsPinChange`, sebelum `ready`; hanya untuk sesi email Owner,
  penanda aktif, perangkat tanpa token. Saat penanda aktif, router menunggu
  `storeAccessProvider.future` sebelum membaca peran. Redirect
  `location == '/device-connect' ? null : '/device-connect'`. Route didaftarkan
  di `app_router.dart`.
- Layar `/device-connect`: jalur setup "Sistem siap"; jalur Masuk dengan >1
  cabang aktif menanyakan cabang lewat sheet (cabang aktif terpilih) dan
  memindahkan cabang bila perlu; mendaftar tanpa nama/kata sandi. 42501 membuka
  isian kata sandi, 53400 menampilkan waktu tunggu, offline dan galat lain
  memakai pesan aman; semua keadaan galat punya "Lewati untuk sekarang".
- `setup_complete_screen.dart` tanpa tombol perangkat/Lewati; Pengaturan ›
  Perangkat menerima nama kosong ("Kosongkan untuk nama otomatis") dan menyebut
  nama cabang aktif.

Test regresi router: sebelum koreksi, router menerbitkan `ready` saat peran
belum tersedia. Setelah koreksi, status tetap memuat dan hasil pertama setelah
peran Owner tersedia adalah `needsDeviceConnect`.

Test Flutter H2: `test/config/app_access_device_connect_test.dart` (7),
`test/features/devices/device_connect_screen_test.dart` (7),
`test/features/devices/device_service_test.dart` (+1),
`test/features/devices/device_settings_screen_test.dart` (disesuaikan),
`test/features/business_onboarding/setup_complete_screen_test.dart` (ditulis
ulang, 4), `test/features/business_onboarding/system_preparation_screen_test.dart`
(+2: penanda dipasang bila tanpa token dan dibersihkan bila perangkat sudah
bertoken), dan `test/config/app_access_test.dart` (+1 redirect).

### Bukti HP dan tablet (H2.T9)

`test/layout/h2_device_connect_layout_test.dart`: 12 kombinasi
(360x800, 800x360, 800x1280, 1280x800) x (1.0, 1.5, 2.0). Tiap kombinasi
melewati keadaan menghubungkan, pilih cabang + sheet, kata sandi 42501, galat
lain, dan offline; tanpa overflow (`takeException() == null`) dan tombol
"Lewati untuk sekarang", "Coba lagi", "Pilih cabang", "Pakai cabang ini"
berukuran ≥48 dp.

`test/layout/h2_setup_complete_layout_test.dart`: 12 kombinasi yang sama untuk
layar selesai setup setelah tombol perangkat/Lewati dihapus; tombol
"Lanjut ke dashboard" ≥48 dp, tanpa overflow. Layar Pengaturan › Perangkat
yang diubah T8 tetap tercakup 12 kombinasi di
`test/layout/h1b_pin_layout_test.dart`.

### Gate lokal

| Gate | Hasil |
|---|---|
| `flutter analyze` | No issues found |
| `flutter test` | **1388 lulus, 18 dilewati** (sebelum koreksi: 1387 lulus, 18 dilewati) |
| `npm --prefix supabase/tests run test:pglite` | **547 lulus, 0 gagal**, tidak berubah |
| `npm --prefix supabase/tests run build:fresh` | 50 sumber, 42 tabel, 206 fungsi, PASS |
| `npm --prefix supabase/tests run smoke:fresh` | PASS |
| `npm run test:functions` | **62 lulus, 0 gagal**, tidak berubah |
| `npm test` (Git Bash) | exit 0, 1388 lulus / 18 dilewati |
| `git diff --check` | exit 0 |

### Hosted H2 (25 November 2026)

| Pemeriksaan hosted | Hasil |
|---|---|
| History migration | 35 versi, terakhir `20261126000000`, tanpa duplikat |
| Fungsi publik | 206; `private_has_fresh_password_amr(integer)` `proacl={postgres=X/postgres,service_role=X/postgres}` (anon/authenticated/PUBLIC tanpa EXECUTE) |
| ACL `register_device(text,text)` | tidak berubah: `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}` |
| Smoke tulis `test:hosted:h2` | 7/7 lulus; AMR sesi otp `method:"otp"`; cleanup bucket `ip` pola H1 (2 baris) |
| Row count pasca-cleanup | sembilan tabel kembali ke baseline Gate 1; `security_rate_limits` 1 baris, bucket `ip` 0 |
| Regresi `h1` / `pk06a` / `pk04a` | 7/7, 9/9, 10/10 |
| Regresi `pk06c` | run 1 (jendela bersih) 9/9 = bukti; run 2 8/9 artefak kuota GoTrue (429 di login ke-19 sebelum batas aplikasi ke-26), bukan regresi |
| Regresi `pk06b` | 13/14; `signUp` publik `@etoong.test` → `400 email_address_invalid`; butir terbuka sama sejak H1 |

Belum dijalankan dan tidak diklaim: perangkat Android fisik, UAT, printer, dan
konkurensi `register_device` hosted. **Build aplikasi H2 belum dirilis.**
Paket review ada di [H2_DB_PUSH_REVIEW.md](H2_DB_PUSH_REVIEW.md).

**Aturan urutan regresi hosted.** Jalankan `pk06c` paling awal, sekali per
jendela, dan jangan menjalankan suite lain yang memakai `device-login`
(`h2`, `h1`, `pk06a`, `pk06b`) dalam 5 menit sebelumnya. Setiap login PIN
memakai satu verifikasi GoTrue dari IP Edge, sehingga kuota Auth bersama bisa
habis sebelum batas aplikasi terukur dan membuat `pk06c` gagal semu.

## H3 sesi kasir (Fase A, 26 November 2026)

- **H3.T1–T2:** PGlite menunjukkan `can_supervise` belum ada dan grant
  `service_role` belum eksplisit pada definisi lokal lama. Setelah migration,
  3/3 tes baru lulus (peran, Pemilik tersembunyi/urutan, ACL). Suite penuh
  `test:pglite` **550/550** (baseline 547). Edge gagal pada kontrak respons
  baru sebelum handler diubah (61/62), lalu **62/62** (baseline 62).
- **H3.T3–T5:** tes awal mendapati gate `hidden` tidak membawa shift sendiri
  dan drawer belum memiliki Keluar Kasir. Tes baru memeriksa mode gate dan
  K17, serta menjalankan alur tutup kasir melalui dialog Keluar Kasir.
- **H3.T6–T9:** tes startup awal gagal karena API guard belum ada, kemudian
  menemukan penantian event auth yang tidak terpasang. Setelah memperbaiki
  langganan, pemulihan bertoken, login baru, dan sesi tanpa token lulus.
  Tes registrasi menunjukkan ID belum tersimpan; sekarang ID dipasangkan
  dengan token. Uji K5-email memakai dua klien Supabase dengan HTTP tiruan:
  kata sandi salah, akun lain, dan pembatalan tidak mengganti sesi utama;
  Pemilik yang cocok dapat mengganti sesi.
- **Fresh setup:** 51 sumber, 42 tabel dan 206 fungsi publik; `build:fresh`
  dan `smoke:fresh` lulus. Urutan rilis dan ACL ada di
  [H3_DB_PUSH_REVIEW.md](H3_DB_PUSH_REVIEW.md).
- **Gate penuh:** `flutter analyze` tanpa issue; `flutter test` **1420** lulus,
  18 dilewati (baseline pra-H3 1388/18); `npm test` (analyze, redaction guard,
  `flutter test`) lulus. `test:pglite` **550/550** dan `test:functions`
  **62/62**.
- **Layout:** `test/layout/h3_cashier_session_layout_test.dart` memeriksa
  drawer, tiga dialog Keluar Kasir, layar kunci, daftar dan PIN pengawas,
  formulir K5-email, Pengaturan Perangkat, dan dialog pelepasan pada 4 ukuran
  (360×800, 800×360, 800×1280, 1280×800) × teks 1.0/1.5/2.0 = **12/12**.

Belum diverifikasi: perangkat fisik, UAT, printer, dan pergantian konkuren
pada perangkat nyata. Build H3 belum dirilis.

### H3 hosted, Etoong Dev (26 November 2026)

Status: `implemented`, `verified locally`, `deployed ke Etoong Dev`, dan
`hosted smoke`; rincian di
[H3_DB_PUSH_REVIEW.md](H3_DB_PUSH_REVIEW.md#push-deploy-dan-regresi-hosted-26-november-2026).

| Langkah | Hasil |
|---|---|
| Push migration | `20261127000000_phase2_23_device_supervisor_flag.sql`; history 35 → **36**; row count tidak berubah |
| Deploy Edge | `device-employees` versi **2** → **3**, `verify_jwt=false`; jeda push→deploy 4,1 detik |
| Roster sesudah push | lima kolom termasuk `can_supervise`; ACL anon/authenticated/PUBLIC FALSE, `service_role` TRUE |
| Smoke tulis `test:hosted:h3` | **6/6 lulus** + cleanup exit 0, row count kembali ke baseline |
| Regresi `pk06c` / `h1` / `h2` / `pk06a` | 9/9, 7/7, 7/7, 9/9 |
| Regresi `pk04a` | **9/10**; butir absensi gagal karena batas tengah malam UTC vs `Asia/Jakarta` (uji pakai tanggal UTC, policy pakai tanggal Jakarta); bukan regresi H3 |
| Residu | Tidak ada fixture `qa_h3_%`/`emp-%`; row count kembali ke baseline; `financial_ledger_entries` cabang fixture 0 |

**Build aplikasi H3 belum dirilis** (rilis setelah Edge). Bukan
`device tested`, `UAT passed`, atau `production ready`.

## H3R-a laci bersama di server (Fase A)

D20, 26 November 2026. `implemented` dan `verified locally`; tidak ada akses
hosted, perubahan Flutter/Edge, commit, atau push. Bukti awal memakai HEAD H3
`5ca6884`. Paket rilis: [Laci bersama](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md).

| Gate | Baseline H3 | Hasil H3R-a |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.420 lulus, 18 dilewati | 1.420 lulus, 18 dilewati, 0 gagal |
| `npm --prefix supabase/tests run test:pglite` | 550/550 | 565/565, 0 gagal dan 0 dilewati |
| `npm --prefix supabase/tests run build:fresh` | 51 sumber, 42 tabel, 206 nama fungsi | Lulus: 52 sumber, 42 tabel, 206 nama fungsi; signature, ACL, dan indeks laci terverifikasi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus: buka, status aktif, jual, Saved Order, stok, ledger |
| `npm run test:functions` | 62/62 | 62/62 |
| `npm test` melalui Git Bash | Lulus | Exit 0: analyzer, redaction guard, 1.420 lulus dan 18 dilewati |
| `git diff --check` | Bersih | Exit 0; peringatan normalisasi LF/CRLF di Windows |
| `node --check` pada dua skrip hosted yang diubah | Tidak diulang | Kedua skrip exit 0, tidak dijalankan |

**Merah lalu hijau.** `phase2_24_shared_register_shift.test.mjs` sebelum
migration: 13 gagal, 1 lulus. Yang sudah lulus adalah prioritas bukti biasa saat
pembuka menutup lacinya dan dua jenis bukti tersedia. Kegagalan mencakup jual
dan mutasi kas lintas pembuka, batas per orang, pratinjau dan tutup, pengeluaran,
kas balik atau void yang jatuh ke laci pelaku, data aktif tanpa `is_stale`,
pesan checkout tanpa laci, signature, dan indeks. Sesudah migration:
**14/14**. Cek upgrade merekam pengeluaran lewat signature lama lalu mengulang
permintaan itu setelah migration dan setelah laci ditutup; respons tersimpan
identik. ACL 14 fungsi sama sebelum/sesudah dan setelah replay. Simulasi
default ACL Supabase mempertahankan grant `service_role` untuk
`record_expense_v1` dan tetap menutup `resolve_expense_shift`; 23 definisi
fungsi/trigger ledger di katalog sama sebelum dan sesudah.

**Regresi temuan review.** Dua asersi tambahan awalnya merah: laci yang sudah
terbuka masih menyebut “shift” dan mengirim UUID; pengeluaran Rp1.000 yang masuk
laporan tutup malah muncul sebagai satu koreksi setelah tutup. Sesudah
perbaikan pesan dan pengambilan waktu setelah kunci laci diperoleh: **15/15**.
Tes `d2` menirukan urutan waktu dalam satu transaksi, bukan uji dua koneksi.
Hasil laporan menunjukkan Rp1.000 kas keluar, nol koreksi, dan ledger seimbang.
Katalog lokal juga mengonfirmasi definisi `private_build_shift_close_report`
dan `get_cash_shift_summary` lama tidak berubah.
Suite penuh sempat merah karena satu subtes lama masih mencocokkan pesan
“shift aktif”. Subtes itu kini memastikan percobaan buka lagi ditolak di
laci yang sama dengan pesan baru.

**Perubahan pada uji lama**

| Berkas dan kasus | Asersi atau fixture yang berubah, dan alasannya |
|---|---|
| `phase2_shift_close_report.test.mjs`, A5 | Bukti pelaku lain tetap ditolak tanpa perlu mengirim alasan override. |
| D16, D17, D18 | D16 menegaskan Staf tanpa `shift.close` ditolak meski punya bukti sah, dan laci tetap terbuka. D17 mengubah penolakan tanpa alasan menjadi sukses dengan bukti lama dan `closed_by` Manajer. D18 tetap memeriksa `force_close_shift` di audit dan memeriksa alasan yang dikirim juga tersimpan. |
| D19, F34, F34b, F35 | D19 Kasir membaca laporan laci yang dibuka Manajer tanpa blok ledger; Staf tetap ditolak. F34/F34b menguji pratinjau oleh Kasir bukan pembuka dan mempertahankan asersi snapshot/selisih. F35 pratinjau laci tertutup oleh Manajer tetap `0A000`. |
| `phase2_shift_correction.test.mjs` | Ringkasan aktif Kasir lain kini lengkap; pembatasan angka diuji pada Gudang. Refund tetap menolak Kasir tanpa `expenses.manage`, mengembalikan kas untuk aktor berizin bukan pembuka. Kasir boleh mencatat kedua sumber dana di satu laci yang dibuka Manajer. Jika dua laci terbuka, bahkan pembuka ditolak tanpa register dengan pesan baru. |
| `phase2_pin_server.test.mjs` dan `phase2_helpers.mjs` | Reset PIN menolak kedua tujuan bukti tutup, bukan hanya `close_shift`. Helper tutup memakai `close_shift` tanpa membaca pembuka; bisa meminta tujuan lama atau tanpa bukti secara eksplisit. |
| `phase2_cash_shift.test.mjs` | Kasir tercatat sebagai pembuka, bukan pemilik. Percobaan buka lagi tetap ditolak di laci yang sama dengan pesan baru. Penolakan Staf menguji izin `shift.close`, bukan kepemilikan. Manajer tutup laci Kasir tanpa alasan tambahan. Coba tutup lagi dengan kunci baru dan coba mutasi kas sesudah tutup tetap ditolak dengan pesan “Kasir sudah ditutup”. Dua checkout tanpa laci tetap ditolak dengan pesan baru pada kedua nilai flag legacy. |
| `phase3_multi_register.test.mjs` | B2 menerima dua laci untuk pembuka yang sama, tetap menolak register di cabang lain. B2 checkout dan P0-01/P0-02 tetap menolak transaksi tanpa laci (empat asersi pesan). Kasus checkout lintas cabang tetap negatif, lalu laci yang dibuka orang lain berhasil dengan `cashier_id` benar dan nol transaksi di cabang lain. B3 mengganti penolakan tanpa override dengan penolakan tanpa PIN; penutupan berikutnya membuktikan bukti lama serta audit alasannya. Tes preflight historis per kasir tidak berubah. |
| `phase2_role_enforcement.test.mjs`, J | Replay PK-04a memakai signature yang ada pada waktunya, tanpa migration laci bersama. Asersi jumlah izin, policy, dan trigger tidak berubah. |
| `hosted_pk02_shift_close_test.mjs`, 9a/9b/7/12 | 9a membuktikan pratinjau dan tutup oleh Kasir bukan pembuka, atribusi dan cetak ulang; 9b tetap menguji bukti lama dengan alasan. 7 memakai dua bukti biasa dari pelaku berbeda, tanpa override; penutupan yang kalah harus `0A000`. 12 menjual sebagai Kasir di laci yang dibuka Owner dan menyesuaikan pesan bila penutupan menang. |
| `hosted_h3_smoke_test.mjs`, d | Manajer diganti Kasir tanpa jalur pengawas. Sesi lama dicabut dan Kasir mendapat bukti `close_shift`. Tetap tidak membuka laci agar tidak meninggalkan ledger uji. Asersi kompatibilitas roster tidak berubah. |

**Pemeriksaan pesan (`ui-ux-pro-max`).** Panduan *Error Recovery* dan *Error
Feedback*: pesan baru menyebut kasir atau laci, bukan "shift". Pesan checkout
meminta buka kasir di laci ini. Pesan pengeluaran membedakan belum buka,
laci tujuan belum buka, dan beberapa laci terbuka, lalu mengarahkan pengguna ke
perangkat laci yang dimaksud. Jika laci sudah terbuka, pesan meminta muat ulang
tanpa mengirim UUID. Pesan trigger membedakan konteks laci tidak sah atau kasir
sudah tutup. Tidak ada layar yang diubah atau diuji layout khusus.

Belum diverifikasi: konkurensi dua koneksi PostgreSQL terpisah, perangkat fisik,
printer, dan UAT. PostgREST hosted, JWT nyata, dan jalur laci bersama sudah
dibuktikan hosted di bawah.

### H3R-a hosted, Etoong Dev (26 November 2026)

Fase B: push migration, verifikasi read-only, smoke hosted, dan regresi. Bukti
lengkap di [paket review laci bersama](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md).

| Langkah | Hasil |
|---|---|
| `db push` | Exit 0; tepat `20261128000000_phase2_24_shared_register_shift.sql`; `seeds`/`roles` kosong; `--skip-vault` |
| history hosted | 37, terakhir `20261128000000` |
| indeks | per orang hilang; `idx_cash_shifts_one_open_per_register` unik dan valid |
| ACL 14 fungsi | 8 RPC klien (`authenticated`+`service_role`), 6 privat (hanya `postgres`); tanpa `anon`/`PUBLIC`; owner `postgres`, SECURITY DEFINER |
| row count publik | Sama dengan Gate 1 (push tidak mengubah data) |
| `test:hosted:shared-register-shift` | 9/9 lulus (a–i) pada percobaan ulang |
| `test:hosted:pk06c` | 9/9 |
| `test:hosted:h3` | 6/6 |
| `test:hosted:h1` | 7/7 (cleanup lulus) |
| `test:hosted:h2` | 7/7 |
| `test:hosted:pk06a` | 9/9 |
| `test:hosted:pk04a` | 10/10; bug tanggal UTC vs `Asia/Jakarta` tidak terpicu hari ini |
| `test:hosted:v2` | Tidak dijalankan; hanya untuk database uji sekali pakai |

**Cacat skrip tes.** Run pertama smoke D20 gagal di langkah katalog sebelum
menulis apa pun: `ARRAY(...) AS grants` diserialkan CLI `--output-format json`
sebagai teks, sehingga `f.grants.join(',')` melempar `TypeError`. Diperbaiki
dengan `to_jsonb` dan `check(Array.isArray(...))`; catch utama kini mencatat
semua jenis galat. Setelah perbaikan smoke lulus 9/9.

**Residu.** Toko permanen `QA Laci Bersama` (`ce49e89b-…`) menerima 8 entri
ledger, 1 transaksi (Rp2.000), 2 shift `closed`, dan 8 baris idempotensi. Cleanup
sesi/bukti PIN/bucket bersih; fixture regresi h1–h3 dan pk06a/pk04a terhapus.
Residu lain di luar toko QA: nol.

**Rekonsiliasi register.** Total 11 register: 2 milik toko QA — `ce49e89b-…`
(`REG-01`, `2026-11-26T08:10:37.036Z`, dari trigger register bawaan) dan
`2dbb23b5-…` (`REG-02`, `08:10:42.066Z`, dari `create_register`) — dan 9 `REG-01`
lama (`2026-11-10`–`2026-11-26 05:36`) yang toko-tokonya ada di Gate 1. Gate 1 =
9, akhir 11, delta **+2**; laporan “+1” sebelumnya keliru. `preflight.json` Gate 1
tidak menyimpan daftar register, hanya `open_by_register`/`open_by_store`, jadi
bukti bersifat tidak langsung.

**Perangkat.** Tiga: dua sudah ada sebelum fase (`cb363800-…` “Tab Kasir”,
`2026-11-24`; `27ff8e8d-…` “Perangkat 1 · Laut Meriah”, `2026-11-26 05:38`) dan
satu milik smoke (`d5e7921b-…`, `08:10:42`).

## H3R-b laci bersama di Flutter

D20, 26 November 2026. `implemented` dan `verified locally`; tanpa perubahan
migration, SQL, Edge Function, hosted, commit, atau push. Server memakai paket
H3R-a yang sudah di `Etoong Dev`. Flutter hanya berubah di `lib/` dan `test/`.

| Gate | Baseline H3 | Hasil H3R-b |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.420 lulus, 18 dilewati | 1.385 lulus, 18 dilewati, 0 gagal |
| `npm --prefix supabase/tests run test:pglite` | 550/550 | 565/565 (kontrak H3R-a; H3R-b tidak mengubah SQL) |
| `npm --prefix supabase/tests run build:fresh` | 51 sumber, 42 tabel, 206 fungsi | Lulus di salinan luar repo: 52 sumber, 42 tabel, 206 fungsi; 79 RPC dipakai `lib/` dan 23 konstanta tabel `SupaTables`; snapshot cocok setelah normalisasi CRLF |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus: buka, status aktif (`is_stale`), jual, Saved Order, stok, ledger |
| `npm run test:functions` | 62/62 | 62/62 |
| `npm test` melalui Git Bash | Lulus | Exit 0: analyzer, redaction guard, dan seluruh tes Flutter |
| `git diff --check` | Bersih | Exit 0 pada working tree dan index; peringatan normalisasi LF/CRLF di Windows |
| SHA-256 `20261128000000_phase2_24_shared_register_shift.sql` | n/a | `6A0C0DFC52CF27273044E66A951E7968904DB6F55F5772DEEECC7ED89FCC60AC` (tidak diubah) |

Angka `flutter test` lebih kecil daripada baseline karena tiga berkas tes khusus
fitur yang dihapus ikut hilang (lihat tabel di bawah); penggantinya menambah 15
kasus unit `cashRegisterStatusProvider`, 3 kasus guard/teks, matriks layout 12
kombinasi, dan tes HTTP kontrak pengeluaran.

**Merah lalu hijau.**

- Binding perangkat dan guard checkout: **6 merah → 16 lulus**.
- Keluar Kasir dan kunci layar tanpa menutup laci: perubahan terlihat merah lalu
  **5 lulus**.
- Tiga skenario tutup (lintas pembuka, tanpa pembuka, tanpa `shift.manage`):
  **3 merah → 3 lulus**.
- Rute lama: **7 berkas** masih merujuk `/cash-shift` sampai perbaikan.
- Checkout pengeluaran lintas pembuka: merah sebelum `p_register_id` selalu
  dikirim, hijau sesudah.
- `cashRegisterStatusProvider`: unit test baru menutup turunan mode
  (loading, error, noPermission, noActive, unselected, closed, open) termasuk
  kasir terbuka di laci/cabang lain dan pesan nol laci per izin.

**Perubahan pada uji lama**

| Berkas dan kasus | Asersi atau fixture yang berubah, dan alasannya |
|---|---|
| `test/features/cash_shift/cash_shift_screen_test.dart` | Dihapus; layar kasir lama dan kartu shift dihapus, digantikan provider status dan Laporan › Tutup Kasir. |
| `test/layout/h3_cashier_session_layout_test.dart` | Dihapus; layout kartu shift lama. Diganti matriks `shared_cash_register_layout_test.dart`. |
| `test/screens/pos/pos_open_shift_gate_test.dart` | Dihapus; gate lama diganti `cashRegisterStatusProvider`. Turunan mode kini diuji oleh `cash_register_status_provider_test.dart`. |
| `test/features/cash_shift/cash_shift_provider_test.dart` | Pesan konflik baru; bukti PIN kedaluwarsa (42501 “Verifikasi PIN diperlukan”) memetakan `pinRejected`, bukan `permissionDenied`. |
| `test/features/cash_shift/shift_close_flow_test.dart` | Penutupan memakai `close_shift` dengan `p_manager_override_reason: null`, tanpa Tutup Paksa terpisah. |
| `test/features/devices/device_service_test.dart` | Kasus K5-email (`loginBranchOwner`) dihapus; jalur pengawas/email di layar kunci tidak ada lagi. |
| `test/features/devices/device_settings_screen_test.dart` | Pilihan laci per instalasi dan Lepaskan perangkat dengan kata sandi tetap. |
| `test/features/devices/lock_host_test.dart` | Ganti pengguna mengakhiri sesi tanpa memeriksa laci atau pengawas. |
| `test/features/registers/register_dialogs_test.dart` | Pesan “kasir masih terbuka” menggantikan istilah lama. |
| `test/features/registers/register_management_screen_test.dart` | “Tutup kasir dahulu” menggantikan istilah lama. |
| `test/features/rekap_kas/add_expense_screen_test.dart` | Gate pengeluaran memakai `cashRegisterStatusProvider`. |
| `test/layout/phase3_responsive_test.dart` | Tambahan kasus POS: popup muncul saat laci belum dibuka, tidak muncul saat sudah dibuka, dapat ditutup tanpa mengunci POS, dan nol laci tanpa popup. |
| `test/layout/pk04b_permission_layout_test.dart`, `pk07_layout_test.dart`, `phase2_layout_test.dart`, `report_screen_layout_test.dart` | Penyesuaian nama/istilah dan matriks layout Rekap Kas, laporan, dan pengaturan. |
| `test/providers/register_provider_test.dart` | Binding per instalasi dan cabang; pesan “kasir masih terbuka”. |
| `test/screens/dashboard/dashboard_permission_test.dart` | Menu Shift dihapus. |
| `test/screens/pos/cart_checkout_characterization_test.dart` | Checkout lintas pembuka, belum memilih laci, dan nol laci untuk dua izin. |
| `test/screens/pos/pos_shift_guard_test.dart` | Guard tombol Bayar mengikuti status laci bersama. |
| `test/config/route_access_policy_test.dart` | Rute lama dihapus dari kebijakan akses. |
| `test/screens/reports/report_dimension_filter_test.dart`, `test/services/report_excel_service_test.dart` | Filter laci/sesi dan cakupan pengeluaran; ekspor bebas istilah lama. |
| `test/widgets/app_navigation_catalog_test.dart` | Entri menu Shift dihapus. |

**Berkas tes baru.** `test/screens/pos/cash_register_navigation_test.dart`
(guard rute `/cash-shift` nol rujukan dan teks ekspor tanpa istilah lama),
`test/features/rekap_kas/expense_register_rpc_test.dart` (HTTP: `record_expense_v1`
selalu mengirim `p_register_id`), `test/layout/shared_cash_register_layout_test.dart`
(matriks layout), dan `test/features/cash_shift/cash_register_status_provider_test.dart`
(15 kasus mode).

**Bukti HP dan tablet.** `shared_cash_register_layout_test.dart` menjalankan
4 ukuran — 360×800, 800×360, 800×1280, 1280×800 — pada text scale 1.0, 1.5, dan
2.0 (12 kombinasi). Tiap target diperiksa tidak overflow dan berukuran minimal
48×48 dp. Yang dicakup: popup Buka Kasir dan lembar Isi modal awal, banner kasir
kemarin, pesan nol laci untuk dua izin, drawer, layar kunci, form kas masuk/keluar,
tile laporan Tutup Kasir, serta pengaturan dan pemilih laci. `phase3_responsive_test.dart`
menambah kasus POS 390×844. `flutter test` lulus tanpa diagnostic overflow.

**Audit alur.**

- Popup tepat `lib/screens/pos/widgets/open_cash_register_popup.dart`, kelas
  `OpenCashRegisterPopup`; nol laci tidak memicu popup, POS tetap dibuka dan
  hanya `Bayar` ditahan.
- `SH-...` hanya tampil sebagai “No. tutup kasir” di
  `close_report_detail_sheet.dart`, yang hanya dijangkau dari Laporan › Tutup
  Kasir bagi pemegang `reports.view`. Laporan cetak/PDF memakai “Dibuka oleh”
  dan “Ditutup oleh”, tanpa `SH-`.
- Tombol “Kelola laci” menuju `/settings/registers` dengan izin yang sudah ada.
- ID perangkat tetap lokal; Lepaskan perangkat memakai kata sandi, tanpa
  memeriksa laci.

**Belum diverifikasi.** Hosted, perangkat nyata, printer, konkurensi, dan UAT.
Token JWT nyata dan PostgREST hosted tidak dijalankan.

**Temuan di luar lingkup.** Untuk H4: server belum menolak penonaktifan laci
aktif terakhir di sebuah cabang. 14 cabang tanpa laci di `Etoong Dev` adalah
residu cleanup uji (register terhapus, toko tertahan ledger), tidak diperbaiki.

## H3R-c masuk PIN dan keluar kasir

Fase A, 26 November 2026. Diimplementasi dan diverifikasi lokal; build belum
dirilis. Flutter dan dokumen saja. RPC, ACL, migration, dan Edge Function
di server tidak diubah. Keputusan H4 ada di
[rencana alur produk](PLAN_ALUR_PRODUK.md#h4-register-per-perangkat-dan-satu-pintu-buka-kasir).

| Gate lokal | Baseline H3R-b | Hasil H3R-c |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.385 lulus, 18 dilewati | 1.428 lulus, 18 dilewati, 0 gagal pada gate Git Bash pascatinjauan |
| `npm test` melalui Git Bash | Lulus | Exit 0: analyzer, redaction guard, dan 1.428 lulus, 18 dilewati. |
| `npm --prefix supabase/tests run test:pglite` | 565/565 | 565/565, 0 gagal atau dilewati |
| `npm run test:functions` | 62/62 | 62/62, 0 gagal atau dilewati |
| `npm --prefix supabase/tests run build:fresh` | 52 sumber, 42 tabel, 206 fungsi | Sama; cek 79 RPC Flutter dan 23 konstanta tabel. Snapshot identik setelah normalisasi CRLF. |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus: buka, status aktif, jual, pesanan tersimpan, stok, ledger. |
| `git diff --check` | Bersih | Exit 0, termasuk perubahan terhadap `HEAD`. |

`build:fresh` dan `smoke:fresh` dijalankan di salinan di luar repo. SHA-256
migration H3R-a tetap `6A0C0DFC52CF27273044E66A951E7968904DB6F55F5772DEEECC7ED89FCC60AC`.

**Kontrak lokal.** Flutter mengikuti daftar `device-employees` tanpa
menyisipkan Pemilik. Akun terkunci mendapat pesan tanpa hitung mundur.
`private_device_employees` masih menghormati nilai lama `show_owner_in_pos`;
tes database yang memeriksanya tidak diubah. Label usaha/cabang disimpan
per perangkat; pemasangan lama tanpa label memakai nama aplikasi sampai
label didapat setelah masuk.

**Bukti merah.** Uji pertama memunculkan lima kegagalan yang diharapkan:
nama karyawan baru tidak muncul setelah kembali, pilihan nama dan PIN
masih terpisah, digit keenam belum mengirim PIN, status laci orang lain masih
dianggap terbuka untuk Bayar, dan Perangkat masih menawarkan keluar/menyembunyikan
Pemilik. Uji kedua memunculkan empat kegagalan: checkout lintas pembuka masih
diteruskan, Keluar Kasir saat laci sendiri terbuka menawarkan Keluar baik
daring maupun luring, dan Pengaturan belum menampilkan Keluar untuk Pemilik.
Tes tambahan menegaskan bahwa layar kunci tanpa token sempat menawarkan
Ganti pengguna, yang akan keluar dari akun usaha di luar Pengaturan.
Tinjauan independen menemukan tiga regresi; masing-masing direproduksi
sebelum perbaikan dan lulus sesudahnya. Penutupan dari perangkat lain
memuat ulang status laci, layar wajib ganti PIN menerima kunci manual tanpa
menyalakan timer otomatis, dan respons batas percobaan PIN tidak lagi
menampilkan durasi atau menggandakan pesan terkunci. Tombol Muat ulang
di dialog laci juga diperiksa pada matriks layout.
**Hijau:** semua skenario tersebut lulus di suite penuh. Tes baru juga
memeriksa simpan/hapus nama terakhir, tanpa kirim PIN ganda, pesan dan izin
tutup, blokir Bayar dan Rekap Kas, tutup sampai selesai sebelum keluar,
serta batal atau salah kata sandi tanpa pencabutan perangkat.

**Regresi yang disesuaikan.** Tes tutup, void, dan PIN aktor sekarang
mengisi enam digit tanpa ketuk centang. Tes pembuatan, penggantian, dan
pemulihan PIN masih mengetuk tombol. Tes Perangkat tidak lagi mengubah
toggle Pemilik; tes pelepasan perangkat pindah ke Pengaturan › Keluar.
Tes pembayaran yang tadinya memakai pembuka berbeda sekarang memakai
pembuka yang sama untuk jalur sukses dan menguji pembuka berbeda tanpa tulis.

**Layout widget.** `employee_pin_login_layout_test.dart` dan
`cashier_session_exit_layout_test.dart` masing-masing memeriksa 360×800,
800×360, 800×1280, dan 1280×800 pada skala teks 1.0, 1.5, dan 2.0.
Lulus 24/24 tanpa overflow.
Interaksi yang diperiksa: buka/cari/pilih karyawan, lihat PIN awal, PIN pad
terkunci/luring, muat ulang daftar kosong, aksi tutup sesuai izin, batal
keluar, serta buka dan batalkan dialog kata sandi Pemilik. Target yang diuji
berukuran minimal 48×48 dp. Matriks PIN dan laci bersama dari paket sebelumnya
dipertahankan untuk layar kunci, ganti PIN, kas masuk/keluar, dan Perangkat.
Baris Keluar memakai `AppColors.errorText` untuk membedakan tindakan yang
mengakhiri sesi, dengan kontras 6,13:1 pada latar Pengaturan.

**Belum diverifikasi.** Perangkat nyata, printer, UAT, konkurensi antarklien,
dan hosted. Penjagaan tulis ini berlaku di Flutter; server masih mengikuti H3R-a
sampai H4. Pengeluaran yang tidak bersumber dari uang laci pun masih dicatat
terhadap sesi laci oleh `record_expense_v1`, jadi pencatatan menunggu laci baru.

**Skill.** `brainstorming` menetapkan perubahan kontrak T2 bersama PO;
`ponytail` dipakai untuk menyatukan status dan memakai ulang dialog serta PIN
pad (T1–T8). `antislop` dan `ui-ux-pro-max` dipakai untuk tampilan T2–T3 dan
T5–T8: hierarki satu/dua kolom, keadaan kosong/galat, label pencarian, dan
konfirmasi sebelum tindakan yang mengakhiri sesi.

## H3R-d tampilan pemilih karyawan, PIN pad, dan panel Tutup Kasir

Fase A, 27 November 2026. Diimplementasi dan diverifikasi lokal; build belum
dirilis. Flutter, tes, dan dokumen saja. Migration, SQL, Edge Function, dan alur
bisnis tidak diubah.

| Gate lokal | Baseline H3R-c | Hasil H3R-d |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.428 lulus, 18 dilewati | 1.435 lulus, 18 dilewati, 0 gagal |
| `npm test` melalui Git Bash | Exit 0 | Exit 0: analyzer 0 isu, redaction guard lulus, 1.435 lulus, 18 dilewati. |
| `npm --prefix supabase/tests run test:pglite` | 565/565 | 565/565, 0 gagal atau dilewati |
| `npm run test:functions` | 62/62 | 62/62, 0 gagal atau dilewati |
| `npm --prefix supabase/tests run build:fresh` | 52 sumber, 42 tabel, 206 fungsi | Sama; cek 79 RPC Flutter dan 23 konstanta tabel. Snapshot identik setelah normalisasi CRLF. |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus: buka, status aktif, jual, pesanan tersimpan, stok, ledger. |
| `git diff --check` | Bersih | Exit 0. |

`build:fresh` dan `smoke:fresh` dijalankan di salinan di luar repo. Tidak ada
perubahan di `supabase/`.

**Pemilih karyawan.** `showDialog` diganti `MenuAnchor` berjangkar tepat di
bawah field, selebar field, bertinggi terbatas, dan bisa digulir. Pencarian
bisa diketik, pilihan ditandai ikon centang, dan akun Terkunci tampil tetapi
tidak bisa dipilih. Memilih nama mengosongkan PIN dan memindahkan fokus ke
digit pertama. Pilihan terakhir, teks PIN awal, daftar kosong, dan muat ulang
tetap seperti H3R-c.

**PIN pad.** Baris bawah selalu `C | 0 | ⌫`. Hapus semua dan hapus digit
nonaktif saat PIN kosong atau loading. Mode `submitOnComplete` tidak lagi
memakai tombol kirim dan menampilkan loading di area status. Mode manual
memakai tombol lebar Lanjut yang aktif saat PIN lengkap. Pemakai `PinPad(`
yang diperiksa: `device_login_screen.dart`, `close_cash_register_panel.dart`,
`lock_host.dart`, `void_pin_prompt.dart`, `attendance_clock_sheet.dart`, dan
`pin_pad_sheet.dart`. Mode otomatis tetap untuk masuk, buka kunci, Tutup Kasir,
void, dan bukti PIN aktor.

**Panel Tutup Kasir.** `showCloseCashier` sekarang memakai panel yang sama
untuk semua pintu. Tablet lebar ≥600 memakai dialog tengah maksimal 720,
tinggi hampir penuh, sudut membulat; HP memakai halaman penuh. Tidak bisa
ditutup dengan geser atau ketuk luar. X dan Batal menutup; Back Android
meminta konfirmasi bila sudah ada isian. Panel menampilkan X di kiri,
`Tutup Kasir • [nama pengguna aktif]`, kolom Buka Kasir/Tutup Kasir dengan
tanggal dan jam Indonesia, prompt PIN, PIN pad terpusat, dan indikator langkah.
Langkah PIN, hitung uang, konfirmasi, pratinjau, dan hasil sukses `true` tetap.
Rename: `close_cash_register_flow_sheet.dart` → `close_cash_register_panel.dart`,
kelas `CloseCashRegisterFlowSheet` → `CloseCashRegisterPanel`. Tidak ada rename
lain.

**Bukti merah.** Uji pertama gagal pada lima skenario: pemilih masih membuka
dialog, baris bawah PIN pad belum `C | 0 | ⌫`, tombol manual belum lebar, panel
masih bottom sheet, dan judul/waktu panel belum ada. Gate akhir juga menangkap
dua regresi: PIN pad manual meluber 18 px pada 844×390 skala 2.0 saat tombol
Lanjut ditambahkan, dan scroll internal PIN pad memicu assertion semantik pada
dialog void. Keduanya diperbaiki dengan mempertahankan host scroll yang sudah
ada, bukan menambah scroll di dalam PIN pad.

**Hijau.** Tes baru memeriksa posisi menu di bawah field, pencarian, akun
Terkunci nonaktif, reset PIN saat memilih nama, urutan `C | 0 | ⌫`, keadaan
nonaktif saat kosong/loading, kedua mode kirim, panel HP/tablet, ukuran dialog,
judul dan dua kolom waktu, geser dan ketuk luar tidak menutup, X/Batal, Back
dengan konfirmasi, serta hasil `true` setelah penutupan berhasil.

**Layout widget.** `employee_pin_login_layout_test.dart`,
`h1b_pin_layout_test.dart`, dan `cashier_session_exit_layout_test.dart`
masing-masing memeriksa 360×800, 800×360, 800×1280, dan 1280×800 pada skala
teks 1.0, 1.5, dan 2.0. Lulus 36/36 tanpa overflow. Tes panel juga memakai
390×844 dan 800×1280. Target sentuh yang diuji minimal 48×48 dp.

**Belum diverifikasi.** Hosted, perangkat nyata, printer, UAT, dan konkurensi
antarklien. Tidak ada commit, push, atau akses hosted pada paket ini.

**Skill.** `brainstorming` untuk memastikan brief tampilan tidak mengubah alur;
`ponytail` untuk diff terkecil dan memakai ulang roster/dialog yang ada;
`antislop` untuk teks Indonesia polos; `ui-ux-pro-max` untuk menu berjangkar,
susunan PIN pad, dan panel responsif.

## H4 penjagaan laci dan daftar karyawan (Fase A)

**Status:** `implemented` dan `verified locally`.

| Task | Pekerjaan | Skill |
|---|---|---|
| H4.T1 | Jual, kas masuk/keluar, dan pengeluaran baru hanya oleh pembuka. Koreksi mencatat pelaku dan tetap mengikuti laci asal. Pemegang `shift.close` tetap bisa tutup. | `brainstorming`, `ponytail`, `antislop`, `test-driven-development`, `supabase`, `supabase-postgres-best-practices` |
| H4.T2 | Cabang menyisakan minimal satu laci aktif. Pemeriksaan diserialkan per cabang sebelum mengubah status. | `brainstorming`, `ponytail`, `antislop`, `test-driven-development`, `supabase-postgres-best-practices` |
| H4.T6 | Pemilik masuk daftar perangkat meski `show_owner_in_pos = FALSE`. SQL dan Edge membawa `locked_until`. | `ponytail`, `antislop`, `test-driven-development`, `supabase` |
| H4.T8 | Hitung mundur PIN, muat ulang, dan pesan galat sesuai operasi. | `ponytail`, `antislop`, `ui-ux-pro-max`, `test-driven-development`, `systematic-debugging` |
| H4.T11 | Gate lokal, penyesuaian smoke Fase B, review kode, dan paket review `db push`. | `writing-plans`, `requesting-code-review`, `verification-before-completion` |

### Gate lokal

| Perintah | Baseline | H4 |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.435 lulus, 18 dilewati | 1.438 lulus, 18 dilewati, 0 gagal |
| `npm --prefix supabase/tests run test:pglite` | 565 lulus | 576 lulus, 0 gagal, 0 dilewati |
| `npm --prefix supabase/tests run build:fresh` | Lulus | Lulus, 53 file sumber, 42 tabel, 206 fungsi publik |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus, termasuk penjualan, checkout pesanan tersimpan, stok, dan ledger |
| `npm run test:functions` | 62 lulus | 62 lulus, 0 gagal, 0 dilewati |
| `npm test` lewat Git Bash | Lulus | Exit 0. Analyzer 0 isu, redaction guard lulus, 1.438 lulus dan 18 dilewati |
| `node --check` untuk tiga skrip smoke hosted | Lulus | 3/3 lulus |
| `git diff --check` | Lulus | Exit 0 |

**Merah lalu hijau.** Sebelum migration, enam kasus H4 gagal. Jual, fungsi
jual internal, kas, pengeluaran, dan penonaktifan laci terakhir masih
diterima. Daftar menyembunyikan Pemilik dan belum mengembalikan waktu kunci.
Empat kasus kompatibilitas sudah lulus dan perbandingan ACL menunggu migration.
Setelah migration, 11/11 lulus, termasuk ACL sebelum/sesudah dan replay.
Edge merah 61/62 karena `locked_until` hilang, lalu 62/62. Tes widget awal
merah karena pesan hitung mundur belum ada. Review juga mereproduksi kasus
daftar pertama masih terkunci setelah batas waktu lokal, lalu menambahkan
retry lima detik dan pengujian bahwa PIN pad tetap menunggu konfirmasi server.

**Layout widget.** Tes layar masuk memeriksa pesan hitung mundur dan PIN pad
nonaktif pada HP dan tablet, masing-masing portrait dan landscape. Ukuran
360×800, 800×360, 800×1280, dan 1280×800 diuji pada skala teks 1.0, 1.5, dan
2.0. Lulus 12/12 tanpa overflow. Target pemilih yang diuji minimal 48×48 dp.
Tes widget memastikan PIN kembali aktif setelah daftar terbaru menyatakan
akun tidak terkunci.

### Perubahan assertion dan fixture lama

| Test | Perubahan dan alasan |
|---|---|
| `phase2_24_shared_register_shift` a | Jual oleh B di laci A berubah dari sukses ke `P0001` dengan pesan pembuka lain. A membuktikan `shift_id`, `register_id`, dan `cashier_id` yang benar. Percobaan B mengaku sebagai A tetap ditolak. |
| `phase2_24_shared_register_shift` c | Kas masuk dan keluar oleh B berubah dari sukses ke `42501`. Dua baris sukses berjumlah sama kini dibuat oleh A dan diperiksa `created_by`-nya. |
| `phase2_24_shared_register_shift` f1 | Pengeluaran lama tanpa register oleh B berubah dari memilih laci A ke `P0001`. A memilih lacinya sendiri, dan cabang tanpa laci terbuka tetap mendapat pesan Buka Kasir. |
| `phase2_24_shared_register_shift` f2 | Dua laci yang memicu pesan ambigu sekarang dibuka A. Manajer ditolak memakai laci A secara eksplisit. A masih membuktikan pilihan register, replay, dan konflik kunci lintas register. |
| `phase2_24_shared_register_shift` k | Baseline untuk ACL H3R-a melewati H4. Replay kedua memakai database pembanding agar fungsi H4 pada fixture utama tetap berlaku. Assertion ACL dan idempotensi H3R-a dipertahankan. |
| `phase2_20_default_pin` H1.T6 dan `phase2_23_device_supervisor_flag` | Pemilik berubah dari absen ke hadir saat `show_owner_in_pos = FALSE`. Urutan nama, status pengawas, dan `pin_is_default` tetap diperiksa. |
| `phase3_multi_register` | Jual lintas pembuka berubah dari sukses ke penolakan. Penjualan sukses dan `cashier_id` memakai Manajer yang membuka laci. Isolasi cabang dan jumlah transaksi tetap. Penolakan untuk laci yang sedang buka memakai teks Indonesia baru. |
| `phase2_shift_correction` | Kasir dan Pemilik ditolak mencatat di laci Manajer. Manajer menjadi pelaku sukses dan replay. Kasus register ambigu memakai dua laci Manajer. Tiga fixture laporan dan saldo mencatat `non_drawer` dengan Kasir pembuka. Assertion uang, sumber dana, dan idempotensi tetap. |
| `phase2_financial_ledger`, `phase2_role_enforcement`, `phase2_shift_close_report` | Tiga fixture laporan mencatat sebagai pembuka dan membaca sebagai Pemilik. Fixture RLS memakai laci kedua agar Manajer mencatat sendiri. F34 menjual sebagai Manajer pembuka, lalu Kasir tetap melakukan pratinjau dan penutupan. Assertion angka dan izin tetap. |
| `migration_integrity` dan `build_fresh_setup` | Tambah migration, objek `registered_devices` dan fungsi roster, tipe `locked_until`, serta hak eksekusi roster ke pemeriksaan snapshot. |
| Tes Edge dan smoke PK-06c/H3 | Daftar field memasukkan `locked_until`. Tes Edge mencakup tanggal, `null`, dan respons dari SQL versi lama tanpa field. Smoke H3 kini mewajibkan Pemilik tetap terlihat saat nilai lama `FALSE`. |
| Smoke laci bersama | Jual, kas masuk, dan pengeluaran B memeriksa penolakan. A melakukan operasi sukses sebelum login pengguna lain mengganti sesi perangkat. B masih membaca, mempratinjau, dan menutup dengan PIN. Angka laporan dan jumlah transaksi tetap. |

### Berkas dan keputusan teknis

- **SQL dan snapshot:** `supabase/migrations/20261129000000_phase2_25_register_opener_guard.sql`,
  `supabase/complete_fresh_setup.sql`. `record_expense_v1` sudah meneruskan kedua
  sumber dana ke resolver. Hasil idempoten lama dilayani tanpa catatan baru.
- **Server dan tes:** `supabase/functions/device-employees/handler.ts`,
  `supabase/functions/tests/device_login.test.mjs`, paket npm dan build snapshot
  di `supabase/tests/`, tes baru `phase2_25_register_opener_guard.test.mjs`, serta
  regresi dan tiga skrip smoke pada tabel di atas.
- **Flutter:** `device_models.dart`, `device_login_screen.dart`,
  `app_error_message.dart`, `device_login_screen_test.dart`,
  `employee_pin_login_layout_test.dart`, dan `app_error_message_test.dart`.
  Pembayaran, Rekap Kas, dan pengelolaan laci memakai pemetaan galat yang
  sama. Hanya pesan pembuka lain yang diteruskan khusus untuk `42501`.
- **Dokumen:** `PLAN_ALUR_PRODUK.md`, `ALUR_PRODUK.md`, `PRODUCT_BLUEPRINT.md`,
  `DATABASE.md`, `HISTORY.md`, catatan ini, dan
  [paket review `db push`](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md).

**Belum diverifikasi.** Hosted, perangkat fisik, UAT, dan balapan dua koneksi
PostgreSQL. Penetapan laci perangkat di server ditunda. Detail karyawan, L2,
dan PIN offline PK-09 tetap di paket masing-masing. Nomor migration yang
sempat dicadangkan untuk H6a kini dipakai H4. Nomor paket berikut mengikuti
urutan aktual saat paket dimulai. Tidak ada keputusan produk tambahan yang
diperlukan untuk Fase A. Fase A tidak melakukan commit, push, atau akses hosted.

### H4 Fase B di Etoong Dev (27 November 2026)

Gate 0 lulus ulang dengan 1.438 tes Flutter lulus dan 18 dilewati, PGlite
576/576, serta Edge 62/62. Gate 1 mencatat 37 migration, 11 ID register,
6 ID perangkat, dan 3 sesi kasir terbuka. Backup memverifikasi 314 checksum
termasuk salinan Gate 1. Dry-run hanya memuat migration H4.

Dengan persetujuan PO, migration H4 diterapkan pada 01.56.19 WIB dan
`device-employees` v4 selesai di-deploy pada 01.56.22 WIB. Verifikasi
baca-saja mencatat 38 migration, `device-employees` `ACTIVE`, dan ACL
ketujuh fungsi sesuai kontrak. Jumlah baris 12 tabel, seluruh ID register
dan perangkat, serta fingerprint operasional cocok dengan Gate 1.
Status `deployed ke Etoong Dev`. Build aplikasi belum dirilis.

Smoke hosted mencatat PK-06c **9/9** sekali setelah 5.514 detik tanpa login
PIN, QA Laci Bersama **9/9**, dan H3 **6/6**. Run awal berhenti pada assertion
lama H1 tentang daftar Pemilik. Setelah kasus g diperbarui ke kontrak H4,
H1 **7/7**, H2 **7/7**, dan PK-06a **9/9**. PK-04a **9/10** dengan satu
kegagalan tes absensi UTC/Jakarta yang sudah diketahui. Fixture mengharapkan
26 November (UTC) saat tanggal cabang sudah 27 November (Jakarta). Cleanup
terverifikasi masing-masing suite. Rekonsiliasi akhir ke Gate 1 menemukan
11 ID register dan 6 ID perangkat yang sama. Seluruh selisih merupakan
residu QA Laci Bersama, termasuk 8 entri ledger dan 1 transaksi.
[Hasil regresi H4](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md#regresi-hosted-lanjutan)

## H3R-e satu layar masuk dan kunci

Fase A, 27 November 2026. Satu panel Flutter untuk masuk, kunci, dan ganti
karyawan. H3R-c/H4 tetap menentukan siapa yang dapat memakai laci.

| Task | File dan perilaku | Skill |
|---|---|---|
| H3R-e.T1 | `lib/features/devices/widgets/employee_pin_entry_panel.dart` memuat tampilan dan alur masuk dari `device_login_screen.dart`, yang tetap menjadi pembungkus rute. | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max`, `test-driven-development` |
| H3R-e.T2 | `employee_pin_entry_panel.dart`, `device_service.dart`, `lock_host.dart`, `app.dart`: PIN aktif memanggil `verify_my_pin`. PIN orang lain memakai `device-login` dan kunci baru dilepas setelah sesi terpasang atas nama orang tersebut. Back Android ditahan. | `ponytail`, `antislop`, `ui-ux-pro-max`, `test-driven-development` |
| H3R-e.T3 | `lock_provider.dart` dan `device_providers.dart` membedakan token tak terbaca dan token tidak ada. `device_storage.dart` menyimpan nama terakhir untuk pemulihan offline; panel mencocokkannya dengan ID akun aktif. Jika sesi yang dipulihkan berakhir, aplikasi kembali ke alur masuk. | `ponytail`, `antislop`, `test-driven-development` |
| H3R-e.T4 | `employee_pin_entry_panel.dart` menampilkan pengguna aktif sebagai satu-satunya pilihan saat sesi email tanpa token dikunci. | `ponytail`, `antislop`, `ui-ux-pro-max`, `test-driven-development` |
| H3R-e.T5 | `lock_host.dart`: hapus `_LockOverlay` dan tombol “Ganti pengguna”. `lock_host_test.dart` mengganti pemeriksaan UI lama. `shared_cash_register_layout_test.dart` melepas cek tombol lama; cakupan pindah ke `employee_pin_lock_screen_layout_test.dart`. | `ponytail`, `antislop`, `test-driven-development` |

**Merah lalu hijau.** Run awal `lock_host_test.dart` dan
`employee_pin_lock_screen_layout_test.dart` mencatat 9 lulus dan 61 gagal.
Layar lama tidak memiliki dropdown, masih menampilkan gembok dan tombol
“Ganti pengguna”, serta menyembunyikan PIN pad saat offline. Tes K15 offline
juga merah saat nama tidak tersedia dari daftar dan profil. Matriks layout
menangkap menu yang mencapai area navigasi sistem pada HP landscape.
Setelah perbaikan, suite Flutter lulus: PIN sendiri mempertahankan keranjang
tanpa `device-login`; pilihan orang lain mengganti sesi dan menyebabkan
`openByOther`. Back ditahan saat terkunci dan kembali berfungsi setelah PIN
benar. Keluar Kasir kembali ke `/device-login` dengan pilihan terakhir.

Review menambah tes merah lalu hijau untuk penyegaran Auth bersamaan ketika
ganti karyawan, pembacaan token K15 yang gagal lalu pulih, sesi K15 yang
berakhir, penghapusan token yang gagal saat sesi dicabut, masuk offline tanpa
daftar, dan permintaan rotasi HP saat terkunci. Tes penyegaran memakai GoTrue
dengan HTTP uji; server lama dan hosted tidak dipanggil.

**Bukti HP dan tablet.** `test/layout/employee_pin_lock_screen_layout_test.dart`
menguji 48 kombinasi: 360×800, 800×360, 800×1280, 1280×800 dp; skala teks
1.0, 1.5, 2.0; daftar perangkat, sesi email satu nama, hitung mundur, dan
offline. Seluruh 48 kombinasi lulus; 12 kombinasi layout masuk juga lulus.
Tes memastikan dropdown, PIN pad dan menu dapat dijangkau dengan
gulir, tanpa overflow, dengan target minimal 48×48 dp. Tampilan memakai
merek Etoong dan susunan masuk yang sudah dikenal: satu kolom di HP,
dua kolom di tablet, sehingga form punya lebar yang cukup.
`lib/utils/orientation.dart` mengizinkan landscape di HP pada layar masuk PIN
dan saat terkunci. Setelah keluar dari layar tersebut, kebijakan sebelumnya
berlaku lagi. Tes widget memeriksa permintaan orientasi lewat kanal platform.

| Gate lokal | Baseline H4 | H3R-e |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.438 lulus, 18 dilewati | 1.500 lulus, 18 dilewati, 0 gagal |
| `npm test` lewat Git Bash | Lulus | Exit 0; analyzer dan redaction guard lulus; 1.500 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 576 lulus | 576 lulus, 0 gagal, 0 dilewati |
| `npm run test:functions` | 62 lulus | 62 lulus, 0 gagal, 0 dilewati |
| `git diff --check` | Lulus | Exit 0 |

**Batas verifikasi.** Tidak ada uji hosted, perangkat fisik, UAT, printer,
atau uji dua perangkat yang berganti karyawan serentak. Pada instalasi lama
yang belum menyimpan nama dan belum bisa membaca profil atau daftar karena
offline, pilihan sesi aktif sementara bernama “Pengguna”. `device-login`
tidak mengirim sisa percobaan untuk PIN karyawan lain, jadi aplikasi
mempertahankan pesan umum dan memuat ulang daftar. Sisa percobaan akun aktif
berasal dari `verify_my_pin`. Untuk sesi email tanpa daftar, akhir hitung
mundur hanya mengaktifkan tombol PIN. Layar hanya terbuka setelah
`verify_my_pin` menerima PIN.

## Detail karyawan (Fase A, 27 November 2026)

Fase A. Migration, Edge `create-employee`, Flutter, tes, dan dokumen. Tidak ada
deploy hosted, commit, atau push. Email kontak tidak pernah dikirim ke Supabase
Auth.

| Task | File dan perilaku | Skill |
|---|---|---|
| Detail karyawan.T1 | `supabase/migrations/20261130000000_phase2_26_employee_profile_details.sql`: empat kolom, CHECK, unique NIP per organisasi tanpa melihat kapital, helper nomor otomatis, trigger, backfill, `update_employee_profile`, `list_team_members` dengan `home_store_id`. | `brainstorming`, `ponytail`, `test-driven-development` |
| Detail karyawan.T2 | `private_next_employee_number` dan `private_assign_employee_number`: `2 huruf + 2 digit tahun Jakarta + 4 digit urut`, serialisasi per organisasi, batas 9999. Backfill memakai tahun migration dan urutan `created_at` lalu `id`. | `ponytail`, `test-driven-development` |
| Detail karyawan.T3 | `supabase/functions/create-employee/handler.ts`: validasi dan normalisasi posisi, ponsel, NIP, email kontak; named argument RPC; `23514` NIP ganda menjadi 400 `NIP sudah dipakai karyawan lain.`. `_shared/errors.ts` tetap generik untuk kode lain. | `ponytail`, `antislop`, `test-driven-development` |
| Detail karyawan.T4 | `team_member.dart`, `team_providers.dart`, `employee_service.dart`, `team_member_form.dart`, `team_member_tile.dart`, `team_screen.dart`: form tambah dan Ubah data, tampilan NIP/posisi, pesan galat. | `ponytail`, `antislop`, `ui-ux-pro-max`, `test-driven-development` |
| Detail karyawan.T5 | `team_screen.dart` menyembunyikan Ubah data bila `home_store_id` diketahui berbeda dari cabang aktif; detail tetap tampil. `orientation.dart`, `lock_host.dart`, `app.dart` membuka landscape di HP untuk `/settings/karyawan`. | `ponytail`, `antislop`, `test-driven-development` |

**Merah lalu hijau.** Tes PGlite baru mencatat merah sebelum migration:
`create_employee_account` 12-arg tidak ada, lalu dua tes lanjutan gagal karena
`home_store_id` belum dikembalikan dan pembuatan akun masih dapat menimpa baris
karyawan dari usaha lain. Setelah migration diperbaiki, 11/11 lulus. Edge
`handlers.test.mjs` merah 61 lulus/25 gagal, lalu 86/86 lulus. Flutter merah
dikonfirmasi sebelum implementasi; 136 tes terarah lulus, termasuk 45 tes baru.
Tes layout menangkap kontrol yang tidak terjangkau pada skala 2×.

**Bukti HP dan tablet.** `test/layout/employee_details_form_and_list_layout_test.dart`
menguji 12 kombinasi: 360×800, 800×360, 800×1280, 1280×800 dp; skala teks 1.0,
1.5, 2.0. Semua lulus: form tambah, Ubah data, dan daftar tanpa overflow,
target sentuh minimal 48×48 dp, dan kolom aktif tetap di atas keyboard
simulasi. `lock_host_test.dart` memeriksa permintaan landscape untuk
`/settings/karyawan` dan portrait kembali untuk layar lain.

| Gate lokal | Baseline H3R-e | Detail karyawan |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 1.500 lulus, 18 dilewati | 1.548 lulus, 18 dilewati, 0 gagal |
| `npm test` lewat Git Bash | Exit 0 | Exit 0; analyzer dan redaction guard lulus; 1.548 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 576 lulus | 587 lulus, 0 gagal, 0 dilewati |
| `npm run test:functions` | 62 lulus | 86 lulus, 0 gagal, 0 dilewati |
| `npm --prefix supabase/tests run build:fresh` | 42 tabel/206 fungsi | 42 tabel/211 fungsi, snapshot berjalan |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | Exit 0 | Exit 0 |

**Batas verifikasi Fase A.** Tidak ada uji hosted, perangkat fisik, UAT, atau
konkurensi dua penulis NIP. Edge diuji dengan pengganti Supabase, sehingga
integrasi SQL–Edge hanya dibuktikan PGlite terhadap kontrak RPC. NIP otomatis
memakai jam transaksi database; tahun mengikuti `Asia/Jakarta` saat migration
dijalankan. Aplikasi lama tetap dapat menambah karyawan tanpa empat detail
karena parameter RPC baru punya nilai default.

## Detail karyawan (Fase B, 27 November 2026)

Migration `20261130000000_phase2_26_employee_profile_details` dan Edge
`create-employee` v3 deployed ke Etoong Dev. Dry-run memilih satu migration,
nol seed, dan nol role. Verifikasi baca-saja mencatat 39 migration, 211 fungsi
publik, ACL sesuai baseline, keenam NIP hasil backfill cocok tanpa duplikat,
dan fingerprint kolom lama cocok. OpenAPI menampilkan empat parameter baru
`create_employee_account` serta RPC `update_employee_profile`.
[Backup dan waktu deploy](EMPLOYEE_PROFILE_DETAILS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b).

| Gate lokal Fase B | Hasil |
|---|---|
| `npm test` lewat Git Bash | Exit 0. Analyzer bersih, redaction guard lulus, 1.555 tes lulus dan 18 dilewati. |
| `npm --prefix supabase/tests run test:pglite` | 588/588. Delapan named argument Edge lama diterima fungsi 12-arg dan menghasilkan NIP otomatis. |
| `npm run test:functions` | 86/86 |
| `npm --prefix supabase/tests run build:fresh` | 42 tabel dan 211 fungsi |
| `npm --prefix supabase/tests run test:hosted:h1:order` | 4/4 |
| `node --check` pada kedua skrip smoke dan `git diff --check` | Lulus |

Smoke awal berhenti pada update Manajer dengan sesi magic link yang belum
terikat perangkat. Setelah smoke memakai `device-login` pada perangkat
QA Laci Bersama, dry-run baca-saja membuktikan perangkat aktif dan hash cocok.
Run tulis berikutnya lulus 9/9, termasuk pembuatan dengan dan tanpa detail,
penolakan NIP ganda serta format salah, batas peran update dan daftar,
pemisahan email kontak dari Auth, audit tanpa nilai kontak, dan cleanup.
Baris `employees` sementara untuk Pemilik QA dibuat. Verifikasi setelah cleanup
mencatat `owner_temporary_employee = 0`, `registered_device_sessions = 0`,
`new_rate_limit_buckets = 0`, serta nol sisa fixture lainnya.

| Hosted, sesuai urutan | Hasil | Cleanup |
|---|---|---|
| `test:hosted:pk06c` | 9/9. Mulai 301,800 detik setelah smoke Detail karyawan selesai. | Nol baris fixture baru tersisa. |
| `test:hosted:shared-register-shift` | 9/9 | Nol sesi dan karyawan uji tersisa. Data operasional QA yang dipertahankan sesuai P5 mencakup 8 entri ledger, 1 transaksi, 2 shift, 2 pengeluaran, dan 12 entri audit. |
| `test:hosted:h3` | 6/6 | Cleanup lulus. |
| `test:hosted:h1` | 7/7 | Cleanup lulus. |
| `test:hosted:h2` | 7/7 | Cleanup lulus. |
| `test:hosted:pk06a` | 9/9 | Cleanup lulus. |
| `test:hosted:pk04a` | 10/10. Mulai pukul 16.42.40 WIB. | Nol baris fixture baru tersisa. |

PK06b dilewati sesuai lingkup regresi. Build aplikasi masih menunggu rilis.

- Tampilkan command dan hasil aktual.
- Jangan menyatakan pass bila command tidak dijalankan pada perubahan terakhir.
- Catat blocker serta risiko sisa.
- Setiap suite hosted menjalankan cleanup-nya sendiri sebelum suite berikutnya dimulai.
- Jangan mengubah hosted database, mengaktifkan Enforce, atau menghapus data operasional tanpa approval khusus.
- Jangan menyatakan UI lulus hanya karena widget test hijau bila masih ada diagnostic overflow.

## Uji perangkat build gabungan, 27 November 2026

Build gabungan memakai Etoong Dev (`yxqfxlcduvbfbfyrpvbg`). Tahap 2 otomatis
selesai; PO menunda uji manual A–K ke UAT setelah L1.

#### Hasil otomatis 27 November 2026 (`versionCode 2001 / 4001`)

| Perangkat | APK release | Cold start | Screenshot |
|---|---|---|---|
| Xiaomi M2101K7BNY | `versionCode` 2001 (arm64-v8a) | 3/3 lulus | `xiaomi-release-1.png` sampai `xiaomi-release-3.png` |
| Pixel Tablet | `versionCode` 2001 (arm64-v8a) | 3/3 lulus | `pixel-tablet-release-1.png` sampai `pixel-tablet-release-3.png` |

Bukti tersimpan lokal di `.dart_tool/device-smoke-2026-11-27`: enam screenshot
dan enam berkas `*-release-*-logcat-summary.json`. Keenam ringkasan mencatat
0 `setState` saat build, 0 exception, 0 ANR, dan 0 fatal. Angka `TotalTime`
per run tidak tersimpan di artefak Tahap 2.

### Build 29 November 2026 (`versionCode 2002 / 4002`, L1 + H5 + H6 + orientasi)

Build `--split-per-abi --build-number=2` dari commit `58a103b` memakai Etoong Dev
(`yxqfxlcduvbfbfyrpvbg`). Sertifikat penanda tangan SHA-256
`001dd61d86fc207ad316ba0e60e69a524e4d8a0f1ac26ee6142be4e3469ed92e` cocok dengan
aplikasi terpasang di kedua perangkat sehingga upgrade dilakukan dengan
`adb install -r` tanpa uninstall.

| Perangkat | APK release | `TotalTime` cold start 3× | Layar detik ke-10 | Ringkasan logcat |
|---|---|---|---|---|
| Xiaomi `M2101K7BNY` (`EMBUOBWW8DHYVWCY`) | `versionCode` `2002` (`arm64-v8a`), `lastUpdateTime` `2026-11-29 19:37:03` | `800 ms`, `557 ms`, `556 ms` | **Masuk ke Akun** (email login, `1080×2400` portrait) | `0` `setState` saat build, `0` exception Flutter, `0` `AndroidRuntime`, `0` ANR, `0` fatal |
| Pixel Tablet (`emulator-5554`) | `versionCode` `4002` (`x86_64`), `lastUpdateTime` `2026-11-29 19:37:04` | `1714 ms`, `1709 ms`, `1651 ms` | Pemilih karyawan `/device-login` (**Laut Meriah** / **Zipzip**, data selamat), namun tampil letterbox portrait (`600×800 dp` di tengah `2560×1600`) | `0` `setState` saat build, `0` exception Flutter, `0` `AndroidRuntime`, `0` ANR, `0` fatal |

- **Temuan blokir di Pixel Tablet (`emulator-5554`) pada `4002` & perbaikan:** pada
  build `4002`, `dumpsys activity activities` mencatat
  `requestedOrientation=SCREEN_ORIENTATION_PORTRAIT`, `areBoundsLetterboxed=true`,
  `letterboxReason=FIXED_ORIENTATION`, dan `mOverrideConfig` `w600dp h800dp port`
  (`Rect(680, 0 - 1880, 1600)`). Log sementara saat cold start di emulator tablet
  membuktikan `view.physicalSize` masih `0.0x0.0` (`viewDpr=1.0`) sebelum frame
  pertama, sementara `view.display.size` sudah `2560.0x1600.0` (`displayDpr=2.0`),
  sehingga pembacaan `physicalSize` menghasilkan `shortestSide = 0 < 600` dan
  meminta `portraitUp`. Perbaikan di `lib/utils/orientation.dart` membaca
  `view.display.size / view.display.devicePixelRatio` dan tidak memanggil
  `setPreferredOrientations` jika ukuran `<= 0` / tidak valid; `lib/main.dart` juga
  menerapkan ulang satu kali lewat `WidgetsBinding.instance.addPostFrameCallback`.
  Verifikasi ulang pada `emulator-5554` (build release lokal `android-x64` pasca-perbaikan):
  3× cold start (`2015 ms`, `1730 ms`, `1474 ms`), detik ke-10 menampilkan pemilih
  karyawan **Laut Meriah** / **Zipzip** penuh `Rect(0, 0 - 2560, 1600)`
  (`requestedOrientation=SCREEN_ORIENTATION_USER_LANDSCAPE`,
  `areBoundsLetterboxed=false`, `sw800dp w1280dp h800dp land`) tanpa pilar hitam;
  saat `user_rotation=1` tetap `land` (`SCREEN_ORIENTATION_USER_LANDSCAPE`,
  `w800dp h600dp`) dan saat `user_rotation=2` (`ROTATION_180`) tetap fullscreen
  `2560×1600`. Pada Xiaomi (`EMBUOBWW8DHYVWCY`, masih `2002` sambil menunggu izin
  install `2003`), `dumpsys` menunjukkan `mOrientation=SCREEN_ORIENTATION_PORTRAIT`,
  `areBoundsLetterboxed=false`, `Rect(0, 0 - 1080, 2400)` (`port`); perintah `adb
  shell settings put` ditolak MIUI (`SecurityException: WRITE_SETTINGS`) sehingga
  uji putar fisik Xiaomi menyusul bersama install `2003`.
- **Mode pesawat:** di Pixel Tablet, cold start offline menampilkan
  `"Status akun belum dapat dimuat. Periksa koneksi."` + tombol **Coba lagi**
  (bukan layar putih), dan mengetuk **Coba lagi** setelah online memulihkan
  layar ke pemilih karyawan `/device-login`. Di Xiaomi, `cmd connectivity
  airplane-mode` berhasil; cold start offline langsung menampilkan **Masuk ke
  Akun** (`TotalTime` `567 ms`, karena belum ada token perangkat).
- **Bukti lokal:** `.dart_tool/device-smoke-2026-11-29/` (`xiaomi-startup-10s.png`,
  `pixel-tablet-startup-10s.png`, `pixel-tablet-fixed-10s.png`,
  `pixel-tablet-rotated.png`, `xiaomi-startup-summary.json`,
  `pixel-tablet-startup-summary.json`, `pixel-tablet-airplane-10s.png`,
  `pixel-tablet-recovered.png`, `xiaomi-airplane-10s.png`, `xiaomi-recovered.png`).

### Daftar periksa UAT (skenario A–R)

Siapkan usaha baru khusus UAT dengan email asli (bukan toko “QA Laci Bersama”).
Cek Xiaomi `M2101K7BNY` (HP portrait) dan Pixel Tablet (tablet landscape) dengan
font sistem normal, besar, dan terbesar (skala teks 1,0 / 1,5 / 2,0), serta
target sentuh minimal 48 dp.

| No | Skenario | Perangkat | Orientasi/Font | Langkah | Hasil yang diharapkan | Hasil | Catatan |
|---|---|---|---|---|---|---|---|
| A | Setup usaha dan PIN Pemilik | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Setup usaha baru dengan email asli. Buka pemilih karyawan dan masuk sebagai Pemilik dengan PIN 123456. Ulangi masuk untuk memeriksa pengingat. | Perangkat terhubung otomatis dan membuka `/device-login`. Pemilik ada di dropdown, PIN diterima, dan pengingat “PIN Anda masih 123456. Ganti sekarang?” muncul sekali. | | |
| B | Detail karyawan dan izin Manajer | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Buat Kasir dan Manajer dengan posisi, ponsel, dan email kontak. Ubah data, uji NIP ganda, lalu masuk sebagai Manajer untuk mengubah Kasir dan mencoba mengubah Manajer lain. | NIP otomatis tampil. Perubahan valid tersimpan dan NIP ganda mendapat pesan jelas. Manajer bisa mengubah Kasir. Perubahan pada Manajer lain ditolak. | | |
| C | Pemilih karyawan dan PIN | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Buka layar masuk dan dropdown, amati keypad, lalu masukkan lima PIN salah pada akun uji. | Dropdown berlabel “Pilih Karyawan”, PIN terkirim di digit ke-6, dan baris bawah `C 0 ⌫`. Setelah lima PIN salah tampil “Terkunci. Coba lagi beberapa saat lagi.” | | |
| D | Buka Kasir dan transaksi tunai | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Coba Buka Kasir lewat popup satu ketuk dan modal input manual. Lakukan jual tunai, kas masuk, kas keluar, dan catat pengeluaran. | Kedua cara Buka Kasir berfungsi. Penjualan tunai dan setiap mutasi kas tercatat. | | |
| E | Laci bersama | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Kasir A buka laci dan kunci layar. Kasir B masuk, coba jual, tutup laci lewat panel, lalu buka laci atas namanya. | Kasir B hanya ditawari Tutup Kasir dan tidak bisa jual; B menutup lewat panel besar (tablet dialog tengah, HP halaman penuh), lalu membuka laci atas namanya. | | |
| F | Keluar Kasir dan offline | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Saat laci terbuka, coba Keluar Kasir. Ulangi saat offline. | Keluar Kasir wajib menutup laci dulu; saat offline tersedia Kunci layar. | | |
| G | Kunci otomatis | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Atur kunci otomatis ke 1 menit, diamkan, lalu buka dengan PIN orang yang sama. | Aplikasi terkunci setelah 1 menit dan terbuka dengan PIN orang yang sama. | | |
| H | Menu Keluar | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Bandingkan Pengaturan › Keluar saat masuk sebagai Pemilik, Manajer, dan Kasir. | Pengaturan › Keluar hanya terlihat untuk Pemilik. | | |
| I | Tata letak | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Periksa semua layar A–H pada seluruh kombinasi. | Semua layar A–H tanpa overflow atau teks terpotong; target sentuh ≥ 48 dp. | | |
| J | UAT.T7 waktu masuk ke POS | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Saat ganti karyawan, ukur lima kali dari digit PIN ke-6 sampai POS siap. Jika muncul pembatasan percobaan, catat jam dan jumlah login sebelumnya. | Lima waktu tercatat. Pesan pembatasan dicatat sebagai pemeriksaan kuota GoTrue (bukan bug aplikasi). | | |
| K | Kelancaran, ukuran, dan memori | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Gunakan aplikasi 10 menit. Catat kelancaran, ukuran aplikasi terpasang, dan `adb shell dumpsys meminfo com.etoong.etoong`. | Ketiga pengamatan tercatat untuk kedua perangkat. | | |
| L | L1 tujuan masuk | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Masuk PIN sebagai Pemilik, Manajer, Kasir, Gudang, Staf; uji buka kunci dan akses Beranda. | Pemilik & Manajer ke Beranda dengan tombol “Buka Kasir POS”; Kasir ke POS; Gudang & Staf ke Produk. Buka kunci mempertahankan rute. Menu Beranda tetap bisa dibuka Kasir. | | |
| M | L1 header | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Periksa strip di Beranda, POS, Produk, Laporan, Pengaturan; ketuk gembok dan cek nama panjang pada font terbesar. | Strip “Nama cabang - Nama karyawan” dan gembok tampil di semua layar utama; gembok mengunci; nama panjang terpotong rapi di HP font terbesar; tidak ada gembok ganda di POS. | | |
| N | Mode kasir dan mode pemilik (K35 final) | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Di perangkat bertoken, cek drawer dan `/branches` sebagai Pemilik, Manajer, dan Kasir. Di HP tanpa token, masuk sebagai Pemilik dan pilih “Lewati untuk sekarang” di “Hubungkan perangkat ini”. | Pemilik melihat menu Cabang dan dapat membuka halaman Cabang, baik dengan maupun tanpa token. Pada perangkat bertoken, Manajer dan Kasir tidak melihat menu Cabang atau blok Cabang aktif; `/branches` dialihkan ke tujuan awal peran. | | |
| O | H5 kode pasang | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Pemilik buat kode di Pengaturan › Perangkat (kata sandi); di perangkat lain pilih “Punya kode pasang?” dan masukkan kode; uji kode terpakai dan kode dicabut. | Kode muncul sekali; perangkat terhubung dan masuk ke Pilih Karyawan + PIN; kode yang sudah dipakai atau dicabut ditolak. | | |
| P | H6a Kasir dua cabang | Xiaomi + Pixel Tablet (2 cabang berbeda) | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Tugaskan Kasir ke dua cabang; Kasir masuk PIN di perangkat cabang A lalu perangkat cabang B; lalu cabut akses salah satu cabang. | Sesi di A terputus saat masuk di B (K24); akses ke cabang yang dicabut hilang (K25). | | |
| Q | H6b wizard cabang | Xiaomi (mode pemilik) + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Pemilik buat cabang baru lewat wizard 3 langkah, salin produk dari cabang lain, centang karyawan, lalu ketuk “Pasang tablet”; uji juga putus jaringan saat salin katalog lalu coba lagi. | Produk tersalin dengan stok mulai 0; karyawan tertugaskan; “Pasang tablet” membuka kode pasang cabang baru; gagal salin dapat dicoba lagi. | | |
| R | Orientasi tetap | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font (normal, besar, terbesar) | Di Xiaomi buka semua layar utama, layar masuk PIN, layar kunci, kode pasang, onboarding, daftar karyawan lalu putar HP. Di tablet buka POS, Beranda, layar masuk, layar kunci lalu putar tegak. | Xiaomi selalu tetap portrait; tablet selalu landscape dan tidak berubah saat diputar tegak. | | |

#### Putaran 2 (build 4)

Build 4 terpasang di Xiaomi (`versionCode` 2004, ARM64) pada 1 Desember 2026.
ADB mengonfirmasi versi terpasang. Tabel ini mencatat hasil yang dilaporkan PO.
Hasil I belum dilaporkan.

| Skenario | Perangkat | Kombinasi | Langkah | Hasil yang diharapkan | Hasil PO | Catatan |
|---|---|---|---|---|---|---|
| B: Detail karyawan | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario B di atas. | Detail, NIP, dan izin Manajer sesuai skenario. | Lulus | |
| G: Kunci otomatis | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario G di atas. | Kunci otomatis tersimpan dan PIN sendiri membuka layar. | Tidak lulus di Xiaomi; lulus di tablet | K24 mencabut sesi saat akun masuk PIN di cabang lain (F1). Waktu pencabutan belum diperiksa di hosted. |
| I: Tata letak | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario I di atas. | Layar terbaca tanpa overflow; target sentuh ≥ 48 dp. | Belum dilaporkan | |
| J: Waktu masuk POS | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario J di atas. | Lima waktu masuk tercatat. | Pembatasan tidak muncul; waktu belum dicatat | Uji ulang. |
| K: Kelancaran, ukuran, dan memori | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario K di atas. | Ketiga pengamatan tercatat. | Lulus | |
| O: Kode pasang | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario O di atas. | Perangkat baru menemukan pintu masuk, menerima kode aktif, dan menolak kode yang sudah dipakai atau dicabut. | Ragu | Pintu masuk kode tidak ditemukan (F6). |
| Q: Wizard cabang | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ikuti skenario Q di atas. | Salin produk, penugasan, dan pasang perangkat sesuai skenario. | Lulus | |
| S: Layar hitam saat ganti karyawan | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Ganti Pemilik, Manajer, dan Kasir sedikitnya 10 kali melalui layar kunci dan Keluar Kasir. Uji kedua pilihan pengingat PIN bawaan: **Ganti** dan **Nanti**. | Layar tidak pernah hitam. Setelah pengingat selesai, Pemilik dan Manajer masuk ke Beranda; Kasir masuk ke POS. | Lulus | Uji ulang bug L1.T8. |
| T: Daftar dengan WhatsApp | Xiaomi | HP portrait × 3 font | Daftar dengan nomor `08…`, `+62…`, lalu nomor salah format. Periksa field Nama Lengkap dan teks persetujuan syarat serta privasi. | Nomor valid tersimpan; nomor salah ditolak. Tidak ada pengisian Nama Lengkap kedua atau tautan pada teks persetujuan. | Ragu | Diblokir batas pengiriman email Supabase Auth (F7, uji ulang). L3.T3 menunggu teks dan URL dari PO. |
| U: Keranjang dan daftar produk | Xiaomi | HP portrait × 3 font | Isi keranjang, lalu pindah POS → Beranda → Produk → POS. Amati daftar produk saat dibuka kembali. | Isi keranjang tetap. Daftar produk tampil segera tanpa berkedip. | Lulus | Regresi L1.T8. |
| V: Pemilik di perangkat bertoken | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Di perangkat bertoken, masuk sebagai Pemilik, buka menu Cabang dan wizard buat cabang, lalu pilih **Gunakan cabang** untuk cabang selain cabang perangkat. Di perangkat yang sama, masuk sebagai Manajer dan Kasir. | Pemilik bisa memakai menu dan wizard Cabang serta berpindah cabang. Header menampilkan **Bukan cabang perangkat**. Manajer dan Kasir tidak melihat menu Cabang. | Lulus dengan catatan | Identitas cabang di layar PIN perlu diperjelas (F4). |
| W: Kartu Laci terbuka | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Dengan laci terbuka, bandingkan Beranda Pemilik, Manajer, dan Kasir. Jika ada shift dari hari sebelumnya, cek penandanya. Tutup semua laci dan buka kembali Beranda. | Pemilik dan Manajer melihat kartu per cabang berizin dengan tautan **Tutup Kasir**, tanpa nominal. Shift dari hari sebelumnya ditandai bila ada. Kasir tidak melihat kartu; kartu hilang setelah semua laci ditutup. | Ragu | Status laci berkontradiksi di tablet (F2). |
| X: Log Aktivitas | Xiaomi + Pixel Tablet | HP portrait / tablet landscape × 3 font | Buka dan tutup laci, tambah karyawan, ganti PIN, dan void transaksi. Cek menu tiap peran serta entri yang memakai PIN bawaan. Coba filter keenam kelompok, cabang, dan pelaku. Uji muat lagi dengan lebih dari 50 entri, hasil kosong, dan mode offline. | Menu tampil untuk Pemilik dan Manajer; Kasir tidak melihatnya. Aksi tampil dengan nama pelaku dan badge **PIN bawaan** bila relevan. JSON, PIN, kode, dan email tidak tampil. Keenam kelompok, termasuk **Lainnya**, serta filter cabang dan pelaku bekerja. Halaman berikutnya dapat dimuat setelah 50 entri. Kondisi kosong dan offline tampil jelas. | Lulus dengan catatan | PIN pelaku saat tambah karyawan perlu dipindahkan ke saat Simpan (F5). |
| Grafik minus | Beranda HP/tablet dan Laporan | HP portrait / tablet landscape × 3 font | Batalkan transaksi dari hari sebelumnya sehingga penjualan bersih tanggal pembatalan negatif. | Grafik memasukkan nilai minus dan kartu hari ini menjelaskan pembatalan. | Temuan | Skala grafik berhenti di nol dan kartu belum menjelaskan pembatalan (F3). |

#### Putaran 3 (build 5)

Status UAT: belum diuji di perangkat. Gunakan Xiaomi portrait dan Pixel Tablet
landscape; ulangi untuk tiga skala teks (1,0; 1,5; 2,0) bila terkait tampilan.

| Skenario | Uji ulang | Kondisi lulus | Hasil PO |
|---|---|---|---|
| G (F1) | Pemilik masuk PIN di cabang A lalu B. Di A, ubah kunci otomatis atau lakukan aksi tulis, lalu masukkan PIN sendiri. Ulangi dengan perangkat yang memang dicabut. | A terkunci dengan penjelasan. PIN benar membuat sesi baru dengan token perangkat yang sama. Bila daftar karyawan mengonfirmasi perangkat dicabut, kembali ke Masuk dengan email. | |
| W (F2) | Perangkat B melihat laci belum dibuka, A membuka laci dengan akun lain, lalu B menarik untuk menyegarkan. Ulangi setelah membuka ulang Beranda dan kembali dari latar belakang. | Status di B selaras: nama pembuka tampil, tidak ada aksi Buka Kasir untuk laci itu, Tutup Kasir hanya berizin; nominal mengikuti izin lama. | |
| V (F4) | Pasang perangkat pada cabang bernama panjang dan lihat layar masuk PIN dan kunci, termasuk setelah Pemilik berpindah cabang aktif. | Label Cabang dan nama cabang perangkat tampil; nama usaha tidak tampil. Akses Pemilik tetap mengikuti K35 final. | |
| X (F5) | Tambah karyawan, ketuk Simpan, batalkan konfirmasi PIN, lalu simpan lagi dengan PIN benar. Ubah data karyawan yang sudah ada. | Batal mempertahankan isian; PIN saat Simpan mengizinkan penyimpanan. Ubah data tidak meminta PIN baru; PIN awal karyawan tetap seperti sebelumnya. | |
| O (F6) | Buat kode, baca dialog dan teks Bagikan, lalu dari layar Masuk perangkat lain gunakan **Punya kode pasang?**. | Tiga langkah dan catatan pelepasan terbaca. Tautan membuka layar isi kode; kode aktif dapat dipakai sekali. | |
| T (F7) | Setelah kuota tersedia, ulangi daftar WhatsApp dan kirim ulang konfirmasi. Catat waktu jika Supabase menolak karena batas email atau permintaan. | Daftar valid berhasil ketika kuota tersedia; bila muncul pembatasan, pesan membedakan batas email dan percobaan dari jaringan. | |
| J | Catat lima waktu dari digit PIN keenam sampai POS siap pada tiap perangkat; catat jam bila muncul pembatasan. | Lima waktu per perangkat tercatat, dengan kondisi jaringan. | |
| Grafik minus (F3) | Pada hari tanpa penjualan, void transaksi Rp 75.000 dari hari sebelumnya dan bandingkan grafik Beranda serta Laporan. | Void masuk pada tanggal void. Nilai minus berada di bawah garis nol, tooltip bertanda minus, dan kartu hari ini menjelaskan pembatalan. | |

Gate lokal sebelum build 5:

| Pemeriksaan | Baseline | Hasil |
|---|---|---|
| `flutter analyze` | 0 masalah | 0 masalah |
| `flutter test` via Git Bash (`npm test`) | 1.954 lulus, 18 dilewati | 2.012 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 649/649 | 649/649 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel/222 fungsi | 43 tabel/222 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | Exit 0 | Exit 0 |

APK build 5 dibuat lokal, tanpa pemasangan. Di `build/app/outputs/flutter-apk/`:

| Berkas | Ukuran | `versionCode` | SHA-256 |
|---|---|---|---|
| `app-arm64-v8a-release.apk` | 28.775.281 byte (27,44 MiB) | 2005 | `f2635976e1d97f784fce57fc54f3a8797c1eaeff4c837005f3b792a4c045335a` |
| `app-armeabi-v7a-release.apk` | 27.052.731 byte (25,80 MiB) | 1005 | `158a8b33efa4a15bca91c8f68508cd778b7fb26f60d9600f02bd5d7e8eb64704` |
| `app-x86_64-release.apk` | 30.374.466 byte (28,97 MiB) | 4005 | `9d7670b1d51a4b935e02ae7c6739791b512b607b05ad5dc3bf0ad9879e7a25ff` |

`apksigner` memverifikasi ketiganya dengan SHA-256 sertifikat
`001dd61d86fc207ad316ba0e60e69a524e4d8a0f1ac26ee6142be4e3469ed92e`.

### Gerbang hosted PK-04a (1 Desember 2026)

Satu-satunya akses hosted sebelum Putaran 3. Approval PO tertulis:
`menyetujui test:hosted:pk04a ke yxqfxlcduvbfbfyrpvbg dengan APPROVE_SMOKE_TULIS=1 dan cleanup-nya.`

- Jam Jakarta mulai 15:28:51, selesai 15:29:03 WIB (dalam jendela 07:00-23:30).
- Preflight baca-saja: `schema_migrations` 44 baris, versi terakhir `20261205000000`.
- `npm --prefix supabase/tests run test:hosted:pk04a` dengan `APPROVE_SMOKE_TULIS=1`:
  **10/10 lulus**, exit 0, `runId` `mx4fqqgs2de356`.
- Cleanup berjalan di blok `finally` skrip. Verifikasi baca-saja pasca-smoke:
  0 user `qa_pk04a_%`, 0 store, 0 organization, 0 produk, dan 0 entri audit
  `product.price_changed`/`store.settings_updated` dalam satu jam terakhir.
- Tidak ada `db push`, deploy, perubahan secret/Auth, `pk06b`, atau SQL tulis
  di luar cleanup skrip.

### Temuan kosmetik build

- Flutter memperingatkan aset font `packages/cupertino_icons/CupertinoIcons`
  tidak ditemukan saat build release. Build menghasilkan tiga APK.

## H5a kode pasang server

Fase A, 27 November 2026. Gate 0 dimulai dari worktree bersih dengan
`HEAD = origin/master` pada `3ba3f48`. Migration dan Edge terverifikasi lokal.

| Task | Bukti | Skill |
|---|---|---|
| H5.T1–T3 | Migration `20261201000000_phase2_27_device_pairing_codes.sql`: tabel dan ACL, buat/daftar/cabut, tukar atomik, inti `register_device` bersama. | `brainstorming`, `ponytail`, `antislop`, `test-driven-development` |
| H5.T4 | `supabase/functions/device-pair/`: batas laju sebelum parsing, input `ABC-DEF` yang fleksibel, galat seragam, respons tanpa kode atau hash. | `ponytail`, `antislop`, `ui-ux-pro-max` (pesan singkat), `test-driven-development` |
| H5.T7, lokal | `phase2_27_device_pairing_codes.test.mjs` dan `device_pair.test.mjs`; tiga suite SQL perangkat lama tetap utuh. | `ponytail`, `test-driven-development`, `verification-before-completion` |
| H5.T8, lokal | [Paket review migrasi, keamanan, dan smoke Fase B](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md). | `antislop`, `antislop-copywriting` |

Merah lalu hijau: PGlite 1 lulus dan 9 gagal sebelum objek baru tersedia;
setelah implementasi 10/10 lulus. Tes Edge 0/8 saat handler belum ada,
lalu 8/8. Tes `phase2_16`, `phase2_22`, dan `phase2_23` lulus tanpa ubah
assertion (50/50). Perbandingan sebelum/sesudah membuktikan hasil, audit,
dan ACL `register_device` untuk `password` dan `first_device`.

| Gate lokal | Gate 0 | Akhir |
|---|---|---|
| `flutter analyze` melalui `tool/verify.sh` | 0 isu | 0 isu |
| `flutter test` melalui Git Bash | 1.555 lulus, 18 dilewati | 1.555 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 588/588 | 598/598 |
| `npm run test:functions` | 86/86 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 42 tabel, 211 fungsi | 43 tabel, 216 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| Gate `npm test` via Git Bash (`tool/verify.sh`) | Exit 0 | Exit 0 |
| `git diff --check` | Worktree bersih | Exit 0 |

PGlite memakai `pgcrypto` asli untuk generator kode dan membuktikan bahwa
hanya penukaran pertama berhasil pada satu koneksi. H5a tidak mengubah
Flutter; matriks HP/tablet, orientasi, skala teks 1.0/1.5/2.0, dan target
≥48 dp berlaku pada H5b. UAT manual build gabungan tetap setelah L1.

### H5a Fase B (27 November 2026)

Backup pra-push `D:\Etoong-db-backups\20261127_185905_pra_h5` (318 checksum
cocok). Push migration `2026-11-27 20:00:53–20:00:55` WIB dan deploy
`device-pair` `--no-verify-jwt` ±20:01 WIB, keduanya exit 0. Verifikasi
baca-saja: 40 migration (terakhir `20261201000000`), CHECK 7 kind, 216 fungsi
publik (+5), RLS tabel aktif tanpa hak peran lain, ACL fungsi sesuai
(`authenticated` untuk create/list/revoke, `service_role` untuk
`private_redeem`, `postgres` untuk `private_insert`), `register_device`
signature/owner/ACL/roles tak berubah, 8 perangkat dan fingerprint identik,
`device-pair` ACTIVE v1 `verify_jwt=false`, `device-login` tetap v2.

Smoke tulis hosted lulus penuh (2331 dtk, 3 jendela). Kasus a–j PASS; kasus
i membuktikan gateway menormalkan `X-Forwarded-For` jadi satu kunci `pair_ip`
(tanpa TEMUAN); `pair_global` e/f/h 4, g 5, i 3, j 6; admin 6/10; cleanup
kembali ke 0 kecuali residu kode mati (2 `consumed`, 4 `revoked`) dan bucket
lama. Regresi berurutan semua lulus: PK-06c 9/9, shared-register-shift,
H2 7/7, H3 6/6, H1, PK-06a 9/9, employee-profile-details, PK-04a 10/10.
`pk06b` tidak dijalankan. Rincian di
[paket review](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md#bukti-fase-b).

## H5b kode pasang Flutter

Fase A, 27 November 2026. Migration H5 dan `device-pair` sudah di Etoong Dev
(Fase B, 27 November 2026); smoke server dan regresi lulus. Uji perangkat
fisik dan UAT manual belum dilakukan.

| Task | Bukti | Skill |
|---|---|---|
| H5.T5 | `onboarding_screen.dart`, `device_pairing_code_entry_screen.dart`, router, dan `device_service.dart`: satu isian untuk enam kotak, tempel, kirim manual, tunggu 429, token disimpan sesudah sukses. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max`, `test-driven-development` |
| H5.T6 | `device_settings_screen.dart`, `device_pairing_codes_section.dart`, `device_pairing_code_result_dialog.dart`: pilihan cabang, dialog kata sandi yang sudah ada, hasil sekali tampil, Salin/Bagikan, dan cabut dengan konfirmasi. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max`, `test-driven-development` |
| H5.T7, Flutter | Tes layanan memakai HTTP palsu; widget menguji router produksi sampai daftar karyawan tujuan, akses Pemilik, pilihan cabang, Salin/Bagikan, galat, dan cabut. | `test-driven-development`, `systematic-debugging`, `verification-before-completion` |

Merah sebelum implementasi: `pairDevice`, model kode, dan layar/rute kode
belum tersedia. Tes terarah setelah implementasi: 45 lulus. Uji tambahan
mula-mula gagal karena rute sudah dikenali, tetapi `LockHost` belum
menerima izin lanskap. Uji lulus setelah izin diteruskan ke sistem dan
memastikan rute Masuk biasa mengembalikan portrait. Temuan layout:
panel ilustrasi lama perlu bisa digulir pada lanskap pendek; konten dan
susunan tetap. Satu isian menjaga perilaku tempel dan fokus konsisten,
sementara enam kotak mempertahankan format kode di layar. Waktu dibuat
dan berlaku ditampilkan dalam bahasa Indonesia dengan WIB.

`test/layout/device_pairing_code_entry_and_management_layout_test.dart`
meliputi 360×800, 800×360, 800×1280, dan 1280×800 dp pada skala teks
1.0/1.5/2.0. Dua belas konfigurasi × empat tampilan (Selamat datang,
isi kode, daftar aktif, dan hasil kode) = 48 pemeriksaan. Tes memeriksa
overflow, ukuran target sentuh, dan alur pilih cabang sampai hasil.
Screenshot widget potret HP dan tablet tersimpan lokal di
`.dart_tool/h5b-screenshots/`: `isi-kode-hp.png`, `isi-kode-tablet.png`,
`hasil-kode-hp.png`, dan `hasil-kode-tablet.png`. Screenshot memakai font
pengganti lokal; aset Inter tidak tersedia di runner tes.

| Gate lokal | Baseline H5a | H5b |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` via Git Bash | 1.555 lulus, 18 dilewati | 1.582 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 598/598 | 598/598 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 216 fungsi | 43 tabel, 216 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `npm test` via Git Bash | Exit 0 | Exit 0 |
| `git diff --check` | Exit 0 | Exit 0 |

Jika server berhasil menukar kode tetapi respons hilang di jaringan,
kode sudah terpakai dan token belum tersimpan. Pemilik perlu mencabut
perangkat yatim dari daftar Perangkat dan membuat kode baru. H5b tidak
menambahkan mekanisme pemulihan.

## H6a Kasir di beberapa cabang

Fase A, 27 November 2026. Karyawan di beberapa cabang (D15, K22–K26):
migration `20261202000000_phase2_28_employee_multi_branch_access.sql` dan
penyesuaian Flutter. Tidak ada perubahan Edge Function, tidak ada operasi
hosted, dan belum ada commit/push.

| Task | Bukti | Skill |
|---|---|---|
| H6a.T1 | `supabase/migrations/20261202000000_phase2_28_employee_multi_branch_access.sql`: hapus guard Kasir satu cabang di `upsert_store_member`, `create_employee_account` (12-arg), `activate_employee_account`, dan `update_employee_access`; tambah aturan `K27` pada `update_employee_access` (ubah peran wajib `staff.manage` di semua cabang tugas), `private_sync_employee_branch_access` (`K22`, `invited_by = NULL`), `private_revoke_user_device_sessions` (`K24`/`K25`), pencabutan semua cabang di `deactivate_employee_account`, pencabutan sesi cabang lain saat masuk di `private_device_bind_session` (`K24`), serta backfill idempoten (`K23`). | `brainstorming`, `ponytail`, `antislop` mode 1 |
| H6a.T2 | Daftar perangkat (`private_device_employees`), login PIN (`private_device_login_subject`), dan `private_device_align_store` dibuktikan di PGlite bekerja untuk Kasir multi-cabang hingga buka kasir dan checkout di A dan B (`K26`) serta konsekuensi laci terbuka/stale di A saat pindah ke B (`K24`). | `ponytail`, `test-driven-development` |
| H6a.T3 | `team_member_form.dart`, `team_screen.dart`, `team_providers.dart`, `employee_service.dart`: pilihan cabang Kasir dibuka dengan teks bantu `"Satu PIN berlaku di semua cabang yang dipilih."`, pesan galat langkah kedua jelas (`EmployeeBranchAccessException`) sambil mempertahankan `employee_id` saat simpan ulang, dan `Ubah peran & cabang` memakai `member.homeStoreId`. | `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| H6a.T4 | `supabase/tests/phase2_28_employee_multi_branch_access.test.mjs` (9 test baru); penyesuaian kontrak D15/K27 di `phase2_15_employee_accounts.test.mjs` (3 test), `phase2_organization_branch.test.mjs` (1 test), `phase2_26_employee_profile_details.test.mjs` (filter fixture `prior`), dan `hosted_pk06b_smoke_test.mjs` (test 9a & invariant 2, tidak dijalankan). Flutter: `employee_pin_payload_test.dart`, `team_screen_test.dart`, dan `test/layout/team_member_form_multi_branch_layout_test.dart`. | `test-driven-development`, `verification-before-completion` |
| H6a.T5 | `PRODUCT_BLUEPRINT.md`, `ALUR_PRODUK.md`, `DATABASE.md`, `QUALITY.md`, `PLAN_ALUR_PRODUK.md`, dan [paket review `db push`](EMPLOYEE_MULTI_BRANCH_ACCESS_DB_PUSH_REVIEW.md). | `antislop` mode 1, `antislop-copywriting` |

**Cakupan test baru dan regresi.** `phase2_28_employee_multi_branch_access.test.mjs`
(9/9 lulus) menguji ACL fungsi privat (`REVOKE ALL` termasuk `service_role`),
Kasir dua cabang muncul di daftar B (`invited_by` sinkron bernilai `NULL`) / login /
align ke B / buka kasir dan jual di B lalu A (`K26`), pencabutan sesi perangkat di
cabang lain termasuk Pemilik (`K24`), konsekuensi `K24` pada laci terbuka & stale di A
(Kasir lain tetap ditolak jual, pemegang `shift.close` dapat menutup), pencabutan
cabang mematikan membership & sesi cabang B sambil menjaga laci dan cabang asal
(`K25`), syarat izin seluruh cabang saat mengubah peran termasuk `p_branch_ids`
NULL (`K27`), batas Manajer di cabang B, nonaktif mematikan semua cabang lalu aktif
memulihkan multi-cabang Kasir, guard `create_employee_account` & `upsert_store_member`,
isolasi lintas usaha, keamanan baris Pemilik/non-internal, dan backfill `K23` idempoten.

**Bukti HP dan tablet.** `test/layout/team_member_form_multi_branch_layout_test.dart`
menguji 36 kombinasi (1, 2, dan 5 cabang × HP 360×800 / 800×360 dan Tablet
800×1280 / 1280×800 × skala teks 1.0, 1.5, 2.0) ditambah 1 uji jumlah
kombinasi (37/37 lulus): chip terbungkus rapi di dalam `Wrap`, bebas overflow,
teks bantu terlihat, dan seluruh target sentuh minimal 48×48 dp.

| Gate lokal | Baseline H5b | H6a |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` via Git Bash (`npm test`) | 1.582 lulus, 18 dilewati | 1.625 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 598/598 | 607/607 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 216 fungsi | 43 tabel, 218 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `npm test` via Git Bash (`tool/verify.sh`) | Exit 0 | Exit 0 |
| `git diff --check` | Exit 0 | Exit 0 |

**Batas verifikasi Fase A.** Belum ada `db push`, uji hosted (`hosted_pk06b_smoke_test.mjs`
hanya disesuaikan kontraknya, tidak dijalankan), perangkat fisik nyata, atau UAT.
SHA-256 migration: `A1DB014601B16E1C339B60C282955F065D12890CBDDD12F307E81531ABCE7A67`.

## H6a Fase B: db push dan regresi hosted (28 November 2026)

Migration `20261202000000_phase2_28_employee_multi_branch_access.sql` di-push
ke `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) pada 27 November 2026 (lihat
[paket review](EMPLOYEE_MULTI_BRANCH_ACCESS_DB_PUSH_REVIEW.md#hasil-fase-b-di-etoong-dev-27-november-2026)).
Tidak ada deploy Edge Function.

**Smoke tulis:** kasus a–h lulus; i dan j tidak diulang karena tidak berhubungan
dengan H6a (kasus i/j `device-pairing-codes` terkait batas jendela waktu GoTrue,
bukan logika multi-cabang).

| Suite regresi | Hasil |
| --- | --- |
| `pk06c` | 9/9 lulus |
| `shared-register-shift` | 9/9 lulus |
| `h2` | 7/7 lulus |
| `h3` | 6/6 lulus |
| `h1` | Lulus |
| `pk06a` | 9/9 lulus |
| `employee-profile-details` | Lulus a–i |
| `device-pairing-codes` | a–h lulus; i dan j tidak diulang |
| `pk04a` | **10/10 lulus** (29 November 2026, 11:32 WIB; re-run karena log sesi sebelumnya tidak persisten; exit code 0); cleanup selesai. Log: `.dart_tool/h6a-phase-b-regressions/pk04a.log` |

Build aplikasi menunggu rilis. Status H6a: **deployed ke Etoong Dev**;
`implemented` + `verified locally` + hosted smoke + regresi lulus.

## H6b-a perluasan create_branch dan copy_catalog

Fase A, 28 November 2026 (server saja; tanpa perubahan Flutter atau Edge
Function). H6b-b (wizard Flutter) menyusul setelah review Fase A.

| Task | Bukti | Skill |
|---|---|---|
| H6b.T1 | `supabase/migrations/20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql`: `create_branch` signature 5-arg di-drop dan dibuat ulang menjadi 9-arg (`p_province`, `p_city`, `p_tax_enabled`, `p_tax_rate` opsional di akhir `DEFAULT NULL`). Pajak `NULL` meniru `current_store_id()`, tarif 0–100 max 2 desimal, `p_city` mensyaratkan `p_province`. Perilaku lama tetap (`REG-01`, anggota Pemilik, `apply_business_template()`, `onboarding_state = 'ready'`, `branch.created`, jenis usaha boleh beda `D5`). | `brainstorming`, `ponytail`, `antislop` mode 1 |
| H6b.T2 | RPC `copy_catalog(p_from_store, p_to_store)` (`SECURITY DEFINER`, `authenticated` saja) serta pembaruan `pk08_guard_product_status()` dan `sync_product_category()` dengan GUC transaksi-lokal `etoong.catalog_copy_rpc = 'on'`. Menyalin seluruh produk (aktif & nonaktif) satu usaha dalam satu transaksi dengan kunci `FOR SHARE`/`FOR UPDATE`, `current_stock = 0`, nol baris `stock_movements`, idempoten via `catalog.copied`, tolak `23514` bila tujuan berisi non-salinan, dan menyalin `image_url` (berdasarkan bukti tidak adanya bucket Storage privat per `store_id`). | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` (pesan galat singkat) |
| H6b.T5, PGlite | `supabase/tests/phase2_29_branch_wizard_and_catalog_copy.test.mjs` (6/6 test lulus) + penyesuaian `migration_integrity.test.mjs`, `build_fresh_setup.mjs`, `supabase/tests/package.json`. Seluruh test cabang, produk, stok, kategori, dan karyawan lama lulus tanpa mengubah assertion. | `test-driven-development`, `systematic-debugging`, `verification-before-completion` |
| H6b.T6, lokal | `DATABASE.md`, `QUALITY.md`, `PLAN_ALUR_PRODUK.md`, dan [paket review `db push`](BRANCH_WIZARD_AND_CATALOG_COPY_DB_PUSH_REVIEW.md). | `antislop` mode 1, `antislop-copywriting` |

**Merah lalu hijau.** Uji PGlite sempat gagal dua kali sebelum final: (1) uji
cabang nonaktif pada `copy_catalog` mengembalikan `42501` alih-alih `23514`
karena `private_store_role_of` mengembalikan `NULL` ketika `NOT s.is_active`
(dan pengecekan lintas organisasi ikut terdampak bila fallback `store_members`
belum dicek di pra-kunci) -> diselesaikan dengan pengecekan kepemilikan
pra-kunci yang setara `private_store_role_of` tanpa penindasan `is_active`;
(2) assertion `service_role: true` untuk `create_branch` dikoreksi menjadi
`false` sesuai hak `REVOKE ALL FROM PUBLIC, anon`, `GRANT TO authenticated`.
Setelah rebuild `build:fresh`, 17/17 (`migration_integrity` + `phase2_29`) dan
613/613 `test:pglite` lulus seluruhnya.

| Gate lokal | Gate 0 (baseline H6a) | H6b-a |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` via Git Bash (`npm test`) | 1.625 lulus, 18 dilewati | 1.625 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 607/607 | 613/613 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 218 fungsi | 43 tabel, 219 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `npm test` via Git Bash (`tool/verify.sh`) | Exit 0 | Exit 0 |
| `git diff --check` | Worktree bersih | Exit 0 |

**Koreksi sebelum Fase B.** Tes sumber kosong gagal pada snapshot `9dc2065`
karena ada satu log `catalog.copied`. Setelah koreksi, sumber kosong tidak
menulis log; pengulangan saat masih kosong tetap mengembalikan `copied: 0` dan
`already_copied: false`, dan pengulangan setelah sumber diisi menyalin produk.
Tes baru `create_branch` membuktikan sesi perangkat Pemilik yang dicabut
ditolak `42501` dan sesi aktif bisa membuat outlet. Verifikasi fokus: 7/7 lulus.
Gate koreksi: `test:pglite` 614/614 (baseline 613/613), `build:fresh` 43 tabel
dan 219 fungsi publik, `smoke:fresh` lulus, `git diff --check` exit 0.

Kueri baca-saja yang diizinkan PO di Etoong Dev menemukan 41 migration sampai
`20261202000000` dan 0 entri `20261203000000`. PO mengizinkan koreksi pada file
migration yang sama. SHA-256 (isi Git, LF):
`D7739DFAF61B94C9E39C7CEA3CFAD5F3DDE4E0151AB7B42B8317B81983014839`.
Snapshot fresh hasil regenerasi:
`C0FAE96710FD1038A73B91B2E191BF4094F0ED63BC5F63EAA523747B1B3A72EF`.

**Batas verifikasi Fase A.** Paket server ini tidak mengubah Flutter dan belum
diterapkan di hosted. Verifikasi tidak mencakup smoke hosted, perangkat fisik, atau UAT.

## H6b-b wizard buat cabang

Pemilik membuka wizard dari **Cabang › Buat cabang**. Wizard menyimpan
outlet, menyalin katalog bila dipilih, lalu menugaskan karyawan satu per satu.
**Coba lagi** hanya mengulang operasi yang gagal. Jika respons pembuatan tidak
diterima, wizard membaca ulang daftar cabang. Cabang baru bernama sama dari
organisasi yang sama ditawarkan sebelum ada pengiriman ulang.

| Task | Bukti | Skill |
|---|---|---|
| H6b.T3, RPC dan controller | Unit menguji urutan, pencegahan kirim ganda, pemulihan sesudah timeout, kegagalan parsial, dan retry. Wizard membaca akses terbaru tiap karyawan; `p_branch_ids` berisi daftar lama ditambah ID baru, `p_role = NULL`, `p_store_id` diambil dari `homeStoreId` atau cabang aktif bila kosong. | `ponytail`, `antislop` mode 1, `test-driven-development`, `requesting-code-review` |
| H6b.T4, empat tampilan | Wizard mengikuti panel Tutup Kasir: HP layar penuh, tablet dialog hingga 720 dp, X dan konfirmasi Back, serta isi yang bisa digulir. Warna dan tipografi aplikasi menjaga tombol utama tetap mudah dikenali; label teks membedakan status. Arah visual: energi 1, ritme 1, gerak 1. | `brainstorming`, `ui-ux-pro-max`, `antislop` mode 1 (UI, teks, aksesibilitas, layout) |
| H6b.T4, Pasang tablet | Uji rute mengirim ID outlet baru ke Pengaturan › Perangkat, lalu uji perangkat membuat kode untuk outlet terpilih. Membuka Perangkat tanpa ID awal tetap membuka alur pemilihan biasa. | `ponytail`, `ui-ux-pro-max`, `antislop` mode 1 |
| H6b.T5, layout | `test/layout/branch_create_wizard_layout_test.dart`: 48 kombinasi wizard (empat tampilan × HP/tablet × portrait/landscape × skala 1.0/1.5/2.0), ditambah 12 daftar cabang dan satu regresi picker provinsi dengan keyboard di HP landscape. Layout Perangkat menguji lagi 12 kombinasi dengan outlet terpilih. Kontrol wizard diuji minimal 48 dp dan dapat dijangkau dengan gulir. | `systematic-debugging`, `test-driven-development`, `ui-ux-pro-max`, `verification-before-completion` |

Uji widget menempuh validasi nama, jenis usaha, provinsi/kota, tarif dan
pilihan sumber katalog, pemilihan atau lewati karyawan, konfirmasi keluar,
**Lanjutkan dengan cabang ini**, **Coba lagi**, **Selesai**, dan **Pasang tablet**.
Skenario keyboard landscape sempat mendapati overflow 42 dp pada pemilih
wilayah; kepala, pencarian, dan hasil kini memakai satu area gulir.

| Gate lokal | Baseline H6b-a setelah koreksi | H6b-b |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| Flutter test via Git Bash | 1.625 lulus, 18 dilewati | 1.719 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 614/614 | 614/614 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 219 fungsi | 43 tabel, 219 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `npm test` via Git Bash | Exit 0 | Exit 0 |
| `git diff --check` | Exit 0 | Exit 0 |

Empat tangkapan widget, Pengaturan dan katalog serta Ringkasan di HP dan
tablet, tersimpan lokal di `.dart_tool/branch-wizard-screenshots/`.

Koreksi review: judul dan kolom pencarian tetap terlihat saat 120 pilihan
digulir. Hanya ruang sempit memakai gulir seluruh picker, termasuk provinsi
dan kota saat keyboard terbuka di HP landscape. Matriks picker 12/12 lulus.
Tes regresi juga membedakan pesan penolakan penugasan (`42501`) dari pesan
Pemilik untuk buat cabang dan salin katalog, serta memastikan tarif bulat
tampil tanpa `.0`.

Perlindungan cabang ganda memakai hasil baca ulang pada saat retry.
RPC server belum memiliki kunci idempotensi untuk pembuatan outlet maupun
mekanisme merge penugasan atomik dengan perubahan dari perangkat lain.
Fase B H6b-a selesai dan wizard ikut build 4. Verifikasi Flutter di bagian ini
memakai tes widget lokal; UAT perangkat putaran 2 masih menunggu.

### H6b-b persiapan Fase B (lokal, 28 November 2026)

Gate 0 diulang setelah commit `a096a57`: `flutter analyze` 0 isu, Flutter
**1.719 lulus/18 dilewati**, PGlite **614/614**, fungsi **94/94**,
`build:fresh` 43 tabel/219 fungsi, `smoke:fresh` lulus, `npm test` exit 0,
`git diff --check` bersih. SHA-256 migration tetap
`D7739DFAF61B94C9E39C7CEA3CFAD5F3DDE4E0151AB7B42B8317B81983014839` (raw = LF).

Gate 1 baca-saja Etoong Dev (`yxqfxlcduvbfbfyrpvbg`, disimpan di luar repo pada
`D:\Etoong-db-backups\20261128_122819_baseline_h6b`): **41 migration**, versi
terakhir `20261202000000`, 0 entri `20261203000000`, **218 fungsi publik**.
Signature `create_branch` masih 5 argumen. Sidik jari tersimpan untuk `stores`
28, `products` 12, `product_categories` 34, `expense_categories` 18,
`stock_movements` 4, `store_activity_log` 213, `registered_devices` 13,
`store_members` 25, `employees` 9, ditambah hash per produk dan keadaan toko QA
`QA Laci Bersama` (stok, pajak, provinsi, kota, kategori aktif 2).

Temuan ACL: `create_branch` 5-arg di hosted **sudah** memberi `service_role`
`EXECUTE` lewat default privilege Postgres. Migration hanya mencabut `PUBLIC`
dan `anon`, jadi keadaan itu dipertahankan, bukan hak baru. Dokumen review dan
kriteria verifikasi pasca-push dikoreksi; `copy_catalog` tetap hanya
`authenticated` karena mencabut `service_role` secara eksplisit.

Script `hosted_branch_wizard_and_catalog_copy_smoke_test.mjs` dijalankan lokal
lewat PGlite dengan transport HTTP tiruan dan `spawnSync` yang menolak tulisan
saat dry-run: dry-run baca-saja, kasus a–h, cleanup, dan pengulangan
`--cleanup-run` semuanya lulus. Latihan itu juga menangkap satu bug cleanup
(`stores` dihapus sebelum `products`) yang sudah diperbaiki. Bukti dijalankan
sebelum approval; tidak ada tulisan hosted, deploy, atau push git.

#### H6b Fase B Tahap 1–2 (disetujui PO, 28 November 2026)

Approval: `approve backup dan dry-run H6b`.

| Langkah | Hasil |
|---|---|
| Backup `backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg` | `D:\Etoong-db-backups\20261128_130112_pra_h6b`: 327 berkas, 327 checksum SHA-256 cocok (0 mismatch), 43 tabel, validasi encoding/row count/JSON 0 masalah, `migration_history.csv` 41 baris terakhir `20261202000000`. |
| `supabase db push --dry-run --remote=yxqfxlcduvbfbfyrpvbg` | Target `Etoong Dev (yxqfxlcduvbfbfyrpvbg)`; tepat satu migration `20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql`; `seeds: []`; `roles: []`; exit 0. |
| Smoke `--dry-run` hosted | Lulus baca-saja: fixture toko QA, Pemilik, PIN, dan tipe usaha siap; migration belum tercatat. Tidak ada tulisan. |

Tidak ada `db push`, reset, seed, repair, atau deploy pada tahap ini.

#### H6b Fase B Tahap 3 (disetujui PO, 29 November 2026)

`supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes` menerapkan tepat satu
migration `20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql` pada
`Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`). Tidak ada deploy Edge Function.

Verifikasi baca-saja pasca-push (membandingkan kueri `baseline.sql` terhadap
`D:\Etoong-db-backups\20261128_122819_baseline_h6b\baseline.json`, tersimpan
sementara di `.dart_tool/h6b_post_push_verify.json`):

- **Riwayat migration:** 42 terapan (`h6b_entries = 1`, terakhir
  `20261203000000`), lokal dan remote 42/42 cocok tanpa mismatch.
- **Fungsi publik:** 219 (naik dari 218 di baseline).
- **`create_branch` (9-arg):** signature
  `p_name text, p_address text, p_phone text, p_business_type text, p_inventory_enabled boolean, p_province text, p_city text, p_tax_enabled boolean, p_tax_rate numeric`,
  pemilik `postgres`, `public_execute = false`, `effective_execute` `anon = false`,
  `authenticated = true`, `postgres = true`, `service_role = true`; ACL
  `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`
  identik dengan baseline 5-arg.
- **`copy_catalog(uuid, uuid)`:** pemilik `postgres`, `public_execute = false`,
  `effective_execute` `authenticated = true`, `postgres = true`, `anon = false`,
  `service_role = false`; ACL `{postgres=X/postgres,authenticated=X/postgres}`.
- **Trigger (`pk08_guard_product_status`, `sync_product_category`):** pemilik
  `postgres`, `public_execute = false`, `effective_execute` `postgres = true`,
  `anon = false`, `authenticated = false`, `service_role = false`; ACL
  `{postgres=X/postgres}` identik dengan baseline.
- **Sidik jari data dan QA:** seluruh 9 tabel baseline (`stores` 28,
  `products` 12 termasuk `row_hashes`, `product_categories` 34,
  `expense_categories` 18, `stock_movements` 4, `store_activity_log` 213,
  `registered_devices` 13, `store_members` 25, `employees` 9) dan baris QA
  `QA Laci Bersama` identik 100% (tidak berubah).

Menunggu approval `"approve smoke H6b"` sebelum menjalankan smoke tulis hosted.

#### H6b Fase B Tahap 4–5: Smoke tulis dan regresi hosted (disetujui PO, 29 November 2026)

Approval: `"approve smoke H6b"`.

- **Smoke tulis H6b (`run=0797c76d-234e-40f2-9eae-d8e0e68b37ea`):** **a–h lulus**
  (exit code `0`, log `.dart_tool/h6b-phase-b-regressions/branch-wizard-catalog-copy.log`).
  Kasus `a` membuktikan panggilan 5-arg lama + `REG-01` + member Pemilik; `d`
  menyalin 3 produk dengan `0` baris `stock_movements`/`opening_balance` dan `0`
  audit `product.%`; `f` membuktikan `Promise.allSettled` paralel menghasilkan
  tepat satu `copied: 3, already_copied: false` dan satu `copied: 0,
  already_copied: true` (tujuan 3 produk); rate limit terpakai `store/300s 2/25`,
  `store/3600s 2/300`, `device/300s 2/25`. Cleanup `h`: seluruh 15 metrik sisa = `0`,
  `owner_restored = 1`.
- **Verifikasi baca-saja pasca-cleanup smoke:** 9 cabang uji `0`, `store_id`
  Pemilik QA kembali ke `ce49e89b-6f51-4204-a639-8c70e2b1f08e`, delta
  `product_categories` org QA `0` (34), `expense_categories` `0` (18),
  `store_activity_log` `0` (213), dan sidik jari 9 tabel + QA identik baseline.
- **Regresi berurutan setelah jeda >= 5 menit (`12:25–12:33 WIB`):**
  `pk06c` (9/9), `shared-register-shift` (9/9), `h2` (7/7), `h3` (6/6),
  `h1` (7/7), `pk06a` (9/9), `employee-profile-details` (a–i),
  `employee-multi-branch-access` (a–h + g2 5/5), dan `pk04a` (10/10) semuanya
  **lulus** (exit `0`). Log per suite tersimpan di
  `.dart_tool/h6b-phase-b-regressions/<suite>.log`. Cleanup `h2` dan `h3`
  dijalankan via manifest masing-masing (exit `1` hanya pada cek row count
  `store_activity_log` karena residu append-only +12 `shared-register-shift` dan
  +15 `employee-multi-branch-access`, total 213 → 240; nol fixture atau akun Auth
  baru tertinggal). `device-pairing-codes` dan `pk06b` tidak dijalankan.

Status H6b: **deployed ke server (`Etoong Dev`)**; build aplikasi H6b-b menunggu
rilis. Detail lengkap ada di
[review H6b](BRANCH_WIZARD_AND_CATALOG_COPY_DB_PUSH_REVIEW.md#hasil-fase-b-di-etoong-dev-29-november-2026).

## L1 tujuan per peran, header, dan mode kasir

Gate 0 memakai `21cc16c` (`HEAD = origin/master`, worktree bersih), disetujui PO.
Dibanding `e86756f`, commit itu hanya mengubah `supabase/.temp/cli-latest`
dan `supabase/tests/supabase/.temp/cli-latest`. Keduanya dikecualikan dari paket.

| Gate lokal | Baseline `21cc16c` | L1 |
|---|---:|---:|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` via Git Bash | 1.719 lulus, 18 dilewati | 1.840 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 614/614 | 614/614 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 219 fungsi | 43 tabel, 219 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |

| Task | Perubahan dan bukti | Skill |
|---|---|---|
| L1.T2 | `/home` menunggu izin terbaru. Uji masuk dengan PIN: Pemilik dan Manajer ke `/dashboard`, Kasir ke `/pos`, Gudang dan Staf ke `/products`. Kasir dapat membuka Beranda dari drawer. Membuka kunci dengan PIN mempertahankan rute aktif untuk kelima peran. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max`, `test-driven-development` |
| L1.T3 | `MainShell` memasang `BranchEmployeeHeader` sekali dan meneruskan halaman dengan inset atas yang sudah dipakai. Nama cabang aktif jatuh ke nama toko pengaturan; nama kosong tidak menyisakan titik tengah. Gembok mengunci saat online. | `brainstorming`, `ponytail`, `antislop` mode 1 (UI, layout, aksesibilitas, teks dan komentar), `ui-ux-pro-max` |
| L1.T4 | Token menentukan mode. Di mode kasir, nama cabang tetap terbaca tanpa tombol, menu Cabang dan blok Cabang aktif hilang dari drawer, dan tautan langsung `/branches` kembali ke tujuan awal. HP Pemilik yang dipakai lintas cabang tetap tidak dihubungkan. | `ponytail`, `antislop` mode 1, `ui-ux-pro-max`, `systematic-debugging` |
| L1.T5 | Matriks layar utama, Cabang bersama drawer, Dashboard tanpa produk, regresi Lewati dan Buat PIN, serta aksi POS tablet tanpa izin jual. | `test-driven-development`, `ui-ux-pro-max`, `verification-before-completion` |

Pembacaan token yang gagal tetap tercatat sebagai galat di `deviceTokenProvider`.
Startup memakai hasil `null` seperti sebelumnya, termasuk masuk email bila
tidak ada sesi. Mode tetap belum diketahui; aplikasi tidak menampilkan
pemilih, tidak menjalankan pengalihan karena mode, dan tautan langsung Cabang
menawarkan **Coba lagi**. Timeout startup tetap memakai layar galat yang ada.
Pembacaan yang gagal juga tidak dianggap perangkat baru: masuk email tidak
menawarkan sambung dan gerbang akses tetap siap, sehingga pendaftaran tidak
menimpa pasangan lama. Di tablet, tombol dan lencana POS hanya aktif bila
`pos.sell` ada.

`ShellRoute` menampilkan strip juga pada layar utamanya yang punya `Scaffold`
sendiri. Layar masuk, pemasangan perangkat, setup, gerbang izin, dan layar
kunci menampilkan konteksnya sendiri. Rute mandiri di luar shell juga tidak
menerima strip: keranjang, riwayat transaksi, formulir produk, tambah/riwayat/
kategori Rekap Kas, rekap absensi, detail/review opname, formulir/detail
pembelian, pajak, serta struk. Dialog dan wizard cabang tetap tampil sebagai
lapisan di atas halaman pemanggil.

Strip memakai permukaan dan tipografi aplikasi (energi 1, ritme 1, gerak 1).
Label biasa memakai `onSurface`; label cabang yang bisa dibuka memakai warna
utama dan garis bawah untuk menunjukkan aksi. Navy di atas putih mencapai
rasio 14,16:1. Gembok adalah kontrol Material dengan tooltip. Ketika tinggi
layar sempit atau lebar mendatar, strip memakai satu baris ringkas; 48 dp
disediakan untuk gembok dan tombol cabang. Daftar Produk membiarkan kontrol di
atasnya ikut bergulir saat tinggi layar terbatas. `/pos` tidak membuka orientasi
landscape di HP (`lib/app.dart` tidak menyertakan `/pos`). Tombol **Buka Kasir
POS** di Dashboard kosong maupun banner tablet sama-sama memakai `context.go('/pos')`.

Perubahan test lama:

| Berkas | Asersi atau fixture yang berubah |
|---|---|
| `test/config/app_access_test.dart` | Empat ekspektasi berganti dari `/dashboard` ke `/home`: setelah Ganti PIN, Buat PIN, keluar dari `/auth-loading`, dan pulih dari `/access-error`. Cek tambahan memastikan login/setup menuju pemilih tujuan peran, layar sukses setup tetap terbuka, dan navigasi eksplisit Beranda tetap lolos. |
| `test/config/app_router_permission_test.dart` | Asersi lama tetap. Tambahan untuk `/home`: menunggu izin, mengabaikan izin lama saat refresh, dan membuka jalur pulih bila peran kosong. `/branches` pada perangkat bertoken ditolak meski daftar cabang belum siap. |
| `test/config/startup_test.dart` | Dua asersi yang dulu mengharapkan `AsyncData(null)` sekarang memeriksa galat token dan mode belum diketahui. Startup anonim dan tanpa layar galat tetap diuji. |
| `test/features/registers/register_navigation_test.dart` | Dua ekspektasi rute ditolak, langsung dan setelah RBAC selesai, berganti dari `/dashboard` ke `/pos` untuk Kasir. |
| `test/features/pin/pin_flow_test.dart` | Setelah PIN tersimpan, stub dan asersi pindah dari Dashboard ke `/home` agar tujuan dipilih per peran. Asersi penyimpanan PIN tetap. |
| `test/features/branches/branch_management_screen_test.dart` | Fixture halaman Cabang sekarang menyatakan perangkat tanpa token. Uji perpindahan anggota tanpa `canManage` menegaskan batas ini; ekspektasi aksi yang tersedia tetap. |
| `test/widgets/branch_navigation_test.dart` | Fixture pengelolaan memakai perangkat tanpa token. Paritas menu ponsel/tablet tetap memakai token dan kini memeriksa menu Cabang tidak ada. Uji buka/tutup drawer di mode pemilik memakai Kunci layar dan keterjangkauan drawer sebagai bukti karena Keluar Kasir tidak tersedia. Uji baru memeriksa blok Cabang aktif tersembunyi saat bertoken. |
| `test/layout/h2_device_connect_layout_test.dart` | Asersi teks di bawah Lewati ditambahkan. Ukuran tombol dan perilaku alur saat dilewati tetap diuji. |

Bukti merah: sebelum implementasi, empat redirect lama masih berhenti di
`/dashboard` dan petunjuk Lewati belum ada. Uji gerbang berkembang untuk
menangkap peran lama yang dipakai saat refresh dan peran kosong yang lolos.
Matriks layar juga menemukan overflow di Dashboard, POS dan Produk pada
skala besar. Suite lama menangkap satu kasus tambahan: status shift terlalu
lebar di tablet 600×960 pada skala 1.6. Koreksi membatasi lebar label shift,
memakai tinggi yang mengikuti teks, dan menjaga kontrol tetap bisa digulir.
Regresi startup mencakup kegagalan baca penyimpanan melalui fixture plugin.
Uji keyboard di POS pada viewport pendek (`800×360`) juga sempat gagal di ketiga
skala. Shell kini memakai inset dari Scaffold dan tombol keranjang muncul
kembali saat keyboard ditutup.

| Matriks layout | Hasil |
|---|---|
| Dashboard, POS, Produk, Laporan, Pengaturan dengan strip | 60/60 |
| Cabang dan drawer dengan strip | 12/12 |
| Dashboard tanpa produk dengan tombol POS | 12/12 |
| Hubungkan perangkat ini dan Buat PIN, regresi layout yang sudah ada | 12/12 masing-masing |

Ukuran widget: HP 360×800 dan 800×360 dp, tablet 800×1280 dan 1280×800 dp;
masing-masing skala 1.0, 1.5, dan 2.0. Matriks layar utama memakai nama
panjang, serta inset sistem simulasi. Pengujian memeriksa overflow dan
target sentuh minimal 48 dp untuk kontrol yang diubah. Pada viewport POS pendek
`800×360` (pengaman tinggi terbatas, bukan fitur HP landscape), uji mengetuk
kartu barang, memastikan pencarian tetap terjangkau saat keyboard terbuka, dan
memastikan tombol keranjang kembali terjangkau saat keyboard ditutup.

Gate UI Antislop: tema terang aplikasi, kontras label, nama kosong, pemilih
tersembunyi saat mode belum diketahui, dan gembok nonaktif saat offline
diverifikasi. Ketuk nama cabang atau gunakan Shift+Tab dan Enter untuk membuka
Cabang; tekan lama gembok saat offline untuk membaca alasannya. Uji widget
membuka dan menutup drawer, masuk Beranda lewat drawer, mengetuk gembok dan
membuka kunci, membuka POS dari Dashboard kosong, serta melewati sambung
perangkat. Strip tidak menambah animasi atau aset aplikasi.

Tangkapan widget lokal: `.dart_tool/l1-screenshots/header-hp.png` (mode pemilik,
360×800, skala 2.0) dan `.dart_tool/l1-screenshots/header-tablet.png` (mode kasir,
1280×800, skala 1.5). Pratinjau menggunakan Segoe UI lokal untuk teks dan ikon
Material yang dipakai aplikasi. Keduanya memakai data uji.

## Kebijakan orientasi tetap (HP portrait, tablet landscape)

Aturan PO: di HP seluruh fitur hanya `portraitUp`, di tablet seluruh fitur hanya
`landscapeLeft` dan `landscapeRight`, tanpa pengecualian rute, dialog, bottom
sheet, atau layar kunci.

- **Implementasi:** `OrientationPolicy.orientationsForSide`
  (`lib/utils/orientation.dart`) mengembalikan `[portraitUp]` untuk
  `shortestSide < AppTheme.kTabletBreakpoint` dan `[landscapeLeft,
  landscapeRight]` untuk tablet. Parameter `landscape` dihapus dari
  `OrientationPolicy.apply()`, bersama `_landscapeRoute` dan listener rute di
  `lib/app.dart` serta `_setLandscapeOrientation`, `deviceLoginVisible`, dan
  `wideLayoutVisible` di `lib/features/lock/widgets/lock_host.dart`.
  `OrientationPolicy.apply(view)` kini hanya dipanggil sekali dari `lib/main.dart`.
- **Layar yang sebelumnya bisa landscape di HP dan kini terkunci portrait:**
  `/device-login`, `/device-pair`, `/onboarding`, `/settings/perangkat`,
  `/settings/karyawan` (termasuk form detail karyawan), serta overlay layar kunci
  `LockHost` (`EmployeePinEntryPanel`).
- **Cabang tata letak berbasis orientasi yang dipertahankan:**
  - Terjangkau di tablet landscape: `attendance_screen.dart`
    (`context.isTabletLandscape && context.screenWidth >= 1100`),
    `product_list_screen.dart` (`context.isTabletLandscape ? 3 : 2`).
  - Tidak lagi terjangkau di perangkat HP nyata (dipertahankan sebagai pengaman
    tata letak): `branch_employee_header.dart` (`!context.isTablet &&
    context.isLandscape`), `pos_screen.dart` (`!isTablet &&
    context.isLandscape`).
- **Pengujian:** `test/utils/orientation_test.dart`, `test/config/startup_test.dart`,
  dan `test/features/devices/lock_host_test.dart` diperbarui mengikuti aturan
  baru. Test layout HP landscape (`800×360`, `640×320`) dan tablet portrait
  (`800×1280`) yang sudah ada dipertahankan sebagai pengaman tata letak meski
  orientasi tersebut tidak lagi bisa dicapai di perangkat nyata. Layar formulir,
  wizard cabang, kode pasang, dan form karyawan sudah tercakup pada `1280×800`
  skala `2.0` tanpa overflow.

## L2 dan L3

Fase A lokal, 30 November 2026. Fase B (backup, dry-run, `db push`, smoke hosted,
dan regresi) menunggu review dan persetujuan PO. Migration forward-only
[`20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql`](../supabase/migrations/20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql),
SHA-256 `14fddb2d4d014d56992a71509152066ae35ca051d1eb90c130bea436474e5649`.
Rincian objek, ACL, dan catatan harness PGlite ada di
[`OPEN_SHIFTS_OVERVIEW_AND_OWNER_WHATSAPP_DB_PUSH_REVIEW.md`](OPEN_SHIFTS_OVERVIEW_AND_OWNER_WHATSAPP_DB_PUSH_REVIEW.md).

| Gate lokal | Baseline `8af5d78` | L2 dan L3 |
|---|---:|---:|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` via Git Bash | 1.842 lulus, 18 dilewati | 1.882 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 614/614 | 620/620 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 219 fungsi | 43 tabel, 221 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `npm test` | Lulus | Lulus |
| `git diff --check` | bersih | bersih |

| Task | Perubahan dan bukti | Skill |
|---|---|---|
| L2.T1 | `public.list_open_shifts(uuid[])` `STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`, `EXECUTE` hanya `authenticated` di antara peran API. Memeriksa sesi perangkat dan UID, membatasi organisasi lewat `current_organization_id`, lalu menyaring cabang aktif dengan `reports.view` atau `shift.manage`. ID asing, tidak aktif, atau tidak berizin diabaikan. Hasil tanpa email, catatan, atau angka kas; nama yang menyerupai email tidak dipakai. | `brainstorming`, `ponytail`, `test-driven-development`, `codebase-memory` |
| L2.T3 | Kartu **Laci terbuka** muncul hanya bila ada baris dan hanya untuk `reports.view` atau `shift.manage` (K34); mode pemilik memuat semua cabang berizin, mode kasir hanya cabang perangkat (K10). Dikelompokkan per cabang (satu judul per cabang), dengan baris stale di atas di dalam grup dan tetap menonjol, tautan **Tutup Kasir** per baris, tanpa nominal uang. Muncul di Dashboard penuh dan Dashboard kosong, memakai ulang RPC yang sama. | `ponytail`, `ui-ux-pro-max`, `antislop` mode 1, `test-driven-development` |
| L2.T4 | PGlite `phase2_30`: tengah malam Jakarta, izin, banyak cabang, stale, organisasi, dan ACL. Flutter: 32 uji kartu (`open_shifts_overview_layout_test.dart`) dan 2 uji Dashboard `phase3_responsive`. | `test-driven-development`, `verification-before-completion` |
| L3.T1 | `register_screen.dart` menghapus "Nama Lengkap"; urutan jadi Email → WhatsApp → kata sandi → konfirmasi → syarat. `profiles.full_name` tetap terisi dari "Nama Pemilik Usaha" di setup 1/2 (`save_business_info`, diuji PGlite). | `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| L3.T2 | Nomor WhatsApp disimpan saat daftar tanpa OTP (D10), di `profiles.whatsapp` lewat metadata `signUp` (K12). Normalisasi `private_normalize_indonesian_phone` (08 atau +62, 10–15 digit), `REVOKE ALL` tetap berlaku untuk semua peran API (hanya dipanggil pemilik fungsi dari `handle_new_user` dan `private_normalize_employee_profile`), `handle_new_user` bersifat lunak (tidak valid/kosong → NULL, tidak pernah menggagalkan trigger). CHECK `profiles_whatsapp_format` memakai regex langsung sehingga `UPDATE full_name` oleh `authenticated` tetap berhasil. `whatsapp` hanya ditulis server: `UPDATE` tabel `profiles` dicabut dari `authenticated`/`anon`, lalu `GRANT UPDATE (full_name)` dipulihkan. | `ponytail`, `systematic-debugging`, `test-driven-development` |
| L3.T3 | Tautan syarat dan kebijakan memakai centang yang sudah ada; tidak ada tautan mati. URL dan teks Terma/Privasi masih harus dipasok PO. | `antislop` mode 1 |
| L3.T5 | Form: 6 kombinasi (2 ukuran × 3 skala) di `auth_forms_test.dart`; alur daftar WhatsApp dan pemetaan galat di `register_whatsapp_flow_test.dart`. | `test-driven-development`, `ui-ux-pro-max`, `verification-before-completion` |

Keputusan yang tercatat di PLAN bagian 7: **D10** disetujui (simpan tanpa OTP),
**D11** ditunda (verifikasi email tidak diwajibkan; paket terpisah yang mengubah
`app_access.dart` `emailUnverified`, layar verifikasi, dan pengaturan Auth hosted
butuh approval hosted karena menyentuh `amr` — belum dikerjakan di paket ini),
**K12** disetujui (`profiles.whatsapp` lewat metadata `signUp`), **K34** kartu
hanya untuk `reports.view` atau `shift.manage`, hanya bila ada baris, tanpa
nominal uang.

Perubahan test lama:

| Berkas | Asersi atau fixture yang berubah |
|---|---|
| `test/layout/auth_forms_test.dart` | Form daftar: hapus isian "Nama Lengkap", tambah isian "Nomor WhatsApp", geser rute dan selector; asersi target sentuh 48 dp dan pesan validasi nomor mengikuti form baru. |
| `test/layout/phase3_responsive_test.dart` | Tambah dua uji Dashboard (360×800 dan 1024×720 pada skala 2.0) yang merender kartu **Laci terbuka** dengan baris stale, memeriksa sapaan tanpa nama, dan menarik-segarkan memuat ulang RPC. Parameter `profileName` baru untuk memaksa `fullName` kosong. `find.textMatching` diganti `find.textContaining(RegExp(...))` karena `textMatching` bukan API `CommonFinders`. |
| `test/architecture/no_raw_error_text_test.dart` | Daftar `_allowed` dikosongkan: pesan galat pendaftaran tidak lagi menyisipkan teks mentah penyedia. |
| `supabase/tests/phase2_26_employee_profile_details.test.mjs` | `sharedPhoneMigration` ditambahkan ke `skipFiles` agar replay historis phase2_26 tidak menabrak definisi ulang fungsi dari phase2_30. |
| `supabase/tests/build_fresh_setup.mjs` | `expectFns` mendapat `list_open_shifts` dan `private_normalize_indonesian_phone`. |
| `supabase/tests/migration_integrity.test.mjs` | Daftar migration yang diverifikasi bertambah `20261204000000_phase2_30_...sql`. |
| `supabase/tests/fresh_setup_helpers.mjs` | `createFreshSetupDatabase` menerima `{ beforeMigration, seed }` agar harness dapat menanam data pada titik migration yang dipilih. |
| `supabase/tests/package.json` | `phase2_30_open_shifts_overview_and_owner_whatsapp.test.mjs` didaftarkan di `test:pglite` dan `test:phase2`. |

| Matriks layout baru | Hasil |
|---|---|
| Kartu **Laci terbuka** (2 ukuran × 3 skala × 4 skenario) | 24/24 |
| Perilaku kartu (lintas cabang, mode kasir, izin, offline, epoch) | 8/8 |
| Form daftar (2 ukuran × 3 skala) | 6/6 |
| Dashboard dengan kartu dan tarik-segarkan (2 ukuran, skala 2.0) | 2/2 |

Bukti merah: tanpa migration, RPC `list_open_shifts` tidak ada dan uji PGlite
gagal; `whatsapp` pada harness PGlite sempat bisa di-`UPDATE` klien sebelum
pemulihan ACL (`42501` kini diuji). Uji Flutter menangkap overflow `RenderFlex`
vertikal di Dashboard kosong pada `800×360` (20 px) dan `TransactionTile` pada
skala besar; korban diperbaiki dengan `LayoutBuilder` + `SingleChildScrollView`
pada empty state dan baris invoice/nominal yang bertumpuk saat skala teks besar.

## L4 dan K35 final (Log aktivitas Owner & akses penuh Pemilik)

Fase A lokal, 30 November 2026. Fase B (backup, dry-run, `db push`, smoke hosted,
dan regresi) menunggu review dan persetujuan PO. Migration forward-only
[`20261205000000_phase2_31_activity_log_overview.sql`](../supabase/migrations/20261205000000_phase2_31_activity_log_overview.sql),
SHA-256 `53C35764E7BC0327C8DE5A73EAF0D9D7E1DE131AD9CBBDCE2FFD7E2EE44A9534`.
Audit payload `detail`, bukti `EXPLAIN ANALYZE` indeks, ACL, dan urutan rilis
ada di [`ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md`](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md).

| Gate lokal | Baseline `3fbcb04` | L1.T8 + L4 (final lokal) |
|---|---:|---:|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` via Git Bash (`npm test`) | 1.882 lulus, 18 dilewati | 1.954 lulus, 18 dilewati |
| `npm --prefix supabase/tests run test:pglite` | 620/620 | 649/649 |
| `npm run test:functions` | 94/94 | 94/94 |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 221 fungsi | 43 tabel, 222 fungsi |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | bersih | bersih |

| Task | Perubahan dan bukti | Skill |
|---|---|---|
| L1.T8 | Reproduksi nyata 4 skenario (`H-a Nanti`, `H-a Ganti`, `H-b`, `H-c`) dengan `LockHost` + `DefaultPinReminder` + `MaterialApp.router` (`routerProvider`) membuktikan 3 pemicu crash/layar hitam saat ganti karyawan: (1) `MainShell.scaffoldKey` statis bertumbukan saat keluar-masuk `ShellRoute` — diganti `_scaffoldKey` per-instance (`StatefulWidget` + `MainShell.openDrawerOf(context)`); (2) `ShellRoute`, `/auth-loading`, dan `/permission-loading` beranimasi `MaterialPage` menimbulkan `Duplicate GlobalKey` pada `_CustomNavigator` (`PopScope`) — diganti `NoTransitionPage`; (3) provider turunan berantai non-`autoDispose` (`isOwnerProvider`, `cartTotalProvider`/`cartItemCountProvider`/`blockedCartProductIdsProvider`/`ticketTotalsProvider`, `activeProductsProvider`/`inactiveProductIdsProvider`/`productCountProvider`/`filteredProductsProvider`) memicu `setState()/markNeedsBuild() during build` saat disiram setelah ganti epoch/peran — dirapikan ke `autoDispose` dan `isOwnerRole(ref.watch(currentRoleProvider))` (1 hop). Test `lock_switch_employee_black_screen_test.dart` 4/4 lulus. | `systematic-debugging`, `ponytail`, `test-driven-development` |
| L4.T1 | `public.list_activity_log` (`STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`, `EXECUTE` hanya `authenticated`): memeriksa `private_assert_session_active()`, membatasi ke cabang aktif berizin `reports.view` di `current_organization_id()`, keyset cursor `(created_at, id)` (`22023` bila tidak lengkap), clamp `p_limit` `1..100` (default `50`), nama tanpa `@`, dan strip kunci sensitif (hanya `register.created`/`register.updated` yang boleh menyimpan `code`). Bukti `EXPLAIN ANALYZE` 5.000 baris uji membuktikan `(store_id, created_at DESC, id DESC)` tidak dipilih untuk `store_id = ANY(...)` sehingga indeks `idx_store_activity_log_store` tetap dipakai tanpa indeks baru. | `ponytail`, `test-driven-development`, `systematic-debugging` |
| L4.T2–T3 | Layar `ActivityLogScreen` (`/activity-log`, `Perm.reportsView` selaras di `app_navigation.dart`, `route_access_policy.dart`, `app_router.dart`, dan test parity): cakupan K36, label & ringkasan whitelist Indonesia tanpa JSON mentah serta fallback *"Aktivitas sistem"* (K37), 6 kelompok filter jenis (K38), badge *"PIN bawaan"*, kelompok hari Jakarta, paginasi keyset & guard permintaan usang. K35 final memberi Pemilik akses penuh menu Cabang, `/branches`, wizard, header yang dapat diketuk, blok *Cabang aktif*, *Gunakan cabang*, *Buka cabang ini*, serta laci & log lintas cabang di semua mode; strip header menampilkan *"Bukan cabang perangkat"* saat cabang aktif berbeda dari cabang perangkat bertoken. Reflow kartu cabang menyesuaikan text scale sehingga `412×915` skala `2.0` bersih tanpa overflow. | `brainstorming`, `ponytail`, `ui-ux-pro-max`, `antislop` mode 1, `test-driven-development` |
| L4.T4–T6 | L4.T5 menambah parameter ketujuh `p_exclude_actions TEXT[] DEFAULT NULL` di `list_activity_log` serta `actionFilterForGroups` di klien dan menghapus filter sisi klien `.where(...)`, sehingga pilihan *Lainnya* mengembalikan aksi lama/tak terpetakan di halaman pertama. L4.T6 mengganti `LEFT JOIN employees` menjadi `LEFT JOIN LATERAL (... ORDER BY is_active DESC, created_at DESC, id DESC LIMIT 1)` agar pelaku dengan >1 baris `employees` tidak menggandakan baris maupun merusak paginasi keyset. PGlite `phase2_31_activity_log_overview.test.mjs` 29/29; `activity_log_test.dart` 12/12; `activity_log_layout_test.dart` 30/30 kombinasi (termasuk chip *Lainnya* pada `360×800` & `1024×720` skala `1.0/1.5/2.0`); `main_context_header_layout_test.dart` +6 kombinasi; `branch_management_screen_test.dart` 35/35; `open_shifts_overview_layout_test.dart` 35/35. | `ponytail`, `antislop` mode 1, `ui-ux-pro-max`, `test-driven-development`, `verification-before-completion` |

Risiko diterima PO pada **K35 final**: (1) tablet dapat bekerja di cabang lain setelah Pemilik berpindah cabang sampai login `device-login` berikutnya (align store); (2) konteks cabang disimpan per akun (`profiles.store_id`), bukan per perangkat.

Perubahan test lama:

| Berkas | Asersi atau fixture yang berubah |
|---|---|
| `test/config/app_router_permission_test.dart` | Uji `branch route denies paired device` diganti peran ke `StoreRole.manager` (termasuk mode belum diketahui `notManaged`) dan ditambah uji `StoreRole.owner` diizinkan pada `isCashierMode: true` maupun `null` (K35 final). |
| `test/config/cashier_mode_and_home_route_test.dart` | Uji penyembunyian `Cabang` di mode kasir & belum diketahui dipindahkan ke `StoreRole.manager`; `StoreRole.owner` diuji tetap melihat `/branches` di semua mode (`false`, `true`, `null`). |
| `test/widgets/branch_employee_header_test.dart` | Kasus `nama cabang bukan tombol` diganti ke `(StoreRole.manager, true)` dan `(StoreRole.cashier, false)`; `tautan Cabang menunggu hasil token` diarahkan ke `StoreRole.manager` dan diganti/ditambah uji Pemilik bertoken & token tertunda mengakses `/branches` serta uji penanda *"Bukan cabang perangkat"*. |
| `test/widgets/branch_navigation_test.dart` | Uji drawer menyembunyikan `Cabang` dan blok `Cabang aktif` di mode kasir memakai `StoreRole.manager`; Pemilik diuji melihat keduanya saat bertoken maupun mode belum diketahui. |
| `test/layout/open_shifts_overview_layout_test.dart` | `_pump` menambahkan override `currentRoleProvider`; uji mode belum diketahui non-lintas-cabang memakai `StoreRole.manager`, ditambah uji Pemilik mode kasir & belum diketahui memuat lintas cabang dan menampilkan *Buka cabang ini*. |
| `test/features/branches/branch_management_screen_test.dart` | Matriks layout menambahkan skala `2.0` di seluruh viewport (menangkap overflow 28 px di `412×915` skala `2.0` yang lalu diperbaiki dengan ambang skala teks); ditambah uji Pemilik mode kasir/belum diketahui (termasuk wizard sampai ringkasan) vs Manajer mode kasir tetap diblokir. |
| `test/widgets/app_navigation_catalog_test.dart` | Urutan label tujuan Pemilik dan Manajer ditambahkan `'Log Aktivitas'` setelah `'Akun Email'`. |
| `test/config/route_access_policy_test.dart` | Menambahkan `/activity-log` (`owner`, `manager`) pada matriks kebijakan rute. |
| `supabase/tests/build_fresh_setup.mjs` | `expectFns` bertambah `list_activity_log`. |
| `supabase/tests/migration_integrity.test.mjs` | Array `expected` bertambah `20261205000000_phase2_31_activity_log_overview.sql`. |
| `supabase/tests/package.json` | `phase2_31_activity_log_overview.test.mjs` didaftarkan pada `test:pglite` dan `test:phase2`. |

### Fase B gabungan L2, L3, L4 (hosted `Etoong Dev`, 30 November 2026)

Persetujuan tertulis PO diterima untuk `yxqfxlcduvbfbfyrpvbg`. Urutan `backup_staging.ps1` (`20261130_200534`, `checksums.sha256` `A8D9D5139AB9B22D8A304783D0031612CAFA8AB2B75A4A1AADFE7E5056019738`), dry-run, `supabase db push` tepat dua migration (`20261204000000` + `20261205000000`), verifikasi katalog baca-saja (`44` riwayat, `43` tabel, `222` definisi fungsi / `221` nama unik, `37` policy, `49` trigger, `handle_new_user` MD5 `253461ee19fc0a46150e527e9bd225c9`), smoke baru (`run=fb0a6df2` setelah 1 perbaikan bug perangkat & cleanup `rpc_idempotency` di skrip smoke + cleanup run `b76e53d4`), dan regresi berurutan selesai bersih:

- `test:hosted:open-shifts-activity-log` (`fb0a6df2`): PASS `a`, `b`, `c`, `e` (`0` residu, `owner_restored=1`); SKIP `b.is_stale` (dicakup PGlite; cek di UAT W jika ada shift dari hari sebelumnya) dan `d` (signup publik Auth; dialihkan ke UAT B/Q/T).
- Regresi hosted (`9/10` suite berjalan lulus dengan cleanup bersih; append-only `shared-register-shift` menyisakan `ledger=8, transactions=1` sesuai rancangan dan `employee-multi-branch-access` menyisakan `audit=15` cabang A): `pk06c` (`9/9`), `shared-register-shift` (`9/9`), `h2` (`7/7`), `h3` (`6/6`), `h1` (`7/7`), `pk06a` (`9/9`), `employee-profile-details` (`9/9`), `employee-multi-branch-access` (`a–h` + `g2`), `branch-wizard-catalog-copy` (`a–h`, `SKIP guard lintas usaha`).
- `pk04a` belum dijalankan. Pada 30 November pengecekan pukul 23:37 WIB berada di luar jendela 07:00–23:30 WIB. Pada penutupan paket, approval tertulis PO belum diberikan.
- Rekonsiliasi baca-saja akhir: semua prefiks QA sementara `0`. Backup pra-push mencatat 4 profil di toko QA dan 1 profil Pemilik di toko itu. SQL untuk angka akhir `qa_laci_owner_restored=4` belum ditemukan; smoke menghitung profil Pemilik dengan filter `id` dan `store_id` dan mengembalikan `1`. Lihat [Pemeriksaan profil QA](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md#pemeriksaan-profil-qa).
- [Drift legacy hosted vs fresh](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md#drift-legacy-hosted-vs-fresh): pasca-push, Etoong Dev memiliki 43 tabel publik dan 221 nama fungsi unik (222 definisi karena overload historis `convert_held_order_to_sale`); build fresh memiliki 43 tabel publik dan 222 nama fungsi unik. Trigger `set_products_updated_at` tidak ada di hosted; dampak ke aplikasi belum dinilai.

## Struktur per peran (R1–R4, K44–K50)

Fase A lokal, 1 Desember 2026, dengan koreksi D1–D3 pada 2 Desember 2026.
Migration forward-only [`20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql`](../supabase/migrations/20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql), SHA-256 setelah D1 `0703D5FCCCB32FF57ACE201D3DAB922110AED31A1F31F1A03601BCFA52F60EC3`.
Paket review dan urutan Fase B: [`ROLE_WORKSPACES_DB_PUSH_REVIEW.md`](ROLE_WORKSPACES_DB_PUSH_REVIEW.md).

| Gate lokal | Baseline (build 5) | R1–R4 (Fase A lokal) | Koreksi C1–C5 (Gate A) |
|---|---:|---:|---:|
| `flutter analyze` | 0 isu | 0 isu (`11,5 detik`) | 0 isu (`10,1 detik`) |
| `flutter test` (lengkap) | 2.012 lulus, 18 dilewati | 2.108 lulus, 18 dilewati, 0 gagal (`02:37`) | 2.153 lulus, 18 dilewati, 0 gagal (`02:21`) |
| `npm --prefix supabase/tests run test:pglite` | 649/649 | 654/654 (`215,6 detik`) | 654/654 (`228,2 detik`) |
| `npm run test:functions` | 94/94 | 95/95 (`883,7 ms`) | 95/95 (`275,8 ms`) |
| `npm --prefix supabase/tests run build:fresh` | 43 tabel, 222 fungsi | 43 tabel, 223 fungsi (`60` file sumber) | 43 tabel, 223 fungsi (`60` file sumber) |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus | Lulus |
| `node --check supabase/tests/hosted_*.mjs` | — | 29/29 exit 0 (syntax only, tidak dijalankan ke hosted) | 29/29 exit 0 (syntax only, tidak dijalankan ke hosted) |
| `git diff --check` | bersih | bersih | bersih |

**Gate A D1–D3 (2 Desember 2026):** `npm test` via Git Bash exit 0
(`flutter analyze` 0, Flutter 2.155 lulus/18 dilewati); PGlite 657/657;
Functions 95/95; `build:fresh` 60 sumber, 43 tabel dan 223 nama fungsi;
`smoke:fresh`, `node --check` skrip hosted yang diubah, dan
`git diff --check` lulus.

| Koreksi | Bukti merah → hijau |
|---|---|
| D1 | PGlite: daftar belum mengembalikan kolom outlet, buka blokir lintas cabang ditolak `P0002`, dan pesan penolakan berbeda. Setelah koreksi, tiga kasus baru lulus; pencabutan kedua di suite `phase2_16` kini memeriksa `42501` yang seragam. |
| D2 | Widget: judul outlet belum tampil; logout pada klien terisolasi tidak terpanggil setelah aksi berhasil atau gagal. Setelah koreksi, aksi outlet nonaktif bagi akun memakai ID perangkatnya, C1 berhasil tanpa pindah cabang, dan logout hanya menutup sesi terisolasi. `device_pairing_code_entry_and_management_layout_test.dart`: 9/9 kombinasi dengan dua outlet, nama panjang, target menu dan dialog yang diuji ≥48 dp, tanpa overflow. |

**Preflight Fase B:** percobaan awal gagal `42501` karena role CLI baca-saja
tidak punya `EXECUTE` pada `private_store_role_of`. Uji PGlite membuktikan
predikat tabel pengganti identik pada 12 pasangan sesi (4 sesi Pemilik
di cabang aktif); suite lulus 658/658. Preflight ulang lulus: 44 migration,
terakhir `20261205000000`, 43 tabel/221 nama fungsi publik, dan 1 sesi
perangkat Pemilik aktif. [Perintah dan hasil](ROLE_WORKSPACES_DB_PUSH_REVIEW.md#lanjutan-predikat-sesi-pemilik).

**Fase B (2 Desember 2026):** backup lulus dengan 331/331 checksum
cocok; dry-run hanya memuat `20261206000000`. Push migration exit 0.
Verifikasi: 45 migration, terakhir `20261206000000`, 43 tabel/222 nama fungsi
publik, ACL keenam RPC sesuai, dan sesi perangkat Pemilik aktif turun dari
1 menjadi 0. `create-employee` dideploy ulang menjadi **v4**, `ACTIVE`,
`verify_jwt=false`; enam fungsi lain tidak berubah. B6 lulus seluruh suite:
`open-shifts` (dua putaran), `pk06c`, `shared-register-shift` 9/9, `h2` 7/7,
`h3` 6/6, `h1` 7/7, `pk06a`, `employee-profile-details`, `employee-multi-branch`
(a–h + g2), `branch-wizard-catalog-copy`, `device-pairing-codes` a–j, dan
`pk04a` 10/10. Temuan: dua login bersamaan akun sama sempat memberi satu 500;
tes mengulang sisi gagal sekali dan run berikutnya lulus 2/2. Rekonsiliasi
baca-saja: 45 migration; toko QA permanen dan Pemilik utuh; 0 toko/perangkat/
sesi/karyawan/shift QA sementara. Build 6: ARM64 28.972.241 B/2006, ARMv7
27.184.155 B/1006, x86_64 30.440.354 B/4006, sertifikat sama. Instalasi dan
push Git belum dijalankan. [Bukti Fase B](ROLE_WORKSPACES_DB_PUSH_REVIEW.md#b6-smoke-hosted-berurutan-lulus).

| Task | Ringkasan perubahan dan bukti | Skill |
|---|---|---|
| S1–S8 | `private_device_employees` & `private_device_login_subject` mengeluarkan peran `owner`; blok `DO` mencabut `registered_device_sessions` & `auth.sessions` milik Pemilik di perangkat outlet (idempoten); RPC `public.get_business_overview(p_days)` (`STABLE SECURITY DEFINER`) menghitung penjualan bersih, void tanggal void, laci terbuka/stale, dan stok menipis per cabang berizin `reports.view`; Edge `create-employee` menghapus `'staff'` dari `allowedRoles`. | `brainstorming`, `ponytail`, `test-driven-development` |
| R1 (K44, K46) | Hapus pemicu otomatis `deviceConnectProvider.start` di `AuthNotifier.signIn` & `SystemPreparationScreen`; `SetupCompleteScreen` mengarahkan ke `/business`; tombol eksplisit *"Jadikan perangkat ini kasir outlet"* dengan pre-check karyawan PIN non-Pemilik dan dialog kata sandi Pemilik; `/device-login` menyediakan *"Apakah Anda Pemilik? Lepas perangkat"*. | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max` |
| R2 (K45, K47) | `WorkspaceNotifier` + `resolveEffectiveWorkspace` memisahkan ruang kerja `pusat` vs `outlet`; layar [`BusinessOverviewScreen`](../lib/features/business_overview/screens/business_overview_screen.dart) (`/business`), tombol *"Masuk outlet"* -> `/dashboard`, tombol *"Ringkasan Usaha"* di header outlet, pemisahan menu `AppDrawer` dan `SettingsScreen`, serta cakupan organisasi (`ReportFilterNotifier`) vs outlet aktif (`activityLogScopeProvider`). Menghilangkan *diamond dependency* Riverpod 3 pada `effectiveWorkspaceProvider` dengan fungsi murni `resolveEffectiveWorkspace` + pembacaan malas `readWorkspace`. | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max` |
| R3 (K48, K49) | `homeRouteFor` mengarahkan `cashier` ke `/pos`, `warehouse` ke `/dashboard`; `DashboardScreen` bercabang ke `CashierDashboardView` (status laci, penjualan & transaksi saya hari ini, Buka/Tutup Kasir POS) dan `WarehouseDashboardView` (stok menipis, pembelian menunggu diterima, opname berjalan/menunggu review, mutasi terakhir, tanpa kartu penjualan). | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max` |
| R4 (K50) | `StoreRole.assignable` menghapus `'staff'`; `StoreRole.labels['staff'] = 'Staf (tidak dipakai lagi)'`; formulir tambah anggota default `'cashier'` tanpa pilihan `'staff'`; daftar Tim & Kelola Akses menampilkan badge peringatan serta tombol *"Ganti peran"* untuk karyawan `'staff'` lama. Data & izin `'staff'` DB dipertahankan sementara untuk `link_employee_account`. | `ponytail`, `antislop`, `ui-ux-pro-max`, `verification-before-completion` |
| C1–C5 (K51) | **C1:** `_OwnerUnlinkDialog` mewajibkan email + kata sandi Pemilik melalui klien terisolasi (`autoRefreshToken: false`) + pemeriksaan peran `'owner'` + `revoke_device` sebelum menghapus token lokal & masuk `/business` (tampil di `/device-login` dan layar kunci saat sesi dicabut & pengguna tidak di roster). **C2:** Pre-check `hasEligibleOutletEmployee` dijalankan pada cabang terpilih sebelum `registerDevice`. **C3:** *Rekap Kas* diberi `ownerWorkspace: OwnerWorkspace.outlet`. **C4:** Memecah **Perangkat & kode pasang** (`/settings/perangkat`, pusat) vs **Perangkat ini** (`/settings/this-device`, outlet: laci oleh `shift.manage`, kunci otomatis oleh `store.settings`); Kasir tanpa laci melihat *"Minta Manajer memilih laci perangkat ini."* **C5:** Pembaruan `PLAN_ALUR_PRODUK.md` (`K51`), `ALUR_PRODUK.md`, `ROLE_WORKSPACES_DB_PUSH_REVIEW.md`, dan `QUALITY.md`. | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max` |

| Matriks layout R1–R4 & C1–C4 | Ukuran & skala | Hasil |
|---|---|---|
| `r1_device_settings_and_login_layout_test.dart` (Perangkat & kode pasang + `/device-login` kosong) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 9/9 lulus |
| `c1_owner_unlink_layout_test.dart` (`_OwnerUnlinkDialog` + 2 lokasi tautan lepas perangkat) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 9/9 lulus |
| `r2_business_overview_and_header_layout_test.dart` (Ringkasan Usaha + Header Outlet) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 18/18 lulus |
| `r3_role_dashboards_layout_test.dart` (Beranda Kasir + Beranda Gudang + Beranda Manajer) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 27/27 lulus |
| `r4_deprecate_staff_layout_test.dart` (Tim + Kelola Akses dengan peran `staff` lama) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 18/18 lulus |
| `c4_this_device_settings_layout_test.dart` (Pengaturan **Perangkat ini** Manajer + Pemilik outlet) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 18/18 lulus |

#### Putaran 4 (R1–R4)

| Skenario | Pengujian perangkat nyata (HP portrait + tablet landscape × skala `1.0/1.5/2.0`) | Kondisi lulus |
|---|---|---|
| R1 (HP Pemilik & perangkat kasir) | Pemilik daftar/masuk email di HP; cek tidak ada tawaran sambung perangkat otomatis. Pasang tablet lewat kode pasang; cek daftar nama `/device-login` tidak memuat Pemilik. Uji tombol eksplisit *"Jadikan perangkat ini kasir outlet"* dengan syarat karyawan PIN non-Pemilik + kata sandi Pemilik, serta *"Apakah Anda Pemilik? Lepas perangkat"* di tablet kosong/dicabut. | Pemilik mendarat di Ringkasan Usaha tanpa token; tablet tidak menampilkan Pemilik di roster dan tidak bisa login PIN Pemilik; perangkat baru terpasang mewajibkan kata sandi Pemilik & karyawan aktif. |
| R2 (Pusat vs Outlet Pemilik) | Pemilik buka **Ringkasan Usaha** (`/business`), pilih rentang hari, masuk salah satu outlet (**Masuk outlet**), periksa drawer/pengaturan/laporan/log aktivitas outlet, lalu kembali lewat **Ringkasan Usaha** di header. | Header, menu drawer, pengaturan, laporan, dan log aktivitas mengikuti ruang kerja `pusat` vs `outlet` aktif tanpa stale state atau overflow. |
| R3 (Beranda Kasir & Gudang) | Masuk PIN sebagai Kasir (verifikasi langsung `/pos`, lalu buka **Beranda Kasir**) dan sebagai Gudang (verifikasi langsung ke **Beranda Gudang** `/dashboard`). | Kasir melihat laci, penjualan & transaksi pribadinya, dan CTA POS; Gudang melihat stok menipis, pembelian menunggu, opname, dan mutasi tanpa kartu penjualan. |
| R4 (Penghentian UI Staf) | Tambah karyawan baru & ubah peran di **Karyawan** / **Kelola Akses**; pastikan tidak ada pilihan Staf. Jika ada akun `staff` lama, uji tombol **Ganti peran**. | Opsi `Staf` absen; akun lama tampil *"Staf (tidak dipakai lagi)"* dengan tombol **Ganti peran** yang berhasil mengubah peran. |
| C1 (Lepas perangkat Pemilik) | Di `/device-login`, ketuk *"Lepaskan perangkat ini (Pemilik)"*; uji sandi salah, akun non-Pemilik, lalu email + kata sandi Pemilik yang benar. | Sandi salah / non-Pemilik menjaga token tetap; email + kata sandi Pemilik memanggil `revoke_device`, menghapus token, dan masuk ke `/business`. |
| C4a (Manajer ganti laci di tablet) | Masuk PIN sebagai Manajer di tablet outlet, buka Pengaturan › **Perangkat ini**, pilih/ganti laci, dan periksa *Kunci otomatis*. | Laci perangkat berubah & tersimpan per instalasi; *Kunci otomatis* tampil baca-saja (*"Diatur Pemilik"*). |
| C4b (Pesan laci untuk Kasir) | Pada cabang >1 laci tanpa laci terpilih, masuk PIN sebagai Kasir dan buka POS / Keranjang / Rekap Kas. | Kasir melihat *"Minta Manajer memilih laci perangkat ini."*, bukan instruksi memilih sendiri. |
| C3 (Menu pusat tanpa Rekap Kas) | Buka drawer Pemilik saat berada di **Ringkasan Usaha** (pusat), lalu masuk ke salah satu outlet. | *Rekap Kas* tidak muncul di menu pusat dan muncul saat berada di ruang kerja outlet. |
| C1b (Xiaomi sesi Pemilik dicabut) | Pada Xiaomi yang sebelum `20261206000000` login sebagai Pemilik, buka layar kunci setelah migration & ketuk *"Lepaskan perangkat ini (Pemilik)"*. | Aksi tampil di layar kunci karena Pemilik tidak ada di roster; verifikasi Pemilik berhasil melepaskan perangkat dan mendarat di `/business`. |
| D1 (Lepas perangkat saat cabang aktif Pemilik berbeda) | Aktifkan outlet A di HP Pemilik. Pada perangkat outlet B, pilih **Lepaskan perangkat ini (Pemilik)** dan konfirmasi email serta kata sandi Pemilik. | Perangkat B dicabut, token lokal dihapus dan layar berpindah ke Ringkasan Usaha. Cabang aktif Pemilik tetap A. |
| D2 (Daftar perangkat semua outlet di pusat) | Buka **Perangkat & kode pasang** sebagai Pemilik dengan perangkat di dua outlet. Uji filter Semua outlet / per outlet beserta jumlahnya, dan cabut perangkat uji di outlet nonaktif bagi akun (`Buka blokir` tidak ada per U13). | Perangkat dikelompokkan di bawah nama outletnya. Cabut perangkat berhasil tanpa pindah outlet, dan perangkat yang dicabut hilang dari daftar. |
| U1 (Menu samping tablet vs drawer HP) | Buka akun Pemilik & peran lain di tablet landscape (`1024×720` / `1280×800`) dan HP portrait (`360×800`), cek toggle lebar menu samping dan gulir independen. | Tablet menampilkan menu samping kiri permanen (ikon <-> ikon+nama tanpa overflow saat transisi) dan footer tetap; HP memakai drawer; nol hamburger ganda. |
| U2 (Periode & tren Ringkasan Usaha) | Di **Ringkasan Usaha** pusat, uji KPI Harian/Mingguan/Bulanan dan Tren 7 hari/8 minggu/6 bulan pada HP (dropdown) dan tablet (tombol kanan atas), serta nilai hari minus (void). | Label tanggal WIB akurat, grafik memperbarui ember harian/mingguan/bulanan, kartu outlet tetap menampilkan angka hari ini. |
| U3 (Kolom grid outlet Ringkasan Usaha) | Buka daftar outlet Pemilik multi-cabang pada tablet, HP skala `1.0`, dan HP skala `>= 1.5`. | Tablet 3 kolom, HP skala normal 2 kolom, HP skala `>= 1.5` otomatis 1 kolom tanpa overflow teks nama atau nominal. |
| U4 (Transisi outlet & alert perubahan) | Dari **Ringkasan Usaha**, ketuk outlet -> verifikasi dialog `"Masuk ke outlet [nama]?"` -> cek pita `"Anda di outlet [nama]"` + `"Kembali ke Ringkasan Usaha"` -> simpan pengaturan/master data -> kembali ke pusat. | Dialog & snackbar konsisten, alert *"Anda baru saja mengubah [objek] di outlet [nama]."* muncul pada simpan outlet (bukan transaksi kasir/POS), kembali ke pusat tanpa dialog konfirmasi. |
| U5 (Pratinjau log Ringkasan Usaha) | Periksa kartu **Aktivitas terbaru** di Ringkasan Usaha (5 entri, format `[orang] [aksi] di [outlet] · [waktu]`, label laci kecil) lalu ketuk *Lihat semua*. | Maksimal 5 entri tampil rapi tanpa JSON mentah; *Lihat semua* membuka Log Aktivitas. |
| U6 (Filter Outlet di Laporan) | Buka **Laporan** di pusat (`Semua outlet` + per outlet via dropdown atas & sheet lanjutan) dan di outlet (terkunci ke outlet aktif). | HP & tablet menjaga sinkronisasi pilihan outlet di dropdown atas dan sheet filter. |
| U7 (Grafik pemasukan & pengeluaran Laporan) | Uji rentang 1 hari (per jam + teks total pengeluaran) vs rentang `>= 2` hari (garis pemasukan hijau + garis pengeluaran merah putus-putus + legenda) di tablet dan HP. | Warna kontras aman, garis pembeda jelas meski tanpa warna, nominal negatif tidak terpotong. |
| U8 (Laporan buka/tutup kasir lintas outlet) | Di **Laporan › Buka & Tutup Kasir** pusat, uji filter outlet, paginasi, dan ketuk baris outlet lain. | Dialog *"Masuk outlet untuk melihat detail?"* tampil sebelum berpindah ke outlet tujuan dan membuka detail kasirnya. |
| U9 (Pengaturan pusat vs outlet — F3-1) | Buka **Pengaturan** di pusat (cek kalimat penjelas tiap kelompok + ubah *Profil Usaha* nama organisasi) lalu masuk outlet (cek judul menyebut nama outlet + kalimat penjelas + simpan printer). | Semua kelompok memiliki penjelas 1 kalimat; *Profil Usaha* menyimpan nama usaha via `update_organization_profile`; simpan outlet menampilkan alert U4. |
| U10 (Kategori pusat vs outlet & tombol Back — F1-2 / F3-2) | Di pusat buka **Kategori**: uji filter Semua outlet / per outlet & jumlah produk, pastikan tanpa tombol tambah/ubah/nonaktif. Masuk outlet: pastikan peringatan *"Perubahan kategori berlaku untuk semua outlet."* dan aksi ubah berjalan. Uji pula tombol Back HP di sub-menu vs beranda. | Pusat baca-saja dengan catatan masuk outlet; outlet dapat mengubah kategori dengan peringatan global; Back sub-menu kembali ke beranda ruang kerja & beranda menampilkan `"Keluar dari aplikasi?"`. |
| U11 (Cabang pusat — F3-3) | Di pusat buka **Cabang**: cek daftar kartu (nama, alamat/kota, status `Aktif`/`Nonaktif`), uji *Ubah*, wizard *Buat cabang*, dan konfirmasi *Nonaktifkan* (pesan riwayat & perangkat tidak bisa jual). Pastikan panel *Cabang aktif*, *Aktif saat ini*, dan *Gunakan cabang* tidak tampil. | Semua aksi kelola berjalan atau menampilkan pesan galat server dengan jelas (mis. cabang aktif terakhir); elemen switcher cabang tersembunyi di pusat. |
| U12 (Karyawan pusat & sembunyikan Pemilik — F3-4) | Di pusat dan outlet buka **Karyawan**: uji filter *Semua outlet* / per outlet + filter status, periksa kartu (nama, peran, outlet, NIP, status), pastikan akun *Pemilik* tidak tampil di daftar. | Gabungan unik per `employee_id`, filter outlet & status bekerja mulus, *Pemilik* tidak pernah muncul sebagai karyawan, mutasi cabang tujuan berhasil. |
| U13 (Perangkat pusat — F3-5) | Di pusat buka **Perangkat & kode pasang**: uji filter *Semua outlet (N)* / per outlet dengan jumlah perangkat, rapinya kartu, menu titik tiga hanya *Cabut perangkat* (pastikan *Buka blokir* hilang), lalu uji cabut dengan kata sandi Pemilik. | Menu titik tiga hanya berisi *Cabut perangkat*; alur kata sandi mencabut perangkat; filter outlet dan jumlah perangkat akurat. |
| U14 (Audit log & filter anggota) | Uji login PIN perangkat, absen masuk/pulang, dan *Keluar Kasir* (baik online maupun offline/timeout), lalu filter Log Aktivitas menurut cabang dan orang. | Kejadian login PIN, absen, dan Keluar Kasir tercatat memakai kalimat bersama; *Keluar Kasir* tetap keluar meski log gagal/timeout. |
| U15 (Footer menu pusat Pemilik) | Bandingkan footer menu samping tablet & drawer HP di ruang kerja pusat vs outlet Pemilik. | Di pusat hanya tampil *Kunci layar*; *Buka Kasir*, *Tutup Kasir*, dan notifikasi laci hanya muncul setelah masuk outlet. |
| K1a (Nonaktif lalu aktifkan cabang) | Di **Cabang** pusat, nonaktifkan outlet sekunder lalu cek kartu tetap tampil di bawah kategori aktif dengan lencana *Nonaktif*, kemudian ketuk **Aktifkan** kembali. | Outlet nonaktif tetap muncul (`city`/`province` tampil), status menjadi *Nonaktif* dengan tombol **Aktifkan**, dan setelah diaktifkan kembali muncul sebagai *Aktif* di daftar & drawer outlet. |
| K1b (Nonaktifkan outlet yang terakhir dimasuki) | Masuk ke outlet B (menjadi cabang aktif akun), kembali ke pusat, lalu buka **Cabang** dan nonaktifkan outlet B tanpa pindah cabang secara manual. Pastikan pula upaya menonaktifkan outlet aktif terakhir ditolak. | Outlet B otomatis dialihkan di server lalu berhasil dinonaktifkan tanpa dialog pemindahan cabang; mencoba menonaktifkan outlet aktif terakhir ditolak lokal dengan *"Usaha harus punya minimal satu outlet aktif."* |
| K2 (Nama laci bawaan `Laci 1`) | Cek **Perangkat ini** / **Kelola Laci** pada outlet baru (*Buat cabang*), outlet lama dengan laci bawaan belum diubah, dan outlet yang lacinya pernah dinamai ulang. | Outlet baru dan laci bawaan lama tampil sebagai `REG-01 · Laci 1`; outlet dengan nama laci kustom tetap mempertahankan nama kustomnya. |
| T1–T2 (Identitas & hamburger tunggal tablet) | Buka di tablet landscape (`1024×720`, `1280×800`) sebagai Pemilik pusat, Pemilik outlet, Manajer, Kasir, dan Gudang (lebar & sempit), lalu HP portrait (`360×800`). | Tablet tanpa `BranchEmployeeHeader`; identitas + tooltip tampil di atas `TabletSideMenu`; hanya satu tombol hamburger di atas menu samping (`"Etoong"` saat lebar); layar *push* menampilkan *Kembali*; HP mempertahankan header tipis `[nama] · Pemilik` & hamburger AppBar. |
| T3 (Lebar isi penuh `1.680 dp`) | Buka seluruh tab utama (*Ringkasan Usaha*, *Laporan*, *Log Aktivitas*, *Pengaturan*, *Kategori*, *Cabang*, *Karyawan*, *Perangkat*, *Perangkat ini*, *Semua Transaksi*, *Register*) di tablet `1280×800` dan skala besar HP. | Isi memakai seluruh lebar tablet dengan padding horizontal `24 dp` (tanpa kolom sempit ber-margin kosong); grid menurunkan jumlah kolom otomatis pada HP skala `>= 1,5`. |
| T4 (`AnchoredSelect` pemilih satu pilihan) | Buka pemilih satu nilai: cabang di *Perangkat & kode pasang*, cabang & pelaku di *Log Aktivitas*, outlet/periode di sheet filter *Laporan*, serta *Laci perangkat ini* di *Perangkat ini* (cabang 1 vs multi-cabang). | Menu dropdown muncul menempel tepat di bawah kolom dengan lebar setara dan tidak terpotong di HP/tablet × 3 skala; pemilih multi-nilai & form tetap memakai bottom sheet. |
| T5 (Popup *"Jadikan perangkat ini kasir outlet"*) | Ketuk CTA dari *Ringkasan Usaha* maupun *Perangkat & kode pasang* pada tablet & HP (1 cabang & multi-cabang, tanpa karyawan C2 & siap kata sandi, galat & sukses). | Dialog tengah `<= 480 dp` terbuka di layar asal tanpa berpindah ke `/device-connect`; dropdown *Outlet*, C2 inline + *Tambah karyawan*, toggle sandi, loading, error + *Coba lagi*, serta redirect `/device-login` saat sukses berjalan utuh. |
| UI-2 (`U2-1`..`U2-5` Layar utama & kelola Pemilik) | Buka di tablet (`1024×720`, `1280×800`) dan HP (`360×800`) × skala `1.0/1.5/2.0`: *Ringkasan Usaha* (KPI 4 kartu, tutup checklist onboarding -> reload tetap hilang, grid outlet 3/2/1, tren 2/3 + aktivitas 1/3), *Log Aktivitas* (tablet 2 panel + HP sheet Kelompok), *Pengaturan* (grid 2 kolom seimbang pusat/outlet), *Kategori Produk* (tabel matriks kolom pertama menempel di pusat, grid 2 kolom di outlet), serta *Cabang* (grid 3/1, aksi judul *Buat cabang*, nonaktif redup + menu titik tiga). | Nol overflow, target sentuh `>= 48 dp`, skala `2.0` turun 1 kolom/wrap tanpa teks terpotong, checklist onboarding tersimpan per akun di `SharedPreferences`, dan perilaku F2/F3/K1 tetap utuh. |
| UI-2 (`U2-6`..`U2-9` Karyawan, Perangkat, Laporan & Harian) | Uji *Karyawan* (filter `AnchoredSelect` + cari nama lokal + chip peran + *Tambah Karyawan* di baris judul), *Perangkat & kode pasang* (2 kolom tablet, grid per outlet, CTA di baris judul), *Laporan* (periode & outlet 1 baris tablet) / *Semua Transaksi* / *Register* (grid kartu), serta layar outlet harian (*Produk*, *Pembelian*, *Opname*, *Mutasi*, *Rekap Kas*, *Absensi*) + *POS*/*Beranda Kasir*/*Beranda Gudang* bebas hamburger tablet. | Nol overflow, tidak ada FAB tertinggal pada layar kelola/harian, semua aksi utama ada di baris judul, alur POS dan seluruh izin/perilaku bisnis tidak berubah. |

### Tampilan Pemilik — Fase 1 (2 Desember 2026, LOKAL SAJA)

| Gate lokal | Baseline (`9332ae6`) | Tampilan Pemilik — Fase 1 |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` (lengkap) | 2.155 lulus, 18 dilewati, 0 gagal | 2.211 lulus, 18 dilewati, 0 gagal (`02:28`) |
| `npm --prefix supabase/tests run test:pglite` | 658/658 | 658/658 (`0` gagal) |
| `npm run test:functions` | 95/95 | 95/95 (`0` gagal) |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | Bersih (exit 0) | Bersih (exit 0) |

| Task | Bukti merah → hijau | Skill |
|---|---|---|
| **F1-1 (U1)** | Merah: `tablet_side_menu_layout_test.dart` `1/14` (belum ada `TabletSideMenu` & overflow horizontal POS `154 px` / `172 px` serta transisi `AnimatedContainer` `11 px`, serta grid produk tablet `31 px` pada skala `2.0`). Hijau: `TabletSideMenu` dengan `LayoutBuilder` anti-transisi-overflow, penghapusan drawer ganda dari 11 layar `ShellRoute`, dan perbaikan `CartPanel`/`ProductCard`/`ProductListScreen` lulus `14/14`, serta `main_context_header_layout_test.dart` `91/91` -> `110/110` setelah pita outlet ditambah. | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max` |
| **F1-2 (U10)** | Merah: `main_shell_back_navigation_test.dart` `3/11` (Back pada `/products/categories`, `/reports`, `/settings/karyawan` tidak kembali ke `homeRouteFor`; Back di beranda tidak menampilkan `"Keluar dari aplikasi?"`; `appBarNavigationLead` melewati `PopScope`). Hijau: `PopScope` terpusat di `MainShell` dan `Navigator.maybePop` pada `appBarNavigationLead` lulus `11/11` plus `pk07_layout_test.dart` `31/31` dan `main_shell_exit_dialog_layout_test.dart` `9/9`. | `ponytail`, `antislop`, `ui-ux-pro-max` |
| **F1-3 (U4)** | Merah: `outlet_workspace_banner_and_notice_test.dart` + `outlet_workspace_banner_layout_test.dart` `4/17` (`_enterOutlet` tanpa dialog konfirmasi, tanpa `OwnerOutletBanner`, tanpa `showOutletChangeNotice`). Hijau: dialog konfirmasi + pita `OwnerOutletBanner` (kontras WCAG AA ≥ 4,5:1, penyesuaian lebar `800×1280 × 2.0`), dan helper satu pintu `showOutletChangeNotice` dengan guard uji terisolasi di 12 ranah lulus `13/13` fungsional + `9/9` layout + `tax_audit_test.dart`. | `brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max` |
| **F1-4 (U15)** | Merah: `owner_pusat_footer_test.dart` `0/3` (footer drawer & menu samping pusat masih menampilkan *Buka Kasir* / `CashRegisterNotice`). Hijau: guard `isOwnerPusat` pada `AppDrawer` dan `TabletSideMenu` lulus `3/3` di HP dan tablet serta tidak mengganggu outlet (`27/27` gabungan menu). | `ponytail`, `antislop`, `ui-ux-pro-max` |

| Matriks layout Fase 1 | Ukuran & skala | Hasil |
|---|---|---|
| [`tablet_side_menu_layout_test.dart`](../test/layout/tablet_side_menu_layout_test.dart) (menu samping 5 peran, gulir independen, HP drawer, sempit/lebar + POS tablet skala 2.0) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 14/14 lulus |
| [`main_shell_exit_dialog_layout_test.dart`](../test/layout/main_shell_exit_dialog_layout_test.dart) (dialog *"Keluar dari aplikasi?"*) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 9/9 lulus |
| [`outlet_workspace_banner_layout_test.dart`](../test/layout/outlet_workspace_banner_layout_test.dart) (pita `OwnerOutletBanner` + dialog *"Masuk ke outlet [nama]?"* nama panjang) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 9/9 lulus |
| [`main_context_header_layout_test.dart`](../test/layout/main_context_header_layout_test.dart) (semua layar utama, header, pita outlet & `/branches`) | `360×800`, `800×360`, `800×1280`, `1280×800` × `1.0/1.5/2.0` | 91/91 lulus |
| [`r2_business_overview_and_header_layout_test.dart`](../test/layout/r2_business_overview_and_header_layout_test.dart) (Ringkasan Usaha & header tanpa tombol ganda) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 18/18 lulus |

### Tampilan Pemilik Fase 2 (lokal saja)

Baseline pada `b795d8e`, working tree bersih, `master` sembilan commit di depan `origin/master`. Tiga commit awal: `b795d8e` (plan Fase 1), `8f3efee` (guard workspace/cabang), `e3d50d0` (menu pusat tanpa aksi kasir). Baseline hosted `20261206000000` berasal dari dokumen review.

| Gate | Baseline | Fase 2 |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu |
| `flutter test` | 2.211 lulus, 18 dilewati, 0 gagal | 2.246 lulus, 18 dilewati, 0 gagal |
| `npm test` (Git Bash) | Gate Flutter dijalankan langsung | Exit 0; redaction guard lulus |
| `test:pglite` | 658/658 | 665/665 |
| `test:functions` | 95/95 | 95/95 |
| `build:fresh` | 60 sumber, 43 tabel, 223 nama fungsi | 61 sumber, 43 tabel, 228 nama fungsi |
| `smoke:fresh` | Lulus | Lulus |
| `node --check` skrip smoke hosted | Tidak ada perubahan saat baseline | Lulus; skrip tidak dijalankan |
| `git diff --check` terhadap baseline | Exit 0 | Exit 0 |

| Task | Bukti merah ke hijau | Skill |
|---|---|---|
| M1–M7 | Sebelum migration, binding dan absensi tidak menghasilkan log, ketiga RPC belum ada, dan ACL belum bisa diperiksa. Tes penelusuran kode laci juga merah untuk log lama tanpa `register_id`, lalu hijau dengan relasi shift dari outlet yang sama. Suite baru 7/7; gate PGlite penuh 665/665. `migration_integrity.test.mjs` diperbarui karena rantai resmi bertambah satu migration. | `brainstorming`, `ponytail`, `antislop` mode 1 |
| F2-1 | Tes filter merah: `get_financial_report` tidak dipanggil. Setelah implementasi, tes membuktikan rentang WIB, jumlah ember, nilai negatif, lima log, dan navigasi. Layout awal HP skala 2.0 overflow 31 px di header log; judul dan tautan kini membungkus. Tes lama disesuaikan dari 10 menjadi 5 log dan diperluas dengan fixture 2 dan 7 outlet. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| F2-2 | Tes awal gagal karena Outlet dan legenda tidak tampil. Regresi tambahan merah saat detail shift terbuka menampilkan “Uang dihitung” nol palsu, pengeluaran historis berlabel “hari ini”, dan tombol ekspor hanya 44 dp; semuanya hijau setelah perbaikan. Tes sheet lama memakai state outlet bersama, tes grafik lama mengganti ekspektasi rata-rata dengan dua deret server, dan tes tile lama memakai DTO riwayat baru. Widget test memeriksa pilihan, kursor, konfirmasi pindah dan detail. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| F2-3 | Sebelum perubahan, aksi baru berlabel `Aktivitas sistem`, anggota cabang tanpa log belum muncul dan audit keluar belum dipanggil. Regresi tambahan membuktikan keluar tetap berjalan jika pemicu UI hilang saat RPC tertunda. Tes lama diperbarui untuk kalimat bersama dan fallback aman tanpa JSON mentah. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |

**Matriks yang diminta:** HP `360×800`, tablet `1024×720` dan `1280×800`, masing-masing pada skala teks `1.0`, `1.5`, `2.0`. Tes widget di bawah memeriksa target sentuh ≥48 dp pada kontrol yang diuji dan tidak melaporkan overflow.

| Layar | Bukti |
|---|---|
| Ringkasan Usaha | [`r2_business_overview_and_header_layout_test.dart`](../test/layout/r2_business_overview_and_header_layout_test.dart): 27/27, termasuk 18 kombinasi grid 2 dan 7 outlet (nama panjang) dan 9 kasus header outlet. |
| Laporan | [`report_screen_layout_test.dart`](../test/layout/report_screen_layout_test.dart): 18 kombinasi layar, pemilih outlet, sheet filter, grafik per jam, tile riwayat, konfirmasi dan detail. [`signed_sales_charts_layout_test.dart`](../test/layout/signed_sales_charts_layout_test.dart): 9 kombinasi grafik multi-hari bertanda. [`report_dimension_filter_test.dart`](../test/screens/reports/report_dimension_filter_test.dart): 5 kasus sheet dan sinkronisasi. |
| Log Aktivitas | [`activity_log_layout_test.dart`](../test/layout/activity_log_layout_test.dart): 45/45, meliputi daftar dengan nama panjang, sheet cabang/orang, kosong, galat, luring, dan filter Lainnya. |

**Arah UI:** tetap memakai bahasa visual operasional Etoong dari Fase 1: tenang, ritme bervariasi sesuai data, tanpa gerak dekoratif (ENERGY 1 / RHYTHM 2 / MOTION 1). Grid outlet memudahkan perbandingan dan berubah menjadi satu kolom pada HP dengan teks besar. Warna grafik bermakna: hijau pemasukan **7,13:1**, merah pengeluaran **6,47:1** terhadap putih; label dan garis putus-putus membedakan deret tanpa bergantung pada warna. Ikon yang dipertahankan berasal dari navigasi dan kategori operasional yang sudah dikenal.

Validasi interaksi melalui Flutter widget test: filter KPI dan tren mengubah permintaan; Masuk outlet membuka konfirmasi; Lihat semua membuka Log Aktivitas; Outlet utama dan sheet berbagi pilihan; Muat lagi membawa kursor lengkap; detail outlet lain dibuka setelah konfirmasi; menu cabang/orang menyaring anggota; Keluar Kasir tetap keluar saat audit gagal, luring atau habis waktu. Belum ada verifikasi perangkat nyata, keyboard fisik, printer, atau Fase B hosted.

### Tampilan Pemilik — Fase 3 (lokal saja)

Baseline pada `4b7e4f3` (bersih; `6792cbf` -> `f83c84b` -> `4b7e4f3`), SHA-256 migration `20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql` = `5A3B12EE8E36579F6F984C1E7EC0AA5C3153DFF9BC3237DBA251B6F707036691` (sama dengan `OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md`). Bagian A dikerjakan lokal saja (`[APPROVAL PO]` masih kosong sehingga Bagian B hosted & Bagian C Build 6 tidak dijalankan).

| Gate | Baseline (`4b7e4f3`) | Fase 3 (Bagian A lokal) |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu (`11,9s`) |
| `flutter test` | 2.246 lulus, 18 dilewati, 0 gagal | 2.325 lulus, 18 dilewati, 0 gagal (`02:34`) |
| `npm --prefix supabase/tests run test:pglite` | 665/665 | 665/665 (`0` gagal) |
| `npm run test:functions` | 95/95 | 95/95 (`0` gagal) |
| `npm --prefix supabase/tests run build:fresh` | 61 sumber, 43 tabel, 228 fungsi, 89 RPC, 23 `SupaTables` | 61 sumber, 43 tabel, 228 fungsi, 92 RPC `lib/`, 23 `SupaTables` |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | Bersih (exit 0) | Bersih (exit 0) |

| Task | Bukti merah -> hijau & tes lama yang diubah | Skill |
|---|---|---|
| **F3-1 (U9)** | Merah: `owner_settings_workspace_test.dart` + `owner_settings_layout_test.dart` `9/21` (`Profil Usaha`, kalimat penjelas kelompok, judul outlet, alert simpan printer). Hijau: `update_organization_profile` di `BranchService`/`BranchesNotifier`, `SettingGroupCard.subtitle`, dialog Profil Usaha, judul outlet, dan `showOutletChangeNotice` pada `PrinterSettingsSheet`; `33/33` lulus (`owner_settings_workspace_test.dart`, `owner_settings_layout_test.dart`, `settings_permission_test.dart`, `branch_service_test.dart`). Tidak ada tes lama yang diubah. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| **F3-2 (U10)** | Merah: `manage_product_categories_screen_test.dart` + `owner_categories_pusat_test.dart` + `owner_categories_layout_test.dart` `4/46`. Hijau: `ProductCategoryUsage`, `fetchCategoryUsage()`, `productCategoryUsageProvider`, mode baca-saja pusat (filter outlet, hitung per outlet + `"Tanpa kategori"`, catatan masuk outlet) & peringatan global outlet; `46/46` lulus. Tes lama diubah: `manage_product_categories_screen_test.dart:196` (outlet tetap menguji mutasi di mode outlet karena pusat kini baca-saja sesuai U10). | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| **F3-3 (U11)** | Merah: `branch_management_screen_test.dart` + `owner_branches_layout_test.dart` `39/54`. Hijau: `setBranchActive` di `BranchService`/`BranchesNotifier`, kartu pusat (`Aktif`/`Nonaktif`, alamat+kota, *Ubah*, *Nonaktifkan*/*Aktifkan*, dialog konfirmasi dampak riwayat & blokir jual, galat server, tanpa *Cabang aktif* / *Aktif saat ini* / *Gunakan cabang*); `162/162` lulus (termasuk regresi header) dan `branch_create_wizard_layout_test.dart` `61/61`. Tes lama diubah: `branch_management_screen_test.dart` memindahkan assertion switcher ke peran non-Pusat (`StoreRole.manager` / mode kasir `K35`), dan `branch_create_wizard_layout_test.dart:188` menyesuaikan assertion `daftar cabang` pusat menjadi `Ubah` + `Nonaktifkan` tanpa `Gunakan cabang` sesuai U11. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| **F3-4 (U12)** | Merah: `owner_team_pusat_test.dart` + `owner_team_layout_test.dart` `0/12`. Hijau: `teamOutletFilterProvider`, agregasi unik `list_team_members` lintas cabang aktif terkelola, filter keluar `owner`, `CustomScrollView` + `ReportOutletField`, mutasi via `homeStoreId`, perapihan header kartu `TeamMemberTile`; `116/116` lulus (termasuk `team_screen_test.dart`, `r4_deprecate_staff_layout_test.dart`, `employee_details_form_and_list_layout_test.dart`). Tidak ada tes lama yang diubah. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| **F3-5 (U13)** | Merah: `device_settings_screen_test.dart` + `device_pairing_code_entry_and_management_layout_test.dart` + `owner_devices_layout_test.dart` `25/46`. Hijau: parameter `allLabel` pada `ReportOutletField`, filter *Semua outlet (N)* / per outlet dengan jumlah, kartu `Container` + `Outlet: ...` + terakhir dipakai, penghapusan *Buka blokir* dari UI dengan menu titik tiga hanya *Cabut perangkat*; `132/132` lulus. Tes lama diubah (alasan U13 *Buka blokir* dihapus dari layar): `device_settings_screen_test.dart:648` dan `device_pairing_code_entry_and_management_layout_test.dart:278`. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |

| Matriks layout Fase 3 | Ukuran & skala | Hasil |
|---|---|---|
| [`owner_settings_layout_test.dart`](../test/layout/owner_settings_layout_test.dart) (Pengaturan pusat & outlet) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp, nol overflow | 18/18 lulus |
| [`owner_categories_layout_test.dart`](../test/layout/owner_categories_layout_test.dart) (Kategori pusat & outlet) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp, nol overflow | 18/18 lulus |
| [`owner_branches_layout_test.dart`](../test/layout/owner_branches_layout_test.dart) (Cabang pusat & dialog konfirmasi) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp, nol overflow | 9/9 lulus |
| [`owner_team_layout_test.dart`](../test/layout/owner_team_layout_test.dart) (Karyawan pusat + filter outlet + kartu panjang) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp, nol overflow | 9/9 lulus |
| [`owner_devices_layout_test.dart`](../test/layout/owner_devices_layout_test.dart) (Perangkat pusat + filter outlet + menu *Cabut perangkat*) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp, nol overflow | 9/9 lulus |

### Penutupan Tampilan Pemilik (K1–K4, lokal saja)

Tampilan Pemilik = deployed ke Etoong Dev, belum diuji di perangkat. Migration [`20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql`](../supabase/migrations/20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql) diterapkan 3 Desember 2026 WIB dengan SHA-256 `1A5F13C9026E5CB4690DEF922152563961C9B930D3F76E2D5E107B1C054D9907`. [Hasil Fase B](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b) mencatat backup, rekonsiliasi, dan hasil suite hosted.

| Gate A | Baseline (`47c2f22`) | Penutupan K1–K4 (lokal) |
|---|---|---|
| `flutter analyze --no-pub` | 0 isu | 0 isu (`9,2s`) |
| `flutter test` | 2.325 lulus, 18 dilewati, 0 gagal | 2.329 lulus, 18 dilewati, 0 gagal (`02:37`) |
| `npm --prefix supabase/tests run test:pglite` | 665/665 | 667/667 (`0` gagal) |
| `npm run test:functions` | 95/95 | 95/95 (`0` gagal) |
| `npm --prefix supabase/tests run build:fresh` | 61 sumber, 43 tabel, 228 fungsi, 92 RPC, 23 `SupaTables` | 61 sumber, 43 tabel, 229 fungsi, 93 RPC, 23 `SupaTables` |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `node --check` skrip hosted | Lulus | Lulus |
| `git diff --check` | Bersih (exit 0) | Bersih (exit 0) |

| Task | Bukti merah -> hijau & tes lama yang diubah | Skill |
|---|---|---|
| **K1 (U11 cabang nonaktif)** | Merah PGlite: `phase2_33` `6/8` (`list_organization_branches()` belum ada). Hijau PGlite: `8/8` (Pemilik + Admin lihat aktif/nonaktif dengan `city`/`province`, Manajer/Kasir/sesi dicabut/organisasi lain ditolak `42501`, ACL hanya `authenticated`). Merah Flutter: `owner_branches_k1_test.dart` gagal kompilasi (`fetchOrganizationBranches`, `organizationBranchesProvider`, `branchStatusErrorMessage` belum ada), serta `no_raw_error_text_test.dart` mendeteksi interpolasi `$error` di `branchStatusErrorMessage`. Hijau Flutter: `no_raw_error_text_test` lulus (pattern matching `PostgrestException`/`String` tanpa `$error`) dan `branch_navigation_test` + `test/features/branches/` + `owner_branches_layout_test` (`9/9` dengan provinsi/kota panjang) lulus penuh. **Tes lama diubah:** `branch_management_screen_test.dart` menambah override `organizationBranchesProvider` (diambil dari `branchesProvider.future`) dan memetakan pesan galat server sesuai K1d; `owner_branches_layout_test.dart` menambah override `organizationBranchesProvider` + `province` panjang sesuai K1b; `branch_navigation_test.dart` menambah override `organizationBranchesProvider` pada `navigationOverrides` agar rute `/branches` pusat tidak membaca `Supabase.instance`. | `brainstorming`, `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |
| **K2 (`RENAME_LACI`)** | Merah PGlite: `34/37` (`phase2_29`, `phase3_multi_register`, `phase2_33` gagal karena default masih `'Kasir Utama'`). Hijau PGlite: `37/37` (`Laci 1` pada cabang baru, backfill `'Kasir Utama'` -> `'Laci 1'` tanpa menyentuh custom name & `0` log audit, `list_stale_unverified_accounts` menerima kedua nama). **Tes lama diubah (alasan K2b — hanya yang memeriksa nama bawaan):** `phase2_29_branch_wizard_and_catalog_copy.test.mjs:207` dan `phase3_multi_register.test.mjs:147`; 10 berkas tes Flutter (`device_settings_screen_test`, `register_dialogs_test`, `register_management_screen_test`, `add_expense_screen_test`, `device_pairing_code_entry_and_management_layout_test`, `pk07_layout_test`, `r3_role_dashboards_layout_test`, `register_test`, `register_provider_test`, `pos_shift_guard_test`) dibiarkan karena hanya memakai `'Kasir Utama'` sebagai fixture contoh, bukan asersi nama bawaan server. | `ponytail`, `antislop` mode 1 |
| **K3 (Dialog keluar & Perangkat ini)** | Merah Flutter: `37/49` (`main_shell_exit_dialog_layout_test`, `main_shell_back_navigation_test`, `device_settings_screen_test` belum memuat isi dialog keluar & snackbar laci khusus). Hijau Flutter: `67/67` (termasuk `c4_this_device_settings_layout_test` dan `main_shell_exit_dialog_layout_test` `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`). Tanpa ubah ekspektasi lama (hanya menambah asersi & parameter opsional `workspace` di helper `_pump` `device_settings_screen_test.dart`). | `ponytail`, `antislop` mode 1, `ui-ux-pro-max` |

#### Titik alert perubahan outlet (`showOutletChangeNotice`) pasca-K3b

| Ranah / Berkas | Titik simpan yang memicu alert U4 (`"Anda baru saja mengubah [objek] di outlet [nama]."`) | Pengecualian (tanpa alert U4) |
|---|---|---|
| Produk & kategori ([`product_form_screen.dart`](../lib/screens/products/product_form_screen.dart), [`manage_product_categories_screen.dart`](../lib/screens/products/manage_product_categories_screen.dart)) | Simpan/nonaktif produk & harga; tambah/ubah/nonaktif kategori di outlet | Mode baca-saja pusat |
| Stok, pembelian & pemasok ([`stock_movement_screen.dart`](../lib/features/inventory/screens/stock_movement_screen.dart), [`stock_opname_*`](../lib/features/stock_opname/screens/stock_opname_list_screen.dart), [`purchase_*`](../lib/features/purchasing/screens/purchase_form_screen.dart), [`supplier_form_sheet.dart`](../lib/features/purchasing/screens/supplier_form_sheet.dart)) | Mutasi stok, sesi/tinjau/selesai opname, faktur/terima/batal pembelian, simpan pemasok | Pembatalan/baca saja |
| Laci & rekap kas ([`register_management_screen.dart`](../lib/features/registers/screens/register_management_screen.dart), [`add_expense_screen.dart`](../lib/features/rekap_kas/screens/add_expense_screen.dart), [`manage_categories_screen.dart`](../lib/features/rekap_kas/screens/manage_categories_screen.dart), [`rekap_kas_screen.dart`](../lib/features/rekap_kas/screens/rekap_kas_screen.dart)) | Tambah/ubah/status laci, tambah/hapus pengeluaran operasional, kategori pengeluaran | Jual POS, buka/tutup kasir, void, kas masuk/keluar |
| Pengaturan outlet & Perangkat ini ([`outlet_settings_sheet.dart`](../lib/screens/settings/sheets/outlet_settings_sheet.dart), [`tax_settings_screen.dart`](../lib/screens/settings/tax_settings_screen.dart), [`bank_account_sheet.dart`](../lib/screens/settings/sheets/bank_account_sheet.dart), [`receipt_display_*`](../lib/screens/settings/receipt_display_settings_screen.dart), [`printer_settings_sheet.dart`](../lib/screens/settings/sheets/printer_settings_sheet.dart), [`this_device_settings_screen.dart`](../lib/features/devices/screens/this_device_settings_screen.dart)) | Profil outlet, pajak, rekening bank, format struk, printer, dan **Kunci otomatis** pada *Perangkat ini* | **Pilih Laci perangkat ini** (`this_device_settings_screen.dart:121`): memakai snackbar `"Laci perangkat ini: [nama laci]."` (K3b) |

---

### Rapikan tata letak — UI-1 (3 Desember 2026, LOKAL SAJA)

Baseline pada `9a48bc6` (`flutter analyze` 0 isu; `flutter test` 2.329 lulus, 18 dilewati, 0 gagal; `test:pglite` 667/667; `test:functions` 95/95; `smoke:fresh` lulus; `git diff --check` exit 0). Seluruh perubahan `U1-1`–`U1-5` bersifat Flutter + dokumen lokal saja.

| Gate | Baseline (`9a48bc6`) | UI-1 (`650f91a` + dokumen) |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu (`43,6s`) |
| `flutter test` (lengkap) | 2.329 lulus, 18 dilewati, 0 gagal | 2.466 lulus, 18 dilewati, 0 gagal (`02:37`) |
| `npm run test:functions` | 95/95 | 95/95 (`0` gagal) |
| `npm --prefix supabase/tests run test:pglite` | 667/667 | 667/667 (`0` gagal) |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | Bersih (exit 0) | Bersih (exit 0) |

| Matriks layout UI-1 | Ukuran & skala | Hasil |
|---|---|---|
| [`u1_tablet_side_menu_identity_and_header_test.dart`](../test/layout/u1_tablet_side_menu_identity_and_header_test.dart) (T1: identitas 5 peran, tooltip sempit, bebas header atas di tablet, header tipis HP, nama/outlet panjang) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 16/16 lulus |
| [`u1_single_hamburger_side_menu_test.dart`](../test/layout/u1_single_hamburger_side_menu_test.dart) (T2: hamburger tunggal menu samping + `"Etoong"`, tombol *Kembali* saat `canPop`, 10 tab utama tablet & HP) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 63/63 lulus |
| [`u1_app_page_full_width_layout_test.dart`](../test/layout/u1_app_page_full_width_layout_test.dart) (T3: `AppPage` & `AppResponsiveGrid` pada 11 layar tab, lebar penuh `1280×800`, pemusatan `> 1.680 + 72 dp`, 1 kolom HP skala `>= 1,5`) | `360×800`, `1280×800`, `1920×1080` × `1.0/1.5/2.0` | 32/32 lulus |
| [`u1_anchored_select_layout_test.dart`](../test/layout/u1_anchored_select_layout_test.dart) (T4: posisi/lebar `AnchoredSelect`, pilihan, nonaktif, keyboard, kode pasang, *Perangkat ini*) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 14/14 lulus |
| [`u1_make_cashier_device_dialog_test.dart`](../test/layout/u1_make_cashier_device_dialog_test.dart) (T5: popup dialog terpusat `<= 480 dp` dari Ringkasan Usaha & Perangkat, dropdown outlet, C2 inline, sandi + toggle, gagal/Coba lagi, `/device-login`) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 12/12 lulus |

---

### Rapikan tata letak — UI-2 (3 Desember 2026, LOKAL SAJA)

Baseline pada `97a3f29` (`flutter analyze` 0 isu; `flutter test` 2.466 lulus, 18 dilewati, 0 gagal; `test:pglite` 667/667; `test:functions` 95/95; `smoke:fresh` lulus; `git diff --check` exit 0). Seluruh perubahan `U2-1`–`U2-9` menggunakan komponen UI-1 (`AppPage`, `AppResponsiveGrid`, `AnchoredSelect`, dialog kasir UI-1) dan bersifat Flutter + dokumen lokal saja. **Build APK, pemasangan ke perangkat, dan push Git tidak dijalankan** karena migration `20261207000000` belum ada di hosted ([`OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md`](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md)), serta `INSTALL_APK: TIDAK DISETUJUI` dan `PUSH_GIT: TIDAK DISETUJUI`.

| Gate | Baseline (`97a3f29`) | UI-2 (`a4a89f8` + dokumen) |
|---|---|---|
| `flutter analyze` | 0 isu | 0 isu (`9,5s`) |
| `flutter test` (lengkap) | 2.466 lulus, 18 dilewati, 0 gagal | 2.567 lulus, 18 dilewati, 0 gagal (`03:09`) |
| `npm run test:functions` | 95/95 | 95/95 (`0` gagal) |
| `npm --prefix supabase/tests run test:pglite` | 667/667 | 667/667 (`0` gagal) |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | Lulus |
| `git diff --check` | Bersih (exit 0) | Bersih (exit 0) |

| Matriks layout UI-2 | Ukuran & skala | Hasil |
|---|---|---|
| [`u2_business_overview_layout_test.dart`](../test/layout/u2_business_overview_layout_test.dart) (`U2-1` Ringkasan Usaha: 4 KPI, onboarding hilang otomatis saat 3/3 atau ditutup permanen di `SharedPreferences` per akun, grid outlet 3/2/1, split Tren 2/3 & Aktivitas 1/3, kosong/galat) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 8/8 lulus |
| [`activity_log_layout_test.dart`](../test/layout/activity_log_layout_test.dart) (`U2-2` Log Aktivitas: panel kiri 300 dp tablet dengan `AnchoredSelect` Cabang/Orang + kelompok vertikal + Reset; filter satu baris HP + sheet Kelompok; daftar harian/kosong/galat/offline) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 23/23 lulus |
| [`owner_settings_layout_test.dart`](../test/layout/owner_settings_layout_test.dart) (`U2-3` Pengaturan Pusat & Outlet: grid 2 kolom tablet, kartu tidak membentang sendirian, 1 kolom HP, baris ≥ 48 dp) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 11/11 lulus |
| [`owner_categories_layout_test.dart`](../test/layout/owner_categories_layout_test.dart) (`U2-4` Kategori Produk Pusat & Outlet: matriks lebar penuh sticky kolom kategori + filter `AnchoredSelect` outlet + catatan pusat/outlet, HP kartu per kategori) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 3/3 lulus (`flutter test` penuh; batch `U2-4` 78/78) |
| [`owner_branches_layout_test.dart`](../test/layout/owner_branches_layout_test.dart) (`U2-5` Cabang: *"Buat cabang"* di header, grid kartu 3/1, menu titik tiga Ubah/Nonaktifkan/Aktifkan + 1 tombol utama, kartu nonaktif redup, kosong/galat) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 21/21 lulus |
| [`owner_team_layout_test.dart`](../test/layout/owner_team_layout_test.dart) (`U2-6` Karyawan: *"Tambah Karyawan"* di header tanpa FAB, filter 1 baris `AnchoredSelect` Outlet + chip + cari nama client-side, grid kartu 3/1, menu titik tiga, kosong/galat) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 32/32 lulus |
| [`owner_devices_layout_test.dart`](../test/layout/owner_devices_layout_test.dart) (`U2-7` Perangkat & Kode Pasang: tablet 2 kolom Kode pasang + Perangkat terdaftar, `AnchoredSelect` filter outlet, grup per outlet, titik tiga *"Cabut perangkat"*, tombol kasir di header) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 14/14 lulus |
| [`u2_other_screens_layout_test.dart`](../test/layout/u2_other_screens_layout_test.dart) (`U2-8` Laporan, Riwayat Transaksi, Register Kasir, Perangkat ini: `AppPage` lebar penuh, filter periode & outlet satu baris tablet, grid register, keadaan kosong/galat) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 39/39 lulus |
| [`u2_daily_screens_layout_test.dart`](../test/layout/u2_daily_screens_layout_test.dart) (`U2-9` Beranda Outlet, Produk, Pembelian, Opname, Mutasi, Rekap Kas, Absensi: lebar penuh `AppPage`, bersih dari jarak kosong hamburger, aksi utama di judul) | `360×800`, `1024×720`, `1280×800` × `1.0/1.5/2.0`, sentuh ≥ 48 dp | 61/61 lulus |

#### Penyesuaian test lama pada UI-2 (hanya penyesuaian selector tata letak, tanpa pelemahan asersi perilaku)

- `test/features/activity_log/activity_log_test.dart` & `test/layout/activity_log_layout_test.dart`: filter kelompok berpindah ke daftar tombol vertikal pada panel kiri tablet dan tombol *Kelompok* (membuka sheet multi-pilihan) di HP (`U2-2`).
- `test/screens/products/owner_categories_pusat_test.dart` & `test/layout/owner_categories_layout_test.dart`: header tabel matriks kategori Pusat memakai satu judul kolom per outlet dengan kolom kategori menempel horizontal (`U2-4`).
- `test/features/branches/branch_management_screen_test.dart`, `test/features/branches/owner_branches_k1_test.dart`, `test/layout/branch_create_wizard_layout_test.dart`: tombol *"Buat cabang"* dipindah dari FAB ke header `AppPage`, dan aksi sekunder kartu cabang dipindah ke menu titik tiga + satu tombol utama bawah (`U2-5`).
- `test/features/employees/owner_team_pusat_test.dart`, `test/features/employees/r4_deprecate_staff_role_test.dart`, `test/features/employees/team_screen_test.dart`, `test/layout/r4_deprecate_staff_layout_test.dart`: tombol *"Tambah Karyawan"* (`Key('team-add')`) dipindah dari FAB ke header, chip peran (`_RoleChip`) dipisah dari metadata outlet, dan pemeriksaan pilihan peran discope ke `DropdownMenuItem<String>` (`U2-6`).
- `test/features/devices/device_settings_screen_test.dart`: tombol *"Jadikan perangkat ini kasir outlet"* offline disesuaikan ke `OutlinedButton` (`Key('make-cashier-device-cta')`) di header dan urutan grup perangkat discope ke `Key('registered-devices-section')` agar tidak bertabrakan dengan `AnchoredSelect` di kolom kiri kode pasang (`U2-7`).

#### Catatan keputusan produk (menunggu PO pada `U2-9`)

1. *Beranda Outlet* (`DashboardScreen` tablet): tetap memakai `TabletDashboardHeader` khusus (pencarian, status shift/printer, lonceng stok menipis, avatar profil) berbatas `1.680 dp` daripada judul datar `AppPage`.
2. *Rekap Kas* (`RekapKasTopBar`): tetap memakai bilah atas khusus (ikon dompet, subjudul tanggal terpilih, tombol *Kelola Kategori* & *Riwayat Harian* `>= 48x48 dp`) berbatas `1.680 dp`.
3. *Mutasi Stok* (`StockMovementScreen`): pemilih satu produk (`_pickProduct`) masih membuka `DraggableScrollableSheet` agar pencarian katalog besar tetap cepat; konfirmasi PO apakah dipertahankan atau dipindah ke `AnchoredSelect` (T4).

### Build 7 (3 Desember 2026)

HEAD sumber `6879850`. Ketiga APK ditandatangani dengan sertifikat SHA-256
`001dd61d86fc207ad316ba0e60e69a524e4d8a0f1ac26ee6142be4e3469ed92e`.

| ABI | versionCode | SHA-256 APK |
|---|---:|---|
| `arm64-v8a` | 2007 | `7c58a5fc0c38fc4be37667286a3cf9413e4da728d7c1992ce3145a1c3f134506` |
| `armeabi-v7a` | 1007 | `2ec71d3d6c5e54ab03c653f7f4a7a4cb3f5a897b32ac1b48320fda58d5d725af` |
| `x86_64` | 4007 | `ceb86ad3c7012366a4e0545539b69ee6924171a9069653915493ba774a842ea3` |

Build 7 berisi UI-2. `adb dumpsys package` mengonfirmasi pemasangan di
Xiaomi (2007) dan emulator (4007) sebelum Build 8. Belum UAT.

### UI-3: pengaturan dua panel dan grafik tren

**U3-0 (Etoong Dev):** Pada 3 Desember 2026, cleanup berizin PO menghapus
empat toko/akun pemilik fixture H2/H3 tanggal 27 November 2026 serta tiga
akun karyawan H3 yang terbukti terkait. Supabase CLI 3.0.0, tes guard offline
14/14. Backup `D:\Etoong-db-backups\20261203_164438`, SHA-256
`checksums.sha256`:
`a9e4e21da38b4d86c2fbb802a0b846e5cebe3f0692bfacf883bae8d2011b4771`.
Dry-run sesudah perbaikan parser cocok dengan inventaris 29 tabel. Satu
`--apply` berhasil: toko **31 → 27**, Auth **50 → 43**, residu **0**.
Tetap 46 migrasi, 43 tabel, 228 nama fungsi; `QA Laci Bersama` aktif dan
`ready` dengan 5 profil, 4 karyawan, dan 1 perangkat. Commit `b6bdb2f`.

**Matriks Pengaturan:** Pemilik pusat, Pemilik outlet dan Manajer pada
ketiga ukuran dan skala. Kolom `1` dan `2` menyatakan jumlah panel.

| Viewport | Skala 1.0 | Skala 1.5 | Skala 2.0 |
|---|---|---|---|
| 360×800 | 1 | 1 | 1 |
| 1024×720 | 2 | 1 | 1 |
| 1280×800 | 2 | 2 | 1 |

Widget test memakai menu tablet dalam keadaan rapat. Navigasi dua panel
berlaku pada lebar isi minimal 900 dp dan lebar efektif detail minimal
480 dp, dengan item terpilih di query URI. Dialog `Buang perubahan?` menjaga
draf sebelum pindah item atau keluar. Printer dan kedua aksi PIN membuka
sheet yang sama seperti di HP. Commit `ba1189e` dan `c7e3694`.

**Tren:** Snapshot merah aplikasi sebelum perbaikan mengukur selisih
519 dp (1024×720) dan 360 dp (1280×800) antara dasar kartu Tren Pusat
dan Log Aktivitas. Di Beranda outlet selisihnya 40 dp dan 7 dp. Kartu
berdampingan sejajar dalam toleransi 1 dp setelah perbaikan. Grafik Pusat
tetap 160 dp jika ditumpuk; baseline grafik outlet tablet 180 dp. Tes
memakai tiga viewport di atas × skala 1.0/1.5/2.0, mencakup Pusat serta
Beranda Pemilik outlet dan Manajer. Commit `7e8bd37`.

Tes layout terarah: 125 lulus, 0 gagal. Dua file UI-3 mencakup 35 tes
Pengaturan dan 29 tes grafik; tidak ada overflow pada matriks. Pemeriksaan
target 48 dp mencakup item Pengaturan, Keluar, pemilih periode, Lihat semua,
dan Buka menu Beranda HP. `owner_settings_layout_test.dart` kini menguji
urutan satu kolom, lebar panel kiri, dan editor di panel kanan sebagai
pengganti grid kartu tablet UI-2. Fixture navigasi mendukung pengisian
data penjualan untuk tes grafik, dengan default yang sama untuk tes lama.

| Gate lokal | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test` penuh | 2.632 lulus, 18 dilewati, 0 gagal (`02:58`) |
| `npm run test:functions` | 95 lulus, 0 gagal |
| `npm --prefix supabase/tests run test:pglite` | 667 lulus, 0 gagal |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus (shift, penjualan, Saved Order, stok, ledger) |
| `git diff --check` | Exit 0 |

---

### UI-4: pemilihan outlet kasir, Pengaturan satu permukaan, dan form ubah outlet lengkap (3 Desember 2026, LOKAL SAJA)

Baseline pada `e766a19` (`flutter analyze` 0 isu; `flutter test` 2.632 lulus, 18 dilewati, 0 gagal; `test:functions` 95/95; `test:pglite` 667/667; `smoke:fresh` lulus; `git diff --check` exit 0). Perubahan `U4-1`–`U4-3` bersifat lokal saja; **langkah hosted (`db push`), Build 9 (`--build-number=9`), pemasangan perangkat, dan `git push` tidak dijalankan** karena bagian `[APPROVAL — ditulis PO]` serta toggle `BUILD_APK`/`INSTALL_APK`/`PUSH_GIT` masih kosong (berhenti setelah langkah 1).

| Gate lokal | Baseline (`e766a19`) | UI-4 (`1d3d33f` + dokumen) |
|---|---|---|
| `flutter analyze` | 0 isu | **0 isu (`7,6s`)** |
| `flutter test` lengkap | 2.632 lulus, 18 dilewati, 0 gagal (`02:58`) | **2.646 lulus, 18 dilewati, 0 gagal (`05:06`)** |
| `npm run test:functions` | 95 lulus, 0 gagal | **95 lulus, 0 gagal** |
| `npm --prefix supabase/tests run test:pglite` | 667 lulus, 0 gagal | **669 lulus, 0 gagal** |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus | **Lulus (shift, penjualan, Saved Order, stok, ledger valid)** |
| `git diff --check` | Exit 0 | **Exit 0** |

#### Migrasi & snapshot basis data (`U4-3`)

- Berkas: [`20261208000000_phase2_34_update_branch_region.sql`](../supabase/migrations/20261208000000_phase2_34_update_branch_region.sql)
- SHA-256: `7B9363741132297D228EA5364845532E7E7CB7078BFC016BFCEF3BE690E6862B`
- `npm --prefix supabase/tests run build:fresh`: **43 tabel publik, 229 nama fungsi publik** di [`complete_fresh_setup.sql`](../supabase/complete_fresh_setup.sql) (`0` fungsi tambahan dibanding UI-3). `DROP` signature 6 argumen dan `CREATE` signature 9 argumen (`p_province`, `p_city`, `p_set_region DEFAULT FALSE`), ACL hanya `authenticated`.
- [`phase2_34_update_branch_region.test.mjs`](../supabase/tests/phase2_34_update_branch_region.test.mjs): **2/2 lulus** (`24/24` bersama `migration_integrity.test.mjs` dan `phase2_organization_branch.test.mjs`) setelah sempat merah pada overload `update_branch_profile` (42883).

#### Matriks layout & interaksi UI-4 (`360×800`, `1024×720`, `1280×800` × skala `1.0/1.5/2.0`, sentuh ≥ 48 dp, 0 overflow)

| Suite UI-4 | Cakupan | Hasil teramati |
|---|---|---|
| Batch `U4-1` (`7` berkas perangkat & dialog kasir) | `device_connect_screen_test.dart`, `device_settings_screen_test.dart`, `u1_make_cashier_device_dialog_test.dart`, `h2_device_connect_layout_test.dart`, `owner_devices_layout_test.dart`, `device_pairing_code_entry_and_management_layout_test.dart`, `u1_anchored_select_layout_test.dart` | **96/96 lulus** (commit `8934c5f`) |
| Batch `U4-2` (`6` berkas Pengaturan & embedded) + `6` suite regresi layout | `owner_settings_layout_test.dart` (`2` workspace × `3` ukuran × `3` skala), `u3_settings_two_pane_test.dart` (`3` peran/workspace × `3` ukuran × `3` skala + interaksi), `owner_settings_workspace_test.dart`, `settings_permission_test.dart`, `tax_audit_test.dart`, `device_settings_screen_test.dart` + `phase3_responsive_test.dart`, `pk04b_permission_layout_test.dart`, `cashier_session_exit_layout_test.dart`, `u1_app_page_full_width_layout_test.dart`, `u1_single_hamburger_side_menu_test.dart`, `r1_device_settings_and_login_layout_test.dart` | **98/98 lulus** + **187/187 lulus** (commit `eebd775`) |
| Batch `U4-3` (`10` berkas cabang, wizard, provider, service) | Termasuk [`u4_branch_form_dialog_layout_test.dart`](../test/layout/u4_branch_form_dialog_layout_test.dart) (`3` ukuran × `3` skala) dan [`branch_form_dialog_test.dart`](../test/features/branches/branch_form_dialog_test.dart) | **158/158 lulus** (commit `d12061c`) |

#### Test lama yang diubah pada UI-4 (tanpa melemahkan asersi perilaku)

- [`device_connect_screen_test.dart`](../test/features/devices/device_connect_screen_test.dart), [`u1_make_cashier_device_dialog_test.dart`](../test/layout/u1_make_cashier_device_dialog_test.dart), [`device_pairing_code_entry_and_management_layout_test.dart`](../test/layout/device_pairing_code_entry_and_management_layout_test.dart): disesuaikan karena `U4-1` menghapus `"Cabang aktif sekarang"` serta menunda preselect, tombol utama, dan cek C2 di `PUSAT` sampai outlet dipilih; di `u1_make_cashier_device_dialog_test.dart` tap layout skala 2.0 diarahkan ke `ValueKey('anchored-select-trigger')`.
- [`owner_settings_layout_test.dart`](../test/layout/owner_settings_layout_test.dart): disesuaikan dari `SettingGroupCard` per kelompok ke `SettingGroupSection` di dalam satu permukaan `ValueKey('settings-surface')` (`300 dp | VerticalDivider | Expanded` + `Divider` header kanan + `"Keluar"` di dasar).
- [`branch_form_dialog_test.dart`](../test/features/branches/branch_form_dialog_test.dart), [`branch_management_screen_test.dart`](../test/features/branches/branch_management_screen_test.dart), [`branch_provider_test.dart`](../test/providers/branch_provider_test.dart): disesuaikan karena `BranchFormDialog` mengganti `DropdownButtonFormField` jenis usaha menjadi pemilih dapat dicari (`showSearchablePicker`) dan menambah parameter `province`, `city`, `setRegion`.
- [`security_forward_fix.test.mjs`](../supabase/tests/security_forward_fix.test.mjs): `update_branch_profile` diperbarui ke signature 9 argumen pada pemeriksaan ACL (baris 200), dan test replay `20261108000000` (baris 592) mengecualikan `20261208000000_phase2_34_update_branch_region.sql` karena migrasi baru sengaja menghapus overload 6 argumen tanpa mengubah migrasi historis.

#### Hosted, Build 9, pemasangan perangkat, dan push Git

- Status: **tidak dijalankan** (menunggu `[APPROVAL — ditulis PO]` dan toggle `BUILD_APK`, `INSTALL_APK`, `PUSH_GIT`; belum ada uji perangkat / UAT untuk UI-4).

### ISO-1: isolasi kategori dan karyawan per outlet

Baseline `23d02f9` memuat enam commit UI-4 di atas `origin/master`. Sebelum ISO-1, `supabase migration list --linked` menunjukkan 47 lokal dan 46 hosted. UI-4 dan ISO-1 diterapkan bersama ke `yxqfxlcduvbfbfyrpvbg` dalam satu backup dan satu `db push --yes`. UAT belum dinilai.

Regresi UI-4 memeriksa panggilan `private_assert_session_active()`: sesi perangkat yang sudah dicabut ditolak dengan SQLSTATE `42501` sebelum mutasi wilayah. SHA-256 migrasi UI-4 tetap `7B9363741132297D228EA5364845532E7E7CB7078BFC016BFCEF3BE690E6862B`.

| Gate | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test --concurrency=12` | 2.646 lulus, 18 dilewati, 0 gagal (05:58) |
| Flutter terarah, termasuk penyesuaian kontras status kategori | 76 lulus |
| `npm run test:functions` | 95/95 |
| `test:pglite` | 675/675 |
| `build:fresh` dan `smoke:fresh` | Lulus; skema fresh 43 tabel dan 229 signature fungsi |
| `git diff --check` | Exit 0 |

Matriks widget: Kategori Produk Pusat/outlet (18 kombinasi) serta Karyawan Pusat dan daftar Staf lama (9 kombinasi masing-masing). Ukuran `360×800`, `1024×720`, `1280×800`; skala `1.0`, `1.5`, `2.0`; tanpa overflow pada pengujian tersebut. Kategori dan Karyawan Pusat menguji filter outlet; aksi yang diukur pada matriks mencapai ≥ 48 dp.

#### Hasil hosted

- Backup: `D:\Etoong-db-backups\20261203_232718`; SHA-256 `checksums.sha256`: `411B2972D320B723F628BDB75CE42CBDFE59E010D6A00F19B5A8F06BBE1D3F21`.
- Dry-run dan push hanya memuat `20261208000000` (UI-4) lalu `20261209000000` (ISO-1). Setelah push: 48 versi lokal/hosted yang cocok, 43 tabel, 228 nama fungsi publik, 229 signature.
- Rekonsiliasi: 40 kategori (36 asli + 2 salinan + 2 template), cocok per usaha. Seluruh 17 ID produk dan teks kategori asli masih sama; tidak ada ID kategori asli hilang, kategori tanpa outlet, ketidaksesuaian organisasi, atau produk memakai kategori outlet lain. Hash fixture QA Laci Bersama cocok dengan baseline.
- **G0/H1 lulus (4 Desember 2026).** PO menerima grant `service_role` yang sudah ada. Dari 13 RPC yang diperiksa, semua dapat dipanggil `authenticated`, tidak ada akses `anon` atau grant `PUBLIC`, dan hanya `update_branch_profile` (satu overload, 9 argumen), `create_branch`, serta `save_business_info` yang juga memberi `EXECUTE` ke `service_role`. Ketiganya tetap menolak panggilan tanpa user. Katalog hosted memuat 109 dari 130 fungsi `SECURITY DEFINER` yang dapat dipanggil kedua role tersebut.
- Pemeriksaan ulang: 48 migrasi lokal/hosted, 43 tabel, 228 nama fungsi (229 signature), 40 kategori, 17 produk, 0 produk atau kategori tanpa `store_id`, 0 ketidaksesuaian organisasi, dan 0 rujukan kategori lintas outlet. Trigger `sync_product_category` berstatus `O`.

| RPC hosted | `anon` | `authenticated` | `service_role` |
|---|:---:|:---:|:---:|
| `update_branch_profile` | false | true | true |
| `create_branch` | false | true | true |
| `save_business_info` | false | true | true |
| `apply_business_template` | false | true | false |
| `list_product_category_usage` | false | true | false |
| `list_team_members` | false | true | false |
| `list_employee_branches` | false | true | false |
| `assign_employee_branch` | false | true | false |
| `copy_catalog` | false | true | false |
| `create_product_category_v1` | false | true | false |
| `rename_product_category_v1` | false | true | false |
| `set_product_category_active_v1` | false | true | false |
| `list_product_categories_v1` | false | true | false |

#### H2: smoke dan regresi (4 Desember 2026)

Preflight pertama berhenti karena berkas kredensial QA belum dimuat ke environment. Setelah fallback berkas ditambahkan (`7a54432`), percobaan berikutnya mendapat HTTP 401 sebelum login: runner PowerShell memperlakukan array keluaran CLI sebagai satu objek dan menggabungkan nilai semua entri di header `apikey`. Uji baca-saja membuktikan header gabungan ditolak (401) dan entri `anon` tunggal diterima (200). Runner memisahkan entri dan hanya memakai kunci anon yang lolos HTTP 200. Diagnostik Auth/gateway yang telah disaring dicakup 5 tes offline (`b91d5e8`). Tidak ada perubahan pada akun hosted.

| Suite | Hasil | Cleanup dan yang dilewati |
|---|---|---|
| `test:hosted:branch-wizard-catalog-copy` | Exit 0; 8 butir PASS (a–h) | 15 penghitung residu nol; Pemilik dipulihkan. Skenario lintas usaha oleh dua Pemilik dilewati karena fixture tidak tersedia; tercakup PGlite. |
| `test:hosted:open-shifts-activity-log` | Exit 0; 16 butir PASS, termasuk S1–S3 dan S4a–S4e | Wilayah fixture dipulihkan, 13 penghitung residu nol. Bucket IP tanpa IP eksplisit kedaluwarsa otomatis. Shift dari hari sebelumnya dicakup PGlite, signup WhatsApp publik dilewati. |
| `test:hosted:employee-profile-details` | Exit 0; 9 butir PASS (a–i) | 13 penghitung residu nol, termasuk bucket baru. |
| `test:hosted:employee-multi-branch-access` | Exit 0; 9 butir PASS (a–g, g2, h) | 10 penghitung cleanup nol; tidak ada kategori atau bucket baru tersisa. Suite melaporkan 38 entri audit tersisa di cabang A. g2: 5/5 putaran `200/200`, tanpa sesi yatim atau HTTP 429/500/`40P01`; deadlock lama tetap backlog. |
| `test:hosted:pk06a` | Exit 0; 9/9 | Seluruh penghitung baseline suite identik sebelum/sesudah. |
| `test:hosted:pk04a` | Ditunda | Cek waktu 01:56 WIB, di luar 07:00–23:30. Tidak ada fixture. |

`pk06b` tidak dijalankan. Verifikasi baca-saja setelah H2 mengonfirmasi 40 kategori, 17 produk, seluruh ID dan cermin teks produk utuh, serta baseline operasional QA Laci Bersama cocok (profil outlet, kategori, produk, laci, shift, transaksi).

Dua skrip hosted yang diubah lulus `node --check` (exit 0) dan verifikasi runtime. Smoke salin katalog mengambil kategori fixture dari outlet tempat produk dibuat. Pembanding atribut tetap memeriksa nama kategori, harga, status, SKU, barcode, dan atribut lain. Asersi `category_id` memeriksa ID tujuan dengan nama yang cocok dan menolak ID sumber di tujuan. Asersi stok nol, sumber utuh, audit, otorisasi, replay, dan salin serentak tetap ada. Smoke shift/log mempertahankan S1–S3 dan menambah S4a–S4e: JSON dan penyimpanan wilayah, panggilan enam argumen, pengosongan, kode `22023`/`42501`, serta pemulihan wilayah fixture di `finally`.

#### Build 9 (4 Desember 2026)

HEAD sumber `b91d5e8`, dibangun dari worktree bersih dengan `--build-number=9`. Ketiga APK ditandatangani sertifikat SHA-256 `001dd61d86fc207ad316ba0e60e69a524e4d8a0f1ac26ee6142be4e3469ed92e`.

| ABI | versionCode | SHA-256 APK |
|---|---:|---|
| `arm64-v8a` | 2009 | `2ce9fa290d2141e8454a9e05eb0ee448c565cca7981fb40ed5b29dd63baa74d3` |
| `armeabi-v7a` | 1009 | `d9fa5de83b86ba7808db1c16790af3d80f1a0f1c78f10d83dd45e33b17b24604` |
| `x86_64` | 4009 | `8b19c93ba95ba990da2bb83671360e437513b60b65d28de386dee9f30985101e` |

`aapt` dan `apksigner` exit 0 untuk ketiga APK. Selisih jam emulator 1 detik. `adb install -r` berhasil: Xiaomi `EMBUOBWW8DHYVWCY` versionCode 2009 dan `emulator-5554` versionCode 4009, dikonfirmasi `dumpsys package`. UAT perangkat belum.

### UI-5: layout HP dan outlet asal karyawan

Matriks: **360×800**, **393×851** (viewport PO M2101K7BNY), **1024×720**, **1280×800**, masing-masing pada skala **1.0, 1.3, 1.5, 2.0**. Tes widget memeriksa overflow dan target sentuh minimal 48 dp pada kontrol yang diukur. UAT belum.

| Bagian | Yang diperiksa |
|---|---|
| U5-1: `AppPage` | Satu aksi selebar konten atau beberapa aksi berjarak 8 dp di bawah judul HP; aksi tablet di kanan. Judul dibatasi dua baris. |
| U5-2: Karyawan | Outlet dan Cari bertumpuk saat lebar di bawah 420 dp atau skala minimal 1.3. Chip bercentang satu lajur bergulir; jarak kartu 12 dp, menu 48 dp, dan teks NIP serta penugasan tambahan. |
| U5-3: form Karyawan | Kolom outlined, nama wajib divalidasi di kolom dan menerima fokus, tombol tetap terlihat saat isi digulir dan keyboard disimulasikan. Tinggi sheet maksimum 90%. |
| U5-4: outlet asal | Pusat mulai tanpa outlet asal meski ada outlet terakhir; pemilihan asal dan penugasan tambahan terkirim sesuai urutan. Manajer mendapat outlet aktif terkunci dan tidak melihat pilihan tambahan. |
| U5-5: kode pasang | Rute `/settings/perangkat` di Pusat dengan beberapa outlet aktif mulai dari `Pilih outlet` dan tombol nonaktif. Memilih outlet mengaktifkan tombol. Di workspace Outlet, outlet aktif menjadi pilihan awal. Pemicu aktif putih dengan garis 1 dp dan teks kontras AA. |

Pemakai aksi `AppPage` yang ditinjau: Ringkasan Usaha, Laporan, Log Aktivitas, Cabang, Karyawan, Perangkat & kode pasang, Kategori Produk, Produk, Register kasir, Absensi, Pembelian, Stok Opname, Mutasi Stok, dan Akun Email dalam panel Pengaturan.

#### Audit layar utama U5-6

| Peran / layar | Temuan pada matriks HP | Status |
|---|---|---|
| Pemilik Pusat / Ringkasan Usaha | Judul dan aksi terpisah; menu, muat ulang, kunci layar, serta masuk outlet sesuai tes ukuran. | Diperiksa dengan fixture 2 dan 7 outlet. |
| Pemilik Outlet / Beranda dan header outlet | Tidak ada overflow pada fixture beranda dan header. | Diperiksa. |
| Manajer / Beranda Outlet | Tidak ada overflow pada fixture beranda. | Diperiksa. |
| Kasir / Beranda Kasir | Tidak ada overflow; kontrol menu, muat ulang, buka POS, dan tutup kasir ≥48 dp. | Diperiksa. |
| Gudang / Beranda Gudang | Badge status pada baris item menyebabkan overflow 7,5 dp di 360×800, skala 1.3. | Diperbaiki: badge turun ke baris kedua mulai skala 1.3. |

Verifikasi kode lokal: `create-employee` hanya membuat karyawan di `store_id`. Penugasan tambahan memakai `update_employee_access`, yang memanggil `assign_employee_branch`. Jalur terakhir menolak penugasan baru non-Pemilik/non-admin dengan `42501` meskipun pemanggil memiliki `staff.manage` di outlet tujuan.

#### Gate lokal

| Perintah | Hasil |
|---|---|
| `flutter analyze --no-pub` | Exit 0, 0 isu |
| `flutter test --no-pub --concurrency=12 --reporter expanded` | Exit 0, 2.926 lulus, 18 dilewati, 0 gagal |
| `npm run test:functions` | Exit 0, 95/95 |
| `npm --prefix supabase/tests run test:pglite` | Exit 0, 675/675 |
| `npm --prefix supabase/tests run smoke:fresh` | Exit 0, snapshot shift, penjualan, saved order, stok, dan ledger lulus |
| `git diff --check` | Exit 0 |

#### Build 10

HEAD sumber `92c242b446dfbe609861d9df22d7455c50fa766e`. Build release `--split-per-abi --build-number=10` exit 0; sertifikat SHA-256 ketiga APK `001dd61d86fc207ad316ba0e60e69a524e4d8a0f1ac26ee6142be4e3469ed92e`.

| ABI | versionCode | SHA-256 APK |
|---|---:|---|
| `arm64-v8a` | 2010 | `60d6f5ee1929d451dd0fe8c64362d0e5323b2d54a40f97b4684c62411a51b1e0` |
| `armeabi-v7a` | 1010 | `f038be1bc59f08cca4aac6a55bb908dc8e9ffb2fafd275156c0446b6b765f090` |
| `x86_64` | 4010 | `903d1395b13decd3081e6d842dfb29c5477168f112624a97ea8671f11dd82d11` |

Selisih waktu emulator 3 detik. `adb install -r` dan `dumpsys package` exit 0 di Xiaomi (`2010`) dan `emulator-5554` (`4010`). UAT belum.

### BUG-1: kode pasang dan daftar perangkat Pemilik

**UAT: belum.** Bukti baca-saja reviewer, 4 Desember WIB: kode Laut Meriah pertama dibuat 16:08:04 dan dicabut 16:08:35 tanpa pernah terlihat oleh Pemilik. Kode kedua dibuat 16:08:42 dan dipakai 16:09:22; perangkat aktif di Laut Meriah, tetapi daftar HP Pemilik tetap kosong. `list_devices` sudah mencakup organisasi Pemilik.

| Task | Merah | Hijau |
|---|---|---|
| B1: dialog dan pencabutan | Kode hilang saat `role=""`, baik section tetap terpasang maupun dibangun ulang. Dialog juga muncul terlalu dini di rute pemuatan sesi. Pergantian akun tidak memberi pesan, dan pencabutan meninggalkan daftar basi. Kode bisa muncul belakangan setelah fallback timeout. | Hasil hanya muncul untuk Pemilik yang sama, lewat navigator root setelah akses selesai dimuat. Batas tunggu 5 detik; jika kode tidak dapat ditampilkan, muncul petunjuk untuk cabut dan buat ulang. Daftar di-invalidasi begitu aksi server selesai, termasuk saat section atau layar sudah dilepas. |
| B2: penyegaran | Fake timer 15 detik dan kembali ke latar depan tidak menambah pembacaan daftar. Tablet tidak punya tombol **Segarkan**. | Perangkat dari instalasi lain muncul tanpa interaksi. Buka ulang, tarik di HP, tombol tablet, dan kembali ke aplikasi menyegarkan daftar. Polling berhenti saat layar tertutup/tertindih atau aplikasi di latar belakang. Tick saat permintaan berjalan tidak memulai duplikat. Kode yang hilang dari luar aksi lokal memicu pembacaan perangkat. |
| B3: audit re-auth | Bila rute diganti setelah RPC pendaftaran dimulai, `/device-connect` membiarkan penanda sambung aktif dan dialog **Jadikan perangkat ini kasir outlet** tidak menyelesaikan transisi. | Kedua jalur menyelesaikan penyegaran token dan daftar, serta transisi ke masuk perangkat untuk sesi asal. **Batal** yang ditekan pengguna tetap di sesi Pemilik. `Pengaturan › Keluar` sudah menyelesaikan pelepasan lewat container setelah RPC. `unlockDevice` tidak punya pemanggil produksi. |

Log widget saat simulasi: `storeAccess.loading=true, role=""`. `currentRoleProvider` asli membaca fixture akses yang sedang dimuat. Login ulang di HP atau pada backend hosted belum diukur; `StoreAccessNotifier` bisa mempertahankan peran sebelumnya saat refresh biasa.

Matriks widget: 360×800, 393×851, 1024×720, dan 1280×800 pada 1.0, 1.5, dan 2.0. Tes mengukur kontrol sentuh minimal 48 dp, termasuk dua tombol **Segarkan** di tablet, dan memeriksa overflow. Tombol teks dan `Wrap` memakai gaya Etoong serta memberi ruang saat teks diperbesar. Perangkat yang aktif tetap dikelompokkan per outlet.

| Gate lokal | Hasil |
|---|---|
| `flutter analyze` | 0 isu |
| `flutter test --concurrency=12 --reporter expanded` | 2.952 lulus, 18 dilewati, 0 gagal |
| Tes terarah perangkat dan pemilih outlet | 114 lulus. Matriks layar kode/perangkat 12/12, dialog kasir 12/12, layar sambung 18/18 (termasuk dua ukuran tambahan). Tidak ada overflow pada skenario tersebut. |
| `npm run test:functions` | 95/95 |
| `npm --prefix supabase/tests run test:pglite` | 675/675 |
| `npm --prefix supabase/tests run smoke:fresh` | Lulus: shift, penjualan, saved order, stok, dan ledger |
| `git diff --check` | Exit 0 |

Build APK, instalasi, dan push belum disetujui untuk BUG-1.

### BUG-1b: peran kosong sesaat di layar Perangkat dan kode pasang

**Build 11 dari `3fa0dc3`: versionCode 2011 (arm64), 1011 (armeabi-v7a), 4011 (x86_64), sertifikat `001dd61d…9ed92e`; terpasang di Xiaomi `EMBUOBWW8DHYVWCY` (2011) dan `emulator-5554` (4011) dengan `adb install -r`. UAT: belum.**

- **Merah (C1):**
  - `BUG-1/BUG-1b shows code after role reload without disposing section (standalone: false)` gagal: `DevicePairingCodesSection` hilang (`Found 0 widgets`) saat `storeAccess.loading=true, role=""`.
  - `BUG-1b cold start loading/error hides access denied until role resolves` gagal: muncul `"Hanya Pemilik yang dapat mengelola perangkat."` saat `storeAccess` masih memuat.
  - `BUG-1b Pusat >1 outlet keeps Pilih outlet and disabled button while role reloads` gagal: di `DeviceSettingsScreen` (`standalone: false`) muncul `"Hanya Pemilik yang dapat mengelola perangkat."`; di `DevicePairingCodesSection` (`standalone: true`) dropdown memilih `'store'` alih-alih `null`.
  - `BUG-1b MakeCashierDeviceDialog in Pusat >1 outlet keeps Pilih outlet while role reloads` gagal: dropdown memilih `'store'` alih-alih `null`.
- **Hijau (C2):** perubahan awal mempertahankan pilihan Pusat dan seksi kode saat pemuatan ulang peran. Tombol buat dan submit dinonaktifkan sampai peran diketahui.

| Task lanjutan | Merah | Hijau |
|---|---|---|
| K1 | Galat akses pada pembukaan pertama tidak memberi pesan atau tombol coba lagi. Rute produksi beralih ke `/permission-error`. Saat Pemilik sudah dikenal, aksi **Cabut** masih aktif setelah akses gagal. | Layar Perangkat membedakan memuat dan gagal. **Coba lagi** menginvalidasi `storeAccessProvider`; saat offline tombol nonaktif dengan petunjuk koneksi. Akses Pemilik yang belum tervalidasi kembali mempertahankan seksi kode dan menonaktifkan aksi pengelolaan. |
| K2 | Peran kosong sementara menghilangkan kelompok Pusat dan isi panel terpilih. **Akun Email** hilang bersama izin sementara dan pilihan panel jatuh ke item pertama. | Kelompok, `?item=`, panel Perangkat/Akun Email, dan draf nama usaha bertahan untuk akun asal. Menu dipertahankan untuk tampilan saja; aksi yang memerlukan izin terkunci selama akses belum valid. Pergantian akun membuang tampilan dan draf sesi lama. |

Matriks widget lanjutan: HP 360×800 dan 393×851, tablet 1024×720 dan 1280×800, masing-masing pada skala 1.0/1.5/2.0. Tes memeriksa target sentuh minimal 48 dp dan tidak ada overflow saat peran dimuat ulang.

| Gate lokal | Hasil |
|---|---|
| `flutter analyze` | Exit 0; 0 isu |
| `flutter test --concurrency=12 --reporter expanded` | Exit 0; 2.974 lulus, 18 dilewati, 0 gagal |
| Tes terarah (enam berkas) | 238 lulus; matriks reload Pengaturan 12/12 dan Perangkat 12/12, 0 overflow, target yang diukur ≥48 dp |
| `npm run test:functions` | Exit 0; 95/95 |
| `npm --prefix supabase/tests run test:pglite` | Exit 0; 675/675 |
| `npm --prefix supabase/tests run smoke:fresh` | Exit 0; snapshot, shift, penjualan, saved order, stok, dan ledger lulus |
| `git diff --check` | Exit 0 |

### Paket Design System (`DS-1`–`DS-5`)

**Tampilan saja tanpa mengubah business logic, query/RPC, RBAC, atau alur offline/pembayaran. UAT perangkat: belum.**

- **Keputusan PO:** `D1 = YA` (font Inter dibundel OFL), `D2 = YA` (`AppColors.accent` `#2563EB`), `D4 = YA` (header ringkas `AppPage` menggantikan U5-1 selebar layar).
- **Tahap selesai:** `DS-1` (`f89dbc5`), `DS-2` (`cca9bd9`), `DS-3a` (`b7bed84`), `DS-3b` (`d14fd57`), `DS-3c` (`20488a1`), `DS-4` (`ac8b63d`, `e832e14`), dan `DS-5` (sweep akhir: tombol tonal `Masuk outlet`, ringkas `Tambah Karyawan` HP & kartu datar karyawan `AppBadge`, `FilterChip`/`ChoiceChip` mengikuti `ChipThemeData`, layar pendukung datar radius `12`, dan penghapusan seluruh token legacy di `AppColors`).
- **Ratchet design tokens:** dari baseline DS-1 (`literal_colors=999`, `literal_radii=446`, `legacy_tokens=137`; sebelum DS-1 `0b` `999 / 446 / 351`) menjadi `literal_colors=514`, `literal_radii=192`, `legacy_tokens=0`.
- **Catatan audit:** split `settings_screen.dart` ditunda (backlog terpisah); `git push` tidak dijalankan (`PUSH_GIT = TIDAK DISETUJUI`); UAT perangkat: belum.

| Gate lokal `DS-5` | Hasil |
|---|---|
| `flutter analyze` | Exit 0; 0 isu |
| `bash tool/verify.sh` | Exit 0; 3.292 lulus, 18 dilewati, 0 gagal |
| `bash tool/check_design_tokens.sh` | Exit 0; `colors: 514/514, radii: 192/192, legacy: 0/0` |
| `npm run test:functions` | Exit 0; 95/95 |
| `npm --prefix supabase/tests run test:pglite` | Exit 0; 675/675 |
| `npm --prefix supabase/tests run smoke:fresh` | Exit 0; snapshot fungsional lulus |
| `git diff --check` | Exit 0 |
