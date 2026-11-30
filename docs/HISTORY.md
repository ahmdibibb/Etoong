# Riwayat Implementasi Etoong

Dokumen ini adalah ringkasan historis. Arah aktif produk berada di `PRODUCT.md` dan rencana aktif berada di `ROADMAP.md`.

## Phase 0 dan Phase 1A

- Security readiness dan legacy account repair ditambahkan.
- Local Saved Order dan outbox menjadi durable.
- Penulisan entity serta outbox dibuat atomik.
- Pending operation dipertahankan setelah restart.

## Phase 1B

- Saved Order sync memakai operation receipt server.
- Outbox memperoleh lease, retry, backoff, dependency, failure class, schema version, dan terminal state.
- Conflict, tombstone, scope guard, lifecycle trigger, dan reconciliation diterapkan.
- Pending branch A tidak dipindahkan ketika user memilih branch B.

## Phase 2

- Organization dan membership ditambahkan di atas store.
- Store tetap menjadi cabang fisik.
- Active branch switching diamankan melalui authorization server.
- RBAC, product metadata, stock ledger, purchasing, opname, cash shift foundation, dan security forward fix diterapkan.
- Hosted staging integration, security verification, functional test, backup rehearsal, dan QA fixture cleanup pernah diselesaikan.
- L2 dan L3 menambahkan ringkasan laci terbuka pada Dashboard dan nomor WhatsApp saat daftar Pemilik. Verifikasi email tetap wajib; D11 ditunda. Lihat [bukti lokal](QUALITY.md#l2-dan-l3) dan [paket review migration](OPEN_SHIFTS_OVERVIEW_AND_OWNER_WHATSAPP_DB_PUSH_REVIEW.md).
- PK-03 hardening data H1 diimplementasikan, diverifikasi lokal, dan deployed
  ke `Etoong Dev` pada 15 November 2026: `employees.pin_hash` ditutup dari
  klien, opname dan absensi menjadi RPC-only untuk mutasi,
  transaksi/ringkasan dibatasi menurut `reports.view` atau transaksi Kasir
  sendiri hari ini, dan riwayat shift Kasir dibatasi ke miliknya.
- Verifikasi hosted PK-03 dilakukan read-only: history 24/24 tanpa mismatch,
  sembilan policy PK-03 tanpa policy lama, hak tabel/kolom `anon` 0/0, fungsi
  definer dan grant karyawan sesuai kontrak, serta row count 33/33 tidak
  berubah. Smoke tulis dan uji JWT/RLS hosted dengan sesi pengguna belum
  dijalankan.
- H3R-a (D20, 26 November 2026) memindahkan aturan shift dari pembuka ke
  register. Server terverifikasi lokal, lalu di-push ke `Etoong Dev`
  (`20261128000000`): history 37, indeks per orang hilang dan indeks per laci
  aktif, ACL 14 fungsi cocok, row count sama. Smoke hosted
  `test:hosted:shared-register-shift` 9/9 di toko permanen `QA Laci Bersama`
  (residu append-only: 8 ledger, 1 transaksi, 2 shift tertutup, 8 idempotensi).
  Regresi `pk06c` 9/9, `h3` 6/6, `h1` 7/7, `h2` 7/7, `pk06a` 9/9, `pk04a` 10/10;
  `hosted_v2_register_test.mjs` disimpan hanya untuk database uji sekali pakai.
  Flutter dan Edge tidak berubah pada H3R-a.
  Lihat [paket review laci bersama](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md).
- H4 Fase A menyiapkan penjagaan operasi baru oleh pembuka, larangan
  menonaktifkan laci aktif terakhir, daftar perangkat yang memuat Pemilik,
  dan hitung mundur kunci PIN. Penetapan laci perangkat di server ditunda.
  Lihat [paket review H4](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md).
- H4 Fase B (27 November 2026) memasang migration `20261129000000` ke
  `Etoong Dev` dan merilis `device-employees` v4. Riwayat 38 migration.
  ACL ketujuh fungsi, jumlah baris 12 tabel, dan daftar ID register serta
  perangkat cocok dengan baseline. Smoke hosted PK-06c 9/9, QA Laci Bersama
  9/9, H3 6/6, H1 ulang 7/7, H2 7/7, dan PK-06a 9/9. PK-04a 9/10 dengan
  satu bug tes absensi UTC/Jakarta yang sudah diketahui. Cleanup dan
  rekonsiliasi akhir memastikan hanya QA Laci Bersama meninggalkan residu,
  termasuk 8 entri ledger dan 1 transaksi. Build aplikasi belum dirilis.
  [Bukti H4 Fase B](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md#regresi-hosted-lanjutan)
- H3R-b (26 November 2026) mengimplementasi alur laci bersama di Flutter tanpa
  perubahan server: satu provider status laci untuk POS, pembayaran, dan drawer;
  popup Buka Kasir satu ketukan yang bisa ditutup; banner `is_stale`; kunci
  layar dan Ganti pengguna tanpa pengawas; Tutup Kasir lewat `close_shift` tanpa
  Tutup Paksa; binding laci per instalasi dan cabang; kas masuk/keluar di Rekap
  Kas; riwayat di Laporan › Tutup Kasir; serta menu dan rute lama dihapus.
  Diimplementasi dan terverifikasi lokal; build belum dirilis. Lihat
  [QUALITY](QUALITY.md#h3r-b-laci-bersama-di-flutter).

- H5a (27 November 2026) menambahkan kode pasang sekali pakai dan Edge
  `device-pair`. Migration `20261201000000` dan Edge sudah di `Etoong Dev`
  (Fase B); verifikasi baca-saja, smoke hosted a–j, dan 8 suite regresi lulus.
  Lihat [gate](QUALITY.md#h5a-kode-pasang-server) dan
  [bukti Fase B](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md#bukti-fase-b).

## Phase 3

- Register Foundation dan Expand tersedia di migration aktif.
- Client menggunakan register-aware checkout dan cash shift v2.
- Mandatory guard, idempotency hardening, Saved Order conversion validation, internal RPC ACL, telemetry, dan migration preflight ditambahkan.
- Legacy mutator masih tersedia selama Expand.
- Enforce dipisahkan agar tidak ikut `db push` tanpa keputusan eksplisit.
- Pada 11 November 2026 Enforce dipindahkan ke `migrations/20261112000100_phase3_register_enforce.sql` dan diterapkan ke hosted `Etoong Dev` setelah approval eksplisit. Legacy mutator kini ditolak `0A000`, compatibility trigger dihapus, dan hosted Enforce test 9/9 lulus.
- Phase 3 belum `production ready` karena real-device smoke dan Product Owner UAT belum dilakukan.

## Phase 4 dan Phase 5

- Phase 4: `product_categories` per organization, `products.category_id` canonical, cermin teks `products.category` lewat trigger, seed tiga kategori per organization, dan soft deactivation tanpa grant DELETE.
- Phase 5: `employees.organization_id`, `employee_branch_assignments`, permission `attendance.*`, clock-in idempoten per hari `Asia/Jakarta`, dan RLS tenant/branch.
- Keduanya diterapkan ke hosted `Etoong Dev` pada 11 November 2026 dan diverifikasi lewat hosted Phase 4/5 test 27/27.
- Absensi dan Rekap Kas diaktifkan setelah overflow UI diperbaiki dan test layout diperketat agar gagal bila ada overflow.

## Risiko Phase 3 yang terbuka

- PGlite tidak membuktikan JWT hosted atau race dua koneksi PostgreSQL nyata.
- Upgrade harus quiesced agar retry lintas versi dapat direkonsiliasi.
- Receipt legacy pra-Expand dengan konteks kosong tidak dapat diadopsi otomatis.
- Enforce sudah aktif di `Etoong Dev`, sehingga klien lama yang masih memanggil mutator legacy akan gagal `0A000`. Ini disengaja, tetapi belum diuji pada perangkat pengguna nyata.
- Gate Enforce untuk `Etoong Dev` tidak memakai observation window telemetry legacy karena project belum melayani pengguna aktif; gate production harus tetap memakai syarat asli.
- Backup terbaru adalah
  `D:\Etoong-db-backups\20261115_152401`, diambil pra-PK-03 dengan 221 file
  terverifikasi dan snapshot `catalog\relacl_before.csv`.

## Maintenance struktur 23 November 2026

Branch `chore/maintenance`, berbasis `e89f365`. Hanya pemindahan kode, penghapusan kode mati, dan koreksi dokumentasi; tidak ada perubahan perilaku yang disengaja, migration, atau perubahan hosted. Evidence gate ada di `QUALITY.md` bagian "Maintenance struktur".

Dihapus:

- `assets/images/onboarding_phone_illustration-36e972.png` dan `onboarding_tablet_illustration-40c539.png`: salinan byte-identik dari versi tanpa sufiks, tidak dirujuk.
- `shiftRequiredProvider`, `roleLabel` (provider RBAC), dan `RbacService.roleLabel`: tanpa pemakai.
- `lib/features/attendance/screens/manage_employees_screen.dart`: layar yang dipensiunkan di PK-06c (`PK06C_DESIGN.md` bagian 10) dan tidak terjangkau dari `main.dart`. Rute `/absensi/karyawan` tetap mengalihkan ke `/settings/karyawan`; test izin tombol Tambah Karyawan dipindah ke `TeamScreen`.

Dipindah (path lama → path baru):

| Asal | Tujuan |
|---|---|
| `lib/screens/access/permission_gate_screen.dart` | `lib/widgets/permission_gate_screen.dart` |
| `lib/utils/report_labels.dart` | `lib/services/report_labels.dart` |
| `ReportPeriod`, `ReportFilterState`, `resolveReportRange` di `lib/providers/report_provider.dart` | `lib/models/report_filter.dart` (masih di-export ulang oleh `report_provider.dart`) |
| `buildProductUpdatePayload` di `lib/screens/products/product_form_screen.dart` | `lib/screens/products/product_update_payload.dart` |

Kelas yang dikeluarkan dari file besar (file layar tetap di path lama):

| File asal | Kelas baru dan lokasinya |
|---|---|
| `features/cash_shift/screens/cash_shift_screen.dart` | `CashShift{RegisterContextCard,ErrorBox,OpenCard,ActiveCard,MovementSheet,HistoryTile,DetailSheet}` di `features/cash_shift/widgets/cash_shift_*.dart` |
| `features/cash_shift/screens/shift_close_flow_sheet.dart` | `ShiftClosedDialog` di `features/cash_shift/widgets/shift_closed_dialog.dart` |
| `features/attendance/screens/attendance_screen.dart` | `AttendanceClockSheet` di `features/attendance/widgets/attendance_clock_sheet.dart` |
| `features/purchasing/screens/purchase_detail_screen.dart` | `Purchase{HeaderCard,ItemRow,ReceiptCard,ReceiveSheet}` di `features/purchasing/widgets/` |
| `screens/reports/report_screen.dart` | `Report{HeaderAction,HistoryNotice,Loading,Error,Empty}` di `screens/reports/widgets/` |
| `screens/reports/widgets/report_dimension_filter.dart` | `ReportFilterSheet` dan `ReportFilterOption` di `screens/reports/widgets/report_filter_sheet.dart` |
| `screens/dashboard/widgets/transaction_detail_sheet.dart` | `VoidPinPrompt` dan `VoidReasonDialog` di `screens/dashboard/widgets/void_*.dart` |
| `screens/pos/cart_screen.dart` | `Cart{Colors,ClearConfirmDialog,SaveOrderSheet,PrintOptionsSheet,ActionButton,PaymentMethodTab,ItemList,QuickCashRow,PriceSummary,TabletFrame}` di `screens/pos/widgets/cart_*.dart` |

Dokumen PK dan rencana lama tetap memakai path saat dokumen itu ditulis; gunakan tabel ini untuk menelusurinya.

## Pemecahan layar Rekap Kas

Branch `refactor/rekap-kas`, berbasis `904b6e4`. Layar tetap di path lama dan menyimpan pengamatan provider, navigasi asinkron, serta dialog dan penghapusan pengeluaran.

| File asal | Kelas baru dan lokasinya |
|---|---|
| `features/rekap_kas/screens/rekap_kas_screen.dart` | `RekapKas{CompactContent,DateNavBar,EmptyExpenses,CompactEmptyState,NoAccessView,ErrorView,CompactErrorView,ExpenseHeader,ExpensePanel,ExpenseSummaryCard,ExpenseTile,FundSourceBadge,ShiftHint,TopBar}` di `features/rekap_kas/widgets/rekap_kas_*.dart`; `_ExpenseSourceAmount` tetap privat di `rekap_kas_expense_summary_card.dart`. `RekapKasExpenseTile.buildItem` mengembalikan `Dismissible` ber-`Key` sebagai anak daftar supaya state geser bertahan saat urutan berubah. |

## Pemecahan pratinjau struk

Branch `refactor/receipt-preview`, berbasis `68f5c55`. `receipt_preview.dart` tidak punya kelas `State` sama sekali, jadi pemecahan di sini berarti memindahkan potongan `build` ke widget `Stateless` murni; tidak ada state yang bisa hilang. File layar tetap di path lama dan masih memegang `_effectiveType`, perhitungan subtotal/pajak, `showDialog`, serta kedua `Navigator.pop`.

| File asal | Kelas baru dan lokasinya |
|---|---|
| `services/receipt/receipt_preview.dart` | `ReceiptDapurView`, `ReceiptTagihanView`, `ReceiptPembayaranView`, `ReceiptPreviewHeaderBar`, `ReceiptPaper`, `ReceiptPrinterStatusBar`, `ReceiptPreviewActions` di `services/receipt/preview/`; `ReceiptPreviewPalette` di `services/receipt/preview/receipt_preview_palette.dart`; data contoh di `services/receipt/preview/receipt_sample_data.dart`. Tiga helper teks (`resolveReceiptCashierName`, `extractReceiptItemNote`, `extractReceiptCleanName`) pindah ke `services/receipt/receipt_text.dart`. Hanya `resolveReceiptCashierName` yang dipakai bersama printer PDF dan Bluetooth; `extractReceiptItemNote` dan `extractReceiptCleanName` hanya dipakai `ReceiptDapurView`. |

`ReceiptPaper` menerima isi kertas sebagai `child` supaya tidak perlu tahu jenis struknya; urutan anak `SingleChildScrollView` tetap `ReceiptPaper` → `SizedBox(height: 12)` → `ReceiptPrinterStatusBar`. `ReceiptPreviewActions` tetap memanggil `ReceiptBluetoothPrinter.printBluetooth` dan `ReceiptPdfPrinter.printPdf` dengan argumen dan urutan yang sama; `Navigator.pop` tetap dijalankan dialog lewat callback `onClose` dan `onDone`, jadi jumlah pemanggilan pop di kode tidak berubah (dua).

## Pemecahan layar Keranjang POS

Branch `refactor/cart-screen`, berbasis `88a7d66`. `cart_screen.dart` turun dari 2.084 ke 1.285 baris tak kosong; sisa terbesarnya adalah `build` (696 baris) dan `_processPayment` (154 baris) yang memang tidak dipecah. Semua kelas baru adalah `StatelessWidget` di `screens/pos/widgets/`; tidak ada `State` yang ikut pindah.

| File asal | Kelas baru dan lokasinya |
|---|---|
| `screens/pos/cart_screen.dart` | `CartColors` (`cart_colors.dart`, palet privat yang dipakai bersama), `CartClearConfirmDialog`, `CartSaveOrderSheet`, `CartPrintOptionsSheet`, `CartActionButton`, `CartPaymentMethodTab`, `CartItemList`, `CartQuickCashRow`, `CartPriceSummary`, `CartTabletFrame` di `screens/pos/widgets/cart_*.dart` |

Yang sengaja tetap di `_CartScreenState`: `_confirmClearCart`, `_saveCurrentOrder`, `_showPrintOptions`, `_printBill`, `_processPayment`, `_handlePaymentSubmit`, `_handleRemoveItem`, `_updateAmount`, `_resetDiscountIfForbidden`, `dispose`, kelima `setState`, dan semua `ref.watch`. `StatefulBuilder` tetap di `_saveCurrentOrder` pada posisi semula dan menerima `TextEditingController` yang sama, jadi controller dibuat dan di-dispose persis seperti sebelumnya. `Navigator.pop` berkurang dari 17 menjadi 15 karena dua `pop` yang dulu ditulis inline di dalam builder sekarang menjadi isi callback `onCancel`/`onPrintBill`; jumlah pemanggilan saat runtime tidak berubah.

## Konsolidasi 11 November 2026

Dokumen fase, proposal, prompt agen, audit, runbook, dan laporan staging lama digabung berdasarkan topik. File lama dihapus agar tidak menjadi sumber status yang bertentangan. Detailnya tetap dapat dipulihkan dari Git pada commit sebelum konsolidasi, termasuk baseline `22515eb`.

Mulai tanggal ini, perbarui file topik yang relevan dan simpan evidence test terbaru di `QUALITY.md` atau ringkasan milestone di file ini.

## P0, 25 November 2026

Alur produk dan plan dipindahkan ke `docs/` dan ditautkan dari README. Blueprint v0.20 dan PRD v1.2.0 mencatat keputusan PO tentang alur masuk, PIN bawaan, perangkat, sesi kasir, dan penugasan Kasir. P0 hanya mengubah dokumen; keputusan baru belum diimplementasi.

## Koreksi H1a, 25 November 2026

PO mengizinkan edit langsung pada `20261124000000_phase2_20_default_pin.sql` karena migration ini belum diterapkan ke database hosted mana pun. `ensure_owner_default_pin()` kini mengisi PIN bawaan jika baris belum ada atau hash kosong, tanpa menimpa PIN yang sudah ada. Hanya panggilan yang mengisi PIN yang menulis `pin.default_created`.

## H1 Fase B, 25 November 2026

Migration PIN bawaan `20261124000000_phase2_20_default_pin.sql` di-push ke `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) pada 16:17:27-29, lalu empat Edge Function (`create-employee`, `migrate-employee`, `device-employees`, `device-login`) di-deploy pada 16:17:41-55 (keempat naik ke versi 2, `verify_jwt=false`). Jeda migration ke Edge hanya 12-26 detik.

Verifikasi read-only menemukan `anon` memegang `EXECUTE` pada `ensure_owner_default_pin()` lewat grant default Supabase dan PostgreSQL. PO memilih migration forward-only `20261125000000_phase2_21_ensure_owner_pin_grant.sql` (16:58:11-13); sesudahnya proacl bersih dari `anon` dan PUBLIC, sementara `authenticated` dan `service_role` tetap. Dampak deviasi nol karena fungsi `SECURITY DEFINER` menolak `auth.uid()` NULL dengan `42501`.

Smoke tulis hosted `test:hosted:h1` lulus 7/7 (idempotensi `ensure_owner_default_pin`, karyawan tanpa PIN awal memakai 123456, penolakan PIN lemah, aturan wajib ganti pada reset, `change_my_pin` lemah `23514`, log `pin.default_used`, saklar `show_owner_in_pos`), lalu cleanup mengembalikan row count ke baseline. Regresi hosted lulus: `pk06a` 9/9, `pk06b` 13/13 (1 dilewati karena batas surel Auth), `pk06c` 9/9, `pk04a` 10/10.

Perbaikan hanya di berkas test: fixture PIN regresi diperbarui agar kuat (aturan PIN lemah H1), ekspektasi `must_change` disesuaikan dengan keputusan K1, daftar kunci `device-employees` mengikuti `pin_is_default`, dan konstanta `pk04a` yang usang sejak PK-08 diperbarui ke 29 izin/78 pasangan. Tidak ada perubahan migration, SQL, Edge, Flutter, atau commit git. Build aplikasi H1b belum dirilis dan wajib dirilis setelah migration karena `lib/services/store_service.dart` membaca `stores.show_owner_in_pos`. Status: `deployed ke Etoong Dev` dan `hosted smoke`; bukan `device tested`, `UAT passed`, atau `production ready`.

## H2 Fase B, 25 November 2026

Migration perangkat terhubung otomatis `20261126000000_phase2_22_device_auto_register.sql` di-push ke `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) sekitar 21:19 (+07:00): satu migration, `seeds: []`, `roles: []`, Vault dilewati; push ulang `upToDate: true`. Tidak ada Edge Function yang di-deploy ulang karena H2 hanya mengubah server RPC dan klien Flutter. Backup pra-push `D:\Etoong-db-backups\20261125_205459_pra_h2` terverifikasi 312/312 checksum.

Verifikasi read-only: history 34 → 35 (terakhir `20261126000000`, tanpa duplikat); 206 fungsi publik; ACL `register_device(text,text)` tidak berubah; helper baru `private_has_fresh_password_amr(integer)` hanya dapat dieksekusi `postgres`/`service_role` (anon, authenticated, PUBLIC tidak). Tidak ada DML, sehingga sembilan row count sama dengan baseline.

Smoke tulis hosted `test:hosted:h2` lulus 7/7: ACL helper tertutup; sesi kata sandi memberi nama otomatis `Perangkat N · [usaha]` dengan `path` `password`; sesi OTP dari magic link tanpa kirim surel (AMR `method:"otp"`) berhasil sebagai `first_device`; OTP yang sama atau setup 31 menit ditolak `42501`; Owner tampil dan masuk PIN `123456`; nomor perangkat dipakai ulang setelah pencabutan dan nama 61 karakter ditolak `23514`. Cleanup memakai pola H1 untuk bucket `ip` (hash cabang+IP gateway, dihapus dengan diff terhadap baseline) dan mengembalikan row count ke baseline.

Regresi hosted: `pk06c` 9/9 pada run pertama di jendela bersih (run kedua 8/9 hanya artefak kuota GoTrue karena 429 GoTrue mendahului batas aplikasi), `h1` 7/7, `pk06a` 9/9, `pk04a` 10/10, `pk06b` 13/14 dengan butir terbuka lama tetap terbuka (`signUp` publik `@etoong.test` masih `400 email_address_invalid`). Urutan regresi hosted dicatat: `pk06c` paling awal, sekali per jendela, minimal 5 menit tanpa login PIN sebelumnya. Tidak ada commit atau push git; perubahan hanya berkas test. Build aplikasi H2 belum dirilis. Status: `deployed ke Etoong Dev` dan `hosted smoke`; bukan `device tested`, `UAT passed`, atau `production ready`.

## H3 Fase A, 26 November 2026

Drawer dan POS berbagi status kasir. Keluar Kasir hanya memeriksa shift sendiri
di laci perangkat (K17), dan tidak keluar sebelum penutupan berhasil. D4
menghapus serah terima; D2 tidak mengubah larangan shift kedua saat Buka Kasir.

K15 mengunci sesi perangkat yang dipulihkan. K5 membuka pergantian langsung
ke pengawas, atau ke Pemilik cabang yang lulus verifikasi email terpisah,
tanpa menutup shift sebelumnya. Token baru dan ID perangkat disimpan bersama.
Migration H3 dan Edge `device-employees` menunggu Fase B. Lihat
[paket review H3](H3_DB_PUSH_REVIEW.md) dan [bukti lokal](QUALITY.md).

## H3 Fase B hosted, 26 November 2026

Dengan persetujuan tertulis PO ("approve backup dan dry-run H3" lalu "approve
push dan deploy H3"), migration `20261127000000_phase2_23_device_supervisor_flag.sql`
di-push ke `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) pada `01:37:35–01:37:37`
(history 35 → 36), lalu Edge `device-employees` di-deploy pada `01:37:41`
(versi 2 → 3, `verify_jwt=false`); jeda push ke Edge 4,1 detik. Backup pra-push
`D:\Etoong-db-backups\20261126_012829_pra_h3` (313 berkas, checksum 313/313).
Roster `private_device_employees(uuid)` kini mengembalikan lima kolom termasuk
`can_supervise`; ACL tetap tertutup untuk PUBLIC/anon/authenticated dan hanya
`service_role`. Tidak ada DML; row count kembali baseline.

Regresi hosted berurutan: `pk06c` 9/9 (jendela bersih, paling awal), `h3` 6/6
plus cleanup bersih, `h1` 7/7, `h2` 7/7, `pk06a` 9/9, dan `pk04a` 9/10. Butir
`pk04a` yang gagal adalah batas tengah malam UTC vs `Asia/Jakarta` pada uji
absensi (uji memakai tanggal UTC, policy memakai tanggal Jakarta), dijalankan
`01:37 WIB`; bukan regresi H3. `pk06b` tidak dijalankan.

Kontrak `device-employees` berubah: respons menambah `store_id` tingkat atas
(UUID cabang) dan `can_supervise` per baris. **Build aplikasi H3 belum dirilis**
dan wajib dirilis setelah Edge. Tidak ada commit atau push git; perubahan hanya
berkas test dan dokumen. Status: `deployed ke Etoong Dev` dan `hosted smoke`;
bukan `device tested`, `UAT passed`, atau `production ready`.
