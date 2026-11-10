# Phase 2 — Organization & Multi-Branch Architecture Design

**Tanggal:** 6 November 2026  
**Status:** Accepted for local implementation  
**Baseline:** `9fb90abb4e240576b01b3caa1c8a886502da4ddf`  
**Branch:** `feat/phase2-multibranch`

## 1. Ringkasan keputusan

Phase 2 memakai **Option A: `stores` tetap menjadi branch fisik**. Lapisan `organizations` ditambahkan di atas `stores`; seluruh `store_id` existing tetap menjadi branch ID. Tidak ada rename massal, tabel `branches` paralel, atau pemindahan data operasional.

Alasan utamanya:

- produk, transaksi, ledger, purchasing, stock opname, cash shift, saved order, receipt sync, RLS, RPC, dan Drift sudah memakai `store_id`;
- `profiles.store_id` sudah menjadi active branch pointer dan mutasi langsungnya telah ditutup Phase 0;
- Saved Order Sync mengikat receipt dan outbox secara immutable ke `store_id`;
- tabel `branches` baru akan membutuhkan compatibility mapping di setiap query/RPC tanpa menambah keamanan atau kemampuan bisnis pada fase ini.

## 2. Arsitektur saat ini

```text
auth.users
  └─ profiles.store_id ───────────────┐
                                      v
stores.id (tenant/branch de facto) ── operational tables.store_id
  ├─ store_members                    ├─ products / transactions
  ├─ store_role_permissions           ├─ stock_movements
  └─ owner_id                         ├─ purchasing / opname / shifts
                                      └─ saved_orders / sync receipts
```

`current_store_id()` saat ini hanya membaca `profiles.store_id`. Hampir seluruh isolasi modul bergantung pada hasil fungsi tersebut. Phase 0 melarang client mengubah pointer secara langsung, tetapi pointer historis yang stale atau membership yang dicabut harus tetap ditolak oleh server.

Flutter membaca `Profile.storeId` sebagai scope aktif. Provider operasional umumnya menonton `authEpochProvider`; Saved Orders menambahkan guard user/store sebelum claim, remote call, dan apply response. Drift menyimpan immutable `user_id/store_id` pada saved order dan outbox.

## 3. Target data model

```text
organizations
  ├─ organization_members (owner/admin/member)
  └─ stores.organization_id  ← stores tetap branch
       ├─ store_members (owner/manager/cashier/warehouse/staff)
       └─ seluruh data operasional existing melalui store_id

profiles.store_id = active branch pointer, bukan bukti otorisasi
```

### Entitas baru dan perubahan aditif

- `organizations`: identitas tenant bisnis lintas branch.
- `organization_members`: otorisasi level organisasi; `owner/admin` dapat mengadministrasikan seluruh branch organisasi.
- `stores.organization_id`: FK nullable selama unresolved legacy review.
- `stores.is_active`: branch nonaktif tidak dapat dipilih atau dipakai sebagai scope operasional.
- `organization_backfill_issues`: catatan owner/mapping legacy yang tidak dapat ditentukan dengan aman.

Peran operasional tetap berada di `store_members`. Manager, cashier, warehouse, dan staff tidak memperoleh akses lintas branch dari organization membership biasa.

## 4. Legacy backfill

Backfill deterministik dan replay-safe:

1. Semua store dengan `owner_id` valid dikelompokkan berdasarkan owner.
2. Default organization ID memakai UUID owner yang sama. Beberapa store milik owner yang sama masuk ke satu organisasi tanpa mengubah `stores.id`.
3. Nama awal organisasi diambil deterministik dari store pertama berdasarkan `created_at, id`; nama dapat diperbaiki kemudian tanpa mengubah identity.
4. Owner mendapat `organization_members.role = 'owner'` dan existing owner branch membership dipertahankan.
5. Store tanpa owner tidak dipasangkan ke user lain. Row tetap operasional melalui compatibility path existing dan dicatat pada `organization_backfill_issues`.
6. Backfill memakai PK/unique constraint dan `ON CONFLICT`, sehingga replay tidak menggandakan organization atau membership.

Tidak ada produk, transaksi, stock movement, purchasing, opname, shift, saved order, atau sync receipt yang dipindahkan atau diduplikasi.

## 5. Authorization model

### Invariant server

`profiles.store_id` hanya pointer pilihan aktif. Akses efektif harus lulus `can_access_store(store_id, auth.uid())`:

- branch aktif; dan
- actor adalah owner branch, owner/admin organisasi, atau anggota branch aktif.

`current_store_id()` di-hardening agar mengembalikan pointer hanya jika invariant tersebut benar. Dengan demikian policy existing yang membandingkan `store_id = current_store_id()` otomatis default-deny setelah revocation, branch deactivation, atau pointer legacy invalid.

### RPC utama

- `list_authorized_branches()`: hanya mengembalikan branch yang dapat diakses actor.
- `switch_active_branch(p_store_id)`: lock profile, validasi branch/membership, lalu update pointer melalui SECURITY DEFINER.
- `create_branch(...)`: hanya organization owner/admin; membuat branch dengan ID baru tanpa menyentuh branch lama.
- `update_branch_profile(...)`: memerlukan hak administrasi branch.
- existing `upsert_store_member` / `deactivate_store_member`: tetap menjadi workflow staf terkecil; tidak membuat invitation/auth system baru.

Semua SECURITY DEFINER baru memakai controlled `search_path`, object qualification, explicit `auth.uid()` validation, dan grant hanya kepada `authenticated` jika memang merupakan API aplikasi.

### Cashier

RPC membership menolak penambahan cashier aktif kedua. Konflik legacy tidak diperbaiki dengan menebak; konflik dicatat dan branch switching cashier ditolak sampai membership diperbaiki. Seorang actor yang juga benar-benar owner organisasi lain tetap memiliki owner access pada organisasinya; role dievaluasi per branch.

## 6. Active branch switching

Urutan client:

1. Panggil `switch_active_branch`.
2. Setelah acknowledgement server, invalidate `profileProvider`.
3. Naikkan scope epoch existing agar provider produk, transaksi, inventory, purchasing, opname, shift, reports, settings, cart, dan RBAC dibangun ulang.
4. Muat daftar branch dan profile terbaru.
5. Tampilkan branch aktif hanya dari state server terbaru.

Failure tidak mengubah state client menjadi branch target. Direct UPDATE `profiles.store_id` tetap tidak memiliki column privilege.

## 7. Saved Order Sync compatibility

Karena `stores.id` tetap branch ID:

- Drift schema tidak perlu diubah;
- pending operation Branch A tetap memiliki `store_id = A`;
- switch ke B tidak menghapus atau menulis ulang outbox A;
- scope guard existing mencegah claim/apply response A pada UI B;
- RPC request yang sudah masuk server menangkap authorized current store pada transaksinya; response lama tetap ditolak oleh client scope guard setelah switch;
- revocation menyebabkan server authorization failure dan operation tetap durable sebagai blocked, bukan dihapus.

## 8. Cross-module isolation

Produk, metadata kategori, inventory, ledger, purchasing, receiving, opname, POS, transactions, saved orders, shifts, dashboard, reports, dan settings tetap memakai `store_id = current_store_id()` atau RPC yang menurunkan store dari authenticated context. Hardening `current_store_id()` dan authorized switch memperluas invariant yang sama tanpa rewrite setiap modul.

Organization-wide analytics tidak dibuat pada Phase 2. Foundation authorization tersedia, tetapi aggregation lanjutan harus memakai daftar branch authorized dan tidak boleh menggabungkan cash drawer fisik.

## 9. Flutter dan responsive direction

- Layar branch menampilkan organization, branch aktif, role, status, dan aksi yang benar-benar diizinkan server.
- Phone memakai list/card satu kolom dan dialog/form yang dapat scroll dengan keyboard inset.
- Tablet membatasi lebar konten/form dan memakai ruang ekstra untuk ringkasan + daftar, tanpa tabel lebar yang memaksa horizontal scroll.
- Branch switch tersedia dari drawer/current branch affordance dan branch management screen.
- Loading, empty, error, long name, unauthorized action, dan in-progress state eksplisit.
- Design system Etoong dipertahankan; tidak ada redesign POS.

## 10. Option A versus Option B

| Aspek | Option A: stores = branch | Option B: tabel branches |
|---|---|---|
| FK/history | Tidak berubah | Mapping/rewrite seluruh FK |
| RPC/RLS | Hardening terpusat | Dual identity di setiap boundary |
| Drift/Sync | `store_id` tetap valid | Perlu mapping branch/store local-server |
| Reporting | Existing per-store tetap benar | Risiko join/mapping tidak konsisten |
| Rollout | Additive | Migrasi lintas seluruh modul |
| Maintenance | Satu branch identity | Dua identity untuk konsep sama |

**Keputusan:** Option A. Option B ditolak karena biaya dan blast radius tidak sebanding dengan manfaat pada model repository aktual.

## 11. Deployment dan recovery

- Migration hanya dijalankan pada isolated local/PGlite dalam sesi ini.
- Sebelum staging: konfirmasi project ref, backup/restore, migration history, duplicate cashier/owner conflict report, akun dua organisasi, dan approval Product Owner.
- Rehearsal wajib memakai data single-store, multi-store owner, staff roles, transaction/inventory/purchasing history, dan pending Saved Order outbox.
- Recovery memakai forward repair. Jangan menghapus organization/membership atau receipt yang sudah dipakai.
- `complete_fresh_setup.sql` hanya untuk database baru dan diregenerasi oleh script repository; tidak boleh diterapkan pada database existing.

## 12. Risiko dan batasan

- PGlite bukan bukti hosted RLS atau concurrency dua koneksi nyata.
- Existing signup membuat default store untuk setiap user. User yang juga menerima branch role dapat memiliki role berbeda pada organisasi lain; role selalu dievaluasi per branch. Invitation lifecycle penuh tidak dibuat pada fase ini.
- Organization-wide reporting, stock transfer, register, mandatory shift target, dan offline cash sale tetap deferred.
- iOS/iPad tidak dapat diklaim tested pada Windows.
