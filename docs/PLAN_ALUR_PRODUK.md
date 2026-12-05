# Plan dan Task Alur Produk Etoong

**Versi:** 1.2, 30 November 2026
**Sumber:** [docs/ALUR_PRODUK.md](ALUR_PRODUK.md), Revisi 3–5. Pemeriksaan kode awal memakai `master` `28d79ae`; baseline P0 adalah `6594abb`.
**Menggantikan:** `docs/plan_n_tasks.md` (master plan PK-01 sampai PK-08), dihapus di commit `6594abb`. Isinya masih bisa dibaca dengan `git show 28d79ae:docs/plan_n_tasks.md`. Pekerjaan yang belum selesai dari file itu dipindahkan ke bagian 6.

Dokumen ini menjadi acuan saat mengerjakan alur produk baru. Isinya: aturan paket, keputusan yang dipakai, urutan paket, task per paket, keputusan yang masih terbuka, format laporan, dan tabel pelacakan. Alasan produk (apa dan mengapa) ada di draf alur produk. Dokumen ini merujuk nomor bagiannya, misalnya "draf 3.4".

Prompt pengerjaan tidak disimpan di dokumen ini. Penyusun menyusunnya di chat untuk setiap paket, karena isinya bergantung pada kondisi repo dan jawaban keputusan saat itu.

---

## 1. Cara memakai dokumen ini

**Peran**
- **PO** mengerjakan paket di tempat lain (model coding atau developer), lalu mengirim laporan ke penyusun.
- **Penyusun (teman diskusi)** mereview laporan terhadap dokumen ini dan draf, lalu menjawab: lulus, atau daftar koreksi.

**Alur per paket**
1. Pastikan semua keputusan di baris "Keputusan sebelum mulai" paket itu sudah dijawab PO (bagian 7).
2. PO meminta prompt di chat. Penyusun mengecek kondisi repo, lalu menyusun prompt yang memuat aturan paket (bagian 2), jawaban keputusan yang berlaku, dan isi paket (bagian 5).
3. Model coding mengerjakan task berurutan, menjalankan gate, dan menulis laporan dengan format bagian 8.
4. Setelah review lulus, perbarui kotak centang dan tabel pelacakan (bagian 9).

**ID paket berdasarkan risiko.** Paket berisiko tinggi dikerjakan lebih dulu.

| Awalan | Arti | Kriteria |
|---|---|---|
| **P0** | Persiapan | Dokumen dan keputusan. Wajib selesai sebelum H1 |
| **H** | Risiko tinggi | Menyentuh autentikasi, PIN, perangkat, sesi, uang atau shift, migration yang mengubah aturan tulis, Edge Function, atau pengaturan hosted |
| **L** | Risiko rendah | Flutter saja, atau server yang hanya menambah kolom atau RPC baca tanpa mengubah aturan keamanan |

ID task memakai format `H1.T3`. Sebut ID ini di laporan.

---

## 2. Aturan paket (wajib masuk ke setiap prompt)

1. **Satu paket, satu tujuan.** Kerjakan hanya task paket itu. Temuan lain dicatat di laporan, tidak dikerjakan.
2. **HP dan tablet wajib.** Setiap layar yang dibuat atau diubah harus lolos HP dan tablet, portrait dan landscape, text scale 1.0, 1.5, dan 2.0, tanpa overflow. Tambahkan test layout di `test/layout/`. Target sentuh minimal 48 dp.
3. **Skill wajib:** `brainstorming` sebelum merancang, `ponytail` untuk perubahan terkecil yang menyelesaikan task, `antislop` untuk kode, komentar, dan teks layar, serta `ui-ux-pro-max` untuk setiap layar atau komponen. Sebutkan di laporan skill mana yang dipakai di task mana.
4. **Database:** paling banyak satu migration baru per paket atau sub-paket, forward-only. Nama migration melanjutkan timestamp dan nomor migration terakhir. Dilarang mengubah migration yang sudah ada. Perbarui array `expected` di `supabase/tests/migration_integrity.test.mjs` dan daftar objek di `supabase/tests/build_fresh_setup.mjs`. File test baru ditambahkan ke `test:phase2` dan `test:pglite` di `supabase/tests/package.json`.
5. **Fungsi yang didefinisikan ulang** harus mulai dari versi terakhirnya, bukan versi lama. Cari dengan `Select-String -Path supabase\migrations\*.sql -Pattern "FUNCTION public\.<nama>\("`, lalu pakai file dengan timestamp terbesar. Pertahankan `REVOKE` dan `GRANT`.
6. **Hosted:** dilarang `db push`, `migration repair`, `db reset`, deploy Edge Function, mengubah secret atau pengaturan Auth, dan mutasi data hosted tanpa approval eksplisit PO untuk tindakan itu. Urutan database: backup, preflight, dry-run, approval, push, verifikasi. Urutan rilis: database dulu, lalu Edge Function, lalu build aplikasi.
7. **Izin** selaras di empat tempat: matriks Blueprint 3.4, seed migration, `lib/config/permissions.dart`, dan test (`supabase/tests/role_permissions_parity.test.mjs`).
8. **Uang dihitung server.** Klien hanya menampilkan. Waktu "hari ini" atau "24 jam" dihitung dari jam server (Asia/Jakarta), bukan jam perangkat.
9. **Tampil berarti berfungsi.** Tombol atau menu baru harus bekerja dari ujung ke ujung. Jika belum, jangan ditampilkan.
10. **Test dulu.** Untuk setiap bug atau celah: test merah, lalu perbaiki sampai hijau. Laporkan keduanya.
11. **Gate lokal wajib:** `flutter analyze`, `flutter test`, `npm --prefix supabase/tests run test:pglite`, `npm --prefix supabase/tests run build:fresh`, `npm --prefix supabase/tests run smoke:fresh`, dan `npm run test:functions` bila Edge Function berubah. Jalankan `npm test` (`bash tool/verify.sh`) bila bash tersedia. Laporkan angka nyata dan baseline sebelum mulai.
12. **Git:** jangan commit atau push kecuali PO meminta. Jangan menyentuh `graphify-out/`, `.agents/`, dan `skills-lock.json`. Baca file sebelum mengeditnya dan jangan menimpa perubahan yang bukan milik Anda.
13. **Dokumentasi:** perbarui dokumen topik yang ada (`docs/QUALITY.md`, `docs/HISTORY.md`, `docs/DATABASE.md`, Blueprint bila aturan berubah). Jangan membuat laporan baru per sesi. Status yang dipakai: `implemented`, `verified locally`, `deployed`, `device tested`, `production ready`, secara jujur.
14. **Referensi desain:** ikuti alur dan praktik UX majoo (screenshot PO). Jangan salin merek, aset, atau teks promosinya.
15. **Ambiguitas produk:** tanya PO, jangan menebak. Keputusan teknis kecil boleh diambil; catat alasannya di laporan.
16. **Jangan mengklaim** `deployed`, `device tested`, `UAT passed`, atau `production ready` sebelum terbukti.
17. **Nama file baru (H3R dan seterusnya):** jelaskan isinya, bukan nama paket atau ID task. Contoh: `20261128000000_phase2_24_shared_register_shift.sql`, `phase2_24_shared_register_shift.test.mjs`, dan `SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md`. Jangan ganti nama migration atau test lama.

---

## 3. Keputusan yang dipakai

### 3.1 Keputusan PO dari alur produk (Revisi 3–5)

| ID | Keputusan | Draf |
|---|---|---|
| D1 | Pemilik tetap bisa berjualan. Revisi 6 membatalkan pilihan sembunyikan Pemilik. H4 memasukkan Pemilik ke daftar masuk meski nilai lama `show_owner_in_pos` salah. Perubahan tujuan awal per peran tetap di L1. | 1, 2, 3.2 |
| D4 | [PO, 25 November 2026] Tanpa serah terima. Setelah tutup dan cetak, Keluar Kasir kembali ke Pilih Karyawan + PIN; modal awal berikutnya tetap Rp0 dan diisi sendiri. K6 tidak berlaku. | 5.5 |
| D20 | Satu sesi kasir terbuka per laci. H3R-c di aplikasi dan H4 di server membatasi operasi baru ke pembuka. Koreksi mengikuti laci asal dan mencatat pelaku. Pemegang `shift.close` boleh menutup. Tanggal server Jakarta menentukan banner kasir kemarin. Keluar Kasir menutup laci sendiri, Ganti pengguna dari layar kunci tidak. K7 opsi b dan K15 tetap. | Revisi 6, 3.5, 3.6 |
| Gugur | D2 (batas per usaha), D18 Opsi C, K5, K5-impl, K5-email, dan K17 lama tidak dipakai. D17 kembali dalam bentuk baru. | Revisi 6 |
| D9 | PIN bawaan 123456 tidak wajib diganti; aturan PIN lemah hanya untuk PIN baru | 3.4 |
| D9b | Owner juga memakai 123456 | 3.4 |
| D12 | Perangkat yang dipakai Owner untuk Masuk selalu terhubung otomatis; bisa dicabut | 3.3 |
| D16 | Outlet tambahan dipasang dengan kode pasang (6 karakter, 48 jam) | 4.1 |
| — | Nama perangkat "Perangkat N · [nama usaha]" | 3.3 |
| — | Void boleh dengan PIN bawaan asal alasan diisi | 3.4 |
| — | Modal awal opsional, default 0 | 5.3 |
| K0 | [PO, 25 November 2026] Alur dan plan pindah ke `docs/ALUR_PRODUK.md` dan `docs/PLAN_ALUR_PRODUK.md` agar tercatat di git. | 14 |
| D9c | [PO, 25 November 2026] Reset memakai 123456 bila PIN dikosongkan, atau memakai PIN 6 digit yang dipilih bila tidak lemah. Pengguna harus mengganti PIN saat masuk berikutnya. Server: H1a; aplikasi: H1b. | 3.4, 3.7 |
| K1 | [PO, 25 November 2026] PIN awal yang diketik Owner tidak memaksa pengguna mengganti PIN. Hanya reset yang memaksa ganti PIN. Belum diimplementasi; dikerjakan di H1. | 3.4 |
| D19 | [PO, 25 November 2026] Pengingat "PIN Anda masih 123456. Ganti sekarang?" muncul setiap masuk dengan PIN bawaan, dengan tombol Ganti dan Nanti. Log menandai penggunaan PIN bawaan untuk void, tutup kasir, tutup paksa, dan reset PIN. Belum diimplementasi; dikerjakan di H1. | 3.4 |
| K3 | [PO, 25 November 2026] Perangkat pertama terhubung tanpa kata sandi ulang hanya jika pemanggil adalah Owner, usaha belum punya perangkat aktif, dan setup cabang selesai kurang dari 30 menit. Di luar itu disyaratkan kata sandi dalam 5 menit terakhir; Masuk memenuhi syarat ini. Direvisi K14: lingkupnya per usaha, bukan per cabang. Diimplementasi lokal di H2. | 3.3 |
| K14 | [PO, 25 November 2026] Pengecualian kata sandi K3 berlaku untuk seluruh usaha: bila usaha sudah punya perangkat aktif di cabang mana pun, perangkat baru di cabang lain tetap butuh kata sandi segar. Diimplementasi lokal di H2. | 3.3 |
| K4 | [PO, 25 November 2026] Setelah perangkat terhubung, tutup sesi email lalu buka Pilih Karyawan + PIN. Diimplementasi lokal di H2. | 3.3 |
| K15 | [PO, 25 November 2026] Sesi yang dipulihkan saat aplikasi dibuka di perangkat bertoken langsung terkunci. Saat offline, tunggu online untuk membuka kunci. Login baru dan sesi tanpa token tidak ikut dikunci. | 3.5 |
| D15 | [PO, 25 November 2026] Kasir boleh ditugaskan di beberapa cabang dengan PIN yang sama (`K22`–`K26`). Diimplementasi lokal di H6a (Fase A). | 4.1, 12 |
| K2 | [PO, 25 November 2026] Baris `user_pins` lama tidak ditandai PIN bawaan; semua baris lama `is_default = false`. Belum diimplementasi; dikerjakan di H1. | 7 |
| K13 | [PO, 25 November 2026] Setelah reset, pengguna masuk dengan PIN hasil reset lalu langsung mengikuti gate `needsPinChange` ke `/change-pin`, tanpa pengingat Ganti/Nanti. Gate dikerjakan di H1b. | 3.4, 3.7 |
| — | [PO, 25 November 2026] Uji PK-06b.T7 diganti: Owner lama tanpa PIN mendapat PIN bawaan tanpa menimpa PIN yang sudah ada. Jalur cadangan diuji terpisah bila dipertahankan. Uji hosted hanya setelah izin PO. Belum diimplementasi; dikerjakan di H1. | 6 |

### 3.2 Keputusan lama yang tetap berlaku

Dari master plan lama bagian 3 dan Blueprint. Tidak dibahas ulang di pengerjaan.

- Label peran di layar: Pemilik, Manajer, Kasir, Gudang, Staf. Tanpa peran kustom. Admin ditunda (D13).
- Hanya Pemilik yang memakai email dan kata sandi. Karyawan tanpa email, dibuat lewat Edge Function.
- PIN 6 digit. 5 PIN salah mengunci 15 menit, dihitung server.
- Kunci otomatis default 5 menit (1, 2, 5, 10, 15 menit, atau mati). Hitung waktu diam berhenti saat offline.
- Manajer boleh mengelola Kasir, Gudang, Staf. Reset PIN Pemilik, ubah email atau sandi, dan cabut perangkat tetap hanya Pemilik dengan kata sandi.
- Snapshot shift yang sudah ditutup tidak pernah berubah. Ledger append-only.
- Pembayaran: Tunai, EDC, Transfer. Navigasi: drawer di HP dan tablet.
- **Refund belum ada dan tetap kelas 2 (setelah UAT).** Keputusan D19c tentang transaksi berlaku untuk void, bukan refund.
- Buka kunci dan ganti pengguna saat offline masuk PK-09 (bagian 6).

### 3.3 Keputusan lama yang direvisi oleh draf

P0.T1 menyelaraskan Blueprint dan PRD dengan keputusan ini. Perilaku saat ini tidak berubah sampai paket terkait diimplementasikan.

| Keputusan lama | Sumber lama | Diganti oleh |
|---|---|---|
| PIN awal ditetapkan Pemilik dan wajib diganti saat pertama masuk (D-13) | Blueprint v0.19 baris 86, 206, 231, 496; matriks baris 46 | D9, D9b, K1. Wajib ganti hanya setelah reset (D9c) |
| Owner membuat PIN sendiri di `/set-pin` saat setup | PK-05b.T6 | D9b: Owner otomatis 123456 |
| Perangkat didaftarkan manual oleh Pemilik dengan kata sandi | master plan bagian 3, PK-06c.T1 | D12: terhubung otomatis setelah setup atau Masuk (H2), dan kode pasang (H5) |
| Pergantian orang mensyaratkan tutup kasir atau izin pengawas | H3, D18 C dan K5 | D20: sesi pengguna dan laci dipisahkan. K15 tetap berlaku. |
| Kasir hanya boleh ditugaskan di satu cabang (D-08) | PK-06b | D15 (H6a); diimplementasi lokal (`verified locally`) di H6a Fase A |

---

## 4. Peta paket dan urutan

```text
P0 -> H1 -> H2 -> H3 -> H3R-a -> H3R-b -> H3R-c -> H3R-d -> Detail karyawan -> H4 -> H3R-e -> H5 -> H6a -> H6b -> L1 -> L2 -> L3 -> L4 -> Perbaikan UAT putaran 2 -> UAT putaran 3 -> PK-09
```

Urutan mengikuti risiko: yang menyentuh keamanan dan uang dikerjakan lebih dulu, selagi data masih data uji. PO boleh menukar urutan selama kolom "Bergantung pada" dihormati. Contohnya, L1 bisa dikerjakan sebelum H5, karena L1 tidak bergantung pada H5.

| Paket | Nama | Draf | Server | Bergantung pada | Ukuran |
|---|---|---|---|---|---|
| **P0** | Persiapan dokumen dan keputusan | 12, 14 | Tidak | — | Kecil |
| **H1** | PIN bawaan 123456 | 3.4, 3.7 | Migration + Edge Function | P0 | Besar |
| **H2** | Perangkat terhubung otomatis | 3.1–3.3, 3.7, 11 | Migration | H1 | Sedang |
| **H3** | Sesi kasir: drawer, Keluar Kasir, kunci layar | 3.5, 3.6, 5.4, 5.5 | Migration + Edge `device-employees` | H2 | Besar |
| **H3R-a** | Laci bersama di server | 4.2, 5.3–5.5 | Migration | H3 | Sedang |
| **H3R-b** | Alur laci bersama di aplikasi | 3.5, 3.6, 5.3–5.5 | Tidak | H3R-a | Sedang |
| **H3R-c** | Masuk PIN dan Keluar Kasir | Revisi 6, 3.2, 3.5, 3.6 | Tidak | H3R-b | Sedang |
| **H3R-d** | Tampilan pemilih karyawan, PIN pad, dan panel Tutup Kasir | Revisi 6, 3.2, 3.5, 3.6 | Tidak | H3R-c | Sedang |
| **Detail karyawan** | Posisi, no. ponsel, NIP otomatis, email kontak | Dipaketkan setelah H3R-c | Migration + Edge `create-employee` | H3R-c | Sedang |
| **H4** | Penjagaan laci di server dan daftar masuk | 3.5, 4.2, 5.3–5.5 | Migration + `device-employees` + Flutter | H3R-c | Sedang |
| **H3R-e** | Satu layar masuk dan kunci | 3.5 | Tidak | H3R-d, H4 | Sedang |
| **H5** | Kode pasang perangkat | 4.1 tahap B | Migration + Edge Function baru | H2 | Besar |
| **H6a** | Kasir di lebih dari satu cabang | 4.1, 12 (D15) | Migration | H4 | Sedang |
| **H6b** | Wizard cabang baru dan salin katalog | 4.1 tahap A | Migration | H6a, H5 | Besar |
| **L1** | Layar masuk dan navigasi per peran | 3.2, 3.5, 4.3, 4.4 | Tidak | H3 | Sedang |
| **L2** | Shift menggantung dan dashboard Owner | 5.3, 5.5, 10 | Migration (RPC baca) | H4 | Sedang |
| **L3** | Form daftar | 3.2 baris 2–3 | Migration kecil; Auth bila D11 berubah | — | Kecil |
| **L4** | Log aktivitas Owner | 10 | Migration (RPC baca) | H1 | Sedang |
| **Perbaikan UAT putaran 2** | Sesi perangkat, Beranda, penjualan minus, PIN, pasang perangkat, dan pesan Auth | K39–K43 | Tidak | L4, UAT putaran 2 | Sedang |

---

## 5. Paket dan task

Setiap paket berisi: tujuan, keputusan sebelum mulai, task, test, syarat selesai, dan di luar lingkup. `[ ]` berarti belum, `[x]` berarti selesai dan terverifikasi lokal.

### P0: Persiapan dokumen dan keputusan

**Tujuan:** Blueprint, PRD, alur, dan plan ini tidak saling bertentangan sebelum kode diubah.

- [x] **P0.T1** Revisi [Blueprint](PRODUCT_BLUEPRINT.md) dan [PRD](PRD.md) sesuai bagian 3.3 dan keputusan PO bagian 7. Selaraskan prinsip step-up, baris matriks yang terdampak, A-01 sampai A-03, D-08, D-13, D-17, dan risiko PIN bawaan. Naikkan Blueprint ke v0.20 dan PRD ke v1.2.0; catat di `docs/HISTORY.md`.
- [x] **P0.T2** Koreksi [alur produk](ALUR_PRODUK.md):
  - 3.4 dan D19: "refund" diganti "void" (refund kelas 2).
  - 3.2 baris 2: centang syarat sudah ada (`register_screen.dart:210`); yang kurang hanya WhatsApp dan pemindahan Nama Lengkap.
  - 3.3: alasan "Owner baru saja memasukkan kata sandi" hanya benar untuk jalur Masuk. Untuk jalur daftar lihat K3.
  - 4.2 dan D2: perbaikan butuh RPC **dan** index `idx_cash_shifts_one_open_per_cashier`.
  - 5.1 butir 4: hapus, karena D1 sudah memutuskan Owner boleh membuka shift.
  - 5.3: modal awal default 0 sudah berjalan (`open_shift_sheet.dart:46`).
  - 5.5: tutup paksa sudah ada (gate POS dan kartu shift). Yang baru hanya pintunya di drawer.
  - 3.6 "Transaksi offline belum tersinkron": outbox lokal hanya berisi pesanan tersimpan (`app_database.dart:47`), jadi tidak ada penjualan yang menunggu sinkron sampai PK-09.
  - Bagian 14: tandai usang, rujuk ke `docs/PLAN_ALUR_PRODUK.md`; `fix/open-shift-error` dan `refactor/cart-screen` sudah di `master`.
- [x] **P0.T3** Pindahkan kedua dokumen ke `docs/ALUR_PRODUK.md` dan `docs/PLAN_ALUR_PRODUK.md` (K0). Ganti rujukan `plan_n_tasks.md` yang sudah dihapus di `docs/README.md` dengan tautan ke kedua dokumen. Rujukan di `docs/PK02_DESIGN.md`, `PK04A_DESIGN.md`, `PK05_DESIGN.md`, `PK08_DESIGN.md`, dan `docs/superpowers/plans/2026-11-17-pk04b-flutter-access-gates.md` dibiarkan sebagai riwayat.
- [x] **P0.T4** Catat jawaban PO 25 November di bagian 3.1 dan 7. Biarkan keputusan yang belum dijawab tetap terbuka. Catat rekomendasi untuk PK-06b.T7 di bagian 6.

**Syarat selesai:** Blueprint dan PRD selaras dengan keputusan PO, kedua dokumen tertaut di README, dan pemeriksaan Git serta encoding lulus. K2 tetap menunggu PO sebelum H1; K11 tetap menunggu PO sebelum H2.

---

### H1: PIN bawaan 123456

**Tujuan:** setiap orang baru, termasuk Owner, langsung bisa masuk dengan 123456 tanpa dipaksa mengganti PIN. PIN baru tidak boleh lemah. Server tahu siapa yang masih memakai PIN bawaan.
**Draf:** 3.4, 3.7, D9, D9b, D9c, D19.
**Keputusan sebelum mulai:** K2. D19, D9c, K1, dan pengaturan "Tampilkan saya di kasir" (D1, H1.T6b) sudah diputuskan.

**Kondisi sekarang (dicek ke kode):**
- `user_pins` (`phase2_12_pin_server_side.sql`) punya `pin_hash`, `must_change`, `failed_count`, `locked_until`. Belum ada penanda PIN bawaan.
- `create_employee_account` dan `link_employee_account` mengisi `must_change = TRUE` (`phase2_15_employee_accounts.sql` sekitar baris 655 dan 971).
- Edge Function `create-employee` mewajibkan `initial_pin` 6 digit dan meng-hash-nya dengan bcrypt (`supabase/functions/create-employee/handler.ts:31-41`, `index.ts:19`).
- `set_my_pin` hanya mengecek format `^[0-9]{6}$`. `change_my_pin` dan `set_employee_pin` belum punya aturan PIN lemah.
- Reset PIN di aplikasi memakai `verify_my_pin(p_purpose 'reset_pin')` lalu `set_employee_pin(p_employee_id, p_pin)` (`attendance_repository.dart:271-290`). Dialog meminta PIN baru diketik (`edit_employee_sheet.dart:311`).
- Owner tanpa PIN diarahkan ke `/set-pin` (`app_access.dart:110`).
- Daftar nama di perangkat hanya berisi orang yang punya baris `user_pins` (`private_device_employees`, `phase2_16_registered_devices.sql:629`).
- Tujuan PIN yang dikenal `verify_my_pin`: `reset_pin`, `close_shift`, `force_close_shift`, `void_transaction`.

**Server: migration `20261124000000_phase2_20_default_pin.sql`**
- [x] **H1.T1** Tambah `user_pins.is_default BOOLEAN NOT NULL DEFAULT FALSE`. Perlakuan untuk baris lama menunggu K2. Tulis fungsi privat `private_is_weak_pin(p_pin TEXT) RETURNS BOOLEAN`: benar untuk 123456, 000000, enam angka sama, dan urutan naik atau turun (012345 sampai 456789, 987654 sampai 543210).
- [x] **H1.T2** Terapkan aturan PIN lemah di `change_my_pin`, `set_my_pin`, dan `recover_my_pin` saat orang memilih PIN baru. Reset mengikuti H1.T5. Pesan galat tetap `23514`, misalnya "PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama." Setiap ganti PIN yang berhasil mengisi `is_default = FALSE` dan `must_change = FALSE`.
  [PO, 25 November 2026] `create_employee(p_name, p_pin)` tetap dua argumen tanpa `DEFAULT NULL` atau overload satu argumen. Kirim NULL atau string kosong untuk PIN bawaan; PIN yang diisi ikut aturan PIN lemah.
- [x] **H1.T3** Karyawan baru tanpa PIN dari Owner: `create_employee_account` (dan `link_employee_account` bila relevan) menerima penanda `p_is_default`. Bila benar, `is_default = TRUE` dan `must_change = FALSE`. PIN awal yang diketik Owner juga tidak menyalakan `must_change` (K1).
- [x] **H1.T4** RPC `ensure_owner_default_pin()`: hanya Owner toko aktif. Mengisi hash 123456 bila baris `user_pins` belum ada atau hash kosong, dengan `is_default = TRUE` dan `must_change = FALSE`. PIN yang sudah ada tidak ditimpa. Log `pin.default_created` hanya ditulis saat PIN diisi.
- [x] **H1.T5** Reset (D9c): `reset_user_pin` dan `set_employee_pin` memakai 123456 (`is_default = TRUE`) bila PIN kosong/NULL. PIN yang diisi dipakai bila 6 digit dan tidak lemah (`is_default = FALSE`); selain itu ditolak dengan `23514`. Reset selalu menetapkan `must_change = TRUE` dan mencatat `is_default` sesuai hasil di log. Bukti `reset_pin` wajib; PIN Pemilik tetap hanya bisa dipulihkan sendiri dengan kata sandi.
- [x] **H1.T6** Penanda ikut keluar: `get_my_pin_status` mengembalikan `is_default`; `private_device_employees` mengembalikan kolom `pin_is_default`. Catat di laporan bahwa daftar nama perangkat (butuh token perangkat) kini memberi tahu siapa yang masih memakai 123456. Ini sesuai draf 3.4 dan risikonya sudah diterima PO (D9b).
- [x] **H1.T6b** Pengaturan toko `show_owner_in_pos`, default benar (D1). `private_device_employees` menyembunyikan Owner bila salah. Tempat simpan: `stores.settings` atau kolom baru; pilih yang konsisten dengan `auto_lock`.
- [x] **H1.T7** Untuk D19c, `verify_my_pin` menyimpan `used_default_pin` di `pin_proofs`. Saat bukti dikonsumsi (`private_consume_pin_proof`), RPC void, tutup kasir, tutup paksa, dan reset menulis `detail.used_default_pin = true` ke `store_activity_log`.

**Edge Function**
- [x] **H1.T8** `create-employee`: `initial_pin` opsional. Bila kosong, hash 123456 dan kirim `p_is_default = true`. Bila Owner mengetik PIN awal, terapkan aturan PIN lemah untuk PIN yang dipilih. Perbarui test di `supabase/functions/tests/handlers.test.mjs`. `migrate-employee` mengikuti perilaku yang sama.
- [x] **H1.T9** `device-login` dan `device-employees`: teruskan `pin_is_default` di respons. `must_change_pin` tetap dihitung seperti sekarang. Tambah test di `supabase/functions/tests/device_login.test.mjs`.

**Flutter**
- [x] **H1.T10** Form tambah dan tautkan karyawan: tampilkan "PIN awal: 123456" dan pilihan "Pakai PIN lain". Jangan kirim `initial_pin` bila tidak diisi. PIN pelaku tetap wajib; galat PIN lemah muncul di form.
- [x] **H1.T11** Reset PIN (`team_screen.dart`): pilih "Kembalikan ke 123456" atau "Pakai PIN lain", lalu minta PIN pelaku. Pilihan bawaan mengirim `null`. Pengguna wajib mengganti PIN saat masuk berikutnya (D9c).
- [x] **H1.T12** Router tidak berubah. Saat `/set-pin` dibuka, `SetPinScreen` memanggil `ensure_owner_default_pin` sambil menampilkan indikator muat. Setelah RPC, muat ulang status PIN dan lanjutkan hanya bila `has_pin = TRUE`, bukan berdasarkan `created`. Jika RPC ditolak, gagal, atau PIN masih belum ada, tampilkan form PIN cadangan dengan pesan dan tombol coba lagi.
- [x] **H1.T13** Layar PIN perangkat (`device_login_screen.dart`): teks "PIN awal: 123456" hanya untuk orang dengan `pin_is_default`.
- [x] **H1.T14** D19a: setelah sesi Auth baru siap dengan PIN bawaan, tampilkan "PIN Anda masih 123456. Ganti sekarang?" sekali, dengan **Ganti** (`showChangePinSheet`) dan **Nanti**. Jangan ulangi setelah buka kunci, kembali ke aplikasi, atau pindah layar. `needsPinChange` tetap membuka `/change-pin` tanpa pengingat (K13).
- [x] **H1.T15** Tampilkan pesan server untuk PIN lemah pada ganti PIN wajib, ganti PIN opsional, pemulihan, dan form PIN cadangan.
- [x] **H1.T6b-UI** Pengaturan › Perangkat: tampilkan "Tampilkan saya di daftar kasir" hanya dengan `store.settings`. Simpan ke `stores.show_owner_in_pos`.

**Test**
- [x] **H1.T16** PGlite baru `supabase/tests/phase2_20_default_pin.test.mjs`, minimal:
  - karyawan baru tanpa PIN: masuk dengan 123456, `must_change` salah, `is_default` benar;
  - karyawan baru dengan PIN yang diketik Owner: `must_change` salah;
  - setiap pola PIN lemah ditolak saat memilih PIN baru;
  - ganti PIN mematikan `is_default`;
  - reset: PIN kosong memakai 123456, PIN kuat yang diisi dipakai, PIN lemah ditolak; setiap reset yang berhasil mewajibkan ganti PIN;
  - `ensure_owner_default_pin` idempoten, menolak non-Owner, dan tidak menimpa PIN yang ada;
  - `pin_is_default` ikut di daftar perangkat;
  - void dengan PIN bawaan menulis `used_default_pin`.
- [x] **H1.T17** Flutter: test form karyawan tanpa PIN, dialog reset, teks PIN awal, dialog pengingat, router Owner tanpa PIN, dan layout HP/tablet untuk layar yang berubah.
- [x] **H1.T18** Dokumen: `docs/DATABASE.md` (kolom dan RPC baru), `docs/QUALITY.md` (gate), Blueprint matriks baris 33 dan 46. Siapkan paket review `db push` beserta urutan deploy: migration, lalu `create-employee`, `migrate-employee`, `device-employees`, `device-login`, lalu build aplikasi.

**Syarat selesai:** semua test di atas hijau; gate lokal lulus; tidak ada jalur di server yang menyimpan PIN lemah hasil ketikan orang; Owner baru dan lama tanpa PIN tidak perlu mengisi form PIN cadangan di jalur normal.
**Di luar lingkup:** perangkat terhubung otomatis (H2), layar log (L4), PIN offline (PK-09).

---

### H2: Perangkat terhubung otomatis

**Tujuan:** Owner tidak pernah melihat langkah "daftarkan perangkat". Setelah setup atau Masuk, perangkat langsung terhubung ke cabang dan layar Pilih Karyawan + PIN muncul.
**Draf:** 3.1–3.3, 3.7, 11, D12.
**Keputusan:** K3 direvisi K14 (per usaha), K4, K11 (per cabang, [PO, 25 November 2026]).

**Kondisi sekarang (diimplementasi lokal, belum di-deploy):**
- `register_device(p_name, p_token_hash)` tetap dua parameter dengan `CREATE OR REPLACE` agar ACL `authenticated` lama bertahan (`phase2_22`).
- Tanpa `amr` password ≤5 menit, pendaftaran hanya boleh bila Owner, SELURUH USAHA belum punya perangkat aktif di cabang mana pun (K14), dan `onboarding_completed_at` cabang aktif kurang dari 30 menit (K3). Selain itu `Masuk ulang dengan kata sandi` (`42501`).
- Nama otomatis `Perangkat N · [organizations.name]` (atau `stores.name` bila nama usaha kosong). N = nomor terkecil ≥1 yang belum dipakai perangkat aktif cabang itu, dibandingkan dengan `lower(btrim(name))` seperti unique index. Nama dipotong `left(..., 60)` lalu `btrim` tanpa memotong emoji.
- Pendaftaran mengunci baris `organizations` bila ada, lalu baris `stores` cabang aktif (`FOR UPDATE`), sebelum cek AMR, K3/K14, batas laju, dan penomoran.
- `p_name` kosong/NULL = nama otomatis; `p_name` diisi = 1–60 karakter. Batas laju tetap.
- `store_activity_log` mencatat `'device.registered'` dengan `detail = {name, path: 'password' | 'first_device'}`.
- Flutter: `DeviceService.registerDevice({name, password})` (keduanya opsional, nama diambil dari respons server); penanda sambung di memori; state router `needsDeviceConnect`; layar `/device-connect`; tombol perangkat dihapus dari `setup_complete_screen.dart`; Pengaturan › Perangkat menerima nama kosong dan menyebut cabang aktif.

**Task**
- [x] **H2.T1** Server, `private_has_fresh_password_amr(p_max_seconds INTEGER)`: logika `private_assert_password_amr` versi boolean. `REVOKE ALL ... FROM PUBLIC, anon, authenticated`. Probe klaim JWT di hosted dihapus dari paket ini; klaim diuji di PGlite dengan helper sesi uji.
- [x] **H2.T2** Server, migration `20261126000000_phase2_22_device_auto_register.sql`: `register_device` menerapkan K3 + K14, nama otomatis K11, kunci baris `organizations` lalu `stores`, log `device.registered`, dan mengembalikan `{device_id, name}`.
- [x] **H2.T3** Flutter: `DeviceService.registerDevice` menerima nama dan kata sandi opsional, memakai nama dari respons server.
- [x] **H2.T4** Flutter: penanda sambung di memori `{pending, branchChosen}` dipasang di `AuthNotifier.signIn` dan di `SystemPreparationScreen._finished` jalur setup; dibersihkan saat sukses, Lewati, `signOut`, dan saat perangkat sudah bertoken.
- [x] **H2.T5** Router `app_access.dart`: state `needsDeviceConnect` dievaluasi setelah `needsPin`/`needsPinChange`; hanya untuk sesi email Owner, penanda aktif, dan perangkat tanpa token. Saat penanda aktif, router menunggu peran tersedia. Redirect `location == '/device-connect' ? null : '/device-connect'`; route didaftarkan di `app_router.dart`.
- [x] **H2.T6** Layar `/device-connect`: jalur setup berjudul "Sistem siap"; jalur Masuk dengan lebih dari satu cabang aktif menanyakan cabang lewat sheet (cabang aktif terpilih), memindahkan cabang bila perlu, lalu mendaftarkan tanpa nama/kata sandi. Galat 42501 membuka isian kata sandi; 53400 menampilkan waktu tunggu; offline dan galat lain memakai pesan aman. Semua galat punya "Lewati untuk sekarang" dan teks bahwa perangkat bisa dihubungkan nanti di Pengaturan › Perangkat.
- [x] **H2.T7** `setup_complete_screen.dart`: tombol "Daftarkan perangkat ini" dan "Lewati" dihapus.
- [x] **H2.T8** Pengaturan › Perangkat: nama boleh kosong ("Kosongkan untuk nama otomatis"); judul/subjudul daftar menyebut nama cabang aktif; alur kata sandi tetap.
- [x] **H2.T9** Test PGlite `phase2_22_device_auto_register.test.mjs` (a–k: jalur password, first_device, 30 menit, K14 lintas cabang, pencabutan, non-Owner, penomoran, 60 karakter + emoji, dua cabang nama sama, log, ACL) dan test Flutter (router, layar tiap keadaan, `registerDevice` tanpa nama/kata sandi, `setup_complete` tanpa tombol perangkat, nama kosong). Layout HP/tablet untuk `/device-connect` semua keadaan dan sheet pilih cabang.
- [x] **H2.T10** Dokumen (`DATABASE.md`, `QUALITY.md`, `PLAN_ALUR_PRODUK.md`, `ALUR_PRODUK.md`, `PRODUCT_BLUEPRINT.md`) dan paket review `docs/H2_DB_PUSH_REVIEW.md`. Tidak dijalankan.

**Syarat selesai:** Owner baru menyelesaikan setup lalu langsung melihat layar Pilih Karyawan + PIN dengan dirinya di daftar (PIN 123456 dari H1); Masuk di perangkat baru menghasilkan hal yang sama; semua jalur gagal punya jalan keluar.
**Di luar lingkup:** kode pasang (H5), register per perangkat (H4), drawer dan Keluar Kasir (H3), tata letak dua kolom PIN (L1).

---

### H3: Sesi kasir: drawer, Keluar Kasir, kunci layar

Riwayat H3. Untuk aturan aktif setelah D20, lihat H3R. K15 tetap berlaku.

**Tujuan:** istirahat mengunci layar tanpa menutup shift. Keluar Kasir wajib menutup shift sendiri pada laci perangkat ini; setelah tutup tidak ada serah terima.
**Draf:** 3.5, 3.6, 5.4, 5.5. **Keputusan:** D2, D4, D17, D18 Opsi C, K5-impl, K5-email, K15, K17. K6 tidak berlaku.

**Task**
- [x] **H3.T1** Migration `20261127000000_phase2_23_device_supervisor_flag.sql`: roster privat menambah `can_supervise`; ACL tertutup untuk anon/authenticated/PUBLIC.
- [x] **H3.T2** Edge `device-employees` meneruskan flag dan ID cabang untuk K5-email; tes PGlite dan Edge lokal lulus. Fase B selesai pada 26 November 2026: v3 diterapkan ke Etoong Dev dan smoke hosted H3 lulus 6/6.
- [x] **H3.T3** Satu provider `OpenShiftGateState` untuk drawer dan POS, dengan nama pembuka dari roster bila tersedia. Tidak ada RPC baru.
- [x] **H3.T4** Drawer HP dan tablet: tindakan kasir sesuai status, Tutup paksa sesuai izin, Kunci layar, dan Keluar Kasir.
- [x] **H3.T5** Keluar Kasir mengikuti K17; saat shift sendiri terbuka, keluar hanya setelah sheet Tutup Kasir berhasil. Offline mempersilakan kunci atau batal. Tujuan keluar mengikuti token.
- [x] **H3.T6** K5-impl menggunakan PIN pengawas dan K5-email memakai klien Auth terpisah. Shift awal tetap terbuka; pengguna tanpa shift tetap dapat mengganti pengguna.
- [x] **H3.T7** K15 mengunci sesi awal yang dipulihkan di perangkat bertoken, tanpa mengunci login baru atau sesi tanpa token.
- [x] **H3.T8** Token dan ID perangkat disimpan serta dihapus bersama. Format token lama tetap terbaca.
- [x] **H3.T9** Pengaturan menghapus Keluar Akun; Pemilik bisa melepas perangkat dengan kata sandi, atau Keluar tanpa token. K17 tetap berlaku.
- [x] **H3.T10** Dokumen dan [paket review `db push`](H3_DB_PUSH_REVIEW.md) disiapkan untuk migration lalu deploy `device-employees`, baru build H3.

**Syarat selesai:** shift sendiri di laci perangkat harus ditutup sebelum keluar, kecuali pergantian pengawas K5. Shift lain tidak menghalangi keluar (K17); tetap menghalangi Buka Kasir orang yang sama (D2).
**Di luar lingkup:** register per perangkat dan perbaikan pesan D2 (H4), pengingat shift menggantung (L2), pemilih cabang dan layout layar PIN reguler (L1), PIN offline (PK-09).

---

### H3R: Laci bersama (D20)

**Tujuan:** buka dan tutup sekali per laci. Ganti orang tanpa memutus penjualan atau menghilangkan nama pelaku transaksi.

**H3R-a: server**

Implementasi, gate lokal, push `20261128000000`, dan smoke hosted 9/9 tercatat di [QUALITY](QUALITY.md#h3r-a-laci-bersama-di-server-fase-a) dan [paket review](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md). Rilis migration sebelum build H3R-b.

- [x] **H3R-a.T1** Checkout dan kas masuk/keluar mengikuti laci, bukan pembuka. Pertahankan `cashier_id` pelaku, isolasi cabang, dan indeks satu shift per register; lepas indeks per orang.
- [x] **H3R-a.T2** Baca ringkasan dan laporan sesuai izin cabang. Hitung `is_stale` dari tanggal Jakarta. Tutup dengan `shift.close` dan bukti PIN; terima `force_close_shift` untuk build lama.
- [x] **H3R-a.T3** Pengeluaran memilih register yang dikirim atau satu-satunya laci terbuka; void dan pengembalian kas mendahulukan laci asal. Ledger tidak berubah.
- [x] **H3R-a.T4** Uji PGlite merah lalu hijau, perbarui regresi lama dan ekspektasi skrip hosted (cek sintaks saja). Jalankan gate lokal.
- [x] **H3R-a.T5** Selaraskan dokumen dan siapkan [paket review `db push`](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md). Fase A tanpa akses hosted. Rilis migration sebelum build H3R-b.

**H3R-b: Flutter (diimplementasi lokal, belum dirilis)**

- [x] **H3R-b.T1–T4** POS, pembayaran, dan drawer memakai status laci yang sama. Popup Buka Kasir satu ketukan dengan modal Rp0, bisa ditutup. Banner kasir kemarin mengikuti `is_stale` dari server.
- [x] **H3R-b.T5–T7** Keluar Kasir dan Ganti pengguna tidak menutup laci dan tidak memerlukan pengawas. K15 dan Lepaskan perangkat ini tetap. Tutup Kasir memakai satu alur PIN `close_shift`; laporan mencatat pembuka dan penutup.
- [x] **H3R-b.T8** Pilihan laci disimpan per instalasi dan cabang. Satu laci aktif dipakai otomatis; pilih bila lebih dari satu. Pengaturan › Perangkat dapat mengubah pilihan. Nol laci tetap membuka POS tetapi menahan pembayaran.
- [x] **H3R-b.T9–T12** Kas masuk/keluar di Rekap Kas, pengeluaran mengirim ID laci, riwayat di Laporan › Tutup Kasir, menu dan rute lama dihapus, serta istilah tampilan dan ekspor diperbarui.

Nama file yang diganti:

| Semula | Sekarang |
|---|---|
| `open_shift_gate_provider.dart` | `cash_register_status_provider.dart` |
| `open_shift_gate.dart` | `open_cash_register_popup.dart` |
| `cashier_session_actions.dart` | `cash_register_actions.dart` |
| `open_shift_sheet.dart` | `opening_cash_sheet.dart` |
| `shift_close_flow_sheet.dart` | `close_cash_register_flow_sheet.dart` |
| `shift_closed_dialog.dart` | `cash_register_closed_dialog.dart` |
| `shift_close_report_view.dart` | `close_report_view.dart` |
| `cash_shift_movement_sheet.dart` | `features/rekap_kas/widgets/cash_in_out_sheet.dart` |
| `cash_shift_history_tile.dart` | `screens/reports/widgets/close_report_history_tile.dart` |
| `cash_shift_detail_sheet.dart` | `screens/reports/widgets/close_report_detail_sheet.dart` |
| `rekap_kas_shift_hint.dart` | `rekap_kas_open_register_hint.dart` |

**H3R-c: Flutter, masuk PIN dan Keluar Kasir (diimplementasi lokal, belum dirilis)**

- [x] **H3R-c.T1** Muat ulang daftar saat layar masuk tampil, setelah keluar dan mutasi karyawan, serta saat ditarik.
- [x] **H3R-c.T2** Satu layar pilih karyawan dan PIN: HP satu kolom, tablet dua. Ingat pilihan terakhir; hapus jika tidak lagi ada. Pakai daftar server apa adanya. Akun terkunci menampilkan “Terkunci. Coba lagi beberapa saat lagi.” tanpa hitung mundur.
- [x] **H3R-c.T3** Kirim saat digit keenam untuk masuk, buka kunci, Tutup Kasir, void, dan bukti PIN aktor. Pembuatan, perubahan, dan pemulihan PIN tetap memakai tombol.
- [x] **H3R-c.T4** Bedakan laci yang dibuka pengguna aktif dan laci yang dibuka orang lain.
- [x] **H3R-c.T5** Pada laci yang dibuka orang lain, tahan jual, pembayaran, kas masuk/keluar, dan pencatatan pengeluaran. Tawarkan Tutup Kasir sesuai izin. Banner `is_stale` tetap tampil.
- [x] **H3R-c.T6** Keluar Kasir harus menunggu penutupan laci sendiri berhasil. Saat luring tawarkan Kunci layar; jika status belum diketahui, tawarkan muat ulang. Ganti pengguna dari layar kunci tidak menutup laci perangkat terhubung.
- [x] **H3R-c.T7** Hanya Pemilik melihat Pengaturan › Keluar. Perangkat bertoken dilepas dengan kata sandi setelah aturan tutup dipenuhi; sesi email tanpa token keluar biasa.
- [x] **H3R-c.T8** Hapus pengaturan sembunyikan Pemilik dari Flutter. Kontrak dan tes roster server tidak berubah sampai H4.

Tidak ada rename; `device_login_screen.dart` tetap layar masuk perangkat.
Dialog input Perangkat dipakai ulang dari `device_input_dialog.dart`.

**Di luar lingkup H3R-c:** perubahan server H4, dashboard lintas cabang L2,
PIN luring PK-09, dan paket berikutnya, **Detail karyawan**: posisi, no. ponsel,
NIP otomatis, dan email kontak.

**H3R-d: Flutter, tampilan pemilih karyawan, PIN pad, dan panel Tutup Kasir (diimplementasi lokal, belum dirilis)**

Fase A. Flutter, tes, dan dokumen saja. Tidak ada migration, SQL, Edge Function,
atau perubahan alur bisnis.

- [x] **H3R-d.T1** Pemilih karyawan menjadi menu berjangkar tepat di bawah field, selebar field, bertinggi terbatas, dan bisa digulir. Pencarian bisa diketik; pilihan ditandai; akun Terkunci tampil tetapi tidak bisa dipilih. Memilih nama memindahkan fokus ke PIN pad dan mengosongkan PIN. Pilihan terakhir, teks PIN awal, daftar kosong, dan muat ulang tetap.
- [x] **H3R-d.T2** Baris bawah PIN pad selalu `C | 0 | ⌫`. Hapus semua dan hapus digit nonaktif saat PIN kosong atau loading. Mode `submitOnComplete` tanpa tombol kirim, loading di area status; mode manual memakai tombol lebar Lanjut yang aktif saat PIN lengkap.
- [x] **H3R-d.T3** Semua pintu Tutup Kasir memakai panel yang sama lewat `showCloseCashier`. Tablet lebar ≥600 memakai dialog tengah maksimal 720 dengan tinggi hampir penuh dan sudut membulat; HP memakai halaman penuh. Tidak bisa ditutup dengan geser atau ketuk luar; X/Batal menutup, Back Android meminta konfirmasi bila sudah ada isian. Panel menampilkan X di kiri, `Tutup Kasir • [nama pengguna aktif]`, kolom Buka Kasir/Tutup Kasir dengan tanggal dan jam Indonesia, prompt PIN, PIN pad terpusat, dan indikator langkah. Langkah PIN, hitung uang, konfirmasi, pratinjau, dan hasil sukses `true` tetap.

Rename: `close_cash_register_flow_sheet.dart` → `close_cash_register_panel.dart`,
kelas `CloseCashRegisterFlowSheet` → `CloseCashRegisterPanel`. Perannya bukan lagi
sheet. Tidak ada rename lain.

**Pemakai `PinPad(` yang diperiksa:** `device_login_screen.dart`,
`close_cash_register_panel.dart`, `lock_host.dart`, `void_pin_prompt.dart`,
`attendance_clock_sheet.dart`, dan `pin_pad_sheet.dart`. Mode otomatis tetap
untuk masuk, buka kunci, Tutup Kasir, void, dan bukti PIN aktor; pembuatan,
penggantian, dan pemulihan PIN tetap manual.

**Di luar lingkup H3R-d:** status laci, aturan Keluar Kasir, payload, server,
dan paket H4.

**H3R-e: Flutter, satu layar masuk dan kunci**

**Keputusan PO, 27 November 2026 ([alur 3.5](ALUR_PRODUK.md#35-masuk-dengan-pin-kunci-layar-dan-ganti-karyawan)):**
Masuk, kunci, dan ganti karyawan memakai dropdown Pilih Karyawan dan PIN pad
yang sama. Fase A mencakup Flutter, tes, dan dokumen.

- [x] **H3R-e.T1** Ekstrak kolom merek, dropdown, petunjuk PIN awal, hitung mundur, dan PIN pad ke `EmployeePinEntryPanel`. `/device-login` dan layar kunci memakai panel itu.
- [x] **H3R-e.T2** Saat terkunci, pilihan awal adalah karyawan aktif. PIN sendiri memakai `verify_my_pin` agar sesi dan keranjang tetap. PIN karyawan lain memakai `device-login`; aturan laci H3R-c/H4 tetap berlaku untuk sesi baru. Back Android ditahan. PIN salah, akun terkunci, sesi dicabut, dan offline mendapat penanganan sesuai kondisi.
- [x] **H3R-e.T3** K15 menampilkan panel yang sama dengan sesi terakhir terpilih. Jika pemeriksaan gagal, tombol “Sesi belum dapat diperiksa. Coba lagi.” tetap tersedia.
- [x] **H3R-e.T4** Sesi email tanpa token menampilkan satu nama, yaitu pengguna aktif, dan membuka kunci lewat `verify_my_pin`.
- [x] **H3R-e.T5** Hapus overlay gembok dan tombol “Ganti pengguna”. Timer otomatis, kunci manual dari drawer/POS, dan `lockProvider` tetap.

**Bukti:** [gate lokal dan matriks HP/tablet](QUALITY.md#h3r-e-satu-layar-masuk-dan-kunci).

**Detail karyawan: Fase A, posisi, no. ponsel, NIP, email kontak**

**Keputusan PO, 27 November 2026:** kolom detail karyawan ditambahkan tanpa
mengubah alur masuk. Email kontak hanya untuk kontak, bukan email Auth.

- [x] **Detail karyawan.T1** Migration `20261130000000`: empat kolom opsional, CHECK format, unique NIP per organisasi tanpa melihat kapital, helper nomor otomatis, trigger, backfill, `update_employee_profile`, dan `list_team_members` dengan `home_store_id`.
- [x] **Detail karyawan.T2** NIP otomatis `2 huruf + 2 digit tahun Jakarta + 4 digit urut` per organisasi, contoh `BO260001`. NIP kosong saat tambah memakai nomor otomatis; NIP kosong saat ubah mempertahankan nomor lama.
- [x] **Detail karyawan.T3** Edge `create-employee` memvalidasi dan menormalkan posisi, no. ponsel, NIP, dan email kontak, lalu mengirim named argument. Email Auth tetap email internal.
- [x] **Detail karyawan.T4** Form tambah dan Ubah data memakai validasi yang sama; daftar menampilkan NIP dan posisi bila ada.
- [x] **Detail karyawan.T5** Ubah data hanya untuk karyawan yang berkantor di cabang aktif; detail karyawan lintas cabang tetap terlihat.
- [x] **Detail karyawan.T6** ~~Layar `/settings/karyawan` membuka landscape di HP seperti layar PIN.~~ Dicabut oleh keputusan orientasi PO (29 November 2026, L1.T6): HP selalu portrait di semua layar.

**Bukti:** [gate lokal dan matriks layout](QUALITY.md#detail-karyawan-fase-a-27-november-2026).
Paket review `db push`: [EMPLOYEE_PROFILE_DETAILS_DB_PUSH_REVIEW.md](EMPLOYEE_PROFILE_DETAILS_DB_PUSH_REVIEW.md).
Fase B deployed ke Etoong Dev pada 27 November 2026. Migration
`20261130000000` dan Edge `create-employee` v3 sudah aktif.
[Smoke dan regresi hosted](QUALITY.md#detail-karyawan-fase-b-27-november-2026)
lulus. Build aplikasi masih menunggu rilis.

---

### H4: Penjagaan laci di server dan daftar karyawan

**Keputusan PO, 26 November 2026:** opsi (ii), D1 dibatalkan, dan K7 opsi b. Fase A menyiapkan satu migration forward-only, Edge `device-employees`, dan perubahan kecil Flutter. Lihat [gate lokal](QUALITY.md#h4-penjagaan-laci-dan-daftar-karyawan-fase-a) dan [paket review `db push`](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md).

- [x] **H4.T1** Batasi jual, kas masuk/keluar, dan pengeluaran baru ke pembuka laci. `shift.manage` tidak memberi pengecualian. Void dengan izin yang ada dan hapus pengeluaran dengan `expenses.manage` tetap mengikuti laci serta mencatat pelaku koreksi. Pratinjau, penutupan, ringkasan aktif, ringkasan per laci, dan laporan tetap dapat diakses pemegang `shift.close`. Satu orang boleh membuka beberapa laci berbeda.
- [x] **H4.T2** `set_register_active` menolak penonaktifan laci aktif terakhir di cabang. K7 tetap mengatur perlakuan aplikasi jika data lama memiliki nol laci aktif.
- [x] **H4.T6** Daftar perangkat memasukkan Pemilik dan mengabaikan `show_owner_in_pos`. Kolom tetap ada. `private_device_employees` dan Edge `device-employees` membawa `locked_until` (ISO 8601 atau `null`).
- [x] **H4.T8** Tampilkan sisa waktu kunci PIN di HP dan tablet serta muat ulang daftar saat waktunya habis. Build server lama tanpa batas waktu tetap mendapat pesan H3R-c. Tampilkan pesan server untuk laci orang lain dan laci aktif terakhir.
- [x] **H4.T11** Verifikasi lokal, perbarui smoke untuk Fase B, dan siapkan paket review `db push`. Urutan rilis: migration, `device-employees`, build aplikasi.

**Fase B:** migration `20261129000000` dan `device-employees` v4 sudah `deployed ke Etoong Dev` pada 27 November 2026. Verifikasi baca-saja lulus. Smoke hosted PK-06c, QA Laci Bersama, H3, H1 ulang, H2, dan PK-06a lulus. PK-04a 9/10 dengan satu bug tes absensi UTC/Jakarta yang sudah diketahui. Cleanup dan rekonsiliasi akhir selesai. Build aplikasi belum dirilis. [Paket review H4](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md#regresi-hosted-lanjutan)

**Ditunda:** H4.T3–T5 dan bagian penetapan dari H4.T9–T10 (`registered_devices.register_id`, RPC penetapan, respons `device-login`, dan tesnya). H4.T7 dan bagian satu pintu Buka Kasir dari H4.T9–T10 di luar pekerjaan Fase A ini. Nomor migration paket berikutnya mengikuti versi terakhir saat paket itu dimulai.

---

### H5: Kode pasang perangkat

**Tujuan:** tablet di outlet lain bisa dipasang tanpa membagikan kata sandi Owner.
**Draf:** 4.1 tahap B, D16.
**Keputusan PO:** K8, K18–K21, D3, dan K7.

**H5a, server:** migration `20261201000000_phase2_27_device_pairing_codes.sql`.
- [x] **H5.T1** Tabel `device_pairing_codes` menyimpan hash, cabang, waktu berlaku 48 jam, pembuat, pencabut, dan perangkat hasil tukar. RLS aktif; akses lewat RPC dan Edge.
- [x] **H5.T2** `create_pairing_code(p_store_id)` hanya untuk Pemilik dengan kata sandi segar. Maksimal lima kode aktif per cabang. Kode `ABC-DEF` ditampilkan sekali; `list_pairing_codes` hanya menampilkan ID dan waktu. `revoke_pairing_code` tanpa kata sandi.
- [x] **H5.T3** Penukaran mengunci kode, memeriksa masa berlaku, cabang aktif, dan peran pembuat. Fungsi memakai inti `register_device` untuk nama otomatis (H2.T2), menandai kode terpakai dalam transaksi yang sama, dan mencatat audit. D3 tetap berlaku; perangkat memilih laci sesuai K7.

**Edge Function baru `device-pair`**
- [x] **H5.T4** `device-pair` menerima kode dan hash token tanpa sesi. Semua masukan dikenai batas 5/IP dan 100 global per 15 menit sebelum validasi. Kegagalan kode atau token memberi status dan isi yang sama. Sukses mengembalikan `device_id`, `name`, dan `store_id`.

**H5b, Flutter**
- [x] **H5.T5** Selamat datang membuka **Punya kode pasang?**. Isi atau tempel enam karakter, lalu ketuk **Pasang**. Aplikasi menyimpan token setelah respons sukses dan membuka `/device-login` untuk cabang tujuan.
- [x] **H5.T6** Pengaturan › Perangkat untuk Pemilik: pilih cabang bila ada beberapa cabang aktif milik Pemilik, konfirmasi kata sandi, lalu tampilkan kode dan batas berlaku sekali dengan Salin dan Bagikan. Daftar per cabang bisa dimuat ulang dan kode bisa dicabut dengan konfirmasi tanpa kata sandi.
- [x] **H5.T7, server lokal** Tes PGlite dan Edge untuk izin, kode benar/salah, kedaluwarsa, dua penukaran berurutan, kode dicabut, cabang nonaktif, dan batas laju.
- [x] **H5.T7, Flutter** Tes layanan, widget, dan [matriks layout](QUALITY.md#h5b-kode-pasang-flutter) HP/tablet, portrait/landscape, skala teks 1.0/1.5/2.0, target sentuh ≥48 dp.
- [x] **H5.T7, Fase B** Dua penukaran serentak pada koneksi terpisah (kasus h hosted: satu 200, satu 400 seragam, satu perangkat, satu audit konsumsi).
- [x] **H5.T8, lokal** [Gate dan bukti](QUALITY.md#h5a-kode-pasang-server) serta [paket review `db push` dan keamanan](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md). Deploy `device-pair` selesai di Fase B.

**Fase B:** migration `20261201000000` dan Edge `device-pair` sudah `deployed ke Etoong Dev` pada 27 November 2026. Verifikasi baca-saja lulus (40 migration, CHECK 7 kind, 216 fungsi, ACL sesuai, 8 perangkat identik). Smoke hosted kode pasang lulus penuh (a–j, kasus i membuktikan gateway menormalkan `X-Forwarded-For`), lalu regresi PK-06c, shared-register-shift, H2, H3, H1, PK-06a, employee-profile-details, dan PK-04a lulus. [Bukti Fase B](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md#bukti-fase-b). Build aplikasi belum dirilis.

**Syarat selesai:** tablet baru bisa masuk ke daftar nama cabang tujuan hanya dengan kode. Server menolak pemakaian ulang dan membatasi tebakan sesuai K19.

---

### H6a: Kasir di lebih dari satu cabang

**Tujuan:** satu Kasir dengan satu PIN bisa bertugas di beberapa cabang.
**Draf:** 4.1, 12 (D15).
**Keputusan PO:** D15, K22–K26 sudah diputuskan.

- [x] **H6a.T1** Cari semua penegakan "Kasir hanya boleh memiliki satu branch aktif" di versi fungsi terakhir (`phase2_15_employee_accounts.sql:186, 856, 1178`, `phase2_26_employee_profile_details.sql:222`). Migration `20261202000000_phase2_28_employee_multi_branch_access.sql` mendefinisikan ulang fungsi-fungsi tersebut tanpa batas Kasir satu cabang, menambah sinkronisasi `store_members` (`K22`), backfill idempoten (`K23`), pencabutan sesi perangkat lintas cabang (`K24`) & saat cabang dicabut (`K25`), dan menonaktifkan seluruh cabang saat akun dinonaktifkan.
- [x] **H6a.T2** Pastikan daftar nama perangkat, `device-login`, dan `private_device_align_store` memakai penugasan per cabang via `store_members`, sehingga Kasir masuk ke cabang perangkat, `profiles.store_id` menjadi B, dan K24/K26 berlaku tanpa mengubah Edge Function.
- [x] **H6a.T3** Form karyawan (`team_member_form.dart`, `team_screen.dart`, `team_providers.dart`, `employee_service.dart`): pilihan cabang untuk Kasir dibuka dengan teks bantu `"Satu PIN berlaku di semua cabang yang dipilih."`, pesan galat langkah kedua jelas, dan `Ubah peran & cabang` memakai `homeStoreId`.
- [x] **H6a.T4** Test PGlite (`phase2_28_employee_multi_branch_access.test.mjs`, pembaruan 3 test di `phase2_15`): Kasir di dua cabang, K24, K25, K26, ubah peran, nonaktif/aktif, backfill. Test Flutter (`team_screen_test.dart`, `employee_pin_payload_test.dart`) dan layout (`team_member_form_multi_branch_layout_test.dart`: 36 kombinasi HP/tablet).
- [x] **H6a.T5** Dokumen (`PRODUCT_BLUEPRINT.md`, `ALUR_PRODUK.md`, `DATABASE.md`, `QUALITY.md`, `PLAN_ALUR_PRODUK.md`) dan paket review [`EMPLOYEE_MULTI_BRANCH_ACCESS_DB_PUSH_REVIEW.md`](EMPLOYEE_MULTI_BRANCH_ACCESS_DB_PUSH_REVIEW.md). (Catatan test hosted `hosted_pk06b_smoke_test.mjs` test 9a & invariant 2 disesuaikan; tidak dijalankan di Fase A).

---

### H6b: Wizard cabang baru dan salin katalog

**Tujuan:** outlet baru siap jual tanpa pindah-pindah layar.
**Draf:** 4.1 tahap A, D5, D6.
**Keputusan sebelum mulai:** D5, D6, K9, K28, K29, K30.

**H6b-a: server (Fase B selesai; migration `20261203000000` diterapkan ke Etoong Dev).**

- [x] **H6b.T1** Server, migration `20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql`: `create_branch` versi baru (9-arg, 4 parameter opsional di akhir `DEFAULT NULL`) menerima provinsi, kota, dan pengaturan pajak (aktif dan tarif), dengan default pajak meniru cabang aktif pemanggil (`current_store_id()`). Pertahankan perilaku lama: REG-01, Owner sebagai anggota, `apply_business_template`, jenis usaha boleh berbeda (`D5`), `onboarding_state` `'ready'`, log `branch.created`.
- [x] **H6b.T2** RPC `copy_catalog(p_from_store, p_to_store)`: hanya Pemilik di kedua cabang (dan sesi perangkat aktif bila jalur device), hanya ke cabang satu usaha yang katalognya masih kosong, dalam satu transaksi dengan kunci `FOR SHARE`/`FOR UPDATE`. Salin semua produk (aktif & nonaktif) beserta harga, kategori, SKU/barcode, unit, dan `image_url` sesuai K9. Stok tidak disalin (mulai dari `0`, nol baris `stock_movements`). Idempoten bila dijalankan ulang (`catalog.copied`). Dicatat di log.

**H6b-b: Flutter dan tes wizard. Fase B H6b-a selesai; wizard ikut build 4 untuk UAT putaran 2.**

- [x] **H6b.T3** Penugasan karyawan (`K28`) memakai `update_employee_access` dengan daftar akhir cabang lama ditambah cabang baru, `p_role = NULL`, dan `p_store_id` cabang asal karyawan.
- [x] **H6b.T4** Flutter: pembuatan cabang memakai wizard 3 langkah (Info outlet, Pengaturan dan katalog, Karyawan) dan ringkasan dengan **Coba lagi** per langkah dan **Pasang tablet** ke kode pasang (H5). Dialog ubah cabang tetap.
- [x] **H6b.T5** Test PGlite (`phase2_29_branch_wizard_and_catalog_copy.test.mjs`, H6b-a) serta unit, widget, dan layout Flutter untuk keempat tampilan wizard di H6b-b.
- [x] **H6b.T6** Dokumen lokal dan [paket review `db push`](BRANCH_WIZARD_AND_CATALOG_COPY_DB_PUSH_REVIEW.md) diperbarui. Fase B selesai (migration `20261203000000` di `Etoong Dev`, smoke a–h dan 9 regresi lulus). Rilis Flutter ikut build gabungan L1–L4.

---

### L1: Layar masuk dan navigasi per peran

**Tujuan:** layar Pilih Karyawan + PIN sesuai draf, tujuan awal sesuai peran, dan tablet kasir tanpa pemilih cabang.
**Draf:** 3.2 baris 7 dan 9, 3.5, 4.3, 4.4, D1, D14.
**Keputusan PO:** D14, K10, K31, K32, K33. Pemilik tetap bisa berjualan (D1).

- **L1.T1** Dipindah ke H3R-c.T2. Tidak ada tautan masuk dengan email pada layar PIN perangkat.
- [x] **L1.T2** Setelah masuk, `/home` menunggu izin lalu mengarahkan Kasir ke `/pos`, Pemilik dan Manajer ke `/dashboard` dengan tombol ke POS, serta Gudang dan Staf ke menu utama pertama yang diizinkan selain Beranda dan Kasir (`/products` saat ini). Membuka Beranda dari menu tetap menuju `/dashboard`.
- [x] **L1.T3** `MainShell` menampilkan satu header "Nama cabang · Nama karyawan" dengan gembok. Nama cabang membuka halaman Cabang bagi pengelola di mode pemilik.
- [x] **L1.T4** Perangkat bertoken memakai mode kasir. Untuk peran selain Pemilik, drawer menyembunyikan menu Cabang dan blok Cabang aktif, dan `/branches` mengarahkan ke tujuan awal peran. Pemilik tidak dibatasi di perangkat mana pun (K35 final, dikerjakan di L4). Layar sambung perangkat menjelaskan kapan memilih Lewati. Token yang gagal dibaca tidak menawarkan sambung otomatis.
- [x] **L1.T5** Uji tujuan per peran dan header. Uji layar PIN (HP dan tablet, nama terpilih, dropdown panjang) tercakup di H3R-c.
- [x] **L1.T6** Orientasi seluruh aplikasi (keputusan PO, 29 November 2026): HP hanya portrait, tablet hanya landscape, tanpa pengecualian. `OrientationPolicy` memakai `view.display.size / devicePixelRatio`. Commit `58a103b`. Penambahan `/pos` landscape di HP dibatalkan.
- [x] **L1.T7** Perbaikan cold start orientasi: `physicalSize` bernilai 0×0 saat aplikasi baru dibuka sehingga tablet tampil portrait dengan letterbox. Dibaca dari ukuran layar fisik dan diterapkan sebelum dan sesudah frame pertama. Commit `8af5d78`; terbukti di emulator tablet.

**Status:** `implemented`, `verified locally`, dan sudah di git (`5706e38`, `58a103b`, `8af5d78`; tanpa server). Build 2003/4003 terpasang di Xiaomi dan emulator tablet. `device tested` sebagian: UAT putaran 1 (30 November 2026) lulus untuk A, C, D, E, F, L, M, R. Temuan UAT putaran 1 menjadi **L1.T8** dan **L1.T9**.

- [x] **L1.T8** Layar hitam saat masuk dengan nama karyawan lain (UAT putaran 1, skenario H): direproduksi dan diperbaiki lokal (`verified locally`, menunggu konfirmasi build 4 di Xiaomi): (1) `MainShell.scaffoldKey` statis diganti `_scaffoldKey` per-instance; (2) `ShellRoute`, `/auth-loading`, dan `/permission-loading` memakai `NoTransitionPage` agar `_CustomNavigator` tidak bertumbukan `GlobalObjectKey` saat keluar-masuk shell; (3) provider turunan non-`autoDispose` diubah ke `autoDispose` dan `isOwnerRole(ref.watch(currentRoleProvider))` agar tidak memanggil `setState()` saat `build`/`LayoutBuilder`.
- [x] **L1.T9** Temuan UAT N dan P: Pemilik di perangkat bertoken tidak melihat menu Cabang dan belum bisa membuat cabang. Diselesaikan K35 final di L4 (`verified locally`). Belum terbukti di perangkat; diuji ulang di UAT setelah build 4.

**Sisa agar L1 selesai:** build 4 terpasang di Xiaomi pada 1 Desember 2026. Uji ulang L1.T8/L1.T9 dan UAT B, G, I, J, K, O, Q masih menunggu. Emulator tablet `Pixel_Tablet` (`emulator-5554`) gagal cold boot dalam 5 menit pada percobaan terakhir (`sys.boot_completed` kosong, `/data` 88% penuh / sisa 699 MB). Pemulihan dengan `-wipe-data -partition-size 8192` memerlukan approval PO.

---

### L2: Shift menggantung dan dashboard Owner

**Tujuan:** Owner dan Manajer dapat melihat laci yang belum ditutup pada dashboard.
**Draf:** 5.3 "Kasir kemarin belum ditutup", 5.5, 10.
**Status:** `Deployed ke Etoong Dev` (Fase B gabungan 30 November 2026, `db push hosted = Ya` lewat migration `20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql`, SHA-256 `14FDDB2D…E5649`; smoke hosted `fb0a6df2` lulus). `K34` dan `K35 final` berlaku. Nomor task L2.T2 sengaja kosong: banner kasir kemarin dikerjakan di H3R-b.

**Sisa agar L2 selesai:** uji perangkat dengan build 4 (UAT G dan O).

- [x] **L2.T1** RPC baca `list_open_shifts(p_store_ids UUID[] DEFAULT NULL)` untuk `reports.view` atau `shift.manage`. Isinya: cabang, register, pembuka, `opened_at`, dan `is_stale` menurut tanggal server di Asia/Jakarta. Banner POS masuk H3R-b.
- [x] **L2.T3** Dashboard Owner dan Manajer: kartu laci yang masih terbuka per cabang dengan penanda bila dibuka sebelum hari ini dan tautan Tutup Kasir.
- [x] **L2.T4** Test PGlite (tengah malam Jakarta, izin, banyak cabang). Test Flutter dan layout.

---

### L3: Form daftar

**Tujuan:** form daftar sesuai draf tanpa mengisi nama dua kali.
**Draf:** 3.2 baris 2–3, D10, D11.
**Keputusan sebelum mulai:** D10, D11, K12.
**Status:** L3.T1, L3.T2, dan L3.T5 `Deployed ke Etoong Dev` (`db push hosted = Ya` lewat `20261204000000` pada 30 November 2026; smoke hosted butir `a` lulus, butir `d` signup WhatsApp ditunda ke UAT B/Q/T). L3.T3 menunggu PO. L3.T4 ditunda menunggu approval hosted.

**Sisa agar L3 selesai:**
- Uji daftar dengan dan tanpa WhatsApp di perangkat menggunakan build 4 (UAT B/Q/T).
- **PO menyediakan teks dan URL** Ketentuan Layanan dan Kebijakan Privasi. Sampai ada, centang memakai teks asli dan tidak ada tautan (aturan 9: jangan tampilkan tautan mati).
- D11 (verifikasi email tidak wajib) tetap paket terpisah L3.T4. Paket itu tidak menghalangi L3 dinyatakan selesai.

- [x] **L3.T1** `register_screen.dart`: hapus "Nama Lengkap". Pastikan `profiles.full_name` tetap terisi dari "Nama Pemilik Usaha" di setup 1/2 (`save_business_info`). Bila tidak, perbaiki di migration paket ini.
- [x] **L3.T2** Ikuti D10 dan K12 setelah dijawab. Simpan nomor WhatsApp (08 atau +62, 10–15 digit) tanpa OTP lewat migration `20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql` (nama lama `phase2_28_owner_whatsapp` sudah diganti).
- [x] **L3.T3** Pastikan tautan syarat dan kebijakan di centang yang sudah ada membuka halaman yang benar. Bila belum ada halamannya, catat untuk PO; jangan tampilkan tautan mati. Teks dan URL final masih menunggu PO; belum ada tautan dipasang.
- [ ] **L3.T4** Ditunda. Bila D11 = tidak wajib: gate `emailUnverified` di `app_access.dart` diganti banner pengingat, dan Lupa kata sandi meminta email terverifikasi. Mematikan "Confirm email" di Supabase Auth hosted butuh approval tersendiri. Catat dampaknya ke H2: sesi dari daftar akan membawa `amr` password. Paket terpisah; gate, layar verifikasi, dan pengaturan Auth hosted tidak disentuh paket ini.
- [x] **L3.T5** Test form dan layout.

---

### L4: Log aktivitas Owner dan akses penuh Pemilik (K35 final)

**Tujuan:** Pemegang `reports.view` dapat melihat siapa melakukan apa, di cabang mana (tervalidasi lokal via `20261205000000_phase2_31_activity_log_overview.sql`); Pemilik mendapat akses penuh cabang di perangkat apa pun (K35 final).
**Draf:** 3.3, 4.3, 4.4, 10.

**Kondisi sekarang:** `Deployed ke Etoong Dev` (`db push hosted = Ya` pada 30 November 2026 lewat Fase B gabungan `20261204000000` + `20261205000000`, smoke hosted `fb0a6df2` dan 9/10 suite regresi lulus; `pk04a` belum dijalankan). Bukti lengkap ada di [`ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md`](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md). Menunggu uji perangkat build 4 (UAT putaran 2).

- [x] **L4.T1** Migration `20261205000000_phase2_31_activity_log_overview.sql` (SHA-256 `53C35764…9534`): RPC `list_activity_log(p_store_ids, p_actor_id, p_actions, p_before_created_at, p_before_id, p_limit, p_exclude_actions)` dengan paginasi keyset (`created_at`, `id`), audit & strip kunci sensitif, dan keputusan indeks berbasis `EXPLAIN`. (`verified locally`)
- [x] **L4.T2** Layar Log Aktivitas (`lib/features/activity_log/`): daftar kronologis per hari Jakarta, filter cabang, pelaku, dan 6 kelompok jenis (K38), label & ringkasan whitelist Indonesia tanpa JSON mentah (K37), badge "PIN bawaan" (D19c), serta akses penuh Pemilik & penanda header "Bukan cabang perangkat" (K35 final). (`verified locally`)
- [x] **L4.T3** Menu Log Aktivitas untuk `reports.view`, selaras di `app_navigation.dart`, `route_access_policy.dart`, `app_router.dart`, dan test parity. (`verified locally`)
- [x] **L4.T4** Test PGlite (`phase2_31_activity_log_overview.test.mjs`, 29 kasus) serta unit, provider, widget, dan layout Flutter (`activity_log_test.dart` 12/12, `activity_log_layout_test.dart` 30/30 kombinasi, dan pembaruan K35). (`verified locally`)
- [x] **L4.T5** Filter *Lainnya* (K38) dipindah ke server via parameter ketujuh `p_exclude_actions TEXT[] DEFAULT NULL` dan helper `actionFilterForGroups` di klien tanpa penyaringan ulang di memori. Test merah -> hijau di PGlite, unit/provider Flutter, dan layout 6 kombinasi chip *Lainnya*. (`verified locally`)
- [x] **L4.T6** Subquery satu baris `LEFT JOIN LATERAL` pada `employees` (prioritas `is_active DESC, created_at DESC, id DESC LIMIT 1`) mencegah penggandaan baris log maupun rusaknya kursor keyset. Test merah -> hijau di PGlite. (`verified locally`)

### Perbaikan UAT putaran 2

**Lingkup:** Flutter dan dokumentasi UAT. Task 0 dilewati karena kueri baca-saja
hosted belum disetujui. Implementasi F1 mengikuti kontrak server K24.

- [x] **F1 / G:** Deteksi respons pencabutan sesi di HTTP Supabase. Kunci perangkat bertoken, jelaskan alasan, lalu pulihkan sesi dengan PIN yang sama melalui `device-login`. Konfirmasi 401 lewat daftar karyawan karena PIN salah juga mendapat 401. Galat kunci otomatis lainnya memakai pemetaan aman.
- [x] **F2 / W:** Muat ulang status laci saat Beranda dibuka, ditarik, atau aplikasi kembali ke depan. Header, sambutan, dan kartu memakai status yang sama; aksi tutup dan nominal mengikuti izin yang berlaku.
- [x] **F3:** Grafik Beranda dan Laporan menerima nilai negatif; kartu penjualan hari ini menampilkan pembatalan dari `get_daily_summaries` (K41).
- [x] **F4 / V:** Layar masuk PIN dan kunci menampilkan label Cabang dan nama cabang perangkat (K39).
- [x] **F5 / X:** PIN pelaku diminta saat Simpan; Batal mempertahankan isian dan PIN awal karyawan tetap opsional (K42).
- [x] **F6 / O:** Tautan Masuk membuka rute kode pasang yang ada. Dialog dan teks Bagikan memuat tiga langkah serta cara melepas perangkat (K43).
- [x] **F7 / T:** Daftar dan kirim ulang konfirmasi membedakan batas email dan batas permintaan jaringan, dengan pesan cadangan yang aman.

**Status:** `implemented` dan `verified locally`. Uji perangkat menunggu [Putaran 3 (build 5)](QUALITY.md#putaran-3-build-5).

### Struktur per peran (R1–R4, Fase A lokal, 1 Desember 2026)

**Lingkup:** Fase A lokal (server SQL + Edge `create-employee` + Flutter R1–R4 + tes). Tidak ada `db push`, deploy Edge, atau perintah ke hosted. Review dan urutan rilis Fase B ada di [`ROLE_WORKSPACES_DB_PUSH_REVIEW.md`](ROLE_WORKSPACES_DB_PUSH_REVIEW.md).

- [x] **S1–S4:** Migration tunggal [`20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql`](../supabase/migrations/20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql) mengeluarkan Pemilik dari `private_device_employees`, mengembalikan `eligible = false` pada `private_device_login_subject` untuk penolakan seragam di `device-login` dan `private_device_align_store`, mencabut sesi perangkat Pemilik yang masih aktif secara idempoten melalui `private_revoke_user_device_sessions`, serta menambah RPC `get_business_overview(p_days)`. (`verified locally`)
- [x] **S5–S8:** Test PGlite baru `phase2_32_owner_off_outlet_devices_and_business_overview.test.mjs`, pembaruan 5 test PGlite lama & 9 skrip smoke hosted (cek sintaks `node --check`), penolakan peran `'staff'` di Edge `create-employee`, dan paket review `ROLE_WORKSPACES_DB_PUSH_REVIEW.md`. (`verified locally`)
- [x] **R1:** HP Pemilik pemantau tanpa token: hapus pemicu otomatis `/device-connect` setelah Masuk dan selesai setup; alur eksplisit **Jadikan perangkat ini kasir outlet** (syarat >=1 karyawan aktif non-Pemilik + kata sandi Pemilik); tombol keluar **"Apakah Anda Pemilik? Lepas perangkat"** di layar PIN bertoken (`employee_pin_entry_panel.dart`). (`verified locally`)
- [x] **R2:** Pemisahan workspace **Ringkasan Usaha** (`/business`, pusat) vs ruang kerja **outlet** (`/dashboard`): `workspaceProvider`, `BusinessOverviewScreen`, adaptasi `BranchEmployeeHeader`, `AppDrawer`, `SettingsScreen`, `reportFilterProvider`, dan `activityLogScopeProvider`. (`verified locally`)
- [x] **R3:** Dashboard khusus peran dan rute masuk (`K47`–`K49`): Kasir masuk ke `/pos` dan melihat `CashierDashboardView` di Beranda (status laci, penjualan saya, transaksi saya, Buka/Tutup Kasir); Gudang (dan Staf lama) masuk ke `/dashboard` melihat `WarehouseDashboardView` (stok menipis, pembelian menunggu diterima, opname berjalan/review, mutasi terakhir, tanpa kartu penjualan). (`verified locally`)
- [x] **R4:** Peran `'staff'` disembunyikan dari form tambah/ubah peran (`StoreRole.assignable` menjadi `manager`, `cashier`, `warehouse`); data dan izin `'staff'` tetap di DB sementara; karyawan Staf lama tampil **"Staf (tidak dipakai lagi)"** dengan tombol **Ganti peran** (`TeamScreen` dan `ManageAccessScreen`). (`verified locally`)
- [x] **C1–C5 (K51):** Koreksi R1–R4: lepas perangkat bertoken oleh Pemilik mewajibkan email + kata sandi Pemilik via klien Supabase terisolasi + `revoke_device` sebelum menghapus token lokal & kembali ke `/business` (tersedia juga di layar kunci saat sesi Pemilik dicabut K46); pre-check karyawan aktif cabang terpilih sebelum `registerDevice`; *Rekap Kas* hanya di outlet (`OwnerWorkspace.outlet`); pemecahan **Perangkat & kode pasang** (pusat) vs **Perangkat ini** (outlet: laci oleh `shift.manage`, kunci otomatis oleh `store.settings`, Kasir baca-saja dengan pesan **"Minta Manajer memilih laci perangkat ini."**). (`verified locally`)
- [x] **D1:** Bagian 5 migration yang sama memperluas `list_devices()` dan mengizinkan Cabut/Buka blokir berdasarkan cabang perangkat. SHA-256 `0703D5FCCCB32FF57ACE201D3DAB922110AED31A1F31F1A03601BCFA52F60EC3`.
- [x] **D2:** Pusat mengelompokkan perangkat per outlet; C1 tidak mengganti cabang aktif. Logout pada klien Auth terisolasi menutup sesi tambahan.
- [x] **D3:** Kontrak RPC dan skenario [Putaran 4](QUALITY.md#putaran-4-r1r4) diperbarui.

---

### Tampilan Pemilik (Fase 1–3)

#### Fase 1: Kerangka dan navigasi (LOKAL SAJA, 2 Desember 2026)

**Lingkup:** Flutter dan dokumen lokal saja. Tidak ada perubahan SQL, Edge Function, `db push`, build APK, atau push Git.

- [x] **F1-1 (U1):** Menu samping permanen `TabletSideMenu` (`lib/widgets/tablet_side_menu.dart`) di sisi kiri `MainShell` untuk tablet (`context.isTablet`): sempit 72 dp (ikon + tooltip) dan melebar menjadi 236 dp (ikon + nama) lewat `AppHamburgerButton`, menggunakan sumber tunggal `AppDrawer.resolveDestinations` (`visibleDestinations` + `ownerWorkspace`), daftar tujuan gulir mandiri, dan footer tetap di bawah. Drawer ganda dihapus dari 11 layar operasional (`activity_log_screen`, `attendance_screen`, `business_overview_screen`, `rekap_kas_screen`, `dashboard_screen`, `cashier_dashboard_view`, `warehouse_dashboard_view`, `pos_screen`, `product_list_screen`, `report_screen`, `settings_screen`); HP tetap memakai `AppDrawer`. Perbaikan overflow POS (`CartPanel`, `ProductCard`) dan grid produk tablet pada `1024×720` / `1280×800` skala `2.0`. (`verified locally`)
- [x] **F1-2 (U10 bagian navigasi):** Penangan Back terpusat di `MainShell` (`PopScope`): menutup drawer HP bila terbuka -> memanggil `router.pop()` bila rute internal didorong (`push`) -> dari rute menu selain beranda ruang kerja (`homeRouteFor`) menavigasi (`go`) ke `homeRouteFor` (`/business`, `/dashboard`, atau `/pos`) -> pada beranda ruang kerja menampilkan dialog `"Keluar dari aplikasi?"` (*Batal* / *Keluar*, ≥ 48 dp) yang memanggil `SystemNavigator.pop()`. Layar anak yang dibuka lewat `push` tetap pop biasa dan `appBarNavigationLead` memakai `Navigator.maybePop(context)` agar tetap menghormati `PopScope` konfirmasi perubahan belum disimpan. `LockHost` tetap menahan Back saat terkunci. (`verified locally`)
- [x] **F1-3 (U4):** Masuk outlet di `BusinessOverviewScreen` menampilkan dialog konfirmasi *"Masuk ke outlet [nama]?"* / *"Data dan transaksi yang Anda lihat berikutnya milik outlet ini."* (*Batal* / *Masuk outlet*) serta snackbar *"Anda sekarang di outlet [nama]."* Selama Pemilik berada di ruang kerja outlet, `OwnerOutletBanner` tampil tetap di bawah `BranchEmployeeHeader` bertuliskan *"Anda di outlet [nama]"* + tombol *"Kembali ke Ringkasan Usaha"* (≥ 48 dp, kontras WCAG AA `13,9:1` & `14,1:1`, kembali langsung tanpa konfirmasi + snackbar *"Kembali ke Ringkasan Usaha."*), dan duplikat tombol *"Ringkasan Usaha"* di header dihapus. Helper satu pintu `showOutletChangeNotice(context, ref, objek)` dipasang pada semua titik simpan sukses data master dan pengaturan di ruang kerja outlet (tanpa menyentuh transaksi jual, buka/tutup kasir, void, dan kas masuk/keluar). (`verified locally`)
- [x] **F1-4 (U15):** Footer `AppDrawer` dan `TabletSideMenu` menyembunyikan aksi kasir (*Buka Kasir*, *Tutup Kasir*, dan `CashRegisterNotice`) ketika Pemilik berada di ruang kerja pusat (`OwnerWorkspace.pusat`), hanya menyisakan *Kunci layar*. Saat Pemilik masuk ke ruang kerja outlet, aksi kasir tampil sesuai izin dan status laci. (`verified locally`)

#### Fase 2: Pemantauan Pemilik (lokal)

- [x] **M1–M3:** Catat login perangkat, absen masuk/pulang, dan Keluar Kasir; kegagalan log tidak membatalkan login atau absensi. Batas Keluar Kasir 30 kali per pengguna per jam.
- [x] **M4–M7:** Tambahkan RPC laporan laci lintas outlet dan penggunaan kategori, tes PGlite, verifikasi fresh setup, serta [paket review Fase B](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md). Smoke hosted baru hanya diperiksa sintaksnya.
- [x] **F2-1 (U2, U3, U5):** Ringkasan Usaha memfilter KPI dan tren secara terpisah, menampilkan grid outlet sesuai perangkat dan skala teks, serta lima aktivitas terbaru dengan tautan ke Log Aktivitas.
- [x] **F2-2 (U6–U8):** Laporan menampilkan pemilih Outlet, grafik pemasukan/pengeluaran, dan riwayat Buka & Tutup Kasir dengan paginasi dan konfirmasi pindah outlet untuk membuka detail.
- [x] **F2-3 (U14):** Log Aktivitas memfilter anggota menurut cabang, memakai kalimat bersama Ringkasan Usaha, dan mengenali aksi baru. Keluar Kasir mencoba mencatat log dengan batas tunggu tiga detik.
- [ ] **Fase B:** Persetujuan PO, verifikasi hosted, dan rilis aplikasi. Uji perangkat tetap di Fase 3.

#### Fase 3: Layar kelola Pemilik (LOKAL SAJA, 2 Desember 2026)

**Lingkup:** Bagian A Flutter dan dokumen lokal saja. Tanpa perintah hosted, migration baru, build APK, atau push Git.

- [x] **F3-1 (U9):** `settings_screen.dart` menambah penjelasan satu kalimat per kelompok di pusat dan outlet, dialog *Profil Usaha* di pusat memakai `update_organization_profile(p_organization_id, p_name)`, judul bagian outlet menyebut nama outlet, dan simpan pengaturan printer di outlet memakai `showOutletChangeNotice`. (`verified locally`)
- [x] **F3-2 (U10 kategori):** `manage_product_categories_screen.dart` memisahkan mode pusat (baca-saja dengan filter *Semua outlet* / per outlet dan jumlah produk aktif/total dari `list_product_category_usage`, termasuk baris *"Tanpa kategori"*, plus catatan *"Untuk mengubah kategori, masuk ke outlet."*) dan mode outlet (tombol ubah dengan peringatan *"Perubahan kategori berlaku untuk semua outlet."*). (`verified locally`)
- [x] **F3-3 (U11):** `branch_management_screen.dart` di pusat menyederhanakan daftar kartu cabang (`Aktif`/`Nonaktif`, alamat + kota, *Ubah*, *Nonaktifkan*/*Aktifkan* via `set_branch_active` dengan tampilan galat server serta dialog konfirmasi dampak riwayat & blokir jual perangkat outlet), tetap menyediakan *Buat cabang*, dan menghapus panel *Cabang aktif*, *Aktif saat ini*, serta *Gunakan cabang* dari ruang kerja pusat. (`verified locally`)
- [x] **F3-4 (U12):** `team_providers.dart` dan `team_screen.dart` di pusat memuat `list_team_members` per cabang aktif yang dikelola lalu menggabungkan unik per `employee_id` tanpa RPC baru, menambah filter *Semua outlet* / per outlet di atas filter status, merapikan kartu (`TeamMemberTile`), memutasi karyawan cabang tujuan via `homeStoreId`, dan menyembunyikan peran *Pemilik* (`owner`) di pusat maupun outlet. (`verified locally`)
- [x] **F3-5 (U13):** `device_settings_screen.dart` menambah filter *Semua outlet (N)* / per outlet dengan jumlah perangkat (`ReportOutletField`), merapikan kartu (nama, `Outlet: ...`, terakhir dipakai), membatasi menu titik tiga hanya ke *Cabut perangkat*, dan menghapus *Buka blokir* dari layar (RPC `unlock_device` di server tetap dipertahankan). (`verified locally`)
- [x] **K1 (Cabang nonaktif — U11):** `20261207000000` menambah RPC `public.list_organization_branches()` (aktif & nonaktif, `city`, `province`, urut aktif dulu; wajib `owner`/`admin` + sesi aktif); `BranchManagementScreen` pusat membaca RPC ini, auto-`switch_active_branch` tanpa dialog sebelum `set_branch_active` bila menonaktifkan cabang aktif akun, menolak cabang aktif terakhir secara lokal (`"Usaha harus punya minimal satu outlet aktif."`), memuat ulang `organizationBranchesProvider` + `branchesProvider`, dan memetakan pesan galat server via `branchStatusErrorMessage` + `app_error_message.dart`. (`verified locally`)
- [x] **K2 (`RENAME_LACI: DISETUJUI`):** `20261207000000` mendefinisikan ulang `ensure_default_register_for_store()` memakai `'Laci 1'`, memperbarui laci lama `WHERE code = 'REG-01' AND name = 'Kasir Utama'` (tanpa menyentuh nama custom; `0` audit log), dan memperbarui `list_stale_unverified_accounts` agar menerima `'Kasir Utama'` maupun `'Laci 1'`; test PGlite pemeriksa nama bawaan diperbarui. (`verified locally`)
- [x] **K3 (Teks keluar & Perangkat ini):** Dialog *"Keluar dari aplikasi?"* di `main_shell.dart` menambah *"Data tetap tersimpan. Pilih Kunci layar bila hanya meninggalkan perangkat sebentar."* Pilihan laci di `ThisDeviceSettingsScreen` memakai snackbar `"Laci perangkat ini: [nama laci]."` dan alert perubahan outlet U4 hanya dipakai untuk *Kunci otomatis*; tabel titik alert dicatat di `QUALITY.md`. (`verified locally`)
- [x] **K4 (Dokumen):** Memperbarui [review migration](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md) (`SHA-256` baru `1A5F13C9026E5CB4690DEF922152563961C9B930D3F76E2D5E107B1C054D9907`), `DATABASE.md`, `PLAN_ALUR_PRODUK.md`, dan `QUALITY.md` termasuk 3 skenario tambahan Putaran 4. (`verified locally`)
- [x] **Fase B:** Migration `20261207000000` diterapkan ke Etoong Dev pada 3 Desember 2026 WIB. [Hasil hosted](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b).
- [ ] **UAT perangkat:** Tampilan Pemilik = deployed ke Etoong Dev, belum diuji di perangkat. Verifikasi Putaran 4 masih terbuka (`U1`–`U15`, `K1`–`K3`).

---

### Rapikan tata letak (UI-1 & UI-2)

#### UI-1: Kerangka dan komponen bersama (LOKAL SAJA, 3 Desember 2026)

**Lingkup:** Flutter dan dokumen lokal saja. Tanpa perubahan SQL, Edge Function, `db push`, build APK, atau push Git.

- [x] **U1-1 (T1):** `MainShell` tidak lagi merender `BranchEmployeeHeader` di tablet (`OwnerOutletBanner` menjadi baris pertama area isi); `TabletSideMenu` menerima blok identitas di atas daftar tujuan (lebar: avatar inisial + nama + peran `StoreRole.labelOf` + `"Outlet [nama]"` / `"Seluruh usaha"`; sempit: avatar inisial + tooltip `"[nama] · [peran] · [outlet]"`), kode mati K46 `"Bukan cabang perangkat"` pada `BranchEmployeeHeader` dihapus, dan HP mempertahankan satu baris identitas ringkas (`"[nama] · Pemilik"` untuk Pemilik di pusat). (`verified locally`)
- [x] **U1-2 (T2):** Tombol hamburger tablet tunggal (`≥ 48 dp`, tooltip `"Buka menu"`/`"Sempitkan menu"`) dipindah ke bagian atas `TabletSideMenu` bersama label `"Etoong"` saat lebar; `AppHamburgerButton` merender `SizedBox.shrink()` di tablet dan `appBarNavigationLead` mengembalikan `null` saat tidak ada halaman untuk di-`pop` (tetap tombol *Kembali* saat `canPop`), serta spacer kosong di baris judul 13 layar dibersihkan. HP tidak berubah dan badge keranjang kasir tetap utuh. (`verified locally`)
- [x] **U1-3 (T3):** Komponen bersama `AppPage` (`lib/widgets/app_page.dart`, padding horizontal `24` tablet / `16` HP, batas atas `AppTheme.kMaxPageWidth = 1.680 dp`, judul 24 bold + subtitle + aksi) dan `AppResponsiveGrid` (`minTileWidth`, turun ke 1 kolom di HP pada skala teks `>= 1.5`). Diterapkan ke 11 layar tab/pengaturan (`BusinessOverviewScreen`, `ReportScreen`, `ActivityLogScreen`, `SettingsScreen`, `ManageProductCategoriesScreen`, `BranchManagementScreen`, `TeamScreen`, `DeviceSettingsScreen`, `ThisDeviceSettingsScreen`, `AllTransactionsScreen`, `RegisterManagementScreen`) serta memperlebar batas kontainer pada 8 layar operasional (`CashierDashboardView`, `PurchaseListScreen`, `PurchaseDetailScreen`, `PurchaseFormScreen`, `StockOpnameDetailScreen`, `StockOpnameReviewScreen`, `StockMovementScreen`, `ManageAccessScreen`). (`verified locally`)
- [x] **U1-4 (T4):** Komponen bersama `AnchoredSelect<T>` (`lib/widgets/anchored_select.dart`, Material 3 `MenuAnchor`, `≥ 48 dp`, navigasi keyboard, penanda terpilih, nonaktif saat memuat/luring) menggantikan pemilih satu nilai berupa dialog/sheet di `DevicePairingCodesSection` (cabang 1 = teks), `DeviceConnectScreen`, `ActivityLogScreen`, `ReportFilterSheet`, dan `ThisDeviceSettingsScreen` (`Laci perangkat ini`). Bottom sheet dipertahankan untuk filter multi-pilihan dan formulir. (`verified locally`)
- [x] **U1-5 (T5):** Alur eksplisit `"Jadikan perangkat ini kasir outlet"` (`startMakeCashierDeviceFlow` + `MakeCashierDeviceDialog` di `lib/features/devices/widgets/`) diubah menjadi satu dialog terpusat (`maxWidth: 480 dp`, sudut membulat, scrim standar, semua tombol `≥ 48 dp`) tanpa berpindah ke `/device-connect`: header ikon + judul + kalimat penjelas, `AnchoredSelect` `"Outlet"` (1 cabang = teks), cek karyawan C2 per cabang terpilih di dalam dialog + `"Tambah karyawan"`, kolom kata sandi Pemilik dengan toggle tampilkan, serta status loading dan error + `"Coba lagi"`. Rute `/device-connect` dipertahankan hanya untuk `needsDeviceConnect` pasca-masuk/setup. (`verified locally`)

#### UI-2: Perapihan tata letak dalam layar operasional (LOKAL SAJA, 3 Desember 2026)

**Lingkup:** Flutter dan dokumen lokal saja memakai komponen UI-1 (`AppPage`, `AppResponsiveGrid`, `AnchoredSelect`), matriks HP `360×800` dan tablet `1024×720` / `1280×800` × skala `1.0/1.5/2.0`, sentuh `≥ 48 dp`, nol overflow. Tidak ada perubahan SQL, Edge Function, `db push`, build APK, atau push Git.

- [x] **U2-1 (Ringkasan Usaha):** Baris KPI 4 kartu (`AppResponsiveGrid`), kartu *"Langkah awal perangkat & tim"* ringkas dan otomatis hilang saat langkah selesai atau setelah ditutup sekali per akun di `SharedPreferences` (`BusinessOnboardingDismissedNotifier`), grid outlet 3 kolom tablet / 2 HP / 1 skala `>= 1.5`, serta baris bawah Tren penjualan (2/3) + Aktivitas terbaru (1/3) (`verified locally`, `0affe40`).
- [x] **U2-2 (Log Aktivitas):** Tablet dua panel: panel kiri (`300 dp`) filter `AnchoredSelect` Cabang & Pelaku, tombol pilihan kelompok vertikal, dan *Reset filter*; kanan daftar penuh dikelompokkan per hari. HP satu baris filter (`AnchoredSelect`) + tombol *Kelompok* membuka bottom sheet multi-pilihan (`verified locally`, `bd02bfe`).
- [x] **U2-3 (Pengaturan):** Grid 2 kolom di tablet melalui `AppResponsiveGrid` (`Pusat`: *Profil Usaha*, *Tim & hak akses*, *Perangkat*, *Akun & sesi*; `Outlet`: *Operasional toko*, *Perangkat kasir*, *Tim/presensi*, *Akun & sesi*) dengan judul, penjelas satu kalimat, kartu radius 16, dan *Akun & sesi* tidak membentang penuh sendirian; HP 1 kolom (`verified locally`, `5530192`).
- [x] **U2-4 (Kategori Produk):** Pusat tablet menampilkan tabel/matriks lebar penuh (`category-matrix-pinned-column` menempel saat digulir horizontal, kolom per outlet + *Tanpa kategori*), `AnchoredSelect` filter *Semua outlet* / outlet, dan catatan *"Untuk mengubah kategori, masuk ke outlet."* HP memakai kartu per kategori; Outlet memakai grid 2 kolom + aksi judul *"Tambah kategori"* & peringatan global (`verified locally`, `780b454`).
- [x] **U2-5 (Cabang):** Grid kartu 3 kolom tablet / 1 kolom HP (nama, kota-provinsi, alamat, chip *Aktif*/*Nonaktif*, menu titik tiga *Ubah* & *Nonaktifkan*/*Aktifkan*, satu tombol utama di bawah), aksi judul *"Buat cabang"*, serta kartu nonaktif tampil redup dengan perilaku K1 tetap (`verified locally`, `40a93fe`).
- [x] **U2-6 (Karyawan):** Aksi *"Tambah Karyawan"* dipindah ke baris judul `AppPage.actions` (tanpa FAB), baris filter `AnchoredSelect` Outlet + cari nama client-side (`team-search-input`) + chip status `≥ 48 dp`, dan grid kartu 3 kolom tablet / 1 HP menampilkan avatar inisial, peran dalam chip (`_RoleChip`), outlet/NIP/posisi, status, serta menu titik tiga dengan perilaku U12/K50 tetap (`verified locally`, `d6e5268`).
- [x] **U2-7 (Perangkat & kode pasang):** Tablet 2 kolom (`Kode pasang` kiri dengan `AnchoredSelect` Cabang & *Buat kode pasang* + daftar aktif `Cabut`, `Salin` pada dialog hasil; `Perangkat terdaftar` kanan dengan `AnchoredSelect` filter outlet dan grid kartu per outlet, menu titik tiga hanya *"Cabut perangkat"*); HP 1 kolom (`Kode pasang` lalu `Perangkat`); CTA *"Jadikan perangkat ini kasir outlet"* berada di baris judul membuka dialog T5 (`verified locally`, `948cfa8`).
- [x] **U2-8 (Laporan, Riwayat Transaksi, Register kasir, Perangkat ini):** Kerangka `AppPage` lebar penuh, filter periode + outlet *Laporan* satu baris di tablet tanpa mengubah isi/grafik/ekspor, filter chip + rentang tanggal *Semua Transaksi* sebaris di tablet dengan target `≥ 48 dp`, dan daftar *Register kasir* menggunakan `AppResponsiveGrid` kartu radius 16 dengan tombol `≥ 48 dp` (`verified locally`, `dc9f123`).
- [x] **U2-9 (Layar outlet harian & POS/Kasir/Gudang):** Migrasi `AppPage`, lebar penuh `1.680 dp`, target `≥ 48 dp`, penghapusan FAB -> aksi di baris judul, dan grid tablet pada *Produk*, *Pembelian*, *Stok Opname*, *Mutasi Stok*, *Absensi & Tim*, batas lebar + target *Rekap Kas*, serta batas lebar *Beranda Outlet*; *POS*, *Beranda Kasir*, dan *Beranda Gudang* tetap bebas hamburger tablet tanpa mengubah alur POS (`verified locally`, `8fdcdff`). Catatan keputusan produk untuk PO: header *Beranda Outlet* (`TabletDashboardHeader` + pencarian/status printer/shift) dan *Rekap Kas* (`RekapKasTopBar` + penanggalan & tombol cepat) serta pemilih produk satu nilai di *Mutasi Stok* (bottom sheet vs `AnchoredSelect`) diserahkan untuk arahan PO.
- [x] **U4-1 (Pemilihan outlet pada perangkat kasir):** Menghapus subtitle `"Cabang aktif sekarang"` di [make_cashier_device_dialog.dart](../lib/features/devices/widgets/make_cashier_device_dialog.dart), [device_connect_screen.dart](../lib/features/devices/screens/device_connect_screen.dart), dan [device_pairing_codes_section.dart](../lib/features/devices/widgets/device_pairing_codes_section.dart); di `PUSAT` dengan `> 1` outlet aktif tidak ada preselect (placeholder `"Pilih outlet"`, tombol utama nonaktif, cek karyawan C2 dialog kasir berjalan setelah outlet dipilih), sedangkan di `OUTLET` atau `1` outlet aktif otomatis terpilih (`verified locally`, `8934c5f`).
- [x] **U4-2 (Pengaturan satu permukaan):** Menyatukan layar Pengaturan menjadi satu permukaan `Material` putih radius `16` border `1 dp` pada mode dua panel tablet (`300 dp | VerticalDivider 1 dp | Expanded` tanpa ruang kosong di bawah; kelompok datar `SettingGroupSection` dengan `Divider` tipis antar kelompok, sorotan + aksen kiri `4 dp` + centang + `Semantics.selected`, `"Keluar"` di dasar kiri) maupun satu kolom HP; header kanan `20 sp` bold + penjelas dipisah `Divider` penuh sebelum isi; pembungkus kartu tingkat-atas di konten tertanam (*Perangkat & kode pasang*, *Pajak*, *Format Struk*, *Profil Toko*, *Akun Email*) diratakan tanpa kartu di dalam kartu (`verified locally`, `eebd775`).
- [x] **U4-3 (Form ubah outlet lengkap — migrasi & klien):** Migration forward-only [`20261208000000_phase2_34_update_branch_region.sql`](../supabase/migrations/20261208000000_phase2_34_update_branch_region.sql) (SHA-256 `7B9363741132297D228EA5364845532E7E7CB7078BFC016BFCEF3BE690E6862B`) mengganti `update_branch_profile` ke 9 argumen (`p_province`, `p_city`, `p_set_region DEFAULT FALSE`), menjaga panggilan 6 argumen klien lama (`Build <= 8`) tetap jalan dan tidak menyentuh wilayah bila `p_set_region = FALSE`; klien mengekstrak `BranchLocationFields` untuk dipakai bersama di wizard dan `BranchFormDialog`, melengkapi urutan kolom + jenis usaha searchable + lokasi + `p_set_region = false` saat katalog wilayah gagal (`verified locally`, `646cfc8`, `d12061c`, `1d3d33f`).

---

## 6. Dibawa dari master plan lama

| ID | Isi | Kapan |
|---|---|---|
| **UAT** | Real-device smoke dan UAT per peran (T1 daftar perangkat dan printer acuan; T2 smoke per perangkat; T3 skenario per peran; T4 ukur kinerja; T5 uji identitas di perangkat; T6 catat temuan). **Putaran 1 (30 November 2026, build 2003/4003):** lulus A, C, D, E, F, L, M, R; H lulus dengan bug layar hitam (L1.T8); N dan P gagal (diselesaikan K35 final); B, G, I, J, K, O, Q belum diuji. **Putaran 2 (build 4):** hasil PO di [QUALITY](QUALITY.md#putaran-2-build-4). **Putaran 3 (build 5):** uji ulang G, W, V, X, O, T, J, dan grafik minus. | Setelah H1–H4 (termasuk H3R) dan L1, minimal |
| **Hygiene git** | `supabase/.temp/` dilepas dari indeks di commit `183d815`; salinan lokal tetap ada. `supabase/tests/supabase/.temp/` masih terlacak dan perlu dibersihkan terpisah. | Selesai untuk `supabase/.temp/`; direktori tes masih terbuka |
| **Drift legacy hosted vs fresh** | Pasca-push: 43 tabel publik di kedua sisi; Etoong Dev 221 nama fungsi unik/222 definisi, fresh 222 nama unik. [Detail objek legacy](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md#drift-legacy-hosted-vs-fresh). **Dampak rendah:** `updated_at` diberi nilai awal saat insert, lalu otomatis diperbarui hanya di fresh (`supabase/schema.sql:21–22,59–70`). Dart memuatnya dari PostgREST dan menyertakannya di JSON item Saved Order dalam Drift dan payload outbox; versi order sendiri, bukan timestamp produk, menentukan konflik sinkron (`lib/models/product.dart:67–81,94–135`, `lib/models/cart_item.dart:12–23`, `lib/local/app_database.dart:14–30`, `lib/repositories/saved_order_repository.dart:716–787`, `supabase/migrations/20261106000100_phase1b_saved_order_sync.sql:170–188`). Form dan aktivasi mengedit lewat PostgREST tanpa timestamp atau RPC edit; daftar diurutkan dengan `created_at`, disaring berdasarkan kategori/nama, dan dimuat ulang setelah edit (`lib/screens/products/product_form_screen.dart:150–200,250–256`, `lib/services/product_service.dart:10–29,61–84`, `lib/providers/product_provider.dart:42–60,209–225`). Mutasi stok dan penerimaan pembelian tetap menulis timestamp eksplisit (`supabase/migrations/20261103000300_phase2_03_stock_ledger.sql:207–212`, `supabase/migrations/20261103000400_phase2_04_purchasing.sql:631–634`). Tidak ditemukan pemakaian timestamp sebagai pemicu cache, tampilan, atau input Edge/laporan/ekspor; laporan memakai DTO agregat (`lib/models/financial_report.dart:303–334`, `lib/services/report_excel_service.dart:364–397`, `lib/services/report_pdf_service.dart:293–329`). Tes Flutter memakai nilai fixture tetap; tidak ditemukan asersi PGlite yang mensyaratkan trigger. Uji lokal dengan fixture fresh mengonfirmasi edit nama tersimpan dengan atau tanpa trigger (`test/models/product_test.dart:6–56`, `supabase/tests/smoke_fresh_setup.mjs:1–60`). | Usulan: tunda perubahan. **Keputusan PO:** jika audit, integrasi, atau sinkron katalog perlu timestamp yang selalu mutakhir, setujui paket kecil forward-only untuk menyamakan trigger hosted dan fresh. |
| **Infra test** | Runner regresi hosted menjalankan cleanup tiap suite segera (cleanup h2/h3 yang ditunda memberi exit=1 palsu); cleanup h2/h3 hanya menghapus baris di manifest; `pk04a` memakai tanggal Jakarta (hari ini bergeser pada 00:00–07:00 WIB). | Sebelum Fase B berikutnya |
| **OPS-ROLLOUT.T3** | Build rilis masih ditandatangani kunci debug (SHA-256 `001dd61d…9ed92e`). Buat keystore produksi dan simpan di luar repo sebelum aplikasi sampai ke client. | Sebelum client pertama |
| **Syarat dan privasi** | PO memberi teks dan URL Ketentuan Layanan dan Kebijakan Privasi; halaman belum ada (L3.T3). | Sebelum client pertama |
| **PK-09** | Offline cash POS (M4). [PO, 25 November 2026] Sejak H3 (K15), aplikasi yang dibuka saat offline tetap terkunci sampai online karena buka kunci memakai `verify_my_pin`. PK-09 mencakup buka kunci dan ganti pengguna offline dengan verifikasi PIN lokal (draf 3.5). [Catatan desain dan opsi cakupan](OFFLINE_CASH_POS_DESIGN.md). | Setelah UAT |
| **OPS-ROLLOUT.T1** | Rencana rollout per client (migration, Edge Function, pengaturan Auth) | Sebelum client pertama |
| **PK-06b.T7 sisa** | [PO, 25 November 2026] Setuju: uji lama "Owner tanpa PIN harus membuat PIN" diganti dengan uji Owner lama tanpa PIN mendapat PIN bawaan tanpa menimpa PIN yang sudah ada. Jalur cadangan diuji terpisah bila dipertahankan. Uji hosted hanya setelah izin PO. Belum diimplementasi; dikerjakan di H1. | Sebelum verifikasi H1 |
| **Uji hosted pk06b** | Jalankan ulang `test:hosted:pk06b` di luar jendela kirim surel; pemeriksaan spoof signup publik belum terbukti lulus sejak H1. Percobaan Fase B H2 (25 November 2026) masih `400 email_address_invalid` untuk `@etoong.test`; tidak diulang hari itu. | Sebelum verifikasi paket berikutnya |
| **OPS-ROLLOUT.T2** | [PO, 25 November 2026] Naikkan batas token verifications Auth per project client; setiap login PIN memakai satu verifikasi GoTrue dari IP Edge. | Sebelum client pertama |
| **UAT.T7** | [PO, 25 November 2026] Ukur login PIN saat pergantian shift (penting setelah H3) dan pastikan IP yang dihitung GoTrue. | Saat UAT |
| **Pembersihan K35 final pasca-K46** | Setelah K46 mengeluarkan Pemilik dari perangkat bertoken (`private_device_employees` / `private_device_login_subject`), jalur K35 final (Pemilik pada perangkat bertoken dan penanda *"Bukan cabang perangkat"* di `branch_employee_header.dart`, `app_navigation.dart`, `activity_log_provider.dart`) tidak terjangkau di aplikasi nyata dan sengaja dibiarkan utuh di paket R1–R4. Bersihkan pada paket terpisah setelah Fase B rilis. | Setelah Fase B R1–R4 |
| **Teks penolakan Buka blokir** | Pesan `42501` dari `unlock_device` masih memakai kata “mencabut”. Rapikan bahasanya tanpa membedakan ID yang tidak ada dari perangkat di luar wewenang. | Paket UI/UX berikutnya |
| **Penghapusan peran `staff` di DB (lanjutan K50)** | Data dan izin `'staff'` di PostgreSQL (`store_role_permissions`, default `store_members.role`, serta peran sementara di `link_employee_account`) sengaja dipertahankan di paket R1–R4. Hapus atau migrasi bersih dari DB setelah semua akun Staf lama dipindahkan ke Manajer/Kasir/Gudang. | Paket lanjutan |
| **Nama laci bawaan (`RENAME_LACI`)** | `[DISETUJUI]`: Nama laci bawaan (`REG-01`) diubah dari `'Kasir Utama'` menjadi `'Laci 1'` pada K2 / `20261207000000` (trigger + backfill tanpa menyentuh nama custom + toleransi di `list_stale_unverified_accounts`). | [Deployed ke Etoong Dev](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b) |
| **Deadlock login bersamaan akun sama** | Login bersamaan akun yang sama dapat memberi HTTP 500 (deadlock `40P01`, temuan H6a g2 dan B6). | Backlog |
| **Telemetri Log Aktivitas** | Saring aksi `phase3.%` di `list_activity_log`. | Migrasi paket Manager |
| **`google_fonts` saat test** | Cegah runtime fetch font pada test Flutter agar suite berjalan tanpa jaringan. | Backlog |
| **Format keluaran Supabase CLI** | Skrip H2/H3 dan skrip hosted lain yang membaca `.rows` perlu menerima array tingkat atas dan objek `rows`. | Backlog |
| **PIN fixture H3** | Buat PIN fixture H3 acak per run. | Backlog |
| **Pecah `settings_screen.dart`** | `lib/screens/settings/settings_screen.dart` mencapai sekitar 1.311 baris; pecah form profil organisasi dan pembangun isi detail ke widget terpisah agar mudah dirawat. | Backlog (UI-4) |
| **Debug berdampingan (`.debug`)** | Pilih cara memasang build debug di samping release setelah PO menyetujui ID aplikasi debug terpisah dan alur pengujiannya. | Menunggu keputusan PO |
| **Selaraskan filter Presensi di Pengaturan** | Item `Presensi Karyawan` saat ini tampil dengan `Perm.staffManage`, tetapi di Pengaturan dua panel hanya dapat dipilih bila pengguna juga memiliki `Perm.attendanceView`. | Backlog (UI-4) |
| **Penugasan karyawan untuk Manajer** | Manajer melihat sheet cabang karyawan walau tidak bisa menambah penugasan (ditolak `42501`). Sembunyikan penambahan untuk non-Pemilik. | Paket Manager |
| **Pembagian izin pengaturan** | Tambah `store.profile` (alamat, telepon, auto-kunci) dan `store.registers` (kelola register) untuk Pemilik dan Manajer. `store.settings` (nama outlet, jenis usaha, template, pencatatan stok) dan `store.tax` tetap Pemilik. Butuh trigger penjaga kolom pada `stores`. Pajak dan rekening tetap Pemilik. | Paket Manager |
| **Samakan pengaturan pembayaran dan struk dalam satu outlet** | Rekening transfer, footer struk, ukuran kertas, dan jenis struk kini hanya di `SharedPreferences` per perangkat (`settings_provider.dart`). Simpan di server per outlet; hanya Pemilik yang boleh menulis. | Paket Manager |
| **ACL `service_role` pada RPC klien** | Audit RPC klien yang masih terbuka untuk `service_role`, lalu lakukan satu `REVOKE` massal di migrasi paket Manager. | Paket Manager |
| **Daftar transaksi bebas pajak** | Pertahankan Bebas Pajak per transaksi (`is_tax_exempt` dan `tax_exempt_reason`, izin `pos.discount`, alasan wajib). Tambah daftar transaksi bebas pajak beserta alasannya untuk Pemilik. | Paket Manager |
| **Override workspace pada tes sambung perangkat** | Hilangkan `catch (_)` di `DeviceConnectScreen._resolveInPusat` dengan meng-override provider di tes. | Paket Manager |
| **Nama otomatis perangkat memakai nama usaha** | Ambil nama outlet tujuan untuk nama otomatis di `private_insert_registered_device`. Temuan BUG-1, tidak dikerjakan di paket klien. | Migrasi paket Manager |
| Keputusan lama | Daftar HP, tablet, dan printer acuan; persetujuan metrik PRD 3.2 | Sebelum UAT |

---

## 7. Keputusan yang masih terbuka

Isi kolom "Jawaban PO" sebelum paket dimulai. "K" adalah keputusan baru yang ditemukan saat mencocokkan draf dengan kode.

| ID | Pertanyaan | Usulan | Risiko bila usulan dipakai | Sebelum | Jawaban PO |
|---|---|---|---|---|---|
| K0 | Di mana alur dan plan disimpan? | Pindah ke `docs/ALUR_PRODUK.md` dan `docs/PLAN_ALUR_PRODUK.md` agar tercatat di git | Catatan PO dan riset dalam draf ikut tercatat saat dokumen di-commit | P0 | PO, 25 Nov 2026: sesuai usulan |
| D19 | (a) Pengingat "PIN masih 123456" setiap masuk; (c) penanda di log untuk aksi dengan PIN bawaan | Ya untuk keduanya; penanda mencakup void, tutup kasir, tutup paksa, dan reset PIN | Satu ketukan tambahan per masuk | H1 | PO, 25 Nov 2026: sesuai usulan |
| D9c | Ke PIN apa reset dilakukan, dan kapan pengguna harus menggantinya? | Reset ke 123456 jika PIN kosong, atau ke PIN pilihan yang tidak lemah; ganti saat masuk berikutnya | PIN reset bawaan diketahui umum sampai diganti | H1 | PO, 25 Nov 2026: PIN pilihan opsional |
| K1 | PIN awal yang **diketik Owner** untuk karyawan baru: wajib diganti? | Tidak, sama dengan 123456. Hanya reset yang memaksa ganti | Owner tahu PIN karyawan sampai karyawan menggantinya; sama dengan risiko 123456 yang sudah diterima | H1 | PO, 25 Nov 2026: sesuai usulan |
| K2 | Baris `user_pins` lama yang kebetulan 123456 ditandai PIN bawaan? | Tidak; semua baris lama `is_default = false` | Akun uji lama tidak mendapat teks petunjuk dan pengingat. Hanya data dev | H1 | PO, 25 Nov 2026: sesuai usulan |
| K13 | Apa yang terjadi setelah reset PIN? | Masuk dengan PIN hasil reset lalu langsung ke `needsPinChange` / `/change-pin`, tanpa pengingat Ganti/Nanti | Pengguna tidak bisa menunda ganti PIN setelah reset | H1 | PO, 25 Nov 2026: wajib ganti, baik PIN bawaan maupun pilihan |
| D1 | Dapatkah Pemilik menyembunyikan namanya? | Hapus pengaturan dari aplikasi dan abaikan nilai lama di daftar server. | Kolom `show_owner_in_pos` tetap ada. | H3R-c, H4 | **Digantikan K46 (1 Des 2026):** Pemilik tidak lagi masuk di daftar maupun login PIN perangkat outlet. |
| K3 | Bagaimana perangkat pertama terhubung setelah daftar? | Tanpa kata sandi ulang hanya untuk Owner, usaha tanpa perangkat aktif, dan setup selesai kurang dari 30 menit. Jika tidak, perlu kata sandi dalam 5 menit terakhir; Masuk memenuhi syarat ini. Lingkup "usaha" mengikuti K14. | Sesi Owner yang dicuri dalam 30 menit itu bisa mendaftarkan perangkat. | H2 | **Diperbarui K44 (1 Des 2026):** Setup/Masuk tidak memicu sambung perangkat otomatis; alur eksplisit kasir di HP Pemilik selalu meminta kata sandi. |
| K14 | Pengecualian kata sandi K3 dihitung per cabang atau per usaha? | Per usaha: satu perangkat aktif di cabang mana pun menutup pengecualian untuk cabang lain. | Bila per cabang, satu sesi Owner yang dicuri bisa mendaftarkan satu perangkat di setiap cabang dalam 30 menit. | H2 | PO, 25 Nov 2026: per usaha. Perangkat aktif di cabang nonaktif tetap menutup pengecualian. |
| K4 | Setelah perangkat terhubung, Owner langsung ke layar PIN atau tetap dalam sesi email? | Tutup sesi email dan buka Pilih Karyawan + PIN. | Satu langkah tambahan tepat setelah setup; Owner sudah tahu 123456 | H2 | **Digantikan K44 (1 Des 2026):** Setup selesai dan Masuk membuka **Ringkasan Usaha** (`/business`) dalam sesi email pemantau. |
| K11 | Nomor "Perangkat N" dihitung per cabang atau per usaha? Apa pengganti nama usaha yang kosong? | Nomor per cabang, sesuai draf 3.3. Jika nama usaha kosong, pakai `stores.name`. | Dua cabang bisa sama-sama punya "Perangkat 1 · Toko Bib". Nama cabang tampil di samping nama perangkat di daftar | H2 | PO, 25 Nov 2026: `stores.name` cukup sebagai pengganti nama usaha. |
| D20 | Bagaimana membuka, memakai, dan menutup laci bersama? | Model B, satu shift per laci dengan identitas masing-masing pelaku. | Selisih mengikuti laporan laci, bukan satu orang. Pembuka dan penutup tetap dicatat. | H3R | PO, 26 Nov 2026: Kasir dengan `shift.close` boleh Tutup Kasir; kasir kemarin tetap terbuka dengan banner; Buka Kasir tetap popup satu ketukan; kas masuk/keluar pindah ke Rekap Kas. |
| D17 | Kapan Keluar Kasir wajib menutup laci? | Hanya jika pengguna aktif pembukanya. Luring: Kunci layar atau Batal. Jika status belum diketahui, muat ulang. | Ganti pengguna lewat layar kunci tetap bebas; pengguna berikutnya tidak boleh menulis ke laci pembuka. | H3R-c | PO, 26 Nov 2026: D17 kembali berlaku dalam bentuk ini. Pengguna bukan pembuka dengan `shift.close` tetap bisa menutup dan tercatat sebagai penutup. |
| D2, D18 Opsi C, K5, K5-impl, K5-email, K17 | Aturan lama berdasarkan pembuka shift | Tidak dihidupkan kembali. | Jangan kembalikan indeks per orang atau jalur pengawas/email. | H3R | Gugur; K15 tetap. |
| Keluar usaha | Siapa boleh melepas perangkat dan keluar dari akun usaha? | Pemilik, hanya dari Pengaturan › Keluar. | Perangkat bertoken perlu kata sandi dan dihubungkan lagi setelah dilepas. | H3R-c | PO, 26 Nov 2026: setuju; sesi email tanpa token keluar biasa. |
| Kontrak daftar masuk | Apa yang dilakukan sebelum H4? | Pakai respons `device-employees` apa adanya; akun terkunci hanya mendapat pesan tanpa hitung mundur. | Pemilik yang sebelumnya disembunyikan masih tidak dikirim oleh server. | H3R-c, H4 | PO, 26 Nov 2026: H3R-c lanjut. H4 abaikan `show_owner_in_pos` dan tambah `locked_until` (ISO 8601 atau `null`). |
| Penjagaan tulis laci | Apakah server membatasi tulis ke pembuka? | Opsi (ii). Jual, kas masuk/keluar, dan pengeluaran baru hanya oleh pembuka. Pemegang `shift.close` boleh menutup. | Build lama yang mencoba menulis di laci orang lain ditolak server setelah migration. | H4 | PO, 26 Nov 2026: tanpa pengecualian `shift.manage`. Void dan hapus pengeluaran mengikuti laci dan mencatat pelaku. Indeks per orang tetap dihapus. |
| K15 | Bagaimana layar pertama setelah aplikasi dibuka dari keadaan mati? | Kunci sesi pertama yang dipulihkan pada perangkat bertoken; tidak berlaku untuk login baru atau sesi email tanpa token. | Buka kunci menunggu internet sampai PK-09. | H3 | PO, 25 Nov 2026: disetujui. |
| K6 | Di mana pilihan serah terima disimpan? | Tidak ada pilihan atau penyimpanan serah terima. | Modal awal tetap diketik sendiri. | H3 | Tidak berlaku setelah revisi D4. |
| D3 | Perangkat terikat satu register? | Penetapan di server ditunda. | Pilihan tetap disimpan per instalasi dan cabang. | Ditunda | PO, 26 Nov 2026: `registered_devices.register_id` di luar H4 Fase A. PO, 27 Nov 2026: tetap di luar H5; perangkat hasil pasang mengikuti K7. |
| K7 | Perangkat memakai laci mana? | Satu laci aktif dipakai otomatis. Jika lebih dari satu, pilih sekali untuk perangkat di cabang itu. | H4 menolak penonaktifan laci aktif terakhir. Data lama mungkin masih memiliki nol laci aktif. | H3R-b, H4 | PO, 26 Nov 2026: opsi b. Jika nol laci aktif, POS tetap terbuka tanpa popup, pembayaran ditahan. Pengelola diarahkan ke pengelolaan laci. Peran lain menghubungi Pemilik atau Manajer. |
| K8 | Membuat kode pasang butuh kata sandi segar? | Periksa klaim `amr` metode `password`. | Pemilik perlu masuk ulang saat bukti terlalu lama. | H5a | PO, 27 Nov 2026: usia klaim password maksimal 300 detik. |
| K18 | Siapa yang mengelola kode pasang? | Hanya Pemilik cabang tujuan. | Manajer harus meminta Pemilik. | H5a | PO, 27 Nov 2026: hanya Pemilik yang bisa membuat, melihat, dan mencabut. Cabut tanpa kata sandi. |
| K19 | Berapa batas penukaran kode? | Hitung semua permintaan, termasuk format salah. | Batas global juga dapat menahan pengguna sah. | H5a | PO, 27 Nov 2026: 5/IP dan 100 untuk seluruh sistem tiap 15 menit. |
| K20 | Berapa kode aktif dan berapa lama? | Lima per cabang. | Kode lama perlu dicabut jika kuota penuh. | H5a | PO, 27 Nov 2026: maksimal lima aktif per cabang, berlaku 48 jam (D16), sekali pakai. |
| K21 | Bagaimana kode ditampilkan dan diketik? | Dua kelompok tiga karakter. | Klien perlu menormalkan input. | H5a | PO, 27 Nov 2026: tampil `ABC-DEF`, terima tanpa membedakan kapital, spasi dan tanda hubung diabaikan. |
| D15 | Kasir boleh di lebih dari satu cabang? | Ya, dengan PIN yang sama | Mengubah aturan D-08 yang dikunci di PK-06b | H6a | PO, 25 Nov 2026: sesuai usulan |
| K22 | Apakah penugasan cabang memberi akses cabang untuk semua peran internal? | Sinkronkan `store_members` di setiap `employee_branch_assignments` aktif sesuai peran cabang asal; satu orang satu peran | Perubahan peran di cabang asal langsung berlaku di semua cabang tugas | H6a | PO: disetujui (D15/H6a) — penugasan cabang = akses cabang, disinkronkan lewat migration |
| K23 | Bagaimana akses untuk penugasan cabang lama yang sudah ada sebelum H6a? | Backfill idempoten di migration melalui `private_sync_employee_branch_access` | Menimpa peran cabang lain yang berbeda ke peran cabang asal (non-owner) | H6a | PO: disetujui — diberi akses lewat backfill idempoten di migration |
| K24 | Apa dampak login via `device-login` di cabang X terhadap sesi pengguna di cabang lain? | Akhiri sesi perangkat orang itu di cabang LAIN; perangkat lain di cabang yang sama tetap | Berlaku juga untuk Pemilik bila memakai PIN di perangkat | H6a | PO: disetujui — berlaku termasuk untuk Pemilik |
| K25 | Apa dampak mencabut cabang dari seorang karyawan terhadap sesi dan lacinya? | Akhiri sesi perangkatnya di cabang itu; laci terbuka tetap ada | Laci terbuka ditutup oleh Manajer/Pemilik | H6a | PO: disetujui — langsung cabut sesi cabang itu, laci terbuka tetap ada |
| K26 | Apakah laci terbuka di cabang A menghalangi Buka Kasir di cabang B? | Tidak (konsisten dengan D20/K17 per laci) | Satu orang bisa punya laci terbuka di dua cabang sekaligus | H6a | PO: disetujui — tidak menghalangi Buka Kasir di cabang lain |
| K27 | Siapa yang boleh mengubah peran karyawan multi-cabang? | Mengubah peran membutuhkan `staff.manage` di **semua** cabang tempat karyawan itu bertugas (termasuk saat daftar cabang tidak dikirim) | Manajer yang tidak memegang semua cabang tugas harus meminta Pemilik atau Manajer lintas cabang untuk mengubah peran | H6a | PO, 27 Nov 2026: disetujui — mengubah peran harus punya `staff.manage` di semua cabang tempat orang itu bertugas |
| D5 | Cabang baru boleh beda jenis usaha? | Boleh, default sama | — | H6b | PO: disetujui — cabang baru boleh beda jenis usaha, default sama dengan cabang saat ini |
| D6 | Salin katalog ke cabang baru? | Ya, opsional | — | H6b | PO: disetujui — salin katalog dari cabang lain bersifat opsional |
| K9 | Apa saja yang disalin dari katalog? | Produk, harga, dan status aktif (kategori sudah tingkat organisasi). Stok tidak | Cabang baru mulai dengan stok 0 | H6b | PO: disetujui — produk beserta harga dan status aktif disalin; stok mulai dari 0; `product_categories` sudah milik organisasi sehingga tidak perlu disalin |
| K28 | Bagaimana cara menugaskan karyawan saat wizard cabang baru? | Centang karyawan yang sudah ada memakai penugasan H6a | Karyawan baru perlu ditambah setelah outlet jadi | H6b | PO: disetujui — langkah Karyawan di wizard hanya mencentang karyawan yang sudah ada; karyawan baru ditambah lewat menu Karyawan setelah outlet jadi |
| K29 | Apa bawaan stok, pajak, dan lokasi (provinsi/kota) cabang baru? | Stok dan pajak meniru cabang aktif dan Pemilik boleh mengubah. Provinsi dan kota opsional. | Pemilik perlu memastikan tarif sesuai bila beda daerah | H6b | PO: stok dan pajak mengikuti cabang aktif, terlepas dari cabang sumber katalog. Kota mensyaratkan provinsi. |
| K30 | Apa yang terjadi bila salin katalog atau penugasan karyawan gagal setelah cabang terbuat? | Outlet tetap ada, layar ringkasan menawarkan coba lagi; `copy_catalog` harus idempoten | Bisa menyisakan cabang tanpa katalog jika Pemilik melewati coba lagi | H6b | PO: disetujui — jika gagal, outlet tetap ada, layar ringkasan menawarkan coba lagi, dan `copy_catalog` wajib idempoten |
| D14 | Siapa yang melihat pemilih cabang? | Untuk peran selain Pemilik, hanya di mode pemilik (`cashierMode == false`). Pemilik bebas mengelola dan berpindah cabang di perangkat apa pun (K35 final). | Pembatasan mode kasir kini hanya mengikat peran selain Pemilik. | L1, K35 final | PO, 29–30 Nov 2026: disetujui (diperbarui K35 final) |
| K10 | Apa yang membedakan mode kasir dari mode pemilik? | Mode kasir = perangkat punya token terpasang (`deviceTokenProvider` berisi token). Mode pemilik = perangkat tanpa token, dengan sesi email. | Jenis sesi tidak menentukan mode. Pembatasan UI mode kasir kini hanya berlaku untuk peran selain Pemilik (K35 final). | L1, K35 final | PO, 29–30 Nov 2026: disetujui (diperbarui K35 final) |
| K31 | Apa yang disembunyikan di mode kasir? | Untuk peran selain Pemilik: menu Cabang, blok Cabang aktif, serta Gunakan/Buat cabang; `/branches` dialihkan ke tujuan awal peran. Pemilik bebas di semua mode (K35 final). | Peran selain Pemilik tetap mengikuti cabang perangkat; Pemilik dapat menukar cabang di perangkat bertoken. | L1, K35 final | PO, 29–30 Nov 2026: disetujui (diperbarui K35 final) |
| K32 | Ke mana setiap peran masuk? | Kasir ke `/pos`; Pemilik dan Manajer ke `/dashboard` dengan tombol ke POS (D1); Gudang dan Staf ke menu utama pertama yang diizinkan selain Beranda dan Kasir (saat ini `/products`). | Pemilik di mode kasir juga ke `/dashboard`. Menu Beranda tetap dapat dibuka dan membuka kunci mempertahankan rute. | L1 | PO, 29 Nov 2026: disetujui |
| K33 | Apa isi header layar utama? | Nama cabang, titik tengah, nama karyawan, dan ikon gembok. Bila satu nama kosong, tampilkan nama yang tersedia tanpa pemisah. Pada perangkat bertoken saat cabang aktif berbeda dari cabang perangkat, tampil penanda kecil "Bukan cabang perangkat" (B2). | Gembok nonaktif saat offline. | L1, L4 | PO, 29–30 Nov 2026: disetujui |
| D10 | WhatsApp dan OTP saat daftar | Simpan nomor tanpa OTP | Nomor tidak terverifikasi; pemilik bisa salah ketik | L3 | PO, 30 Nov 2026: disetujui — disimpan saat daftar, format 08/62/+62 dinormalisasi |
| D11 | Verifikasi email wajib di awal? | Tidak wajib; pengingat sampai terverifikasi | Akun tanpa email terverifikasi bisa membuat usaha; mengubah pengaturan Auth hosted | L3 | Ditunda: butuh approval hosted; gate `emailUnverified` tidak diubah di paket ini |
| K12 | Nomor WhatsApp disimpan di mana? | `profiles.whatsapp` lewat metadata `signUp` | Tidak perlu OTP; kolom hanya ditulis server | L3 | PO, 30 Nov 2026: disetujui — `handle_new_user` menormalkan nilai |
| K34 | Siapa yang melihat kartu "Laci terbuka" dan cabang mana? | Hanya peran dengan `reports.view` atau `shift.manage`, dan hanya bila ada baris. Tanpa nominal uang. Pemilik melihat lintas cabang di perangkat apa pun (K35 final); peran lain di mode pemilik semua cabang berizin, di mode kasir hanya cabang perangkat. | Kartu tidak muncul untuk peran lain atau saat tidak ada laci terbuka | L2, K35 final | PO, 30 Nov 2026: disetujui (diperbarui K35 final) |
| K35 final | Bagaimana akses Pemilik di perangkat bertoken dan mode belum diketahui? | Akun Pemilik (`owner`) memiliki akses penuh menu Cabang, halaman Cabang & wizard, Gunakan cabang, blok Cabang aktif, ketuk header, "Buka cabang ini", kartu laci, dan log aktivitas lintas cabang di perangkat apa pun; disertai penanda header "Bukan cabang perangkat" bila cabang aktif berbeda dari cabang perangkat. Peran lain tidak berubah dari L1. | Risiko diterima PO: (1) tablet dapat bekerja di cabang lain setelah Pemilik berpindah cabang sampai login `device-login` berikutnya (align store); (2) konteks cabang disimpan per akun (`profiles.store_id`), bukan per perangkat. | L4 | PO, 30 Nov 2026: disetujui menggantikan sebagian D14, K10, K31, dan K34 untuk Pemilik |
| K36 | Siapa yang melihat Log Aktivitas dan cakupan cabangnya? | Pemegang `reports.view`. Pemilik: semua cabang yang boleh dilihat di perangkat apa pun (K35 final). Manajer/peran lain dengan `reports.view`: mode pemilik semua cabang berizin; mode kasir hanya cabang perangkat; mode belum diketahui tidak memanggil lintas cabang. | Kasir tanpa `reports.view` tidak melihat menu dan RPC mengembalikan nol baris | L4 | PO, 30 Nov 2026: disetujui |
| K37 | Bagaimana isi aksi dan detail di layar Log Aktivitas? | Tidak ada JSON mentah di layar. Setiap jenis aksi punya label Indonesia dan ringkasan ter-whitelist; aksi yang belum dikenal memakai label cadangan "Aktivitas sistem" tanpa detail. | Aksi baru dari server belum menampilkan detail sampai didaftarkan di whitelist klien | L4 | PO, 30 Nov 2026: disetujui |
| K38 | Apa kelompok filter jenis di Log Aktivitas? | Enam kelompok: *Kasir dan laci*, *Karyawan dan PIN*, *Perangkat dan kode pasang*, *Produk dan stok*, *Pengaturan dan cabang*, dan *Lainnya*. | Aksi tanpa pemetaan kategori jatuh ke *Lainnya* | L4 | PO, 30 Nov 2026: disetujui |
| K39 | Identitas apa yang tampil di layar PIN? | Tampilkan label Cabang dan nama cabang perangkat. Pakai Etoong bila nama cabang kosong atau label belum tersimpan. | Label usaha tersimpan untuk kompatibilitas, tanpa ditampilkan di layar PIN. | F4 | PO, 1 Desember 2026: disetujui |
| K40 | Apa yang terjadi saat sesi K24 dicabut? | K24 berlaku untuk semua peran, termasuk Pemilik. Perangkat bertoken terkunci dengan penjelasan, lalu PIN sendiri membuka sesi baru lewat `device-login`. Token hanya dibuang jika perangkatnya sendiri dicabut. | Login baru mengikuti cabang perangkat seperti K24 dan K35 final. | F1 | PO, 1 Desember 2026: disetujui |
| K41 | Kapan void lintas hari dibukukan? | Pada tanggal void sesuai M2D; grafik mendukung nilai minus dan kartu hari ini menjelaskan pembatalan. | Angka server tetap menjadi sumber laporan. | F3 | PO, 1 Desember 2026: disetujui |
| K42 | Kapan PIN pelaku diminta saat tambah karyawan? | Saat Simpan valid, melalui Konfirmasi dengan PIN Anda. | Batal mempertahankan isian; mode ubah dan PIN awal mengikuti aturan lama. | F5 | PO, 1 Desember 2026: disetujui |
| K43 | Di mana pengguna menemukan kode pasang? | Punya kode pasang? tersedia di layar awal dan Masuk; dialog kode memuat langkah bernomor. | Rute yang dipakai tetap `/device-pair`. | F6 | PO, 1 Desember 2026: disetujui |
| K44 | Apakah HP Pemilik otomatis terhubung jadi perangkat kasir? | **Tidak.** HP Pemilik adalah perangkat pemantau tanpa token (Masuk & selesai setup tidak memicu sambung perangkat). Tablet outlet dipasang dengan kode pasang; HP Pemilik menjadi kasir outlet hanya lewat tombol eksplisit *"Jadikan perangkat ini kasir outlet"* dengan syarat >=1 karyawan aktif non-Pemilik dan kata sandi Pemilik. | Menggantikan D12 dan K4 sebagai alur otomatis. | S1, R1 | PO, 1 Desember 2026: disetujui (menggantikan otomatis D12/K4) |
| K45 | Bagaimana ruang kerja Pemilik di HP Pemilik? | Pemilik masuk ke **Ringkasan Usaha** (`/business`, pusat: semua outlet). Dari kartu outlet, *"Masuk outlet"* membuka ruang kerja outlet aktif (`/dashboard`); tombol *"Ringkasan Usaha"* di header/drawer kembali ke pusat. Menu, Pengaturan, Laporan, dan Log Aktivitas menyesuaikan pusat vs outlet. | Satu ketukan tambahan untuk masuk ke operasional outlet tertentu. | S4, R2 | PO, 1 Desember 2026: disetujui |
| K46 | Apakah Pemilik tampil di roster atau bisa masuk PIN di tablet outlet? | **Tidak.** Pemilik dikeluarkan dari `private_device_employees` dan ditolak seragam (`eligible = false`) di `private_device_login_subject`; sesi perangkat Pemilik aktif dicabut di migration. PIN Pemilik tetap dipakai untuk bukti aksi (void, tutup kasir, reset PIN, tambah karyawan) dan layar kunci di HP Pemilik. | Menggantikan D1/H4.T6 dan bagian K35 final Pemilik di perangkat bertoken. Jalur K35 final dicatat sebagai pembersihan lanjutan. | S1–S3, R1 | PO, 1 Desember 2026: disetujui (menggantikan D1/H4.T6) |
| K47 | Bagaimana alur kerja Manajer? | Manajer bekerja per outlet: masuk PIN di tablet outlet tempat bertugas dan Beranda (`/dashboard`) menampilkan data outlet itu. | Pantau lintas outlet dari HP Manajer ditunda ke paket terpisah. | R3 | PO, 1 Desember 2026: disetujui |
| K48 | Apa beranda peran Kasir? | Kasir masuk langsung ke POS (`/pos`). Menu Beranda menampilkan Beranda Kasir: status laci, penjualan saya hari ini, transaksi saya hari ini, serta tombol Buka/Tutup Kasir. | Menghapus informasi pengeluaran/omzet toko dari Beranda Kasir. | R3 | PO, 1 Desember 2026: disetujui |
| K49 | Apa beranda peran Gudang? | Gudang masuk ke **Beranda Gudang** (`/dashboard`): stok menipis, pembelian menunggu diterima, opname berjalan/menunggu review, dan mutasi stok terakhir; **tanpa kartu penjualan**. | Mengubah K32 untuk Gudang (sebelumnya `/products`). | R3 | PO, 1 Desember 2026: disetujui (mengubah K32 untuk Gudang) |
| K50 | Bagaimana nasib peran Staf? | Peran Staf dihapus dari pilihan karyawan baru dan ubah peran di UI + Edge `create-employee`. Data dan izin `'staff'` tetap ada sementara di database (`link_employee_account`, default `store_members.role`); karyawan Staf lama tampil sebagai *"Staf (tidak dipakai lagi)"* dengan tombol **Ganti peran**. | Pembersihan/penghapusan di DB dicatat sebagai pekerjaan lanjutan setelah akun lama beralih peran. | S7, R4 | PO, 1 Desember 2026: disetujui |
| K51 | Bagaimana pemisahan pengaturan perangkat di pusat vs outlet? | Pusat (Pemilik tanpa token): **Perangkat & kode pasang** (daftar dikelompokkan per outlet, kode pasang, *"Jadikan perangkat ini kasir outlet"*). Outlet: **Perangkat ini** (laci perangkat oleh `shift.manage` per instalasi tanpa izin server baru + kunci otomatis oleh `store.settings`, baca-saja untuk peran lain). Kasir tanpa laci terpilih mendapat pesan **"Minta Manajer memilih laci perangkat ini."** | Pusat menampilkan perangkat aktif dari cabang yang dimiliki dalam organisasi saat ini. Cabut dan Buka blokir mengikuti peran di cabang perangkat. | C4, C5, D1–D3 | PO, 1–2 Desember 2026: disetujui |
| D7 | Absen otomatis saat masuk? | Tidak | — | — | |
| D8 | Notifikasi Owner | Tunda | — | — | |
| D13 | Peran Admin | Tunda | — | — | |
| U1 | Bagaimana tata letak navigasi menu utama di tablet vs HP? | Tablet memakai menu samping permanen kiri berbasis ikon (`context.isTablet`), tidak ikut tergulir (ber-scroll sendiri bila melebihi tinggi), dengan footer tetap di bawah; tombol hamburger melebarkannya menjadi ikon + nama tanpa menyimpan status lebar. HP tetap drawer geser. | Semua layar di dalam `ShellRoute` memakai satu kerangka `MainShell` tanpa drawer/hamburger ganda. | Tampilan Pemilik Fase 1 | PO, 2 Desember 2026: disetujui |
| U2 | Bagaimana periode Ringkasan Usaha? | Penjualan bersih dan Transaksi: Harian (hari ini), Mingguan (Senin sampai hari ini), Bulanan (tanggal 1 sampai hari ini). Tren: 7 hari per hari, 8 minggu per minggu, 6 bulan per bulan. Tablet: tombol periode di kanan atas kartu tren; HP: dropdown. Kartu outlet tetap hari ini. | Semua tanggal WIB; ember grafik minggu/bulan hanya menjumlahkan angka harian server. | F2-1 | PO: disetujui |
| U3 | Berapa kolom daftar outlet? | Tiga kolom di tablet, dua di HP, satu di HP saat skala teks ≥1.5. | Kartu menyesuaikan tinggi dengan nama dan nominal. | F2-1 | PO: disetujui |
| U4 | Bagaimana transisi masuk/keluar ruang kerja outlet Pemilik dan penanda perubahannya? | Masuk outlet lewat dialog konfirmasi (`"Masuk ke outlet [nama]?"` / `"Data dan transaksi yang Anda lihat berikutnya milik outlet ini."`) + snackbar; di ruang kerja outlet tampil pita tetap `"Anda di outlet [nama]"` + `"Kembali ke Ringkasan Usaha"` (≥ 48 dp, kontras WCAG AA, kembali tanpa konfirmasi + snackbar) dan tombol ganda di header dihapus; simpan data master & pengaturan di outlet menampilkan *"Anda baru saja mengubah [objek] di outlet [nama]."* lewat helper satu pintu. | Penjualan POS, buka/tutup kasir, void, serta kas masuk/keluar tidak memakai alert ini. | Tampilan Pemilik Fase 1 | PO, 2 Desember 2026: disetujui |
| U5 | Apa yang tampil di pratinjau log? | Lima entri terbaru: `[orang] [aksi] di [outlet] · [waktu]`, dengan `Lihat semua` di kanan atas. `Laci [kode]` hanya keterangan kecil jika ada. | Keterangan memakai whitelist K37; aksi tidak dikenal berlabel `Aktivitas sistem`. | F2-1 | PO: disetujui |
| U6 | Di mana filter Outlet di Laporan? | Dropdown di atas: Semua outlet atau satu outlet di pusat; terkunci ke outlet aktif di ruang kerja outlet. Tablet sejajar periode, HP selebar layar di bawahnya. | Dropdown atas dan filter lanjutan memakai state yang sama. | F2-2 | PO: disetujui |
| U7 | Apa yang ditampilkan grafik Laporan? | Rentang ≥2 hari: pemasukan (penjualan bersih) hijau dan pengeluaran merah putus-putus, dengan legenda. Satu hari: pemasukan per jam dan teks total pengeluaran hari itu. | Pengeluaran mengikuti tanggal pencatatan; tidak dibagi per jam. | F2-2 | PO: disetujui |
| U8 | Bagaimana melihat laporan buka/tutup lintas outlet? | Bagian `Buka & Tutup Kasir` di Semua outlet dan per outlet memakai RPC lintas outlet. Ketuk baris outlet lain untuk konfirmasi `Masuk outlet untuk melihat detail?`. | Detail dimuat sesudah pindah; snapshot kas tidak berubah. | F2-2 | PO: disetujui |
| U9 | Bagaimana struktur Pengaturan di pusat vs outlet? | Setiap kelompok pengaturan punya kalimat penjelas satu baris/kalimat; pusat memiliki **Profil Usaha** (ubah nama usaha via `update_organization_profile`); judul & bagian Pengaturan outlet menyebut nama outlet. | Simpan di outlet tetap memicu `showOutletChangeNotice`. | F3-1 | PO: disetujui |
| U10 (bagian navigasi) | Bagaimana perilaku tombol Back di halaman menu vs beranda dan halaman push? | Di halaman menu (`go`) selain halaman utama ruang kerja, Back kembali ke `homeRouteFor`; di halaman utama muncul dialog konfirmasi *"Keluar dari aplikasi?"* (*Batal* / *Keluar*). Halaman yang dibuka dengan `push` tetap pop biasa dan `appBarNavigationLead` mengikuti `maybePop`. Layar kunci tetap menahan Back. | Keluar dari halaman sub-menu tidak langsung menutup aplikasi dan perubahan belum disimpan pada form `push` tetap terlindungi. | Tampilan Pemilik Fase 1 | PO, 2 Desember 2026: disetujui |
| U10 (kategori produk) | Bagaimana pengelolaan Kategori di pusat vs outlet? | Digantikan oleh K-ISO-2 dan K-ISO-3. | Pusat tetap baca-saja; setiap outlet memiliki kategori sendiri. | ISO-1 | PO, 3 Desember 2026 |
| K-ISO-1 | Di mana karyawan menjadi anggota? | Pilihan B: satu outlet asal; merangkap hanya melalui penugasan eksplisit dari Pemilik. | NIP dan PIN tetap satu. Pusat mengelompokkan tim menurut outlet asal. | ISO-1 | PO, 3 Desember 2026: disetujui |
| K-ISO-2 | Data apa yang dimiliki usaha? | Nama usaha, akun Pemilik, Ringkasan Usaha, Laporan gabungan, Log Aktivitas gabungan, serta Perangkat & kode pasang. Tampilan gabungan memakai filter outlet. | Data operasional lain milik outlet. Kategori produk dan karyawan diperbaiki di paket ini. | ISO-1 | PO, 3 Desember 2026: disetujui |
| K-ISO-3 | Apakah kategori wajib diisi? | Kategori boleh kosong. | Produk dapat dicatat tanpa kategori; outlet tanpa jenis usaha tidak dipaksa memakai template. | ISO-1 | PO, 3 Desember 2026: disetujui |
| U11 | Apa saja aksi di layar Cabang pusat? | Di pusat, layar Cabang hanya untuk kelola (*Buat cabang*, *Ubah*, dan *Nonaktifkan*/*Aktifkan* via `set_branch_active`); panel *Cabang aktif*, label *Aktif saat ini*, dan *Gunakan cabang* dihapus. Menghapus cabang berarti menonaktifkannya. | Cabang aktif dan nonaktif tetap tampil melalui `list_organization_branches()` (`city`/`province`, aktif dulu); menonaktifkan cabang aktif akun otomatis memindahkan cabang aktif dulu lewat `switch_active_branch` tanpa dialog tambahan (K1). | F3-3, K1 | PO: disetujui |
| RENAME_LACI | Apa nama laci bawaan perangkat pertama (`REG-01`)? | Mengganti `'Kasir Utama'` menjadi `'Laci 1'` pada trigger `ensure_default_register_for_store()`, backfill baris bawaan yang belum dinamai ulang, dan menerima kedua nama di `list_stale_unverified_accounts()`. | Laci lama yang sudah dinamai ulang oleh pengguna tidak diubah; tidak ada entri log audit tambahan (`0` trigger update). | K2 | PO, 3 Des 2026: `[DISETUJUI]` |
| U12 | Bagaimana filter Karyawan di pusat dan apakah Pemilik tampil? | Karyawan di pusat memiliki filter *Semua outlet* / per outlet yang menggabungkan `list_team_members` cabang terkelola secara unik per `employee_id`, bersama filter status yang ada. Peran *Pemilik* (`owner`) tidak pernah tampil sebagai karyawan. | Tidak membutuhkan RPC baru; mutasi memakai `homeStoreId`. | F3-4 | PO: disetujui |
| U13 | Bagaimana daftar perangkat dan menu titik tiga di Perangkat? | Daftar perangkat aktif punya filter *Semua outlet* / per outlet beserta jumlah per outlet. Menu titik tiga hanya berisi *Cabut perangkat*; *Buka blokir* dihapus dari UI (blokir PIN salah berakhir otomatis setelah 15 menit; RPC `unlock_device` tetap ada di server). | Admin/Pemilik tidak perlu membuka blokir manual dari layar. | F3-5 | PO: disetujui |
| U14 | Apa yang dicatat dan bagaimana Pemilik memantau? | Server mencatat login PIN perangkat, absen masuk, dan absen pulang. Aplikasi mencoba mencatat Keluar Kasir. Filter Log Aktivitas memilih cabang lalu orang; Semua cabang mencakup orang yang dapat dilihat dalam usaha. | Log Keluar Kasir mungkin tidak tercatat saat koneksi gagal. | M, F2-3 | PO: disetujui |
| U15 | Apakah *Buka Kasir* / *Tutup Kasir* tampil di ruang kerja pusat Pemilik? | Tidak. Footer menu ruang kerja pusat Pemilik hanya menampilkan *Kunci layar*; *Buka Kasir*, *Tutup Kasir*, dan pemberitahuan laci hanya tampil di ruang kerja outlet. | Pemilik membuka atau menutup laci setelah Masuk outlet. | Tampilan Pemilik Fase 1 | PO, 2 Desember 2026: disetujui |
| T1 | Bagaimana nasib header atas `BranchEmployeeHeader` di tablet? | Tablet tanpa header atas; identitas (nama, peran, outlet) pindah ke bagian atas `TabletSideMenu` (lebar: avatar + nama + peran + baris outlet; sempit: avatar + tooltip). HP mempertahankan satu baris identitas tipis. | Pengguna tablet melihat identitas pada menu samping permanen tanpa header ekstra di atas isi. | UI-1 | PO, 3 Desember 2026: disetujui |
| T2 | Di mana letak tombol hamburger tablet? | Hamburger tablet hanya satu, di bagian atas `TabletSideMenu` bersama nama `"Etoong"` saat lebar; tombol hamburger per layar dihapus di tablet (pusat via `AppHamburgerButton` / `appBarNavigationLead`), tombol *Kembali* tetap bila `canPop`. | Layar tablet tidak lagi memiliki tombol menu ganda di area isi. | UI-1 | PO, 3 Desember 2026: disetujui |
| T3 | Bagaimana aturan lebar isi halaman tablet? | Isi halaman tablet memakai seluruh lebar tersedia (padding 24 dp, batas atas `1.680 dp`), tanpa kolom sempit yang dipusatkan (kecuali auth/onboarding/setup/PIN). | Kartu dan tabel memanfaatkan layar lebar tablet secara penuh dan konsisten melalui `AppPage` / `AppResponsiveGrid`. | UI-1 | PO, 3 Desember 2026: disetujui |
| T4 | Komponen apa yang dipakai untuk pemilih satu pilihan vs multi-pilihan/formulir? | Pemilih satu pilihan (cabang, orang, periode, laci) memakai dropdown `AnchoredSelect` yang menempel pada kolomnya, bukan dialog tengah atau bottom sheet. Bottom sheet hanya untuk filter multi-pilihan dan formulir. | Daftar pilihan satu nilai langsung menempel di bawah kolomnya dan mudah dijangkau di desktop/tablet/HP. | UI-1 | PO, 3 Desember 2026: disetujui |
| T5 | Bagaimana bentuk alur *"Jadikan perangkat ini kasir outlet"*? | Menjadi satu popup dialog di tengah (`maxWidth: 480 dp`, tanpa pindah ke `/device-connect` atau bottom sheet); seluruh langkah (outlet, cek karyawan C2, kata sandi Pemilik, loading, error/coba lagi) di dalam dialog. | Pemilik tetap di layar asal dan menyelesaikan seluruh langkah di satu dialog. | UI-1 | PO, 3 Desember 2026: disetujui |
| U4-1 | Bagaimana aturan preselect & label outlet pada perangkat kasir dan kode pasang? | Hapus subtitle `"Cabang aktif sekarang"`. Di `PUSAT` dengan `> 1` outlet aktif, dropdown tampil `"Pilih outlet"` tanpa preselect dan tombol utama/C2 menunggu pemilihan outlet; di `OUTLET` atau `1` outlet aktif langsung terpilih. | Menghindari salah pilih outlet otomatis di ruang kerja Pusat lintas outlet. | UI-4 | PO, 3 Desember 2026: disetujui |
| U4-2 | Bagaimana tata letak Pengaturan dua panel dan HP? | Satu permukaan `Material` putih (radius 16, border 1 dp), bukan kartu terpisah per kelompok; tablet `300 dp \| VerticalDivider 1 dp \| panel kanan` dengan header + `Divider` penuh pembatas judul dan isi; konten tertanam tanpa kartu pembungkus ganda. | Pengaturan tampil menyatu penuh tinggi dan lebar tanpa kartu-di-dalam-kartu. | UI-4 | PO, 3 Desember 2026: disetujui |
| U4-3 | Apa yang perlu dilengkapi pada form Ubah cabang? | Lengkapi jenis usaha yang bisa dicari (seperti wizard), Lokasi (`Provinsi`, `Kota/Kabupaten`, hapus wilayah), Alamat, Telepon, dan pencatatan stok lewat `BranchLocationFields` bersama serta `update_branch_profile` 9 argumen. | Profil cabang yang dibuat via wizard dapat diubah penuh tanpa regresi Build <= 8. | UI-4 | PO, 3 Desember 2026: disetujui |

---

## 8. Format laporan pengerjaan

Satu laporan per paket atau sub-paket. Singkat dan polos.

1. **Paket dan task** yang dikerjakan (ID `H1.T3`).
2. **Skill yang dipakai** per task (`brainstorming`, `ponytail`, `antislop`, `ui-ux-pro-max`).
3. **Apa yang diubah:** file kunci per task.
4. **Gate lokal** dengan angka nyata dan baseline: `flutter analyze`, `flutter test`, `test:pglite`, `build:fresh`, `smoke:fresh`, `test:functions` bila relevan.
5. **Bukti merah lalu hijau** untuk setiap celah atau bug.
6. **Bukti HP dan tablet:** daftar test layout dan kombinasi yang lulus (ukuran, orientasi, text scale).
7. **Status jujur:** `implemented` dan `verified locally`, kecuali ada bukti lain.
8. **Belum diverifikasi:** hosted, perangkat nyata, UAT, printer, konkurensi.
9. **Keputusan teknis** yang diambil dan alasannya.
10. **Temuan di luar lingkup** (dicatat, tidak dikerjakan).
11. **Paket review `db push`** bila ada migration: nama file, SHA-256, dampak, risiko, urutan deploy. Tidak dijalankan.
12. **Pertanyaan untuk PO.**

**Yang dicek penyusun saat review:** kepatuhan pada aturan paket, kesesuaian dengan draf dan keputusan bagian 7, test benar-benar membuktikan klaim, tidak ada pekerjaan di luar lingkup, izin selaras di empat tempat, layout HP dan tablet terbukti, dan klaim status tidak berlebihan.

---

## 9. Pelacakan

Perbarui setiap kali laporan lulus review. Isi hanya dengan bukti.

| Paket | Status | Gate terakhir (lulus/total) | `db push` hosted | Tanggal | Catatan |
|---|---|---|---|---|---|
| P0 | Selesai (dokumen) | pemeriksaan P0.T7 lulus | n/a | 25 November 2026 | Blueprint v0.20, PRD v1.2.0, alur dan plan di `docs/`. Tidak ada perubahan implementasi. |
| H1 | Selesai (server + Flutter lokal; migration + Edge deployed; hosted smoke) | `flutter analyze` 0; `flutter test` 1347 lulus/18 dilewati; `test:pglite` 536/536; `test:functions` 62/62; `build:fresh` 42 tabel/205 fungsi; `smoke:fresh` lulus; hosted `h1` 7/7, `pk06a` 9/9, `pk06b` 13/13 (1 dilewati), `pk06c` 9/9, `pk04a` 10/10 | Ya: `20261124000000`, `20261125000000` | 25 November 2026 | H1a server dan H1b Flutter terverifikasi lokal. Migration PIN bawaan + tambalan grant dan empat Edge Function sudah di `Etoong Dev`; hosted smoke dan regresi lulus. **Build aplikasi H1b belum dirilis** dan wajib dirilis setelah migration karena `lib/services/store_service.dart` membaca `stores.show_owner_in_pos`. Belum UAT perangkat. Lihat `docs/H1_DB_PUSH_REVIEW.md`. |
| H2 | Selesai (server + Flutter lokal; migration deployed; hosted smoke) | `flutter analyze` 0; `flutter test` 1388 lulus/18 dilewati; `test:pglite` 547/547; `test:functions` 62/62; `build:fresh` 42 tabel/206 fungsi; `smoke:fresh` lulus; `npm test` exit 0; layout `/device-connect` 12/12 + selesai setup 12/12; hosted `h2` 7/7, `pk06c` 9/9 (run 1 jendela bersih; run 2 8/9 artefak kuota GoTrue), `h1` 7/7, `pk06a` 9/9, `pk04a` 10/10, `pk06b` 13/14 | Ya: `20261126000000` | 25 November 2026 | H2.T1–T10 selesai lokal. Migration forward-only `20261126000000_phase2_22_device_auto_register.sql` sudah di `Etoong Dev`; smoke hosted 7/7 dan regresi lulus (`pk06b` 13/14 dengan butir terbuka signup publik). **Build aplikasi H2 belum dirilis** dan wajib dirilis setelah migration karena klien membaca `name` dari respons `register_device` dan layar `/device-connect` bergantung pada pengecualian K3/K14 server. Belum device tested dan belum UAT. Lihat `docs/H2_DB_PUSH_REVIEW.md`. |
| H3 | Selesai (server + Flutter lokal; migration + Edge deployed; hosted smoke) | `flutter analyze` 0; `flutter test` 1420 lulus/18 dilewati; `test:pglite` 550/550; `test:functions` 62/62; `build:fresh` 42 tabel/206 fungsi; `smoke:fresh` lulus; `npm test` exit 0; layout sesi kasir 12/12; hosted `h3` 6/6, `pk06c` 9/9, `h1` 7/7, `h2` 7/7, `pk06a` 9/9, `pk04a` 9/10 (batas tengah malam UTC/Jakarta, bukan regresi H3) | Ya: `20261127000000` | 26 November 2026 | Migration `20261127000000_phase2_23_device_supervisor_flag.sql` (roster lima kolom + `can_supervise`) dan Edge `device-employees` v3 sudah di `Etoong Dev`; smoke hosted 6/6 dan cleanup bersih. **Build aplikasi H3 belum dirilis** dan wajib dirilis setelah Edge karena klien membaca `can_supervise` dan `store_id` dari respons `device-employees`. Belum device tested dan belum UAT. Lihat `docs/H3_DB_PUSH_REVIEW.md`. |
| H3R-a | Selesai (server; migration deployed; hosted smoke) | [Bukti lokal](QUALITY.md#h3r-a-laci-bersama-di-server-fase-a); hosted `shared-register-shift` 9/9, `pk06c` 9/9, `h3` 6/6, `h1` 7/7, `h2` 7/7, `pk06a` 9/9, `pk04a` 10/10 | Ya: `20261128000000` | 26 November 2026 | [Paket review](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md); migration server sudah di `Etoong Dev`, smoke hosted 9/9 di toko permanen `QA Laci Bersama` (residu append-only dicatat). **Build aplikasi H3R-b diimplementasi lokal, belum dirilis.** `hosted_v2_register_test.mjs` disimpan hanya untuk database uji sekali pakai. |
| H3R-b | Diimplementasi lokal; build belum dirilis | [Bukti lokal](QUALITY.md#h3r-b-laci-bersama-di-flutter) | n/a | 26 November 2026 | Fase A saja. Rilis setelah migration H3R-a yang sudah terpasang di `Etoong Dev`. |
| H3R-c | Diimplementasi dan diverifikasi lokal; build belum dirilis | [Bukti lokal](QUALITY.md#h3r-c-masuk-pin-dan-keluar-kasir) | n/a | 26 November 2026 | 1.428 lulus, 18 dilewati; 24 kombinasi layout baru lulus. Kontrak H3R-a tetap. |
| H3R-d | Diimplementasi dan diverifikasi lokal; build belum dirilis | [Bukti lokal](QUALITY.md#h3r-d-tampilan-pemilih-karyawan-pin-pad-dan-panel-tutup-kasir) | n/a | 27 November 2026 | 1.435 lulus, 18 dilewati; 36 kombinasi layout lulus. Flutter, tes, dan dokumen saja. Rename panel Tutup Kasir. |
| Detail karyawan | Deployed ke Etoong Dev (migration + Edge); build aplikasi menunggu rilis | [Gate Fase B](QUALITY.md#detail-karyawan-fase-b-27-november-2026): 1.555 tes Flutter lulus dan 18 dilewati; PGlite 588/588; Edge 86/86; smoke hosted 9/9 dan 7 suite regresi lulus | Ya, `20261130000000` | 27 November 2026 | Edge `create-employee` v3 aktif. Katalog, OpenAPI, backfill, dan cleanup terverifikasi. Lihat [paket review](EMPLOYEE_PROFILE_DETAILS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b). Smoke startup perangkat lulus 27 Nov 2026, UAT manual ditunda. |
| H4 | Deployed ke Etoong Dev (migration + `device-employees` v4); build aplikasi menunggu rilis | [Paket review Fase B](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md#regresi-hosted-lanjutan) | Ya, `20261129000000_phase2_25_register_opener_guard` | 27 November 2026 | Smoke startup perangkat lulus 27 Nov 2026, UAT manual ditunda. |
| H3R-e | Diimplementasi dan diverifikasi lokal; build belum dirilis | [Gate lokal](QUALITY.md#h3r-e-satu-layar-masuk-dan-kunci): 1.500 lulus, 18 dilewati; layout kunci 48/48 | n/a | 27 November 2026 | Fase A Flutter. Masuk, kunci, dan ganti karyawan memakai satu panel. Smoke startup perangkat lulus 27 Nov 2026, UAT manual ditunda. |
| H5a | Deployed ke Etoong Dev (migration + Edge `device-pair`); build aplikasi menunggu rilis | [Gate Fase B](QUALITY.md#h5a-fase-b-27-november-2026): smoke hosted a–j lulus, 8 suite regresi lulus | Ya, `20261201000000` | 27 November 2026 | Edge `device-pair` v1 aktif `verify_jwt=false`; kasus i membuktikan gateway menormalkan `X-Forwarded-For`. [Paket review](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md#bukti-fase-b). |
| H5b | Diimplementasi dan diverifikasi lokal; build belum dirilis | [Gate dan matriks layout](QUALITY.md#h5b-kode-pasang-flutter) | n/a | 27 November 2026 | Fase A Flutter. Migration H5 dan `device-pair` sudah di `Etoong Dev`; rilis menunggu build aplikasi. |
| H6a | Deployed ke Etoong Dev (migration `20261202000000`, tanpa Edge); build aplikasi menunggu rilis | `flutter analyze` 0; `flutter test` 1.625 lulus/18 dilewati; `test:pglite` 607/607; `test:functions` 94/94; `build:fresh` 43 tabel/218 fungsi; `smoke:fresh` lulus; `npm test` exit 0; layout 37/37; smoke hosted 9/9 a–h dan g2 5/5; regresi `pk06c`, `shared-register-shift`, `h2`, `h3`, `h1`, `pk06a`, `employee-profile-details`, dan `pk04a` lulus; `device-pairing-codes` a–h lulus, i dan j tidak diulang karena tidak berhubungan dengan H6a | Ya, `20261202000000` | 27–28 November 2026 | H6a.T1–T5 selesai lokal dan hosted. Migration `20261202000000_phase2_28_employee_multi_branch_access.sql`, K22–K27, backfill K23, Flutter multi-cabang Kasir & `homeStoreId`, serta [paket review `db push`](EMPLOYEE_MULTI_BRANCH_ACCESS_DB_PUSH_REVIEW.md). Tanpa Edge baru; `hosted_pk06b_smoke_test.mjs` disesuaikan tapi tidak dijalankan. Build aplikasi menunggu rilis. |
| H6b-a | Deployed ke Etoong Dev (migration `20261203000000`, tanpa Edge); build aplikasi menunggu rilis | `flutter analyze` 0; `flutter test` 1.625 lulus/18 dilewati; `test:pglite` 614/614; `test:functions` 94/94; `build:fresh` 43 tabel/219 fungsi; `smoke:fresh` lulus; `npm test` exit 0; `git diff --check` exit 0; smoke hosted a–h lulus; 9 suite regresi hosted lulus | Ya, `20261203000000` | 28–29 November 2026 | H6b.T1–T2, T5 (PGlite `phase2_29_branch_wizard_and_catalog_copy.test.mjs` 7/7), T6 lokal dan Fase B hosted selesai. `create_branch` 9-arg dan `copy_catalog` aktif di `Etoong Dev`; smoke a–h dan 9 regresi (`pk06c`, `shared-register-shift`, `h2`, `h3`, `h1`, `pk06a`, `employee-profile-details`, `employee-multi-branch-access`, `pk04a`) lulus. `device-pairing-codes` & `pk06b` tidak dijalankan. Build aplikasi menunggu rilis. Lihat [paket review `db push`](BRANCH_WIZARD_AND_CATALOG_COPY_DB_PUSH_REVIEW.md). |
| H6b-b | Diimplementasi dan diverifikasi lokal; build aplikasi menunggu rilis (server H6b-a sudah di `Etoong Dev`) | `flutter analyze` 0; Flutter 1.719 lulus/18 dilewati; 48/48 kombinasi wizard dan 12/12 picker; PGlite 614/614; fungsi 94/94; `build:fresh` 43 tabel/219 fungsi; `smoke:fresh` lulus; `npm test` exit 0 | n/a | 28 November 2026 | H6b.T3–T5 selesai lokal. Wizard dan kode pasang dengan cabang baru terpilih. Build aplikasi menunggu rilis; migration H6b-a sudah terpasang di `Etoong Dev`. |
| L1 | Diimplementasi dan diverifikasi lokal, termasuk L1.T8. Build 4 terpasang di Xiaomi. | Gate L1 dan `lock_switch_employee_black_screen_test.dart` 4/4. APK build 4: `versionCode` 2004 (ARM64) dan 4004 (x86_64), sertifikat kunci debug SHA-256 `001dd61d…9ed92e`. ADB mengonfirmasi 2004 terpasang di Xiaomi. | n/a (tanpa server) | 1 Desember 2026 (pemasangan) | Hasil L1.T8 dan L1.T9 ada di [UAT putaran 2](QUALITY.md#putaran-2-build-4). |
| L2 | Deployed ke Etoong Dev (migration `20261204000000` dan `20261205000000`; Edge tidak ada) | Gate gabungan L2–L4 (lihat L4) | Ya, `20261204000000` dan `20261205000000` | 30 November 2026 | `list_open_shifts` dan kartu Laci terbuka (K34, K35 final). |
| L3 | Deployed ke Etoong Dev (migration `20261204000000` dan `20261205000000`; Edge tidak ada) | Gate gabungan L2–L4 (lihat L4) | Ya, `20261204000000` dan `20261205000000` | 30 November 2026 | WhatsApp Pemilik tanpa OTP (D10, K12), tanpa Nama Lengkap ganda. L3.T3 menunggu teks dan URL syarat dan privasi dari PO; L3.T4 (D11) ditunda. |
| L4 | Deployed ke Etoong Dev (migration `20261204000000` dan `20261205000000`; Edge tidak ada) | Flutter 1.954 lulus/18 dilewati; PGlite 649/649; Functions 94/94; `build:fresh` 43 tabel/222 nama fungsi unik. Smoke hosted `fb0a6df2`: a, b, c, e lulus; `is_stale=true` dilewati (PGlite dan UAT W jika ada shift hari sebelumnya), signup WhatsApp dilewati (UAT B/Q/T). Regresi: 9 dari 10 suite lulus; `pk04a` belum dijalankan. | Ya, `20261204000000` dan `20261205000000` | 30 November 2026 | Log Aktivitas (K36–K38), filter *Lainnya* (L4.T5), satu pelaku per entri (L4.T6), dan akses penuh Pemilik (K35 final). [Bukti Fase B](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md#bukti-fase-b-gabungan-20261204000000--20261205000000-30-november-2026). |
| Perbaikan UAT putaran 2 | F1-F7 `implemented` dan `verified locally`; belum diuji di perangkat. | [Skenario uji ulang dan build 5](QUALITY.md#putaran-3-build-5): `flutter analyze` 0; Flutter 2.012 lulus/18 dilewati; PGlite 649/649; Functions 94/94; `build:fresh` 43 tabel/222 fungsi; `smoke:fresh` lulus; `git diff --check` exit 0; gerbang hosted PK-04a 10/10 lulus, residu 0 | n/a (tanpa server) | 1 Desember 2026 | Task 0 dilewati sesuai toggle PO. Commit lokal `4cab336`, `e8570bd`, `e96964c`; APK build 5 2005/1005/4005 belum dipasang. |
| Struktur per peran | Migration dan Edge `create-employee` v4 deployed ke Etoong Dev. Build 6 dibuat; belum diuji di perangkat. | Flutter 2.155 lulus/18 dilewati; PGlite 658/658; Functions 95/95; fresh 43 tabel/223 nama fungsi; B1–B7 lulus, B6 seluruh suite termasuk `pk04a` 10/10. Temuan: satu 500 pada dua login bersamaan akun sama, lulus setelah retry. | Ya, `20261206000000` | 2 Desember 2026 | [Bukti Fase B](ROLE_WORKSPACES_DB_PUSH_REVIEW.md#b6-smoke-hosted-berurutan-lulus) dan [skenario Putaran 4](QUALITY.md#putaran-4-r1r4). APK 2006/1006/4006 belum dipasang. |
| Tampilan Pemilik — Fase 1 | F1-1..F1-4 `implemented` dan `verified locally` (Flutter lokal saja); belum diuji di perangkat. | [Gate & matriks layout](QUALITY.md#tampilan-pemilik--fase-1-2-desember-2026-lokal-saja): `flutter analyze` 0; Flutter 2.211 lulus/18 dilewati; PGlite 658/658; Functions 95/95; `smoke:fresh` lulus; `git diff --check` exit 0 | n/a (Flutter lokal saja) | 2 Desember 2026 | Keputusan U1, U4, U10 (navigasi), dan U15. Tanpa SQL/Edge/build APK/push. |
| Tampilan Pemilik Fase 2 | M dan F2-1–F2-3 diimplementasi dan diverifikasi lokal. | [Gate dan matriks layout](QUALITY.md#tampilan-pemilik-fase-2-lokal-saja) | Etoong Dev, `20261207000000` | 3 Desember 2026 | [Review migration dan smoke](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b). Belum diuji di perangkat. |
| Tampilan Pemilik Fase 3 & Penutupan (K1–K4) | Tampilan Pemilik = deployed ke Etoong Dev, belum diuji di perangkat. | [Gate dan matriks Penutupan K1–K4](QUALITY.md#penutupan-tampilan-pemilik-k1k4-lokal-saja) dan [hasil regresi hosted](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md#hasil-penerapan-fase-b) | Etoong Dev, `20261207000000` | 3 Desember 2026 | Keputusan `U9`–`U13` (`F3-1`..`F3-5`), koreksi `K1`–`K4` (`RENAME_LACI: DISETUJUI`); UAT perangkat masih terbuka. |
| Rapikan tata letak — UI-1 | `U1-1`..`U1-5` `implemented` dan `verified locally` (Flutter lokal saja). | [Gate dan matriks UI-1](QUALITY.md#rapikan-tata-letak--ui-1-3-desember-2026-lokal-saja): `flutter analyze` 0; Flutter 2.466 lulus/18 dilewati (`02:37`); PGlite 667/667; Functions 95/95; `smoke:fresh` lulus; `git diff --check` exit 0 | n/a (Flutter lokal saja) | 3 Desember 2026 | Keputusan `T1`–`T5` (3 Desember 2026): identitas menu samping tablet (`U1-1`), hamburger tunggal menu samping (`U1-2`), `AppPage` & `AppResponsiveGrid` lebar penuh `1.680 dp` (`U1-3`), `AnchoredSelect` pemilih satu nilai (`U1-4`), dan popup terpusat *"Jadikan perangkat ini kasir outlet"* (`U1-5`). Paket `UI-2` menyusul terpisah. |
| Rapikan tata letak (UI-2) | `U2-1`..`U2-9` diimplementasi dan diverifikasi lokal; masuk Build 7, terpasang di Xiaomi (2007) dan emulator (4007). Belum UAT. | [Gate dan matriks UI-2](QUALITY.md#rapikan-tata-letak--ui-2-3-desember-2026-lokal-saja): `flutter analyze` 0 (`9,5s`); Flutter 2.567 lulus/18 dilewati (`03:09`); PGlite 667/667; Functions 95/95; `smoke:fresh` lulus; `git diff --check` exit 0 | UI Flutter; `20261207000000` sudah di Etoong Dev | 3 Desember 2026 | [APK Build 7](QUALITY.md#build-7-3-desember-2026), HEAD sumber `6879850`. Commit per kelompok `0affe40`, `bd02bfe`, `5530192`, `780b454`, `40a93fe`, `d6e5268`, `948cfa8`, `dc9f123`, `8fdcdff`, `a4a89f8`. |
| Pengaturan dan grafik tren (UI-3) | Pengaturan dua panel adaptif, grafik tablet mengisi kartu, dan hygiene Git. Belum UAT. | [Gate dan matriks UI-3](QUALITY.md#ui-3-pengaturan-dua-panel-dan-grafik-tren) | Cleanup fixture saja, tanpa perubahan skema | 3 Desember 2026 | Cleanup empat fixture H2/H3 dan tiga akun karyawan selesai; residu 0. |
| Perbaikan kecil UI-4 (`U4-1`–`U4-3`) | `implemented`, `verified locally`; migrasi terpasang bersama ISO-1. | [Gate dan matriks UI-4](QUALITY.md#ui-4-pemilihan-outlet-kasir-pengaturan-satu-permukaan-dan-form-ubah-outlet-lengkap-3-desember-2026-lokal-saja) | Ya, `20261208000000` (SHA-256 `7B93…862B`) | 3 Desember 2026 | Gate ACL lulus dengan kriteria G0 dari PO (4 Desember). |
| Layout HP (`U5-1`–`U5-6`) | Aksi halaman pindah ke bawah judul di HP; filter, kartu, dan form Karyawan dirapikan. Outlet asal wajib dipilih di Pusat; penugasan tambahan hanya tampil untuk Pemilik. | [Matriks dan audit UI-5](QUALITY.md#ui-5-layout-hp-dan-outlet-asal-karyawan) | Klien Flutter | 4 Desember 2026 | Pemilihan outlet kode pasang mengikuti U4-1. [Build 10](QUALITY.md#build-10) terpasang di Xiaomi dan emulator. UAT belum. |
| BUG-1 | Dialog kode pasang bertahan saat sesi Pemilik dimuat ulang. Daftar perangkat dan kode aktif bisa disegarkan manual, saat aplikasi kembali, dan setiap 15 detik selama layar terlihat. | [Bukti merah-hijau dan gate BUG-1](QUALITY.md#bug-1-kode-pasang-dan-daftar-perangkat-pemilik) | Klien Flutter | 4 Desember 2026 | UAT belum. |
| BUG-1b | K1: galat peran di layar Perangkat memberi opsi coba lagi; tampilan Pemilik tetap ada dengan aksi pengelolaan terkunci. K2: grup, pilihan panel, dan draf Pengaturan Pusat bertahan saat peran dimuat ulang untuk akun yang sama. | [Bukti merah-hijau dan gate BUG-1b](QUALITY.md#bug-1b-peran-kosong-sesaat-di-layar-perangkat-dan-kode-pasang) | Klien Flutter | 4 Desember 2026 | Build 11 terpasang (2011/4011); UAT belum. |
| ISO-1 (`K-ISO-1`–`K-ISO-3`) | Isolasi kategori produk dan daftar karyawan per outlet; G0/H1/H2 lulus; Build 9 terpasang, belum UAT. | [Gate, matriks, hosted, dan Build 9](QUALITY.md#iso-1-isolasi-kategori-dan-karyawan-per-outlet) | Ya, `20261209000000`, bersama UI-4 dalam satu [backup](QUALITY.md#hasil-hosted) dan satu `db push`. | 3 Desember 2026 | 48 migrasi lokal/hosted. H2: 5 suite hosted lulus, `pk04a` ditunda (di luar 07:00–23:30 WIB), `pk06b` tidak dijalankan. Build 9 2009/1009/4009, sertifikat dan hash terverifikasi, terpasang di Xiaomi dan emulator. UAT belum. |
| Paket Design System (`DS-1`–`DS-5`) | Selesai (`DS-1` token/Inter, `DS-2` header & navigasi, `DS-3a/b/c` dashboard/grafik/absensi/rekap kas, `DS-4` POS & keranjang, `DS-5` layar pendukung & sapuan akhir). **UAT: belum.** | [Gate dan ratchet DS-1–DS-5](QUALITY.md#paket-design-system-ds-1ds-5): `flutter analyze` 0; Flutter 3.292 lulus/18 dilewati; PGlite 675/675; Functions 95/95; `smoke:fresh` lulus; ratchet `514 / 192 / 0`; `git diff --check` exit 0 | n/a (tampilan Flutter saja) | 5 Desember 2026 | Keputusan `D1=YA`, `D2=YA`, `D4=YA`. Token legacy dihapus seluruhnya (`351 -> 0` sejak 0b). Build 18 disiapkan untuk Xiaomi & emulator. |
| UAT | Hasil PO build 4 tercatat. Putaran 3 menunggu uji perangkat; `DS-1`–`DS-5` belum UAT. | [Putaran 2](QUALITY.md#putaran-2-build-4), [Putaran 3](QUALITY.md#putaran-3-build-5) | n/a | 1 Desember 2026 | Ulangi G, W, V, X, O, T, J, dan grafik minus; plus verifikasi tampilan `DS-1`–`DS-5` (UAT: belum). |
| PK-09 | Belum | | | | |

**Riwayat paket sebelumnya** (PK-01 sampai PK-08, evidence hosted dan lokal) ada di `docs/QUALITY.md`, `docs/HISTORY.md`, dan file review `db push` per paket di `docs/`.
