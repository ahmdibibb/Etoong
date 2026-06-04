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
