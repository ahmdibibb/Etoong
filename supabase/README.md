# Supabase — Kopras POS

## Urutan Eksekusi Migration (Database Baru)

Jalankan di **Supabase SQL Editor** sesuai urutan berikut:

| # | File | Keterangan |
|---|------|-----------|
| 1 | `schema.sql` | Tabel awal: profiles, products, transactions, transaction_items, RLS, trigger |
| 2 | `migrations/add_tax_store_expense_guards.sql` | Tabel stores, kolom store_id, tax, fungsi `current_store_id()`, `set_store_id_from_profile()`, `handle_new_user()`, `guard_expense_today()`, RPC `create_transaction_with_items`, `get_daily_summaries` |
| 3 | `migrations/create_kalkulasi_tables.sql` | Tabel expense_categories & daily_expenses, RLS, 2 kategori default |
| 4 | `migrations/add_transfer_payment_method.sql` | Tambah 'Transfer' ke CHECK constraint payment_method |
| 5 | `migrations/fix_missing_subtotal_tax_columns.sql` | Kolom subtotal & tax_amount di transactions |
| 6 | `migrations/phase3_discount_tax_exempt_void.sql` | Kolom discount/tax_exempt/status/voided_at, RPC `create_transaction_with_items` v2, `void_transaction`, `get_daily_summaries` v2 |
| 7 | `migrations/fix_security_audit_final.sql` | Hardened RLS, RPC `create_transaction_with_items` v3, `void_transaction` v2, `get_daily_summaries` v3 |
| 8 | `migrations/harden_pricing_tax_void.sql` | RPC `create_transaction_with_items` v4 (AKTIF), `void_transaction` v3 (AKTIF), `get_daily_summaries` v4 (AKTIF) |
| 9 | `migrations/harden_create_transaction_rpc.sql` | GRANT/REVOKE permissions pada create_transaction_with_items |
| 10 | `migrations/create_attendance_tables.sql` | Tabel employees & attendance_records, RLS, `current_store_id()` (AKTIF), `set_store_id_from_profile()` (AKTIF) |
| 11 | `migrations/secure_employee_pin.sql` | Kolom pin → pin_hash, RPC: `verify_employee_pin`, `set_employee_pin`, `create_employee`, `employee_clock_in`, `employee_clock_out` |
| 12 | `migrations/lock_expense_categories.sql` | Dedup kategori, UNIQUE(name), DROP policy INSERT/UPDATE/DELETE |
| 13 | `migrations/prepare_stock_opname.sql` | Kolom `current_stock` pada products, RPC `create_transaction_with_items` v5 (stok deduction), `void_transaction` v4 (stok restore) |

## Definisi Fungsi AKTIF

Karena beberapa fungsi didefinisikan ulang di migration lebih baru (`CREATE OR REPLACE`), berikut file yang berisi **definisi terakhir/aktif**:

| Fungsi | File Definisi Aktif |
|--------|---------------------|
| `create_transaction_with_items(...)` | `migrations/prepare_stock_opname.sql` |
| `void_transaction(...)` | `migrations/prepare_stock_opname.sql` |
| `get_daily_summaries(p_days)` | `migrations/harden_pricing_tax_void.sql` |
| `current_store_id()` | `migrations/create_attendance_tables.sql` |
| `set_store_id_from_profile()` | `migrations/create_attendance_tables.sql` |
| `handle_new_user()` | `migrations/add_tax_store_expense_guards.sql` |
| `guard_expense_today()` | `migrations/add_tax_store_expense_guards.sql` |
| `verify_employee_pin(...)` | `migrations/secure_employee_pin.sql` |
| `set_employee_pin(...)` | `migrations/secure_employee_pin.sql` |
| `create_employee(...)` | `migrations/secure_employee_pin.sql` |
| `employee_clock_in(...)` | `migrations/secure_employee_pin.sql` |
| `employee_clock_out(...)` | `migrations/secure_employee_pin.sql` |
| `update_updated_at_column()` | `schema.sql` |

## Folder `archive/`

File lama yang sudah **digantikan** oleh migration di atas. Disimpan untuk referensi, **jangan dijalankan**:

| File | Alasan Diarsipkan |
|------|-------------------|
| `migration_atomic_transaction.sql` | RPC `create_transaction_with_items` sudah digantikan oleh `harden_pricing_tax_void.sql` |
| `migration_data_isolation.sql` | RLS & data cleanup sudah digantikan oleh `add_tax_store_expense_guards.sql` dan `fix_security_audit_final.sql` |

## Catatan
- Semua migration bersifat **idempotent** (aman dijalankan ulang).
- Jangan edit/hapus file migration lama di `migrations/`. Perubahan database = file migration BARU.
- Untuk mendapatkan snapshot terkini database: `supabase db dump --schema public > schema.sql`
