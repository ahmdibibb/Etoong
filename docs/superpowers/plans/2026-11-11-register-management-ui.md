# Register Management UI Implementation Plan

> **Status: selesai (historis).** Rencana ini sudah dieksekusi; M1B selesai. Batasan "keep Phase 3 Enforce deferred and do not mutate hosted Supabase" berlaku saat rencana ditulis dan **tidak lagi berlaku** — per 2026-11-11 Phase 4, Phase 5, dan Enforce sudah diterapkan ke hosted `Etoong Dev` dengan approval eksplisit. Lihat `docs/DATABASE.md` dan `docs/QUALITY.md` untuk status terkini.

> **For Codex:** Execute this plan with test-driven development. Keep Phase 3 Enforce deferred and do not mutate hosted Supabase.

**Goal:** Menyediakan layar pengelolaan register per cabang yang aman, responsif, dan konsisten dengan kontrak server-authoritative Phase 3.

**Architecture:** `RegisterManagementNotifier` menjadi state owner/manager untuk daftar register aktif dan nonaktif, lalu menyinkronkan ulang `authorizedRegistersProvider` serta `selectedRegisterProvider` setelah mutasi. Route memakai permission `shift.manage`; guard SQL owner-only tetap menjadi otoritas mutasi, sehingga manager mendapat tampilan read-only dan cashier tidak dapat membuka halaman. UI mengikuti pola `achromatic-ledger`: daftar datar, status sebagai data, satu aksi utama, tanpa hard delete atau ornamen dekoratif.

**Tech Stack:** Flutter, Dart, Riverpod, GoRouter, Supabase RPC, flutter_test.

---

### Task 1: Lock the management-state contract

**Files:**
- Modify: `lib/providers/register_provider.dart`
- Modify: `test/providers/register_provider_test.dart`

1. Tambahkan fake service yang merekam `includeInactive`, create, update, dan activate/deactivate.
2. Tulis failing tests bahwa provider management memuat register nonaktif, memblokir deaktivasi dengan shift terbuka sebelum RPC, menyegarkan daftar setelah mutasi, serta menginvalidasi pilihan perangkat.
3. Jalankan `flutter test test/providers/register_provider_test.dart` dan pastikan test baru gagal karena API provider belum ada.
4. Implementasikan `RegisterManagementNotifier` dengan hasil error ramah, guard open shift, dan refresh provider terkait.
5. Jalankan ulang test provider hingga lulus.

### Task 2: Build accessible register forms and confirmations

**Files:**
- Create: `lib/features/registers/widgets/register_form_dialog.dart`
- Create: `lib/features/registers/widgets/register_status_dialog.dart`
- Create: `test/features/registers/register_dialogs_test.dart`

1. Tulis failing widget tests untuk validasi kode/nama, reflow pada 320px dengan text scale 1.5, alasan wajib saat nonaktif, dan konsekuensi shift terbuka.
2. Implementasikan form create/edit dengan label eksplisit, keyboard-safe scroll, target sentuh minimal 44px, loading, dan error inline/snackbar yang jelas.
3. Implementasikan dialog aktivasi/nonaktivasi tanpa hard delete; nonaktivasi mewajibkan alasan dan menamai register yang terdampak.
4. Jalankan test dialog hingga lulus.

### Task 3: Build the register management screen

**Files:**
- Create: `lib/features/registers/screens/register_management_screen.dart`
- Create: `test/features/registers/register_management_screen_test.dart`

1. Tulis failing tests untuk loading, error+retry, empty state, status aktif/nonaktif, status shift terbuka, binding perangkat, owner actions, manager read-only, dan larangan aksi deaktivasi saat shift terbuka.
2. Tulis matrix responsive 320/360/393/412/600/800/1024/1280 pada text scale 1.0 dan 1.5.
3. Implementasikan header noun-title, ringkasan register perangkat saat ini, daftar dua-baris pada mobile dan kolom status pada viewport lebar, serta satu aksi utama `Tambah register` untuk owner.
4. Gunakan warna hanya untuk status; jangan gunakan gradient, shadow pada panel diam, icon chips, atau kartu berulang yang dekoratif.
5. Jalankan test layar hingga lulus.

### Task 4: Wire route and Settings discovery

**Files:**
- Modify: `lib/config/app_router.dart`
- Modify: `lib/screens/settings/settings_screen.dart`
- Create: `test/features/registers/register_navigation_test.dart`

1. Tulis failing tests bahwa owner dan manager dengan `shift.manage` dapat membuka `/settings/registers`, sedangkan cashier dialihkan ke dashboard.
2. Tulis failing tests tile Settings: owner/manager melihat entry yang dapat dibuka; role tanpa permission melihat status terkunci tanpa navigasi.
3. Tambahkan route dan `_permissionForLocation` untuk `Perm.shiftManage`.
4. Tambahkan tile `Register kasir` di `PERANGKAT & HARDWARE` dengan copy yang menjelaskan cakupan cabang dan kewenangan owner.
5. Jalankan test navigasi hingga lulus.

### Task 5: Verify canonical receipt and full local baseline

**Files:**
- Verify: `lib/screens/pos/cart_screen.dart`
- Verify: `test/screens/pos/cart_canonical_receipt_test.dart`
- Modify after evidence: `docs/SESSION_MEMORY.md`
- Modify after evidence: `docs/ROADMAP.md`
- Modify after evidence if appropriate: `docs/QUALITY.md`

1. Jalankan test canonical receipt dan seluruh test register yang baru.
2. Jalankan `dart format` hanya pada file Dart yang disentuh.
3. Jalankan `flutter analyze` dan full `flutter test`.
4. Jalankan Phase 3 dan full PGlite tests, fresh build, smoke, serta `flutter build apk --debug` bila source final berubah sejak bukti terakhir.
5. Jalankan `git diff --check` dan audit diff agar tidak menyentuh perubahan pengguna (`PROMPT_PHASE_3.md`).
6. Perbarui dokumen hanya dengan hasil run yang benar-benar baru; catat hosted rollout dan Enforce tetap belum dilakukan.
7. Jalankan review anti-slop pada source/UI dan simpan hasil query Graphify yang relevan ke `graphify-out/`.
