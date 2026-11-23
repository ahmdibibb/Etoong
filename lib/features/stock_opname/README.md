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

### 5. Posting
- Server memposting **selisih** per item (`physical_count - expected_at_count`) lewat `post_stock_opname`.
- Saldo stok bertambah atau berkurang sebesar selisih itu. Stok tidak ditimpa dengan nilai absolut.
- Setiap selisih tercatat sebagai `stock_movements` dengan kunci idempotensi per item, sehingga posting ulang tidak menggandakan penyesuaian.
- Status berubah menjadi `posted`.
- **TIDAK BISA DIBATALKAN**; koreksi dilakukan lewat penyesuaian baru.

## Status Sesi

Nilai yang diizinkan constraint `stock_opname_sessions_status_check`:
`draft`, `counting`, `in_progress`, `review`, `recount`, `awaiting_approval`, `posted`, `completed`, `cancelled`.

- `draft`: Sesi baru dibuat, belum dimulai
- `counting` / `in_progress`: Sedang proses input hitungan
- `review`, `recount`, `awaiting_approval`: Tahap tinjauan, hitung ulang, dan persetujuan
- `posted`: Selisih sudah diposting ke stok (`completed` adalah nilai lama dengan arti yang sama)
- `cancelled`: Dibatalkan

Aturan transisi dan izin per langkah ada di migration `supabase/migrations/20261103000500_phase2_05_stock_opname.sql`.

## Fitur Penting

### Snapshot Stok
Saat sesi dimulai, sistem mengambil snapshot stok **saat ini** dari semua produk aktif. Ini memastikan:
- Stok yang dilihat konsisten selama proses opname
- Selisih dihitung terhadap stok yang diharapkan saat item dihitung (`expected_at_count`), lalu hanya selisih itu yang diposting

### Posting Delta
Posting memakai **delta**, bukan penimpaan absolut (lihat `COMMENT ON FUNCTION public.post_stock_opname` di migration Phase 2.05):

```text
variance = physical_count - expected_at_count
saldo    = saldo + variance
```

Ini berarti:
- Riwayat stok tetap utuh di ledger `stock_movements` yang append-only
- Mutasi lain yang tercatat setelah item dihitung tidak terhapus oleh posting
- `finalize_stock_opname` hanya lapisan kompatibilitas yang meneruskan ke `post_stock_opname`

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
RPC yang dipanggil `lib/services/stock_opname_service.dart`:
- `create_stock_opname_session`, `start_stock_opname_session` (snapshot produk ke items)
- `record_opname_count`
- `submit_opname_for_approval`, `request_opname_recount`, `approve_opname`, `reject_opname`
- `post_stock_opname`: posting selisih (delta) ke stok
- `cancel_stock_opname_session`

`finalize_stock_opname(session_id)` masih ada di database sebagai lapisan kompatibilitas ke `post_stock_opname`; klien tidak memanggilnya.

## Security (RLS)

Semua tabel menggunakan Row Level Security:
- Hanya bisa akses data toko sendiri
- Isolasi menggunakan `store_id = current_store_id()`
- Trigger otomatis inject `store_id` saat insert

## Integrasi dengan Sistem Stok

Stok Opname adalah bagian dari sistem inventory yang lebih besar:

1. **Penjualan**: Mengurangi `current_stock` otomatis
2. **Void Transaksi**: Mengembalikan `current_stock`
3. **Stok Opname**: Memposting selisih hitungan fisik sebagai movement penyesuaian

Setting `stores.inventory_enabled` dan `products.track_stock` mengontrol:
- Apakah stok dilacak
- Apakah penjualan memotong stok
- Apakah void mengembalikan stok

Stok Opname **tidak melihat** setting ini — selalu bisa dijalankan untuk rekonsiliasi.
