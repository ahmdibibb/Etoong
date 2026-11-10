# Phase 2 Organization & Multi-Branch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menambahkan organization dan secure multi-branch di atas existing `stores` tanpa mengubah identity operasional atau merusak Phase 1B.

**Architecture:** `stores.id` tetap branch ID. PostgreSQL menambahkan organization/membership, memvalidasi active branch pada `current_store_id()`, dan menyediakan RPC management/switch; Flutter mengonsumsi kontrak itu lalu membangun ulang seluruh state branch-scoped setelah acknowledgement server.

**Tech Stack:** PostgreSQL/Supabase RLS dan RPC, PGlite, Flutter/Dart, Riverpod 3, go_router.

**Spec:** `docs/PHASE2_ARCHITECTURE_DESIGN.md`

## Global Constraints

- Bekerja hanya di `D:\Etoong`; tanpa worktree, clone, reset, clean, commit, merge, atau push otomatis.
- Migration additive, forward-only, dan tidak diterapkan ke hosted Supabase.
- `stores.id` tetap branch ID; seluruh data historis dan Phase 1B outbox/receipt dipertahankan.
- Offline cash sales, multi-register, stock transfer, dan redesign di luar scope tidak dibuat.
- UI diuji pada delapan viewport wajib dengan text scale 1.0 dan 1.5.

## Review Focus

- Pointer `profiles.store_id` stale atau forged harus menghasilkan no active store, bukan akses tenant.
- Revocation/deactivation saat branch sedang aktif harus menghentikan akses tanpa menghapus pending outbox.
- Response async Branch A tidak boleh mengisi state Branch B setelah switch.
- Legacy owner beberapa store harus mendapat satu organization tanpa duplikasi atau perpindahan history.
- Cashier membership kedua dan self-escalation harus ditolak server.

---

### Task 1: Database organization dan authorization contract

**Files:**
- Create: `supabase/tests/phase2_organization_branch.test.mjs`
- Create: `supabase/migrations/20261106_phase2_organization_multibranch.sql`
- Modify: `supabase/tests/phase2_helpers.mjs`
- Modify: `supabase/tests/package.json`

**Interfaces:**
- Produces: `can_access_store`, hardened `current_store_id`, `list_authorized_branches`, `switch_active_branch`, `create_branch`, `update_branch_profile`.

- [x] Tulis test RED untuk deterministic/idempotent backfill dan preservation history.
- [x] Jalankan targeted PGlite dan pastikan gagal karena organization contract belum ada.
- [x] Implementasikan schema, indexes, issue table, backfill, helper, RLS, grants, dan RPC minimal.
- [x] Tambahkan test RED/GREEN untuk cross-organization access, cashier second membership, direct profile mutation, unauthorized switch, revocation, dan inactive branch.
- [x] Jalankan targeted test sampai PASS.

### Task 2: Flutter branch domain dan state switching

**Files:**
- Create: `lib/models/branch.dart`
- Create: `lib/services/branch_service.dart`
- Create: `lib/providers/branch_provider.dart`
- Create: `test/providers/branch_provider_test.dart`
- Modify: `lib/providers/auth_provider.dart`

**Interfaces:**
- Consumes: RPC Task 1.
- Produces: `Branch`, `BranchService`, `branchesProvider`, switch/create/update commands.

- [x] Tulis provider tests RED untuk list, failed switch, successful switch, scope invalidation, dan stale completion.
- [x] Implementasikan model/service/provider minimal dengan dependency injection.
- [x] Pastikan acknowledgement server mendahului profile/scope invalidation dan failure mempertahankan branch lama.
- [x] Jalankan provider tests sampai PASS.

### Task 3: Responsive branch management UI

**Files:**
- Create: `lib/features/branches/screens/branch_management_screen.dart`
- Create: `lib/features/branches/widgets/branch_form_dialog.dart`
- Create: `test/features/branches/branch_management_screen_test.dart`
- Modify: `lib/config/app_router.dart`
- Modify: `lib/widgets/app_drawer.dart`

**Interfaces:**
- Consumes: `branchesProvider` dan permission state.
- Produces: route `/branches`, active branch visibility, branch create/edit/switch UX.

- [x] Muat skill UI/accessibility/mobile sebelum menulis widget.
- [x] Tulis widget tests RED untuk loading, error, empty, long names, switch feedback, authorization, dialog/form, keyboard inset, dan matrix 8×2.
- [x] Implementasikan layout adaptive yang mengikuti design system existing.
- [x] Jalankan widget tests sampai PASS tanpa overflow baru.

### Task 4: Cross-module dan Phase 1B regression

**Files:**
- Modify bila test membuktikan perlu: provider branch-scoped existing.
- Modify: `test/providers/saved_order_provider_test.dart`
- Modify: `test/services/saved_order_sync_engine_test.dart`

**Interfaces:**
- Consumes: scope invalidation Task 2.
- Produces: bukti pending Branch A durable dan response stale tidak mencemari Branch B.

- [x] Tambah test RED untuk switch saat Saved Order request in-flight dan immutable outbox scope.
- [x] Buat hanya compatibility fix yang dibuktikan test.
- [x] Jalankan targeted Saved Order dan provider lintas modul.

### Task 5: Fresh schema, dokumentasi, dan final verification

**Files:**
- Modify: `supabase/tests/build_fresh_setup.mjs`
- Regenerate: `supabase/complete_fresh_setup.sql`
- Modify: `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md`
- Modify: `docs/FEATURE_TRACEABILITY_MATRIX.md`
- Modify: `docs/ARCHITECTURE_DECISIONS.md`
- Create: `docs/PHASE2_IMPLEMENTATION_REPORT.md`

**Interfaces:**
- Produces: reproducible fresh schema dan truthful Phase 2 report.

- [x] Update fresh generator agar memuat migration Phase 2 lintas tanggal dan expected objects baru.
- [x] Jalankan targeted Flutter/PGlite, `build:fresh`, dan `smoke:fresh`.
- [x] Jalankan `flutter analyze`, full `flutter test`, full PGlite, dan Android debug build bila toolchain tersedia.
- [x] Jalankan `git diff --check`, review security/grants, dan secret scan high-confidence.
- [x] Perbarui ADR, plan, matrix, dan report dengan PASS/FAIL/BLOCKED/NOT RUN yang terpisah.
- [x] Laporkan hosted BLOCKED tanpa target/backup/credential/approval; Android interactive dan iOS/iPad tidak diklaim tanpa bukti.

## Execution Ledger

- Ruling: workspace/commit task runner tidak digunakan karena Product Owner secara eksplisit melarang worktree dan commit otomatis; seluruh perubahan tetap langsung di `D:\Etoong` dan checkpoint memakai test output + Git diff. Risiko bila salah: tidak ada commit per-task untuk rollback granular.
- Task 1 complete: targeted organization/branch 11 tests PASS; full PGlite 100/100 PASS.
- Task 2 complete: branch provider 9/9 PASS; full Flutter 282/282 PASS; `flutter analyze` PASS. Existing Rekap Kas/Attendance overflow diagnostics remain baseline noise outside Phase 2.
- Task 3 complete: branch UI/navigation 27/27 PASS, termasuk matrix 8 viewport × text scale 1.0/1.5 dan keyboard inset; targeted analyzer PASS.
- Task 4 complete: Saved Order provider + sync engine 17/17 PASS. In-flight Branch A tetap durable pada outbox `store-a`, acknowledgement stale tidak diterapkan ke Branch B; tidak diperlukan perubahan production Phase 1B.
- Task 5 complete: generator fresh memuat 29 sumber; `build:fresh` + `smoke:fresh` PASS (29 tabel publik, 70 fungsi); full Flutter 310/310; full PGlite 100/100; `flutter analyze` bersih; `flutter build apk --debug` PASS; `git diff --check` bersih (hanya warning CRLF); high-confidence secret scan bersih; ADR-008, FTR-02/03, E2E-03/09, plan, quality gates, dan `docs/PHASE2_IMPLEMENTATION_REPORT.md` diperbarui.
- External gates Phase 2: hosted migration/RLS/two-connection security **BLOCKED** (tanpa target/backup/credential/approval); Android interactive smoke **NOT RUN** (build PASS); iOS/iPad **NOT TESTED** pada Windows; deep manual UAT **PENDING** Phase 6. Tidak ada klaim device/hosted tanpa bukti.
