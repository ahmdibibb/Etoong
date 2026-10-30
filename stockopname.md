Bantu saya mengembangkan fitur STOK OPNAME untuk Flutter POS app dengan backend Supabase.

## KONTEKS PROJECT
- Framework: Flutter (Cross-platform Android & iOS)
- Dart SDK: ^3.11.0
- Backend: Supabase (PostgreSQL)
- State management: Riverpod 3.x (AsyncNotifier / Notifier pattern)
- Routing: GoRouter 17.x dengan ShellRoute
- Tabel produk yang sudah ada: `products` (id, name, category [teks: Makanan/Minuman/Snack], price, description, created_by, store_id, created_at, updated_at, **current_stock** INTEGER)
- Semua tabel terisolasi per toko lewat `store_id` dan RLS `current_store_id()`; jangan kirim store_id dari Dart, trigger mengisinya otomatis
- **Arsitektur stok**: `current_stock` berkurang otomatis saat penjualan (dihandle RPC `create_transaction_with_items`). Void transaksi mengembalikan stok. Stok Opname berfungsi sebagai **koreksi/rekonsiliasi** — saat difinalisasi, stok sistem di-override ke hasil hitungan fisik
- Library yang sudah ada: `fl_chart`, `pdf`, `printing`, `blue_thermal_printer`

## DATABASE (belum dibuat di Supabase)
- `stock_opname_sessions` (id, session_date, created_by, status, notes, started_at, completed_at)
- `stock_opname_items` (id, session_id, product_id, product_name, system_stock, physical_count, discrepancy [generated], notes, counted_at, counted_by)

## ALUR BISNIS STOK OPNAME
> Catatan: stok berkurang otomatis saat penjualan. Opname bukan satu-satunya cara mengubah stok — ia berfungsi sebagai rekonsiliasi periodik.

1. Pemilik toko (user yang login) BUAT SESI BARU → sistem snapshot `current_stock` semua produk aktif ke session items
2. Petugas HITUNG FISIK stok per produk → input jumlah fisik (boleh bertahap, sesi bisa ditinggal)
3. Sistem tampilkan SELISIH otomatis (fisik - sistem = discrepancy, generated column)
4. Admin REVIEW selisih → bisa tambah catatan per item sebelum finalisasi
5. Pemilik FINALISASI → sistem **override** `current_stock` produk ke `physical_count` (bukan delta, tapi nilai absolut)
6. Generate LAPORAN selisih (total selisih, nilai kerugian/kelebihan, export PDF)

## FITUR YANG HARUS DIBANGUN

### A. Model & Repository
1. Buat `StockOpnameSession` model (fromJson/toJson)
2. Buat `StockOpnameItem` model (fromJson/toJson, termasuk relasi ke product)
3. Buat `StockOpnameRepository` dengan method:
   - `Future> getSessions({int limit = 20})`
   - `Future createSession({String? notes})`
   - `Future startSession(String sessionId)`
     → snapshot stok produk ke stock_opname_items
   - `Future> getSessionItems(String sessionId)`
   - `Future updatePhysicalCount(String itemId, int count, {String? notes})`
   - `Future finalizeSession(String sessionId)`
     → update current_stock di tabel products sesuai physical_count
   - `Future cancelSession(String sessionId)`
   - `Future> getSessionSummary(String sessionId)`

### B. Screen — Daftar Sesi Opname
- List semua sesi dengan status badge (Draft/Berlangsung/Selesai/Dibatalkan)
- Tampilkan: tanggal, pembuat, jumlah item, total selisih
- FAB untuk buat sesi baru
- Tap sesi → masuk ke detail sesi
- Filter berdasarkan status dan tanggal

### C. Screen — Detail Sesi & Input Hitungan
Layout harus EFISIEN untuk dipakai saat menghitung fisik di gudang:
- Header: info sesi (tanggal, status, progress X/Y produk sudah dihitung)
- Search bar: cari produk by nama atau SKU
- Filter: Semua | Belum Dihitung | Sudah Dihitung | Ada Selisih
- List produk dengan info:
  - Nama produk + SKU
  - Stok sistem (info saja, read-only)
  - Input field: jumlah fisik (number keyboard, mudah diakses)
  - Badge selisih: hijau (0), kuning (+), merah (-)
  - Icon status: belum diisi / sudah diisi
- Tombol simpan otomatis saat input berubah (debounce 500ms)
- Jika semua produk sudah dihitung → tampilkan tombol "Review & Finalisasi"

### D. Screen — Review & Finalisasi
- Summary: Total produk | Ada selisih | Nilai selisih (jika ada harga)
- List item yang HANYA ADA SELISIH (dengan filter toggle ke semua)
- Tiap item: nama, stok sistem, hitungan fisik, selisih, catatan
- Kolom catatan editable per item
- Tombol FINALISASI dengan konfirmasi dialog:
  "Setelah difinalisasi, stok sistem akan diperbarui mengikuti hitungan fisik. Proses ini tidak bisa dibatalkan. Lanjutkan?"
- Setelah finalisasi: tampilkan laporan ringkasan + opsi export

### E. Screen — Laporan Stok Opname
- Pilih sesi yang sudah selesai
- Tampilkan laporan: semua item dengan selisih, nilai kerugian/kelebihan
- Export ke PDF (gunakan library printing atau pdf yang sudah ada di project)

## DETAIL TEKNIS PENTING

### Snapshot Stok saat Sesi Dibuat
Saat `startSession()` dipanggil, ambil SEMUA produk aktif dan simpan:
```dart
// Pseudocode
final products = await getActiveProducts();
final items = products.map((p) => {
  'session_id': sessionId,
  'product_id': p.id,
  'system_stock': p.currentStock,  // snapshot stok SAAT INI
  'physical_count': null,           // belum dihitung
}).toList();
await supabase.from('stock_opname_items').insert(items);
```

### Finalisasi — Override Stok ke Hitungan Fisik
Finalisasi bersifat **atomik** — gunakan RPC Supabase agar update produk + update status sesi terjadi dalam satu transaksi:
```dart
// Panggil RPC finalize_stock_opname(p_session_id)
await supabase.rpc('finalize_stock_opname', params: {'p_session_id': sessionId});
```

SQL RPC yang harus dibuat:
```sql
CREATE OR REPLACE FUNCTION public.finalize_stock_opname(p_session_id UUID)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  -- Validasi: sesi harus milik toko yang sama dan status in_progress
  IF NOT EXISTS (
    SELECT 1 FROM public.stock_opname_sessions
    WHERE id = p_session_id AND store_id = public.current_store_id()
      AND status = 'in_progress'
  ) THEN
    RAISE EXCEPTION 'Sesi tidak ditemukan atau sudah selesai';
  END IF;

  -- Override stok produk ke hitungan fisik (hanya yang sudah dihitung)
  UPDATE public.products p
  SET current_stock = i.physical_count,
      updated_at = now()
  FROM public.stock_opname_items i
  WHERE i.session_id = p_session_id
    AND i.product_id = p.id
    AND i.physical_count IS NOT NULL;

  -- Tandai sesi selesai
  UPDATE public.stock_opname_sessions
  SET status = 'completed', completed_at = now()
  WHERE id = p_session_id;
END;
$$;
```

> ⚠️ Ini adalah **override absolut**, bukan delta. Jika penjualan terjadi selama sesi berlangsung, stok fisik yang dihitung sudah mencerminkan realita, jadi override tetap benar.

### UX untuk Input di Lapangan
- Input jumlah fisik harus bisa diakses dengan satu tangan
- Keyboard numerik harus muncul otomatis
- Auto-scroll ke item setelah mengisi, jika pakai barcode scanner — pastikan focus management benar
- Warna selisih: hijau (#27AE60) = oke, kuning (#F39C12) = kelebihan, merah (#E74C3C) = kekurangan

## ATURAN IMPLEMENTASI
1. Semua text/label dalam Bahasa Indonesia
2. Gunakan pattern error handling yang sudah ada di project
3. Loading state harus konsisten dengan komponen yang sudah ada
4. Format angka: gunakan titik sebagai pemisah ribuan (10.000, bukan 10,000)
5. Format tanggal: dd MMMM yyyy (misal: 12 Oktober 2026)
6. Simpan ke `lib/features/stock_opname/`

## URUTAN IMPLEMENTASI
Kerjakan berurutan, tunggu konfirmasi setiap bagian:
1. Model class (StockOpnameSession + StockOpnameItem)
2. Repository + Supabase service
3. Screen Daftar Sesi
4. Screen Detail Sesi + Input Hitungan
5. Screen Review & Finalisasi
6. Screen Laporan + Export
7. Integrasi ke navigasi utama

Berikan kode lengkap yang siap copy-paste untuk setiap file.