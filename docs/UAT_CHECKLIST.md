# Checklist uji manual Etoong (UAT per fitur dan per peran)

Dokumen ini dipakai PO untuk menguji aplikasi secara manual di perangkat nyata terhadap **Etoong Dev**. Isinya diturunkan dari `PRODUCT_BLUEPRINT.md` (matriks 3.4 dan alur A-01 sampai A-04) dan hasil PK-01 sampai PK-08.

**Status saat ini:** semua paket PK-01 sampai PK-08 sudah terpasang di Etoong Dev dan lulus test otomatis. Belum ada fitur yang diuji manusia di perangkat. Setelah checklist ini selesai tanpa bug terbuka, barulah status `device tested` dan `UAT passed` boleh dipakai.

## Cara memakai

- Centang `[x]` bila hasilnya sesuai kolom "Hasil yang diharapkan". Tulis `BUG` atau `KURANG` di samping bila tidak sesuai, lalu catat dengan templat di akhir dokumen.
- `BUG` = perilaku salah atau error. `KURANG` = fitur terasa belum lengkap atau membingungkan, walau tidak error.
- Item bertanda **[PRIORITAS]** diuji lebih dulu karena paling berisiko atau menyentuh uang.
- Uji satu peran sampai selesai sebelum pindah ke peran lain, supaya tidak bolak-balik masuk dan keluar.
- Jangan menjalankan uji pada data toko yang sudah dipakai sungguhan. Gunakan toko uji.

## 0. Persiapan

- [x] Build aplikasi terbaru dari repo (HEAD yang memuat PK-08) terpasang di perangkat, dan menunjuk ke Etoong Dev.
- [ ] Siapkan minimal dua perangkat: satu ponsel dan satu tablet (atau emulator tablet). Jika hanya satu, ulangi bagian tata letak (bagian 12) di perangkat kedua nanti.
- [ ] Siapkan satu printer Bluetooth bila ada. Bila tidak ada, bagian cetak struk dicatat "tidak diuji".
- [ ] Siapkan satu email asli yang bisa menerima tautan verifikasi (untuk uji daftar akun baru).
- [ ] Buat akun uji dengan nama jelas. Catat PIN awal di tempat aman, bukan di dokumen ini.

| Peran | Nama akun uji | Cara dibuat |
|---|---|---|
| Owner | (isi) | Daftar akun baru (bagian 1) |
| Manager | (isi) | Owner, Pengaturan, Karyawan |
| Kasir | (isi) | Owner, Pengaturan, Karyawan |
| Gudang | (isi) | Owner, Pengaturan, Karyawan |
| Staf | (isi) | Owner, Pengaturan, Karyawan |

## 1. Daftar akun dan onboarding Owner [PRIORITAS]

Tujuan: akun baru sampai ke Dashboard dengan data awal yang benar.

### 1.1 Daftar dan verifikasi

- [ ] Layar awal menampilkan Daftar dan Masuk.
- [ ] Daftar dengan nama lengkap, email, sandi (min 8 karakter), konfirmasi sandi, centang ketentuan. Tombol tidak bisa dilanjutkan jika ada isian kosong atau sandi tidak sama.
- [ ] Email verifikasi masuk. Tautan membuka aplikasi lagi (deep link) dan akun terverifikasi.
- [ ] Kirim ulang email verifikasi punya jeda sekitar 60 detik.
- [ ] Masuk sebelum verifikasi ditolak dengan pesan yang jelas, bukan pesan teknis.

### 1.2 Atur Toko 1/2: Informasi Usaha

- [ ] Penanda "1/2" terlihat. Nama pemilik terisi dari nama lengkap dan bisa diubah.
- [ ] Nama usaha wajib. Kosong atau hanya spasi ditolak dengan pesan jelas.
- [ ] Jenis usaha: modal berpencarian dengan 21 pilihan dalam kelompok Kuliner, Retail, Jasa, Lainnya. Mengetik "kafe" atau "bengkel" menyaring daftar. Pilihan kosong menampilkan keadaan kosong, bukan layar kosong.
- [ ] Provinsi dan kota/kabupaten dipilih dari daftar. Kota hanya menampilkan kota milik provinsi yang dipilih.
- [ ] Alamat dan telepon opsional.
- [ ] Keyboard tidak menutupi isian yang sedang diketik, dan layar menggulir sendiri.
- [ ] Tidak ada isian "Lama Beroperasi".

### 1.3 Atur Toko 2/2: Pengaturan awal

- [ ] Penanda "2/2". Kelola stok bawaan mengikuti jenis usaha (Retail: ya, lainnya: tidak).
- [ ] Pajak: aktif atau tidak, dan tarif. Tarif di luar 0 sampai 100 ditolak.
- [ ] Pratinjau template menampilkan kategori produk dan kategori pengeluaran sesuai kelompok jenis usaha.

### 1.4 Persiapan sistem dan layar sukses

- [ ] Layar persiapan menampilkan progres, lalu layar sukses.
- [ ] Layar sukses pindah sendiri ke Dashboard sekitar 2,5 detik. Menyentuh layar membatalkan hitungan mundur. Tombol Lewati dan tombol kembali perangkat bekerja.
- [ ] Muncul pilihan mendaftarkan perangkat (boleh ditunda).
- [ ] Menutup aplikasi di tengah onboarding lalu membuka lagi mengembalikan ke langkah yang tertinggal, bukan ke awal.

### 1.5 Data awal terbentuk

- [ ] Kategori produk awal sesuai kelompok (Kuliner: Makanan, Minuman, Snack. Retail: Umum. Jasa: Layanan, Suku Cadang atau Bahan. Lainnya: Umum).
- [ ] Kategori pengeluaran awal sesuai kelompok (contoh Kuliner: Bahan Baku, Gas dan Listrik, Upah, Transport, Kemasan, Lain-lain).
- [ ] Nama toko di Pengaturan sama dengan nama usaha yang diisi.
- [ ] Provinsi dan kota tersimpan dan terbaca di profil toko.

### 1.6 Akun lama dan perangkat baru [PRIORITAS]

Tujuan: akun yang onboarding-nya sudah selesai tidak boleh diarahkan ke wizard lagi.

- [ ] Masuk dengan akun yang toko dan onboarding-nya sudah selesai di perangkat yang belum pernah memakai aplikasi (atau setelah pasang ulang). Aplikasi menampilkan "Menyiapkan perangkat ini" tanpa penanda "Langkah 2 dari 2", lalu masuk sendiri ke Dashboard.
- [ ] Layar "Pengaturan awal" (2/2) tidak pernah muncul untuk akun yang onboarding-nya sudah selesai. Pesan "Onboarding sudah selesai" tidak boleh terlihat pengguna.
- [ ] Data usaha akun lama utuh: nama usaha, jenis usaha (kode lama sudah dipetakan, misalnya kafe menjadi "Kafe / Kedai Kopi"), produk, kategori, dan transaksi.
- [ ] Akun lama yang jenis usahanya belum terisi: jenis usaha diisi lewat Cabang (ubah cabang), lalu "Terapkan template kategori" di Profil Toko menambahkan kategori awal tanpa menghapus kategori yang ada.

## 2. Masuk, PIN, perangkat terdaftar, kunci otomatis [PRIORITAS]

### 2.1 Layar masuk

- [ ] Hanya ada email, sandi, dan "Lupa kata sandi?". Tidak ada "Ingat Saya" dan tidak ada tombol biometrik.
- [ ] Sandi salah menampilkan pesan yang jelas, bukan teks teknis.
- [ ] Layar tetap rapi di ponsel kecil, lanskap, dan teks sistem diperbesar.

### 2.2 PIN dan perangkat

- [ ] Owner membuat PIN 6 digit. PIN di bawah atau di atas 6 digit ditolak.
- [ ] Pengaturan, Perangkat: daftarkan perangkat ini. Meminta kata sandi akun.
- [ ] Setelah terdaftar, layar masuk menampilkan daftar nama karyawan (termasuk Owner). Memilih nama lalu PIN benar membuka aplikasi sesuai peran orang itu.
- [ ] PIN salah 5 kali berturut-turut mengunci akun itu sekitar 15 menit, dengan pesan sisa waktu yang jelas. Setelah itu PIN benar tetap ditolak sampai waktunya lewat.
- [ ] Karyawan yang PIN awalnya ditetapkan Owner wajib mengganti PIN saat pertama masuk, dan tidak bisa memakai fitur lain sebelum itu.
- [ ] Ganti PIN sendiri dari menu bekerja (PIN lama, PIN baru 6 digit).

### 2.3 Kunci otomatis dan ganti pengguna

- [ ] Pengaturan, durasi kunci otomatis: pilihan 1, 2, 5, 10, 15 menit atau mati. Bawaan 5 menit. Hanya Owner yang bisa mengubahnya.
- [ ] Diam melebihi durasi: layar terkunci dan menampilkan nama pengguna aktif, PIN pad, dan "Ganti pengguna".
- [ ] Isi keranjang yang sedang berjalan tidak hilang setelah layar dibuka kembali.
- [ ] Tombol gembok di POS mengunci layar secara manual.
- [ ] Ganti pengguna: pilih nama lain, PIN, dan sesi sebelumnya berakhir. Menu berubah sesuai peran baru.
- [ ] Keluar mengembalikan ke daftar nama, perangkat tetap terdaftar.
- [ ] Owner mencabut perangkat dari Pengaturan, Perangkat. Perangkat itu kembali meminta login email dan sandi.

## 3. Karyawan dan peran

### 3.1 Owner mengelola karyawan [PRIORITAS]

- [ ] Pengaturan, Karyawan: tambah karyawan dengan nama, peran, cabang, PIN awal 6 digit. Tidak ada isian email.
- [ ] Daftar menampilkan status Aktif, Nonaktif, Belum ganti PIN, Terkunci.
- [ ] Ubah peran dan cabang karyawan bekerja. Kasir hanya boleh aktif di satu cabang.
- [ ] Reset PIN: karyawan wajib mengganti PIN lagi saat masuk berikutnya.
- [ ] Nonaktifkan karyawan: sesi yang sedang berjalan berakhir dan nama hilang dari daftar masuk.
- [ ] Pesan galat saat gagal berupa kalimat biasa, tanpa kode atau nama tabel.

### 3.2 Batas wewenang Manager

- [ ] Login sebagai Manager. Manager hanya bisa memilih peran Kasir, Gudang, Staf saat menambah atau mengubah karyawan.
- [ ] Manager tidak bisa mengubah, menonaktifkan, atau mereset PIN Manager lain maupun Owner. Aksi ditolak dengan pesan jelas.
- [ ] Manager bisa mereset PIN Kasir, Gudang, Staf.
- [ ] PIN Owner hanya bisa direset oleh Owner sendiri.

### 3.3 Akun email (jalur lama)

- [ ] Menu "Akun Email" hanya muncul bila ada anggota berakun email selain Owner.
- [ ] Halaman Akun Email punya tombol kembali (di layar yang dibuka dari Pengaturan) dan tidak membuat pengguna buntu.

## 4. Alur harian Kasir dan penjualan [PRIORITAS]

Uji sebagai **Kasir**, lalu ulangi bagian terpilih sebagai Owner dan Manager.

### 4.1 Buka kasir

- [ ] Sebelum ada shift terbuka, POS menampilkan gate "Buka Kasir". Peran tanpa hak membuka shift (Gudang, Staf) tidak dikunci.
- [ ] Buka kasir: pilih register, isi modal awal, catatan opsional. Setelah itu POS terbuka.
- [ ] Modal awal negatif atau bukan angka ditolak.
- [ ] Satu Kasir tidak bisa membuka dua shift sekaligus.

### 4.2 Penjualan

- [ ] Tambah produk ke keranjang dari grid dan dari pencarian. Jumlah bisa diubah dan baris bisa dihapus.
- [ ] Bayar Tunai: kembalian benar. Bayar EDC dan Transfer: berhasil dan tercatat.
- [ ] Total, pajak, dan diskon cocok dengan hitungan manual (cek satu contoh dengan angka bulat).
- [ ] Diskon: Kasir boleh memberi diskon. Peran tanpa izin diskon tidak melihat atau tidak bisa memakainya.
- [ ] Bebas pajak memerlukan alasan.
- [ ] Setelah bayar, struk tampil. Struk tanpa nama pesanan tidak mencetak baris "Dine In" atau "Order Mode".
- [ ] Produk dengan stok terlacak: stok berkurang sesuai jumlah terjual (lihat Mutasi Stok).
- [ ] Produk jasa (tanpa stok) bisa dijual tanpa mengurangi stok.

### 4.3 Simpan pesanan

- [ ] Simpan pesanan dengan nama (misalnya meja), keranjang kosong lagi.
- [ ] Buka pesanan tersimpan, lanjutkan, lalu bayar. Hasil sama dengan penjualan biasa.
- [ ] Hapus pesanan tersimpan bekerja.
- [ ] Pesanan tersimpan yang berisi produk yang kemudian dinonaktifkan: baris produk itu ditandai, dan bayar ditolak sampai baris dikeluarkan (lihat 7.3).

### 4.4 Riwayat transaksi dan struk

- [ ] Kasir hanya melihat transaksi miliknya pada hari berjalan, tanpa filter tanggal.
- [ ] Owner dan Manager melihat semua transaksi dan bisa memfilter.
- [ ] Cetak ulang struk bekerja untuk transaksi biasa.

### 4.5 Void

- [ ] Hanya Owner dan Manager yang melihat tombol Batalkan transaksi. Kasir tidak.
- [ ] Void meminta alasan dan PIN. PIN salah ditolak dan tidak membatalkan apa pun.
- [ ] Setelah void, transaksi tetap muncul di Semua Transaksi dengan badge "Dibatalkan" dan nominal dicoret. Filter "Dibatalkan" hanya memuat transaksi void.
- [ ] Detail transaksi void menampilkan alasan dan waktu pembatalan. Tombol Cetak Ulang Struk tidak ada, diganti keterangan bahwa struk tidak dapat dicetak ulang.
- [ ] Total penjualan di Dashboard dan Laporan tidak lagi menghitung transaksi yang di-void. Stok produk dikembalikan.

### 4.6 Pengeluaran dan kas manual

- [ ] Mencatat pengeluaran tanpa shift terbuka ditolak dengan pesan jelas.
- [ ] Pengeluaran dengan sumber dana "Uang laci" mengurangi kas laci. "Bukan laci" tidak.
- [ ] Kasir hanya melihat pengeluaran miliknya hari ini (mode ringkas), tanpa agregat, kategori, atau hapus.
- [ ] Owner dan Manager bisa menghapus pengeluaran hari ini. Pengeluaran hari lain tidak bisa dihapus.
- [ ] Kas masuk dan kas keluar manual tercatat dan memengaruhi kas yang diharapkan.
- [ ] Owner dan Manager bisa mengelola kategori pengeluaran (tambah, hapus). Kasir tidak.

### 4.7 Tutup kasir

- [ ] Tekan Tutup Kasir, masukkan PIN. PIN salah ditolak.
- [ ] Laporan Tutup Kasir menampilkan modal awal, penjualan per metode, kas masuk dan keluar, pengeluaran, kas diharapkan, dan selisih bila kas dihitung.
- [ ] Angka laporan cocok dengan penjualan yang tadi dilakukan (hitung manual satu contoh).
- [ ] Opsi cetak laporan dan cetak barang atau jasa terjual bekerja.
- [ ] Setelah tutup, POS kembali ke gate "Buka Kasir". Kasir tidak bisa menjual lagi tanpa membuka shift baru.
- [ ] Owner dan Manager bisa menutup paksa shift orang lain dengan alasan dan PIN. Kasir tidak bisa.
- [ ] Laporan tutup kasir lama tetap bisa dibuka dan angkanya tidak berubah.

## 5. Produk dan kategori produk [PRIORITAS]

### 5.1 Produk

- [ ] Tambah produk (nama, harga, kategori, stok awal, satuan). Produk muncul di daftar dan di POS.
- [ ] Ubah harga hanya bisa dilakukan Owner dan Manager. Gudang yang mengubah harga ditolak.
- [ ] Gudang bisa tambah dan ubah produk lain (nama, kategori, stok, dan seterusnya), tetapi tidak bisa mengubah harga produk yang sudah ada.
- [ ] Kasir dan Staf bisa melihat katalog tetapi tidak bisa menambah atau mengubah.
- [ ] Stok awal produk baru tercatat sebagai saldo awal di Mutasi Stok.

### 5.2 Nonaktifkan produk

- [ ] Owner dan Manager melihat aksi Nonaktifkan di detail produk. Gudang, Kasir, dan Staf tidak melihatnya.
- [ ] Produk nonaktif hilang dari POS (grid, pencarian), dari hitungan produk di Dashboard, dan dari peringatan stok rendah.
- [ ] Daftar Produk punya filter atau tab Nonaktif. Produk nonaktif bisa diaktifkan kembali oleh Owner dan Manager.
- [ ] Produk nonaktif masih bisa diubah nama, SKU, dan barcode-nya.
- [ ] Produk nonaktif masih tampil (dengan label "Nonaktif") di Mutasi Stok, Koreksi Stok, dan baris faktur pembelian lama. Pilihan produk untuk baris pembelian baru tidak menampilkannya.
- [ ] Riwayat transaksi lama yang berisi produk itu tetap utuh.

### 5.3 Hapus permanen

- [ ] Hanya Owner dan Manager melihat aksi Hapus permanen, dengan dialog konfirmasi yang menyebut nama produk.
- [ ] Produk yang baru dibuat tanpa stok awal dan belum dipakai apa pun bisa dihapus permanen.
- [ ] Produk yang pernah terjual ditolak dengan pesan "Produk ini sudah pernah dipakai. Pilih Nonaktifkan." dan menawarkan Nonaktifkan.
- [ ] Produk yang punya stok awal, mutasi stok, atau faktur pembelian juga ditolak dengan pesan yang sama.
- [ ] Produk yang ada di pesanan tersimpan yang masih aktif ditolak.
- [ ] Produk yang ditolak hapus tidak berubah sama sekali (cek ulang harga, stok, riwayat).

### 5.4 Kategori produk

- [ ] Header daftar Produk punya tombol "Kelola kategori" (hanya untuk yang berhak: Owner, Manager, Gudang). Kasir dan Staf tidak melihatnya.
- [ ] Layar menampilkan teks "Berlaku untuk semua cabang" dan jumlah produk per kategori di cabang aktif.
- [ ] Tambah kategori bekerja. Nama kosong ditolak. Nama lebih dari 80 karakter ditolak. Nama yang sama (huruf besar atau kecil berbeda) ditolak dengan "Nama kategori sudah dipakai."
- [ ] Ubah nama kategori: nama baru langsung tampil di daftar produk, filter kategori, dan POS. Harga dan stok produk tidak berubah.
- [ ] Nonaktifkan kategori: produk lama di kategori itu tetap tampil dan tetap bisa dijual. Kategori itu tidak muncul lagi sebagai pilihan untuk produk baru, dan tidak bisa dipilih dari form.
- [ ] Mengaktifkan kembali kategori bekerja.
- [ ] Mengetik nama kategori nonaktif sebagai kategori baru pada produk ditolak dengan pesan yang menyarankan memilih kategori lain atau mengaktifkannya.
- [ ] Mengedit produk yang kategorinya nonaktif tetap bisa disimpan tanpa error, dan kategorinya tampil dengan label "Nonaktif".

## 6. Stok, pembelian, opname

- [ ] Mutasi Stok menampilkan riwayat sesuai peran: Owner, Manager, Kasir, Gudang, dan Staf bisa melihat.
- [ ] Koreksi Stok hanya untuk Owner, Manager, Gudang, dan tercatat di Mutasi Stok.
- [ ] Pembelian: tambah supplier, buat faktur, terima barang. Stok bertambah sesuai penerimaan dan tercatat di Mutasi Stok. Hanya Owner, Manager, Gudang yang bisa.
- [ ] Faktur draf bisa diubah. Faktur yang sudah diterima tidak bisa diubah sembarangan.
- [ ] Stok Opname: buat sesi, hitung (Owner, Manager, Gudang, Staf), review (Owner, Manager, Gudang), approve dan post (hanya Owner dan Manager).
- [ ] Filter sesi opname menampilkan: Semua, Draft, Menghitung, Review, Menunggu persetujuan, Hitung ulang, Selesai, Dibatalkan. Sesi baru muncul di filter yang sesuai.
- [ ] Setelah opname di-post, stok berubah sesuai selisih dan tercatat di Mutasi Stok.
- [ ] Kasir tidak melihat menu Pembelian dan Opname.

## 7. Konsistensi produk nonaktif di penjualan [PRIORITAS]

Uji ini khusus paket PK-08 dan menyentuh checkout.

- [ ] Penjualan normal produk aktif tetap berhasil setelah semua perubahan terakhir.
- [ ] Masukkan produk ke keranjang, lalu dari perangkat lain atau akun Owner nonaktifkan produk itu, lalu bayar. Pembayaran ditolak dengan pesan "Produk ini nonaktif. Keluarkan dari keranjang." dan baris produk itu ditandai. Keranjang tidak hilang.
- [ ] Setelah baris dikeluarkan, sisa keranjang bisa dibayar normal.
- [ ] Tidak ada transaksi setengah jadi: cek bahwa penjualan yang ditolak tidak muncul di Riwayat dan stok tidak berubah.
- [ ] Pesanan tersimpan yang berisi produk nonaktif: lihat catatan 4.3.

## 8. Laporan dan Dashboard

- [ ] Menu Laporan hanya muncul untuk Owner dan Manager.
- [ ] Laporan penjualan per periode menampilkan total, jumlah transaksi, dan rincian. Angka cocok dengan data yang Anda buat (hitung manual).
- [ ] Ekspor PDF dan Excel menghasilkan berkas yang bisa dibuka dan angkanya cocok.
- [ ] Laporan tidak menghitung transaksi void.
- [ ] Dashboard: Owner dan Manager melihat angka penjualan hari ini dan pengeluaran. Kasir hanya melihat angka transaksinya sendiri hari ini. Gudang hanya melihat stok rendah.
- [ ] Manager dengan beberapa cabang hanya melihat laporan cabang yang diizinkan.

## 9. Absensi

- [ ] Layar Absensi: pilih karyawan, PIN pad, Clock In dan Clock Out. Semua peran bisa absen.
- [ ] PIN salah menampilkan pesan dari server dan batas percobaan berlaku (5 salah mengunci).
- [ ] Clock In dua kali berturut-turut ditolak dengan pesan jelas.
- [ ] Rekap absensi hanya bisa dibuka Owner dan Manager. Peran lain hanya melihat data hari ini.
- [ ] Pengaturan, tile "Presensi Karyawan" aktif dan membuka layar absensi (tidak ada lagi label "Terkunci").
- [ ] Reset PIN absensi oleh Owner atau Manager (sesuai batas peran) bekerja.

## 10. Pengaturan toko dan struk

- [ ] Profil toko: hanya Owner yang bisa menyimpan perubahan. Peran lain tidak bisa, dan pesannya jelas.
- [ ] Pajak: hanya Owner yang bisa mengubah. Setelah disimpan, snackbar sukses muncul **setelah** simpan selesai. Bila simpan gagal, sheet tidak menutup dan pesan galat tampil.
- [ ] Teks "Terakhir diubah" memakai peran sebenarnya yang mengubah, bukan selalu "Pemilik".
- [ ] Tidak ada lagi pengaturan Dine In, Take Away, Delivery, QRIS, pengiriman, jam buka, pajak inklusif, biaya layanan, biaya kemasan.
- [ ] Tile "Rekening Transfer" ada. Mengisi nama bank, nomor rekening, dan pemilik rekening lalu menyimpan: informasi muncul di struk transfer.
- [ ] Printer: pindai dan sambungkan printer Bluetooth. Gagal memindai menampilkan pesan yang jelas.
- [ ] Format struk (lebar kertas, footer) tersimpan per perangkat dan tampil di pratinjau struk.
- [ ] Pilihan cetak struk: struk pembayaran, struk dapur, tagihan. Struk dapur tanpa nama pesanan tidak mencetak "Dine In".

## 11. Cabang

- [ ] Hanya Owner yang bisa membuat dan mengubah cabang. Jenis usaha cabang memakai daftar 21 jenis usaha.
- [ ] Cabang baru mendapat kategori pengeluaran awal sesuai jenis usahanya. Kategori produk dipakai bersama seluruh cabang.
- [ ] Ganti cabang aktif bekerja untuk pengguna yang punya akses ke lebih dari satu cabang. Pengguna dengan satu cabang tidak melihat pilihan ganti.
- [ ] Setelah ganti cabang, produk, stok, dan transaksi yang tampil adalah milik cabang itu.
- [ ] Kategori produk diubah di satu cabang berlaku di cabang lain (sesuai desain "Berlaku untuk semua cabang").

## 12. Tampilan, navigasi, dan pesan galat

### 12.1 Navigasi

- [ ] Di ponsel, layar tingkat atas (Pembelian, Stok Opname, Mutasi Stok, Shift Kasir, Akun Email) memiliki tombol menu (hamburger) yang membuka drawer.
- [ ] Bila layar-layar itu dibuka dari layar lain (misalnya Shift Kasir dari banner Dashboard, Akun Email dari Pengaturan), yang tampil adalah tombol Kembali, dan Kembali benar-benar kembali ke layar asal.
- [ ] Di tablet tidak ada sidebar permanen. Setiap layar tingkat atas punya tombol menu yang membuka drawer dari kiri dengan lapisan gelap di belakangnya. Drawer menutup lewat tombol silang, ketuk di luar drawer, atau geser ke kiri. Memilih tujuan menutup drawer dan membuka layarnya. Layar yang dibuka lewat push memakai tombol Kembali.
- [ ] Layar anak (detail pembelian, hitung opname, form faktur) punya tombol kembali bawaan.
- [ ] Drawer ponsel dan tablet menampilkan tujuan yang sama untuk peran yang sama. Menu yang tidak berhak tidak muncul, atau terkunci dengan alasan yang jelas.
- [ ] Mengetik alamat rute secara langsung (bila bisa) untuk halaman yang tidak berhak menampilkan layar "akses ditolak" dengan jalan keluar (Coba lagi atau Keluar), bukan layar kosong.

### 12.2 Tata letak

- [ ] Uji di ponsel kecil, ponsel biasa, tablet portrait, dan tablet landscape: tidak ada teks terpotong parah, tidak ada tombol tertutup, tidak ada garis kuning-hitam overflow.
- [ ] Uji lanskap pada ponsel untuk layar login, POS, pengaturan, dan struk.
- [ ] Perbesar ukuran teks sistem ke maksimum: layar utama tetap bisa dipakai dan tombol utama terlihat.
- [ ] Mode gelap (bila perangkat memakainya): teks dan penanda "Dibatalkan", "Nonaktif", dan status lain tetap terbaca.
- [ ] Tombol dan baris yang bisa diketuk cukup besar untuk jari.

### 12.3 Pesan galat

- [ ] Matikan jaringan lalu coba menyimpan sesuatu: pesan berupa "Tidak ada koneksi. Periksa jaringan lalu coba lagi." atau sejenisnya, bukan teks teknis.
- [ ] Tidak ada pesan yang memuat kode galat, nama tabel, SQL, atau UUID di layar mana pun.
- [ ] Pesan "tidak berhak" dan pesan "coba lagi" bisa dibedakan.
- [ ] Sesi yang habis menampilkan pesan agar masuk lagi, dan setelah masuk lagi pengguna kembali bekerja tanpa kehilangan data yang sudah tersimpan.

## 13. Matriks peran: yang boleh dan tidak boleh

Isi satu baris per peran saat sudah login sebagai peran itu. Centang bila perilakunya **sesuai** kolom.

| Fitur | Owner | Manager | Kasir | Gudang | Staf |
|---|:-:|:-:|:-:|:-:|:-:|
| Jual di POS, diskon | boleh | boleh | boleh | tidak | tidak |
| Void transaksi (alasan + PIN) | boleh | boleh | tidak | tidak | tidak |
| Buka dan tutup kasir sendiri | boleh | boleh | boleh | tidak | tidak |
| Tutup paksa shift orang lain | boleh | boleh | tidak | tidak | tidak |
| Catat pengeluaran | boleh | boleh | boleh | tidak | tidak |
| Hapus pengeluaran, kelola kategori pengeluaran | boleh | boleh | tidak | tidak | tidak |
| Lihat katalog produk | boleh | boleh | boleh | boleh | boleh |
| Tambah dan ubah produk | boleh | boleh | tidak | boleh | tidak |
| Ubah harga produk yang ada | boleh | boleh | tidak | tidak | tidak |
| Nonaktifkan dan hapus produk | boleh | boleh | tidak | tidak | tidak |
| Kelola kategori produk | boleh | boleh | tidak | boleh | tidak |
| Lihat Mutasi Stok | boleh | boleh | boleh | boleh | boleh |
| Koreksi stok | boleh | boleh | tidak | boleh | tidak |
| Pembelian, supplier, terima barang | boleh | boleh | tidak | boleh | tidak |
| Opname: hitung | boleh | boleh | tidak | boleh | boleh |
| Opname: review | boleh | boleh | tidak | boleh | tidak |
| Opname: approve dan post | boleh | boleh | tidak | tidak | tidak |
| Laporan penjualan dan ekspor | boleh | boleh | tidak | tidak | tidak |
| Kelola karyawan (batas Manager: Kasir, Gudang, Staf) | semua | terbatas | tidak | tidak | tidak |
| Reset PIN (Manager: Kasir, Gudang, Staf) | boleh | terbatas | tidak | tidak | tidak |
| Absen masuk dan pulang | boleh | boleh | boleh | boleh | boleh |
| Rekap absensi | boleh | boleh | tidak | tidak | tidak |
| Profil toko, pajak | boleh | tidak | tidak | tidak | tidak |
| Daftar dan cabut perangkat, kunci otomatis | boleh | tidak | tidak | tidak | tidak |
| Buat dan ubah cabang | boleh | tidak | tidak | tidak | tidak |
| Printer dan format struk (per perangkat) | boleh | boleh | boleh | tidak | tidak |
| Keluar | boleh | boleh | boleh | boleh | boleh |

Catatan uji peran:

- [ ] Untuk setiap "tidak": tombol atau menunya tersembunyi atau terkunci dengan alasan, **dan** bila tetap tercapai lewat jalan lain, aksinya ditolak dengan pesan yang sopan (bukan crash).
- [ ] Untuk setiap "boleh": aksinya berhasil end to end.

## 14. Hal yang sengaja belum ada (jangan dilaporkan sebagai bug)

- Mode offline penuh (PK-09). Aplikasi butuh internet. Saat offline, jangan berharap penjualan tersimpan lokal.
- Pemindai barcode. Kolom barcode ada, tetapi tidak ada pemindaian.
- Tombol "Simpan PDF" pada struk membuka dialog cetak sistem, bukan membagikan berkas PDF.
- Foto absensi dan kamera absensi.
- Ganti nama, email, atau sandi akun dari dalam aplikasi saat sudah masuk.
- Role Waiter dan meja.
- Indikator online dan versi aplikasi di drawer masih tetap atau sederhana.
- Tautan "Hubungi Support" di layar login hanya menampilkan alamat surel.
- Pratinjau struk memakai contoh nama toko bawaan bila data toko belum diisi.
- Pesan "sedang dalam pemeliharaan (Segera hadir)" di beberapa menu (misalnya bagian Rekap Kas di Laporan).
- Provinsi dan kota tidak bisa diubah dari Pengaturan setelah onboarding selesai.
- Batas diskon per peran, pemisahan pembuat dan penyetuju opname.
- Item operasional yang masih terbuka: masa berlaku token sesi (900 detik per project), prosedur pemulihan backup, dan pembersihan data PIN lama. Laporkan bila sesi habis lebih cepat dari yang wajar.

## 15. Templat laporan bug

Salin satu blok per temuan.

```text
ID: (U-001, U-002, dst)
Jenis: BUG / KURANG
Prioritas: tinggi (uang, data, atau tidak bisa lanjut) / sedang / rendah
Bagian checklist: (misalnya 4.5 Void)
Peran dan perangkat: (misalnya Kasir, ponsel Android, layar 6 inci)
Langkah:
  1.
  2.
  3.
Hasil yang diharapkan:
Hasil yang terjadi:
Pesan yang tampil (tulis persis atau lampirkan tangkapan layar):
Waktu kejadian (jam dan tanggal, untuk mencocokkan dengan log server):
Bisa diulang? selalu / kadang / sekali
```

Untuk temuan yang menyangkut uang (total, kembalian, stok, kas, laporan), sertakan angka sebelum dan sesudah, dan jangan memperbaiki datanya dulu supaya bisa diperiksa.

## 16. Ringkasan hasil

| Bagian | Jumlah item | Lulus | Bug | Kurang | Tidak diuji |
|---|---:|---:|---:|---:|---:|
| 1 Onboarding | | | | | |
| 2 Masuk, PIN, perangkat | | | | | |
| 3 Karyawan | | | | | |
| 4 Kasir dan penjualan | | | | | |
| 5 Produk dan kategori | | | | | |
| 6 Stok, pembelian, opname | | | | | |
| 7 Produk nonaktif di penjualan | | | | | |
| 8 Laporan dan Dashboard | | | | | |
| 9 Absensi | | | | | |
| 10 Pengaturan | | | | | |
| 11 Cabang | | | | | |
| 12 Tampilan dan galat | | | | | |
| 13 Matriks peran | | | | | |

Status `UAT passed` hanya bila: semua item **[PRIORITAS]** lulus, tidak ada bug berprioritas tinggi yang terbuka, dan setiap peran sudah diuji di perangkat nyata.
