# Etoong — Feature Traceability & Cross-Module Impact Matrix

**Versi:** 1.3 | **Tanggal:** 6 November 2026 | **Status:** Phase 1B + Phase 2 local implemented dan terverifikasi lokal; hosted/device/UAT belum lulus
**Berdasarkan:** Requirements v1.2, laporan Phase 0–2, baseline aktual, dan source repository. Path Phase 1B/2 di bawah telah divalidasi; fitur fase berikutnya tetap konseptual sampai phase terkait.

## A. Cara menggunakan

- Setiap task perubahan kode harus mengisi kolom: `Affected Feature IDs`, `HYB requirement`, `dependencies`, `tests added`, `evidence`, `result`.
- Dalam satu phase, agent tidak boleh menganggap fitur selesai jika dependen belum terintegrasi: misalnya sale sukses tapi shift/reports gagal.
- Fase adalah **target owner**, bukan jaminan implementasi. Status saat ini: Phase 0/1A **reported automated PASS**, Phase 1B **local engineering PASS dengan external gates blocked**, Phase 2+ planned, full manual UAT pending.
- Tes `unit/widget`, `PGlite`, `Supabase hosted`, dan `device UAT` ditandai terpisah, bukan satu checkbox `tested`.

## B. Feature-to-phase matrix

| FTR ID | Modul/flow | Dependensi | Data & backend contract | Flutter components | Fase perubahan utama | HYB terkait | Acceptance criteria | Automated / integration coverage | Status |
|---|---|---|---|---|---|---|---|---|---|
| FTR-01 | Authentication & onboarding | auth, profile, store, route guard | Supabase auth; `profiles`, `stores`; bootstrap | Baseline, regression all phases, final UAT 6 | HYB-14, HYB-19 | register→verify→onboard→dashboard; relaunch tidak redirect loop |
| FTR-02 | Organization & branch | owner membership, branch selection, RBAC | `organizations`, `organization_members`, `stores.organization_id/is_active`, `organization_backfill_issues`; `can_access_store`, hardened `current_store_id`, `list_authorized_branches`, `switch_active_branch`, `create_branch`, `update_branch_profile` | `Branch`, `BranchService`, `branchesProvider`, `BranchManagementScreen`, `BranchFormDialog`, route `/branches`, drawer/rail active branch | 2 | HYB-14 | owner 3 cabang; kasir A hanya cabang A; raw RPC tidak bypass | PGlite Phase 2 targeted 11/11 PASS; Flutter branch provider 9/9, UI/nav 27/27, matrix 8 viewport × scale 1.0/1.5 PASS | IMPLEMENTED locally; hosted RLS + two-connection gate BLOCKED |
| FTR-03 | Role/permissions | auth, memberships, devices | RBAC/RLS policies, RPC grants, organization owner/admin vs store role per branch | `store_role_permissions` regression; no self-escalation | 0/2; regression all | HYB-14 | grant/revoke teruji di hosted staging, tidak hanya UI | PGlite Phase 2 RBAC targeted PASS (staff grant/revoke, nonaktif kehilangan izin, no self-escalation) | PARTIAL, hosted grant/revoke pending |
| FTR-04 | Product catalog | product, category, prices, service, barcode | `products`, categories, product settings; sync cache | 2 untuk branch, 4 offline, 5 universal enhancements | HYB-01/02/03/19 | stock-tracked vs nontracked/jasa; category non-F&B tidak rusak |
| FTR-05 | Inventory ledger | product, stock balances, locations, sales/receiving | `stock_movements`, balance source, RPC lock | 2/4/5 | HYB-02/07/08/18 | mutation append-only, stok final tak negatif, per branch benar |
| FTR-06 | POS checkout online | catalog, stock, shift, payment, item snapshot | `transactions`, `transaction_items`, `create_transaction_with_items` (verify) | baseline; adapt 3/4 | HYB-02/03/05/09/12/16 | paid sale exactly once, shift correct, ledger & reports consistent |
| FTR-07 | Saved Orders & hold | cart, local repository, server sync, tenant | `local_saved_orders`, `sync_outbox`, `saved_orders`, `saved_order_sync_operations`, `sync_saved_order_operation` | `SavedOrder`, `SavedOrderRepository`, `SavedOrderNotifier`, `SavedOrdersSheet` | 1A, 1B | HYB-05/06/13/14/15/20 | pending survives; upsert/delete replay idempotent; stale update explicit; checkout unchanged | Drift/repository/provider/widget PASS; PGlite Phase 1B 9/9 PASS; hosted BLOCKED | IMPLEMENTED locally; external gate BLOCKED |
| FTR-08 | Local DB and sync engine | app lifecycle, connectivity trigger, idempotency, RBAC | Drift schema v2, durable outbox lease/retry/dependency, server receipt | `AppDatabase`, `SavedOrderSyncEngine`, `SavedOrderSyncLifecycleObserver` | 1A/1B then 4/5 | HYB-04/05/06/13/14/17/20 | timeout-after-commit gives one aggregate; no false synced; terminal auth; scope isolation | Drift migration, repository, engine, provider, lifecycle targeted suite 57/57 PASS | IMPLEMENTED untuk saved orders |
| FTR-09 | Device & identity lifecycle | auth, store/branch, local DB, outbox | nullable `device_id`, `operation_id`, `occurred_at`, schema version; no fake branch/register IDs | saved order scope guard dan lifecycle trigger | 1B design, 2/4 impl | HYB-14/19 | switch user/store cannot claim/apply another scope; startup/resume recovery | provider/engine scope-switch PASS; hosted revocation dan device smoke belum diuji | PARTIAL, Phase 1B scope only |
| FTR-10 | Registers & cash drawers | branch, cashier, shifts | registers, drawer identities, shift link | 3 | HYB-09/10 | two registers open concurrently, no cash cross-contamination |
| FTR-11 | Cash shifts | register, cash movements, payments, reporting | shifts, cash movements, expected cash, close | 3/4 | HYB-09/10/12/17 | no sale without shift; pending blocks final close |
| FTR-12 | Offline cash checkout | local catalog, stock, shift, synced operations | local sales/items/payments, outbox, server replay | 4 | HYB-01/02/04/05/07/08/11/12/16/19/20 | offline sale survives force-stop; no negative stock/replay dup |
| FTR-13 | Payment records & QRIS/EDC | POS, cash drawer, merchant bank evidence, exception | payment methods, tender event, gateway absent | 4 cash, 5 external review | HYB-11/12/16/18 | cash totals vs noncash separate; screenshot alone not proof |
| FTR-14 | Purchasing & receiving | supplier, product, stock ledger, approval | purchasing, receiving, reverse transactions | 5 | HYB-05/07/13/18/20 | partial receive/reversal replay no duplicate ledger |
| FTR-15 | Stock opname | branch, stock ledger, count cutoffs, approval | opname session/count/review/delta posting | 5 | HYB-07/08/18/20 | sale during count not erased; variance audit exists |
| FTR-16 | Dashboard | sales, shift, inventory, payments, local status | summaries, aggregation, KPIs | 4/5 | HYB-12/17 | totals distinguish confirmed/pending/exception |
| FTR-17 | Reports/export | checkout, stock ledger, payment split, shift | reports, export/PDF; aggregated branch view | 2 branch, 3 shift, 4/5 offline | HYB-12/17/18 | sum per branch/register equals underlying posted operations |
| FTR-18 | Receipt/PDF/printing | payment status, checkout, register | PDF/print; local provisional receipt | 4/6 | HYB-06/11/12 | no `synced` label on offline receipt; printer UAT if supported |
| FTR-19 | Settings & business types | tax, product catalog, feature flags, RBAC | store/branch configs + snapshots | 2/5 | HYB-03/16/19 | setting changes versioned; offline old price can't mutate paid amount |
| FTR-20 | Customer/fulfillment | sale, payment, physical handover | item fulfillment evidence/status | 4/5 | HYB-07/11/18 | paid ≠ handed_over; exception handled visibly |
| FTR-21 | Rekap Kas & Attendance (legacy) | roles, layout, feature flags | legacy modules disabled in prior baseline | 6 audit if enabled | — | tidak otomatis diaktifkan/refactor; overflow issues tracked |

## C. Cross-module acceptance journeys

| Journey ID | End-to-end scenario | Modules that must agree | Gate |
|---|---|---|---|
| E2E-01 | First-run owner→onboarding→login→dashboard→relaunch | FTR-01,02,03,16 | Final Phase 6; short auth smoke earlier if code touched |
| E2E-02 | Saved order offline create→edit→delete→reconnect with response lost | FTR-07,08,09 | Phase 1B |
| E2E-03 | Owner 3 cabang, cashier cannot select/access another branch | FTR-02,03,04,05,07 | Phase 2 hosted RLS gate |
| E2E-04 | Register A/B shifts concurrently, close with separate cash | FTR-10,11,13,17 | Phase 3 |
| E2E-05 | Offline cash sale→relaunch→sync→stock→shift→report | FTR-04,05,06,08,10,11,12,13,16,17,18 | Phase 4 |
| E2E-06 | Two terminals stale stock 1→two offline sale attempts→conflict | FTR-05,08,12,20 | Phase 4 |
| E2E-07 | Purchase partial receiving→sale→opname delta→report | FTR-05,14,15,16,17 | Phase 5 |
| E2E-08 | Payment recorded externally then checkout rejected | FTR-06,13,18,20 | Phase 5 or explicit exception gate Phase 4 |
| E2E-09 | Tenant account A logout→account B login while A pending | FTR-03,07,08,09 | Phase 1B and Phase 2 |
| E2E-10 | Revoked cashier reconnects with pending financial events | FTR-03,08,09,11,12 | Phase 4 |

## D. Test coverage fields for agent reports

Use a row per feature or journey in every implementation report:

| Field | Accepted values |
|---|---|
| Implementation | NOT STARTED / IN PROGRESS / IMPLEMENTED |
| Unit/widget | PASS / FAIL / BLOCKED / NOT RUN |
| PGlite SQL | PASS / FAIL / BLOCKED / N/A |
| Hosted staging | PASS / FAIL / BLOCKED / N/A |
| Device smoke | PASS / FAIL / BLOCKED / N/A |
| Deep UAT | PENDING until Phase 6 or actual approved execution |
| Evidence | Command or UAT run ID, artifact/log, environment, date, commit |
| Unresolved defects | BUG-ID + P0/P1/P2/P3 with owner |

**No false-green rule:** feature completion requires its specified current-phase gate, not all future-phase tests. `implemented` without relevant test evidence is not `verified`.

## E. Hasil gate Phase 1B dan Phase 2 per journey

| Journey | Local automated | PGlite | Hosted staging | Device smoke | Deep UAT | Result |
|---|---|---|---|---|---|---|
| E2E-02 saved order create, edit, delete, reconnect, response lost | PASS | PASS | BLOCKED | NOT RUN | PENDING | Local engineering verified, integrasi hosted belum dibuktikan |
| E2E-03 owner 3 cabang, kasir tidak dapat pilih/akses cabang lain | PASS | PASS (backfill deterministik, cross-org denial, cashier second membership, unauthorized switch, revocation, inactive branch) | BLOCKED | NOT RUN | PENDING | Server invariant lokal verified di PGlite; hosted RLS + two-connection belum dibuktikan |
| E2E-09 logout atau branch/scope switch saat pending | PASS (branch switch + saved order scope) | PASS untuk tenant/RPC lokal | BLOCKED | NOT RUN | PENDING | Scope guard lokal dan immutable outbox verified; revocation hosted belum dibuktikan |
