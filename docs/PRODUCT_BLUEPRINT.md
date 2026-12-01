# Etoong Product Blueprint

**Status:** Draf v0.22 mengikuti Revisi 6 [ALUR_PRODUK.md](ALUR_PRODUK.md). Server H3R-a sudah terpasang di Etoong Dev. Alur masuk PIN dan Keluar Kasir **diimplementasi lokal (H3R-c)**; build belum dirilis.
**Tanggal:** 26 November 2026
**Fungsi:** acuan tunggal untuk alur, fitur, role, dan batas pengerjaan. Dipakai sebagai konteks untuk setiap paket kerja agar pengerjaan tidak keluar batas.
**Sumber bukti:** pembacaan source client Flutter dan migration Supabase, test lokal, verifikasi katalog dan integritas data hosted PK-03 secara read-only, dokumen aktif di `docs/`, 33 tangkapan layar Majoo (`referensi_design.zip`), dokumentasi dan diskusi publik Supabase (hanya untuk menilai kelayakan `D-17`), dan diskusi dengan PO.

## 0. Cara memakai dokumen ini

1. Dokumen ini adalah acuan arah. Mengubah lingkup berarti merevisi dokumen ini dulu (tambahkan tanggal revisi), baru pengerjaan.
2. Setiap prompt pengerjaan wajib menyebut ID dari dokumen ini (mis. `S-01`, `P-04`, `D-05`, `PK-03`) dan menyalin bagian **Batas paket** (bagian 10).
3. Dokumen ini tidak menggantikan `PRD.md` (dokumen produk; `PRODUCT.md` kini hanya penunjuk), `ARCHITECTURE.md`, `ROADMAP.md`, `DATABASE.md`, dan `QUALITY.md`. Bagian di dokumen lain yang sudah usang dicatat di Lampiran C.
4. Label bukti yang dipakai:
   - **[kode]** dibaca langsung dari source.
   - **[ref]** terlihat di tangkapan layar Majoo.
   - **[PO]** keputusan atau permintaan PO.
   - **[usul]** usulan penyusun beserta alasannya, belum disetujui.
   - **[inferensi]** disimpulkan dari kode dan belum diuji di runtime.
5. Catatan sumber: zip referensi hanya berisi tangkapan layar **Majoo**. Tidak ada tangkapan layar Moka POS, dan pencarian web untuk hak akses Moka tidak menghasilkan sumber yang bisa diverifikasi. Dokumen ini tidak membuat klaim tentang Moka.
6. Batas kebenaran: klaim hosted PK-03 dibatasi pada verifikasi read-only yang dicatat di paket review. Smoke tulis dan uji JWT/RLS hosted dengan sesi pengguna belum dijalankan. Status `device tested` dan `UAT passed` tetap belum tercapai untuk modul mana pun.

## 1. Ringkasan temuan

1. **Fondasi kuat, lapisan produk belum selesai.** Multi-tenant, RBAC 5 role, register, shift, ledger keuangan, dan laporan server-authoritative sudah ada. Yang kurang adalah alur harian yang utuh, pengelolaan karyawan yang layak, dan penegakan role yang konsisten.
2. **Identitas karyawan.** PK-06b dan PK-06c menambahkan akun karyawan tanpa email, masuk lewat nama + PIN, dan perangkat terdaftar. Alur perangkat yang diputuskan setelah kedua paket itu ada di A-01, A-03, dan `D-17`.
3. **Jenis usaha hanya label.** Ada 5 nilai, dan tidak ada perilaku aplikasi yang berubah karenanya. Daftar nilai tersebar di 5 tempat kode dan SQL. [kode]
4. **Toko, organisasi, register, dan 3 kategori produk dibuat saat `signUp`, sebelum email diverifikasi.** Pendaftar yang tidak pernah verifikasi meninggalkan baris yatim. [kode]
5. **Hardening data PK-03 sudah deployed ke `Etoong Dev`.** Migration forward-only menutup pembacaan `pin_hash`, tulis langsung tabel absensi/opname, pembacaan transaksi lintas hak, dan pembacaan shift Kasir lain. Verifikasi hosted PK-03 dilakukan read-only; smoke tulis dan uji JWT/RLS dengan sesi pengguna belum dijalankan. Verifikasi PIN absensi dan batas percobaan server dikerjakan di PK-06a dan sudah deployed 16 November 2026. (Bagian 6, `S-01` sampai `S-04`, `S-11`.) [kode, test lokal, katalog hosted]
6. **Empat izin tampil di matriks tetapi tidak ditegakkan server:** `pos.discount`, `products.price.edit`, `store.tax`, `attendance.report`. Banyak layar juga tidak punya gate UI sama sekali (POS, Produk, Laporan, Rekap Kas, Pengaturan, Cabang, Void). [kode]
7. **Layar Shift Kasir menampilkan angka nol.** `get_active_cash_shift_v2` hanya mengembalikan modal awal, sehingga "Uang seharusnya di laci" dan sheet Tutup Shift tidak menampilkan penjualan, kas masuk, atau kas keluar. [kode, belum dijalankan di perangkat]
8. **Beberapa pengaturan tampak berfungsi tetapi dekoratif:** pajak inklusif, biaya layanan, biaya kemasan, Dine In/Take Away/Delivery, QRIS/Transfer, dan pengiriman hanya tersimpan lokal dan tidak dipakai di total atau struk. [kode]
9. **Fitur standar POS UMKM yang belum ada:** pelanggan, diskon persen atau per item, promo, varian/modifier, refund, kas bon, QRIS di checkout, laba rugi, scan barcode, import produk, multi-printer, dan struk digital. (Bagian 7.) [kode]
10. **Laporan Tutup Kasir, PIN tutup kasir, dan layar "Buka Kasir" belum ada**, padahal itu inti alur harian di aplikasi referensi. [ref]

## 2. Tujuan, non-tujuan, dan anti-tujuan

### Tujuan

- Pemilik usaha dapat memakai Etoong dari **daftar akun sampai tutup kasir** tanpa bantuan teknis.
- Satu alur harian yang jelas: buka kasir, jual, catat pengeluaran, tutup kasir, lihat dan cetak laporan.
- Setiap role hanya melihat dan melakukan apa yang menjadi haknya, **ditegakkan di server**, bukan hanya disembunyikan di layar.
- Angka uang selalu dihitung server dan bisa ditelusuri ke aktor dan waktu.
- Tampil dan berfungsi: setiap pengaturan atau menu yang terlihat pengguna harus bekerja dari ujung ke ujung.

### Non-tujuan (periode ini)

- Offline cash POS (M4) dan seluruh offline lanjutan (M5) sebelum UAT lulus.
- Integrasi marketplace (GrabFood, GoFood, dsb.).
- Loyalty dan CRM penuh, payroll, akuntansi lengkap (jurnal, neraca), billing atau langganan.
- Verifikasi akun lewat WhatsApp OTP.
- Multi-bahasa (Majoo menyediakan Indonesia dan Inggris [ref]; Etoong tetap Indonesia).

### Anti-tujuan (dianggap gagal walau lulus test)

- Fitur atau pengaturan yang terlihat tetapi tidak berfungsi.
- Izin yang hanya hiasan di UI atau hanya ada di seed.
- Angka uang yang dihitung di client.
- Mengubah migration yang sudah di-push atau mengubah hosted tanpa approval eksplisit.
- Percabangan kode besar per jenis usaha.
- Menyimpan sesi Owner di perangkat bersama, atau membiarkan beberapa orang bertindak atas nama satu akun di server.

## 3. Aktor, role, dan izin

### 3.1 Aktor dan role

Label di layar (sudah dipakai di `StoreRole.labels`): **Pemilik, Manajer, Kasir, Gudang, Staf**. Kode tetap `owner`, `manager`, `cashier`, `warehouse`, `staff`. Tabel di bawah memakai istilah Owner/Manager untuk keterbacaan. [PO, 13 November]

| Role | Siapa | Tujuan role | Catatan |
|---|---|---|---|
| **Owner** | Pemilik usaha. Pembuat akun pertama. | Akses penuh: pengaturan, pajak, tim, cabang, register. | Diberikan otomatis lewat `stores.owner_id`. Tidak bisa ditetapkan dari UI. `has_store_permission` meloloskan owner untuk permission apa pun. [kode] Masuk dengan email di HP Pemilik (Ringkasan Usaha); **K46:** Pemilik tidak tampil di roster dan tidak dapat masuk PIN pada perangkat outlet bertoken (PIN dipakai untuk bukti aksi dan layar kunci HP Pemilik). |
| **Manager** | Orang kepercayaan pemilik (setara Admin/Manager di Majoo [ref]). | Operasional harian cabang: kasir, produk, pembelian, opname, shift, laporan, absensi (**K47** per outlet). | Tanpa `store.settings` dan `store.tax`. Memegang `staff.manage` dengan batas di server, hanya boleh mengelola Kasir dan Gudang (peran Staf tidak dapat dipilih lagi, **K50**). |
| **Kasir** | Penjaga kasir. | Menjual dan mencatat kas di laci yang ia buka (**K48**). Boleh menutup laci yang dibuka orang lain di cabangnya. | Tanpa `pos.void`, `reports.view`, `shift.manage`. Masuk langsung ke POS; Beranda berisi Beranda Kasir. |
| **Gudang** | Petugas stok. | Produk, pembelian, penerimaan, koreksi stok, hitung opname (**K49** Beranda Gudang). | Tanpa akses kasir atau kartu penjualan. |
| **Staf** *(tidak dipakai lagi, K50)* | Pegawai umum (legacy). | Lihat stok, bantu hitung opname, absen. | Tidak dapat dipilih lagi untuk karyawan baru atau ubah peran (`StoreRole.assignable` & Edge `create-employee`). Data & izin DB tetap sementara; tampil sebagai *"Staf (tidak dipakai lagi)"* dengan tombol **Ganti peran**. |
| Admin organisasi | Peran tingkat organisasi (`organization_members.role = admin`). | Mengelola cabang. | **Dipetakan menjadi `owner` di semua cabang**, tanpa UI dan tanpa audit. Lihat `S-08`, `D-09`. [kode] |
| Karyawan (akun internal) | Semua selain Owner: Manager, Kasir, Gudang, Staf. Dibuat Owner (Manager hanya untuk Kasir, Gudang, Staf) di Pengaturan **tanpa email**. | Masuk lewat nama + PIN pada perangkat terdaftar; absen dengan PIN yang sama. | Satu daftar orang untuk masuk dan absen (`D-05`, `D-17`). Karyawan lama di tabel `employees` dimigrasikan. [PO] |

Majoo membedakan 6 role bawaan: Manager, Admin, Waiters, Warehouse, Kasir, Staff, dipilih satu per orang lewat modal "Hak Akses" [ref]. Etoong belum punya **Waiter** (pramusaji). Lihat `D-07`: tidak dibuat sekarang karena menunggu fitur meja dan pengambilan pesanan.

### 3.2 Prinsip izin

1. **Gate UI untuk kenyamanan, gate server untuk kebenaran.** Keduanya wajib. Hanya gate UI dianggap celah. [usul, sesuai prinsip produk 2 di `PRD.md` bagian 2]
2. **Default tolak.** Saat akses belum termuat, hasil `false`. (Sudah begitu di `canWidget`. [kode])
3. **Satu sumber matriks.** `store_role_permissions` (seed migration), `lib/config/permissions.dart`, dan tabel di dokumen ini harus selaras. Test `permissions_test.dart` menjaga keselarasan sisi client. [kode]
4. **Menambah atau mengubah izin = migration baru**, bukan UI. Matriks bersifat global per role, bukan per toko, dan tidak ada role kustom. [kode]
5. **Tindakan sensitif memakai PIN ulang** (step-up): Tutup Kasir, void, dan reset PIN. Bukti Tutup Paksa lama masih diterima untuk Tutup Kasir. PIN bawaan tetap boleh dipakai dan penggunaannya ditandai di log aktivitas (D19c di `ALUR_PRODUK.md`; lihat `D-13`).

### 3.3 Katalog izin saat ini (28)

`store.settings`, `store.tax`, `staff.manage`, `pos.sell`, `pos.void`, `pos.discount`, `reports.view`, `products.manage`, `products.price.edit`, `purchasing.manage`, `purchasing.receive`, `inventory.view`, `inventory.adjust`, `expenses.record`, `expenses.manage`, `opname.count`, `opname.review`, `opname.approve`, `opname.post`, `opname.exception`, `shift.open`, `shift.close`, `shift.manage`, `shift.cash_movement`, `attendance.view`, `attendance.manage`, `attendance.clock`, `attendance.report`. [kode]

PK-04a menegakkan `pos.discount`, `products.price.edit`, `store.tax`, dan `attendance.report` di server. `expenses.record` dimiliki Owner, Manager, dan Kasir; `expenses.manage` dimiliki Owner dan Manager. Menambah karyawan memakai `staff.manage` dengan batas target di server. Di kode sekarang, mendaftarkan perangkat secara manual hanya bisa dilakukan Owner, durasi kunci otomatis memakai `store.settings`, dan reset PIN oleh Manager memakai `attendance.manage`.

### 3.4 Matriks fitur x role (TARGET)

PK-06b memakai `staff.manage` untuk pengelolaan karyawan (baris 33). Masuk dengan
nama dan PIN (PK-06c) sudah **dipasang di hosted** `Etoong Dev` pada 20 November
2026: migration `20261120000000` (29/29), `device-login` dan `device-employees`
aktif, smoke tulis hosted 9/9. Build aplikasi baru belum dirilis, jadi fitur ini
belum dapat dipakai pengguna akhir.

Legenda: ✔ penuh, ◐ terbatas (lihat catatan), — tidak. Kolom **Sekarang** menyatakan penegakan saat ini: `S` server menegakkan, `U` ada gate UI, `-` tidak ada.

| # | Fitur | Owner | Manager | Kasir | Gudang | Staf | Sekarang | Catatan target |
|---|---|:-:|:-:|:-:|:-:|:-:|:-:|---|
| **Penjualan** | | | | | | | | |
| 1 | Menjual di POS (`pos.sell`) | ✔ | ✔ | ✔ | — | — | S | Penjualan baru hanya oleh pembuka laci. |
| 2 | Diskon (`pos.discount`) | ✔ | ✔ | ✔ | — | — | S | Checkout server mewajibkan izin bila diskon transaksi atau item lebih dari nol. Batas diskon per peran = kelas 2. |
| 3 | Bebas pajak (alasan wajib) | ✔ | ✔ | ◐ | — | — | S,U | Server mewajibkan `pos.discount` dan alasan bebas pajak. |
| 4 | Simpan pesanan (Saved Order) | ✔ | ✔ | ✔ | — | — | S | — |
| 5 | Void transaksi (`pos.void`) + alasan + PIN | ✔ | ✔ | — | — | — | S | Bukti PIN sekali pakai. Koreksi mengikuti laci asal dan mencatat pelaku void. |
| 6 | Riwayat transaksi | ✔ semua | ✔ semua | ◐ miliknya, hari ini | — | — | S,U | Migration PK-03 deployed: `reports.view` = semua; Kasir tanpa izin itu hanya `cashier_id = auth.uid()` pada hari berjalan (Asia/Jakarta). UI menjelaskan batas ini dan menyembunyikan filter tanggal. |
| 7 | Cetak ulang struk | ✔ | ✔ | ◐ miliknya, hari ini | — | — | - | Ikut aturan #6. |
| **Shift dan kas** | | | | | | | | |
| 8 | Buka Kasir (`shift.open`) | ✔ | ✔ | ✔ | — | — | S | Satu shift terbuka per laci, bukan per orang. Diimplementasi lokal (H3R-a). |
| 9 | Tutup Kasir (`shift.close`) + PIN | ✔ | ✔ | ✔ | — | — | S | Boleh menutup laci cabang aktif tanpa menjadi pembukanya. Diimplementasi lokal (H3R-a). |
| 10 | Tutup Paksa (build lama) | ✔ di UI lama | ✔ di UI lama | UI lama tidak menampilkan | — | — | S,U lama | Server menerima `force_close_shift` sebagai bukti cadangan, tetap dengan `shift.close`. H3R-b tidak menampilkan tombol terpisah. |
| 11 | Kas masuk dan keluar (`shift.cash_movement`) | ✔ | ✔ | ✔ | — | — | S,U | Pembuka laci mencatat dari Rekap Kas. `shift.manage` tidak memberi pengecualian. |
| 12 | Ringkasan dan laporan tutup kasir lewat RPC | ✔ | ✔ | ✔ cabang aktif | — | — | S | `shift.open`, `shift.close`, `reports.view`, atau `shift.manage`. Blok rekonsiliasi ledger hanya `reports.view`. Diimplementasi lokal (H3R-a). |
| 13 | Kelola register (buat, ubah, nonaktif) | ✔ | ◐ lihat | — | — | — | S,U | Mutasi memakai `store.settings`. Melihat memakai `shift.manage`. Cabang harus menyisakan satu laci aktif. |
| **Pengeluaran dan Rekap Kas** | | | | | | | | |
| 14 | Catat pengeluaran lewat Rekap Kas (`expenses.record`) | ✔ | ✔ | ✔ | — | — | S | `record_expense_v1` memakai laci yang dibuka pelaku. Pada `/rekap-kas`, Kasir mendapat mode ringkas berisi tombol catat dan daftar pengeluaran miliknya hari ini. |
| 15 | Hapus pengeluaran hari ini (`expenses.manage`) | ✔ | ✔ | — | — | — | S | Hanya hari berjalan. Pengembalian kas mengikuti laci asal dan mencatat pelaku hapus. |
| 16 | Kelola kategori pengeluaran | ✔ | ✔ | — | — | — | S | `create_expense_category_v1` dan `delete_expense_category_v1` memakai `expenses.manage`. |
| 17 | Lihat Rekap Kas dan riwayat pengeluaran | ✔ | ✔ | ◐ | — | — | S | Pemilik dan Manajer dengan `reports.view` mendapat layar penuh dan riwayat. Kasir hanya melihat mode ringkas pengeluaran miliknya hari ini, tanpa agregat, pemilih tanggal, riwayat, kategori, atau hapus. |
| **Produk dan stok** | | | | | | | | |
| 18 | Lihat katalog | ✔ | ✔ | ✔ | ✔ | ✔ | S | — |
| 19 | Tambah dan ubah produk (`products.manage`) | ✔ | ✔ | — | ✔ | — | S | Tambah gate UI. |
| 20 | Ubah harga jual (`products.price.edit`) | ✔ | ✔ | — | — | — | S | Gudang boleh mengisi harga awal saat membuat produk; perubahan harga produk yang ada dijaga trigger server. |
| 21 | Nonaktifkan, aktifkan kembali atau hapus produk (`products.delete`) | ✔ | ✔ | — | — | — | S,U | Nonaktifkan sebagai pilihan utama. Hapus permanen hanya bila tidak ada rujukan pemakaian atau pesanan tersimpan aktif (`P-16`, `D-12`). |
| 22 | Kelola kategori produk (`products.manage`) | ✔ | ✔ | — | ✔ | — | S,U | Kategori berlaku untuk semua cabang dalam organisasi; jumlah produk hanya cabang aktif (`P-23`). |
| 23 | Lihat mutasi stok (`inventory.view`) | ✔ | ✔ | ✔ | ✔ | ✔ | S,U | — |
| 24 | Koreksi stok (`inventory.adjust`) | ✔ | ✔ | — | ✔ | — | S,U | — |
| 25 | Pembelian dan supplier (`purchasing.manage`) | ✔ | ✔ | — | ✔ | — | S,U | — |
| 26 | Terima barang (`purchasing.receive`) | ✔ | ✔ | — | ✔ | — | S,U | — |
| 27 | Opname: hitung (`opname.count`) | ✔ | ✔ | — | ✔ | ✔ | S | Migration PK-03 deployed dan mencabut tulis tabel langsung; seluruh mutasi lewat RPC. |
| 28 | Opname: review | ✔ | ✔ | — | ✔ | — | S | — |
| 29 | Opname: approve, post, pengecualian | ✔ | ✔ | — | — | — | S | Pemisahan pembuat dan penyetuju = kelas 2. |
| **Laporan** | | | | | | | | |
| 30 | Laporan penjualan, PDF, Excel (`reports.view`) | ✔ | ✔ | — | — | — | S (RPC) | Sembunyikan menu untuk non-pemegang. |
| 31 | Laporan semua cabang | ✔ | ◐ cabang yang diizinkan | — | — | — | S | — |
| 32 | Angka penjualan di Dashboard | ✔ | ✔ | ◐ transaksi sendiri hari ini | ◐ stok rendah | — | S | `get_daily_summaries` deployed sebagai `SECURITY DEFINER`: `reports.view` mendapat angka cabang; `pos.sell` tanpa izin laporan hanya transaksi sendiri hari ini dan pengeluaran 0; role lain ditolak `42501`. |
| **Tim dan absensi** | | | | | | | | |
| 33 | Kelola karyawan: tambah (tanpa email), ubah role dan cabang, nonaktifkan (`staff.manage`) | ✔ semua | ◐ hanya Kasir, Gudang, Staf | — | — | — | S,U | Manager ditolak bila target atau role baru adalah Manager atau Owner. Satu layar "Karyawan" tetap bagian `D-17`/PK-06b. [PO, 25 November 2026] PIN awal opsional; bila kosong, PIN awalnya 123456. Diimplementasi lokal (H1), belum di-deploy. Penugasan Kasir mengikuti `D-08`. |
| 34 | Kelola absensi dan reset PIN Kasir, Gudang, Staf (`attendance.manage`) | ✔ | ✔ | — | — | — | S,U | PIN Owner hanya dapat direset Owner sendiri (`D-13`). PIN Manager lain hanya dapat direset Owner. Fase A PK-06a: `set_employee_pin` wajib bukti `reset_pin` milik pelaku; `reset_user_pin` mencatat `store_activity_log` tanpa PIN. [PO, 25 November 2026] Reset memakai 123456 atau PIN pilihan yang tidak lemah; pengguna wajib menggantinya saat masuk berikutnya (D9c). Diimplementasi lokal (H1), belum di-deploy. |
| 35 | Absen masuk dan pulang (`attendance.clock`) | ✔ | ✔ | ✔ | ✔ | ✔ | S,U | PIN diverifikasi dan dikunci di server (`S-03`). Layar: Pilih Karyawan, PIN pad, Clock In/Clock Out [ref]. Wajib di perangkat yang sama untuk masuk dan pulang = kelas 2. Fase A PK-06a: `employee_clock_in/out(p_employee_id, p_pin)` mengembalikan hasil server; kunci 30 detik klien dihapus. |
| 36 | Rekap absensi (`attendance.report`) | ✔ | ✔ | — | — | — | S,U | Policy memberi pemegang `attendance.report` akses semua tanggal; `attendance.view` hanya hari ini (Jakarta). |
| **Pengaturan** | | | | | | | | |
| 37 | Profil toko, jenis usaha | ✔ | — | — | — | — | S (RLS) | UI saat ini bisa dibuka semua peran, simpan ditolak server. |
| 38 | Pajak | ✔ | — | — | — | — | S | Perubahan `tax_enabled` dan `tax_rate` dijaga `store.tax` lewat trigger server. |
| 39 | Metode bayar dan info bank di struk | ✔ | — | — | — | — | - | Saat ini lokal dan terbuka untuk semua. |
| 40 | Printer dan format struk (pengaturan **perangkat**) | ✔ | ✔ | ✔ | — | — | - | Disimpan lokal per perangkat. |
| 41 | Buat, ubah, nonaktifkan cabang | ✔ | — | — | — | — | S | Org owner atau admin. |
| 42 | Ganti cabang aktif | ✔ | ◐ | — | ◐ | ◐ | S | ◐ = hanya bila punya akses ke beberapa cabang. Server sekarang membatasi penugasan Kasir ke satu cabang sampai H6a; lihat `D-08`. |
| 43 | Keluar Kasir (perangkat terhubung) | ✔ | ✔ | ✔ | ✔ | ✔ | U | Pengguna wajib menutup laci perangkat jika ia pembukanya. Luring: Kunci layar atau Batal. Ganti pengguna dari layar kunci tetap bebas. |
| 44 | Hubungkan dan cabut perangkat; keluar dari akun usaha | ✔ | — | — | — | — | S,U | Perangkat terhubung otomatis sesuai D12 dan K3/K14. Perangkat lain dapat dikelola dengan kata sandi. Untuk keluar dari akun usaha atau melepas perangkat ini, Pemilik memakai Pengaturan → Keluar. Perangkat bertoken memerlukan kata sandi, setelah aturan tutup laci dipenuhi. Kode pasang: server H5a sudah di Etoong Dev; layar H5b terverifikasi lokal. |
| 45 | Atur durasi kunci otomatis | ✔ | — | — | — | — | - | Baru (PK-06c). Per toko, default 5 menit. Memakai `store.settings`. [PO] |
| 46 | Ganti PIN sendiri | ✔ | ✔ | ✔ | ✔ | ✔ | S,U | Pengguna bisa mengganti PIN kapan saja. [PO, 25 November 2026] PIN bawaan tidak memaksa pengguna mengganti PIN; setelah reset, pengguna harus menggantinya saat masuk berikutnya. PIN baru tidak boleh 123456, 000000, enam angka sama, atau angka berurutan naik atau turun. Diimplementasi lokal (H1), belum di-deploy. |

## 4. Alur target

Setiap alur menyebut kondisi **Sekarang** (dari kode), **Referensi** (Majoo, dari tangkapan layar), dan **Target**. Kolom Status: `ada`, `ubah`, `baru`.

### A-01. Daftar akun, Atur Toko, sampai Dashboard (Owner)

**Sekarang** [kode]: setelah daftar dan verifikasi email, router mengarahkan Owner ke profil usaha dan pengaturan awal, lalu ke persiapan sistem. [PO, 25 November 2026] Diimplementasi lokal (H2), belum di-deploy: layar selesai setup tidak lagi menawarkan "Lewati" atau "Daftarkan perangkat ini"; perangkat dihubungkan otomatis lewat layar `/device-connect`. Bila Owner belum punya PIN, router mengarahkannya ke `/set-pin` sebelum ia bisa memakai aplikasi (`app_access.dart`).

**Referensi** [ref]: splash (Daftar/Masuk) → Daftar (email, nomor WhatsApp + OTP, sandi, konfirmasi sandi, kode referral, setuju ketentuan) → **Atur Toko 1/2 "Informasi Usaha"** (Nama Pemilik Usaha, Nama Usaha, Jenis Usaha lewat modal berpencarian, Lama Beroperasi lewat dropdown, Lokasi Usaha lewat picker) → langkah 2/2 berupa survei singkat → layar sinkronisasi dengan persen dan nama tahap (termasuk "Download Data Hak Akses") → tombol Mulai → layar Kasir.

**Target**

| # | Langkah | Isi | Server | Status |
|---|---|---|---|---|
| 1 | Landing | Tombol Daftar dan Masuk. | publik | ada |
| 2 | Daftar akun | Nama lengkap, email, sandi (min 8), konfirmasi sandi, centang ketentuan. Tanpa WhatsApp OTP (`D-01`). | `signUp` | ada |
| 3 | Verifikasi email | Tautan dikirim; app kembali lewat deep link. Kirim ulang dengan jeda 60 detik. | Auth | ada |
| 4 | Masuk | Email dan kata sandi (hanya Owner). Hapus "Ingat Saya" dan tombol biometrik yang tidak berfungsi sampai benar-benar dibuat (`P-10`). [PO, 25 November 2026] Setelah Masuk pada perangkat baru untuk usaha yang sudah siap, Owner memilih cabang jika ada beberapa cabang. Perangkat terhubung otomatis. Aplikasi menutup sesi email lalu membuka Pilih Karyawan + PIN (D12, K3, K4). Diimplementasi lokal (H2), belum di-deploy. | `signInWithPassword` | ubah |
| 5 | **Atur Toko 1/2: Informasi Usaha** | Satu layar dengan penanda "1/2": Nama pemilik (diisi dari nama lengkap, bisa diubah), Nama usaha (wajib), **Jenis usaha** (modal berpencarian, daftar di Lampiran D), Lama beroperasi, Alamat/lokasi (teks). | `save_business_type` + `save_business_profile` (boleh digabung jadi satu RPC atomik) | ubah |
| 6 | **Atur Toko 2/2: Pengaturan awal** | Kelola stok (ya/tidak, default mengikuti jenis usaha), pajak (aktif/tidak dan tarif), ringkasan template yang akan dibuat (kategori produk dan kategori pengeluaran). Isi final = `D-03`. | `complete_business_onboarding` + simpan pengaturan | baru |
| 7 | **Persiapan sistem** | Progres dengan persen dan nama tahap. [PO, 25 November 2026] Setelah persiapan, `/set-pin` menyiapkan PIN bawaan 123456 bagi Owner yang belum punya PIN (D9b). Diimplementasi lokal (H1), belum di-deploy. [PO, 25 November 2026] Sistem menghubungkan perangkat sesuai K3 dan K14 lewat layar `/device-connect`; tidak ada langkah "Lewati". Diimplementasi lokal (H2), belum di-deploy. | `get_business_onboarding`, lihat `D-17` | ubah |
| 8 | Pilih Karyawan + PIN | [PO, 25 November 2026] Setelah perangkat terhubung, aplikasi menutup sesi email dan membuka Pilih Karyawan + PIN (K4). Diimplementasi lokal (H2), belum di-deploy. | lihat A-03 | ubah |
| 9 | Dashboard pertama | Tujuan setelah Owner masuk dengan PIN mengikuti A-03 butir 12. Kartu "Langkah berikutnya": tambah produk, atur printer, tambah karyawan (Pengaturan → Karyawan), buka kasir. | membaca data | kartu baru (kelas 2) |

**HP dan tablet:** langkah Masuk, persiapan sistem, dan pemilihan cabang mengikuti urutan yang sama. Persiapan sistem bisa digulir di HP; di tablet lebarnya tetap dibatasi. Tampilan Pilih Karyawan + PIN mengikuti A-03.

**Aturan state** [kode, tetap]: `needs_business_type → needs_business_profile → needs_initial_sync → ready`. Router memaksa pengguna kembali ke langkah yang tertinggal, jadi onboarding aman dilanjutkan di perangkat lain. [usul] Langkah 2/2 menempati state `needs_initial_sync`: layar Pengaturan awal tampil lebih dulu, lalu Persiapan sistem. Tidak ada state baru. Bila langkah 1/2 digabung menjadi satu RPC, state langsung dari `needs_business_type` ke `needs_initial_sync`.

**Template per jenis usaha (`D-06`)**: begitu jenis usaha dipilih, sistem membuat kategori produk awal dan **kategori pengeluaran awal** (sekarang tidak ada sama sekali, `P-07`), serta menyarankan default stok dan produk jasa. Isi usulan ada di Lampiran D. Tidak boleh ada percabangan kode lain per jenis usaha.

**Celah yang ditutup alur ini:** `P-01`, `P-02` (mitigasi), `P-03`, `P-07`. (`P-10` dikerjakan di PK-07.)

### A-02. Owner menambah karyawan dan role

**Implementasi PK-06b lokal:** Pengaturan → Karyawan (`/settings/karyawan`)
menjadi jalur pengelolaan akun internal. Jalur lama `/access` berlabel
**Akun Email** dan `/access-error` mempunyai tombol **Keluar**.

**Sekarang** [kode]: Pengaturan → Karyawan memakai akun internal lewat Edge Function. Secara lokal, PIN awal opsional dan PIN pelaku tetap wajib (`team_screen.dart`, `team_member_form.dart`). Jalur Akun Email terpisah dari form ini.

**Referensi** [ref]: Pengaturan → Karyawan → "Tambah Karyawan"; daftar berkolom Nama/Email dan Posisi/Outlet; role dipilih dari modal "Hak Akses" (satu pilihan, berpencarian); toggle "Kamera Absensi"; menu "Kata Sandi & PIN" terpisah. Layar Absensi memakai daftar karyawan yang sama: Pilih Karyawan, PIN pad, Clock In/Clock Out. Catatan di layar itu: masuk dan keluar wajib di perangkat yang sama.

**Target (`D-17`, disetujui PO 13 November)**

| # | Langkah | Isi | Status |
|---|---|---|---|
| 1 | Owner atau Manager: Pengaturan → **Karyawan** → Tambah karyawan | Nama, role, cabang. **Tanpa email.** [PO, 25 November 2026] PIN awal 6 digit opsional; bila kosong, PIN awalnya 123456. Diimplementasi lokal (H1), belum di-deploy. Owner boleh memilih Manager, Kasir, Gudang, Staf; Manager hanya boleh memilih Kasir, Gudang, Staf dan tidak boleh mengubah atau menonaktifkan Manager lain maupun Owner (`D-08`, PO 13 November; ditegakkan server di PK-04 dan PK-06b). Satu layar ini menggantikan Kelola Akses dan Kelola Karyawan. | ubah |
| 2 | Server membuat **akun internal** | Akun tanpa email nyata dan tanpa kata sandi yang diketahui siapa pun; keanggotaan toko dengan role itu; `profiles.store_id` menunjuk cabang yang dipilih; baris karyawan terhubung ke akun (`employees.user_id`). **Tidak** membuat toko, organisasi, register, atau kategori placeholder. PIN awal mengikuti langkah 1. | baru |
| 3 | PIN awal | [PO, 25 November 2026] PIN bawaan atau PIN awal yang diketik Owner tidak memaksa karyawan mengganti PIN. Setiap masuk dengan PIN bawaan, tampilkan "PIN Anda masih 123456. Ganti sekarang?" dengan tombol **Ganti** dan **Nanti** (D19a). Setelah reset, berlaku aturan di `D-13`. Diimplementasi lokal (H1), belum di-deploy. | ubah |
| 4 | Karyawan masuk | Daftar masuk dimuat ulang setelah perubahan tim. Pilih nama di dropdown dan ketik PIN 6 digit pada layar yang sama. “PIN awal: 123456” hanya untuk PIN bawaan. Menu dan izin mengikuti peran. | H3R-c |
| 5 | Owner (dan Manager dalam batas di atas) mengelola | Daftar dengan status: Aktif, Nonaktif, Belum ganti PIN, Terkunci. Aksi: ubah role dan cabang, reset PIN sesuai aturan pemulihan di bawah, nonaktifkan. Semua tercatat di audit. | ubah |
| 6 | Nonaktifkan | Sesi yang sedang aktif dicabut dan nama hilang dari daftar masuk. Tidak ada layar buntu. | ubah |
| 7 | Detail karyawan saat tambah | [PO, 27 November 2026] Posisi opsional (maksimal 60 karakter, petunjuk "Pekerja Lepas"), no. ponsel opsional (`08`, `62`, atau `+62`; 10–15 digit), NIP opsional (4–20 huruf/angka), email kontak opsional. NIP kosong diisi otomatis: 2 huruf nama usaha + 2 digit tahun Jakarta + 4 digit urut per organisasi, contoh `BO260001`. Email kontak tidak dipakai untuk masuk; akun tetap memakai email internal. | baru |
| 8 | Ubah detail | [PO, 27 November 2026] Owner dan Manager (sesuai batas peran di atas) dapat mengubah keempat detail lewat "Ubah data". NIP kosong mempertahankan NIP lama. NIP ganda ditolak dengan pesan "NIP sudah dipakai karyawan lain.". Aksi tercatat di audit dengan nama field, tanpa nilai ponsel atau email. Karyawan lintas cabang hanya dapat diubah dari cabang asalnya; detailnya tetap terlihat di cabang lain. | baru |

**Aturan**

- Penugasan Kasir mengikuti `D-08`.
- Karyawan tidak pernah punya kata sandi; pemulihan hanya lewat reset PIN oleh Owner (atau Manager untuk Kasir, Gudang, Staf; `D-13`). [PO, 25 November 2026] Reset memakai 123456 atau PIN pilihan yang tidak lemah; karyawan wajib menggantinya saat masuk berikutnya (D9c). Diimplementasi lokal (H1), belum di-deploy.
- **Riwayat aturan PK-06b, bukan target P0:** karyawan lama dari daftar absensi dan akun email lama tanpa PIN diminta membuat PIN 6 digit pada masuk pertama. P0 tidak menetapkan kebijakan baru untuk karyawan lama.
- Toggle "Kamera Absensi" dan foto absensi: kelas 3 (tidak dibuat sekarang).
- Undangan email untuk orang yang sudah punya akun sendiri: kelas 2.

**HP dan tablet:** form Tambah Karyawan muncul dari bawah dengan lebar layar di HP dan lebar terbatas di tablet. Isian PIN awal dan aturan pemulihan sama di kedua perangkat. Sejak Detail karyawan, layar `/settings/karyawan` boleh mendatar di HP; form dan daftar menggulir tanpa overflow sampai skala teks 2×.

**Celah yang ditutup:** `P-05`, `P-06`, `S-05`, `S-13`. `P-04` tidak berlaku lagi untuk karyawan tanpa email.

### A-03. Masuk di perangkat bersama: perangkat terdaftar, nama + PIN, kunci otomatis

**Referensi** [ref]: layar masuk PIN dengan dropdown nama pengguna dan PIN pad 6 digit; tutup kasir meminta PIN; setelah tutup tampil "Halo {nama}, sudah siap menerima pesanan?" dengan tombol Buka Kasir; layar Absensi memakai pilihan karyawan + PIN pad yang sama.
**Sekarang** [kode]: masuk lewat nama + PIN (`/device-login`) dan layar kunci memakai `EmployeePinEntryPanel` (H3R-e, diimplementasi lokal). PIN disimpan sebagai hash dan diverifikasi di server. Lima PIN salah mengunci selama 15 menit.

**Target** [PO: 13 November; mekanisme teknis di `D-17`]

1. **Perangkat terhubung.** [PO, 25 November 2026] Perangkat terhubung otomatis setelah setup atau Masuk sesuai D12 dan K3/K14 (lihat `D-17`). [PO, 27 November 2026] Perangkat di outlet lain dapat terhubung lewat kode pasang (D16, K8, K18–K21). Server H5a sudah di Etoong Dev; layar H5b terverifikasi lokal. Perangkat menyimpan token terbatas di penyimpanan aman. Owner dapat melihat dan mencabut perangkat di Pengaturan → Perangkat.
2. **Masuk lewat nama + PIN.** Layar menampilkan dropdown dan PIN pad sekaligus. Pilihan terakhir dipulihkan hanya bila masih ada dalam daftar. Daftar bisa dicari jika panjang. Digit keenam langsung dikirim; server membuka sesi **atas nama orang itu**. Tidak ada tautan masuk dengan email dari layar ini.
3. **Role otomatis.** Role sudah diatur Owner di Pengaturan → Karyawan dan tersimpan di server, sehingga begitu nama dipilih menu dan izin langsung sesuai role itu. Karyawan tidak memilih role sendiri.
4. **PIN awal.** [PO, 25 November 2026] PIN bawaan 123456 dan PIN awal yang diketik Owner tidak memaksa pengguna mengganti PIN (D9, K1). Hanya reset yang mewajibkan pengguna mengganti PIN saat masuk berikutnya, baik reset ke 123456 maupun ke PIN pilihan (D9c). Diimplementasi lokal (H1), belum di-deploy.
5. **Kunci layar.** Batas diam diatur Pemilik (default 5 menit; pilihan 1, 2, 5, 10, 15 menit atau mati). Selain gembok POS, drawer menyediakan **Kunci layar**. Kunci manual, otomatis, dan pemulihan sesi perangkat (K15) memakai layar Pilih Karyawan + PIN dengan pengguna aktif terpilih. Pada sesi email tanpa token, hanya nama pengguna aktif yang tersedia. Tidak ada AppBar “Masuk” atau tombol kembali saat terkunci. Diimplementasi lokal (H3R-e).
6. **Istirahat dan pergantian pengguna.** PIN pengguna aktif memakai `verify_my_pin` untuk melanjutkan sesi dan keranjang yang sama. Pilih nama lain pada dropdown dan masukkan PIN orang itu untuk mengganti sesi lewat `device-login`. Laci tidak ditutup; aturan H3R-c/H4 berlaku untuk pengguna berikutnya. Setelah Keluar Kasir, aplikasi kembali ke Pilih Karyawan + PIN. Tidak ada tombol terpisah untuk ganti pengguna, pengawas, atau jalur masuk email di layar kunci. Diimplementasi lokal (H3R-e).
7. **Batas percobaan.** Lima PIN salah berturut-turut mengunci akun selama 15 menit, dihitung server. Layar masuk menonaktifkan PIN pad dan menampilkan pesan terkunci; hitung mundur menunggu H4.
8. **Step-up.** Tutup Kasir, void, dan bukti PIN aktor mengirim PIN saat digit keenam. Buat PIN, ganti PIN, dan lupa PIN tetap memakai tombol (`D-13`). Bukti tutup paksa lama masih diterima server.
9. **Keluar Kasir.** Tidak mencabut perangkat. Jika laci sendiri terbuka, tunggu penutupan berhasil; luring hanya Kunci layar atau Batal. Jika status belum diketahui, muat ulang. **Keluar dari akun usaha** hanya untuk Pemilik di Pengaturan → Keluar, dengan kata sandi bila melepas perangkat bertoken.
10. **Absensi.** Layar Pilih Karyawan + PIN pad + Clock In/Clock Out memakai daftar dan PIN yang sama (`D-05`). Server memverifikasi PIN karyawan yang dipilih dan menerapkan batas percobaan; aksi dilakukan dari sesi pengguna aktif yang punya `attendance.clock`.
11. **Offline.** Hitung waktu diam berhenti dan gembok manual di POS serta drawer tidak aktif. Jika laci sendiri masih terbuka, dialog Keluar Kasir tetap menawarkan Kunci layar. K15 tetap mengunci sesi perangkat yang baru dipulihkan. Buka kunci, Ganti pengguna, dan Tutup Kasir perlu koneksi sampai ada dukungan yang sesuai; PIN luring menunggu PK-09.
12. **Pemilik di daftar PIN.** Revisi 6 membatalkan pengaturan sembunyikan Pemilik. Flutter mengikuti roster dari server apa adanya: jika Pemilik disembunyikan sebelumnya, namanya belum muncul sampai H4. Perubahan tujuan awal per peran tetap di L1.

**HP dan tablet:** Satu kolom di HP. Di tablet, kiri menampilkan logo, usaha, dan cabang; kanan menampilkan dropdown karyawan dan PIN pad. Aturan kunci dan keluar sama di kedua perangkat.

**Pendekatan yang ditolak:** satu akun perangkat bersama milik Owner dengan "profil" karyawan di tingkat aplikasi. Server hanya melihat satu `auth.uid()`, sehingga atribusi penjualan, pembuka, penutup, dan RLS tidak lagi bermakna; siapa pun yang menguasai perangkat juga memegang hak Owner. Ini bertentangan dengan prinsip produk 2 dan 6 di `PRD.md` bagian 2.

### A-04. Alur harian kasir

**Target** (menyatukan M2D dan M2E; keputusan koreksi pasca-tutup sudah disepakati PO)

```text
Masuk (pilih nama + PIN) -> [Popup "Buka Kasir" bila laci belum terbuka]
  -> Buka Kasir bila perlu (modal awal Rp0, boleh diisi)
  -> Jual (cari/scan -> keranjang -> diskon -> bayar Tunai/EDC/Transfer -> struk)
       |- Simpan pesanan, bayar nanti
       |- Catat pengeluaran (sumber dana: Uang laci / Bukan laci)
       |- Kas masuk / kas keluar dari Rekap Kas
       |- Void (Owner/Manager, alasan + PIN)
  -> Tutup Kasir: tekan Tutup -> PIN -> konfirmasi -> Laporan Tutup Kasir
       (centang: Cetak laporan, Cetak barang/jasa terjual) -> Tutup Kasir final -> cetak
Keluar Kasir -> tutup laci sendiri bila masih terbuka -> Pilih Karyawan + PIN
```

| # | Langkah | Aturan | Status |
|---|---|---|---|
| 1 | Popup Buka Kasir di POS | Bila laci belum dibuka dan pengguna punya `shift.open`: satu ketukan dengan modal Rp0, atau pilih Isi modal awal. Boleh ditutup dan hanya pembayaran yang ditahan. | Diimplementasi lokal (H3R-b) |
| 2 | Buka Kasir | Satu shift terbuka per register. Orang yang sama boleh membuka laci lain. Modal awal opsional, mulai Rp0 dan diisi sendiri. | Diimplementasi lokal (H3R-a) |
| 3 | Jual | Aplikasi dan server memeriksa bahwa pengguna aktif adalah pembuka laci. Jika orang lain yang membuka, minta Tutup Kasir. `cashier_id` tetap orang yang masuk. Pajak, stok, harga, dan diskon dihitung server. | H3R-c di Flutter, H4 terverifikasi lokal |
| 4 | Pengeluaran | Semua sumber wajib laci terbuka. Flutter mengirim ID laci perangkat. `drawer` mengurangi kas laci; `non_drawer` hanya mengurangi hasil operasional. | Diimplementasi lokal (H3R-b) |
| 5 | Void | Sesudah tutup: laci asal yang terbuka, lalu shift terakhir laci asal sebagai koreksi pasca-tutup. Laci yang dibuka pelaku void tidak didahulukan. Snapshot tutup tidak berubah. | Diimplementasi lokal (H3R-a) |
| 6 | Tutup Kasir | Pemegang `shift.close` boleh menutup sekali per laci, siapa pun pembukanya. PIN biasa, hitung uang dan alasan bila selisih, konfirmasi, pratinjau, tutup final dan cetak. | Diimplementasi lokal (H3R-b) |
| 7 | Laporan Tutup Kasir | Angka dan identitas pembuka serta penutup dibekukan saat tutup. Pemegang `reports.view` bisa melihat riwayat dan mencetak ulang dari Laporan › Tutup Kasir. | Diimplementasi lokal (H3R-b) |

[PO, 26 November 2026] D20 model B. Laci tetap terbuka sampai ditutup. POS dan drawer menampilkan peringatan berdasarkan `is_stale` dari server (Asia/Jakarta). K7 memakai satu laci aktif langsung atau meminta pilihan per instalasi dan cabang bila ada beberapa. Jika data lama memiliki nol laci aktif, POS tetap terbuka tanpa popup dan pembayaran tertahan. H4 menolak penonaktifan laci aktif terakhir. Penetapan laci perangkat di server ditunda dan dashboard lintas cabang menunggu L2.

Catatan: "Biaya layanan" (service charge) yang ada di Majoo [ref] tidak dibuat (`D-14`).

### A-05. Produk, stok, dan pembelian

Urutan target: **Tambah produk** (kategori, SKU, barcode, harga, stok awal) → **Pembelian** (faktur draft → terima barang → stok masuk) → **Mutasi stok** (penjualan, void, penerimaan, opname, koreksi) → **Opname** (sesi → hitung → ajukan → review → setujui → posting). [kode, sudah ada]

Referensi Majoo [ref]: Inventori terdiri atas Faktur Pembelian, Stok Opname, Terima Mutasi Stok, dan Stok Terbuang; produk punya tab per kanal jual dan satuan. Belum ada di Etoong: **Stok Terbuang** (rusak/kedaluwarsa) dan **mutasi antar cabang** (kelas 2).

Layar kategori dan penonaktifan produk (`P-23`, `P-16`) berstatus `verified locally` dan `hosted smoke` Lapis 2 setelah Fase B PK-08 (21 November 2026). Perbaikan filter Stok Opname (`P-12`) dicatat di PK-07. Hardening tabel opname PK-03 (`S-02`) sudah deployed.

### A-06. Laporan dan Rekap Kas (Owner, Manager)

- **Rekap Kas harian**: pencatatan dan riwayat pengeluaran saja, termasuk total pengeluaran, sumber dana, dan catatan sumber dana. [PO]
- **Laporan**: periode, cabang atau semua cabang, register, shift, metode bayar; pendapatan, transaksi, pengeluaran per sumber, **sisa kas tunai** = penjualan tunai − pengeluaran laci, dan hasil operasional; PDF dan Excel. Filter register/shift memuat pengeluaran yang tercatat pada dimensi itu. [kode, ada]
- Majoo punya 11 kategori laporan: Ringkasan Penjualan, 10 Laporan Teratas, Komisi, Void, Kasir, Kas Kasir, Produk Terjual, Jenis Bayar, Kepuasan Pelanggan, Lainnya, Penjualan Deposit [ref]. Usulan kelas 2 untuk Etoong: tab **Void**, **Kasir**, **Produk Terjual**, dan **Jenis Bayar** yang lebih lengkap. Laba rugi (HPP) kelas 2.

### A-07. Multi-cabang

Owner membuat cabang (nama, alamat, telepon, jenis usaha, stok). Cabang baru langsung `ready` tanpa wizard. Anggota diberi akses per cabang lewat `store_members` yang disinkronkan dengan `employee_branch_assignments` untuk seluruh peran internal, termasuk Kasir (`D15`, `K22`). Ganti cabang aktif lewat `switch_active_branch`. [kode] Target penugasan Kasir direvisi dari `D-08` oleh `D15` di H6a.

Celah: tidak ada layar organisasi; `organizations.name` tetap "Toko baru" setelah onboarding (`P-03`); tidak ada batas jumlah cabang; `update_branch_profile` dan `set_branch_active` tidak diaudit (`S-08`).

## 5. Inventaris fitur saat ini

Status: **LENGKAP**, **SEBAGIAN**, **TIDAK ADA**. "Gate UI" = penyembunyian di layar. "Gate server" = penegakan di RPC atau RLS. [kode]

| ID | Fitur | Rute atau layar | Status | Gate UI | Gate server | Catatan |
|---|---|---|---|---|---|---|
| F-01 | Landing, daftar, masuk, lupa dan reset sandi | `/onboarding`, `/register`, `/login`, `/reset-password` | LENGKAP | publik | Auth | "Ingat Saya" tidak berfungsi; biometrik hanya snackbar (`P-10`) |
| F-02 | Verifikasi email | `/verify-email` | LENGKAP | status akses | Auth | Login ditolak bila email belum terverifikasi |
| F-03 | Onboarding usaha | `/business-type`, `/business-profile`, `/initial-setup`, `/setup-complete` | LENGKAP | status akses | `assert_verified_owner` | Jenis usaha hanya label (`P-01`) |
| F-04 | Detail akun | Pengaturan → Detail Akun | SEBAGIAN | — | — | Read-only; tidak ada ubah nama atau sandi (`P-24`) |
| F-05 | Dashboard | `/dashboard` | LENGKAP | tidak ada | `get_daily_summaries` dibatasi PK-03 (deployed) | Notifikasi hanya stok rendah |
| F-06 | Riwayat transaksi, detail, cetak ulang, void | `/all-transactions` | LENGKAP | batas Kasir hari ini; tombol Batalkan tanpa gate | policy transaksi PK-03 (deployed), `pos.void` + guard shift tutup | Void tidak terlihat lagi (`P-17`) |
| F-07 | Katalog POS | `/pos` | LENGKAP | tidak ada | `pos.sell` saat checkout | — |
| F-08 | Keranjang dan pembayaran | `/cart` | LENGKAP | tidak ada | `pos.sell` | Tunai/EDC/Transfer; diskon nominal saja; pajak eksklusif dari subtotal |
| F-09 | Saved Order | sheet "Pesanan Tersimpan" | LENGKAP | — | `pos.sell` | Local-first (Drift + outbox); satu-satunya fitur offline |
| F-10 | Struk | dialog pratinjau | SEBAGIAN | — | — | Thermal Bluetooth dan PDF sistem; kirim digital tidak terhubung (`P-18`) |
| F-11 | Produk | `/products`, form | LENGKAP | hanya blok koreksi stok | `products.manage`, `products.delete` | Nonaktifkan, aktifkan kembali, hapus permanen dengan guard (`P-16`); tanpa foto, import, scan |
| F-12 | Kategori produk | `/products/categories` | LENGKAP | — | RPC dengan `products.manage` | Buat, ubah nama, nonaktifkan dan aktifkan kembali (`P-23`) |
| F-13 | Mutasi dan koreksi stok | `/inventory` | LENGKAP | `inventory.view`, `inventory.adjust` | sesuai | — |
| F-14 | Pembelian, supplier, terima barang | `/purchasing*` | LENGKAP | `purchasing.*` | sesuai | — |
| F-15 | Stok opname | `/stock-opname*` | SEBAGIAN | sebagian | mutasi hanya RPC pada PK-03 (deployed) | Filter status rusak (`P-12`) |
| F-16 | Register | `/settings/registers` | LENGKAP | `shift.manage` (rute) | cek role `owner` (`S-09`) | — |
| F-17 | Shift kasir | `/cash-shift` | LENGKAP (fungsional) | `shift.*` | `shift.close`/`shift.manage` + PIN step-up di server (PK-02, deployed) | Laporan tutup kasir beku, cetak ulang, dan gate "Buka Kasir" sudah deployed ke `Etoong Dev`; `P-08` selesai |
| F-18 | Rekap Kas, pengeluaran, kategori pengeluaran | `/rekap-kas*` | LENGKAP (fungsional) | hanya feature flag | RLS hanya cek toko (`S-06`) | Tanpa sumber dana (PK-01) |
| F-19 | Laporan, PDF, Excel | `/reports` | LENGKAP | tidak ada | `reports.view` di RPC | Tanpa laba rugi |
| F-20 | Absensi dan karyawan | `/absensi*` | LENGKAP | sebagian | kolom aman + mutasi absensi hanya RPC pada PK-03 (deployed); PIN absensi diverifikasi server pada PK-06a (deployed) | Tile Pengaturan terkunci (`P-13`) |
| F-21 | Kelola akses dan anggota | `/access` | SEBAGIAN | `staff.manage` | `staff.manage` | Harus karyawan berakun email (`P-04`); nama anggota kosong (`P-05`). Akan digantikan layar Karyawan (`D-17`) |
| F-22 | Cabang | `/branches` | LENGKAP | rute tanpa guard | RPC org owner/admin | `P-22`, `P-03` |
| F-23 | Pengaturan toko | `/settings*` | SEBAGIAN | hampir tanpa gate | `stores` UPDATE butuh `store.settings` | Banyak yang dekoratif (`P-11`) |
| F-24 | Audit log | DB saja | SEBAGIAN | tidak ada layar | baca butuh `reports.view` | Banyak aksi tidak dicatat (`S-14`) |
| F-25 | Offline | Saved Order saja | SEBAGIAN | — | — | Checkout dan shift tetap online |

**Navigasi saat ini.** Drawer (ponsel) dan rail (tablet) kini memakai satu katalog bersama (`lib/config/app_navigation.dart`) sehingga daftar tujuannya sama dan hanya berbeda bentuk tampilan; `P-15` ditutup di sisi Flutter pada PK-04b. Katalog memuat Beranda, Kasir, Katalog Produk, Stok Opname, Pembelian, Mutasi Stok, Shift Kasir, Rekap Kas, Absensi, Laporan, Pengaturan Toko, Kelola Cabang, Kelola Akses, Riwayat Transaksi, dan Keluar Akun, dengan visibilitas mengikuti izin efektif dan feature flag. Rincian rute di Lampiran B.

## 6. Daftar celah, bug, dan dokumen usang

### 6.1 Keamanan (S)

| ID | Tingkat | Celah | Bukti | Perbaikan target | Paket |
|---|---|---|---|---|---|
| S-01 | **Tinggi** | **Ditutup dan deployed ke `Etoong Dev` (15 November 2026):** `authenticated` hanya SELECT kolom aman dan UPDATE `name`/`is_active`; `pin_hash` tanpa SELECT/UPDATE grant. | Test PGlite PK-03; hosted read-only membuktikan grant kolom tepat dan `pin_hash` tertutup | Selesai di PK-03; pertahankan regression test grant | PK-03 |
| S-02 | **Tinggi** | **Ditutup dan deployed ke `Etoong Dev` (15 November 2026):** tabel opname read-only bagi klien; alur mutasi dan fixture test memakai RPC. | Test penolakan DML dan alur RPC penuh; hosted grant mutasi `authenticated` 0 | Selesai di PK-03; seluruh mutasi tetap melalui RPC | PK-03 |
| S-03 | **Tinggi** | **Tutup tulis langsung dan PIN server selesai dan deployed ke `Etoong Dev` (16 November 2026):** `attendance_records` read-only bagi klien; PIN di-hash di server dengan hitungan dan kunci 15 menit; verifikasi mengembalikan hasil biasa, bukan exception. | Test penolakan DML, 23 test PIN PGlite, clock-in/out 2-arg; hosted grant mutasi `authenticated` 0; smoke tulis hosted 29/29 dan 9/9 | Selesai di PK-06a; build aplikasi baru dan uji perangkat belum dijalankan | PK-03, PK-06a |
| S-04 | **Tinggi** | **Ditutup dan deployed ke `Etoong Dev` (15 November 2026):** transaksi untuk `reports.view` atau Kasir sendiri hari ini; `get_daily_summaries` memeriksa izin eksplisit. | Test role, tenant, tanggal Jakarta, item transaksi, dan RPC; hosted policy/fungsi diverifikasi read-only | Selesai di PK-03; uji JWT/RLS hosted dengan sesi pengguna belum dijalankan | PK-03 |
| S-05 | Sedang-Tinggi | Jalur lama memakai `profiles.email` untuk pencarian anggota. | `phase0` grant, `organization_multibranch` | PK-06b mencabut `UPDATE (email)` dan menambah indeks unik case-insensitive. PK-06c mempertahankan Akun Email untuk anggota yang masih membutuhkannya. | PK-06b |
| S-06 | Sedang | Pengeluaran dan kategori pengeluaran bisa ditulis semua anggota; `created_by` bisa dipalsukan. Baris masuk ke ledger yang tidak bisa diubah. | policy legacy `daily_expenses` | Izin `expenses.record` dan `expenses.manage`; `WITH CHECK created_by = auth.uid()` | PK-04 |
| S-07 | Sedang | **Ditutup (server PK-04a, UI PK-04b):** `pos.discount`, `products.price.edit`, `store.tax`, dan `attendance.report` kini ditegakkan di server dan dikunci di UI. Gudang tidak lagi bisa mengubah harga jual produk existing; harga hanya read-only dengan alasan. | Test PGlite PK-04a; `cart_permission_test.dart`, `product_permission_test.dart`, `settings_permission_test.dart` | Selesai; belum diuji perangkat/UAT | PK-04 |
| S-08 | Sedang | Admin organisasi setara owner di semua cabang; aksi organisasi dan cabang tidak diaudit. | `private_store_role_of` | Putuskan `D-09`; catat audit | PK-04 |
| S-09 | Sedang | **Ditutup (server PK-04a, UI PK-04b):** mutasi register memakai `store.settings`, melihat memakai `shift.manage`; layar dan provider tidak lagi membandingkan `role == owner`. Manajer mendapat tampilan read-only dengan copy berbasis kemampuan. | `register_provider_test.dart`, `register_management_screen_test.dart`, `settings_permission_test.dart` | Selesai; belum diuji perangkat/UAT | PK-04 |
| S-10 | Rendah-Sedang | `post_stock_opname` dapat menyetujui sendiri bila status bukan `awaiting_approval`. | `stock_opname` | Pisahkan pembuat dan penyetuju | kelas 2 |
| S-11 | Rendah-Sedang | **Ditutup dan deployed ke `Etoong Dev` (15 November 2026):** Kasir hanya membaca shift dan movement miliknya; `shift.manage`/`reports.view` melihat semua dalam toko. | Test dua Kasir + Owner/Manager; hosted policy dan grant diverifikasi read-only | Selesai di PK-03; uji JWT/RLS hosted dengan sesi pengguna belum dijalankan | PK-03 |
| S-12 | Rendah | `assign_employee_branch` bisa menugaskan ke cabang mana pun dalam organisasi tanpa cek akses; tidak diaudit. | `phase5` | Cek akses cabang tujuan; audit | kelas 2 |
| S-13 | Rendah | Pesan lama membedakan email terdaftar atau tidak. | `upsert_store_member` | PK-06b lokal memakai satu pesan kegagalan untuk pencarian email. | PK-06b |
| S-14 | Rendah | Audit log tidak mencakup harga produk, pengaturan toko dan pajak, supplier, operasi karyawan, pengeluaran. | `store_activity_log` | Tambah aksi penting | PK-04 |

### 6.2 Alur dan produk (P)

| ID | Gap | Bukti | Paket |
|---|---|---|---|
| P-01 | Jenis usaha hanya label; hanya 5 nilai; daftar tersebar di 5 tempat (Dart `businessTypeOptions`, ikon, form cabang, CHECK `stores_business_type_check`, 3 RPC). | `business_onboarding.dart`, `phase1_business_onboarding.sql` | PK-05 — ditutup dan deployed ke `Etoong Dev` (20 Nov 2026), belum device tested |
| P-02 | Toko, organisasi, register, dan 3 kategori produk dibuat saat `signUp`, sebelum verifikasi email; pendaftar yang tidak verifikasi meninggalkan baris yatim. | trigger `handle_new_user` | PK-05 (mitigasi, `D-02`) — ditutup dan deployed ke `Etoong Dev` (20 Nov 2026), belum device tested |
| P-03 | `organizations.name` tetap "Toko baru" setelah onboarding. | `save_business_profile` hanya mengubah `stores.name` | PK-05 — ditutup dan deployed ke `Etoong Dev` (20 Nov 2026), belum device tested |
| P-04 | Karyawan harus sudah mendaftar sendiri dengan email dan melewati wizard toko placeholder miliknya. Tidak berlaku lagi untuk karyawan tanpa email (`D-17`). | `upsert_store_member` | PK-06b |
| P-05 | Layar Karyawan lokal mengambil nama dan akses melalui `list_team_members`, tanpa menjadikan email sebagai input aksi karyawan internal. | `list_team_members` | PK-06b |
| P-06 | `/access-error` memiliki tombol Keluar di PK-06b lokal. | `app_router.dart` | PK-06b |
| P-07 | Tidak ada kategori pengeluaran awal untuk toko baru; kategori produk awal sama untuk semua jenis usaha. | trigger `trg_seed_product_categories` (fungsi `seed_default_product_categories`) | PK-05 — ditutup dan deployed ke `Etoong Dev` (20 Nov 2026), belum device tested |
| P-08 | Layar Shift Kasir menampilkan angka nol. | `cash_shift_providers.dart`, `get_active_cash_shift_v2` | PK-01 (kode lokal selesai; menunggu `db push`) |
| P-09 | Tidak ada Laporan Tutup Kasir, PIN tutup kasir, dan gate "Buka Kasir". | `shift_close_flow_sheet.dart`, `close_cash_shift_v3` | PK-02 selesai dan deployed ke `Etoong Dev` (17 Nov 2026) |
| P-10 | "Ingat Saya" tidak dipakai logika mana pun; "Masuk dengan Biometrik" hanya snackbar. | `login_screen.dart` | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/layout/auth_forms_test.dart` |
| P-11 | Pengaturan dekoratif: pajak inklusif, biaya layanan, biaya kemasan, biaya custom, Dine In/Take Away/Delivery, QRIS/Transfer, pengiriman, jam buka. Tersimpan lokal dan tidak dipakai di total atau struk. Snackbar sukses muncul sebelum simpan selesai, dan teks audit pajak ditulis "- Pemilik" untuk semua peran. | `settings_provider.dart`, `tax_settings_screen.dart` | PK-07 (`D-10`) — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/providers/settings_state_test.dart`, `test/screens/settings/bank_account_sheet_test.dart`, `test/screens/settings/tax_audit_test.dart` |
| P-12 | Chip filter Stok Opname memakai status lama (`in_progress`, `completed`), tidak cocok dengan status server (`counting`, `review`, `awaiting_approval`, `posted`). | `stock_opname_list_screen.dart` | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/features/stock_opname/stock_opname_filter_test.dart` |
| P-13 | Tile "Presensi Karyawan" di Pengaturan terkunci permanen walau modul aktif. | `settings_screen.dart` | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/layout/phase3_responsive_test.dart` |
| P-14 | Lima layar di ponsel tanpa tombol menu atau kembali: Pembelian, Opname, Mutasi, Shift, Kelola Akses. | `AppBar` tanpa `leading` | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/layout/pk07_layout_test.dart` |
| P-15 | **Ditutup di sisi Flutter (PK-04b, 17 November 2026):** drawer dan rail memakai satu katalog `app_navigation.dart`, jadi tujuan, urutan, dan gate izinnya sama. | `app_navigation.dart`, `app_drawer.dart`, `app_nav_rail.dart`, `app_navigation_catalog_test.dart` | Selesai untuk Flutter; belum diuji perangkat | PK-04 |
| P-16 | Hapus produk tanpa menangani riwayat pemakaian. | `product_service.dart` | PK-08 `verified locally`, `hosted smoke` Lapis 2 (`D-12`) |
| P-17 | Transaksi void tidak bisa dilihat lagi dari UI (filter `completed`), tidak ada jejak visual. | `transaction_service.dart` | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/screens/transaction_tile_void_test.dart`, `test/services/transaction_service_filter_test.dart` |
| P-18 | Tombol "Simpan PDF" memanggil printer sistem; `shareReceiptPdf` tidak terhubung. | `receipt_preview.dart` | kelas 2 |
| P-19 | Nama pesanan default "Dine In" di struk walau Dine In dimatikan di Pengaturan. | `cart_screen.dart` | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/services/receipt_order_name_test.dart` |
| P-20 | Pesan error mentah (`'Gagal ...: $e'`) di Rekap Kas, void, laporan; tidak ada util pemetaan terpusat. | beberapa layar | PK-07 — ditutup di sisi Flutter (21 November 2026), implemented dan verified locally; belum diuji perangkat. Bukti: `test/utils/app_error_message_test.dart`, `test/architecture/no_raw_error_text_test.dart` |
| P-21 | Batas percobaan PIN absensi dihitung di client. Fase A PK-06a selesai: `attendance_screen.dart` memakai PIN pad + hasil server dan kunci 30 detik klien dihapus. | `attendance_screen.dart` | PK-06a |
| P-22 | **Ditutup di sisi Flutter (PK-04b, 17 November 2026):** menu Cabang tampil bila `canManage` atau pengguna memiliki lebih dari satu cabang, dan ganti cabang memakai keanggotaan server, bukan `canManage`. | `app_navigation.dart`, `branch_management_screen.dart`, `branch_provider_test.dart` | Selesai untuk Flutter; model otorisasi server tidak diubah | PK-04 |
| P-23 | Tidak ada layar kelola kategori produk (ubah nama, nonaktifkan). | `manage_product_categories_screen.dart` | PK-08 `verified locally`, `hosted smoke` Lapis 2 |
| P-24 | Tidak ada ubah nama, email, atau sandi saat sudah login. | `Detail Akun` read-only | kelas 2 |
| P-25 | Versi aplikasi di drawer di-hard-code; tidak ada indikator status online seperti di aplikasi referensi [ref]. | `app_drawer.dart` | kelas 2 |

### 6.3 Dokumen usang

Dicatat di Lampiran C (`DOC-01` sampai `DOC-06`).

## 7. Fitur POS UMKM yang belum ada, diurutkan kelas prioritas

Kelas: **1** wajib sebelum UAT, **2** setelah UAT, **3** nanti, **4** tidak dikerjakan. Pengelompokan ini adalah usulan (`D-14`).

| Fitur | Status di kode | Kelas | Referensi Majoo [ref] |
|---|---|:-:|---|
| Pengeluaran bersumber dana laci dan koreksi pasca-tutup | tidak ada | **1** | Tutup kasir memisahkan "Tunai" dan "Saldo Akhir" |
| Laporan Tutup Kasir, PIN tutup kasir, cetak, gate Buka Kasir | tidak ada | **1** | Alur tutup kasir lengkap |
| Penegakan role dan penutupan celah keamanan | sebagian | **1** | Daftar role bawaan |
| Layar kategori produk | tidak ada | **1** | Menu Produk & Kategori |
| Pelanggan sederhana (nama, telepon, "tanpa nama" otomatis) | tidak ada | 2 | "+ Pelanggan" di POS, ID otomatis "#noname-…" |
| Diskon persen, diskon per item, batas diskon per peran | sebagian | 2 | Ikon diskon/promo di keranjang |
| Pajak inklusif dan mode hitung pajak | dekoratif | 2 | Tiga mode pajak: harga termasuk pajak, sebelum diskon, setelah diskon |
| Jenis order per transaksi (dine-in, take away, delivery) | dekoratif | 2 | "Jenis Order" di POS |
| Struk digital (bagikan WhatsApp, email) | tidak terhubung | 2 | "Bagikan Struk", "Kirim - WhatsApp/Email/SMS" |
| Refund atau retur sederhana | tidak ada (hanya void penuh) | 2 | Kartu "Refund" di laporan |
| Scanner barcode **Bluetooth atau USB** (bekerja seperti keyboard di kolom pencarian) | belum diverifikasi apakah pencarian POS mencocokkan barcode | 3 (ditunda: target pasar belum mencakup retail kemasan, swalayan, atau minimarket) [PO] | Ikon barcode di pencarian POS |
| Scan barcode lewat kamera, import produk, foto produk | tidak ada | 2 | Ikon barcode di pencarian POS |
| Laporan laba rugi (HPP) dan laporan Void, Kasir, Produk Terjual | tidak ada | 2 | Kategori laporan |
| QRIS di checkout | tidak ada | 2 | Menu "Pembayaran Nontunai" |
| Stok terbuang dengan alasan terstruktur (Rusak, Hilang, Kedaluwarsa, Lainnya), opname per kategori, mutasi antar cabang | tidak ada | 2 | Inventori: Stok Terbuang, Terima Mutasi Stok |
| Ubah profil dan sandi saat login | tidak ada | 2 | Menu "Kata Sandi & PIN" |
| Undangan email untuk orang yang sudah punya akun sendiri | tidak ada | 2 | Daftar karyawan berkolom Nama/Email |
| Promo, voucher, bundle | tidak ada | 3 | Menu Promo |
| Varian, modifier, topping, catatan item | tidak ada | 3 | — |
| Meja atau denah, split bill; role Waiter | tidak ada | 3 | Role Waiters |
| Piutang, utang, kas bon | tidak ada | 3 | — |
| Loyalty | tidak ada | 3 | — |
| Kamera absensi (foto saat absen) | tidak ada | 3 | Toggle "Kamera Absensi"; di layar Absensi tertulis foto absensi tidak tersedia di versi berlangganan tertentu |
| Clock-in dan clock-out wajib di perangkat yang sama | tidak ada | 2 (butuh perangkat terdaftar, D-17) | Catatan di layar Absensi: "Presensi masuk dan keluar wajib dilakukan pada perangkat yang sama" |
| Customer display | tidak ada | 3 | "Interactive Display" |
| Notifikasi push | tidak ada | 3 | Lonceng notifikasi |
| Multi-printer (Bill, Dapur, Checker, Label) | satu printer | 3 | Dropdown cetak: Bill, Checker, Dapur, Surat Jalan, Label |
| Offline cash POS | rencana M4 | 3 | — |
| Integrasi GrabFood, GoFood, GrabMart | — | 4 | Tab kanal di form produk |
| Payroll, komisi | — | 4 | Laporan Komisi |
| Biaya layanan (service charge) | — | 4 | "Penerimaan Biaya Layanan" |
| Multi-bahasa, verifikasi WhatsApp OTP | — | 4 | Pengaturan Bahasa, daftar dengan OTP |

## 8. Keputusan dan pendekatan

Setiap keputusan berstatus **usul** sampai PO menyetujui. Pendekatan yang tidak dipilih dicatat agar tidak dibahas ulang.

### D-01. Verifikasi akun

- Pilihan: (a) email dengan tautan, (b) nomor WhatsApp dengan OTP seperti Majoo [ref].
- **Rekomendasi: (a).** Sudah ada dan berfungsi. OTP WhatsApp butuh penyedia berbayar dan data nomor, dan tidak dibutuhkan untuk tujuan produk.

### D-02. Kapan toko dan organisasi dibuat

- Pilihan: (a) tetap saat `signUp` lalu bersihkan akun yang tidak pernah verifikasi, (b) tunda sampai email terverifikasi lewat RPC baru.
- **Rekomendasi: (a).** Kode memakai `stores.id = user id` di banyak tempat (register default, organisasi lama, `assert_verified_owner`). Pilihan (b) menyentuh trigger, router, bootstrap, dan banyak test dengan manfaat kecil. Konsekuensinya baris yatim tetap ada sampai pembersih berjalan. Pembersih (dikerjakan di PK-05): fungsi khusus `service_role` yang menghapus akun dengan `email_confirmed_at` kosong dan umur lebih dari 7 hari (baris turunan ikut terhapus lewat cascade). Pembersih tidak boleh menyentuh akun internal karyawan (`D-17`): akun itu ditandai di metadata dan sudah terkonfirmasi. Dijalankan manual lewat runbook dengan approval seperti mutasi hosted lain; penjadwalan otomatis (mis. `pg_cron`) ditunda ke kelas 2.

### D-03. Isi Atur Toko langkah 2/2

- Pilihan: (a) survei singkat seperti Majoo [ref], (b) **Pengaturan awal** (stok, pajak, ringkasan template), (c) tanpa langkah kedua.
- **Rekomendasi: (b).** Survei tidak membantu pengguna menjalankan toko. Pengaturan awal menyiapkan dua hal yang paling sering salah diatur di awal.
- **Jawaban PO (13 November):** Atur Toko berisi nama pemilik usaha, nama usaha, jenis usaha, dan lokasi usaha, mengikuti referensi Majoo; lokasi usaha dipilih lewat provinsi dan kota seperti Majoo. **Belum diputuskan:** isi langkah 2/2 (rekomendasi (b) belum dikonfirmasi) dan apakah "Lama Beroperasi" dipakai. Keputusan final dikunci sebelum PK-05 dimulai.

### D-04. Model identitas karyawan

| Pendekatan | Isi | Kelebihan | Kekurangan |
|---|---|---|---|
| A. Karyawan dengan email | Karyawan daftar sendiri atau diundang lewat email; pilih nama + PIN setelah login penuh sekali per perangkat | Mudah dibangun, tanpa komponen server baru | Memaksa karyawan punya email; tidak sesuai maksud PO. **Cadangan** bila spike `PK-06s` gagal. |
| B. Profil di satu akun perangkat | Perangkat memegang sesi Owner; karyawan hanya profil di aplikasi | UX paling cepat | **Ditolak.** Server hanya melihat satu pengguna; audit pelaku, RLS, dan izin tidak bermakna; penguasa perangkat memegang hak Owner. |
| **C. Karyawan tanpa email, akun internal, perangkat terdaftar** | Detail di `D-17` | Pengalaman sesuai maksud PO; server tetap tahu siapa melakukan apa; menutup `P-05`, `P-06`, `S-03`, `S-05`, `P-21` | Butuh Edge Function, tabel perangkat, migrasi karyawan lama, dan review keamanan |

- **Keputusan PO (13 November): C.** Dikerjakan sebagai `PK-06a` (PIN per akun), `PK-06s` (spike), `PK-06b` (karyawan tanpa email), dan `PK-06c` (perangkat terdaftar, nama + PIN, kunci otomatis). Semuanya terjadwal; tidak ada yang opsional.

### D-05. Karyawan absensi dan akun login

- **Keputusan PO (13 November): disatukan**, mengikuti layar Absensi di referensi (Pilih Karyawan, PIN pad, Clock In/Clock Out, tombol Daftar Kehadiran) [ref]. Satu daftar orang dan satu PIN untuk masuk dan untuk absen.
- Konsekuensi di data: `employees.user_id` terhubung ke akun internal (`D-17`). Setelah migrasi tidak ada lagi karyawan tanpa akun; `user_id` hanya boleh kosong pada data lama sebelum migrasi dijalankan. Ketentuan PIN pertama bagi karyawan lama dicatat sebagai riwayat PK-06b di A-02.
- Pengelolaan karyawan menjadi satu layar di Pengaturan → Karyawan (A-02). Rute `/absensi/karyawan` dan `/access` dipensiunkan.

### D-06. Jenis usaha dan template

- Pilihan: (a) perluas `CHECK` dan daftar di 5 tempat, (b) tabel `business_types` (kode, label, kelompok, template) dengan RPC daftar, (c) teks bebas.
- **Rekomendasi: (b).** Satu sumber kebenaran; daftar bisa ditambah lewat migration data; 5 kode lama dipetakan ke kode baru agar data lama aman. Daftar dan template usulan ada di Lampiran D.
- **Jawaban PO (13 November):** jenis usaha khusus UMKM (kopi/coffee shop, warung makan, toko baju, toko buku, toko pizza, dan sejenisnya); tanpa swalayan, minimarket, atau supermarket. Daftar final dikunci di PK-05.

### D-07. Role Waiter (pramusaji)

- **Rekomendasi: tidak dibuat sekarang.** Waiter hanya bermakna bila ada meja dan pengambilan pesanan (kelas 3). Sementara itu Kasir menutup kebutuhan.

### D-08. Manager mengelola anggota

- Pilihan: (a) hanya Owner, (b) Manager boleh mengelola Kasir/Gudang/Staf tetapi tidak Manager.
- **Keputusan PO (13 November): (b).** Manager boleh menambah dan mengubah Kasir, Gudang, dan Staf. Manager tidak boleh menambah, mengubah, atau menonaktifkan Manager lain maupun Owner, dan tidak boleh menetapkan role Manager atau Owner. Tetap hanya Owner: perangkat terdaftar, ubah email atau sandi, dan reset PIN Owner.
- **Penegakan** dikerjakan di PK-04 (izin `staff.manage` masuk seed Manager dan batasan role target di RPC) dan PK-06b (Edge Function karyawan: pemanggil Owner atau Manager; Manager ditolak bila role target atau role baru adalah Manager atau Owner). Bukan bagian PK-01. Sampai itu selesai, perilaku server saat ini (Manager tanpa `staff.manage`) tidak berubah.
- Matriks 3.4 baris 33 dan 34, A-02, dan `D-17` sudah diselaraskan.
- [PO, 25 November 2026, direvisi di H6a (27 November 2026)] `D15` di `ALUR_PRODUK.md`: merevisi pembatasan `D-08` lama untuk Kasir. Kasir boleh ditugaskan di beberapa cabang dan memakai PIN yang sama di semua cabang penugasannya (`K22`, disinkronkan lewat `store_members`). Masuk via `device-login` di cabang lain mengakhiri sesi perangkat pengguna di cabang sebelumnya (`K24`), pencabutan cabang langsung mengakhiri sesi di cabang itu (`K25`), dan laci terbuka di cabang lain tidak menghalangi Buka Kasir (`K26`). Penugasan tidak mengubah cabang tempat perangkat terhubung. Status: H6a Fase A `verified locally`.

### D-09. Admin organisasi

- Pilihan: (a) pertahankan setara owner dan tambahkan audit, (b) hapus pemetaan.
- **Rekomendasi: (a).** Tidak ada UI untuk menetapkan admin, jadi risikonya terbatas pada data yang sudah ada. Tambahkan audit (`S-08`) dan dokumentasikan.

### D-10. Pengaturan dekoratif

- **Keputusan PO (13 November): (a)**, disembunyikan sampai berfungsi dan dibutuhkan. Dikerjakan di PK-07.
- Pilihan: (a) sembunyikan sampai berfungsi, (b) implementasikan sekarang, (c) biarkan.
- **Rekomendasi: (a) untuk periode ini**, lalu implementasi bertahap di kelas 2 (pajak inklusif dan jenis order paling bernilai). Tetap tampil yang benar-benar dipakai: nama bank dan rekening di struk, printer, lebar kertas, tarif pajak eksklusif.

### D-11. Kasir melihat transaksi

- **Keputusan:** kasir hanya melihat transaksi miliknya pada hari berjalan (Asia/Jakarta); Owner dan Manager melihat semua.
- **Status:** diimplementasikan, deployed ke `Etoong Dev`, dan diverifikasi read-only pada PK-03; layar Riwayat Transaksi menampilkan batas akses dan tidak menawarkan filter tanggal bagi pengguna tanpa `reports.view`. Uji JWT/RLS hosted dengan sesi pengguna belum dijalankan.

### D-12. Hapus produk

- **Keputusan PO:** utamakan nonaktifkan. Pemilik dan Manajer dapat mengaktifkan kembali atau menghapus permanen. Server menolak hapus jika masih ada rujukan dari transaksi, mutasi stok (termasuk saldo awal), pembelian, penerimaan, opname, atau pesanan tersimpan yang masih hidup di cabang itu.
- **Status:** PK-08 Fase A `verified locally`; Fase B selesai 21 November 2026 (`hosted smoke` Lapis 2, Lapis 3 tidak dijalankan).

### D-13. Kebijakan PIN

- PIN 6 digit angka; hash bcrypt di server; 5 percobaan salah berturut-turut mengunci akun itu 15 menit (dihitung server) untuk masuk, buka kunci, step-up, dan absensi.
- **PIN awal:** [PO, 25 November 2026] Owner mendapat PIN bawaan 123456. PIN awal karyawan opsional; sistem memakai 123456 bila Owner tidak mengisi PIN. PIN bawaan dan PIN awal yang diketik Owner tidak memaksa pengguna mengganti PIN (D9, D9b, K1). Diimplementasi lokal (H1), belum di-deploy.
- **Step-up (minta PIN ulang, diverifikasi server):** Tutup Kasir, void, dan reset PIN. PIN bawaan boleh dipakai; log aktivitas menandainya. Void tetap meminta alasan (D19c). D20 menyatukan jalur tutup; server masih menerima `force_close_shift` sebagai bukti lama.
- **Reset PIN:** Owner untuk semua karyawan (`staff.manage`); Manager hanya untuk Kasir, Gudang, dan Staf (`attendance.manage`). PIN Owner hanya dapat direset oleh Owner sendiri dengan kata sandi akun. [PO, 25 November 2026] Reset memakai 123456 atau PIN pilihan yang tidak lemah. Pengguna wajib menggantinya saat masuk berikutnya (D9c). Diimplementasi lokal (H1), belum di-deploy.
- **Ganti PIN sendiri:** pengguna bisa mengganti PIN kapan saja setelah memasukkan PIN lama. [PO, 25 November 2026] Saat memilih PIN baru, sistem menolak 123456, 000000, enam angka sama, dan angka berurutan naik atau turun (D9). Aturan ini tidak menolak penggunaan PIN bawaan. Diimplementasi lokal (H1), belum di-deploy.
- **Pengingat PIN bawaan:** [PO, 25 November 2026] Setiap sesi baru dengan PIN bawaan menampilkan "PIN Anda masih 123456. Ganti sekarang?" dengan tombol **Ganti** dan **Nanti** (D19a). Setelah reset, pengguna masuk dengan PIN hasil reset dan langsung mengikuti gate `needsPinChange` ke `/change-pin`, tanpa pengingat Ganti/Nanti. Diimplementasi lokal (H1), belum di-deploy.
- **Pemilik masuk lewat nama + PIN** setelah perangkat terhubung, bila server mengirim namanya. Pengaturan untuk menyembunyikannya dihapus. Pengaturan → Keluar pada perangkat bertoken, cabut perangkat lain, ubah email atau kata sandi, dan reset PIN Pemilik tetap meminta **kata sandi akun**, bukan PIN.
- **Kunci otomatis saat offline:** hitung waktu diam berhenti saat offline (A-03 butir 11). [PO]
- **Sekarang [kode]:** router membuka `/set-pin` untuk akun tanpa PIN. Layar menyiapkan PIN bawaan bagi Owner; bila gagal atau PIN belum tersedia, layar menawarkan form cadangan.
- **Pelaksanaan Fase A PK-06a (16 November 2026, terverifikasi lokal):** PIN akun disimpan di `user_pins` (PK `user_id`, bcrypt, `must_change`, `failed_count`, `locked_until`, `updated_at`); PIN karyawan tanpa akun memakai kolom baru `employees.pin_failed_count`, `pin_locked_until`, `pin_must_change`. Keduanya tanpa grant klien. PIN baru wajib `^[0-9]{6}$`; PIN karyawan lama 4-6 digit tetap dapat diverifikasi dan ditandai wajib ganti. Setiap verifikasi PIN mengembalikan `jsonb {ok, reason, remaining_attempts, locked_until}`; exception hanya untuk otorisasi (`42501`), validasi (`23514`), dan data tidak ditemukan (`P0002`). Step-up memakai `verify_my_pin(p_pin, p_purpose)` dengan bukti `pin_proofs` sekali pakai 60 detik dan tujuan terbatas (`reset_pin`, `close_shift`, `force_close_shift`, `void_transaction`). Pemulihan sendiri lewat `recover_my_pin` hanya bila klaim `amr` metode `password` berumur maksimal 15 menit. `must_change` belum menggerbang router; itu keputusan PK-06b/PK-06c.

### D-14. Kelas prioritas dan batas fitur

- Klasifikasi di bagian 7 berlaku sampai direvisi. Biaya layanan (service charge) tidak dibuat.

### D-15. Status dokumen ini

- **Keputusan PO (13 November): `docs/PRD.md` menjadi satu-satunya dokumen produk** (apa dan mengapa), disusun ulang sebagai v1.1 yang selaras dengan blueprint ini dan merujuk ID-nya. `PRODUCT.md` dipangkas menjadi penunjuk ke PRD. Blueprint tetap menjadi dokumen kondisi, alur, fase, dan batas pengerjaan. Bila PRD dan blueprint bertentangan, blueprint menang sampai PO merevisi. Setelah itu tambahkan keduanya ke indeks `docs/README.md` dan koreksi dokumen usang di Lampiran C. **Status 13 November:** PRD v1.1.1 sudah ditulis, `PRODUCT.md` sudah dipangkas menjadi penunjuk (DOC-01 sampai DOC-04 selesai), dan indeks `docs/README.md` sudah memuat PRD dan Blueprint.

### D-16. Hal yang diadopsi dari PRD v1.0 (13 November)

**Diadopsi**

1. Pilih nama lalu PIN sebagai jalur masuk perangkat bersama, ditambah kunci otomatis saat idle: menjadi PK-06c, di atas perangkat terdaftar (`D-17`). [PO]
2. Alasan koreksi stok terstruktur (Rusak, Hilang, Kedaluwarsa, Lainnya) dan opname per kategori: kelas 2, digabung dengan "Stok Terbuang". [PO]
3. Definisi dashboard, persyaratan non-fungsional, dan rencana pengujian perangkat keras: bagian 12.

**Tidak diadopsi (blueprint tetap)**

- Google OAuth dan OTP (`D-01`).
- Offline-first sebagai syarat awal: kasir tunai offline di M4, setelah UAT.
- Lima metode bayar: awal hanya Tunai, EDC, Transfer; QRIS kelas 2.
- Role bernama Admin: label layar **Manajer**. [PO]
- Navigasi bawah di ponsel: project memakai drawer di ponsel dan rail di tablet; ubah hanya bila UAT menunjukkan masalah.
- PIN per toko: tetap PIN per akun.
- Scanner barcode Bluetooth atau USB: ditunda ke kelas 3 karena target pasar belum mencakup retail kemasan, swalayan, atau minimarket. [PO, 13 November]
- Varian produk, konversi satuan, foto produk, laba rugi, biaya layanan: kelas 2 sampai 4 di bagian 7.
### D-17. Karyawan tanpa email dan perangkat terdaftar (disetujui PO 13 November, dengan spike)

PK-06b menangani akun internal, PIN awal, dan daftar absensi. Perangkat
terdaftar, sesi nama + PIN, dan pensiun jalur lama tetap lingkup PK-06c.

**Maksud PO.** Hanya Owner yang mendaftar dan memakai email dan kata sandi. Owner menambah karyawan di Pengaturan (A-02). Karyawan masuk lewat nama + PIN dan sistem langsung tahu rolenya. Absensi memakai daftar dan PIN yang sama (`D-05`). Owner sendiri juga masuk lewat nama + PIN setelah perangkat terhubung. [PO]

**Mekanisme** (bagian trigger dan desain penghitung diuji lokal; pembentukan
sesi diuji di hosted melalui spike sekali pakai)

1. **Sambungan perangkat.** [PO, 25 November 2026] Perangkat terhubung otomatis setelah setup atau Masuk (D12). Tanpa kata sandi ulang setelah setup hanya jika pemanggil adalah Owner, **usaha belum punya perangkat aktif di cabang mana pun** (K14), dan setup selesai kurang dari 30 menit yang lalu. Di luar pengecualian itu, server mensyaratkan penggunaan kata sandi dalam 5 menit terakhir; Masuk memenuhi syarat ini (K3). Setelah terhubung, aplikasi menutup sesi email dan membuka Pilih Karyawan + PIN (K4). [PO, 27 November 2026] Pemilik membuat kode `ABC-DEF` dengan kata sandi usia maksimal lima menit, dapat melihat daftar aktif, dan dapat mencabut tanpa kata sandi. Maksimal lima kode aktif per cabang; setiap kode berlaku 48 jam dan sekali pakai (D16, K8, K18–K21). Server H5a sudah di Etoong Dev; layar H5b terverifikasi lokal. Perangkat menyimpan token acak di penyimpanan aman; server menyimpan hash yang terikat pada satu cabang. Token ini hanya berhak meminta sesi karyawan.
2. **Tambah karyawan.** Edge Function (butuh sesi Owner dengan `staff.manage`) membuat akun internal lewat `auth.admin.createUser` dengan email sintetis yang tidak bisa dikirimi surat, `email_confirm: true`, sandi acak yang dibuang, dan metadata penanda akun internal. Lalu membuat profil, keanggotaan toko dengan role, baris karyawan, dan hash PIN awal.
3. **Masuk.** Client memanggil Edge Function dengan token perangkat, id karyawan, dan PIN. Fungsi memeriksa token (hash cocok, belum dicabut, toko sama), karyawan aktif dan anggota toko itu, kunci percobaan, dan PIN (bcrypt). Bila lolos, fungsi menyiapkan token sekali pakai untuk akun itu (pola `admin.generateLink` lalu `verifyOtp` di client) dan client membuka sesi atas nama karyawan itu. Dari sini semua RPC dan RLS yang ada bekerja apa adanya: `auth.uid()` adalah karyawan, dan role serta izin dibaca dari keanggotaan tokonya.
4. **Satu sesi aktif pada aplikasi.** Aplikasi tidak menyimpan beberapa sesi untuk dipilih. Ganti pengguna dari layar kunci boleh tanpa menutup laci, tetapi Keluar Kasir wajib menutup laci sendiri; lihat A-03 butir 6 dan 9.
5. **Nonaktifkan.** `is_active = false` ditambah pencabutan sesi aktif karyawan itu.
6. **Pemilik masuk lewat nama + PIN.** Daftar perangkat H4 selalu memasukkan Pemilik. Nilai `show_owner_in_pos` diabaikan. Layar masuk menampilkan sisa waktu bila akun terkunci dan memuat ulang daftar saat waktu habis. Aksi sensitif tetap meminta kata sandi (`D-13`).

**Pendekatan** A (karyawan dengan email) menjadi cadangan; B ditolak. Lihat `D-04`.

**Keputusan PO tambahan (13 November):**

- **Pemanggil Edge Function tambah karyawan** = Owner atau Manager. Manager dibatasi: hanya role target Kasir, Gudang, Staf (`D-08`). Sambungan lewat sesi email tetap hanya oleh Owner.
- **Aksi Owner paling sensitif** (cabut perangkat, ubah email atau kata sandi, reset PIN Owner) meminta kata sandi akun. Syarat kata sandi untuk menyambungkan perangkat direvisi oleh K3 (butir 1).
- **Jumlah perangkat terdaftar tidak dibatasi.** Satu akun Owner dapat mengelola banyak toko atau cabang; daftar perangkat menampilkan "terakhir dipakai". Disetujui.
- **Masa berlaku token perangkat:** sampai Owner mengeluarkan (logout) atau mencabutnya. Tanpa kedaluwarsa berkala. Disetujui.
- **Spike `PK-06s`** disetujui dan dikerjakan saat jadwal pengerjaannya tiba (setelah PK-03), dengan approval deploy terpisah.

**Spike `PK-06s`**: percobaan kecil sekali pakai untuk membuktikan bahwa mekanisme di atas berfungsi di project ini. **Wajib lulus sebelum `PK-06b` dimulai.**

Kriteria lulus (dilaporkan satu per satu, lulus atau gagal beserta buktinya):

1. Edge Function dapat di-deploy ke `Etoong Dev` lewat CLI dan membaca secret service role.
2. `createUser` untuk akun internal berhasil, dan trigger `handle_new_user` **tidak** membuat toko, organisasi, register, atau kategori placeholder untuk akun itu. (Trigger harus mengenali penanda di metadata; perubahan trigger = migration.)
3. Sesi karyawan terbentuk dari token perangkat + PIN **tanpa ada surel yang terkirim**, dan RPC yang ada bekerja sebagai karyawan itu: buka shift (`opened_by`), checkout (`cashier_id = auth.uid()`), izin diterima atau ditolak sesuai role.
4. Kunci percobaan 5 kali berlaku di server dan tidak bisa dilewati dengan memanggil jalur lain.
5. Token perangkat yang dicabut langsung berhenti bekerja; akun nonaktif tidak bisa membuka sesi dan sesi aktifnya berakhir.
6. **Batas laju Auth per alamat IP**: beberapa kasir bergantian masuk dari satu jaringan toko (satu IP) tidak terkena batas laju. Catat berapa penggantian per jam yang aman.
7. Masa berlaku sesi dan perilaku refresh bagi karyawan yang idle lama.
8. Pengaturan "Confirm email" dan penyedia email project tidak mengubah hasil.
9. Waktu masuk (pilih nama + PIN sampai sesi siap) di jaringan seluler biasa; target di bawah 2 detik [usul].

Keluaran: laporan singkat berisi hasil tiap kriteria dan rekomendasi go atau no-go. Kode spike dilabeli sekali pakai; mengubahnya menjadi kode produk adalah permintaan baru. Spike memerlukan deploy ke hosted dev, jadi butuh **approval eksplisit** (bagian 10, butir 3). Bila kriteria 3 atau 6 gagal, pakai pendekatan A dan revisi blueprint ini.

**Hasil akhir PK-06s setelah S1-S4, 15 November 2026:**

| Kriteria | Status | Bukti runtime, kecuali dinyatakan dokumentasi |
|---|---|---|
| 1 | LULUS | Fungsi version 1 deployed ke `Etoong Dev` melalui CLI 3.0.0 dengan `--remote`, `--use-api`, tanpa Docker. Secret service role tersedia; hanya boolean dan panjang 41 yang dicatat. |
| 2 | GAGAL | Masing-masing akun internal memicu 1 profil, 1 toko, 1 organisasi, 1 register, dan 3 kategori. Toko placeholder kemudian dibersihkan. Bukti lokal 3/3 menunjukkan SQL usulan mempertahankan bootstrap akun biasa dan melewati bootstrap toko untuk akun internal. |
| 3 | LULUS | JWT subject cocok dengan akun internal. Kasir boleh `pos.sell`, ditolak `pos.void`; Manajer boleh `pos.void`. Shift dibuka Kasir, satu penjualan dibuat Kasir dan di-void Manajer. Panggilan kirim surel 0. |
| 4 | GAGAL | Lima PIN salah mengunci lintas dua perangkat, tetapi 10 percobaan paralel hanya menyimpan counter 1. Setelah waktu kunci lewat, PIN salah menaikkan counter 5 menjadi 6 dan mengunci lagi; PIN benar mereset ke 0. Postgres lokal atomik menghasilkan 1 sampai 10. |
| 5 | SEBAGIAN | Pencabutan biasa langsung 401, login setelah membership nonaktif 401, izin token lama langsung `false`, dan refresh setelah ban 400. JWT lama masih memiliki sekitar 3591 detik. Balapan revoke-vs-login menghidupkan token perangkat kembali 2/10 kali. |
| 6 | LULUS | Enam pergantian realistis dari satu IP berhasil. Total 30 verifikasi berhasil dan permintaan ke-31 mendapat 429; 24 refresh berhasil sebelum burst dihentikan. Satu verifikasi diterima lagi setelah 10,2 detik. PIN RPC berhasil 60/60 sebelum dan 10/10 saat Auth dibatasi. Anggaran aman yang disarankan 300 pergantian/jam, maksimal 25 per 5 menit. |
| 7 | SEBAGIAN | `expires_in=3600`; refresh 200 dan berotasi. Reuse refresh token lama langsung 200. Dokumentasi Supabase menjelaskan reuse interval default 10 detik dan refresh token pada dasarnya sekali pakai. Idle lama tidak ditunggu. |
| 8 | LULUS | `mailer_autoconfirm=false`, penyedia email aktif, akun internal sudah terkonfirmasi, dan alur sesi berhasil dengan panggilan kirim surel 0. |
| 9 | LULUS | 20 pengukuran dari mesin pelaksana ke `ap-southeast-1`: dingin 592,37 ms; hangat p50 379,14 ms, p95/maks 704,92 ms. Rincian p50/p95: `listUsers` 33,93/51,21 ms, bcrypt 84,95/93,30 ms, `generateLink` 27,26/64,89 ms, `verifyOtp` 46,31/118,01 ms. Bukan pengujian jaringan seluler atau perangkat nyata. |

Kesimpulan desain: `generateLink` + `verifyOtp` layak diteruskan,
tetapi state perangkat, hash PIN, status aktif, counter gagal, dan waktu kunci
harus berada di Postgres dengan operasi atomik. Fungsi publik tanpa JWT wajib
memiliki perlindungan brute force dan batas laju sendiri. Operasi `enroll`
hanya setup fixture; produk menetapkan PIN awal melalui Pemilik atau Manajer
yang memiliki sesi dan izin.

Rekomendasi akhir adalah **GO bersyarat** untuk PK-06b dan PK-06c. Syaratnya:
state keamanan pindah ke Postgres atomik, trigger akun internal diperbaiki,
perangkat memakai tabel berindeks dan revoke atomik, serta fungsi publik
memiliki batas laju sendiri. App metadata untuk state keamanan adalah NO-GO.
Pendekatan A tidak dipicu karena kriteria 3 dan 6 lulus. PO tetap menentukan
dimulainya paket. Laporan lengkap:
`docs/PK06S_SPIKE_REPORT.md`.

**Penutupan S4.** Fungsi `spike-pk06s-session` dihapus dari `Etoong Dev` pada
15 November 2026; `functions list` mengembalikan `[]`. Source fungsi dipindah
ke `supabase/spikes/pk06s/function/index.ts` dan folder `supabase/functions`
dihapus agar deploy massal tidak menghidupkannya lagi. Data fixture berledger
tetap disimpan: toko nonaktif, tiga akun diban, satu shift, satu transaksi
void, empat baris financial ledger, dan dua baris idempotency.

**Risiko dan penangkalnya**

| Risiko | Penangkal |
|---|---|
| PIN 6 digit lebih lemah daripada sandi | Kunci percobaan di server; token perangkat dapat dicabut; fungsi hanya melayani perangkat terdaftar; aksi sensitif meminta PIN ulang atau, bagi Owner, kata sandi |
| PIN bawaan 123456 dapat dipakai siapa pun yang mengetahuinya, termasuk untuk masuk sebagai Owner | [PO, 25 November 2026] PO menerima risiko ini (D9b). Pengingat saat masuk (D19a) dan penanda di log aktivitas untuk tutup kasir, void, tutup paksa, dan reset PIN (D19c) membantu mengurangi risiko. Diimplementasi lokal (H1), belum di-deploy. |
| Perangkat hilang atau dicuri | Owner mencabut token di Pengaturan → Perangkat |
| Akun internal tidak bisa memulihkan diri | Reset PIN oleh Owner (atau Manager untuk Kasir, Gudang, Staf) |
| Edge Function menjadi titik ketersediaan | Sesi yang sedang aktif tetap berjalan; pergantian pengguna dan buka kunci terhenti |
| Offline | Pergantian pengguna dan buka kunci butuh koneksi sampai M4 (A-03 butir 11) |
| `handle_new_user` membuat toko placeholder untuk setiap akun internal | Trigger mengenali metadata penanda (kriteria spike 2); jadi bagian `PK-06b` |
| Pembersih akun (`D-02`) menghapus akun internal | Pembersih mengecualikan akun bertanda internal |
| Email sintetis tampil di layar | Layar tidak pernah menampilkan email akun internal |
| Kuota Auth jalur server | Kriteria spike 6 memberi baseline; ukur ulang sebelum Fase B dinyatakan lulus |
| Counter gagal dan daftar perangkat di app metadata mengalami lost update | Pindahkan ke tabel Postgres dan mutasikan secara atomik; jangan gunakan pola baca-ubah-tulis metadata untuk state keamanan |
| Fungsi login publik tanpa JWT menjadi sasaran brute force terdistribusi | Error seragam, batas laju per akun/perangkat/IP, audit, dan pemantauan server |

**Dampak ke paket**

- `PK-06a`: PIN per akun di server (hash, verifikasi, kunci percobaan, ganti PIN sendiri, step-up); absensi memverifikasi PIN di server.
- `PK-06s`: spike di atas.
- `PK-06b` (riwayat): Edge Function tambah dan nonaktifkan karyawan; akun internal; `handle_new_user` mengenali akun internal; satu layar Karyawan menggantikan Kelola Akses dan Kelola Karyawan; penyatuan absensi dan migrasi karyawan lama; PIN awal wajib ganti pada desain lama (direvisi melalui H1); pencabutan `UPDATE` pada `profiles.email` (`S-05`).
- `PK-06c`: tabel dan pendaftaran perangkat, Pengaturan → Perangkat, masuk lewat nama + PIN, kunci otomatis dan durasinya.
- Undangan email untuk orang yang sudah punya akun sendiri: kelas 2.

**Koreksi lokal PK-06c sebelum Fase B:** fungsi `device-login` menukar OTP di
server, mencatat sesi baru, dan mencabut sesi perangkat yang lama sebelum
mengirim sesi ke aplikasi. Penulisan terjaga menolak sesi internal yang tidak
tercatat, dengan pengecualian AMR sandi. Owner tetap bisa mencabut perangkat
jika penghapusan sesi Auth gagal dan mendapat peringatan di layar Perangkat.
Kuota Auth jalur server dan efektivitas pencabutan refresh belum diuji di hosted.
Lihat [review PK-06c](PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md).

### D-18. Batas Rekap Kas dan aturan pengeluaran (disetujui PO 13 November)

- Rekap Kas memuat input dan riwayat pengeluaran; kas masuk/keluar pindah ke sini di H3R-b. Ringkasan pendapatan per
  metode, pengeluaran per sumber, sisa kas tunai, dan hasil operasional berada
  di Laporan.
- Setiap pengeluaran membutuhkan shift terbuka. Sumber dana terdiri dari
  `drawer` (uang laci) dan `non_drawer` (di luar laci), dengan keterangan sumber
  dana opsional maksimal 100 karakter.
- H4: pakai sesi terbuka yang dibuat pelaku di register yang dikirim. Panggilan
  lama tanpa register memerlukan tepat satu laci terbuka milik pelaku di cabang.
- Saat pemegang `expenses.manage` menghapus pengeluaran `drawer`, kas kembali
  ke shift asal bila terbuka, lalu ke shift terbuka di laci asal. Jika tidak
  ada, hanya satu laci terbuka di cabang yang boleh dipakai. Pengembalian
  mencatat pelaku penghapusan.
- Izin `expenses.*` dan gate role tetap dikerjakan di PK-04.

### D-19. Laporan tutup kasir, PIN step-up, dan gate Buka Kasir (disetujui PO 17 November)

- **Laporan dibekukan saat tutup.** `cash_shifts.close_report` (jsonb) +
  `close_report_version` (int, mulai 1). Satu penyusun
  (`private_build_shift_close_report`) dipakai oleh `preview_shift_close`,
  `close_cash_shift_v3`, dan `get_shift_close_report`, sehingga pratinjau, angka
  final, cetak ulang, dan PDF tidak bisa berbeda isi. Koreksi setelah tutup
  **tidak** mengubah laporan beku; ia ditampilkan dan dicetak sebagai blok
  terpisah yang dihitung saat cetak ulang.
- **PIN step-up per tujuan.** `verify_my_pin(p_pin, p_purpose)` menerbitkan bukti
  sekali pakai dengan masa berlaku per tujuan: 10 menit untuk `close_shift` dan
  `force_close_shift`, 60 detik untuk `reset_pin` dan `void_transaction`. Hanya
  **satu bukti hidup per pengguna+tujuan**: bukti lama yang belum terpakai
  dimatikan saat bukti baru terbit, sehingga bukti yang tersimpan di perangkat
  tidak bisa dipakai ulang.
- **Satu jalur penutupan.** Hanya `close_cash_shift_v3` yang menutup shift.
  Jalur lama ditutup: wrapper 5-arg dan `close_cash_shift_v2` menjawab `0A000`;
  `close_cash_shift_legacy_internal` tetap tanpa grant; UPDATE/INSERT langsung
  `cash_shifts` ditolak trigger `guard_shift_close_rpc` kecuali di dalam RPC
  (GUC `etoong.shift_close_rpc`). **Trigger guard tetap berlaku untuk
  `service_role` dan `postgres`** — yang dilewati hanya RLS dan grant, supaya
  jalur istimewa pun tidak bisa mengubah snapshot shift tertutup.
- **Idempotency.** Replay dengan kunci yang sama mengembalikan respons tersimpan
  apa adanya, ditambah `idempotent_replay=true` lewat `jsonb_set`; respons
  tersimpan tidak pernah ditulis ulang.
- **Urutan tutup di aplikasi:** PIN → hitung uang fisik (+ alasan selisih bila
  perlu) → konfirmasi → pratinjau laporan → tutup final → cetak. Langkah 1–3
  tidak menulis apa pun. Cetak memakai **respons final**, bukan pratinjau; bila
  angka final berbeda dari pratinjau, pengguna diberi tahu. Bila server meminta
  alasan selisih yang tadinya tidak perlu (`23514`), alur kembali ke langkah
  hitung uang. Bila bukti PIN ditolak (`42501`), alur kembali ke langkah PIN
  tanpa menghapus angka, alasan, atau catatan yang sudah diisi.
- **Gate "Buka Kasir"** hanya untuk peran yang berhak membuka shift
  (`shift.open`: Pemilik, Manajer, Kasir). Peran tanpa hak itu (Gudang, Staf)
  **tidak** terkunci di balik gate; server tetap menolak penjualan tanpa shift.
  H3R-c dan H4 membatasi penjualan baru ke pembuka laci. Pemegang `shift.close`
  tetap dapat menutup laci orang lain lewat alur Tutup Kasir.

## 9. Rencana paket kerja PK (riwayat)

Urutan PK di bawah adalah riwayat. Rencana aktif untuk revisi alur produk, UAT, dan PK-09 ada di [PLAN_ALUR_PRODUK.md](PLAN_ALUR_PRODUK.md).

```text
PK-01 (M2D) -> PK-03 (Hardening) -> PK-06a (PIN) -> PK-02 (M2E Laporan Tutup Kasir)
      -> PK-04 (Role) -> PK-06b (Karyawan tanpa email) -> PK-06c (Perangkat terdaftar, nama + PIN, kunci otomatis)
      -> PK-05 (Onboarding) -> PK-07 (UX/bug) + PK-08 (Kategori produk) -> UAT di perangkat -> PK-09 (M4 offline)
PK-06s (spike) dikerjakan segera setelah PK-03 dan wajib lulus sebelum PK-06b dimulai.
```

| Paket | Nama | Menutup | Bergantung pada | Ukuran |
|---|---|---|---|---|
| **PK-01** | M2D: koreksi pasca-tutup, sumber dana pengeluaran, perbaikan layar shift | `P-08`; sebagian `S-06` | — | Besar; rencana pengerjaan di Lampiran G |
| **PK-03** | Hardening data (H1) | `S-01`, `S-02`, `S-03` (tulis langsung), `S-04`, `S-11` | PK-01 (migration berurutan) | Sedang, hampir seluruhnya database |
| **PK-06s** | Spike akun internal dan sesi dari server (`D-17`): 9 kriteria dilaporkan satu per satu | keputusan GO bersyarat untuk PK-06b dan PK-06c | PK-03; approval deploy ke `Etoong Dev` | Selesai 15 November 2026 |
| **PK-06a** | PIN per akun: hash dan verifikasi di server, kunci percobaan, ganti PIN sendiri, step-up, absensi memverifikasi PIN di server | `S-03` sisa, `P-21`, `D-13` | PK-03 | Deployed (Fase A+B) |
| **PK-02** | M2E: Laporan Tutup Kasir, PIN tutup kasir, cetak (struk dan produk terjual), gate "Buka Kasir" | `P-09` | PK-01, PK-06a | Deployed (Fase A+B, 17 Nov 2026) |
| **PK-04** | Penegakan role (R1): izin `expenses.*`, izin mati dijadikan nyata, `staff.manage` untuk Manager dengan batas role target di server (`D-08`), gate rute dan menu sesuai bagian 3.4, drawer dan rail konsisten, audit, ganti cabang | `S-06`, `S-07`, `S-08`, `S-09`, `S-14`, `P-15`, `P-22` | PK-03 | Besar |
| **PK-06b** | Karyawan tanpa email (`D-17`): Edge Function tambah dan nonaktifkan karyawan (pemanggil Owner atau Manager; Manager ditolak bila role target atau role baru adalah Manager atau Owner, `D-08`); akun internal; `handle_new_user` mengenali akun internal; satu layar Karyawan menggantikan Kelola Akses dan Kelola Karyawan; satukan absensi dan akun (`D-05`); migrasi karyawan lama; PIN awal wajib diganti; cabut `UPDATE` pada `profiles.email` | `P-05`, `P-06`, `S-05`, `S-13`, `D-05` | PK-06a, PK-04, PK-06s lulus | Fase A & B hosted verified (deployed to Etoong Dev) |
| **PK-06c** | Perangkat terdaftar (`D-17`): tabel dan pendaftaran perangkat, Pengaturan → Perangkat (daftar dan cabut), masuk lewat nama + PIN, kunci otomatis dan pengaturan durasinya | pengalaman perangkat bersama; `D-16` butir 1 | PK-06b; review keamanan | Besar (dipecah) |
| **PK-05** | Onboarding dan jenis usaha (O1): wizard 1/2 dan 2/2, langkah buat PIN Owner dan daftarkan perangkat, tabel `business_types`, template, nama organisasi, pembersih akun tak terverifikasi | `P-01`, `P-02`, `P-03`, `P-07` | PK-04, PK-06c | Besar (dipecah) |
| **PK-07** | Perbaikan UX dan bug | `P-10`, `P-11`, `P-12`, `P-13`, `P-14`, `P-17`, `P-19`, `P-20` | — | Sedang, bisa dipecah |
| **PK-08** | Layar kategori produk dan soft delete produk | `P-16`, `P-23` | PK-04 | Kecil-sedang |
| **UAT** | Real-device smoke dan UAT Owner, Manager, Kasir, Gudang | status `device tested` dan `UAT passed` | PK-01 sampai PK-08 | Manual |
| **PK-09** | M4 offline cash POS (dicantumkan agar urutan lengkap; **tidak dikerjakan sebelum UAT lulus**) | roadmap M4 | UAT | Besar |

Catatan: PK-01 dan PK-02 juga dikenal sebagai **M2D** dan **M2E**; penamaan itu ditambahkan ke `ROADMAP.md` setelah dokumen ini disetujui. Isi keduanya ada di Lampiran F. Butir kelas 2 (bagian 7, termasuk `P-18`, `P-24`, `P-25`, `S-10`, `S-12`) belum dipaketkan; paketnya disusun setelah UAT.

Alasan urutan saat itu: keamanan data sebelum ada karyawan nyata; PIN sebelum laporan tutup kasir karena tutup kasir meminta PIN; spike lebih awal karena hasilnya menentukan bentuk PK-06b dan PK-06c, dan bila gagal rencana identitas berubah; role sebelum karyawan dan onboarding karena keduanya bergantung pada matriks izin yang benar; onboarding sesudah perangkat terdaftar karena rancangan lama membuat PIN Owner dan mendaftarkan perangkat.

## 10. Batas paket (disalin ke setiap prompt pengerjaan)

1. Satu paket, satu tujuan. Hanya ID yang disebut di prompt yang boleh dikerjakan. Temuan lain **dicatat di laporan, tidak dikerjakan**.
2. **Database:** paling banyak satu migration baru per paket atau sub-paket, forward-only. Paket berukuran Besar (PK-04, PK-05, PK-06b) **dipecah menjadi sub-paket sebelum dikerjakan** agar tiap migration tetap bisa direview. Dilarang mengubah migration yang sudah ada atau sudah di-push. Nama berawalan fase yang dikenali helper (mis. `phase2_NN_...`). Perbarui daftar di `migration_integrity.test.mjs`, `build_fresh_setup.mjs`, dan `package.json`.
3. **Hosted:** dilarang `db push`, `migration repair`, `db reset`, dan mutasi data tanpa approval eksplisit untuk tindakan itu. Deploy atau perubahan Edge Function dan secret di hosted termasuk mutasi hosted dan butuh approval yang sama. Urutan wajib untuk database: backup → preflight → dry-run → approval → push → verifikasi.
4. **Izin:** setiap perubahan izin harus selaras di empat tempat: bagian 3.4 dokumen ini, seed migration, `lib/config/permissions.dart`, dan test. Ditegakkan di server **dan** UI.
5. **Uang:** dihitung server. Client hanya menampilkan.
6. **Tampil berarti berfungsi.** Pengaturan atau menu baru harus bekerja dari ujung ke ujung. Jika belum, jangan ditampilkan.
7. **Test dulu** untuk bug yang dibuktikan (merah, lalu perbaiki). Layar yang berubah wajib lolos layout HP dan tablet, portrait dan landscape, text scale 1.0, 1.5, dan 2.0.
8. **Gate lokal wajib:** `flutter analyze`, `flutter test`, `npm --prefix supabase/tests run test:pglite`, `build:fresh`, `smoke:fresh`. Laporkan angka nyata.
9. **Dokumentasi:** perbarui dokumen topik yang ada, jangan membuat laporan baru per sesi. Bedakan status `implemented`, `verified locally`, `deployed`, `device tested`, `production ready`.
10. **Git:** tidak commit atau push kecuali diminta. Jangan menyentuh `graphify-out/` dan `.agents/`.
11. **Referensi desain:** ikuti alur dan praktik UX, jangan menyalin merek, aset, atau teks promosi Majoo.
12. **Definisi selesai:** gate lokal lulus, matriks izin selaras, dokumen diperbarui, paket review `db push` disiapkan bila ada migration, dan daftar hal yang belum diverifikasi ditulis jujur.

**Di luar batas (tidak dikerjakan di paket mana pun tanpa revisi dokumen ini):** semua yang berstatus kelas 3 dan 4 di bagian 7, butir kelas 2 sebelum dipaketkan setelah UAT, offline cash POS sebelum UAT, dan perubahan arsitektur identitas selain `D-04` dan `D-17`.

## 11. Pertanyaan terbuka untuk PO (urut menurut dampak)

1. **[Dijawab 13 November]** `D-04`: setuju pendekatan C; pilih nama lalu PIN (PK-06c) terjadwal.
2. **[Dijawab 13 November]** `D-05`: absensi disatukan dengan daftar karyawan dan satu PIN.
3. **[Dijawab sebagian, 13 November]** `D-03`: Atur Toko berisi nama pemilik usaha, nama usaha, jenis usaha, dan lokasi usaha, mengikuti referensi Majoo. **Masih terbuka:** isi langkah 2/2 (rekomendasi: pengaturan awal untuk stok, pajak, dan template; belum dikonfirmasi) dan apakah "Lama Beroperasi" dipakai.
4. **[Dijawab 13 November]** `D-06`: jenis usaha khusus UMKM (kopi/coffee shop, warung makan, toko baju, toko buku, toko pizza, dan sejenisnya); tanpa swalayan, minimarket, atau supermarket. Daftar final di Lampiran D dikunci di PK-05.
5. **[Dijawab 13 November]** `D-08`: Manager boleh kelola anggota, dibatasi ke Kasir, Gudang, dan Staf. Manager tidak boleh mengubah Manager lain atau Owner.
6. **[Dijawab 13 November]** `D-11`: Kasir hanya melihat transaksi miliknya (hari berjalan).
7. **[Dijawab 13 November]** `D-10`: pengaturan dekoratif disembunyikan sampai berfungsi dan dibutuhkan (PK-07).
8. **[Dijawab 13 November]** Lokasi Usaha: pilih provinsi dan kota seperti Majoo.
9. **[Dijawab 13 November]** Urutan paket di bagian 9 sudah sesuai.
10. **[Dijawab sebagian, 13 November]** Layar Buka Kasir sudah diberikan PO (modal di atas layar POS yang diredupkan; Lampiran A). **Masih terbuka:** halaman Hak Akses per role dan layar input modal awal setelah tombol "Buka Kasir" (belum ada di zip maupun tangkapan layar PO).
11. **[Dijawab 13 November]** Scanner barcode Bluetooth atau USB ditunda ke kelas 3.
12. **[Dijawab 13 November]** `D-17`: karyawan dibuat Owner tanpa email; hanya Owner yang memakai email dan sandi; spike dulu. Aturan sambungan perangkat mengikuti `D-17` butir 1.
13. **[Dijawab 13 November]** Durasi kunci otomatis default 5 menit, dapat diatur Owner di Pengaturan. Pilihan 1, 2, 5, 10, 15 menit atau mati.
14. **[Riwayat, 13 November]** PIN awal ditetapkan Owner dan wajib diganti karyawan saat pertama masuk. Target baru ada di `D-13`.
15. **[Dijawab 13 November]** Owner ikut masuk lewat nama + PIN setelah perangkat terhubung. Alur Masuk dan pemulihan mengikuti A-01 dan `D-13`.
16. **[Dijawab 13 November]** Aksi Owner paling sensitif (cabut perangkat, ubah email atau kata sandi, reset PIN Owner) meminta kata sandi akun, walau Owner masuk lewat PIN. Syarat sambungan perangkat mengikuti K3 di `D-17`.
17. **[Dijawab 13 November]** Jumlah perangkat terdaftar tanpa batas, dengan tampilan "terakhir dipakai" (satu akun Owner dapat mengelola banyak toko atau cabang).
18. **[Dijawab 13 November]** Token perangkat berlaku sampai Owner mengeluarkan (logout) atau mencabutnya. Tanpa kedaluwarsa berkala.
19. **[Dijawab 13 November]** Saat offline, hitung waktu diam untuk kunci otomatis berhenti sehingga aplikasi tidak terkunci. Pergantian pengguna membutuhkan koneksi; verifikasi PIN lokal menunggu PK-09 (A-03 butir 11).
20. **[Dijawab 13 November]** Spike `PK-06s` disetujui, dikerjakan saat jadwalnya tiba dengan approval deploy tersendiri.

**Sisa yang benar-benar terbuka:** butir 3 (isi langkah 2/2 dan "Lama Beroperasi") dan butir 10 (Hak Akses per role dan layar input modal awal).

## 12. Dashboard, persyaratan non-fungsional, dan pengujian

Bagian ini diadopsi dari PRD v1.0 (`D-16`) dan disesuaikan dengan kondisi project. Semua butir berlabel [usul] sampai PO menyetujui.

### 12.1 Dashboard per role

| Role | Isi dashboard | Status |
|---|---|---|
| Pemilik, Manajer | Penjualan bersih hari ini; jumlah transaksi; item terjual; rata-rata nilai transaksi; tren harian, mingguan, bulanan; 5 produk terlaris (jumlah dan nominal); peringatan stok minimum | Sebagian ada: penjualan, transaksi, grafik, stok rendah, dan metode bayar. Rata-rata nilai transaksi dan produk terlaris ada di Laporan, belum di Dashboard. Item terjual belum diverifikasi. [kode] |
| Kasir | Ringkasan shift sendiri: shift berjalan, kas seharusnya, jumlah transaksi sendiri. Tanpa omzet toko | Belum ada (`S-04`, matriks #32) |
| Gudang | Stok rendah, sesi opname berjalan, faktur pembelian yang belum diterima | Sebagian (stok rendah) |
| Staf | Absensi | ada |

### 12.2 Persyaratan non-fungsional

1. **Responsif.** Ponsel portrait memakai drawer; tablet landscape memakai rail dan panel keranjang berdampingan. Semua layar yang berubah lolos uji layout pada text scale 1.0, 1.5, dan 2.0.
2. **Kinerja.** Pencarian produk dan hitung keranjang terasa instan dari data di perangkat (target di bawah 100 ms, **diukur** di perangkat acuan yang ditetapkan PO). Struk mulai dikirim ke printer Bluetooth dalam 2 detik setelah pembayaran selesai (tidak termasuk kecepatan cetak printer).
3. **Keamanan.** Kata sandi di-hash oleh Supabase Auth. PIN di-hash bcrypt di server dengan kunci percobaan dihitung server. Sesi dan refresh token berbatas waktu. Perangkat hanya menyimpan token perangkat (hash di server, dapat dicabut) dan satu sesi aktif; sesi karyawan dibuat server setelah PIN diverifikasi (`D-17`). Sesi Owner tidak disimpan di perangkat bersama. RLS ketat di setiap tabel. Angka uang, harga, pajak, dan stok ditentukan server.
4. **Isolasi data.** Stok, transaksi, kas, dan laporan tetap terisolasi per cabang. D20: batas satu shift terbuka berlaku per laci. Orang yang berizin bisa memakai laci terbuka di cabang aktif; laci cabang lain tidak bisa dipakai dari sini. Diimplementasi lokal (H3R-a).
5. **Offline.** Sesuai roadmap: Saved Order sudah offline; kasir tunai offline di M4 setelah UAT; QRIS dan EDC tetap online.
6. **Bahasa dan mata uang.** Indonesia dan Rupiah bilangan bulat. Batas hari memakai zona Asia/Jakarta.

### 12.3 Rencana pengujian

| Jenis | Cakupan | Status |
|---|---|---|
| Unit | Kalkulasi harga, diskon, pajak, kembalian, total shift | Ada (diperluas per paket) |
| Integrasi database | Isolasi tenant, izin per RPC dan tabel, idempotensi, ledger dan rekonsiliasi (PGlite) | Ada |
| Layout | Ponsel dan tablet, portrait dan landscape, text scale | Ada |
| Hosted | Uji tulis terbatas di toko uji, dengan approval | Ada, dijalankan per paket |
| Perangkat keras | Printer thermal 58 mm dan 80 mm pada daftar HP dan tablet yang ditetapkan PO; PIN pad dan kunci otomatis | Belum, bagian dari paket UAT |
| Identitas | Spike D-17 (9 kriteria); kunci percobaan; pencabutan perangkat dan karyawan; akun internal tidak membuat toko placeholder; batas laju Auth dari satu IP | PK-06s selesai (S1-S4); GO bersyarat PK-06b/c; fungsi spike dihapus |
| Sinkronisasi offline | Transaksi saat offline lalu kirim otomatis saat online | Menunggu PK-09 (M4) |
| UAT per role | Pemilik, Manajer, Kasir, Gudang menjalankan alur A-01 sampai A-07 | Belum |

## Lampiran A. Ringkasan referensi Majoo (33 tangkapan layar)

Semua gambar berasal dari **Majoo** di tablet Android landscape. Tidak ada Moka. Dibaca dari `referensi_design.zip`.

**Onboarding.** Splash dengan carousel promosi dan tombol Daftar/Masuk. Daftar: email, nomor WhatsApp dengan verifikasi OTP, sandi, konfirmasi sandi, kode referral (opsional), persetujuan ketentuan; tombol aksi di pojok kanan atas abu-abu sampai form valid. Atur Toko 1/2 "Informasi Usaha": Nama Pemilik Usaha, Nama Usaha, Jenis Usaha (modal berpencarian, 12 item terlihat: Toko Kosmetik, Toko Kue (Bakery), Toko Lainnya, Toko Makanan dan Minuman kemasan, Toko Obat, Toko Perangkat Elektronik, Toko Swalayan, Toko Tekstil dan Pakaian, Usaha Jasa Lainnya, Usaha Makanan dan Minuman Lainnya, Warung dan Kedai Makanan, Warung dan kedai minuman), Lama Beroperasi (dropdown), Lokasi Usaha (picker). Langkah 2/2 tampaknya survei ("Survei Terkirim"). Lalu sinkronisasi dengan persen dan nama tahap, termasuk "Download Data Hak Akses"; tombol Mulai terkunci sampai selesai.

**Layar Kasir.** Header: hamburger, avatar dan "toko - nama kasir", badge "Status: Online", lonceng, tombol "Daftar Order". Pencarian minimal 3 karakter dengan ikon barcode, rail ikon kategori, grid produk, keranjang di kanan dengan "Jenis Order", "+ Pelanggan", hapus, diskon, Simpan, dan tombol Bayar berlencana jumlah. Nomor order berformat `CS/01/yymmdd/0001`. Detail Order: tambah pesanan, Batalkan, Bayar, Cetak. Dialog cetak: Print Bill, Checker, Dapur, Surat Jalan, Label, Kirim SMS, WhatsApp, Email. Layar sukses bayar: Total Tagihan, metode, Kembalian, lalu Bagikan Struk, Cetak, Selesai.

**Drawer.** Kasir, Penjualan, Laporan, Absensi, Inventori, Pengaturan, Care, **Tutup Kasir**, Keluar Kasir.

**Pengaturan** (dua panel). OPERASIONAL: Produk & Kategori, Order Online, Struk & Biaya, Pajak, Kasir, Perangkat, Notifikasi Suara, Pembayaran Nontunai, Promo, Refund, Cetak Barcode. AKUN: Daftar Notifikasi, Daftar Pesan, Bahasa, **Karyawan**, Info Outlet, **Kata Sandi & PIN**, Langganan & Support. APLIKASI: Sinkronisasi, Keluar. Pajak: status, tiga mode (harga termasuk pajak, pajak sebelum diskon, pajak setelah diskon), jenis pajak per transaksi. Kasir: mode grid, 8 jenis order, order wajib online, sembunyikan stok, interactive display, notifikasi gagal autoprint. Karyawan: daftar Nama/Email dan Posisi/Outlet, "Tambah Karyawan", toggle "Kamera Absensi". **Hak Akses**: modal pilih satu dari **Manager, Admin, Waiters, Warehouse, Kasir, Staff**. Izin rinci per role tidak terlihat.

**Inventori.** Faktur Pembelian, Stok Opname (wizard 2 langkah: Informasi, Produk; Simpan Draf atau Selanjutnya; nomor dokumen otomatis bila kosong), Terima Mutasi Stok, Stok Terbuang.

**Laporan.** 11 kategori: Ringkasan Penjualan, 10 Laporan Teratas, Komisi, Void, Kasir, Kas Kasir, Produk Terjual, Jenis Bayar, Kepuasan Pelanggan, Lainnya, Penjualan Deposit. Filter periode dengan preset dan panah tanggal, serta outlet. Delapan kartu KPI dan grafik batang per jam.

**Tutup Kasir.** Ikon gembok → "Tutup Kasir • nama" dengan jam buka dan jam tutup → PIN 6 digit → dialog "Kasir ... akan ditutup. Lanjutkan?" → **Laporan Tutup Kasir** (Waktu Buka dan Tutup, Modal Awal, Tunai, Total Penerimaan Kasir, Total Penerimaan, Saldo Akhir, Penerimaan Pajak, Penerimaan Biaya Layanan, Transaksi Selesai, Transaksi Belum Terbayar, Transaksi Belum Terbayar (Rp), Total Tunai Sistem, seksi Produk Terjual; centang "Cetak di printer" dan "Cetak produk terjual"; tombol Tutup Kasir) → layar "Halo {nama}, sudah siap menerima pesanan? **Buka Kasir**".

**Praktik UX yang patut ditiru.** Tombol aksi di app bar nonaktif sampai form valid; stepper dengan penanda "1/2"; picker panjang berupa modal berpencarian dan picker pendek berupa dropdown; hint satu baris di bawah setiap pengaturan; radio card dengan penjelasan (mode pajak); badge "opsional" pada label; nomor dokumen otomatis; empty state berilustrasi yang menunjuk tombol aksi; badge "Status: Online" di setiap header; pelanggan tanpa nama diberi ID otomatis; sinkronisasi dengan progres terbuka.

**Layar Buka Kasir** (tangkapan layar dari PO, 13 November). Gate berupa modal putih di atas layar Kasir yang diredupkan (katalog dan keranjang tetap tampak di belakang): ilustrasi kasir, teks "Halo {nama}" dan "Sudah siap menerima pesanan?", dan satu tombol hijau "Buka Kasir". Header layar Kasir: hamburger, avatar dan "toko - nama kasir" dengan badge "Status: Online", logo, lonceng, ikon daftar, **ikon gembok**, dan tombol "Daftar Order". Ikon gembok dipakai untuk kunci/tutup kasir; sebagai acuan tombol kunci manual dan ganti pengguna di PK-06c. Pencarian bertuliskan "Ketik minimal 3 karakter untuk mulai mencari", dengan ikon barcode. Bagian bawah keranjang: ikon hapus, ikon diskon, "Simpan", dan tombol "Bayar" berlencana jumlah.

**Tidak terlihat di referensi:** isi langkah 2/2, daftar jenis usaha lengkap, layar input modal awal setelah tombol "Buka Kasir", layar input pembayaran, matriks izin per role, layar Absensi, layar Struk dan Printer.

## Lampiran B. Peta rute dan guard saat ini

Diperbarui setelah PK-04b Fase A (17 November 2026). Sumber kebenaran ada di
`lib/config/route_access_policy.dart`; tabel ini ringkasannya. Semua guard
memakai `anyOf` atas `StoreAccess` hasil server, dan akses yang belum dimuat
atau gagal dimuat selalu ditolak lebih dahulu (`/permission-loading`,
`/permission-error`).

| Rute | Layar | Guard rute |
|---|---|---|
| `/onboarding`, `/login`, `/register`, `/verify-email`, `/reset-password` | Auth | status akses |
| `/business-type`, `/business-profile`, `/initial-setup`, `/setup-complete` | Onboarding usaha | status akses |
| `/dashboard` | Dashboard | tidak ada |
| `/pos`, `/cart` | Kasir, keranjang | `pos.sell` |
| `/products` | Produk | tidak ada (katalog dapat dibaca) |
| `/products/create`, `/products/edit/:id` | Form produk | `products.manage` |
| `/all-transactions` | Riwayat transaksi | `reports.view` atau `pos.sell` |
| `/rekap-kas` | Rekap Kas | flag + `reports.view` atau `expenses.record` (dua mode tampilan) |
| `/rekap-kas/tambah` | Tambah pengeluaran | flag + `expenses.record` |
| `/rekap-kas/riwayat` | Riwayat harian | flag + `reports.view` |
| `/rekap-kas/kategori` | Kategori pengeluaran | flag + `expenses.manage` |
| `/absensi` | Absensi | flag + `attendance.view` |
| `/absensi/rekap` | Rekap absensi | flag + `attendance.report` |
| `/absensi/karyawan` | Kelola karyawan | flag + `staff.manage` atau `attendance.manage` |
| `/stock-opname`, `/stock-opname/:id` | Opname | `opname.count` |
| `/stock-opname/:id/review` | Review opname | `opname.review` |
| `/purchasing`, `/purchasing/:id` | Pembelian | `purchasing.manage` atau `purchasing.receive` |
| `/purchasing/create`, `/purchasing/:id/edit` | Form faktur | `purchasing.manage` |
| `/inventory` | Mutasi stok | `inventory.view` |
| `/cash-shift` | Shift | `shift.open`, `shift.close`, `shift.manage`, atau `shift.cash_movement` |
| `/access` | Akun Email | `staff.manage` |
| `/settings/karyawan` | Karyawan | `staff.manage` |
| `/branches` | Cabang | konteks cabang tersedia |
| `/reports` | Laporan | `reports.view` |
| `/settings` | Pengaturan | tidak ada (bagian tanpa hak disembunyikan) |
| `/settings/tax` | Pajak | `store.tax` |
| `/settings/receipt` | Struk/printer | `pos.sell` |
| `/settings/registers` | Register | `shift.manage` |

Catatan: pencocokan rute memakai segmen (`RoutePattern`), bukan `startsWith`,
sehingga `/access-error` tidak lagi ikut tertangkap aturan `/access`. Navigasi
memakai satu katalog (`lib/config/app_navigation.dart`) untuk drawer (ponsel)
dan rail (tablet) lewat `MainShell`; tidak ada bottom nav. Tombol di dalam layar
tetap digate terpisah sesuai `docs/PK04B_DESIGN.md` §1.3.

## Lampiran C. Koreksi dokumen usang

| ID | Dokumen | Klaim yang usang | Kondisi sebenarnya |
|---|---|---|---|
| DOC-01 | `PRODUCT.md` (selesai 13 November: dipangkas, isi pindah ke PRD v1.1) | "Belum ada ekspor Excel" | Sudah ada, 7 sheet (`report_excel_service.dart`) |
| DOC-02 | `PRODUCT.md` (selesai 13 November: dipangkas, isi pindah ke PRD v1.1) | "Belum ada laporan gabungan organization yang server-authoritative" | Cakupan "Semua cabang" ada di `get_financial_report` |
| DOC-03 | `PRODUCT.md` (selesai 13 November: dipangkas, isi pindah ke PRD v1.1) | "Rekap Kas masih membaca `daily_expenses` ... belum financial ledger" | Ringkasan harian memakai `get_financial_day_summary` (ledger); tulis dan hapus pengeluaran masih ke `daily_expenses` |
| DOC-04 | `PRODUCT.md` (selesai 13 November: dipangkas, isi pindah ke PRD v1.1) | Dashboard memuat "performa cabang"; modul produk memuat import | Tidak ada performa cabang di dashboard; tidak ada import produk |
| DOC-05 | `lib/features/stock_opname/README.md` | Alur `finalize_stock_opname` dengan override absolut | Alur sekarang: hitung → ajukan → review → setujui → posting |
| DOC-06 | `M2C_M3_FINANCIAL_LEDGER_PLAN.md` | "Void setelah shift ditutup tetap ditolak"; D2 "pengeluaran tidak mengubah kas laci" | Void pasca-tutup diizinkan bagi `shift.manage`; D2 digantikan M2D/PK-01, deployed ke Etoong Dev 15 November 2026 |

## Lampiran D. Jenis usaha dan template (dikunci PK-05, `D-06`)

**Daftar jenis usaha** (kode `business_types`, label, kelompok). Diisi lewat migration data, bukan `CHECK`. Jenis usaha khusus UMKM [PO, 13 November]; `fnb_pizza` dan `retail_books` ditambahkan karena disebut PO (toko pizza, toko buku). **Daftar ini sudah final dan terpasang lewat `20261122000000_phase2_18_business_types.sql` (Fase A, 20 November 2026, belum di-push); daftar lima tempat yang lama sudah dihapus.**

| Kelompok | Kode | Label |
|---|---|---|
| Kuliner | `fnb_restaurant` | Restoran / Rumah Makan |
| Kuliner | `fnb_cafe` | Kafe / Kedai Kopi (coffee shop) |
| Kuliner | `fnb_pizza` | Toko Pizza dan Makanan Cepat Saji |
| Kuliner | `fnb_food_stall` | Warung dan Kedai Makanan |
| Kuliner | `fnb_drink_stall` | Warung dan Kedai Minuman |
| Kuliner | `fnb_bakery` | Toko Kue (Bakery) |
| Kuliner | `fnb_catering` | Katering |
| Kuliner | `fnb_other` | Usaha Makanan dan Minuman Lainnya |
| Retail | `retail_grocery` | Toko Kelontong |
| Retail | `retail_books` | Toko Buku dan Alat Tulis |
| Retail | `retail_packaged_food` | Toko Makanan dan Minuman Kemasan |
| Retail | `retail_pharmacy` | Toko Obat / Apotek |
| Retail | `retail_cosmetics` | Toko Kosmetik |
| Retail | `retail_fashion` | Toko Pakaian dan Tekstil |
| Retail | `retail_electronics` | Toko Perangkat Elektronik |
| Retail | `retail_other` | Toko Lainnya |
| Jasa | `service_automotive` | Bengkel dan Otomotif |
| Jasa | `service_beauty` | Salon dan Barbershop |
| Jasa | `service_laundry` | Laundry |
| Jasa | `service_other` | Usaha Jasa Lainnya |
| Lainnya | `other` | Lainnya |

**Pemetaan kode lama:** `culinary_cafe` → `fnb_cafe`, `retail_store` → `retail_other`, `minimarket` → `retail_grocery`, `services` → `service_other`, `other` → `other`. Label "Swalayan / Minimarket" dihapus karena target pasar belum mencakup itu [PO]; data lama bertipe `minimarket` tetap dipetakan ke `retail_grocery`.

**Aturan penerapan template** [usul]: (1) template dibuat **sekali**, saat Atur Toko selesai, dan hanya menambah data yang namanya belum ada; tidak pernah menimpa atau menghapus. (2) Kategori produk bersifat per organisasi, jadi cabang baru tidak menambah kategori produk; kategori pengeluaran bersifat per toko, jadi cabang baru mendapat template kelompok jenis usahanya. (3) Mengubah jenis usaha di kemudian hari tidak mengubah data yang sudah ada. (4) Trigger yang sekarang mengisi tiga kategori produk saat `signUp` dihentikan untuk organisasi baru; pengisiannya pindah ke langkah ini. Organisasi lama tidak diubah. (5) Template hanya per kelompok; variasi per jenis (mis. toko obat) tidak ada di paket awal. (6) "Produk jasa" berarti nilai awal saklar `is_service` pada form produk baru.

**Template per kelompok** (hanya data awal; tidak ada percabangan kode lain):

| Kelompok | Kategori produk awal | Kategori pengeluaran awal | Kelola stok (default) | Produk jasa |
|---|---|---|---|---|
| Kuliner | Makanan, Minuman, Snack | Bahan Baku, Gas dan Listrik, Upah, Transport, Kemasan, Lain-lain | Tidak | Tidak |
| Retail | Umum | Pembelian Barang, Listrik dan Air, Upah, Transport, Lain-lain | Ya | Tidak |
| (catatan) | Toko pakaian dan toko buku memakai template Retail; toko pizza dan kafe memakai template Kuliner. | | | |
| Jasa | Layanan, Suku Cadang atau Bahan | Bahan dan Suku Cadang, Listrik dan Air, Upah, Transport, Lain-lain | Tidak | Ya |
| Lainnya | Umum | Operasional, Upah, Transport, Lain-lain | Tidak | Tidak |

## Lampiran E. Sumber bukti dan batasan verifikasi

**Dibaca:** `app_router.dart`, `app_access.dart`, layar dan provider auth, onboarding, rekap kas, shift, laporan, pengaturan, absensi, akses, cabang; `permissions.dart`; migration `phase1_business_onboarding`, `rbac`, `organization_multibranch`, `security_forward_fix`, `phase3_*`, `phase5_employees_attendance`, `financial_ledger`, `financial_reports`; docs aktif; 33 tangkapan layar Majoo.

**Kelayakan `D-17`** diuji melalui spike `PK-06s`. Runtime hosted membuktikan
`admin.createUser` serta `generateLink` + `verifyOtp` dapat membuat sesi akun
internal tanpa pengiriman surel. Dokumentasi Supabase dipakai hanya untuk
menjelaskan sesi, refresh reuse, batas laju default, dan kontrak
`generateLink`; bukti runtime dan dokumentasi dipisahkan di laporan spike.
S4 menghapus fungsi spike dan memindahkan source ke
`supabase/spikes/pk06s/function/`; data fixture berledger tetap disimpan.

**Tidak dilakukan:** menjalankan aplikasi di perangkat, smoke tulis PK-03, uji JWT/RLS hosted dengan sesi pengguna, dan membaca Moka POS. PK-03 diuji lokal dengan PGlite dan widget test, lalu policy, grant, fungsi, history, dan row count hosted diverifikasi read-only. Hasil gate rinci dicatat di `QUALITY.md` dan `PK03_DATA_HARDENING_DB_PUSH_REVIEW.md`. Temuan lain bertanda [inferensi] tetap perlu dibuktikan dengan test sebelum dijadikan dasar perbaikan.

**Riwayat revisi**

| Versi | Tanggal | Catatan |
|---|---|---|
| 0.1 | 13 November 2026 | Draf awal, menunggu persetujuan PO |
| 0.2 | 13 November 2026 | Keputusan PO: pendekatan identitas C dengan PK-06c terjadwal (pilih nama lalu PIN, kunci otomatis); label role Manajer; PRD menjadi satu-satunya dokumen produk; alasan koreksi stok terstruktur diterima. Ditambahkan D-16, bagian 12, dan pertanyaan 11 sampai 13. |
| 0.3 | 13 November 2026 | Jawaban PO: scanner barcode ditunda ke kelas 3; kunci otomatis default 5 menit; absensi disatukan (`D-05`); jenis usaha tanpa Swalayan/Minimarket. Koreksi pemahaman: karyawan tidak memakai email, hanya Owner. Ditambahkan `D-17` (karyawan tanpa email dan perangkat terdaftar) yang menunggu PO. |
| 0.4 | 13 November 2026 | `D-17` disetujui PO (karyawan tanpa email, perangkat terdaftar, spike dulu). PIN awal ditetapkan Owner dan wajib diganti; Owner masuk lewat nama + PIN. A-02 dan A-03 ditulis ulang; matriks role (baris 33, 34, 35, 44 sampai 46), A-01 (langkah 7), D-04, D-05, D-13, D-17, dan rencana paket diselaraskan; ditambahkan paket `PK-06s` (spike); pertanyaan 16 sampai 20; risiko `handle_new_user`, batas laju Auth, dan offline dicatat. |
| 0.5 | 13 November 2026 | PRD v1.1 selesai ditulis dan menjadi dokumen produk; PRODUCT.md dipangkas menjadi penunjuk. DOC-01 sampai DOC-04 ditandai selesai; rujukan prinsip produk dialihkan ke PRD.md bagian 2; D-15 diperbarui. |
| 0.6 | 13 November 2026 | Jawaban PO atas pertanyaan 3 sampai 10 dan 16 sampai 20 dicatat (bagian 11). `D-08` menjadi opsi (b): Manager boleh kelola Kasir, Gudang, Staf, tidak boleh ubah Manager atau Owner; matriks baris 33, 34, 44, A-02, `D-17`, PK-04, dan PK-06b diselaraskan. `D-10` diputuskan (a). `D-03` dan `D-06` dicatat (Atur Toko, jenis usaha UMKM; `fnb_pizza` dan `retail_books` ditambahkan di Lampiran D). `D-13`/A-03 butir 11 dan `D-17` memuat keputusan offline, kata sandi untuk aksi sensitif, perangkat tanpa batas, token sampai dicabut, dan spike disetujui. Lampiran A memuat layar Buka Kasir dan ikon gembok. Ditambahkan Lampiran G (rencana pengerjaan PK-01). |
| 0.7 | 13 November 2026 | Menambahkan `D-18`: Rekap Kas khusus pengeluaran, ringkasan keuangan berada di Laporan, semua pengeluaran wajib shift terbuka, aturan sumber dana dan pemilihan shift, serta otorisasi pengembalian kas saat hapus. Matriks 3.4 baris 14 dan 17 serta status Lampiran G diselaraskan. |
| 0.8 | 15 November 2026 | PK-03 diimplementasikan dan diverifikasi lokal untuk `S-01`, `S-02`, bagian tulis langsung `S-03`, `S-04`, `S-11`, dan `D-11`. Matriks, inventaris fitur, daftar celah, dan batas verifikasi diperbarui. Status hosted tetap belum berubah sampai approval Fase B dan push terpisah. |
| 0.9 | 15 November 2026 | PK-03 deployed ke `Etoong Dev`. `S-01`, `S-02`, bagian tulis langsung `S-03`, `S-04`, `S-11`, dan `D-11` diselaraskan dengan verifikasi hosted read-only. Smoke tulis dan uji JWT/RLS hosted dengan sesi pengguna belum dijalankan; status tetap bukan `device tested`, `UAT passed`, atau `production ready`. |
| 0.10 | 15 November 2026 | PK-06s lokal L1-L2 serta hosted S1-S3 selesai. Hasil kriteria: 1 lulus, 2 gagal, 3 lulus, 4 gagal, 5 sebagian, 6 lulus, 7 sebagian, 8 lulus, 9 lulus. Rekomendasi akhir GO bersyarat untuk PK-06b/PK-06c; app metadata untuk state keamanan NO-GO. S4 belum dan fungsi spike masih aktif. |
| 0.11 | 15 November 2026 | PK-06s S4 selesai: fungsi spike dihapus, `functions list` kosong, source dipindah ke `supabase/spikes/pk06s/function/`, folder `supabase/functions` dihapus. D-17 ditutup dengan GO bersyarat PK-06b/PK-06c dan syarat teknisnya; data fixture berledger dipertahankan. |
| 0.12 | 16 November 2026 | PK-06a Fase A selesai dan terverifikasi lokal: migration `20261116000000_phase2_12_pin_server_side.sql`, `user_pins`/`pin_proofs`, PIN karyawan di server, bukti PIN sekali pakai, reset/ganti/pulihkan PIN, absensi 2-arg. Matriks 34, 35, 46, `S-03`, `P-21`, `F-20`, A-03, dan D-13 diselaraskan. `must_change` belum menggerbang router dan migrasi karyawan lama belum dikerjakan. Fase B `db push` belum dijalankan. |
| 0.13 | 16 November 2026 | PK-06a Fase B selesai: Gate 0–3 lulus, `db push` menerapkan tepat satu migration `20261116000000_phase2_12_pin_server_side.sql`, verifikasi pasca-push read-only lulus (history 25/25 tanpa mismatch, objek PIN/grant, signature lama hilang, row count 33 tabel lama tidak berubah), dan smoke tulis hosted lulus (Phase 4/5 29/29, konkurensi PK-06a 9/9, fixture dibersihkan ke baseline). Urutan pemasangan wajib database dulu, build aplikasi baru sesudahnya; replay migration menandai `pin_must_change` pada karyawan yang sudah ada. Build aplikasi baru belum dirilis; status bukan `device tested`, `UAT passed`, atau `production ready`. |
| 0.14 | 17 November 2026 | Menambahkan `D-19`: laporan tutup kasir dibekukan (`close_report` + `close_report_version`, satu penyusun bersama), PIN step-up dengan TTL per tujuan dan satu bukti hidup per pengguna+tujuan, satu jalur penutupan (`close_cash_shift_v3`; jalur lama `0A000`; trigger guard tetap berlaku untuk `service_role` dan `postgres`), replay idempotency `idempotent_replay=true` tanpa mengubah respons tersimpan, urutan tutup 4 langkah dengan cetak dari respons final, dan gate "Buka Kasir" hanya untuk peran ber-`shift.open`. A-04 (langkah 1, 6, 7), F-17, dan `P-09` diselaraskan dengan status Fase A: `implemented` + `verified locally`, hosted belum disentuh. |
| 0.15 | 17 November 2026 | PK-02 Fase B selesai dan **deployed ke `Etoong Dev`**: backup `20261116_151208_pra_PK02` (232 berkas, checksum valid), dry-run tepat satu migration, `db push` `20261117000000_phase2_13_shift_close_report.sql`, history hosted **26/26** tanpa mismatch, verifikasi pasca-push read-only lulus (kolom `close_report`/`close_report_version` dengan 2 baris lama tetap NULL, 5 fungsi baru, v2 + wrapper 5-arg `0A000`, `trg_guard_shift_close_rpc`, ACL tabel 756 vs 756, row count 35 tabel identik baseline), smoke tulis PK-02 **18/18**, regresi Phase 4/5 29/29, enforce 9/9, v2 register 21/21, PK-06a 8/9 (kegagalan `amr` murni skew jam). Residu 5 store/8 profile/35 entri ledger ditahan ledger append-only dan dilaporkan persis. Build aplikasi baru belum dirilis; status bukan `device tested`, `UAT passed`, atau `production ready`. |
| 0.16 | 17 November 2026 | PK-04a Fase A dan Fase B selesai serta **deployed ke `Etoong Dev`** (migration ke-27, `20261118000000_phase2_14_role_enforcement.sql`): 28 izin, 76 pasangan role-izin, RPC pengeluaran/kategori, penegakan izin mati, batas target `staff.manage`, audit, dan void dengan PIN. `S-06`, `S-07`, `S-08`, `S-09`, dan `S-14` ditutup di server. Gate rute, menu, dan tombol Flutter tetap menjadi PK-04b. Build aplikasi baru belum dirilis; status bukan `device tested`, `UAT passed`, atau `production ready`. |
| 0.17 | 17 November 2026 | PK-04b Fase A selesai diimplementasikan dan terverifikasi lokal (Flutter saja, tanpa migration): kebijakan 30 rute × 5 peran dengan pencocokan segmen, layar loading/error izin, katalog navigasi tunggal untuk drawer dan rail (`P-15`), refresh izin pada resume/polling, gate tombol per domain, Rekap Kas dua mode, dan Settings tanpa bagian terlarang. Tindak lanjut review fresh-context menutup 3 major + 5 minor: urutan gate `hasError` → cold start, gate `hasError` eksplisit di seluruh helper izin, coordinator refresh dipindah ke `PermissionRefreshHost` di atas router (rute di luar `ShellRoute` ikut ter-refresh, polling tidak berganda), Rekap Kas loading/error dengan retry, in-flight guard cabang, dan shift `opened_by` NULL sebagai penutupan paksa. `flutter analyze` 0 isu, `flutter test` **846/846**, test khusus PK-04b **357/357** pada 25 berkas, PGlite tetap **358/358**, `build:fresh` dan `smoke:fresh` PASS, `flutter build apk --debug` exit 0. `P-15`, `P-22`, `S-07`, dan `S-09` ditandai selesai untuk sisi Flutter. Keterbatasan: widget test, bukan perangkat nyata; tidak ada JWT/RLS hosted nyata, uji perangkat, atau UAT per peran. |
| 0.18 | 20 November 2026 | PK-06b dan PK-06c Fase A+B selesai serta **deployed ke `Etoong Dev`**; hosted **29/29** migration sampai `20261120000000_phase2_16_registered_devices.sql`. PK-06b (19 November): karyawan tanpa email, RPC tim, Edge Function `create/activate/deactivate/migrate-employee`, smoke hosted 14/14. PK-06c (20 November): backup `20261120_135011` (256 berkas, validasi 0 masalah), push tepat satu migration (SHA-256 `b06be093…` sama dengan lokal), `device-login` + `device-employees` ACTIVE (`verify_jwt=false`), smoke tulis hosted **9/9**: sesi diikat server, ganti pengguna mencabut sesi lama dan menghapus baris `auth.sessions`, penjagaan tulis `42501` untuk sesi dicabut/internal tanpa catatan, batas aplikasi 429 pada login ke-26 dan ambang GoTrue 429 pada verifikasi ke-31 diukur terpisah. Regresi hosted v2 21/21, phase45 29/29, enforce 9/9, pk04a 10/10, pk06a 9/9, pk02 18/18. Gate lokal: analyze 0 isu, Flutter 892/892, PGlite 452/452, Edge 56/56. Build aplikasi baru belum dirilis; `OPS-ROLLOUT.T1`, device tested, dan UAT belum; status bukan `production ready`. |
| 0.19 | 21 November 2026 | PK-08 Fase A+B selesai; **deployed ke `Etoong Dev`** (migration ke-32, `20261123000000_phase2_19_product_lifecycle.sql`, SHA-256 `5dcef2f777ff1a99e4a497909225897fd4243f9751cbf90c8b403d1bf6ac0fdd`). Hosted **32/32** migration, 42 tabel, 202 fungsi, seed peran 78 (`products.delete` hanya owner/manager), kategori INSERT/UPDATE/DELETE dan produk DELETE tertutup dari klien, 41 dari 42 tabel identik baseline. Backup `20261121_133811_pra_pk08` (300 berkas, checksum cocok), dry-run dan push tepat satu migration (`seeds: []`, `roles: []`), smoke tulis Lapis 2 lima PASS dengan fixture dibersihkan ke 0, Lapis 3 tidak dijalankan karena persetujuan tambahan tidak diberikan. Build aplikasi baru belum dirilis; bukan device tested, UAT passed, atau production ready. |
| 0.20 | 25 November 2026 | P0 mencatat keputusan alur masuk, PIN bawaan, sesi kasir, kode pasang, dan penugasan Kasir dari `ALUR_PRODUK.md`. Tidak ada perubahan implementasi. |
| 0.21 | 26 November 2026 | D20: shift milik laci, bukan orang. Server diimplementasi dan diuji lokal (H3R-a); aplikasi dan hosted tidak berubah. |
| 0.22 | 26 November 2026 | H3R-c: satu layar masuk PIN, penjagaan laci di aplikasi, penutupan laci sendiri sebelum Keluar Kasir, dan Keluar akun usaha di Pengaturan. Kontrak roster lama tetap sampai H4. |
| 0.23 | 27 November 2026 | H4 Fase A: penjagaan pembuka di server, minimal satu laci aktif per cabang, Pemilik selalu masuk daftar perangkat, dan hitung mundur kunci PIN. Penetapan laci perangkat di server ditunda. |

## Lampiran F. Keputusan yang sudah disepakati untuk PK-01 (M2D) dan PK-02 (M2E)

Sumber: diskusi dengan PO, 12-13 November 2026. Isi ini adalah ringkasan agar blueprint berdiri sendiri; prompt pengerjaan PK-01 yang lebih rinci disusun terpisah.

**Prinsip**

- **P1.** Shift yang sudah ditutup tidak pernah berubah (snapshot beku). Yang terlewat dibukukan pada shift berikutnya atau shift terakhir. [PO]
- **P2.** Owner dan Manager boleh void tanpa membuka shift; pembatalan dibukukan otomatis ke "shift terakhir". [PO]
- **P3.** Pengeluaran punya sumber dana `drawer` (uang laci) atau `non_drawer` (transfer atau lainnya), dengan catatan sumber opsional maksimal 100 karakter. Semua sumber wajib shift terbuka. Semua pengeluaran mengurangi hasil operasional; hanya `drawer` mengurangi **kas laci**; penjualan tunai tidak dikurangi. [PO]
- **P4.** Rekap Kas hanya memuat pencatatan dan riwayat pengeluaran. Pendapatan, transaksi, sisa kas tunai = penjualan tunai − pengeluaran laci (di luar modal awal), dan hasil operasional = penjualan bersih − semua pengeluaran ditampilkan di Laporan. [PO]
- **P5.** Database hosted adalah dev dan toko "Bengkel Yanto" adalah toko uji. Karena ledger append-only, data uji tidak bisa dibersihkan. [PO]

**Definisi "shift terakhir" (D20).** Jika ada register acuan, pakai shift terbuka register itu atau shift terakhirnya. Bila tidak ada register acuan, pakai satu-satunya shift terbuka di cabang bila ada tepat satu; jika tidak, pakai shift terbaru di cabang bila ada.

**Perilaku**

- **Void.** Shift asal masih terbuka: perilaku lama. Shift asal sudah tutup: pakai urutan di atas. Bila hasilnya shift yang sudah tutup, pembatalan dicatat sebagai **"koreksi setelah tutup"**: entri ledger menempel pada shift itu dengan waktu setelah jam tutup, snapshot tidak berubah, dan koreksi ditampilkan sebagai blok terpisah.
- **Semua pengeluaran.** Wajib laci terbuka. Gunakan laci pilihan atau satu-satunya laci terbuka di cabang; tidak pernah pakai shift tertutup. Insert langsung untuk kedua sumber ditolak; semua pencatatan lewat `record_expense_v1`.
- **Hapus pengeluaran `drawer`** (hanya hari berjalan): kas masuk pada shift asal bila terbuka, lalu shift terbuka di laci asal, lalu satu-satunya laci terbuka di cabang. `non_drawer` tidak membuat kas masuk.
- **Rumus kas.** Shift: kas seharusnya = modal awal + penjualan tunai + kas masuk − kas keluar (termasuk kas keluar otomatis dari pengeluaran laci) − pembatalan tunai dari shift sebelumnya yang dibukukan ke shift ini. Laporan menghitung sisa kas tunai harian tanpa modal awal dan tanpa kas masuk atau keluar manual. Rekap Kas hanya memuat pengeluaran.
- **Layar Shift** menampilkan angka dari server (`P-08`).

**Laporan Tutup Kasir (PK-02)**

- Urutan: Tutup → PIN (diverifikasi server) → hitung uang fisik dan alasan selisih → konfirmasi → **pratinjau laporan** (centang "Cetak laporan" dan "Cetak barang/jasa terjual") → tombol **Tutup Kasir final** → cetak → gate "Buka Kasir". Shift baru berstatus tutup setelah tombol final.
- Isi: modal awal; pendapatan per metode bayar; pengeluaran per sumber dana beserta rincian; barang dan jasa terjual; kas seharusnya, kas dihitung, selisih; pesanan tersimpan belum dibayar sebagai peringatan tanpa memblokir. Dihitung dari tabel server `saved_orders` (hanya yang sudah tersinkron) dan diberi label demikian [usul].
- Isi laporan **dibekukan** saat tutup agar cetak ulang identik. Koreksi setelah tutup tampil sebagai blok terpisah yang dihitung langsung saat cetak ulang.
- Tidak ada biaya layanan (`D-14`).
- **Gate "Buka Kasir"** berupa modal di atas layar POS yang diredupkan: "Halo {nama}, sudah siap menerima pesanan?" dengan tombol "Buka Kasir" (tangkapan layar PO, Lampiran A). Layar input modal awal setelah tombol itu belum ada acuannya (bagian 11 butir 10); sementara memakai sheet buka shift yang ada.

## Lampiran G. Rencana pengerjaan PK-01 (M2D)

Disusun 13 November 2026 dari pembacaan kode dan aturan PO di Lampiran F. Status pengerjaan dicatat di akhir lampiran ini. Aturan paket: bagian 10. Hanya satu migration baru: `20261114000000_phase2_10_shift_correction_and_expense_source.sql`. Tidak menyentuh hosted.

**Menutup:** `P-08`, sebagian `S-06`. Ikut diperbaiki: hitungan `transaction_count` di rekonsiliasi shift (analisis kode; dibuktikan dulu dengan test merah).

**Temuan kode yang menentukan rancangan**

- `get_active_cash_shift_v2` hanya mengembalikan 8 kunci (`phase3_register_expand.sql`), sehingga `CashShift.fromJson` mengisi angka 0 (`P-08`). Layar menghitung kas seharusnya di klien (`computedExpectedCash`), sedangkan `get_cash_shift_summary_v2` sudah menghitung di server tetapi tidak dipakai layar Shift.
- `void_transaction` tidak memeriksa shift. Pembalik di ledger selalu menempel ke `shift_id` asal (`ledger_record_sale_void`). Aturan "shift terakhir" belum ada.
- Tidak ada RPC pengeluaran. Klien insert dan delete langsung ke `daily_expenses`; tabel tidak punya kolom shift, register, atau sumber dana. Hapus pengeluaran adalah DELETE fisik.
- Pembekuan shift tertutup hanya konvensi RPC; tidak ada trigger penjaga.
- Kartu Rekap Kas berlabel "SISA KAS OPERASIONAL" tetapi berisi hasil operasional (`totals.operating_result`).
- Test lama yang mengunci perilaku D2 (pengeluaran tidak mengubah kas laci): `phase2_financial_ledger.test.mjs` (test "M2C pengeluaran").

**Rancangan**

- *Koreksi setelah tutup.* Entri ledger dengan `shift_id = S`, S berstatus tutup, dan `occurred_at > S.closed_at` adalah koreksi. Snapshot S tidak berubah. Rekonsiliasi S mengecualikan koreksi dari pembandingan snapshot dan mengembalikannya sebagai blok `post_close_corrections`.
- *Void.* Kolom baru `transactions.void_shift_id`. `void_transaction` mengisinya: shift asal bila masih terbuka; selain itu hasil `resolve_correction_shift` (urutan di Lampiran F); bila tidak ada, perilaku lama. `ledger_record_sale_void` memakai `COALESCE(void_shift_id, shift_id)` dan menulis `original_shift_id` di metadata.
- *Pembatalan tunai dari shift lain ke shift terbuka.* Kolom baru `cash_shifts.prior_shift_void_cash`. Kas seharusnya = modal awal + penjualan tunai + kas masuk − kas keluar − `prior_shift_void_cash`. Dibekukan saat tutup.
- *Trigger penjaga.* BEFORE UPDATE `cash_shifts`: kolom beku tidak boleh berubah bila `OLD.status = 'closed'`.
- *Pengeluaran.* Kolom `daily_expenses.fund_source` (`drawer` atau `non_drawer`, default `non_drawer`), `fund_source_note` (opsional, maksimal 100 karakter), `shift_id`, `register_id`, `cash_movement_id`; kolom `cash_shift_movements.expense_id`. RPC enam parameter `record_expense_v1` tetap kompatibel untuk pemanggil lima parameter. `resolve_expense_shift` hanya memilih shift terbuka. Pengeluaran `drawer` membuat kas keluar otomatis; entri ledger pengeluaran tetap `register_id`/`shift_id` NULL dan menyimpan atribusi di metadata agar `cash_impact = 0` tidak terhitung dua kali. Insert langsung kedua sumber ditolak.
- *Rekap Kas dan Laporan.* Rekap Kas hanya memuat pengeluaran. `get_financial_day_summary` dan `get_financial_report` mendapat `drawer_expenses`, `non_drawer_expenses`, `cash_remaining`, `fund_source`, dan `fund_source_note`. Filter register/shift memakai atribusi pengeluaran M2D; baris lama tanpa atribusi tidak ikut saat filter aktif. Semua angka uang dihitung server.

**Task**

1. Test pglite merah sebagai bukti bug dan kontrak baru (`phase2_shift_correction.test.mjs`).
2. Angka shift dari server, trigger shift beku, perbaikan `transaction_count`.
3. Void setelah tutup menjadi koreksi setelah tutup.
4. Sumber dana pengeluaran.
5. Rekap Kas harian di server.
6. Flutter: layar Shift memakai angka server.
7. Flutter: form pengeluaran dan Rekap Kas.
8. Dokumen, gate lokal, paket review `db push` (tidak dijalankan).

**Di luar PK-01:** PIN tutup kasir dan Laporan Tutup Kasir (PK-02); hardening `S-01` sampai `S-04` (PK-03); izin `expenses.*` dan penegakan role (PK-04); semua yang lain di bagian 9.

**Status pengerjaan:** T1-T10 selesai. PK-01 `implemented`, `verified locally`,
dan `deployed ke Etoong Dev` pada 15 November 2026. Gate lokal: analyze 0 isu,
Flutter 484/484, PGlite 203/203, fresh 33 tabel/132 fungsi, smoke dan verify
lulus. Gate hosted: backup
`D:\Etoong-db-backups\20261114_002908_pra_M2D`, dry-run satu migration,
history 23/23, objek/trigger/RLS/grant sesuai paket, dan row count 33/33 tidak
berubah. Smoke baca RPC dilewati karena tidak ada kredensial pengguna uji pada
skrip existing; smoke tulis belum disetujui. Paket bukti:
`docs/PK01_M2D_DB_PUSH_REVIEW.md`. Belum diverifikasi: perangkat nyata, UAT,
printer, konkurensi hosted, dan smoke JWT/RLS M2D.
