# PK-07: Perbaikan UX dan Bug

**Status:** A0 (desain) selesai, menunggu persetujuan PO. Belum ada kode produksi yang diubah.
**Menutup:** `P-10`, `P-11`, `P-12`, `P-13`, `P-14`, `P-17`, `P-19`, `P-20`.
**Bergantung pada:** PK-04 (izin), PK-05 (onboarding), PK-06b/PK-06c (karyawan dan perangkat). Semua sudah deployed.
**Batas klaim:** dokumen ini hanya berisi hasil pembacaan kode di working tree dan perintah yang benar-benar dijalankan (bagian 0). Tidak ada klaim `device tested`, `UAT passed`, atau `production ready`.

**Mode antislop:** `DURING` (override sesi dari PO). Diaktifkan sebelum edit pertama dan dipakai saat menulis kode dan teks UI di Fase A, bukan sebagai perbaikan setelah jadi. Setiap item di bawah mencantumkan skill yang dipakai dan temuan yang diambil.

**Tidak ada perubahan server di paket ini.** Semua item selesai di sisi Flutter. Karena itu tidak ada Fase B: tidak ada migration, tidak ada `db push`, tidak ada Edge Function, dan tidak ada perintah apa pun ke `Etoong Dev`.

---

## 0. Audit dan bukti

### 0.1 Perintah yang dijalankan

| Perintah | Hasil |
|---|---|
| `git status --short` | 5 berkas dokumen termodifikasi (PK-05) plus `docs/PK07_DESIGN.md` sebagai berkas baru, belum di-commit. Tidak ada perubahan kode. |
| `graphify update .` (cwd `D:\Etoong`) | Sukses. `Rebuilt: 7190 nodes, 11445 edges`. 49 berkas `.sql` dilewati karena `tree_sitter_sql` tidak terpasang (`warning: 49 .sql file(s) contributed nothing to the graph`). SQL tidak masuk graf, jadi pembacaan SQL di dokumen ini memakai `grep`/`Select-String`. |
| `python scripts/search.py "responsive layout text scaling navigation semantics" --stack flutter` (ui-ux-pro-max) | exit 0, 3 hasil. |
| `flutter analyze` (baseline, sebelum ada perubahan kode) | `No issues found! (ran in 65.8s)`. Jadi setiap temuan di Fase A berasal dari perubahan PK-07, bukan dari working tree sebelumnya. |
| `flutter test` (baseline, sebelum ada perubahan kode) | `All tests passed!` dengan `+1024`. Angka ini menjadi pembanding jumlah test di Fase A. |
| `git diff --check` | exit 0. Hanya peringatan LF akan diganti CRLF pada 5 berkas dokumen PK-05, bukan whitespace error. |
| Pembacaan 11 berkas skill ke `%TEMP%\opencode\pk07_skills.txt` | 3105 baris. |

Python di PATH adalah alias Windows Store yang rusak, jadi skrip `ui-ux-pro-max` dijalankan dengan `C:\Users\ahmad\AppData\Roaming\uv\tools\graphifyy\Scripts\python.exe`.

### 0.2 Skill yang dibaca dan dipakai

| Skill | Dipakai untuk | Temuan yang diambil |
|---|---|---|
| `antislop` (inti) | semua item | R-03 (mobile bukan tambahan), R-17 (angka dan label tanpa sumber dilarang, dipakai di T2 dan T7), R-26 (kontrol tanpa perilaku harus dihapus, dipakai di T1 dan T4) |
| `antislop-ui` | T1, T2, T4 | "Non-Functional Controls": tombol yang hanya memunculkan snackbar harus dihapus atau diberi perilaku nyata |
| `antislop-layoutmobile` | T5, T9 | "The Bare Hamburger": menu tanpa label tidak ditemukan pengguna, beri nama; "Under-Sized Targets": sasaran sentuh minimal 44x44 |
| `antislop-human` | T4, T5, T6 | "Icon-Only Control With No Name": kontrol ikon butuh nama; "Color-Only Feedback": status tidak boleh dibedakan lewat warna saja |
| `antislop-copywriting` | T2, T3, T7, T8 | "Filler Phrases" dan "Excessive Hedging" dilarang; R-02 larangan em dash di teks UI |
| `antislop-code` | T2, T8 | komentar dekoratif dan narasi alur kerja dihapus; komentar yang membawa informasi dipertahankan |
| `brainstorming` | A0 | memisahkan masalah (P-xx) dari solusi, menuliskan pilihan dan alasan sebelum memilih |
| `test-driven-development` | rencana uji | test ditulis lebih dulu untuk T3, T6, T7, T8; fixture diperbaiki, bukan kode produksi yang dilonggarkan |
| `verification-before-completion` | rencana gate | klaim hanya setelah perintah dijalankan dan keluarannya dibaca |
| `ui-ux-pro-max` | T9 | pencarian `responsive layout text scaling navigation semantics` (stack flutter) memberi pola matriks ukuran x skala teks yang dipakai di bagian 5 |
| `using-superpowers` | seluruh sesi | skill dipanggil sebelum tindakan |

Alat bantu di luar daftar skill: `graphify update .` dipakai untuk memeriksa pemakai simbol sebelum menghapus field. `graphify` bukan skill, hanya CLI. `codebase-memory` tidak dibaca di sesi ini; verifikasi pemakaian simbol dikerjakan dengan `Select-String` dan `grep` biasa, termasuk untuk SQL yang tidak masuk graf.

---

## 1. Kondisi saat ini per item

Semua nomor baris di bawah berasal dari pembacaan ulang berkas di working tree pada 20 November 2026, bukan dari teks tugas.

### T1. `P-10`: "Ingat Saya" dan tombol biometrik

**Skill dipakai:** `antislop-ui` ("Non-Functional Controls": kontrol yang hanya memunculkan SnackBar dihapus atau diberi perilaku nyata), `antislop` R-26, `antislop-layoutmobile` ("Under-Sized Targets": sasaran sentuh minimal 44x44, baris opsi memakai `TextButton` dengan padding, bukan `GestureDetector` kecil).

**Kondisi sekarang**
- `lib/screens/auth/login_screen.dart:29` `bool _rememberMe = false;` hanya ditulis di dua `Checkbox`, tidak pernah dibaca `_handleLogin` (`:38-56`). Nilainya tidak memengaruhi sesi.
- Checkbox dan label "Ingat Saya" ada di dua tempat: tablet `:383-431`, ponsel `:566-617`.
- Tombol biometrik ponsel `:628-675` hanya memunculkan SnackBar "Fitur biometrik dapat diaktifkan setelah Anda login." Tidak ada panggilan biometrik di seluruh `lib/`.
- Footer "Butuh bantuan? Hubungi Support" (`:442-473` tablet, `:678-711` ponsel) hanya snackbar alamat surel. Ini di luar lingkup PK-07, dicatat di bagian 6.

**Perubahan**
1. Hapus field `_rememberMe`, kedua `Checkbox`, dan blok biometrik.
2. Baris opsi menjadi satu baris berisi tautan "Lupa kata sandi?" dengan `Wrap` supaya tetap muat pada text scale 2.0. `TextButton`-nya kehilangan `padding: EdgeInsets.zero`, `minimumSize: Size(0, 0)`, dan `tapTargetSize: shrinkWrap` (`:416-419` tablet, `:602-605` ponsel) sehingga sasaran sentuhnya kembali minimal 44x44.
3. `_loginErrorMessage` tetap dipertahankan: ia memetakan pesan GoTrue (email belum diverifikasi, kredensial salah, jaringan), bukan pesan PostgREST, jadi tidak memakai util T8.

**Alasan**
Kontrol tanpa perilaku melanggar R-26 dan `antislop-ui` "Non-Functional Controls". Menyimpan nilai yang tidak pernah dibaca adalah kode mati.

**Uji**
`test/layout/auth_forms_test.dart`: assertion "Ingat Saya" dihapus, diganti `findsNothing` untuk "Ingat Saya" dan "Masuk dengan Biometrik". Tambah kasus login ponsel dan tablet pada 320/360/390 dengan skala 1.0/1.3/2.0 di `test/layout/pk07_layout_test.dart`.

---

### T2. `P-11` dan `D-10`: pengaturan dekoratif, snackbar sebelum simpan, audit peran

**Skill dipakai:** `antislop-code` (komentar dekoratif penanda kartu di `tax_settings_screen.dart` dan narasi niat dihapus), `antislop-copywriting` (teks konfirmasi dan galat ditulis datar tanpa istilah teknis dan tanpa em dash), `antislop-ui` (kontrol tanpa pembaca kedua dihapus, bukan disembunyikan di balik toggle).

**Kondisi sekarang**

Field dekoratif (tersimpan di prefs, tidak dipakai di total, struk, atau kasir):

| Field | Ditulis | Dibaca |
|---|---|---|
| `dineInEnabled`, `takeAwayEnabled`, `deliveryEnabled` | `settings_provider.dart:482-490` | `settings_screen.dart:236-238`, `order_methods_sheet.dart:32-34` |
| `openingHours` | `:491` | `order_methods_sheet.dart:35` |
| `qrisEnabled`, `transferEnabled` | `:492-496` | `settings_screen.dart:245-246`, `payment_methods_sheet.dart:34-35` |
| `selfPickupEnabled`, `courierEnabled`, `standardDeliveryFee` | `:509-516` | `settings_screen.dart:253-254`, `shipping_methods_sheet.dart:32-36` |
| `taxInclusive` | `:518` | `settings_screen.dart:267`, `tax_settings_screen.dart:64,1085-1087` |
| `serviceFeeEnabled/Name/Rate` | `:519-530` | `tax_settings_screen.dart:431-433,1099-1101` |
| `packagingFeeEnabled/Name/Amount` | `:531-542` | `tax_settings_screen.dart:635-637,1114-1116` |

Pemakaian nyata yang harus tetap ada: `bankName/bankAccount/bankAccountHolder` (`receipt_preview.dart:1206-1218`, `receipt_bluetooth_printer.dart:187-196`, `receipt_pdf_printer.dart:358-362`), `taxName/taxRate/taxEnabled` (`receipt_preview.dart:1145-1148`, `ticket_provider.dart:113-114`), `paperSize`, `receiptFooter`, `receiptType`, `printerName`, `printerMacAddress`.

Snackbar sukses yang muncul sebelum simpan selesai:
- `order_methods_sheet.dart:44-62`, `payment_methods_sheet.dart:49-68`, `shipping_methods_sheet.dart:45-63`: `_save()` sinkron, `Navigator.pop` lalu SnackBar hijau tanpa menunggu `updateSettings`. Pola benar sudah ada di `outlet_settings_sheet.dart:49-92` (async, cek `saved`, pesan gagal merah).
- `tax_settings_screen.dart:396-404`, `:605-610`, `:804-810`, `:1005-1011`: `_recordAuditAndSave` dipanggil tanpa `await`, lalu pop dan SnackBar hijau.
- `receipt_display_edit_sheets.dart:205-223`, `:431-445`, `:653-667`: `updateReceiptSettings` bertipe `void` (`settings_provider.dart:628-640`) membungkus `updateSettings` yang async, jadi SnackBar selalu hijau.

Audit pajak: `tax_settings_screen.dart:18-22` mengembalikan `'$name - Pemilik'` untuk semua peran. `StoreRole.labelOf` sudah ada (`permissions.dart:201`) dan `currentRoleProvider` sudah ada (`rbac_provider.dart:147`).

Audit waktu: `:1041-1043` memakai fallback karangan `'02 Jun 2025 pukul 13:22'` saat belum pernah diubah. Ini melanggar R-17 (angka tanpa sumber).

**Perubahan**
1. Hapus tile "Metode Transaksi" (`settings_screen.dart:298-303`) dan "Metode Pengiriman" (`:336-343`), beserta `order_methods_sheet.dart` dan `shipping_methods_sheet.dart`.
2. Tile "Metode Pembayaran" (`:304-309`) diganti tile "Rekening Transfer" dengan subjudul `bankName` dan nomor rekening bertopeng. Sheet baru `bank_account_sheet.dart` hanya memuat tiga field rekening, `_save()` async dengan tombol nonaktif selama menyimpan, SnackBar hanya setelah `saved == true`, dan pesan gagal merah saat `saved == false`.
3. `tax_settings_screen.dart`: hapus kartu Biaya Layanan (`:1097-1108`), kartu Biaya Kemasan (`:1112-1123`), tombol "Biaya Tambahan" (`:1127-1155`), dan seluruh blok "Perhitungan Pajak" berisi dua pilihan Exclusive/Inclusive (`:252-375`). Blok itu hanya punya dua kemungkinan dan satu di antaranya dihapus, jadi menyisakan satu kartu radio yang selalu terpilih dan tidak mengubah apa pun. Sisakan kartu Pajak dengan nama, tarif, aktif/tidak, dan tombol Atur. Subjudul pajak tidak lagi menyebut "termasuk/tambahan": `settings_screen.dart:266-268` menjadi `'${settings.taxName} ${settings.taxRate.toStringAsFixed(0)}%'` dan `tax_settings_screen.dart:1085-1087` menjadi `'Berlaku atas harga produk.'`.
4. `_recordAuditAndSave` mengembalikan `Future<bool>`; setiap pemanggil `await` lalu pop dan SnackBar hanya bila berhasil. Saat gagal, sheet tetap terbuka dan pesan galat tampil.
5. `_getCurrentAuditUser` memakai `StoreRole.labelOf(ref.read(currentRoleProvider))` sehingga peran yang tertulis sesuai akun yang menyimpan.
6. Fallback waktu audit diganti teks "Belum pernah diubah" saat kosong.
7. Hapus field dekoratif dari `SettingsState`, `copyWith`, daftar kunci prefs (`:202-241`), pemuatan (`:310-335`), dan penyimpanan (`:482-542`). Hapus `updateOrderMethods`, `updateShippingMethods`; `updatePaymentMethods` menyusut menjadi `updateBankAccount`; `updateReceiptSettings` menjadi `Future<bool>`.
8. Hapus komentar penanda kartu di `tax_settings_screen.dart` yang ikut terhapus bersama kartunya, dan komentar narasi di `receipt_display_edit_sheets.dart:7-8` yang menjelaskan niat, bukan perilaku.

**Alasan**
D-10 memutuskan opsi (a): sembunyikan sampai berfungsi. Setelah UI-nya hilang, field dan kunci prefs tidak punya pembaca kedua, jadi dibuang (tidak ada abstraksi atau state tanpa pemakai kedua). Snackbar hijau sebelum simpan adalah klaim palsu ke pengguna, bertentangan dengan C-5 "evidence over claims". Audit "- Pemilik" menulis fakta yang salah.

**Uji**
- Ubah `test/screens/settings/settings_permission_test.dart`: label "Metode Transaksi", "Metode Pembayaran", "Metode Pengiriman" keluar dari daftar yang diharapkan; "Rekening Transfer" masuk; assertion "Terkunci" berubah menjadi `findsNothing`.
- Ubah `test/layout/phase3_responsive_test.dart:478-480`: assertion "Terkunci" diganti assertion "Rekening Transfer" dan "Format Struk".
- Baru: `test/screens/settings/bank_account_sheet_test.dart` (simpan sukses menutup sheet dan menampilkan konfirmasi; simpan gagal tetap membuka sheet dan menampilkan pesan galat), `test/screens/settings/tax_audit_test.dart` (peran Manajer tertulis "Manajer", waktu kosong menampilkan "Belum pernah diubah"), dan `test/providers/settings_state_test.dart` (field dekoratif tidak lagi ada di `SettingsState`).

---

### T3. `P-12`: filter Stok Opname

**Skill dipakai:** `antislop-copywriting` (label chip memakai bahasa Indonesia datar, bukan nama status server mentah seperti `awaiting_approval`), `antislop-human` (status dibedakan lewat label teks, bukan hanya warna chip).

**Kondisi sekarang**
- `lib/features/stock_opname/screens/stock_opname_list_screen.dart:113-146` chip: `Semua`, `Draft` (`draft`), `Berlangsung` (`in_progress`), `Selesai` (`completed`), `Dibatalkan` (`cancelled`).
- Filter `:48-54` membandingkan `s.status == _selectedStatus` persis.
- Server (`supabase/migrations/20261103000500_phase2_05_stock_opname.sql:19-24`) mengizinkan `draft, counting, in_progress, review, recount, awaiting_approval, posted, completed, cancelled`. Transisi nyata memakai `counting` (`:174`), `awaiting_approval` (`:357`), `recount` (`:411`), `posted` (`:695`), `cancelled` (`:540`). `in_progress` dan `completed` hanya nilai lama.
- Akibatnya sesi baru tidak muncul di chip mana pun selain "Semua".

**Perubahan**
Chip baru dengan himpunan status, bukan satu nilai:
`Semua`, `Draft` = {draft}, `Menghitung` = {counting, in_progress}, `Review` = {review}, `Menunggu persetujuan` = {awaiting_approval}, `Hitung ulang` = {recount}, `Selesai` = {posted, completed}, `Dibatalkan` = {cancelled}.

Kata yang dipakai chip sama dengan `StockOpnameSession.statusLabel` (`lib/models/stock_opname_session.dart:92-113`) yang sudah dipakai badge tiap baris, jadi chip dan badge tidak memakai istilah berbeda untuk status yang sama. Bedanya hanya `Review`: `statusLabel` mengembalikan `'Review'`, dan itu dipertahankan karena sudah tampil di badge.

**Alasan**
Chip harus mencerminkan status server yang benar-benar dipakai, sambil tetap menampilkan baris lama supaya data historis tidak hilang dari daftar. Label Indonesia datar tanpa istilah teknis, sesuai `antislop-copywriting`.

**Uji**
Baru `test/features/stock_opname/stock_opname_filter_test.dart`: sesi `counting` muncul di "Menghitung", sesi `posted` muncul di "Selesai", sesi `in_progress` lama tetap muncul di "Menghitung", sesi `awaiting_approval` muncul di "Menunggu persetujuan", dan "Semua" menampilkan seluruh sesi.

---

### T4. `P-13`: tile "Presensi Karyawan" terkunci permanen

**Skill dipakai:** `antislop-ui` ("Non-Functional Controls": `onTap` yang hanya menampilkan SnackBar diganti navigasi nyata), `antislop-human` ("Color-Only Feedback": badge abu-abu "Terkunci" adalah satu-satunya penanda status dan menyesatkan).

**Kondisi sekarang**
- `settings_screen.dart:429-449`: tile berbadge "Terkunci" dengan subjudul "Pencatatan absensi & shift (Dalam Pemeliharaan)" dan `onTap` yang hanya menampilkan SnackBar.
- Modulnya aktif: `config/feature_flags.dart:17` `isAbsensiEnabled = true`, rute `/absensi` ada (`app_router.dart:211-215`), kebijakan akses `route_access_policy.dart:164-173` memakai `Perm.attendanceView` dan `Perm.attendanceReport`.
- Drawer dan rail sudah menampilkan "Absensi" tanpa kunci (`app_navigation.dart:193-205`).

**Perubahan**
Tile tetap di dalam section "TIM & HAK AKSES" (sudah dijaga `Perm.staffManage` di `settings_screen.dart:392`), berjudul "Presensi Karyawan", subjudul "Absensi harian dan rekap kehadiran", tanpa badge, dan `onTap` membuka `context.push('/absensi')`. Tidak ada gerbang izin tambahan di tile.

**Alasan**
Dua pintu ke modul yang sama memberi status berbeda. Label "Terkunci" pada modul aktif adalah informasi palsu. Rute tujuan sudah dijaga `route_access_policy.dart:164-168` dengan `Perm.attendanceView`, jadi gerbang kedua di tile tidak punya pemakai kedua: kelima peran bawaan (`permissions.dart:85-165`) semuanya memegang `attendance.view`, sehingga gerbang itu tidak pernah berbeda hasilnya. Menambahkannya hanya menciptakan kode yang tidak pernah dieksekusi. `antislop-ui` "Non-Functional Controls": kontrol yang hanya memunculkan SnackBar diganti perilaku nyata. `antislop-human` "Color-Only Feedback": status modul tidak lagi dibedakan lewat badge abu-abu tanpa teks yang menjelaskan.

**Uji**
`test/screens/settings/settings_permission_test.dart`: pemilik dan manajer melihat tile "Presensi Karyawan" dan tidak ada teks "Terkunci" di layar. Kasir tidak melihat tile karena section "TIM & HAK AKSES" memang butuh `staff.manage`. Tambah `test/features/attendance/attendance_settings_tile_test.dart` yang menekan tile dan memastikan rute `/absensi` dibuka.

---

### T5. `P-14`: tombol menu di lima layar ponsel

**Skill dipakai:** `antislop-layoutmobile` ("The Bare Hamburger": menu tanpa label tidak ditemukan pengguna, jadi tombol diberi nama "Buka menu"; "Under-Sized Targets": ukuran tombol 42x42 dengan padding `leading`), `antislop-human` ("Icon-Only Control With No Name": `Tooltip` + `Semantics` memberi nama pada kontrol ikon).

**Kondisi sekarang**
Kelima layar berada di dalam `ShellRoute` (`app_router.dart:189-270`) dan memakai `Scaffold` sendiri dengan `AppBar` tanpa `leading`:

| Layar | Baris `AppBar` |
|---|---|
| `lib/features/purchasing/screens/purchase_list_screen.dart` | 34 |
| `lib/features/stock_opname/screens/stock_opname_list_screen.dart` | 28 |
| `lib/features/inventory/screens/stock_movement_screen.dart` | 47 |
| `lib/features/cash_shift/screens/cash_shift_screen.dart` | 45 |
| `lib/features/rbac/screens/manage_access_screen.dart` | 75 |

`AppHamburgerButton` (`lib/widgets/hamburger_button.dart:22-92`) sudah menangani ponsel dan tablet: pada tablet ia mengembalikan `SizedBox.shrink()` (`:40`), dan `openAppDrawer` (`:10-19`) jatuh ke `MainShell.openDrawer()` saat `Scaffold` lokal tidak punya drawer. Belum ada `Tooltip` atau nama aksesibilitas pada tombol ini.

**Perubahan**
1. Kelima layar mendapat `leading: context.isTablet ? null : const Padding(padding: EdgeInsets.only(left: 8), child: AppHamburgerButton())`.
2. `hamburger_button.dart` dibungkus `Tooltip(message: 'Buka menu')` dengan `Semantics(button: true, label: 'Buka menu')` supaya kontrol ikon punya nama.

**Alasan**
Tanpa `leading`, pengguna ponsel hanya bisa keluar lewat gestur tepi yang tidak terlihat. `antislop-layoutmobile` "The Bare Hamburger" meminta menu tetap ditemukan, dan `antislop-human` "Icon-Only Control With No Name" meminta kontrol ikon punya nama. Di tablet `leading` dibiarkan `null` agar tidak menyisakan celah kosong.

**Uji**
`test/layout/pk07_layout_test.dart`: pada 320, 360, 390, 600, 840, 1024 dan skala 1.0/1.3/2.0, kelima layar menampilkan `find.byTooltip('Buka menu')` pada lebar ponsel dan tidak menampilkannya pada tablet. Tambah satu test tekan pada 360: drawer terbuka.

---

### T6. `P-17`: transaksi void tetap terlihat

**Skill dipakai:** `antislop-human` ("Color-Only Feedback": status void tidak boleh dibedakan lewat warna saja, jadi ada badge teks "Dibatalkan" dan nominal dicoret), `antislop-copywriting` (label "Dibatalkan" dan teks alasan pembatalan memakai kalimat datar).

**Kondisi sekarang**
- `lib/services/transaction_service.dart:145` `.eq('status', 'completed')` pada `fetchTransactions`. Kolom void sudah diambil (`:21-25`: `status`, `voided_at`, `voided_by`, `void_reason`).
- `lib/models/transaction.dart:66` sudah punya `isVoided`.
- `lib/screens/dashboard/widgets/transaction_tile.dart:33-159` tidak punya penanda void: hanya label metode bayar, nominal, waktu, dan status pembayaran.
- `transaction_detail_sheet.dart:595` menyembunyikan tombol Batalkan untuk transaksi void, tetapi tidak menampilkan alasan atau waktu pembatalan.
- Server mengizinkan status `completed` dan `voided` (`20261108000000_phase2_07_security_forward_fix.sql:399`). RLS `PK03 transaction view` (`20261115000000_phase2_11_data_hardening.sql:193-208`) tidak memfilter status, jadi baris void tetap terbaca oleh pemegang `reports.view`.
- Total laporan tidak terpengaruh: angka berasal dari RPC (`get_financial_day_summary` dan turunannya), bukan dari daftar ini.

**Perubahan**
1. `fetchTransactions` mendapat parameter `bool includeVoided = false`. Saat `true`, filter menjadi `.inFilter('status', ['completed', 'voided'])`.
2. `filteredTransactionsProvider` (`transaction_provider.dart:91-103`) memakai `includeVoided: true`. Pemakai lain (`fetchTodayTransactions`, `reportTransactionsProvider`) tetap `false`.
3. `TransactionTile` menampilkan penanda untuk baris void: nominal dicoret, badge "Dibatalkan" dengan ikon, dan baris waktu memakai warna netral. Warna tidak dipakai sendirian (ada teks dan ikon).
4. `TransactionDetailSheet` menampilkan blok pembatalan berisi alasan dan waktu saat `transaction.isVoided`.

**Alasan**
P-17 menyatakan jejak void hilang dari UI. Menampilkannya di layar riwayat sudah cukup; mencampurnya ke dashboard "transaksi terakhir" dan ekspor akan membuat daftar tidak cocok dengan total yang sudah mengecualikan void. Penanda wajib punya teks, bukan hanya warna (`antislop-human` "Color-Only Feedback").

**Uji**
Baru `test/screens/transaction_tile_void_test.dart`: baris void menampilkan "Dibatalkan" dan nominal dicoret; baris normal tidak. Baru `test/services/transaction_service_filter_test.dart` dengan `MockClient` (pola yang sudah dipakai `test/features/attendance/attendance_repository_rpc_test.dart:14-38`): query tanpa `includeVoided` mengirim `status=eq.completed`, dengan `includeVoided` mengirim `status=in.(completed,voided)`. Tambah kasus di `test/screens/transaction_detail_permission_test.dart` untuk blok pembatalan.

---

### T7. `P-19`: nama pesanan default "Dine In"

**Skill dipakai:** `antislop` R-17 (data karangan dilarang: "MEJA #04" dan "Dine In" tidak punya sumber), `antislop-copywriting` (baris tanpa isi tidak dicetak, bukan diisi placeholder).

**Kondisi sekarang**
- `receipt_bluetooth_printer.dart:64-66`: `resolvedOrder` jatuh ke `'Dine In'`. Nilai itu dipakai di tiga tempat: header tiket dapur `:72`, baris "Meja / Order" pada tagihan `:137`, dan baris "Order Mode" pada struk pembayaran `:234`.
- `receipt_pdf_printer.dart:34-36`: `resolvedOrder` jatuh ke `'Dine In'`, dipakai di header tiket dapur `:81`. PDF tidak punya baris "Order Mode" terpisah.
- `receipt_preview.dart:1063-1068` dan `:1339-1344`: baris "Order Mode" selalu dicetak dengan fallback `'Dine In'`.
- `receipt_preview.dart:777-780`: header tiket dapur memakai fallback karangan `'MEJA #04 (DINE IN)'`.
- `cart_screen.dart:1956` dan `:2103` mengirim `activeOrderName ?? 'Dine In'`.

**Perubahan**
1. `receipt_bluetooth_printer.dart` dan `receipt_pdf_printer.dart` tidak lagi memakai fallback `'Dine In'`: `resolvedOrder` menjadi `orderName?.trim()` dan boleh `null`. Header tiket dapur hanya mencetak nama bila ada, baris "Meja / Order" dan "Order Mode" hanya dicetak bila nama tidak kosong.
2. `receipt_preview.dart`: baris "Order Mode" (`:1063-1068`, `:1339-1344`) hanya dirender bila nama pesanan tidak kosong. Header tiket dapur (`:777-780`) hanya mencetak nama bila ada; tanpa nama, hanya `'TIKET: <invoice>'` yang tampil.
3. `cart_screen.dart:1956` dan `:2103` mengirim `activeOrderName` apa adanya (boleh `null`).

**Alasan**
Setelah T2 menghapus pengaturan Dine In, tidak ada lagi sumber yang menyatakan pesanan adalah Dine In. Mencetak "MEJA #04" untuk pesanan yang tidak punya meja adalah data karangan (R-17). Menghilangkan baris kosong lebih jujur daripada mencetak label yang tidak berlaku (`antislop-copywriting`: teks tanpa isi tidak ditulis).

**Uji**
Baru `test/services/receipt_order_name_test.dart`: dengan `orderName` kosong, teks struk tidak memuat "Dine In", "MEJA #04", atau label "Order Mode"/"Meja / Order"; dengan `orderName` terisi, baris tersebut muncul. Diuji untuk pratinjau (widget), printer Bluetooth (dengan kanal cetak tiruan), dan PDF (memeriksa teks dokumen).

---

### T8. `P-20`: util pesan galat terpusat

**Skill dipakai:** `antislop-code` (delapan salinan regex dan komentar janji `:219-222` diganti satu util; komentar dekoratif dibuang), `antislop-copywriting` (pesan galat ditulis sebagai kalimat yang memberi tindakan, tanpa kode SQL dan tanpa istilah teknis).

**Kondisi sekarang**
Regex `RegExp(r'message: ([^,\n]+)')` disalin di 8 tempat:

| Berkas | Baris |
|---|---|
| `lib/providers/rbac_provider.dart` | 194-199 |
| `lib/providers/branch_provider.dart` | 144-149 |
| `lib/providers/register_provider.dart` | 205-210 |
| `lib/features/cash_shift/providers/cash_shift_providers.dart` | 307-312 |
| `lib/services/stock_opname_service.dart` | 233-238 |
| `lib/features/purchasing/providers/purchasing_providers.dart` | 237-242 |
| `lib/features/rekap_kas/repositories/rekap_kas_repository.dart` | 223-243 (komentar `:219-222` sudah menyebut "Pemetaan pesan terpusat menyusul di PK-07") |
| `lib/screens/dashboard/widgets/transaction_detail_sheet.dart` | 691-704 |

Teks mentah yang menampilkan objek exception ke pengguna: 37 situs di 25 berkas. Dihitung dengan `Select-String` atas `$(e|err|error|errorMessage)`: 70 situs di 37 berkas, lalu membuang 31 situs yang hanya menulis ke `AppLogger`/`debugPrint` dan dua situs yang sudah memakai `String` pesan jadi (`register_screen.dart:68`, `product_form_screen.dart:273`). 70 - 31 - 2 = 37. `main.dart:40` ikut terbuang bersama `debugPrint` di `:32`; layar crash pra-aplikasi itu dicatat di bagian 6.

| Berkas | Baris |
|---|---|
| `lib/features/attendance/screens/attendance_screen.dart` | 758, 1132 |
| `lib/features/attendance/screens/daily_recap_screen.dart` | 455 |
| `lib/features/attendance/screens/manage_employees_screen.dart` | 343, 441 |
| `lib/features/attendance/widgets/edit_employee_sheet.dart` | 305, 465, 606 |
| `lib/features/attendance/widgets/employee_branch_sheet.dart` | 93 |
| `lib/features/cash_shift/screens/cash_shift_screen.dart` | 79, 104, 807, 851 |
| `lib/features/inventory/screens/stock_movement_screen.dart` | 107 |
| `lib/features/purchasing/screens/purchase_detail_screen.dart` | 53, 97 |
| `lib/features/purchasing/screens/purchase_form_screen.dart` | 171 |
| `lib/features/purchasing/screens/purchase_list_screen.dart` | 117, 320 |
| `lib/features/rbac/screens/manage_access_screen.dart` | 141 |
| `lib/features/rekap_kas/screens/add_expense_screen.dart` | 702 |
| `lib/features/rekap_kas/screens/manage_categories_screen.dart` | 332 |
| `lib/features/rekap_kas/screens/rekap_kas_screen.dart` | 1346 |
| `lib/features/rekap_kas/screens/riwayat_screen.dart` | 163 |
| `lib/features/stock_opname/screens/stock_opname_detail_screen.dart` | 79, 126 |
| `lib/features/stock_opname/screens/stock_opname_list_screen.dart` | 86, 321 |
| `lib/features/stock_opname/screens/stock_opname_review_screen.dart` | 54, 105 |
| `lib/screens/dashboard/all_transactions_screen.dart` | 332 |
| `lib/screens/dashboard/widgets/tablet_low_stock_card.dart` | 68 |
| `lib/screens/pos/cart_screen.dart` | 2110 |
| `lib/screens/pos/pos_screen.dart` | 459 |
| `lib/screens/pos/widgets/open_shift_gate.dart` | 95 |
| `lib/screens/products/product_list_screen.dart` | 359 |
| `lib/screens/settings/sheets/printer_settings_sheet.dart` | 75 |

**Perubahan**
1. Berkas baru `lib/utils/app_error_message.dart`:
   - `String userMessage(Object error, {String? permissionDenied, String? notFound})` menggantikan isi `RekapKasRepository.serverMessage` apa adanya (kode `0A000`, `42501`, `P0002`, lalu pesan server).
   - `String serverDetail(Object error)` mengembalikan pesan server tanpa pembungkus exception, untuk konteks yang memang perlu detail teknis (log dan panel galat).
   - `bool isNetworkError(Object error)` memusatkan daftar penanda jaringan yang sekarang ada di `cash_shift_providers.dart:257-263`.
2. Semua 37 situs teks mentah diganti `userMessage(...)` dengan pesan izin dan pesan tidak ditemukan yang spesifik per layar. Situs yang sudah memakai `String` pesan jadi (`register_screen.dart:68`, `product_form_screen.dart:273`) tidak diubah.
3. Delapan salinan regex menjadi delegasi satu baris ke util. `RekapKasRepository.serverMessage` dipertahankan sebagai pembungkus tipis supaya `test/features/rekap_kas/rekap_kas_repository_test.dart` tetap menguji perilaku yang sama.
4. `cash_shift_screen.dart:805-807` dan `:849-851` mempertahankan pesan izin khususnya, tetapi memakai `userMessage` untuk cabang lainnya.
5. Komentar `:219-222` di `rekap_kas_repository.dart` dihapus karena janjinya sudah dijalankan.

**Alasan**
Pesan `PostgrestException(message: ..., code: ..., details: ...)` yang tampil ke pengguna adalah kebocoran teknis dan tidak memberi tindakan. Satu util menghapus delapan salinan dan membuat perilaku izin konsisten. Teks baru ditulis datar tanpa istilah teknis (`antislop-copywriting`), dan komentar dekoratif dibuang (`antislop-code`).

**Uji**
Baru `test/utils/app_error_message_test.dart`: `42501` memakai pesan izin yang diberikan, `42501` tanpa pesan khusus memakai teks umum, `0A000` meminta memperbarui aplikasi, `P0002` memakai pesan tidak ditemukan, `SocketException` dikenali `isNetworkError`, dan pesan tanpa pembungkus dikembalikan apa adanya. Test lama `rekap_kas_repository_test.dart` harus tetap lulus tanpa perubahan.

---

## 2. Daftar berkas

### 2.1 Dibuat

| Berkas | Isi |
|---|---|
| `lib/utils/app_error_message.dart` | util pesan galat terpusat (T8) |
| `lib/screens/settings/sheets/bank_account_sheet.dart` | sheet rekening tiga field, simpan async (T2) |
| `test/layout/pk07_layout_test.dart` | matriks T9 |
| `test/utils/app_error_message_test.dart` | T8 |
| `test/screens/settings/bank_account_sheet_test.dart` | T2 |
| `test/screens/settings/tax_audit_test.dart` | T2 |
| `test/providers/settings_state_test.dart` | T2 |
| `test/features/stock_opname/stock_opname_filter_test.dart` | T3 |
| `test/features/attendance/attendance_settings_tile_test.dart` | T4 |
| `test/screens/transaction_tile_void_test.dart` | T6 |
| `test/services/transaction_service_filter_test.dart` | T6 |
| `test/services/receipt_order_name_test.dart` | T7 |

### 2.2 Diubah

| Berkas | Item |
|---|---|
| `lib/screens/auth/login_screen.dart` | T1 |
| `lib/screens/settings/settings_screen.dart` | T2, T4 |
| `lib/screens/settings/tax_settings_screen.dart` | T2 |
| `lib/screens/settings/sheets/receipt_display_edit_sheets.dart` | T2 |
| `lib/providers/settings_provider.dart` | T2 |
| `lib/widgets/hamburger_button.dart` | T5 |
| `lib/features/purchasing/screens/purchase_list_screen.dart` | T5, T8 |
| `lib/features/stock_opname/screens/stock_opname_list_screen.dart` | T3, T5, T8 |
| `lib/features/inventory/screens/stock_movement_screen.dart` | T5, T8 |
| `lib/features/cash_shift/screens/cash_shift_screen.dart` | T5, T8 |
| `lib/features/rbac/screens/manage_access_screen.dart` | T5, T8 |
| `lib/services/transaction_service.dart` | T6 |
| `lib/providers/transaction_provider.dart` | T6 |
| `lib/screens/dashboard/widgets/transaction_tile.dart` | T6 |
| `lib/screens/dashboard/widgets/transaction_detail_sheet.dart` | T6, T8 |
| `lib/screens/dashboard/all_transactions_screen.dart` | T6, T8 |
| `lib/services/receipt/receipt_preview.dart` | T7 |
| `lib/services/receipt/receipt_bluetooth_printer.dart` | T7 |
| `lib/services/receipt/receipt_pdf_printer.dart` | T7 |
| `lib/screens/pos/cart_screen.dart` | T7, T8 |
| `lib/providers/rbac_provider.dart` | T8 |
| `lib/providers/branch_provider.dart` | T8 |
| `lib/providers/register_provider.dart` | T8 |
| `lib/features/cash_shift/providers/cash_shift_providers.dart` | T8 |
| `lib/services/stock_opname_service.dart` | T8 |
| `lib/features/purchasing/providers/purchasing_providers.dart` | T8 |
| `lib/features/rekap_kas/repositories/rekap_kas_repository.dart` | T8 |
| `lib/features/rekap_kas/screens/rekap_kas_screen.dart` | T8 |
| `lib/features/rekap_kas/screens/riwayat_screen.dart` | T8 |
| `lib/features/rekap_kas/screens/add_expense_screen.dart` | T8 |
| `lib/features/rekap_kas/screens/manage_categories_screen.dart` | T8 |
| `lib/features/attendance/screens/attendance_screen.dart` | T8 |
| `lib/features/attendance/screens/daily_recap_screen.dart` | T8 |
| `lib/features/attendance/screens/manage_employees_screen.dart` | T8 |
| `lib/features/attendance/widgets/edit_employee_sheet.dart` | T8 |
| `lib/features/attendance/widgets/employee_branch_sheet.dart` | T8 |
| `lib/features/stock_opname/screens/stock_opname_detail_screen.dart` | T8 |
| `lib/features/stock_opname/screens/stock_opname_review_screen.dart` | T8 |
| `lib/features/purchasing/screens/purchase_detail_screen.dart` | T8 |
| `lib/features/purchasing/screens/purchase_form_screen.dart` | T8 |
| `lib/screens/pos/widgets/open_shift_gate.dart` | T8 |
| `lib/screens/pos/pos_screen.dart` | T8 |
| `lib/screens/products/product_list_screen.dart` | T8 |
| `lib/screens/dashboard/widgets/tablet_low_stock_card.dart` | T8 |
| `lib/screens/settings/sheets/printer_settings_sheet.dart` | T8 |

Berkas test lama yang diubah ada di bagian 4: `test/layout/auth_forms_test.dart`, `test/screens/settings/settings_permission_test.dart`, `test/layout/phase3_responsive_test.dart`, dan tambahan kasus di `test/screens/transaction_detail_permission_test.dart`.

### 2.3 Dihapus

| Berkas | Alasan |
|---|---|
| `lib/screens/settings/sheets/order_methods_sheet.dart` | seluruh isinya dekoratif (Dine In, Take Away, Delivery, jam buka) |
| `lib/screens/settings/sheets/shipping_methods_sheet.dart` | seluruh isinya dekoratif (ambil sendiri, kurir, tarif) |
| `lib/screens/settings/sheets/payment_methods_sheet.dart` | diganti `bank_account_sheet.dart`; toggle QRIS/Transfer tidak dipakai kasir |

Tidak ada migration yang dibuat atau diubah. Tidak ada berkas `supabase/` yang disentuh.

---

## 3. Risiko regresi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Menghapus field dekoratif mengubah bentuk `SettingsState` | konstruktor `SettingsState(...)` dengan argumen bernama di test lama gagal kompilasi | Semua pemakaian memakai `SettingsState.initial().copyWith(...)`; `grep` atas `serviceFee|packagingFee|taxInclusive|dineIn|takeAway|qrisEnabled|transferEnabled|selfPickup|courierEnabled|openingHours|standardDeliveryFee` di `test/` tidak menemukan satu pun. `flutter analyze` menjadi gerbang pertama. |
| Prefs lama berisi kunci dekoratif | kunci lama tertinggal di perangkat | kunci itu tidak dibaca lagi; tidak ada data bisnis di dalamnya. Tidak ada migrasi penghapusan agar diff tetap kecil. |
| `includeVoided` hanya di layar riwayat | daftar void tidak muncul di dashboard dan ekspor | disengaja: total laporan mengecualikan void, jadi daftar di tempat lain tetap konsisten dengan total |
| Penanda void memakai coretan | nominal sulit dibaca pada skala besar | nominal tetap dicetak penuh dengan `TextDecoration.lineThrough` dan badge teks; diuji pada skala 2.0 |
| Delapan delegasi util T8 mengubah teks galat | pengguna melihat teks berbeda dari sebelumnya | perilaku `RekapKasRepository.serverMessage` dipertahankan persis dan diuji test lama; teks baru hanya menggantikan `'Gagal ...: $e'` |
| `leading` pada `AppBar` menambah tinggi | overflow pada skala 2.0 di 320 px | `leading` hanya ikon 42 px, judul memakai `Text` bawaan yang sudah `ellipsis`; diuji di matriks T9 |
| `Tooltip` pada tombol menu | `find.byTooltip` baru di test, bukan regresi | tidak mengubah tata letak, hanya membungkus |
| `_recordAuditAndSave` menjadi async | urutan pop dan SnackBar berubah | memakai `mounted` dan `ScaffoldMessenger` yang ditangkap sebelum `await`, pola yang sudah dipakai `outlet_settings_sheet.dart:53-54` |
| `updateReceiptSettings` menjadi `Future<bool>` | pemanggil lama yang tidak `await` | hanya tiga pemanggil, semuanya di `receipt_display_edit_sheets.dart` dan ikut diubah |

---

## 4. Test lama yang berubah

Tidak ada test yang dihapus. Setiap perubahan di bawah ini disebut alasannya.

| Berkas | Baris | Perubahan | Alasan |
|---|---|---|---|
| `test/layout/auth_forms_test.dart` | 44 | `expect(find.text('Ingat Saya'), findsOneWidget)` menjadi `findsNothing` untuk "Ingat Saya" dan "Masuk dengan Biometrik" | kontrolnya memang dihapus di T1; assertion lama mengunci keberadaan kontrol mati |
| `test/screens/settings/settings_permission_test.dart` | 142, 143, 146 | "Metode Transaksi", "Metode Pembayaran", "Metode Pengiriman" keluar dari daftar label yang diharapkan; "Rekening Transfer" masuk di posisi yang sama | tile dekoratif dihapus di T2 |
| `test/screens/settings/settings_permission_test.dart` | 156-159 | komentar "Satu-satunya badge Terkunci yang sah..." dan `expect(find.text('Terkunci'), findsOneWidget)` diganti `expect(find.text('Terkunci'), findsNothing)`; assertion "Presensi Karyawan" tetap | T4 menghapus badge kunci permanen |
| `test/screens/settings/settings_permission_test.dart` | 185, 186, 188 | tiga label dekoratif keluar dari daftar label tersembunyi; "Rekening Transfer" masuk | daftar label berubah karena T2 |
| `test/screens/settings/settings_permission_test.dart` | 199-201 | komentar "Badge Terkunci hanya milik modul Presensi Karyawan" dan `expect(find.text('Terkunci'), findsOneWidget)` diganti `findsNothing` | tidak ada lagi badge itu di layar |
| `test/layout/phase3_responsive_test.dart` | 478-480 | komentar "P3-06: Presensi Karyawan locked honestly" dan assertion "Terkunci" diganti assertion "Rekening Transfer" dan "Format Struk"; assertion "Presensi Karyawan" tetap | kunci itu sudah tidak jujur setelah T4 |

Test yang diperiksa dan **tidak** berubah: `test/widgets/app_navigation_catalog_test.dart` (kunci `Absensi` saat flag dimatikan tetap sah), `test/features/stock_opname/stock_opname_permission_test.dart` (hanya menguji judul "Stok Opname" dan tombol "Sesi Baru", bukan `leading`), `test/layout/phase2_layout_test.dart:204-214` (hanya memeriksa `tester.takeException()`, jadi penambahan `leading` tidak mengubah assertion; kalau `leading` memicu overflow, test ini yang menangkapnya lebih dulu), `test/features/rekap_kas/rekap_kas_repository_test.dart` (perilaku `serverMessage` dipertahankan), `test/features/cash_shift/cash_shift_screen_test.dart:518-536` (pesan izin 42501 dipertahankan), `test/services/report_excel_service_test.dart` (ekspor tidak berubah), `test/screens/pos/cart_canonical_receipt_test.dart` (tanda tangan presenter tidak berubah).

---

## 5. Rencana T9: matriks layout

Berkas: `test/layout/pk07_layout_test.dart`.

Matriks utama: 6 lebar x 3 skala teks = 18 kombinasi.

| Lebar x tinggi | Perangkat yang diwakili |
|---|---|
| 320 x 640 | ponsel kecil |
| 360 x 800 | ponsel kompak |
| 390 x 844 | ponsel standar |
| 600 x 960 | tablet 7 inci portrait |
| 840 x 1112 | tablet 10 inci portrait |
| 1024 x 768 | tablet 10 inci landscape |

Skala teks: 1.0, 1.3, 2.0.

Tambahan lanskap ponsel 844 x 390, dijalankan untuk seluruh layar di bawah ini, bukan hanya satu layar.

Layar yang diuji pada setiap kombinasi:

| Layar | Yang diperiksa |
|---|---|
| Login | tidak ada overflow, "Masuk" terlihat, "Lupa kata sandi?" terlihat, "Ingat Saya" dan "Masuk dengan Biometrik" tidak ada |
| Pengaturan | tidak ada overflow, "Rekening Transfer" dan "Format Struk" terlihat, tidak ada "Terkunci" |
| Pembelian | `find.byTooltip('Buka menu')` ada saat `shortestSide < 600`, tidak ada saat `>= 600` |
| Stok Opname | idem, ditambah chip "Menunggu persetujuan" terlihat |
| Mutasi Stok | idem |
| Shift Kasir | idem |
| Kelola Akses | idem |
| Riwayat Transaksi | tidak ada overflow, badge "Dibatalkan" terbaca pada baris void |
| Struk (`ReceiptPreviewDialog`) | tidak ada overflow pada 320 dan skala 2.0, tidak memuat "Dine In" saat nama pesanan kosong |

Setiap kasus memakai pola `_expectNoException` yang sudah ada di `test/screens/all_transactions_screen_test.dart:64-75` sehingga pesan kegagalan menyebut ukuran dan skala. Jumlah kasus: 9 layar x 18 kombinasi = 162, ditambah 9 kasus lanskap 844x390 = 171 kasus. Angka ini adalah rencana, bukan hasil; jumlah yang benar-benar dijalankan dilaporkan di laporan Fase A.

---

## 6. Temuan di luar lingkup (hanya dilaporkan)

1. `lib/models/stock_opname_session.dart:149-153`: `canPost` berisi cabang mati `? false : false`. Perilakunya setara `status == 'awaiting_approval'`. Tidak diubah karena tidak ada gejala yang dilaporkan; calon perbaikan di PK-08.
2. `lib/models/stock_opname_session.dart:158`: `isFinal` masih menyebut `completed`, status yang tidak pernah ditulis server. `isEditable` (`:163`) hanya meneruskan `canCount`, jadi tidak terpengaruh. Komentar `:162` menandainya sebagai nama lama untuk layar Phase 1, bukan status.
3. `lib/screens/auth/login_screen.dart:442-473` dan `:678-711`: tautan "Hubungi Support" hanya menampilkan SnackBar berisi alamat surel. Sama kelasnya dengan tombol biometrik yang dihapus di T1, tetapi tidak ada di daftar P-xx PK-07.
4. `lib/screens/settings/receipt_display_settings_screen.dart:255-260` dan `:264-267`: pratinjau header struk memakai nilai karangan `'Etoong Coffee & Eatery'` dan `'Jl. Sudirman No. 42, Senayan, Jakarta Selatan'` saat toko belum mengisi data. Melanggar R-17.
5. `lib/screens/dashboard/all_transactions_screen.dart:332`: panel galat memakai teks `'Error: $e'`. Sudah masuk T8.
6. `lib/services/receipt/receipt_preview.dart:648-671`: tombol "Simpan PDF" memanggil `ReceiptPdfPrinter.printPdf` yang membuka dialog cetak sistem, bukan berbagi berkas (`P-18`). Tetap kelas 2 dan tidak diubah di PK-07.
7. `lib/features/devices/screens/device_login_screen.dart:150`: teks "Terkunci" di layar login perangkat adalah status PIN karyawan yang sah, bukan bug. Tidak disentuh.

---

## 7. Pertanyaan untuk PO

1. **T2, tile rekening.** Nama bank dan nomor rekening tetap dipakai di struk, dan satu-satunya tempat mengubahnya sekarang ada di dalam sheet "Metode Pembayaran". Usul saya: tile itu berganti nama menjadi "Rekening Transfer" dan sheet-nya hanya berisi tiga field rekening. Setuju, atau rekening dipindah ke layar "Format Struk"?
2. **T2, penghapusan state.** Setelah UI dekoratif hilang, saya menghapus field `dineInEnabled`, `takeAwayEnabled`, `deliveryEnabled`, `openingHours`, `qrisEnabled`, `transferEnabled`, `selfPickupEnabled`, `courierEnabled`, `standardDeliveryFee`, `taxInclusive`, `serviceFee*`, dan `packagingFee*` dari `SettingsState` beserta kunci prefs-nya. Nilai lama di perangkat akan diabaikan, bukan dimigrasikan. Setuju?
3. **T4, tile Presensi.** Usul saya tile membuka `/absensi` tanpa gerbang izin tambahan (section "TIM & HAK AKSES" sudah butuh `staff.manage`, dan rute `/absensi` sudah dijaga `attendance.view`), bukan dihapus. Setuju?
4. **T6, cakupan void.** Usul saya transaksi void hanya muncul di layar "Semua Transaksi" (riwayat), tidak di dashboard "transaksi terakhir", tidak di daftar riwayat laporan, dan tidak di ekspor PDF/Excel, supaya daftar tetap cocok dengan total yang sudah mengecualikan void. Setuju, atau void juga harus muncul di laporan beserta penanda?
5. **T7, nama pesanan.** Setelah pengaturan Dine In hilang, satu-satunya sumber nama pesanan adalah label pesanan tersimpan. Bila kosong, baris "Order Mode" dan header "MEJA #04" tidak dicetak sama sekali. Setuju?
6. **T8, lokasi util.** Usul saya `lib/utils/app_error_message.dart`, dan `RekapKasRepository.serverMessage` tetap ada sebagai pembungkus tipis supaya test lamanya tidak berubah. Setuju?

---

## 8. Rencana gate Fase A

Dijalankan setelah persetujuan PO, sebelum laporan akhir.

Urutan kerja Fase A: test baru ditulis lebih dulu dan dipastikan gagal (`test-driven-development`, "The Iron Law"), baru kode produksi ditulis sampai test itu hijau. Untuk T1, T2, T4, T5 yang mengubah perilaku lama, test lama diubah lebih dulu dan dijalankan untuk melihat kegagalannya, bukan diubah setelah kode selesai.

| Perintah | Target |
|---|---|
| `flutter analyze` | 0 error, 0 warning |
| `flutter test` | seluruh suite lulus, termasuk test baru. Baseline sebelum perubahan: `+1024`. Jumlah akhir dilaporkan apa adanya. |
| `bash tool/verify.sh` | lulus |
| `npm --prefix supabase/tests test` | tetap 504 |
| `npm run test:functions` | tetap 56 |
| `npm --prefix supabase/tests run build:fresh` | 46 sumber, 42 tabel, 193 fungsi (tidak berubah, PK-07 tanpa migration) |
| `git diff --check` | exit 0 |
| `graphify update .` | sukses, jumlah node dilaporkan |

Tidak ada perintah ke `Etoong Dev`. Tidak ada `supabase db push`. Tidak ada commit atau push.

Setelah gate, audit AFTER atas seluruh `git diff` memakai `antislop-code`, `antislop-human`, dan `antislop-copywriting`, mencari kode mati (sheet, field, atau import yang tidak terpakai), komentar pengisi, teks UI berlebihan, dan abstraksi tanpa pemakai kedua. Hasilnya ditulis di bagian tersendiri laporan akhir.

Status yang boleh diklaim setelah gate: `implemented` dan `verified locally`. Bukan `device tested`, bukan `UAT passed`, bukan `production ready`.
