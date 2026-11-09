# Etoong Hybrid Offline-First Implementation Plan v2

**Versi:** 2.0
**Tanggal:** 6 November 2026
**Status:** Phase 1B + Phase 2 organization/multi-branch implemented dan terverifikasi lokal; hosted/device gates belum lulus
**Scope eksekusi aktif:** Phase 1B dan Phase 2 (local); Phase 3+ belum dimulai
**Owner keputusan produk:** Product Owner Etoong

## Changelog

### v2.0, 6 November 2026

- Mempertahankan bukti dan kontrak Phase 0 serta Phase 1A dari plan v1.
- Mengaktifkan urutan roadmap v1.2: Phase 1B, Phase 2 organization/branch, Phase 3 register/shift, Phase 4 offline cash POS, Phase 5 extended offline, Phase 6 freeze/UAT/audit.
- Memverifikasi path, class, table, RPC, dan test terhadap repository aktual.
- Menetapkan kontrak Phase 1B untuk operation envelope, server receipt, retry, conflict, lifecycle trigger, status UI, compatibility, dan recovery.
- Membatasi implementasi saat ini pada `saved_order.upsert` dan `saved_order.delete`.

### v1.0, 6 November 2026

- Phase 0 security hardening dan Phase 1A durable local saved order foundation.
- Dokumen historis tersedia melalui Git history dan `../phases/phase-1a/PHASE1A_IMPLEMENTATION_REPORT.md`.

## 1. Tujuan dan batas scope

Phase 1B membangun Reliable Saved Order Sync Engine di atas Drift Phase 1A. Engine memproses outbox durable dengan identitas operasi stabil, server idempotency, acknowledgment tervalidasi, optimistic version conflict, retry terukur, dan isolasi user/store.

Termasuk:

- `saved_order.upsert` dan `saved_order.delete`.
- Local outbox schema v2 dan migration data-preserving.
- Server operation receipt/inbox dan RPC sinkronisasi baru.
- Worker foreground yang dipicu startup, resume, koneksi kembali, dan retry manual.
- Status queued, syncing, synced, retry, conflict, dan blocked.
- Saved Orders UI status pada smartphone dan tablet.

Tidak termasuk:

- Offline cash sales, perubahan checkout atomicity, stock mutation, revenue posting.
- Organization/multi-branch schema, register, mandatory shift, offline purchasing/opname.
- Hosted migration deployment tanpa target staging, backup, dan approval.
- Klaim background execution ketika OS menangguhkan aplikasi.
- Enkripsi database lokal dan redesign POS.

## 2. Hierarki keputusan

1. `../requirements/Etoong_Requirement_Hybrid_Offline_First_v1.2_2026-11-06.md` menentukan target bisnis HYB-01 sampai HYB-20.
2. Repository aktual menentukan kontrak as-is.
3. Plan ini menentukan pendekatan teknis bertahap.
4. Automated tests membuktikan hanya cakupan yang dijalankan.
5. Hosted staging, device smoke, deep manual UAT, dan release gate dilaporkan terpisah.

Requirement bisnis tidak berubah: universal POS, owner multi-cabang, kasir terikat cabang, shift per register, open shift wajib sebelum sale, Hybrid Offline-First, No Stock No Sale, tanpa negative stock otomatis, QRIS melalui kanal merchant eksternal, conflict reconciliation, audit keuangan/stok, dan pending data tidak hilang.

## 3. Baseline repository terverifikasi

### Git dan toolchain

- Repository root: `D:\Etoong`, bukan worktree.
- Branch: `master`, HEAD `13cc0a04232fa7ee3ccf826fe9d47cb1a9fa0592`.
- Working tree memiliki perubahan dokumentasi milik pengguna sebelum Phase 1B; perubahan tersebut dipertahankan.
- Flutter 3.41.8, Dart 3.11.5, Node 24.15.0, npm 11.12.1.
- Baseline aktual: `flutter analyze` PASS, `flutter test` 233 PASS, PGlite 80 PASS.
- Full Flutter output masih memperlihatkan overflow legacy Rekap Kas dan Attendance yang ditelan test historis.

### Phase 0 dan 1A yang tersedia

- `supabase/migrations/20261106_phase0_security_readiness.sql` melindungi `profiles.store_id` dan product writes pada local PGlite; hosted status belum terverifikasi.
- `lib/local/app_database.dart` berisi Drift schema v1: `local_saved_orders` dan `sync_outbox`.
- `lib/repositories/saved_order_repository.dart` menyediakan local atomic save/outbox, merge, tombstone, dan user/store scope.
- `lib/services/saved_order_remote_data_source.dart` memanggil `save_held_order` dan `delete_held_order` secara langsung.
- `lib/providers/saved_order_provider.dart` melakukan local-first save lalu best-effort remote call, tetapi belum memiliki outbox worker.
- `lib/screens/pos/widgets/saved_orders_sheet.dart` menampilkan saved order tanpa status sync lengkap.
- Server `public.saved_orders`, `save_held_order`, `delete_held_order`, dan optimistic `version` tersedia dari migration historis.

### Gap Phase 1B yang dibuktikan source

- `save_held_order` belum menerima `operation_id` atau `payload_hash`, sehingga create yang commit lalu timeout dapat terduplikasi.
- Provider mencoba remote langsung dan tidak menguras outbox setelah restart/reconnect.
- Outbox belum memiliki lease, next attempt, failure class, dependencies, schema version, atau durable terminal state.
- Delete server memakai hard delete; timeout delete tidak mempunyai receipt yang dapat di-lookup.
- Operasi gagal hanya dipertahankan sebagai pending tanpa klasifikasi dan status UI.

## 4. Arsitektur Phase 1B

```text
Saved Orders UI
  -> SavedOrderNotifier: local command dan state list
  -> SavedOrderSyncEngine: single drain, classify, backoff
  -> SavedOrderSyncLifecycleObserver: resume dan connectivity trigger
  -> SavedOrderRepository: Drift transaction, claim lease, ack/conflict/retry
  -> SavedOrderRemoteDataSource: sync_saved_order_operation RPC
  -> PostgreSQL: saved_order_sync_operations + saved_orders
```

Pemisahan tanggung jawab:

- Widget hanya menampilkan state dan memicu retry.
- Provider mengikat lifecycle/scope Riverpod, bukan menyimpan algoritma retry.
- Engine tidak bergantung widget dan diuji dengan fake remote/clock/random.
- Repository menjadi satu-satunya penulis state Drift.
- Server menjadi boundary otorisasi, idempotency, dan optimistic concurrency.

## 5. Identity envelope dan compatibility

Envelope v1:

| Field | Phase 1B | Strategi masa depan |
|---|---|---|
| `operation_id` | wajib, TEXT stabil | reusable semua operation type |
| `operation_type` | `saved_order.upsert/delete` | enum diperluas via migration |
| `payload_hash` | wajib dan immutable setelah attempt | selalu diverifikasi dengan payload server |
| `user_id` | wajib lokal, server memakai `auth.uid()` | tidak dipercaya dari client |
| `store_id` | wajib lokal, server memakai `current_store_id()` | mapping branch diputuskan Phase 2 |
| `device_id` | nullable | registrasi device belum dipalsukan |
| `occurred_at` | wajib UTC client | bukan satu-satunya sumber ordering |
| `client_schema_version` | wajib, mulai `1` | reject eksplisit bila incompatible |
| `dependency_ids` | JSON array lokal | ordering causal lintas tipe berikutnya |
| `organization_id` | tidak dibuat | ditambah saat schema Phase 2 tersedia |
| `branch_id` | tidak dibuat | existing `store_id` tidak diam-diam diubah arti |
| `register_id`, `shift_id` | tidak dibuat | nullable extension Phase 3/4 |

Compatibility rules:

- RPC historis tetap tersedia untuk app lama selama rollout.
- App Phase 1B memakai RPC baru `sync_saved_order_operation`.
- Migration server hanya additive dan tidak mengubah checkout RPC.
- Drift v1 dimigrasikan ke v2 tanpa menghapus saved order atau pending outbox.
- Legacy outbox mendapat default envelope dan tetap eligible untuk sync.

## 6. Server idempotency dan conflict protocol

Table baru `public.saved_order_sync_operations` menyimpan operation receipt per authorized store dan user. RPC baru:

```text
sync_saved_order_operation(
  p_operation_id TEXT,
  p_operation_type TEXT,
  p_payload JSONB,
  p_payload_hash TEXT,
  p_occurred_at TIMESTAMPTZ,
  p_client_schema_version INT,
  p_device_id TEXT,
  p_dependency_ids TEXT[]
) RETURNS JSONB
```

Server invariants:

1. Derive `user_id` dan `store_id` dari authenticated context.
2. Require `pos.sell` untuk setiap write.
3. Operation ID yang sama dengan payload/hash yang sama mengembalikan receipt lama.
4. Operation ID yang sama dengan payload atau hash berbeda ditolak sebagai `payload_mismatch`.
5. Upsert pertama membuat saved order satu kali; replay tidak membuat row kedua.
6. Upsert existing memakai optimistic version atau acknowledged dependency version.
7. Stale version menghasilkan durable conflict receipt, bukan overwrite.
8. Delete menghasilkan tombstone server (`status='cancelled'`) dan receipt; replay aman.
9. Cross-store atau cross-user operation tidak dapat digunakan untuk membaca/mengubah receipt tenant lain.
10. Acknowledgment memuat `operation_id`, `payload_hash`, outcome, server aggregate ID/version, dan server time.

RLS diaktifkan dan dipaksa pada operation table. Direct table privileges untuk authenticated tidak diberikan; akses aplikasi melalui SECURITY DEFINER RPC yang memvalidasi scope.

## 7. Local outbox state machine

```text
queued -> syncing -> acknowledged
   |         |
   |         +-> queued (transient + next_attempt_at)
   |         +-> conflict (business/version/payload)
   |         +-> blocked (authorization/schema/invalid ack)
   +-> cancelled only when proven never attempted and superseded locally
```

Rules:

- Claim memakai transaction dan durable lease agar dua trigger tidak mengirim row yang sama bersamaan.
- Lease expired dipulihkan pada drain berikutnya.
- Dependency harus acknowledged sebelum child dapat diklaim.
- Dependency conflict/blocked membuat child blocked dan tetap tersimpan.
- Retry exponential backoff dengan jitter dibatasi; metadata dipersist.
- Network, timeout, dan transient server error retry otomatis.
- Authorization, schema incompatibility, invalid acknowledgment, dan payload mismatch tidak infinite retry.
- Scope diperiksa sebelum claim, sebelum remote call, dan sebelum apply response.
- Ack hanya diterapkan bila operation ID dan payload hash cocok.

## 8. Saved order merge dan reconciliation

- Pending/local newer content tidak ditimpa snapshot server.
- Tombstone lokal dan server mencegah deleted order muncul kembali.
- Ack operasi lama boleh mengisi korelasi `server_id`, tetapi tidak mengganti payload local yang mempunyai operasi lebih baru.
- Optimistic version conflict memberi status `needs review` dan pesan yang dapat ditindaklanjuti.
- Repair path Phase 1B adalah retry aman untuk transient failure dan status explicit untuk conflict/blocked; resolusi bisnis otomatis tidak dibuat.
- Logout/store switch mengosongkan state aktif tetapi tidak menghapus pending row scope lama.
- Saved order tetap bukan sale, tidak masuk revenue, dan tidak mengubah stock ledger.

## 9. Lifecycle dan connectivity

- Startup/provider initialization memicu drain setelah scope auth/store tersedia.
- App resume memicu drain.
- Connectivity available hanya menjadi trigger. Keberhasilan ditentukan RPC, bukan status jaringan.
- Manual retry tersedia pada Saved Orders UI.
- Tidak ada janji background execution saat app suspended/terminated.
- Concurrent triggers digabung oleh in-memory guard dan durable database lease.

## 10. UI dan responsive direction

Reading this as: layar kerja POS untuk kasir smartphone/tablet, mengikuti design system Etoong yang ada, dial ENERGY 1 / RHYTHM 1 / MOTION 1.

Alasan keputusan visual:

- Warna, type, radius, dan sheet mengikuti `AppTheme` agar status sync tidak menjadi redesign terpisah.
- Status memakai label dan icon, bukan warna saja, agar dapat dibaca dan diakses.
- Header status menjawab pertanyaan utama: apakah draft aman tersimpan dan apakah server sudah mengakui.
- Pada phone, row action dapat wrap/stack tanpa horizontal overflow; pada tablet sheet tetap dibatasi `AppTheme.kMaxModalWidth`.
- Empty state, enam status sync, retry manual, dan long-name reflow diuji. Provider Saved Orders saat ini mengembalikan list sinkron, bukan `AsyncValue`, sehingga loading/error fetch state tidak dipalsukan di widget ini.

Viewport logical minimum:

- Smartphone: 320x640, 360x800, 393x852, 412x915.
- Tablet: 600x960, 800x1280, 1024x1366, 1280x800.
- Text scale 1.0 dan 1.5, portrait/landscape sesuai ukuran.
- Keyboard/insets tidak relevan pada sheet ini karena Phase 1B tidak menambah input form; statusnya dicatat N/A, bukan PASS device.

## 11. File impact terencana

### Flutter/Drift

- Modify `lib/local/app_database.dart` dan generated `app_database.g.dart`.
- Modify `lib/models/saved_order.dart`.
- Add typed sync operation, result, failure, dan telemetry models di `lib/models/`.
- Modify `lib/repositories/saved_order_repository.dart`.
- Modify `lib/services/saved_order_remote_data_source.dart`.
- Add `lib/services/saved_order_sync_engine.dart`.
- Add lifecycle/connectivity trigger terpisah di `lib/services/` atau `lib/widgets/` mengikuti dependency final.
- Modify `lib/providers/saved_order_provider.dart`.
- Modify `lib/screens/pos/widgets/saved_orders_sheet.dart`.
- Modify `lib/app.dart` untuk lifecycle wrapper bila diperlukan.

### PostgreSQL/PGlite

- Add `supabase/migrations/20261106_phase1b_saved_order_sync.sql`.
- Add `supabase/tests/phase1b_saved_order_sync.test.mjs`.
- Modify migration loaders dan fresh setup validation.
- Regenerate `supabase/complete_fresh_setup.sql` hanya melalui script pada PGlite kosong.

### Tests/docs

- Extend Drift, repository, provider, dan remote tests.
- Add sync engine tests dan Saved Orders responsive widget tests.
- Update traceability, quality gates, ADR, dan Phase 1B report.

## 12. TDD task sequence

1. **Contract and SQL RED:** replay, payload mismatch, timeout lookup, stale version, tenant/permission, delete tombstone.
2. **Drift migration RED:** v1 reopen to v2, metadata persistence, invalid transitions, lease recovery, scope isolation.
3. **Repository RED:** claim ordering, concurrent claims, ack validation, transient retry, terminal conflict, attempted delete preservation.
4. **Engine RED:** success, offline, timeout after commit, duplicate triggers, restart, user/store switch, invalid ack.
5. **Provider/lifecycle RED:** startup, resume, reconnect trigger, scope guard, manual retry.
6. **UI RED:** status visibility and eight viewport matrix with 1.0/1.5 text scaling.
7. **Regression:** analyze, full Flutter, PGlite, fresh build/smoke, diff/secret checks.

Production code tidak ditulis sebelum test terkait terlihat gagal karena behavior belum tersedia.

## 13. Acceptance criteria Phase 1B

1. Operation identity stabil dan payload immutable setelah first attempt.
2. Pending operations bertahan setelah database/provider reopen.
3. Worker memproses queue pada trigger yang didukung.
4. Retry tidak membuat duplicate saved order.
5. Timeout setelah server commit pulih melalui identical replay/receipt.
6. Ack invalid tidak mengubah state menjadi synced.
7. Tombstone lokal/server mencegah resurrection.
8. Stale update menjadi explicit conflict.
9. Authorization/schema failure terminal, tidak infinite retry.
10. User/store switch tidak membaca, mengirim, atau menerapkan ack scope lain.
11. Existing checkout contract tidak berubah.
12. Automated tests relevan PASS dan Flutter analyze bersih.
13. Migration additive, Drift migration mempertahankan data.
14. Saved Orders tidak overflow pada matrix smartphone/tablet.
15. Matrix dan report diperbarui dengan gate terpisah.

## 14. Migration, rollback-forward, dan recovery

### PostgreSQL

- Migration forward-only, additive, dan idempotent.
- RPC lama tidak dihapus.
- Hosted apply dilarang dalam sesi ini.
- Sebelum staging apply: verifikasi project ref, backup, migration history, akun dua tenant, dan approval.
- Recovery menggunakan compensating migration/forward fix. Jangan drop operation receipts yang sudah dipakai.

### Drift

- Schema v1 ke v2 menambah metadata atau rebuild table secara transactional bila constraint berubah.
- Test membuka file v1 dengan pending rows lalu memverifikasi seluruh row v2.
- Bila migration gagal, database open gagal eksplisit; aplikasi tidak mengklaim synced dan file tidak dihapus otomatis.

### Operational recovery

- Crash saat syncing dipulihkan lewat lease expiry.
- Timeout menggunakan operation replay yang identik.
- Conflict/blocked tetap tersimpan untuk review dan retry hanya bila aman.
- Pending data tidak dihapus saat logout atau store switch.

## 15. Quality gates dan status evidence

| Gate | Syarat Phase 1B | Status setelah implementasi lokal |
|---|---|---|
| Local automated | Analyze, full Flutter, PGlite, migration, responsive | PASS: analyze bersih, Flutter 273/273, PGlite 89/89, targeted 57/57 |
| Hosted integration | Migration + authenticated 2-tenant sync smoke | BLOCKED, target/credential/approval tidak tersedia |
| Device responsive smoke | Android phone/tablet targeted smoke | NOT RUN; debug APK build PASS, interactive device smoke belum dilakukan |
| iOS/iPad | Actual device/simulator | NOT TESTED pada Windows |
| Deep manual UAT | Seluruh FTR pada Phase 6 | PENDING |
| Production release | Separate PO sign-off | NOT EVALUATED |

## 16. Roadmap setelah Phase 1B

- Phase 2: organization dan multi-branch foundation.
- Phase 3: multi-register dan mandatory shift.
- Phase 4: offline cash POS dan inventory conflict reconciliation.
- Phase 5: extended offline operations dan cross-module closure.
- Phase 6: feature freeze, deep manual UAT, performance, dan independent audit.

Eksekusi ini berhenti setelah Phase 1B dan tidak mengimplementasikan Phase 2.

## 17. Status Phase 2 (Organization & Multi-Branch Foundation)

Phase 2 diimplementasikan lokal pada branch `feat/phase2-multibranch` sesuai Option A (`stores` tetap branch fisik). Detail kontrak di `PHASE2_ARCHITECTURE_DESIGN.md`, keputusan di ADR-008, dan bukti di `../phases/phase-2/PHASE2_IMPLEMENTATION_REPORT.md`.

| Gate | Syarat Phase 2 | Status setelah implementasi lokal |
|---|---|---|
| Local automated | Analyze, full Flutter, migrasi, responsive matrix | PASS: analyze bersih, Flutter 310/310, branch provider 9/9, branch UI/nav 27/27 |
| PGlite SQL | Backfill deterministik, scope hardening, management/switch RPC, RLS/grants | PASS: Phase 2 targeted 11/11, full PGlite 100/100 |
| Fresh schema/smoke | Snapshot memuat migrasi Phase 2 lintas tanggal | PASS: 29 sumber, 29 tabel publik, 70 fungsi |
| Hosted staging | Migrasi + RLS + two-connection switch smoke | BLOCKED: target/backup/credential/approval tidak tersedia |
| Device responsive smoke | Android phone/tablet klik-through | NOT RUN: build APK debug PASS, smoke interaktif belum dilakukan |
| iOS/iPad | Actual device/simulator | NOT TESTED pada Windows |
| Deep manual UAT | Seluruh FTR pada Phase 6 | PENDING |

Phase 2 menghentikan implementasi pada foundation: organization-wide reporting, stock transfer, register, mandatory shift, dan offline cash sale tetap deferred.
