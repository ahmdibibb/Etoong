# Hybrid Offline Phase 0 dan Phase 1A Implementation Plan

> **Untuk agent implementasi:** gunakan TDD untuk setiap perubahan perilaku. Test harus terlihat RED karena perilaku yang hilang, lalu GREEN setelah perubahan minimum. Jangan commit atau push dalam sesi ini.

**Tujuan:** Menutup blocker keamanan Phase 0 lalu membangun local durable foundation untuk saved order, tanpa mengaktifkan offline checkout atau mengklaim full sync.

**Arsitektur:** Security hardening dilakukan dengan migration Supabase forward-only dan diuji sebagai role `authenticated` pada PGlite. Phase 1A memakai Drift/SQLite dengan tabel scoped user dan store, repository lokal transaksional, remote data source terpisah, serta provider yang melakukan local-first save dan merge server tanpa menghapus operasi pending.

**Tech stack:** Flutter 3.41.8, Dart 3.11.5, Riverpod 3, Drift 2.x, SQLite 3, Supabase Flutter, Node test runner, dan PGlite.

**Spec:** `docs/Etoong_Requirement_Hybrid_Offline_First_v1.1_2026-11-06.md`

## Global constraints

- Ikuti urutan Inspect, Verify, Plan, Implement Limited Scope, Test, Report.
- Jangan akses atau mengubah production/hosted database.
- Jangan menjalankan `complete_fresh_setup.sql` pada database existing.
- Jangan mengubah migration historis. Tambah migration baru yang additive/idempotent.
- Jangan commit atau push.
- Jangan implementasikan offline cash sale, worker sync penuh, multi-register, multi-branch, QRIS gateway, atau Phase 1B+.
- Jangan menyatakan manual UAT PASS tanpa bukti manual.
- `Synced` hanya boleh diberikan setelah server acknowledgement.

## Review focus

1. Perubahan `profiles.store_id` oleh role `authenticated` harus ditolak tanpa merusak pembacaan profil.
2. Kasir harus tetap dapat membaca katalog toko, tetapi INSERT/UPDATE/DELETE produk langsung harus ditolak.
3. Refresh server kosong tidak boleh menghapus saved order lokal berstatus pending.
4. Pergantian akun atau toko tidak boleh menampilkan row dari scope sebelumnya, termasuk sesaat selama provider melakukan init async.
5. Kegagalan local commit tidak boleh mengosongkan cart atau menampilkan pesan berhasil.

## File structure

### Phase 0

- `supabase/migrations/20261106_phase0_security_readiness.sql`: hardening profile tenant binding dan product write RBAC.
- `supabase/tests/phase0_security.test.mjs`: reproduksi akses sebagai role `authenticated`.
- `supabase/tests/fresh_setup_helpers.mjs`: database fresh PGlite dengan grant Supabase API yang disimulasikan.
- `supabase/tests/build_fresh_setup.mjs`: memasukkan migration Phase 0 baru ke snapshot fresh setup.

### Phase 1A

- `lib/local/app_database.dart`: schema Drift, version, migration, dan constructor produksi/testing.
- `lib/local/app_database.g.dart`: hasil code generation Drift.
- `lib/models/saved_order.dart`: model saved order dengan stable local ID, optional server ID, version, dan sync status.
- `lib/repositories/saved_order_repository.dart`: transaksi lokal, scope query, merge server, tombstone, dan outbox minimum.
- `lib/services/saved_order_remote_data_source.dart`: operasi Supabase existing yang dapat diganti fake pada test.
- `lib/providers/saved_order_provider.dart`: orchestration local-first dan state hanya untuk scope aktif.
- `lib/screens/pos/cart_screen.dart`: menunggu local commit sebelum clear cart atau pesan sukses.
- `test/local/app_database_test.dart`: create, reopen, migration, atomisitas, dan scope.
- `test/repositories/saved_order_repository_test.dart`: pending merge, acknowledgement, tombstone, dan outbox.
- `test/providers/saved_order_provider_test.dart`: recreation, relogin, remote failure, dan stale async scope.

## Local data contract Phase 1A

### `local_saved_orders`

- `local_id`: stable ID, primary key.
- `server_id`: nullable UUID dari server, unique bila ada.
- `user_id`, `store_id`: scope wajib dan selalu masuk setiap query.
- `table_name`, `items_json`, `total_amount`, `status`.
- `server_version`: versi terakhir yang acknowledged.
- `sync_status`: `pending`, `acknowledged`, atau `failed`; tidak pernah `acknowledged` tanpa response server.
- `created_at`, `updated_at`.

### `sync_outbox`

- `operation_id`: stable ID, primary key.
- `user_id`, `store_id`, `aggregate_type`, `aggregate_id`.
- `operation_type`: hanya `saved_order.upsert` dan `saved_order.delete` pada Phase 1A.
- `payload_json`, `payload_hash`, `sync_status`, `retry_count`, `last_error`, `local_created_at`, `server_ack_at`, `server_reference_id`.

Penulisan saved order dan outbox dilakukan dalam satu transaksi Drift. Delete offline memakai tombstone sampai server acknowledgement agar refresh tidak menghidupkan kembali order. Phase 1A belum memiliki background retry worker; pending operation tetap durable untuk Phase 1B.

## Task 1: Phase 0 security gate

**Interfaces**

- Produces: profile tenant binding yang immutable dari client dan product write policy berbasis `products.manage`.
- Consumes: `current_store_id()`, `has_store_permission(UUID, TEXT, UUID)`, serta matriks RBAC existing.

- [ ] Jalankan `node --test phase0_security.test.mjs` dan verifikasi RED karena operasi yang seharusnya ditolak masih berhasil.
- [ ] Tambah migration `20261106_phase0_security_readiness.sql`.
- [ ] Drop dan buat ulang policy update profil dengan explicit `WITH CHECK`, lalu batasi column privilege agar `store_id` tidak dapat ditulis role `authenticated`.
- [ ] Buat ulang policy INSERT/UPDATE/DELETE produk dengan syarat store scope dan `has_store_permission(store_id, 'products.manage')`.
- [ ] Pastikan policy SELECT produk tetap memungkinkan katalog dibaca role operasional yang sudah sah.
- [ ] Masukkan migration baru ke loader test dan fresh setup generator.
- [ ] Regenerasi snapshot hanya pada PGlite kosong, lalu jalankan targeted test dan seluruh npm suite.

## Task 2: Perbaiki baseline test stale

- [ ] Ubah assertion `Nomor WhatsApp` menjadi field registrasi yang diwajibkan requirement aktual.
- [ ] Jalankan targeted `flutter test test/layout/auth_forms_test.dart`.
- [ ] Jalankan full `flutter test` dan catat seluruh known limitation yang masih muncul.

## Task 3: Drift foundation dan schema version 1

**Interfaces**

- Produces: `AppDatabase`, `LocalSavedOrder`, `SyncOutboxEntry`, dan constructor in-memory/file untuk test.
- Consumes: directory aplikasi dari `path_provider` dan SQLite native runtime.

- [ ] Tambah dependency Drift/SQLite yang kompatibel dan codegen dev dependency.
- [ ] Tulis test create, close, reopen, dan baca kembali row.
- [ ] Tulis test bahwa scope A tidak dapat dibaca melalui query scope B.
- [ ] Tulis test transaksi rollback tidak meninggalkan saved order tanpa outbox.
- [ ] Implement schema version 1, index scope, unique server ID, constraint status, serta migration strategy eksplisit.
- [ ] Generate file Drift dan jalankan test local database.

## Task 4: Saved order repository dan merge

**Interfaces**

- Produces: repository methods `loadVisible`, `savePending`, `acknowledgeSave`, `markDeletePending`, `acknowledgeDelete`, `mergeServerSnapshot`, dan `completeLocally`.
- Consumes: `AppDatabase`, stable operation ID, JSON model cart, dan scope user/store.

- [ ] Tulis test bahwa save menghasilkan saved order dan satu outbox dalam transaksi yang sama.
- [ ] Tulis test server snapshot kosong mempertahankan pending local.
- [ ] Tulis test server row acknowledged diperbarui berdasarkan server ID/version tanpa menggandakan local row.
- [ ] Tulis test synced row yang hilang dari snapshot dihapus, tetapi tombstone/pending tidak dihidupkan kembali.
- [ ] Tulis test max 30 tidak pernah membuang pending operation.
- [ ] Implement merge transaksional minimum sampai seluruh test hijau.

## Task 5: Provider local-first dan remote acknowledgement

**Interfaces**

- Produces: state provider yang selalu berasal dari local repository scope aktif dan remote data source yang injectable.
- Consumes: repository Task 4, `currentUserIdProvider`, `profileProvider`, dan RPC saved order existing.

- [ ] Tulis fake remote dan test save tetap pending saat remote gagal.
- [ ] Tulis test server response mengubah row menjadi acknowledged dan menyimpan `server_id`.
- [ ] Tulis test provider recreation/relaunch memulihkan pending order.
- [ ] Tulis test perpindahan user/store langsung menghasilkan state kosong dan hasil init scope lama diabaikan.
- [ ] Migrasikan cache SharedPreferences scoped secara idempoten; hapus hanya key yang sudah berhasil di-import.
- [ ] Implement provider tanpa swallowed local persistence error. Remote error boleh menghasilkan pending, bukan success sync palsu.

## Task 6: Cart success semantics dan checkout compatibility

- [ ] Tulis widget/unit test bahwa cart tidak dibersihkan bila local save gagal.
- [ ] Await `saveOrder()` dan `updateOrder()` sebelum clear cart, pop, atau snackbar.
- [ ] Gunakan copy `Pesanan tersimpan di perangkat` setelah local commit. Jangan mengklaim server sync.
- [ ] Saat checkout online terhadap order acknowledged, gunakan `server_id`; order local pending tetap memakai checkout online biasa dan dibersihkan lokal hanya sesudah transaksi server berhasil.
- [ ] Jalankan regression test saved-order checkout, POS/cart, stock ledger, auth, dan onboarding.

## Task 7: Verification dan report

- [ ] Jalankan format dan code generation consistency check.
- [ ] Jalankan targeted Drift/repository/provider/widget tests.
- [ ] Jalankan `flutter analyze`.
- [ ] Jalankan full `flutter test`.
- [ ] Jalankan `npm.cmd test`, `npm.cmd run build:fresh`, dan `npm.cmd run smoke:fresh` pada PGlite kosong.
- [ ] Jalankan `bash tool/check_no_redaction.sh`.
- [ ] Tulis `docs/PHASE1A_IMPLEMENTATION_REPORT.md` dengan hasil aktual, file berubah, RED to GREEN evidence, batasan, UAT PENDING, dan pekerjaan Phase 1B+ yang ditunda.

## Keputusan keamanan lokal

Phase 1A memakai logical isolation melalui kolom `user_id` dan `store_id` pada setiap row dan setiap query. Logout tidak menghapus data pending agar relogin akun yang sama dapat memulihkannya; provider wajib mengosongkan state segera dan akun lain tidak dapat query scope lama.

Database belum diklaim terenkripsi pada Phase 1A. SQLCipher, key lifecycle, remote wipe, dan retention membutuhkan threat model serta keputusan produk yang belum tersedia. Risiko data-at-rest ini harus dicatat dan tidak boleh disamarkan sebagai selesai.

## Exit gate

Phase 1A selesai hanya bila:

- security regression Phase 0 hijau;
- database dapat dibuka ulang dan pending order pulih;
- saved order plus outbox terbukti atomik;
- refresh server tidak menghapus pending local;
- akun/toko lain tidak melihat data scope lama;
- UI baru menampilkan sukses setelah local commit;
- seluruh hasil test aktual dan keterbatasan perangkat nyata dilaporkan.
