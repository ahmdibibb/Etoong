# Supabase Staging Migration Recovery & Reconciliation Report

**Tanggal:** 6 November 2026
**Repository:** `D:\Etoong`
**Branch:** `feat/phase2-multibranch`
**Target:** Supabase project **Etoong Dev** (`yxqfxlcduvbfbfyrpvbg`, region `ap-southeast-1`)
**Sifat sesi:** read-only terhadap database hosted; perubahan hanya pada file lokal

---

## 1. Executive summary

Masalah utama bukan schema yang salah, melainkan **migration tracking yang tidak pernah ada**. Database Etoong Dev sudah berisi schema operasional (24 tabel, 53 fungsi), tetapi `supabase_migrations.schema_migrations` **tidak ada**. Akibatnya Supabase CLI menganggap seluruh migration belum diterapkan dan menawarkan untuk menjalankan ulang 14 migration, termasuk yang objeknya sudah ada.

Dua cacat tambahan ditemukan pada sistem migration lokal:

1. **14 file SQL legacy** tidak mengikuti pola nama migration, sehingga di-skip CLI dan berisiko dijalankan ulang secara manual.
2. **Versi migration duplikat**: tujuh file memakai prefix `20261103`, tiga file `20261106`, dua file `20261102`. Supabase CLI memakai prefix versi sebagai identifier unik, sehingga push dapat gagal atau menimpa history.

Perbaikan lokal yang sudah diselesaikan:

- Seluruh 14 migration resmi di-rename ke timestamp unik 14 digit dengan urutan dependency terjaga.
- 14 file SQL legacy dipindahkan ke `supabase/archive/legacy_sql/` (tidak dihapus), tetap dipakai generator snapshot fresh.
- Generator fresh, helper test, dan satu test yang memakai path hardcoded diperbarui.
- Ditambahkan `supabase/tests/migration_integrity.test.mjs` (7 test) untuk nama valid, versi unik, urutan dependency, kelengkapan arsip, dan konsistensi generator.
- `supabase/complete_fresh_setup.sql` diregenerasi dan diverifikasi: 29 tabel, 70 fungsi.
- `supabase/README.md` diperbarui dengan alur CLI yang benar.

Tidak ada DDL/DML yang dijalankan ke hosted. Backup hosted **belum tersedia**. Deployment menunggu persetujuan eksplisit Product Owner.

**Status:** `LOCAL MIGRATION RECOVERY PASS`
**Hosted:** `HOSTED DEPLOYMENT: AWAITING APPROVAL`

---

## 2. Staging target confirmation

| Bukti | Nilai |
|---|---|
| `supabase projects list` | Hanya satu project: `name=Etoong Dev`, `ref=yxqfxlcduvbfbfyrpvbg`, `region=ap-southeast-1`, `status=ACTIVE_HEALTHY`, `linked=true` |
| `supabase/.temp/project-ref` | `yxqfxlcduvbfbfyrpvbg` |
| `.temp/linked-project.json` | Linked ke ref yang sama |
| `migration list --remote` target | `project_name=Etoong Dev`, `project_ref=yxqfxlcduvbfbfyrpvbg` |
| Project lain di akun | Tidak ada |
| Akses production | Tidak ada project production yang terlihat atau diakses |

Catatan penting: CLI memberi label `environment: "production"` untuk **branch utama** project yang di-link. Label ini bukan bukti bahwa `yxqfxlcduvbfbfyrpvbg` adalah production bisnis. Berdasarkan nama project, jumlah project, dan instruksi Product Owner, target ini adalah **Etoong Dev (development/staging)**. Approval wajib menyebut ref `yxqfxlcduvbfbfyrpvbg` secara eksplisit.

Kredensial, token, password, dan connection string berpassword tidak dicetak dalam laporan ini.

---

## 3. Local migration inventory

Setelah perbaikan, `supabase/migrations/` berisi 14 file valid dengan versi unik:

| # | Versi | File |
|---|---|---|
| 1 | 20261102000000 | phase1_business_onboarding |
| 2 | 20261102000100 | phase1_require_legacy_business_profile |
| 3 | 20261103000000 | phase2_01_rbac |
| 4 | 20261103000100 | phase2_01b_member_backfill |
| 5 | 20261103000200 | phase2_02_product_metadata |
| 6 | 20261103000300 | phase2_03_stock_ledger |
| 7 | 20261103000400 | phase2_04_purchasing |
| 8 | 20261103000500 | phase2_05_stock_opname |
| 9 | 20261103000600 | phase2_06_cash_shift |
| 10 | 20261104000000 | phase3_01_saved_orders |
| 11 | 20261105000000 | phase3_02_saved_order_checkout_hardening |
| 12 | 20261106000000 | phase0_security_readiness |
| 13 | 20261106000100 | phase1b_saved_order_sync |
| 14 | 20261106000200 | phase2_organization_multibranch |

Legacy baseline (14 file) sekarang di `supabase/archive/legacy_sql/`:
`create_kalkulasi_tables`, `add_tax_store_expense_guards`, `add_transfer_payment_method`,
`fix_missing_subtotal_tax_columns`, `phase3_discount_tax_exempt_void`, `fix_security_audit_final`,
`harden_pricing_tax_void`, `harden_create_transaction_rpc`, `create_attendance_tables`,
`secure_employee_pin`, `lock_expense_categories`, `prepare_stock_opname`,
`fix_rpc_overload_and_stock_pricing`, `create_stock_opname_tables`.

`supabase/schema.sql` tetap baseline tabel awal (profiles, products, transactions, transaction_items).

Klasifikasi file:

| Klasifikasi | Jumlah | Catatan |
|---|---|---|
| Valid tracked migration | 14 | Semua versi unik 14 digit |
| Legacy already represented in snapshot | 14 | Dipindah ke `archive/legacy_sql/` |
| Legacy not represented | 0 | — |
| Duplicate version | 0 setelah perbaikan | Sebelumnya 7×`20261103`, 3×`20261106`, 2×`20261102` |
| Possibly applied manually | 10 | Terbukti dari objek schema hosted |
| Requires normalization | 14 | Rename 14 digit (selesai) |
| Requires manual investigation | 0 | — |

---

## 4. Remote migration history

`supabase migration list --remote` mengembalikan 14 baris dengan `remote` kosong untuk semuanya.

Inspeksi read-only:

```sql
select to_regclass('supabase_migrations.schema_migrations') is not null;
-- false
```

Schema `supabase_migrations` ada, tetapi berisi 0 tabel. Artinya **tidak ada satu pun migration yang tercatat**, meskipun schema sudah ada. Ini bukan bukti migration belum dijalankan; ini bukti tracking tidak pernah dibuat.

Koneksi inspeksi memakai role `supabase_read_only_user` (read-only, terverifikasi dari `current_user`).

---

## 5. Skipped SQL files

Sebelum perbaikan, `migration list` dan `db push --dry-run` mencetak 14 peringatan:

`add_tax_store_expense_guards`, `add_transfer_payment_method`, `create_attendance_tables`,
`create_kalkulasi_tables`, `create_stock_opname_tables`, `fix_missing_subtotal_tax_columns`,
`fix_rpc_overload_and_stock_pricing`, `fix_security_audit_final`, `harden_create_transaction_rpc`,
`harden_pricing_tax_void`, `lock_expense_categories`, `phase3_discount_tax_exempt_void`,
`prepare_stock_opname`, `secure_employee_pin`.

Analisis: seluruh file ini **sudah diterapkan** ke hosted (bukti objek di bagian 7) dan tetap diperlukan untuk membangun database kosong. Karena itu file dipindahkan ke `supabase/archive/legacy_sql/`, bukan dijadikan migration baru dan bukan dihapus. CLI sekarang tidak lagi memperingatkan atau berisiko menjalankannya ulang.

---

## 6. Duplicate migration versions

Sebelum perbaikan, versi (8 digit sebelum `_`) yang berulang:

| Versi | File |
|---|---|
| `20261102` | `phase1_business_onboarding`, `phase1_require_legacy_business_profile` |
| `20261103` | `phase2_01_rbac`, `phase2_01b_member_backfill`, `phase2_02_product_metadata`, `phase2_03_stock_ledger`, `phase2_04_purchasing`, `phase2_05_stock_opname`, `phase2_06_cash_shift` |
| `20261106` | `phase0_security_readiness`, `phase1b_saved_order_sync`, `phase2_organization_multibranch` |

Risiko: `schema_migrations.version` adalah primary key; push dengan versi duplikat dapat gagal di tengah rantai, mencatat versi yang salah, atau menimpa urutan. Rename ke 14 digit menghilangkan seluruh collision dan mempertahankan urutan kronologis/dependency.

Tidak ada migration yang sudah tercatat remote, sehingga rename tidak merusak history. Tidak ada commit/push yang dilakukan.

---

## 7. Existing hosted schema

Read-only inspection (`information_schema`, `pg_proc`, `pg_policies`, `has_*_privilege`):

- Tabel publik: **24**
- Fungsi publik: **53** (terlihat via `pg_proc`) — `information_schema.routines` hanya menampilkan 12 karena privilege role inspeksi
- Foreign key, index, trigger, dan policy existing terbaca normal

Tabel yang ada:
`attendance_records`, `cash_shift_movements`, `cash_shifts`, `daily_expenses`, `employees`,
`expense_categories`, `goods_receipt_items`, `goods_receipts`, `legacy_account_repair_issues`,
`products`, `profiles`, `purchase_invoice_items`, `purchase_invoices`, `rpc_idempotency`,
`stock_movements`, `stock_opname_items`, `stock_opname_sessions`, `store_activity_log`,
`store_members`, `store_role_permissions`, `stores`, `suppliers`, `transaction_items`, `transactions`.

Bukti migration yang sudah diterapkan:

| Migration | Bukti objek |
|---|---|
| `20261102000000` | `legacy_account_repair_issues`, `save_business_profile`, `complete_business_onboarding` |
| `20261102000100` | kolom `stores.business_profile_confirmed_at` |
| `20261103000000` | `store_members`, `store_role_permissions`, `store_activity_log`, `has_store_permission`, `require_store_permission` |
| `20261103000100` | backfill data-only; 0 kandidat legacy saat ini |
| `20261103000200` | kolom produk `sku/barcode/unit/purchase_price/is_service/min_stock/is_active` NOT NULL + constraint |
| `20261103000300` | `stock_movements`, `rpc_idempotency`, `apply_stock_movement` |
| `20261103000400` | `suppliers`, `purchase_invoices`, `goods_receipts`, RPC purchasing |
| `20261103000500` | `stock_opname_sessions/items` + RPC approval/recount/posting |
| `20261103000600` | `cash_shifts`, `cash_shift_movements`, RPC shift |
| `20261106000000` | policy `Store can create/update/delete products` dengan `has_store_permission`; `profiles.store_id` tanpa UPDATE privilege, `full_name/email` boleh update |

Verifikasi Phase 0 eksplisit:

| Pemeriksaan | Hasil |
|---|---|
| `has_column_privilege('authenticated','profiles','store_id','UPDATE')` | `false` |
| `has_column_privilege('authenticated','profiles','full_name','UPDATE')` | `true` |
| `has_table_privilege('authenticated','profiles','UPDATE')` | `false` |
| `has_table_privilege('authenticated','stores','INSERT')` | `true` (belum di-revoke; akan diubah Phase 2 org) |

Data operasional: 4 profiles, 4 stores, 4 store_members, 0 profile tanpa store, 0 store tanpa owner, 0 owner tanpa profile.

---

## 8. Missing schema objects

Hanya 5 tabel yang benar-benar belum ada, semuanya dari 4 migration terakhir:

| Object | Migration |
|---|---|
| `saved_orders` | `20261104000000_phase3_01_saved_orders` |
| `saved_order_sync_operations` | `20261106000100_phase1b_saved_order_sync` |
| `organizations` | `20261106000200_phase2_organization_multibranch` |
| `organization_members` | `20261106000200_phase2_organization_multibranch` |
| `organization_backfill_issues` | `20261106000200_phase2_organization_multibranch` |

Fungsi/RPC yang belum ada (konsekuensi): `save_held_order`, `delete_held_order`,
`convert_held_order_to_sale` (kedua overload), `sync_saved_order_operation`,
`organization_role_of`, `can_access_store`, `ensure_store_organization`,
`list_authorized_branches`, `create_branch`, `switch_active_branch`,
`update_organization_profile`, `update_branch_profile`, `set_branch_active`,
`upsert_organization_member`, `deactivate_organization_member`, serta versi hardened
`current_store_id`, `store_role_of`, `has_store_permission`, `upsert_store_member`,
`get_business_onboarding`.

Kolom yang belum ada: `stores.organization_id`, `stores.is_active`,
`saved_orders.*`, `saved_order_sync_operations.*`, tabel organization.

Tidak ditemukan: migration tercatat tetapi objek hilang (history kosong total), drift tipe kolom
pada objek existing, atau definisi fungsi incompatible pada migration yang sudah diterapkan.

---

## 9. Migration dependency analysis

Urutan dependency yang diverifikasi otomatis oleh `migration_integrity.test.mjs` dan fresh build:

```text
schema.sql
  -> legacy baseline (expenses, stores, transactions, attendance, opname legacy)
  -> phase1_business_onboarding
  -> phase1_require_legacy_business_profile
  -> phase2_01_rbac
  -> phase2_01b_member_backfill
  -> phase2_02_product_metadata
  -> phase2_03_stock_ledger
  -> phase2_04_purchasing        (butuh stock_ledger)
  -> phase2_05_stock_opname
  -> phase2_06_cash_shift
  -> phase3_01_saved_orders      (butuh phase2 RBAC)
  -> phase3_02_checkout          (butuh saved_orders)
  -> phase0_security_readiness
  -> phase1b_saved_order_sync    (butuh saved_orders)
  -> phase2_organization         (butuh phase2_01 RBAC)
```

Prasyarat hosted untuk 4 migration yang belum diterapkan sudah terpenuhi:
`create_transaction_with_items` 9 argumen, `require_store_permission`, `has_store_permission`,
`current_store_id`, `rpc_idempotency`, `profiles`, `stores`, `store_members` semuanya ada.

Definisi ulang fungsi di `phase2_organization` mempertahankan signature existing
(`has_store_permission(uuid,text,uuid default null)`, `store_role_of(uuid,uuid default null)`,
`upsert_store_member(text,text)`, `current_store_id()`, `get_business_onboarding()`),
sehingga tidak menciptakan overload ambigu.

---

## 10. Root causes

1. **Tidak ada baseline tracking.** Schema dibangun manual via SQL Editor sebelum CLI dipakai; `schema_migrations` tidak pernah dibuat.
2. **Pencampuran legacy dan migration.** File SQL baseline diletakkan di folder `migrations/` tanpa prefix timestamp, sehingga CLI menganggapnya bukan migration.
3. **Prefix versi hanya 8 digit.** Tujuh migration Phase 2 berbagi tanggal `20261103`, memicu collision identifier.
4. **Tidak ada validator lokal.** Tidak ada test yang mencegah nama tidak valid atau versi duplikat masuk ke `migrations/`.
5. **Dokumentasi menyebut regenerasi snapshot via `db dump`,** padahal snapshot dibuat oleh generator; ini memperbesar risiko drift.

---

## 11. Chosen reconciliation strategy

**Baseline-in-place via migration repair, lalu push hanya migration yang hilang.**

Alasan:

- Schema existing dipertahankan; tidak ada reset, drop, atau `complete_fresh_setup.sql`.
- 10 migration yang objeknya terbukti ada ditandai `applied` (bukan dijalankan ulang), sehingga backfill dan DDL tidak dieksekusi dua kali.
- Hanya 4 migration yang benar-benar hilang yang dijalankan, berurutan.
- Setelah itu database masuk ke alur CLI normal: migration baru cukup `supabase migration list` + `db push`.
- Tidak ada file migration yang diubah isinya; hanya rename agar unik.

Alternatif yang ditolak:

- **Jalankan seluruh 14 migration:** berisiko DDL ulang, policy drop/recreate, backfill ganda, dan kegagalan di tengah rantai.
- **`db reset` / `complete_fresh_setup.sql`:** destruktif terhadap data dan dilarang.
- **Rename lalu push tanpa repair:** akan mencoba menerapkan 14 migration ke schema yang sudah ada.

---

## 12. Local changes completed

| File | Perubahan |
|---|---|
| `supabase/migrations/*` | 14 migration di-rename ke `<14 digit>_<nama>.sql`, versi unik, urutan dependency dipertahankan |
| `supabase/archive/legacy_sql/*` | 14 SQL legacy dipindahkan dari `migrations/` (isi tidak diubah) |
| `supabase/tests/build_fresh_setup.mjs` | Path legacy → `archive/legacy_sql/`, regex versi `^\d{14}_`, path REPAIRS |
| `supabase/tests/phase2_helpers.mjs` | Filter migration `^\d{14}_` |
| `supabase/tests/phase1_legacy_account_repair.test.mjs` | Filter `^20261102\d{6}_phase1_` |
| `supabase/tests/phase2_organization_branch.test.mjs` | Path migration organization diperbarui |
| `supabase/tests/migration_integrity.test.mjs` | **Baru** — 7 test validasi nama/versi/urutan/arsip/generator |
| `supabase/tests/package.json` | `npm test` menyertakan migration integrity |
| `supabase/README.md` | Alur CLI (repair + push), tabel 29 sumber, path archive, fungsi aktif |
| `lib/features/stock_opname/README.md` | Path legacy diperbarui |
| `supabase/complete_fresh_setup.sql` | Diregenerasi dari 29 sumber |

Tidak ada perubahan pada: `lib/` logic, RLS hosted, migration history hosted, data hosted, credential, atau konfigurasi production.

---

## 13. Tests executed

| Test | Hasil |
|---|---|
| `node --test migration_integrity.test.mjs` | PASS 7/7 |
| `npm test` (PGlite, termasuk Phase 0, Phase 1, Phase 1B, Phase 2, Phase 3) | PASS 107/107 |
| `npm run build:fresh` | PASS — 29 sumber, 29 tabel publik, 70 fungsi, RPC aplikasi lengkap |
| `npm run smoke:fresh` | PASS — jual memotong stok, ledger, shift |
| `flutter analyze` | PASS — no issues |
| `git diff --check` | PASS — hanya warning LF→CRLF |
| `supabase migration list --remote` | 14 versi unik, tanpa file di-skip |
| `supabase db push --dry-run --remote` | Berhasil; masih menawarkan 14 karena history remote kosong (diharapkan sebelum repair) |
| Hosted read-only inspection | PASS — tidak ada DDL/DML |

Flutter analyze dijalankan karena ada perubahan dokumentasi di `lib/features/stock_opname/README.md`; tidak ada perubahan kode Dart.

---

## 14. Remaining risks

1. **`migration repair` menulis history remote.** Ini operasi tulis pertama ke hosted dan memerlukan approval. Jika versi ditandai applied padahal objeknya tidak lengkap, drift akan tersembunyi. Mitigasi: objek sudah diverifikasi per migration pada bagian 7.
2. **Phase 2 organization mengubah `current_store_id()` dan grants `stores`.** Setelah push, semua akses operasional bergantung pada membership. Data saat ini aman (4 owner, 4 store, 0 mismatch), tetapi akun baru di masa depan harus melalui alur onboarding/RPC.
3. **`stores.INSERT` untuk `authenticated` akan dicabut.** Jika ada klien lama yang membuat store langsung dari client, operasi itu akan gagal setelah migration. Perlu smoke test aplikasi setelah push.
4. **PGlite bukan hosted.** RLS, grants, dan concurrency dua koneksi nyata belum dibuktikan. Validasi pasca-push wajib memakai query read-only pada hosted.
5. **CLI memberi label `environment: production`** untuk branch utama. Approval harus menyebut ref `yxqfxlcduvbfbfyrpvbg` agar tidak ambigu.
6. **`migration repair` dapat gagal sementara** karena role login sementara CLI (pernah muncul `DbConfigConnectTempRoleError` sekali, lalu berhasil pada retry).

---

## 15. Backup readiness

**Status: NOT READY / NOT TAKEN.** Tidak ada backup yang dibuat atau diverifikasi dalam sesi ini. Tidak ada klaim bahwa backup tersedia.

Sebelum deployment, Product Owner harus menyediakan salah satu:

1. Supabase Dashboard → Database → Backups (pastikan backup terbaru berstatus tersedia), atau
2. Backup manual schema + data ke file lokal di luar repository, misalnya:

```powershell
supabase db dump --schema public --file D:\Etoong-backup\<tanggal>-schema.sql
supabase db dump --data-only --file D:\Etoong-backup\<tanggal>-data.sql
```

Backup harus diverifikasi dapat direstore ke project terpisah sebelum push. Jangan menyimpan dump berisi data pelanggan di dalam repository.

---

## 16. Exact hosted deployment plan

Target: `yxqfxlcduvbfbfyrpvbg` (Etoong Dev). Semua perintah dijalankan dari `D:\Etoong`.

### Step 0 — Prasyarat
- Backup terverifikasi (bagian 15).
- Approval tertulis untuk ref `yxqfxlcduvbfbfyrpvbg`.
- Tidak ada perubahan schema manual bersamaan.

### Step 1 — Konfirmasi target dan status
```powershell
supabase projects list
supabase migration list --remote
```
Harapan: hanya Etoong Dev; 14 versi lokal, remote kosong.

### Step 2 — Baseline history untuk 10 migration yang sudah ada
```powershell
supabase migration repair --status applied `
  20261102000000 20261102000100 `
  20261103000000 20261103000100 20261103000200 20261103000300 `
  20261103000400 20261103000500 20261103000600 `
  20261106000000 `
  --remote
```
Efek: membuat `supabase_migrations.schema_migrations` dan mencatat 10 versi. Tidak menjalankan SQL migration.

### Step 3 — Preview
```powershell
supabase db push --dry-run --remote
```
Harapan: **tepat 4** migration:
1. `20261104000000_phase3_01_saved_orders.sql`
2. `20261105000000_phase3_02_saved_order_checkout_hardening.sql`
3. `20261106000100_phase1b_saved_order_sync.sql`
4. `20261106000200_phase2_organization_multibranch.sql`

Jika preview menampilkan lebih dari 4, **STOP** dan investigasi.

### Step 4 — Apply
```powershell
supabase db push --remote
```

Perubahan yang diharapkan:
- Tabel baru: `saved_orders`, `saved_order_sync_operations`, `organizations`, `organization_members`, `organization_backfill_issues`.
- Kolom baru: `stores.organization_id`, `stores.is_active`, `saved_orders.checkout_idempotency_key`.
- 1 organisasi per owner (4), 4 owner membership, 4 store terhubung, 0 issue.
- Fungsi baru/hardened: saved order + sync + organization/branch.
- Grants `stores` INSERT/UPDATE dicabut; UPDATE kolom profil terbatas.
- Policy `stores` diganti menjadi membership-aware.

### Step 5 — Validasi pasca-migration (read-only)
```powershell
supabase db query --remote --read-only "select count(*) from pg_tables where schemaname='public';"
# harapan 29
supabase db query --remote --read-only "select count(*) from public.organizations;"
# harapan 4
supabase db query --remote --read-only "select count(*) from public.stores where organization_id is null;"
# harapan 0
supabase db query --remote --read-only "select has_table_privilege('authenticated','public.stores','INSERT') as stores_insert, has_column_privilege('authenticated','public.profiles','store_id','UPDATE') as profile_store_update;"
# harapan false,false
supabase db query --remote --read-only "select relrowsecurity, relforcerowsecurity from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname in ('saved_orders','saved_order_sync_operations','organizations');"
```
Plus authenticated smoke dengan 2 akun/2 tenant (butuh approval terpisah dan credential aplikasi).

### Step 6 — Aplikasi
- Build/uji Flutter terhadap staging yang sudah dimigrasi.
- Smoke: onboarding, produk, checkout, saved order, branch switch, cashier ditolak ke branch lain.

### Failure handling
- Jika push gagal sebelum migration apa pun: hentikan, tidak ada perubahan.
- Jika gagal di tengah: jangan retry buta. Periksa `schema_migrations` dan objek; migration bersifat idempotent, tetapi repair hanya dilakukan setelah analisis.
- Jika perlu rollback: gunakan **compensating/forward migration**. Jangan drop tabel/history yang sudah dipakai.
- `migration repair --status reverted` hanya untuk kasus history salah catat, bukan untuk menghapus schema.

### Forward-repair strategy
Setiap perbaikan schema berikutnya dibuat sebagai migration baru dengan versi 14 digit unik, diuji di PGlite + fresh build, lalu `db push --dry-run` sebelum apply.

---

## 17. Required approval actions

Persetujuan yang diminta, secara eksplisit:

1. **Target:** Supabase project `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg`, region `ap-southeast-1`.
2. **Operasi A (write history):** `supabase migration repair --status applied` untuk 10 versi:
   `20261102000000`, `20261102000100`, `20261103000000`, `20261103000100`,
   `20261103000200`, `20261103000300`, `20261103000400`, `20261103000500`,
   `20261103000600`, `20261106000000`.
3. **Operasi B (schema write):** `supabase db push --remote` yang hanya menerapkan 4 migration:
   `20261104000000`, `20261105000000`, `20261106000100`, `20261106000200`.
4. **Backup:** konfirmasi backup tersedia dan dapat direstore sebelum Step 2.
5. **Jendela waktu:** konfirmasi tidak ada pengujian aplikasi lain pada saat yang sama.

Approval generik tidak dianggap izin untuk `db reset`, drop data, atau perubahan production.

---

## 18. Git status

- Branch: `feat/phase2-multibranch`
- Tidak ada commit, push, reset, clean, clone, atau worktree.
- Perubahan Phase 2 sebelumnya tetap utuh.
- Perubahan sesi ini: 14 rename migration, 14 file legacy pindah ke `supabase/archive/legacy_sql/`, 1 test baru, 4 helper/generator/test diperbarui, `package.json`, `complete_fresh_setup.sql`, `supabase/README.md`, `lib/features/stock_opname/README.md`, dan laporan ini.
- Rename terlihat Git sebagai delete + untracked sampai di-stage; tidak di-stage oleh agent.

---

## 19. GO / NO-GO recommendation

**GO untuk deployment hosted**, dengan syarat:

- Product Owner menyetujui target `yxqfxlcduvbfbfyrpvbg` dan dua operasi pada bagian 17.
- Backup terverifikasi sebelum Step 2.
- Preview Step 3 menampilkan tepat 4 migration.

**NO-GO** bila backup tidak tersedia, preview menampilkan lebih dari 4 migration, atau target berubah.

---

**LOCAL MIGRATION RECOVERY PASS**

**HOSTED DEPLOYMENT: AWAITING APPROVAL**
