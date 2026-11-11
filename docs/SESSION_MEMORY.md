# Memori Sesi Etoong

**Dibuat:** 11 November 2026  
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
- Phase 3 Enforce berada di `supabase/deferred_migrations/`.

## Kondisi implementasi

### Sudah tersedia

- Authentication dan onboarding usaha.
- Organization, multi-branch, membership, RBAC, dan branch switching.
- Produk, stock ledger, purchasing, goods receipt, dan stock opname online.
- POS online dengan pricing, tax, stock, dan checkout server-authoritative.
- Saved Order local-first dengan Drift, durable outbox, retry, conflict, dependency, dan tombstone.
- Register serta cash shift v2 pada client dan database.
- Laporan cabang aktif dan ekspor PDF.

### Belum lengkap

- Phase 3 belum melewati fresh Flutter verification, hosted rollout, device smoke, dan Product Owner UAT.
- UI owner untuk create, update, activate, dan deactivate register belum tersedia.
- Kategori produk masih F&B-specific: `Makanan`, `Minuman`, dan `Snack`.
- Absensi dan Rekap Kas masih dikunci feature flag.
- Financial ledger terpadu belum tersedia.
- Laporan gabungan organization masih belum server-authoritative.
- Ekspor Excel belum tersedia.
- Offline cash sale dan offline shift finalization belum tersedia.

## Status Phase 3

- Foundation aktif: `20261109000000_phase3_register_foundation.sql`.
- Expand aktif: `20261109000100_phase3_register_expand.sql`.
- Enforce deferred: `20261109000200_phase3_register_enforce.sql`.
- Flutter checkout memakai `create_transaction_with_items_v2`.
- Saved Order checkout memakai `convert_held_order_to_sale_v2`.
- Cash shift repository memakai RPC v2.
- Legacy mutator masih tersedia selama Expand dan memiliki telemetry.
- Enforce tetap blocked sampai rollout v2 terbukti, hosted JWT dan concurrency tests lulus, backup baru tersedia, serta Product Owner memberi approval khusus.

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

Verifikasi dilakukan setelah cleanup dokumentasi dan Supabase:

- PGlite/database tests: 138/138 pass.
- Fresh setup: 30 tabel dan 96 fungsi.
- Smoke test: register, shift, sale, Saved Order, stok, dan ledger pass.
- Semua tautan Markdown lokal valid.
- `git diff --check` bersih pada saat pemeriksaan.
- Hash `complete_fresh_setup.sql` sama dengan `HEAD` setelah generator dijalankan.

Flutter analyzer dan full Flutter test tidak dijalankan pada cleanup tersebut karena tidak ada source Dart yang diubah. Hasil Flutter 319/319 dari laporan lama hanya evidence historis.

## Graphify

Graphify `0.9.106` telah dipasang global untuk Codex.

- Skill: `C:\Users\ahmad\.codex\skills\graphify\SKILL.md`
- Runtime: Python 3.12 melalui `uv`.
- `multi_agent = true` telah ditambahkan ke konfigurasi Codex.
- Windows Application Control memblokir shim `.exe`, jadi wrapper `.cmd` dipakai untuk menjalankan modul Python resmi.
- Perintah `graphify --version` sudah diverifikasi.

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

Mulai dari M1A dan M1B:

1. Periksa working tree.
2. Pasang ulang dependency Supabase test.
3. Jalankan `flutter analyze` dan `flutter test`.
4. Jalankan Phase 3 serta full PGlite tests.
5. Jalankan fresh build, smoke, dan debug APK build.
6. Audit receipt agar selalu memakai nilai canonical server.
7. Implementasikan register management UI untuk owner.
8. Tambahkan permission dan responsive tests.
9. Perbarui dokumentasi aktif berdasarkan evidence baru.
10. Berhenti sebelum hosted mutation dan Enforce.

## Definition of done paket berikutnya

- Fresh analyzer dan test suite lulus.
- Owner dapat mengelola register melalui UI.
- Register dengan shift terbuka tidak dapat dinonaktifkan.
- Kasir tidak dapat checkout tanpa register serta shift valid.
- Receipt memakai nilai server.
- Phase 3 memiliki status lokal yang jelas.
- Tidak ada hosted mutation tanpa approval terpisah.

## Prompt pembuka untuk chat baru

Salin pesan berikut bila chat baru tidak otomatis membaca workspace:

```text
Lanjutkan pengerjaan Etoong di D:\Etoong. Baca docs/SESSION_MEMORY.md lalu docs/PRODUCT.md, docs/ARCHITECTURE.md, docs/ROADMAP.md, docs/DATABASE.md, dan docs/QUALITY.md. Periksa git status sebelum mengubah file. Fokus berikutnya adalah M1A fresh verification dan M1B register management UI. Jangan melakukan hosted Supabase mutation atau mengaktifkan Phase 3 Enforce tanpa approval eksplisit. Gunakan evidence baru sebelum mengklaim test lulus.
```
