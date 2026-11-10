# Master Roadmap Etoong

**Dibuat:** 11 November 2026  
**Status:** rencana implementasi aktif  
**Prioritas awal:** sinkronisasi baseline dan penutupan Phase 3 lokal

## Tujuan

Menyelaraskan visi Etoong dengan source code saat ini, menutup kontrak online yang belum lengkap, lalu membangun generalisasi UMKM, keuangan, reporting, dan offline POS berdasarkan dependensi yang aman.

## Urutan dependensi

```text
M0 Canonical baseline
  M1 Online operational baseline
    M2 Universal UMKM domain
      M3 Organization reporting dan Excel
        M4 Offline cash POS
          M5 Extended offline dan release gate
```

Offline POS tidak dimulai sebelum register, shift, transaksi, stock ledger, dan financial semantics stabil.

## M0. Canonical product baseline

- Pertahankan satu dokumen aktif per topik.
- Selaraskan status roadmap dengan source dan migration.
- Bedakan implemented, verified locally, deployed, device tested, dan production ready.
- Tandai hasil test lama sebagai evidence historis.
- Gunakan `PRODUCT.md`, `ARCHITECTURE.md`, dan file ini sebagai sumber arah aktif.

Selesai jika tidak ada dokumen aktif yang menyatakan Phase 3 belum dimulai, status hosted Phase 2 dan Phase 3 tidak tercampur, dan Enforce selalu tercatat deferred.

## M1. Online operational baseline

### M1A. Fresh local verification

```powershell
flutter analyze
flutter test
npm --prefix supabase/tests install --ignore-scripts
npm --prefix supabase/tests run test:phase3
npm --prefix supabase/tests run test:pglite
npm --prefix supabase/tests run build:fresh
npm --prefix supabase/tests run smoke:fresh
flutter build apk --debug
```

Verifikasi:

- Checkout memakai `create_transaction_with_items_v2`.
- Saved Order checkout memakai `convert_held_order_to_sale_v2`.
- Shift memakai RPC v2.
- Checkout tanpa register atau shift ditolak client dan server.
- Receipt memakai nilai canonical server.
- Pergantian akun/cabang membersihkan state register, shift, dan laporan.

### M1B. Register management UI

- Buat layar daftar register per cabang.
- Hubungkan create, update, activate, dan deactivate pada `RegisterService`.
- Batasi akses dengan permission `shift.manage`.
- Jangan menyediakan hard delete.
- Tolak deaktivasi register yang memiliki shift terbuka.
- Refresh pilihan register perangkat setelah perubahan.
- Tambahkan model, provider, service, widget, permission, dan responsive tests.

### M1C. Hosted rollout terpisah

1. Verifikasi project reference dan migration history.
2. Buat backup baru.
3. Jalankan preflight dan dry-run.
4. Terapkan Foundation dan Expand setelah approval.
5. Uji dua tenant serta dua register pada PostgreSQL hosted.
6. Uji checkout, Saved Order, shift, kas, RLS, dan concurrency.
7. Pantau telemetry legacy dan v2.

Enforce tetap deferred sampai seluruh client aktif terbukti memakai v2, telemetry legacy nol dalam observation window yang disepakati, backup tersedia, dan approval khusus diberikan.

## M2. Universal UMKM domain

### M2A. Kategori produk universal

- Tambahkan `product_categories` dalam scope organization.
- Migrasikan `Makanan`, `Minuman`, dan `Snack` ke data kategori.
- Ubah produk agar mereferensikan `category_id`.
- Terapkan unique name per organization dan soft deactivation.
- Perbarui form, filter, import, report, RLS, dan tests.
- Gunakan migration tambahan, bukan mengubah migration historis.

### M2B. Karyawan dan absensi

- Pisahkan identitas karyawan dan assignment cabang.
- Audit permission create, update, clock-in/out, dan report.
- Tambahkan tenant serta branch isolation tests.
- Uji workflow pada phone dan tablet.
- Aktifkan feature flag hanya setelah gate lulus.

### M2C. Financial ledger

Bangun ledger append-only dengan organization, store, register, shift, source, direction, amount, payment method, actor, occurred time, dan idempotency key.

- Sale menulis financial entry otomatis.
- Void menulis reversal.
- Expense selalu memiliki kategori, sumber, actor, dan scope.
- Rekap shift berasal dari transaksi dan ledger server.
- Data `daily_expenses` dimigrasikan atau disajikan melalui compatibility view.
- Rekap Kas diaktifkan setelah rekonsiliasi sale, expense, void, dan shift lulus.

## M3. Dashboard, laporan, dan Excel

- Pindahkan agregasi penting ke RPC server.
- Tambahkan filter cabang aktif dan semua cabang.
- Batasi laporan semua cabang berdasarkan permission.
- Gunakan timezone usaha untuk batas hari.
- Bentuk satu report DTO untuk UI, PDF, dan Excel.
- Tambahkan `.xlsx` untuk penjualan, transaksi, produk, stok, pengeluaran, kas, dan cabang.
- Pastikan ekspor memakai dataset serta filter yang sama dengan layar.

## M4. Offline cash POS

Fase pertama hanya pembayaran tunai.

- Simpan local sale, items, payment, stock movement, dan provisional receipt.
- Gunakan operation ID, payload hash, dan durable outbox.
- Simpan snapshot produk/harga serta versi policy lokal.
- Turunkan stok lokal melalui ledger.
- Sinkronkan berdasarkan dependency dan retry idempoten.
- Jadikan close shift provisional sampai operasi dependen final.
- Tampilkan status pending, conflict, blocked, dan synced.
- Jangan membuat transaksi ganda atau menghapus sale lokal untuk menyelesaikan konflik.

QRIS dan EDC tetap online-only sampai kontrak settlement tersedia.

## M5. Extended offline dan release gate

- Stock opname, goods receipt, dan absensi offline.
- Conflict center untuk owner.
- Device registration dan revocation.
- App-kill, restart, reconnect, account-switch, serta branch-switch tests.
- Real-device smoke pada Android phone dan tablet.
- UAT owner, manager, kasir, dan petugas stok.
- Security audit, performance audit, dan release freeze.

## Paket implementasi pertama

1. Selesaikan M0.
2. Jalankan M1A dari source terkini.
3. Perbaiki temuan yang memblokir Phase 3.
4. Implementasikan M1B.
5. Perbarui status lokal di dokumen aktif.
6. Berhenti sebelum hosted mutation dan Enforce.

### Definition of done

- Dokumentasi aktif konsisten.
- Analyzer, Flutter tests, PGlite tests, fresh build, dan smoke lulus.
- Owner dapat mengelola register melalui UI.
- Kasir tidak dapat checkout tanpa register serta shift valid.
- Receipt memakai nilai server.
- Phase 3 mempunyai status lokal yang jelas.
- Tidak ada hosted mutation tanpa approval terpisah.
