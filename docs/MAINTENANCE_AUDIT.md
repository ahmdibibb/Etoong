# Laporan Audit — FASE 1 (Read-Only)

> Repo: `D:\Etoong` · Branch `master` · HEAD `51187fe` (2026-10-30)
> Acuan: `maintenance..md` — FASE 1 (Audit Total)
> Status: **FASE 1 selesai. Tidak ada satu baris kode produksi yang diubah.**
> Tanggal audit: 2026-10-30

---

## 📋 RINGKASAN EKSEKUTIF

Codebase ini jauh lebih sehat daripada yang tersirat dari ukurannya: **0 import tak terpakai, 0 file yatim, 0 TODO/FIXME, 0 blok kode comment-out, 0 pemakaian `StateProvider`/`StateNotifier`, 0 query Supabase yang dipanggil langsung dari widget, 0 N+1 query, dan 103 test lulus.** Semua akses database sudah berada di layer service/repository, dan 10 RPC yang dipanggil Flutter semuanya punya definisi SQL yang cocok.

Namun **build saat ini rusak**: `flutter analyze` menghasilkan 4 error di `dashboard_screen.dart` karena file `widgets/stitch_weekly_chart_card.dart` tidak ada di repo maupun di riwayat git. Ini satu-satunya hal yang mencegah aplikasi dikompilasi dan harus diperbaiki lebih dulu, sebelum item apa pun yang lain.

Masalah struktural terbesar bukan kerapian, melainkan **kepemilikan state**: `settingsProvider` menyimpan seluruh preferensi dalam satu objek dan ditonton penuh oleh 15 file tanpa satu pun `.select()`, sehingga setiap perubahan kecil me-rebuild layar yang tidak berkepentingan. Ditambah 36 method `build()` di atas 100 baris (terbesar 775 baris di `cart_screen.dart`), biaya rebuild menjadi masalah utama performa.

Area keamanan yang perlu segera diputuskan: **URL dan anon key Supabase nyata tertulis sebagai `defaultValue` di `lib/config/supabase_config.dart` yang ter-track git**, sehingga indirection `.env` yang didokumentasikan di README jadi tidak efektif. Selain itu `_invalidateAllData()` di `AuthNotifier` memakai daftar manual yang **melewatkan 3 provider berisi data** (sesi stock opname, ringkasan hari ini, absensi harian) dan 9 provider filter — di perangkat kasir yang dipakai bergantian, data milik akun sebelumnya masih tampil setelah logout.

Kualitas kode sudah baik: tidak ada duplikasi logika provider, semua model punya `fromJson` yang dipakai konsisten, dan `rekap_kas_repository`/`attendance_repository` sudah memakai pola `try/catch → AppLogger → rethrow` yang benar. Yang belum konsisten adalah 4 service lain (`transaction`, `product`, `stock_opname`, `store`) yang tidak punya logging sama sekali.

Total item yang perlu ditindaklanjuti: **6 kritis, 14 dead code, 20 refactor, 7 rencana split, 10 optimasi performa, 9 item perlu review manual (58 item)**. Test coverage adalah titik terlemah: hanya 2 dari 20 Notifier punya test, dan 0 dari 13 service/repository.

---

## 🔬 METODE & BUKTI PENGUKURAN

Semua angka di bawah ini dihasilkan dari perintah yang benar-benar dijalankan pada HEAD `51187fe`.

| Pengukuran | Perintah | Hasil |
|---|---|---|
| Inventaris kode | `find lib -name "*.dart"` | **112 file / 34.435 baris** |
| Inventaris test | `find test -name "*.dart"` | **12 file / 1.510 baris** |
| Analisa statis | `flutter analyze` (baseline `flutter_lints`) | **4 error, 0 warning, 0 info** |
| Test suite | `bash tool/test.sh` | **103 test lulus** |
| File > 400 baris | `wc -l` + filter | **27 file** |
| `build()` > 100 baris | parser brace (node) | **36 method** |
| Provider | grep `final *Provider` | **51 provider (37 top-level + 14 multi-line), 20 class Notifier** |
| Route | `lib/config/app_router.dart` | **23 route, 1 redirect guard global** |
| RPC dipanggil | grep `.rpc(` | **10 fungsi berbeda, semuanya ada di SQL** |
| Realtime subscription | grep `.stream(`/`.subscribe(`/`onAuthStateChange` | **1 (auth) , dibersihkan via `ref.onDispose`** |
| `.select()` Riverpod | grep `ref.watch(...select(` | **0** |
| `autoDispose` | grep | **4 dari 51 provider** |
| `ref.onDispose` | grep | **1** |
| Peluang `const` | lint sementara (lihat catatan) | **37 (32 constructor, 4 literal, 1 declaration)** |
| Import tak terpakai | analyzer `unused_import` | **0** |
| File yatim | reverse-import per file | **0** (hanya `main.dart`, memang entry point) |
| TODO/FIXME/HACK | grep | **0** |
| Blok comment-out | grep heuristik | **0** |
| `StateProvider`/`StateNotifier` | grep | **0** (`authStateProvider` adalah `StreamProvider`, bukan `StateProvider`) |
| `GoogleFonts.inter(` inline | grep | **290 panggilan di 31 file** |

Catatan metode: untuk menghitung peluang `const` dan `use_build_context_synchronously`, `analysis_options.yaml` dipinjam sementara (menambah 7 lint), lalu **dipulihkan byte-per-byte** — `git diff analysis_options.yaml` kosong setelah pemulihan. Tidak ada file lain yang disentuh.

---

## 🔴 TABEL 1 — ITEM KRITIS (Harus Diperbaiki)

| # | File | Lokasi Spesifik | Kategori | Masalah | Dampak Jika Dibiarkan | Confidence |
|---|------|-----------------|----------|---------|----------------------|------------|
| 1 | `lib/screens/dashboard/dashboard_screen.dart` | baris 25 (import) & 108 (`StitchWeeklyChartCard()` di dalam `const` Column) | Crash Risk | File `widgets/stitch_weekly_chart_card.dart` tidak ada di working tree **dan tidak pernah ada di riwayat git**. Import mengarah ke file hantu → 4 error analyzer (`uri_does_not_exist`, `invalid_constant`, `undefined_method`, `non_constant_list_element`). | Aplikasi **tidak bisa di-build/dijalankan sama sekali** (`flutter run`, `flutter build apk` gagal). Ini memblokir semua pekerjaan lain. | 100% |
| 2 | `lib/config/supabase_config.dart` | baris 7 dan 14 (`defaultValue:` pada `String.fromEnvironment`) | Security | URL proyek (`https://okuvxjxstvafytlpczpe.supabase.co`) dan **anon key JWT lengkap** ditulis sebagai fallback yang ter-track git. README menginstruksikan pakai `.env`, tetapi fallback membuat `.env` tidak wajib. | Kredensial proyek ikut ke setiap clone/fork repo. Anon key memang dirancang publik dan RLS yang melindungi, tetapi keamanan jadi **sepenuhnya bergantung pada RLS** — satu tabel tanpa policy = data toko terbuka. Rotasi key harus ubah kode, bukan config. | 95% |
| 3 | `lib/providers/auth_provider.dart` | baris 52–70 (`_invalidateAllData`) | Auth Bug / Data Loss Risk | Daftar invalidasi ditulis manual dan **melewatkan** `stockOpnameSessionsProvider`, `todaySummaryProvider`, `dailyAttendanceProvider` (provider berisi data) + 9 provider state filter (`reportFilter`, `transactionFilter`, `ticketDiscount`, `selectedDate`, `rekapDate`, `posCategory`, `catalogCategory`, `posSearchQuery`, `stockOpnameFilter/SearchQuery`). Komentar di kode sendiri mengakui kerapuhan ini. | Di tablet kasir yang dipakai bergantian: setelah logout, daftar sesi stock opname dan ringkasan kas hari ini **milik akun sebelumnya masih tampil** ke akun berikutnya. Filter yang terbawa juga membuat data tampak "hilang" padahal hanya tersaring. | 90% |
| 4 | `lib/services/transaction_service.dart` | baris 89–118 (`fetchTransactions`) | N+1 Query / Data Loss Risk | Query memakai `select('*, transaction_items(*)')` **tanpa `.limit()`**. Dipanggil `reportDataProvider` untuk rentang **`ReportPeriod.custom`** yang rentangnya bebas dipilih user (bisa 1 tahun). Juga tanpa paginasi. | Pada toko dengan ribuan transaksi/bulan, satu kali buka laporan bisa menarik puluhan ribu baris + seluruh item-nya ke memori tablet → UI freeze/jank panjang, berpotensi OOM. | 90% |
| 5 | `lib/services/transaction_service.dart` | baris 115–140 (`getTodayStats`) | N+1 Query | Mengunduh **semua** baris transaksi hari ini (hanya 2 kolom) lalu menjumlahkan dengan `fold()` di Dart. Agregasi yang sama sebenarnya sudah tersedia di DB (`get_daily_summaries`). | Setiap kali dashboard dibuka: transfer data + parsing + iterasi O(n) di UI thread. Semakin sukses toko, semakin lambat dashboard. | 90% |
| 6 | `lib/services/transaction_service.dart` | baris 57 (`voidTransaction`) — dipanggil 0 kali | Crash Risk (fitur mati) | RPC `void_transaction` ada di database dan di-grant `authenticated`, tetapi **tidak ada satu pun UI yang memanggilnya**. Fitur pembatalan transaksi tidak bisa dijangkau kasir. | Bila ada transaksi salah input, kasir tidak punya jalan koreksi dari aplikasi; satu-satunya jalan adalah SQL manual di dashboard Supabase — berisiko salah hapus dan tidak terlacak. | 85% |

> Item #6 masuk kritis karena implikasinya operasional (koreksi transaksi), bukan karena bug. Bila fitur void memang sengaja ditaruh di backlog, pindahkan ke Tabel 6.

---

## 🟡 TABEL 2 — DEAD CODE & CLEANUP (confidence ≥ 90%)

| # | File | Item | Tipe | Alasan Tidak Terpakai | Confidence | Approved? |
|---|------|------|------|----------------------|------------|-----------|
| 1 | `lib/services/transaction_service.dart:65` | `fetchTransactionById(String id)` | Function | 0 pemanggil di `lib` maupun `test`. Satu-satunya kemunculan adalah baris definisinya. | 95% | ☐ |
| 2 | `lib/services/receipt_service.dart:56` | `ReceiptService.printReceipt(...)` | Function | 0 pemanggil. Pencetakan nyata dilakukan langsung oleh `ReceiptPdfPrinter.printPdf` / `ReceiptBluetoothPrinter`, yang dipanggil dari dialog pratinjau. | 95% | ☐ |
| 3 | `lib/features/attendance/repositories/attendance_repository.dart:208` | `getEmployeeHistory(...)` | Function | 0 pemanggil. Riwayat absensi di layar memakai query lain di provider yang sama. | 95% | ☐ |
| 4 | `lib/features/attendance/widgets/pin_keypad.dart:110` | `resetPin()` | Function | 0 pemanggil; tidak ada `GlobalKey<PinKeypadState>` di repo, jadi tidak mungkin dipanggil dari luar. State PIN sudah di-reset lewat `onPinSubmitted` + `setState` internal. | 90% | ☐ |
| 5 | `lib/providers/cart_provider.dart:67` | `CartNotifier.getQuantity(String)` | Function | 0 pemanggil; `cartItemCountProvider` dan `CartItem` yang dipakai UI. | 90% | ☐ |
| 6 | `lib/providers/cart_provider.dart:63` | `CartNotifier.removeProduct(Product)` | Function | 0 pemanggil; `cart_screen.dart` menghapus item lewat `updateQuantity(0)`. | 90% | ☐ |
| 7 | `lib/providers/settings_provider.dart:565` | `SettingsNotifier.updateTax(bool, String, double)` | Function | 0 pemanggil; layar pajak memakai `updateTaxAndFees` / `updateStore`. | 90% | ☐ |
| 8 | `lib/providers/settings_provider.dart:571` | `SettingsNotifier.updateTaxAndFees({...})` | Function | 0 pemanggil (0 di `lib`, 0 di `test`). | 90% | ☐ |
| 9 | `lib/providers/settings_provider.dart:603` | `SettingsNotifier.updateReceiptType(String)` | Function | 0 pemanggil; tipe struk diubah via `updateReceiptSettings`. | 90% | ☐ |
| 10 | `lib/services/stock_opname_service.dart:174` | `updateSessionNotes(...)` | Function | 0 pemanggil; catatan sesi ditulis saat start/finalize. | 90% | ☐ |
| 11 | `lib/config/app_constants.dart:45` | `PaymentMethods.toUiLabel(String)` | Konstanta/Function | 0 pemanggil. Sebaliknya ada **18 literal `'Tunai'`/`'Cash'` hardcoded di 7 file** (lihat Tabel 3 #7) — jadi bukan hanya mati, tapi juga tidak dipakai di tempat yang seharusnya. | 90% | ☐ |
| 12 | `lib/utils/currency_formatter.dart:10` | `formatCurrencyShort(int)` | Function | Dipakai **hanya oleh test** (`test/utils/currency_formatter_test.dart`, 4 assertion). 0 pemakaian di kode produksi. | 95% | ☐ |
| 13 | `lib/utils/date_range.dart:25` | `DateRange.todayJakarta()` | Function | Dipakai **hanya oleh test** (2 tempat). Kode produksi memakai `DateRange.startOfDay(DateRange.nowJakarta())`. | 95% | ☐ |

> Tidak ada item tipe `File`, `Import`, atau `Dependency` di tabel ini — ketiganya sudah bersih (0 file yatim, analyzer 0 `unused_import`, semua dependency `pubspec.yaml` benar-benar di-import). Lebih baik tidak ada item daripada item yang dipaksakan.

---

## 🟡 TABEL 3 — REFACTOR & PERBAIKAN KODE

| # | File | Lokasi Spesifik | Masalah | Perbaikan yang Direkomendasikan | Effort | Priority | Approved? |
|---|------|-----------------|---------|--------------------------------|--------|----------|-----------|
| 1 | `lib/screens/dashboard/dashboard_screen.dart` | 25, 108 | Import ke file yang tidak ada (Tabel 1 #1) | Pilih satu: (a) buat `stitch_weekly_chart_card.dart` mengikuti pola 6 saudaranya (`ConsumerWidget`, `AppColors.stitch*`, `dailySalesProvider`), atau (b) hapus import + pemakaian dan pakai `RevenueChartSection` yang sudah ada. | S | High | ☐ |
| 2 | `lib/config/supabase_config.dart` | 7, 14 | Kredensial hardcoded | Hapus `defaultValue`, biarkan `String.fromEnvironment` kosong, andalkan `StateError` yang sudah ada di `initialize()`. | S | High | ☐ |
| 3 | `lib/providers/auth_provider.dart` | 52–70 | Daftar invalidasi manual, mudah tertinggal | Ganti dengan `authEpochProvider` (int yang naik saat login/logout) yang di-`watch` oleh provider data, sehingga invalidasi otomatis dan tidak bisa lupa. | M | High | ☐ |
| 4 | `lib/services/transaction_service.dart` | 89–118 | Tanpa `.limit()`, `select('*')` | Tambah `.limit(500)` + ganti `select('*')` ke kolom spesifik; untuk laporan tanpa item, tambahkan method tanpa join. | S | High | ☐ |
| 5 | `lib/services/transaction_service.dart` | 144–175 | Ambil ≤5000 baris lalu agregasi di Dart | Pakai RPC `get_daily_summaries(p_days)` yang **sudah ada** di `complete_fresh_setup.sql:712`. | S | High | ☐ |
| 6 | `lib/services/product_service.dart` | 38, 49 | `.select()` tanpa kolom pada insert/update | Ganti ke `_selectColumns` yang sudah didefinisikan di file yang sama. | S | Low | ☐ |
| 7 | `lib/config/app_constants.dart` + 7 file | `transaction_detail_sheet.dart`, `transaction_tile.dart`, `receipt_bluetooth_printer.dart`, `receipt_pdf_printer.dart`, `receipt_preview.dart`, `report_pdf_service.dart` | 18 literal `'Tunai'`/`'Cash'` melewati `PaymentMethods`; `toUiLabel` justru mati | Pakai `PaymentMethods.isCash/isEdc/isTransfer` + `toUiLabel` yang sudah tersedia. | M | Med | ☐ |
| 8 | 31 file | `GoogleFonts.inter(` × 290 | `TextStyle` dibuat ulang di setiap rebuild; font diambil runtime | Definisikan `TextTheme` sekali di `AppTheme` (statis), lalu pakai `Theme.of(context).textTheme`. Sekaligus menghapus 290 panggilan. | L | Med | ☐ |
| 9 | 13 file | `DateFormat('HH:mm')` ×13, `'dd MMM yyyy'` ×5, `'dd MMM yyyy, HH:mm'` ×7, dll | Format tanggal ditulis ulang di banyak tempat | Buat `lib/utils/date_format.dart` berisi konstanta `DateFormat` yang sudah di-`static final`. | S | Low | ☐ |
| 10 | `lib/services/stock_opname_service.dart`, `transaction_service.dart`, `product_service.dart`, `store_service.dart` | seluruh file | 4 service tanpa `try/catch`/logging, sementara 2 repository memakai `try/catch → AppLogger → rethrow`. Pola error tidak konsisten. | Samakan ke pola repository (log + rethrow). Tidak mengubah behaviour karena error tetap naik. | M | Med | ☐ |
| 11 | `lib/providers/stock_opname_provider.dart` | 8 method (`updatePhysicalCount`, `finalize`, dll) | Notifier mengembalikan `String?` berisi pesan error, sementara provider lain memakai `AsyncValue.error`. (`return e.toString()` muncul 8×.) | Biarkan API (jangan rename), tapi tambahkan `AppLogger` + dokumentasikan bahwa `String?` adalah kontrak; jangan diubah ke `throw` tanpa persetujuan. | S | Low | ☐ |
| 12 | 15 file | `ref.watch(settingsProvider)` penuh | Tidak ada `.select()` di seluruh codebase (0 kejadian) | Ganti ke `ref.watch(settingsProvider.select((s) => s.field))` minimal di layar yang hanya butuh 1–3 field. | M | High | ☐ |
| 13 | `lib/providers/report_provider.dart` | 218–243 (`productSales`) dan 209 (`totalProductsSold`) | Getter menghitung agregasi O(n·m) setiap dipanggil; dipanggil di 2 widget build + 2 tempat PDF | Hitung sekali saat `ReportData` dibuat (field `late final`), atau expose provider turunan. | S | High | ☐ |
| 14 | `lib/providers/product_provider.dart` | 71 (`productCountProvider`) | Query `count()` terpisah padahal daftar produk sudah dimuat | Turunkan dari `productsProvider` (`whenData((p) => p.length)`), atau hapus bila badge angka bisa memakai list. | S | Low | ☐ |
| 15 | `lib/providers/settings_provider.dart` | 1–676 | Satu Notifier memikul state UI + persistensi `SharedPreferences` + baca/tulis Supabase | Pisahkan store lokal ke class `SettingsLocalStore` (tetap di file terpisah), Notifier tetap API-nya. | M | Med | ☐ |
| 16 | `lib/screens/dashboard/` | `stats_section.dart`, `revenue_chart_section.dart`, `recent_transactions_section.dart` vs 6 file `stitch_*` | Dua desain dashboard hidup berdampingan (ponsel vs tablet) dengan data yang sama, di-maintain terpisah | Satukan lewat satu set widget dengan parameter layout, atau minimal dokumentasikan pasangan ponsel↔tablet di README modul. | L | Med | ☐ |
| 17 | `lib/providers/saved_order_provider.dart` | 49–100 | Seluruh order tersimpan diserialisasi ke `SharedPreferences` tanpa batas jumlah | Tambahkan batas (mis. 20 order terakhir) saat menyimpan. Perlu keputusan karena mengubah perilaku retensi. | S | Low | ☐ |
| 18 | `lib/main.dart` | 17–20 | `FlutterError.onError` hanya `debugPrint`; error produksi tidak terlihat | Tanpa dependency baru: tulis ke `AppLogger.error` (sudah ada) dan tampilkan banner, atau terima sebagai known limitation. | S | Low | ☐ |
| 19 | `lib/services/receipt_service.dart` | seluruh file | Setelah `printReceipt` dihapus (Tabel 2 #2), file ini menjadi façade tipis yang hanya meneruskan ke `ReceiptPreview` | Pertimbangkan menggabungkan ke `ReceiptPreview` — **atau** biarkan sebagai layer API yang stabil. Perlu keputusan, jangan dieksekusi tanpa approval. | S | Low | ☐ |
| 20 | `supabase/` | `complete_fresh_setup.sql`, `migrations/`, `archive/migration_atomic_transaction.sql` | Definisi `create_transaction_with_items` ada di 3 tempat dengan versi berbeda | Tetapkan satu source of truth (file migrasi terbaru) dan tandai yang lain arsip. Tidak menyentuh kode Dart. | M | Med | ☐ |

---

## 🟡 TABEL 4 — FILE BESAR — RENCANA SPLIT

| # | File | Baris Saat Ini | Target File Hasil Split | Target Baris | Urutan Aman | Approved? |
|---|------|----------------|------------------------|--------------|-------------|-----------|
| 1 | `lib/services/receipt/receipt_preview.dart` | 1529 | lihat rincian di bawah | induk < 150 | Step 1: `receipt_sample_data.dart` (data contoh) → Step 2: `receipt_paper_shell.dart` (bingkai kertas + action bar) → Step 3: tiga view struk → Step 4: induk jadi orchestrator | ☐ |
| 2 | `lib/screens/pos/cart_screen.dart` | 1914 | `pos/widgets/cart_*_section.dart` + `cart_controller.dart` | induk < 300 | Step 1: ekstrak `build()` 775 baris → 6 sub-widget murni (item list, ringkasan, metode bayar, tombol bayar, tab) → Step 2: pindahkan state pembayaran ke Notifier → Step 3: induk sisa shell + dialog | ☐ |
| 3 | `lib/screens/settings/tax_settings_screen.dart` | 1294 | `settings/widgets/tax_*_card.dart` + sheets | induk < 350 | Step 1: ekstrak kartu-kartu (fee card, tax card, service card) → Step 2: ekstrak sheet edit | ☐ |
| 4 | `lib/features/attendance/screens/attendance_screen.dart` | 1195 | `attendance/widgets/*` (sudah ada beberapa) | induk < 400 | Step 1: `_buildEmployeeGrid`, `_buildKpiOverview`, `_buildKpiTile`, filter chips → Step 2: `_AttendanceBottomSheet` ke file sendiri | ☐ |
| 5 | `lib/features/rekap_kas/screens/rekap_kas_screen.dart` | 1182 | `rekap_kas/widgets/summary_panel.dart`, `expense_panel.dart` | induk < 350 | Step 1: panel ringkasan + panel pengeluaran (masing-masing punya `_build*` sendiri) → Step 2: date nav bar | ☐ |
| 6 | `lib/screens/settings/sheets/receipt_display_edit_sheets.dart` | 752 | satu file per sheet (3 sheet ≈ 250 baris) | 3 file × < 260 | Step 1: lihat apakah ketiga sheet berbagi struktur → ekstrak field bersama → Step 2: pisah per sheet | ☐ |
| 7 | `lib/features/rekap_kas/screens/add_expense_screen.dart` | 680 | `add_expense_form.dart` + `expense_category_picker.dart` | induk < 300 | Step 1: picker kategori → Step 2: form fields | ☐ |

### Analisis mendalam — `receipt_preview.dart` (1529 baris)

**Tanggung jawab yang tercampur di satu file: 5.**

| # | Bagian | Baris | Isi | Sifat |
|---|--------|-------|-----|-------|
| A | `ReceiptPreview.showSampleReceiptDialog` | 44–260 (~217) | Membangun `Transaction`, `TransactionItem`, dan `SettingsState` contoh untuk 3 tipe struk | Data factory — **tidak butuh Flutter** |
| B | `ReceiptPreviewDialog.build` | 316–730 (**415**) | Bingkai kertas, badge status, tombol Cetak / Simpan PDF / Tutup, orkestrasi 3 view | UI + **I/O** (memanggil `ReceiptPdfPrinter.printPdf` dan bluetooth langsung dari `onPressed`) |
| C | `_buildDapurReceipt` | 731–975 (**245**) | Render tiket dapur | UI murni |
| D | `_buildTagihanReceipt` | 976–1251 (**276**) | Render tagihan | UI murni |
| E | `_buildPembayaranReceipt` | 1252–1529 (**278**) | Render struk pembayaran | UI murni |
| F | `_resolveCashier` + konstanta warna | 286–315 | Normalisasi nama kasir, palet warna | Utility |

**Rencana split, urut dari risiko terendah:**

| Step | File baru | Isi yang dipindah | Perkiraan baris | Risiko |
|---|---|---|---|---|
| 1 | `lib/services/receipt/receipt_sample_data.dart` | Bagian A — return `Transaction` + `SettingsState`, **pure Dart** (tanpa `package:flutter`) | ~220 | Sangat rendah — tidak menyentuh render |
| 2 | `lib/services/receipt/receipt_format_utils.dart` | Bagian F — `resolveCashier()`, format tanggal struk | ~40 | Sangat rendah |
| 3 | `lib/services/receipt/widgets/receipt_paper_shell.dart` | Bingkai kertas + daftar tombol aksi dari Bagian B (~150 baris pertama), memakai `receipt_widgets.dart` yang sudah ada (`SawtoothEdge`, `ThermalDashedDivider`, `CustomDashedDivider`) | ~170 | Rendah — tampilan harus identik, verifikasi visual |
| 4 | `receipt_dapur_view.dart` / `receipt_tagihan_view.dart` / `receipt_pembayaran_view.dart` | Bagian C, D, E | 245 / 276 / 278 | Rendah-sedang — satu per satu, cek tampilan tiap langkah |
| 5 | `receipt_print_actions.dart` | Pemanggilan `ReceiptPdfPrinter` + `ReceiptBluetoothPrinter` dari `onPressed` | ~60 | Sedang — titik sentuh I/O, butuh uji cetak manual |
| 6 | `receipt_preview.dart` (induk) | Hanya `ReceiptPreview` (API publik) + compose | ~120 | — |

Catatan: `receipt_widgets.dart` (331 baris) sudah menyediakan komponen kertas, jadi step 3–4 bisa langsung memakainya tanpa membuat komponen baru.

---

## 🟢 TABEL 5 — PERFORMA UI

| # | File | Widget/Method | Masalah Performa | Fix | Impact | Approved? |
|---|------|---------------|------------------|-----|--------|-----------|
| 1 | 15 file (termasuk `app_drawer.dart`, `app_nav_rail.dart`, `cart_screen.dart`, `settings_screen.dart`) | `ref.watch(settingsProvider)` | Menonton seluruh `SettingsState`; setiap perubahan satu field me-rebuild 15 widget | `select((s) => s.field)` | Tinggi — ini sumber utama rebuild berlebih | ☐ |
| 2 | `lib/screens/pos/cart_screen.dart:251` | `build()` **775 baris** | Seluruh layar dibangun ulang pada setiap perubahan qty; tidak ada sub-widget | Ekstrak jadi sub-widget `const` + `select()` | Tinggi | ☐ |
| 3 | `lib/screens/reports/widgets/report_top_products.dart:15` | `report.productSales` di dalam `build()` | Agregasi ulang semua item transaksi tiap rebuild (dan 3 tempat lain) | Hitung sekali di provider/`late final` | Tinggi | ☐ |
| 4 | 10 file | 37 peluang `const` (32 `prefer_const_constructors`, 4 `prefer_const_literals_to_create_immutables`, 1 `prefer_const_declarations`) | Widget `const`-able dibuat ulang tiap rebuild | Tambahkan `const` | Sedang | ☐ |
| 5 | 31 file | `GoogleFonts.inter(...)` × 290 | `TextStyle` dirakit ulang tiap rebuild + resolusi font runtime | `TextTheme` statis di `AppTheme` | Tinggi | ☐ |
| 6 | `lib/services/transaction_service.dart:115` | `getTodayStats()` | Unduh semua baris hari ini lalu `fold` di Dart | RPC agregat / `.count()` | Sedang | ☐ |
| 7 | `lib/services/transaction_service.dart:144` | `getDailySalesSummary()` | `.limit(5000)` + agregasi Dart untuk 7 hari | Pakai `get_daily_summaries(p_days)` | Sedang | ☐ |
| 8 | `attendance_screen.dart:245`, `daily_recap_screen.dart:191`, `rekap_kas_screen.dart:343/398/461`, `pos_screen.dart:252`, `app_drawer.dart:155`, `app_nav_rail.dart:111` | `ListView(` (8 tempat) vs `ListView.builder(` (5 tempat) | Daftar panjang dibangun sekaligus | Ubah ke `ListView.builder`; tambah `itemExtent`/`prototypeItem` (saat ini **0**) untuk item tinggi tetap | Sedang | ☐ |
| 9 | 28 tempat | `SingleChildScrollView` + `Column` berisi banyak item; 7 `shrinkWrap: true` | Semua anak dibangun & di-layout sekaligus | Ganti ke `CustomScrollView`/`ListView` bertingkat | Sedang | ☐ |
| 10 | 36 method | `build()` > 100 baris (teratas: 775, 493, 413, 408, 352, 351) | Sulit dioptimasi karena satu method memuat seluruh layar | Ekstrak sub-widget (lihat Tabel 4) | Sedang | ☐ |

---

## ⚪ TABEL 6 — PERLU REVIEW MANUAL (Confidence < 90%)

| # | File | Item | Kenapa Tidak Yakin | Yang Perlu Dicek Secara Manual |
|---|------|------|--------------------|-------------------------------|
| 1 | `lib/config/feature_flags.dart` | `isRekapKasEnabled = false` **dan** `isAbsensiEnabled = false` | Kedua modul (Rekap Kas 3 layar + Absensi 3 layar, ±2.400 baris kode) terkunci penuh: router redirect ke `/dashboard`, drawer menandai `isLocked`. Bisa jadi sengaja (menunggu migrasi DB dev) atau lupa dinyalakan. | Apakah memang masih dikunci untuk rilis? Jika ya — apakah kode mati ini mau dipertahankan? |
| 2 | `pubspec.yaml` | `dependency_overrides: archive: ^4.0.11` | Override tanpa komentar alasan; `archive` bukan dependency langsung proyek (dipakai `pdf`/`printing`). | Apakah masih diperlukan untuk resolusi versi? Cek `flutter pub deps` sebelum dihapus. |
| 3 | `lib/config/supabase_config.dart` | Fallback kredensial (Tabel 1 #2) | Mungkin sengaja agar developer bisa `flutter run` tanpa `.env`. | Keputusan: hapus fallback (aman) atau pertahankan untuk dev? |
| 4 | `supabase/` | 3 sumber definisi fungsi SQL (`archive/`, `complete_fresh_setup.sql`, `migrations/`) | Tidak bisa dipastikan mana yang benar-benar dipakai di project Supabase aktif. | Bandingkan isi `create_transaction_with_items` di ketiga file; tentukan source of truth. |
| 5 | root | File `.flutter` (78 B) dan `.flutter_tool_state` (22 B) | Bukan artefak standar Flutter, tidak di-gitignore, tidak ada di repo sebelumnya. Bisa dari tooling pihak ketiga. | Boleh dihapus/di-gitignore? (Saya tidak menghapusnya karena bukan bagian audit.) |
| 6 | `transaction_provider.dart:10` vs `rekap_kas_providers.dart:121` | `todayStatsProvider` (hitung dari tabel `transactions`) vs `todaySummaryProvider` (RPC `get_daily_summaries`, sudah termasuk pengeluaran) | Dua sumber angka "hari ini" bisa menghasilkan angka berbeda di layar berbeda. | Angka mana yang kanonik untuk dashboard? Perlu keputusan bisnis. |
| 7 | `supabase/complete_fresh_setup.sql` + `transaction_service.dart:26-31` | Harga item dikirim **dari client**; server hanya memvalidasi `total_amount` dengan toleransi ±1 rupiah | Tidak bisa dinilai tanpa melihat RPC lengkap + kebijakan bisnis: apakah kasir berhak mengubah harga (diskon manual)? | Baca `create_transaction_with_items` baris 375–625; putuskan apakah harga harus diambil dari `products` di server. |
| 8 | `supabase/migrations/create_stock_opname_tables.sql` | `finalize_stock_opname` menulis ke `products.current_stock` | Perubahan stok permanen; butuh verifikasi guard `store_id` + idempotensi (double-tap tombol finalize). | Audit SQL: apakah ada `WHERE store_id = current_store_id()` dan status guard? |
| 9 | `test/layout/tablet_layout_test.dart` | Meng-override repository dengan fake in-memory | Test lulus bisa memberi rasa aman palsu untuk alur data nyata (parsing Supabase, RLS, error Postgrest). | Tentukan apakah akan ditambah test integrasi terhadap Supabase lokal/emulator. |

---

## 📊 RINGKASAN TEST COVERAGE

```
Layer               | File Diaudit | Ada Test | Tidak Ada Test | Coverage Est.
--------------------|-------------|----------|----------------|---------------
Model / Entity      | 12          | 5        | 7              | ~42%
Utils / Helpers     | 6           | 4        | 2              | ~67%
Notifier / Provider | 51 provider | 2        | 49             | ~10% (2/20 Notifier)
Repository / Service| 13          | 0        | 13             | 0%
Widget              | 71          | 1        | 70             | ~5%
```

Rincian:
- **Model** diuji: `product`, `transaction`, `attendance_record`, `daily_summary`, `expense_category`. Belum: `cart_item`, `profile`, `transaction_item`, `employee`, `daily_expense`, `stock_opname_item`, `stock_opname_session`.
- **Utils** diuji: `currency_formatter`, `date_range`, `orientation`, `responsive`. Belum: `app_logger`, `adaptive_modal`.
- **Notifier** diuji: `CartNotifier`, `TicketDiscountNotifier`. Belum diuji: `AuthNotifier`, `SettingsNotifier`, `ProductsNotifier`, `SavedOrderNotifier`, semua 6 Notifier stock opname/attendance/rekap, dan semua Notifier filter.
- **Service/Repository**: 0 test langsung. `tablet_layout_test.dart` memakai fake, jadi bukan coverage kode nyata.
- Test suite berjalan **103 test, semua lulus** (`bash tool/test.sh`).

**Test kritis yang paling dibutuhkan (top 5):**
1. **`AuthNotifier._invalidateAllData`** — buktikan setiap provider data benar-benar ter-reset saat `signIn`/`signOut`. Ini satu-satunya cara mencegah regresi Tabel 1 #3. (Pakai `ProviderContainer` + fake `AuthService`.)
2. **`TransactionService.fetchTransactions`** — uji filter rentang tanggal (batas hari, timezone Jakarta→UTC), `status = completed`, dan batas `.limit`. Alur laporan bergantung penuh pada method ini dan sama sekali tidak diuji.
3. **`ReportData.fromTransactions`** — 7 angka turunan (cash/edc/transfer count & total, `operatingResult`, `productSales`). Murni fungsi, cepat diuji, mudah salah.
4. **`SettingsNotifier`** — 676 baris, melakukan persistensi `SharedPreferences` + Supabase. Uji minimal: default saat kosong, migrasi nilai lama, dan pemulihan saat JSON rusak.
5. **`StockOpnameItemsNotifier.updatePhysicalCount`** — mutasi stok fisik + invalidasi `summary`. Uji bahwa satu update tidak menggandakan angka.

**Test yang direkomendasikan untuk dihapus:**
- Tidak ada test yang salah atau selalu-pass. Satu-satunya kandidat: **4 assertion `formatCurrencyShort`** di `test/utils/currency_formatter_test.dart` menguji fungsi yang tidak dipakai produksi — hapus hanya bila Tabel 2 #12 disetujui. Di luar itu, tidak ada yang saya sarankan dihapus.

---

## 🗺️ URUTAN EKSEKUSI YANG DIREKOMENDASIKAN

**Gelombang 0 — Perbaikan build (prasyarat semua gelombang)**
- [ ] Tabel 1 #1 / Tabel 3 #1 — buat `stitch_weekly_chart_card.dart` **atau** ganti ke `RevenueChartSection`
- [ ] Verifikasi: `flutter analyze` → 0 error, `bash tool/test.sh` → 103 lulus
- [ ] Catat keputusan Anda di kolom Approved

**Gelombang 1 — Zero Risk (tidak ada perubahan logic)**
- [ ] Tabel 2 #1–#13 — hapus 13 fungsi mati
- [ ] Tabel 5 #4 — 37 `const`
- [ ] Tabel 3 #6 — `select()` → kolom spesifik pada insert/update produk
- [ ] Tabel 3 #9 — pusatkan `DateFormat`
- [ ] Tabel 3 #2 — hapus fallback kredensial (tidak mengubah logic, hanya jalur config)

**Gelombang 2 — Low Risk (perubahan kecil, mudah diverifikasi)**
- [ ] Tabel 3 #4 — `.limit()` + kolom spesifik pada `fetchTransactions`
- [ ] Tabel 3 #5 — `getDailySalesSummary` → RPC yang sudah ada
- [ ] Tabel 3 #7 — pakai `PaymentMethods` di 7 file
- [ ] Tabel 3 #14 — `productCountProvider` turunan
- [ ] Tabel 3 #13 — cache `productSales`
- [ ] Tabel 5 #1 — `select()` pada 15 pemakaian `settingsProvider`

**Gelombang 3 — Medium Risk (structural, wajib test setelahnya)**
- [ ] Tabel 3 #3 — ganti daftar invalidasi manual dengan `authEpochProvider` (+ test top-5 #1)
- [ ] Tabel 3 #10 — konsistensi error handling 4 service
- [ ] Tabel 3 #15 — pisahkan `SettingsLocalStore`
- [ ] Tabel 5 #8/#9 — `ListView.builder` + `itemExtent`
- [ ] Tabel 4 #7 — split `add_expense_screen.dart`

**Gelombang 4 — High Risk (perlu review diff + uji manual)**
- [ ] Tabel 4 #1 — `receipt_preview.dart` step 1→6 (satu step per giliran, verifikasi tampilan identik)
- [ ] Tabel 4 #2 — `cart_screen.dart` (build 775 baris)
- [ ] Tabel 4 #3–#6 — sisa file > 400 baris
- [ ] Tabel 3 #8 — `TextTheme` statis menggantikan 290 `GoogleFonts.inter(`
- [ ] Tabel 3 #16 — satukan dua desain dashboard

---

## ⛔ BERHENTI DI SINI

Ini adalah akhir Fase 1. **Tidak ada kode produksi yang diubah** selama audit; satu-satunya file baru adalah laporan ini (`docs/MAINTENANCE_AUDIT.md`).

Untuk melanjutkan, isi kolom **Approved?** (✅/❌) pada tabel yang relevan lalu beri daftar nomor item. Saya tidak akan memulai Fase 2 sebelum menerima daftar tersebut.

Keputusan yang saya butuhkan lebih dulu (memblokir Gelombang 0):
1. **Tabel 1 #1** — buat file `stitch_weekly_chart_card.dart` (desain tablet, mengikuti 6 saudaranya), atau hapus dan pakai `RevenueChartSection`?
2. **Tabel 6 #1** — apakah `FeatureFlags` (`false`/`false`) memang disengaja?
3. **Tabel 6 #7** — harga dari client: dipertahankan atau dipindah ke validasi server?
---

# ✅ FASE 2 — CATATAN EKSEKUSI (2026-10-30)

Semua item yang disetujui sudah dikerjakan kecuali yang dicantumkan di bagian
**Belum dikerjakan** di bawah. Verifikasi akhir: `flutter analyze` → **No issues
found**, `bash tool/test.sh` → **103 test lulus**.

## Keputusan atas dua pertanyaan terbuka

### Tabel 6 #1 — `FeatureFlags` (`false`/`false`)
**Keputusan pemilik produk:** memang sengaja dimatikan di production karena modul
Rekap Kas & Absensi sedang dalam masa pemeliharaan. Tidak ada perubahan perilaku.
Yang dilakukan hanya memperjelas komentar di `lib/config/feature_flags.dart` agar
tidak terbaca sebagai "lupa dinyalakan".

### Tabel 6 #7 — harga item dari client
**Temuan saat verifikasi: premis item ini tidak akurat.** Kedua definisi aktif
`create_transaction_with_items` (`complete_fresh_setup.sql` dan
`migrations/fix_rpc_overload_and_stock_pricing.sql`) sudah **mengabaikan**
`product_price`/`product_name` kiriman client: server `SELECT name, price FROM
products ... FOR UPDATE` lalu memakai `v_db_price` untuk menghitung subtotal,
pajak, dan total. `p_total_amount` bahkan tidak pernah dibaca di dalam fungsi —
total yang disimpan selalu hasil hitung server.

Karena itu **tidak ada migration yang ditambahkan**. Percobaan pertama (memasang
pengaman `harga_client >= harga_db`) dibatalkan karena berisiko menolak penjualan
yang sah: bila harga produk dinaikkan di database setelah kasir membuka katalog,
kasir akan gagal checkout. Yang diperbaiki hanya komentar dokumentasi di
`lib/services/transaction_service.dart` yang masih menyatakan "harga dari client".

**Yang masih perlu keputusan bisnis (tidak dikerjakan):** `discount_amount` per
item **masih sepenuhnya dari client**. Kasir bisa mengirim diskon sampai
`qty × harga`. Tidak ada aturan bisnis di kode tentang batas diskon, jadi
pengaman server tidak bisa dibuat tanpa kebijakan (misal: maksimal X% atau
persetujuan PIN owner).

## Ringkasan per tabel

| Tabel | Status | Catatan |
|---|---|---|
| Tabel 1 (kritis) | 6/6 selesai | #1 file chart dibuat (lihat di bawah), #2 kredensial dihapus, #3 `authEpochProvider`, #4 paginasi + kolom eksplisit, #5 RPC agregat, #6 void terpasang di UI |
| Tabel 2 (dead code) | 12/13 dihapus, 1 dipakai ulang | `toUiLabel` tidak dihapus — justru dipakai (Tabel 3 #7) |
| Tabel 3 (refactor) | 13/20 selesai | sisanya di bagian "Belum dikerjakan" |
| Tabel 4 (split file) | 0/7 | Ditunda — lihat alasan |
| Tabel 5 (performa) | 6/10 selesai | #4 (37 `const`) tuntas tanpa sisa |
| Tabel 6 (review manual) | #1 & #7 diputuskan | #2–#5, #6, #8, #9 perlu keputusan/uji manual pemilik produk |

### Rename file non-deskriptif
Semua nama ber-`stitch` dihapus dari kode (file, kelas, token warna, komentar):

| Sebelum | Sesudah |
|---|---|
| `stitch_tablet_header.dart` / `StitchTabletHeader` | `tablet_dashboard_header.dart` / `TabletDashboardHeader` |
| `stitch_welcome_banner.dart` / `StitchWelcomeBanner` | `tablet_welcome_banner.dart` / `TabletWelcomeBanner` |
| `stitch_metrics_row.dart` / `StitchMetricsRow` | `tablet_metrics_row.dart` / `TabletMetricsRow` |
| `stitch_weekly_chart_card.dart` / `StitchWeeklyChartCard` *(tidak pernah ada)* | `tablet_weekly_sales_chart_card.dart` / `TabletWeeklySalesChartCard` **(dibuat baru)** |
| `stitch_payment_methods_card.dart` / `StitchPaymentMethodsCard` | `tablet_payment_methods_card.dart` / `TabletPaymentMethodsCard` |
| `stitch_recent_transactions_card.dart` / `StitchRecentTransactionsCard` | `tablet_recent_transactions_card.dart` / `TabletRecentTransactionsCard` |
| `stitch_low_stock_card.dart` / `StitchLowStockCard` | `tablet_low_stock_card.dart` / `TabletLowStockCard` |

Token warna `AppColors.stitch*` → `AppColors.accent*` / `ink*` / `surface*`
(`stitchBorder` dan `stitchSurface` ternyata duplikat persis dari `border` dan
`surface`, jadi keduanya dilebur).

## Belum dikerjakan (dengan alasan)

1. **Tabel 3 #8 / Tabel 5 #5 — 290 `GoogleFonts.inter(...)` di 31 file.** Diganti
   `TextTheme` statis berarti menyentuh hampir seluruh widget dan berisiko
   mengubah tampilan. Perlu satu giliran khusus dengan verifikasi visual.
2. **Tabel 4 #1–#7 — split file besar.** `receipt_preview.dart` (1.529 baris),
   `cart_screen.dart` (1.914), `tax_settings_screen.dart` (1.294) dan lainnya
   masing-masing butuh 3–6 langkah dengan verifikasi tampilan per langkah.
   Mengerjakannya bersamaan dengan 40+ perubahan lain akan membuat diff tidak
   bisa di-review satu per satu (melanggar Aturan Eksekusi #1).
3. **Tabel 3 #15 — pisahkan `SettingsLocalStore`.** Menyentuh notifier yang
   dipakai 20+ layar.
4. **Tabel 3 #16 — satukan dua desain dashboard.** Perubahan desain, bukan
   maintenance; butuh keputusan tampilan.
5. **Tabel 5 #8/#9 — `ListView.builder` + `itemExtent`.** Mengubah pohon widget
   daftar; perlu uji gulir manual per layar.
6. **Tabel 3 #10 — logging di `stock_opname_service.dart`.** `transaction_service`,
   `product_service`, dan `store_service` sudah seragam (try/catch → `AppLogger`
   → rethrow); modul stock opname masih tersisa 9 method.

## Verifikasi yang dijalankan

| Perintah | Hasil |
|---|---|
| `flutter analyze` (baseline `flutter_lints`) | **No issues found** (sebelum: 4 error) |
| `bash tool/test.sh` | **103 test lulus** (sebelum 103: −6 test untuk fungsi yang dihapus, +4 test `authEpochProvider`, +2 test widget kartu grafik) |
| `flutter analyze` dengan lint `prefer_const_*` sementara | 37 peluang → **0 sisa** setelah `dart fix --apply` |
| `git diff analysis_options.yaml` | kosong (file lint dipulihkan byte-per-byte) |
