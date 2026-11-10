# Phase 2 Organization & Multi-Branch Foundation: Implementation Report

**Tanggal:** 6 November 2026
**Repository:** `D:\Etoong`
**Branch dan baseline:** `feat/phase2-multibranch`, baseline `9fb90abb4e240576b01b3caa1c8a886502da4ddf`
**Scope:** Organization, branch membership/RBAC, secure branch switching, branch-scoped Flutter state/UI
**Production readiness:** NOT EVALUATED

## 1. Outcome

Phase 2 diimplementasikan lokal dan lulus local engineering gates. Lapisan `organizations` ditambahkan di atas `stores` (Option A) tanpa memindahkan atau menduplikasi data operasional. Access invariant dipusatkan pada `can_access_store` dan `current_store_id()` yang di-hardening, sehingga policy existing yang membandingkan `store_id = current_store_id()` otomatis default-deny setelah revocation, deactivation, atau pointer legacy invalid.

*(Catatan Historis: Pada perancangan lokal awal 6 November 2026, integrasi Supabase hosted berstatus BLOCKED karena ketiadaan target staging, backup terverifikasi, credential terisolasi, dan approval. Status ini telah diselesaikan secara bertahap pada 8–9 November 2026 melalui Approval #1 s.d. #5; lihat Addendum Seksi 8).*

## 2. Implementasi utama

### PostgreSQL dan RPC

- Migration additive `supabase/migrations/20261106_phase2_organization_multibranch.sql`.
- Tabel baru: `organizations`, `organization_members`, `organization_backfill_issues`.
- Kolom aditif `stores.organization_id` (nullable selama legacy review) dan `stores.is_active`.
- Helper `organization_role_of(UUID, UUID)` dan `can_access_store(UUID, UUID)`.
- `current_store_id()` di-hardening: hanya mengembalikan `profiles.store_id` bila akses lolos invariant.
- RPC `list_authorized_branches()`, `switch_active_branch(UUID)`, `create_branch(...)`, `update_branch_profile(...)`, `set_branch_active(...)`, `update_organization_profile(...)`, `upsert_organization_member(...)`, `deactivate_organization_member(...)`.
- RLS pada tabel baru; direct privilege untuk `authenticated`/`anon` dicabut dan akses aplikasi lewat SECURITY DEFINER RPC dengan `search_path` terkontrol.
- Direct `INSERT/UPDATE/DELETE` pada `stores` dicabut; `UPDATE` dibatasi ke kolom profil non-identitas.
- Backfill deterministik dan replay-safe: store milik owner sama dipetakan ke satu organisasi ber-ID UUID owner; store tanpa owner dicatat pada `organization_backfill_issues`, bukan ditebak.

### Flutter domain dan state

- `Branch` model dan `BranchService` (RPC client) baru.
- `branchesProvider` dengan perintah create/update/switch.
- Switch hanya melalui RPC; setelah acknowledgement server, `profileProvider` di-invalidasi, profile baru dimuat, lalu `authEpochProvider` dinaikkan agar seluruh provider branch-scoped dibangun ulang.
- Failure tidak mengubah state ke branch target (branch lama dipertahankan).
- Guard stale-session dan parallel-switch mencegah completion lama menimpa state baru.

### UI dan navigasi

- `BranchManagementScreen` (route `/branches`): organization, branch aktif, role, status, aksi yang diizinkan server.
- `BranchFormDialog` adaptif untuk create/edit dengan scroll dan keyboard inset.
- Drawer menampilkan header cabang aktif dan menu "Kelola Cabang"; nav-rail tablet menambah destinasi Cabang.
- State loading, empty, error, long-name, unauthorized, dan in-progress eksplisit.
- Design system Etoong dipertahankan (navy/putih, ENERGY 1 / RHYTHM 2 / MOTION 1); tanpa aset atau redesign shell.

### Kompatibilitas Phase 1B

- Drift schema tidak berubah.
- Pending outbox Branch A tetap `store_id = A` dan durable setelah switch ke Branch B.
- Scope guard existing mencegah claim/apply response A pada UI B; ack stale tidak diterapkan.
- Tidak diperlukan perubahan production pada Phase 1B.

## 3. TDD evidence

RED yang diamati sebelum implementasi:

- PGlite gagal karena tabel organization, helper akses, dan RPC management/switch belum ada.
- Flutter branch provider tests gagal pada kontrak list/switch/create/update yang belum ada.
- Branch UI/nav suite gagal pada route, layout, dialog, dan matrix responsive yang belum ada.
- Stale completion guard terbukti RED lalu GREEN.
- Saved Order in-flight/immutable outbox regression terbukti RED lalu GREEN.

GREEN akhir:

| Suite/command | Result |
|---|---|
| `node --test phase2_organization_branch.test.mjs` | PASS 11/11 |
| `npm.cmd test` di `supabase/tests` | PASS 100/100 |
| `flutter test test/providers/branch_provider_test.dart` | PASS 9/9 |
| `flutter test test/features/branches/branch_management_screen_test.dart test/widgets/branch_navigation_test.dart` | PASS 27/27 |
| `flutter test test/providers/saved_order_provider_test.dart test/services/saved_order_sync_engine_test.dart` | PASS 17/17 |
| `flutter analyze` | PASS, no issues |
| `flutter test` | PASS 310/310 |
| `npm.cmd run build:fresh` | PASS, 29 sumber, 29 tabel publik, 70 fungsi |
| `npm.cmd run smoke:fresh` | PASS |
| `flutter build apk --debug` | PASS |
| `git diff --check` | PASS; hanya warning normalisasi LF ke CRLF |
| High-confidence secret scan changed/untracked files | PASS, tidak ada JWT, private key, live key, Supabase token, atau AWS access key |

Full Flutter output masih mencetak RenderFlex overflow pada legacy Rekap Kas dan Attendance. Runner lulus 310/310 dan path tersebut tidak disentuh karena berada di luar scope Phase 2.

## 4. Gate status

| Gate | Result | Evidence atau blocker |
|---|---|---|
| Local implementation | IMPLEMENTED | Source dan migration tersedia di working tree |
| Unit/widget | PASS | Branch provider 9/9; UI/nav 27/27; Saved Order 17/17; full 310/310 |
| PGlite SQL | PASS | 100/100, Phase 2 11/11, total fresh 115/115 suite |
| Fresh schema/smoke | PASS | 30 sumber, 29 tabel, 74 fungsi; dijalankan pada PGlite kosong |
| Android build | PASS | Debug APK berhasil dibangun |
| Android phone/tablet smoke | NOT RUN | Build PASS, klik-through interaktif fisik belum dilakukan |
| Hosted staging (Etoong Dev) | PASS (STAGING DEV) | *(Historis: BLOCKED pada 6 Nov)* Terverifikasi hosted melalui Approval #1 s.d. #5 pada 8–9 Nov 2026 (lihat Seksi 8) |
| iOS/iPad | NOT TESTED | Windows host |
| Deep manual UAT | PENDING | Dijadwalkan Phase 6 |
| Production readiness | NOT EVALUATED | Membutuhkan production environment terpisah, load test, UAT penuh, dan sign-off formal |

## 5. Security dan data-integrity assessment

- `profiles.store_id` hanya pointer; akses efektif wajib lulus `can_access_store`.
- Direct UPDATE `profiles.store_id` tetap tanpa column privilege; switch hanya via RPC.
- Unauthorized switch, cross-organization access, cashier second membership, self-escalation, revocation, dan inactive branch diuji secara lokal di PGlite.
- Tabel organization tidak memberi direct privilege untuk `authenticated`/`anon`.
- Backfill tidak memindahkan atau menduplikasi produk, transaksi, ledger, purchasing, opname, shift, saved order, atau receipt.
- Migration additive dan forward-only; diterapkan ke hosted database dev via Supabase CLI dengan version-tracking terstandarisasi.

### Pembedaan Bukti: PGlite vs Hosted Supabase
- **PGlite (Local In-Memory Engine):** Memverifikasi 115 automated regression tests (RBAC, SQL triggers, ledger immutability, optimistic lock, backward compatibility). PGlite berjalan single-process dan tidak menguji GoTrue Auth network API, multi-connection concurrency nyata, atau network latencies.
- **Hosted Supabase Dev (`yxqfxlcduvbfbfyrpvbg`):** Memverifikasi 10 skenario fungsional terautentikasi (Approval #4) dengan token JWT nyata milik 4 role (`Owner A`, `Cashier A`, `Owner B`, `Cashier B`), memastikan aturan RLS, direct write rejection, RPC boundaries, dan isolasi cross-tenant bekerja di cloud engine sesungguhnya.
- **Batasan Pembuktian Hosted:** Pengujian hosted terbatas pada 10 skenario otorisasi dan isolasi Approval #4. Skenario di luar cakupan ini (seperti stock transfer antar-cabang, offline cash sale tanpa koneksi, reporting organisasi multi-cabang, interaksi layar fisik Android) tetap **DEFERRED** dan tidak diklaim lulus hosted test.

## 6. Known limitations dan deferred work

- Concurrency hosted skala produksi membutuhkan load testing terpisah.
- Invitation lifecycle penuh belum dibuat; `upsert_store_member`/`deactivate_store_member` tetap workflow staf minimal.
- Organization-wide reporting, stock transfer, multi-register, mandatory shift, dan offline cash sale tetap deferred ke fase berikutnya.
- Android interactive smoke fisik, iOS/iPad, force-stop fisik, dan long-running field test belum dilakukan.
- Ambiguous legacy mapping dicatat pada `organization_backfill_issues`, tidak diperbaiki dengan menebak.

## 7. Exit

**Local engineering exit:** PASS

**External staging integration exit:** PASS (Terverifikasi di Supabase Dev melalui 5 Approval Gate pada 8–9 November 2026)

**Production readiness exit:** NOT EVALUATED (Memerlukan production environment terpisah, load testing, disaster recovery rehearsal, dan sign-off formal)

**Full manual UAT:** PENDING (Dijadwalkan Phase 6)

**Release exit:** PHASE 2 COMPLETE & CLOSED — READY FOR PHASE 3 HANDOFF

---

## 8. Addendum: Hosted Staging Integration & Final Closure (8-9 November 2026)

Tahapan integrasi hosted Supabase Dev (`yxqfxlcduvbfbfyrpvbg`) diselesaikan secara penuh melalui 5 approval gate bertahap:

1. **Approval #1 (Migration History Repair):**
   - Repair 10 migration baseline yang sudah diterapkan sebelumnya ke dalam tabel `supabase_migrations.schema_migrations` secara interaktif tanpa bypass `--yes`.
2. **Approval #2 (Deployment Empat Migration):**
   - Deployment 4 migration berurutan ke hosted dev: `20261106000000_phase0_security_readiness.sql`, `20261106000100_phase1b_saved_order_sync.sql`, `20261106000200_phase2_organization_multibranch.sql`, dan `20261104000000_phase3_01_saved_orders.sql`.
   - Baseline 4 organisasi legacy berhasil dibackfill secara aman dengan hash data bisnis 100% cocok.
3. **Approval #3 (Security Forward-Fix):**
   - Deployment migration `20261108000000_phase2_07_security_forward_fix.sql` untuk menutup defisiensi grant/RLS pada `organization_members`, `store_activity_log`, dan fungsi pembantu.
   - Verifikasi read-only pasca-deploy membuktikan policy default-deny aktif 100%.
4. **Approval #4 (Hosted Authenticated Functional Testing):**
   - Pengujian 10 skenario end-to-end terisolasi menggunakan JWT autentik milik 4 role (`Owner A`, `Cashier A`, `Owner B`, `Cashier B`).
   - Membuktikan isolasi cross-tenant, pembatasan hak kasir, branch switching RPC, outbox durability, dan mutasi stok kasir secara nyata pada Supabase hosted.
5. **Approval #5 (Hosted QA Fixture Cleanup):**
   - Eksekusi runner `cleanup_hosted_qa_fixtures.mjs` berpagar exact-ID allowlist.
   - Menghapus tepat 37 baris skema `public` dan 4 user `auth.users` dummy QA.
   - Verifikasi intermediate dan post-cleanup mengonfirmasi 0 sisa fixture QA, dengan data bisnis asli (4 organisasi, 4 toko, 4 profil, 7 produk, 2 transaksi) 100% utuh dengan content hash MD5 identik.

**Status Akhir Phase 2:** **COMPLETED & READY FOR PHASE 3**.
