# Etoong — Hybrid Offline-First Implementation Plan v2 (PROPOSED)

**Tanggal:** 6 November 2026  
**Status:** RANCANGAN UNTUK RECONCILIATION; **belum** menggantikan `D:\Etoong\docs\HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md`.  
**Owner keputusan produk:** Product Owner Etoong  
**Target runtime:** Flutter/Riverpod, Drift/SQLite, Supabase/PostgreSQL, Android/iOS  
**Dasar:** Requirements v1.2 dan laporan Phase 0–1A; tidak mengasumsikan source code setelah merge tersedia di lingkungan penyusun dokumen ini.

## A. Strategi eksekusi dan batasan

**Strategi disepakati:** development seluruh phase, review/automated/integration gates pada setiap phase, targeted staging/device smoke pada risiko tinggi, lalu feature freeze dan **deep manual UAT** serta independent audit di Phase 6. Jangan menunda tes integritas finansial/RLS sampai akhir.

- Satu milestone aktif per satu tugas agent; prioritas menyelesaikan vertical slice end-to-end, bukan perubahan lintas seluruh codebase dalam satu prompt.
- Semua perubahan database: migration forward-only, backward-compatible selama transisi, staging dengan backup dan replay/rollback rehearsal; **jangan** menjalankan `complete_fresh_setup.sql` terhadap database berisi data.
- Perubahan data pengguna nyata hanya boleh setelah verifikasi target dan persetujuan khusus; proyek tidak dianggap production-ready hanya dengan automated PASS.
- Post-merge `master` terakhir **dilaporkan** `13cc0a04232fa7ee3ccf826fe9d47cb1a9fa0592`, tetapi implementer wajib memeriksa Git aktual.
- Pembatasan software: local data scoped by user/organization/branch; server is final authority untuk RLS, stok, pembayaran, shift. Tidak boleh bergantung pada client-supplied identity saja.
- Phase 0 security migration `20261106_phase0_security_readiness.sql` **belum** diberlakukan di hosted staging menurut laporan terakhir.

## B. Existing baseline (status dari laporan agent, bukan tes independen)

| Aspek | As-is yang dilaporkan | Risiko/gap |
|---|---|---|
| 0 / Security | PGlite regression authenticated role untuk `profiles.store_id` dan produk tanpa `products.manage` telah dibuat | Hosted staging RLS dua akun masih pending |
| 1A / Local | Drift/SQLite `local_saved_orders`, `sync_outbox`; atomic write; stable local ID, optional server ID | Enkripsi, full worker, force-stop perangkat, storage full pending |
| Saved order | Pending lokal tidak tertimpa refresh, tombstone delete, outbox pending coalesce | Server correlation/idempotency saat create timeout belum selesai |
| Checkout/stock | Online RPC/stock ledger dengan transaksi dan lock sebagaimana baseline | Offline cash sale belum dibuat; nilai stok antar terminal offline bisa stale |
| Shifts | Model lama satu active shift per store | Multi-register & mandatory shift belum sesuai target |
| Branches | `stores` dan membership single store active | Organization + branch scope owner multi cabang belum final |
| Test | Agent melaporkan 233 Flutter, 80 PGlite, analyze & SQL smoke PASS | Staging, multi-device, deep manual UAT belum terverifikasi |

**Prasyarat:** buat baseline ulang dari repository master aktif dan tandai dev/staging/production environment; jangan mengarang file atau fungsi yang tidak ditemukan.

## C. Keputusan arsitektur yang harus dibakukan sebelum implementasi Phase 1B

1. **Identity envelope:** `operation_id`, `operation_type`, `payload_hash`, `user_id`, existing `store_id`, `device_id`, `occurred_at`, `client_schema_version`, optional `organization_id`, `branch_id`, `register_id`, `shift_id`; jangan mengisi foreign key yang belum ada dengan nilai palsu.
2. **Scope migration strategy:** evaluasi apakah existing `stores` dapat berperan sebagai *branch* di bawah `organizations`, atau butuh `branches` terpisah. Rancang mapping, constraints, RLS, data migration, server API compatibility, rollback-forward.
3. **Idempotency:** key unik **per operation + authorized scope**; server menyimpan inbox/receipt yang mengikat hash payload. Key sama dan hash beda → conflict, bukan replay sukses.
4. **Server ack:** acknowledgment menyertakan `operation_id`, `server_aggregate_id`, versi server, status durable, metadata waktu server, dan alasan reject bila ada.
5. **Ordering:** dependensi operasi per aggregate; tidak memakai timestamp perangkat sebagai satu-satunya penyusun urutan. Outbox consumer tahan retry/concurrency, multi-device same aggregate conflict.
6. **Deletion/tombstone:** delete pending harus diakui server; refresh tidak membangkitkan pesanan yang dihapus lokal. Conflict resolution tidak pernah membuang data silently.
7. **Security offline:** kebijakan revocation/re-auth and data-at-rest encryption masih keputusan terbuka; default untuk operasi berisiko adalah server revalidation/needs review, bukan trust permanen ke cache.
8. **Compatibility:** app versi lama dan baru selama rollout harus punya perilaku yang aman; jangan memaksa rename massal tabel/RPC tanpa dual-read/dual-write/migration plan yang teruji.

Buat `docs/ARCHITECTURE_DECISIONS.md` (ADR) untuk setiap keputusan kontroversial, berisi alternatives, evidence, dan sign-off Product Owner jika mengubah behavior.

## D. Dependency graph

```mermaid
flowchart TD
  A[Phase 0: Security baseline] --> B[Phase 1A: Local persistence]
  B --> C[Phase 1B: Saved order sync engine]
  A --> H[Hosted staging security verification]
  H --> C
  C --> D[Phase 2: Organization and branch]
  D --> E[Phase 3: Register and mandatory shift]
  E --> F[Phase 4: Offline cash POS]
  C --> F
  F --> G[Phase 5: Extended offline operations]
  G --> I[Phase 6: Feature freeze and deep UAT]
  E --> I
```

**Catatan:** rancangan branch/identity kontrak disiapkan **sejak awal Phase 1B** meski migrasi multi-branch lengkap Phase 2. Phase 2 dan 3 harus lulus sebelum penjualan offline Phase 4.

## E. Rencana milestone dan exit criteria

### Phase 1B — Reliable Saved Order Sync Engine

**Scope:** hanya `saved_order.upsert` dan `saved_order.delete` plus fondasi reusable, bukan offline cash sales.

**Tasks (berurutan):**
1. P1B-01: Reverify Git/schema/app baseline; dokumentasikan payload outbox dan versioning actual Drift, provider, remote data source.
2. P1B-02: Staging security readiness: backup target, apply migration Phase 0 **hanya** pada dev/staging sesuai prosedur, uji role `authenticated`, 2 toko, bypass attempts; jangan akses production.
3. P1B-03: Finalisasi identity/idempotency envelope kompatibel scope masa depan, tanpa membuat identity tenant fiktif.
4. P1B-04: Rancang migration server operation inbox/ack/correlation + enforcement RBAC/RLS. Test race dan replay di PGlite serta staging.
5. P1B-05: Implement durable worker drain/retry/backoff dengan guards on start/resume/reconnect, network vs server validation handling, mutex/lease untuk drain; tidak ada claim background guarantee saat OS suspend.
6. P1B-06: Support versioned merge, tombstone, create-response-timeout recovery, duplicate server observation correlation, account/store switching isolation.
7. P1B-07: UI state/telemetry: local only, queued, syncing, acknowledged, needs review, last sync, errors; pastikan status benar.
8. P1B-08: Tests + docs + report dengan traceability HYB-05/06/13/15/20 dan revert strategy.

**Code impact untuk agent konfirmasi:** `lib/local/app_database.dart`, `lib/repositories/saved_order_repository.dart`, `lib/services/saved_order_remote_data_source.dart`, `lib/providers/saved_order_provider.dart`, `lib/models/saved_order.dart`, SQL migrations/RPC, `supabase/tests`, `test/local`, `test/repositories`, `test/providers`, UI saved orders. Nama lengkap terikat pada laporan Phase 1A, bukan jaminan struktur saat ini.

**Gate:** retry after server commit but response timeout → 1 server aggregate; duplicate replay → 1 ack; conflicting payload → rejection; pending survives force-stop simulation; tombstones not resurrect; no cross-tenant leak; full Flutter/PGlite/analyze PASS; staging authenticated hosted smoke (separate evidence) for synced claims. No production deploy.

### Phase 2 — Organization & Branch Foundation

**Tasks:**
1. P2-01: Audit `stores`/`store_members`/profiles/RPC; choose organization-to-store mapping vs new branch entity.
2. P2-02: Migration organizations/member permissions/branch ownership with existing store compatibility; seed test organization 3 branches.
3. P2-03: RBAC: owner all authorized branches, manager assigned branches, cashier only assigned branch; security definer and RLS reviewed.
4. P2-04: Cross-branch context selection with full local cache/outbox segmentation. In-flight response from branch A must not appear in B.
5. P2-05: Product catalog/stock ledger per branch; cross-branch reports defined (read aggregate, not accidental data blending).
6. P2-06: Backfill/migration test and rollback-forward procedure on staging copy, legacy single-store compatibility.

**Gate:** two tenant organizations, owner 3 branches, cashier 1 branch, deny unauthorized access via raw authenticated queries/RPC; purchasing/opname/stock cross-branch isolation; saved order sync unchanged; migration rehearsal PASS.

### Phase 3 — Multi-Register & Mandatory Shift

**Tasks:**
1. P3-01: Introduce registers/drawers per branch with unique active shift per register, not per store; migrate existing store single-shift to register default.
2. P3-02: Enforce `open shift before sale` server-side and in Flutter; linked `cashier_id`, `register_id`, `shift_id` verified at checkout.
3. P3-03: Cash movements per drawer, reconcile expected cash and counts; noncash turnover separate.
4. P3-04: Support handover/manager override with audit; provisional close and server finalized states defined before offline checkout.
5. P3-05: Extend operation envelope/register scope and rollback-compatible API support.

**Gate:** two registers same branch simultaneously open, one shift per drawer; cash of register A never mixed with B; checkout w/o valid shift fails; existing transaction historic reports remain readable; concurrent shift tests PASS.

### Phase 4 — Offline Cash POS + Stock Conflict Resolution

**Tasks:**
1. P4-01: Catalog/config/known stock local snapshot after initial sync; cold-start offline restrictions.
2. P4-02: Atomically persist local sale, line-item snapshot, cash received, shift, stock delta provisional, outbox before success UI.
3. P4-03: Ensure server replay idempotent/ordered, with branch/register/shift validated; immutable payload/hash; detect all conflict variants.
4. P4-04: Server accepts only valid sales; conflict keeps local evidence, provides needs_reconciliation case; no automatic negative stock.
5. P4-05: Cash and stock reports separate pending vs posted; consistent physical and digital payment semantics.
6. P4-06: Receipt provisional labels; tests with kill/restart/disconnect/multi-device; payment received but write failed exception procedure.

**Gate:** 0 stock blocked, stock tracked/nontracked correct, no duplicate sale/payment/ledger after replay, force-close recovery, two-device stale-stock conflict not erased, shift close pending handled; real-device minimal smoke after local integration; full automated tests PASS.

### Phase 5 — Extended Offline Operations & Cross-Module Closure

**Prioritization:** purchasing + partial receiving → stock opname and delta timing → inventory adjustments/transfers where applicable → stock/report projections → business settings. Each module should have a published offline-capability state: `fully_supported`, `offline_read_only`, `online_required`, `not_available` with reasons.

- Event dependencies must preserve causal sequence (receiving before dependent stock sale when applicable); never replay obsolete absolute stock overwrite.
- Offline sensitive approval, RBAC change, refunds, external payment verification cannot silently auto-finalize; explicit online gate or controlled review.
- Reports use `confirmed`, `pending`, and `exception` dimensions; don't double-count on resync.
- Legacy optional modules disabled in feature flags stay out-of-scope unless Product Owner explicitly activates them.

**Gate:** end-to-end simulations POS→ledger→shift→dashboard and purchasing→receiving→stock opname→ledger; multi-branch isolation; concurrency and migrations validated; no P0/P1 outstanding on critical flows.

### Phase 6 — Feature Freeze, Deep Manual UAT & Independent Full Audit

- Freeze feature scope, version and migration set; seed deterministic scenario data.
- Manual UAT: onboarding/session; POS/saved orders/stock/receiving/opname/shift/reports/settings; Android smartphone/tablet; unstable network and force-stop; printer if in supported release; two real Supabase connections, role/branch RLS.
- Independent audit (Claude Opus 4.6 Thinking or equivalent) reviews code, schema, finance invariants, threat model, migration, and test evidence; report issues with severity.
- Fix P0/P1 and rerun full regression after each security/financial fix; production release requires separate sign-off.

## F. Cross-module contracts / invariants

| Event | Preconditions | Atomic business effect | Cross-module assertions |
|---|---|---|---|
| Create/update/delete Saved Order | valid authenticated scope, stable local ID | local DB+outbox transaction; server ack | Draft never double-counts revenue; tombstone cannot resurrect |
| Open Register Shift | authorized cashier, register free | server shift state; local replica for offline operations | max 1 open per register; every sale references valid shift |
| Sale cash | item available, physical item, shift open | sale+items+payment event+outbox locally; ledger on server commit | no duplicate posted sale/stock; pending visible separately |
| Receiving | authorized purchase/receiver, delivery accepted | posted received quantity+append-only stock movement | cannot create duplicate receipts on replay |
| Opname posting | snapshot and count timeline defined, authorized review | delta stock movement, never blind absolute overwrite | sale during count not lost; audit of variance |
| Close shift | cashier count, register identity valid | provisional local until server dependencies confirmed | cash reconcile by drawer, final only after pending resolved |
| Branch switch/logout | authorized membership | invalidate active state; isolate queries, cache, outbox | no cross-store data exposure; unresolved pending preserved safely |

## G. Universal quality gates — refer to `DEVELOPMENT_QUALITY_GATES.md`

**Every phase:** `flutter analyze`, full Flutter tests, PGlite tests, fresh migration build/smoke, migration order/compatibility check, diff/secret check, isolation regression, report with exact evidence. Added targeted tests for touched modules. Test failures are blockers; no weakening guards. Integration smoke necessary for hosted-sensitive, migration, and financial flows. P0/P1 unresolved cannot silently roll to next phase.

**Deep UAT is deliberately deferred**, but minimal integration validation in staging is not optional when server authorization/financial correctness would otherwise be unknown.

## H. Risks and rollback/recovery

| Risk | Mitigation | Recovery |
|---|---|---|
| Old app vs new RPC | compatibility contract, feature flags, staged rollout | disable new sync path; preserve outbox; forward-fix RPC |
| Crash between server commit and ack | durable inbox/idempotency and correlation | retry identical operation, fetch ack by operation ID |
| Stale/offline device authorization | revalidate on server, limited offline grants | conflict/quarantine, no unauthorized posting |
| Local DB corruption/storage full | SQLite transactions, backups and clear error UX; no claimed success | recover from server/local backup; preserve evidence where possible |
| Lost pending data on user switch | scoped repos and no unscoped cache | switch isolation + repair migration, audit affected records |
| New org/branch migration | staged backfill, dual-read-compatible contract, staging rehearsal | forward-only repair; do not blindly reverse destructive migration |
| Shift attribution wrong | register/shift validated server-side, no implicit active-store lookup | reconcile and audit corrections, block close final |
| Price changed during offline | immutable snapshot + version rules | reconciliation; never silently alter tendered amount |

## I. Open decisions for Product Owner (not silently assume)

- Offline authorization lease duration; handling revocation between local checkout and replay.
- Device registration and ownership, hardware replacement policy; data encryption at rest and key recovery.
- When a salesperson receives cash but local commit fails: incident procedure and provisional receipt/manual register.
- Whether stock tracked can be sold offline when snapshot is stale beyond threshold; threshold not invented.
- QRIS/EDC verification workflow, evidence retention, and external payment exception handling.
- Terms for cash drawer transfer and shared drawer scenarios; manager approval.
- Optional SKU catalog global vs branch-specific override, cross-branch stock transfers.

## J. Handoff for OpenCode — before coding Phase 1B

1. Read actual `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md` and this `v2_PROPOSED`, produce a **diff/reconciliation**. Do not erase already verified task details or report.
2. Read requirements v1.2 and traceability and quality gates; verify actual repo paths/DB state and branch.
3. Update the actual plan as version 2 with dated changelog, phase dependencies, acceptance tests, and record of superseded v1.1 timeline; preserve historical plan in Git.
4. Confirm hosted security migration applied to staging before claiming RLS pass. If staging access unavailable, mark BLOCKED for hosted gate but can perform isolated local design/test work.
5. **Do not implement all phases at once.** After approved plan, authorize Phase 1B only in its own coding prompt; no new features beyond it.
6. Every phase ends with report: changes, migration, proofs, pass/fail, blockers, residual risks, next-phase proposed scope.
