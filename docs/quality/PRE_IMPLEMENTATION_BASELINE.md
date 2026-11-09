# Baseline Praimplementasi Phase 0 dan Phase 1A

Tanggal verifikasi: 6 November 2026
Repository: `D:\Etoong`
Baseline commit: `b11ca981a0de22b617672f09b34afba8151f6287`
Branch sumber: `master`
Lingkungan kerja: worktree terisolasi, tanpa commit, push, atau akses database hosted

## 1. Spesifikasi aktif dan batas scope

Spesifikasi aktif adalah `docs/Etoong_Requirement_Hybrid_Offline_First_v1.1_2026-11-06.md`. File versi `v1_2026-11-05` yang disebut dalam prompt awal tidak ada. V1.1 menyatakan dirinya sebagai penyelarasan versi sebelumnya dan membatasi implementasi sesi ini pada Phase 0 serta Phase 1A bila blocker P0 sudah ditutup.

Scope implementasi yang diizinkan:

- Phase 0: baseline, security readiness, regression test, dan perbaikan keamanan terbatas.
- Phase 1A: database lokal durable, scope user dan store, saved order persistence, merge yang mempertahankan operasi pending, serta outbox minimum.

Tidak termasuk: offline cash checkout, reliable sync worker penuh, multi-register, multi-branch, QRIS gateway, broad refactor, dan klaim production ready.

## 2. Toolchain dan dependency baseline

| Komponen | Hasil |
|---|---|
| Flutter | 3.41.8 |
| Dart | 3.11.5 |
| Node.js | v24.15.0 |
| npm | 11.12.1 |
| Supabase integration test | PGlite `@electric-sql/pglite ^0.3.14`, lokal dan tidak terhubung ke hosted Supabase |
| Local relational database | Belum ada pada baseline |
| Saved order cache | `SharedPreferences`, scoped key user dan store |

Evaluasi dependency Phase 1A memilih Drift karena menyediakan schema typed, migration version, transaksi atomik, dan database SQLite yang dapat dibuka ulang. Versi pub.dev yang diperiksa pada 6 November 2026 adalah Drift 2.35.3. Implementasi harus memakai versi yang dapat di-resolve oleh Flutter/Dart repository ini dan dikunci dalam `pubspec.lock`.

## 3. Hasil pengujian baseline

| Perintah | Status | Bukti |
|---|---|---|
| `flutter analyze` | PASS | `No issues found!` |
| `npm.cmd test` di `supabase/tests` | PASS | 75 test passed, 0 failed sebelum regression test Phase 0 ditambahkan |
| `bash tool/check_no_redaction.sh` | PASS | Tidak ada redaction yang dilarang |
| `flutter test` | FAIL | 214 passed, 1 failed |

Satu kegagalan Flutter berasal dari assertion lama di `test/layout/auth_forms_test.dart:74` yang masih mencari teks `Nomor WhatsApp`. Form aktual dan requirement registrasi menggunakan Nama Lengkap, Email, Kata Sandi, dan Konfirmasi Kata Sandi. Ini adalah test stale, bukan bukti defect form produksi.

Output test juga memperlihatkan overflow legacy pada Rekap Kas/Attendance. Suite historis menelan exception tersebut, sehingga statusnya dicatat sebagai keterbatasan yang belum diperbaiki dan bukan bagian Phase 1A.

## 4. Temuan keamanan dan integritas

### P0, tenant binding profil dapat dimanipulasi

`supabase/schema.sql:107` membuat policy `Users can update own profile` hanya dengan syarat `auth.uid() = id`. Migration berikutnya tidak menghapus policy ini dan `public.current_store_id()` mempercayai `profiles.store_id`.

Regression test PGlite menjalankan snapshot fresh setup sebagai role `authenticated`. Hasil RED yang diharapkan dan teramati:

- kasir berhasil mengubah `profiles.store_id` dari toko A ke toko B;
- sesudah perubahan itu `current_store_id()` mengikuti toko B.

Dampak: client yang dimanipulasi dapat memindahkan scope tenant yang dipakai banyak policy RLS dan RPC. Phase 1A diblokir sampai migration forward-only menutup jalur ini dan regression test menjadi hijau.

### P1, CRUD produk tidak memeriksa izin `products.manage`

Policy final produk di `supabase/migrations/fix_rpc_overload_and_stock_pricing.sql:383-398` hanya membandingkan `store_id` dengan `current_store_id()`. Matriks RBAC sudah memiliki `products.manage`, tetapi policy produk tidak menggunakannya.

Regression test PGlite sebagai kasir terautentikasi membuktikan INSERT, UPDATE, dan DELETE langsung semuanya berhasil. Perbaikan terbatas harus menambahkan pemeriksaan `products.manage` pada policy tulis, tanpa mengubah policy baca atau kontrak RPC di luar kebutuhan ini.

### P1, saved order lokal dapat hilang atau dilaporkan sukses secara keliru

- `SavedOrderNotifier.syncWithServer()` mengganti seluruh state lokal dengan response server. Draft pending lokal yang belum ada di server hilang dari state dan cache.
- `saveOrder()`, `deleteOrder()`, dan `convertToSale()` menangkap error server. Call site penyimpanan baru tidak menunggu `saveOrder()` sebelum mengosongkan cart dan menampilkan sukses.
- `SharedPreferences` tidak memberi transaksi atomik antara saved order dan outbox.
- Kunci idempotensi checkout hanya hidup di `_CartScreenState`, sehingga tidak durable saat process termination. Perbaikannya bukan bagian Phase 1A karena offline checkout belum diizinkan, tetapi gap harus tetap tercatat untuk Phase 1B/2.

## 5. Fondasi server yang sudah baik

- Checkout online menghitung ulang harga dan pajak di server.
- Stock ledger dan guard saldo negatif sudah diuji pada PGlite.
- Checkout saved order server sudah atomik dan idempoten.
- Cash shift memisahkan cash dan non-cash dalam rekonsiliasi.
- RBAC helper dan permission matrix sudah tersedia, sehingga policy produk dapat diperketat tanpa model otorisasi baru.

## 6. Gap arsitektur di luar Phase 1A

- Shift aktif saat ini masih satu per store, belum per register/laci.
- `require_open_shift` belum menjadi default wajib untuk semua checkout.
- Settings mengenal QRIS, tetapi checkout dan constraint database hanya konsisten untuk Cash, EDC, dan Transfer.
- Belum ada bukti dua koneksi Supabase hosted nyata, race multidevice nyata, printer fisik, force-close perangkat, storage penuh, atau account revocation saat offline.

## 7. Checkpoint manual yang tetap PENDING

Tanpa bukti UAT manual, item berikut tetap `PENDING`:

- inisialisasi data checkpoint auth/onboarding;
- akses dashboard setelah onboarding;
- persistensi sesi setelah aplikasi ditutup dan dibuka kembali;
- force-close dan relaunch pada perangkat nyata;
- printer fisik dan alur pembayaran eksternal;
- validasi RLS pada dua koneksi hosted yang benar-benar terpisah.

Perubahan kode atau unit test tidak boleh mengubah status ini menjadi PASS.

## 8. Keputusan gate

Status awal gate Phase 0: **BLOCKED** oleh tenant binding dan product write RBAC yang dapat dieksploitasi.

Jalur yang disetujui untuk membuka gate:

1. Tambah migration forward-only, jangan edit migration historis.
2. Jalankan regression test dengan role `authenticated` sampai tenant mutation dan CRUD produk kasir ditolak.
3. Regenerasi fresh setup hanya dari rantai migration pada database PGlite kosong.
4. Jalankan seluruh suite Supabase dan Flutter.
5. Mulai Phase 1A hanya setelah blocker P0 tertutup.
