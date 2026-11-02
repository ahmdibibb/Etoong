Dev Plan Kopras — Roadmap Pengembangan v2.0 · Nov 2026

29

Total Task

6

Phase

12

DB Migration

\~18

Estimasi Minggu

Tipe: 🆕 Baru 🔧 Improve

Prioritas: ● Tinggi ● Sedang ● Rendah

Ukuran: S \<2h M 3–5h L 1–2wk

DB butuh migrasi SQL

📦 Stok Opname — Alur Profesional Baru 🔧 Redesign

Alur saat ini (List → Detail → Review) terlalu linear dan tidak mencerminkan proses opname nyata. Berikut alur barunya:

1 · Dashboard Opname → 2 · Buat Sesi Baru → 3 · Pilih Scope Produk → 4 · Hitung Fisik → 5 · Review Selisih → 6 · Finalisasi & Update Stok

Dashboard Opname

Ringkasan sesi aktif, tanggal opname terakhir, total selisih nilai, shortcut buat sesi baru.

Pilih Scope Produk

Opsi: semua produk, per kategori, atau pilih produk manual. Ini mendukung opname parsial yang umum di bisnis nyata.

Layar Hitung Fisik

Tampilkan satu produk per baris. Input qty fisik, sistem auto-isi qty sistem dari DB. Dapat dilanjutkan kapan saja (status `counting`).

Review Selisih

Tabel: Produk | Qty Sistem | Qty Fisik | Selisih | Nilai Selisih. Highlight merah/hijau. Ada tombol koreksi sebelum finalisasi.

ALTER TABLE stock_opname_sessions ADD COLUMN status TEXT DEFAULT 'draft', scope TEXT;\
ALTER TABLE stock_opname_items ADD COLUMN system_qty NUMERIC, variance NUMERIC, variance_value NUMERIC;

Phase 1 — POS Core Enhancement

Layar kasir utama, pembayaran, dan cetak struk

6 task · \~3 minggu ▾

Redesign layout POS: 3-panel (sidebar | produk | cart) 🔧 Improve

Pecah `PosScreen` menjadi tiga panel berjejer: sidebar kiri (ikon kategori vertikal), area grid produk di tengah, panel cart tertanam di kanan. Cart tidak lagi route terpisah — jadi widget inline. Ini adalah perubahan terbesar di phase ini.

pos_screen.dart cart_screen.dart → cart_panel_widget.dart pos_category_sidebar.dart (baru)

● Tinggi L

Jenis Order dropdown di toolbar POS 🆕 Baru

Tambah dropdown di header POS dengan opsi: Dine In, Take Away, Delivery, Pesan Antar. Nilai ini disimpan ke field `order_type` saat transaksi dibuat.

pos_screen.dart transaction_service.dart

● Tinggi S DB

Layar sukses pembayaran yang lengkap 🔧 Improve

Tampilkan: Total Tagihan, Metode Bayar, Uang Diterima, Kembalian. Tiga tombol aksi: *Bagikan Struk*, *Cetak*, *Selesai (Transaksi Baru)*. Saat ini layar sukses masih minimal.

payment_success_screen.dart (baru) pos_screen.dart

● Tinggi M

Modal cetak struk multi-tipe 🔧 Improve

Bottom sheet setelah transaksi selesai dengan opsi: Print Bill (full struk), Print Dapur / Kitchen (item saja), Print Label (nama + harga), Bagikan (teks/PDF ke WhatsApp/Email — Phase 6). Tiap tipe generate format berbeda ke printer.

print_receipt_modal.dart (baru) receipt_service.dart receipt_widgets.dart

● Tinggi M

Simpan draft pesanan (Hold Order) 🆕 Baru

Tombol "Simpan" di cart untuk hold pesanan tanpa checkout. Draft tersimpan di DB dan bisa dipanggil kembali dari Panel Daftar Order. Butuh penambahan kolom `status` di tabel transactions dengan nilai: `draft | completed | void`.

pos_screen.dart transaction_service.dart

● Sedang M DB

Status Online / Offline di header 🆕 Baru

Badge kecil "● Online" / "● Offline" di app bar atau main shell. Gunakan connectivity_plus package untuk deteksi jaringan. Saat offline, POS tetap bisa digunakan tapi fitur sinkronisasi dinonaktifkan.

main_shell.dart connectivity_provider.dart (baru)

● Sedang S

Phase 2 — Produk & Inventori

Form produk lengkap, stok opname pro, faktur pembelian, dan manajemen stok

6 task · \~4 minggu ▾

Form produk: field lengkap 🔧 Improve

Tambahkan field yang saat ini belum ada: SKU (isian manual / auto-generate), Harga Beli (`buy_price`), Minimum Penjualan (`min_qty`), dan Satuan (`unit` — pcs, kg, liter, dll.). Harga Beli dipakai nanti untuk laporan laba kotor.

product_form_screen.dart product_service.dart product.dart (model)

● Tinggi M DB

Stok Opname — alur profesional (lihat callout di atas) 🔧 Redesign

Implementasi alur 6-langkah seperti yang dijelaskan di callout di atas. Screen baru: *stock_opname_create* (pilih scope), *stock_opname_count* (input fisik per item), dan perbaikan *stock_opname_review* (tabel selisih berwarna). Sesi bisa dilanjutkan kapan saja selagi status `counting`.

stock_opname_list_screen.dart stock_opname_create_screen.dart (baru) stock_opname_count_screen.dart (baru) stock_opname_review_screen.dart stock_opname_service.dart

● Tinggi L DB

Faktur Pembelian 🆕 Baru

Input pembelian barang dari supplier. Tiap faktur berisi: nama supplier, tanggal, daftar item (produk + qty + harga beli), dan total. Saat faktur dikonfirmasi (status `received`), stok produk terkait otomatis bertambah. Mendukung filter tanggal dan status (draft, dikirim, diterima).

purchase_invoice_list_screen.dart (baru) purchase_invoice_form_screen.dart (baru) purchase_invoice_service.dart (baru)

● Tinggi L DB

Stok Terbuang 🆕 Baru

Pencatatan barang yang hilang, rusak, atau kadaluarsa. Form: pilih produk, qty, alasan (rusak / kadaluarsa / hilang / lainnya). Setelah disimpan, stok produk berkurang. Tampilkan dalam daftar dengan filter tanggal.

stock_waste_screen.dart (baru) stock_waste_service.dart (baru)

● Sedang M DB

Terima Mutasi Stok 🆕 Baru

Terima transfer stok dari outlet/gudang lain. Form: asal transfer, daftar item + qty. Saat diterima, stok bertambah di toko penerima. Berguna bila Kopras nanti multi-outlet.

stock_transfer_screen.dart (baru) stock_transfer_service.dart (baru)

● Sedang M DB

Filter & navigasi sub-menu Inventori 🔧 Improve

Tambah sidebar kiri di halaman Inventori dengan navigasi ke: Faktur Pembelian, Stok Opname, Terima Mutasi Stok, Stok Terbuang — konsisten dengan tampilan referensi. Plus filter tanggal dan status di tiap list.

inventori_shell_screen.dart (baru) app_router.dart

● Sedang S

Phase 3 — Pelanggan & Order Management

Modul pelanggan, antrian order, dan barcode scanner

4 task · \~3 minggu ▾

Modul Manajemen Pelanggan 🆕 Baru

CRUD pelanggan: nama, nomor telepon, email, saldo deposit, dan riwayat transaksi. Diakses dari menu utama. Ini jadi fondasi untuk fitur "+ Pelanggan di POS", laporan kepuasan, dan penjualan deposit di Phase 4.

customers_list_screen.dart (baru) customer_form_screen.dart (baru) customer_service.dart (baru) customer.dart (model baru)

● Sedang L DB

\+ Pelanggan di POS 🆕 Baru

Tombol "+ Pelanggan" di toolbar POS untuk link pelanggan ke transaksi aktif. Buka bottom sheet dengan search pelanggan atau tambah cepat. ID pelanggan disimpan ke transaksi. Bergantung pada Modul Pelanggan selesai.

pos_screen.dart customer_picker_sheet.dart (baru) transaction_service.dart

● Sedang S DB

Panel Daftar Order (antrian) 🆕 Baru

Slide panel / bottom sheet dari toolbar POS yang menampilkan semua order aktif: draft (hold) dan sedang diproses. Tiap entry menampilkan nomor order, waktu, dan total sementara. Tap untuk load kembali ke cart.

order_queue_panel.dart (baru) pos_screen.dart transaction_service.dart

● Sedang M

Barcode Scanner di POS 🆕 Baru

Ikon barcode di search bar POS. Gunakan package `mobile_scanner`. Scan SKU produk → langsung tambah ke cart. Bergantung pada field SKU di produk (Phase 2 task 1) sudah terisi.

pos_screen.dart pubspec.yaml (mobile_scanner)

● Rendah M

Phase 4 — Laporan Lanjutan

Sub-menu laporan lengkap: void, komisi, kepuasan, deposit

5 task · \~2 minggu ▾

Sidebar navigasi sub-menu Laporan 🔧 Improve

Tambah sidebar kiri di `ReportScreen` dengan semua kategori laporan: Ringkasan Penjualan, Produk Terjual, Jenis Bayar, Void, Komisi, Kasir, Kepuasan Pelanggan, Penjualan Deposit. Tap item memuat konten di panel kanan.

report_screen.dart report_shell.dart (baru)

● Sedang M

Laporan Void 🆕 Baru

Daftar semua transaksi yang di-void dalam periode tertentu. Tampilkan: nomor transaksi, kasir, waktu, total, dan alasan void. Query `transactions WHERE status = 'void'`. Butuh field `void_reason` di tabel transaksi.

void_report_screen.dart (baru) transaction_service.dart

● Sedang M DB

Laporan Komisi Karyawan 🆕 Baru

Total transaksi dan komisi per kasir dalam periode. Komisi dihitung dari `commission_rate` × total penjualan kasir tersebut. Perlu tambah field `commission_rate` di tabel employees.

commission_report_screen.dart (baru) report_service.dart

● Rendah M DB

Kepuasan Pelanggan 🆕 Baru

Rating bintang 1–5 di layar sukses pembayaran (opsional). Laporan menampilkan rata-rata rating per periode dan per kasir. Bergantung pada Modul Pelanggan selesai untuk link ke customer.

payment_success_screen.dart rating_report_screen.dart (baru)

● Rendah M DB

Penjualan Deposit 🆕 Baru

Laporan penggunaan saldo deposit pelanggan: top-up masuk, pemakaian per transaksi, saldo akhir per pelanggan. Bergantung pada Modul Pelanggan dan field `deposit_balance` di customers.

deposit_report_screen.dart (baru) customer_service.dart

● Rendah M DB

Phase 5 — Pengaturan & SDM

Kasir settings, pajak, hak akses role, absensi, dan bahasa

6 task · \~2 minggu ▾

Pengaturan Kasir detail 🆕 Baru

Halaman baru *Pengaturan › Kasir* dengan toggle/dropdown: Default Jenis Order, Sembunyikan Stok di POS, Notifikasi Gagal Autoprint, Interactive Display. Semua tersimpan di tabel `store_settings`.

kasir_settings_screen.dart (baru) settings_screen.dart

● Sedang M DB

Pengaturan Pajak: opsi Sebelum / Setelah Diskon 🔧 Improve

Tambah pilihan radio di `TaxSettingsScreen`: Harga Sudah Termasuk Pajak | Pajak Dihitung Sebelum Diskon | Pajak Dihitung Setelah Diskon. Sesuaikan logika kalkulasi di `transaction_service.dart`.

tax_settings_screen.dart transaction_service.dart

● Sedang S DB

Hak Akses per Karyawan (Role Management) 🆕 Baru

Assign role ke tiap karyawan: Manager, Admin, Kasir, Warehouse, Waiters, Staff. Tiap role menentukan menu apa yang bisa diakses. Implementasi sebagai tabel `role_permissions` atau enum di employees. Cukup 3–4 level untuk awal: Manager, Kasir, Warehouse, Staff.

role_settings_screen.dart (baru) employee_service.dart feature_flags.dart (extend)

● Sedang M DB

Kamera Absensi toggle 🆕 Baru

Toggle di Pengaturan Karyawan: "Aktifkan kamera saat absen masuk/keluar". Bila aktif, `AttendanceScreen` membuka kamera sebelum konfirmasi. Foto tersimpan sebagai URL di Supabase Storage.

manage_employees_screen.dart attendance_screen.dart

● Rendah S

Manajemen Karyawan → pindah ke Pengaturan 🔧 Improve

Tambah akses ke `ManageEmployeesScreen` dari `SettingsScreen` sebagai route `/settings/karyawan`. Route lama `/absensi/karyawan` tetap ada untuk backward compatibility.

settings_screen.dart app_router.dart

● Sedang S

Pengaturan Bahasa 🆕 Baru

Pilih bahasa app (Indonesia / English). Gunakan `flutter_localizations` dan ARB files. Simpan pilihan di `SharedPreferences`. Untuk awal cukup ID, tambah EN nanti.

language_settings_screen.dart (baru) l10n/ (folder ARB baru) main.dart

● Rendah M

Phase 6 — Komunikasi & Integrasi

Share struk via WhatsApp / Email · Opsional & future scope

2 task · \~1 minggu ▾

Kirim struk via WhatsApp 🆕 Baru

Dari modal cetak struk (Phase 1), tap "WhatsApp" membuka WhatsApp dengan teks struk yang sudah diformat. Gunakan deep link `https://wa.me/?text=...` via `url_launcher`. Nomor pelanggan auto-isi jika sudah ter-link (Phase 3).

receipt_service.dart pubspec.yaml (url_launcher)

● Rendah S

Kirim struk via Email 🆕 Baru

Kirim struk PDF ke email pelanggan via Supabase Edge Function (Resend/Nodemailer). Lebih kompleks dari WhatsApp karena butuh backend. Bisa dijadikan optional upgrade untuk akun tertentu saja.

receipt_service.dart supabase/functions/send-receipt/ (Edge Function baru)

● Rendah M