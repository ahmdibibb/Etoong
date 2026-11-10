# Etoong — Development Quality Gates, Staging Smoke & Deep UAT Policy

**Versi:** 1.1 | **Tanggal:** 6 November 2026  
**Approved strategy:** Develop incrementally; verify each milestone; deep manual UAT + independent full audit after Phase 5 feature freeze.

## 1. Prinsip status

- **Engineering gate:** pengujian otomatis, contract integration, migration validation, targeted smoke; bukti untuk melanjutkan milestone berikutnya.
- **Release gate:** deep UAT perangkat, hosted Supabase, performance, security & business process verification. Hanya Phase 6 yang dapat memberi keputusan production readiness.
- **PGlite** memvalidasi SQL/RPC dalam emulator, **bukan** bukti policy/role/koneksi hosted persis sama.
- **Compile/analyze** membuktikan kode dapat dianalisis, **bukan** alur produk sudah tepat.
- **Staging** bukan production. Jangan pernah menjalankan fresh setup ke database existing.
- **Blocked evidence ≠ PASS**. Jika perangkat, koneksi, credential staging atau printer tidak tersedia, catat BLOCKED dan identifikasi dampaknya.

## 2. Mandatory gates setiap phase

| Gate ID | Pemeriksaan | Bukti minimum | Kapan |
|---|---|---|---|
| G-01 | Git & scope hygiene | `git status --short --branch`, commit SHA, daftar file, alasan perubahan | sebelum dan sesudah |
| G-02 | Static analysis | `flutter analyze` hasil aktual | sebelum phase close |
| G-03 | Flutter regression | `flutter test` hasil pass/fail aktual + targeted tests baru | sebelum phase close |
| G-04 | DB/RPC regression | `npm.cmd test` di `supabase/tests`, negative/permission tests, actual counts | jika kode/SQL terkait, idealnya setiap phase |
| G-05 | SQL migration consistency | `npm.cmd run build:fresh`, `npm.cmd run smoke:fresh`, diff migrasi | jika SQL change; no hosted fresh setup |
| G-06 | Authorization | RLS as `authenticated`, role grants, cross-tenant/branch scope | phase security/identity + regression |
| G-07 | Financial invariant | atomic commit, no duplicate processing, stock append-only, payment evidence, shift mapping | POS, purchasing, opname, shift, sync |
| G-08 | Offline recovery | durable outbox, replay after response lost, close/reopen, conflicts, user switch | phase 1B+ berdasarkan scope |
| G-09 | Cross-feature traceability | update relevant FTR and E2E cases, no cross-module breakage | setiap phase |
| G-10 | Security & secret hygiene | `git diff --check`, staged diff, no credentials or generated junk | sebelum commit/merge |
| G-11 | Migration release safety | backup, staging target confirmation, compatibility, forward repair plan | sebelum applying migration |
| G-12 | Report truthfulness | PASS/FAIL/BLOCKED/NOT RUN distinguished with environments | setiap deliverable |
| G-13 | Responsive regression | matrix logical viewport phone/tablet, text scaling, long/empty/loading/error states, no new overflow | setiap perubahan Flutter UI |
| G-14 | Risk assessment | severity, reproducibility, blast radius, recovery, dan owner dicatat | sebelum phase close |

**Actual commands** may be different if package scripts or platform change; inspect repository scripts before running. `npm.cmd` is Windows-friendly. Never run `complete_fresh_setup.sql` against an existing hosted database.

## 3. Severity policy

| Severity | Definisi | Development gate |
|---|---|---|
| **P0 — Blocker** | tenant data leak or auth bypass, critical finance/data loss, financial duplicate or irreversible corruption, exposed secrets | STOP affected work, remediate + regression before dependent milestone |
| **P1 — High** | major checkout/stock/shift inconsistency, durable draft loss, live sync integrity risk, blocking business workflow | No promotion to phase relying on it; fix or explicit isolation and risk sign-off if genuinely unrelated |
| **P2 — Medium** | localized correctness, recoverable errors, optional UI defects with workarounds | ticketed fix, prioritization, regression; may proceed if not release-critical |
| **P3 — Low** | polish, copy, minor cosmetic issues | defer to final UX sweep where appropriate |

Avoid severity inflation/deflation. Report reproducibility, affected devices, role/branch, network state, source and evidence for every bug.

## 4. Phase-specific hard gates

### Phase 1B — Sync Engine

- Hosted staging Phase 0 security migration is applied after backup and tested with authenticated users from two stores; no service-role shortcut.
- Stable ID and server idempotency for saved order upsert/delete; op replay after response timeout yields one aggregate and correct ack.
- Pending survives app/provider recreation + server refresh; tombstone prevents resurrection.
- Same key with different payload hash fails explicitly; network timeout retried but permissions failures quarantined.
- User/store switch cannot read, ack or send another scope's pending operation.
- Changes documented in matrix E2E-02/E2E-09; no claim about offline cash sales.
- Drift migration v1 ke v2 mempertahankan saved order dan outbox pending pada reopen.
- Worker lease mencegah concurrent duplicate send; lease expired dapat dipulihkan.
- Ack wajib cocok dengan operation ID dan payload hash; response invalid tidak boleh menandai synced.
- Trigger startup/resume/connectivity/manual retry diuji terpisah; tidak ada klaim guaranteed background sync.
- Saved Orders UI diuji pada 320x640, 360x800, 393x852, 412x915, 600x960, 800x1280, 1024x1366, dan 1280x800 dengan text scale 1.0/1.5.
- Empty, loading, many-orders, long-name, long-error, conflict, dan blocked states harus terlihat; keyboard inset N/A bila tidak ada input baru.

### Phase 2 — Organization & Branch

- Staging backup + migration rehearsal with old single-store data and new 3-branch organization.
- Owner allowed across three branches; cashier limited to authorized branch; raw REST/RPC requests must fail for unauthorized branch.
- All affected saved orders, products, inventory, purchasing/opname, reports scoped to branch; idle and inflight client state isolated.
- No accidental migration of foreign data to wrong organization; no silent `store_id` self-edit route.

### Phase 3 — Register & Shift

- Two registers concurrently open in one branch; max one open shift **per register**, not per store.
- No checkout without shift on server, same cashier/register/branch validation; cash drawer ledger distinct.
- Expected cash excludes noncash payments, errors visible; provisional close vs final semantics tested.
- Migration compatibility with historical store-only transactions documented.

### Phase 4 — Offline Cash Sales

- Offline initial-sync is complete; cache stale warning; stock 0 and physical unavailability block tracked product.
- Sale/items/cash payment/shift/outbox local atomicity; no success UI before durable local commit.
- Force-close/reopen test (at least one targeted device smoke) and simulated DB write failure.
- Idempotent replay after server commit/timeout, stock 1 sold on two isolated devices becomes visible reconciliation (not silent negative stock).
- Pending and confirmed cash in shift and reports do not double-count.
- Correct provisional receipt/exception status; no QRIS automatically marked successful.

### Phase 5 — Extended Offline

- Receiving and stock opname operations use append-only/delta policies; duplicate replay not double-posted.
- Business permissions preserved during network loss; approvals require explicit policy.
- E2E-07 flow passed and reporting of pending/confirmed/exception matches ledger.
- Each module has documented offline capability instead of blanket claim all features offline.

### Phase 6 — Freeze / Full UAT / Independent Audit

- Feature freeze and reproducible release candidate/build identifiers.
- UAT all FTR-01..21 supported/enabled modules with actual devices, networks, roles, and staging fixtures.
- Hosted 2-auth-user/2-connection security, multidevice conflict, force-close, printer, finance reconciliation, performance and storage stress.
- Independent code/security/data integrity audit with remediations and full post-fix regression.
- Product Owner sign-off after P0/P1 fixed; P2 release decisions documented.

## 5. Minimal targeted smoke vs deep UAT

| Milestone | Targeted smoke **before advancing** | Deferred deep UAT |
|---|---|---|
| 1B | Hosted RLS/authenticated boundary + one create/update/delete sync timeout test | All functional UI workflows across devices |
| 2 | Hosted two users/two organizations/three branches access & branch switch | Full multiple-business end-user acceptance |
| 3 | Two registers open, sale blocking without shift, close cash amounts | Every end-of-day exception and role variant |
| 4 | Real-device offline cash sale → force-stop → resume/sync, check stock/shift | Long-running field test, full battery/storage/device matrix |
| 5 | Receiving→sale→opname and reports E2E on staging | Exhaustive business-category UAT |
| 6 | Everything supported per release scope | This is the deep UAT stage |

If targeted smoke impossible, record `BLOCKED`; do not claim the milestone integration validated on hosted/device. This does not force full manual UAT before completing all phases; it safeguards high-risk assumptions.

## 6. Data environment and migration checklist

1. Identify Supabase project ref/environment, user accounts and data classification; verify **staging** not production without printing secrets.
2. Backup/restore plan, migration status table and existing objects, current schema compatibility.
3. Apply new migration only as forward-only change and dry-run/test on isolated copy when supported.
4. Verify RLS grants as normal authenticated users from two independent connections, then check owner/cashier/branch.
5. Capture migration checksum/version, database environment, time and result; do not treat local fresh SQL smoke as hosted proof.
6. Define rollback-forward (compensating migration) because reverse migration may not be safe after data writes.

## 7. Incident log template

```text
BUG-ID:
Detected phase / build / commit:
Severity (P0/P1/P2/P3):
Module and requirement ID:
Environment and tenant/role:
Network / device / OS:
Preconditions and fixtures:
Steps to reproduce:
Expected result:
Actual result:
Evidence (logs/screenshots/test):
Root cause (confirmed/hypothesis):
Fix and regression test:
Retest outcome:
Status (open/fixed/blocked/deferred):
```

## 8. Phase completion report template

```text
Phase and scope:
Commit SHA and Git status:
Files/migrations changed:
Applied to which DB environment (if any):
Requirement & FTR IDs touched:
Tests (command, count, result):
Hosted staging smoke (result or BLOCKED):
Device targeted smoke (result or BLOCKED):
Known issues (P0/P1/P2/P3):
Security/data-integrity sign-off:
What remains NOT IMPLEMENTED:
Exit: ENGINEERING PASS/PARTIAL/BLOCKED
Production readiness: NOT EVALUATED until Phase 6
```

## 9. Definition of Ready for next phase

- Current phase regression/integrity gates relevant to its scope PASS on actual environment.
- Any P0/P1 touching future dependent phase is fixed, else next phase BLOCKED; no blanket waiver.
- Proposed next phase has bounded scope, dependency versions, migration plan, and explicit expected tests.
- Documentation matrix updated; Product Owner can review what *not* yet implemented.
- `production-ready` must remain **NO / NOT EVALUATED** until Phase 6.

## 10. Evidence Phase 1B, 6 November 2026

| Gate | Evidence aktual | Result |
|---|---|---|
| G-01 scope | Branch `master`, baseline `13cc0a0`; tidak ada commit, push, reset, clean, clone, atau worktree | PASS |
| G-02 static analysis | `flutter analyze` | PASS, no issues |
| G-03 Flutter regression | Targeted Phase 1B 57/57; `flutter test` 273/273 | PASS |
| G-04 DB/RPC | `npm.cmd test` di `supabase/tests` | PASS, 89/89 termasuk Phase 1B 9/9 |
| G-05 migration consistency | `npm.cmd run build:fresh`; `npm.cmd run smoke:fresh` | PASS, 28 migration source, 26 tabel, 59 fungsi |
| G-06 authorization | PGlite memakai authenticated claims untuk permission dan tenant isolation | PASS lokal; hosted BLOCKED |
| G-08 offline recovery | Reopen/migration, lease recovery, timeout replay, dependency, scope switch | PASS lokal |
| G-09 traceability | FTR-07/08/09 dan E2E-02/09 diperbarui | PASS |
| G-10 hygiene | `git diff --check`, high-confidence secret scan, generated consistency | PASS; hanya warning line-ending CRLF, tidak ada whitespace error atau pola secret |
| G-13 responsive | 8 viewport x text scale 1.0/1.5, status, empty, long name, retry | PASS 20/20 untuk widget; loading/error fetch N/A karena provider list sinkron |

Catatan gate eksternal:

- Hosted Supabase tetap **BLOCKED** karena target staging, backup, credential, dan approval tidak tersedia. Fresh snapshot tidak diterapkan ke hosted database.
- Android debug APK berhasil dibangun. Phone/tablet interactive smoke **NOT RUN**.
- iOS/iPad **NOT TESTED** pada Windows.
- Deep manual UAT tetap **PENDING** sampai Phase 6.
- Full Flutter runner lulus, tetapi tetap mencetak overflow legacy Rekap Kas dan Attendance yang sudah ada pada baseline. Temuan ini tidak diperbaiki dalam scope Phase 1B.

## 11. Evidence Phase 2, 6 November 2026

| Gate | Evidence aktual | Result |
|---|---|---|
| G-01 scope | Branch `feat/phase2-multibranch`; bekerja langsung di `D:\Etoong`; tidak ada commit, push, reset, clean, clone, atau worktree | PASS |
| G-02 static analysis | `flutter analyze` | PASS, no issues |
| G-03 Flutter regression | Branch provider 9/9; branch UI/nav 27/27; Saved Order Phase 1B 17/17; `flutter test` 310/310 | PASS |
| G-04 DB/RPC | `npm.cmd test` di `supabase/tests` | PASS, 100/100 termasuk Phase 2 organization/branch 11/11 |
| G-05 migration consistency | `npm.cmd run build:fresh`; `npm.cmd run smoke:fresh` | PASS, 29 migration source, 29 tabel publik, 70 fungsi |
| G-06 authorization | `can_access_store`, hardened `current_store_id`, RLS/grants, cross-org denial, cashier second membership, revocation, inactive branch | PASS lokal; hosted BLOCKED |
| G-07 tenant isolation | Direct `profiles.store_id` mutation ditolak; unauthorized `switch_active_branch` ditolak; `list_authorized_branches` hanya branch terotorisasi | PASS lokal |
| G-08 Phase 1B preservation | In-flight Branch A tetap durable pada outbox `store-a`; ack stale tidak diterapkan ke Branch B | PASS |
| G-09 traceability | ADR-008, FTR-02/03, E2E-03/09, dan plan Phase 2 diperbarui | PASS |
| G-10 hygiene | `git diff --check`, high-confidence secret scan (JWT, private key, live key, Supabase token, AWS key), generated consistency | PASS; hanya warning CRLF, tidak ada pola secret |
| G-13 responsive | 8 viewport x text scale 1.0/1.5, dialog 320x640, keyboard inset, loading/empty/error/long-name/unauthorized/in-progress | PASS |

Catatan gate eksternal Phase 2:

- Hosted migration, hosted RLS, dan authenticated two-connection security smoke tetap **BLOCKED** karena target staging, backup, credential, dan approval tidak tersedia.
- Android interactive branch smoke **NOT RUN**; debug APK build PASS.
- iOS/iPad **NOT TESTED** pada Windows.
- Deep manual UAT E2E-03 tetap **PENDING** sampai Phase 6.
