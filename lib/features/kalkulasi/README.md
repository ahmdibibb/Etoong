# Fitur Kalkulasi Harian - Implementasi

## 📋 Deskripsi
Fitur untuk mencatat pengeluaran harian dan menghitung laba bersih (pemasukan - pengeluaran) untuk membantu pemilik warung dalam closingan harian.

## ✅ Status Implementasi

### 1. Model Classes ✅
- ✅ `ExpenseCategory` - Model kategori pengeluaran
- ✅ `DailyExpense` - Model pengeluaran harian
- ✅ `DailySummary` - Model ringkasan harian

### 2. Database Migration ✅
- ✅ `create_kalkulasi_tables.sql` - Tabel expense_categories & daily_expenses
- ⚠️ **PERLU DIJALANKAN**: Jalankan migration di Supabase Dashboard

### 3. Repository ✅
- ✅ `KalkulasiRepository` - CRUD expense & query summary

### 4. Providers ✅
- ✅ `expenseCategoriesProvider` - Kategori pengeluaran (cached)
- ✅ `todayExpensesProvider` - Pengeluaran hari ini (reactive)
- ✅ `dailySummaryProvider` - Ringkasan harian dengan parameter tanggal

### 5. Widgets ✅
- ✅ `SummaryCard` - Card ringkasan keuangan harian
- ✅ `ExpenseListTile` - Item pengeluaran dengan swipe-to-delete
- ✅ `CategoryGrid` - Grid kategori untuk dipilih

### 6. Screens ✅
- ✅ `KalkulasiScreen` - Layar ringkasan harian (closingan)
- ✅ `AddExpenseScreen` - Form input pengeluaran cepat
- ✅ `KalkulasiHistoryScreen` - Riwayat & grafik

### 7. Navigasi ✅
- ✅ Route `/kalkulasi` ditambahkan ke GoRouter
- ✅ Route `/kalkulasi/tambah` untuk form input
- ✅ Route `/kalkulasi/riwayat` untuk riwayat
- ✅ Menu "Kalkulasi" ditambahkan ke bottom navigation

### 8. Localization ✅
- ✅ Locale Indonesia (id_ID) ditambahkan ke MaterialApp

## 🚀 Cara Menjalankan

### Langkah 1: Jalankan Database Migration
1. Buka Supabase Dashboard: https://supabase.com/dashboard
2. Pilih project Anda
3. Buka menu **SQL Editor**
4. Buka file `supabase/migrations/create_kalkulasi_tables.sql`
5. Copy semua isi file tersebut
6. Paste di SQL Editor Supabase
7. Klik **Run** untuk menjalankan migration
8. Verifikasi: Buka **Table Editor**, pastikan tabel `expense_categories` dan `daily_expenses` sudah ada

### Langkah 2: Build & Run Flutter App
```bash
# Dari folder root project (d:\kopras)
flutter pub get
flutter run
```

### Langkah 3: Testing Fitur
1. **Login** ke aplikasi
2. Klik tab **Kalkulasi** di bottom navigation
3. Klik tombol **+ Tambah Pengeluaran**
4. Pilih kategori (Belanja atau Lain-lain)
5. Masukkan nominal (contoh: 50000)
6. Masukkan catatan (opsional)
7. Klik **Simpan Pengeluaran**
8. Pengeluaran akan muncul di daftar
9. Kembali ke tab **Kalkulasi** untuk melihat ringkasan
10. Klik icon **Riwayat** (history) untuk melihat grafik

## 📁 Struktur Folder

```
lib/features/kalkulasi/
├── models/
│   ├── expense_category.dart      ✅
│   ├── daily_expense.dart          ✅
│   └── daily_summary.dart          ✅
├── repositories/
│   └── kalkulasi_repository.dart   ✅
├── providers/
│   └── kalkulasi_providers.dart    ✅
├── screens/
│   ├── kalkulasi_screen.dart       ✅ (ringkasan harian)
│   ├── add_expense_screen.dart     ✅ (input pengeluaran)
│   └── kalkulasi_history_screen.dart ✅ (riwayat & grafik)
├── widgets/
│   ├── summary_card.dart           ✅
│   ├── expense_list_tile.dart      ✅
│   └── category_grid.dart          ✅
└── README.md                       ✅
```

## 🎨 Fitur Utama

### 1. Input Pengeluaran Cepat
- Grid kategori dengan icon emoji
- Input nominal dengan format titik pemisah ribuan otomatis
- Field catatan opsional
- Daftar pengeluaran hari ini di bawah form
- Swipe-to-delete dengan konfirmasi

### 2. Ringkasan Harian (Closingan)
- Total pemasukan dari transaksi POS hari ini
- Total pengeluaran dari daily_expenses
- Laba bersih (hijau jika profit, merah jika rugi)
- Rincian pengeluaran per kategori (expandable)
- Date picker untuk melihat hari lain

### 3. Riwayat & Analitik
- Grafik bar 7 hari terakhir
- List ringkasan per hari
- Filter: Minggu Ini / Bulan Ini / Pilih Bulan

## 🔧 Dependencies Yang Digunakan
- `flutter_riverpod` - State management
- `go_router` - Navigation
- `supabase_flutter` - Backend & Database
- `intl` - Format angka & tanggal (sudah ada)
- `fl_chart` - Grafik (sudah ada)

## ⚠️ Catatan Penting

### RLS (Row Level Security)
- Setiap user hanya bisa melihat **pengeluaran miliknya sendiri**
- Kategori bisa dilihat semua user
- User ID diambil dari `auth.uid()` Supabase

### Format Data
- Nominal: Integer (dalam Rupiah, tanpa desimal)
- Tanggal: DATE format `YYYY-MM-DD`
- Zona waktu: Semua timestamp di-convert ke lokal

### Optimisasi
- Provider `expenseCategoriesProvider` di-cache karena jarang berubah
- `todayExpensesProvider` reactive, auto-refresh setelah add/update/delete
- `dailySummaryProvider` family provider, bisa query tanggal berbeda secara paralel

## 🐛 Troubleshooting

### Migration Error
**Problem**: Error saat run migration SQL
**Solution**: 
- Pastikan koneksi internet stabil
- Cek apakah tabel sudah ada sebelumnya (gunakan `DROP TABLE IF EXISTS` jika perlu)
- Jalankan per section (buat tabel dulu, baru RLS, baru insert data)

### Data Tidak Muncul
**Problem**: Pengeluaran tidak muncul di list
**Solution**:
- Cek console log untuk error
- Pastikan user sudah login (ada `auth.uid()`)
- Verifikasi RLS policy dengan query manual di Supabase
- Cek created_by field terisi dengan user ID yang benar

### Format Angka Tidak Benar
**Problem**: Angka tidak pakai titik pemisah
**Solution**:
- Pastikan locale sudah diset ke `id_ID`
- Cek `ThousandsSeparatorInputFormatter` sudah diterapkan di TextField

### Chart Tidak Muncul
**Problem**: Grafik kosong atau error
**Solution**:
- Cek data summaries tidak kosong
- Pastikan `fl_chart` dependency sudah ter-install
- Lihat console log untuk error detail

## 📝 TODO / Fitur Lanjutan (Opsional)

- [ ] Export PDF laporan harian
- [ ] Tambah kategori custom (non-default)
- [ ] Edit kategori existing
- [ ] Filter pengeluaran per kategori di history
- [ ] Notifikasi reminder untuk closingan
- [ ] Backup/restore data pengeluaran
- [ ] Export Excel untuk laporan bulanan
- [ ] Prediksi pengeluaran berdasarkan rata-rata

## 📞 Support
Jika ada kendala, cek:
1. Console log (`dart:developer` log)
2. Supabase Dashboard > Logs
3. Network tab di DevTools

---
**Dibuat**: 13 Oktober 2026  
**Developer**: Kiro AI Assistant
