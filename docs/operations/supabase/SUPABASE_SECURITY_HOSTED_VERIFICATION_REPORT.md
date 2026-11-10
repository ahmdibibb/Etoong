# ETOONG / KOPRAS — POST-DEPLOYMENT HOSTED SECURITY VERIFICATION REPORT

**Repository:** `D:\Etoong`  
**Git Branch:** `feat/phase2-multibranch` (HEAD `9fb90ab`)  
**Target Hosted:** Supabase Etoong Dev (`yxqfxlcduvbfbfyrpvbg`)  
**Environment Tier:** `production` (Supabase linked tier)  
**Supabase CLI:** `v3.0.0` (Scoop shim)  
**Executed Migration:** `20261108000000_phase2_07_security_forward_fix.sql`  
**Reference Backup:** `D:\Etoong-db-backups\20261108_014210`  
**Mode:** READ-ONLY HOSTED POST-DEPLOYMENT AUDIT  

---

## Ringkasan Eksekutif

Pasca-eksekusi Approval #3 oleh Product Owner pada target Supabase Etoong Dev (`yxqfxlcduvbfbfyrpvbg`), audit inspeksi read-only telah dijalankan terhadap katalog PostgreSQL hosted, hak akses peran (grants & column privileges), RLS policies, integritas data historis, dan status migrasi.

| Domain Verifikasi | Status | Ringkasan Bukti |
|---|---|---|
| **1. HOSTED SECURITY SCHEMA** | **PASS** | 15/15 migrations applied (0 pending), 5 CHECK constraints valid, trigger expense & 2 index kehadiran aktif, legacy store & tx write policies terhapus |
| **2. HOSTED GRANTS/RLS INSPECTION** | **PASS** | Direct DML pada `transactions`/`transaction_items` tertutup total (tabel & kolom), 5 RPC org write tertutup bagi anon/PUBLIC, 4 private helper terkunci owner-only, public helper menolak probing |
| **3. BUSINESS DATA INTEGRITY** | **PASS** | Row counts seluruh 29 tabel 100% identik dengan baseline backup (2 tx, 7 items, 4 stores, 4 orgs, 4 members, 7 products, 4 profiles), 0 data loss / corrupt |
| **4. FUNCTIONAL AUTHENTICATED TESTS** | **BLOCKED / NOT RUN** | Dibatasi secara sadar sesuai aturan read-only; menunggu izin Approval #4 untuk pengujian end-to-end dengan dummy JWT |
| **5. REMAINING RISKS & DRIFT** | **LOW / ACCEPTABLE** | Sisa drift diklasifikasikan ke tingkat resiko rendah/positif (redundansi trigger expense aman, ketiadaan direct write policy kehadiran justru memperketat RPC-only) |

---

## 1. HOSTED SECURITY SCHEMA: PASS

### 1.1 Status Migrasi Hosted (15/15 Applied, 0 Pending)
- **Katalog `supabase_migrations.schema_migrations`:**
  1. `20261102000000` (phase1_business_onboarding)
  2. `20261102000100` (phase1_require_legacy_business_profile)
  3. `20261103000000` (phase2_01_rbac)
  4. `20261103000100` (phase2_01b_member_backfill)
  5. `20261103000200` (phase2_02_product_metadata)
  6. `20261103000300` (phase2_03_stock_ledger)
  7. `20261103000400` (phase2_04_purchasing)
  8. `20261103000500` (phase2_05_stock_opname)
  9. `20261103000600` (phase2_06_cash_shift)
  10. `20261104000000` (phase3_01_saved_orders)
  11. `20261105000000` (phase3_02_saved_order_checkout_hardening)
  12. `20261106000000` (phase0_security_readiness)
  13. `20261106000100` (phase1b_saved_order_sync)
  14. `20261106000200` (phase2_organization_multibranch)
  15. `20261108000000` (phase2_07_security_forward_fix)
- **Dry-run konfirmasi:** `supabase db push --dry-run --remote`
  ```json
  {
    "upToDate": true,
    "dryRun": true,
    "migrations": [],
    "seeds": [],
    "roles": [],
    "message": "Remote database is up to date."
  }
  ```

### 1.2 Validitas 5 CHECK Constraints Kritis
Seluruh constraint berstatus `convalidated = true` pada katalog `pg_constraint`:
1. `stores.stores_tax_rate_range`: `CHECK (((tax_rate >= (0)::numeric) AND (tax_rate <= (100)::numeric)))` — **VALID**
2. `transactions.transactions_payment_method_check`: `CHECK ((payment_method = ANY (ARRAY['Cash'::text, 'EDC'::text, 'Transfer'::text])))` — **VALID**
3. `transactions.transactions_status_check`: `CHECK ((status = ANY (ARRAY['completed'::text, 'voided'::text])))` — **VALID**
4. `transactions.transactions_discount_non_negative`: `CHECK ((discount_amount >= 0))` — **VALID**
5. `transaction_items.transaction_items_discount_non_negative`: `CHECK ((discount_amount >= 0))` — **VALID**

### 1.3 Trigger Pengeluaran & Index Kehadiran
- **Trigger `guard_expense_today` pada `public.daily_expenses`:**
  - Status: Aktif (`tgenabled = 'O'`)
  - Definisi: `CREATE TRIGGER guard_expense_today BEFORE INSERT OR DELETE OR UPDATE ON public.daily_expenses FOR EACH ROW EXECUTE FUNCTION guard_expense_today()`
  - Fungsi: `public.guard_expense_today()` (`SECURITY INVOKER`, `search_path = pg_catalog, public`)
- **Index `public.attendance_records`:**
  - `idx_attendance_one_per_day`: `UNIQUE (employee_id, ((clock_in AT TIME ZONE 'Asia/Jakarta')::date))` — **TERSEDIA**
  - `idx_attendance_store_clockin`: `INDEX (store_id, clock_in)` — **TERSEDIA**
  - `idx_attendance_records_store_emp`: `INDEX (store_id, employee_id, clock_in)` — **TERSEDIA**

### 1.4 Ketiadaan Legacy Store & Transaction Write Policies
Query terhadap `pg_policies` membuktikan seluruh policy legacy berikut telah terhapus (`0 rows found`):
- `stores`: `Store can create own store` (DROPPED)
- `stores`: `Store can update own store` (DROPPED)
- `transactions`: `Store can create transactions` (DROPPED)
- `transactions`: `Store can update transactions` (DROPPED)
- `transaction_items`: `Store can insert transaction items` (DROPPED)

---

## 2. HOSTED GRANTS/RLS INSPECTION: PASS

### 2.1 Hak Akses DML Tabel Bisnis (Least-Privilege)
Hasil inspeksi langsung terhadap katalog hak akses PostgreSQL (`has_table_privilege`):

| Tabel | Role | SELECT | INSERT | UPDATE | DELETE | Keterangan |
|---|---|---|---|---|---|---|
| `transactions` | `anon` | **false** | **false** | **false** | **false** | Terkunci total |
| `transactions` | `authenticated` | **true** | **false** | **false** | **false** | Read-only; write hanya via SECURITY DEFINER RPC |
| `transaction_items` | `anon` | **false** | **false** | **false** | **false** | Terkunci total |
| `transaction_items` | `authenticated` | **true** | **false** | **false** | **false** | Read-only; write hanya via SECURITY DEFINER RPC |
| `organizations` | `anon` | **false** | **false** | **false** | **false** | Terkunci total |
| `organizations` | `authenticated` | **true** | **false** | **false** | **false** | Read-only; write hanya via RPC org |
| `organization_members` | `anon` | **false** | **false** | **false** | **false** | Terkunci total |
| `organization_members` | `authenticated` | **true** | **false** | **false** | **false** | Read-only; write hanya via RPC org |
| `organization_backfill_issues` | `anon` | **false** | **false** | **false** | **false** | Terkunci total |
| `organization_backfill_issues` | `authenticated` | **false** | **false** | **false** | **false** | Internal owner-only |

### 2.2 Effective Column Privileges
- Query `pg_attribute` dengan filter `attacl IS NOT NULL` pada tabel di atas menghasilkan **0 baris**.
- Query `has_column_privilege` untuk hak `INSERT` dan `UPDATE` menghasilkan **0 kolom terbuka** bagi `anon` maupun `authenticated`.
- Tidak ada celah modifikasi parsial lewat kolom direct DML.

### 2.3 Hak Eksekusi 5 RPC Organisasi
Hasil query `has_function_privilege(..., 'EXECUTE')`:

| Routine Name | PUBLIC (0) | anon | authenticated | Status |
|---|---|---|---|---|
| `update_organization_profile(uuid, text)` | **false** | **false** | **true** | Aman |
| `update_branch_profile(uuid, text, text, text, text, boolean)` | **false** | **false** | **true** | Aman |
| `set_branch_active(uuid, boolean)` | **false** | **false** | **true** | Aman |
| `upsert_organization_member(uuid, text, text)` | **false** | **false** | **true** | Aman |
| `deactivate_organization_member(uuid, uuid)` | **false** | **false** | **true** | Aman |

### 2.4 Hak Eksekusi 4 Private Authorization Helpers
Internal helpers yang menangani otorisasi arbitrary user ID tertutup total bagi API client:

| Private Helper | PUBLIC (0) | anon | authenticated | Status |
|---|---|---|---|---|
| `private_organization_role_of(uuid, uuid)` | **false** | **false** | **false** | Terkunci |
| `private_can_access_store(uuid, uuid)` | **false** | **false** | **false** | Terkunci |
| `private_store_role_of(uuid, uuid)` | **false** | **false** | **false** | Terkunci |
| `private_has_store_permission(uuid, text, uuid)` | **false** | **false** | **false** | Terkunci |

### 2.5 Public Authorization Helpers Menolak Arbitrary User Probing
Definisi fungsi pada katalog PostgreSQL hosted (`pg_get_functiondef`):
- `can_access_store`:
  ```sql
  WHEN auth.uid() IS NULL THEN FALSE
  WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN FALSE
  ELSE public.private_can_access_store(p_store_id, auth.uid())
  ```
- `has_store_permission`:
  ```sql
  WHEN auth.uid() IS NULL THEN FALSE
  WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN FALSE
  ELSE public.private_has_store_permission(p_store_id, p_permission, auth.uid())
  ```
- `organization_role_of` & `store_role_of`:
  ```sql
  WHEN auth.uid() IS NULL THEN NULL
  WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN NULL
  ELSE public.private_*(..., auth.uid())
  ```
User API tidak dapat memanfaatkan helper publik untuk melakukan enumerasi atau probing terhadap hak akses pengguna lain.

---

## 3. BUSINESS DATA INTEGRITY: PASS

### 3.1 Rekonsiliasi Row Count (Hosted Remote vs Backup Pre-Deployment)
Setiap tabel publik di remote dibandingkan dengan manifest backup `D:\Etoong-db-backups\20261108_014210\manifest.json`:

| Nama Tabel | Baris Backup | Baris Hosted Remote | Status Rekonsiliasi |
|---|---|---|---|
| `transactions` | 2 | 2 | **IDENTIK** |
| `transaction_items` | 7 | 7 | **IDENTIK** |
| `stores` | 4 | 4 | **IDENTIK** |
| `products` | 7 | 7 | **IDENTIK** |
| `profiles` | 4 | 4 | **IDENTIK** |
| `organizations` | 4 | 4 | **IDENTIK** |
| `organization_members` | 4 | 4 | **IDENTIK** |
| `organization_backfill_issues` | 0 | 0 | **IDENTIK** |
| `attendance_records` | 0 | 0 | **IDENTIK** |
| `cash_shifts` | 0 | 0 | **IDENTIK** |
| `cash_shift_movements` | 0 | 0 | **IDENTIK** |
| `daily_expenses` | 0 | 0 | **IDENTIK** |
| `employees` | 0 | 0 | **IDENTIK** |
| `expense_categories` | 0 | 0 | **IDENTIK** |
| `goods_receipts` | 0 | 0 | **IDENTIK** |
| `goods_receipt_items` | 0 | 0 | **IDENTIK** |
| `legacy_account_repair_issues` | 0 | 0 | **IDENTIK** |
| `purchase_invoices` | 0 | 0 | **IDENTIK** |
| `purchase_invoice_items` | 0 | 0 | **IDENTIK** |
| `rpc_idempotency` | 1 | 1 | **IDENTIK** |
| `saved_orders` | 0 | 0 | **IDENTIK** |
| `saved_order_sync_operations` | 0 | 0 | **IDENTIK** |
| `stock_movements` | 0 | 0 | **IDENTIK** |
| `stock_opname_items` | 0 | 0 | **IDENTIK** |
| `stock_opname_sessions` | 1 | 1 | **IDENTIK** |
| `store_activity_log` | 0 | 0 | **IDENTIK** |
| `store_members` | 4 | 4 | **IDENTIK** |
| `store_role_permissions` | 56 | 56 | **IDENTIK** |
| `suppliers` | 0 | 0 | **IDENTIK** |

### 3.2 Audit Data Transaksi Historis
Kedua transaksi historis dan 7 item transaksi diverifikasi nilai kolomnya terhadap `transactions.jsonl` dan `transaction_items.jsonl`:
- **Transaksi 1 (`71f28068-0045-46aa-907a-5ed8800639d3`):**
  - Invoice: `INV-20261101-020100-3421`
  - Subtotal/Total: `221912`, Tax: `0`, Discount: `0`, Payment: `Cash`, Status: `completed`
  - 5 Item: `bac8853a` (32123), `85196d63` (123123), `451f8b4c` (22222), `4f89b8a0` (22222), `931914e6` (22222)
  - Seluruh data utuh dan identik.
- **Transaksi 2 (`ffa8f306-7746-435e-9aff-8b7576f772cf`):**
  - Invoice: `INV-20261101-100952-7748`
  - Subtotal/Total: `125000`, Tax: `0`, Discount: `0`, Payment: `EDC`, Status: `completed`
  - 2 Item: `6d7773b0` (110000), `6db4aeae` (15000)
  - Seluruh data utuh dan identik.

### 3.3 Status Backfill Organisasi
- Organisasi aktif: 4
- Cabang (Stores): 4
- Keanggotaan Owner: 4 (1:1 owner per organisasi)
- `organization_backfill_issues`: 0 isu tersisa.

---

## 4. FUNCTIONAL AUTHENTICATED TESTS: NOT RUN / BLOCKED

| Parameter | Status | Catatan |
|---|---|---|
| Status Pengujian Fungsional Hosted | **NOT RUN / BLOCKED** | Dibatasi secara sadar oleh instruksi keamanan |
| Alasan Pemblokiran | Prosedur read-only post-deployment melarang penulisan baris atau pemanggilan write RPC dengan token autentikasi pada environment hosted tanpa izin persetujuan khusus | Menghindari polusi data atau side-effect pada instance Supabase Etoong Dev |
| Verifikasi Lokal Ekivalen | **PASS (115/115)** | `npm test` di `supabase/tests` menguji end-to-end pemanggilan RPC via role `authenticated` & `anon` pada emulator PGlite |
| Verifikasi Aplikasi Klien | **PASS (108/108)** | `flutter test` dan `flutter analyze` bersih (0 warning/error) |

---

## 5. REMAINING RISKS & KLASIFIKASI DRIFT SKEMA

Perbandingan struktural antara snapshot lokal fresh (`complete_fresh_setup.sql`) dan remote hosted Supabase menghasilkan drift berikut, yang diklasifikasikan berdasarkan dampak operasional:

### 5.1 Redundant Trigger: `daily_expenses` (Resiko: NEUTRAL)
- **Temuan:** Pada remote terdapat 2 trigger yang menjalankan fungsi yang sama:
  1. `trg_guard_expense_today` (warisan dari `add_tax_store_expense_guards.sql`)
  2. `guard_expense_today` (dibuat ulang pada migrasi 15)
- **Dampak:** NEUTRAL. Kedua trigger berjenis `BEFORE INSERT OR UPDATE OR DELETE` dan memanggil `guard_expense_today()`. Fungsi ini bersifat idempoten (`NEW.expense_date := v_today`). Eksekusi ganda menghasilkan output yang sama tanpa error atau pembengkakan data.

### 5.2 Policy Kehadiran & Karyawan (Resiko: POSITIVE / HARDENED)
- **Temuan:** Fresh setup lokal memiliki policy direct write legacy (`Store can create attendance`, `Store can update attendance`, `Store can create employees`), sedangkan remote hosted **TIDAK** memilikinya.
- **Dampak:** POSITIVE SECURITY IMPACT. Remote hosted secara konsisten menerapkan RPC-only write (`employee_clock_in`, `employee_clock_out`, `upsert_employee_with_pin`). Tidak adanya policy direct INSERT/UPDATE pada remote menutup celah manipulasi kehadiran langsung dari client.

### 5.3 Auxiliary Non-Unique Indexes (Resiko: LOW PERFORMANCE AT HIGH VOLUME)
- **Temuan:** Fresh setup mendefinisikan beberapa index non-unique pembantu (misal `idx_daily_expenses_category`, `idx_transactions_cashier`, `idx_products_category`), sedangkan remote hosted memiliki index penutup lain (misal `idx_transaction_items_tx`, `idx_attendance_records_store_emp`).
- **Dampak:** LOW. Volume data remote saat ini sangat kecil (2 transaksi, 7 item, 0 pengeluaran). Primary keys dan foreign keys yang ada sudah terindeks. Query aplikasi Flutter tidak mengalami perlambatan.

### 5.4 Foreign Key Naming & Relaxed Category Check (Resiko: LOW / COMPATIBLE)
- **Temuan:** Foreign key `profiles.store_id` bernama `fk_profiles_store` di remote vs `profiles_store_id_fkey` di fresh snapshot. Tabel `products` di remote tidak memiliki constraint kaku `category IN ('Makanan', 'Minuman', 'Snack')` karena telah disesuaikan di Phase 2.
- **Dampak:** LOW / COMPATIBLE. Validasi integritas relasi tetap berjalan normal dan kompatibel dengan metadata kategori dinamis aplikasi.

---

## Rencana Approval #4: Usulan Pengujian JWT Dummy Terisolasi

Untuk membuktikan secara tuntas bahwa fungsi mutasi penjualan, pembatasan otorisasi, dan penolakan direct write beroperasi tepat di hosted Supabase tanpa mencemari data operasional, berikut diajukan rencana kerja terisolasi untuk **Approval #4**:

### Langkah-Langkah Pengujian yang Diusulkan:
1. **Pembuatan Identitas Dummy Terisolasi:**
   - Daftarkan akun auth pengujian sementara: `qa_dummy_pos@etoong.local` (atau gunakan service role untuk menyuntikkan user auth pengujian terisolasi).
   - Bentuk branch uji khusus `Cabang Dummy QA` di bawah organisasi yang bersangkutan, atau gunakan store uji mandiri.
2. **Uji Penolakan Direct Client Write (Negatif):**
   - Menggunakan JWT dummy kasir: kirim request direct Supabase Client `supabase.from('transactions').insert(...)`.
   - **Kriteria Keberhasilan:** Ditolak oleh PostgreSQL dengan kode error `42501 (permission denied for table transactions)`.
   - Kirim request direct `supabase.from('transaction_items').insert(...)`.
   - **Kriteria Keberhasilan:** Ditolak dengan kode error `42501`.
3. **Uji Mutasi Penjualan Sah via RPC (Positif):**
   - Buka cash shift dummy via `open_cash_shift`.
   - Jalankan checkout via RPC `create_transaction_with_items`.
   - **Kriteria Keberhasilan:** Transaksi berhasil tercatat, saldo ledger mutasi bertambah/berkurang sesuai, shift mencatat omset tunai.
4. **Uji Penolakan Probing User Lain:**
   - Panggil RPC helper `public.can_access_store(p_store_id, 'uuid-milik-orang-lain')`.
   - **Kriteria Keberhasilan:** Mengembalikan `false`.
5. **Pembersihan Fixture Terisolasi (Tear-down):**
   - Seluruh baris transaksi dummy, pergerakan shift dummy, dan user dummy dibersihkan kembali secara terprogram sehingga remote database kembali bersih.

---

**Laporan Disusun:** 08 November 2026  
**Status Akhir:** READY FOR APPROVAL #4
