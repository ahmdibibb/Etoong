# Supabase Hosted Functional Test Report (Approval #4)

**Tanggal:** 8 November 2026  
**Target Hosted:** Supabase Etoong Dev (`yxqfxlcduvbfbfyrpvbg`)  
**URL:** `https://yxqfxlcduvbfbfyrpvbg.supabase.co`  
**Branch:** `feat/phase2-multibranch`  
**Run ID Fixture:** `mw82fdwq`  
**Executor:** Automated Test Runner (`supabase/tests/hosted_functional_test.mjs`) via GoTrue Password Grant & PostgREST authenticated calls.

---

## 1. Executive Summary & Security Gates

Seluruh 10 target skenario pengujian fungsional dan otorisasi hosted pada Approval #4 telah dieksekusi 100% menggunakan token JWT autentik milik 4 role independen (`Owner A`, `Cashier A`, `Owner B`, `Cashier B`). Tidak ada service role yang digunakan untuk membuktikan otorisasi RLS. Seluruh data historis bisnis asli (4 organisasi, 4 toko, 4 profil, 7 produk, 2 transaksi, 7 item transaksi) terbukti **100% utuh tanpa kontaminasi**.

### Status Gerbang Verifikasi (Security Gates)

| Gate | Status | Catatan |
|---|:---:|---|
| **HOSTED AUTHENTICATED RLS** | **PASS** | Direct write DML ke `transactions` & `transaction_items` ditolak mutlak (403 / 42501). |
| **HOSTED TRANSACTION RPC** | **PASS** | `open_cash_shift` dan `create_transaction_with_items` sukses, stok terpotong, ledger konsisten, replay idempotent aman. |
| **HOSTED MULTI-TENANT ISOLATION** | **PASS** | Kasir A membaca data Tenant B return `[]`. Kasir A menjual produk Toko B ditolak (400). Helper probing privat/publik aman. |
| **HOSTED SAVED ORDER SYNC** | **PASS** | Create (ack v1), replay idempotent (v1), version conflict (code: conflict), soft-delete tombstone (ack v2) berhasil; isolasi tenant utuh. |
| **FIXTURE CLEANUP** | **PENDING APPROVAL** | Seluruh fixture QA dummy terisolasi rapi dengan run ID `mw82fdwq`. Rencana cleanup dependency-aware siap dieksekusi. |
| **PHASE 3 READINESS** | **GO** | Kontrak schema, otorisasi RLS, integritas multi-tenant, dan RPC transaksi remote memenuhi seluruh standar produksi. |

---

## 2. Invariant Database Bisnis Asli

Pengecekan row count data riil sebelum dan sesudah pengujian fungsional hosted:

| Entitas Data Asli | Pra-Pengujian | Pasca-Pengujian | Status |
|---|:---:|:---:|:---:|
| `public.transactions` | 2 | 2 | **UTUH (Tidak Berubah)** |
| `public.transaction_items` | 7 | 7 | **UTUH (Tidak Berubah)** |
| `public.stores` | 4 | 4 | **UTUH (Tidak Berubah)** |
| `public.organizations` | 4 | 4 | **UTUH (Tidak Berubah)** |
| `public.organization_members` | 4 | 4 | **UTUH (Tidak Berubah)** |
| `public.products` | 7 | 7 | **UTUH (Tidak Berubah)** |
| `public.profiles` | 4 | 4 | **UTUH (Tidak Berubah)** |

*Catatan: Transaksi historis asli (`INV-20261101-020100-3421` dan `INV-20261101-100952-7748`) tetap utuh dan terisolasi.*

---

## 3. Rincian Hasil 10 Targeted Functional Test Cases

### Test 1: Direct INSERT `transactions` Ditolak bagi Cashier A
- **Penguji:** Cashier Alpha (`qa_cashier_a_mw82fdwq@etoong.test`), Role: `authenticated` (kasir Store A)
- **Operasi:** REST POST `/rest/v1/transactions`
- **Payload:** `{ invoice_number: "INV-QA-HACK-mw82fdwq", total_amount: 20000, cashier_id: Cashier_A, store_id: Store_A }`
- **Expected:** Ditolak HTTP 401/403 atau SQLSTATE `42501` (permission denied).
- **Actual:** HTTP 403 Forbidden, code `42501`: `permission denied for table transactions`.
- **Hasil:** **PASS**

### Test 2: Direct INSERT `transaction_items` Ditolak bagi Cashier A
- **Penguji:** Cashier Alpha, Role: `authenticated`
- **Operasi:** REST POST `/rest/v1/transaction_items`
- **Payload:** `{ transaction_id: "...", product_id: Product_A, quantity: 1, subtotal: 20000 }`
- **Expected:** Ditolak HTTP 401/403 atau SQLSTATE `42501`.
- **Actual:** HTTP 403 Forbidden, code `42501`: `permission denied for table transaction_items`.
- **Hasil:** **PASS**

### Test 3: Buka Shift Kasir via RPC `open_cash_shift`
- **Penguji:** Cashier Alpha, Role: `authenticated`
- **Operasi:** REST POST `/rest/v1/rpc/open_cash_shift`
- **Payload:** `{ p_opening_cash: 50000, p_notes: "Shift QA Alpha mw82fdwq", p_idempotency_key: "shift-idemp-qa-alpha-mw82fdwq" }`
- **Expected:** HTTP 200, shift record tercipta dengan `status: "open"`, `opening_cash: 50000`.
- **Actual:** HTTP 200, `shift_id: 26234c14-b1d1-4c59-990a-12e829846b01`, `status: open`, `opening_cash: 50000`.
- **Hasil:** **PASS**

### Test 4: Eksekusi Transaksi Penjualan via RPC `create_transaction_with_items`
- **Penguji:** Cashier Alpha, Role: `authenticated`
- **Operasi:** REST POST `/rest/v1/rpc/create_transaction_with_items`
- **Payload:** `{ p_invoice_number: "INV-QA-A-mw82fdwq", p_total_amount: 40000, p_payment_method: "Cash", p_cashier_id: Cashier_A, p_items: [{ product_id: Product_A, quantity: 2 }], p_idempotency_key: "tx-qa-idemp-mw82fdwq" }`
- **Expected:** HTTP 200 transaksi berstatus `completed`, stok produk A berkurang dari 10 menjadi 8, ledger mencatat 1 baris mutasi `sale` dengan `quantity_delta = -2`.
- **Actual:** HTTP 200, `tx_id: bd6f8068-9593-49b2-a524-f4c02d934b00`, `status: completed`. Verifikasi database: `current_stock = 8`, `stock_movements` mencatat 1 mutasi tipe `sale` dengan delta `-2` dan balance setelahnya `8`.
- **Hasil:** **PASS**

### Test 5: Replay Idempotency RPC Transaksi
- **Penguji:** Cashier Alpha, Role: `authenticated`
- **Operasi:** REST POST `/rest/v1/rpc/create_transaction_with_items` (payload identik dengan Test 4 dan idempotency key yang sama)
- **Expected:** HTTP 200 mengembalikan transaksi eksisting yang sama tanpa pemotongan stok ganda.
- **Actual:** HTTP 200, mengembalikan `id: bd6f8068-9593-49b2-a524-f4c02d934b00`. Stok tetap `8` (tidak terjadi double deduction).
- **Hasil:** **PASS**

### Test 6: Isolasi Baca Multi-Tenant RLS
- **Penguji:** Cashier Alpha (Toko A)
- **Operasi:** REST GET terhadap resource milik Toko B:
  - `GET /rest/v1/transactions?store_id=eq.{Store_B}`
  - `GET /rest/v1/products?store_id=eq.{Store_B}`
  - `GET /rest/v1/organizations?id=eq.{Org_B}`
- **Expected:** Seluruh query mengembalikan array kosong `[]` (RLS memfilter baris tanpa membocorkan eksistensi data tenant lain).
- **Actual:** `transactions: []`, `products: []`, `organizations: []`.
- **Hasil:** **PASS**

### Test 7: Penjualan Lintas Tenant Ditolak
- **Penguji:** Cashier Alpha (Toko A)
- **Operasi:** REST POST `/rest/v1/rpc/create_transaction_with_items` mencoba menjual produk milik Toko B (`Product_B`)
- **Payload:** `{ p_invoice_number: "INV-QA-CROSS-mw82fdwq", p_items: [{ product_id: Product_B, quantity: 1 }] }`
- **Expected:** Ditolak HTTP 400 / 403 / 404 (produk bukan milik toko kasir).
- **Actual:** HTTP 400 Bad Request, message: `Produk tidak ditemukan atau bukan milik toko ini`.
- **Hasil:** **PASS**

### Test 8: Probing Helper Otorisasi & Privilege Escalation Denial
- **Penguji:** Cashier Alpha (bukan admin/owner)
- **Operasi Probing & Eskalasi:**
  1. `POST /rest/v1/rpc/can_access_store` (target Store B, user Cashier A) $\rightarrow$ Actual: `false`.
  2. `POST /rest/v1/rpc/can_access_store` (target Store B, user Cashier B) $\rightarrow$ Actual: `false`.
  3. `POST /rest/v1/rpc/organization_role_of` (target Org B, user Cashier B) $\rightarrow$ Actual: `null`.
  4. `POST /rest/v1/rpc/update_organization_profile` (nama baru Org A) $\rightarrow$ Ditolak HTTP 400/403, code `42501`: `Akses organisasi ditolak`.
  5. `POST /rest/v1/rpc/upsert_organization_member` (eskalasi role admin) $\rightarrow$ Ditolak HTTP 400/403, code `42501`: `Hanya owner yang dapat mengelola anggota organisasi`.
  6. `POST /rest/v1/rpc/private_can_access_store` $\rightarrow$ Ditolak HTTP 404/403 (fungsi privat skema tidak terekspos ke PostgREST).
- **Hasil:** **PASS**

### Test 9: Saved Order Sync Penuh (Create, Replay, Conflict, Tombstone, Isolation)
- **Penguji:** Cashier Alpha & Cashier Beta
- **Operasi Sync:**
  1. **Create Order:** `saved_order.upsert` (v1) $\rightarrow$ HTTP 200, `outcome: "acknowledged"`, `aggregate_version: 1`, `aggregate_id: b3704c13-7e38-4362-98c5-f37ba81d75c4`.
  2. **Replay Idempotency:** Payload & `operation_id` sama $\rightarrow$ HTTP 200, `outcome: "acknowledged"`, aggregate ID identik.
  3. **Version Conflict:** Update dengan `expected_version: 0` (stale) $\rightarrow$ HTTP 200, `outcome: "conflict"`, receipt tercatat.
  4. **Soft-Delete (Tombstone):** `saved_order.delete` dengan `expected_version: 1` $\rightarrow$ HTTP 200, `outcome: "acknowledged"`, `aggregate_version: 2`, `status: "cancelled"`.
  5. **Cross-Tenant Isolation:** Kasir B membaca `GET /rest/v1/saved_orders?store_id=eq.{Store_A}` $\rightarrow$ Return `[]`.
- **Hasil:** **PASS**

### Test 10: Verifikasi Integritas Data Bisnis Asli
- **Penguji:** Read-Only Verification Engine
- **Operasi:** SQL verifikasi pengecualian fixture dummy terhadap data asli
- **Expected:** 2 transaksi asli, 7 item asli, 4 toko asli, 4 organisasi asli, 4 member asli, 7 produk asli, 4 profil asli.
- **Actual:** 100% cocok presisi (`transactions: 2, items: 7, stores: 4, orgs: 4, members: 4, products: 7, profiles: 4`).
- **Hasil:** **PASS**

---

## 4. Manifest Fixture Aktif (`mw82fdwq`)

Berikut adalah seluruh resource dummy yang dibuat selama sesi pengujian fungsional dan saat ini berada di remote hosted database:

### A. Auth Accounts (`auth.users`)
- **Owner Alpha:** `531b1945-6dbe-4ae4-a772-6ca5834a06cd` (`qa_owner_a_mw82fdwq@etoong.test`)
- **Cashier Alpha:** `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` (`qa_cashier_a_mw82fdwq@etoong.test`)
- **Owner Beta:** `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` (`qa_owner_b_mw82fdwq@etoong.test`)
- **Cashier Beta:** `6b1a32fc-b556-4965-9aee-09f5318e13ee` (`qa_cashier_b_mw82fdwq@etoong.test`)

### B. Organizations & Stores (`public.organizations`, `public.stores`)
- **Org Alpha:** `531b1945-6dbe-4ae4-a772-6ca5834a06cd` (`QA Org Alpha (Approval #4)`)
- **Store Alpha:** `531b1945-6dbe-4ae4-a772-6ca5834a06cd` (`QA Store Alpha Branch 1`)
- **Org Beta:** `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` (`QA Org Beta (Approval #4)`)
- **Store Beta:** `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` (`QA Store Beta Branch 1`)
- **Auto-generated Default Stores (Cashiers):**
  - Store Cashier A: `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` (`Toko baru`)
  - Store Cashier B: `6b1a32fc-b556-4965-9aee-09f5318e13ee` (`Toko baru`)

### C. Products (`public.products`)
- **Product A (Kopi Susu QA Alpha):** `7a71e852-a364-45e5-a061-8303dca227e0`
- **Product B (Teh Tarik QA Beta):** `9ebc848b-c944-46ff-83a7-13e88fcc86c2`

### D. Operational & Transactional Records
- **Cash Shift A:** `26234c14-b1d1-4c59-990a-12e829846b01` (`Shift QA Alpha mw82fdwq`)
- **Transaction A:** `bd6f8068-9593-49b2-a524-f4c02d934b00` (`INV-QA-A-mw82fdwq`)
- **Transaction Items:** 1 item (`Kopi Susu QA Alpha`, qty: 2)
- **Stock Movements:**
  - `266e550e-62a1-4768-8f38-ddf8594938fd` (Product A, opening_balance: +10)
  - `d20cee5d-5eea-497e-addf-ab2c3f700e75` (Product B, opening_balance: +10)
  - `f36e8d5f-0f98-4af7-a40b-6eb714a9b04e` (Product A, sale: -2)
- **Saved Orders:** `b3704c13-7e38-4362-98c5-f37ba81d75c4` (`Meja QA 1`)
- **Saved Order Sync Ops:** 3 operasi receipts (`sync-op-qa-mw82fdwq`, `-conflict`, `-del`)

---

## 5. Dependency-Aware Fixture Cleanup Plan (Pending Approval)

Sesuai aturan keamanan, penghapusan fixture **tidak dieksekusi secara otomatis** dan saat ini berstatus **PENDING APPROVAL**.

### Urutan Penghapusan (Foreign Key Dependency Safe)
1. Hapus transaksi & item QA:
   ```sql
   DELETE FROM public.transaction_items WHERE product_name LIKE '%QA %';
   DELETE FROM public.transactions WHERE invoice_number LIKE '%mw82fdwq%';
   ```
2. Hapus saved order & sync receipts:
   ```sql
   DELETE FROM public.saved_order_sync_operations WHERE operation_id LIKE '%mw82fdwq%';
   DELETE FROM public.saved_orders WHERE id = 'b3704c13-7e38-4362-98c5-f37ba81d75c4';
   ```
3. Hapus stock movements & cash shifts:
   ```sql
   DELETE FROM public.stock_movements WHERE product_id IN ('7a71e852-a364-45e5-a061-8303dca227e0', '9ebc848b-c944-46ff-83a7-13e88fcc86c2');
   DELETE FROM public.cash_shifts WHERE notes LIKE '%mw82fdwq%';
   ```
4. Hapus products QA:
   ```sql
   DELETE FROM public.products WHERE id IN ('7a71e852-a364-45e5-a061-8303dca227e0', '9ebc848b-c944-46ff-83a7-13e88fcc86c2');
   ```
5. Hapus relasi store members:
   ```sql
   DELETE FROM public.store_members WHERE user_id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
   ```
6. Putus FK organisasi dan profil dummy:
   ```sql
   UPDATE public.profiles SET store_id = NULL WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
   DELETE FROM public.stores WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
   DELETE FROM public.organization_members WHERE user_id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
   DELETE FROM public.organizations WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
   DELETE FROM public.profiles WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
   ```
7. Hapus pengguna via GoTrue Admin API:
   - `DELETE /auth/v1/admin/users/531b1945-6dbe-4ae4-a772-6ca5834a06cd`
   - `DELETE /auth/v1/admin/users/732e4734-f314-49d4-8ef9-d0ab5ecc5f58`
   - `DELETE /auth/v1/admin/users/3bb4bc65-d719-4fcd-8d67-ea9569bda3e4`
   - `DELETE /auth/v1/admin/users/6b1a32fc-b556-4965-9aee-09f5318e13ee`
