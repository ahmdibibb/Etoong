# Setup Fitur Stok Opname

## Langkah 1: Jalankan Database Migration

Buka Supabase SQL Editor dan jalankan migration berikut:

```bash
# File lokasi:
supabase/migrations/create_stock_opname_tables.sql
```

Atau copy-paste isi file tersebut ke SQL Editor Supabase, lalu klik **RUN**.

Migration ini akan:
- ✅ Membuat tabel `stock_opname_sessions`
- ✅ Membuat tabel `stock_opname_items` dengan generated column `discrepancy`
- ✅ Membuat trigger auto-inject `store_id`
- ✅ Setup Row Level Security (RLS) policies
- ✅ Membuat RPC function `start_stock_opname_session()`
- ✅ Membuat RPC function `finalize_stock_opname()`

## Langkah 2: Verifikasi Database

Setelah migration berhasil, cek di Supabase Table Editor:

1. **Tables**:
   - `stock_opname_sessions` harus muncul
   - `stock_opname_items` harus muncul

2. **Functions**:
   - `start_stock_opname_session`
   - `finalize_stock_opname`

3. **Policies**:
   - Setiap tabel memiliki 4 policies (SELECT, INSERT, UPDATE, DELETE)
   - Semua policies menggunakan `current_store_id()`

## Langkah 3: Test Fitur

### 3.1 Test Buat Sesi
1. Buka aplikasi
2. Buka menu "Stok Opname"
3. Klik tombol "Sesi Baru"
4. Isi catatan (opsional)
5. Klik "Buat Sesi"
6. Sesi baru akan muncul dengan status "Draft"

### 3.2 Test Mulai Sesi
1. Buka sesi yang berstatus "Draft"
2. Klik tombol "Mulai Sesi"
3. Konfirmasi
4. Status akan berubah ke "Berlangsung"
5. Semua produk aktif akan ter-snapshot

### 3.3 Test Input Hitungan
1. Pada detail sesi, lihat daftar produk
2. Input jumlah fisik di field "Jumlah Fisik"
3. Tekan Enter atau klik icon Save
4. Badge selisih akan muncul:
   - 🟢 Hijau jika sesuai
   - 🟡 Kuning jika kelebihan
   - 🔴 Merah jika kekurangan

### 3.4 Test Filter & Search
1. Gunakan filter: "Belum Dihitung", "Sudah Dihitung", "Ada Selisih"
2. Coba search produk by nama
3. Hasil harus ter-filter sesuai

### 3.5 Test Review & Finalisasi
1. Setelah semua produk dihitung, klik "Review & Finalisasi"
2. Lihat ringkasan selisih
3. Toggle "Hanya Selisih" / "Semua"
4. Klik "Finalisasi Stok Opname"
5. Konfirmasi (WARNING: tidak bisa dibatalkan)
6. Status berubah ke "Selesai"
7. **Cek tabel `products`**: `current_stock` harus sama dengan `physical_count`

## Langkah 4: Verifikasi Stok Produk

Setelah finalisasi, cek bahwa stok produk sudah terupdate:

```sql
-- Query untuk cek stok sebelum vs sesudah
SELECT 
  p.name,
  i.system_stock AS stok_sebelum,
  i.physical_count AS hitungan_fisik,
  p.current_stock AS stok_sekarang,
  i.discrepancy AS selisih
FROM stock_opname_items i
JOIN products p ON p.id = i.product_id
WHERE i.session_id = 'YOUR_SESSION_ID'
  AND i.physical_count IS NOT NULL
ORDER BY i.discrepancy DESC;
```

Kolom `stok_sekarang` (p.current_stock) harus sama dengan `hitungan_fisik` (i.physical_count).

## Troubleshooting

### Error: "Toko tidak ditemukan"
- Pastikan user sudah login
- Pastikan `profiles.store_id` ter-isi
- Cek function `current_store_id()` mengembalikan UUID valid

### Error: "Sesi tidak ditemukan"
- Cek RLS policies: pastikan user bisa akses session tokonya sendiri
- Cek `session.store_id` sama dengan `current_store_id()`

### Error: "Stok tidak cukup"
- Ini bukan error dari stok opname
- Error ini dari RPC `create_transaction_with_items`
- Stok opname **tidak** ter-affect oleh setting inventory (selalu bisa dijalankan)

### Produk tidak muncul saat start session
- Pastikan ada produk aktif di toko
- Cek query:
  ```sql
  SELECT * FROM products WHERE store_id = current_store_id();
  ```
- Jika kosong, buat produk terlebih dahulu

### Finalisasi tidak update stok
- Cek RPC `finalize_stock_opname` berhasil dijalankan
- Cek item yang `physical_count IS NOT NULL` (hanya yang dihitung akan diupdate)
- Cek permission: SECURITY DEFINER pada function memungkinkan bypass RLS

## Catatan Penting

### Override Absolut
Finalisasi menggunakan **override absolut**, bukan penambahan/pengurangan:
```sql
UPDATE products 
SET current_stock = physical_count
```

Ini berarti stok sistem akan **diganti sepenuhnya** dengan hitungan fisik, apapun yang terjadi sebelumnya (termasuk penjualan selama opname berlangsung).

### Penjualan Selama Opname
Jika ada penjualan selama opname berlangsung:
- Stok sistem akan berkurang (karena penjualan)
- Tapi `system_stock` di `stock_opname_items` tetap (snapshot saat start)
- Saat finalisasi, stok akan di-override ke `physical_count`
- Ini **benar** karena `physical_count` adalah realita fisik terkini

### Tidak Bisa Dibatalkan
Setelah finalisasi:
- Status berubah ke `completed`
- Stok produk sudah terupdate
- **TIDAK BISA** di-revert otomatis
- Jika salah, harus buat sesi baru atau update manual

### Relasi dengan Void Transaksi
Void transaksi mengembalikan stok (jika `inventory_enabled` aktif). Stok Opname akan meng-override apapun perubahan sebelumnya, jadi:
1. Void transaksi → stok naik
2. Stok opname finalisasi → stok di-override ke hitungan fisik
3. Hasil: stok = hitungan fisik (benar)

## File yang Dibuat

### Models
- `lib/models/stock_opname_session.dart`
- `lib/models/stock_opname_item.dart`

### Services
- `lib/services/stock_opname_service.dart`

### Providers
- `lib/providers/stock_opname_provider.dart`

### Screens
- `lib/features/stock_opname/screens/stock_opname_list_screen.dart`
- `lib/features/stock_opname/screens/stock_opname_detail_screen.dart`
- `lib/features/stock_opname/screens/stock_opname_review_screen.dart`

### Configuration
- `lib/config/supabase_tables.dart` (updated)
- `lib/config/app_router.dart` (updated)
- `lib/widgets/app_drawer.dart` (updated)

### Database
- `supabase/migrations/create_stock_opname_tables.sql`

### Documentation
- `lib/features/stock_opname/README.md`
- `STOCK_OPNAME_SETUP.md` (this file)

## Dependencies

Tidak ada dependency baru yang perlu ditambahkan. Fitur ini menggunakan:
- ✅ `flutter_riverpod` (sudah ada)
- ✅ `go_router` (sudah ada)
- ✅ `intl` (sudah ada)
- ✅ `supabase_flutter` (sudah ada)

## Selesai!

Fitur Stok Opname sudah siap digunakan. Untuk panduan penggunaan, lihat `lib/features/stock_opname/README.md`.
