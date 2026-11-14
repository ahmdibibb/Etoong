# Memori Sesi Etoong

**Dibuat:** 11 November 2026  
**Diperbarui:** 12 November 2026 (M2C financial ledger + M3 laporan/Excel)  
**Tujuan:** handoff ke chat Codex baru  
**Workspace:** `D:\Etoong`

## Instruksi untuk chat baru

1. Baca file ini terlebih dahulu.
2. Baca `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`, dan `docs/ROADMAP.md` sebelum mengubah kode.
3. Gunakan Bahasa Indonesia dan gaya komunikasi langsung.
4. Periksa `git status` sebelum mengubah file. Jangan menimpa perubahan pengguna.
5. Jangan melakukan hosted Supabase mutation, mengaktifkan Phase 3 Enforce, commit, push, atau merge tanpa permintaan atau approval eksplisit.
6. Jalankan verifikasi baru sebelum mengklaim test lulus. Angka historis di bawah bukan pengganti fresh run.

## Gambaran produk

Etoong adalah ekosistem POS dan manajemen operasional UMKM. Sistem menghubungkan transaksi, produk, stok, purchasing, stock opname, karyawan, absensi, register, shift, kas, dashboard, dan laporan.

Tujuan produk:

- satu aktivitas dicatat sekali dan dipakai konsisten oleh modul lain;
- owner dapat mengelola satu atau banyak cabang;
- tenant dan cabang terisolasi;
- perubahan stok dan uang dapat ditelusuri;
- operasional inti tetap dapat berjalan saat koneksi terganggu;
- laporan tersedia per cabang dan gabungan usaha.

## Model domain yang sudah disepakati

- `organization` adalah tenant atau usaha.
- `store` adalah cabang fisik.
- `register` adalah titik kasir dalam cabang.
- `cash_shift` adalah sesi kasir pada register.
- `profiles.store_id` hanya penunjuk cabang aktif, bukan sumber otorisasi.
- RLS dan RPC server adalah batas keamanan utama.
- Harga, pajak, stok, permission, dan hasil finansial final ditentukan server.
- Stock ledger dan financial ledger harus append-only.
- Retry harus idempoten dan tidak boleh menghasilkan double posting.
- Offline-first diterapkan bertahap. Saved Order offline tidak berarti cash sale offline sudah tersedia.

## Stack dan struktur

- Flutter, Dart, Riverpod, dan GoRouter.
- Supabase Auth, PostgREST, PostgreSQL, RLS, dan RPC.
- Drift/SQLite untuk data lokal serta durable outbox.
- PGlite untuk pengujian database lokal.
- Source utama berada di `lib/`.
- Migration berada di `supabase/migrations/`.
- Phase 3 Enforce sudah aktif di `supabase/migrations/20261112000100_phase3_register_enforce.sql`; `deferred_migrations/` kosong.

## Kondisi implementasi

### Sudah tersedia

- Authentication dan onboarding usaha.
- Organization, multi-branch, membership, RBAC, dan branch switching.
- Produk, stock ledger, purchasing, goods receipt, dan stock opname online.
- POS online dengan pricing, tax, stock, dan checkout server-authoritative.
- Saved Order local-first dengan Drift, durable outbox, retry, conflict, dependency, dan tombstone.
- Register serta cash shift v2 pada client dan database.
- Register management UI untuk owner dengan tampilan read-only untuk manager.
- Karyawan dan absensi: assignment cabang, PIN, clock-in/out, rekap harian, dan permission `attendance.*`.
- Rekap Kas harian dengan kategori pengeluaran, pencatatan, ringkasan, dan riwayat.
- Financial ledger append-only M2C (`financial_ledger_entries`) dengan trigger atomik, immutability, RLS, backfill idempoten, dan rekonsiliasi shift.
- Laporan keuangan M3 server-authoritative (`get_financial_report`, `get_financial_day_summary`), filter organization/cabang/register/shift/metode bayar, DTO tunggal `FinancialReport`, PDF, dan ekspor Excel `.xlsx` 7 sheet.

### Belum lengkap

- Migration M2C (`20261113000000_phase2_08_financial_ledger.sql`) dan M3 (`20261113000100_phase2_09_financial_reports.sql`) sudah terverifikasi lokal, **sudah di-push** ke hosted `Etoong Dev`, dan smoke jalur tulis hosted sudah dijalankan pada 2026-11-12. Trigger void dan delete pengeluaran belum diuji; real-device smoke dan UAT belum.
- Phase 3 sudah melewati hosted write tests dan Enforce sudah aktif di hosted; real-device smoke dan Product Owner UAT belum.
- Kategori produk sudah universal per organization, tetapi layar pengelolaan kategori belum tersedia.
- Offline cash sale dan offline shift finalization belum tersedia.

## Status M2C dan M3

- M2C: `20261113000000_phase2_08_financial_ledger.sql` — `financial_ledger_entries` append-only, trigger immutability `0A000`, RLS SELECT + REVOKE DML, helper tulis atomik, trigger pada `transactions`/`daily_expenses`/`cash_shift_movements`/`cash_shifts`, backfill idempoten (dry-run default), `get_shift_ledger_reconciliation`.
- M3: `20261113000100_phase2_09_financial_reports.sql` — `get_financial_report` (7 parameter), `get_financial_day_summary`, `get_daily_summaries` diperbaiki ke penjualan bersih.
- DTO tunggal `lib/models/financial_report.dart` dipakai dashboard, laporan, PDF, Excel, dan Rekap Kas. Tidak ada agregasi angka uang di client.
- Definisi angka: `penjualan_bersih = subtotal − diskon`, `pajak = total_amount − penjualan_bersih`, `penerimaan_bruto = total_amount`, `hasil_operasional = penjualan_bersih − pengeluaran`.
- Keputusan D1/D2: penjualan tanpa pajak; pengeluaran tidak mengurangi kas laci (`cash_impact = 0`), selisih dijelaskan di laporan rekonsiliasi.
- Kedua migration sudah di-push ke hosted; history hosted 22 versi, latest `20261113000100`. Verifikasi pasca-push: ledger 4 baris dari 2 transaksi, seluruh selisih rekonsiliasi 0, RLS SELECT-only, 7 trigger ledger enabled, 32 tabel lain tidak berubah. Smoke tulis menambah 6 entri ledger (total 10) dan rekonsiliasi shift balanced. Isolasi tenant runtime terbukti. Detail di `docs/M2C_M3_DB_PUSH_REVIEW.md` bagian 9/9a.

## Status Phase 3

- Foundation aktif: `20261109000000_phase3_register_foundation.sql`.
- Expand aktif: `20261109000100_phase3_register_expand.sql`.
- Enforce aktif: `20261112000100_phase3_register_enforce.sql` dan sudah diterapkan ke hosted.
- Flutter checkout memakai `create_transaction_with_items_v2`.
- Saved Order checkout memakai `convert_held_order_to_sale_v2`.
- Cash shift repository memakai RPC v2.
- Legacy mutator sudah ditolak `0A000` di hosted; compatibility trigger dan fungsinya dihapus.
- Migration history hosted `Etoong Dev` 22/22 pada 2026-11-12, latest `20261113000100`.
- Gate Enforce asli (telemetry legacy nol) disesuaikan khusus `Etoong Dev` karena belum ada pengguna aktif; alasan dan batasannya di `docs/DATABASE.md`.

## Dokumentasi yang sudah dirapikan

Folder `docs` dikonsolidasikan menjadi file per topik:

- `README.md`
- `PRODUCT.md`
- `ARCHITECTURE.md`
- `ROADMAP.md`
- `DATABASE.md`
- `QUALITY.md`
- `HISTORY.md`
- `SESSION_MEMORY.md`

Dokumen lama per fase, proposal, prompt agen, audit, serta laporan Supabase berulang telah diringkas lalu dihapus. Detail lama masih dapat dipulihkan dari Git sebelum konsolidasi, termasuk baseline commit `22515eb`.

## Supabase cleanup yang sudah dilakukan

- `supabase/README.md` menjadi entry point database.
- Migration aktif tidak digabung karena nama dan urutannya bagian dari migration history.
- `complete_fresh_setup.sql` tetap menjadi satu entry point untuk database kosong.
- Dua SQL arsip yang tidak direferensikan telah dihapus.
- Script cleanup fixture satu kali dan dua test khususnya telah dihapus.
- `supabase/tests/node_modules` telah dihapus karena generated.

Pasang ulang dependency test bila diperlukan:

```powershell
npm --prefix supabase/tests install --ignore-scripts
```

## File log yang sudah dihapus

`flutter_01.log`, `flutter_02.log`, dan `flutter_03.log` sudah dihapus. Ketiganya adalah crash report lama, di-ignore Git, dan tidak direferensikan proyek.

## Bukti verifikasi terakhir

Verifikasi dari source terkini dilakukan pada 2026-11-12 (setelah M2C financial ledger dan M3 laporan/Excel):

- `flutter analyze` (termasuk `test/`): tidak ada issue.
- Flutter tests: 434/434 pass.
- `test/layout/report_screen_layout_test.dart`: 18/18 pass (5 viewport × text scale 1.0/1.5/2.0, data panjang, nominal ratusan juta, banner rekonsiliasi, empty state).
- `test/layout/phase3_responsive_test.dart`: 36/36 pass.
- `test/models/financial_report_test.dart`: 12/12; `test/services/report_excel_service_test.dart`: 11/11 (decode `.xlsx`); `test/screens/reports/report_dimension_filter_test.dart`: 5/5.
- Full PGlite/database tests: 180/180 pass, 0 fail.
- Fresh setup: 37 file sumber, 33 tabel, 124 fungsi, 52 RPC; snapshot memverifikasi Enforce aktif.
- Smoke test: register, shift, sale, Saved Order, stok, dan ledger pass.
- Debug APK berhasil dibangun di `build/app/outputs/flutter-apk/app-debug.apk`.
- Hosted: migration history 22/22, latest `20261113000100`; M2C/M3 sudah diterapkan. Enforce aktif (`all_require_shift=true`, `enforce_trigger=true`, `compat_trigger=false`, `compat_fns=0`).
- Hosted write tests: `hosted_v2_register_test.mjs` 20/20, `hosted_phase45_attendance_test.mjs` 27/27, `hosted_phase3_enforce_test.mjs` 9/9.
- Backup: `D:\Etoong-db-backups\20261111_184742` (pra-Phase 4/5), `20261111_210638` (pasca-Phase 4/5), `20261111_215738` (pra-Enforce), `20261112_135415_pra_M2C_M3` (pra-M2C/M3, 192 file, checksum valid).
- Baseline sebelum smoke M2C/M3: 4 organization, 4 store, 4 profile, 4 auth user, 7 produk, 12 kategori, 0 karyawan, 0 attendance, 0 assignment, 2 transaksi, 4 register. Setelah smoke M2C/M3: 3 transaksi, 1 shift, 1 movement, 1 pengeluaran, 10 entri ledger. `hosted_qa_cleanup.mjs` sebelumnya melaporkan tidak ada fixture tertinggal; data smoke M2C/M3 sengaja permanen.

Absensi dan Rekap Kas kini aktif (`isAbsensiEnabled` dan `isRekapKasEnabled` bernilai `true`). Overflow yang sebelumnya muncul dengan data panjang dan text scale besar sudah diperbaiki di kode produksi, dan test layout sekarang menggagalkan test bila ada overflow. Keterbatasan: seluruh bukti UI adalah widget test; klik nyata pada perangkat Android dan UAT belum dilakukan.

## Graphify

Graphify `0.9.106` telah dipasang global untuk Codex.

- Skill: `C:\Users\ahmad\.codex\skills\graphify\SKILL.md`
- Runtime: Python 3.12 melalui `uv`.
- `multi_agent = true` telah ditambahkan ke konfigurasi Codex.
- Windows Application Control memblokir shim `.exe`, jadi wrapper `.cmd` dipakai untuk menjalankan modul Python resmi.
- Perintah `graphify --version` sudah diverifikasi.
- Graph terakhir diperbarui dari workspace pada 2026-11-12 setelah M2C/M3: 4.550 node, 7.024 edge, dan 228 community. Label community sebagian masih memakai nama hub karena `graphify label` butuh LLM API key.
- Peringatan graphify: `tree_sitter_sql` tidak terpasang, sehingga 39 file `.sql` tidak menyumbang node. Ini batas tool, bukan masalah kode.
- Health check graph: 0 missing endpoint dan 2 self-loop. Output utama berada di `graphify-out/graph.html`, `graphify-out/graph.json`, dan `graphify-out/GRAPH_REPORT.md`.

Pada chat baru, skill dipanggil dengan:

```text
$graphify .
```

Jangan membangun graph bila hanya membutuhkan satu pencarian kecil. Pakai Graphify untuk pemetaan besar, dependency, call chain, impact analysis, atau pertanyaan struktural berulang.

## Roadmap aktif

Urutannya:

1. M0 Canonical baseline.
2. M1 Online operational baseline.
3. M2 Universal UMKM domain.
4. M3 Organization reporting dan Excel.
5. M4 Offline cash POS.
6. M5 Extended offline dan release gate.

## Pekerjaan berikutnya yang direkomendasikan

M1A, M1B, M1C, M2A, M2B, M2C, M3, Phase 4/5 hosted, dan Phase 3 Enforce sudah selesai. M2C/M3 juga sudah di-push ke hosted. Langkah berikutnya:

1. Real-device smoke dan Product Owner UAT Phase 3, Absensi, Rekap Kas, serta laporan/Excel.
2. Tambahkan layar pengelolaan kategori produk (buat/nonaktifkan) yang masih belum ada.
3. Uji trigger void transaksi dan delete pengeluaran pada smoke berikutnya bila diperlukan.
4. Jaga gate Enforce production tetap memakai syarat asli; penyesuaian hanya berlaku untuk `Etoong Dev`.

Backup pra-M2C/M3 tersedia di `D:\Etoong-db-backups\20261112_135415_pra_M2C_M3`. Phase 4, Phase 5, Enforce, M2C, dan M3 sudah diterapkan ke hosted. Smoke tulis M2C/M3 meninggalkan data permanen: 1 transaksi, 1 item, 1 shift, 1 movement, 1 pengeluaran, 6 entri ledger, 4 baris idempotency, dan 7 baris activity log. Yang belum: trigger void/delete, real-device smoke, dan UAT.

## Definition of done paket berikutnya

- Fresh analyzer dan test suite lulus.
- Owner dapat mengelola register melalui UI.
- Register dengan shift terbuka tidak dapat dinonaktifkan.
- Kasir tidak dapat checkout tanpa register serta shift valid.
- Receipt memakai nilai server.
- Phase 3 memiliki status lokal dan hosted yang jelas.
- Karyawan memiliki assignment cabang eksplisit dan clock-in idempoten per hari Jakarta.
- Owner/manager dapat mengatur cabang absensi karyawan; home branch tidak dapat dinonaktifkan.
- Hosted mutation hanya dilakukan dengan approval eksplisit.
- UI Rekap Kas dan Absensi bebas overflow pada ukuran ponsel, ponsel sempit, dan tablet di text scale 1.0–2.0 dengan data panjang.

## Prompt pembuka untuk chat baru

Salin pesan berikut bila chat baru tidak otomatis membaca workspace:

```text
Lanjutkan pengerjaan Etoong di D:\Etoong. Baca docs/SESSION_MEMORY.md lalu docs/PRODUCT.md, docs/ARCHITECTURE.md, docs/ROADMAP.md, docs/DATABASE.md, dan docs/QUALITY.md. Periksa git status sebelum mengubah file. Phase 4, Phase 5, Phase 3 Enforce, M2C financial ledger, dan M3 laporan/Excel sudah diterapkan ke hosted Etoong Dev (history 22 versi, latest 20261113000100). Smoke jalur tulis M2C/M3 sudah dijalankan dan meninggalkan data uji permanen. Absensi dan Rekap Kas sudah aktif. Fokus berikutnya adalah layar pengelolaan kategori produk, real-device smoke, dan UAT. Jangan melakukan hosted Supabase mutation baru tanpa approval eksplisit. Gunakan evidence baru sebelum mengklaim test lulus.
```
