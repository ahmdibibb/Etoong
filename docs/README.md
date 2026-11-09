# Dokumentasi Etoong POS

Etoong adalah aplikasi Point of Sale (POS) hybrid offline-first untuk UMKM Indonesia dengan model multi-cabang (organization/stores), manajemen stok ledger, cash shift, dan arsitektur database Supabase (PostgreSQL + RLS + GoTrue).

---

## 1. Status Roadmap Development

| Phase | Milestone | Scope Utama | Status Engineering | Catatan Staging / Rilis |
|:---:|---|---|:---:|---|
| **0** | Baseline & Security Readiness | RLS tenant isolation, column privilege, PGlite baseline | **PASS** | Terintegrasi & terverifikasi hosted |
| **1A** | Durable Local Foundation | Drift SQLite saved orders, outbox schema v1 | **PASS** | Local persistence terverifikasi |
| **1B** | Reliable Outbox Sync Engine | Idempotent sync engine, worker retry, tombstone | **PASS** | Hosted staging smoke terverifikasi |
| **2** | Organization & Multi-Branch | Option A (`stores` as branches), switch branch, RBAC | **COMPLETED** | Hosted staging & cleanup verified |
| **3** | Multi-Register & Mandatory Shift | Register per drawer, shift per register, shift guard POS | **PLANNED** | Siap dimulai setelah Phase 2 freeze |
| **4** | Offline Cash POS | Local cash sale, provisional receipts, conflict engine | **BACKLOG** | Menunggu Phase 3 selesai |
| **5** | Extended Offline Operations | Purchasing, stock opname, cross-module offline | **BACKLOG** | Menunggu Phase 4 selesai |
| **6** | Freeze, Deep UAT & Audit | Full regression, independent security & finance audit | **BACKLOG** | Milestone rilis produksi final |

*Catatan: Seluruh milestone hingga Phase 2 telah lulus local automated gates dan staging integration. Production readiness dan full manual UAT tetap dijadwalkan pada Phase 6.*

---

## 2. Struktur Direktori Dokumentasi

```text
docs/
├── README.md                                 # Indeks utama dokumentasi (file ini)
├── requirements/                             # Spesifikasi kebutuhan bisnis & produk aktif
├── architecture/                             # Desain arsitektur, ADR, & master implementation plan
├── phases/                                   # Laporan resmi hasil implementasi per phase
│   ├── phase-1a/
│   ├── phase-1b/
│   └── phase-2/
├── quality/                                  # Quality gates, audit pemeliharaan, & testing baseline
├── operations/                               # Runbook operasional & evidence hosted staging
│   └── supabase/
└── archive/                                  # Dokumen usang, snapshot draft, & prompt lama
    ├── requirements/
    ├── plans/
    └── prompts/
```

---

## 3. Dokumen Kanonis (Single Source of Truth)

| Domain | Dokumen Kanonis | Status | Deskripsi |
|---|---|:---:|---|
| **Product Requirements** | [Etoong Requirement v1.2](requirements/Etoong_Requirement_Hybrid_Offline_First_v1.2_2026-11-06.md) | **ACTIVE** | 20 Kebutuhan bisnis inti (HYB-01 s.d. HYB-20), aturan keuangan, & invariant POS |
| **Feature Traceability** | [Feature Traceability Matrix](requirements/FEATURE_TRACEABILITY_MATRIX.md) | **ACTIVE** | Pemetaan fitur (FTR-xx, E2E-xx) ke tabel DB, RPC, fase delivery, & kriteria penerimaan |
| **Architecture Decisions** | [Architecture Decisions (ADR)](architecture/ARCHITECTURE_DECISIONS.md) | **ACTIVE** | Catatan keputusan arsitektur (ADR-001 s.d. ADR-008) yang mengikat sistem |
| **Implementation Plan** | [Hybrid Offline Implementation Plan v2.0](architecture/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md) | **ACTIVE** | Rencana teknis arsitektur, state machine outbox, identity envelope, & lifecycle |
| **Phase 2 Architecture** | [Phase 2 Architecture Design](architecture/PHASE2_ARCHITECTURE_DESIGN.md) | **REFERENCE** | Desain spesifik model organisasi di atas store (Option A) & access invariant |
| **Engineering Quality Gates** | [Development Quality Gates](quality/DEVELOPMENT_QUALITY_GATES.md) | **ACTIVE** | Standar pengujian wajib, kriteria exit gate, larangan klaim tanpa bukti |
| **Phase 2 Status Report** | [Phase 2 Implementation Report](phases/phase-2/PHASE2_IMPLEMENTATION_REPORT.md) | **ACTIVE** | Laporan status implementasi final Phase 2, bukti gate, & ringkasan 5 approval hosted |
| **Database Operations** | [Supabase Deployment Runbook](operations/supabase/SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md) | **ACTIVE** | Prosedur deployment migrasi, forward-repair, sanitasi lingkungan, & safety rules |
| **Staging Backup** | [Supabase Staging Backup Manifest](operations/supabase/SUPABASE_STAGING_BACKUP_MANIFEST.md) | **ACTIVE** | Manifest backup database dev/staging & prosedur restore |

---

## 4. Laporan Implementasi per Phase

- **Phase 1A:** [PHASE1A_IMPLEMENTATION_REPORT.md](phases/phase-1a/PHASE1A_IMPLEMENTATION_REPORT.md) — Fondasi database lokal Drift, local saved order persistence, isolasi akun.
- **Phase 1B:** [PHASE1B_IMPLEMENTATION_REPORT.md](phases/phase-1b/PHASE1B_IMPLEMENTATION_REPORT.md) — Reliable saved order outbox sync engine, server correlation idempotency.
- **Phase 2:** [PHASE2_IMPLEMENTATION_REPORT.md](phases/phase-2/PHASE2_IMPLEMENTATION_REPORT.md) — Fondasi organization multi-branch, switch branch aman, security forward-fix, integrasi hosted Supabase Dev (`yxqfxlcduvbfbfyrpvbg`).

---

## 5. Laporan Operasional & Audit Supabase Staging

Evidence pengujian hosted dan migrasi Supabase tersimpan pada `operations/supabase/`:
- [SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md](operations/supabase/SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md) — Runbook aktif deployment.
- [SUPABASE_STAGING_BACKUP_MANIFEST.md](operations/supabase/SUPABASE_STAGING_BACKUP_MANIFEST.md) — Manifest backup & recovery staging.
- [SUPABASE_STAGING_MIGRATION_RECOVERY_REPORT.md](operations/supabase/SUPABASE_STAGING_MIGRATION_RECOVERY_REPORT.md) — Laporan pemulihan riwayat migrasi.
- [SUPABASE_STAGING_INTEGRATION_REPORT.md](operations/supabase/SUPABASE_STAGING_INTEGRATION_REPORT.md) — Laporan audit baseline & staging dry-run (Approval #1 & #2).
- [SUPABASE_SECURITY_HOSTED_VERIFICATION_REPORT.md](operations/supabase/SUPABASE_SECURITY_HOSTED_VERIFICATION_REPORT.md) — Audit keamanan static hosted RLS (Approval #2).
- [SUPABASE_SECURITY_FORWARD_FIX_REPORT.md](operations/supabase/SUPABASE_SECURITY_FORWARD_FIX_REPORT.md) — Laporan verifikasi perbaikan RLS/grants (Approval #3).
- [SUPABASE_HOSTED_FUNCTIONAL_TEST_REPORT.md](operations/supabase/SUPABASE_HOSTED_FUNCTIONAL_TEST_REPORT.md) — Pengujian end-to-end 10 skenario otorisasi JWT (Approval #4).
- [SUPABASE_QA_FIXTURE_CLEANUP_PLAN.md](operations/supabase/SUPABASE_QA_FIXTURE_CLEANUP_PLAN.md) — Laporan eksekusi dan verifikasi pembersihan fixture QA (Approval #5).

---

## 6. Arsip Dokumen Historis

Dokumen historis dan snapshot lama dipindahkan ke `archive/`:
- `archive/requirements/Etoong_Requirement_Hybrid_Offline_First_v1.1_2026-11-06.md` (Digantikan oleh v1.2)
- `archive/plans/HYBRID_OFFLINE_IMPLEMENTATION_PLAN_v2_PROPOSED.md` (Telah direkonsiliasi ke master plan)
- `archive/plans/2026-11-06-phase2-multibranch.md` (Plan subagent Phase 2 yang telah selesai)
- `archive/prompts/OPENCODE_DOCS_RECONCILIATION_PROMPT.md` (Prompt rekonsiliasi yang telah selesai)

---

## 7. Panduan Membaca untuk AI Coding Agent & Developer

Sebelum mengerjakan sebuah phase atau perbaikan bug, ikuti urutan bacaan wajib berikut:

1. **Selalu baca terlebih dahulu:**
   - [Development Quality Gates](quality/DEVELOPMENT_QUALITY_GATES.md) — Wajib dipatuhi pada setiap langkah perubahan.
   - [Architecture Decisions](architecture/ARCHITECTURE_DECISIONS.md) — Batasan desain arsitektur yang tidak boleh dilanggar.
2. **Saat mengerjakan fitur bisnis atau offline:**
   - [Etoong Requirement v1.2](requirements/Etoong_Requirement_Hybrid_Offline_First_v1.2_2026-11-06.md) — Pahami kebutuhan produk HYB-xx.
   - [Feature Traceability Matrix](requirements/FEATURE_TRACEABILITY_MATRIX.md) — Pahami dependencies fitur dan cross-module impacts.
   - [Hybrid Offline Implementation Plan](architecture/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md) — Pahami kontrak identitas dan state machine outbox.
3. **Saat menyentuh database / Supabase:**
   - [Supabase Deployment Runbook](operations/supabase/SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md) — Prosedur aman migrasi dan larangan bypass `--yes`.
   - `supabase/README.md` — Struktur migrasi 14-digit dan eksekusi quality gate lokal (`build:fresh`).
4. **Saat memulai Phase baru (misal Phase 3):**
   - Baca laporan penutupan phase sebelumnya: [PHASE2_IMPLEMENTATION_REPORT.md](phases/phase-2/PHASE2_IMPLEMENTATION_REPORT.md).
   - Pastikan local test suite lulus (`npm test` di `supabase/tests` dan `flutter test`).
