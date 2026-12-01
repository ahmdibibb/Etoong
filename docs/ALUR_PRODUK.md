# Alur Produk Etoong (draf untuk keputusan PO)

Dokumen ini menyusun keinginan PO menjadi alur yang bisa dikerjakan. Setiap bagian memisahkan tiga hal:

- **Sekarang:** perilaku aplikasi saat ini, dari kode dan `docs/PK06C_DESIGN.md`.
- **Target:** perilaku yang diinginkan.
- **Perubahan:** pekerjaan yang dibutuhkan, termasuk apakah butuh migration server.

Keputusan dan usulan dipisahkan di bagian 12. Revisi terbaru berlaku bila bertentangan dengan catatan lama.

Revisi 2: alur masuk disederhanakan mengikuti pola referensi (majoo): **daftar → setup usaha → pilih karyawan + PIN → aplikasi.** Tidak ada langkah "daftarkan perangkat" yang terlihat pengguna.

Revisi 3 (catatan PO, 24 November 2026):

| Butir | Keputusan PO | Bagian |
|---|---|---|
| D1 | Owner tetap ada dan tetap bisa berjualan, untuk UMKM yang Owner-nya ikut jaga kasir | 1, 2 |
| D12 | Opsi (a): perangkat yang dipakai Owner untuk Masuk selalu terhubung otomatis; Owner bisa mencabutnya | 3.3 |
| Nama perangkat | "Perangkat 1 · [nama usaha]" | 3.3 |
| D9 | PIN bawaan 123456 **tidak wajib diganti**; aturan PIN lemah hanya berlaku saat orang memilih PIN baru | 3.4 |
| Void | Boleh dengan PIN bawaan, asal alasan diisi | 3.4 |
| D16 | Pasang tablet di outlet baru memakai **kode pasang** (B2) | 4.1 |
| Modal awal | Opsional saat buka kasir, default 0 | 5.3 |
| Kepemilikan shift | Shift milik orang yang masuk dengan PIN (Bob → shift Bob, John → shift John) | 5.3 |
| D18 | **Opsi C:** kunci layar untuk istirahat (shift tetap berjalan, tanpa tutup kasir); tutup kasir wajib untuk gantian orang, dibantu serah terima (modal awal John otomatis = uang hasil hitungan Bob) | 3.5, 3.6, 5.4, 5.5 |
| D9b | Owner juga memakai PIN bawaan **123456** (tidak mengetik PIN sendiri saat setup) | 3.4 |
| D4 | Serah terima shift **dipakai** (bagian dari D18) | 5.5 |
| "Per 24 jam" | Dipakai untuk pengingat "Shift kemarin belum ditutup", bukan penutupan otomatis | 5.3 |

### Revisi 4 (keputusan PO, 25 November 2026)

| Butir | Keputusan PO | Bagian |
|---|---|---|
| K0 | [PO, 25 November 2026] Alur dan plan pindah ke `docs/ALUR_PRODUK.md` dan `docs/PLAN_ALUR_PRODUK.md` agar tercatat di git. | 14 |
| D9c | [PO, 25 November 2026] Reset mengembalikan PIN ke 123456. Pengguna harus mengganti PIN saat masuk berikutnya. Belum diimplementasi; dikerjakan di H1. | 3.4, 3.7 |
| K1 | [PO, 25 November 2026] PIN awal yang diketik Owner untuk karyawan baru tidak wajib diganti. Hanya reset yang memaksa ganti PIN. Belum diimplementasi; dikerjakan di H1. | 3.4 |
| D19 | [PO, 25 November 2026] (a) Setiap masuk dengan PIN bawaan, tampilkan "PIN Anda masih 123456. Ganti sekarang?" dengan tombol **Ganti** dan **Nanti**. (c) Log aktivitas menandai void, tutup kasir, tutup paksa, dan reset PIN yang memakai PIN bawaan. Belum diimplementasi; dikerjakan di H1. | 3.4 |
| D1 | [PO, 25 November 2026] Owner tampil di daftar PIN cabang secara default dan bisa mematikan "Tampilkan saya di kasir". Belum diimplementasi; dikerjakan di H1. [PO, 25 November 2026] Owner masuk ke dashboard dengan tombol ke POS. Kasir langsung ke POS. Belum diimplementasi; dikerjakan di L1. | 2, 3.2 |
| K3 | [PO, 25 November 2026] Perangkat pertama terhubung tanpa kata sandi ulang hanya jika pemanggil adalah Owner, usaha belum punya perangkat aktif, dan setup cabang selesai kurang dari 30 menit. Di luar itu disyaratkan kata sandi dalam 5 menit terakhir; Masuk memenuhi syarat ini. Lingkup usaha mengikuti K14. Diimplementasi lokal (H2). | 3.3 |
| K14 | [PO, 25 November 2026] Pengecualian kata sandi K3 dihitung per usaha, bukan per cabang: satu perangkat aktif di cabang mana pun menutup pengecualian untuk cabang lain. Diimplementasi lokal (H2). | 3.3 |
| K4 | [PO, 25 November 2026] Setelah perangkat terhubung, aplikasi menutup sesi email lalu membuka Pilih Karyawan + PIN. Diimplementasi lokal (H2). | 3.3 |
| D4 | [PO, 25 November 2026] Pilihan a: tanpa serah terima. Laporan dicatat dan dicetak, lalu Keluar Kasir kembali ke Pilih Karyawan + PIN. Modal awal berikutnya Rp0 dan diisi sendiri. | 5.5 |
| D2 | [PO, 25 November 2026] Saat Buka Kasir, satu orang hanya boleh punya satu shift terbuka di seluruh usaha. | 4.2, 5.3 |
| K5-impl | [PO, 25 November 2026] Jika pengguna aktif punya shift terbuka di laci ini, **Bukan [nama]?** menerima PIN Pemilik atau peran dengan izin `shift.manage` di cabang perangkat. Pengawas langsung masuk sebagai dirinya; shift lama tetap terbuka untuk ditutup paksa. Tanpa shift sendiri di laci ini, ganti pengguna tetap bebas. | 3.5, 3.6 |
| K5-email | [PO, 25 November 2026] Bila shift pengguna aktif masih terbuka dan daftar pengawas kosong, **Masuk dengan email** memeriksa kata sandi lewat klien Supabase terpisah tanpa menyimpan atau memperbarui otomatis sesi. Hanya Pemilik cabang perangkat yang boleh mengganti sesi aktif. Jika berhasil, Pemilik masuk dan bisa menutup paksa; shift lama tetap terbuka. Akun lain, kata sandi salah, atau batal tidak mengubah sesi kasir maupun membuka layar kunci. Belum diimplementasi; dikerjakan di H3. | 3.5 |
| K15 | [PO, 25 November 2026] Sesi yang dipulihkan saat aplikasi dibuka di perangkat bertoken langsung terkunci, termasuk saat offline. Login baru dan sesi email tanpa token tidak terdampak. | 3.5 |
| K17 | [PO, 25 November 2026] Keluar Kasir hanya memeriksa shift di laci perangkat ini. Shift di register atau cabang lain tetap terbuka dan tidak menghalangi keluar. | 3.6 |
| D15 | [PO, 25 November 2026] Kasir boleh ditugaskan di beberapa cabang dan memakai PIN yang sama (`K22`–`K26`). Diimplementasi lokal di H6a (Fase A). | 4.1, 12 |
| K2 | [PO, 25 November 2026] Baris `user_pins` lama tidak ditandai PIN bawaan; semua baris lama `is_default = false`. Belum diimplementasi; dikerjakan di H1. | 3.4 |
| K13 | [PO, 25 November 2026] Setelah reset, pengguna masuk dengan 123456 lalu langsung mengikuti gate `needsPinChange` ke `/change-pin`; pengingat Ganti/Nanti tidak muncul pada kasus ini. Belum diimplementasi; dikerjakan di H1. | 3.4, 3.7 |

### Revisi 5 (keputusan PO, 26 November 2026)

| Butir | Keputusan PO | Bagian |
|---|---|---|
| D20, model B | Shift milik laci. Siapa pun dengan `pos.sell` di cabang itu bisa berjualan di laci yang sudah dibuka; setiap transaksi mencatat orang yang login. Keluar dan ganti orang tidak menutup laci. | 3.5, 3.6, 4.2, 5.3–5.5 |
| Tutup Kasir | Satu kali per laci, dengan PIN. Owner, Manajer, dan Kasir yang memiliki `shift.close` boleh menutup. Pembuka dan penutup tetap dicatat. | 5.5 |
| Kasir kemarin | Tetap terbuka; tampilkan banner bila tanggal buka lebih lama daripada hari ini menurut server (Asia/Jakarta). | 5.3 |
| Buka Kasir dan Rekap Kas | Popup Buka Kasir satu ketukan dengan modal Rp0 dan pilihan Isi modal awal. Boleh ditutup tanpa mengunci POS. Kas masuk dan keluar ada di Rekap Kas. | 4.2, 5.3, 5.4, 8 |
| Pilihan laci perangkat (K7) | Satu laci aktif dipakai otomatis, beberapa laci meminta pilihan yang disimpan per instalasi dan cabang. Bila nol, POS tetap terbuka tanpa popup; pembayaran ditahan. Pengelola diarahkan ke pengelolaan laci, peran lain menghubungi Pemilik atau Manajer. | 5.3, 11 |
| Gugur | D17, D18 Opsi C, K5, K5-impl, K5-email, K17, dan D2 (batas per usaha). K15 tetap berlaku. | 3.5, 3.6, 4.2 |

Aturan server H3R-a sudah terpasang di Etoong Dev. Perubahan layar dan sesi **diimplementasi lokal (H3R-b)**. Penetapan laci perangkat di server ditunda.

### Revisi 6 (keputusan PO, 26 November 2026)

| Butir | Keputusan PO | Bagian |
|---|---|---|
| Masuk perangkat | Pilih Karyawan dan PIN pad dalam satu layar; digit keenam langsung dikirim. Daftar dimuat ulang saat kembali ke layar masuk dan bisa ditarik. Tidak ada tautan masuk dengan email. | 3.2, 3.5 |
| D1 dibatalkan | Pengaturan sembunyikan Pemilik dihapus. H4 memasukkan Pemilik ke daftar server serta menampilkan sisa waktu kunci PIN. | 3.5 |
| D17 dalam bentuk baru | Keluar Kasir harus menutup laci perangkat jika pengguna aktif pembukanya. Saat luring, pilih Kunci layar atau Batal. Ganti pengguna dari layar kunci tetap bebas. | 3.5, 3.6 |
| Laci dibuka orang lain | Pengguna berikutnya tidak bisa berjualan atau memakai kas laci. Pemegang `shift.close` dapat menutup laci itu, lalu membuka sesi baru. Pembuka dan penutup tetap tercatat. | 3.6, 5.5 |
| Keluar usaha | Khusus Pemilik di Pengaturan › Keluar; bila perangkat bertoken, lepas dengan kata sandi. | 3.6 |

H3R-c membatasi operasi baru di aplikasi. H4 Fase A menerapkan pembatasan yang sama di server. Hanya pembuka laci boleh menjual, mencatat kas masuk/keluar, dan mencatat pengeluaran baru. Pemegang `shift.manage` mengikuti aturan yang sama. Void dan hapus pengeluaran mengikuti laci asal sesuai izin masing-masing dan mencatat pelaku koreksi. Pemegang `shift.close` tetap bisa menutup laci orang lain.

---

## 1. Istilah

| Istilah | Arti |
|---|---|
| Usaha | Satu organisasi milik Owner. Bisa punya banyak cabang. |
| Cabang | Satu lokasi fisik (`stores`). Stok, shift, dan transaksi selalu milik satu cabang. |
| Akun usaha | Email + kata sandi Owner. Hanya dipakai saat daftar, masuk di perangkat baru, dan pemulihan. |
| Perangkat | Tablet/HP yang terhubung ke **satu** cabang. Dipakai bergantian. |
| Karyawan | Orang yang memakai perangkat, termasuk Owner sendiri. Masuk dengan nama + PIN. |
| Register | Titik kasir (laci uang) di cabang. |
| Shift | Periode satu laci dibuka sampai Tutup Kasir; orang boleh bergantian. |

Prinsip:

1. **Email hanya sekali di awal.** Setelah itu semua orang, termasuk Owner, masuk dengan **pilih nama + PIN**.
2. **Perangkat terhubung otomatis** ke cabang saat Owner selesai daftar atau masuk. Pengguna tidak melihat langkah ini.
3. Data cabang saling terisolasi (stok, transaksi, kas, laporan). Satu laci hanya punya satu shift terbuka; hak akses tetap diperiksa di cabangnya.
4. **Owner memantau, karyawan menjalankan.** Owner tetap bisa membuka kasir dan berjualan, untuk UMKM yang Owner-nya ikut jaga kasir (keputusan D1).
5. **Orientasi perangkat tetap.** Di HP seluruh layar hanya portrait (`portraitUp`); di tablet seluruh layar hanya landscape (`landscapeLeft`, `landscapeRight`), tanpa pengecualian rute atau modal.

---

## 1a. Pola di aplikasi sejenis (riset 24 November 2026)

| Aplikasi | Owner | Outlet | Perangkat | Karyawan masuk |
|---|---|---|---|---|
| [Loyverse](https://help.loyverse.com/help/how-manage-access-rights-employees) | Peran tetap dengan semua hak, tidak bisa diubah. Owner juga punya PIN untuk POS | Banyak toko dalam [satu akun](https://help.loyverse.com/help/how-create-and-manage-multiple) | POS dibuat per toko, lalu [diaktifkan sekali](https://help.loyverse.com/help/how-create-activate-and-delete-pos) dengan email Owner | PIN; karyawan [hanya bisa masuk](https://help.loyverse.com/help/employee-loyverses) di POS toko yang ditugaskan |
| [Square](https://squareup.com/help/us/en/article/8339-set-up-device-codes) | Akun pemilik, terpisah dari tim | Banyak lokasi dalam satu akun | Kode perangkat memasangkan perangkat ke satu lokasi, tanpa membagi kata sandi | [Passcode pribadi](https://squareup.com/help/us/en/article/8357-require-passcodes-at-point-of-sale) per orang |
| [Toast](https://support.toasttab.com/en/article/Managing-User-Permissions-with-Master-Menu-Management) | Super user di tingkat grup | Grup restoran berisi banyak lokasi | Terminal milik lokasi | Kode akses; "Restaurant Access" menentukan lokasi mana yang boleh dimasuki |
| majoo (screenshot PO) | Akun pemilik; peran yang bisa dipilih untuk karyawan: Manager, Admin, Waiters, Warehouse, Kasir, Staff | Daftar Outlet dengan kolom Manager per outlet; pemilih "Semua Outlet" di back office | Aplikasi kasir per outlet | Pilih karyawan + PIN |

Kesimpulan:

1. **Owner tetap ada di semua aplikasi**, sebagai pemilik akun yang hak-haknya tidak bisa dikurangi. Yang berbeda hanya apakah Owner juga muncul di daftar PIN kasir.
2. **Outlet tidak dipisah menjadi akun terpisah.** Semuanya satu akun usaha dengan banyak outlet. Model Etoong (`organizations` → `stores`) sudah sama.
3. **Perangkat milik satu outlet.** Kasir tidak pernah memilih atau berpindah outlet. Pindah outlet hanya terjadi di tampilan pemilik/back office.
4. **Karyawan ditugaskan ke outlet.** PIN yang sama berlaku di semua outlet tempat ia ditugaskan, dan daftar nama di layar PIN hanya berisi karyawan outlet itu.

---

## 2. Peran

| Peran | Fokus | Melayani transaksi / shift? |
|---|---|---|
| Owner | Pemilik akun: Ringkasan Usaha lintas outlet, kelola outlet, perangkat & kode pasang, karyawan dan akses, laporan, log. **Bukan peran yang bisa dipilih untuk karyawan** dan tidak bisa dikurangi haknya | Tidak di tablet outlet (**K46**: Pemilik dikeluarkan dari roster dan tidak bisa masuk PIN di perangkat bertoken; PIN Pemilik tetap dipakai untuk bukti aksi dan layar kunci HP Pemilik). |
| Manajer | Operasional per outlet: produk, harga, pembelian, opname, pengeluaran, mengawasi shift, void (**K47**) | Ya (masuk PIN di tablet outlet tempat bertugas) |
| Kasir | Jual, Buka/Tutup Kasir pada laci cabang, kas masuk/keluar, catat pengeluaran laci (**K48**) | Ya (langsung ke `/pos`; Beranda berisi Beranda Kasir) |
| Gudang | Produk, pembelian, penerimaan barang, penyesuaian stok, hitung opname (**K49**) | Tidak (langsung ke **Beranda Gudang** di `/dashboard` tanpa kartu penjualan) |
| Staf *(tidak dipakai lagi, K50)* | Lihat stok, hitung opname, absensi — **tidak bisa dipilih lagi untuk karyawan baru atau ubah peran**; akun lama ditandai *"Staf (tidak dipakai lagi)"* dengan ajakan ganti peran | Tidak |

---

## 3. Alur masuk aplikasi

### 3.1 Gambaran

```text
[Selamat datang] ──Daftar──▶ [Daftar akun] ──▶ [Setup usaha 1/2] ──▶ [Setup usaha 2/2]
       │                                                                      │
       └──Masuk──▶ [Masuk ke akun] ───────────────────┐                       │
                                                      ▼                       ▼
                                   (perangkat terhubung ke cabang, otomatis)
                                                      │
                                                      ▼
                                     [Pilih Karyawan + PIN]  ◀── setiap buka aplikasi,
                                                      │          kunci layar, ganti karyawan
                                                      ▼
                                  Aplikasi (Kasir: POS + "Buka Kasir"; Owner: dashboard [D1])
```

### 3.2 Layar per layar

| # | Layar | Isi | Sekarang | Perubahan |
|---|---|---|---|---|
| 1 | **Selamat datang** | Ilustrasi, tombol **Daftar** dan **Masuk** | Ada (`onboarding_screen.dart`) | Tidak ada |
| 2 | **Daftar akun** | Email, nomor WhatsApp, kata sandi, konfirmasi, centang syarat & kebijakan | L3 terverifikasi lokal: nomor WhatsApp wajib di form, tanpa OTP (D10), tersimpan di profil (K12). | Nama pemilik diisi di setup 1/2. PO perlu menyediakan teks dan URL Ketentuan Layanan serta Kebijakan Privasi sebelum tautan ditambahkan. |
| 3 | Verifikasi email | Tautan ke email | Wajib sebelum lanjut ke setup | D11 ditunda. Paket terpisah memerlukan persetujuan hosted untuk pengaturan `Confirm email` dan pemeriksaan dampak ke H2 karena K3 bergantung pada klaim `amr` password. |
| 4 | **Setup usaha 1/2** | Nama pemilik, nama usaha, jenis usaha (cari), lama beroperasi, lokasi | Ada | Tidak ada |
| 5 | **Setup usaha 2/2** | Stok on/off, pajak | Ada | Tidak ada |
| 6 | Persiapan sistem | Progres singkat | Ada | Di belakang layar, sekaligus menghubungkan perangkat (3.3) dan membuat entri karyawan Owner (3.4) |
| 7 | **Pilih Karyawan + PIN** | HP satu kolom; tablet menempatkan logo, usaha, dan cabang di kiri, pilihan nama dan PIN di kanan. Teks “PIN awal: 123456” hanya untuk PIN bawaan. | `/device-login` pada perangkat terhubung | PIN dikirim pada digit keenam. Tarik untuk memuat ulang daftar. Tujuan masuk mengikuti peran setelah izin siap (K32, diimplementasikan lokal). |
| 8 | Ganti PIN | PIN awal tidak memaksa ganti PIN (D9, K1). Setelah reset, pengguna harus mengganti PIN saat masuk berikutnya (D9c). | Ada (`/change-pin`, `must_change_pin`) | Pengingat dan aturan reset mengikuti 3.4. |
| 9 | **Aplikasi** | **K45, K47–K49:** Pemilik tanpa token masuk ke **Ringkasan Usaha** (`/business`, pusat: semua outlet) dan masuk ruang kerja **outlet** (`/dashboard`) lewat **"Masuk outlet"** (header menampilkan *"Ringkasan Usaha"* untuk kembali ke pusat). Kasir ke `/pos` dan `/dashboard` berisi Beranda Kasir. Manajer ke `/dashboard` outlet. Gudang ke `/dashboard` (**Beranda Gudang**, tanpa kartu penjualan). | K44–K50 diimplementasi lokal (R1–R4). Membuka kunci melanjutkan halaman yang sama. |

### 3.3 HP Pemilik sebagai pemantau dan penghubung kasir eksplisit (K44)

**K44 (menggantikan alur otomatis D12 dan K4):** HP pribadi Pemilik adalah perangkat pemantau **tanpa token**. Menyelesaikan **Setup 2/2** atau **Masuk** dengan email membuka `/business` (**Ringkasan Usaha**) tanpa memicu sambung perangkat otomatis.

- **Tablet outlet** dipasang menggunakan **kode pasang** (`/device-pair`) tanpa memasukkan email maupun kata sandi Pemilik di tablet.
- **Menjadikan HP Pemilik sebagai perangkat kasir** hanya lewat tombol eksplisit **"Jadikan perangkat ini kasir outlet"** (tersedia di checklist Ringkasan Usaha dan di Pengaturan › Perangkat). Alur ini selalu mensyaratkan minimal 1 karyawan aktif non-Pemilik serta konfirmasi **kata sandi Pemilik**, baru mendaftarkan perangkat lewat `/device-connect`, menutup sesi email, dan membuka Pilih Karyawan + PIN.
- Di layar masuk PIN perangkat bertoken (`/device-login`), tautan **"Apakah Anda Pemilik? Lepas perangkat"** memungkinkan Pemilik melepas perangkat dengan kata sandi dan kembali ke `/login`.

**K46 (menggantikan D1/H4.T6 dan jalur K35 final):** Pemilik **tidak tampil** di daftar karyawan perangkat (`private_device_employees`) dan **tidak dapat login PIN** pada perangkat outlet bertoken (`private_device_login_subject` menolak seragam). PIN Pemilik tetap dipakai sebagai bukti aksi (void, tutup kasir, reset PIN, konfirmasi tambah karyawan) serta layar kunci pada sesi email HP Pemilik.

> *Catatan historis:* catatan lama sebelum K44/K46 mengenai K35 final (Pemilik di perangkat bertoken dengan penanda *"Bukan cabang perangkat"*) dibiarkan di kode tanpa dihapus sebagai bahan pembersihan paket berikutnya setelah Fase B.

### 3.4 PIN bawaan 123456

**Target, mengikuti referensi:**
- Saat setup selesai, Owner otomatis menjadi entri pertama di daftar karyawan dengan PIN awal **123456**.
- Karyawan baru yang ditambahkan juga mendapat PIN awal 123456, kecuali Owner mengisi PIN sendiri.
- Layar PIN menampilkan "PIN awal: 123456" **hanya** untuk orang yang PIN-nya belum diganti.

**Keputusan PO (D9):**
1. PIN bawaan 123456 **tidak wajib diganti.** Setelah PIN benar, aplikasi langsung terbuka. Ganti PIN tersedia di Pengaturan › Kata Sandi & PIN kapan saja.
2. Aturan PIN lemah (123456, 000000, angka sama semua, urutan naik/turun) **hanya berlaku saat seseorang memilih PIN baru.** PIN bawaan tetap sah sampai diganti. Sekarang aturan ini belum ada di server.
3. Tutup kasir, void, tutup paksa, dan reset PIN tetap bisa memakai PIN bawaan sesuai D19c. Alasan untuk void tetap wajib. Refund tetap kelas 2.

**Risiko yang diterima PO (D9b).** Siapa pun yang tahu 123456 bisa masuk sebagai orang yang masih memakai PIN bawaan, termasuk Owner, dan melakukan void atau tutup kasir jika peran itu mengizinkan. Alasan wajib tidak mencegahnya; log mencatat nama orang yang PIN-nya dipakai. Pilihan pengaman:

| Pengaman | Beban ke pengguna |
|---|---|
| (a) Pengingat setiap kali masuk dengan PIN bawaan: "PIN Anda masih 123456. Ganti sekarang?" **Ganti / Nanti** | Satu ketukan |
| (b) Owner tidak memakai PIN bawaan: di akhir setup 2/2 Owner mengetik PIN sendiri sekali (satu layar PIN pad). Karyawan tetap 123456 | Satu layar, sekali seumur akun |
| (c) Log aktivitas menandai void, tutup kasir, tutup paksa, dan reset PIN yang memakai PIN bawaan | Tidak ada |

**Keputusan D9b: Owner juga memakai 123456.** Pengaman (b) tidak dipakai. [PO, 25 November 2026] D19 menyetujui (a) pengingat dan (c) penanda di log. Tombol Nanti tidak melewati kewajiban ganti PIN setelah reset. [PO, 25 November 2026] Setelah reset, pengguna masuk dengan 123456 lalu langsung mengikuti gate `needsPinChange` ke `/change-pin`; pengingat Ganti/Nanti tidak muncul pada kasus ini. Belum diimplementasi; dikerjakan di H1.

**Perubahan:**
- Owner masuk daftar karyawan otomatis saat setup dengan PIN 123456.
- Form tambah karyawan: PIN awal opsional dengan default 123456 atau **Pakai PIN lain**. Saat Simpan valid, pelaku memasukkan PIN sendiri pada **Konfirmasi dengan PIN Anda** (K42).
- Server: `must_change_pin` tidak dinyalakan untuk PIN awal, baik PIN bawaan maupun PIN yang diketik Owner (D9, K1). Reset kembali ke 123456 dan menyalakan `must_change_pin` (D9c). Aturan PIN lemah berlaku saat pengguna memilih PIN baru. Penanda PIN bawaan dipakai untuk pengingat (a) dan log (c).

### 3.5 Masuk dengan PIN, kunci layar, dan ganti karyawan

[PO, 27 November 2026] Masuk, kunci layar, dan ganti karyawan memakai layar
Pilih Karyawan + PIN yang sama. Diimplementasi lokal (H3R-e, Fase A).

| Situasi | Nama terpilih | Setelah PIN benar |
|---|---|---|
| Buka layar masuk | Karyawan terakhir yang berhasil masuk, bila masih ada di daftar | Buka sesi atas nama karyawan terpilih |
| Kunci manual, kunci otomatis, atau sesi dipulihkan (K15) | Karyawan yang sedang aktif | PIN sendiri kembali ke layar terakhir dengan keranjang tetap. PIN karyawan lain membuka sesi baru. |
| Sesi dicabut saat akun masuk di cabang lain (K24, K40) | Karyawan yang sedang aktif | PIN sendiri membuat sesi baru melalui `device-login`; token perangkat tetap ada. |
| Setelah Keluar Kasir | Karyawan terakhir, dapat diganti dari dropdown | Masuk sebagai orang yang dipilih |
| Kunci sesi email tanpa token | Hanya pengguna aktif, sudah terpilih | Kembali ke layar terakhir dengan keranjang tetap |

Aturan:
- Buka kunci sesi yang masih aktif memakai `verify_my_pin`; pemulihan sesi yang dicabut dan ganti karyawan memakai `device-login`. Keduanya butuh koneksi. Saat offline, PIN pad tetap tampil dalam keadaan nonaktif dan menjelaskan alasannya. Buka kunci offline masuk PK-09.
- **Kunci layar** tidak menutup laci. Untuk kembali ke sesi yang sama, masukkan PIN orang yang sedang masuk.
- Untuk ganti karyawan, pilih nama lain dari dropdown dan masukkan PIN orang itu. Saat login berhasil, sesi lama berakhir dan laci tetap terbuka. Pengguna berikutnya hanya dapat memakai laci itu setelah laci ditutup sesuai izin dan dibuka atas namanya.
- PIN terkirim saat digit keenam. Bila PIN salah, isian kosong dan bisa diketik lagi. Akun terkunci menampilkan “Terkunci. Coba lagi dalam mm:ss.” Daftar dimuat ulang saat waktu habis. PIN pad aktif setelah server menyatakan akun bisa masuk. Bila server tidak mengirim batas waktu, tampilkan “Terkunci. Coba lagi beberapa saat lagi.”
- Saat aplikasi dibuka kembali, sesi yang dipulihkan di perangkat bertoken langsung terkunci (K15). Jika sesi belum dapat diperiksa, layar tetap tertutup dan pengguna bisa mencoba lagi. Kunci otomatis saat diam tetap tidak berjalan ketika offline.
- Saat terkunci tidak ada AppBar “Masuk”, tombol kembali, atau tombol “Ganti pengguna”. Back Android tidak melewati kunci.
- K24 berlaku untuk semua peran, termasuk Pemilik. Saat aplikasi mendeteksi sesi perangkat dicabut, layar terkunci dan menjelaskan bahwa akun masuk di perangkat cabang lain. PIN sendiri membuka sesi baru tanpa menghapus token (K40). Token dibuang dan aplikasi kembali ke Masuk dengan email hanya jika perangkatnya sendiri tidak lagi sah.
- Layar masuk PIN dan layar kunci menampilkan label **Cabang** dan nama cabang perangkat, atau **Etoong** bila nama cabang belum tersedia (K39).
- Lima PIN salah: orang itu terkunci 15 menit (sudah ada).
- Masuk dengan email tetap tersedia untuk pemulihan atau perangkat baru dari Selamat datang, bukan dari layar masuk PIN atau layar kunci.

### 3.6 Drawer: Buka/Tutup Kasir dan Keluar Kasir

Mengikuti referensi majoo: drawer punya **satu tombol kasir yang berganti sesuai status laci**, dan **Keluar Kasir** di paling bawah pada perangkat terhubung.

**Susunan drawer:**

```text
[BG] Nama outlet
     Nama outlet · Nama karyawan
─────────────────────────
  Kasir (POS)
  Penjualan
  Laporan
  Absensi
  Inventori
  Pengaturan
  Bantuan
  Buka Kasir   ← bila laci belum dibuka
  Tutup Kasir  ← bila laci sedang terbuka dan orang ini berizin
─────────────────────────
  Keluar Kasir
```

**Tombol Buka Kasir / Tutup Kasir**

| Status | Label | Aksi |
|---|---|---|
| Laci belum dibuka | **Buka Kasir** | Popup satu ketukan di POS. |
| Laci terbuka, siapa pun pembukanya | **Tutup Kasir** | Untuk pemegang `shift.close`, ikuti alur 5.5. |
| Laci dibuka orang lain, tanpa izin `shift.close` | Tidak ada tombol kasir | Nama pembuka tampil dengan arahan meminta Kasir, Manajer, atau Pemilik menutupnya. |

**Keluar Kasir (keluar sesi)**

**Keluar Kasir** mengakhiri sesi pengguna tanpa melepas perangkat. Jika
pengguna membuka laci di perangkat ini, ia harus berhasil menutupnya dahulu.

| Kondisi saat menekan Keluar Kasir | Yang muncul |
|---|---|
| Laci sendiri terbuka | **Tutup Kasir** atau **Batal**. Setelah penutupan berhasil, kembali ke Pilih Karyawan + PIN. |
| Laci sendiri terbuka, luring | **Kunci layar** atau **Batal**. Masuk PIN, ganti pengguna, dan Tutup Kasir butuh koneksi. |
| Status belum diketahui | **Muat ulang** atau **Batal**. Tidak boleh keluar. |
| Laci tertutup, dibuka orang lain, atau tidak ada laci | “Yakin mau keluar?” → **Keluar** atau **Batal**. |

**Kunci layar tetap ada**, terpisah dari Keluar Kasir:

| Aksi | Untuk | Laci | Tempat |
|---|---|---|---|
| Kunci layar | Istirahat sebentar, meninggalkan meja | Tetap berjalan | Ikon gembok di header, dan kunci otomatis setelah N menit |
| Keluar Kasir | Selesai bertugas | Laci sendiri wajib ditutup | Drawer bawah pada perangkat terhubung |

**Kasus yang perlu ditangani**

| Kasus | Penanganan |
|---|---|
| Kasir pulang tanpa keluar, atau aplikasi ditutup paksa | Laci tetap terbuka. Orang berikutnya hanya dapat menutupnya bila punya izin. Setelah tutup, popup Buka Kasir kembali tampil. |
| HP mati / baterai habis | Sama seperti di atas |
| Pesanan tersimpan yang belum dibayar | Tidak menghalangi tutup kasir. Pesanan tetap ada untuk shift berikutnya (perilaku sekarang) |
| Antrean sinkronisasi lokal | Antrean hanya berisi pesanan tersimpan (`lib/local/app_database.dart:47`), bukan penjualan. Penjualan offline baru masuk PK-09. |

**Pengaturan › Keluar** hanya untuk Pemilik. Penuhi aturan tutup laci dahulu.
Bila ada token, masukkan kata sandi untuk melepas perangkat. Tanpa token,
keluar biasa. Setelah keluar dari akun usaha, aplikasi kembali ke Selamat datang.

Tampilan di atas **Diimplementasi lokal (H3R-b)**. Server tetap memakai `close_cash_shift_v3`; `can_supervise` tetap ada untuk kompatibilitas build lama.

### 3.7 Pemulihan

| Kasus | Alur |
|---|---|
| Karyawan lupa PIN | Owner/Manajer: Pengaturan › Karyawan › Reset PIN. [PO, 25 November 2026] PIN kembali ke 123456 dan pengguna harus menggantinya saat masuk berikutnya (D9c). Belum diimplementasi; dikerjakan di H1. |
| Owner lupa PIN | "Masuk dengan email" → kata sandi → buat PIN baru (sudah ada) |
| Lupa kata sandi | "Lupa kata sandi?" di layar Masuk (sudah ada) |
| Perangkat hilang | Owner cabut perangkat dari HP lain (sudah ada) |
| Ganti tablet | Masuk dengan email di tablet baru, perangkat terhubung otomatis |

---

## 4. Cabang

### 4.1 Menambah outlet

Ada dua tahap terpisah: **membuat outlet** (data, dari perangkat mana pun) dan **memasang tablet** di lokasi outlet.

#### Tahap A: Buat outlet (Owner, di mode pemilik)

Diimplementasikan lokal di H6b-b. Pemilik membuka wizard tiga langkah melalui
**Cabang › Buat cabang**. Rilis menunggu Fase B migration H6b-a.

| Langkah | Isi | Default |
|---|---|---|
| A1. Info outlet | Nama outlet wajib, jenis usaha, provinsi/kota, alamat, telepon. Kota dapat dipilih setelah provinsi. | Jenis usaha mengikuti cabang aktif dan boleh diubah (D5). |
| A2. Pengaturan dan katalog | Pencatatan stok, pajak dan tarif, lalu salin produk atau mulai dari template jenis usaha. | Stok dan pajak mengikuti cabang aktif dan boleh diubah (K29). Jika jenis usaha sama, pilih salin dari cabang aktif; jika berbeda, pilih template (D6). Harga dan status produk ikut tersalin; stok mulai dari 0 (K9). |
| A3. Karyawan | Centang karyawan internal aktif dari cabang aktif yang juga akan bekerja di outlet baru (K28). | Boleh dilewati. Akses cabang yang sudah dimiliki tiap karyawan dipertahankan. Pemilik otomatis ikut. |
| Ringkasan | Outlet tetap ada jika salin katalog atau penugasan gagal. Pilih **Coba lagi** pada langkah yang gagal (K30). | **Pasang tablet** membuka kode pasang dengan cabang baru terpilih. **Selesai** menutup wizard. |

Server membuat REG-01, menambahkan Pemilik sebagai anggota, menerapkan kategori
template, dan menandai outlet siap. Wizard tidak mengubah cabang aktif perangkat.

#### Tahap B: Pasang tablet di outlet baru

| Cara | Langkah | Cocok untuk |
|---|---|---|
| **B1. Jadikan HP Pemilik kasir outlet (eksplisit, K44)** | HP Pemilik tidak otomatis menjadi kasir. Hanya lewat tombol eksplisit **"Jadikan perangkat ini kasir outlet"** (syarat >=1 karyawan aktif non-Pemilik + kata sandi Pemilik) -> pilih cabang -> `/device-connect` -> Pilih Karyawan + PIN. | Pemilik memang ingin memakai HP pribadinya sebagai kasir |
| **B2. Kode pasang** (seperti kode perangkat Square) — **dipilih PO (D16, K44)** | Owner: Pengaturan › Perangkat › **Buat kode pasang** untuk Cabang 2 → kode 6 karakter berlaku 48 jam → dikirim ke Manajer outlet → di tablet: **"Punya kode pasang?"** → masukkan kode → layar Pilih Karyawan + PIN (tanpa email/kata sandi di tablet) | Alur baku memasang seluruh tablet outlet |

**Keputusan D16:** outlet tambahan dipasang dengan **kode pasang (B2)**. B1 tetap dipakai untuk perangkat pertama setelah setup usaha (3.3), dan saat Owner kebetulan berada di lokasi.

Pekerjaan server untuk B2:
- tabel kode pasang: outlet, kode yang di-hash, kedaluwarsa, sekali pakai, dibuat oleh;
- fungsi penukaran kode menjadi token perangkat, tanpa sesi Owner;
- batas percobaan, supaya kode 6 karakter tidak bisa ditebak beramai-ramai.

Di layar Selamat datang muncul tombol ketiga: **"Punya kode pasang?"**

#### Setelah outlet berjalan

- Owner mengubah pengaturan outlet mana pun dari mode pemilik: pilih outlet di header lalu buka Pengaturan. Kasir tidak terpengaruh.
- Outlet bisa dinonaktifkan, tidak dihapus, supaya riwayat transaksi tetap ada (aturan server sekarang: `stores.is_active`).
- Laporan "Semua Outlet" otomatis memasukkan outlet baru.

#### Yang sengaja tidak dilakukan

- Tidak membuat akun atau email baru per outlet.
- Tidak mengulang setup usaha (nama pemilik, lama beroperasi) untuk outlet baru, karena datanya milik usaha, bukan outlet.

### 4.2 Isolasi antarcabang

| Data | Aturan |
|---|---|
| Stok, produk, harga | Per cabang |
| Shift, register, laci, transaksi | Per cabang |
| Pengeluaran, Rekap Kas | Per cabang |
| Karyawan | Satu identitas per usaha, ditugaskan ke satu atau beberapa cabang |
| Daftar di layar PIN | Hanya karyawan yang ditugaskan ke cabang perangkat |
| Laporan | Per cabang, plus gabungan untuk Owner |

[PO, 26 November 2026] D20 menggantikan D2. Orang yang sama boleh membuka beberapa laci. Operasi baru mengikuti pembuka dan izin di cabang aktif. Koreksi mengikuti laci asal dan `shift.close` mengizinkan penutupan lintas pembuka. Pilihan laci tetap per instalasi dan cabang (K7 opsi b).

### 4.3 Owner dengan banyak cabang

- Tablet kasir terhubung ke cabangnya. Penugasan Kasir di beberapa cabang (D15) tidak mengubah cabang perangkat.
- **Pembaruan K44–K46 (1 Desember 2026):** HP Pemilik adalah pemantau tanpa token (pusat **Ringkasan Usaha**, masuk ke operasional satu outlet lewat **Masuk outlet**). Pada perangkat outlet bertoken, Pemilik **dikeluarkan dari daftar karyawan dan ditolak masuk PIN** di server; alur K35 final Pemilik di perangkat bertoken tidak terjangkau di aplikasi nyata dan dicatat sebagai pembersihan lanjutan.
- **K35 final (historis, sebelum K46):** kode klien Pemilik pada perangkat bertoken serta penanda header **"Bukan cabang perangkat"** masih tersimpan sementara agar tidak mengubah lingkup H4/L4 secara mendadak.
- Untuk **peran selain Pemilik** (Manajer, Kasir, Gudang, Staf), pembatasan L1 tetap berlaku: pemilih cabang dan `/branches` hanya tersedia di perangkat tanpa token (mode pemilik); di mode kasir cabang mengikuti perangkat dan `/branches` dialihkan ke tujuan awal peran.
- **Risiko K35 final yang diterima:** (1) tablet dapat bekerja di cabang lain setelah Pemilik berpindah cabang sampai login `device-login` berikutnya menyelaraskan cabang; (2) konteks cabang disimpan per akun, bukan per perangkat.
- Laporan gabungan semua cabang sudah ada.

### 4.4 Sumber kerumitan sekarang, dan cara menyederhanakannya

| Sumber kerumitan sekarang | Penyederhanaan |
|---|---|
| Pemilih cabang untuk peran non-Pemilik sebelumnya muncul juga di tablet kasir | Untuk peran selain Pemilik, D14/K10/K31 membatasi `/branches`, menu Cabang, dan blok Cabang aktif ke mode pemilik saja; di mode kasir cabang mengikuti perangkat. Sebaliknya untuk **Pemilik** (K35 final), seluruh kontrol Cabang terbuka di semua mode perangkat disertai penanda **"Bukan cabang perangkat"** saat cabang aktif akun berbeda dari cabang perangkat. |
| Pindah cabang mengubah `profiles.store_id`, lalu memicu persiapan perangkat untuk cabang baru | Konteks cabang disimpan per akun (bukan per perangkat). Pada peran selain Pemilik di mode kasir, cabang mengikuti perangkat. Pada Pemilik yang berpindah cabang di perangkat bertoken, tablet bekerja pada cabang aktif tersebut sampai login `device-login` berikutnya. |
| Shift terbuka di cabang lain sebelumnya menghalangi Buka Kasir | D20: laci dikelola per register dan cabang, bukan per orang. |
| Register dipilih manual | Register milik perangkat [D3] |
| Karyawan multi-cabang harus tahu sedang di cabang mana | Ia cukup memilih namanya di tablet cabang tempat ia berdiri |

---

## 5. Shift kasir

### 5.1 Masalah sekarang

1. Dua pintu buka shift: menu **Shift Kasir** dan popup **Buka Kasir** di POS.
2. Register dipilih manual lewat dropdown di setiap perangkat.
3. Pesan gagal tidak menjelaskan alasan (diperbaiki di branch `fix/open-shift-error`).
4. Shift yang lupa ditutup tidak diberi peringatan.

### 5.2 Status

```text
Belum buka ──(Buka Kasir)──▶ Berjalan ──(Tutup Kasir)──▶ Ditutup (final, laporan beku)
                               ├─ Kas masuk / keluar (alasan wajib)
                               ├─ Transaksi
                               └─ Pesanan tersimpan
```

### 5.3 Buka kasir

| Langkah | Aturan |
|---|---|
| Pemicu | Popup satu ketukan di POS: "Halo Bob, sudah siap menerima pesanan? **Buka Kasir**". |
| Laci perangkat | Satu laci aktif dipakai langsung. Jika ada beberapa, pilih di Pengaturan › **Perangkat ini** (`shift.manage`); Pemilik mengatur kunci otomatis cabang di layar yang sama. Kasir tanpa laci terpilih mendapat pesan **"Minta Manajer memilih laci perangkat ini."** |
| Isi | Modal awal opsional dengan nilai awal Rp0. Kasir mengetik sendiri bila ada modal. Catatan opsional. |
| Validasi server | Register aktif milik cabang ini dan belum punya shift terbuka. Pembuka boleh membuka laci lain bila berizin. |
| Hasil | H4 memeriksa di server bahwa pembuka yang menjalankan operasi baru. Izin `pos.sell` tetap wajib dan `cashier_id` adalah orang yang masuk. |

**Kasir kemarin belum ditutup:** laci tidak ditutup otomatis. POS dan drawer menampilkan banner berdasarkan `is_stale` dari server (tanggal Asia/Jakarta). Pembuka dapat lanjut berjualan; pengguna lain harus menutupnya dahulu bila berizin. Dashboard menampilkan laci yang masih terbuka dan mendahulukan laci dari tanggal sebelumnya (L2, K34).

### 5.4 Selama shift

| Kejadian | Aturan |
|---|---|
| Karyawan lain ingin memakai perangkat | Masuk dengan nama dan PIN sendiri. Aplikasi dan server menahan penjualan, kas masuk/keluar, dan pengeluaran baru di laci pembuka lain. Pemegang `shift.close` boleh menutup laci itu lalu membuka sesi baru sesuai izin. |
| Kunci layar | Laci tetap terbuka. PIN orang yang sama membuka sesi lama; Ganti pengguna memulai sesi baru. |
| Keluar Kasir | Laci sendiri ditutup sebelum sesi berakhir; laci orang lain tidak ditutup otomatis. |
| Kas masuk / keluar | Dicatat dari Rekap Kas oleh pembuka dengan `shift.cash_movement`. Alasan wajib dan angka masuk laporan tutup. |
| Aplikasi ditutup | Shift tetap terbuka di server |

### 5.5 Tutup kasir

Sudah ada, 4 langkah: PIN → hitung uang → konfirmasi selisih (alasan bila selisih) → pratinjau dan cetak. Angka final dari server.

- Owner, Manajer, dan Kasir dengan `shift.close` boleh menutup laci di cabang aktif, siapa pun pembukanya. Pembuka dan penutup tampil di laporan; alasan selisih tetap wajib bila ada selisih.
- Tidak ada alur Tutup Paksa terpisah di H3R-b. Server tetap menerima bukti lama `force_close_shift` dan menyimpan alasan tambahan bila dikirim, untuk kompatibilitas.
- **Tanpa serah terima (D4):** laporan beku saat tutup. Pembukaan berikutnya mulai dari Rp0 dan modal diisi bila perlu. Tutup Kasir tidak menggantikan Keluar Kasir.
- Riwayat ada di **Laporan › Tutup Kasir** bagi pemegang `reports.view`. Tidak ada lagi menu Shift.

---

## 6. Transaksi (POS)

| Langkah | Aturan |
|---|---|
| Masuk POS | Penjualan perlu `pos.sell` dan laci terbuka di register terpilih; transaksi mencatat pengguna yang login. |
| Keranjang | Item, jumlah, catatan; produk nonaktif ditolak |
| Diskon / bebas pajak | Peran ber-izin `pos.discount`; bebas pajak wajib alasan |
| Pajak | Dari subtotal setelah diskon, sesuai server |
| Bayar | Tunai (uang ≥ total), EDC, transfer. Total final dari server |
| Struk | Dari respons server; kembalian dari total server |
| Pesanan tersimpan | Simpan dengan nama meja, lanjutkan nanti, bisa offline |
| Void | Manajer/Owner, alasan + PIN; stok dan kas dibalik, riwayat tetap |

---

## 7. Produk, stok, pembelian, opname

| Fitur | Siapa | Alur |
|---|---|---|
| Produk & kategori | Owner, Manajer, Gudang | Tambah/ubah; harga lama hanya Owner/Manajer; nonaktifkan bila sudah ada riwayat |
| Penyesuaian stok | Manajer, Gudang | Alasan wajib, masuk ledger stok |
| Pembelian | Manajer, Gudang | Faktur → terima barang (bisa parsial) → stok bertambah |
| Stok opname | Hitung: Staf/Gudang. Tinjau: Gudang/Manajer. Setujui & posting: Manajer/Owner | Buat → mulai (snapshot) → hitung → ajukan → tinjau/hitung ulang → setujui → posting selisih |

---

## 8. Kas harian (Rekap Kas)

| Peran | Tampilan |
|---|---|
| Kasir | Mode ringkas: catat pengeluaran dari laci, lihat pengeluaran hari ini, dan catat kas masuk/keluar sesuai izin (H3R-b). |
| Manajer, Owner | Ringkasan harian, riwayat 30 hari, kelola kategori, hapus pengeluaran hari ini, dan catat kas masuk/keluar (H3R-b). |

Hari yang sudah lewat hanya-baca. Angka dari server.
Pengeluaran baru hanya dicatat oleh pembuka laci. Pemegang `expenses.manage`
boleh menghapus pengeluaran hari ini. Pengembalian kas mengikuti laci asal
dan mencatat orang yang menghapus.

---

## 9. Absensi

| Langkah | Aturan |
|---|---|
| Masuk/pulang | Pilih nama di perangkat cabang → PIN → absen |
| Batas | Satu catatan per hari per karyawan (Asia/Jakarta), hanya di cabang yang ditugaskan |
| Rekap | Manajer/Owner |

**[D7]** Absen terpisah dari masuk sesi, atau otomatis saat masuk pertama hari itu.

---

## 10. Laporan dan log (fokus Owner)

| Halaman | Isi |
|---|---|
| Dashboard | Penjualan hari ini, shift berjalan, stok menipis, serta kartu **Laci terbuka** untuk `reports.view` atau `shift.manage` bila ada data. Kartu memuat cabang, laci, pembuka, waktu buka WIB, dan penanda laci dari tanggal sebelumnya, tanpa nominal. Pemilik memuat semua cabang yang boleh dilihat di perangkat apa pun (K35 final); peran lain di mode pemilik mencakup cabang berizin dan di mode kasir hanya cabang perangkat. Pemegang `shift.close` dapat membuka panel Tutup Kasir di cabang aktif. Di luar cabang aktif, **Buka cabang ini** tersedia bagi Pemilik di semua mode dan bagi peran lain di mode pemilik. |
| Laporan | Per cabang / semua cabang, register, shift, metode bayar; PDF/Excel (sudah ada) |
| Log aktivitas | **Diimplementasi lokal (L4).** Hanya untuk `reports.view` via RPC baca `list_activity_log` (K36: Pemilik lintas cabang di semua perangkat; peran lain di mode pemilik lintas cabang, mode kasir hanya cabang perangkat, mode belum diketahui tidak memanggil lintas cabang). Daftar dikelompokkan per hari WIB dengan paginasi keyset, filter cabang, filter pelaku, serta 6 kelompok filter jenis (K38: *Kasir dan laci*, *Karyawan dan PIN*, *Perangkat dan kode pasang*, *Produk dan stok*, *Pengaturan dan cabang*, *Lainnya*). Setiap aksi punya label Indonesia dan ringkasan ter-whitelist tanpa JSON mentah (K37), aksi tak dikenal tampil sebagai *"Aktivitas sistem"* tanpa detail, dan penggunaan PIN bawaan (D19c) diberi penanda *"PIN bawaan"*. |
| Notifikasi | **[D8]** |

---

## 11. Perangkat

| Aksi | Tempat | Siapa & aturan |
|---|---|---|
| Pasang tablet | Kode pasang / *Jadikan perangkat ini kasir outlet* | Kode pasang dari pusat (Pemilik) atau tombol eksplisit *"Jadikan perangkat ini kasir outlet"* dengan kata sandi Pemilik dan minimal 1 karyawan aktif non-Pemilik (`K44`) |
| Daftar perangkat & kode pasang | Pengaturan › **Perangkat & kode pasang** (pusat) | Khusus Pemilik tanpa token (`K51`) |
| Lepas perangkat ini (Pemilik) | `/device-login` atau layar kunci saat sesi Pemilik dicabut | Memverifikasi email + kata sandi Pemilik melalui klien terisolasi lalu memanggil `revoke_device` sebelum menghapus token lokal dan masuk ke **Ringkasan Usaha** (`/business`) |
| Pilih laci perangkat & kunci otomatis | Pengaturan › **Perangkat ini** (outlet) | Laci perangkat ini diubah oleh pemegang `shift.manage` (lokal per instalasi; Kasir baca-saja). Kunci otomatis outlet diubah hanya oleh pemegang `store.settings` (Pemilik); peran lain melihat baca-saja *"Diatur Pemilik"* (`K51`) |

Penetapan laci perangkat disimpan di aplikasi per cabang. Server H4 menolak
penonaktifan laci aktif terakhir. Jika cabang lama belum punya laci aktif,
POS tetap terbuka dan pembayaran ditahan sesuai K7.

---

## 12. Keputusan yang dibutuhkan

| ID | Pertanyaan | Usulan | Dampak |
|---|---|---|---|
| D1 | Owner tetap dipakai? Owner bisa jual dan buka kasir? | Pemilik tetap bisa membuka kasir dan menjual. H4 selalu memasukkan Pemilik ke daftar perangkat dan mengabaikan pengaturan lama. | H3R-c, H4 |
| D13 | Tambah peran **Admin** (seperti majoo: wakil Owner dengan akses penuh kecuali langganan dan hapus usaha)? | Tunda. Manajer sudah mencakup operasional, dan Admin bisa ditambah setelah ada pengguna yang memintanya | Migration matriks izin bila ditambah |
| D15 | Kasir boleh bertugas di lebih dari satu outlet? | **Diputuskan PO:** boleh, dengan PIN yang sama (`K22`–`K26`, diimplementasi lokal di H6a Fase A). | Penugasan multi-cabang sinkron ke `store_members`; pilihan cabang Kasir terbuka di form Karyawan |
| D16 | Perlu kode pasang tablet (tanpa Owner datang ke lokasi)? | Ya, setelah alur B1 berjalan | Server: tabel kode + fungsi penukaran |
| D14 | Siapa yang boleh pindah outlet di perangkat? | Hanya di tampilan Owner (dan Manajer multi-outlet) untuk **melihat** data. Perangkat kasir tidak pernah pindah outlet; pindah outlet perangkat = daftar ulang oleh Owner | Flutter: sembunyikan pemilih cabang di mode kasir |
| D2 | Larangan dua shift terbuka: per cabang atau seluruh usaha? | Gugur. D20 membatasi satu shift terbuka per laci. | H3R-a |
| D3 | Perangkat terikat satu register? | Ya, REG-01 otomatis; Manajer bisa ganti | Migration `registered_devices.register_id` |
| D4 | Perlu serah terima shift? | Direvisi PO 25 Nov: tanpa serah terima. | H3 |
| D17, D18 Opsi C | Apakah orang harus tutup kasir sebelum keluar atau gantian? | D17 kembali berlaku dalam bentuk Revisi 6: wajib tutup laci sendiri saat Keluar Kasir; Ganti pengguna dari layar kunci tetap bebas. Opsi C lama tidak dihidupkan kembali. | H3R-c |
| D20 | Bolehkah orang berikutnya jual di laci yang sudah dibuka? | **Diputuskan PO: model B.** Bisa dengan `pos.sell`; tutup dengan `shift.close`. Lihat Revisi 5. | 3.5, 3.6, 5.4, 5.5 |
| D9b | Owner memakai PIN bawaan 123456 atau mengetik PIN sendiri sekali di akhir setup? | **Diputuskan PO: 123456** (risiko diterima, 3.4) | — |
| D19 | Pengingat PIN bawaan dan penanda di log aktivitas? | **Diputuskan PO:** (a) pengingat setiap masuk dengan PIN bawaan; (c) penanda untuk void, tutup kasir, tutup paksa, dan reset PIN (Revisi 4). | H1 |
| D9c | Setelah reset, PIN awal harus diganti? | **Diputuskan PO:** reset ke 123456, lalu pengguna harus menggantinya saat masuk berikutnya (Revisi 4). | H1 |
| D5 | Cabang baru boleh beda jenis usaha? | Boleh, default sama | Sudah didukung |
| D6 | Salin katalog ke cabang baru? | Ya, opsional | RPC baru |
| D7 | Absen otomatis saat masuk sesi? | Tidak | — |
| D8 | Notifikasi Owner? | Tunda | — |
| D9 | PIN bawaan wajib diganti? | **Diputuskan PO: tidak wajib.** Aturan PIN lemah hanya untuk PIN baru | Server: aturan PIN lemah + penanda PIN bawaan |
| D10 | Nomor WhatsApp + OTP saat daftar? | Simpan nomor dulu tanpa OTP; OTP menyusul bila sudah ada penyedia WhatsApp | OTP butuh layanan pihak ketiga berbayar |
| D11 | Verifikasi email wajib sebelum setup? | **Ditunda.** Verifikasi email tetap wajib. | Paket terpisah, dengan persetujuan hosted untuk `Confirm email` dan pemeriksaan H2/K3 (`amr` password). |
| D12 | Perangkat yang dipakai Owner untuk Masuk ikut jadi perangkat kasir? | **Diputuskan PO: opsi (a), selalu otomatis** | Flutter |

**Riwayat pilihan D18** (sebelum D20, ketika shift dianggap milik orang yang login):

| Opsi | Alur | Selisih kas | Kecepatan gantian |
|---|---|---|---|
| **A. Wajib tutup dulu** (isi 3.6 sekarang) | Bob Keluar Kasir → wajib Tutup Kasir (hitung uang) → John masuk → Buka Kasir | Jelas per orang | Paling lambat: setiap gantian harus menghitung uang |
| **B. Boleh keluar, shift Bob tetap terbuka** (seperti dialog majoo yang punya tombol "Logout Kasir") | Bob keluar tanpa tutup → John masuk → John **tidak bisa** berjualan, karena register sudah punya shift Bob dan server menolak penjualan di shift orang lain → Bob harus kembali menutup, atau Manajer menutup paksa | Jelas per orang | Gantian tetap tertahan; hanya menunda hitung uang |
| **C. Kunci layar untuk istirahat, tutup untuk gantian** | Istirahat: kunci layar, shift tetap berjalan. Gantian: wajib tutup shift di laci ini (K17), tanpa serah terima (D4). | Jelas per orang | Pengguna berikutnya mengetik modal sendiri |

Opsi B tidak membuat gantian lebih cepat. Karena satu register hanya boleh punya satu shift terbuka, dan penjualan hanya boleh di shift milik sendiri, John tetap harus menunggu shift Bob ditutup.

Opsi C sempat dipilih, lalu digantikan D20. Model B pada D20 bukan opsi B di tabel lama: John boleh langsung menjual di laci yang dibuka Bob.

---

## 13. Urutan pengerjaan

| Urutan | Paket | Server? |
|---|---|---|
| 1 | Merge `fix/open-shift-error` (pesan buka kasir, persiapan perangkat per cabang) | Tidak |
| 2 | **Alur masuk baru:** PIN, perangkat terhubung otomatis, drawer dan kunci layar (H1–H3). Laci bersama dan Keluar Kasir tanpa tutup mengikuti D20 (H3R-a lalu H3R-b). | Sebagian |
| 3 | Form daftar: usulan tambah WhatsApp dan pindahkan Nama Lengkap ke setup 1/2; centang syarat sudah ada | Ketentuan WhatsApp dan OTP masih terbuka (D10) |
| 5 | Penjagaan laci, laci aktif terakhir, dan daftar masuk (H4). Penetapan laci perangkat di server ditunda. | Ya |
| 6 | Dashboard laci yang belum ditutup (L2) | Sebagian |
| 7 | Log aktivitas Owner | Mungkin (RPC baca) |
| 8 | Cabang baru: salin katalog (D6) | Ya |

Paket yang menyentuh server mengikuti Fase A (lokal, PGlite) lalu Fase B (hosted, backup dan approval), sesuai `docs/QUALITY.md`.

---

## 14. Catatan serah terima untuk chat berikutnya

**Usang.** Catatan di bawah merekam kondisi pada 24 November 2026, bukan langkah kerja aktif. `fix/open-shift-error` dan `refactor/cart-screen` sudah masuk ke `master`. Lihat [docs/PLAN_ALUR_PRODUK.md](PLAN_ALUR_PRODUK.md) untuk status dan keputusan terbuka terbaru.

Kondisi repo per 24 November 2026, 23:30 (`D:\Etoong`):

| Branch | Status | Isi |
|---|---|---|
| `master` = `origin/master` | `88a7d66` | Maintenance struktur, split Rekap Kas dan pratinjau struk, perbaikan total checkout (pajak setelah diskon, kembalian dari total server, tap ganda, tagihan) |
| `fix/open-shift-error` | 2 commit di atas `master`, **belum di-merge**, branch aktif | `92e0245` pesan jelas saat buka kasir ditolak karena shift lain masih terbuka; `d90fd3e` layar "Menyiapkan perangkat ini" direset saat pindah cabang. Perlu dicoba di emulator lalu merge |
| `refactor/cart-screen` | 14 commit di atas `master`, **belum di-merge** | Lapis B/C pemecahan `cart_screen.dart` (2.084 → 1.285 baris tak kosong). Sudah diverifikasi lokal, perlu cek di perangkat (bayar, diskon, bebas pajak, simpan pesanan, cetak tagihan) |

Catatan lain:
- `skills-lock.json` di root repo tidak ter-track (dari instalasi skill `ponytail` di `.agents/skills`, bukan dari agen). Jangan di-commit.
- Isi `docs/screens/` (file prompt desain milik PO) hilang dari working tree saat langkah A14b. Hanya folder `_parts` kosong yang tersisa. Belum dipulihkan.
- Jam emulator mundur 10 hari (14 November), yang memengaruhi Rekap Kas dan laporan harian. Nyalakan waktu otomatis.
- Saat catatan ini dibuat, prompt kerja ada di `.superpowers/`: `prompt-maintenance.md` dan `prompt-split-large-files.md`. Dokumen alur sekarang ada di `docs/ALUR_PRODUK.md`.
- `cart_screen.dart` masih 1.285 baris tak kosong. Sisa pemecahan (input tunai, diskon, bebas pajak, tombol aksi) tercatat di `docs/QUALITY.md`.

Langkah berikutnya yang disepakati:
1. Coba `fix/open-shift-error` di emulator, lalu merge ke `master`.
2. Ikuti status H1–H3 pada `PLAN_ALUR_PRODUK.md` untuk PIN bawaan, alur masuk, drawer, dan kunci layar.
3. Keputusan yang masih terbuka untuk paket itu: D19 (pengingat dan penanda PIN bawaan). Keputusan lain yang menyangkut server (D2, D3, D15, D16) dikerjakan di paket berikutnya.
