KOPRAS / AUDIT PERBAIKAN 

# **LAPORAN AUDIT DAN REKOMENDASI PERBAIKAN KOPRAS** 

### **Perbandingan kode Flutter, desain pribadi HP/tablet, dan referensi antarmuka Majoo** 

**Tanggal:** 2 November 2026 

**Sumber:** `kopras-master.zip` (kode), `referensi_design.zip` (32 screenshot), `design-saya.zip` (28 mockup) 

**Cakupan:** Hanya pekerjaan yang perlu ditambahkan atau diperbaiki. Fitur yang sudah ada tidak direkomendasikan untuk ditulis ulang. Temuan berdasarkan pemeriksaan statis kode dan gambar; belum dilakukan pengujian aplikasi berjalan, koneksi Supabase sungguhan, atau uji cetak hardware. Screenshot Majoo menunjukkan contoh antarmuka, bukan bukti seluruh perilaku backend Majoo. 

## **A. ALUR PENGGUNA BARU — PRIORITAS TERTINGGI (P0)** 

**Alur target (wajib):** Registrasi (nama, email, kata sandi, konfirmasi) -> verifikasi email bila diaktifkan -> Login (email, kata sandi) -> Pilih jenis usaha -> Isi informasi usaha -> Unduh/inisialisasi data dan aset yang dibutuhkan -> Dashboard. 

|**ID**<br>A01|**Kondisi pada Kopras**<br>Registrasi sudah berisi nama,<br>email, kata sandi, konfirmasi.<br>Tetapi label nama mencampur<br>nama pribadi dan nama usaha;<br>petunjuk kata sandi menulis 8<br>karakter, validator menerima<br>6; persetujuan syarat awalnya<br>sudah tercentang.|**Perbaikan yang diperlukan**<br>Jadikan field**Nama lengkap**<br>(pribadi), email, sandi,<br>konfirmasi; minimum sandi<br>konsisten (disarankan >=8),<br>cek kecocokan konfirmasi<br>inline, checkbox persetujuan<br>default kosong, atur validasi<br>email/pesan kesalahan.|**Prioritas**<br>P0|**Rujukan kode/gambar**<br>`lib/screens/auth/`<br>`register_screen.dart`|
|---|---|---|---|---|
|A02|Login email + kata sandi dan<br>lupa kata sandi sudah ada.<br>Pengguna berhasil login<br>diarahkan ke dashboard tanpa<br>memeriksa kesiapan usaha.|Pertahankan login, perbaiki<br>redirect berdasarkan status<br>setup; perjelas kondisi akun<br>belum terverifikasi, loading,<br>kesalahan jaringan, serta rute<br>kembali.|P0|`lib/screens/auth/`<br>`login_screen.dart`,`lib/`<br>`config/app_router.dart`|
|A03|Tidak ada halaman pemilihan<br>jenis usaha. Kategori POS<br>sekarang hanya Makanan/<br>Minuman/Snack.|Buat`BusinessTypeScreen`<br>dengan pencarian/pilihan,<br>pilihan tunggal, CTA Lanjut,<br>dan data jenis usaha<br>tersimpan di server. Contoh<br>pilihan mengikuti desain milik<br>sendiri: Kuliner, Kafe, Retail/<br>Fashion, Minimarket, Toko<br>Obat, Jasa/Lainnya. Kategori<br>produk jangan disamakan<br>dengan jenis usaha.|P0|Mockup`design-saya`<br>kelompok`wqggr...`gambar<br>jenis usaha; Majoo screenshot<br>`235256`|
|A04|Data toko baru dapat diedit<br>setelah masuk aplikasi lewat<br>Pengaturan > Profil Toko.<br>Belum ada wizard profil usaha<br>wajib.|Buat`BusinessProfileScreen`<br>sebelum dashboard: nama<br>pemilik (prefill dari akun),<br>nama usaha, jenis usaha,<br>nomor kontak, alamat/lokasi,<br>lama beroperasi, opsional<br>detail tambahan. Validasi,<br>simpan bertahap, dan<br>tampilkan ringkasan sebelum<br>lanjut.|P0|`lib/screens/settings/`<br>`sheets/`<br>`outlet_settings_sheet.dar`<br>`t`; Majoo`235320`|
|A05|Trigger DB saat signup<br>otomatis membuat`stores`<br>dengan**nama pemilik**dari<br>metadata akun; belum<br>membedakan nama pemilik<br>dan nama usaha.|Migrasi skema tanpa<br>menghilangkan toko lama:<br>simpan`business_type`, detail<br>usaha, dan status onboarding;<br>biarkan toko sementara<br>berstatus belum siap. Hindari<br>membuat nama toko<br>permanen dari nama<br>pengguna. Migrasikan<br>pengguna lama sebagai`ready`<br>hanya apabila setup lamanya<br>memang valid.|P0|`supabase/`<br>`complete_fresh_setup.sql`<br>fungsi`handle_new_user`,<br>tabel`profiles`,`stores`|



Halaman 1 / 6 

KOPRAS / AUDIT PERBAIKAN 

|**ID**|**Kondisi pada Kopras**|**Perbaikan yang diperlukan**|**Prioritas**|**Rujukan kode/gambar**|
|---|---|---|---|---|
|A06|Tidak ditemukan tahap<br>pengunduhan/inisialisasi di<br>antara isi informasi usaha dan<br>dashboard; gambar bawaan<br>saat ini sudah dibundel di APK/<br>IPA.|Buat`InitialSetupScreen`<br>untuk bootstrap**data dan**<br>**aset jarak jauh yang benar-**<br>**benar diperlukan**: profil/<br>outlet, konfigurasi, katalog jika<br>ada, metadata gambar,<br>template & preferensi. Aset<br>yang sudah dibundel tidak<br>diunduh ulang. Indikator<br>progres harus berdasarkan<br>pekerjaan nyata, memiliki<br>retry/resume, timeout, validasi<br>integritas/cache, dan pesan<br>error yang jelas.|P0|Majoo`235440`,`235451`;<br>mockup`wqggr...`persiapan<br>sistem|
|A07|`app_router.dart`hanya<br>mengecek sudah login atau<br>belum; semua rute aplikasi<br>dapat terbuka begitu sesi ada.|Gunakan status<br>`needs_business_type`-><br>`needs_business_profile`-><br>`needs_initial_sync`-><br>`ready`. Router harus<br>menunggu status dimuat,<br>menolak rute dashboard/POS<br>hingga`ready`, dan<br>mendukung resume ketika<br>proses terhenti. Status<br>onboarding di server; status<br>unduhan/cache per perangkat.|P0|`lib/config/`<br>`app_router.dart`,`lib/`<br>`providers/`<br>`auth_provider.dart`|
|A08|Dashboard langsung tampil<br>setelah login, walau data<br>usaha atau produk belum siap.|Sediakan transisi`Setup`<br>`selesai`-> dashboard dan<br>empty state**Tambah produk**<br>**pertama / Atur printer /**<br>**Buka POS**. Produk toko baru<br>boleh kosong; jangan<br>membuat data transaksi<br>contoh atau menahan<br>pengguna hanya karena<br>belum punya produk.|P0|`lib/screens/dashboard/`<br>`dashboard_screen.dart`;<br>mockup`wqggr...`akun siap|



### **Kriteria penerimaan alur baru** 

1. Pengguna baru tidak pernah masuk dashboard sebelum seluruh langkah wajib selesai, termasuk ketika aplikasi ditutup, login ulang, atau deep-link langsung ke `/pos` . 

2. Registrasi dan login tetap memanfaatkan Supabase Auth; verifikasi email mengikuti konfigurasi proyek dan tidak meloloskan proses setup secara keliru. 

3. Nama pemilik dan nama usaha tersimpan sebagai data yang berbeda, `business_type` tersimpan, dan setup tidak menghapus data toko lama. 

- Kegagalan unduhan atau koneksi tidak menyebabkan setup selesai palsu; progres dapat dilanjutkan tanpa duplikasi data. 

4. 

5. Setelah setup selesai, login berikutnya tidak mengulang wizard, kecuali inisialisasi/cache pada perangkat berbeda memang diperlukan. 

## **B. FITUR SUDAH ADA, TETAPI PERLU DITINGKATKAN (P1)** 

|**ID**|**Fitur saat ini (jangan**<br>**diulang)**|**Fokus improve berdasarkan**<br>**referensi dan desain pribadi**|**Prioritas**|**Lokasi pemeriksaan**|
|---|---|---|---|---|
|B01|POS: katalog, pencarian, filter<br>kategori, tambah/kurang<br>keranjang; tablet dua panel,<br>HP satu kolom.|Samakan struktur visual<br>desain HP/tablet; perbesar<br>area kartu dan touch target,<br>pastikan panel kanan tidak<br>menekan katalog pada tablet<br>kecil, rapikan alur kategori -><br>pesanan -> pembayaran dan<br>status pesanan.|P1|`lib/screens/pos/`<br>`pos_screen.dart`,`widgets/`<br>`cart_panel.dart`; Majoo<br>`235524`,`235533`|
|B02|Keranjang, detail pembayaran,<br>diskon nominal, pembebasan<br>pajak, Cash/EDC/Transfer dan<br>pesanan tersimpan sudah ada.|Tampilkan detail order yang<br>konsisten (produk, subtotal,<br>diskon/pajak, total, metode<br>bayar, status, kasir, pelanggan/<br>meja bila tersedia); sesuaikan<br>navigasi bayar -> sukses -><br>struk.|P1|`lib/screens/pos/`<br>`cart_screen.dart`; Majoo<br>`235641`|



Halaman 2 / 6 

KOPRAS / AUDIT PERBAIKAN 

|**ID**|**Fitur saat ini (jangan**<br>**diulang)**|**Fokus improve berdasarkan**<br>**referensi dan desain pribadi**|**Prioritas**|**Lokasi pemeriksaan**|
|---|---|---|---|---|
|B03|Preview struk, PDF/print<br>sistem, dan cetak Bluetooth<br>thermal sudah tersedia.|Tambahkan UI pemilihan<br>jumlah item, print bill/checker/<br>dapur/label sesuai jenis alat,<br>**opsi berbagi melalui kanal**<br>**yang didukung**secara<br>eksplisit; jangan mengklaim<br>WhatsApp/SMS/Email sudah<br>terintegrasi sebelum ada<br>implementasi. Tangani printer<br>terputus dengan jelas.|P1|`lib/services/receipt/*`;<br>Majoo`235650`,`000351`|
|B04|Menu drawer HP dan<br>navigation rail tablet sudah<br>ada.|Sesuaikan pengelompokan<br>menu dengan referensi; hak<br>akses tiap menu, indikator<br>outlet/akun, kategori<br>Pengaturan/Inventori/<br>Penjualan, serta menu<br>kontekstual tanpa<br>menduplikasi halaman yang<br>sama.|P1|`lib/widgets/`<br>`app_drawer.dart`,<br>`app_nav_rail.dart`; Majoo<br>`235719`|
|B05|Dashboard HP/tablet dan KPI/<br>grafik/pembayaran/produk<br>stok menipis sudah ada.|Ubah komponen dekoratif<br>menjadi data nyata: badge<br>shift masih berupa label/waktu<br>statis, ikon notifikasi belum<br>membuka notifikasi, search<br>tablet belum terhubung<br>default ke aksi. Atur susunan<br>widget agar tidak padat saat<br>portrait tablet.|P1|`lib/screens/dashboard/`<br>`widgets/`<br>`tablet_dashboard_header.d`<br>`art`,<br>`tablet_welcome_banner.dar`<br>`t`|
|B06|Laporan: ringkasan, metode<br>pembayaran, grafik, produk<br>terlaris, transaksi, ekspor PDF<br>sudah ada.|Tambahkan pilihan kategori<br>laporan ala Majoo, filter kasir/<br>outlet/status/metode,<br>ringkasan penjualan yang<br>dapat dipahami, empty state<br>dan rentang tanggal responsif.<br>Jangan buat ulang grafik/<br>penghitungan yang sudah<br>ada.|P1|`lib/screens/reports/`<br>`report_screen.dart`; Majoo<br>`235733`,`235756`,`000936`|
|B07|CRUD produk mendukung<br>nama, kategori, harga jual,<br>deskripsi, stok awal/pelacakan<br>stok.|Perluas field sesuai desain:<br>SKU/barcode, harga beli,<br>satuan, kategori yang bisa<br>dikonfigurasi per usaha,<br>gambar produk bila<br>diperlukan; atur keterkaitan<br>harga beli untuk margin dan<br>stok. Pisahkan fitur kanal<br>online sebagai tambahan<br>opsional, bukan kebutuhan<br>dasar.|P1|`lib/screens/products/`<br>`product_form_screen.dart`,<br>`lib/models/product.dart`,<br>SQL; Majoo`235950`|
|B08|Pengaturan toko (nama,<br>alamat, telepon), metode<br>transaksi/pembayaran, pajak<br>dan biaya sudah ada.|Ubah Profil Toko agar<br>menggunakan hasil wizard<br>dan tampilkan jenis usaha;<br>sesuaikan opsi perhitungan<br>pajak (termasuk pajak<br>sebelum/setelah diskon bila<br>kebijakan produk<br>mendukung). Validasi<br>konsistensi kalkulasi server vs<br>client.|P1|`lib/screens/settings/*`;<br>Majoo`000058`,`000137`|
|B09|Stok opname mendukung buat<br>sesi, hitung fisik, review selisih,<br>finalisasi.|Lengkapi metadata sesi<br>(outlet, nomor referensi,<br>tanggal/waktu, catatan) dan<br>pemilihan produk, alur review<br>lebih jelas, pencarian/empty<br>state;**bukan**membangun<br>ulang proses stok opname<br>yang sudah bekerja.|P1|`lib/features/`<br>`stock_opname/screens/*`;<br>Majoo`000557`,`000638`,`000811`|



Halaman 3 / 6 

KOPRAS / AUDIT PERBAIKAN 

|**ID**|**Fitur saat ini (jangan**<br>**diulang)**|**Fokus improve berdasarkan**<br>**referensi dan desain pribadi**|**Prioritas**|**Lokasi pemeriksaan**|
|---|---|---|---|---|
|B10|Karyawan dan presensi<br>dengan PIN tersedia di kode,<br>tetapi modul absensi<br>sementara dikunci.|Hubungkan karyawan ke role/<br>izin yang sesungguhnya, audit<br>akses, dan aktifkan kembali<br>setelah diuji. Pisahkan<br>presensi karyawan dari login/<br>otorisasi manager-kasir.|P1|`lib/features/attendance/*`,<br>`lib/config/`<br>`feature_flags.dart`; Majoo<br>`235824`,`000257`|
|B11|Ada fungsi batalkan transaksi<br>(_void_) dengan alasan dan jejak<br>pelaku.|Tambah konfirmasi dan izin<br>berdasarkan peran; bedakan<br>**void**transaksi dengan**refund**<br>uang. Perbaiki tampilan status<br>serta histori audit.|P1|`lib/screens/dashboard/`<br>`widgets/`<br>`transaction_detail_sheet.`<br>`dart`; Majoo menu`Refund`<br>pada`000058`|
|B12|Pesanan disimpan ke<br>`SharedPreferences`per<br>pengguna, maksimum 20<br>pesanan.|Jika mendukung pemakaian<br>lintas HP/tablet, pindahkan<br>**saved order aktif**ke server<br>per outlet dengan strategi<br>sinkronisasi/konflik. Data lokal<br>cukup sebagai cache, bukan<br>satu-satunya sumber order<br>bersama.|P1|`lib/providers/`<br>`saved_order_provider.dart`|



## **C. FITUR YANG TAMPIL DI REFERENSI, TETAPI BELUM ADA/ BELUM SEPADAN DI KODE (P1–P2)** 

|**ID**|**Gap konkret yang diperiksa**|**Bentuk penambahan yang**<br>**direkomendasikan**|**Prioritas**|**Bukti referensi**|
|---|---|---|---|---|
|C01|**Faktur pembelian**dari<br>pemasok belum ada sebagai<br>modul.|Daftar faktur pembelian, buat<br>faktur, supplier, item, tanggal,<br>nominal, status terima dan<br>dampak ke stok.|P1|Majoo`000448`|
|C02|**Penerimaan/mutasi stok**<br>belum ada sebagai alur<br>terpisah dari stok opname.|Terima stok, pindah stok antar<br>lokasi (jika multi-outlet<br>diadopsi), histori mutasi dan<br>validasi stok server.|P1|Majoo`000448`,`000811`|
|C03|**Tutup kasir**dengan PIN,<br>dialog konfirmasi, dan laporan<br>rekonsiliasi belum ditemukan.<br>Label “shift” di dashboard<br>masih visual.|Buat siklus buka/tutup shift,<br>PIN otorisasi, kas awal, tunai/<br>EDC/transfer, kas seharusnya<br>vs kas fisik, selisih, struk<br>laporan.|P1|Majoo`001032`,`001044`,`001055`|
|C04|**Pengaturan hak akses**<br>**berdasarkan peran**(Admin/<br>Manager/Waiter/Warehouse/<br>Kasir/Staff) belum ada. Model<br>karyawan hanya id, nama,<br>status aktif, waktu.|RBAC pada database + server/<br>RLS dan UI: izin melihat<br>laporan, mengubah harga,<br>void/refund, tutup kasir,<br>manajemen staf, pengaturan<br>pajak.|P1|Majoo`235824`|
|C05|**Refund transaksi**<br>(pengembalian pembayaran)<br>belum ada; yang ada adalah<br>pembatalan/void.|Jika memang dibutuhkan,<br>pisahkan refund penuh/<br>parsial, alasan, pembalikan<br>stok dan pencatatan<br>pembayaran.|P2|Majoo menu`Refund`di`000058`|
|C06|**Pengaturan bahasa**untuk<br>memilih bahasa UI belum ada<br>sebagai halaman.|Pilihan Bahasa Indonesia/<br>Inggris, persistensi preferensi,<br>dan pemindahan teks statis ke<br>lokalisisasi.|P2|Majoo`000247`|
|C07|**Pusat sinkronisasi**dan<br>notifikasi operasional belum<br>tersedia sebagai alur nyata;<br>ikon bel tablet dekoratif.|Buat status sinkronisasi,<br>terakhir berhasil, retry,<br>notifikasi stok/shift/error yang<br>benar-benar bersumber dari<br>data.|P2|Majoo`000247`; header Kopras|
|C08|**Pengiriman struk**<br>**terintegrasi**ke WhatsApp,<br>Email, SMS dan variasi output<br>belum ada lengkap walaupun<br>cetak PDF/thermal tersedia.|Implementasi berbagi struk<br>menggunakan mekanisme dan<br>izin perangkat yang sesuai;<br>bedakan share sheet generik<br>dengan integrasi khusus.|P2|Majoo`235650`|



Halaman 4 / 6 

KOPRAS / AUDIT PERBAIKAN 

|**ID**|**Gap konkret yang diperiksa**|**Bentuk penambahan yang**<br>**direkomendasikan**|**Prioritas**|**Bukti referensi**|
|---|---|---|---|---|
|C09|**Order online, promo, dan**<br>**integrasi marketplace**<br>muncul sebagai kategori<br>pengaturan/produk pada<br>referensi tetapi belum terlihat<br>sebagai modul bisnis penuh<br>pada kode ini.|Jadikan backlog tahap lanjut<br>bila sesuai kebutuhan bisnis;<br>jangan dianggap harus ada<br>agar MVP POS berfungsi.|P2|Majoo`235950`,`000058`,`235719`|



## **D. PERBAIKAN RESPONSIF — WAJIB UNTUK DUA JENIS PERANGKAT** 

**Yang sudah ada:** Flutter membedakan tablet dengan `shortestSide >= 600dp` ; shell HP menggunakan drawer, tablet menggunakan navigation rail. POS tablet menampilkan katalog + tiket tetap, HP menampilkan katalog dan tombol keranjang; dashboard dan sebagian halaman lain memiliki layout tablet. Sudah terdapat tes layout di `test/layout/` . 

### **Yang harus ditingkatkan:** 

|**Layar**|**HP (sekitar 360–430 logical px)**|**Tablet (sekitar 600–1280+ logical px)**|
|---|---|---|
|Registrasi/login|Form 1 kolom, keyboard tidak menutup CTA, scroll<br>aman, error di bawah field.|Form terpusat atau split ilustrasi + form, tidak terlalu<br>melebar; uji portrait dan landscape.|
|Jenis usaha|Daftar/card 1–2 kolom dan CTA tetap terlihat.|Grid 2–3 kolom atau dialog lebar yang tidak<br>memotong opsi.|
|Profil usaha|Form 1 kolom, pemilih lokasi mudah disentuh,<br>simpan progres.|Form berkelompok 2 kolom bila cukup ruang, area<br>konten terbatas lebar maksimumnya.|
|Download/inisialisasi|Progres utama, nama tahap, ukuran/progres nyata,<br>retry yang jelas.|Panel progres lebih lebar dengan checklist tahapan<br>tanpa layout penuh yang kosong.|
|POS|Grid adaptif, keranjang sebagai halaman/sheet, bayar<br>sticky aman terhadap safe area.|Katalog + tiket berdampingan hanya jika tersedia<br>lebar cukup; sesuaikan panel 380dp secara fleksibel.|
|Produk/inventori|Card/list, wizard dan modal layar penuh bila form<br>panjang.|Tabel/kartu adaptif, panel atau dialog dengan max-<br>width, tidak overflow.|
|Laporan/dashboard|Kartu KPI bertumpuk/2 kolom sesuai lebar, grafik<br>dapat digulir.|KPI 2–4 kolom sesuai constraints, grafik dan<br>ringkasan dua kolom jika layak.|
|Tutup kasir|Dialog PIN/rekap layar penuh atau bottom sheet.|Modal terpusat untuk PIN dan laporan dengan tinggi<br>scroll terjaga.|



### **Perbaikan teknis responsif spesifik:** 

- Konsolidasikan aturan: gunakan `LayoutBuilder` /lebar **yang tersisa setelah nav rail dan panel keranjang** , bukan sekadar deteksi tablet berdasarkan ukuran perangkat. 

- Audit fixed size: `AppTheme.kCartPanelWidth = 380` , search dashboard tablet `width: 320` , kolom ringkasan dan modal fixed; risiko overflow pada tablet portrait atau split-screen. 

- Penguncian orientasi saat ini: HP portrait saja; tablet landscape dan portrait. Sesuaikan dengan kebutuhan produk. Apabila HP harus responsif saat landscape, aturan orientasi perlu diubah dan diuji. 

- Periksa safe area, display cutout, keyboard, text scaling 1.0/1.3/1.6, halaman panjang, pagination, ukuran sentuh minimal sekitar 44–48dp. • Lakukan pengujian paling sedikit pada **360×800, 390×844, 430×932, 600×960, 800×1280, 1280×800** (logical dp), untuk autentikasi, setup, POS, dashboard, produk, laporan, dan modal. 

## **E. DESAIN PRIBADI VS REFERENSI — HAL YANG PERLU DILURUSKAN** 

1. Gambar di `design-saya.zip` adalah **mockup JPG** , bukan file layout Flutter yang telah diimplementasikan. Status implementasi harus ditentukan dari `kopras-master.zip` , bukan hanya dari mockup. 

2. Mockup menggambarkan gaya **ungu/indigo** dan layout HP + tablet, sedangkan kode saat ini didominasi **navy/teal** . Buat satu sistem desain: warna primer, tipografi, radius, jarak, ikon, status, tombol, dialog, dan empty state yang konsisten. 

3. Sebagian mockup masih menggunakan tulisan/logo **Majoo** . Ganti ke identitas **Etoong/Kopras** milik proyek sebelum implementasi; gunakan referensi untuk pola UX, bukan menyalin merek/aset pihak lain. 

4. Mockup “Pilih Jenis Usaha”, “Atur Profil Usaha”, “Persiapan Data”, dan “Akun Siap” sangat cocok menjadi empat layar baru setelah login; implementasi mobile/tablet harus dibangun dari komponen Flutter yang sama dengan tata letak adaptif, bukan dari dua set screenshot statis. 

Halaman 5 / 6 

KOPRAS / AUDIT PERBAIKAN 

5. Desain HP di mockup sekitar 375px dan tablet 768px; gunakan ukuran tersebut sebagai acuan visual, bukan nilai lebar yang di-hardcode untuk semua perangkat. 

## **F. URUTAN PENGERJAAN — TANPA MEMBUAT ULANG FITUR YANG SUDAH ADA** 

|**Tahap**|**Hasil kerja konkret**|**Selesai bila**|
|---|---|---|
|1. P0 - Auth & skema|Rapikan form register; skema status onboarding/jenis<br>usaha; migrasi toko lama; router guard.|Akun baru tidak dapat melewati setup; akun lama<br>tidak rusak.|
|2. P0 - Onboarding|Pilih jenis usaha, formulir informasi usaha, review,<br>simpan progres.|Form bekerja di HP/tablet, input bertahan ketika<br>aplikasi ditutup.|
|3. P0 - Bootstrap|Sinkronisasi data dan aset jarak jauh, progres,<br>validasi, retry, transisi dashboard.|Hanya data siap yang boleh masuk dashboard;<br>kegagalan tidak menggandakan data.|
|4. P1 - Harmonisasi UI|Terapkan design system pribadi ke auth, setup,<br>dashboard, POS, produk, laporan.|Layout sesuai pola mockup dengan breakpoint<br>adaptif, tanpa overflow.|
|5. P1 - Fitur operasional|RBAC, tutup kasir, faktur pembelian dan mutasi/<br>penerimaan stok.|Server, database, UI, dan jejak audit menyatu; tidak<br>sekadar tampilan.|
|6. P1/P2 - Penyempurnaan|Laporan, produk SKU/harga beli/satuan, status<br>printer, struk/share, bahasa/refund jika diperlukan.|Setiap fitur punya test dan menangani error/empty<br>state.|
|7. QA|Widget/integration test, pergantian akun/outlet,<br>rotasi tablet, jaringan putus, printer, migrasi.|Seluruh skenario kritis HP/tablet lolos sebelum rilis.|



## **G. FILE YANG DIPERTAHANKAN DAN DIUBAH** 

**Pertahankan dan tingkatkan:** `lib/screens/auth/register_screen.dart` , `login_screen.dart` , `lib/config/app_router.dart` , `lib/services/ auth_service.dart` , `lib/providers/auth_provider.dart` , `lib/screens/dashboard/*` , `lib/screens/pos/*` , `lib/screens/products/*` , `lib/screens/reports/*` , `lib/screens/settings/*` , `lib/features/stock_opname/*` , `lib/features/attendance/*` , `lib/utils/responsive.dart` , `lib/config/app_theme.dart` , `lib/ widgets/app_drawer.dart` , `lib/widgets/app_nav_rail.dart` , `supabase/complete_fresh_setup.sql` (melalui migrasi baru yang aman). 

**Tambahkan (usulan lokasi):** `lib/features/business_onboarding/screens/business_type_screen.dart` , `business_profile_screen.dart` , `initial_setup_screen.dart` , `setup_complete_screen.dart` ; `providers/business_onboarding_provider.dart` ; `services/bootstrap_service.dart` ; migrasi `supabase/migrations/*_business_onboarding.sql` ; modul baru untuk `purchase` , `stock_movement` , `cash_shift` , `roles` sesuai prioritas. 

**Jangan dihapus/ditulis ulang:** autentikasi Supabase, POS inti, diskon, cetak thermal/PDF, laporan dasar, pengaturan toko, stok opname, presensi yang telah ada, dan struktur responsif yang sudah berjalan. Lakukan migrasi kompatibel ke belakang. 

**Kesimpulan:** Prioritas produk bukan meniru semua fitur Majoo. Prioritasnya adalah memastikan **registrasi -> login -> jenis usaha -> profil usaha -> persiapan data -> dashboard** berjalan aman dan konsisten di HP dan tablet, lalu mengisi gap bisnis yang benar-benar ada pada screenshot referensi. Audit ini belum menjalankan aplikasi atau mengetes integrasi backend; item bertanda _belum ditemukan_ berarti tidak ada implementasi yang teridentifikasi dalam arsip sumber yang diperiksa. 

Halaman 6 / 6 

