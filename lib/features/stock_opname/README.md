# Fitur Stok Opname

Fitur rekonsiliasi stok berkala untuk mencocokkan stok fisik dengan sistem.

## Struktur File

```
lib/features/stock_opname/
├── screens/
│   ├── stock_opname_list_screen.dart      # Daftar sesi opname
│   ├── stock_opname_detail_screen.dart    # Input hitungan fisik
│   └── stock_opname_review_screen.dart    # Review & finalisasi
└── README.md

lib/models/
├── stock_opname_session.dart              # Model sesi
└── stock_opname_item.dart                 # Model item

lib/services/
└── stock_opname_service.dart              # Service layer

lib/providers/
└── stock_opname_provider.dart             # Riverpod providers

supabase/archive/legacy_sql/
└── create_stock_opname_tables.sql         # Baseline legacy (TIDAK dijalankan ulang oleh CLI)
```

## Alur Penggunaan

### 1. Buat Sesi Baru
- Pemilik toko membuat sesi baru
- Bisa menambahkan catatan (opsional)
- Status: `draft`

### 2. Mulai Sesi
- Klik tombol "Mulai Sesi"
- Sistem akan snapshot semua produk aktif dan stok saat ini
- Status berubah: `draft` → `in_progress`

### 3. Input Hitungan Fisik
- Petugas menghitung stok fisik per produk
- Input jumlah fisik ke form
- Sistem otomatis hitung selisih
- Progress tersimpan otomatis (bisa ditinggal dan lanjut kemudian)

### 4. Review & Finalisasi
- Setelah semua produk dihitung, masuk ke review
- Tampilan ringkasan selisih
- Bisa filter: hanya yang ada selisih / semua
- Konfirmasi finalisasi

### 5. Finalisasi
- Sistem akan **override** `current_stock` produk ke `physical_count`
- Ini adalah update absolut, bukan delta
- Status berubah: `in_progress` → `completed`
- **TIDAK BISA DIBATALKAN**

## Status Sesi

- `draft`: Sesi baru dibuat, belum dimulai
- `in_progress`: Sedang proses input hitungan
- `completed`: Selesai dan stok sudah diupdate
- `cancelled`: Dibatalkan

## Fitur Penting

### Snapshot Stok
Saat sesi dimulai, sistem mengambil snapshot stok **saat ini** dari semua produk aktif. Ini memastikan:
- Stok yang dilihat konsisten selama proses opname
- Jika ada penjualan selama opname berlangsung, tidak masalah karena finalisasi akan override ke hitungan fisik

### Override Absolut
Finalisasi menggunakan **override absolut**, bukan penambahan/pengurangan:
```sql
UPDATE products 
SET current_stock = physical_count 
WHERE id = product_id
```

Ini berarti:
- Stok sistem akan diganti sepenuhnya dengan hitungan fisik
- Lebih aman karena mencerminkan realita fisik
- Penjualan yang terjadi selama opname akan ter-adjust otomatis

### Filter & Search
- Filter status: Belum Dihitung, Sudah Dihitung, Ada Selisih, Semua
- Search produk by nama
- Progress bar realtime

### Badge Selisih
- 🟢 Hijau: Sesuai (selisih = 0)
- 🟡 Kuning: Kelebihan (selisih positif)
- 🔴 Merah: Kekurangan (selisih negatif)

## Database Schema

### Table: stock_opname_sessions
- `id`: UUID primary key
- `store_id`: UUID, relasi ke stores
- `session_date`: DATE, tanggal sesi
- `status`: TEXT, enum (draft, in_progress, completed, cancelled)
- `notes`: TEXT, catatan sesi
- `created_by`: UUID, pembuat sesi
- `started_at`, `completed_at`, `cancelled_at`: TIMESTAMPTZ

### Table: stock_opname_items
- `id`: UUID primary key
- `session_id`: UUID, relasi ke stock_opname_sessions
- `product_id`: UUID, relasi ke products
- `product_name`: TEXT, snapshot nama produk
- `system_stock`: INTEGER, snapshot stok sistem saat sesi dimulai
- `physical_count`: INTEGER, hasil hitungan fisik (NULL = belum dihitung)
- `discrepancy`: INTEGER GENERATED, selisih (physical_count - system_stock)
- `notes`: TEXT, catatan per item
- `counted_at`, `counted_by`: TIMESTAMPTZ & UUID

### RPC Functions
- `start_stock_opname_session(session_id)`: Snapshot produk ke items
- `finalize_stock_opname(session_id)`: Override stok produk

## Security (RLS)

Semua tabel menggunakan Row Level Security:
- Hanya bisa akses data toko sendiri
- Isolasi menggunakan `store_id = current_store_id()`
- Trigger otomatis inject `store_id` saat insert

## Integrasi dengan Sistem Stok

Stok Opname adalah bagian dari sistem inventory yang lebih besar:

1. **Penjualan**: Mengurangi `current_stock` otomatis
2. **Void Transaksi**: Mengembalikan `current_stock`
3. **Stok Opname**: Override `current_stock` ke hitungan fisik

Setting `stores.inventory_enabled` dan `products.track_stock` mengontrol:
- Apakah stok dilacak
- Apakah penjualan memotong stok
- Apakah void mengembalikan stok

Stok Opname **tidak melihat** setting ini — selalu bisa dijalankan untuk rekonsiliasi.
