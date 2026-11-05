# Supabase — Etoong POS

## Cara Paling Cepat: Satu File (Direkomendasikan)

Untuk project Supabase **baru/kosong**, jalankan SATU file di SQL Editor:

```
supabase/complete_fresh_setup.sql
```

File ini adalah snapshot gabungan **Phase 1 + Phase 2 + Phase 3** hasil konkatenasi seluruh
migration pada urutan terverifikasi di bawah. Isinya sudah diuji: berhasil dieksekusi
dari database kosong dan memuat semua tabel/RPC yang dipanggil aplikasi Flutter.

Regenerasi + verifikasi ulang (setiap kali ada migration baru):

```powershell
cd supabase/tests
npm.cmd install --ignore-scripts
npm.cmd run build:fresh   # tulis ulang complete_fresh_setup.sql + verifikasi nol-ke-lengkap
npm.cmd run smoke:fresh   # uji fungsional: jual -> stok turun, ledger tercatat, shift terbuka
```

> Penting: snapshot ini untuk database **kosong**. Jangan dijalankan pada project
> yang sudah berisi data operasional tanpa backup.

## Urutan Eksekusi Migration (Bila Menjalankan File per File)

Jalankan di **Supabase SQL Editor** sesuai urutan berikut. Urutan ini adalah
urutan yang **terbukti berjalan di database kosong** (divalidasi otomatis oleh
`supabase/tests/build_fresh_setup.mjs`).

| # | File | Keterangan |
|---|------|-----------|
| 1 | `schema.sql` | Tabel awal: profiles, products, transactions, transaction_items, RLS, trigger |
| 2 | `migrations/create_kalkulasi_tables.sql` | Tabel expense_categories & daily_expenses, RLS, 2 kategori default (**harus sebelum #3** karena #3 meng-ALTER daily_expenses) |
| 3 | `migrations/add_tax_store_expense_guards.sql` | Tabel stores, kolom store_id, tax, fungsi `current_store_id()`, `set_store_id_from_profile()`, `handle_new_user()`, `guard_expense_today()`, RPC `create_transaction_with_items`, `get_daily_summaries` |
| 4 | `migrations/add_transfer_payment_method.sql` | Tambah 'Transfer' ke CHECK constraint payment_method |
| 5 | `migrations/fix_missing_subtotal_tax_columns.sql` | Kolom subtotal & tax_amount di transactions |
| 6 | `migrations/phase3_discount_tax_exempt_void.sql` | Kolom discount/tax_exempt/status/voided_at, RPC `create_transaction_with_items` v2, `void_transaction`, `get_daily_summaries` v2 |
| 7 | `migrations/fix_security_audit_final.sql` | Hardened RLS, RPC `create_transaction_with_items` v3, `void_transaction` v2, `get_daily_summaries` v3. **Catatan:** `COMMENT ON FUNCTION` di file ini tidak memakai signature sehingga gagal bila dua overload sudah ada — snapshot menggantinya dengan signature `(TEXT, INTEGER, TEXT, UUID, JSONB)` |
| 8 | `migrations/harden_pricing_tax_void.sql` | RPC `create_transaction_with_items` v4, `void_transaction` v3, `get_daily_summaries` v4 |
| 9 | `migrations/harden_create_transaction_rpc.sql` | GRANT/REVOKE permissions pada create_transaction_with_items |
| 10 | `migrations/create_attendance_tables.sql` | Tabel employees & attendance_records, RLS, `current_store_id()` |
| 11 | `migrations/secure_employee_pin.sql` | Kolom pin → pin_hash, RPC: `verify_employee_pin`, `set_employee_pin`, `create_employee`, `employee_clock_in`, `employee_clock_out` |
| 12 | `migrations/lock_expense_categories.sql` | Dedup kategori, UNIQUE(name), DROP policy INSERT/UPDATE/DELETE |
| 13 | `migrations/prepare_stock_opname.sql` | Kolom `current_stock` pada products, RPC `create_transaction_with_items` v5, `void_transaction` v4 |
| 14 | `migrations/fix_rpc_overload_and_stock_pricing.sql` | Dedupe overload RPC, `create_transaction_with_items` v6, `void_transaction` v5 |
| 15 | `migrations/create_stock_opname_tables.sql` | Tabel `stock_opname_sessions` & `stock_opname_items`, RLS, RPC `start_stock_opname_session`, `finalize_stock_opname` |
| 16 | `migrations/20261102_phase1_business_onboarding.sql` | **Phase 1** — state onboarding usaha, repair relasi akun lama, backfill legacy selektif, RPC wizard terverifikasi |
| 17 | `migrations/20261102_phase1_require_legacy_business_profile.sql` | **Phase 1** — koreksi toko aktif tanpa profil usaha |
| 18 | `migrations/20261103_phase2_01_rbac.sql` | **Phase 2** — `store_members`, `store_role_permissions`, `store_activity_log`, `has_store_permission`, `require_store_permission`, `current_store_role`, `upsert_store_member`, `deactivate_store_member` |
| 19 | `migrations/20261103_phase2_01b_member_backfill.sql` | **Phase 2** — backfill anggota toko lama sebagai `staff` |
| 20 | `migrations/20261103_phase2_02_product_metadata.sql` | **Phase 2** — kolom sku/barcode/unit/purchase_price/is_service/min_stock/is_active/track_stock |
| 21 | `migrations/20261103_phase2_03_stock_ledger.sql` | **Phase 2** — `stock_movements` (append-only), trigger penjaga kolom stok, `apply_stock_movement`, rewire transaksi & void |
| 22 | `migrations/20261103_phase2_04_purchasing.sql` | **Phase 2** — `suppliers`, `purchase_invoices`, `goods_receipts` (+items), `rpc_idempotency`, `save_purchase_invoice`, `post_goods_receipt`, `reverse_goods_receipt`, `cancel_purchase_invoice` |
| 23 | `migrations/20261103_phase2_05_stock_opname.sql` | **Phase 2** — siklus opname: count, recount, approval, posting **delta**, cancel |
| 24 | `migrations/20261103_phase2_06_cash_shift.sql` | **Phase 2** — `cash_shifts`, `cash_shift_movements`, `open/close_cash_shift`, `record_cash_movement`, guard void setelah shift tutup |
| 25 | `migrations/20261104_phase3_01_saved_orders.sql` | **Phase 3** — saved order lintas perangkat, optimistic locking, checkout atomik dan idempoten |
| 26 | `migrations/20261105_phase3_02_saved_order_checkout_hardening.sql` | **Phase 3 hardening** — upgrade aditif untuk checkout saved order atomik pada database yang sudah menjalankan migration #25 |

> Urutan 2 dan 3 WAJIB seperti di atas. README versi sebelumnya menaruh
> `add_tax_store_expense_guards.sql` lebih dulu sehingga gagal dengan
> `relation "public.daily_expenses" does not exist` pada database kosong.

## Definisi Fungsi AKTIF

Karena beberapa fungsi didefinisikan ulang di migration lebih baru (`CREATE OR REPLACE`), berikut file yang berisi **definisi terakhir/aktif**:

| Fungsi | File Definisi Aktif |
|--------|---------------------|
| `create_transaction_with_items(...)` | `migrations/fix_rpc_overload_and_stock_pricing.sql` (harga produk dibaca dari tabel `products`, bukan dari client) |
| `void_transaction(...)` | `migrations/fix_rpc_overload_and_stock_pricing.sql` |
| `get_daily_summaries(p_days)` | `migrations/harden_pricing_tax_void.sql` |
| `current_store_id()` | `migrations/create_attendance_tables.sql` |
| `set_store_id_from_profile()` | `migrations/create_attendance_tables.sql` |
| `handle_new_user()` | `migrations/20261102_phase1_business_onboarding.sql` |
| `guard_expense_today()` | `migrations/add_tax_store_expense_guards.sql` |
| `verify_employee_pin(...)` | `migrations/secure_employee_pin.sql` |
| `set_employee_pin(...)` | `migrations/secure_employee_pin.sql` |
| `create_employee(...)` | `migrations/secure_employee_pin.sql` |
| `employee_clock_in(...)` | `migrations/secure_employee_pin.sql` |
| `employee_clock_out(...)` | `migrations/secure_employee_pin.sql` |
| `update_updated_at_column()` | `schema.sql` |
| `start_stock_opname_session(p_session_id)` | `migrations/create_stock_opname_tables.sql` |
| `finalize_stock_opname(p_session_id)` | `migrations/create_stock_opname_tables.sql` |

## Verifikasi Repair Akun Lama

Integration test migration berjalan di PostgreSQL terisolasi berbasis PGlite dan tidak terhubung ke project Supabase:

```powershell
cd supabase/tests
npm.cmd install --ignore-scripts
npm.cmd run test:phase1-legacy
```

Setelah migration dijalankan, kasus yang sengaja tidak diperbaiki otomatis dapat diperiksa melalui SQL Editor:

```sql
SELECT *
FROM public.legacy_account_repair_issues
ORDER BY detected_at;
```

Tabel audit tersebut mengaktifkan RLS dan tidak memberikan akses kepada `anon` maupun `authenticated`.

## Folder `archive/`

File lama yang sudah **digantikan** oleh migration di atas. Disimpan untuk referensi, **jangan dijalankan**:

| File | Alasan Diarsipkan |
|------|-------------------|
| `migration_atomic_transaction.sql` | RPC `create_transaction_with_items` sudah digantikan oleh `harden_pricing_tax_void.sql` |
| `migration_data_isolation.sql` | RLS & data cleanup sudah digantikan oleh `add_tax_store_expense_guards.sql` dan `fix_security_audit_final.sql` |

## Sumber Kebenaran SQL

`complete_fresh_setup.sql` adalah **snapshot gabungan** untuk membuat database baru sekaligus.
Bila snapshot dan `migrations/` berbeda, yang berlaku adalah **migration bernomor tertinggi**
pada tabel di atas. Regenerasi snapshot hanya lewat `supabase db dump --schema public`,
jangan mengeditnya manual.

## Catatan
- Semua migration bersifat **idempotent** (aman dijalankan ulang).
- Jangan edit/hapus file migration lama di `migrations/`. Perubahan database = file migration BARU.
- Untuk mendapatkan snapshot terkini database: `supabase db dump --schema public > schema.sql`
