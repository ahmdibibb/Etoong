# Master Plan dan Task Etoong

**Versi:** 1.0, 13 November 2026
**Pemilik:** Product Owner (PO)
**Selaras dengan:** `PRD.md` v1.1.2 dan `PRODUCT_BLUEPRINT.md` v0.7. Bila bertentangan, Blueprint berlaku sampai PO merevisi PRD.

Dokumen ini adalah rencana kerja dari awal sampai akhir: urutan paket, task per paket, syarat selesai, keputusan yang masih ditunggu, dan format laporan balik. Isi produk (apa dan mengapa) ada di PRD. Alasan, celah, dan keputusan rinci ada di Blueprint. Dokumen ini tidak mengulanginya; ia merujuk ID-nya (`S-xx`, `P-xx`, `D-xx`, `PK-xx`).

---

## 1. Cara memakai dokumen ini

**Peran**

- **PO** menjalankan pekerjaan di tempat lain (model coding atau developer), lalu mengirim laporan pengerjaan ke penyusun dokumen ini.
- **Penyusun (teman diskusi)** membaca laporan, mereview terhadap Blueprint, mencatat temuan, dan menjaga dokumen tetap selaras. Penyusun tidak mengerjakan kode kecuali PO memintanya.

**Alur per paket**

1. PO memilih paket berikutnya sesuai urutan di bagian 4.
2. PO menyalin ke model coding: bagian 2 (aturan paket), bagian paket yang bersangkutan, dan Blueprint (bagian yang dirujuk paket itu).
3. Model coding mengerjakan task berurutan, menjalankan gate, lalu menulis laporan dengan format bagian 8.
4. PO mengirim laporan ke penyusun. Penyusun mereview dan menjawab: lulus, atau daftar koreksi.
5. Setelah lulus dan PO setuju, status di bagian 5 diperbarui dan paket berikutnya dimulai.

**ID task** memakai format `PK-03.T2`. Sebut ID ini di laporan supaya mudah dilacak.

---

## 2. Aturan paket (salin ke setiap prompt pengerjaan)

Ini ringkasan Blueprint bagian 10. Teks aslinya berlaku bila ada beda.

1. **Satu paket, satu tujuan.** Kerjakan hanya ID yang disebut paket itu. Temuan lain dicatat di laporan, tidak dikerjakan.
2. **Database:** paling banyak satu migration baru per paket atau sub-paket, forward-only. Dilarang mengubah migration yang sudah ada atau sudah di-push. Nama berawalan fase yang dikenali helper test (`phase2_`, `phase3_`, dan seterusnya). Perbarui daftar di `supabase/tests/migration_integrity.test.mjs` (array `expected`) dan daftar objek terverifikasi di `supabase/tests/build_fresh_setup.mjs`. Nama file test baru ditambahkan ke `test:phase2` dan `test:pglite` di `supabase/tests/package.json`. Daftar migration tidak ditulis di `package.json`.
3. **Hosted:** dilarang `db push`, `migration repair`, `db reset`, deploy atau perubahan Edge Function dan secret, serta mutasi data hosted, kecuali ada approval eksplisit dari PO untuk tindakan itu. Urutan wajib untuk database: backup, preflight, dry-run, approval, push, verifikasi.
4. **Izin** harus selaras di empat tempat: matriks Blueprint 3.4, seed migration, `lib/config/permissions.dart`, dan test. Ditegakkan di server dan UI.
5. **Uang dihitung server.** Klien hanya menampilkan.
6. **Tampil berarti berfungsi.** Menu atau pengaturan baru harus bekerja dari ujung ke ujung. Jika belum, jangan ditampilkan.
7. **Test dulu** untuk bug yang dibuktikan (merah, lalu perbaiki). Layar yang berubah wajib lolos layout HP dan tablet, portrait dan landscape, text scale 1.0, 1.5, dan 2.0.
8. **Gate lokal wajib:** `flutter analyze`, `flutter test`, `npm --prefix supabase/tests run test:pglite`, `npm --prefix supabase/tests run build:fresh`, `npm --prefix supabase/tests run smoke:fresh`. Laporkan angka nyata (jumlah lulus dan gagal). Root `package.json` punya `test` = `bash tool/verify.sh`; jalankan bila bash tersedia.
9. **Dokumentasi:** perbarui dokumen topik yang ada, jangan buat laporan baru per sesi. Pakai status `implemented`, `verified locally`, `deployed`, `device tested`, `production ready` secara jujur.
10. **Git:** jangan commit atau push kecuali PO meminta. Jangan menyentuh `graphify-out/` dan `.agents/`. Working tree berisi perubahan lain; jangan menimpa yang bukan milik Anda dan baca file sebelum mengeditnya.
11. **Referensi desain:** ikuti alur dan praktik UX Majoo, jangan salin merek, aset, atau teks promosi.
12. **Definisi selesai:** gate lokal lulus, matriks izin selaras, dokumen diperbarui, paket review `db push` disiapkan bila ada migration, dan daftar hal yang belum diverifikasi ditulis jujur.
13. **Ambiguitas keputusan produk:** tanya PO, jangan menebak. Keputusan teknis kecil boleh diambil; catat alasannya di laporan.
14. **Jangan mengklaim** `deployed`, `device tested`, `UAT passed`, atau `production ready` untuk apa pun sebelum benar-benar terbukti.

---

## 3. Keputusan terkunci (jangan dibahas ulang di pengerjaan)

Semua dari PO, 12 sampai 13 November 2026. Rinciannya di Blueprint bagian 8 dan 11.

**Produk dan sasaran**
- Sasaran UMKM: kedai kopi, warung makan, toko baju, toko buku, toko pizza, bengkel, dan sejenisnya. Bukan swalayan, minimarket, atau supermarket.
- Pembayaran awal hanya Tunai, EDC, Transfer. QRIS kelas 2. Tanpa biaya layanan (service charge).
- Scanner barcode Bluetooth atau USB: kelas 3. Tidak dibuat sekarang.
- Navigasi: drawer di ponsel, rail di tablet. Tanpa bottom navigation.
- Label role di layar: **Pemilik, Manajer, Kasir, Gudang, Staf**. Tidak ada role kustom.
- Pengaturan dekoratif disembunyikan sampai berfungsi dan dibutuhkan (`D-10`).

**Identitas dan akses** (`D-04`, `D-05`, `D-08`, `D-13`, `D-17`)
- Hanya Pemilik yang memakai email dan sandi. Karyawan dibuat tanpa email (akun internal) lewat Edge Function.
- Perangkat didaftarkan Pemilik. Jumlah perangkat tidak dibatasi. Token perangkat berlaku sampai Pemilik mengeluarkan atau mencabutnya.
- Masuk sehari-hari: pilih nama + PIN 6 digit. Pemilik ikut masuk lewat nama + PIN setelah perangkat terdaftar.
- PIN awal ditetapkan Pemilik dan wajib diganti saat pertama masuk. 5 PIN salah berturut-turut mengunci 15 menit, dihitung server.
- Kunci otomatis default 5 menit (pilihan 1, 2, 5, 10, 15 menit atau mati), diatur Pemilik. Saat offline, hitung waktu diam berhenti. Ganti pengguna butuh online.
- Manajer boleh kelola Kasir, Gudang, dan Staf; tidak boleh mengubah Manajer lain atau Pemilik. Perangkat terdaftar, ubah email atau sandi, dan reset PIN Pemilik tetap hanya Pemilik.
- Aksi Pemilik paling sensitif (daftarkan atau cabut perangkat, ubah email atau sandi, reset PIN Pemilik) meminta kata sandi akun.
- Kasir hanya melihat transaksi miliknya (hari berjalan).
- Absensi disatukan dengan daftar karyawan dan satu PIN (`D-05`).
- Spike `PK-06s` sudah selesai dengan rekomendasi GO bersyarat untuk PK-06b dan PK-06c. Cadangan pendekatan A (karyawan dengan email) tidak dipicu karena kriteria 3 dan 6 lulus.

**Kas dan shift** (Blueprint Lampiran F)
- P1: snapshot shift yang sudah tutup tidak pernah berubah.
- P2: Pemilik atau Manajer boleh void tanpa shift terbuka; dibukukan ke "shift terakhir" sebagai koreksi setelah tutup.
- P3: semua pengeluaran wajib shift terbuka; `drawer` mengurangi kas laci; `non_drawer` hanya mengurangi hasil operasional; semua pengeluaran mengurangi hasil operasional.
- P4: Rekap Kas hanya memuat pengeluaran. Sisa kas tunai dan hasil operasional berada di Laporan.
- P5: database hosted adalah dev; toko uji adalah "Bengkel Yanto". Ledger append-only, jadi data uji tidak bisa dibersihkan.
- Tutup kasir meminta PIN, lalu laporan, lalu tutup final, lalu cetak, lalu gate "Buka Kasir".

---

## 4. Peta paket dan urutan

```text
[Fase 0 docs] -> PK-01 (M2D) -> PK-03 (hardening) -> PK-06s (spike) -> PK-06a (PIN)
   -> PK-02 (M2E) -> PK-04 (role) -> PK-06b (karyawan tanpa email)
   -> PK-06c (perangkat, nama+PIN, kunci otomatis) -> PK-05 (onboarding)
   -> PK-07 (UX/bug) + PK-08 (kategori produk) -> UAT -> PK-09 (offline, M4)
```

Alasan urutan: keamanan data sebelum ada karyawan nyata; spike sebelum PK-06b karena hasilnya menentukan bentuk identitas; PIN sebelum Laporan Tutup Kasir karena tutup kasir meminta PIN; role sebelum karyawan dan onboarding karena keduanya bergantung pada matriks izin yang benar; onboarding sesudah perangkat terdaftar karena langkahnya membuat PIN Pemilik dan mendaftarkan perangkat. PO boleh mengubah urutan selama kolom "Bergantung pada" dihormati.

| Paket | Nama | Menutup | Bergantung pada | Ukuran |
|---|---|---|---|---|
| Fase 0 | Dokumen sesuai keputusan PO | `DOC-01` sampai `DOC-04` | — | Selesai |
| **PK-01** | M2D: koreksi pasca-tutup, sumber dana pengeluaran, perbaikan layar shift | `P-08`; sebagian `S-06` | — | Besar |
| **PK-03** | Hardening data (H1) | `S-01`, `S-02`, `S-03` (tulis langsung), `S-04`, `S-11` | PK-01 | Sedang |
| **PK-06s** | Spike akun internal dan sesi dari server | keputusan GO bersyarat PK-06b/PK-06c | PK-03; approval deploy ke `Etoong Dev` | Selesai |
| **PK-06a** | PIN per akun di server | `S-03` sisa, `P-21`, `D-13` | PK-03 | Deployed (Fase A+B) |
| **PK-02** | M2E: Laporan Tutup Kasir, PIN tutup kasir, cetak, gate Buka Kasir | `P-09` | PK-01, PK-06a | Besar |
| **PK-04** | Penegakan role (R1) | `S-06`, `S-07`, `S-08`, `S-09`, `S-14`, `P-15`, `P-22` | PK-03 | Besar (dipecah) |
| **PK-06b** | Karyawan tanpa email | `P-05`, `P-06`, `S-05`, `S-13`, `D-05` | PK-06a, PK-04, PK-06s lulus | Deployed ke Etoong Dev (Fase A+B); satu task selesai sebagian |
| **PK-06c** | Perangkat terdaftar, nama + PIN, kunci otomatis | pengalaman perangkat bersama | PK-06b; review keamanan | Besar (dipecah) |
| **PK-05** | Onboarding dan jenis usaha (O1) | `P-01`, `P-02`, `P-03`, `P-07` | PK-04, PK-06c | Besar (dipecah) |
| **PK-07** | Perbaikan UX dan bug | `P-10`, `P-11`, `P-12`, `P-13`, `P-14`, `P-17`, `P-19`, `P-20` | — | Selesai (lokal) |
| **PK-08** | Layar kategori produk dan soft delete produk | `P-16`, `P-23` | PK-04 | Kecil-sedang |
| **UAT** | Real-device smoke dan UAT per role | `device tested`, `UAT passed` | PK-01 sampai PK-08 | Manual |
| **PK-09** | M4 offline cash POS | roadmap M4 | UAT lulus | Besar |

Paket berukuran Besar dipecah menjadi sub-paket sebelum dikerjakan, dengan satu migration per sub-paket.

---

## 5. Status saat ini (21 November 2026)

Ringkasan saja. Gate dan bukti per paket ada di bagian 10, jadi paket yang sudah ditutup tidak diulang di sini.

| Paket | Status | Catatan |
|---|---|---|
| Fase 0 (docs) | Selesai | Blueprint v0.8, PRD 1.1.2, `PRODUCT.md` jadi penunjuk, `README.md` memuat PRD dan Blueprint. |
| PK-01 | **Deployed ke Etoong Dev** | T1 sampai T10 selesai. Gate lokal dan hosted lulus; smoke tulis M2D dilewati. Bukan device tested, UAT passed, atau production ready. |
| PK-03 | **Deployed ke Etoong Dev** | T1 sampai T8 dan Fase B selesai. History 24/24 saat PK-03; policy, grant, fungsi, dan jumlah baris diperiksa read-only. Smoke tulis tidak dijalankan. |
| PK-02 | **Deployed ke Etoong Dev** | T1-T7 selesai; Fase A dan Fase B selesai 17 Nov 2026. Lokal: analyze 0 isu, Flutter 533/533, PGlite 275/275, fresh 41 sumber/35 tabel/144 fungsi, `tool/verify.sh` lulus. Hosted: backup `20261116_151208_pra_PK02`, dry-run satu migration, push `20261117000000`, history 26/26, smoke tulis PK-02 18/18, regresi 29/29 + 8/9 + 9/9 + 21/21. Bukan device tested, UAT passed, atau production ready; build aplikasi baru belum dirilis. |
| PK-06b | **Deployed ke Etoong Dev** (Fase A+B) | T1-T6, T8, T9 selesai; T7 selesai sebagian karena bukti hosted untuk "akun email lama masuk lalu wajib buat PIN" belum ada. |
| PK-06c | **Deployed ke Etoong Dev** (Fase A+B) | T1-T7 selesai; migration `20261120000000` di-push 20 Nov 2026. |
| PK-05 | **Deployed ke Etoong Dev** (Fase A+B) | Migration `20261122000000` di-push 20 Nov 2026; history 31/31, 42 tabel, 193 fungsi; smoke tulis 18/18 (percobaan pertama 8/18 karena skrip mengirim body RPC berupa array, bukan kode produksi; diperbaiki dan dijalankan ulang penuh); backup `20261120_205702_pra_pk05`; row count 38 tabel lama kembali ke baseline, fixture 0. [Bukti](PK05_ONBOARDING_DB_PUSH_REVIEW.md). Bukan device tested, UAT passed, atau production ready. |
| PK-07 | **Selesai (lokal)** | T1-T9 selesai, tanpa migration (tanpa Fase B). Lokal: analyze 0 isu, Flutter 1.132/1.132, PGlite 504/504, Edge 56/56, fresh 46 sumber/42 tabel/193 fungsi, `tool/verify.sh` lulus, `git diff --check` lulus. Belum diuji perangkat, belum UAT, belum production ready. |
| PK-08 | **Deployed ke Etoong Dev** (Fase A+B) | T1-T3 selesai. Lokal: analyze 0 isu, Flutter 1.169/1.169, PGlite 513/513, Edge 56/56, fresh 47/42/202. Hosted: Gate 0-3, push `20261123000000`, history 32/32, smoke Lapis 2 lulus, fixture 0. |
| UAT, PK-09 | Belum dimulai | `OPS-ROLLOUT.T1` belum dikerjakan. |

**Hasil terverifikasi untuk PK-01 (lokal, 14 November 2026):**
- `flutter analyze`: 0 isu.
- `flutter test`: 484 lulus, 0 gagal (baseline sebelum PK-01: 434).
- `npm --prefix supabase/tests run test:pglite`: 203 lulus, 0 gagal (baseline sebelum perbaikan T9: 202; sebelum PK-01: 180).
- `build:fresh`: 38 file sumber, 33 tabel, 132 fungsi; `smoke:fresh`: lulus.
- `tool/verify.sh` melalui Git Bash: lulus, termasuk analyze, redaction guard, dan 484 test Flutter.
- Migration `supabase/migrations/20261114000000_phase2_10_shift_correction_and_expense_source.sql`
  sudah diterapkan ke hosted `Etoong Dev` pada 15 November 2026. Paket bukti:
  `docs/PK01_M2D_DB_PUSH_REVIEW.md`.
- Test utama: `supabase/tests/phase2_shift_correction.test.mjs` (23/23), `test/features/cash_shift/cash_shift_screen_test.dart`, `test/features/rekap_kas/add_expense_screen_test.dart`, dan test layout lintas HP/tablet, portrait/landscape, text scale 1.0/1.5/2.0.
- Belum: hosted, perangkat nyata, UAT, printer, konkurensi void/close/expense bersamaan.

---

## 6. Paket dan task

Setiap paket berisi: tujuan, bergantung pada, task berurutan, syarat selesai, di luar lingkup, dan keputusan yang harus ada sebelum mulai. Kotak `[x]` berarti selesai dan terverifikasi lokal; `[ ]` belum.

### PK-01 (M2D): koreksi pasca-tutup, sumber dana pengeluaran, perbaikan layar shift

**Tujuan:** angka shift dan kas benar; shift tertutup tidak pernah berubah; pengeluaran punya sumber dana. **Menutup:** `P-08`, sebagian `S-06`. **Rancangan rinci:** Blueprint Lampiran F dan G. **Hosted:** tidak disentuh.

- [x] **PK-01.T1** Test pglite merah sebagai bukti (`phase2_shift_correction.test.mjs`).
- [x] **PK-01.T2** Angka shift dari server, trigger shift beku, perbaikan `transaction_count` di rekonsiliasi.
- [x] **PK-01.T3** Void setelah tutup menjadi koreksi setelah tutup (`resolve_correction_shift`, `transactions.void_shift_id`, `cash_shifts.prior_shift_void_cash`).
- [x] **PK-01.T4** Sumber dana pengeluaran (`record_expense_v1`, `resolve_expense_shift`, kolom `fund_source` dan `fund_source_note`, kas keluar otomatis, pengembalian kas saat hapus).
- [x] **PK-01.T5** Rekap Kas harian di server (`drawer_expenses`, `non_drawer_expenses`, `cash_remaining`).
- [x] **PK-01.T6** Flutter, layar Shift memakai angka server. **Selesai dan verified locally:**
  - Jalankan `flutter analyze` dan `flutter test` untuk baseline; perbaiki test yang rusak karena perubahan model.
  - `lib/features/cash_shift/screens/cash_shift_screen.dart`:
    - `_ActiveShiftCard`: tambah metrik "Pembatalan dari shift lain" bila `priorShiftVoidCash` lebih dari 0.
    - `_CloseShiftSheet`: pakai `ref.watch(shiftSummaryProvider(widget.shift.id))` dengan cadangan `widget.shift`; hapus rumus lokal; rincian: Modal awal, Penjualan tunai, Kas masuk, Kas keluar (negatif), "Pembatalan dari shift lain" (negatif, bila lebih dari 0). Jangan menambah PIN tutup kasir (itu PK-02).
    - `_HistoryTile` dapat diketuk membuka `_ShiftDetailSheet`: angka beku dari `shiftSummaryProvider` dan blok "Koreksi setelah tutup" (jumlah, efek kas, daftar item). Bila server menjawab 42501, tampilkan "Anda tidak punya izin melihat ringkasan shift ini".
  - Aman bila `expected_cash` kosong (pengguna tanpa hak hanya menerima 8 kunci identitas dari `get_active_cash_shift_v2`). Pemakai lain `computedExpectedCash`: `lib/screens/dashboard/widgets/tablet_metrics_row.dart:79-80`.
  - Test: `test/models/phase2_domain_test.dart` (~baris 197, harus tetap lulus; tambah kasus `expectedCash` server menang, `priorShiftVoidCash`, parsing `post_close_corrections`); test widget kartu aktif, sheet tutup, dan sheet detail di HP dan tablet, portrait dan landscape, text scale 1.0, 1.5, 2.0 (perluas `test/layout/phase2_layout_test.dart` atau file baru).
- [x] **PK-01.T7** Flutter, form pengeluaran dan Rekap Kas. **Selesai dan verified locally.**
  - `lib/features/rekap_kas/repositories/rekap_kas_repository.dart`: `addExpense` (~baris 97-127) beralih dari `insert` langsung ke `rpc('record_expense_v1', ...)` dengan parameter `fundSource` dan kunci idempotensi `Idempotency.newKey('expense')` yang dibuat sekali per sesi form. `deleteExpense` tetap DELETE biasa; tampilkan pesan error server apa adanya. Pemanggil lain `deleteExpense`: `lib/screens/reports/widgets/report_expenses_section.dart:449`.
  - `lib/features/rekap_kas/screens/add_expense_screen.dart`: pilihan "Uang laci" atau "Di luar laci" dan catatan sumber dana opsional. Kasir tanpa shift sendiri diblokir dan diarahkan membuka kasir; Pemilik/Manajer tetap mengandalkan keputusan server. Tidak ada aksi SnackBar untuk mengganti sumber. Setelah sukses, invalidate ringkasan pengeluaran, laporan, shift aktif, ringkasan shift, dan riwayat shift.
  - Model: `daily_expense.dart` menambah `fundSource`, `fundSourceNote`, dan `shiftId`; `daily_summary.dart` dan `financial_report.dart` membaca total sumber, `cashRemaining`, scope filter, serta atribusi pengeluaran.
  - `lib/features/rekap_kas/screens/rekap_kas_screen.dart`: hanya menampilkan total dan rincian pengeluaran, termasuk badge serta catatan sumber. Pendapatan, transaksi, sisa kas tunai, dan hasil operasional berada di Laporan. Riwayat 30 hari hanya menampilkan total pengeluaran.
  - Test: `test/models/daily_summary_test.dart`, `test/models/financial_report_test.dart`, test widget form dan layar Rekap Kas (termasuk `RekapKasScreen` di `test/layout/tablet_layout_test.dart`).
  - Catatan: tanpa langkah ini semua pengeluaran dari aplikasi tercatat `non_drawer` dan kas laci tidak berkurang.
- [x] **PK-01.T8** Dokumen, gate, dan paket review `db push`. **Selesai; paket review disiapkan, tidak dijalankan.**
  - Perbarui: `docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md` (D2 dan DOC-06 digantikan M2D; sekitar baris 19, 75, 87-90, 302, 335-336, 382), `docs/DATABASE.md`, `docs/ROADMAP.md` (tambah M2D = PK-01 dan M2E = PK-02), `docs/QUALITY.md` bila memuat daftar gate, Blueprint Lampiran G (status), Lampiran C `DOC-06` selesai, `P-08` tertangani di kode lokal. Perbaiki komentar usang di `lib/providers/report_provider.dart:48` dan `report_expenses_section.dart:238-241`.
  - Jalankan seluruh gate (aturan 8) dan laporkan angka nyata.
  - Siapkan paket review `db push` mengikuti bentuk `docs/M2C_M3_DB_PUSH_REVIEW.md`: daftar migration dan hash, dampak dan risiko, langkah backup, preflight, dry-run, approval, push, verifikasi. **Jangan dijalankan.**
  - Tulis jujur: RLS dan grant hosted belum diuji (baseline test tidak punya RLS di `daily_expenses`); pagar `drawer` memakai trigger dan GUC `etoong.expense_rpc`, bukan policy; policy INSERT lama di hosted tidak diubah; alur void, close, dan expense bersamaan belum diuji dengan beberapa koneksi.
- [x] **PK-01.T9** Fase A: cek pemilik shift tujuan saat pengembalian kas
  pengeluaran laci, test merah-hijau, regenerasi fresh setup, sinkronisasi
  Blueprint v0.7, PRD v1.1.2, dan paket review. Hosted tidak disentuh.
- [x] **PK-01.T10** Fase B: Gate 0-3, approval push terpisah, push satu
  migration, dan verifikasi pasca-push. **Selesai 15 November 2026.** Backup:
  `D:\Etoong-db-backups\20261114_002908_pra_M2D`; history 23/23; row count
  33/33 tidak berubah. Smoke tulis belum disetujui.

**Syarat selesai Fase A PK-01:** T1-T9 `[x]`, gate lokal lulus, paket review
`db push` siap, dan dokumen selaras. PK-01 baru berstatus deployed ke Etoong Dev
setelah T10 selesai. PO menyetujui Fase B dan push secara terpisah.
**Di luar lingkup:** PIN tutup kasir dan Laporan Tutup Kasir (PK-02), hardening `S-01` sampai `S-04` (PK-03), izin `expenses.*` (PK-04).

---

### PK-03: hardening data (H1)

**Tujuan:** menutup celah keamanan yang membuat data dan PIN terbaca atau tertulis oleh peran yang tidak berhak. **Menutup:** `S-01`, `S-02`, `S-03` (tulis langsung), `S-04`, `S-11`. **Bergantung pada:** PK-01 (migration berurutan). Hampir seluruhnya database; satu migration.

**Sebelum mulai:** verifikasi kondisi nyata tiap tabel di kode dan DB test (grant, policy, RPC). Beberapa temuan di Blueprint berstatus pembacaan statis (`[inferensi]`); buktikan dengan test merah dulu.

- [x] **PK-03.T1** Test merah untuk setiap celah: kasir/gudang/staf membaca `employees.pin_hash`; anggota biasa menulis langsung `stock_opname_sessions` dan `stock_opname_items`; menulis langsung `attendance_records`; anggota biasa membaca `transactions`, `transaction_items`, dan memanggil `get_daily_summaries` tanpa `reports.view`; kasir membaca shift dan movement orang lain. Pakai `SET ROLE authenticated` (lihat pola di `phase2_organization_branch.test.mjs`).
- [x] **PK-03.T2** `S-01`: hanya kolom non-rahasia `employees` yang bisa di-SELECT klien; `pin_hash` tidak terbaca (pindah ke tabel tanpa akses klien atau cabut grant kolom). Pastikan `verify_employee_pin` dan alur absensi yang ada tetap berfungsi.
- [x] **PK-03.T3** `S-02`: cabut tulis langsung tabel opname; semua tulis lewat RPC yang sudah ada. Ubah test yang memakai tulis langsung. Cek kode Flutter yang menulis langsung.
- [x] **PK-03.T4** `S-03` (bagian tulis langsung): cabut INSERT/UPDATE langsung `attendance_records`; clock-in/out hanya lewat RPC. Verifikasi PIN di server menyusul di PK-06a.
- [x] **PK-03.T5** `S-04`: `get_daily_summaries` mengecek izin (`reports.view` untuk angka toko; ringkasan shift sendiri untuk Kasir). Policy `transactions` dan `transaction_items`: `reports.view` melihat semua; selain itu hanya `cashier_id = auth.uid()` pada hari berjalan (Asia/Jakarta). Sesuaikan layar Riwayat Transaksi dan Dashboard Kasir agar tidak meminta data yang tidak boleh.
- [x] **PK-03.T6** `S-11`: policy `cash_shifts` dan `cash_shift_movements` dibatasi ke milik sendiri kecuali `shift.manage` atau `reports.view`. Pastikan alur gate buka kasir, tutup shift, dan `get_active_cash_shift_v2` tidak rusak.
- [x] **PK-03.T7** Sesuaikan klien Flutter dan test yang bergantung pada akses lama. Tambah test isolasi tenant baru.
- [x] **PK-03.T8** Dokumen, gate, paket review `db push` (tidak dijalankan).
- [ ] **OPS-RESTORE.T1** Perbaiki `restore_rehearsal.mjs` (urutan index sebelum
  foreign key) dan uji ulang pada backup terbaru
  `D:\Etoong-db-backups\20261115_152401`. Jalur restore harus terbukti lulus
  sebelum database client pertama dipakai.

**Syarat selesai:** semua celah di atas punya test yang membuktikan penolakan; suite lama hijau; tidak ada fitur yang rusak untuk peran yang berhak.
**Di luar lingkup:** izin `expenses.*`, enforcement `pos.discount` dan lainnya (PK-04), PIN server-side (PK-06a).

**Status, 15 November 2026:** T1-T8 selesai dan migration PK-03 sudah
diterapkan ke `Etoong Dev`. Gate lokal: analyze 0 isu, Flutter 500/500,
PGlite 210/210, Phase 2 132/132, fresh 39 sumber/33 tabel/132 fungsi, smoke
dan `tool/verify.sh` lulus. Hosted: history 24/24 mismatch 0, sembilan policy
PK-03 tanpa policy lama, hak tabel/kolom `anon` 0/0, `pin_hash` tertutup,
fungsi definer dan row count 33/33 terverifikasi read-only. Smoke tulis tidak
dijalankan. Paket bukti:
`docs/PK03_DATA_HARDENING_DB_PUSH_REVIEW.md`.

---

### PK-06s: spike akun internal dan sesi dari server

**Tujuan:** membuktikan bahwa mekanisme `D-17` berfungsi di project ini, sebelum PK-06b dan PK-06c dibangun. **Bergantung pada:** PK-03. **Butuh approval PO** untuk deploy Edge Function ke `Etoong Dev`.

Kode spike bersifat sekali pakai dan dilabeli jelas. Mengubahnya menjadi kode produk adalah permintaan baru.

- [x] **PK-06s.T1** Rancang percobaan dan minta approval PO (daftar yang akan di-deploy, secret yang dibaca, data uji, rencana pembersihan).
- [x] **PK-06s.T2** Jalankan 9 kriteria di Blueprint `D-17`, dilaporkan satu per satu (lulus atau gagal beserta bukti):
  1. Edge Function dapat di-deploy ke `Etoong Dev` dan membaca secret service role.
  2. `createUser` untuk akun internal berhasil; trigger `handle_new_user` tidak membuat toko, organisasi, register, atau kategori placeholder untuk akun itu.
  3. Sesi karyawan terbentuk dari token perangkat + PIN tanpa ada surel terkirim; RPC yang ada bekerja sebagai karyawan itu (buka shift `opened_by`, checkout `cashier_id = auth.uid()`, izin diterima atau ditolak sesuai role).
  4. Kunci percobaan 5 kali berlaku di server dan tidak bisa dilewati lewat jalur lain.
  5. Token perangkat yang dicabut langsung berhenti bekerja; akun nonaktif tidak bisa membuka sesi dan sesi aktifnya berakhir.
  6. Batas laju Auth per alamat IP: beberapa kasir bergantian masuk dari satu jaringan toko tidak terkena batas. Catat berapa penggantian per jam yang aman.
  7. Masa berlaku sesi dan perilaku refresh bagi karyawan yang idle lama.
  8. Pengaturan "Confirm email" dan penyedia email project tidak mengubah hasil.
  9. Waktu masuk (pilih nama + PIN sampai sesi siap) di jaringan seluler biasa; target di bawah 2 detik [usul].
- [x] **PK-06s.T3** Laporan singkat: hasil tiap kriteria dan rekomendasi go atau no-go. Bersihkan data uji dan fungsi spike sesuai rencana yang disetujui.

**Aturan keputusan:** bila kriteria 3 atau 6 gagal, pakai pendekatan A (karyawan dengan email) dan Blueprint direvisi. PO memutuskan.

**Status akhir setelah S4, 15 November 2026:** L1 dan L2 lulus 3/3 di PGlite.
SQL usulan `handle_new_user` mempertahankan bootstrap akun biasa, sedangkan
akun bertanda internal hanya membuat profil; setelah assignment oleh service,
izin role berfungsi. Sepuluh increment paralel dengan
`UPDATE ... failed = failed + 1 RETURNING` menghasilkan 1 sampai 10 tanpa
kehilangan, sedangkan simulasi metadata read-modify-write kehilangan satu
increment. Baseline sebelum spike: analyze 0 isu, Flutter 500/500, PGlite
210/210, fresh 39 sumber/33 tabel/132 fungsi, smoke lulus.

S1 deployed dengan CLI 3.0.0 memakai `--remote=yxqfxlcduvbfbfyrpvbg`,
`--use-api`, dan `--yes`. Status kriteria setelah S3: 1 lulus, 2 gagal,
3 lulus, 4 gagal, 5 sebagian, 6 lulus, 7 sebagian, 8 lulus, 9 lulus. State app metadata tidak
atomik: 10 percobaan paralel menyimpan counter 1 dan balapan pencabutan
menghidupkan token lagi 2/10. S2 mencabut membership, menonaktifkan toko, dan
memban tiga akun; ledger tidak dihapus. S3 membuktikan 6/6 pergantian
realistis, burst 30 verifikasi, 429 pada permintaan ke-31, dan pemulihan satu
request setelah 10,2 detik. PIN RPC berhasil 60/60 sebelum dan 10/10 saat Auth
dibatasi. Rekomendasi akhir: GO bersyarat PK-06b/PK-06c; app metadata untuk
state keamanan NO-GO. S4 menghapus fungsi `spike-pk06s-session`; `functions
list` mengembalikan `[]`. Source dipindah ke
`supabase/spikes/pk06s/function/index.ts`, folder `supabase/functions` dihapus.
Data fixture berledger tetap disimpan.
Laporan: `docs/PK06S_SPIKE_REPORT.md`.

**Syarat GO yang mengikat paket berikutnya:**

- `PK-06a`: hash PIN, counter gagal, dan `locked_until` di Postgres dengan
  operasi atomik; verifikasi PIN lewat RPC tanpa memakai kuota Auth.
- `PK-06b`: `handle_new_user` mengenali akun internal; PIN awal ditetapkan
  Pemilik atau Manajer bersesi, bukan operasi `enroll`.
- `PK-06c`: tabel perangkat Postgres berindeks, revoke atomik, status aktif
  diperiksa server-side, dan batas laju sendiri. App metadata dan `listUsers`
  dilarang untuk state keamanan.
- `OPS-ROLLOUT.T1`: rencana rollout per client wajib ada sebelum client
  pertama; lihat task di bawah.

---

### OPS-ROLLOUT: rollout per client

**Tujuan:** setiap client baru mendapat urutan deploy yang sama dan tidak
melewatkan pengaturan Auth yang menjadi syarat keamanan.

- [ ] **OPS-ROLLOUT.T1** Rencana rollout per client: urutan migration, deploy
  Edge Function, dan pengaturan Auth. PK-06c mewajibkan JWT expiry 900 detik;
  ukur `expires_in`, refresh sesi aktif, dan penolakan JWT setelah kedaluwarsa.
  Ubah pengaturan hosted hanya setelah persetujuan tertulis PO.

**Syarat selesai:** rencana memuat urutan migration, daftar Edge Function yang
di-deploy, pengaturan Auth yang wajib (konfirmasi email, penyedia email, batas
laju), dan langkah verifikasi setelah rollout.

---

### PK-06a: PIN per akun di server

**Tujuan:** PIN di-hash dan diverifikasi di server, dengan kunci percobaan, ganti PIN sendiri, step-up, dan absensi yang memverifikasi PIN di server. **Menutup:** `S-03` sisa, `P-21`, `D-13`. **Bergantung pada:** PK-03.

- [x] **PK-06a.T1** Rancang penyimpanan PIN per akun (hash bcrypt, tidak terbaca klien), kunci percobaan (5 salah berturut-turut mengunci 15 menit, dihitung server), dan kontrak RPC. Laporkan rancangan ke penyusun sebelum menulis migration.
- [x] **PK-06a.T2** Test merah: PIN salah 5 kali mengunci akun; kunci tidak bisa dilewati; PIN tidak pernah terbaca klien. Bukti: dengan migration disembunyikan, 23/23 test baru gagal (pass 0, fail 23).
- [x] **PK-06a.T3** Migration dan RPC: buat PIN, ganti PIN sendiri (butuh PIN lama), verifikasi PIN untuk step-up (mengembalikan bukti singkat yang dipakai RPC sensitif), reset PIN (Pemilik; Manajer hanya untuk Kasir, Gudang, Staf).
- [x] **PK-06a.T4** Absensi: clock-in dan clock-out memverifikasi PIN di server dan memakai batas percobaan server. Hapus batas percobaan di klien (`attendance_screen.dart`).
- [x] **PK-06a.T5** Flutter: komponen PIN pad 6 digit, layar ganti PIN, wajib membuat PIN pada masuk berikutnya untuk akun email yang sudah ada. Layout HP dan tablet.
- [x] **PK-06a.T6** Dokumen, gate, paket review `db push`. Fase B selesai 16 November 2026: Gate 0–3 lulus (lokal ulang, preflight read-only, backup `20261115_221352`, dry-run satu migration), `db push --remote --yes` menerapkan tepat satu migration, verifikasi pasca-push read-only lulus, lalu smoke tulis hosted Phase 4/5 29/29 dan konkurensi PK-06a 9/9 lulus dengan fixture dibersihkan. Urutan pemasangan wajib database dulu, build aplikasi baru sesudahnya; replay migration menandai `pin_must_change` pada karyawan yang sudah ada.

**Syarat selesai:** tidak ada jalur klien yang membaca atau membandingkan hash PIN; batas percobaan terbukti di test.
**Syarat dari PK-06s:** hash, counter gagal, dan waktu kunci berada di Postgres dengan satu operasi atomik; verifikasi PIN lewat RPC dan tidak mengonsumsi kuota `verifyOtp`.
**Di luar lingkup:** karyawan tanpa email, perangkat terdaftar, kunci otomatis (PK-06b dan PK-06c); bukti PIN pada void, tutup kasir, dan tutup paksa; migrasi karyawan lama; akun internal; izin baru.

**Hasil Fase A (16 November 2026):** `docs/PK06A_PIN_SERVER_DB_PUSH_REVIEW.md`. Test merah 0/23 lalu hijau 23/23; Flutter 511/511; PGlite 233/233; fresh build 40 sumber, 35 tabel, 139 fungsi; smoke lulus. Keterbatasan: PGlite memakai shim `crypt`/`gen_salt` sehingga tidak menguji kekuatan bcrypt maupun konkurensi koneksi nyata; `must_change` belum menggerbang router; karyawan lama belum dimigrasi.

**Hasil Fase B (16 November 2026):** Gate 0–3 lulus; `db push --remote --yes` menerapkan tepat satu migration `20261116000000_phase2_12_pin_server_side.sql` (`seeds: []`, `roles: []`). Verifikasi pasca-push read-only: history hosted **25/25** tanpa mismatch, `user_pins`/`pin_proofs` ada dengan RLS aktif dan 0 hak tabel serta 0 hak kolom untuk `anon`/`authenticated`, tiga kolom PIN baru `employees` tertutup, `verify_employee_pin`/`employee_clock_in(uuid)`/`employee_clock_out(uuid)` tidak ada, signature 2-arg ada, `private_*` tanpa EXECUTE klien, dan row count 33 tabel lama identik baseline. Smoke tulis hosted: Phase 4/5 **29/29**, konkurensi PK-06a **9/9** (hitungan berhenti di 5 pada 10 permintaan paralel, PIN benar saat terkunci ditolak, bukti sekali pakai pada dua pemanggil paralel, `amr` password terbaca dari JWT). Fixture dibersihkan sampai baseline; tidak ada sisa data. Build aplikasi baru belum dirilis; status tetap bukan `device tested`, `UAT passed`, atau `production ready`.

---

### PK-02 (M2E): Laporan Tutup Kasir, PIN tutup kasir, cetak, gate Buka Kasir

**Tujuan:** alur tutup kasir lengkap seperti acuan Majoo. **Menutup:** `P-09`. **Bergantung pada:** PK-01, PK-06a. **Rancangan:** Blueprint A-04 dan Lampiran F.

- [x] **PK-02.T1** Rancang penyimpanan isi laporan yang dibekukan saat tutup (agar cetak ulang identik) dan kontrak RPC. Laporkan rancangan ke penyusun sebelum menulis migration. Koreksi setelah tutup tampil sebagai blok terpisah yang dihitung langsung saat cetak ulang (PK-01).
- [x] **PK-02.T2** Test merah: PIN salah menolak tutup; laporan tersimpan beku; cetak ulang identik; koreksi setelah tutup muncul terpisah.
- [x] **PK-02.T3** Server: tutup kasir meminta PIN (step-up, PK-06a); isi laporan: modal awal, pendapatan per metode bayar, pengeluaran per sumber dana beserta rincian, barang dan jasa terjual, kas seharusnya, kas dihitung, selisih; pesanan tersimpan belum dibayar sebagai peringatan tanpa memblokir (dari `saved_orders` yang sudah tersinkron, diberi label demikian).
- [x] **PK-02.T4** Flutter alur tutup: Tutup, PIN, hitung uang fisik dan alasan selisih, konfirmasi, pratinjau laporan (centang "Cetak laporan" dan "Cetak barang/jasa terjual"), tombol Tutup Kasir final, cetak, kembali ke gate. Shift baru berstatus tutup setelah tombol final.
- [x] **PK-02.T5** Flutter gate "Buka Kasir": modal di atas layar POS yang diredupkan ("Halo {nama}, sudah siap menerima pesanan?" dan tombol Buka Kasir). Layar input modal awal belum punya acuan; pakai sheet buka shift yang ada.
- [x] **PK-02.T6** Cetak laporan dan cetak produk terjual lewat printer yang ada (thermal 58 mm dan 80 mm, atau PDF sistem). Format tidak menyalin merek Majoo.
- [x] **PK-02.T7** Dokumen, gate, paket review `db push`.

**Keputusan yang masih terbuka:** layar input modal awal dan Hak Akses per role belum punya acuan gambar (Blueprint bagian 11 butir 10).

**Hasil Fase A (17 November 2026) — implementasi lokal, hosted tidak disentuh.**
Rancangan A0 disetujui PO (`docs/PK02_DESIGN.md`); Fase A selesai sampai T7 dan berhenti sebelum Fase B.

- **T2 test merah:** dengan migration disembunyikan, `phase2_shift_close_report.test.mjs` **37 gagal, 2 lulus** (E23 dan E25b lulus karena menguji perilaku yang sudah ada: GUC transaksi-lokal dan guard lama). Setelah T3: **40/40 hijau**, lalu **42/42** setelah perbaikan pra-Fase B (B8b, B8c).
- **T3 migration:** tepat satu berkas baru `supabase/migrations/20261117000000_phase2_13_shift_close_report.sql` (906 baris, SHA-256 `80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9`). 25 migration lama tidak diubah. Isi: kolom `cash_shifts.close_report` (jsonb) + `close_report_version` (int, CHECK ≥ 1); `verify_my_pin` dengan TTL per tujuan (10 menit `close_shift`/`force_close_shift`, 60 detik `reset_pin`/`void_transaction`) dan **satu bukti hidup per pengguna+tujuan** (bukti lama yang belum terpakai dimatikan); `private_build_shift_close_report` sebagai satu-satunya penyusun laporan; `close_cash_shift_v3`, `preview_shift_close`, `get_shift_close_report`; trigger `guard_shift_close_rpc` (BEFORE INSERT OR UPDATE) yang **tetap berlaku untuk `service_role` dan `postgres`** (hanya RLS dan grant yang dilewati); `guard_closed_cash_shift` diperluas untuk kolom laporan; telemetri daftar putih bertambah `close_cash_shift_v3`; replay idempotency mengembalikan `idempotent_replay=true` lewat `jsonb_set` **tanpa mengubah respons tersimpan**.
- **Perbaikan pra-Fase B — angka kas dihitung sekali:** `close_cash_shift_v3` tidak lagi menjalankan SELECT agregat sendiri. Urutan sekarang: izin → idempotency → kunci shift (`FOR UPDATE`) → tentukan tujuan PIN → **bangun `v_report` lewat `private_build_shift_close_report`** → validasi alasan selisih memakai `cash_difference` dari `v_report` → konsumsi bukti PIN → satu UPDATE. Seluruh kolom snapshot (`cash_sales`, `non_cash_sales`, `voided_cash_total`, `prior_shift_void_cash`, `cash_in_total`, `cash_out_total`, `transaction_count`, `expected_cash`, `cash_difference`) diambil dari `v_report->'cash'`, dan respons RPC juga. Snapshot dan `close_report` karena itu mustahil berbeda; bukti **B8b** membandingkan setiap kolom. Bukti PIN tetap tidak terpakai bila validasi gagal; bukti **B8c** memastikan `consumed_at` tetap `NULL` setelah penolakan `23514` lalu terpakai tepat sekali.

- **Penutupan 6 jalur lama:** wrapper 5-arg → `0A000`; `close_cash_shift_legacy_internal` tetap tanpa grant; `close_cash_shift_v2` → stub `0A000` (grant dipertahankan agar pesan jelas); UPDATE langsung `cash_shifts` → guard trigger + GUC `etoong.shift_close_rpc`; INSERT `status='closed'` → guard yang sama; `service_role`/`postgres` tetap kena trigger.
- **Audit INSERT/UPDATE langsung** (syarat PO 1): `phase3_multi_register.test.mjs:193` INSERT `status='open'` (aman); `phase2_shift_correction.test.mjs:200-205` UPDATE snapshot shift tertutup (uji guard, tetap `0A000`); `restore_rehearsal.mjs` INSERT generik `jsonb_populate_record` (kini di dalam `db.transaction` + `set_config('etoong.shift_close_rpc','on',TRUE)`); tidak ada skrip hosted yang menulis `cash_shifts` langsung.
- **T4 Flutter:** `shift_close_flow_sheet.dart` (4 langkah PIN → hitung uang → konfirmasi → pratinjau) dengan syarat PO 3: cetak dari **respons final** (`close_report` v3), bukan pratinjau; final ≠ pratinjau → pemberitahuan berisi kedua angka; `23514` alasan selisih wajib → kembali ke langkah hitung uang; `42501` PIN ditolak → kembali ke langkah PIN **tanpa menghapus** angka/alasan/catatan. `_CloseShiftSheet` lama (273 baris) dihapus. `_ShiftDetailSheet` mendapat blok "Laporan tutup kasir" + cetak ulang/PDF. Sheet memakai satu `SingleChildScrollView` supaya aman di viewport pendek + skala teks 2.0.
- **T5 gate:** `evaluateOpenShiftGate` (fungsi murni) + `OpenShiftGate` (overlay di `PosScreen`). **Peran tanpa `shift.open` (`warehouse`, `staff`) → `notApplicable`: POS tidak terkunci.** Peran yang bisa mengakses POS: owner, manager, cashier (`pos.sell`). Shift milik orang lain → `otherCashier`; "Tutup paksa" hanya untuk `shift.manage`.
- **T6 cetak:** `thermal_text_utils.dart` (helper bersama struk + laporan), `shift_close_report_printer.dart` (thermal 58/80 mm: laporan, barang/jasa terjual, blok koreksi), `shift_close_report_pdf_service.dart` (PDF A4 `build`/`export`/`exportItemsSold`).
- **Penyelarasan test & skrip:** 10 titik `closeShiftV2` → `closeShiftV3` (`phase2_cash_shift`, `phase2_financial_ledger`, `phase2_data_hardening`, `phase2_shift_correction`) dan 4 SQL langsung di `phase3_multi_register`. 5 panggilan skrip hosted diubah menjadi **uji bahwa v2 ditolak `0A000`** dan v3 memakai PIN lewat `set_my_pin`/`verify_my_pin` (`hosted_v2_register_test.mjs`, `hosted_phase3_enforce_test.mjs`); belum dijalankan di Fase A, lalu dijalankan di Fase B dan lulus 9/9 serta 21/21.
- **Gate lokal (angka pasti, dijalankan ulang penuh setelah perbaikan hitung-sekali):** `flutter analyze` **0 isu**; `flutter test` **533/533 lulus**; `npm --prefix supabase/tests run test:pglite` **275/275 lulus**; `build:fresh` **41 sumber / 35 tabel / 144 fungsi** PASS; `smoke:fresh` PASS; `tool/verify.sh` **exit 0** (analyze 0 isu, redaction guard OK, 533 test lulus); `git diff --check` exit 0. Semua gate dijalankan berurutan, bukan paralel.
- **Keterbatasan:** PGlite memakai shim `extensions.crypt(text,text) → $1` sehingga bcrypt tidak benar-benar diuji, dan hanya satu koneksi sehingga konkurensi nyata (dua penutupan paralel, dua pemakaian bukti PIN) hanya dapat dibuktikan di hosted. Status: `implemented` + `verified locally` — bukan `device tested`, `UAT passed`, atau `production ready`.
- **Temuan di luar lingkup:** `must_change` belum menggerbang router; bukti PIN belum diwajibkan di `void_transaction`; karyawan lama belum dimigrasi; `reset_user_pin` masih memakai `attendance.manage`; item Perangkat belum ada; `docs/SESSION_MEMORY.md` belum diperbarui; rehearsal restore backup belum dijalankan; build aplikasi baru belum dirilis; hapus pengeluaran masih DELETE langsung dari klien.
- **Temuan baru (butir 4, tidak dikerjakan):** pengecekan kode menunjukkan `create_transaction_with_items_v2` → `resolve_active_shift_v2` **sudah** mengunci baris shift (`FOR UPDATE OF cs`) saat memeriksa `status='open'`, dan `create_transaction_with_items_internal` mengulang `FOR UPDATE OF cs` sebelum `INSERT INTO transactions`. Jadi dugaan "transaksi masuk ke shift yang sudah ditutup tanpa tercatat di snapshot" **tidak terbukti** pada jalur v2 (baik sejak v2 maupun sekarang). Sisa risiko yang dicatat: `resolve_active_shift` legacy 1-arg hanya `STABLE` tanpa kunci (tetapi pemakainya `create_transaction_with_items` legacy kini stub `0A000`); trigger `enforce_phase3_transaction_context` memeriksa `status='open'` tanpa mengunci baris sehingga pengaman terakhir bergantung pada kunci di RPC (jalur tulis langsung `transactions` sudah ditutup grant/RLS). Pembuktian isolasi antar koneksi nyata hanya bisa di hosted karena PGlite satu koneksi.

**Hasil Fase B (17 November 2026) — Deployed ke Etoong Dev.** PO memberi tiga approval tertulis sekaligus ("approve Fase B PK-02", "approve push", "approve smoke tulis").

- **Gate 0 lokal ulang:** SHA-256 migration `80ecf555…44bc9` cocok; 26 migration; `flutter analyze` 0 isu; `flutter test` 533/533; `test:pglite` 275/275; `build:fresh` 41 sumber/35 tabel/144 fungsi; `smoke:fresh` PASS; `tool/verify.sh` exit 0.
- **Gate 1 read-only hosted:** history 25 terapan + 1 pending, 35 tabel, row count baseline cocok, 139 fungsi publik, `close_report` belum ada, trigger guard RPC belum ada. Ditemukan 1 shift `open` lama `2c969903-…` (bukan fixture) yang **tidak ditutup** dalam paket ini.
- **Gate 2 backup:** `D:\Etoong-db-backups\20261116_151208_pra_PK02`, 232 berkas, 35 tabel, validasi 0 masalah, checksum 0 salah/0 hilang, `catalog/relacl_before.csv` 756 baris.
- **Gate 3 dry-run:** tepat satu migration `20261117000000_phase2_13_shift_close_report.sql`, `seeds: []`, `roles: []`.
- **Push:** `Applying migration 20261117000000_phase2_13_shift_close_report.sql...`, `upToDate:false`, tanpa error. Verifikasi pasca-push: history **26/26** tanpa mismatch, kolom `close_report`/`close_report_version` ada dan 2 baris lama tetap NULL, 5 fungsi baru ada, v2 + wrapper 5-arg memuat `0A000`, `trg_guard_shift_close_rpc` terpasang, ACL fungsi sesuai, ACL tabel 756 vs 756 (identik), TTL 10 menit/60 detik sesuai, row count 35 tabel identik baseline.
- **Smoke tulis hosted baru** `supabase/tests/hosted_pk02_shift_close_test.mjs` (1083 baris, SHA-256 `eb8e2358…1da6`): **18/18 lulus** pada tiga run, termasuk PIN salah tanpa bukti, tanpa bukti/tujuan salah `42501`, alasan selisih hilang `23514` dengan bukti tetap hidup, snapshot = `close_report.cash` (10 pasangan kolom), cetak ulang `deepEqual` + koreksi pasca-tutup terpisah, replay idempoten + payload beda `23505`, dua tutup paralel 1 sukses/1 gagal, dua pemakai bukti paralel 1 sukses/1 gagal, tutup paksa manajer + penolakan kasir `42501`, stub `0A000` + UPDATE langsung ditolak, TTL 599s/599s/59s, dan penjualan bersamaan tutup (penjualan menang, `tx=1 cash_sales=40000`). Interlock `APPROVE_SMOKE_TULIS=1` terbukti menolak dengan exit 2.
- **Regresi hosted:** `hosted_phase45_attendance_test.mjs` **29/29**, `hosted_phase3_enforce_test.mjs` **9/9**, `hosted_v2_register_test.mjs` **21/21**, `hosted_pk06a_concurrency_test.mjs` **8/9** (satu gagal murni skew jam server +1–2 detik pada assertion `amr`, bukan regresi PK-02).
- **Sisa fixture:** cleanup menghapus seluruh baris non-finansial; `user_pins` dan `pin_proofs` kembali 0; shift open tetap 1 (bukan fixture). Residu 5 store/organisasi + 8 profile + 35 entri ledger ditahan trigger ledger append-only dan dilaporkan persis di `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md` bagian 17.2.
- **Status:** `implemented` + `verified locally` + hosted smoke. **Bukan** `device tested`, `UAT passed`, atau `production ready`; build aplikasi baru belum dirilis (klien lama menerima `0A000` "Upgrade aplikasi diperlukan").

---

### PK-04: penegakan role (R1)

**Tujuan:** setiap hak di matriks Blueprint 3.4 ditegakkan di server dan UI. **Menutup:** `S-06`, `S-07`, `S-08`, `S-09`, `S-14`, `P-15`, `P-22`. **Bergantung pada:** PK-03. **Dipecah** menjadi dua sub-paket.

**PK-04a (database + kompatibilitas Flutter minimum)**
- [x] **PK-04a.T1** Test merah per baris matriks yang berubah (yang tidak berhak ditolak server).
- [x] **PK-04a.T2** Izin baru `expenses.record` (Pemilik, Manajer, Kasir) dan `expenses.manage` (Pemilik, Manajer). `record_expense_v1` memakai `expenses.record`; hapus pengeluaran dan kelola kategori pengeluaran memakai `expenses.manage`. `WITH CHECK created_by = auth.uid()`. Menutup `S-06`.
- [x] **PK-04a.T3** Jadikan izin mati nyata di server: `pos.discount`, `products.price.edit` (Gudang mengisi harga awal saat membuat produk; mengubah harga produk yang ada butuh izin ini, dijaga trigger), `store.tax`, `attendance.report`. Menutup `S-07`.
- [x] **PK-04a.T4** `staff.manage` masuk seed Manajer dengan batas di server: Manajer ditolak bila target atau role baru adalah Manajer atau Pemilik (`D-08`). Reset PIN Manajer hanya oleh Pemilik.
- [x] **PK-04a.T5** Register: mutasi memakai `store.settings`, melihat memakai `shift.manage` (bukan cek role `owner`). Menutup `S-09`.
- [x] **PK-04a.T6** Audit: harga produk, pengaturan toko dan pajak, supplier, operasi karyawan, pengeluaran, aksi organisasi dan cabang (`S-14`, `S-08`, `D-09`).
- [x] **PK-04a.T7** Perbarui matriks Blueprint 3.4, seed, `lib/config/permissions.dart`, dan test sehingga empat tempat selaras.
- [x] **PK-04a.T8** Void transaksi memakai `void_transaction_v2` dengan bukti PIN sekali pakai. Transaksi divalidasi sebelum bukti dikonsumsi; kontrak lama menjadi stub `0A000`.
- [x] **PK-04a.T9** Flutter minimum memakai empat RPC baru, meminta PIN saat void, dan memetakan error `42501`, `0A000`, `P0002`, serta `23514`. Gate rute dan drawer tetap PK-04b.

**Status 17 November 2026:** Fase A dan Fase B selesai. Migration ke-27 sudah
diterapkan ke `Etoong Dev`; postflight dan smoke hosted lulus. Build aplikasi
baru belum dirilis.

**PK-04b (Flutter)**
- [x] **PK-04b.T1** Gate rute dan menu sesuai Blueprint 3.4 dan Lampiran B (rute yang saat ini tanpa guard: `/pos`, `/cart`, `/products*`, `/all-transactions`, `/rekap-kas*`, `/stock-opname*`, `/branches`, `/reports`, `/settings*`).
- [x] **PK-04b.T2** Drawer dan rail tablet konsisten (`P-15`): Opname, Kelola Akses/Karyawan, Riwayat Transaksi, Keluar Akun, cabang aktif.
- [x] **PK-04b.T3** Ganti cabang untuk pengguna multi-cabang yang tidak `canManage` (`P-22`).
- [x] **PK-04b.T4** Sembunyikan tombol (mis. Batalkan) untuk yang tidak berhak. Test layout dan test gate per peran.
- [ ] **PK-04.T-end** Dokumen, gate, paket review `db push`. (Milik PK-04a/server; PK-04b hanya Flutter dan tidak menjalankan `db push`.)

**Status 17 November 2026:** PK-04b Fase A selesai diimplementasikan dan
terverifikasi lokal, termasuk tindak lanjut review fresh-context (3 major + 5
minor): `flutter analyze` 0 isu, `flutter test` 846/846, test khusus PK-04b
357/357 pada 25 berkas, PGlite tetap 358/358, `build:fresh` dan `smoke:fresh`
PASS, serta `flutter build apk --debug` exit 0. Tidak ada migration atau
perubahan server. Keterbatasan: belum ada uji perangkat, JWT/RLS hosted nyata,
atau UAT per peran.

**Di luar lingkup:** layar Karyawan baru, karyawan tanpa email (PK-06b).

---

### PK-06b: karyawan tanpa email

**Tujuan:** Pemilik (dan Manajer dalam batasnya) menambah karyawan tanpa email; satu layar Karyawan menggantikan Kelola Akses dan Kelola Karyawan. **Menutup:** `P-05`, `P-06`, `S-05`, `S-13`, `D-05`. **Bergantung pada:** PK-06a, PK-04, PK-06s lulus. **Dipecah** menjadi tiga sub-paket.

**Syarat GO dari PK-06s:** `handle_new_user` mengenali akun internal dan tidak membuat placeholder; PIN awal ditetapkan Pemilik atau Manajer yang memiliki sesi, bukan operasi `enroll`.

**PK-06b-1 (server)**
- [x] **T1** Edge Function tambah karyawan: pemanggil Pemilik atau Manajer (Manajer hanya target Kasir, Gudang, Staf); `auth.admin.createUser` dengan email sintetis, `email_confirm: true`, sandi acak dibuang, penanda di metadata. Membuat profil, keanggotaan toko, baris karyawan (`employees.user_id`), hash PIN awal. (`supabase/functions/create-employee`; deactivate/activate/migrate juga ada.)
- [x] **T2** `handle_new_user` mengenali akun internal (tidak membuat toko, organisasi, register, atau kategori placeholder).
- [x] **T3** Edge Function nonaktifkan karyawan. Cabut `UPDATE (email)` pada `profiles` (`S-05`); samakan pesan kegagalan pencarian `upsert_store_member` (`S-13`).
- [x] **T4** Cakupan test server dan Edge Function lokal selesai: `npm run test:pglite` 416/416 lulus (termasuk `phase2_15_employee_accounts.test.mjs`), `npm run test:functions` 32/32 lulus (handler create/deactivate/activate/migrate). Deploy bukan bagian Fase A.

**PK-06b-2 (Flutter)**
- [x] **T5** Layar Pengaturan, Karyawan: daftar dengan status (Aktif, Nonaktif, Belum ganti PIN, Terkunci); tambah, ubah role dan cabang, reset PIN, nonaktifkan. Email sintetis tidak pernah tampil. (`lib/features/employees`, rute `/settings/karyawan`.)
- [x] **T6** Pertahankan `/access` sebagai **Akun Email** dan `/absensi/karyawan` sampai PK-06c. Tambahkan **Keluar** pada `/access-error` (`P-06`) dan tampilkan nama anggota lewat daftar baru (`P-05`).

**PK-06b-3 (data dan absensi)**
- [x] **T7** (sebagian) Migrasi karyawan lama di `employees`: beri akun internal; wajib membuat PIN 6 digit baru saat pertama masuk. Akun email yang ada tetap bisa masuk dan wajib membuat PIN.

  Sudah: `migrate-employee` menautkan karyawan `user_id IS NULL` ke akun internal baru, mengosongkan `pin_hash` lama, dan menyalakan `must_change`; akun email lama tidak diubah dan tetap `must_change` lewat `user_pins`. Belum: bukti hosted untuk jalur "akun email lama masuk lalu wajib buat PIN" (menunggu Fase B).
- [x] **T8** Absensi memakai daftar RPC; akun tertaut memakai PIN akun dan karyawan lama tetap memakai PIN legacy (`D-05`).
- [x] **T9** Dokumen, gate, paket review `db push` selesai: [PK06B_DESIGN.md](PK06B_DESIGN.md) dan [review db push](PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md).

---

### PK-06c: perangkat terdaftar, nama + PIN, kunci otomatis

**Tujuan:** pengalaman perangkat bersama: masuk lewat nama + PIN, ganti pengguna, kunci otomatis. **Bergantung pada:** PK-06b; review keamanan. **Dipecah** menjadi sub-paket.

**Status Fase A+B:** sesi diikat di server; pencabutan perangkat tetap tersimpan bila penghapusan sesi Auth gagal. Migration `20261120000000` sudah **di-push** ke `Etoong Dev` (29/29), `device-login` dan `device-employees` **ACTIVE**, smoke tulis hosted **9/9 lulus**. Lihat [desain](PK06C_DESIGN.md) dan [review + bukti Fase B](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md). Checklist rollout tetap terbuka (device tested, UAT, `OPS-ROLLOUT.T1`).

**Syarat GO dari PK-06s:** tabel perangkat Postgres berindeks dan revoke atomik; status aktif dan membership diperiksa server pada setiap RPC sensitif; fungsi publik punya batas laju sendiri. App metadata dan `listUsers` dilarang untuk menyimpan atau mencari state keamanan.

**PK-06c-1 (server dan perangkat)**
- [x] **T1** Tabel dan pendaftaran perangkat (token acak, hanya hash disimpan, terikat satu toko, bernama, "terakhir dipakai", dapat dicabut). Jumlah tidak dibatasi; token berlaku sampai dicabut. Daftar dan cabut hanya Pemilik, dengan kata sandi akun.
- [x] **T2** Edge Function masuk: terima token perangkat + id karyawan + PIN; periksa token, karyawan aktif, kunci percobaan, PIN; buka sesi atas nama karyawan. Pemilik juga masuk lewat jalur ini.
- [x] **T3** Satu sesi aktif per perangkat; ganti pengguna mengakhiri sesi sebelumnya; keluar kembali ke daftar nama.

**PK-06c-2 (Flutter)**
- [x] **T4** Layar daftar nama + PIN pad; layar paksa ganti PIN awal; Pengaturan, Perangkat (daftar dan cabut, "terakhir dipakai").
- [x] **T5** Kunci otomatis: default 5 menit, pilihan 1, 2, 5, 10, 15 menit atau mati (Pemilik, memakai `store.settings`); layar kunci menampilkan nama dan PIN pad serta "Ganti pengguna"; isi keranjang tidak hilang; tombol gembok manual di POS.
- [x] **T6** Offline: hitung waktu diam berhenti saat offline sehingga tidak terkunci; gembok manual dinonaktifkan saat offline [usul]; ganti pengguna butuh online.
- [x] **T7** Dokumen, gate, uji identitas (kunci percobaan, pencabutan perangkat dan karyawan, batas laju Auth), paket review `db push`.

---

### PK-05: onboarding dan jenis usaha (O1)

**Tujuan:** Atur Toko lengkap dan template per jenis usaha. **Menutup:** `P-01`, `P-02`, `P-03`, `P-07`. **Bergantung pada:** PK-04, PK-06c. **Dipecah** menjadi sub-paket.

**Status:** revisi Fase A diterima PO. **Fase B selesai** 20 November 2026: migration `20261122000000_phase2_18_business_types.sql` di-push ke `Etoong Dev` (history 31/31, 42 tabel, 193 fungsi), smoke tulis 18/18, cleanup penuh. Lihat [desain dan hasil Fase A](PK05_DESIGN.md) serta [bukti Fase B](PK05_ONBOARDING_DB_PUSH_REVIEW.md). Bukan device tested, UAT passed, atau production ready.

- [x] **PK-05a.T1** Tabel `business_types` dan RPC daftar dengan 21 kode, label, kelompok, dan urutan sesuai Lampiran D (uji T01 dan T15); FK `stores_business_type_fkey` menggantikan CHECK lama. Uji T10–T14, T37, dan T49 mencakup kompatibilitas dan migrasi 5 kode lama.
- [x] **PK-05a.T2** Template: kategori produk dan kategori pengeluaran awal per kelompok; dibuat sekali; tidak menimpa; hentikan trigger yang mengisi tiga kategori produk untuk organisasi baru (organisasi lama tidak diubah). Bukti: `apply_business_template`, `DROP TRIGGER trg_seed_product_categories`, 7 kategori produk dan 20 kategori pengeluaran, idempoten (uji T29-T37).
- [x] **PK-05a.T3** Kandidat akun tak terverifikasi: default 7 hari, minimum 1 hari, tanpa data bisnis termasuk transaksi/shift di toko miliknya. Uji T42–T48 dan T50 mencakup mode kering, pengecualian, dan DELETE lokal tanpa mengubah FK. Fase B hanya mode kering.
- [x] **PK-05a.T4** `organizations.name` ikut nama usaha (`P-03`) sebelum `ready`. Setelah `ready`, `save_business_info` menolak `23514` tanpa efek samping (uji T17 dan T19).
- [x] **PK-05b.T5** Flutter: wizard Atur Toko 1/2 (nama pemilik usaha, nama usaha, jenis usaha lewat modal berpencarian, lokasi usaha provinsi + kota), 2/2 sesuai keputusan, persiapan sistem berprogres dan otomatis menuju Dashboard. Bukti: `BusinessInfoScreen`, `InitialSetupScreen`, `SystemPreparationScreen`, `SetupCompleteScreen`, `/setup-progress`, aset wilayah 38 provinsi dan 514 kabupaten/kota.
- [x] **PK-05b.T6** Langkah buat PIN Pemilik dan daftarkan perangkat (boleh ditunda ke Pengaturan). Bukti: layar sukses menawarkan "Daftarkan perangkat ini" (izin `store.settings`, hanya bila belum ada perangkat) dan "Lewati"; langkah PIN tetap `/set-pin` yang sudah ada.
- [x] **PK-05.T-end** Dokumen, gate lokal, dan bukti Fase B dicatat di `PK05_DESIGN.md` §13 dan `PK05_ONBOARDING_DB_PUSH_REVIEW.md` §4–12. Fase B selesai: history 31/31, smoke tulis 18/18, backup `20261120_205702_pra_pk05`, fixture 0.

---

### PK-07: perbaikan UX dan bug

**Tujuan:** menutup bug UX yang diketahui sebelum UAT. **Menutup:** `P-10`, `P-11`, `P-12`, `P-13`, `P-14`, `P-17`, `P-19`, `P-20`. Bisa dikerjakan kapan saja; tidak ada migration.

- [x] **PK-07.T1** `P-10`: hapus "Ingat Saya" dan tombol biometrik yang tidak berfungsi. Bukti: `test/layout/auth_forms_test.dart`.
- [x] **PK-07.T2** `P-11` dan `D-10`: sembunyikan pengaturan dekoratif (pajak inklusif, biaya layanan, biaya kemasan, biaya custom, Dine In/Take Away/Delivery, QRIS/Transfer, pengiriman, jam buka). Tetap tampil yang dipakai: nama bank dan rekening di struk, printer, lebar kertas, tarif pajak eksklusif. Perbaiki snackbar sukses yang muncul sebelum simpan selesai dan teks audit pajak yang ditulis "- Pemilik" untuk semua peran. Bukti: `test/providers/settings_state_test.dart`, `test/screens/settings/bank_account_sheet_test.dart`, `test/screens/settings/tax_audit_test.dart`.
- [x] **PK-07.T3** `P-12`: filter Stok Opname memakai status server (`counting`, `review`, `awaiting_approval`, `posted`). Bukti: `test/features/stock_opname/stock_opname_filter_test.dart`.
- [x] **PK-07.T4** `P-13`: tile "Presensi Karyawan" tidak terkunci permanen. Bukti: `test/layout/phase3_responsive_test.dart`.
- [x] **PK-07.T5** `P-14`: tombol menu atau kembali di lima layar ponsel (Pembelian, Opname, Mutasi, Shift, Kelola Akses). Bukti: `test/layout/pk07_layout_test.dart`.
- [x] **PK-07.T6** `P-17`: transaksi void tetap terlihat dengan penanda visual. Bukti: `test/screens/transaction_tile_void_test.dart`, `test/services/transaction_service_filter_test.dart`, `test/screens/transaction_detail_permission_test.dart`.
- [x] **PK-07.T7** `P-19`: nama pesanan default di struk tidak "Dine In" bila Dine In dimatikan (atau hilang bersama pengaturan dekoratif). Bukti: `test/services/receipt_order_name_test.dart`.
- [x] **PK-07.T8** `P-20`: util pemetaan pesan error terpusat; ganti `'Gagal ...: $e'` di Rekap Kas, void, laporan. Bukti: `test/utils/app_error_message_test.dart`, `test/architecture/no_raw_error_text_test.dart`.
- [x] **PK-07.T9** Test layout dan gate lokal. Bukti: `test/layout/pk07_layout_test.dart`; gate di `PK07_DESIGN.md` §9.

**Hasil terverifikasi PK-07 (lokal, 21 November 2026):** `flutter analyze` 0 isu; `flutter test` **1.132 lulus, 0 gagal** (baseline sebelum PK-07: 1.024); `bash tool/verify.sh` lulus (analyze, redaction guard, test); `npm --prefix supabase/tests test` **504 lulus, 0 gagal**; `npm run test:functions` **56 lulus, 0 gagal**; `build:fresh` 46 sumber, 42 tabel, 193 fungsi; `git diff --check` exit 0; `graphify update .` sukses (7.337 node, 11.733 edge). Tidak ada migration, tidak ada Fase B, tidak ada perintah ke `Etoong Dev`. Bukan device tested, UAT passed, atau production ready. Rincian di `PK07_DESIGN.md` bagian 9.

---

### PK-08: layar kategori produk dan soft delete

**Tujuan:** kelola kategori produk dan hapus produk dengan aman. **Menutup:** `P-16`, `P-23`. **Bergantung pada:** PK-04.

- [x] **PK-08.T1** Buat, ubah nama, nonaktifkan dan aktifkan kembali kategori (matriks baris 22).
- [x] **PK-08.T2** Penonaktifan sebagai pilihan utama; hapus permanen hanya tanpa rujukan transaksi, mutasi stok, pembelian, penerimaan, opname, atau pesanan tersimpan aktif (`D-12`).
- [x] **PK-08.T3** Test lokal, bukti dan paket review `db push`. Fase A berhenti di sini.
- [x] **PK-08.T4** Fase B 21 November 2026 setelah `approve Fase B PK-08`: Gate 0-3, backup `20261121_133811_pra_pk08`, push tepat satu migration, verifikasi read-only pasca-push, smoke tulis Lapis 2 dengan fixture dibersihkan ke 0. Lapis 3 tidak dijalankan karena persetujuan tambahan tidak diberikan. Detail di [PK08_DB_PUSH_REVIEW.md](PK08_DB_PUSH_REVIEW.md#hasil-fase-b-21-november-2026).

---

### UAT: real-device smoke dan UAT per role

**Tujuan:** mencapai status `device tested` dan `UAT passed`. **Bergantung pada:** PK-01 sampai PK-08. Dikerjakan manual oleh PO dengan perangkat nyata.

- [ ] **UAT.T1** Tetapkan daftar HP dan tablet acuan serta printer thermal 58 mm dan 80 mm.
- [ ] **UAT.T2** Smoke per perangkat: pasang, masuk, jual, cetak struk, buka dan tutup kasir, cetak laporan tutup.
- [ ] **UAT.T3** Skenario per role (Pemilik, Manajer, Kasir, Gudang) menjalankan alur Blueprint A-01 sampai A-07 dan baris matriks 3.4.
- [ ] **UAT.T4** Ukur kinerja (target di bawah 100 ms untuk pencarian produk dan hitung keranjang; struk mulai terkirim dalam 2 detik) dan metrik PRD 3.2 yang menunggu persetujuan.
- [ ] **UAT.T5** Uji identitas di perangkat nyata (kunci percobaan, pencabutan, kunci otomatis).
- [ ] **UAT.T6** Catat semua temuan; perbaiki yang kritis; laporkan status akhir jujur.

---

### PK-09: offline cash POS (M4)

**Tujuan:** penjualan tunai dan finalisasi shift saat offline, dengan sinkronisasi ulang. **Bergantung pada:** UAT lulus. Tidak dikerjakan sebelum itu. Rencana rinci disusun setelah UAT; di dalamnya termasuk verifikasi PIN lokal untuk ganti pengguna dan buka kunci saat offline (Blueprint A-03 butir 11).

---

## 7. Setelah UAT (kelas 2 dan seterusnya)

Tidak dikerjakan sebelum UAT lulus. Urutan ditentukan PO setelah UAT. Daftar lengkap dan kelasnya: Blueprint bagian 7. Contoh kelas 2: pelanggan sederhana, diskon persen dan per item, pajak inklusif dan mode pajak, jenis order, struk digital, refund, laporan laba rugi dan laporan Void/Kasir/Produk Terjual, QRIS, stok terbuang terstruktur, mutasi antar cabang, ubah profil dan sandi, scan barcode lewat kamera, foto dan import produk, undangan email, `S-10`, `S-12`, `P-18`, `P-24`, `P-25`.

---

## 8. Format laporan pengerjaan (kirim ke penyusun)

Satu laporan per paket (atau per sub-paket). Singkat dan polos.

1. **Paket dan task** yang dikerjakan (pakai ID `PK-xx.Tn`).
2. **Apa yang diubah:** daftar file kunci per task.
3. **Gate lokal** dengan angka nyata: `flutter analyze` (jumlah isu), `flutter test` (lulus/gagal/total), `test:pglite` (lulus/gagal/total), `build:fresh`, `smoke:fresh`. Sertakan angka baseline sebelum mulai.
4. **Bukti test merah lalu hijau** untuk setiap bug atau celah yang ditutup.
5. **Status jujur:** `implemented` dan `verified locally` saja, kecuali PO sudah memberi bukti lain.
6. **Belum diverifikasi:** hosted, perangkat nyata, UAT, printer, konkurensi.
7. **Keputusan teknis** yang diambil dan perubahan terhadap rancangan beserta alasannya.
8. **Temuan di luar lingkup** (dicatat, tidak dikerjakan).
9. **Paket review `db push`** bila ada migration: nama file, hash, dampak, risiko. Tidak dijalankan.
10. **Pertanyaan untuk PO** bila ada.

**Yang akan dicek penyusun saat review:** kepatuhan pada aturan paket, kesesuaian dengan Blueprint, test benar-benar membuktikan klaim (bukan sekadar hijau), tidak ada pekerjaan di luar lingkup, matriks izin selaras di empat tempat, dan klaim status tidak berlebihan.

---

## 9. Keputusan yang masih terbuka

| # | Keputusan | Dibutuhkan sebelum |
|---|---|---|
| 1 | Isi Atur Toko langkah 2/2 dan apakah "Lama Beroperasi" dipakai (Blueprint bagian 11 butir 3) | PK-05 |
| 2 | Hak Akses per role dan layar input modal awal belum punya gambar acuan (butir 10) | PK-02 (layar modal awal) dan PK-04 (opsional) |
| 3 | Daftar final jenis usaha (Lampiran D) dan sumber data provinsi dan kota | PK-05 |
| 4 | Rencana rollout per client (migration, Edge Function, pengaturan Auth) `OPS-ROLLOUT.T1` | client pertama |
| 5 | Persetujuan paket review `db push` PK-01 (dan paket-paket berikutnya) | setiap push ke hosted |
| 6 | Daftar HP, tablet, dan printer acuan; perangkat acuan untuk ukur kinerja | UAT |
| 7 | Persetujuan metrik keberhasilan PRD 3.2 (M1 sampai M7, berlabel [usul]) | UAT |

---

## 10. Pelacakan

Perbarui tabel ini setiap kali laporan lulus review. Isi kolom hanya dengan bukti.

| Paket | Status | Gate terakhir (lulus/total) | `db push` hosted | Tanggal | Catatan |
|---|---|---|---|---|---|
| Fase 0 | Selesai | — | — | 13 Nov 2026 | |
| PK-01 | Deployed ke Etoong Dev (T1-T10) | Lokal: analyze 0 isu, Flutter 484/484, PGlite 203/203, fresh/smoke/verify lulus. Hosted: Gate 0-3, objek, trigger, RLS/grant, history 23/23, row count 33/33 lulus | Sudah, `20261114000000` | 15 Nov 2026 | Backup `20261114_002908_pra_M2D`; smoke tulis dilewati; bukan device tested/UAT/production ready |
| PK-06s | Selesai (S1-S4) | Lokal 3/3 dan gate tetap; hosted 1 L, 2 G, 3 L, 4 G, 5 S, 6 L, 7 S, 8 L, 9 L | n/a, hanya Edge Function; sudah dihapus, `functions list` kosong | 15 Nov 2026 | GO bersyarat PK-06b/c; data fixture berledger dipertahankan; `OPS-ROLLOUT.T1` belum |
| PK-06a | Deployed ke Etoong Dev (Fase A+B) | Lokal: analyze 0 isu, Flutter 511/511, PGlite 233/233, fresh 40 sumber/35 tabel/139 fungsi, smoke lulus, `tool/verify.sh` lulus, `git diff --check` lulus. Hosted: Gate 0–3, history 25/25 tanpa mismatch, verifikasi pasca-push read-only lulus, smoke tulis Phase 4/5 29/29 dan konkurensi 9/9 | Sudah, `20261116000000` | 16 Nov 2026 | Backup `20261115_221352`; 23 test PIN merah 0/23 lalu hijau 23/23; fixture dibersihkan ke baseline; build aplikasi baru belum dirilis; `must_change` belum menggerbang router; urutan wajib DB dulu baru build aplikasi; replay menandai `pin_must_change`; bukan device tested/UAT/production ready |
| PK-02 | **Deployed ke Etoong Dev** (Fase A+B) | Lokal: analyze 0 isu, Flutter 533/533, PGlite 275/275, fresh 41 sumber/35 tabel/144 fungsi, smoke lulus, `tool/verify.sh` lulus, `git diff --check` lulus. Hosted: Gate 0–3, backup `20261116_151208_pra_PK02`, dry-run satu migration, history 26/26 tanpa mismatch, verifikasi pasca-push read-only lulus, smoke tulis PK-02 18/18, regresi Phase 4/5 29/29, enforce 9/9, v2 register 21/21, PK-06a 8/9 | Sudah, `20261117000000` | 17 Nov 2026 | Migration 906 baris SHA-256 `80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9`; T2 merah 37 gagal/2 lulus lalu 40/40 hijau, kini 42/42; angka kas dihitung sekali; smoke 18/18 tiga run dengan PIN runtime; residu 5 store/8 profile/35 entri ledger ditahan ledger append-only dan dilaporkan persis; kegagalan `amr` PK-06a murni skew jam; build aplikasi baru belum dirilis; bukan device tested/UAT/production ready |
| PK-04 | Belum | | Belum | | |
| PK-06b | **Deployed ke Etoong Dev** (Fase A+B) | Lokal: `phase2_15_employee_accounts.test.mjs` hijau, Edge 32/32. Hosted: `20261119000000` tercatat 28/28 lalu 29/29, `device-employees` ACTIVE ([review](PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md)); regresi hosted pk06b 14/14 pada run PK-06c | Sudah, `20261119000000` | 20 Nov 2026 | T7 selesai sebagian: jalur "akun email lama masuk lalu wajib buat PIN" belum punya bukti hosted tersendiri; device tested/UAT/`OPS-ROLLOUT.T1` belum |
| PK-06c | **Deployed ke Etoong Dev** (Fase A+B) | Lokal: analyze 0 isu, Flutter 892/892, PGlite 452/452 (suite perangkat 36/36), Edge 56/56, fresh 44 sumber/38 tabel/183 fungsi, `tool/verify.sh` lulus, `deno check` 6 entrypoint lulus. Hosted: backup `20261120_135011`, push satu migration, history 29/29, `device-login` + `device-employees` ACTIVE, smoke tulis PK-06c **9/9** | Sudah, `20261120000000` | 20 Nov 2026 | SHA-256 `b06be09345770bed8e8ac4c291b8a092bd137fb1a80fb0425b110539b7ee6c11`; batas aplikasi 429 pada login ke-26 (bucket 26) dan ambang GoTrue 429 pada verifikasi ke-31 dibedakan; regresi hosted v2 21/21, phase45 29/29, enforce 9/9, pk04a 10/10, pk06a 9/9, pk02 18/18, pk06b 14/14 (run pertama 13/14 karena GoTrue sementara menolak domain `@etoong.test` di `/auth/v1/signup`; run ulang tanpa perubahan kode lulus penuh); jalur `sessions_deleted:false` hanya terbukti di PGlite karena `postgres` punya DELETE di hosted; device tested/UAT/`OPS-ROLLOUT.T1` belum |
| PK-05 | Deployed ke Etoong Dev (Fase A+B) | Lokal: analyze 0 isu, Flutter 1.024/1.024, PGlite 504/504, Edge 56/56, fresh 46 sumber/42 tabel/193 fungsi. Hosted: Gate 0–3, backup `20261120_205702_pra_pk05`, push satu migration, history 31/31, smoke tulis 18/18, row count lama kembali baseline, fixture 0 | Sudah, `20261122000000` | 20 Nov 2026 | SHA-256 `5367935d76241bc316a646cd323b772774d51c532d867f89c9a411462cc8cbb8`; percobaan smoke pertama 8/18 karena skrip mengirim array, bukan kode produksi; diperbaiki dan dijalankan ulang penuh; bukan device tested/UAT/production ready |
| PK-07 | Selesai (lokal) | Analyze 0 isu, Flutter 1.132/1.132, PGlite 504/504, Edge 56/56, fresh 46 sumber/42 tabel/193 fungsi, `tool/verify.sh` dan `git diff --check` lulus (bukti PK-07) | n/a | 21 Nov 2026 | `e5438b9`; tanpa migration |
| PK-08 | `hosted smoke` (Fase A + B) | Fase A: analyze 0 isu, Flutter 1.169/1.169, PGlite 513/513, Edge 56/56, fresh 47/42/202, `tool/verify.sh` lulus. Fase B: Gate 0-3 lulus, history hosted 32/32, 202 fungsi, seed 78, 41 dari 42 tabel identik baseline, smoke Lapis 2 lima PASS dan fixture 0 | Sudah, `20261123000000` | 21 Nov 2026 | SHA-256 `5dcef2f777ff1a99e4a497909225897fd4243f9751cbf90c8b403d1bf6ac0fdd`; backup `20261121_133811_pra_pk08` (300 berkas, checksum cocok); Lapis 3 tidak dijalankan karena persetujuan tambahan tidak diberikan; uji dua sesi SQL terkontrol, device tested, UAT, dan production ready belum; [detail](PK08_DB_PUSH_REVIEW.md#hasil-fase-b-21-november-2026) |
| UAT | Belum | | n/a | | |
| PK-09 | Belum | | Belum | | |
