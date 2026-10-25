Lakukan MAINTENANCE pada Flutter POS app "Kopras POS" (Supabase + Riverpod 3 + GoRouter 17) sebelum saya menambah fitur Stok Opname. Fitur Absensi dan Rekap Kas sudah ada dan berjalan; tugas ini memperbaiki fondasinya, BUKAN menambah fitur.

## ATURAN UTAMA
1. Jangan ubah logika bisnis atau tampilan yang sudah berjalan, kecuali yang disebut eksplisit di bawah.
2. Jangan edit atau hapus file SQL lama di supabase/migrations. Semua perubahan database = file migration BARU yang bisa dijalankan ulang dengan aman (IF NOT EXISTS / DROP ... IF EXISTS).
3. Kerjakan per LANGKAH, jalankan `flutter analyze` setelah tiap langkah, lalu BERHENTI dan tunggu konfirmasi saya.
4. Jika ada hal yang ambigu atau berisiko merusak data, tanya dulu.
5. Rupiah selalu `int`. Jangan pernah menaruh kredensial di kode.

## LANGKAH 0 — Baseline
- Jalankan `flutter pub get`, `flutter analyze`, dan `dart format --set-exit-if-changed lib` (jangan format ulang, cukup laporkan).
- Laporkan jumlah error/warning/info SEBELUM perubahan apa pun.
- Cek file yang tidak diimport siapa pun dan import yang tidak terpakai.

## LANGKAH 1 — Migration Absensi (supabase/migrations/create_attendance_tables.sql)
Tabel employees dan attendance_records dipakai kode tetapi tidak punya SQL di repo. Buat satu file migration idempotent yang:
- `CREATE TABLE IF NOT EXISTS public.employees` (id, name, pin_hash TEXT, is_active, store_id UUID REFERENCES public.stores(id), created_at).
- `CREATE TABLE IF NOT EXISTS public.attendance_records` (id, employee_id REFERENCES employees ON DELETE CASCADE, store_id, clock_in TIMESTAMPTZ NOT NULL DEFAULT now(), clock_out, notes, created_at).
- Jika tabel sudah ada di database saya: `ALTER TABLE ... ADD COLUMN IF NOT EXISTS store_id`, lalu backfill store_id dari `profiles.store_id` pemilik (tanya saya dulu kalau backfill tidak bisa ditentukan otomatis).
- Pasang trigger `set_store_id_from_profile()` (sudah ada di add_tax_store_expense_guards.sql) pada kedua tabel.
- RLS: SELECT/INSERT/UPDATE hanya jika `store_id = public.current_store_id()`. Tidak ada policy DELETE untuk attendance_records.
- Unique index parsial: satu clock_in per karyawan per hari Jakarta, misalnya `UNIQUE (employee_id, ((clock_in AT TIME ZONE 'Asia/Jakarta')::date))`.
- Index: attendance_records(store_id, clock_in), employees(store_id).

## LANGKAH 2 — Keamanan PIN
- Aktifkan `pgcrypto`. Migration baru: ubah kolom `pin` menjadi `pin_hash` (hash lama dengan `crypt(pin, gen_salt('bf'))`), lalu hapus kolom plaintext setelah data berhasil dimigrasikan.
- Buat RPC SECURITY DEFINER (set search_path = public, REVOKE dari anon, GRANT ke authenticated):
  - `verify_employee_pin(p_employee_id uuid, p_pin text) returns boolean` — hanya untuk karyawan satu toko dengan pemanggil.
  - `set_employee_pin(p_employee_id uuid, p_pin text)` dan `create_employee(p_name text, p_pin text)`.
  - `employee_clock_in(p_employee_id uuid)` dan `employee_clock_out(p_record_id uuid)`: pakai `now()` dari server, idempoten (clock-in kedua di hari yang sama mengembalikan record yang ada, bukan error).
- Di Dart: hapus field `pin` dari model Employee dan dari toJson; semua `select()` pada employees harus menyebut kolom eksplisit (id, name, is_active, created_at). `verifyPin`, `clockIn`, `clockOut`, `addEmployee`, `updateEmployee` memanggil RPC di atas.
- Tambahkan pembatasan percobaan PIN salah di sisi UI (misalnya kunci 30 detik setelah 5 kali salah); jangan menyimpan PIN di state lebih lama dari yang perlu.
- `getTodayRecord`: ganti `maybeSingle()` dengan query yang aman terhadap hasil lebih dari satu baris (`limit(1)` + order clock_in desc).

## LANGKAH 3 — Perketat Kategori Pengeluaran (migration baru)
- DROP policy INSERT/UPDATE/DELETE pada expense_categories; sisakan SELECT untuk authenticated.
- Tambahkan `UNIQUE(name)`; bersihkan duplikat jika ada (jaga kategori yang sudah dipakai daily_expenses: pindahkan referensinya dulu, jangan hapus data).

## LANGKAH 4 — Zona Waktu Konsisten (Asia/Jakarta)
- Di `lib/utils/date_range.dart` buat satu sumber kebenaran untuk "sekarang di Jakarta" (UTC+7, tanpa package baru; Indonesia tidak memakai DST) dan pakai di: `isToday`, `toDateString`, `startOfDay`, `startOfNextDay`.
- Ganti semua `DateTime.now()` yang dipakai untuk menentukan "hari ini" di fitur absensi, rekap kas, dashboard, dan laporan agar lewat helper ini.
- Pastikan batas query transaksi/absensi harian cocok dengan hari Jakarta yang dipakai trigger `guard_expense_today`.
- Tambah unit test untuk kasus tengah malam (23:59 dan 00:01 Jakarta) dan perangkat dengan zona waktu berbeda.

## LANGKAH 5 — Rapikan Rekap Kas
- Pilih satu nama: `/rekap-kas`. Hapus route `/kalkulasi/*` di app_router.dart, `typedef KalkulasiRepository`, `kalkulasiRepositoryProvider`, dan perbarui `startsWith('/kalkulasi')` di app_drawer.dart. Cari dulu semua `context.push/go('/kalkulasi...')` agar tidak ada yang tertinggal.
- Perbarui `lib/features/rekap_kas/README.md` sesuai nama dan alur sekarang.
- Ganti `dart:developer` `dev.log` di rekap_kas_repository.dart dan rekap_kas_providers.dart dengan `AppLogger`.

## LANGKAH 6 — Konsolidasi SQL
- Jangan hapus apa pun. Buat folder `supabase/archive/` dan pindahkan file lama yang sudah digantikan (migration_atomic_transaction.sql, migration_data_isolation.sql, dan versi lama RPC).
- Buat `supabase/README.md`: urutan eksekusi migration yang benar untuk database baru, dan fungsi mana yang definisi AKTIF-nya ada di file mana (create_transaction_with_items, get_daily_summaries, void_transaction).
- Perbarui `supabase/schema.sql` menjadi snapshot lengkap kondisi terkini (profiles, stores, products, transactions, transaction_items, expense_categories, daily_expenses, employees, attendance_records, semua fungsi dan policy). Kalau tidak bisa disusun dari file yang ada dengan yakin, minta saya menjalankan `supabase db dump --schema public` dan tempel hasilnya.

## LANGKAH 7 — Test Minimum
Buat folder `test/` dengan unit test (tanpa koneksi Supabase) untuk:
- DateRange (helper Jakarta), `DailySummary` (laba bersih = pemasukan tanpa pajak dikurangi pengeluaran, bisa negatif, `isLocked`), model AttendanceRecord (`workDuration`, `isCheckedOut`), CurrencyFormatter.
- Pastikan `flutter test` hijau.

## LANGKAH 8 — Kualitas Kode (opsional, kerjakan terakhir, satu file per sesi)
- Warna: untuk 4 file dengan `Color(0x…)` terbanyak (tax_settings_screen, receipt_preview, receipt_display_edit_sheets, settings_screen), ganti dengan token AppColors/AppTheme. Untuk warna struk (receipt_preview) yang memang harus hitam-putih, biarkan dan beri komentar alasannya.
- Putuskan nasib `luxury_theme.dart`: tampilkan daftar siapa yang memakainya dan usulkan digabung ke AppTheme. Jangan menggabung tanpa persetujuan saya.
- Pecah file terbesar menjadi widget terpisah tanpa mengubah perilaku: manage_employees_screen.dart dan cart_screen.dart dulu. receipt_preview.dart dan tax_settings_screen.dart hanya jika langkah lain sudah selesai.

## LANGKAH 9 — Siapkan Stok Opname
Jangan bangun fitur Stok Opname. Lakukan persiapan berikut saja:

**Keputusan arsitektur (sudah ditetapkan): penjualan OTOMATIS mengurangi stok.**

Artinya:
- `products.current_stock` harus berkurang saat `create_transaction_with_items` selesai
- Void transaksi mengembalikan stok (tambah kembali)
- Stok Opname berfungsi sebagai koreksi/rekonsiliasi (override stok sistem → fisik)

Lakukan:
1. Tambahkan kolom `current_stock INTEGER NOT NULL DEFAULT 0` ke tabel `products` (SQL idempotent, gunakan `ALTER TABLE ... ADD COLUMN IF NOT EXISTS`)
2. Perbarui RPC `create_transaction_with_items`: setelah insert transaction_items, kurangi `current_stock` tiap produk sebesar `quantity` yang dijual — gunakan `UPDATE products SET current_stock = current_stock - qty WHERE id = product_id AND store_id = current_store_id()`. Tambahkan guard: jika stok hasil pengurangan < 0, raise exception `'stok tidak cukup untuk produk X'`
3. Buat RPC baru `void_transaction(p_transaction_id UUID)` yang: update status transaksi → 'voided', kembalikan stok (tambah kembali setiap item), gunakan transaksi atomik
4. Update model Dart `Product` — tambahkan field `currentStock`
5. Laporkan: apakah ada screen yang perlu menampilkan info stok rendah (peringatan saat stok < 5)?
   Jangan bangun screen tersebut — cukup laporkan dan tunggu konfirmasi.

## FORMAT LAPORAN PER LANGKAH
- File yang dibuat/diubah/dipindah (path lengkap)
- Hasil `flutter analyze` (sebelum → sesudah)
- Apa yang HARUS saya jalankan manual di Supabase SQL Editor, berurutan, dengan nama file
- Cara memverifikasi di aplikasi (3-5 langkah singkat)
- Risiko atau hal yang belum yakin

Mulai dari LANGKAH 0 dan 1. Berhenti setelah Langkah 1 dan tunggu konfirmasi saya.