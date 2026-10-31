# Project Notes & Fixes History

This document consolidates all past fixes, database migrations, and UI/UX improvements.

---

## 1. Database Migration - Add Transfer Payment Method (README_MIGRATION.md)

### Masalah
Database constraint `transactions_payment_method_check` hanya menerima `'Cash'` dan `'EDC'`, sehingga payment method `'Transfer'` gagal dengan error:
```
PostgrestException(message: new row for relation "transactions" violates check constraint "transactions_payment_method_check", code: 23514)
```

### Solusi
Jalankan migration untuk menambahkan `'Transfer'` ke constraint:

#### Cara 1: Via Supabase Dashboard (Recommended)
1. Buka Supabase Dashboard → SQL Editor
2. Copy-paste isi file `supabase/migrations/add_transfer_payment_method.sql`
3. Klik "Run"

#### Cara 2: Via Supabase CLI
```bash
supabase db push
```

#### Migration SQL
```sql
-- Drop the old constraint
ALTER TABLE public.transactions 
DROP CONSTRAINT IF EXISTS transactions_payment_method_check;

-- Add new constraint with Transfer included
ALTER TABLE public.transactions 
ADD CONSTRAINT transactions_payment_method_check 
CHECK (payment_method IN ('Cash', 'EDC', 'Transfer'));
```

#### Verifikasi
Setelah migration, coba lakukan transaksi dengan metode Transfer. Seharusnya tidak ada error lagi.

---

## 2. Perbaikan Lengkap - Error Transfer & Popup Behavior (PERBAIKAN_LENGKAP.md)

### 🔴 Masalah 1: Error Transfer Payment Method
(Sudah dijelaskan di atas)

### 🔴 Masalah 2: Popup Tidak Hilang Saat Pindah Screen

#### Penyebab
Popup menggunakan `showModalBottomSheet` tanpa parameter `isDismissible`, `enableDrag`, dan `useRootNavigator`, sehingga:
- Tidak bisa dismiss dengan tap di luar popup
- Tidak otomatis tertutup saat navigasi berpindah
- Harus manual swipe down untuk menutup

#### Popup yang Diperbaiki
1. **Transaction Detail Sheet** - Detail transaksi di Dashboard & Reports
2. **Saved Orders Sheet** - Pesanan tersimpan di POS
3. **All Products Sheet** - Semua produk di Reports

#### Solusi yang Diterapkan
##### 1. Popup Properties
Semua popup sekarang menggunakan:
```dart
showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  isDismissible: true,      // ✅ Bisa dismiss dengan tap di luar
  enableDrag: true,          // ✅ Bisa swipe down untuk tutup
  useRootNavigator: true,    // ✅ Menggunakan root navigator
  builder: (ctx) => ...
);
```

##### 2. Auto-Close Saat Pindah Tab
Di `main_shell.dart`, saat user tap tab lain, popup aktif akan otomatis ditutup:
```dart
GestureDetector(
  onTap: () {
    if (_currentIndex != index) {
      // Tutup popup yang sedang terbuka
      final nav = Navigator.of(context, rootNavigator: true);
      if (nav.canPop()) nav.pop();
      
      setState(() => _currentIndex = index);
      context.go(_tabs[index]);
    }
  },
  ...
)
```

#### Behavior Setelah Perbaikan
- ✅ Tap di luar popup → Popup tertutup
- ✅ Swipe down → Popup tertutup
- ✅ Pindah tab → Popup tertutup otomatis
- ✅ Tekan tombol back → Popup tertutup

---

### 🔴 Masalah 3: Detail Pesanan Kosong di Dashboard

#### Penyebab
Provider `recentTransactionsProvider` menggunakan `fetchTodayTransactionsLight()` yang mengembalikan data transaksi tanpa items (`transaction_items: []`), sehingga saat user tap untuk melihat detail, tidak ada data pesanan yang ditampilkan.

#### Solusi
Mengubah `recentTransactionsProvider` untuk menggunakan `fetchTodayTransactions()` yang menyertakan data items lengkap:

```dart
// SEBELUM (❌ Data items kosong)
final recentTransactionsProvider =
    FutureProvider<List<Transaction>>((ref) async {
  final service = ref.watch(transactionServiceProvider);
  return service.fetchTodayTransactionsLight(); // ❌ Tanpa items
});

// SESUDAH (✅ Data items lengkap)
final recentTransactionsProvider =
    FutureProvider<List<Transaction>>((ref) async {
  final service = ref.watch(transactionServiceProvider);
  return service.fetchTodayTransactions(); // ✅ Dengan items
});
```

#### Verifikasi
1. Buka Dashboard
2. Lihat section "Transaksi Terbaru"
3. Tap salah satu transaksi
4. Detail pesanan sekarang muncul dengan lengkap ✅

---

## 3. Perbaikan Final - Popup, Struk, & Settings (PERBAIKAN_FINAL.md)

### ✅ Masalah yang Diperbaiki

#### 1. 🔴 Popup Tidak Hilang Saat Tap Di Luar
(Sudah dijelaskan di atas)

#### 2. 🔴 Struk Pembayaran Berantakan

##### Masalah:
- Produk dengan nama panjang membuat layout berantakan
- Harga tergeser ke bawah atau terpotong
- Font terlalu besar untuk struk thermal

##### Solusi:

###### A. Preview Dialog (Flutter Widget)
- Font dikecilkan dari 13 → 11
- Quantity diberi fixed width (28px)
- Nama produk bisa wrap max 2 lines
- Harga tetap di kanan dengan spacing 8px

```dart
Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    SizedBox(
      width: 28,
      child: Text('${item.quantity}x', style: TextStyle(fontSize: 11)),
    ),
    Expanded(
      child: Text(
        item.productName,
        style: TextStyle(fontSize: 11),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    const SizedBox(width: 8),
    Text(formatCurrency(item.subtotal), style: TextStyle(fontSize: 11)),
  ],
)
```

###### B. PDF Receipt
- Font dikecilkan dari 10 → 9
- Quantity fixed width 25px
- Nama produk max 2 lines
- Spacing 4px antara nama dan harga

###### C. Bluetooth Thermal Printer
- Deteksi panjang line (quantity + nama + harga)
- Jika > 30 karakter, print nama di line terpisah
- Harga di-align kanan dengan helper `_padRight()`

```dart
for (var item in transaction.items) {
  final itemLine = '${item.quantity}x ${item.productName}';
  final price = formatCurrency(item.subtotal);
  
  if (itemLine.length + price.length > 30) {
    bluetooth.printCustom(itemLine, 0, 0);
    bluetooth.printCustom(_padRight(price), 0, 2); // Right align
  } else {
    bluetooth.printCustom(_pad(itemLine, price), 0, 0);
  }
}
```

##### File yang Diperbaiki:
- `lib/services/receipt_service.dart` ✅

---

#### 3. 🔴 Settings Screen Belum Sesuai Tema

##### Masalah:
- Settings screen masih pakai tema dark/navy
- Tidak konsisten dengan Dashboard yang light theme
- Profile card background gelap

##### Solusi:
Update semua warna ke light theme yang sama dengan Dashboard:

##### Color Palette:
```dart
const bgColor = Color(0xFFF7F9FB);        // Background
const cardColor = Colors.white;            // Card background
const textPrimary = Color(0xFF1A2B48);     // Primary text
const textSecondary = Color(0xFF6B7280);   // Secondary text
const accentColor = Color(0xFF1A2B48);     // Accent/primary color
const borderColor = Color(0xFFE5E7EB);     // Border color
```

##### Perubahan:
1. **Header**: Playfair Display 32px bold, Color: textPrimary
2. **Profile Card**: Background white dengan shadow, Border: borderColor, Avatar: accentColor background
3. **Expandable Sections**: Card style dengan border dan shadow, Icon background: accentColor, Smooth expand/collapse animation
4. **Input Fields**: Background: bgColor (light gray), Border: borderColor, Focus border: textPrimary, Font size: 14px
5. **Buttons**: Save button: accentColor background, Logout button: Red outline style

##### File yang Diperbaiki:
- `lib/screens/settings/settings_screen.dart` ✅

---

## 🎨 Design Consistency

Semua screen sekarang menggunakan tema yang konsisten:

| Screen | Theme | Status |
|--------|-------|--------|
| Dashboard | Light | ✅ |
| POS | Light | ✅ |
| Products | Light | ✅ |
| Reports | Dark/Luxury | ✅ |
| Settings | Light | ✅ (Updated) |

---

## Strict Tenant Isolation + Stok On/Off + Isolasi Kategori Pengeluaran

**Migration:** `supabase/migrations/fix_rpc_overload_and_stock_pricing.sql` (idempotent, jalankan ulang aman)

### Yang berubah di database
1. `stores.inventory_enabled BOOLEAN NOT NULL DEFAULT FALSE` — fitur stok default OFF.
2. `products.track_stock BOOLEAN NOT NULL DEFAULT FALSE` + `products.current_stock`.
3. Semua policy RLS pada `stores`, `products`, `transactions`, `transaction_items`,
   `expense_categories`, `daily_expenses` dihapus dulu (policy bersifat OR, satu policy
   permisif cukup untuk membocorkan data), lalu dibuat ulang STRICT:
   `store_id = public.current_store_id()` — tanpa `OR created_by` dan tanpa `OR store_id IS NULL`.
4. `transactions` tidak punya policy INSERT: transaksi hanya lewat RPC
   `create_transaction_with_items` (SECURITY DEFINER).
5. `expense_categories.store_id` + unique `(store_id, name)`; kategori global lama
   diduplikasi ke setiap toko, pengeluaran lama di-repoint, sisa kategori global dihapus.
6. RPC `create_transaction_with_items`: lookup produk STRICT `pr.store_id = v_store`,
   stok dipotong **hanya jika** `stores.inventory_enabled` AND `products.track_stock`
   (dengan `FOR UPDATE` + cek sisa, error "Stok tidak cukup"). Toko stok OFF tidak
   pernah divalidasi stok.
7. `void_transaction`: restore stok hanya bila `inventory_enabled` dan produk `track_stock`.

### Yang berubah di aplikasi
- `Product.trackStock`, `Profile.storeId`, `ExpenseCategory.storeId`.
- `StoreService` (baru): baca/update tabel `stores`.
- `SettingsProvider`: `storeName/storeAddress/storePhone/taxEnabled/taxRate/inventoryEnabled`
  kini disimpan ke Supabase (`stores`), bukan hanya SharedPreferences. Preferensi lokal
  di-scope per toko (`s_{storeId}_key`) dan dimigrasikan otomatis dari `u_{userId}_key`.
- Form produk: switch "Lacak stok" + input "Stok awal" (saat tambah produk, atau saat
  produk lama yang belum melacak stok diaktifkan); produk yang sudah melacak stok
  menampilkan sisa stok read-only.
- Pengaturan Outlet: toggle "Manajemen Stok / Inventaris" → `stores.inventory_enabled`.
- Kartu produk POS: badge "Sisa: N" (oranye bila ≤ 5), "Stok Habis" + kartu nonaktif bila 0.
- Halaman baru `/rekap-kas/kategori` — kelola kategori pengeluaran milik toko aktif.

### Remediasi (8 temuan review)
| # | Perbaikan | File |
|---|---|---|
| 1 | Setelah bayar, cache produk di-invalidate → badge sisa stok POS langsung akurat | `lib/screens/pos/cart_screen.dart` |
| 2 | `handle_new_user()` + trigger `on_auth_user_created` kembali ada di migration (profil + toko default `inventory_enabled = FALSE` + `profiles.store_id`) | migration SQL §1b |
| 3 | Produk lama yang belum melacak stok bisa mengisi **stok awal** saat switch "Lacak stok" dinyalakan | `lib/screens/products/product_form_screen.dart` |
| 4 | Update toko tidak lagi menelan error: push ke Supabase **dulu**, state lokal hanya berubah bila sukses; sheet outlet punya loading + snackbar sukses/gagal | `lib/providers/settings_provider.dart`, `outlet_settings_sheet.dart` |
| 5 | Kategori pengeluaran kosong → empty state + tombol "Buat Kategori Pengeluaran" ke `/rekap-kas/kategori` | `lib/features/rekap_kas/screens/add_expense_screen.dart` |
| 6 | Policy UPDATE `stores` diperketat: hanya `owner_id = auth.uid()` | migration SQL §7.1 |
| 7 | `Product.storeId` (`fromJson`/`toFullJson`/`copyWith`) + `store_id` ikut di-select | `lib/models/product.dart`, `lib/services/product_service.dart` |
| 8 | `CartNotifier.addItem(checkStock:, availableStock:)` menolak item melebihi sisa stok; tombol `+` di POS/Pembayaran dimatikan saat kuota habis | `lib/providers/cart_provider.dart`, `pos_screen.dart`, `product_card.dart`, `cart_screen.dart` |

**Catatan stok:** `addItem` hanya membatasi bila `stores.inventory_enabled` **dan**
`products.track_stock`. Toko tanpa inventaris tetap bebas menjual berapa pun.
Pemulihan pesanan tersimpan (`saved_orders_sheet`) sengaja tidak dibatasi; validasi
final tetap di RPC server.

### Cara menjalankan
1. Supabase Dashboard → SQL Editor → paste isi migration → Run.
2. Aktifkan inventaris per toko lewat Pengaturan → Informasi Outlet bila ingin memakai stok.

---

## Branding Aplikasi: Etoong

Seluruh identitas aplikasi kini memakai nama **Etoong** (tidak ada lagi nama lama)
pada setiap lapisan:

| Lapisan | Nilai baru | File |
|---|---|---|
| Nama package Dart | `etoong` | `pubspec.yaml` (import `package:etoong/...`) |
| Application ID & namespace Android | `com.etoong.etoong` | `android/app/build.gradle.kts` |
| Package Kotlin `MainActivity` | `com.etoong.etoong` | `android/app/src/main/kotlin/com/etoong/etoong/MainActivity.kt` |
| Bundle ID iOS | `com.etoong.etoong` (+ `.RunnerTests`) | `ios/Runner.xcodeproj/project.pbxproj` |
| Label Android / `CFBundleName` iOS | `Etoong` | `AndroidManifest.xml`, `ios/Runner/Info.plist` |
| Judul aplikasi & teks UI | `Etoong` / `ETOONG` | `lib/app.dart`, `app_drawer.dart`, `dashboard_screen.dart`, struk (`receipt_*.dart`), `app_logger.dart` |
| Nama modul IDE | `etoong.iml`, `android/etoong_android.iml` | `.idea/modules.xml` |

**Catatan teknis:**
1. Ganti nama package Dart wajib diikuti `flutter pub get` agar
   `.dart_tool/package_config.json` menunjuk ke `etoong`.
2. Perubahan `applicationId`/bundle ID membuat aplikasi terpasang sebagai identitas
   baru: versi lama di perangkat harus di-uninstall dulu. Bila aplikasi sudah
   dipublikasikan, ID lama tidak boleh diubah tanpa migrasi Play Store/App Store.
3. Nama folder proyek di disk masih menempuh jalur lama; file generated
   `ios/Flutter/Generated.xcconfig` dan `ios/Flutter/flutter_export_environment.sh`
   (keduanya gitignored) memuat path absolut folder tersebut dan akan diperbarui
   otomatis oleh `flutter` saat folder proyek diganti nama.

---

## 15. Maintenance Pass — FASE 2 (2026-10-30)

Eksekusi penuh laporan audit `docs/MAINTENANCE_AUDIT.md`. Verifikasi:
`flutter analyze` → 0 issue, `bash tool/test.sh` → 103 test lulus.

### Yang berubah

| # | Perubahan | File |
|---|---|---|
| 1 | **Build pulih**: `widgets/stitch_weekly_chart_card.dart` tidak pernah ada di repo (4 error analyzer). Dibuat sebagai `tablet_weekly_sales_chart_card.dart` mengikuti pola 6 widget dashboard tablet lainnya, memakai `dailySalesProvider` | `lib/screens/dashboard/widgets/tablet_weekly_sales_chart_card.dart`, `dashboard_screen.dart` |
| 2 | **Rename semua nama ber-`stitch`** → `tablet_*` (file + kelas) dan token `AppColors.stitch*` → `accent*/ink*/surface*` | 7 file widget + `app_theme.dart` + `reports/`, `receipt/` |
| 3 | **Kredensial Supabase tidak lagi di kode.** `defaultValue` URL & anon key dihapus; `StateError` di `initialize()` yang menangani `.env` kosong | `lib/config/supabase_config.dart` |
| 4 | **Invalidasi otomatis saat ganti akun**: `authEpochProvider` (int yang naik saat login/daftar/logout). 28 provider data menontonnya, jadi cache dibuang tanpa daftar manual yang mudah tertinggal | `providers/auth_epoch_provider.dart` (baru) + 10 file provider + `auth_provider.dart` |
| 5 | **Query transaksi berhalaman**: `fetchTransactions` membaca 500 baris per request (`.range()` + urutan stabil `created_at, id`) dan memilih kolom eksplisit, bukan `select('*')`. Isi daftar tetap lengkap | `lib/services/transaction_service.dart` |
| 6 | **Dashboard tidak lagi mengunduh seluruh transaksi hari ini**: `getTodayStats` dan `getDailySalesSummary` memakai RPC agregat `get_daily_summaries` (`gross_total` = `SUM(total_amount)`, jadi angkanya sama) | `lib/services/transaction_service.dart` |
| 7 | **Pembatalan transaksi bisa diakses kasir**: tombol "Batalkan" di detail transaksi → dialog alasan wajib → RPC `void_transaction` → ringkasan/daftar/laporan ikut di-refresh | `transaction_detail_sheet.dart` |
| 8 | **13 fungsi mati dihapus** (12 + `getProductCount` yang jadi mati setelah #10) | lihat laporan audit Tabel 2 |
| 9 | `productCountProvider` diturunkan dari `productsProvider` (tidak ada `count()` terpisah); `productSales`/`totalProductsSold` di-cache `late final` | `product_provider.dart`, `report_provider.dart` |
| 10 | **18 literal `'Tunai'`/`'Cash'` diganti** `PaymentMethods.*`; `toUiLabel` akhirnya dipakai dan dibuat toleran nilai lama (`cash`, `qris`, `debit bca`) | `app_constants.dart` + 6 file |
| 11 | **`DateFormat` terpusat** di `AppDateFormat` (45 pemanggilan di 19 file) — varian `Id` dipertahankan agar nama bulan/hari tidak berubah | `lib/utils/date_format.dart` (baru) + 19 file |
| 12 | **Rebuild lebih sempit**: 9 pemakaian `settingsProvider` diganti `.select()` (satu field atau record bernama) | `app_drawer`, `app_nav_rail`, `dashboard_screen`, banner/header tablet, detail transaksi, `ticket_provider`, `cart_screen`, `printer_settings_sheet` |
| 13 | **37 peluang `const`** dituntaskan; order tersimpan dibatasi 20 terakhir; `FlutterError.onError` menulis ke `AppLogger`; error handling `product_service` diseragamkan | beberapa file |

### Keputusan yang diambil
- **Tabel 6 #1**: `FeatureFlags` (`false`/`false`) memang sengaja — modul sedang
  pemeliharaan. Hanya komentar yang diperjelas.
- **Tabel 6 #7**: premis "harga dari client" **tidak akurat** — RPC aktif sudah
  `SELECT price FROM products` dan mengabaikan `product_price` kiriman client.
  Tidak ada migration baru. Yang masih client-controlled adalah `discount_amount`
  per item; menutupnya butuh aturan bisnis (batas diskon / PIN owner).

### Belum dikerjakan
Split file besar (Tabel 4), `TextTheme` statis menggantikan 290 `GoogleFonts.inter(`
(Tabel 3 #8), `SettingsLocalStore` (#15), penyatuan dua desain dashboard (#16),
`ListView.builder` (Tabel 5 #8/#9), logging `stock_opname_service` (#10).
Alasan lengkap ada di `docs/MAINTENANCE_AUDIT.md` bagian FASE 2.
