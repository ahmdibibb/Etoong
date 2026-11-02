# RENCANA IMPLEMENTASI PERBAIKAN KOPRAS

**Versi:** 1.0  
**Tanggal:** 2 November 2026  
**Basis pemeriksaan:** `kopras-master.zip`, `laporan_perbaikan_kopras.md`, `referensi_design.zip` (acuan pola UX Majoo), `design-saya.zip` (arah visual produk).  
**Platform:** Flutter - HP dan tablet, portrait/landscape sesuai kebijakan orientasi perangkat.  
**Jenis dokumen:** Rencana implementasi, **bukan** hasil implementasi atau bukti pengujian.

> **Keputusan kebutuhan:** Registrasi hanya memakai **nama lengkap, email, kata sandi, dan konfirmasi kata sandi**. Aktivasi akun menggunakan **tautan verifikasi email**. **Tidak ada nomor WhatsApp/OTP WhatsApp pada registrasi; OTP apa pun ditunda sebagai peningkatan opsional.** Nomor kontak usaha boleh ditanyakan dalam **profil usaha** dan bukan syarat verifikasi akun. Stok opname **disempurnakan dari modul yang ada**, dengan pencatatan mutasi dan pengendalian selisih supaya aman terhadap transaksi berjalan.

## 1. Tujuan, ruang lingkup, dan prinsip

1. Menyelesaikan **semua temuan belum ada** dan **temuan parsial** pada gap report dalam urutan yang benar; fitur P2 yang tidak esensial tetap masuk backlog, bukan otomatis wajib untuk rilis pertama.
2. **Mempertahankan** fitur yang berfungsi: autentikasi Supabase, katalog/POS, pembayaran, cetak PDF/thermal, laporan dasar, pengaturan, dan modul stok opname yang sudah memiliki kerangka kerja.
3. Menyelesaikan alur **Daftar -> Verifikasi email -> Login -> Pilih jenis usaha -> Profil usaha -> Persiapan data/aset -> Dashboard**, dan memastikan layar operasional tidak bisa dilewati melalui URL/deep link.
4. Menggunakan **basis data dan RPC/RLS sebagai sumber kebenaran** untuk stok, uang, hak akses, dan status setup usaha. Validasi di Flutter adalah tambahan UX, bukan satu-satunya pertahanan.
5. Memastikan komponen sama dapat digunakan di HP dan tablet dengan **layout adaptif berdasarkan ruang aktual**, bukan membuat dua implementasi bisnis yang terpisah.
6. **Jangan** menyalin nama, logo, gambar, dan aset milik Majoo; ikuti alur interaksi sebagai inspirasi, gunakan identitas/desain Kopras/Etoong.

### Kondisi awal yang menjadi dasar

- Form daftar dan masuk sudah ada; `lib/config/app_router.dart` memutuskan arah hanya berdasarkan ada/tidaknya sesi, sehingga pengguna login langsung menuju `/dashboard`.
- `supabase/complete_fresh_setup.sql` menyiapkan `profiles` dan `stores` saat signup; nama toko awal mengikuti metadata nama pengguna. **Perlu migrasi aditif**, bukan mengganti data lama secara membabi buta.
- Stok opname sudah memiliki sesi `draft -> in_progress -> completed/cancelled`, input hitung, review, dan RPC finalisasi. Namun RPC finalisasi **mengganti `products.current_stock` langsung dengan `physical_count`** dan tidak mewajibkan semua item dihitung. Ini perlu diperbaiki sebelum mengklaim hasil opname aman saat POS tetap menerima transaksi.
- Pengelompokan navigasi HP (drawer) dan tablet (rail), serta sebagian layout tablet sudah ada. Modul rekap kas dan absensi masih dikunci lewat `lib/config/feature_flags.dart`; **jangan membuka fitur terkunci sebelum tes dan audit keamanan**.
- Audit bersifat **statis**: migrasi di database aktif, koneksi backend, dan perilaku runtime harus diverifikasi saat Sprint 0.

## 2. Prioritas rilis dan ketergantungan

| Gelombang | Fokus | ID gap report | Kriteria gerbang rilis |
|---|---|---|---|
| **R1 - Alur akun & persiapan** | Auth email, setup usaha, cache awal, router guard, responsif onboarding | A01-A08; dasar responsif | Akun baru tidak bisa mengakses dashboard sebelum verifikasi dan setup; akun lama tidak kehilangan data |
| **R2 - Keamanan & akurasi operasional** | RBAC, model mutasi stok, produk dasar, pembelian/penerimaan, opname profesional, buka/tutup kasir | B07, B09-B11; C01-C04; sebagian B08 | Stok dan saldo berubah atomik, ada audit, izin peran efektif di server |
| **R3 - Penyempurnaan antarmuka dan workflow** | POS, keranjang, struk, navigasi, dashboard, laporan, pengaturan, pesanan tersimpan, absensi setelah layak | B01-B06, B08, B10-B12 | Semua layar kritis responsif, fitur yang sebelumnya dekoratif melakukan aksi yang sesuai |
| **R4 - Pelengkap/opsional** | Refund, multi-bahasa, pusat sinkronisasi & notifikasi, share struk, promo/online/marketplace | C05-C09 | Diambil setelah kebutuhan, cakupan bisnis, serta biaya integrasi disetujui |

**Jalur dependensi utama:** Auth & migrasi profil -> status onboarding -> router guard -> wizard usaha -> bootstrap -> dashboard. Sementara itu, RBAC dan model produk -> ledger mutasi stok -> penerimaan barang -> rekonsiliasi opname. RBAC + transaksi -> shift/tutup kasir. Perbaikan responsif dan pengujian berjalan **di setiap tahap**, bukan hanya di akhir.

## 3. Tahap pekerjaan terperinci

### Sprint 0 - Baseline, kontrak data, dan pengamanan migrasi

**Tujuan:** Memastikan pekerjaan berangkat dari kode serta database nyata, dan tersedia cara kembali jika migrasi gagal.

- [ ] Buat branch kerja dan checklist regresi fitur yang sekarang berfungsi (daftar/masuk, POS, checkout, stok, PDF/thermal, laporan, setting, pemisahan data akun/toko).
- [ ] Jalankan `flutter analyze`, `flutter test`, build debug, dan smoke test pada HP + tablet; catat semua kegagalan **sebelum** perubahan untuk membedakan bug lama dan bug baru.
- [ ] Cocokkan `supabase/complete_fresh_setup.sql`, seluruh `supabase/migrations/`, dan skema **database yang benar-benar digunakan**. Periksa tabel, RLS, fungsi RPC, trigger, versioning, dan data existing.
- [ ] Sepakati satu design system dari `design-saya`: token warna, tipografi, radius, spacing, tombol, form, status, ikon, dialog, skeleton, dan empty state; jangan menduplikasi aset Majoo.
- [ ] Tentukan kontrak model usaha dan status setup, role minimum, daftar jenis usaha, serta prioritas feature flag.
- [ ] Siapkan migration dry-run di staging, backup, rollback/forward fix, test tenant A vs B, dan aturan idempotensi RPC kritis.

**Output:** Dokumen baseline, skema target, daftar test awal, dan migrasi yang dapat diuji.  
**Selesai bila:** Kondisi awal bisa direproduksi di staging dan ada rencana migrasi tanpa menghapus toko lama.

### Sprint 1 - Registrasi, verifikasi email, dan login [P0]

**Cakupan:** A01, A02.

- [ ] Pertahankan persis empat input **Nama lengkap, Email, Kata sandi, Konfirmasi kata sandi**. Tidak menambah nomor WA maupun OTP pada registrasi; kode referral opsional dievaluasi terpisah agar tidak mengganggu form utama.
- [ ] Pisahkan label nama pribadi dari nama usaha. Validasi nama tidak kosong, email valid, sandi minimum **8 karakter** secara konsisten di label dan validator, konfirmasi cocok; persetujuan syarat dimulai **tidak tercentang**.
- [ ] Gunakan Supabase Auth **email confirmation link**; aktifkan kewajiban konfirmasi email di konfigurasi backend. Sediakan layar *Periksa email Anda*, *Kirim ulang email* (dibatasi frekuensinya), *Ganti email* bila salah, dan pesan tautan kadaluarsa/gagal.
- [ ] Atur deep link/callback verifikasi untuk Android dan iOS, URL redirect allowlist, dan perilaku membuka aplikasi kembali setelah verifikasi. Jangan menganggap pendaftaran otomatis berarti terverifikasi.
- [ ] Login tetap email + password, tetapi tampilkan penanganan akun belum terverifikasi, kredensial salah, jaringan putus, permintaan berulang, dan reset password yang sudah ada.
- [ ] Pastikan akun lama yang sudah valid tidak terkunci oleh perubahan status, serta email terverifikasi adalah prasyarat **server-side** untuk lanjut setup.

**Output:** Register/login rapi dan layar menunggu verifikasi.  
**Selesai bila:** Akun belum verifikasi tidak dapat masuk setup/dashboard; akun terverifikasi dapat login dan melanjutkan setup dari tahap yang benar; tidak ada OTP/nomor WA pada layar daftar.

### Sprint 2 - Skema bisnis, alur wizard dan router guard [P0]

**Cakupan:** A03, A04, A05, A07.

- [ ] Migrasi aditif `stores`/model terkait: `business_type`, nama usaha, kontak usaha (opsional bila memang dibutuhkan), alamat, lama usaha (opsional), status onboarding, waktu penyelesaian; `profiles.full_name` tetap identitas personal. Pilihan field final mengikuti kebutuhan database aktual.
- [ ] Rancang status server misalnya **`needs_business_type -> needs_business_profile -> needs_initial_sync -> ready`**; status email unverified berasal dari Auth, bukan diakui selesai hanya karena flag lokal.
- [ ] Ubah trigger signup agar pembuatan profil/toko awal aman dan tidak menyamakan nama orang dengan nama usaha yang sudah final. **Migrasikan pengguna lama satu kali**, hanya ditandai `ready` bila data lamanya cukup; yang tidak lengkap diarahkan melengkapi data tanpa menghapus transaksi.
- [ ] Tambah `BusinessTypeScreen`: pilih satu jenis usaha (kuliner/kafe/retail/minimarket/jasa/lainnya), mudah diubah sebelum final, simpan server. **Jenis usaha berbeda dari kategori produk**.
- [ ] Tambah `BusinessProfileScreen`: nama usaha wajib; pemilik diprefill dari akun; alamat dan kontak sesuai kebutuhan bisnis, validasi per field, pilihan *Kembali*, simpan draf/resume ketika aplikasi ditutup.
- [ ] Buat satu penyedia state `businessOnboardingProvider`/repository yang mengambil status dari server; hindari state lokal terpisah yang menimbulkan ketidaksinkronan.
- [ ] Perbaiki GoRouter: `loading/error/auth/unverified/type/profile/sync/ready`, termasuk reload, deep-link, logout, ganti akun, sesi expired, dan akses langsung `/pos` atau `/reports`.
- [ ] Semua UI setup dapat dipakai dengan keyboard terbuka pada HP 360dp dan tablet portrait/landscape; target sentuh dan scroll aman.

**Output:** Wizard pemilihan usaha dan profil, state persist, router guard.  
**Selesai bila:** User baru tidak bisa melewati tahap wajib; alur dapat dilanjutkan dari posisi terakhir setelah restart/login kembali; pengguna lama tetap aman.

### Sprint 3 - Persiapan data dan aset sebelum dashboard [P0]

**Cakupan:** A06, A08.

- [ ] Inventarisasi aset: **aset lokal yang sudah dibundel aplikasi tidak perlu diunduh ulang**. Definisikan daftar data/aset **remote yang memang dibutuhkan** (konfigurasi outlet, pilihan kategori awal jika digunakan, preferensi, metadata konten, gambar remote/templat yang dibutuhkan).
- [ ] Bentuk `BootstrapService` dengan *manifest/version*, daftar task, ukuran atau jumlah item jika tersedia, cache per pengguna-outlet-perangkat, deteksi versi, retry, dan resume.
- [ ] Progres 0-100% harus terhubung dengan **pekerjaan nyata**, bukan animasi timer. Tampilkan fase (konfigurasi, data awal, aset), berhasil/gagal, serta retry hanya pada task yang gagal.
- [ ] Proses harus **idempotent**: dua klik/retry/restart tidak menggandakan data. Lakukan pemeriksaan integritas/versi cache sebelum menetapkan `ready` pada **perangkat yang bersangkutan**.
- [ ] Pisahkan **status onboarding bisnis di server** dan **kesiapan cache per perangkat**. Akun sudah siap di server, tetapi tablet baru mungkin memerlukan sinkronisasi awal sendiri; perangkat lama tidak mengulangi wizard.
- [ ] Sediakan layar *Persiapan sistem* dan *Akun siap*, lalu redirect ke dashboard; dashboard toko baru menampilkan empty state **Tambah produk pertama**, bukan data transaksi palsu.
- [ ] Definisikan perilaku internet terputus: setup pertama yang memerlukan server tidak boleh melompati proses; perangkat yang pernah berhasil boleh memakai cache tervalidasi sesuai kebijakan offline.

**Output:** Bootstrap nyata, bisa diulang dengan aman, transisi dashboard.  
**Selesai bila:** Tanpa data wajib lengkap, dashboard/POS tetap terkunci; perangkat kedua bisa melakukan inisialisasi tanpa mengulang profil usaha; progress sesuai pekerjaan nyata.

### Sprint 4 - Fondasi keamanan peran & produk/stok [P1]

**Cakupan:** C04, B07, B10 (izin), B11 (izin void), B08 (konsistensi bisnis).

- [ ] Implementasikan peran minimum **Owner/Admin, Manager, Kasir, Gudang, Staf**, dengan matriks hak operasi; tidak wajib membuat seluruh nama role Majoo bila tidak dibutuhkan. Pemilik tunggal tetap dapat mengelola usahanya tanpa pegawai tambahan.
- [ ] Enforce izin di **RPC/RLS dan backend**, bukan hanya menyembunyikan tombol. Audit pelaku dan waktu untuk ubah harga, void, stok, approve opname, close shift, pajak, dan pengelolaan staf.
- [ ] Pisahkan autentikasi pengguna Supabase dari **PIN pegawai untuk aksi tertentu**; PIN bukan pengganti sesi/otorisasi server. Cegah akses silang antara outlet, termasuk API/RPC yang dipanggil langsung.
- [ ] Perluas produk yang **sudah ada**, bukan CRUD baru: SKU/barcode (unik per toko jika diisi), harga beli untuk estimasi nilai selisih, satuan, kategori usaha yang bisa diubah, dan foto bila dibutuhkan. Migrasikan kategori default dengan aman.
- [ ] Tambahkan model **`stock_movements` sebagai buku mutasi (ledger)**: tipe `sale`, `void`, `purchase_receipt`, `transfer` bila ada, `opname_adjustment`, `refund` bila diaktifkan; setiap perubahan `current_stock` dicatat bersama sumber, nilai kuantitas bertanda, aktor dan waktu.
- [ ] Satukan perubahan stok + pencatatan ledger dalam **transaksi SQL yang sama**; tidak boleh ada pengurangan stok dari sisi Flutter yang melewati mekanisme tersebut. Buat idempotency key untuk mencegah pemrosesan pembayaran/penerimaan ganda.
- [ ] Lakukan backfill **saldo pembuka** pada ledger untuk data historis, bukan mengarang riwayat pergerakan masa lalu. Uji migrasi dengan transaksi yang sedang aktif.

**Output:** Hak akses server, produk kaya metadata, ledger stok yang bisa diaudit.  
**Selesai bila:** Semua aksi stok baru tercatat 1 kali secara atomik; kasir tidak bisa melakukan aksi manager lewat API; saldo toko A tidak pernah tercampur toko B.

### Sprint 5 - Pembelian, penerimaan, dan mutasi stok [P1]

**Cakupan:** C01, C02.

- [ ] Tambah data **supplier** minimal dan **faktur pembelian** (draft, diterima sebagian, diterima penuh, batal jika memenuhi syarat); nomor faktur, pemasok, tanggal, item, qty, harga beli, total, catatan.
- [ ] Pisahkan **membuat faktur** dari **menerima barang**: menambah stok **saat barang benar-benar diterima**, bukan semata saat invoice disimpan. Cegah penerimaan kuantitas melebihi sisa dan posting ganda.
- [ ] Tambah daftar riwayat penerimaan/mutasi dengan detail sumber dan operator, filter tanggal/produk, serta koreksi berbasis dokumen pembalik (jangan menghapus audit trail).
- [ ] Jika hanya satu toko/outlet, tunda **transfer antaroutlet** sampai model multi-outlet tersedia. Mutasi internal koreksi dan penerimaan tetap ditangani melalui ledger.
- [ ] UI HP berupa daftar/kartu & form vertikal; tablet berupa daftar/tabel + panel detail atau form dua kolom sesuai ruang.

**Output:** Modul faktur, penerimaan barang, riwayat mutasi; semua posting terhubung ke ledger.  
**Selesai bila:** Faktur tanpa penerimaan tidak mengubah stok; penerimaan parsial menambah qty yang diterima tepat satu kali; gagal jaringan/retry tidak membuat penerimaan dobel.

### Sprint 6 - Revisi profesional stok opname (memanfaatkan modul yang ada) [P1 tinggi]

**Cakupan:** B09, terkait C02/C04. **Tidak membangun ulang modul** `lib/features/stock_opname/`.

#### 6.1 Alur operasional yang dituju

| Tahap/status | Aktivitas pengguna | Aturan server dan hasil |
|---|---|---|
| **1. Draft** | Buat sesi, pilih outlet/lokasi (bila didukung), cakupan produk/kategori, nomor sesi, petugas, tanggal, catatan | Tidak memengaruhi stok. Pastikan tidak ada sesi aktif tumpang tindih untuk produk yang sama. |
| **2. Counting** | Mulai sesi, lakukan hitung fisik produk (cari, scan barcode bila ada, input qty dan catatan). Simpan bertahap | Catat waktu hitung/aktor. Hanya produk yang dilacak stok; angka 0 valid, `null` berarti belum dihitung. |
| **3. Review** | Periksa total dihitung, belum dihitung, selisih plus/minus, dan nilai selisih; beri alasan item selisih | Sesi belum boleh diposting bila masih ada item wajib yang belum dihitung, kecuali ditandai **dikecualikan** dengan alasan dan izin. |
| **4. Recount (bila perlu)** | Petugas lain/manager meminta hitung ulang atas selisih besar | Simpan riwayat hitung pertama dan kedua, catatan, aktor serta hasil final; tidak menimpa jejak hitung terdahulu. |
| **5. Approval** | Pemilik/manager menyetujui hasil dengan ringkasan dampak; untuk toko 1 orang, pemilik boleh menyetujui sendiri dengan jejak audit | Status persetujuan dan pelaku dicatat; penolakan mengembalikan ke review. |
| **6. Posting** | Posting koreksi stok | **RPC atomik dan idempotent** membuat adjustment ledger dan memperbarui saldo; sesi terkunci `posted/completed`, laporan selisih tersedia. |
| **7. Cancel** | Batalkan sesi yang belum diposting dengan alasan | Tidak mengubah stok; catat siapa, waktu, alasan. Sesi yang sudah posting tidak dihapus: koreksi melalui transaksi penyesuaian terotorisasi. |

#### 6.2 Aturan akurasi yang wajib (bukan kosmetik)

- [ ] **Jangan** lagi langsung memakai `UPDATE products SET current_stock = physical_count` untuk sesi lama yang tetap membolehkan penjualan selama hitung. Contoh: stok awal 10, terjual 2 sebelum dihitung -> fisik dihitung 8, lalu terjual 1 lagi -> stok seharusnya 7. Finalisasi absolut ke 8 membuat stok salah.
- [ ] Gunakan ledger untuk menghitung **stok sistem pada waktu hitung** (`expected_at_count`), dan `variance = counted_qty - expected_at_count`. Saat posting, tambahkan **delta selisih** itu terhadap saldo terkini dalam transaksi database, sehingga mutasi setelah hitung tetap diperhitungkan.
- [ ] Simpan versi/cutoff yang jelas (waktu atau urutan movement), jumlah fisik, siapa menghitung, dan histori perubahan. Terapkan row locking/serialisasi dan uji race condition ketika checkout berlangsung tepat saat posting.
- [ ] Bila ledger belum dapat dijamin lengkap, **jangan lepaskan fitur opname baru**: untuk sementara terapkan mode freeze per produk/cakupan selama sesi hitung atau tampilkan blokir finalisasi dengan alasan. Tidak boleh ada kondisi setengah aman.
- [ ] Penghitungan harus memberi dukungan `track_stock`; produk jasa/non-stok tidak otomatis dimasukkan ke sesi. Tetapkan aturan stok negatif, item yang tidak dihitung, item ditambah/dihapus saat sesi, dan produk dinonaktifkan.
- [ ] Tambahkan **otorisasi, audit**, pengecekan qty nonnegatif, permintaan recount yang melebihi ambang configurable, serta nomor referensi unik per toko.
- [ ] Tangani konflik edit dari HP dan tablet pada produk sama; hasil usang tidak boleh diam-diam menggantikan hitungan yang baru.
- [ ] Pertahankan daftar/detil/review yang sudah ada, tingkatkan indikator progres, halaman review, mode tanpa jaringan (draft lokal bila aman), status dan riwayat laporan.

**Output:** Stok opname yang memiliki alur hitung -> review -> hitung ulang (opsional) -> persetujuan -> posting selisih.  
**Selesai bila:** Semua perubahan stok terjejak; sesi tidak dapat posting dua kali; penjualan yang terjadi ketika opname tidak hilang; produk belum dihitung tidak diam-diam diposting; validasi izin dan konflik multi-device lolos.

### Sprint 7 - Buka/tutup kasir dan kontrol transaksi [P1]

**Cakupan:** C03, B05 (status shift), B11 (void), B10 (izin).

- [ ] Tambah siklus **buka shift** (kasir, outlet, kas awal, waktu) -> transaksi terikat ke shift -> **tutup shift** (hitung kas fisik, catat selisih, alasan, waktu, pelaku).
- [ ] Pisahkan subtotal cash vs EDC vs transfer; rumus **kas seharusnya = kas awal + penerimaan tunai - pengeluaran tunai + kas masuk lainnya - kas keluar lainnya**, berdasarkan transaksi yang sah pada shift. Pembayaran non-tunai dilaporkan, bukan otomatis dihitung sebagai kas fisik.
- [ ] Dialog PIN persetujuan untuk tindakan yang membutuhkan manager; verifikasi di server, bukan hanya dialog UI. Tunda / tolak penutupan bila pembayaran masih diproses, dan hindari shift aktif dobel untuk kasir/terminal sesuai kebijakan.
- [ ] Tambah laporan rekap dan bukti tutup shift yang dapat dicetak/ekspor dengan izin sesuai peran.
- [ ] Rapikan **void** yang sudah ada: alasan wajib, konfirmasi, jejak audit, kebijakan sesudah tutup shift; tetap bedakan void dari **refund** (backlog terpisah).
- [ ] Badge shift dashboard harus merefleksikan status server yang nyata, bukan dekorasi.

**Output:** Buka/tutup kasir, rekonsiliasi pembayaran, PIN/otorisasi, laporan shift.  
**Selesai bila:** Satu shift tidak bisa ditutup dua kali; nilai kas sesuai jenis pembayaran; shift dan saldo tidak saling tertukar antar kasir/outlet.

### Sprint 8 - Perbaikan POS, dashboard, laporan, pengaturan dan perangkat [P1]

**Cakupan:** B01-B06, B08, B11-B12; penyempurnaan B07/B10.

- [ ] **POS & keranjang:** pertahankan fungsi yang ada, rapikan hierarki kategori -> produk -> keranjang -> ringkasan -> bayar -> sukses -> struk; status pesanan dan detail diskon/pajak jelas; cegah checkout dobel.
- [ ] **Pesanan tersimpan:** karena sekarang lokal `SharedPreferences`, simpan order bersama di server per outlet bila dua perangkat harus bisa mengakses order sama. Terapkan versi/lock konflik, owner, dan invalidasi cache saat logout.
- [ ] **Struk dan printer:** pertahankan PDF/thermal; sediakan status tersambung, printer tidak tersedia, retry, format output sesuai perangkat; kirim melalui share sheet jika didukung. Mode checker/dapur/label hanya dibangun bila kebutuhan dan jenis printer tersedia.
- [ ] **Dashboard:** KPI dengan data asli, indikator shift dan notifikasi terhubung ke alur, search memiliki aksi nyata atau dihapus, empty state toko baru, tampilan ringkas HP dan komposisi panel tablet.
- [ ] **Laporan:** filter rentang tanggal, outlet/kasir/status/metode sesuai izin; perbaiki kategori laporan, PDF, grafik dan empty state, sinkronisasi data dengan shift, transaksi void, pembelian dan opname.
- [ ] **Pengaturan:** profil toko mengambil hasil wizard; pajak/diskon dihitung konsisten **server dan Flutter**; halaman metode pembayaran, struk, dan printer menampilkan status valid.
- [ ] **Navigasi:** kelompokkan modul Inventori/Penjualan/Karyawan/Pengaturan, menu yang terkunci dibedakan, semua halaman memberi konteks outlet/akun. Aktifkan fitur absensi/rekap kas lama **hanya setelah** audit RLS, izin, dan QA lulus.

**Output:** Penyempurnaan workflow POS dan manajemen tanpa menduplikasi modul lama.  
**Selesai bila:** Seluruh aksi yang terlihat berfungsi, data lintas perangkat sinkron sesuai kebijakan, dan sistem tidak meloloskan operasi tanpa izin.

### Sprint 9 - Fitur pelengkap yang masih gap [P2, berdasarkan kebutuhan]

**Cakupan:** C05-C09.

- [ ] **C05 Refund:** pisahkan dari void, refund penuh/parsial, transaksi pengembalian, dampak stok dan shift, histori & otorisasi. Aktifkan bila metode pembayaran dan kebijakan pengembalian telah jelas.
- [ ] **C06 Bahasa:** Indonesia/Inggris melalui lokalisisasi string, pilihan bahasa dan persistensi per pengguna/perangkat.
- [ ] **C07 Sinkronisasi/notifikasi:** status terakhir tersinkron, antrian retry, konflik dan pemberitahuan stok/shift operasional. Jangan membuat notifikasi fiktif.
- [ ] **C08 Share struk:** share sheet umum lebih dulu; integrasi email/WA/SMS khusus hanya bila kanal dan izin telah direncanakan. **Tidak ada verifikasi OTP WhatsApp** pada bagian ini.
- [ ] **C09 Promo/order online/marketplace:** susun kebutuhan dan integrasi terpisah; **bukan blocker** alur daftar, POS, atau stok opname.

**Output:** Backlog P2 terukur, implementasi hanya yang mendapat prioritas produk.  
**Selesai bila:** Modul yang diambil memiliki spesifikasi, hak akses, pengujian, dan kanal integrasi yang jelas.

## 4. Matriks hak akses awal (untuk disetujui pada Sprint 0)

| Aksi | Owner/Admin | Manager | Kasir | Gudang | Staf |
|---|---|---|---|---|---|
| POS dan transaksi | Ya | Ya | Ya | Tidak | Berdasarkan tugas |
| Void transaksi | Ya | Ya | Minta persetujuan | Tidak | Tidak |
| Laporan lengkap / ekspor | Ya | Ya | Laporan shift sendiri | Stok saja | Tidak |
| Kelola produk, harga & pajak | Ya | Produk (bila ditugaskan) | Tidak | Stok & metadata terbatas | Tidak |
| Pembelian dan penerimaan barang | Ya | Ya | Tidak | Terima barang | Tidak |
| Hitung fisik opname | Ya | Ya | Berdasarkan izin | Ya | Berdasarkan izin |
| Setujui/post opname | Ya | Ya | Tidak | Tidak | Tidak |
| Tutup shift | Ya | Ya | Shift sendiri (persetujuan bila perlu) | Tidak | Tidak |
| Karyawan dan pengaturan role | Ya | Terbatas | Tidak | Tidak | Tidak |

> Ini **kebijakan awal yang diusulkan**, bukan deskripsi implementasi saat ini. Hak akses final disimpan dan ditegakkan di server. Untuk pemilik toko tunggal, Owner dapat memegang seluruh izin dengan audit yang sama.

## 5. Standar responsif HP dan tablet: berlaku di SEMUA sprint

| Viewport uji (logical dp) | Fokus wajib |
|---|---|
| HP kecil **360 x 800** | Form/keyboard/CTA tidak tertutup, kartunya tidak overflow, area sentuh cukup |
| HP umum **390 x 844** | Detail visual, POS satu kolom, bottom action aman safe area |
| HP besar **430 x 932** | Pemanfaatan whitespace tanpa form menjadi terlalu lebar |
| Tablet kecil portrait **600 x 960** | Tidak memaksa panel samping lebar; dialog, tabel dan card tetap terbaca |
| Tablet portrait **800 x 1280** | Form onboarding terpusat, KPI grid adaptif, data operasional nyaman |
| Tablet landscape **1280 x 800** | Navigation rail + katalog + keranjang / detail dengan sisa ruang realistis |

**Aturan implementasi:**

- [ ] Gunakan `LayoutBuilder`/`MediaQuery` untuk **lebar yang benar-benar tersedia** setelah navigation rail, panel keranjang, padding, dan safe area; `shortestSide >= 600dp` hanya klasifikasi perangkat, **bukan penentu tunggal kolom**.
- [ ] Ponsel tetap portrait sesuai kebijakan existing; tablet portrait+landscape. Jika kebijakan berubah, tambahkan tes orientasi dan navigasi.
- [ ] Pakai satu komponen bisnis dengan layout adaptif; HP umumnya list/form vertikal + cart halaman/sheet, tablet dapat dua panel/grid jika cukup ruang.
- [ ] Hindari fixed width yang menimbulkan overflow (panel keranjang 380dp, kolom search 320dp, modal berukuran statis). Tetapkan min/max width dan fallback menumpuk.
- [ ] Uji keyboard aktif, long text, font scaling 1.0/1.3/1.6, dialog full screen pada HP, data kosong/banyak, loading, gagal internet, scroll, safe area dan touch target sekitar 44-48dp.
- [ ] Gunakan **golden/widget tests** untuk layout utama dan smoke test fisik/emulator sebelum tiap gelombang dirilis.

## 6. Peta pekerjaan kode (indikatif)

| Area | Berkas dipertahankan/diubah | Komponen baru yang diusulkan |
|---|---|---|
| Auth & routing | `lib/screens/auth/register_screen.dart`, `login_screen.dart`, `lib/services/auth_service.dart`, `lib/providers/auth_provider.dart`, `lib/config/app_router.dart` | `email_verification_pending_screen.dart`, `business_onboarding_provider.dart`, onboarding routes |
| Profil usaha | `lib/services/store_service.dart`, `lib/models/profile.dart`, `lib/screens/settings/sheets/outlet_settings_sheet.dart` | `features/business_onboarding/screens/{business_type,business_profile}_screen.dart`, model/status business |
| Persiapan sistem | `lib/screens/dashboard/dashboard_screen.dart` | `features/business_onboarding/screens/initial_setup_screen.dart`, `services/bootstrap_service.dart`, manifest/cache scoped |
| Produk & inventori | `lib/models/product.dart`, `lib/screens/products/*`, `lib/services/product_service.dart`, `lib/features/stock_opname/*`, `lib/services/stock_opname_service.dart` | `features/purchasing/*`, `features/stock_movements/*`, tambahan service/repository/RPC inventory |
| Kasir & izin | `lib/screens/pos/*`, `lib/services/transaction_service.dart`, `lib/features/attendance/*`, `lib/config/feature_flags.dart` | `features/roles/*`, `features/cash_shift/*`, user-role mapping dan audit |
| Laporan/setting/desain | `lib/screens/reports/*`, `lib/screens/settings/*`, `lib/widgets/app_drawer.dart`, `app_nav_rail.dart`, `lib/config/app_theme.dart`, `lib/utils/responsive.dart` | Token/design widgets adaptif, tes responsif, halaman pelengkap |
| Backend | `supabase/complete_fresh_setup.sql`, `supabase/migrations/*`, RLS/RPC terkait | **Migrasi SQL baru berurutan** untuk bisnis, RBAC, ledger, pembelian, opname, shift; update fresh-setup setelah diuji |

**Penting:** Nama berkas baru adalah **usulan**, belum ada di arsip. Jangan memodifikasi migrasi historis yang sudah dipakai di production; buat migrasi baru yang dapat dijalankan bertahap dan uji RLS tiap langkah.

## 7. Rencana pengujian minimum dan Definition of Done

### Skenario penerimaan end-to-end

| ID tes | Skenario | Hasil yang harus terjadi |
|---|---|---|
| T01 | Daftar 4 field, sandi berbeda/pendek/email tidak valid | Ditolak jelas di form; tak ada input/OTP WhatsApp |
| T02 | Daftar valid, email belum diklik, coba login/deep-link `/pos` | Masuk layar cek email / ditolak, **bukan** dashboard |
| T03 | Klik tautan email, login lalu pilih usaha, tutup app di tengah pengisian | Saat kembali data tersimpan dan lanjut dari tahap yang tepat |
| T04 | Bootstrap gagal saat 60%, retry, login akun sama di tablet kedua | Tidak ada data dobel, tablet inisialisasi sendiri, wizard bisnis tidak diulang |
| T05 | Pengguna lama dengan toko dan transaksi | Histori tidak hilang; migrasi `ready` sesuai kelengkapan profil |
| T06 | Kasir mencoba void/post opname/tutup shift manager via API | Server menolak sesuai izin, tercatat event gagal bila relevan |
| T07 | Beli produk 2 kali, void sekali, terima stok sebagian | Mutasi dan saldo konsisten, tidak ada posting ganda |
| T08 | Selama opname, POS menjual 1 barang setelah dihitung | Posting **delta** selisih tidak menghapus penjualan setelah hitung |
| T09 | Dua perangkat mengubah hitung produk yang sama / dua kali klik finalisasi | Konflik tertangani; sesi tidak diposting dua kali |
| T10 | Ada 1 item opname belum dihitung/ditolak review | Posting dicegah sampai diperbaiki/dikecualikan secara sah |
| T11 | Faktur disimpan tanpa barang diterima, kemudian terima parsial | Stok baru bertambah pada penerimaan; duplikasi ditolak |
| T12 | Buka shift, bayar tunai + EDC + transfer, tutup kasir | Rekap kas menghitung tunai secara benar, non-tunai terpisah |
| T13 | HP/tablet rotasi (sesuai policy), font scale besar, keyboard dan modal | Tidak overflow, tindakan utama tetap dapat dicapai |
| T14 | User A -> logout -> user B di device yang sama | Cache produk, cart, business, saved order, dan izin user A tidak bocor |
| T15 | Gagal jaringan, ulang RPC pembayaran/penerimaan/post opname | Operasi atomik/idempotent, tidak menggandakan uang/stock movement |

### Definition of Done untuk SETIAP tiket

- [ ] Implementasi mengikuti pola layanan/provider/widget yang ada; tidak ada kode duplikat yang tidak perlu.
- [ ] Migration aditif, kebijakan RLS dan izin diuji dengan user yang berhak dan tidak berhak.
- [ ] Loading, error, empty state, validasi form, retry, dan logout/relogin tertangani.
- [ ] Widget/unit test dan setidaknya satu skenario integrasi untuk transaksi finansial/stok.
- [ ] HP dan tablet diuji pada ukuran sasaran; tidak ada overflow, elemen terpotong, atau keyboard menutupi tombol utama.
- [ ] Audit log tersedia untuk perubahan sensitif, dokumentasi dan changelog diperbarui.
- [ ] Tidak ada regresi POS, cetak, laporan dasar, dan data toko lama; migrasi berhasil pada staging dengan rollback/forward fix teruji.

## 8. Backlog terhubung langsung ke gap report (agar tidak ada yang terlupa)

| ID gap | Rencana eksekusi | Prioritas |
|---|---|---|
| A01-A02 | Sprint 1: register/login/email confirmation | P0 |
| A03-A05, A07 | Sprint 2: jenis usaha, profil, skema, guard | P0 |
| A06, A08 | Sprint 3: bootstrap, dashboard siap | P0 |
| B01-B02 | Sprint 8: POS/keranjang/pembayaran | P1 |
| B03 | Sprint 8; share tingkat lanjut Sprint 9 | P1/P2 |
| B04-B06 | Sprint 8: menu, dashboard, laporan | P1 |
| B07 | Sprint 4, diteruskan Sprint 8 | P1 |
| B08 | Sprint 4 + 8: profil usaha & pajak | P1 |
| B09 | Sprint 6: opname profesional | P1 |
| B10-B11 | Sprint 4 + 7 + 8: karyawan, void & role | P1 |
| B12 | Sprint 8: saved order lintas perangkat | P1 |
| C01-C02 | Sprint 5: faktur, penerimaan, mutasi | P1 |
| C03 | Sprint 7: buka/tutup kasir | P1 |
| C04 | Sprint 4: RBAC server | P1 |
| C05-C09 | Sprint 9: kebutuhan opsional/lanjutan | P2 |

## 9. Risiko, kontrol, dan keputusan produk

| Risiko | Kontrol yang direncanakan |
|---|---|
| Email tidak diterima / tautan salah | Konfigurasi sender/redirect, layar resend, rate limit, penanganan link expired, tes Android/iOS |
| User lama terkunci atau data toko berubah | Migrasi aditif + backfill selektif, staging dengan salinan anonim data, rollback, uji regresi |
| Dashboard terbuka saat status belum siap | State machine tunggal, GoRouter guard, aturan RLS/akses data, E2E deep link |
| Mengunduh aset lokal berulang | Manifest remote terpilah, versioned cache, idempotensi; aset APK/IPA tidak diunduh ulang |
| Penjualan paralel dengan stok opname | Ledger mutasi + cutoff waktu hitung + posting delta atomik; jika belum siap, freeze scope untuk sesi pendek |
| Double checkout / double posting | Kunci transaksi, idempotency key, unik constraint dan audit |
| Hak akses aman hanya dari UI | Enforce backend/RLS, deny-by-default, tes user lintas toko/peran |
| Tablet portrait / layar sempit | Breakpoint berdasar ruang aktual, uji 600dp, responsif dan UI test rutin |
| Scope tumbuh meniru seluruh Majoo | Pisahkan R1-R3 wajib dan R4 P2 terpilih; kemajuan berdasarkan kualitas, bukan jumlah screenshot yang ditiru |

**Keputusan yang menjadi default rencana (dapat diubah bila ada alasan produk):**

1. Konfirmasi akun adalah **tautan email**, bukan email OTP numerik ataupun WhatsApp OTP.
2. Data bisnis yang wajib saat onboarding minimal **jenis usaha + nama usaha**; data lain dapat wajib/opsional sesuai kebutuhan operasional final, tetapi tidak mencampur identitas pemilik.
3. Persiapan sistem mengunduh **hanya data/aset jarak jauh yang diperlukan**, bukan memaksa download seluruh berkas aplikasi.
4. Satu usaha/outlet aktif per akun mengikuti pola kode saat ini; dukungan multi-outlet/transfer lokasi ditentukan terpisah karena memengaruhi skema, izin, dan stok.
5. Opname memerlukan **ledger mutasi** sebelum dapat berjalan dengan transaksi penjualan paralel secara aman; tidak mengandalkan override absolut.
6. Rilis awal **tidak diblokir** oleh refund, marketplace, promo, order online, atau multi-bahasa kecuali prioritas bisnis berubah.
7. Estimasi kalender sengaja belum dikunci karena ukuran tim, fasilitas staging, hasil tes awal, dan konfigurasi Supabase aktif belum diketahui. **Urutan dan kriteria selesai sudah tetap**; estimasi dapat dibuat setelah Sprint 0.

## 10. Urutan pekerjaan pertama yang bisa langsung dikerjakan

1. **Sprint 0:** audit versi database sebenarnya dan buat migration plan + tes baseline.
2. **Sprint 1:** rapikan registrasi 4 field, konfigurasi Supabase email verification, buat state/layar verifikasi, uji deep link.
3. **Sprint 2:** tambah skema jenis usaha/status setup, business wizard, dan router guard yang menangani pengguna lama.
4. **Sprint 3:** bootstrap data/aset yang benar-benar perlu dan dashboard siap dengan empty state.
5. **Berikutnya:** model role + ledger sebelum menambah fitur yang mengubah stok/uang; lanjut pembelian, stok opname aman, dan tutup kasir.
6. **Setiap sprint:** review desain HP/tablet, tes widget/integrasi, dan pemeriksaan regresi.

---

**Status akhir dokumen:** Rencana siap dijadikan backlog teknis/daftar pekerjaan. **Belum ada source code aplikasi yang diubah.** Dokumen tidak mengklaim pengujian aplikasi/backend sudah dilakukan.
