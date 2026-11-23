# Fitur Rekap Kas

Pencatatan pengeluaran operasional dan ringkasan kas harian (Pemasukan POS − Pengeluaran = Laba Bersih) untuk aplikasi Flutter Etoong POS dengan backend Supabase.

## Fitur Utama
1. **Catat Pengeluaran**: Tambah pengeluaran harian per kategori (Belanja, Lain-lain, dll).
2. **Ringkasan Harian**: Pemasukan (subtotal tanpa pajak), pajak, pengeluaran, dan laba bersih per hari.
3. **Navigasi Tanggal**: Lihat ringkasan hari sebelumnya; hanya hari ini yang bisa diedit.
4. **Riwayat**: Daftar ringkasan 30 hari terakhir.
5. **Hapus Pengeluaran**: Hanya untuk pengeluaran hari ini dan butuh izin `expenses.manage`.
6. **Kelola Kategori**: Tambah dan hapus kategori pengeluaran (izin `expenses.manage`).

## Struktur Folder

```
lib/features/rekap_kas/
├── models/
│   ├── expense_category.dart  # Model kategori pengeluaran
│   ├── daily_expense.dart     # Model pencatatan pengeluaran
│   └── daily_summary.dart     # Model ringkasan harian (income, tax, expenses, net)
├── repositories/
│   └── rekap_kas_repository.dart  # Baca expense_categories dan daily_expenses; RPC get_financial_day_summary, get_daily_summaries, record_expense_v1, delete_expense_v1, create/delete_expense_category_v1
├── providers/
│   └── rekap_kas_providers.dart   # State management Riverpod 3.x (Notifier & FutureProvider.family)
├── screens/
│   ├── rekap_kas_screen.dart      # Halaman utama (ringkasan + daftar pengeluaran + navigasi tanggal)
│   ├── add_expense_screen.dart    # Form tambah pengeluaran
│   ├── manage_categories_screen.dart # Kelola kategori pengeluaran
│   └── riwayat_screen.dart        # Layar riwayat rekap kas (30 hari terakhir)
└── README.md
```

## Routes

| Path                | Screen             | Keterangan                        |
|---------------------|--------------------|------------------------------------|
| `/rekap-kas`        | RekapKasScreen     | Halaman utama rekap kas            |
| `/rekap-kas/tambah` | AddExpenseScreen    | Form catat pengeluaran baru        |
| `/rekap-kas/riwayat`| RiwayatScreen      | Riwayat ringkasan 30 hari terakhir |
| `/rekap-kas/kategori`| ManageCategoriesScreen | Kelola kategori (izin `expenses.manage`) |

## Alur Pengguna
1. Buka menu **Rekap Kas** dari drawer.
2. Tampil ringkasan hari ini: pemasukan, pajak, pengeluaran, laba bersih.
3. Tekan **+ Catat Pengeluaran** → pilih kategori → isi nominal → Simpan.
4. Navigasi `◀ ▶` untuk lihat hari sebelumnya (read-only).
5. Tekan **Riwayat** → daftar 30 hari terakhir; ketuk salah satu hari untuk membuka ringkasannya.

## Catatan
- Kategori pengeluaran dikelola dari aplikasi di `/rekap-kas/kategori` (RPC `create_expense_category_v1` dan `delete_expense_category_v1`).
- Ringkasan harian berasal dari RPC server `get_financial_day_summary` (financial ledger). Angka uang tidak dihitung ulang di klien.
- Semua perhitungan tanggal menggunakan `DateRange.nowJakarta()` (UTC+7).
- Logging menggunakan `AppLogger` (tersentralisasi di `lib/utils/app_logger.dart`).
