# Paket review db push H5a: kode pasang perangkat

Fase A terverifikasi lokal. Persetujuan Fase B diperlukan sebelum akses hosted.

| Item | Nilai |
|---|---|
| Migration | [`20261201000000_phase2_27_device_pairing_codes.sql`](../supabase/migrations/20261201000000_phase2_27_device_pairing_codes.sql) |
| SHA-256 (LF) | `d69ca3cfb58f9c3f105dfcf6009580f50db2573874956343e23c0273d57308cd` |
| Data | Tanpa backfill atau mutasi data saat migration. |
| Deploy Edge | `device-pair` dengan `--no-verify-jwt`. Tidak ada perubahan konfigurasi Auth. |
| Bukti | [Gate lokal H5a](QUALITY.md#h5a-kode-pasang-server). |

## Objek dan ACL

| Objek | Perubahan | ACL sebelum → sesudah |
|---|---|---|
| `device_pairing_codes` | FK cabang `CASCADE`; FK pembuat, pencabut, dan perangkat hasil tukar `SET NULL`. SHA-256 unik; CHECK masa berlaku, status, dan hash. Indeks `idx_device_pairing_codes_active` untuk kode yang belum dicabut/dipakai. | Baru. RLS aktif tanpa policy; PUBLIC, `anon`, `authenticated`, dan `service_role` tidak punya hak tabel. |
| `security_rate_limits_kind_check` | `DROP` dan `ADD` dengan nama sama. Tambah `pair_ip` dan `pair_global`, pertahankan lima kind lama. Nama dan definisi lama terkonfirmasi di PGlite; cek ulang di hosted. | Hak tabel tetap. |
| `register_device(text,text)` | `CREATE OR REPLACE` dari `phase2_22`. Guard, urutan validasi, SQLSTATE, hasil, dan jalur `password`/`first_device` tetap. | ACL lama tetap; `authenticated` tetap bisa memanggil. |
| `private_insert_registered_device(uuid,text,text,uuid,text)` | Inti registrasi dan audit. Pemanggil mengunci cabang dulu. | Baru. Hanya pemilik fungsi. |
| `create_pairing_code(uuid)`, `list_pairing_codes(uuid)`, `revoke_pairing_code(uuid)` | Pengelolaan kode oleh Pemilik. Pembuatan perlu kata sandi segar; daftar dan cabut tidak. | Baru. `authenticated` dan pemilik fungsi. |
| `private_redeem_pairing_code(text,text)` | Kunci kode dan cabangnya, buat perangkat, lalu tandai kode terpakai dalam transaksi yang sama. | Baru. `service_role` dan pemilik fungsi. |

ACL baru juga diperiksa di PGlite dengan simulasi grant default Supabase
untuk `anon`, `authenticated`, dan `service_role`. Pada simulasi ini,
`register_device` mempertahankan grant `service_role` yang diwarisi.
Edge menghitung batas laju lewat ACL `private_rate_limit_hit` yang sudah ada.
`store_activity_log` mencatat `pairing_code.created`, `pairing_code.revoked`,
`pairing_code.consumed`, dan `device.registered` dengan `path: pairing_code`.
Audit hanya memuat ID, waktu, pelaku, dan nama perangkat yang relevan.
D3 dan K7 tetap berlaku: tidak ada register yang dipasang di data perangkat.

## Review keamanan

- **Ruang kode.** Enam karakter dari 31 simbol memberi `31^6 = 887.503.681`
  kemungkinan. Byte `248–255` ditolak untuk menghindari bias modulo. Jika
  ada `N` kode yang bisa ditukar secara serentak, peluang tebakan acak per
  percobaan `N / 887.503.681`. Untuk 100 kode aktif, sekitar 1 banding
  8,88 juta per percobaan. Batas 5/IP dan 100 global berlaku per jendela tetap
  15 menit; percobaan dapat berdekatan saat berganti jendela. Pastikan gateway
  membentuk header IP tepercaya; IP yang tidak tersedia berbagi `unknown`.
- **Galat.** Format salah, hash token salah, kode tidak berlaku, dan token
  duplikat memberi 400 dengan isi identik. Waktu respons tidak konstan:
  format salah tidak memanggil RPC tukar; pencarian dan penguncian baris
  yang ada dapat menambah waktu. Pembatasan laju tetap berlaku di jalur itu.
- **Hash tanpa garam.** SHA-256 memungkinkan satu pencarian langsung dan
  keunikan lintas cabang. Jika isi DB bocor, ruang 887 juta dapat diperiksa
  offline; 48 jam dan sekali pakai membatasi dampak, tetapi tidak mencegah
  penyerang mendahului pemegang kode. Alternatif untuk Fase B bila risiko ini
  tidak diterima: HMAC dengan kunci dari secret server di luar dump DB;
  generator SQL dan Edge perlu skema pengelolaan kunci yang sama.
- **Batas global.** Permintaan yang sudah ditolak oleh bucket IP tetap
  mengurangi kuota global. Satu sumber yang terus mengirim dapat menahan
  pemasangan sah sampai jendela baru. Sebelum rilis, sepakati pemantauan 429
  dan mitigasi di gateway bila penyalahgunaan mengganggu pemasangan.
- **Penyimpanan.** Hash unik mencakup kode lama, sehingga kode yang sudah
  digunakan tidak diterbitkan kembali selama barisnya disimpan. Fase A tidak
  menambah pekerjaan penghapusan kode berkala.

## Urutan dan gate Fase B

1. Backup dan catat baseline: riwayat migration, signature/owner/ACL efektif
   dan default ACL, CHECK `security_rate_limits_kind_check`, dan keberadaan
   `extensions.gen_random_bytes(integer)`. Cocokkan hash LF dan pastikan
   dry-run memilih tepat migration ini. Minta persetujuan PO sebelum push.
2. Setelah migration diterapkan, verifikasi satu versi baru, RLS dan hak
   efektif, indeks/CHECK/FK, serta tidak ada mutasi data. Deploy `device-pair`
   dengan `--no-verify-jwt` setelah persetujuan. H5b menyusul setelah smoke.
3. Smoke dengan persetujuan terpisah, di data QA terisolasi: Pemilik segar
   membuat kode dan mendapat kode mentah sekali; kata sandi lama, non-Pemilik,
   dan cabang nonaktif ditolak; batas lima aktif, daftar tanpa rahasia, dan
   cabut idempoten. Tukar kode sah dan cek perangkat/bukti audit. Bandingkan
   respons kode salah, dicabut, habis, sudah dipakai, pembuat kehilangan izin,
   dan hash token duplikat. Rencanakan tepat enam pembuatan yang sukses
   (isi lima slot, lalu ganti satu kode yang dicabut), satu percobaan kode
   keenam yang ditolak sebelum bucket, serta satu `register_device` untuk
   fixture token duplikat. Cabang QA utama memakai tujuh dari sepuluh jatah
   `admin` per jam. Pembuatan yang gagal pada pemeriksaan kata sandi atau
   peran tidak mencapai bucket. Jangan jalankan suite perangkat lain di
   cabang QA yang sama pada jendela itu.
4. Jalankan `Promise.all` dua penukaran satu kode lewat dua permintaan HTTP
   dengan token berbeda: tepat satu 200, satu 400 dengan isi seragam, satu
   perangkat dan satu audit konsumsi. PGlite hanya membuktikan urutan pada
   satu koneksi; balapan belum diuji.
5. Pastikan permintaan berformat salah ikut dihitung dan percobaan IP ke-6
   mendapat 429 dengan field `retry_after` di body. `toResponse` membentuk
   JSON, lalu `createPublicEdge` turut mengisi header `Retry-After`.
   Di Fase B, verifikasi gateway dengan satu uji terkontrol terhadap header
   `X-Forwarded-For` palsu. Jika kunci bucket berubah, catat temuan untuk
   `device-pair` dan `device-login`, yang memakai ekstraksi IP sama.
   Untuk penukaran kode, batas global saat itu menjadi satu-satunya penahan
   yang tidak bergantung pada IP kiriman klien.
   Uji batas global hanya pada lingkungan terisolasi atau dalam jendela
   eksklusif yang disetujui agar tidak menghabiskan kuota pengguna lain.
6. Catat ID fixture serta kunci bucket, tanpa merekam kode atau hash.
   `service_role` sengaja tidak punya hak di `device_pairing_codes`. Sebagai
   Pemilik QA, cabut semua kode QA yang masih aktif melalui
   `revoke_pairing_code`. Terima baris kode terpakai, dicabut, atau kedaluwarsa
   beserta audit QA sebagai residu; jangan menulis langsung ke tabel kode.
   Hapus perangkat hasil tukar dan perangkat fixture melalui REST seperti
   biasa. Bersihkan bucket IP/admin yang khusus QA. Biarkan bucket `global`
   bersama habis; hapus hanya bila eksklusif dan tidak berisi trafik lain.
   Cocokkan hasil akhir dengan baseline dan residu yang disetujui.
