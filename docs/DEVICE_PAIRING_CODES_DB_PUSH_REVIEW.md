# Paket review db push H5a: kode pasang perangkat

Fase A terverifikasi lokal. Fase B memisahkan baseline baca-saja, backup
dan dry-run, push dan deploy, serta smoke tulis.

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
3. Jalankan `npm --prefix supabase/tests run test:hosted:device-pairing-codes`
   dengan `-- --dry-run` untuk preflight baca-saja. Mode tulis hanya dengan
   persetujuan terpisah. Smoke memakai toko, Pemilik, Kasir A, dan perangkat
   fixture **QA Laci Bersama**. Kode hanya tampil saat dibuat; daftar tidak
   berisi kode atau hash. Pemilik dan Kasir pada sesi perangkat ditolak oleh
   guard kata sandi saat membuat kode; Kasir juga ditolak saat daftar dan
   cabut. Kode kedaluwarsa, cabang nonaktif, dan pembuat yang sudah bukan
   Pemilik diuji di PGlite saja.
   Jatah `admin`: enam pembuatan sukses (lima slot lalu ganti satu kode
   dicabut), nol `register_device` karena uji hash duplikat memakai
   perangkat QA yang sudah ada. Percobaan keenam ditolak sebelum bucket
   saat kelima slot terisi. Gunakan fixture secara eksklusif sampai cleanup,
   termasuk selama jeda antarjendela.
4. Jalankan `Promise.all` dua penukaran satu kode lewat dua permintaan HTTP
   dengan token berbeda: tepat satu 200, satu 400 dengan isi seragam, satu
   perangkat dan satu audit konsumsi. PGlite hanya membuktikan urutan pada
   satu koneksi; balapan belum diuji.
5. Pastikan permintaan berformat salah ikut dihitung dan percobaan IP ke-6
   mendapat 429 dengan field `retry_after` di body. `toResponse` membentuk
   JSON, lalu `createPublicEdge` turut mengisi header `Retry-After`.
   Jalankan kelompok e/f/h, g, i, lalu j pada empat jendela alami, dengan
   `pair_global` masing-masing 4, 5, 3, dan 6 hit. Sesi Pemilik di-refresh
   (`grant_type=refresh_token`) sebelum tiap kelompok dan sebelum cleanup;
   klaim `sub` dicocokkan. Sesi perangkat Pemilik dan Kasir (kasus b dan c)
   langsung di-logout dan binding-nya dihapus setelah kasus c.
   Kasus i mengirim tiga `invalid-format` pada satu jendela: tanpa header,
   dengan `X-Forwarded-For: 203.0.113.10`, dan `198.51.100.20`. Satu kunci
   `pair_ip` berhitungan 3 berarti gateway menormalkan header (PASS). Hanya
   bucket pada jendela kasus i yang dihitung; jendela e/f/h dan g diabaikan.
   Lebih dari satu kunci dicetak sebagai `TEMUAN KEAMANAN: X-Forwarded-For
   dapat dipalsukan` tanpa nilai kunci, lalu smoke lanjut tanpa FAIL. Review
   sumber menemukan `device-pair` dan `device-login` sama-sama mengutamakan
   entri pertama `X-Forwarded-For`; keamanan bergantung pada normalisasi
   gateway.
6. Sebagai Pemilik QA, cabut kode aktif dari run lewat `revoke_pairing_code`.
   Logout sesi uji dan hapus binding, perangkat hasil tukar, bucket
   store/perangkat baru milik QA, serta audit dengan target ID dari run
   jika REST mengizinkan. Kode terminal tetap tersimpan. Bucket `pair_ip`
   dan `ip` tidak dapat diatribusikan ke run dari respons, `pair_global`
   dipakai bersama, dan hit `admin` tetap dihitung sampai jendelanya
   berakhir. Laporkan hitungan residu per jenis.

### Bukti persiapan Fase B

H5b sudah tercatat sebagai `880cbab`; `master` dan `origin/master` menunjuk
commit yang sama pada awal tahap ini. Hash berkas migration dan hash setelah
normalisasi LF sama, sesuai tabel di atas. Baseline baca-saja tersimpan di
`D:\Etoong-db-backups\20261127_184343_baseline_h5`.

- 39 migration, terakhir `20261130000000`. Tabel dan kelima fungsi H5 belum
  ada; total fungsi publik 211. `extensions.gen_random_bytes(integer)` ada.
- CHECK persis: `CHECK ((kind = ANY (ARRAY['store'::text, 'ip'::text, 'device'::text, 'device_fail'::text, 'admin'::text])))`.
- `register_device(p_name text, p_token_hash text)` milik `postgres`,
  dengan EXECUTE untuk `postgres`, `authenticated`, dan `service_role`.
  `md5(prosrc)` adalah `8ea2c03aa4a2784194d323639f4023f6`; ACL efektif
  dan default ACL fungsi publik tersimpan di `database.json`.
- 8 perangkat terdaftar (ID dan fingerprint tersimpan), 114 entri audit.
  Bucket: admin 4, device 11, ip 9, store 6, device_fail 0.
- `device-login` ACTIVE v2, `verify_jwt=false`; `device-pair` belum ada.

Pemeriksaan suite hosted yang ada tidak menemukan pencocokan persis CHECK
kind atau isi `register_device`. Regresi H2 dan PK-06c menguji perilaku RPC.

Dry-run baca-saja tidak boleh memanggil fungsi privat: peran `supabase db
query` tidak punya EXECUTE untuk `private_store_role_of`. Peran fixture
karena itu dibuktikan lewat `stores.owner_id` dan `store_members`.

### Bukti Fase B

Backup pra-push `D:\Etoong-db-backups\20261127_185905_pra_h5` (318 checksum
cocok, 0 hilang/mismatch) disimpan di luar repo. Push `2026-11-27
20:00:53–20:00:55` WIB dan deploy `device-pair` ±20:01 WIB, keduanya exit 0.

| Cek hosted (baca-saja) | Baseline | Sesudah |
|---|---|---|
| Migration | 39, terakhir `20261130000000` | 40, terakhir `20261201000000` |
| CHECK kind | 5 kind | 7 kind (+`pair_ip`, +`pair_global`) |
| Fungsi publik | 211 | 216 (+5) |
| `device_pairing_codes` | absen | ada, RLS aktif, ACL hanya `postgres`, tanpa hak peran lain |
| `create/list/revoke_pairing_code` | — | EXECUTE hanya `authenticated` |
| `private_redeem_pairing_code` | — | EXECUTE hanya `service_role` |
| `private_insert_registered_device` | — | EXECUTE hanya `postgres` |
| `register_device` | `md5(prosrc)` `8ea2c03a…` | signature/owner/ACL/roles sama; `md5` `a2a89391…` karena `CREATE OR REPLACE` migration baris 65 (delegasi ke `private_insert_registered_device`), bukan regresi |
| `registered_devices` | 8, fp `69304b5f…` | 8, fp identik |
| Bucket / audit | 4/11/9/6 / 114 | identik / 114 |
| `device-pair` | absen | ACTIVE v1 `verify_jwt=false` |
| `device-login` | ACTIVE v2 `verify_jwt=false` | ACTIVE v2 (tak tersentuh) |

OpenAPI: `anon` 401 (tanpa RPC), `service_role` 200 (174 RPC termasuk kelima
fungsi baru). `list_pairing_codes` dipanggil: `anon` 401, `service_role` 403
`permission denied` — sesuai ACL `authenticated`-saja.

Smoke tulis (`APPROVE_SMOKE_TULIS=1`) lulus penuh, 20:06:29–20:45:20
(2331 dtk, 3 jendela ditunggu). Kasus a–j PASS; `pair_global` e/f/h 4, g 5,
i 3, j 6; admin 6/10 (6 create, 0 register_device); `pairRequests` 18.
Kasus i: satu kunci `pair_ip` count 3 → gateway menormalkan `X-Forwarded-For`,
tanpa TEMUAN. Sisa cleanup: active/devices/bindings/auth/audit 0; residu
diterima — 2 `consumed` + 4 `revoked` baris kode mati, bucket admin 1, ip 2,
pair_global 4, pair_ip 4.

Regresi berurutan, semua exit 0: PK-06c 9/9, shared-register-shift,
H2 7/7, H3 6/6, H1, PK-06a 9/9, employee-profile-details, PK-04a 10/10.
`pk06b` tidak dijalankan.

### Operasional suite (pemulihan residu)

`hosted_device_pairing_codes_smoke_test.mjs` menunggu beberapa jendela pairing
dan butuh ~40 menit. Jalankan di latar belakang dengan batas waktu panjang;
jangan lewat perintah interaktif berbatas waktu karena proses bisa terpotong
sebelum cleanup.

Setiap ID yang dibuat dicatat ke `%LOCALAPPDATA%\Etoong\qa\runs\<runId>.json`
(tanpa kode mentah atau token): kode, perangkat, sesi, dan bucket. SIGINT/SIGTERM
menjalankan cleanup sebelum keluar. Bila proses mati mendadak, bersihkan hanya
ID run itu dengan:

```
APPROVE_SMOKE_TULIS=1 node hosted_device_pairing_codes_smoke_test.mjs --cleanup-run=<runId>
```

Residu run yang terinterupsi 27 November 2026 dibersihkan dengan
`hosted_device_pairing_codes_orphan_cleanup.mjs`: 3 kode aktif dicabut, 2
perangkat hasil pasang dihapus, sesi Pemilik 0, bucket kandidat 0; hanya 2
`pair_global` dibiarkan sampai jendelanya habis.
