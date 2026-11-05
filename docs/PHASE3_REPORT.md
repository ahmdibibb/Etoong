# Laporan Verifikasi Lanjutan Phase 3 Kopras

Tanggal verifikasi: 5 November 2026

## Ringkasan status

| Area | Status | Ringkasan |
|---|---|---|
| Saved order: satu order tidak menjadi dua sale | **Diperbaiki** | Checkout saved order sekarang satu RPC atomik: row order dikunci sebelum transaksi, item, ledger stok, dan status converted disimpan. |
| Retry setelah respons jaringan hilang | **Diperbaiki** | Key checkout dipertahankan sampai cleanup lokal selesai. Retry dengan key sama mengembalikan transaction ID yang sama. |
| Transaksi/item/mutasi stok ganda | **Diperbaiki** | Integration test membuktikan satu transaksi, satu baris item, satu movement sale, dan stok hanya berkurang sekali setelah retry. Tidak ada tabel payment terpisah; metode pembayaran tersimpan pada satu transaksi. |
| Cache saved order antar-akun/antartoko | **Diperbaiki** | Cache hanya dibaca/ditulis dengan scope `userId + storeId`; cache legacy tanpa store dibuang, dan hasil async dari scope lama ditolak. |
| Fresh setup Phase 3 | **Diperbaiki** | Generator kini memasukkan seluruh migration bernama `YYYYMMDD_phase3_*`; snapshot berisi 26 sumber migration dan berhasil dijalankan dari database kosong lokal. |
| Struktur/RPC/RLS saved order | **Aman** | Fresh-build memeriksa tabel, overload RPC, RLS ENABLE+FORCE, policy SELECT, permission RPC, dan isolasi lintas toko. |
| Registrasi Phase 1 | **Aman** | Form tetap hanya meminta nama lengkap, email, kata sandi, konfirmasi; nama usaha berada di onboarding bisnis setelah autentikasi. Tidak ada perubahan perilaku autentikasi. |
| Indikator stok menipis | **Diperbaiki** | Menggunakan `min_stock`, hanya produk aktif, bukan jasa, dan memang melacak stok. Ambang serta unit aktual ditampilkan. |
| Status printer | **Diperbaiki** | Konfigurasi hanya disebut `Tersimpan`, bukan `Siap/Terhubung`; pemeriksaan koneksi aktual tetap dilakukan saat proses cetak. |
| Status shift dan KPI dashboard | **Diperbaiki** | Status loading/error tidak lagi ditampilkan sebagai shift tutup. KPI kas laci memakai `computedExpectedCash` dari shift server, bukan laba bersih. KPI error/loading tidak lagi dipalsukan sebagai nol/live. |
| Responsivitas layar Phase 3 | **Aman** | Dashboard, POS, Settings, dan Report lulus viewport 360–1280 px; dashboard juga lulus text scale 1.0, 1.3, dan 1.6. |
| Supabase hosted dan race dua koneksi nyata | **Belum terverifikasi** | Test database memakai PGlite lokal. Row lock dan conflict guard teruji secara fungsional, tetapi belum ada dua koneksi ke project Supabase hosted. |
| Printer Bluetooth fisik | **Belum terverifikasi** | Tidak ada printer/perangkat fisik yang digunakan pada verifikasi ini. |
| Rekap Kas dan Attendance legacy pada ponsel | **Belum terverifikasi** | Full test mencetak warning RenderFlex pada data/font tiruan; test lama sengaja membuang exception tersebut. Layar Phase 3 bersih, tetapi dua layar legacy ini perlu manual QA terpisah. |

## 1. Saved Orders dan keamanan checkout

### Temuan

Alur lama di `cart_screen.dart` membuat transaksi melalui `create_transaction_with_items`, lalu memanggil `convert_held_order_to_sale` secara terpisah dan tanpa menunggu hasil. Dua perangkat dapat sama-sama membuat transaksi sebelum salah satunya mengunci saved order. Jika transaksi sudah tersimpan tetapi respons hilang, retry juga bergantung pada key client tanpa konsistensi atomik dengan status saved order.

### Perbaikan

- `supabase/migrations/20261105_phase3_02_saved_order_checkout_hardening.sql`
  - menambahkan `checkout_idempotency_key` dan unique index per toko;
  - overload `convert_held_order_to_sale(...)` mengambil `FOR UPDATE` pada saved order sebelum membuat sale;
  - memanggil `create_transaction_with_items` dalam database transaction yang sama;
  - key transaksi diberi scope order (`held:{orderId}:{key}`);
  - retry key yang sama mengembalikan response tersimpan;
  - key berbeda setelah order converted ditolak sebagai conflict;
  - RPC dua-arg lama dipertahankan untuk kompatibilitas internal, tetapi hak execute `authenticated` dicabut karena tidak dapat menjamin atomisitas pembuatan sale.
- `lib/services/transaction_service.dart`
  - menambahkan `checkoutSavedOrder` untuk overload RPC atomik.
- `lib/screens/pos/cart_screen.dart`
  - saved order UUID memakai checkout atomik;
  - key idempotensi baru dibuang hanya setelah cleanup saved order lokal berhasil;
  - cart dibersihkan setelah seluruh proses sukses.
- `lib/providers/saved_order_provider.dart`
  - cleanup lokal dapat melewati RPC legacy bila server sudah melakukan conversion atomik;
  - load/save cache menunggu store aktif dan mengunci scope akun+toko;
  - response async dari akun/toko lama tidak boleh menimpa state baru.

### Bukti pengujian

`supabase/tests/phase3_saved_orders.test.mjs` memverifikasi:

- satu saved order terlihat pada perangkat lain di toko yang sama;
- optimistic version conflict;
- toko lain ditolak;
- retry key sama mengembalikan transaction ID yang sama;
- key perangkat kedua ditolak;
- jumlah transaksi = 1;
- jumlah transaction item = 1;
- jumlah movement sale untuk transaksi = 1;
- stok 10 menjadi 8, bukan 6.

`test/providers/saved_order_provider_test.dart` membuktikan cache store A tidak membaca cache store B maupun key legacy tanpa store.

## 2. Migration dan fresh setup

### Perubahan

- `supabase/tests/build_fresh_setup.mjs` sekarang memasukkan semua migration `YYYYMMDD_phase3_*.sql` setelah Phase 2.
- `supabase/complete_fresh_setup.sql` diregenerasi dari 26 file sumber.
- `supabase/README.md` memuat urutan migration #25 dan #26 serta tetap memperingatkan bahwa snapshot hanya untuk database kosong.
- Migration #26 adalah upgrade aditif untuk database yang sudah pernah menjalankan migration saved order #25. Tidak ada drop tabel/kolom atau perubahan data destruktif.

### Bukti pengujian

- Fresh generator: database kosong berhasil dibangun; 25 tabel publik dan 58 fungsi publik ditemukan.
- Pemeriksaan pemakaian aplikasi: 38 RPC dan 23 konstanta tabel yang digunakan `lib/` tersedia.
- Metadata `saved_orders`: RLS enabled, RLS forced, dan policy SELECT tersedia.
- Smoke fresh snapshot: transaksi biasa, checkout saved order + retry, ledger stok, dan shift aktif berhasil.

Snapshot tidak pernah dijalankan pada database pengguna atau database berisi data.

## 3. Registrasi Phase 1

Status: **Aman**.

- `lib/screens/auth/register_screen.dart` memiliki field Nama Lengkap, Email, Kata Sandi, dan Konfirmasi Kata Sandi.
- Konfirmasi harus sama dan kata sandi minimal delapan karakter.
- `AuthNotifier.signUp` meneruskan `fullName`; `AuthService.signUp` menyimpannya sebagai metadata `full_name`.
- `lib/features/business_onboarding/screens/business_profile_screen.dart` menangani nama usaha setelah autentikasi.
- `test/layout/auth_forms_test.dart` memastikan label `Nama Lengkap / Usaha` tidak muncul dan validasi mismatch tetap bekerja.

Tidak ada perubahan alur atau kebijakan autentikasi pada verifikasi ini.

## 4. Dashboard stok menipis

Status: **Diperbaiki**.

- `Product.isLowStock` sekarang mensyaratkan `isActive`, `trackStock`, bukan produk jasa, dan `currentStock <= minStock`.
- `TabletLowStockCard` dan indikator header memakai getter domain yang sama.
- Kartu menampilkan `minStock` dan `unit` produk aktual, bukan teks hard-coded 10 unit.
- Test domain mencakup batas sama dengan minimum, di atas minimum, produk jasa, dan produk nonaktif.

## 5. UI, shift, KPI, dan responsivitas

### Printer

Status: **Diperbaiki**.

- Settings dan header hanya menampilkan `Tersimpan` bila nama printer tersimpan.
- Tidak ada label `Siap` atau `Terhubung` berdasarkan konfigurasi saja.
- `ReceiptBluetoothPrinter` tetap memeriksa `bluetooth.isConnected` ketika benar-benar mencetak.

### Shift dan KPI

Status: **Diperbaiki**.

- `activeShiftProvider` mengambil data dari RPC `get_active_cash_shift`.
- Layar shift mengambil ringkasan dari `get_cash_shift_summary`; kalkulasi server diuji pada suite Phase 2.
- Header/banner membedakan loading, error, tutup, dan aktif.
- KPI kas laci memakai `CashShift.computedExpectedCash` dari response server.
- Penjualan hari ini dan grafik memakai RPC agregat server; state error/loading ditampilkan sebagai belum tersedia, bukan angka nol yang diklaim live.

### Responsivitas

Status layar Phase 3: **Aman**.

Test `phase3_responsive_test.dart` mencakup:

- 360x800, 390x844, 430x932;
- 600x960, 800x1280, 1280x800;
- text scale dashboard 1.0, 1.3, 1.6;
- layout POS mobile/tablet;
- Settings dan Report pada semua viewport;
- label printer jujur, KPI kas shift aktual, dan ambang `min_stock` aktual.

Catatan: full regression masih mencetak overflow dari Rekap Kas dan Attendance pada mode ponsel dengan data/font tiruan. Test legacy secara eksplisit membuang exception itu. Karena perbaikannya berada di luar layar Phase 3 dan berpotensi melebar, masalah tersebut tidak direfactor pada audit ini; lakukan manual QA 360/390 px dengan nominal panjang sebelum rilis.

## 6. Hasil verifikasi otomatis

Perintah dan hasil terakhir:

```text
flutter analyze
No issues found

flutter test
213 tests passed

cd supabase/tests && npm.cmd test
75 tests passed (Phase 1, Phase 2, Phase 3)

node build_fresh_setup.mjs
PASS — snapshot database kosong, seluruh tabel/RPC aplikasi tersedia

node smoke_fresh_setup.mjs
PASS — sale, saved-order retry, ledger, stok, shift
```

## 7. Langkah manual yang masih wajib

1. Terapkan migration #26 pada project Supabase staging yang sudah memiliki migration #25; jangan jalankan `complete_fresh_setup.sql` pada database tersebut.
2. Buka saved order yang sama pada dua perangkat/sesi nyata, tekan bayar hampir bersamaan, dan pastikan hanya satu perangkat sukses serta satu mendapat conflict.
3. Simulasikan koneksi putus setelah server commit lalu retry dari perangkat yang sama; pastikan invoice/transaction ID tetap sama.
4. Uji role kasir dari dua toko pada project Supabase hosted untuk menegaskan enforcement RLS/PostgREST nyata.
5. Uji printer Bluetooth fisik: konfigurasi tersimpan, perangkat mati, koneksi aktif, disconnect, dan retry print.
6. Manual QA Rekap Kas dan Attendance pada 360/390 px dengan text scaling besar dan nominal panjang.

Tidak ada klaim bahwa Supabase hosted, race dua koneksi jaringan nyata, atau printer fisik telah diuji dalam verifikasi otomatis ini.
