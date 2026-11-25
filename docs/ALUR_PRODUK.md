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
| D15 | [PO, 25 November 2026] Kasir boleh ditugaskan di beberapa cabang dan memakai PIN yang sama. Belum diimplementasi; dikerjakan di H6a. | 4.1, 12 |
| K2 | [PO, 25 November 2026] Baris `user_pins` lama tidak ditandai PIN bawaan; semua baris lama `is_default = false`. Belum diimplementasi; dikerjakan di H1. | 3.4 |
| K13 | [PO, 25 November 2026] Setelah reset, pengguna masuk dengan 123456 lalu langsung mengikuti gate `needsPinChange` ke `/change-pin`; pengingat Ganti/Nanti tidak muncul pada kasus ini. Belum diimplementasi; dikerjakan di H1. | 3.4, 3.7 |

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
| Shift | Periode satu orang memegang satu laci, dari buka sampai tutup kasir. |

Prinsip:

1. **Email hanya sekali di awal.** Setelah itu semua orang, termasuk Owner, masuk dengan **pilih nama + PIN**.
2. **Perangkat terhubung otomatis** ke cabang saat Owner selesai daftar atau masuk. Pengguna tidak melihat langkah ini.
3. Data cabang saling terisolasi (stok, transaksi, kas, laporan). Satu orang hanya memegang satu laci pada satu waktu, di cabang mana pun.
4. **Owner memantau, karyawan menjalankan.** Owner tetap bisa membuka kasir dan berjualan, untuk UMKM yang Owner-nya ikut jaga kasir (keputusan D1).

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
| Owner | Pemilik akun: setup usaha dan outlet, perangkat, karyawan dan akses, langganan, laporan, log. **Bukan peran yang bisa dipilih untuk karyawan** dan tidak bisa dikurangi haknya | Bisa. Owner tampil di daftar PIN secara default sesuai D1, Revisi 4. |
| Manajer | Operasional harian: produk, harga, pembelian, opname, pengeluaran, mengawasi shift, void | Ya |
| Kasir | Jual, buka/tutup shift sendiri, kas masuk/keluar, catat pengeluaran laci | Ya |
| Gudang | Produk, pembelian, penerimaan barang, penyesuaian stok, hitung opname | Tidak |
| Staf | Lihat stok, hitung opname, absensi | Tidak |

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
| 2 | **Daftar akun** | Email, nomor WhatsApp, kata sandi, konfirmasi, centang syarat & kebijakan | Nama Lengkap, Email, Kata Sandi, Konfirmasi, dan centang syarat & kebijakan (`lib/screens/auth/register_screen.dart:210`) | Usulan: tambah nomor WhatsApp dan pindahkan "Nama Lengkap" ke setup 1/2 (sudah ada sebagai "Nama Pemilik Usaha"). Ketentuan WhatsApp dan OTP masih terbuka (D10). |
| 3 | Verifikasi email | Kode atau tautan ke email | Ada, wajib sebelum lanjut | **[D11]** wajib di awal, atau boleh lanjut dulu dan verifikasi belakangan |
| 4 | **Setup usaha 1/2** | Nama pemilik, nama usaha, jenis usaha (cari), lama beroperasi, lokasi | Ada | Tidak ada |
| 5 | **Setup usaha 2/2** | Stok on/off, pajak | Ada | Tidak ada |
| 6 | Persiapan sistem | Progres singkat | Ada | Di belakang layar, sekaligus menghubungkan perangkat (3.3) dan membuat entri karyawan Owner (3.4) |
| 7 | **Pilih Karyawan + PIN** | Kiri: logo dan nama cabang. Kanan: pilih nama (dropdown), PIN pad, teks "PIN awal: 123456" bila PIN belum diganti | Ada sebagai `/device-login` (daftar nama + PIN), tetapi hanya muncul bila perangkat sudah didaftarkan manual | Jadikan satu-satunya pintu masuk harian (3.5) |
| 8 | Ganti PIN | PIN awal tidak memaksa ganti PIN (D9, K1). Setelah reset, pengguna harus mengganti PIN saat masuk berikutnya (D9c). | Ada (`/change-pin`, `must_change_pin`) | Pengingat dan aturan reset mengikuti 3.4. |
| 9 | **Aplikasi** | Header: "Nama cabang · Nama karyawan", ikon gembok. Kasir langsung ke POS dengan popup "Halo Bob, sudah siap menerima pesanan? **Buka Kasir**" | Popup Buka Kasir sudah ada | Tujuan awal per peran mengikuti D1 di Revisi 4. |

### 3.3 Perangkat terhubung otomatis

**Sekarang:** Owner harus membuka Pengaturan › Perangkat, memasukkan kata sandi lagi, lalu keluar. Langkah ini tidak diketahui, jadi alur PIN tidak pernah muncul.

**Target:** setelah setup 2/2 selesai, atau setelah **Masuk** di perangkat baru, aplikasi langsung mendaftarkan perangkat ini ke cabang aktif:
- Nama otomatis **"Perangkat 1 · [nama usaha]"**, misalnya "Perangkat 1 · Toko Bib". Nomor dihitung per cabang dan memakai nomor terkecil yang belum dipakai perangkat aktif cabang itu (K11). Bisa diganti nanti di Pengaturan › Perangkat. Server membatasi nama perangkat 60 karakter, jadi nama usaha yang panjang dipotong.
- Register otomatis REG-01 **[D3]**.
- Kalau usaha punya lebih dari satu cabang saat **Masuk**, tampilkan satu pertanyaan: "Perangkat ini dipakai di cabang mana?"

**Syarat kata sandi:** jalur **Masuk** memenuhi syarat kata sandi dalam 5 menit terakhir karena Owner baru saja memasukkannya. [PO, 25 November 2026] Jalur daftar memakai K3: tanpa kata sandi ulang hanya jika pemanggil adalah Owner, SELURUH USAHA belum punya perangkat aktif di cabang mana pun (K14), dan setup cabang selesai kurang dari 30 menit. Di luar pengecualian itu, syarat 5 menit tetap berlaku. Setelah perangkat terhubung, aplikasi menutup sesi email dan membuka Pilih Karyawan + PIN (K4). Diimplementasi lokal (H2), belum di-deploy.

**Keputusan D12: opsi (a), selalu otomatis.** HP pribadi Owner yang dipakai untuk **Masuk** juga terhubung ke outlet, jadi karyawan bisa masuk dengan PIN di HP itu. Owner bisa mencabutnya di Pengaturan › Perangkat.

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
- Form tambah karyawan: PIN awal opsional dengan default 123456. Sekarang wajib diisi lewat PIN pad, ditambah PIN aktor.
- Server: `must_change_pin` tidak dinyalakan untuk PIN awal, baik PIN bawaan maupun PIN yang diketik Owner (D9, K1). Reset kembali ke 123456 dan menyalakan `must_change_pin` (D9c). Aturan PIN lemah berlaku saat pengguna memilih PIN baru. Penanda PIN bawaan dipakai untuk pengingat (a) dan log (c).

### 3.5 Satu layar untuk masuk, kunci, dan ganti karyawan

**Sekarang ada tiga layar:** `/device-login` (daftar nama + PIN), overlay kunci (PIN pengguna yang sama + "Ganti pengguna"), dan `/login` email.

**Target: satu layar "Pilih Karyawan + PIN"**, dipakai di tiga situasi:

| Situasi | Nama terpilih | Setelah PIN benar |
|---|---|---|
| Buka aplikasi | Karyawan terakhir yang memakai perangkat | Langsung lanjut, layar dan keranjang tetap seperti terakhir |
| Kunci layar (gembok atau kunci otomatis) | Karyawan yang sedang aktif | Kembali ke layar terakhir, keranjang tetap |
| Setelah Keluar Kasir | Kosong, pilih nama | Masuk sebagai orang yang dipilih |

Aturan:
- Pergantian pengguna dan buka kunci masih butuh koneksi (`verify_my_pin`). Buka kunci offline masuk PK-09.
- **Istirahat (kunci layar) tidak pernah memaksa tutup kasir.** Shift tetap berjalan, dan layar kunci hanya menerima PIN orang yang sama (D18 Opsi C).
- **Gantian orang** lewat Keluar Kasir, yang mewajibkan tutup shift sendiri di register perangkat. Setelah tutup dan cetak, kembali ke Pilih Karyawan + PIN tanpa serah terima (D4, K17).
- Bila pengguna aktif tidak hadir dan masih punya shift terbuka di register perangkat, **Bukan [nama]?** meminta PIN Pemilik atau peran dengan `shift.manage`. Pengawas langsung masuk; shift tetap terbuka dan bisa ditutup paksa (K5-impl). Jika daftar kosong, **Masuk dengan email** hanya menerima Pemilik cabang perangkat (K5-email). Tanpa shift sendiri di register itu, tombolnya tetap **Ganti pengguna**.
- Saat aplikasi dibuka kembali, sesi yang dipulihkan di perangkat bertoken langsung terkunci (K15). Jika offline, buka kunci setelah tersambung kembali. Kunci otomatis saat diam tetap tidak berjalan ketika offline.
- Lima PIN salah: orang itu terkunci 15 menit (sudah ada).
- Tautan kecil "Masuk dengan email" untuk Owner (pemulihan atau perangkat baru).

### 3.6 Drawer: Buka/Tutup Kasir dan Keluar Kasir

Mengikuti referensi majoo (screenshot PO): drawer punya **satu tombol kasir yang berganti sesuai status shift**, dan **Keluar Kasir** di paling bawah.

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
  Buka Kasir   ← bila belum ada shift
  Tutup Kasir  ← bila shift orang ini sedang berjalan
─────────────────────────
  Keluar Kasir
```

**Tombol Buka Kasir / Tutup Kasir**

| Status | Label | Aksi |
|---|---|---|
| Belum ada shift di register perangkat | **Buka Kasir** | Membuka sheet buka kasir yang sama dengan popup "Halo Bob…" di POS. Satu sheet, dua pintu masuk |
| Shift orang ini berjalan | **Tutup Kasir** | Alur tutup 4 langkah (5.5) |
| Shift orang lain berjalan di register ini | "Kasir dipakai Bob" (nonaktif) | Hanya Manajer/Owner yang melihat pilihan **Tutup paksa** (5.5) |
| Peran tanpa izin shift (Gudang, Staf) | Tidak tampil | |

**Keluar Kasir (keluar sesi)**

Aturan Keluar Kasir (K17): **tutup shift sendiri di laci perangkat ini sebelum keluar.** Shift di register atau cabang lain tetap terbuka. Tangani di laci itu lewat Tutup paksa atau pantau di dashboard shift menggantung (L2). Jika pengguna tidak hadir, ikuti K5. Penanggung jawab selisih tetap tercatat.

| Kondisi saat menekan Keluar Kasir | Yang muncul |
|---|---|
| Orang ini tidak punya shift berjalan | Konfirmasi "Yakin mau keluar?" → **Keluar** → layar Pilih Karyawan + PIN |
| Shift orang ini masih berjalan di laci perangkat | Dialog "Tutup kasir dulu sebelum keluar. Laporan kasir harus ditutup supaya uang laci bisa dicocokkan." Tombol **Tutup Kasir** dan **Batal**. Setelah tutup berhasil, kembali ke Pilih Karyawan + PIN; tanpa token, kembali ke Masuk. |
| Mau istirahat sebentar | Bukan Keluar Kasir. Pakai **Kunci layar** (ikon gembok); shift tetap berjalan |
| Offline dan shift masih berjalan | Tutup kasir butuh internet karena angka final dihitung server. Pesan: "Sambungkan internet untuk menutup kasir." Yang tetap bisa: **Kunci layar** |

Perbedaan dengan referensi: dialog majoo "Logout Kasir" memberi dua tombol, **Logout Kasir** dan **Tutup Kasir**, jadi kasir di sana tetap bisa keluar tanpa menutup laporan. Di Etoong pilihan keluar tanpa tutup sengaja dihilangkan.

**Kunci layar tetap ada**, terpisah dari Keluar Kasir:

| Aksi | Untuk | Shift | Tempat |
|---|---|---|---|
| Kunci layar | Istirahat sebentar, meninggalkan meja | Tetap berjalan | Ikon gembok di header, dan kunci otomatis setelah N menit |
| Keluar Kasir | Selesai bertugas, gantian dengan kasir lain | Harus ditutup dulu | Drawer bawah |

Layar kunci hanya dibuka dengan PIN orang yang sedang masuk. Untuk gantian biasa, gunakan Keluar Kasir dan tutup shift bila masih terbuka. [PO, 25 November 2026] Bila orang itu tidak hadir, gunakan **Bukan [nama]?** sesuai K5 di 3.5. Tindakan ini tidak menutup shift. Belum diimplementasi; dikerjakan di H3.

**Kasus yang perlu ditangani**

| Kasus | Penanganan |
|---|---|
| Kasir pulang tanpa keluar, atau aplikasi ditutup paksa | Shift tetap berjalan di server. Bila layar terkunci, gunakan K5. Kasir berikutnya melihat "Kasir dipakai Bob". Manajer menutup paksa (5.5), atau Bob kembali dan menutupnya |
| HP mati / baterai habis | Sama seperti di atas |
| Pesanan tersimpan yang belum dibayar | Tidak menghalangi tutup kasir. Pesanan tetap ada untuk shift berikutnya (perilaku sekarang) |
| Antrean sinkronisasi lokal | Antrean hanya berisi pesanan tersimpan (`lib/local/app_database.dart:47`), bukan penjualan. Penjualan offline baru masuk PK-09. |

**Lepaskan perangkat ini** ada di Pengaturan › Perangkat, khusus Pemilik bertoken, dengan kata sandi. Tanpa token, gunakan **Keluar**. Keduanya memakai aturan tutup shift K17.

**Perubahan dari sekarang:**
- Drawer sekarang hanya punya "Keluar Akun", yang langsung mengeluarkan akun Owner.
- Ganti dengan Buka/Tutup Kasir dan Keluar Kasir seperti di atas.
- Pindahkan "Keluar dari akun usaha" ke Pengaturan khusus Owner.
- Tutup kasir memakai `close_cash_shift_v3`. Daftar pengawas memakai `can_supervise` dari `device-employees`.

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

**Sekarang:** dialog "Buat cabang" di menu Cabang berisi nama, alamat, telepon, jenis usaha, dan stok on/off. Server (`create_branch`) otomatis:
- membuat register REG-01,
- menjadikan Owner anggota,
- menerapkan template kategori sesuai jenis usaha,
- menandai outlet siap pakai.

Celahnya:
- Pajak tidak ada di form, padahal defaultnya mati. Untuk mengaturnya, Owner harus pindah ke outlet baru dulu, lalu ke Pengaturan.
- Produk tidak bisa disalin dari outlet lain.
- Tidak ada langkah menugaskan karyawan.
- Kasir masih dibatasi satu outlet (aturan PK-06b; form mengunci pilihan cabang untuk peran Kasir). Target penugasan mengikuti D15 di Revisi 4.

#### Tahap A: Buat outlet (Owner, di mode pemilik)

Bentuknya wizard tiga langkah yang mirip setup usaha, supaya terasa familier:

| Langkah | Isi | Default |
|---|---|---|
| A1. Info outlet | Nama outlet, jenis usaha, provinsi/kota, alamat, telepon | Jenis usaha sama dengan outlet utama **[D5]** |
| A2. Pengaturan | Stok on/off, pajak on/off + tarif, katalog awal | Stok dan pajak meniru outlet utama. Katalog: pilih **"Salin produk dan kategori dari outlet X"** atau **"Mulai dari template jenis usaha"** **[D6]** |
| A3. Karyawan | Centang karyawan yang juga bertugas di outlet ini (Manajer multi-outlet), atau tambah karyawan baru | Owner otomatis ikut |
| Selesai | Ringkasan: "Outlet Cabang 2 siap. Pasang tablet di lokasi untuk mulai berjualan." | Tombol **Pasang tablet** |

Yang tetap otomatis di server: REG-01, Owner sebagai anggota, template kategori bila tidak menyalin.

#### Tahap B: Pasang tablet di outlet baru

| Cara | Langkah | Cocok untuk |
|---|---|---|
| **B1. Owner di lokasi** | Tablet baru → **Masuk** dengan email Owner → "Perangkat ini dipakai di outlet mana?" → pilih Cabang 2 → layar Pilih Karyawan + PIN Cabang 2 | Owner datang sendiri ke outlet |
| **B2. Kode pasang** (seperti kode perangkat Square) — **dipilih PO (D16)** | Owner: Pengaturan › Perangkat › **Buat kode pasang** untuk Cabang 2 → kode 6 karakter berlaku 48 jam → dikirim ke Manajer outlet → di tablet: **"Punya kode pasang?"** → masukkan kode → layar Pilih Karyawan + PIN | Owner tidak di lokasi; kata sandi Owner tidak perlu dibagikan |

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

[PO, 25 November 2026] D2: server sengaja menolak Buka Kasir jika orang yang sama masih punya shift terbuka di cabang lain. H4 memperjelas pesan dengan cabang, jam buka, dan arahan Tutup paksa oleh Manajer atau Pemilik. Aturan server tetap.

### 4.3 Owner dengan banyak cabang

- Tablet kasir terhubung ke cabangnya. Penugasan Kasir di beberapa cabang (D15) tidak mengubah cabang perangkat.
- Usulan D14: di mode pemilik, nama cabang di header bisa diketuk untuk memilih cabang yang dilihat, termasuk "Semua Outlet". Di mode kasir, pemilih cabang tidak tampil. D14 belum diputuskan.
- Laporan gabungan semua cabang sudah ada.

### 4.4 Sumber kerumitan sekarang, dan cara menyederhanakannya

| Sumber kerumitan sekarang | Penyederhanaan |
|---|---|
| Pemilih cabang muncul di menu semua pengguna yang punya akses ke lebih dari satu cabang, termasuk di tablet kasir | Mode kasir (masuk lewat PIN di perangkat outlet) **tidak punya** pemilih cabang. Hanya mode pemilik [D14] |
| Pindah cabang mengubah `profiles.store_id`, lalu memicu persiapan perangkat untuk cabang baru (layar "Menyiapkan perangkat ini" yang tadi macet) | Di perangkat kasir, cabang = cabang perangkat, ditetapkan saat masuk PIN (server sudah melakukannya di `device-login`, bagian 3a PK-06c). Tidak ada perpindahan manual |
| Shift terbuka di cabang lain menghalangi Buka Kasir | Disengaja (D2). H4 memperbaiki pesannya, bukan aturan shift. |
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
| Pemicu | Dua pintu ke **satu sheet yang sama**: popup "Halo Bob, sudah siap menerima pesanan? **Buka Kasir**" di POS, dan tombol **Buka Kasir** di drawer (3.6). Menu Shift Kasir hanya untuk riwayat |
| Register | Otomatis dari register perangkat **[D3]**. Dropdown hanya untuk Manajer |
| Isi | Modal awal opsional dengan nilai awal Rp0. Kasir mengetik sendiri bila ada modal. Catatan opsional. |
| Validasi server | Register milik cabang ini dan aktif; register belum punya shift terbuka; orang ini belum punya shift terbuka di seluruh usaha (D2). |
| Hasil | POS terbuka, header menampilkan "Shift berjalan" |

**Kepemilikan shift (keputusan PO):** shift milik orang yang masuk dengan PIN. Bob (Owner) membuka kasir → shift Bob. John (Kasir) membuka kasir → shift John. Penjualan, kas masuk/keluar, dan selisih tutup dihitung per shift itu.

Server **sudah** menegakkan aturan ini: transaksi hanya bisa masuk ke shift yang dibuka orang yang sedang login (`resolve_active_shift_v2`: `cs.opened_by = p_actor_id`). John tidak bisa berjualan di shift Bob.

**Soal "per 24 jam":** [PO, 25 November 2026] Batas 24 jam dipakai untuk pengingat, bukan penutupan otomatis. Belum diimplementasi; dikerjakan di L2.
- Shift tidak bisa ditutup otomatis oleh sistem, karena penutupan butuh orang yang menghitung uang fisik di laci. Kalau sistem menutup sendiri, selisih kas tidak pernah diketahui.
- Shift yang sudah berjalan lebih dari 24 jam, atau melewati tengah malam, ditandai **"Shift kemarin belum ditutup"**:
  - di POS, saat pemiliknya masuk, muncul ajakan menutupnya lebih dulu;
  - di dashboard Owner/Manajer, ditandai merah;
  - Manajer/Owner bisa menutup paksa dengan alasan dan PIN (5.5).
- Laporan harian tetap per tanggal (Asia/Jakarta). Shift yang melewati tengah malam dihitung ke tanggal transaksinya masing-masing, sama seperti sekarang.

### 5.4 Selama shift

| Kejadian | Aturan |
|---|---|
| Karyawan lain ingin memakai perangkat | Bob harus **Keluar Kasir**, yang mewajibkan tutup kasir (3.6). Bila Bob tidak ada dan layar terkunci, ikuti K5 sebelum Manajer menutup paksa. |
| Kunci layar | Shift tetap terbuka atas nama Bob; hanya Bob yang bisa membuka kunci |
| Keluar Kasir | Tutup dulu bila shift pengguna masih berjalan di laci perangkat ini (K17) |
| Kas masuk / keluar | Alasan wajib, masuk laporan tutup |
| Aplikasi ditutup | Shift tetap terbuka di server |

### 5.5 Tutup kasir

Sudah ada, 4 langkah: PIN → hitung uang → konfirmasi selisih (alasan bila selisih) → pratinjau dan cetak. Angka final dari server.

Tambahan:
- **Shift menggantung:** shift terbuka melewati pergantian hari ditandai merah di POS dan dashboard Owner/Manajer.
- **Tutup paksa** membutuhkan izin `shift.manage`, alasan, dan PIN. Tersedia di gate POS, kartu shift, serta drawer HP dan tablet.
- **Tanpa serah terima (D4):** uang fisik tercatat di laporan tutup yang dibekukan server. Setelah laporan dan cetak selesai, alur Keluar Kasir kembali ke Pilih Karyawan + PIN. Shift berikutnya mulai dari Rp0; kasir mengetik modal sendiri.

---

## 6. Transaksi (POS)

| Langkah | Aturan |
|---|---|
| Masuk POS | Wajib ada shift berjalan milik pengguna ini di register perangkat ini |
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
| Kasir | Mode ringkas: catat pengeluaran dari laci, lihat pengeluaran hari ini |
| Manajer, Owner | Ringkasan harian, riwayat 30 hari, kelola kategori, hapus pengeluaran hari ini |

Hari yang sudah lewat hanya-baca. Angka dari server.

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
| Dashboard | Penjualan hari ini, shift berjalan per cabang, shift menggantung, stok menipis |
| Laporan | Per cabang / semua cabang, register, shift, metode bayar; PDF/Excel (sudah ada) |
| Log aktivitas | **Belum ada layarnya.** Datanya sudah dicatat di `store_activity_log`: buka/tutup shift, void, ubah harga, pengaturan, pindah cabang, perangkat. Target: daftar kronologis dengan filter cabang, orang, jenis |
| Notifikasi | **[D8]** |

---

## 11. Perangkat

| Aksi | Siapa | Aturan |
|---|---|---|
| Terhubung | Otomatis | Setelah setup atau Masuk (3.3) |
| Ganti nama / register | Owner | Pengaturan › Perangkat |
| Cabut | Owner | Sesi di perangkat itu berakhir |
| Buka blokir massal | Owner | Bila banyak PIN salah |

---

## 12. Keputusan yang dibutuhkan

| ID | Pertanyaan | Usulan | Dampak |
|---|---|---|---|
| D1 | Owner tetap dipakai? Owner bisa jual dan buka kasir? | **Diputuskan PO:** Owner tetap bisa membuka kasir dan menjual. Daftar PIN, pengaturan "Tampilkan saya di kasir", dan tujuan awal mengikuti D1 di Revisi 4. | H1 (pengaturan), L1 (tujuan awal) |
| D13 | Tambah peran **Admin** (seperti majoo: wakil Owner dengan akses penuh kecuali langganan dan hapus usaha)? | Tunda. Manajer sudah mencakup operasional, dan Admin bisa ditambah setelah ada pengguna yang memintanya | Migration matriks izin bila ditambah |
| D15 | Kasir boleh bertugas di lebih dari satu outlet? | **Diputuskan PO:** boleh, dengan PIN yang sama (Revisi 4). Server masih membatasi Kasir ke satu outlet sampai H6a. | Server: ubah batas penugasan Kasir; sesuaikan form Karyawan |
| D16 | Perlu kode pasang tablet (tanpa Owner datang ke lokasi)? | Ya, setelah alur B1 berjalan | Server: tabel kode + fungsi penukaran |
| D14 | Siapa yang boleh pindah outlet di perangkat? | Hanya di tampilan Owner (dan Manajer multi-outlet) untuk **melihat** data. Perangkat kasir tidak pernah pindah outlet; pindah outlet perangkat = daftar ulang oleh Owner | Flutter: sembunyikan pemilih cabang di mode kasir |
| D2 | Larangan dua shift terbuka: per cabang atau seluruh usaha? | [PO, 25 November 2026] Per usaha. Satu orang hanya boleh punya satu shift terbuka. | Aturan tetap; H4 memperjelas pesan |
| D3 | Perangkat terikat satu register? | Ya, REG-01 otomatis; Manajer bisa ganti | Migration `registered_devices.register_id` |
| D4 | Perlu serah terima shift? | Direvisi PO 25 Nov: tanpa serah terima. | H3 |
| D17 | Boleh keluar tanpa tutup kasir dengan izin Manajer (PIN Manajer)? | Tidak lewat Keluar Kasir. Kasus pengguna tidak hadir mengikuti K5 di 3.5 dan 3.6. | H3 |
| D18 | Saat shift Bob masih berjalan, apakah John boleh masuk di tablet yang sama? | **Diputuskan PO: Opsi C** (tabel di bawah) | 3.5, 3.6, 5.4, 5.5 |
| D9b | Owner memakai PIN bawaan 123456 atau mengetik PIN sendiri sekali di akhir setup? | **Diputuskan PO: 123456** (risiko diterima, 3.4) | — |
| D19 | Pengingat PIN bawaan dan penanda di log aktivitas? | **Diputuskan PO:** (a) pengingat setiap masuk dengan PIN bawaan; (c) penanda untuk void, tutup kasir, tutup paksa, dan reset PIN (Revisi 4). | H1 |
| D9c | Setelah reset, PIN awal harus diganti? | **Diputuskan PO:** reset ke 123456, lalu pengguna harus menggantinya saat masuk berikutnya (Revisi 4). | H1 |
| D5 | Cabang baru boleh beda jenis usaha? | Boleh, default sama | Sudah didukung |
| D6 | Salin katalog ke cabang baru? | Ya, opsional | RPC baru |
| D7 | Absen otomatis saat masuk sesi? | Tidak | — |
| D8 | Notifikasi Owner? | Tunda | — |
| D9 | PIN bawaan wajib diganti? | **Diputuskan PO: tidak wajib.** Aturan PIN lemah hanya untuk PIN baru | Server: aturan PIN lemah + penanda PIN bawaan |
| D10 | Nomor WhatsApp + OTP saat daftar? | Simpan nomor dulu tanpa OTP; OTP menyusul bila sudah ada penyedia WhatsApp | OTP butuh layanan pihak ketiga berbayar |
| D11 | Verifikasi email wajib sebelum setup? | Tidak wajib di awal; tampilkan pengingat sampai diverifikasi. Pemulihan kata sandi butuh email terverifikasi | Pengaturan Supabase Auth + gate di router |
| D12 | Perangkat yang dipakai Owner untuk Masuk ikut jadi perangkat kasir? | **Diputuskan PO: opsi (a), selalu otomatis** | Flutter |

**Pilihan untuk D18** (satu tablet, satu laci, shift milik orang yang login):

| Opsi | Alur | Selisih kas | Kecepatan gantian |
|---|---|---|---|
| **A. Wajib tutup dulu** (isi 3.6 sekarang) | Bob Keluar Kasir → wajib Tutup Kasir (hitung uang) → John masuk → Buka Kasir | Jelas per orang | Paling lambat: setiap gantian harus menghitung uang |
| **B. Boleh keluar, shift Bob tetap terbuka** (seperti dialog majoo yang punya tombol "Logout Kasir") | Bob keluar tanpa tutup → John masuk → John **tidak bisa** berjualan, karena register sudah punya shift Bob dan server menolak penjualan di shift orang lain → Bob harus kembali menutup, atau Manajer menutup paksa | Jelas per orang | Gantian tetap tertahan; hanya menunda hitung uang |
| **C. Kunci layar untuk istirahat, tutup untuk gantian** | Istirahat: kunci layar, shift tetap berjalan. Gantian: wajib tutup shift di laci ini (K17), tanpa serah terima (D4). | Jelas per orang | Pengguna berikutnya mengetik modal sendiri |

Opsi B tidak membuat gantian lebih cepat. Karena satu register hanya boleh punya satu shift terbuka, dan penjualan hanya boleh di shift milik sendiri, John tetap harus menunggu shift Bob ditutup.

**Dipilih PO: Opsi C.**

---

## 13. Urutan pengerjaan

| Urutan | Paket | Server? |
|---|---|---|
| 1 | Merge `fix/open-shift-error` (pesan buka kasir, persiapan perangkat per cabang) | Tidak |
| 2 | **Alur masuk baru:** perangkat terhubung otomatis ("Perangkat 1 · [nama usaha]"), Pemilik masuk dengan PIN, drawer Buka/Tutup Kasir, Keluar Kasir (K17), dan kunci layar untuk istirahat | Sebagian: PIN bawaan, sambung perangkat, dan roster pengawas |
| 3 | Form daftar: usulan tambah WhatsApp dan pindahkan Nama Lengkap ke setup 1/2; centang syarat sudah ada | Ketentuan WhatsApp dan OTP masih terbuka (D10) |
| 4 | Register per perangkat dan pesan penolakan Buka Kasir (D2) | Ya |
| 5 | Register terikat perangkat (D3), satu pintu Buka Kasir | Ya |
| 6 | Shift menggantung dan tutup paksa | Sebagian |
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
