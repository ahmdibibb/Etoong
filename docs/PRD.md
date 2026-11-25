# Product Requirements Document (PRD): Etoong

## 1. Informasi dokumen

| | |
|---|---|
| **Produk** | Etoong: POS dan manajemen operasional untuk UMKM, dengan dukungan banyak cabang |
| **Versi** | 1.2.0, 25 November 2026 (menggantikan 1.1.2) |
| **Status** | Draf, selaras dengan `PRODUCT_BLUEPRINT.md` v0.20 untuk keputusan P0. Perubahan alur produk belum diimplementasi. |
| **Platform** | Android, ponsel dan tablet. Hanya Android yang diuji; iOS bukan target pengujian periode ini. [asumsi] |
| **Teknologi** | Flutter (client), Supabase: PostgreSQL, Auth, RLS, RPC. Edge Function direncanakan (`D-17`). |

### Peran dokumen ini

Dokumen ini adalah **satu-satunya dokumen produk**: apa yang dibangun, untuk siapa, dan mengapa. Detail operasional ada di dokumen lain.

| Dokumen | Isi |
|---|---|
| `PRD.md` (ini) | Tujuan, pengguna, role, kebutuhan fungsional dan non-fungsional, aturan bisnis, status |
| `PRODUCT_BLUEPRINT.md` | Kondisi saat ini, alur rinci, matriks role 46 baris, daftar celah dan bug, keputusan (`D-xx`), paket kerja (`PK-xx`), batas pengerjaan |
| `ARCHITECTURE.md` | Arsitektur aplikasi, tenant dan cabang, keamanan, data flow |
| `ROADMAP.md` | Milestone dan urutan implementasi |
| `DATABASE.md`, `QUALITY.md` | Supabase, migration, backup; gate kualitas dan aturan klaim |

**Aturan konflik:** bila PRD dan blueprint bertentangan, blueprint berlaku sampai Product Owner (PO) merevisi PRD. PRD merujuk ID blueprint dan tidak menyalin detailnya.

## 2. Ringkasan

Etoong menghubungkan penjualan, produk, stok, karyawan, absensi, register, shift, kas, dan laporan dalam satu sistem. Satu kejadian operasional dicatat sekali dan dipakai oleh semua modul. Etoong bukan hanya aplikasi kasir: tujuannya menjadi pusat kendali operasional usaha kecil.

Alur inti harian: **masuk dengan nama + PIN → Buka Kasir → jual → catat pengeluaran → Tutup Kasir dengan laporan dan cetak → besok diulang.** Data tiap cabang terisolasi penuh. Angka uang, harga, pajak, dan stok ditentukan server. Setiap orang bertindak atas nama dirinya sendiri, dan hak aksesnya ditegakkan di server.

**Prinsip produk**

1. Satu kejadian operasional menghasilkan data yang dipakai modul lain.
2. Harga, pajak, stok, izin, dan hasil keuangan final ditentukan server.
3. Buku besar stok dan keuangan bersifat append-only.
4. Cakupan organisasi dan cabang wajib ada di setiap batas akses.
5. Percobaan ulang tidak boleh membuat transaksi atau entri ganda.
6. Aktor, waktu, sumber, dan alasan perubahan dapat ditelusuri.
7. Hanya fitur yang punya kontrak sinkronisasi yang boleh diklaim offline.

## 3. Tujuan, metrik keberhasilan, dan non-tujuan

### 3.1 Tujuan

1. **Satu alur dari daftar sampai tutup kasir** yang bisa dijalankan pemilik usaha tanpa bantuan teknis.
2. **Isolasi data multi-cabang** yang tidak pernah bocor, termasuk antar cabang milik pemilik yang sama.
3. **Akuntabilitas per orang.** Transaksi, void, pengeluaran, dan tutup kasir tercatat atas nama pelakunya. Karyawan masuk cepat lewat nama + PIN tanpa perlu email.
4. **Kontrol kas.** Buka kasir, kas masuk dan keluar, pengeluaran bersumber dana, tutup kasir dengan selisih, dan laporan yang bisa dicetak.
5. **Operasional lengkap:** produk, stok, pembelian, opname, absensi, dan laporan.
6. **Role yang nyata.** Setiap hak dijaga server, bukan hanya disembunyikan di layar.
7. **Pengalaman sama baiknya di ponsel dan tablet.**
8. **Jujur.** Hanya fitur yang berfungsi dari ujung ke ujung yang ditampilkan.

### 3.2 Metrik keberhasilan [usul, menunggu PO]

| # | Metrik | Target | Cara ukur |
|---|---|---|---|
| M1 | Pemilik baru dari mulai daftar sampai transaksi pertama | 15 menit atau kurang, tanpa bantuan | UAT dengan minimal 3 pemilik |
| M2 | Akurasi kas | Setiap shift tertutup punya selisih tercatat, dengan alasan bila tidak nol; rekonsiliasi ledger seimbang di semua shift uji | Test database dan UAT |
| M3 | Isolasi data | 0 kebocoran lintas cabang atau organisasi | Test otomatis dan uji hosted |
| M4 | Tutup kasir | Laporan tampil dan tercetak dalam 3 ketukan dari tombol Tutup; cetak ulang identik | UAT |
| M5 | Ketepatan role | 100% baris matriks role lulus uji: yang tidak berhak ditolak server | Test database per baris matriks |
| M6 | Ganti pengguna | Pilih nama sampai sesi siap, 3 detik atau kurang pada jaringan seluler biasa | Spike `PK-06s`, lalu UAT |
| M7 | Keandalan transaksi | 0 transaksi ganda pada uji retry dan idempotensi | Test database |

### 3.3 Non-tujuan (periode ini)

- Offline cash POS (M4) dan offline lanjutan (M5) sebelum UAT lulus.
- Integrasi marketplace (GrabFood, GoFood, dan sejenisnya).
- Loyalty dan CRM penuh, payroll, akuntansi lengkap, billing atau langganan.
- Verifikasi akun lewat WhatsApp OTP dan masuk dengan Google.
- Multi-bahasa. Etoong berbahasa Indonesia.
- Biaya layanan (service charge).
- Menyasar minimarket, swalayan, atau supermarket. [PO]

Daftar lengkap fitur beserta kelas prioritas: Blueprint bagian 7.

## 4. Pengguna dan jenis usaha

### 4.1 Pengguna

| Pengguna | Siapa | Kebutuhan utama |
|---|---|---|
| **Pemilik** | Pemilik warung, kafe, bengkel, toko, atau usaha jasa. Satu atau banyak cabang. Bukan orang teknis. | Tahu omzet dan kas, mengendalikan orang dan akses, tidak khawatir uang bocor |
| **Manajer** | Orang kepercayaan pemilik | Menjalankan operasional harian dan melihat laporan |
| **Kasir** | Penjaga kasir | Menjual cepat, buka dan tutup kasir tanpa salah hitung |
| **Gudang** | Petugas stok | Mencatat pembelian, penerimaan, koreksi, dan opname |
| **Staf** | Pegawai umum | Absen dan membantu menghitung stok |

### 4.2 Jenis usaha

Sasaran: **Kuliner** (restoran, kafe, warung makan, warung minuman, toko kue, katering), **Retail** (toko kelontong, toko makanan kemasan, toko obat, kosmetik, pakaian, elektronik, lainnya), **Jasa** (bengkel dan otomotif, salon dan barbershop, laundry, lainnya), dan **Lainnya**. Daftar kode dan template awal per kelompok: Blueprint Lampiran D (`D-06`).

Etoong menyasar UMKM, misalnya kedai kopi (coffee shop), warung makan, toko baju, toko buku, dan toko pizza. Swalayan, minimarket, dan supermarket bukan sasaran. [PO, 13 November] Daftar final jenis usaha sudah dikunci dan dipasang di PK-05: 21 kode dalam empat kelompok (`business_types`), terpasang lokal 20 November 2026 dan belum di-push ke hosted.

Jenis usaha menentukan data awal (kategori produk dan kategori pengeluaran, default stok dan produk jasa), bukan percabangan fitur.

## 5. Role dan hak akses

Label di layar: **Pemilik, Manajer, Kasir, Gudang, Staf**. Satu orang punya satu role per toko. Tidak ada role kustom; matriks bersifat global dan berubah hanya lewat migration.

| Kemampuan | Pemilik | Manajer | Kasir | Gudang | Staf |
|---|:-:|:-:|:-:|:-:|:-:|
| Jual di POS, simpan pesanan, beri diskon | ✔ | ✔ | ✔ | — | — |
| Void transaksi (alasan + PIN) | ✔ | ✔ | — | — | — |
| Buka dan tutup shift sendiri, kas masuk dan keluar | ✔ | ✔ | ✔ | — | — |
| Tutup paksa shift orang lain | ✔ | ✔ | — | — | — |
| Catat pengeluaran | ✔ | ✔ | ✔ | — | — |
| Rekap Kas, hapus pengeluaran hari ini, kategori pengeluaran | ✔ | ✔ | — | — | — |
| Riwayat transaksi | semua | semua | miliknya, hari ini | — | — |
| Lihat katalog produk | ✔ | ✔ | ✔ | ✔ | ✔ |
| Kelola produk dan kategori | ✔ | ✔ | — | ✔ | — |
| Ubah harga jual | ✔ | ✔ | — | — | — |
| Koreksi stok, pembelian, terima barang | ✔ | ✔ | — | ✔ | — |
| Opname: hitung | ✔ | ✔ | — | ✔ | ✔ |
| Opname: review | ✔ | ✔ | — | ✔ | — |
| Opname: setujui, posting, pengecualian | ✔ | ✔ | — | — | — |
| Laporan, ekspor, angka penjualan di Dashboard | ✔ | ✔ | ringkasan shift sendiri | stok rendah | — |
| Absen (Clock In/Out) | ✔ | ✔ | ✔ | ✔ | ✔ |
| Kelola absensi dan reset PIN Kasir, Gudang, Staf | ✔ | ✔ | — | — | — |
| Tambah karyawan, ubah role, nonaktifkan; [PO, 25 November 2026] PIN awal opsional, bawaan 123456. Belum diimplementasi; dikerjakan di H1. | semua role | hanya Kasir, Gudang, Staf | — | — | — |
| Kelola sambungan perangkat, cabut perangkat, ubah email atau kata sandi | ✔ | — | — | — | — |
| Pengaturan toko, pajak, metode bayar, durasi kunci otomatis, register | ✔ | lihat register | — | — | — |
| Printer dan format struk (pengaturan perangkat) | ✔ | ✔ | ✔ | — | — |
| Buat dan nonaktifkan cabang | ✔ | — | — | — | — |

Matriks rinci per fitur (46 baris, termasuk status penegakan saat ini): Blueprint bagian 3.4.

**Prinsip**

1. Gate di layar untuk kenyamanan, gate di server untuk kebenaran. Keduanya wajib.
2. Default tolak.
3. Tindakan sensitif meminta PIN ulang: tutup kasir, void, tutup paksa shift orang lain, reset PIN.
4. Aksi Pemilik yang paling sensitif (cabut perangkat, ubah email atau kata sandi, reset PIN Pemilik) meminta kata sandi akun. Syarat kata sandi untuk menyambungkan perangkat mengikuti Blueprint `D-17` butir 1.

## 6. Model bisnis dan isolasi data

- **Model data saat ini:** `organization` adalah satu usaha (tenant). `store` adalah cabang fisik milik organisasi. `register` adalah titik kasir di satu cabang. `cash_shift` adalah sesi kasir pada satu register. Karyawan mendapat penugasan per cabang; perangkat terdaftar terhubung ke cabangnya.
- Setiap data bisnis membawa batas organisasi atau cabang, dan batas itu ditegakkan RLS di database. Cabang atau organisasi lain tidak pernah terbaca atau termutasi, termasuk antar cabang milik pemilik yang sama.
- Cabang aktif pengguna (`profiles.store_id`) hanyalah penunjuk, bukan bukti otorisasi.
- [PO, 25 November 2026] Kasir boleh ditugaskan di beberapa cabang dengan PIN yang sama (D15; Blueprint `D-08`). Belum diimplementasi; dikerjakan di H6a. Server sekarang masih membatasi Kasir ke satu cabang. Pemilik dapat melihat laporan semua cabang.
- Admin tingkat organisasi (peran tersembunyi, tanpa UI) diperlakukan setara Pemilik di semua cabang dan harus diaudit (`D-09`).

## 7. Alur utama

Rincian langkah demi langkah ada di Blueprint bagian 4.

| # | Alur | Ringkasan | Blueprint |
|---|---|---|---|
| 1 | Daftar sampai Dashboard (Pemilik) | Daftar dan verifikasi email, lalu Atur Toko. [PO, 25 November 2026] Persiapan sistem membuat entri Pemilik dengan PIN bawaan. Belum diimplementasi; dikerjakan di H1. [PO, 25 November 2026] Perangkat terhubung otomatis; aplikasi menutup sesi email dan membuka Pilih Karyawan + PIN. Diimplementasi lokal (H2), belum di-deploy. | A-01 |
| 2 | Tambah karyawan | Pemilik: Pengaturan → Karyawan → nama, role, cabang. Tanpa email. [PO, 25 November 2026] PIN awal opsional; hanya reset yang memaksa pengguna mengganti PIN. Belum diimplementasi; dikerjakan di H1. | A-02 |
| 3 | Masuk sehari-hari | Pilih nama dan masukkan PIN. [PO, 25 November 2026] Pemilik masuk ke dashboard dengan tombol ke POS. Kasir langsung ke POS. Belum diimplementasi; dikerjakan di L1. | A-03 |
| 4 | Hari kasir | Buka Kasir → jual → pengeluaran → Tutup Kasir (PIN, hitung uang, laporan, cetak). Pergantian pengguna mengikuti FR-04. | A-04 |
| 5 | Stok dan pembelian | Produk → pembelian → terima barang → mutasi stok → opname | A-05 |
| 6 | Laporan dan Rekap Kas | Rekap harian dan laporan periode, PDF dan Excel | A-06 |
| 7 | Multi-cabang | Buat cabang, ganti cabang aktif, laporan semua cabang | A-07 |

**Alur 1 dan 3 (identitas)**

- [PO, 25 November 2026] Setelah setup atau Masuk, perangkat terhubung sesuai syarat K3 di Blueprint `D-17`. Aplikasi menutup sesi email lalu membuka Pilih Karyawan + PIN (K4). Diimplementasi lokal (H2), belum di-deploy.
- [PO, 25 November 2026] Hanya PIN pengguna aktif yang membuka layar terkunci. Bila pengguna tidak hadir, ikuti K5 di Blueprint A-03 butir 6. Belum diimplementasi; dikerjakan di H3.

**Alur 4 (kasir)**

```text
[Gate "Sudah siap menerima pesanan?"] -> Buka Kasir (register, modal awal)
  -> Jual (keranjang -> diskon -> Tunai / EDC / Transfer -> struk)
       |- Simpan pesanan, bayar nanti
       |- Pengeluaran (Uang laci / Bukan laci)  |- Kas masuk / keluar
       |- Void (Pemilik / Manajer, alasan + PIN)
  -> Tutup: PIN -> hitung uang fisik + alasan selisih -> konfirmasi
        -> Laporan Tutup Kasir (cetak laporan, cetak barang/jasa terjual)
         -> Tutup Kasir final -> cetak
```

## 8. Kebutuhan fungsional

Status per kebutuhan: **Ada** (sudah di kode), **Sebagian**, **Paket PK-xx** (rujukan paket lama di Blueprint bagian 9), **Kelas 2**, **Kelas 3**, **Kelas 4** (Blueprint bagian 7). Rencana aktif ada di `PLAN_ALUR_PRODUK.md`. Status `device tested` dan `UAT passed` belum tercapai untuk modul mana pun.

### FR-01. Akun, Atur Toko, dan jenis usaha

- Daftar dengan nama lengkap, email, sandi (minimal 8 karakter) dan konfirmasi sandi, serta persetujuan ketentuan. Verifikasi lewat tautan email, masuk dengan email dan sandi, lupa dan reset sandi. Tanpa OTP WhatsApp dan tanpa Google (`D-01`). **Ada.**
- Hanya Pemilik yang memakai email dan kata sandi untuk daftar, Masuk, dan pemulihan. Sehari-hari Pemilik juga masuk lewat nama + PIN. Alur sambungan perangkat mengikuti Blueprint A-01.
- **Atur Toko 1/2 Informasi Usaha:** nama pemilik usaha (diisi dari nama lengkap), nama usaha (wajib), jenis usaha (daftar berpencarian), lokasi usaha (pilih provinsi dan kota seperti Majoo; PO 13 November). "Lama beroperasi" belum diputuskan. **2/2:** isi belum diputuskan; rekomendasi Pengaturan awal (kelola stok, pajak, ringkasan template, `D-03`). Berikutnya Persiapan sistem; alur setelahnya mengikuti Blueprint A-01. **Sebagian** (dua layar terpisah, jenis usaha hanya label) → **Paket PK-05.**
- Template awal menurut kelompok jenis usaha: kategori produk dan kategori pengeluaran. Dibuat sekali, tidak menimpa data yang ada. **Paket PK-05.**
- Onboarding dapat dilanjutkan di perangkat lain karena statusnya tersimpan di server. **Ada.**

### FR-02. Karyawan, PIN, dan perangkat terdaftar

- Pemilik menambah karyawan tanpa email di Pengaturan → Karyawan. [PO, 25 November 2026] PIN awal 6 digit opsional, bawaan 123456. PIN bawaan atau PIN awal yang diketik Pemilik tidak memaksa pengguna mengganti PIN. Reset mengembalikan PIN ke 123456; pengguna harus mengganti PIN saat masuk berikutnya. Aturan PIN lemah, pengingat, dan penanda log ada di Blueprint `D-13`. Belum diimplementasi; dikerjakan di H1.
- Manajer boleh menambah dan mengubah Kasir, Gudang, dan Staf. Manajer tidak boleh menambah, mengubah, atau menonaktifkan Manajer lain maupun Pemilik, dan tidak boleh menetapkan role Manajer atau Pemilik; server menolaknya (`D-08`, PO 13 November). **Paket PK-04 dan PK-06b.**
- [PO, 25 November 2026] Perangkat terhubung otomatis setelah setup atau Masuk sesuai Blueprint `D-17` (K3/K14). Diimplementasi lokal (H2), belum di-deploy. [PO, 25 November 2026] Outlet lain dapat memakai kode pasang. Belum diimplementasi; dikerjakan di H5. Cabut perangkat tetap hanya untuk Pemilik dengan kata sandi. Jumlah perangkat tidak dibatasi; token terbatas berlaku sampai dicabut.
- Masuk: pilih nama + PIN 6 digit. Role dan izin terbaca otomatis. Satu sesi aktif per perangkat. [PO, 25 November 2026] Pemilik tampil di daftar PIN cabang secara default dan bisa mematikan "Tampilkan saya di kasir". Belum diimplementasi; dikerjakan di H1. Pergantian pengguna mengikuti Blueprint A-03 butir 6.
- Kunci otomatis memakai waktu diam 5 menit secara default, diatur Pemilik (1, 2, 5, 10, 15 menit atau mati); layar dibuka dengan PIN pengguna aktif dan keranjang tidak hilang. Penanganan pengguna yang tidak hadir mengikuti K5 di Blueprint A-03. Untuk kondisi offline, lihat bagian 10 butir 5.
- Kebijakan PIN: hash di server, 5 salah berturut-turut mengunci 15 menit, step-up untuk tutup kasir, void, tutup paksa, dan reset PIN; reset oleh Pemilik atau, untuk Kasir/Gudang/Staf, oleh Manajer (`D-13`). **Paket PK-06a.** Fase A selesai dan terverifikasi lokal (16 November 2026): PIN akun disimpan di `user_pins` dan PIN karyawan di `employees`, keduanya bcrypt tanpa grant klien; verifikasi mengembalikan `jsonb {ok, reason, remaining_attempts, locked_until}`; step-up memakai bukti sekali pakai 60 detik; absensi memakai `employee_clock_in/out(p_employee_id, p_pin)`. Fase B selesai 16 November 2026: `db push` satu migration, verifikasi pasca-push read-only lulus, dan smoke tulis hosted lulus (Phase 4/5 29/29, konkurensi 9/9).
- PIN baru harus 6 digit angka. Pada PK-06a, PIN karyawan lama 4–6 digit masih dapat diverifikasi dan ditandai wajib ganti. Pemulihan PIN sendiri (`recover_my_pin`) hanya tersedia bila sesi baru saja dibuat dengan kata sandi (klaim `amr` metode `password`, maksimal 15 menit).
- Menonaktifkan karyawan mencabut sesi aktifnya. **Paket PK-06b.**
- Satu daftar orang dan satu PIN untuk masuk dan untuk absen (`D-05`). **Paket PK-06b.**
- Syarat teknis: spike `PK-06s` harus lulus sebelum PK-06b dimulai; bila gagal, cadangannya karyawan dengan email.
- **Sekarang:** lihat Blueprint A-02 dan A-03 untuk perilaku kode PK-06b dan PK-06c.

### FR-03. POS dan penjualan

- Katalog grid atau list dengan pencarian dan filter kategori; keranjang; diskon nominal per tiket; pajak satu tarif (eksklusif); bebas pajak dengan alasan wajib. **Ada.**
- Pembayaran: **Tunai** (uang diterima, kembalian otomatis), **EDC**, **Transfer**. **Ada.**
- Saved Order (pesanan tersimpan bernama meja atau pelanggan) dengan penyimpanan lokal dan sinkronisasi ulang. **Ada.**
- Struk: cetak thermal Bluetooth 58 mm atau 80 mm, atau PDF lewat printer sistem; cetak ulang; tiga jenis (pembayaran, tagihan, tiket dapur). **Ada.**
- Void penuh oleh Pemilik atau Manajer dengan alasan dan PIN; stok dikembalikan. Tombol Batalkan disembunyikan untuk yang tidak berhak. **Ada**, penyembunyian dan PIN di **Paket PK-02/PK-04.**
- Checkout wajib memakai register dan shift terbuka milik kasir yang menjual; percobaan ulang tidak menggandakan transaksi. **Ada.**
- Gate "Sudah siap menerima pesanan? Buka Kasir" di POS saat belum ada shift. **Paket PK-02.**
- Ditunda: diskon persen dan per item, jenis order, struk digital, refund, QRIS, pelanggan (**Kelas 2**); varian, modifier, meja, promo (**Kelas 3**).

### FR-04. Shift dan Tutup Kasir

- Buka Kasir: pilih register, modal awal (boleh 0), catatan. Satu shift terbuka per register. [PO, 25 November 2026] D2: satu shift terbuka per orang di seluruh usaha. **Ada.**
- Kas masuk dan kas keluar manual dengan alasan wajib. **Ada.**
- Pengeluaran bersumber dana: semua sumber wajib shift terbuka; **uang laci** mengurangi kas laci; **bukan laci** tidak. Catatan sumber dana opsional maksimal 100 karakter. Penjualan tunai tidak dikurangi. **PK-01 terverifikasi lokal.**
- Layar Shift menampilkan angka dari server: penjualan, kas masuk dan keluar, uang seharusnya di laci. **PK-01 terverifikasi lokal.**
- Koreksi setelah tutup: void atas transaksi dari shift yang sudah tutup dibukukan ke shift terbuka milik pelaku, lalu shift terbuka di register yang sama, lalu shift terakhir sebagai catatan terpisah "koreksi setelah tutup". Snapshot shift tutup tidak pernah berubah. **Paket PK-01.**
- Tutup Kasir: PIN → hitung uang fisik dan alasan selisih → konfirmasi → **pratinjau Laporan Tutup Kasir** (centang cetak laporan dan cetak barang/jasa terjual) → Tutup Kasir final → cetak. Shift baru berstatus tutup setelah tombol final. **Paket PK-02.**
- [PO, 25 November 2026] Keluar Kasir mewajibkan tutup shift sendiri di laci perangkat ini (K17). Setelah laporan dan cetak, kembali ke Pilih Karyawan + PIN tanpa serah terima. Modal awal berikutnya tetap Rp0 dan diisi sendiri. Kunci layar untuk istirahat tidak menutup shift. Pemilik bertoken dapat memilih **Lepaskan perangkat ini** dengan kata sandi setelah memenuhi aturan K17. Lihat Blueprint A-03.
- Isi Laporan Tutup Kasir: modal awal; pendapatan per metode bayar; pengeluaran per sumber dana beserta rincian; barang dan jasa terjual; kas seharusnya, kas dihitung, selisih; pesanan tersimpan yang belum dibayar sebagai peringatan tanpa memblokir. Dibekukan saat tutup agar cetak ulang identik. **Paket PK-02.**
- Tutup paksa shift orang lain oleh Pemilik atau Manajer dengan alasan dan PIN. **Ada** (PIN di PK-06a/PK-02).

### FR-05. Rekap Kas dan pengeluaran

- Catat pengeluaran: nominal, kategori, catatan, sumber dana, dan catatan sumber dana opsional. Semua sumber wajib shift terbuka. Pengeluaran tidak dapat diubah; hanya yang tercatat hari ini yang dapat dihapus. Kategori pengeluaran awal dari template jenis usaha. **PK-01 terverifikasi lokal** (izin terperinci di **PK-04**).
- Rekap Kas harian hanya memuat pencatatan dan riwayat pengeluaran. Pendapatan, transaksi, pengeluaran per sumber, **sisa kas tunai hari ini** = penjualan tunai − pengeluaran dari laci (di luar modal awal), dan **hasil operasional** = penjualan bersih − semua pengeluaran berada di Laporan. Filter register/shift memuat pengeluaran yang tercatat pada dimensi itu. **PK-01 terverifikasi lokal.**

### FR-06. Produk, kategori, dan stok

- Katalog: nama, kategori, SKU, barcode, satuan, harga beli, harga jual, produk jasa, aktif, lacak stok, stok minimum, stok awal atau koreksi. **Ada.**
- Kategori produk per organisasi dengan layar kelola (ubah nama, nonaktifkan). **Sebagian** (layar belum ada) → **Paket PK-08.**
- Nonaktifkan sebagai default; hapus permanen hanya bila produk belum pernah dipakai di transaksi, mutasi stok, atau pembelian. **Paket PK-08** (`D-12`).
- Mengubah harga jual butuh izin tersendiri. **Paket PK-04.**
- Mutasi stok dan koreksi stok dengan alasan. **Ada.** Alasan terstruktur (Rusak, Hilang, Kedaluwarsa, Lainnya), Stok Terbuang, dan mutasi antar cabang: **Kelas 2.**
- Ditunda: scan barcode (Bluetooth atau kamera), import produk, foto produk, konversi satuan (**Kelas 2/3**); varian produk (**Kelas 3**).

### FR-07. Pembelian dan penerimaan barang

- Supplier, faktur pembelian (draft, ubah, batalkan), penerimaan barang penuh atau sebagian, pembalikan penerimaan; stok masuk lewat ledger stok. **Ada.**

### FR-08. Stok opname

- Sesi opname: buat, mulai, hitung, ajukan (dengan pengecualian bila ada yang belum dihitung), review, hitung ulang, tolak, setujui, posting. Alasan selisih wajib. **Ada.**
- Perbaikan sebelum UAT: tulis hanya lewat RPC (`S-02`, **PK-03**); filter status yang benar (`P-12`, **PK-07**).
- Opname per kategori dan pemisahan pembuat dengan penyetuju: **Kelas 2.**

### FR-09. Absensi

- Layar: pilih karyawan, PIN pad, Clock In/Clock Out, rekap harian, daftar kehadiran. Satu catatan per hari (zona Asia/Jakarta). PIN diverifikasi dan dikunci di server. **Sebagian** → **Paket PK-06a/PK-06b.**
- Penugasan karyawan ke cabang. **Ada.**
- Masuk dan pulang wajib di perangkat yang sama: **Kelas 2.** Foto dan lokasi saat absen: **Kelas 3.**

### FR-10. Dashboard

| Role | Isi |
|---|---|
| Pemilik, Manajer | Penjualan bersih hari ini; jumlah transaksi; item terjual; rata-rata nilai transaksi; tren harian, mingguan, bulanan; 5 produk terlaris; peringatan stok minimum |
| Kasir | Ringkasan shift sendiri; tanpa omzet toko |
| Gudang | Stok rendah, opname berjalan, faktur belum diterima |
| Staf | Absensi |

Status: **Sebagian** (penjualan, transaksi, grafik, stok rendah, dan metode bayar sudah ada; produk terlaris dan rata-rata nilai transaksi baru di Laporan). Dashboard Kasir dan penegakan izin: **Paket PK-03/PK-04.**

### FR-11. Laporan dan ekspor

- Periode harian, mingguan, bulanan, dan kustom; dimensi cabang atau semua cabang, register, shift, dan metode bayar; kartu ringkasan; metode bayar; grafik; produk teratas; pengeluaran; rekonsiliasi ledger terhadap sumber. **Ada.**
- Ekspor PDF dan Excel (7 sheet) dengan angka yang sama dengan layar. **Ada.**
- Laporan laba rugi (HPP) dan tab Void, Kasir, Produk Terjual, Jenis Bayar yang lebih lengkap: **Kelas 2.**

### FR-12. Pengaturan

- Profil toko (nama, alamat, telepon, kelola stok); pajak satu tarif eksklusif; metode bayar dan info bank untuk struk; printer thermal dan format struk (lebar 58 atau 80 mm, header dan footer, pengaturan per perangkat); register (Pemilik kelola, Manajer lihat); perangkat terdaftar; durasi kunci otomatis; Karyawan.
- **Aturan:** setiap pengaturan yang tampil harus berfungsi. Yang masih dekoratif (pajak inklusif, biaya layanan dan kemasan, jenis order, QRIS, pengiriman, jam buka) disembunyikan sampai berfungsi (`D-10`, **PK-07**).

### FR-13. Multi-cabang dan organisasi

- Pemilik membuat cabang (nama, alamat, telepon, jenis usaha, kelola stok) dan menonaktifkannya; ganti cabang aktif; laporan semua cabang. **Ada.**
- Nama organisasi mengikuti nama usaha setelah onboarding (`P-03`, **PK-05**). Pengguna yang punya akses ke beberapa cabang dapat berganti cabang (`P-22`, **PK-04**).
- Layar organisasi tidak direncanakan periode ini.

### FR-14. Audit

- Aksi penting dicatat dengan pelaku, waktu, dan alasan: anggota, void, penerimaan barang, opname, shift, kas masuk dan keluar, cabang, register. **Ada** (di database).
- Ditambah: harga produk, pengaturan toko dan pajak, supplier, operasi karyawan dan perangkat, pengeluaran. **Paket PK-04.**
- Layar untuk membaca audit belum direncanakan.

## 9. Aturan bisnis

1. **Angka penjualan.** Penjualan bersih = subtotal − diskon transaksi (tanpa pajak). Pajak = total tagihan − penjualan bersih (tidak negatif). Penerimaan bruto = total tagihan. Hasil operasional = penjualan bersih − semua pengeluaran.
2. **Pajak.** Satu tarif, eksklusif; perhitungan final oleh server. Bebas pajak butuh alasan. Mode pajak lain: Kelas 2.
3. **Kas laci.** Kas seharusnya satu shift = modal awal + penjualan tunai + kas masuk − kas keluar (termasuk kas keluar otomatis dari pengeluaran laci) − pembatalan tunai dari shift sebelumnya yang dibukukan ke shift ini. Pembayaran EDC dan Transfer tidak pernah menambah kas laci. Rekap Kas harian dan kas satu shift berbeda cakupan dan ditampilkan dengan label yang jelas.
4. **Shift.** Satu shift terbuka per register dan per kasir. Kasir hanya menjual di shift miliknya. Snapshot shift yang sudah tutup tidak pernah berubah; yang terlewat dibukukan sebagai koreksi pada shift terbuka atau shift terakhir.
5. **Void.** Penuh, bukan sebagian. Stok dikembalikan. Void atas transaksi dari shift yang sudah tutup mengikuti aturan koreksi setelah tutup (FR-04).
6. **Pengeluaran.** Tidak dapat diubah. Hanya pengeluaran hari berjalan yang dapat dihapus; penghapusan menulis entri pembalik.
7. **Ledger keuangan dan stok bersifat append-only.** Koreksi dilakukan dengan entri pembalik. Entri tidak pernah diubah atau dihapus.
8. **Idempotensi.** Percobaan ulang checkout, buka atau tutup shift, kas masuk atau keluar, dan penerimaan barang tidak menggandakan data.
9. **Server menentukan** harga, pajak, stok, izin, dan angka final keuangan. Client hanya menampilkan.
10. **Waktu dan mata uang.** Batas hari memakai zona Asia/Jakarta. Rupiah bilangan bulat.
11. **Penugasan Kasir.** Lihat bagian 6 dan Blueprint `D-08`.
12. **Izin.** Global per role, tanpa role kustom. Mengubah izin = migration baru dan harus selaras di matriks Blueprint, seed database, client, dan test.
13. **PIN.** Lihat FR-02 dan `D-13`.

## 10. Kebutuhan non-fungsional

Butir berlabel [usul] menunggu persetujuan PO. Angka kinerja harus **diukur** di perangkat acuan yang ditetapkan PO, bukan diasumsikan.

1. **Responsif.** Ponsel portrait memakai drawer. Tablet landscape memakai rail dan panel keranjang berdampingan. Layar yang berubah lolos uji layout pada text scale 1.0, 1.5, dan 2.0. Tidak ada bottom navigation.
2. **Kinerja.** [usul] Pencarian produk dan hitung keranjang di bawah 100 ms dari data di perangkat. Struk mulai dikirim ke printer Bluetooth dalam 2 detik setelah pembayaran selesai (kecepatan cetak printer tidak dihitung).
3. **Keamanan.**
   - Kata sandi di-hash oleh Supabase Auth.
   - PIN di-hash bcrypt di server. Kunci percobaan dihitung server: 5 kali salah, terkunci 15 menit (`D-13`).
   - Perangkat hanya menyimpan token perangkat (hash di server, dapat dicabut) dan satu sesi aktif. Sesi karyawan dibuat server setelah PIN benar (`D-17`). Sesi Owner tidak disimpan di perangkat bersama.
   - RLS ketat di setiap tabel. Harga, pajak, stok, izin, dan angka uang ditentukan server.
   - Celah `S-01` sampai `S-04` ditutup sebelum ada karyawan nyata (PK-03).
4. **Isolasi data.** Data organisasi atau cabang lain tidak pernah terbaca atau termutasi. Diuji ulang di setiap paket yang menambah tabel atau RPC.
5. **Offline.** Sesuai fase di bagian 13: Saved Order sudah offline. Penjualan tunai offline di PK-09 (M4), setelah UAT. EDC dan Transfer tetap membutuhkan koneksi. Saat offline, hitung waktu diam untuk kunci otomatis berhenti, jadi aplikasi tidak terkunci dan keluar sendiri; pergantian pengguna dan buka kunci butuh koneksi sampai verifikasi PIN lokal hadir di PK-09. [PO, 13 November]
6. **Audit.** Aksi sensitif mencatat aktor, waktu, sumber, dan alasan (FR-14).
7. **Bahasa dan mata uang.** Bahasa Indonesia. Rupiah bilangan bulat. Batas hari memakai zona Asia/Jakarta.
8. **Pemulihan.** Sebelum migration ke hosted: backup, preflight, dry-run, lalu approval eksplisit (`QUALITY.md`, Blueprint bagian 10).

## 11. Model data konseptual

Nama tabel mengikuti migration. Skema lengkap ada di `DATABASE.md`. Tabel berstatus *Rencana* belum ada di database.

| Entitas | Isi | Status |
|---|---|---|
| `organizations` | Usaha (tenant) | Ada |
| `organization_members` | Anggota organisasi dan role tingkat organisasi | Ada |
| `stores` | Cabang fisik; pengaturan toko, pajak, dan stok | Ada |
| `store_members` | Anggota cabang dan role | Ada |
| `store_role_permissions` | Izin per role (global, 26 izin) | Ada |
| `profiles` | Profil pengguna dan penunjuk cabang aktif (bukan bukti otorisasi) | Ada |
| `employees`, `employee_branch_assignments` | Karyawan, PIN (hash), penugasan cabang; kolom `user_id` ke akun login | Ada; `user_id` Rencana (PK-06b) |
| `registered_devices` | Perangkat terdaftar per toko, token perangkat (hash), terakhir dipakai, status cabut | Rencana (PK-06c) |
| `business_types` | Jenis usaha dan template | Rencana (PK-05) |
| `registers`, `cash_shifts`, `cash_shift_movements` | Register, shift, kas masuk dan keluar | Ada |
| `transactions`, `transaction_items` | Penjualan dan barisnya; metode Cash, EDC, Transfer | Ada |
| `saved_orders`, `saved_order_sync_operations` | Pesanan tersimpan (offline) dan antrean sinkronisasi | Ada |
| `products`, `product_categories` | Produk (SKU, barcode, harga, stok) dan kategori per organisasi | Ada |
| `stock_movements` | Buku besar stok, append-only | Ada |
| `suppliers`, `purchase_invoices`, `purchase_invoice_items`, `goods_receipts`, `goods_receipt_items` | Pembelian dan penerimaan barang | Ada |
| `stock_opname_sessions`, `stock_opname_items` | Sesi dan baris opname | Ada |
| `daily_expenses`, `expense_categories` | Pengeluaran dan kategorinya | Ada; kolom sumber dana Rencana (PK-01) |
| `financial_ledger_entries` | Buku besar keuangan, append-only | Ada |
| `attendance_records` | Absensi masuk dan keluar | Ada |
| `store_activity_log` | Jejak audit | Ada |
| `rpc_idempotency` | Kunci idempotensi RPC | Ada |
## 12. Status implementasi

Status per 13 November 2026, dari pembacaan source dan laporan push M2C/M3. Daftar rinci per fitur ada di Blueprint bagian 5 (F-01 sampai F-25).

### Sudah tersedia

- Daftar, masuk, verifikasi email, reset sandi, dan onboarding usaha (jenis usaha masih berupa label, `P-01`).
- Organisasi, banyak cabang, keanggotaan, RBAC 26 izin, dan ganti cabang.
- POS online: harga, pajak, stok, dan checkout ditentukan server. Pembayaran Cash, EDC, dan Transfer.
- Saved Order local-first (Drift): antrean durable, retry, konflik, tombstone.
- Produk, pembelian, penerimaan barang, buku besar stok, dan stok opname online (hitung, ajukan, review, setujui, posting).
- Kategori produk per organisasi, dengan filter POS dan tab katalog dinamis.
- Register dan shift kasir v2; kelola register untuk Owner.
- Rekap Kas harian: pencatatan dan riwayat pengeluaran saja. Ringkasan pendapatan, transaksi, sisa kas tunai, dan hasil operasional berada di Laporan dan membaca buku besar keuangan.
- Karyawan dan absensi: penugasan cabang, masuk dan pulang, rekap harian.
- Laporan cabang aktif atau semua cabang, ekspor PDF dan Excel (7 sheet).
- Database hosted `Etoong Dev` berisi 22 migration; M2C dan M3 sudah di-push dan lolos uji tulis terbatas di toko uji.

### Belum lengkap atau belum ada

- Celah keamanan `S-01` sampai `S-04` dan 4 izin yang belum ditegakkan server (`pos.discount`, `products.price.edit`, `store.tax`, `attendance.report`).
- Shift: layar hanya menampilkan modal awal (`P-08`); tidak ada PIN tutup kasir dan laporan tutup kasir (`P-09`); pengeluaran belum punya sumber dana laci.
- PIN masih di tabel yang bisa dibaca anggota toko (`S-01`); karyawan masih harus berakun email (`P-04`); belum ada perangkat terdaftar.
- Wizard Atur Toko 2/2, jenis usaha yang berfungsi, dan template (PK-05).
- Layar kelola kategori dan soft delete produk (`P-16`, `P-23`).
- Pengaturan dekoratif yang belum berfungsi (`P-11`), "Ingat Saya" dan biometrik (`P-10`).
- Dashboard per role; dashboard Kasir belum ada.
- Penjualan tunai offline (PK-09).
- **Belum ada** uji di perangkat nyata dan UAT oleh Product Owner. Tidak ada modul yang berstatus `device tested`, `UAT passed`, atau `production ready`.

## 13. Fase dan rilis

| Fase | Isi | Syarat selesai |
|---|---|---|
| **A. Menuju UAT** | Riwayat PK-01 sampai PK-08 ada di Blueprint bagian 9; pekerjaan berikutnya mengikuti [PLAN_ALUR_PRODUK.md](PLAN_ALUR_PRODUK.md) | Gate lokal lulus per paket; hosted terverifikasi per paket dengan approval; real-device smoke dan UAT Owner, Manajer, Kasir, Gudang lulus |
| **B. Setelah UAT (kelas 2)** | Pelanggan sederhana, diskon persen dan per item, mode pajak, jenis order, struk digital, refund, laporan laba rugi, QRIS, stok terbuang terstruktur, ubah profil dan sandi, scan barcode lewat kamera, dan sejenisnya (Blueprint bagian 7) | Dipaketkan setelah UAT; urutan ditentukan PO |
| **C. Lanjutan (kelas 3)** | PK-09 (M4: penjualan tunai offline), varian dan modifier, promo, meja, piutang, loyalty, multi-printer, customer display, notifikasi push, kamera absensi, scanner barcode Bluetooth atau USB | Tidak dikerjakan sebelum UAT lulus |
| **Tidak dikerjakan (kelas 4)** | Integrasi kanal pesan-antar, payroll dan komisi, service charge, multi-bahasa, verifikasi WhatsApp OTP | Perlu revisi PRD |

Penomoran milestone `M2D` dan `M2E` untuk PK-01 dan PK-02 ditambahkan ke `ROADMAP.md` setelah PO menyetujui rencana paket.

## 14. Strategi pengujian

| Jenis | Cakupan | Status |
|---|---|---|
| Unit | Harga, diskon, pajak, kembalian, total shift | Ada; diperluas per paket |
| Integrasi database (PGlite) | Isolasi tenant, izin per RPC dan tabel, idempotensi, ledger, rekonsiliasi | Ada |
| Layout | Ponsel dan tablet, portrait dan landscape, text scale | Ada |
| Hosted | Uji tulis terbatas di toko uji, dengan approval | Ada; dijalankan per paket |
| Identitas | Spike `D-17` (9 kriteria), kunci percobaan, pencabutan perangkat dan karyawan, batas laju Auth per IP | Belum (PK-06s, PK-06b, PK-06c) |
| Perangkat keras | Printer thermal 58 mm dan 80 mm pada daftar HP dan tablet dari PO; PIN pad; kunci otomatis | Belum; bagian dari UAT |
| Sinkronisasi offline | Transaksi saat offline lalu terkirim otomatis | Menunggu PK-09 |
| UAT per role | Owner, Manajer, Kasir, Gudang menjalankan alur A-01 sampai A-07 | Belum |

Gate lokal wajib per paket: `flutter analyze`, `flutter test`, `npm --prefix supabase/tests run test:pglite`, `build:fresh`, `smoke:fresh`. Laporkan angka nyata.
## 15. Risiko dan asumsi

| # | Risiko atau asumsi | Dampak | Penanganan |
|---|---|---|---|
| R1 | Pola sesi per karyawan dari server (`D-17`) belum terbukti di Supabase | Rencana karyawan tanpa email berubah | Spike PK-06s sebelum PK-06b. Cadangan: pendekatan A (karyawan berakun email) |
| R2 | `S-01` sampai `S-04` terbuka: `pin_hash` terbaca, tabel absensi dan opname bisa ditulis langsung, data keuangan terbaca semua anggota | Tidak layak dipakai karyawan nyata | PK-03 sebelum paket lain; blokir UAT |
| R3 | Batas laju Auth Supabase dihitung per IP; banyak perangkat di satu jaringan toko berbagi IP | Masuk lewat PIN bisa tertahan | Diuji di spike; kunci percobaan dihitung server, bukan Auth |
| R4 | Kompatibilitas printer thermal beragam | Struk gagal cetak di perangkat tertentu | Uji di daftar perangkat dari PO saat UAT |
| R5 | Offline hanya untuk Saved Order | Toko tanpa internet tidak bisa menjual | Dinyatakan jelas ke pengguna; PK-09 setelah UAT. Kunci otomatis ditunda saat offline (PO 13 November) agar kasir tidak terkunci di luar sistem |
| R6 | Hanya Android yang diuji [asumsi] | iOS tidak terjamin | Di luar target periode ini |
| R7 | Database hosted yang ada adalah dev dan toko uji adalah Bengkel Yanto | Data uji bercampur bila dipakai produksi | Pisahkan lingkungan produksi sebelum rilis |
| R8 | Pengerjaan dibagi ke beberapa model AI | Paket keluar batas | Setiap prompt menyalin Batas paket (Blueprint bagian 10) |

## 16. Batas klaim

- Real-time berarti data sudah tersedia di server.
- Saved Order offline tidak berarti penjualan tunai offline tersedia.
- Uji lokal (PGlite) tidak membuktikan RLS, JWT, atau concurrency PostgreSQL hosted.
- Referensi desain berasal dari aplikasi **Majoo**. Etoong meniru alur dan praktik UX, bukan merek, aset, atau teks promosinya. Tidak ada klaim tentang Moka.
- Implementasi belum production ready sebelum verifikasi hosted, real-device smoke, dan UAT selesai.
- Status yang dipakai: `implemented`, `verified locally`, `deployed`, `device tested`, `production ready`.

## 17. Pertanyaan terbuka

Daftar lengkap dan diperbarui ada di Blueprint bagian 11. Pertanyaan 3 sampai 10 dan 16 sampai 20 sudah dijawab PO pada 13 November 2026. Yang masih terbuka:

1. **Atur Toko langkah 2/2** (`D-03`): isi layar kedua belum diputuskan (rekomendasi: pengaturan awal untuk stok, pajak, dan ringkasan template), dan apakah "Lama Beroperasi" dipakai. Harus dikunci sebelum PK-05.
2. **Referensi tambahan:** halaman Hak Akses per role dan layar input modal awal setelah tombol "Buka Kasir" belum ada acuannya. Matriks role memakai Blueprint bagian 3.4.

## Lampiran A. Perubahan dari versi 1.0 ke 1.1

Tabel ini mencatat riwayat v1.1. Untuk keputusan terbaru tentang masuk dan PIN, lihat FR-01, FR-02, dan Blueprint `D-13` serta `D-17`.

| Topik | v1.0 | v1.1 |
|---|---|---|
| Label role | Admin | **Manajer**. Pemetaan admin tingkat organisasi yang sudah ada di data: `D-09` |
| Role | 5 role: Owner, Admin, Kasir, Gudang, Staff | Pemilik, Manajer, Kasir, Gudang, Staf. Izin global, tanpa role kustom; matriks 46 baris ada di Blueprint bagian 3.4 |
| Masuk | Email/Google, lalu pilih toko, lalu nama dan PIN | Pemilik memakai email dan kata sandi untuk mendaftarkan perangkat. Masuk harian memakai nama + PIN (`D-17` pada v1.1). |
| Google OAuth, OTP | Google OAuth dan verifikasi OTP | Dihapus. Verifikasi email lewat tautan; tanpa OTP WhatsApp |
| PIN | Hash tersimpan; salah 5 kali terkunci | Hash bcrypt di server; kunci 15 menit dihitung server; PIN awal ditetapkan Pemilik dan wajib diganti saat pertama masuk (aturan v1.1). |
| Kunci otomatis | Durasi bisa diatur | Default 5 menit, pilihan 1, 2, 5, 10, 15 menit atau mati |
| Navigasi | Bottom navigation di ponsel | Drawer di ponsel, rail di tablet |
| Offline | Seluruh penjualan offline | Bertahap: Saved Order sudah ada; penjualan tunai offline di PK-09 setelah UAT |
| Pembayaran | Tunai, QRIS, Transfer, Debit/Kredit, E-Wallet | Tunai, EDC, Transfer. QRIS kelas 2 |
| Varian produk, foto, import | Termasuk | Varian kelas 3; foto dan import kelas 2 |
| Scan barcode | Kamera dan scanner Bluetooth | Ditunda: target pasar belum mencakup retail kemasan. Kamera kelas 2, scanner Bluetooth kelas 3 |
| Service charge | Termasuk | Kelas 4, tidak dikerjakan |
| Tutup kasir | Input uang aktual, selisih, struk rekap | Alur Majoo: PIN, konfirmasi, Laporan Tutup Kasir, cetak, lalu gate Buka Kasir (PK-02) |
| Pengeluaran | Kas keluar manual | Dua sumber dana: laci (mengurangi kas laci) dan di luar laci. Semua pengeluaran mengurangi hasil operasional |
| Koreksi pasca-tutup | Tidak diatur | Snapshot shift tutup tidak berubah; void sesudahnya dibukukan sebagai koreksi |
| Absensi | Modul terpisah | Satu daftar Karyawan dan satu PIN (`D-05`) |
| Kondisi implementasi | Tidak ada | Bagian 12, dengan daftar yang belum ada |
| Metrik, risiko, fase | Tidak ada | Bagian 3.2, 13, 15 |

## Lampiran B. Glosarium

| Istilah | Arti |
|---|---|
| Organisasi | Satu usaha (tenant) |
| Toko, cabang | Lokasi fisik milik organisasi |
| Register | Titik kasir milik suatu cabang |
| Shift | Sesi kasir pada satu register, dari Buka Kasir sampai Tutup Kasir |
| Kas laci | Uang tunai yang seharusnya ada di laci kas pada satu shift |
| Hasil operasional | Penjualan bersih dikurangi semua pengeluaran |
| Koreksi setelah tutup | Pembatalan atau penyesuaian yang terjadi sesudah shift ditutup, dibukukan di shift terbuka atau shift terakhir |
| Perangkat terdaftar | HP atau tablet yang terhubung ke cabang dan memegang token perangkat terbatas |
| Saved Order | Pesanan yang disimpan sementara; tersedia offline |
| Ledger | Buku besar stok atau keuangan, append-only |
| Opname | Penghitungan stok fisik dan penyesuaian ke sistem |
| UAT | User Acceptance Test oleh PO di perangkat nyata |
| PK, D, S, P, F | ID di Blueprint: paket kerja, keputusan, celah keamanan, celah alur, fitur |
| FR | ID kebutuhan fungsional di PRD ini |

## Riwayat revisi

| Versi | Tanggal | Perubahan |
|---|---|---|
| 1.0.0 | (sebelum 13 November 2026) | Draf awal, belum selaras dengan kode |
| 1.1.0 | 13 November 2026 | Ditulis ulang agar selaras dengan `PRODUCT_BLUEPRINT.md` v0.5; menjadi satu-satunya dokumen produk; `PRODUCT.md` dipangkas menjadi penunjuk. Rincian di Lampiran A |
| 1.1.1 | 13 November 2026 | Selaras dengan `PRODUCT_BLUEPRINT.md` v0.6: Manajer boleh kelola Kasir, Gudang, Staf; perangkat tanpa batas dan token berlaku sampai dicabut; kata sandi untuk aksi Pemilik sensitif disetujui; kunci otomatis berhenti saat offline; jenis usaha khusus UMKM; lokasi usaha seperti Majoo; pertanyaan terbuka dipersempit menjadi dua |
| 1.1.2 | 13 November 2026 | Selaras dengan `PRODUCT_BLUEPRINT.md` v0.7 dan `D-18`: Rekap Kas khusus pengeluaran; ringkasan keuangan berada di Laporan; semua pengeluaran wajib shift terbuka; aturan sumber dana, pemilihan shift, dan pengembalian kas saat hapus ditegaskan. |
| 1.2.0 | 25 November 2026 | P0 menyelaraskan keputusan masuk, PIN, perangkat, sesi kasir, dan penugasan Kasir dengan Blueprint v0.20. Tidak ada perubahan implementasi. |
