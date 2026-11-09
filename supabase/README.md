# Supabase — Etoong POS

## Cara paling cepat: satu file (database baru)

Untuk project Supabase **baru/kosong**, jalankan SATU file di SQL Editor:

```
supabase/complete_fresh_setup.sql
```

File ini adalah snapshot gabungan **Phase 1 + Phase 2 + Phase 3** hasil konkatenasi
`supabase/migrations/` dan `supabase/archive/legacy_sql/` pada urutan terverifikasi.
Isinya sudah diuji: berhasil dieksekusi dari database kosong dan memuat semua
tabel/RPC yang dipanggil aplikasi Flutter.

Regenerasi + verifikasi ulang (setiap kali ada migration baru):

```powershell
cd supabase/tests
npm.cmd install --ignore-scripts
npm.cmd run build:fresh   # tulis ulang complete_fresh_setup.sql + verifikasi nol-ke-lengkap
npm.cmd run smoke:fresh   # uji fungsional: jual -> stok turun, ledger tercatat, shift terbuka
```

> Penting: snapshot ini untuk database **kosong**. Jangan dijalankan pada project
> yang sudah berisi data operasional tanpa backup.

## Supabase CLI (database existing / staging)

Folder `supabase/migrations/` hanya berisi migration dengan nama valid
`<14 digit>_<nama>.sql` dan versi yang unik. SQL legacy sudah dipindahkan ke
`supabase/archive/legacy_sql/` agar CLI tidak memperingatkan atau menjalankannya ulang.

Alur aman untuk database existing yang schema-nya sudah ada tetapi
`supabase_migrations.schema_migrations` masih kosong:

```powershell
# 1. Baca status (read-only)
supabase migration list --remote

# 2. Tandai versi yang SUDAH terbukti ada di database sebagai applied
#    (operasi ini menulis history remote; butuh approval Product Owner)
supabase migration repair --status applied <version1> <version2> ...

# 3. Lihat preview
supabase db push --dry-run --remote

# 4. Terapkan hanya migration yang benar-benar belum ada (butuh approval)
supabase db push --remote
```

Jangan menandai `applied` tanpa membandingkan objek schema aktual. Detail
inventaris dan rencana deployment ada di
`docs/operations/supabase/SUPABASE_STAGING_MIGRATION_RECOVERY_REPORT.md`.

## Urutan eksekusi sumber snapshot

Urutan ini adalah urutan yang **terbukti berjalan di database kosong**
(divalidasi otomatis oleh `supabase/tests/build_fresh_setup.mjs`).

### Baseline legacy (`supabase/archive/legacy_sql/`)

| # | File | Keterangan |
|---|------|-----------|
| 1 | `schema.sql` | Tabel awal: profiles, products, transactions, transaction_items, RLS, trigger |
| 2 | `archive/legacy_sql/create_kalkulasi_tables.sql` | Tabel expense_categories & daily_expenses, RLS, 2 kategori default (**harus sebelum #3** karena #3 meng-ALTER daily_expenses) |
| 3 | `archive/legacy_sql/add_tax_store_expense_guards.sql` | Tabel stores, kolom store_id, tax, fungsi `current_store_id()`, `set_store_id_from_profile()`, `handle_new_user()`, `guard_expense_today()`, RPC `create_transaction_with_items`, `get_daily_summaries` |
| 4 | `archive/legacy_sql/add_transfer_payment_method.sql` | Tambah 'Transfer' ke CHECK constraint payment_method |
| 5 | `archive/legacy_sql/fix_missing_subtotal_tax_columns.sql` | Kolom subtotal & tax_amount di transactions |
| 6 | `archive/legacy_sql/phase3_discount_tax_exempt_void.sql` | Kolom discount/tax_exempt/status/voided_at, RPC `create_transaction_with_items` v2, `void_transaction`, `get_daily_summaries` v2 |
| 7 | `archive/legacy_sql/fix_security_audit_final.sql` | Hardened RLS, RPC `create_transaction_with_items` v3, `void_transaction` v2, `get_daily_summaries` v3. **Catatan:** `COMMENT ON FUNCTION` di file ini tidak memakai signature sehingga gagal bila dua overload sudah ada — snapshot menggantinya dengan signature `(TEXT, INTEGER, TEXT, UUID, JSONB)` |
| 8 | `archive/legacy_sql/harden_pricing_tax_void.sql` | RPC `create_transaction_with_items` v4, `void_transaction` v3, `get_daily_summaries` v4 |
| 9 | `archive/legacy_sql/harden_create_transaction_rpc.sql` | GRANT/REVOKE permissions pada create_transaction_with_items |
| 10 | `archive/legacy_sql/create_attendance_tables.sql` | Tabel employees & attendance_records, RLS, `current_store_id()` |
| 11 | `archive/legacy_sql/secure_employee_pin.sql` | Kolom pin → pin_hash, RPC: `verify_employee_pin`, `set_employee_pin`, `create_employee`, `employee_clock_in`, `employee_clock_out` |
| 12 | `archive/legacy_sql/lock_expense_categories.sql` | Dedup kategori, UNIQUE(name), DROP policy INSERT/UPDATE/DELETE |
| 13 | `archive/legacy_sql/prepare_stock_opname.sql` | Kolom `current_stock` pada products, RPC `create_transaction_with_items` v5, `void_transaction` v4 |
| 14 | `archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql` | Dedupe overload RPC, `create_transaction_with_items` v6, `void_transaction` v5 |
| 15 | `archive/legacy_sql/create_stock_opname_tables.sql` | Tabel `stock_opname_sessions` & `stock_opname_items`, RLS, RPC `start_stock_opname_session`, `finalize_stock_opname` |

### Migration resmi (`supabase/migrations/`)

| # | File | Keterangan |
|---|------|-----------|
| 16 | `20261102000000_phase1_business_onboarding.sql` | **Phase 1** — state onboarding usaha, repair relasi akun lama, backfill legacy selektif, RPC wizard terverifikasi |
| 17 | `20261102000100_phase1_require_legacy_business_profile.sql` | **Phase 1** — koreksi toko aktif tanpa profil usaha |
| 18 | `20261103000000_phase2_01_rbac.sql` | **Phase 2** — `store_members`, `store_role_permissions`, `store_activity_log`, `has_store_permission`, `require_store_permission`, `current_store_role`, `upsert_store_member`, `deactivate_store_member` |
| 19 | `20261103000100_phase2_01b_member_backfill.sql` | **Phase 2** — backfill anggota toko lama sebagai `staff` |
| 20 | `20261103000200_phase2_02_product_metadata.sql` | **Phase 2** — kolom sku/barcode/unit/purchase_price/is_service/min_stock/is_active/track_stock |
| 21 | `20261103000300_phase2_03_stock_ledger.sql` | **Phase 2** — `stock_movements` (append-only), trigger penjaga kolom stok, `apply_stock_movement`, rewire transaksi & void |
| 22 | `20261103000400_phase2_04_purchasing.sql` | **Phase 2** — `suppliers`, `purchase_invoices`, `goods_receipts` (+items), `rpc_idempotency`, RPC purchasing |
| 23 | `20261103000500_phase2_05_stock_opname.sql` | **Phase 2** — siklus opname: count, recount, approval, posting **delta**, cancel |
| 24 | `20261103000600_phase2_06_cash_shift.sql` | **Phase 2** — `cash_shifts`, `cash_shift_movements`, `open/close_cash_shift`, `record_cash_movement`, guard void setelah shift tutup |
| 25 | `20261104000000_phase3_01_saved_orders.sql` | **Phase 3** — saved order lintas perangkat, optimistic locking, checkout atomik dan idempoten |
| 26 | `20261105000000_phase3_02_saved_order_checkout_hardening.sql` | **Phase 3 hardening** — upgrade aditif untuk checkout saved order atomik |
| 27 | `20261106000000_phase0_security_readiness.sql` | **Phase 0** — kunci `profiles.store_id`, batasi update profil, RBAC tulis produk |
| 28 | `20261106000100_phase1b_saved_order_sync.sql` | **Phase 1B** — receipt idempotent `saved_order_sync_operations`, RPC `sync_saved_order_operation` |
| 29 | `20261106000200_phase2_organization_multibranch.sql` | **Phase 2** — organizations, organization_members, branch membership, hardened `current_store_id`, RPC switch/branch management |

> Urutan 2 dan 3 WAJIB seperti di atas. README versi sebelumnya menaruh
> `add_tax_store_expense_guards.sql` lebih dulu sehingga gagal dengan
> `relation "public.daily_expenses" does not exist` pada database kosong.

## Definisi Fungsi AKTIF

Karena beberapa fungsi didefinisikan ulang di migration lebih baru (`CREATE OR REPLACE`), berikut file yang berisi **definisi terakhir/aktif**:

| Fungsi | File Definisi Aktif |
|--------|---------------------|
| `create_transaction_with_items(...)` | `archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql` (harga produk dibaca dari tabel `products`, bukan dari client) |
| `void_transaction(...)` | `archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql` |
| `get_daily_summaries(p_days)` | `archive/legacy_sql/harden_pricing_tax_void.sql` |
| `current_store_id()` | `migrations/20261106000200_phase2_organization_multibranch.sql` (hardened, membership-aware) |
| `set_store_id_from_profile()` | `archive/legacy_sql/create_attendance_tables.sql` |
| `handle_new_user()` | `migrations/20261102000000_phase1_business_onboarding.sql` |
| `guard_expense_today()` | `archive/legacy_sql/add_tax_store_expense_guards.sql` |
| `verify_employee_pin(...)` | `archive/legacy_sql/secure_employee_pin.sql` |
| `set_employee_pin(...)` | `archive/legacy_sql/secure_employee_pin.sql` |
| `create_employee(...)` | `archive/legacy_sql/secure_employee_pin.sql` |
| `employee_clock_in(...)` | `archive/legacy_sql/secure_employee_pin.sql` |
| `employee_clock_out(...)` | `archive/legacy_sql/secure_employee_pin.sql` |
| `update_updated_at_column()` | `schema.sql` |
| `start_stock_opname_session(p_session_id)` | `migrations/20261103000500_phase2_05_stock_opname.sql` |
| `finalize_stock_opname(p_session_id)` | `migrations/20261103000500_phase2_05_stock_opname.sql` |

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

- `archive/legacy_sql/` — SQL baseline yang sudah menjadi bagian schema dan snapshot. **Jangan dijalankan ulang** pada database existing.
- File lain di `archive/` — SQL lama yang sudah digantikan (mis. `migration_atomic_transaction.sql`, `migration_data_isolation.sql`). Simpan untuk referensi, jangan dijalankan.

## Sumber Kebenaran SQL

`complete_fresh_setup.sql` adalah **snapshot gabungan** untuk membuat database baru sekaligus,
dan hanya boleh diregenerasi oleh `supabase/tests/build_fresh_setup.mjs` — jangan diedit manual.
Bila snapshot dan sumber berbeda, yang berlaku adalah `migrations/` bernomor tertinggi.

## Catatan

- Semua migration resmi bersifat **idempotent** (aman dijalankan ulang pada schema yang sama).
- Jangan edit/hapus file migration yang sudah tercatat remote. Perubahan database = file migration BARU.
- Validasi nama/urutan migration otomatis: `npm.cmd test` menjalankan `migration_integrity.test.mjs`.
- Untuk mendapatkan snapshot schema aktual remote: `supabase db dump --schema public > schema.sql` (read-only, tidak mengubah history).
