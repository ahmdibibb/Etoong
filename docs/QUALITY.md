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
- Deferred migration tetap terpisah.
- RLS dan grants diuji untuk role positif serta negatif.
- Dua tenant digunakan untuk isolation test.
- Idempotency diuji dengan replay identik dan changed payload.
- Ledger count diperiksa agar retry tidak membuat double posting.
- Hosted concurrency memakai dua koneksi nyata bila kontrak bergantung pada locking.

## Gate Flutter

- Analyzer tanpa issue baru.
- Unit, provider, repository, dan widget tests lulus.
- Logout, account switch, dan branch switch tidak membocorkan state.
- Phone dan tablet layout tidak overflow.
- Loading, empty, error, retry, blocked, conflict, dan disabled state tersedia.
- Permission ditolak server, bukan hanya disembunyikan di UI.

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

## Evidence historis terakhir

Laporan sebelum konsolidasi mencatat Phase 3 database suite 138/138, targeted multi-register 21/21, responsive 43/43, dan fresh snapshot/smoke lulus. Flutter 319/319 serta analyzer bersih merupakan run sebelumnya pada source tanpa perubahan `lib` saat itu. Angka ini tidak menggantikan fresh verification pada source sekarang.

## Technical debt aktif

- Absensi dan Rekap Kas masih dikunci feature flag.
- Laporan masih melakukan sebagian agregasi client-side.
- UI Absensi dan Rekap Kas pernah menghasilkan overflow diagnostics.
- Kategori produk masih F&B-specific.
- Android real-device smoke dan Product Owner UAT Phase 3 belum dilakukan.

## Aturan completion

- Tampilkan command dan hasil aktual.
- Jangan menyatakan pass bila command tidak dijalankan pada perubahan terakhir.
- Catat blocker serta risiko sisa.
- Jangan mengubah hosted database, mengaktifkan Enforce, atau menghapus data operasional tanpa approval khusus.
