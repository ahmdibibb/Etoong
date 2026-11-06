# ETOONG — OPENCode Documentation Reconciliation (Planning Only)

Gunakan GPT-5.6 Sol High. Kamu berada di repo `D:\Etoong`. **Task ini hanya sinkronisasi dokumentasi dan planning. Jangan mengubah Flutter source, SQL migrations, dependencies, atau menerapkan migrasi; jangan memulai Phase 1B.**

1. Periksa `git status`, current branch, dan baca:
   - `docs/Etoong_Requirement_Hybrid_Offline_First_v1.2_2026-11-06.md`
   - `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN_v2_PROPOSED.md`
   - `docs/FEATURE_TRACEABILITY_MATRIX.md`
   - `docs/DEVELOPMENT_QUALITY_GATES.md`
   - **existing** `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md`
   - `docs/PHASE1A_IMPLEMENTATION_REPORT.md`
   - migration terbaru dan source yang relevan untuk memverifikasi dependency.
2. **Diff dan reconcile** implementation plan existing vs proposal v2. Pertahankan penemuan teknis, nama file/fungsi/tes, estimasi, risiko, dan keputusan yang terbukti di plan existing. Jangan overwrite tanpa review. Catat konflik keputusan.
3. Tetapkan urutan fase: Phase 1B Saved Order Sync → Phase 2 Organization & Branch → Phase 3 Multi-Register & Mandatory Shift → Phase 4 Offline Cash Sales → Phase 5 Extended Offline → Phase 6 Feature Freeze, Deep Manual UAT, Independent Full Audit.
4. Sebelum Phase 1B selesai, kunci identity envelope dan compatibility strategy untuk organization/branch/register tanpa mengisi data fiktif. Phase 0 hosted security migration belum dianggap diterapkan tanpa bukti.
5. Perbarui `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md` secara bertahap, masukkan versi/changelog, phase gates, acceptance criteria, dependency/rollback, daftar open decisions, dan jejak task dari laporan Phase1A.
6. Jika perlu memperbaiki teks di requirement v1.2 atau matrix, buat perubahan minimal dan jelaskan secara eksplisit. Jangan ubah kebijakan produk tanpa approval Product Owner.
7. Jalankan review doc: tautan file valid, ID HYB-01..20 lengkap, tidak ada fase atau status yang kontradiktif; cek `git diff --check` dan `git diff --stat`.
8. Laporkan status `DOCS READY / PARTIAL / BLOCKED`, file yang berubah, apa yang direkonsiliasi dan open decisions. **Jangan commit, push, merge, atau coding tanpa instruksi lanjutan.**

Prioritas: current repository actual > previous agent report for as-is; product requirements v1.2 for to-be. Hindari klaim UAT PASS tanpa bukti perangkat/staging.
