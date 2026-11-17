# PK-04b Flutter Access Gates Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menegakkan matriks izin PK-04b pada rute, drawer, rail, pintasan, dan kontrol Flutter tanpa mengubah server atau database.

**Architecture:** Kebijakan akses dipisahkan menjadi fungsi murni berbasis pola segmen dan satu katalog navigasi yang dipakai drawer serta rail. `StoreAccess` hasil server dan daftar cabang tetap menjadi sumber runtime, sedangkan `Perm.rolePermissions` hanya menjadi fixture test. Gate UI menolak akses saat loading atau error, tetapi server tetap menjadi penentu akhir setiap operasi.

**Tech Stack:** Flutter, Dart, Riverpod, GoRouter, flutter_test.

**Spec:** `docs/PK04B_DESIGN.md`

## Global Constraints

- Hanya Flutter dan dokumentasi PK-04b. Tidak ada migration, perubahan hosted, reset atau repair database, upgrade CLI, maupun perubahan `graphify-out/` dan `.agents/`.
- Jangan commit atau push Git.
- Jangan membuat layar Karyawan baru. `/access` dan `/absensi/karyawan` tetap ada sampai PK-06b.
- Rekap Kas memakai dua mode pada rute yang sama. `reports.view` mendapat layar penuh. Pengguna tanpa `reports.view` tetapi dengan `expenses.record` mendapat mode ringkas dari `getExpensesByDate` dan tidak boleh membaca `dailySummaryProvider`.
- Loading dan error izin ditolak dahulu. Tidak boleh memakai izin lama ketika refresh gagal.
- Semua perubahan perilaku mengikuti red, green, refactor. Test baru wajib terlihat gagal karena perilaku belum tersedia sebelum kode produksi ditulis.
- Server tetap menjadi penentu akhir. Ketidaksesuaian UI dan server dilaporkan, bukan diperbaiki di server.
- Pertahankan gaya visual `AppTheme`: latar terang, navy sebagai aksi utama, teal hanya sebagai aksen data. Perubahan ini tidak merancang ulang layar.
- Design read: aplikasi operasional toko untuk staf HP dan tablet, bahasa visual tenang dan langsung, ENERGY 1 / RHYTHM 1 / MOTION 1.
- Semua target sentuh baru minimal 44 x 44 logical pixel. Loading, error, empty, denied, dan disabled state harus dapat dibedakan lewat teks, bukan warna saja.
- Layout yang disentuh diuji pada 360 x 800 dan 1280 x 800 dengan text scale 1.0 dan 2.0. Gate proyek 1.3 dan 1.5 yang sudah ada tetap harus lulus.
- PGlite tidak diubah dan baseline wajib tetap 358/358.

## Review Focus

1. Lokasi dengan awalan sama seperti `/access-error` tidak boleh mewarisi izin `/access`. Task 1 mengunci kasus sibling-prefix, query, slash akhir, parameter, dan prioritas pola anak.
2. Izin berubah ketika pengguna masih berada pada rute terlindungi. Task 2 dan Task 4 menguji transisi allowed ke loading, error, dan denied tanpa redirect loop.
3. Pengguna multi-cabang yang tidak `canManage` harus tetap dapat mengganti cabang. Task 4 menguji pemisahan izin memilih cabang dan izin mengubah cabang.
4. Gudang menyimpan perubahan produk tanpa mengubah harga. Task 6 menguji bahwa payload update tidak memuat `price` ketika izin harga tidak ada.
5. Drawer dan rail dapat berbeda lagi ketika destinasi berubah. Task 3 menguji urutan label persis untuk lima role dari katalog yang sama.

---

### Task 1: Route Pattern Matcher and Policy Matrix

**Files:**
- Create: `lib/config/route_access_policy.dart`
- Create: `test/config/route_access_policy_test.dart`
- Modify: `lib/config/permissions.dart`

**Interfaces:**
- Consumes: `StoreAccess.permissions`, `Perm` constants, dan path dari `Uri`.
- Produces: `RoutePattern.matches(Uri uri) -> bool`, `RouteAccessRule`, `RouteAccessDecision`, `routeAccessRules`, dan `evaluateRouteAccess(...)`.

- [x] **Step 1: Write failing matcher tests**

  Tambahkan test bernama `matcher uses complete path segments`, `matcher normalizes query and trailing slash`, `parameter consumes exactly one segment`, dan `most specific rule wins`. Assert bahwa `/access` tidak cocok `/access-error`, `/products/edit/:id` cocok satu ID, dan `/stock-opname/:id/review` memilih aturan review.

- [x] **Step 2: Run matcher tests and verify red**

  Run: `flutter test test/config/route_access_policy_test.dart`

  Expected: FAIL karena `RoutePattern` dan evaluator belum tersedia.

- [x] **Step 3: Implement the pure matcher**

  Implementasikan `RoutePattern` dengan segmen literal dan `:parameter`. Query diabaikan, slash akhir dinormalisasi, dan aturan paling spesifik dievaluasi lebih dahulu.

- [x] **Step 4: Write the 30 route by 5 role matrix**

  Buat 150 assertion dari tabel rute di `docs/PK04B_DESIGN.md` menggunakan `Perm.rolePermissions`. Sertakan aturan dua mode Rekap Kas pada rute yang sama, Cabang sebagai `requiresBranchContext`, dan Settings root yang tersedia bagi semua akun siap pakai.

- [x] **Step 5: Run matrix tests and verify red**

  Run: `flutter test test/config/route_access_policy_test.dart`

  Expected: FAIL pada rute yang belum didaftarkan atau masih memakai kebijakan lama.

- [x] **Step 6: Implement the complete policy table**

  Daftarkan seluruh rute operasional. Gunakan `anyOf` untuk kemampuan layar, `allOf` bila dibutuhkan evaluator, feature flag untuk Rekap Kas dan Absensi, serta penanda konteks cabang.

- [x] **Step 7: Verify green and format**

  Run: `dart format lib/config/route_access_policy.dart test/config/route_access_policy_test.dart`

  Run: `flutter test test/config/route_access_policy_test.dart test/config/permissions_test.dart`

  Expected: seluruh test lulus.

### Task 2: Fail-Closed Router Integration

**Files:**
- Modify: `lib/config/app_router.dart`
- Create: `lib/screens/access/permission_gate_screen.dart`
- Create: `test/config/app_router_permission_test.dart`
- Modify: `test/features/registers/register_navigation_test.dart`

**Interfaces:**
- Consumes: `evaluateRouteAccess(...)`, `storeAccessProvider`, `branchesProvider`, `appAccessProvider`, dan feature flags.
- Produces: redirect router yang membedakan `loading`, `error`, `denied`, dan `allowed`, serta layar retry izin.

- [x] **Step 1: Write failing router state tests**

  Uji rute yang diizinkan dan ditolak, loading yang tidak membangun layar tujuan, error dengan tombol `Coba lagi`, denied ke `/dashboard`, serta `continue` yang dipulihkan setelah akses berhasil.

- [x] **Step 2: Write failing mid-session tests**

  Mulai dari rute allowed, ubah provider menjadi loading, error, lalu denied. Assert tidak ada konten terlindungi selama loading/error dan tidak ada redirect loop.

- [x] **Step 3: Run router tests and verify red**

  Run: `flutter test test/config/app_router_permission_test.dart test/features/registers/register_navigation_test.dart`

  Expected: FAIL karena router masih memakai `_permissionForLocation` berbasis `startsWith` dan belum memiliki layar error izin.

- [x] **Step 4: Replace legacy permission lookup**

  Hapus `_permissionForLocation`. Evaluasi kebijakan rute murni setelah `AppAccessState.ready`. Rute auth dan onboarding tetap mengikuti `appAccessProvider`.

- [x] **Step 5: Implement permission loading and error screen**

  Gunakan layar yang menyebut apa yang sedang dimuat atau gagal dimuat. `Coba lagi` memanggil `StoreAccessNotifier.refresh()`. Tidak ada tombol mati dan tidak ada fallback ke izin cache.

- [x] **Step 6: Verify green**

  Run: `dart format lib/config/app_router.dart lib/screens/access/permission_gate_screen.dart test/config/app_router_permission_test.dart test/features/registers/register_navigation_test.dart`

  Run: `flutter test test/config/app_router_permission_test.dart test/features/registers/register_navigation_test.dart`

  Expected: seluruh test lulus.

### Task 3: Shared Navigation Catalog for Drawer and Rail

**Files:**
- Create: `lib/config/app_navigation.dart`
- Modify: `lib/widgets/app_drawer.dart`
- Modify: `lib/widgets/app_nav_rail.dart`
- Modify: `lib/screens/main_shell.dart`
- Create: `test/widgets/app_navigation_catalog_test.dart`
- Modify: `test/widgets/branch_navigation_test.dart`

**Interfaces:**
- Consumes: `StoreAccess`, branch list, feature flags, current URI, dan `RoutePattern`.
- Produces: `AppDestination`, `NavigationContext`, `visibleDestinations(...)`, dan `destinationMatches(...)`.

- [x] **Step 1: Write failing catalog tests**

  Untuk Owner, Manajer, Kasir, Gudang, dan Staf, assert urutan label persis dari spec. Tambahkan variasi satu cabang, multi-cabang non-manager, `canManage`, feature flag mati, loading, dan error.

- [x] **Step 2: Write failing parity widget tests**

  Pump drawer dan rail dengan context yang sama. Assert keduanya menampilkan kumpulan tujuan yang sama, termasuk Kelola Akses, Riwayat Transaksi, Cabang, dan Keluar Akun.

- [x] **Step 3: Run navigation tests and verify red**

  Run: `flutter test test/widgets/app_navigation_catalog_test.dart test/widgets/branch_navigation_test.dart`

  Expected: FAIL karena drawer dan rail masih memiliki daftar serta gate sendiri.

- [x] **Step 4: Implement the immutable destination catalog**

  Katalog memuat group, route, icon, aturan permission, feature flag, dan predicate Cabang. Tidak ada daftar tujuan kedua di drawer atau rail.

- [x] **Step 5: Render drawer and rail from the catalog**

  Pertahankan struktur visual yang ada. Rail tetap scrollable dan menyediakan footer profil serta Keluar Akun. Destinasi feature-flag yang terkunci hanya terlihat bagi pengguna yang secara izin berhak dan tidak menavigasi saat ditekan.

- [x] **Step 6: Verify keyboard, semantics, and green**

  Assert tujuan aktif memiliki semantics selected, item terkunci menyebut statusnya, dan seluruh kontrol mempunyai tooltip atau label yang jelas.

  Run: `dart format lib/config/app_navigation.dart lib/widgets/app_drawer.dart lib/widgets/app_nav_rail.dart lib/screens/main_shell.dart test/widgets/app_navigation_catalog_test.dart test/widgets/branch_navigation_test.dart`

  Run: `flutter test test/widgets/app_navigation_catalog_test.dart test/widgets/branch_navigation_test.dart`

  Expected: seluruh test lulus.

### Task 4: Permission Refresh and Branch Context

**Files:**
- Modify: `lib/providers/rbac_provider.dart`
- Modify: `lib/providers/branch_provider.dart`
- Modify: `lib/features/branches/screens/branch_management_screen.dart`
- Create: `test/providers/rbac_refresh_test.dart`
- Modify: `test/providers/branch_provider_test.dart`
- Modify: `test/features/branches/branch_management_screen_test.dart`

**Interfaces:**
- Consumes: `authEpochProvider`, app lifecycle events, `RbacService.fetchAccess()`, dan `BranchesNotifier.switchBranch(...)`.
- Produces: foreground refresh tunggal, interval 60 detik selama foreground, dan invalidasi akses setelah switch cabang.

- [x] **Step 1: Write failing refresh lifecycle tests**

  Dengan fake clock atau injectable scheduler, uji refresh saat resume, satu interval 60 detik, tidak polling di background, tidak ada request tumpang tindih, dan state menjadi loading sebelum hasil baru.

- [x] **Step 2: Write failing branch capability tests**

  Uji multi-cabang non-`canManage` dapat menekan `Gunakan cabang`, tidak melihat Tambah/Ubah, dan menu/rute Cabang tersedia. Uji single-branch non-manager tidak mendapat menu atau rute.

- [x] **Step 3: Run targeted tests and verify red**

  Run: `flutter test test/providers/rbac_refresh_test.dart test/providers/branch_provider_test.dart test/features/branches/branch_management_screen_test.dart test/widgets/branch_navigation_test.dart`

  Expected: FAIL pada refresh lifecycle dan gate route/menu Cabang.

- [x] **Step 4: Implement lifecycle refresh**

  Tambahkan observer yang dapat diuji dan hanya hidup saat provider digunakan. `refresh()` harus fail-closed, mencegah request paralel, dan berhenti saat dispose atau background.

- [x] **Step 5: Preserve branch switch semantics**

  Jangan menambah syarat `canManage` pada switch. Setelah RPC sukses, muat profil, naikkan `authEpoch`, dan biarkan provider scoped toko dibangun ulang.

- [x] **Step 6: Verify green**

  Run: `dart format` pada semua file Dart Task 4.

  Run: `flutter test test/providers/rbac_refresh_test.dart test/providers/branch_provider_test.dart test/features/branches/branch_management_screen_test.dart test/widgets/branch_navigation_test.dart`

  Expected: seluruh test lulus.

### Task 5: Dashboard and Product Controls

**Files:**
- Modify: `lib/screens/dashboard/dashboard_screen.dart`
- Modify: `lib/screens/products/product_list_screen.dart`
- Modify: `lib/screens/products/product_form_screen.dart`
- Modify: `lib/providers/product_provider.dart` only if payload diff belongs in the provider
- Create: `test/screens/dashboard/dashboard_permission_test.dart`
- Create: `test/screens/products/product_permission_test.dart`
- Modify: `test/screens/products/product_form_navigation_test.dart`

**Interfaces:**
- Consumes: navigation catalog permission predicates, `products.manage`, `products.price.edit`, dan `inventory.adjust`.
- Produces: role-aware dashboard shortcuts, product CTA gates, read-only existing price, dan update payload tanpa harga yang tidak berubah.

- [x] **Step 1: Write failing dashboard tests**

  Assert pintasan setiap role sesuai spec dan empty-state `Tambah produk` hanya tampil bagi O/M/G.

- [x] **Step 2: Write failing product tests**

  Uji create/edit route, tombol tambah, save, koreksi stok, field harga produk baru, field harga existing read-only untuk Gudang, payload tanpa `price`, serta tombol hapus tersembunyi dari Gudang.

- [x] **Step 3: Run targeted tests and verify red**

  Run: `flutter test test/screens/dashboard/dashboard_permission_test.dart test/screens/products/product_permission_test.dart test/screens/products/product_form_navigation_test.dart`

  Expected: FAIL pada CTA dan harga existing Gudang.

- [x] **Step 4: Implement minimal permission gates**

  Pertahankan katalog produk untuk semua role. Gunakan copy penjelasan kemampuan, bukan nama role, pada harga read-only. Build payload update dari field yang berubah.

- [x] **Step 5: Verify green**

  Run: `dart format` pada semua file Dart Task 5.

  Run: `flutter test test/screens/dashboard/dashboard_permission_test.dart test/screens/products/product_permission_test.dart test/screens/products/product_form_navigation_test.dart`

  Expected: seluruh test lulus.

### Task 6: POS and Transaction Controls

**Files:**
- Modify: `lib/screens/pos/cart_screen.dart`
- Modify: `lib/screens/dashboard/widgets/transaction_detail_sheet.dart`
- Modify: `lib/screens/dashboard/all_transactions_screen.dart`
- Create: `test/screens/pos/cart_permission_test.dart`
- Create: `test/screens/transaction_detail_permission_test.dart`
- Modify: `test/screens/all_transactions_screen_test.dart`

**Interfaces:**
- Consumes: `pos.sell`, `pos.discount`, `pos.void`, `reports.view`, dan kepemilikan transaksi yang sudah disaring server.
- Produces: gate cart, reset diskon ketika izin hilang, void hanya untuk yang berhak, dan cetak ulang hanya pada transaksi yang dapat dilihat.

- [x] **Step 1: Write failing cart tests**

  Uji diskon dan Bebas Pajak hanya ada dengan `pos.discount`. Mulai dengan diskon aktif, cabut izin, lalu assert amount menjadi nol dan tax exemption menjadi false sebelum checkout.

- [x] **Step 2: Write failing transaction action tests**

  Uji Batalkan memerlukan `pos.void` dan PIN, Cetak Ulang tetap tersedia pada transaksi yang terlihat, serta Gudang/Staf tidak dapat membuka riwayat.

- [x] **Step 3: Run targeted tests and verify red**

  Run: `flutter test test/screens/pos/cart_permission_test.dart test/screens/transaction_detail_permission_test.dart test/screens/all_transactions_screen_test.dart`

  Expected: FAIL karena kontrol masih tampil tanpa gate granular.

- [x] **Step 4: Implement gates close to each action**

  Jangan memindahkan keputusan server ke klien. Hanya sembunyikan atau nonaktifkan jalan yang diketahui tidak sah dan reset state diskon lama saat izin hilang.

- [x] **Step 5: Verify green and canonical receipt regression**

  Run: `dart format` pada semua file Dart Task 6.

  Run: `flutter test test/screens/pos/cart_permission_test.dart test/screens/transaction_detail_permission_test.dart test/screens/all_transactions_screen_test.dart test/screens/pos/cart_canonical_receipt_test.dart test/screens/pos/cart_saved_order_commit_test.dart`

  Expected: seluruh test lulus.

### Task 7: Rekap Kas, Attendance, and Team Controls

**Files:**
- Modify: `lib/features/rekap_kas/screens/rekap_kas_screen.dart`
- Modify: `lib/features/rekap_kas/screens/manage_categories_screen.dart`
- Modify: expense form or list widgets identified during implementation
- Modify: `lib/features/attendance/screens/attendance_screen.dart`
- Modify: `lib/features/attendance/screens/manage_employees_screen.dart`
- Modify: `lib/features/attendance/widgets/edit_employee_sheet.dart`
- Modify: `lib/features/rbac/screens/manage_access_screen.dart`
- Create: `test/features/rekap_kas/rekap_kas_permission_test.dart`
- Create: `test/features/attendance/attendance_permission_test.dart`
- Create: `test/features/rbac/manage_access_permission_test.dart`

**Interfaces:**
- Consumes: `expenses.record`, `expenses.manage`, `reports.view`, `attendance.clock`, `attendance.report`, `attendance.manage`, `staff.manage`, dan current role dari `StoreAccess`.
- Produces: Rekap Kas dua mode, gate karyawan lama, dan target predicate D-08 untuk Kelola Akses.

- [x] **Step 1: Write failing Rekap Kas tests**

  Fake `dailySummaryProvider` agar melempar error `42501` untuk Kasir. Assert error itu tidak muncul karena mode ringkas tidak mengamati provider tersebut. Fake `RekapKasRepository.getExpensesByDate` dengan data milik Kasir hari ini, lalu assert judul â€œPengeluaran Saya Hari Iniâ€, tombol Catat Pengeluaran, dan daftar itu tampil. Assert total penjualan, kartu ringkasan, sumber agregat, pemilih tanggal, Riwayat, Kelola Kategori, Hapus, dan swipe-delete tidak ada. Tambahkan test Owner dan Manajer tetap memakai layar penuh dari `dailySummaryProvider`.

- [x] **Step 2: Write failing attendance tests**

  Uji clock, Rekap Harian, rute Kelola Karyawan, FAB, empty-state CTA, set cabang, ubah status, dan reset PIN berdasarkan izin granular.

- [x] **Step 3: Write failing D-08 tests**

  Assert Owner dapat menarget Manager/Kasir/Gudang/Staf, sedangkan Manager hanya Kasir/Gudang/Staf. Owner, Manager, diri sendiri, dan anggota nonaktif yang tidak boleh diedit tidak memiliki menu aksi dan menampilkan alasan.

- [x] **Step 4: Run targeted tests and verify red**

  Run: `flutter test test/features/rekap_kas/rekap_kas_permission_test.dart test/features/attendance/attendance_permission_test.dart test/features/rbac/manage_access_permission_test.dart`

  Expected: FAIL pada kontrol Rekap Kas, FAB karyawan, dan target Manager.

- [x] **Step 5: Implement granular gates**

  Pilih mode sebelum provider data diamati. Mode penuh mengamati `dailySummaryProvider`; mode ringkas hanya mengamati provider pengeluaran hari ini yang memanggil `getExpensesByDate`. Jangan membuat layar tim baru. Ganti copy hard-coded role dengan penjelasan kemampuan dan pertahankan error server bila race terjadi.

- [x] **Step 6: Verify green**

  Run: `dart format` pada semua file Dart Task 7.

  Run: `flutter test test/features/rekap_kas/rekap_kas_permission_test.dart test/features/attendance/attendance_permission_test.dart test/features/rbac/manage_access_permission_test.dart`

  Expected: seluruh test lulus.

### Task 8: Settings and Register Read-Only Behavior

**Files:**
- Modify: `lib/screens/settings/settings_screen.dart`
- Modify: `lib/features/registers/screens/register_management_screen.dart`
- Modify: `lib/providers/register_provider.dart`
- Modify: `test/features/registers/register_navigation_test.dart`
- Modify: `test/features/registers/register_management_screen_test.dart`
- Modify: `test/providers/register_provider_test.dart`
- Create: `test/screens/settings/settings_permission_test.dart`

**Interfaces:**
- Consumes: `store.settings`, `store.tax`, `pos.sell`, `shift.manage`, dan `staff.manage`.
- Produces: section Settings yang disaring per izin, register Manajer read-only, dan mutasi register berbasis permission bukan role string.

- [x] **Step 1: Write failing Settings matrix tests**

  Untuk lima role, assert bagian yang terlihat sesuai tabel spec. Bagian tanpa hak tidak boleh tampil sebagai daftar gembok. Akun, PIN sendiri, dan Keluar selalu tersedia.

- [x] **Step 2: Write failing register permission tests**

  Uji O melihat dan mutasi, M melihat tanpa aksi mutasi, dan K/G/S tidak melihat entry atau route. Provider mutation menolak bila `store.settings` tidak ada tanpa cek `role == owner`.

- [x] **Step 3: Run targeted tests and verify red**

  Run: `flutter test test/screens/settings/settings_permission_test.dart test/features/registers/register_navigation_test.dart test/features/registers/register_management_screen_test.dart test/providers/register_provider_test.dart`

  Expected: FAIL karena Settings masih menampilkan bagian luas dan register memakai cek role.

- [x] **Step 4: Implement section filtering and read-only copy**

  Gunakan izin runtime. Copy Manajer menjelaskan bahwa perubahan memerlukan izin pengaturan toko, bukan menyebut hanya Owner.

- [x] **Step 5: Verify green**

  Run: `dart format` pada semua file Dart Task 8.

  Run: `flutter test test/screens/settings/settings_permission_test.dart test/features/registers/register_navigation_test.dart test/features/registers/register_management_screen_test.dart test/providers/register_provider_test.dart`

  Expected: seluruh test lulus.

### Task 9: Purchasing, Opname, Shift, Reports, and Remaining Actions

**Files:**
- Modify: `lib/features/purchasing/screens/purchase_list_screen.dart`
- Modify: `lib/features/purchasing/screens/purchase_detail_screen.dart`
- Modify: `lib/features/stock_opname/screens/stock_opname_list_screen.dart`
- Modify: `lib/features/stock_opname/screens/stock_opname_detail_screen.dart`
- Modify: `lib/features/stock_opname/screens/stock_opname_review_screen.dart`
- Modify: `lib/features/cash_shift/screens/cash_shift_screen.dart`
- Modify: `lib/features/cash_shift/screens/shift_close_flow_sheet.dart` only if the entry action lacks a gate
- Modify: `lib/screens/reports/report_screen.dart`
- Create: `test/features/purchasing/purchasing_permission_test.dart`
- Create: `test/features/stock_opname/stock_opname_permission_test.dart`
- Modify: `test/features/cash_shift/cash_shift_screen_test.dart`
- Modify: `test/features/cash_shift/shift_close_flow_test.dart`

**Interfaces:**
- Consumes: purchasing, opname, shift, inventory, dan report permissions.
- Produces: granular action visibility matching route policy without duplicating server validation.

- [x] **Step 1: Write failing domain action tests**

  Uji Faktur Baru, supplier, edit/batal, penerimaan, reversal, Sesi Baru, hitung, review, approve, post, exception, Buka Shift, Tutup sendiri, kas movement, Tutup paksa dengan PIN dan alasan, serta akses laporan.

- [x] **Step 2: Run targeted tests and verify red**

  Run: `flutter test test/features/purchasing/purchasing_permission_test.dart test/features/stock_opname/stock_opname_permission_test.dart test/features/cash_shift/cash_shift_screen_test.dart test/features/cash_shift/shift_close_flow_test.dart`

  Expected: FAIL pada aksi yang saat ini belum memakai gate granular.

- [x] **Step 3: Implement only missing gates**

  Pertahankan gate yang sudah benar. Jangan refactor domain yang tidak diperlukan. Pesan blocked harus menyebut izin atau prasyarat tindakan, bukan hanya role.

- [x] **Step 4: Verify green**

  Run: `dart format` pada semua file Dart Task 9.

  Run: `flutter test test/features/purchasing/purchasing_permission_test.dart test/features/stock_opname/stock_opname_permission_test.dart test/features/cash_shift/cash_shift_screen_test.dart test/features/cash_shift/shift_close_flow_test.dart`

  Expected: seluruh test lulus.

### Task 10: Responsive, Accessibility, Documentation, and Full Gates

**Files:**
- Create: `test/layout/pk04b_permission_layout_test.dart`
- Modify: `docs/PK04B_DESIGN.md`
- Modify: `docs/QUALITY.md`
- Modify: `docs/plan_n_tasks.md`
- Modify: `docs/PRODUCT_BLUEPRINT.md` only where PK-04b status or enforcement markers must change
- Verify: all Flutter files touched by Tasks 1 through 9

**Interfaces:**
- Consumes: all completed PK-04b behavior.
- Produces: measured layout evidence, final local gate evidence, and review-ready documentation.

- [x] **Step 1: Write and run failing layout tests before layout fixes**

  Cover drawer, rail, permission error, Settings filtered sections, product price read-only, Rekap Kas controls, dan team action reasons at 360 x 800 and 1280 x 800 with text scale 1.0 and 2.0. Use `_expectNoOverflow` style assertions and never swallow Flutter exceptions.

  Run: `flutter test test/layout/pk04b_permission_layout_test.dart`

  Expected: any real overflow or unreachable control fails the test. If the test is green immediately, record that no production layout fix is required rather than changing code without evidence.

- [x] **Step 2: Fix only evidenced layout or accessibility failures**

  Preserve existing hierarchy. Ensure 44 x 44 targets, visible labels, text reflow, keyboard-safe dialogs, and explicit loading/error/denied copy.

- [x] **Step 3: Run all targeted PK-04b tests**

  Run every test file added or changed in Tasks 1 through 10.

  Expected: all pass with zero uncaught framework exceptions.

- [x] **Step 4: Format and analyze**

  Run `dart format` only on touched Dart files.

  Run: `flutter analyze`

  Expected: 0 issues.

- [x] **Step 5: Run the complete Flutter suite**

  Run: `flutter test`

  Expected: all tests pass. Report the exact final count from output.

- [x] **Step 6: Run unchanged database regression gates**

  Run: `npm --prefix supabase/tests install --ignore-scripts`

  Run: `npm --prefix supabase/tests test`

  Run: `npm --prefix supabase/tests run build:fresh`

  Run: `npm --prefix supabase/tests run smoke:fresh`

  Expected: PGlite remains 358/358, fresh build and smoke pass, and no migration changes exist.

- [x] **Step 7: Build the debug APK**

  Run: `flutter build apk --debug`

  Expected: exit code 0.

- [x] **Step 8: Run source and scope checks**

  Run: `git diff --check`

  Run: `git status --short --untracked-files=all`

  Confirm no changes under `supabase/migrations/`, `graphify-out/`, or `.agents/`, and no user changes were reverted or overwritten.

- [x] **Step 9: Update documentation from fresh evidence**

  Mark PK-04b.T1 through T4 only if their tests and gates passed. Record exact Flutter, PGlite, fresh build, smoke, and APK results. Keep limitations explicit: no hosted run, device test, UAT, or production-ready claim.

- [x] **Step 10: Run final review gates**

  Apply `verification-before-completion`, `requesting-code-review`, and the antislop Delivery Gate. For Flutter, record code-inspection and widget-test evidence for each changed control. Do not claim physical click-through or device behavior.

  Done: fresh-context review found 3 major + 5 minor issues; all were fixed
  test-first (each proven RED by temporarily reverting the production fix, then
  restored). Details and per-mutation evidence are in
  `.superpowers/sdd/2026-11-17-pk04b-flutter-access-gates/progress.md` under
  Task 11. Final local gates: `flutter analyze` 0 issues, `flutter test`
  846/846, PK-04b scope 357/357 on 25 files, `test:pglite` 358/358,
  `build:fresh` PASS, `smoke:fresh` PASS, `flutter build apk --debug` exit 0,
  `git diff --check` exit 0, and no changes under `supabase/migrations/`,
  `graphify-out/`, or `.agents/`. Still no device test, hosted JWT/RLS run,
  UAT, or production-ready claim.

## Self-Review

- Spec coverage: Tasks 1 and 2 cover all routes and fail-closed states; Task 3 covers navigation parity; Task 4 covers branch and refresh; Tasks 5 through 9 cover controls; Task 10 covers layout, docs, and gates.
- Step scan: each production change follows a failing targeted test. Existing behavior that already passes is retained without speculative refactor.
- Type consistency: Task 1 produces route primitives used by Tasks 2 and 3. Task 3 produces navigation primitives used by Dashboard and shell rendering.
- Review Focus: all five risks have an explicit owning test task.
- Proportion: the plan splits by independently testable behavior and avoids implementation bodies.
- User constraints: no commits, no push, no hosted access, no migration, no new Karyawan screen, and no changes to `graphify-out/` or `.agents/`.
