# Fitur Kalkulasi Harian (Rekap Kas)

## 📋 Deskripsi
Fitur pencatatan pengeluaran operasional dan kalkulasi ringkasan harian (Pemasukan POS - Pengeluaran = Laba Bersih) untuk aplikasi Flutter Kopras POS dengan backend Supabase.

Fitur ini didesain sesuai spesifikasi `expenses.md`:
1. **Catat Pengeluaran**: Input cepat dengan kategori dan format nominal ribuan otomatis.
2. **Kalkulasi Otomatis**:
   - `Pemasukan` = SUM transaksi POS hari ini (otomatis dari tabel `transactions`)
   - `Pengeluaran` = SUM pengeluaran yang dicatat hari ini (`daily_expenses`)
   - `Laba Bersih` = `Pemasukan` - `Pengeluaran` (hijau jika $\ge 0$, merah jika $< 0$)
3. **Locking Otomatis**: Hari kemarin otomatis terkunci (read-only) tanpa tombol closing manual. Hanya data hari ini yang bisa ditambah atau dihapus.

---

## 📁 Struktur Kode

```
lib/features/kalkulasi/
├── models/
│   ├── expense_category.dart  # Model kategori pengeluaran (id, name, icon, is_default)
│   ├── daily_expense.dart     # Model pengeluaran harian
│   └── daily_summary.dart     # Model ringkasan harian (income, expense, net profit, lock state)
├── repositories/
│   └── kalkulasi_repository.dart # Query Supabase transactions & daily_expenses + lock validation
├── providers/
│   └── kalkulasi_providers.dart  # State management Riverpod 3.x (Notifier & FutureProvider.family)
├── screens/
│   ├── kalkulasi_screen.dart     # Halaman utama (ringkasan + daftar pengeluaran + navigasi tanggal)
│   ├── add_expense_screen.dart   # Form input pengeluaran sederhana
│   └── riwayat_screen.dart       # Layar riwayat kalkulasi (30 hari terakhir)
└── README.md
```

---

## 🧭 Rute & Navigasi

- `/kalkulasi` → `KalkulasiScreen` (Halaman utama)
- `/kalkulasi/tambah` → `AddExpenseScreen` (Form tambah pengeluaran)
- `/kalkulasi/riwayat` → `RiwayatScreen` (Daftar ringkasan 30 hari terakhir)
- Terintegrasi di Sidebar Navigation (`AppDrawer` & Hamburger Menu).

---

## 🔒 Aturan Bisnis & Validasi

1. **Locking Rule**:
   - `isToday == true`: Tombol Tambah Pengeluaran aktif, item pengeluaran dapat di-swipe untuk hapus.
   - `isLocked == true`: Mode read-only, tombol tambah dan opsi hapus disembunyikan, badge status "Terkunci" ditampilkan.
2. **Validasi Repository**:
   - `addExpense`: Hanya diizinkan untuk hari ini (`DateTime.now()`).
   - `deleteExpense`: Hanya diizinkan jika tanggal pengeluaran adalah hari ini.
3. **Navigasi Tanggal**:
   - Navigasi mundur (`<`) dapat melihat hari-hari sebelumnya (dalam status terkunci).
   - Navigasi maju (`>`) dinonaktifkan jika sudah mencapai hari ini (tidak bisa membuka hari esok).
4. **Riwayat Interaktif**:
   - Mengetuk salah satu hari di `RiwayatScreen` akan membuka data hari tersebut di `KalkulasiScreen` dalam mode read-only.
