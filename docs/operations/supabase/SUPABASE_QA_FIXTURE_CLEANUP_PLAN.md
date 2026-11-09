# Supabase QA Fixture Cleanup Plan (Run ID: `mw82fdwq`)

**Target Proyek:** Supabase Etoong Dev (`yxqfxlcduvbfbfyrpvbg`)  
**Basis URL:** `https://yxqfxlcduvbfbfyrpvbg.supabase.co`  
**Branch:** `feat/phase2-multibranch`  
**Run ID:** `mw82fdwq`  
**Status Eksekusi Hosted:** **COMPLETED & VERIFIED (PASS)** (Dieksekusi sukses melalui Approval #5)

---

## 1. Exact Fixture Inventory (Audit Lengkap 100% Berbasis Exact ID)

Audit read-only menyeluruh terhadap seluruh skema (`auth` dan `public`) menemukan total **37 baris QA fixture** aktif yang berakar dari run `mw82fdwq`:

| No | Skema & Tabel | Exact Primary Key / Composite Key | Metadata / Kepemilikan |
|:---:|---|---|---|
| 1 | `auth.users` | `531b1945-6dbe-4ae4-a772-6ca5834a06cd` | `qa_owner_a_mw82fdwq@etoong.test` |
| 2 | `auth.users` | `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` | `qa_cashier_a_mw82fdwq@etoong.test` |
| 3 | `auth.users` | `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` | `qa_owner_b_mw82fdwq@etoong.test` |
| 4 | `auth.users` | `6b1a32fc-b556-4965-9aee-09f5318e13ee` | `qa_cashier_b_mw82fdwq@etoong.test` |
| 5 | `public.profiles` | `531b1945-6dbe-4ae4-a772-6ca5834a06cd` | Full Name: `QA Owner Alpha` |
| 6 | `public.profiles` | `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` | Full Name: `QA Cashier Alpha` |
| 7 | `public.profiles` | `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` | Full Name: `QA Owner Beta` |
| 8 | `public.profiles` | `6b1a32fc-b556-4965-9aee-09f5318e13ee` | Full Name: `QA Cashier Beta` |
| 9 | `public.organizations` | `531b1945-6dbe-4ae4-a772-6ca5834a06cd` | `QA Org Alpha (Approval #4)` |
| 10 | `public.organizations` | `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` | `QA Org Beta (Approval #4)` |
| 11 | `public.organizations` | `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` | `Toko baru` (auto trigger kasir A) |
| 12 | `public.organizations` | `6b1a32fc-b556-4965-9aee-09f5318e13ee` | `Toko baru` (auto trigger kasir B) |
| 13 | `public.stores` | `531b1945-6dbe-4ae4-a772-6ca5834a06cd` | `QA Store Alpha Branch 1` |
| 14 | `public.stores` | `3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` | `QA Store Beta Branch 1` |
| 15 | `public.stores` | `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` | `Toko baru` (auto trigger kasir A) |
| 16 | `public.stores` | `6b1a32fc-b556-4965-9aee-09f5318e13ee` | `Toko baru` (auto trigger kasir B) |
| 17 | `public.organization_members` | `(531b1945..., 531b1945...)` | Owner A di Org A (`role: owner`) |
| 18 | `public.organization_members` | `(3bb4bc65..., 3bb4bc65...)` | Owner B di Org B (`role: owner`) |
| 19 | `public.organization_members` | `(732e4734..., 732e4734...)` | Cashier A di default Org (`owner`) |
| 20 | `public.organization_members` | `(6b1a32fc..., 6b1a32fc...)` | Cashier B di default Org (`owner`) |
| 21 | `public.store_members` | `d4e857db-d17e-4d56-a4a5-2fcaa5026501` | Owner A di Store A (`owner`) |
| 22 | `public.store_members` | `4bcb37c1-3c59-4c47-809e-3e9bf5eac303` | Owner B di Store B (`owner`) |
| 23 | `public.store_members` | `267d0785-d9b5-422f-aaa9-61f3e4e51548` | Cashier A di default Store (`owner`) |
| 24 | `public.store_members` | `502511a9-6912-4ab0-ab1d-53b109e29ee3` | Cashier B di default Store (`owner`) |
| 25 | `public.store_members` | `349addf5-1be6-41da-a61a-a68f2e44627c` | Cashier A di Store A (`cashier`) |
| 26 | `public.store_members` | `e05f9df6-eb24-489d-9ac1-2df9a160e0b5` | Cashier B di Store B (`cashier`) |
| 27 | `public.products` | `7a71e852-a364-45e5-a061-8303dca227e0` | `Kopi Susu QA Alpha` (Store A) |
| 28 | `public.products` | `9ebc848b-c944-46ff-83a7-13e88fcc86c2` | `Teh Tarik QA Beta` (Store B) |
| 29 | `public.stock_movements` | `266e550e-62a1-4768-8f38-ddf8594938fd` | `opening_balance` (+10) Product A |
| 30 | `public.stock_movements` | `d20cee5d-5eea-497e-addf-ab2c3f700e75` | `opening_balance` (+10) Product B |
| 31 | `public.stock_movements` | `f36e8d5f-0f98-4af7-a40b-6eb714a9b04e` | `sale` (-2) Product A via Tx A |
| 32 | `public.cash_shifts` | `26234c14-b1d1-4c59-990a-12e829846b01` | `Shift QA Alpha mw82fdwq` |
| 33 | `public.store_activity_log` | `cffc5709-7368-4bb4-8041-f45881375131` | `shift.opened` (Actor: Cashier A) |
| 34 | `public.rpc_idempotency` | `664e96a4-6aa7-4708-96a6-5d3b389d650e` | `open_cash_shift` idempotency |
| 35 | `public.rpc_idempotency` | `d4705480-d3f5-4c80-8217-f6b33ca796bb` | `create_transaction` idempotency |
| 36 | `public.transactions` | `bd6f8068-9593-49b2-a524-f4c02d934b00` | `INV-QA-A-mw82fdwq` |
| 37 | `public.transaction_items` | `808b2b4e-2c3f-41b4-91ce-4354e1a2bd50` | `Kopi Susu QA Alpha` (Qty 2) |
| 38 | `public.saved_orders` | `b3704c13-7e38-4362-98c5-f37ba81d75c4` | `Meja QA 1` (Status: `cancelled`) |
| 39 | `public.saved_order_sync_operations` | `(732e4734..., 531b1945..., 'sync-op-qa-mw82fdwq')` | `saved_order.upsert` (v1 ack) |
| 40 | `public.saved_order_sync_operations` | `(732e4734..., 531b1945..., 'sync-op-qa-mw82fdwq-conflict')` | `saved_order.upsert` (conflict) |
| 41 | `public.saved_order_sync_operations` | `(732e4734..., 531b1945..., 'sync-op-qa-mw82fdwq-del')` | `saved_order.delete` (v2 ack) |

*Catatan: 4 baris `auth.identities` dan 4 baris `auth.sessions` terhubung langsung ke 4 `auth.users` dan akan dihapus otomatis melalui GoTrue Admin API.*

---

## 2. Missing / Untracked QA Records yang Ditemukan

Audit mendalam terhadap seluruh 29 tabel skema `public` menemukan **4 tabel tambahan** yang mencatat baris operasional otomatis selama pengujian dan sebelumnya **tidak tercatat** pada manifest awal:

1. **`public.store_activity_log` (1 baris):**
   - ID: `cffc5709-7368-4bb4-8041-f45881375131`
   - Dibuat otomatis oleh RPC `open_cash_shift` saat kasir membuka shift.
2. **`public.rpc_idempotency` (2 baris):**
   - ID: `664e96a4-6aa7-4708-96a6-5d3b389d650e` (scope: `open_cash_shift`)
   - ID: `d4705480-d3f5-4c80-8217-f6b33ca796bb` (scope: `create_transaction`)
   - Dibuat otomatis untuk mencegah double-entry.
3. **`public.organizations` & `public.stores` Default Kasir (4 baris):**
   - ID: `732e4734-f314-49d4-8ef9-d0ab5ecc5f58` & `6b1a32fc-b556-4965-9aee-09f5318e13ee`
   - Dibuat otomatis oleh trigger `handle_new_user` & `ensure_store_organization` dengan nama default `"Toko baru"`.
4. **`public.organization_members` Default Kasir (2 baris):**
   - Hubungan membership pemilik default toko kasir yang dibuat oleh trigger.

Seluruh entitas ini telah dimasukkan ke dalam **Allowlist Eksklusif** dan tidak ada lagi record tak terlacak.

---

## 3. Foreign Key & Trigger Dependency Graph

Berdasarkan analisis `pg_catalog.pg_constraint` dan `pg_catalog.pg_trigger`, berikut aturan integritas referensial kritis yang menentukan urutan penghapusan:

```
[auth.users] (ON DELETE CASCADE)
     │
     ▼
[public.profiles] ◄──────┐ (RESTRICT: organizations.created_by)
     │                   ├──────┐ (RESTRICT: saved_orders.created_by)
     │                   │      ├──────┐ (RESTRICT: saved_order_sync_operations.user_id)
     │                   │      │      └──────┐ (RESTRICT: stock_movements.actor_id -> SET NULL)
     ▼                   │      │
[public.organizations] ──┘      │
     ▲                          │
     │ (RESTRICT: stores.organization_id)
     │                          │
[public.stores] ◄───────────────┼──────┐
     ▲                          │      │
     ├─ [public.products] ◄─────┼──────┤ (RESTRICT: stock_movements.product_id)
     │       ▲                  │      │
     │       └─ [stock_movements]      │
     ├─ [public.transactions] ─────────┤
     │       ▲                         │
     │       └─ [transaction_items]    │
     ├─ [public.cash_shifts]           │
     ├─ [public.saved_orders] ─────────┘
     ├─ [public.saved_order_sync_operations]
     ├─ [public.rpc_idempotency]
     └─ [public.store_activity_log]
```

### Constraints Penting (Blocking Foreign Keys):
1. **`organizations_created_by_fkey` (`RESTRICT`):** `profiles` TIDAK BISA dihapus jika `organizations` masih ada.
2. **`stores_organization_id_fkey` (`RESTRICT`):** `organizations` TIDAK BISA dihapus jika `stores` masih merujuk ke sana.
3. **`stock_movements_product_id_fkey` (`RESTRICT`):** `products` TIDAK BISA dihapus sebelum seluruh `stock_movements` miliknya dihapus.
4. **`saved_orders_created_by_fkey` (`RESTRICT`):** `profiles` TIDAK BISA dihapus sebelum `saved_orders` dihapus.
5. **`saved_order_sync_operations_user_id_fkey` (`RESTRICT`):** `profiles` TIDAK BISA dihapus sebelum `saved_order_sync_operations` dihapus.

---

## 4. Safe Cleanup Order & Expected Affected Rows

Penghapusan schema `public` dijalankan dalam **satu blok transaksi atomik** (`BEGIN ... COMMIT`) dengan urutan eksak berikut:

```sql
-- URUTAN EKSEKUSI PENGHAPUSAN (CHILD -> PARENT)
```

| Urutan | Tabel | Aksi | Kondisi Filter (Exact PK/FK Only) | Baris Terdampak |
|:---:|---|:---:|---|:---:|
| **1** | `public.transaction_items` | `DELETE` | `id = '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50'` | **1** |
| **2** | `public.transactions` | `DELETE` | `id = 'bd6f8068-9593-49b2-a524-f4c02d934b00'` | **1** |
| **3** | `public.stock_movements` | `DELETE` | `id IN ('266e550e...', 'd20cee5d...', 'f36e8d5f...')` | **3** |
| **4** | `public.products` | `DELETE` | `id IN ('7a71e852...', '9ebc848b...')` | **2** |
| **5** | `public.store_activity_log` | `DELETE` | `id = 'cffc5709-7368-4bb4-8041-f45881375131'` | **1** |
| **6** | `public.rpc_idempotency` | `DELETE` | `id IN ('664e96a4...', 'd4705480...')` | **2** |
| **7** | `public.saved_order_sync_operations` | `DELETE` | `store_id = '531b1945...' AND operation_id IN ('sync-op-qa-mw82fdwq', ...)` | **3** |
| **8** | `public.saved_orders` | `DELETE` | `id = 'b3704c13-7e38-4362-98c5-f37ba81d75c4'` | **1** |
| **9** | `public.cash_shifts` | `DELETE` | `id = '26234c14-b1d1-4c59-990a-12e829846b01'` | **1** |
| **10** | `public.store_members` | `DELETE` | `id IN ('d4e857db...', '267d0785...', '4bcb37c1...', '502511a9...', '349addf5...', 'e05f9df6...')` | **6** |
| **11** | `public.profiles` | `UPDATE` | `SET store_id = NULL WHERE id IN ('531b1945...', '732e4734...', '3bb4bc65...', '6b1a32fc...')` | **4** (update) |
| **12** | `public.stores` | `DELETE` | `id IN ('531b1945...', '3bb4bc65...', '732e4734...', '6b1a32fc...')` | **4** |
| **13** | `public.organization_members` | `DELETE` | `organization_id IN ('531b1945...', '3bb4bc65...', '732e4734...', '6b1a32fc...')` | **4** |
| **14** | `public.organizations` | `DELETE` | `id IN ('531b1945...', '3bb4bc65...', '732e4734...', '6b1a32fc...')` | **4** |
| **15** | `public.profiles` | `DELETE` | `id IN ('531b1945...', '732e4734...', '3bb4bc65...', '6b1a32fc...')` | **4** |
| **Total DB** | — | — | **37 baris unik DELETE, 4 baris profil UPDATE** | **37** (DB) + **4** (Auth) = **41** |

*Koreksi Hitungan:* Sebelumnya tercatat "33 baris DELETE", keliru karena mengurangkan 4 baris profil dari total 37 baris. Faktanya, 4 profil di-UPDATE terlebih dahulu pada Langkah 11 (memutus siklus `profiles.store_id`), kemudian DIHAPUS pada Langkah 15. Total baris unik skema `public` yang dihapus adalah tepat **37 baris**, 4 baris profil yang sama mengalami UPDATE sebelum DELETE, dan **4 akun `auth.users`** dihapus via GoTrue Admin API setelah transaksi SQL terverifikasi COMMIT. Total: **41 entitas root**.*

---

## 5. Auth Cleanup Procedure

GoTrue Admin API beroperasi di luar transaksi SQL PostgreSQL. Prosedur eksekusi Auth:

1. **Prasyarat Mutlak:** Transaksi PostgreSQL (Langkah 1–15) **wajib berhasil COMMIT 100%**. Jika transaksi SQL gagal atau rollback, pemanggilan Auth API **DIBATALKAN**.
2. **Endpoint Eksekusi:** GoTrue Admin API via HTTP DELETE dengan header `Authorization: Bearer <service_role_key>`:
   - `DELETE /auth/v1/admin/users/531b1945-6dbe-4ae4-a772-6ca5834a06cd` (Owner A)
   - `DELETE /auth/v1/admin/users/732e4734-f314-49d4-8ef9-d0ab5ecc5f58` (Cashier A)
   - `DELETE /auth/v1/admin/users/3bb4bc65-d719-4fcd-8d67-ea9569bda3e4` (Owner B)
   - `DELETE /auth/v1/admin/users/6b1a32fc-b556-4965-9aee-09f5318e13ee` (Cashier B)
3. **Efek Penghapusan:** 
   - Row di `auth.users` terhapus.
   - Row di `auth.identities` (4 baris) dan `auth.sessions` (4 baris) terhapus otomatis via internal cascade Auth schema.
   - Tidak ada error constraint pada `public.profiles` karena profiles telah bersih di Langkah 15.

---

## 6. Rollback & Recovery Limitations

1. **Database Atomicity:**
   - Script SQL menggunakan blok `DO $$ ... $$` dengan assertion `GET DIAGNOSTICS ROW_COUNT`.
   - Jika terdapat perbedaan 1 baris saja dari jumlah eksak yang diharapkan, script langsung melempar `RAISE EXCEPTION`.
   - Transaksi database otomatis **ROLLBACK penuh**, mengembalikan database hosted ke kondisi semula tanpa perubahan parsial.
2. **GoTrue Admin API Non-Transactional Boundary:**
   - Pemanggilan GoTrue Admin API dilakukan satu per satu setelah transaksi database selesai.
   - Jika koneksi HTTP ke GoTrue gagal pada salah satu user, user lain yang sudah terhapus tidak dapat di-rollback otomatis melalui SQL rollback.
   - Recovery limitation: Jika GoTrue putus koneksi di tengah jalan, script mencatat user ID yang tertinggal untuk di-retry secara idempoten via GoTrue Admin API.
3. **Safety Fallback:**
   - Database remote memiliki backup terverifikasi di `D:\Etoong-db-backups\20261108_014210` yang dapat direstore jika terjadi bencana tak terduga.

---

## 7. Baseline Data Bisnis Asli (Invariant & Hash Verification)

Baseline data bisnis existing telah diverifikasi secara read-only dan dikunci:

| Entitas Bisnis Asli | Primary Key / Range | Row Count | MD5 Content Hash |
|---|---|:---:|---|
| `public.organizations` | `1cb36612...`, `a8e933ba...`, `7cc6f14e...`, `a0b21adb...` | 4 | `aedd7564bdd55b780a13d3f5296feaa0` |
| `public.stores` | `1cb36612...`, `a8e933ba...`, `7cc6f14e...`, `a0b21adb...` | 4 | `1c968a2bf2c1c6931a5b72e49711714d` |
| `public.profiles` | `1cb36612...`, `a8e933ba...`, `7cc6f14e...`, `a0b21adb...` | 4 | `75a5731f7e8b08cf5f57fe25666e2450` |
| `public.organization_members` | 4 relasi owner masing-masing | 4 | `755c0241706d7c1419f5680ddb0f3d01` |
| `public.store_members` | 4 relasi owner toko masing-masing | 4 | `a14ab5af3dccd075e1635af6ebff41a4` |
| `public.products` | 7 produk toko existing (`451f8b4c...`, dll.) | 7 | `5c07e725ca7f908950cee3a8c5348a98` |
| `public.transactions` | `INV-20261101-020100-3421`, `INV-20261101-100952-7748` | 2 | `3ba9cef9db0738e3048f3934a077efb1` |
| `public.transaction_items` | 7 item transaksi historis | 7 | `fd03e829535a2f776180c0ad5915248a` |

*Bukti Isolasi: Zero references. Tidak ada foreign key, invoice, produk, shift, atau saved order dummy yang bersinggungan dengan 4 organisasi bisnis ini.*

---

## 8. Evaluasi Invariant Append-Only Ledger (`public.stock_movements`)

Pengujian fungsional Approval #4 menghasilkan 3 baris mutasi stok pada fixture QA:
- 2 baris `opening_balance` (Product QA Alpha dan Product QA Beta, sequence 4 dan 5).
- 1 baris `sale` (Product QA Alpha dari transaksi `INV-QA-A-mw82fdwq`, sequence 6).

### Evaluasi Integritas Ledger:
1. **Aturan Database & Skema:**
   - Tidak ada trigger `BEFORE DELETE` pada `public.stock_movements`.
   - Invariant append-only pada runtime aplikasi ditegakkan via privilese: `REVOKE INSERT, UPDATE, DELETE ON public.stock_movements FROM authenticated, anon;`. Pengguna biasa dan kasir tidak dapat memanipulasi atau menghapus ledger.
   - Relasi skema: `stores(id)` dirancang dengan `ON DELETE CASCADE`, sedangkan `products(id)` berstatus `ON DELETE RESTRICT`. Artinya, database mengizinkan penghapusan seluruh data toko secara kaskade, namun melarang produk dihapus jika ledger mutasi stoknya tertinggal.
2. **Ketiadaan Dampak Terhadap Ledger Bisnis:**
   - Seluruh 7 produk bisnis asli (`Bengkel Yanto`, `bob's cafe`, `retail yahaha`, `Toko baru`) memiliki `track_stock = false` dan `current_stock = 0`, serta memiliki tepat **0 baris** di `public.stock_movements`.
   - Tidak ada satu pun transaksi bisnis asli yang terhubung ke baris mutasi stok QA.
3. **Konsekuensi Penghapusan:**
   - Kolom `sequence BIGINT GENERATED ALWAYS AS IDENTITY` akan menyisakan gap sequence (nomor 4, 5, 6 terhapus, sequence berikutnya bernomor >= 7). Dalam PostgreSQL, celah pada identity sequence adalah perilaku standar dan tidak merusak integritas data.
4. **Kesimpulan & Opsi:**
   - **Rekomendasi Utama (Hard Delete Bersama Toko QA - PASS):** Menghapus 3 record `stock_movements` milik QA toko bersamaan dengan produk, transaksi, dan toko QA dalam satu transaksi SQL. Menjaga database dev 100% bersih sebelum Phase 3 tanpa merusak bisnis.
   - **Alternatif (Audit Retention / Partial Cleanup):** Jika PO menginginkan tidak ada baris `stock_movements` yang pernah dihapus fisik, seluruh toko QA, produk QA, dan transaksi QA harus dipertahankan secara permanen (tombstoned/archived) dan cleanup dinyatakan **PARTIAL**. Rekomendasi teknis: Gunakan Rekomendasi Utama (Hard Delete).

---

## 9. Evaluasi Keamanan Runner Script (`cleanup_hosted_qa_fixtures.mjs`)

Runner script telah diaudit terhadap 4 kriteria keamanan ketat:
1. **Tidak Menggunakan RPC Eksekusi SQL Generik:** Runner mengeksekusi SQL melalui Supabase CLI resmi (`supabase db query --remote -f <file>`), bukan melalui endpoint PostgREST RPC seperti `exec_sql()` yang berisiko dieksploitasi client.
2. **Tidak Membypass Konfirmasi CLI:** Runner tidak menyertakan flag `--yes` atau environment variable `SUPABASE_YES`. Subproses dijalankan dengan `stdio: 'inherit'` sehingga konfirmasi CLI interaktif tetap dapat dikontrol operator.
3. **Nol Eksposur Kredensial:** Key `service_role` hanya dibaca via Supabase CLI in-memory untuk header Authorization HTTP GoTrue Admin API dan tidak pernah dicetak ke console, log, maupun error output.
4. **Approval Boundary Eksplisit:** Parameter `--approval-id=APPROVAL_5` diperlakukan sebagai programmatic latch/safety guard ganda, **bukan pengganti persetujuan manusia**. Runner menampilkan penolakan tegas jika belum ada persetujuan resmi dari Product Owner.
5. **Verifikasi Intermediate Sebelum GoTrue Admin API:** Runner menyisipkan pemeriksaan read-only ke database remote segera setelah transaksi SQL commit. GoTrue Admin API hanya akan dipanggil jika verifikasi intermediate memastikan 100% tabel `public` bersih dari entitas QA.

---

## 10. Test Evidence (Pengujian Lokal PGlite)

Pengujian lokal script cleanup dijalankan di `supabase/tests/cleanup_logic.test.mjs` menggunakan database PostgreSQL WASM terisolasi (PGlite):

```
> node --test cleanup_logic.test.mjs

✔ QA Fixture Cleanup: cleans all mw82fdwq fixtures and leaves business data 100% intact (1160.1569ms)
✔ QA Fixture Cleanup: aborts and rolls back if an expected fixture is missing or row count mismatches (712.395ms)
ℹ tests 2
ℹ suites 0
ℹ pass 2
ℹ fail 0
ℹ cancelled 0
ℹ skipped 0
ℹ todo 0
ℹ duration_ms 1988.9287
```

**Temuan & Validasi Test:**
1. Logika stepwise deletion berhasil membersihkan 100% fixture QA tanpa error constraint.
2. Seluruh 4 organisasi bisnis asli dan 7 produk serta 2 transaksi historis tetap utuh dan stabil.
3. Simulasi kegagalan (1 record fixture hilang sebelum cleanup) berhasil memicu exception dan rollback penuh tanpa menyentuh sisa data (jumlah organisasi tetap 8 saat rollback).

---

## 11. Final Script Review

File skrip yang telah disiapkan:
1. **SQL Cleanup:** `supabase/scripts/cleanup_qa_fixtures_mw82fdwq.sql`
   - Blok transaksi PL/pgSQL dibungkus `BEGIN ... COMMIT` dengan precheck keberadaan record dan verifikasi row count tiap langkah.
   - Mengoreksi pesan notice akhir menjadi tepat `(37 rows deleted, 4 rows updated)`.
2. **Runner Script:** `supabase/scripts/cleanup_hosted_qa_fixtures.mjs`
   - Menggunakan `-f cleanup_qa_fixtures_mw82fdwq.sql` dan `stdio: 'inherit'`.
   - Menambahkan verifikasi intermediate pasca-commit SQL sebelum memanggil GoTrue Admin API.
   - Mode default: `--dry-run` (hanya melakukan read-only audit dan menampilkan status).
   - Mode eksekusi berpagar: Membutuhkan flag eksplisit `--execute --approval-id=APPROVAL_5`.

Hasil verifikasi Dry-Run terhadap remote Supabase:
```
=== PREFLIGHT AUDIT: VERIFIKASI HOSTED FIXTURES (READ-ONLY) ===
Target Ref: yxqfxlcduvbfbfyrpvbg
Run ID:     mw82fdwq
Hasil preflight hosted exact match:
- Transaction Items: 1 / 1
- Transactions:      1 / 1
- Stock Movements:   3 / 3
- Products:          2 / 2
- Activity Log:      1 / 1
- RPC Idempotency:   2 / 2
- Saved Order Sync:  3 / 3
- Saved Orders:      1 / 1
- Cash Shifts:       1 / 1
- Store Members:     6 / 6
- Stores:            4 / 4
- Org Members:       4 / 4
- Organizations:     4 / 4
- Profiles:          4 / 4
- Auth Users:        4 / 4
[PASS] Seluruh verifikasi preflight berhasil 100%.

Verifikasi data bisnis asli (baseline):
- Organizations: 4 (harapan: 4)
- Stores:        4 (harapan: 4)
- Profiles:      4 (harapan: 4)
- Products:      7 (harapan: 7)
- Transactions:  2 (harapan: 2)
- Tx Items:      7 (harapan: 7)
[DRY-RUN MODE] Tidak ada mutasi yang dijalankan ke remote database.
```

---

## 12. Rekomendasi & Status Akhir

Rencana cleanup telah memenuhi seluruh kriteria keamanan Approval #4 & #5: tidak ada penggunaan filter berbasis nama umum (`LIKE`), seluruh mutasi dibatasi oleh exact ID allowlist, transactional rollback aktif, dan isolasi data bisnis asli terbukti 100%.

### Status Gerbang:

| Indikator | Status | Catatan |
|---|:---:|---|
| **QA FIXTURE INVENTORY** | **PASS** | 41 entitas (37 DB + 4 Auth) teridentifikasi lengkap dengan exact PK/FK. |
| **CLEANUP SCRIPT LOCAL TEST** | **PASS** | Terverifikasi 100% pada PGlite (test suite pass, rollback teruji). |
| **EXISTING BUSINESS DATA ISOLATION** | **PASS** | 4 organisasi bisnis asli terbukti terisolasi 100% dengan content hash identik. |
| **HOSTED CLEANUP (APPROVAL #5)** | **PASS** | Dieksekusi sukses oleh Product Owner via runner CLI `cleanup_hosted_qa_fixtures.mjs`. |
| **POST-CLEANUP VERIFICATION** | **PASS** | Seluruh 41 entitas QA terhapus (0 baris tersisa); baseline bisnis hash MD5 100% identik. |
| **PHASE 3 READINESS** | **READY** | Database remote bersih sempurna; Phase 2 resmi ditutup. |

---

## 13. Bukti Verifikasi Pasca-Eksekusi Approval #5

Eksekusi dijalankan via:
```powershell
node supabase/scripts/cleanup_hosted_qa_fixtures.mjs --execute --approval-id=APPROVAL_5
```

### Hasil Audit Read-Only Pasca-Eksekusi:
1. **Entitas Fixture QA `mw82fdwq`:**
   - `transaction_items`: 0
   - `transactions`: 0
   - `stock_movements`: 0
   - `products`: 0
   - `store_activity_log`: 0
   - `rpc_idempotency`: 0 (hanya 1 record baseline transaksi lama tersisa)
   - `saved_order_sync_operations`: 0
   - `saved_orders`: 0
   - `cash_shifts`: 0
   - `store_members`: 0
   - `stores`: 0
   - `organization_members`: 0
   - `organizations`: 0
   - `profiles`: 0
   - `auth.users`: 0 (total akun `auth.users` remote = 4 akun baseline asli)

2. **Integritas Baseline Bisnis Asli (MD5 Hash Cocok 100%):**
   - `organizations` (4 baris): `aedd7564bdd55b780a13d3f5296feaa0`
   - `stores` (4 baris): `1c968a2bf2c1c6931a5b72e49711714d`
   - `profiles` (4 baris): `75a5731f7e8b08cf5f57fe25666e2450`
   - `organization_members` (4 baris): `755c0241706d7c1419f5680ddb0f3d01`
   - `store_members` (4 baris): `a14ab5af3dccd075e1635af6ebff41a4`
   - `products` (7 baris): `5c07e725ca7f908950cee3a8c5348a98`
   - `transactions` (2 baris): `3ba9cef9db0738e3048f3934a077efb1`
   - `transaction_items` (7 baris): `fd03e829535a2f776180c0ad5915248a`

**Kesimpulan:** QA cleanup tuntas 100%. Database remote `yxqfxlcduvbfbfyrpvbg` berada dalam status produksi bersih. Phase 2 selesai secara penuh.
