# Laporan Phase 2 — Core Business Operations (Kopras/Etoong)

Status: **selesai untuk scope Phase 2 (P2-01 … P2-10)**. Phase 1 tidak diubah
secara perilaku; fitur Rekap Kas & Absensi tetap terkunci sesuai `feature_flags.dart`.

## 1. Hasil audit sebelum coding (P2-00)

### Kondisi Phase 1 yang dipertahankan
- `lib/config/app_access.dart` + `business_onboarding/*` — state machine akses & wizard onboarding: **tidak disentuh**.
- `supabase/migrations/20261102_phase1_business_onboarding.sql` (+ `require_legacy_business_profile`), bootstrap/initial setup, verifikasi email: **tidak disentuh**.
- `FeatureFlags.isRekapKasEnabled` / `isAbsensiEnabled` tetap `false`: rute dan menu tetap terkunci.
- Pola arsitektur: Riverpod 3 (`AsyncNotifier`/`Notifier`/`FutureProvider.family`), `SupaTables`/`SupaCols`, `AppLogger`, `AppTheme`/`AppColors`, `ResponsiveContext` (`context.isTablet`), `AppDrawer` + `AppNavRail`, `GoRouter` dengan `redirect` terpusat.

### Jalur tulis `products.current_stock` yang ditemukan (masalah inti)
1. `create_transaction_with_items` v6 — memotong stok tanpa jejak ledger.
2. `void_transaction` v5 — mengembalikan stok tanpa jejak ledger.
3. `finalize_stock_opname` — **menimpa** `current_stock = physical_count` (bug B09: penjualan setelah hitung hilang).
4. `product_form_screen.dart` — mengirim `current_stock` langsung dari client.
5. Tidak ada otorisasi per-operasi: siapa pun yang login di toko bisa melakukan semuanya.

### Dependensi yang ditemukan
- Stok ledger harus ada **sebelum** pembelian/opname/shift dapat menulis stok.
- RBAC harus ada **sebelum** semua RPC baru (semua memanggil `require_store_permission`).
- `cash_shifts` harus ada sebelum `resolve_active_shift` dipakai `create_transaction_with_items`.
- UI (Flutter) bergantung pada kunci izin server → `config/permissions.dart` harus mencerminkan `store_role_permissions`.

### Urutan implementasi yang dipakai
RBAC → metadata produk → ledger + rewire transaksi/void → pemasok & pembelian + penerimaan →
opname profesional → shift kasir → lapisan Flutter (config/model/service/provider) → layar
responsif → wiring router/menu → pengujian → laporan.

## 2. Task Phase 2 yang selesai

| Task | Hasil |
|---|---|
| P2-01 RBAC | `store_members`, `store_role_permissions`, `store_activity_log`, `store_role_of`, `has_store_permission`, `require_store_permission`, `current_store_role`, `upsert_store_member`, `deactivate_store_member`, trigger pemilik otomatis, RLS read-only |
| P2-02 Metadata produk | `sku`, `barcode` (unik per toko), `unit`, `purchase_price`, `is_service`, `min_stock`, `image_url`, `is_active` |
| P2-03 Ledger stok | `stock_movements` (append-only), `apply_stock_movement`, trigger penjaga `current_stock`, `set_product_opening_stock`, `create_transaction_with_items` v7 (idempoten + shift), `void_transaction` v6 |
| P2-04 Pembelian | `suppliers`, `purchase_invoices`, `purchase_invoice_items`, RPC `upsert_supplier`, `save_purchase_invoice`, `cancel_purchase_invoice` |
| P2-05 Penerimaan barang | `goods_receipts`, `goods_receipt_items`, `post_goods_receipt` (parsial, atomik, idempoten), `reverse_goods_receipt` |
| P2-06 Siklus opname | status `draft→counting→recount→awaiting_approval→posted/cancelled`, `expected_at_count`, `count_version`, alasan selisih wajib |
| P2-07 Posting opname | `post_stock_opname` memakai **delta** variance (bug B09 diperbaiki), idempoten |
| P2-08 Approval & recount | `submit_opname_for_approval`, `request_opname_recount`, `approve_opname`, `reject_opname`, `cancel_stock_opname_session` |
| P2-09 Shift kasir | `cash_shifts` (satu shift terbuka per toko), `cash_shift_movements`, `open_cash_shift`, `record_cash_movement`, `get_cash_shift_summary`, `close_cash_shift` |
| P2-10 Integrasi kasir | `resolve_active_shift` nyata, `transactions.shift_id`, void pada shift tertutup butuh `shift.manage`, checkout POS mengirim idempotency key |

## 3. Migrasi SQL (aditif, tanpa operasi destruktif)

```
supabase/migrations/20261103_phase2_01_rbac.sql
supabase/migrations/20261103_phase2_01b_member_backfill.sql
supabase/migrations/20261103_phase2_02_product_metadata.sql
supabase/migrations/20261103_phase2_03_stock_ledger.sql
supabase/migrations/20261103_phase2_04_purchasing.sql
supabase/migrations/20261103_phase2_05_stock_opname.sql
supabase/migrations/20261103_phase2_06_cash_shift.sql
```

Catatan keamanan migrasi:
- Semua `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` + backfill nilai aman; tidak ada `DROP TABLE/COLUMN` data.
- `20261103_phase2_05` mengganti **constraint** `stock_opname_sessions_status_check` (drop constraint, bukan data) untuk memperluas daftar status.
- `REVOKE UPDATE (current_stock)` pada `products` untuk `authenticated`/`anon`.
- Tabel baru memakai RLS; penulisan hanya lewat RPC `SECURITY DEFINER` yang memeriksa izin.

## 4. File aplikasi yang dibuat/diubah

Baru (Flutter):
```
lib/config/permissions.dart
lib/models/store_member.dart
lib/models/stock_movement.dart
lib/utils/idempotency.dart
lib/services/rbac_service.dart
lib/services/inventory_service.dart
lib/providers/rbac_provider.dart
lib/providers/inventory_provider.dart
lib/features/inventory/screens/stock_movement_screen.dart
lib/features/purchasing/models/{supplier,purchase_invoice,purchase_invoice_item,goods_receipt}.dart
lib/features/purchasing/repositories/purchasing_repository.dart
lib/features/purchasing/providers/purchasing_providers.dart
lib/features/purchasing/screens/{purchase_list_screen,purchase_form_screen,purchase_detail_screen,supplier_form_sheet}.dart
lib/features/cash_shift/models/cash_shift.dart
lib/features/cash_shift/repositories/cash_shift_repository.dart
lib/features/cash_shift/providers/cash_shift_providers.dart
lib/features/cash_shift/screens/cash_shift_screen.dart
lib/features/rbac/screens/manage_access_screen.dart
```

Diubah:
```
lib/config/supabase_tables.dart      (nama tabel Phase 2)
lib/config/app_router.dart           (rute baru + gerbang izin)
lib/models/product.dart              (metadata + toJson tanpa current_stock)
lib/services/product_service.dart    (kolom select baru)
lib/services/transaction_service.dart(idempotencyKey checkout)
lib/screens/products/product_form_screen.dart (field baru, koreksi stok via RPC)
lib/screens/pos/cart_screen.dart     (kunci idempotensi checkout)
lib/widgets/app_drawer.dart          (menu berbasis izin)
lib/widgets/app_nav_rail.dart        (destinasi berbasis izin)
lib/models/stock_opname_session.dart (status & kolom siklus baru)
lib/models/stock_opname_item.dart    (expected/variance/versi)
lib/services/stock_opname_service.dart (RPC penuh)
lib/providers/stock_opname_provider.dart
lib/features/stock_opname/screens/*  (hitung, review, filter status)
```

Pengujian baru:
```
supabase/tests/phase2_helpers.mjs + fixtures/phase2_baseline.sql
supabase/tests/phase2_{rbac,ledger,purchasing,opname,cash_shift}.test.mjs
test/config/permissions_test.dart
test/models/phase2_domain_test.dart
test/layout/phase2_layout_test.dart
```

## 5. Hasil pengujian

1. **SQL (PGlite, migrasi nyata + RLS/RPC)**
   `cd supabase/tests && npm test` → **67 test lulus, 0 gagal**.
   Bukti angka wajib:
   - stok 10 → jual 2 → hitung 8 → jual 1 → posting = **7**;
   - hitung expected 8 / fisik 7 → jual 1 → posting = **6** (delta, bukan timpa absolut).
   Termasuk: penolakan tanpa izin (T06), isolasi lintas toko, idempotensi ganda,
   penerimaan parsial + duplikat, tutup shift dua kali, void setelah shift tutup.

2. **Flutter analyze** — `flutter analyze` → **No issues found**.

3. **Flutter test** — `flutter test` → **175 test lulus** (131 test Phase 1 tetap lulus
   + 44 test baru):
   - `permissions_test.dart` (matriks izin per peran, larangan owner dari UI),
   - `phase2_domain_test.dart` (metadata produk, variance opname, penerimaan parsial,
     rekonsiliasi kas, StoreAccess, idempotency),
   - `phase2_layout_test.dart` — 4 layar baru × 6 viewport (360×640, 390×844, 414×896,
     800×1280, 1024×768, 1280×800) tanpa overflow.

> Catatan lingkungan: `flutter test` di mesin ini gagal start bila variabel
> `PROGRAMFILES(X86)`, `USERPROFILE`, dan `APPDATA` tidak ada di environment shell.
> Perintah yang dipakai:
> `env 'PROGRAMFILES(X86)=C:\Program Files (x86)' USERPROFILE='C:\Users\ahmad' APPDATA='C:\Users\ahmad\AppData\Roaming' LOCALAPPDATA='C:\Users\ahmad\AppData\Local' flutter test`

## 6. Bug & blocker

Diperbaiki:
- **B09** stok opname menimpa stok absolut → sekarang posting delta `physical - expected_at_count`.
- Stok bisa diubah dari form produk → sekarang lewat `set_product_opening_stock` (alasan wajib + ledger).
- Checkout/double-tap bisa memotong stok dua kali → idempotency key pada checkout, penerimaan, posting opname, buka/tutup shift.

Tidak ada blocker terbuka untuk scope Phase 2.

## 7. Yang belum dikerjakan / tindak lanjut

1. **`supabase/complete_fresh_setup.sql` belum diregenerasi** dengan migrasi Phase 2.
   File itu bundel instalasi segar; menambah blok tanpa uji instalasi bersih berisiko.
   Rencana: regenerasi dengan urutan yang sama seperti `phase2_helpers.mjs` lalu uji
   `complete_fresh_setup.sql` pada database kosong sebelum dipakai.
2. **Seed peran awal untuk toko lama** hanya menambahkan anggota `staff` (migrasi 01b);
   pemilik lama otomatis menjadi `owner` lewat trigger. Peran lain harus ditetapkan
   pemilik dari layar **Kelola Akses**.
3. **Badge/indikator shift di dashboard** belum ditambahkan (di luar scope minimal
   P2-10; shift sudah diakses dari menu Shift Kasir).
4. Sinkronisasi tabel izin client (`lib/config/permissions.dart`) dan tabel server
   `store_role_permissions` saat ini dijaga manual + diuji unit; belum ada generator.
5. Phase 3 tidak dikerjakan sesuai instruksi.
