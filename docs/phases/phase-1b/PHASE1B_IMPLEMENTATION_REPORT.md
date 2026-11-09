# Phase 1B Reliable Saved Order Sync Engine: Implementation Report

**Tanggal:** 6 November 2026
**Repository:** `D:\Etoong`
**Branch dan baseline:** `master`, `13cc0a04232fa7ee3ccf826fe9d47cb1a9fa0592`
**Scope:** `saved_order.upsert/delete` saja
**Production readiness:** NOT EVALUATED

## 1. Outcome

Phase 1B diimplementasikan dan lulus local engineering gates. Saved order sekarang memakai Drift outbox durable, operation identity stabil, server receipt idempotent, acknowledgement tervalidasi, retry/backoff, conflict dan blocked state, lease recovery, dependency ordering, lifecycle trigger, scope isolation, serta status UI responsif.

Integrasi Supabase hosted belum dibuktikan. Target staging, backup, credential, dan approval tidak tersedia, sehingga hosted migration dan authenticated two-connection smoke tetap **BLOCKED**. Android interactive device smoke belum dijalankan. iOS/iPad tidak diuji pada Windows.

## 2. Implementasi utama

### PostgreSQL dan RPC

- Migration additive `supabase/migrations/20261106_phase1b_saved_order_sync.sql`.
- Receipt durable `saved_order_sync_operations` pada `(user_id, store_id, operation_id)`.
- RPC `sync_saved_order_operation` memvalidasi authenticated scope dan `pos.sell`.
- Replay identik mengembalikan receipt lama; payload mismatch ditolak.
- Stale version menghasilkan conflict receipt.
- Delete menjadi tombstone server `status='cancelled'`.
- RPC historis tidak dihapus dan checkout tidak diubah.

### Drift dan repository

- Schema v2 menambah state outbox, retry metadata, lease, dependency, attempt timestamps, dan server receipt fields.
- Migration v1 ke v2 mempertahankan local saved orders dan pending outbox.
- Claim dan lease recovery dibatasi `user_id/store_id`.
- Payload operation immutable setelah first attempt.
- Upsert baru menjadi child jika parent sudah dicoba.
- Delete setelah upsert mulai dicoba mempertahankan tombstone dan membuat dependent child delete.
- Ack parent memperkaya `server_id`, `expected_version`, serta hash child yang belum pernah dicoba.
- Ack parent tidak memberi false `acknowledged` bila child lebih baru masih outstanding.

### Engine, provider, dan lifecycle

- `SavedOrderSyncEngine` menggabungkan concurrent drain dan memakai injectable clock/jitter.
- Failure transient kembali queued dengan backoff; stale version dan payload mismatch menjadi conflict; authorization/schema/invalid ack menjadi blocked.
- Operation ID dan payload hash receipt wajib cocok sebelum ack diterapkan.
- Scope dicek sebelum claim, remote call, dan response apply.
- Trigger: startup, local command, resume, connectivity available, dan manual retry.
- Tidak ada klaim guaranteed background sync ketika OS menangguhkan app.

### Saved Orders UI

- Enam label status: queued, syncing, acknowledged, retry, conflict, blocked.
- Status memakai text dan icon, bukan warna saja.
- Palet status diverifikasi WCAG AA dengan rasio 6.37:1 sampai 8.33:1.
- Manual retry hanya tampil untuk state retryable dan memanggil `retrySync(force: true)`; conflict/blocked tidak diberi affordance yang tidak berlaku.
- Empty state menjelaskan cara membuat saved order.
- Header, nominal, status, dan action reflow/stack pada ruang sempit atau text scale besar.
- Matrix lulus pada 320x640, 360x800, 393x852, 412x915, 600x960, 800x1280, 1024x1366, dan 1280x800, masing-masing text scale 1.0 dan 1.5.

Arah visual: design system Etoong, ENERGY 1 / RHYTHM 1 / MOTION 1. Tidak ada asset visual baru, gradient, glow, atau motion dekoratif.

## 3. TDD evidence

RED yang diamati sebelum implementasi:

- PGlite gagal karena RPC/table receipt belum tersedia.
- Drift/repository/engine/lifecycle/provider tests gagal pada kontrak baru yang belum ada.
- Saved Orders UI suite gagal 19 test karena label, retry, empty state, dan responsive reflow belum ada.
- Tiga repository tests tambahan gagal karena attempted upsert terhapus saat delete, child tidak dapat diperkaya, dan ack parent memberi false synced.
- Self-review test gagal karena status blocked masih menampilkan retry yang tidak dapat mengubah operation terminal.
- Self-review engine test gagal karena `payload_mismatch` masuk blocked, bukan conflict sesuai ADR.

GREEN akhir:

| Suite/command | Result |
|---|---|
| `flutter test test/local/app_database_test.dart test/repositories/saved_order_repository_test.dart test/services/saved_order_sync_engine_test.dart test/services/saved_order_sync_lifecycle_test.dart test/providers/saved_order_provider_test.dart test/screens/pos/saved_orders_sync_status_test.dart` | PASS 57/57 |
| `flutter analyze` | PASS, no issues |
| `flutter test` | PASS 273/273 |
| `npm.cmd test` di `supabase/tests` | PASS 89/89 |
| `npm.cmd run build:fresh` | PASS, 28 sources, 26 public tables, 59 public functions |
| `npm.cmd run smoke:fresh` | PASS |
| `dart run build_runner build --delete-conflicting-outputs` | PASS |
| `flutter build apk --debug` | PASS, `build/app/outputs/flutter-apk/app-debug.apk` |
| `git diff --check` | PASS; hanya warning normalisasi LF ke CRLF |
| High-confidence secret scan pada changed dan untracked files | PASS, tidak ada JWT, private key, live key, Supabase personal token, atau AWS access key |

Full Flutter output masih mencetak RenderFlex overflow pada legacy Rekap Kas dan Attendance. Runner lulus 273/273 dan path tersebut tidak disentuh karena berada di luar scope Phase 1B.

## 4. Gate status

| Gate | Result | Evidence atau blocker |
|---|---|---|
| Local implementation | IMPLEMENTED | Source dan migration tersedia di working tree |
| Unit/widget | PASS | Targeted 57/57; full 273/273 |
| PGlite SQL | PASS | 89/89, Phase 1B 9/9 |
| Fresh schema/smoke | PASS | Snapshot dibangun dan dijalankan pada PGlite kosong |
| Android build | PASS | Debug APK berhasil dibangun |
| Android phone/tablet smoke | NOT RUN | Emulator tersedia, tetapi interactive click-through tidak dilakukan |
| Hosted staging | BLOCKED | Tidak ada project target, backup, credentials, atau approval |
| iOS/iPad | NOT TESTED | Windows host |
| Deep manual UAT | PENDING | Dijadwalkan Phase 6 |
| Production readiness | NOT EVALUATED | Membutuhkan hosted, device, UAT, dan sign-off |

## 5. Security dan data-integrity assessment

- Server tidak mempercayai `user_id/store_id` dari payload; scope berasal dari authenticated context.
- Direct receipt table access untuk authenticated ditolak dalam PGlite tests.
- Cross-tenant aggregate mutation ditolak.
- Invalid acknowledgement tidak menghasilkan false synced.
- Receipt replay dan payload mismatch diuji.
- Migration bersifat additive dan forward-only; tidak diterapkan ke hosted database.
- Tidak ada organization, branch, register, atau shift ID fiktif.

PGlite bukan bukti hosted RLS, role grants, network behavior, atau two-connection concurrency. Seluruh klaim security hosted tetap ditahan.

## 6. Known limitations dan deferred work

- `SavedOrdersSheet` menerima list sinkron, bukan `AsyncValue`; loading/error fetch state tidak dipalsukan. Sync failure ditampilkan sebagai retry/conflict/blocked status.
- UI conflict editor penuh tidak dibuat. Phase 1B hanya memberi status terminal dan safe retry untuk state retryable.
- Tidak ada guaranteed background worker saat app suspended atau terminated.
- PGlite concurrency memakai satu PGlite instance, bukan dua koneksi hosted independen.
- Android interactive smoke, iOS, force-stop fisik, storage-full, dan long-running field test belum dilakukan.
- Phase 2+, organization/branch/register/shift, dan offline cash sales tidak diimplementasikan.

## 7. Exit

**Local engineering exit:** PASS

**External integration exit:** BLOCKED

**Release exit:** NOT EVALUATED
