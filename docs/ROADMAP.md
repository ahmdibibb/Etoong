# Master Roadmap Etoong

PK-06b dibagi menjadi Fase A (migration, Edge Function, Flutter, absensi, dan uji
lokal) serta Fase B (hosted). Jalur Akun Email dan login lama tetap tersedia;
login nama + PIN pada perangkat terdaftar dikerjakan di PK-06c.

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

Selesai jika tidak ada dokumen aktif yang menyatakan Phase 3 belum dimulai, status hosted Phase 2 dan Phase 3 tidak tercampur, dan status Enforce (kini aktif di `Etoong Dev`) tercatat apa adanya beserta alasan penyesuaian gate.

## M1. Online operational baseline

### M1A. Fresh local verification

**Status lokal 2026-11-11 (evidence historis, sebelum Phase 4/5): selesai.** Analyzer bersih, Flutter 359/359, Phase 3 29/29, PGlite 138/138, fresh schema 30 tabel/96 fungsi, smoke lulus, dan debug APK berhasil dibangun. Angka terbaru ada di `docs/QUALITY.md`. Hosted verification, device smoke, dan UAT bukan bagian dari status ini.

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

**Status lokal 2026-11-11: selesai.** Owner dapat membuat, mengubah, mengaktifkan, dan menonaktifkan register; manager mendapat tampilan read-only; kasir ditolak oleh route guard. Deaktivasi dengan shift terbuka ditolak dan pilihan register perangkat di-refresh setelah mutasi.

- Buat layar daftar register per cabang.
- Hubungkan create, update, activate, dan deactivate pada `RegisterService`.
- Batasi akses dengan permission `shift.manage`.
- Jangan menyediakan hard delete.
- Tolak deaktivasi register yang memiliki shift terbuka.
- Refresh pilihan register perangkat setelah perubahan.
- Tambahkan model, provider, service, widget, permission, dan responsive tests.

### M1C. Hosted rollout terpisah

**Status 2026-11-11: selesai untuk hosted `Etoong Dev`.** Migration history hosted sinkron 20/20, backup tersedia, RPC v2 terverifikasi, dan hosted write tests lulus 20/20 (dua tenant, tiga register, dua shift, checkout, Saved Order, kas, RLS, idempotency, concurrency). Fixture dibersihkan kembali ke baseline. Enforce sudah dipindahkan ke `migrations/20261112000100_phase3_register_enforce.sql` dan diterapkan ke hosted dengan hosted Enforce test 9/9.

1. Verifikasi project reference dan migration history.
2. Buat backup baru.
3. Jalankan preflight dan dry-run.
4. Terapkan Foundation dan Expand setelah approval.
5. Uji dua tenant serta dua register pada PostgreSQL hosted.
6. Uji checkout, Saved Order, shift, kas, RLS, dan concurrency.
7. Pantau telemetry legacy dan v2.

Gate Enforce asli mensyaratkan telemetry legacy nol dalam observation window. Gate itu disesuaikan khusus untuk `Etoong Dev` karena project ini belum melayani pengguna aktif, sehingga telemetry legacy tidak akan pernah muncul secara alami. Penggantinya: seluruh klien di repository hanya memanggil `*_v2`, dan hosted Enforce test membuktikan legacy mutator ditolak `0A000`. Penyesuaian ini tidak berlaku sebagai preseden untuk database production yang sudah melayani pengguna.

## M2. Universal UMKM domain

### M2A. Kategori produk universal

**Status 2026-11-11: selesai dan deployed ke hosted `Etoong Dev`.** `product_categories` per organization, migrasi tiga kategori lama, `products.category_id` canonical, unique name case-insensitive per organization, soft deactivation tanpa grant DELETE, serta form, filter POS, tab katalog, RLS, dan PGlite tests diperbarui. Migration `20261111000000_phase4_product_categories.sql` sudah diterapkan ke hosted: 12 baris kategori (3/org × 4 org) dan `products.category_id` tanpa NULL. Layar pengelolaan kategori belum dibuat.

- Tambahkan `product_categories` dalam scope organization.
- Migrasikan `Makanan`, `Minuman`, dan `Snack` ke data kategori.
- Ubah produk agar mereferensikan `category_id`.
- Terapkan unique name per organization dan soft deactivation.
- Perbarui form, filter, import, report, RLS, dan tests.
- Gunakan migration tambahan, bukan mengubah migration historis.

### M2B. Karyawan dan absensi

**Status 2026-11-11: selesai, deployed, dan fitur diaktifkan.** Migration `20261112000000_phase5_employees_attendance.sql` memisahkan identitas karyawan (`employees.organization_id`) dari assignment cabang (`employee_branch_assignments`), menambah permission absensi, RLS tenant/branch, clock-in idempoten per hari Jakarta, dan soft deactivation. Sheet `EmployeeBranchSheet` memungkinkan owner/manager mengaktifkan atau menonaktifkan assignment cabang; home branch terkunci. Migration sudah diterapkan ke hosted dan hosted Phase 4/5 test 27/27 lulus. Feature flag `isAbsensiEnabled` kini `true`; rute `/absensi` dijaga `attendance.view`. Yang belum: real-device smoke dan UAT.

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

**Status 2026-11-12: selesai, terverifikasi lokal, dan sudah di-push ke hosted `Etoong Dev`.** Migration `20261113000000_phase2_08_financial_ledger.sql` menambah tabel append-only `financial_ledger_entries` (organization, store, register, shift, sumber event, arah, nominal, metode bayar, actor, waktu kejadian, idempotency key), trigger immutability `0A000`, RLS SELECT + REVOKE DML, helper tulis atomik, trigger pada `transactions`/`daily_expenses`/`cash_shift_movements`/`cash_shifts`, backfill idempoten (dry-run default), dan `get_shift_ledger_reconciliation`. Rekap Kas kini membaca `get_financial_day_summary`. PGlite 180/180, fresh setup 33 tabel/124 fungsi, smoke PASS. Pasca-push: history 22 versi, ledger 4 baris dari 2 transaksi, seluruh selisih rekonsiliasi 0. Smoke jalur tulis hosted sudah dijalankan 2026-11-12 (shift, penjualan, pengeluaran, kas masuk, tutup shift); 6 entri ledger baru, rekonsiliasi shift balanced, data uji permanen karena ledger append-only. Trigger void dan delete pengeluaran belum diuji. Real-device smoke dan UAT belum.

### M2D. Koreksi pasca-tutup dan sumber dana pengeluaran

Koreksi setelah shift ditutup dibukukan sebagai koreksi, bukan dengan mengubah snapshot. Pengeluaran punya sumber dana yang jelas.

- Shift tertutup beku; void tanpa shift terbuka menempel ke shift terakhir sebagai koreksi setelah tutup.
- Angka shift (kas seharusnya, pembatalan dari shift lain, koreksi setelah tutup) dihitung server; klien hanya menampilkan.
- Semua sumber pengeluaran wajib shift terbuka; `drawer` mengurangi kas laci lewat pergerakan kas; `non_drawer` hanya mengurangi hasil operasional.
- Rekap Kas hanya memuat pengeluaran. Sisa kas tunai dan hasil operasional berada di Laporan.

**Status 2026-11-13: selesai PK-01, `implemented` dan `verified locally`; migration belum di-push.** Migration `20261114000000_phase2_10_shift_correction_and_expense_source.sql` menambah pembekuan snapshot shift tertutup (`0A000`), koreksi pasca-tutup, `record_expense_v1` dengan sumber dan catatan sumber dana, pengembalian kas saat hapus, filter laporan, dan angka shift dari server. Flutter memakai angka server; Rekap Kas hanya memuat pengeluaran. `flutter test` 484/484, PGlite 202/202, build/smoke fresh lulus. PIN dan laporan tutup kasir ada di M2E (PK-02).

## M2E. Laporan Tutup Kasir, PIN, dan gate Buka Kasir

Laporan tutup kasir yang dicetak, PIN khusus tutup kasir, dan gate "Buka Kasir" setelah tutup.

- PIN tutup kasir terpisah dari PIN karyawan dan diverifikasi server; percobaan salah dibatasi dan diaudit.
- Laporan tutup kasir memakai angka server yang sama dengan layar shift dan Rekap Kas.
- Cetak/berbagi laporan setelah tutup, lalu gate "Buka Kasir".
- Void, close, dan expense harus tetap konsisten saat laporan dibuka.

**Status 2026-11-17: Fase A dan Fase B PK-02 selesai; `Deployed ke Etoong Dev`.** Migration `20261117000000_phase2_13_shift_close_report.sql` (SHA-256 `80ecf555…44bc9`) menambah laporan tutup kasir beku (`close_report` + `close_report_version`), PIN step-up dengan TTL per tujuan dan satu bukti hidup per pengguna+tujuan, `close_cash_shift_v3`/`preview_shift_close`/`get_shift_close_report` dengan satu penyusun bersama, trigger guard yang tetap berlaku untuk `service_role`/`postgres`, dan penutupan jalur tutup lama (`0A000`). Flutter: alur tutup 4 langkah (PIN → hitung uang → konfirmasi → pratinjau) dengan cetak dari respons final, gate "Buka Kasir" di POS yang hanya mengunci peran ber-`shift.open`, cetak thermal 58/80 mm dan PDF. Gate lokal: `flutter analyze` 0 isu, `flutter test` 533/533, PGlite 275/275, build/smoke fresh dan `tool/verify.sh` lulus. Gate hosted 17 November 2026: backup `20261116_151208_pra_PK02`, dry-run tepat satu migration, `db push` tanpa error, history **26/26** tanpa mismatch, verifikasi pasca-push read-only lulus, smoke tulis PK-02 **18/18**, regresi Phase 4/5 29/29, enforce 9/9, v2 register 21/21, PK-06a 8/9 (kegagalan `amr` murni skew jam server). Sisa fixture yang ditahan ledger append-only dilaporkan persis di `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md` bagian 17.2. Build aplikasi baru belum dirilis; status bukan `device tested`, `UAT passed`, atau `production ready`. Bergantung pada PK-01 (angka shift dari server) dan PK-06a (PIN server), keduanya sudah deployed.

## M2F. Penegakan role server PK-04a

PK-04a menutup jalur otorisasi yang sebelumnya hanya digate di UI. Server
menegakkan izin pengeluaran, diskon, harga jual, pajak, rekap absensi,
pengelolaan register, dan batas target Manajer saat mengelola staf. Void
transaksi memerlukan bukti PIN sekali pakai.

**Status 2026-11-17: Fase A dan Fase B selesai; deployed ke Etoong Dev.**
Migration `20261118000000_phase2_14_role_enforcement.sql` menghasilkan
28 izin serta 76 pasangan role-izin; history hosted 27/27. Flutter minimum
sudah memakai empat RPC baru dan PIN untuk void. Postflight dan seluruh smoke
hosted lulus; rincian ada di paket review PK-04a.

## M2G. Gate rute, menu, dan tombol Flutter PK-04b

**Status 2026-11-17: Fase A selesai dan terverifikasi lokal (Flutter saja).**
Kebijakan 30 rute × 5 peran memakai pencocokan segmen dan menolak lebih dahulu
saat izin belum dimuat atau gagal dimuat. Drawer dan rail memakai satu katalog
(`P-15`), ganti cabang memakai keanggotaan server (`P-22`), izin disegarkan saat
resume dan berkala, tombol per domain mengikuti matriks izin, Rekap Kas punya
mode penuh dan mode ringkas, serta Settings menyembunyikan bagian tanpa hak.
Tindak lanjut review fresh-context menutup 3 major + 5 minor: urutan gate
`hasError` → cold start, gate `hasError` eksplisit di seluruh helper izin,
coordinator refresh dipindah ke `PermissionRefreshHost` di atas router, Rekap
Kas loading/error dengan retry, in-flight guard cabang, dan shift `opened_by`
NULL sebagai penutupan paksa.

Bukti: `flutter analyze` 0 isu, `flutter test` 846/846, test khusus PK-04b
357/357 pada 25 berkas, PGlite tetap 358/358, `build:fresh` dan `smoke:fresh`
PASS, `flutter build apk --debug` exit 0. Tidak ada migration atau perubahan
server. Keterbatasan: widget test, bukan perangkat nyata; belum ada JWT/RLS
hosted nyata, uji perangkat, atau UAT per peran.

## M2H. Karyawan tanpa email dan Edge Function PK-06b

Menghapus keharusan karyawan memiliki email riil dan membuka pembuatan akun internal
lewat Edge Function dengan PIN awal, penyatuan absensi dan akun, migrasi karyawan lama,
serta pembatasan wewenang Manajer (`D-08`) dan Kasir satu cabang.

**Status 2026-11-19: Fase A dan Fase B selesai; deployed ke Etoong Dev.**
- Migration `20261119000000_phase2_15_employee_accounts.sql` diaplikasikan (history 28/28 remote).
- 4 Edge Functions aktif: `create-employee`, `deactivate-employee`, `activate-employee`, `migrate-employee`.
- Verifikasi lokal: `flutter analyze` 0 isu, `flutter test` 863/863 lulus, `test:pglite` 416/416 lulus, `test:functions` 32/32 lulus, `build:fresh` (43 file, 35 tabel, 164 fungsi) dan `smoke:fresh` lulus, `git diff --check` lulus.
- Verifikasi hosted: Backup `20261119_230906`, smoke test hosted PK-06b 14/14 lulus (`test:hosted:pk06b`), membuktikan preflight, pembuatan kasir internal tanpa email, penolakan UPDATE profiles.email (42501), proteksi metadata signup publik, absensi dengan penguncian PIN salah 5x, penanganan akun Auth yatim & kompensasi rollback, idempotensi, batasan cabang kasir, izin pencabutan cabang aktor, migrasi karyawan lama, dampak deaktivasi pada JWT lama/refresh/login baru, serta pembuktian konkurensi konsistensi hasil akhir tanpa deadlock (mekanisme `FOR UPDATE` diverifikasi langsung pada DDL fungsi RPC). Seluruh regresi suite hosted tetap hijau (PK-06a 9/9, PK-04a, Phase 4/5, Enforce, Register v2, PK-02). Fixture dibersihkan otomatis (0 orphan row).
- Status: bukan `device tested`, `UAT passed`, atau `production ready`. Tidak ada commit/push git lokal.

## M2I. Onboarding dan jenis usaha PK-05

PK-05 menyatukan daftar jenis usaha yang sebelumnya tersebar di lima tempat menjadi
tabel `business_types` (21 kode, 4 kelompok sesuai Lampiran D) yang dijaga FK, menambahkan template
kategori per kelompok, lokasi usaha (provinsi dan kota), wizard onboarding 1/2 dan
2/2, serta pembersih akun tak terverifikasi mode kering.

**Status 2026-11-20: revisi Fase A menunggu review ulang; Fase B belum dimulai.**
Hasil gate lokal ada di [PK05_DESIGN.md](PK05_DESIGN.md#13-hasil-fase-a-lokal-20-november-2026)
dan rencana Fase B ada di [PK05_ONBOARDING_DB_PUSH_REVIEW.md](PK05_ONBOARDING_DB_PUSH_REVIEW.md).
Bergantung pada PK-04 dan PK-06c yang sudah deployed.

## M3. Dashboard, laporan, dan Excel

- Pindahkan agregasi penting ke RPC server.
- Tambahkan filter cabang aktif dan semua cabang.
- Batasi laporan semua cabang berdasarkan permission.
- Gunakan timezone usaha untuk batas hari.
- Bentuk satu report DTO untuk UI, PDF, dan Excel.
- Tambahkan `.xlsx` untuk penjualan, transaksi, produk, stok, pengeluaran, kas, dan cabang.
- Pastikan ekspor memakai dataset serta filter yang sama dengan layar.

**Status 2026-11-12: selesai, terverifikasi lokal, dan sudah di-push ke hosted `Etoong Dev`.** Migration `20261113000100_phase2_09_financial_reports.sql` menambah `get_financial_report` (organization/cabang/register/shift/metode, batas tanggal Asia/Jakarta), `get_financial_day_summary`, dan memperbaiki `get_daily_summaries` ke definisi penjualan bersih. Satu DTO `FinancialReport` dipakai dashboard, laporan, PDF, dan Excel. Ekspor `.xlsx` 7 sheet dengan angka/tanggal bertipe; total cocok diverifikasi dengan membaca ulang workbook. `flutter test` 434/434, layout laporan 18/18 tanpa overflow pada text scale 2.0. Pasca-push: 22 versi, latest `20261113000100`, fungsi dan kolom laporan terpasang. Isolasi tenant runtime terbukti: tenant Bengkel melihat 8 entri dan 0 entri tenant lain, tenant bob's cafe melihat 2 entri dan 0 entri tenant lain; non-member ditolak `42501`. Real-device smoke dan UAT belum diuji.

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

**Status 2026-11-11: selesai dan deployed.** Phase 4, Phase 5, dan Register Enforce sudah diterapkan ke hosted `Etoong Dev`; hosted write tests lulus (20/20 v2, 27/27 Phase 4/5, 9/9 Enforce) dan fixture dibersihkan ke baseline. Absensi serta Rekap Kas kini aktif.

1. Selesaikan M0.
2. Jalankan M1A dari source terkini.
3. Perbaiki temuan yang memblokir Phase 3.
4. Implementasikan M1B.
5. Perbarui status lokal di dokumen aktif.
6. Terapkan hosted mutation dan Enforce setelah approval eksplisit.

### Definition of done

- Dokumentasi aktif konsisten.
- Analyzer, Flutter tests, PGlite tests, fresh build, dan smoke lulus.
- Owner dapat mengelola register melalui UI.
- Kasir tidak dapat checkout tanpa register serta shift valid.
- Receipt memakai nilai server.
- Phase 3 mempunyai status lokal dan hosted yang jelas.
- Hosted mutation hanya dilakukan dengan approval eksplisit.
