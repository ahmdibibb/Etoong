# Paket review db push Detail karyawan

Fase B deployed ke Etoong Dev (`yxqfxlcduvbfbfyrpvbg`) pada 27 November 2026.
Migration `20261130000000` dan Edge `create-employee` v3 aktif. Smoke dan
regresi hosted selesai. Build aplikasi masih menunggu rilis.

| Item | Nilai |
|---|---|
| Migration | [`20261130000000_phase2_26_employee_profile_details.sql`](../supabase/migrations/20261130000000_phase2_26_employee_profile_details.sql) |
| SHA-256 | `5a56850d5a691cdfcb6f0e74461ec0fe22a81585225166aa60bfda389f1629b8` |
| Perubahan skema | Empat kolom `employees`, empat CHECK, satu unique index, empat fungsi baru, satu trigger, backfill, dan tiga RPC dibuat ulang. |
| Data | Backfill `employee_number` untuk seluruh baris lama. Tanpa DML lain; tidak mengubah email Auth, profil, atau tabel lain. |
| Edge di hosted | `create-employee` v3 menerima dan memvalidasi `position`, `phone`, `employee_number`, `contact_email`, lalu mengirim named argument ke RPC. |
| Bukti | [Gate lokal, smoke, dan regresi Fase B](QUALITY.md#detail-karyawan-fase-b-27-november-2026). |

## Objek dan ACL

ACL diukur pada PGlite sebelum dan sesudah migration. `Klien` berarti
`EXECUTE` untuk `postgres` dan `authenticated`; `Edge` berarti `postgres` dan
`service_role`; `Privat` hanya `postgres`. Semua menutup PUBLIC dan `anon`.

| Objek | Perubahan | ACL sebelum → sesudah |
|---|---|---|
| `employees.position`, `phone`, `employee_number`, `contact_email` | Kolom nullable. Nilai hanya dibaca lewat RPC; tidak ada grant kolom baru untuk `anon`/`authenticated`. | Tertutup → tertutup |
| `employees_organization_number_unique` | Unique pada `(organization_id, upper(employee_number))` untuk NIP tidak null. | Baru |
| `employees_position_format`, `employees_phone_format`, `employees_number_format`, `employees_contact_email_format` | CHECK format dan panjang. | Baru |
| `private_employee_number_prefix(text)` | Prefiks NIP dari nama usaha dan tahun Jakarta. | Privat (baru) |
| `private_next_employee_number(uuid)` | Nomor urut berikutnya per organisasi, kunci advisory, batas 9999. | Privat (baru) |
| `private_assign_employee_number()` | Trigger `BEFORE INSERT` mengisi NIP kosong; `zz_assign_employee_number`. | Privat (baru) |
| `private_normalize_employee_profile(text, text, text, text)` | Validasi dan normalisasi bersama untuk create dan update. | Privat (baru) |
| `create_employee_account(uuid, uuid, text, text, uuid, uuid, text, boolean, text, text, text, text)` | Signature 8-arg dihapus. Empat parameter baru punya default. Tolak ID karyawan dari cabang/usaha lain dengan `P0002`. NIP ganda dipetakan ke `23514`. | Edge → Edge |
| `update_employee_profile(uuid, uuid, text, text, text, text)` | RPC baru. Owner semua target yang memenuhi syarat; Manager hanya Kasir, Gudang, Staf. Diri sendiri, Pemilik, dan karyawan noninternal `42501`. Cross-store `P0002`. Audit tanpa nilai kontak. | Baru: Klien |
| `list_team_members(uuid)` | Tambah `position`, `phone`, `employee_number`, `contact_email`, `home_store_id`. Guard `staff.manage` tetap. | Klien → Klien |

`private_employee_admin_guard`, `has_store_permission`, tabel, RLS, dan grant
tabel lama tidak diubah.

## Backfill

- Tahun mengikuti saat migration dijalankan di `Asia/Jakarta`, bukan
  `created_at` baris.
- Urutan per organisasi: `created_at`, lalu `id`. Empat digit mulai `0001`.
- Hanya baris dengan `employee_number IS NULL` yang diisi.
- Organisasi dengan lebih dari 9999 karyawan pada tahun yang sama akan gagal
  pada baris ke-10000 dan transaksi migration dibatalkan. Periksa hitungan ini
  di preflight.
- Prefiks: dua huruf A–Z pertama dari nama organisasi; kurang dari dua huruf
  diisi `X`. Angka dan simbol diabaikan. Nama `éÉ A` menjadi `AX`.

## Risiko

1. **NIP lama bisa bertabrakan.** Dua organisasi berbeda tidak bertabrakan
   karena unique menyertakan `organization_id`. Dalam satu organisasi, NIP
   manual lama yang sama tanpa beda kapital akan menggagalkan migration.
   Preflight harus menghitung duplikat `(organization_id, upper(employee_number))`
   pada data hosted sebelum push; saat ini kolomnya belum ada, jadi hitungan
   dilakukan pada data calon setelah dry-run di salinan.
2. **Lock NIP per organisasi.** `pg_advisory_xact_lock` hanya berlaku antar
   transaksi di database yang sama. Dua penulis bersamaan tetap diserialisasi;
   balapan dua koneksi nyata belum diuji.
3. **RPC yang dibuat ulang.** `create_employee_account` dan
   `list_team_members` di-`DROP` lalu `CREATE`, sehingga grant lama hilang dan
   harus cocok dengan ACL di tabel. Tes PGlite menjalankan payload delapan
   named argument dari Edge `2bf7bc4` sebagai `service_role`. PostgreSQL
   memilih fungsi 12-arg lewat empat default dan mengisi NIP otomatis.
   PostgREST bisa masih memakai cache skema lama sesudah push. Periksa
   OpenAPI `GET /rest/v1/` dengan role `service_role` dan pastikan
   `/rpc/create_employee_account` sudah menampilkan empat parameter baru
   serta `/rpc/update_employee_profile` terlihat dengan role yang berizin.
   Pemeriksaan ini baca-saja. Lihat [dokumentasi cache skema PostgREST](https://docs.postgrest.org/en/stable/references/schema_cache.html).
4. **Build lama.** Aplikasi lama tidak mengirim empat detail; parameter default
   membuat panggilan tetap sah. NIP otomatis tetap terisi oleh trigger. Build
   lama tidak menampilkan NIP/posisi dan tidak memakai `home_store_id`.
5. **Format nomor.** Normalisasi ponsel membuang spasi dan tanda hubung. Nomor
   dengan awalan `+62` disimpan apa adanya; nomor `62...` tanpa `+` juga
   diterima. Data lama tidak dinormalisasi karena kolomnya baru.
6. **Email kontak.** Tidak pernah dikirim ke Supabase Auth dan tidak dipakai
   untuk masuk. Risiko kebocoran hanya lewat RPC `list_team_members` yang sudah
   dijaga `staff.manage`.

## Urutan rilis

1. **Migration** `20261130000000_phase2_26_employee_profile_details.sql`.
2. **Edge `create-employee`** dengan validasi dan named argument baru.
3. **Build aplikasi** yang menampilkan detail, Ubah data, dan `home_store_id`.

Setelah cache PostgREST melihat skema baru, Edge lama tetap bisa membuat
karyawan selama jeda antara push dan deploy. Pengiriman empat field detail
memerlukan Edge baru. Rilis build yang memakai detail setelah deploy Edge.

## Checklist persetujuan Fase B

1. Cocokkan SHA-256 dengan berkas LF dan ulangi seluruh gate lokal.
2. Catat riwayat migration target dan jumlah migration sebelum push. Backup
   yang bisa diverifikasi, signature, owner, `proacl`, hak efektif, default
   ACL, indeks, RLS, serta fingerprint data operasional.
3. Dry-run memuat tepat satu migration ini tanpa seed atau role. Persetujuan
   tertulis PO sebelum push. Jangan `db reset` atau `migration repair`.
4. Sesudah push, pastikan riwayat bertambah satu versi, signature 8-arg hilang,
   signature 12-arg tunggal, ACL cocok preflight, kolom dan index ada, dan
   fingerprint data selain `employee_number` tidak berubah.
5. Smoke hosted hanya dengan persetujuan terpisah: tambah karyawan tanpa detail,
   tambah dengan detail, NIP ganda, ubah detail, dan daftar karyawan. Periksa
   email Auth tidak berubah.
6. Deploy Edge `create-employee`, lalu rilis build aplikasi.

## Hasil penerapan Fase B

- Backup pra-migration di `D:\Etoong-db-backups\20261127_155148_pra_employee_details`
  memuat 313 berkas yang lolos pemeriksaan SHA-256. Hash `checksums.sha256`
  adalah `42D9CF61AF9E2A3D15793E3593D77740CD3DE6903CEBE2108381FD1C02802B47`.
  Dry-run memilih tepat `20261130000000_phase2_26_employee_profile_details.sql`,
  dengan nol seed dan nol role.
- Push selesai pukul 16.06.22,746 WIB. Deploy `create-employee` mulai sekitar
  1 ms kemudian dan selesai 3,643 detik setelah push. Edge naik dari versi 2
  ke 3 dengan konfigurasi `verify_jwt` tetap sama.
- Riwayat hosted bertambah dari 38 ke 39 migration. Katalog mencatat 211
  fungsi publik, empat kolom, empat CHECK, indeks unik NIP, dan trigger baru.
  `create_employee_account` memiliki satu signature 12 argumen dengan grant
  `postgres` dan `service_role`. `update_employee_profile` dapat dieksekusi
  oleh `authenticated`. Grant `list_team_members` cocok dengan baseline.
- Setelah push, OpenAPI `GET /rest/v1/` mengembalikan HTTP 200.
  `/rpc/create_employee_account` menampilkan `p_position`, `p_phone`,
  `p_employee_number`, dan `p_contact_email`.
  `/rpc/update_employee_profile` terlihat dengan enam parameter.
- Keenam NIP hasil backfill cocok dengan simulasi. Nol NIP kosong dan nol
  duplikat. Jumlah karyawan per organisasi, ID lima tabel fingerprint, dan
  hash kolom lama `employees` cocok dengan baseline sebelum smoke.
- Smoke Detail karyawan lulus 9/9. Baris `employees` sementara Pemilik QA
  dibuat dan terhapus. Seluruh hitungan sisa fixture, termasuk sesi perangkat
  dan bucket laju baru, bernilai nol. Rincian tujuh suite dan residu
  operasional QA tercatat di [QUALITY](QUALITY.md#detail-karyawan-fase-b-27-november-2026).
