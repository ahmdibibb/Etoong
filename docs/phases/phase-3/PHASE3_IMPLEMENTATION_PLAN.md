# ETOONG — PHASE 3 MASTER IMPLEMENTATION PLAN
## Multi-Register & Mandatory Cash Shift

**Status:** TAHAP 2 LOCAL IMPLEMENTATION COMPLETE — HOSTED/DEVICE FINAL GATES PENDING

**Tanggal perencanaan:** 9 November 2026

**Struktur pelaksanaan:** 3 tahap utama (AUDIT → PENGERJAAN → FINAL); paket internal B1–B4

**Repository:** `D:\Etoong`

**Branch target:** `feat/phase3-multi-register`

**Staging:** Supabase Etoong Dev `yxqfxlcduvbfbfyrpvbg` (tier CLI `production` ≠ persetujuan deploy production bisnis)

**Lokasi dokumen kanonis:** `docs/phases/phase-3/PHASE3_IMPLEMENTATION_PLAN.md`
**Pemilik keputusan:** Product Owner Etoong

## 1. Executive summary

**Tujuan:** satu cabang (`stores`) dapat menjalankan banyak register/laci kasir secara independen. Setiap register mempunyai maksimal satu shift terbuka, setiap checkout POS baru memiliki atribusi register+shift+kasir yang divalidasi server, penerimaan uang dan rekonsiliasi per laci tidak bercampur, dan manajemen shift menolak operasi tanpa otorisasi. Identitas ini juga menjadi fondasi aman untuk Phase 4 offline cash POS.

**Exit target Phase 3 (development + staging, bukan production release):** dua register di satu cabang menjalankan shift aktif secara bersamaan, kas A/B terisolasi, checkout tanpa shift/register sah gagal, saved-order checkout tak dapat bypass guard, data historis tetap terbaca, RLS/tenant isolation nyata di staging lulus, local regression dan targeted device smoke lulus.

**Non-goals:** offline cash sales/outbox financial posting (Phase 4), stock transfer antar-cabang, consolidated reports seluruh organisasi, payment gateway/QRIS automatic confirmation, full field UAT/independent final audit (Phase 6), redesign besar POS, mengganti cash shift engine lama.

### Baseline yang sudah ada (verified)
- Phase 2 implementation/staging gates selesai; hosted migrations 15/15, targeted JWT tests 10/10, fixture QA dibersihkan; commit lokal Phase 2 dan working tree clean.
- `organizations` mengelompokkan `stores` sebagai branch; `store_members`, role/RLS, dan `current_store_id()` sudah tersedia.
- `cash_shifts`, `cash_shift_movements`; RPC `open_cash_shift`, `get_active_cash_shift`, `get_cash_shift_summary`, `close_cash_shift`, `record_cash_movement`; Flutter `CashShiftScreen`, `ActiveShiftNotifier`, `CashShiftRepository`, `ShiftHistoryNotifier` sudah ada.
- `idx_cash_shifts_one_open_per_store` membatasi shift aktif ke satu per toko. `registers`, `cash_shifts.register_id`, dan `transactions.register_id` diimplementasikan di Phase 3. `require_open_shift` diubah menjadi mandatory.
- Saved Order Sync (Phase 1B), transaksi idempotent dan append-only stock ledger dipertahankan.

## 2. Product invariants (tidak dapat ditawar)

| ID | Invariant dan perilaku yang diharapkan |
|---|---|
| INV-01 | Register logis milik tepat satu cabang dan bukan pengganti `store_id`. User tidak boleh memilih register cabang lain melalui manipulasi request. |
| INV-02 | **Maksimal satu `open` shift per register** secara atomik di database, sementara register A dan B dari toko sama boleh sama-sama membuka shift. |
| INV-03 | Semua **checkout POS baru** (Cash, EDC, Transfer, saved-order conversion) membutuhkan shift terbuka yang cocok dengan register, store, actor dan aturan ownership/handover. Tidak ada silent bypass untuk metode non-tunai. |
| INV-04 | Transaksi mengikat `store_id`, `cashier_id`, `register_id`, `shift_id`. Jangan percaya ID kiriman client tanpa server authorization dan lock. |
| INV-05 | Mutasi kas, opening float, expected cash, counted cash, difference, serta status closing dihitung **per shift/register**. Turnover non-tunai dicatat terpisah dari uang fisik laci. |
| INV-06 | Replay idempotent tidak menggandakan transaksi, stok, cash movement, atau omset shift; same key + different payload harus ditolak. |
| INV-07 | Histori lama tetap dapat dibaca/diagregasi tanpa memberi register/shift fiktif pada transaksi yang tidak memiliki atribusi yang dapat dibuktikan. |
| INV-08 | Shift yang sudah ditutup tidak boleh menerima checkout baru. Race antara checkout dan close harus deterministik, bukan bergantung pada urutan jaringan. |
| INV-09 | Perpindahan akun, cabang, register, dan perangkat tidak boleh mencampur cache, saved orders atau outbox antar-scope. |
| INV-10 | Perubahan role, register, shift, adjustment, handover dan override sensitif punya audit actor/reason/server timestamp, serta default-deny. |
| INV-11 | Phase 3 **tidak** memberi label sukses untuk offline cash sale. Ketika checkout online tidak tersedia, tetap dukung saved order lokal yang sudah ada; sale offline baru Phase 4. |
| INV-12 | Penutupan shift lokal dengan pending operation nantinya bersifat `provisional`; final server hanya setelah dependent ops diselesaikan. Di Phase 3 kontrak ditetapkan, bukan pura-pura offline financial sync sudah selesai. |

## 3. Rancangan domain dan data

### 3.1 Model bisnis

```
Organization 1 ── * Store / Branch 1 ── * Register (logical drawer)
                                          Register 1 ── * Cash Shift
                                          Cash Shift 1 ── * Cash Movement
                                          Cash Shift 1 ── * Transaction
                                                     Transaction 1 ── * Items

User ── Store Membership / Role ── Store
Device Installation ── local register binding (bukan bukti otorisasi)
```

### 3.2 Schema specification

**`public.registers` (baru)**: `id uuid PK`, `store_id uuid NOT NULL FK stores`, `code text NOT NULL`, `name text NOT NULL`, `is_active boolean NOT NULL DEFAULT TRUE`, `created_by uuid REFERENCES auth.users`, `created_at timestamptz`, `updated_at timestamptz`. Unik `(store_id, upper(trim(code)))`. Index `(store_id, is_active)`. RLS SELECT hanya anggota cabang terotorisasi. Direct DML di-revoke; mutasi hanya via RPC owner/admin.

**`cash_shifts` (evolusi)**: tambah `register_id uuid REFERENCES public.registers(id) ON DELETE RESTRICT`. Ganti `idx_cash_shifts_one_open_per_store` menjadi `idx_cash_shifts_one_open_per_register` ON `(register_id) WHERE status = 'open'`. Tambah `idx_cash_shifts_one_open_per_cashier` ON `(opened_by) WHERE status = 'open' AND opened_by IS NOT NULL` (DEC-02).

**`transactions` (evolusi)**: tambah `register_id uuid REFERENCES public.registers(id) ON DELETE RESTRICT` (nullable untuk historical rows).

### 3.3 Default register dan backfill
- Setiap store existing memperoleh tepat satu default register deterministik (`name = 'Kasir Utama'`, `code = 'REG-01'`).
- Shift existing yang aktif atau memiliki record dihubungkan ke default register.
- Transaksi historis tanpa register dibiarkan `register_id = NULL` (DEC-08).

## 4. Contract API / RPC

- `list_authorized_registers()`: daftar register aktif cabang pengguna.
- `open_cash_shift_v2(p_register_id UUID, p_opening_cash INTEGER, p_notes TEXT, p_idempotency_key TEXT)`
- `get_active_cash_shift_v2(p_register_id UUID)`
- `record_cash_movement_v2(p_shift_id UUID, p_type TEXT, p_amount INTEGER, p_reason TEXT, p_idempotency_key TEXT)`
- `close_cash_shift_v2(p_shift_id UUID, p_closing_cash INTEGER, p_difference_reason TEXT, p_closing_notes TEXT, p_idempotency_key TEXT, p_manager_override_reason TEXT)`
- `get_cash_shift_summary_v2(p_shift_id UUID)`
- `create_transaction_with_items_v2(..., p_register_id UUID)`
- `convert_held_order_to_sale_v2(..., p_register_id UUID)`

## 5. Keputusan Product Owner (DEC-01 s.d. DEC-08) — APPROVED

- **DEC-01 (Register Identity):** Register adalah logical cash drawer per cabang, bukan hardware device ID permanen.
- **DEC-02 (Shift Ownership):** Satu kasir maksimal satu shift aktif. Satu register maksimal satu shift aktif. No shared drawer tanpa handover.
- **DEC-03 (Universal Mandatory Shift):** Seluruh checkout POS (Cash, EDC, Transfer, Saved Order) wajib register + shift aktif.
- **DEC-04 (Register Deactivation):** Register dengan shift aktif tidak boleh dinonaktifkan. Forced close manager mewajibkan alasan audit.
- **DEC-05 (Legacy Application):** Checkout RPC lama tanpa register attribution wajib fail-closed dengan pesan upgrade jelas.
- **DEC-06 (Shift Close):** Penutupan shift online Phase 3 bersifat final. Provisional close kontrak disiapkan untuk Phase 4.
- **DEC-07 (Device Binding):** Binding lokal per user+store+device via SharedPreferences. Otorisasi divalidasi server setiap request.
- **DEC-08 (Default Register & Backfill):** Default register 1 per store. Transaksi historis tanpa atribusi tetap NULL.

## 6. Implementation plan, Tahap 2 PENGERJAAN

> Implementasi dijalankan langsung di sesi ini, tanpa subagent, worktree, commit, push, atau hosted mutation. Setiap paket mengikuti RED → GREEN dan tidak dilanjutkan sebelum targeted gate lulus.

### File structure

| Responsibility | File |
|---|---|
| Register schema, default backfill, FK, index, RLS | `supabase/migrations/20261109000000_phase3_register_foundation.sql` |
| Register-aware shift, checkout, reconciliation, legacy fail-closed | `supabase/migrations/20261109000100_phase3_register_rpc.sql` |
| PGlite register/RPC/financial/security proof | `supabase/tests/phase3_multi_register.test.mjs` |
| Register domain model | `lib/models/register.dart` |
| Register RPC and local binding service | `lib/services/register_service.dart` |
| Register/device-scoped Riverpod state | `lib/providers/register_provider.dart` |
| Register-aware cash shift model/repository/provider | `lib/features/cash_shift/**` |
| Mandatory checkout guard and RPC parameters | `lib/screens/pos/cart_screen.dart`, `lib/services/transaction_service.dart` |
| Provider/service/UI regressions | `test/models/register_test.dart`, `test/providers/register_provider_test.dart`, `test/features/cash_shift/cash_shift_provider_test.dart`, `test/screens/pos/pos_shift_guard_test.dart`, `test/layout/phase2_layout_test.dart` |

### Review focus

1. Response-lost replay setelah shift ditutup harus mengembalikan receipt lama setelah otorisasi scope, bukan membuat sale baru atau gagal karena status shift sekarang.
2. Idempotency key sama dengan payload berbeda wajib conflict sebelum data finansial berubah.
3. Register binding lokal yang stale setelah account/branch switch wajib dibersihkan tanpa menyentuh saved-order outbox scope lama.
4. Forced close wajib memakai counted cash nyata dan alasan override, tidak boleh mengarang `closing_cash = expected_cash`.
5. Legacy transaction tanpa shift/register terbukti tetap NULL dan tetap terbaca.

### Task B1: Database Register Foundation

**Produces:** `registers`, nullable historical attribution, composite integrity constraints, deterministic default register, partial unique open-shift guards, RLS and least privilege.

- [x] Tambahkan failing PGlite tests T01, T04, T17, T18: dua register satu store, default replay idempotent, cross-tenant denial, direct DML denial, histori tanpa atribusi tetap NULL.
- [x] Jalankan targeted tests dan catat RED karena schema register belum ada.
- [x] Implementasikan migration `20261109000000_phase3_register_foundation.sql`.
- [x] Jalankan targeted B1 test, migration replay, `build:fresh`, dan security regression sampai GREEN.

### Task B2: RPC Hardening & Mandatory Shift

**Consumes:** B1 register/store/shift relationships.

**Produces:** versioned register-aware RPC and fail-closed legacy checkout.

- [x] Tambahkan failing PGlite tests T02, T03, T05–T10, T16: simultaneous registers, double-open, one-shift-per-cashier, no-shift/wrong-register/wrong-cashier denial, Saved Order parity, replay conflict, close-vs-checkout ordering, inactive register.
- [x] Jalankan targeted tests dan catat RED karena RPC v2 belum ada.
- [x] Implementasikan register management, shift v2, checkout v2, Saved Order v2, lock ordering, payload hash validation, replay authorization, dan legacy fail-closed.
- [x] Jalankan B2 tests dan stock ledger/Saved Order regressions sampai GREEN.

### Task B3: Cash Reconciliation & Handover

**Consumes:** B2 register-aware shift and transaction attribution.

**Produces:** idempotent cash movements, per-register summary/close, audited manager forced close.

- [x] Tambahkan failing PGlite tests T11–T14 dan T21: cash isolation, noncash separation, movement replay conflict, final closed summary immutability, forced close permission/reason/audit.
- [x] Jalankan targeted tests dan catat RED.
- [x] Implementasikan `record_cash_movement_v2`, `get_cash_shift_summary_v2`, `close_cash_shift_v2`; void tidak menulis cash-out otomatis dan tidak menulis ulang snapshot shift tertutup.
- [x] Jalankan B3 dan Phase 2 cash-shift regressions sampai GREEN.

### Task B4: Flutter & Device Register Integration

**Consumes:** B2/B3 RPC contracts.

**Produces:** register model/service/provider, durable scoped binding, register-aware shift and checkout UI.

- [x] Tambahkan failing model/provider/widget tests T15/T20 untuk binding restart, invalid register clear, branch/account isolation, active-shift scope, checkout guard, Saved Order regression.
- [x] Jalankan targeted Flutter tests dan catat RED.
- [x] Implementasikan register model/service/provider, installation ID persistence, register selector, active shift scope, transaction parameters, and POS guard tanpa menghapus cart.
- [x] Jalankan targeted tests, responsive matrix, full `flutter test`, dan `flutter analyze` sampai GREEN.

### Task B5: Integrated local gates and documentation

- [x] Jalankan full PGlite suite dan catat jumlah aktual.
- [x] Jalankan `npm.cmd run build:fresh` dan `npm.cmd run smoke:fresh`.
- [x] Jalankan full Flutter tests dan analyzer.
- [x] Jalankan `git diff --check`, migration integrity, dan changed-file secret scan.
- [x] Perbarui `PHASE3_IMPLEMENTATION_REPORT.md`, architecture decisions, dan feature traceability berdasarkan evidence aktual.

## 7. Acceptance test matrix

| ID | Scenario | Expected | Gate |
|---|---|---|---|
| T01 | Store baru dan store legacy | Tepat 1 default register/store; replay tidak duplikat | B1 |
| T02 | 2 register A/B satu store, 2 kasir sah | Keduanya bisa mempunyai shift open bersamaan | B2 |
| T03 | Dua request open register A serentak | Tepat 1 open shift; request lain conflict/replay deterministik | B2 |
| T04 | Client mencoba register tenant B | SELECT/manajemen/open/checkout ditolak | B1/B2 + hosted JWT |
| T05 | Sale tanpa shift/register; shift closed/inactive | Ditolak di RPC dan UI | B2/B4 |
| T06 | Sale memilih register A + shift B | Ditolak, tidak ada tx/stock/ledger baru | B2 |
| T07 | Saved-order checkout bypass test | Guard identik dengan direct checkout | B2 |
| T08 | Replay sale key+payload identik | 1 transaksi, 1 stock ledger, 1 omset; replay tetap aman setelah close | B2 |
| T09 | Key identik + payload berbeda | Conflict; tidak ada write tambahan | B2 |
| T10 | Close vs sale concurrent | Urutan konsisten; sale tidak masuk shift tertutup | B2/B3 |
| T11 | Kas A 100000+20000; Kas B 50000+30000 | Expected A=120000 dan B=80000 tanpa campur | B3 |
| T12 | Cash-in/out dan void/refund | Expected mengikuti posted cash events; no automatic cash-out on void | B3 |
| T13 | EDC/Transfer terkonfirmasi | Tercatat turnover, tidak menambah uang fisik | B3 |
| T14 | Kasir menutup shift orang lain | Ditolak kecuali manager override sah, counted cash dan alasan tersedia | B3 |
| T15 | Reboot, logout/login, switch branch | Binding benar; saved order pending tidak bocor/terhapus | B4 |
| T16 | Register disabled dengan shift open | Penonaktifan ditolak | B2 |
| T17 | Transaksi lama tanpa register terbukti | Tetap terbaca dan tidak diatribusikan palsu | B1 |
| T18 | Direct table DML register/shift/tx | API unauthorized ditolak; RPC valid berhasil | B1/B2 |
| T19 | Hosted 2 JWT dan 2 koneksi/tenant | Tenant isolation + concurrency sesuai DB nyata | FINAL |
| T20 | Offline sebelum binding/open shift | Tidak mengizinkan cash sale; saved order existing aman | B4 |
| T21 | Provisional close contract | Tidak menjadi server final; real offline close tetap Phase 4 | B3/B4 |
| T22 | Migration rerun + legacy/fresh smoke | Tidak kehilangan histori; semua dependency valid | B5/FINAL |

## 8. Safe cutover and compatibility

1. Apply additive foundation migration first.
2. Deploy register-aware Flutter client and verify all v2 call sites locally/staging.
3. Apply RPC migration that provides v2 paths and makes legacy checkout fail closed with explicit upgrade error.
4. Do not silently infer a register for old clients.
5. Hosted writes require separate Phase 3 FINAL approval, backup, dry run, JWT tests, fixture manifest, and cleanup approval.

## 9. Risk register

| Risk | Mitigation |
|---|---|
| Unique index replacement opens a double-shift window | Backfill and index cutover occur in one migration transaction; constraints tested before old index removal |
| RPC overload/default ambiguity | Versioned `_v2` names and exact PostgREST parameter tests |
| Old client bypass | Legacy checkout RPC fails closed after cutover, never maps to default register |
| Device binding copied/restored | Binding is only a UX hint; every operation revalidates server scope and shift owner |
| Cashier change while shift open | Close then open; manager forced close needs counted cash and reason |
| Cash/noncash mixing | Separate server aggregates and T11/T13 assertions |
| Sale vs close race | Stable lock order on shift row before mutation and deterministic tests |
| Register removal with history | Soft deactivate and `ON DELETE RESTRICT` |
| Offline sale expectation | Checkout remains online-only until Phase 4 |

## 10. Quality and release policy

- PGlite proves local PostgreSQL-compatible logic, not hosted RLS or true multi-connection PostgreSQL behavior.
- `flutter analyze` and tests prove local code quality, not device smoke.
- Hosted JWT, hosted concurrency, Android interactive smoke, and fixture cleanup are Phase 3 FINAL gates.
- Full exploratory/manual UAT and independent audit remain Phase 6.
- No hosted mutation, worktree, commit, push, or merge is authorized during Tahap 2.
