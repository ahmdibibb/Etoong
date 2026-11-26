# Paket review db push H4

Fase A terverifikasi lokal. Fase B mengikuti pemeriksaan baca-saja dan persetujuan PO bertahap.

| Item | Nilai |
|---|---|
| Migration | [`20261129000000_phase2_25_register_opener_guard.sql`](../supabase/migrations/20261129000000_phase2_25_register_opener_guard.sql) |
| SHA-256 | `D8A85F27E0725F63FF26EEA4921A6FF9E2B9981A799B425C6948A216DF68900F` |
| Perubahan skema | Enam fungsi `CREATE OR REPLACE`. Satu fungsi privat dibuat ulang karena hasil tabel bertambah `locked_until TIMESTAMPTZ`. |
| Data | Tanpa DML saat migration. Ledger, RLS, matriks izin, indeks per laci, dan kolom `show_owner_in_pos` tetap ada. Indeks per orang tetap dihapus. |
| Edge yang perlu di-deploy | `device-employees` dengan konfigurasi `verify_jwt = false` yang sudah berlaku. Respons membawa `locked_until` ISO 8601 atau `null`. |
| Bukti | [Gate lokal dan perubahan assertion](QUALITY.md#h4-penjagaan-laci-dan-daftar-karyawan-fase-a). |
| Baseline Gate 1 | [Salinan di folder backup H4](<D:/Etoong-db-backups/20261127_014703_pra_h4/preflight.json>), termasuk seluruh ID register dan perangkat. |

## Fungsi dan ACL

Katalog PGlite menunjukkan ACL sebelum dan sesudah sama persis. `Privat` memberi
`EXECUTE` kepada `postgres`. `Klien` memberi `EXECUTE` kepada `postgres` dan
`authenticated`. `Edge` memberi `EXECUTE` kepada `postgres` dan `service_role`.
Ketiganya menutup akses PUBLIC dan `anon`. Pengujian juga mengulang migration
dengan simulasi ACL default Supabase. Di simulasi itu, dua fungsi klien
mempertahankan grant `service_role` yang sudah ada. Gunakan ACL aktual hosted
saat preflight Fase B.

| Fungsi | Definisi terakhir | Perubahan | ACL PGlite sebelum → sesudah |
|---|---|---|---|
| `resolve_active_shift_v2(uuid, uuid, uuid)` | `phase2_24:4` | Kunci sesi laci milik pelaku. Laci orang lain memberi `P0001` dengan pesan pembuka lain. Laci kosong memberi pesan Buka Kasir yang ada. | Privat → Privat |
| `create_transaction_with_items_internal(uuid, uuid, uuid, uuid, text, integer, text, uuid, jsonb, integer, boolean, text)` | `phase2_24:42` | Periksa pembuka pada konteks penjualan, termasuk checkout pesanan tersimpan melalui RPC v2. | Privat → Privat |
| `enforce_phase3_transaction_context()` | `phase2_24:315` | Untuk `INSERT` transaksi `completed`, `opened_by` harus sama dengan `auth.uid()`. | Privat → Privat |
| `record_cash_movement_v2(uuid, text, integer, text, text)` | `phase2_24:688` | Periksa pembuka pada sesi yang telah dikunci sebelum mencatat kas. Pelaku lain ditolak dengan `42501`. | Klien → Klien |
| `resolve_expense_shift(uuid, uuid, uuid)` | `phase2_24:782` | Register eksplisit harus dibuka pelaku. Panggilan lama memilih tepat satu laci milik pelaku. Pesan membedakan laci kosong, laci orang lain, dan beberapa laci milik pelaku. | Privat → Privat |
| `set_register_active(uuid, boolean, text)` | `phase2_14:1406` | Ambil kunci transaksi per cabang. Tolak penonaktifan jika tidak ada laci aktif lain (`23514`). | Klien → Klien |
| `private_device_employees(uuid)` | `phase2_23:3` | Abaikan `show_owner_in_pos` saat memilih nama. Tambahkan waktu kunci yang masih berlaku. `DROP` lalu `CREATE`, dengan `REVOKE` dari PUBLIC, `anon`, dan `authenticated`, serta `GRANT EXECUTE` untuk `service_role`. | Edge → Edge |

`record_expense_v1` sudah memanggil `resolve_expense_shift` sebelum menulis dan
mengunci kembali sesi yang dipilih. `guard_expense_drawer_refund`,
`resolve_correction_shift`, dan fungsi void tetap mengikuti laci asal sesuai
izin. `preview_shift_close`, `close_cash_shift_v3`, `get_active_cash_shift_v2`,
`get_cash_shift_summary_v2`, dan `get_shift_close_report` tetap bisa dipakai
pemegang `shift.close` di cabang aktif. Fungsi-fungsi itu tidak didefinisikan
ulang dalam migration H4.

## Risiko dan urutan rilis

1. **Migration → `device-employees` → build aplikasi.** Edge lama mengabaikan
   kolom baru. Build baru menerima respons lama tanpa `locked_until` dan
   menampilkan pesan H3R-c. `can_supervise` tetap dikirim untuk build lama.
2. **Build lama bisa menerima penolakan baru dari server.** Penjualan, kas
   masuk/keluar, dan pengeluaran baru di laci pembuka lain ditolak. H3R-c
   sudah mencegahnya di aplikasi. Panggilan pengeluaran lama tanpa register
   perlu tepat satu laci terbuka yang dibuka pelaku. Hasil idempoten yang
   sudah tercatat sebelum migration tetap dapat dibaca ulang tanpa mutasi.
3. **Penonaktifan ganda.** RPC mengambil kunci transaksi per cabang sebelum
   mengunci laci target. Pemeriksaan laci aktif lain memakai `FOR SHARE` untuk
   menghindari keputusan dari baris yang sudah berubah pada isolasi snapshot.
   Uji PGlite satu koneksi mencakup penolakan laci terakhir dan aktivasi ulang.
   Balapan dua koneksi PostgreSQL belum diuji. Cabang lama dengan nol laci
   aktif masih ditangani aplikasi sesuai K7.
4. **Perbedaan jam perangkat.** Hitung mundur memakai batas waktu server dan
   jam perangkat. Jika daftar masih menyatakan terkunci setelah waktu lokal
   habis, aplikasi memuat ulang berjeda ketika online. PIN pad baru aktif
   setelah server menyatakan akun bisa masuk.

## Gate calon Fase B

1. Cocokkan hash migration dengan berkas LF dan ulangi gate lokal. Riwayat H3R-a terakhir
   mencatat 37 migration sampai `20261128000000`. Ukur ulang riwayat target
   `Etoong Dev` sebelum perubahan. Lakukan backup yang bisa diverifikasi dan
   catat signature, owner, `proacl`, hak efektif, serta default ACL. Catat juga
   indeks, RLS, trigger ledger, dan fingerprint data operasional serta daftar
   cabang dengan nol laci aktif.
2. Dry-run harus memuat tepat migration `20261129000000_phase2_25_register_opener_guard.sql`
   tanpa seed atau role. Minta persetujuan tertulis PO sebelum push. Jangan
   menjalankan `db reset` atau `migration repair`.
3. Sesudah push, pastikan riwayat bertambah satu versi, ACL aktual cocok
   dengan preflight, signature privat tetap tunggal, indeks dan RLS sesuai,
   serta fingerprint data tetap sama. Baru deploy `device-employees` dengan
   persetujuan yang sesuai.
4. Jalankan smoke hosted hanya dengan persetujuan terpisah. Gunakan urutan
   `test:hosted:pk06c` setelah jeda login sesuai review H3R-a, lalu
   `test:hosted:shared-register-shift` dan `test:hosted:h3`. Cek bahwa Pemilik
   tampil walau pengaturan lama `FALSE`, batas waktu sesuai status kunci,
   dan Kasir B dapat menutup laci Kasir A setelah operasi barunya ditolak.
   Build aplikasi dirilis setelah verifikasi Edge.

## Fase B Tahap 2 (27 November 2026)

Persetujuan PO `approve backup dan dry-run H4`.

- **Backup** — `D:\Etoong-db-backups\20261127_014703_pra_h4`, selesai pukul
  01.47 WIB. Skema `public` dan `auth` terdiri dari 257 file, dengan 42 tabel
  `public` diekspor ke JSONL. **314/314 checksum SHA-256 cocok**, termasuk
  salinan baseline Gate 1. Validasi encoding, jumlah baris, dan JSON lulus.
  Seluruh 11 ID register, 6 ID perangkat, dan 7 fingerprint operasional
  cocok dengan Gate 1. Backup ini mencakup skema Auth. Data akun Auth,
  objek Storage, dan uji pemulihan tidak tercakup. [Manifest backup](<D:/Etoong-db-backups/20261127_014703_pra_h4/manifest.json>)
- **Baseline Gate 1** — `preflight.json` di folder backup menjadi rujukan
  untuk verifikasi pasca-push. SHA-256
  `FDAFF2513426D05A0F01712DFF7CE30E2ED255944C16C4E65FBFE8F767A128FD`
  cocok dengan berkas Gate 1 asli. [Baseline yang disalin](<D:/Etoong-db-backups/20261127_014703_pra_h4/preflight.json>)
- **Dry-run** — exit 0 dan `dryRun: true`, dengan target bernama `Etoong Dev`
  dan ref `yxqfxlcduvbfbfyrpvbg`. CLI mencatat `target.environment: production`.
  Daftar hanya berisi `20261129000000_phase2_25_register_opener_guard.sql`,
  dengan `seeds: []`, `roles: []`, dan `--skip-vault`. Pemeriksaan baca-saja
  pukul 01.49 WIB masih menemukan 37 migration sampai `20261128000000`.
  ACL, RLS, indeks, trigger ledger, sesi kasir terbuka, jumlah baris,
  daftar ID, dan fingerprint cocok dengan Gate 1. [Bukti dry-run](<D:/Etoong-db-backups/20261127_014703_pra_h4/dry-run.json>)

Tahap 2 berhenti sebelum push, deploy, dan smoke hosted.

## Fase B Tahap 3 (27 November 2026)

Persetujuan PO `approve push dan deploy H4`.

| Langkah | Hasil |
|---|---|
| Pra-push | Baseline Gate 1 cocok untuk riwayat, ACL, data, dan daftar ID. `device-employees` masih `ACTIVE` v3. |
| Push | 01.56.18,107–01.56.19,482 WIB. Exit 0 di `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`). Tepat `20261129000000_phase2_25_register_opener_guard.sql`, tanpa seed atau role, dengan `--skip-vault`. |
| Deploy | 01.56.19,483–01.56.22,745 WIB. Exit 0. Daftar deploy hanya `device-employees`. |
| Riwayat pasca-deploy | 38 migration. Versi terakhir `20261129000000`. |
| Katalog pasca-deploy | Signature dan ACL ketujuh fungsi cocok dengan kontrak H4. `private_device_employees(uuid)` mendapat `locked_until timestamp with time zone` dan tetap hanya memberi `EXECUTE` ke `postgres` serta `service_role`. Default ACL, RLS, indeks, dan trigger ledger cocok dengan Gate 1. |
| Data pasca-deploy | Jumlah baris 12 tabel, seluruh 11 ID register, 6 ID perangkat, dan 7 fingerprint cocok dengan Gate 1. Tiga sesi kasir terbuka tetap tercatat. |
| Edge pasca-deploy | `device-employees` `ACTIVE` v4, `verify_jwt=false`. |

[Bukti push, deploy, dan verifikasi baca-saja](<D:/Etoong-db-backups/20261127_014703_pra_h4/deployment.json>)

Status `deployed ke Etoong Dev`. Build aplikasi belum dirilis.

### Regresi hosted run awal

Persetujuan PO `approve smoke tulis H4`. PK-06c dijalankan sekali pada 02.06.55 WIB setelah jeda login PIN terukur 5.514 detik.

| Suite | Hasil | Cleanup |
|---|---|---|
| `test:hosted:pk06c` | 9/9, exit 0. Penolakan aplikasi pada login ke-26 dan ambang GoTrue pada verifikasi ke-31 terukur. | Lulus. Jumlah dan ID baris yang dipantau kembali ke baseline. |
| `test:hosted:shared-register-shift` | 9/9, exit 0. Kasir B ditolak untuk jual, kas masuk, dan pengeluaran di laci Kasir A. Pratinjau serta tutup oleh Kasir B lulus. | Lulus. Residu terbatas pada toko QA Laci Bersama. |
| `test:hosted:h3` | 6/6, exit 0. Pemilik tampil saat `show_owner_in_pos=FALSE`. | Cleanup dijalankan sebelum H1, exit 0. |
| `test:hosted:h1` | Enam butir lulus, lalu exit 1 pada 02.08.24 WIB dengan `AssertionError: Owner masih tampil` di `hosted_h1_smoke_test.mjs:416`. | Cleanup bawaan lulus dan pemeriksaan baca-saja tidak menemukan selisih dari akhir H3. |

H1 masih mengharapkan Pemilik hilang setelah `show_owner_in_pos` disetel ke `FALSE`.
Kontrak H4 dan assertion H3 yang lulus mengharuskan Pemilik tetap tampil.
Run awal dihentikan sesuai instruksi PO. [Log H1 awal](<D:/Etoong-db-backups/20261127_014703_pra_h4/smoke-h4/h1-run.log>)

### Regresi hosted lanjutan

PO menyetujui perbaikan skrip tes dan melanjutkan dengan persetujuan smoke H4
yang sama. H1 kasus g memeriksa Owner tetap tampil saat nilai lama `FALSE`
dan setelah dipulihkan ke `TRUE`. Cleanup memulihkan `TRUE` bila fixture
masih menyimpan `FALSE`. Audit skrip hosted hanya menemukan assertion usang
di kasus itu. H3 dan PK-06c sudah memeriksa `locked_until`, sedangkan H2
memeriksa kehadiran Owner dengan PIN bawaan. Keenam skrip yang relevan lulus
`node --check`.

| Suite | Hasil | Cleanup |
|---|---|---|
| `test:hosted:h1` ulang | 7/7, exit 0. `PASS g Owner selalu tampil (H4)`. | Cleanup bawaan lulus. |
| `test:hosted:h2` | 7/7, exit 0. | Cleanup dijalankan sebelum PK-06a, exit 0. |
| `test:hosted:pk06a` | 9/9, exit 0. | Cleanup dan pembandingan baseline bawaan lulus. |
| `test:hosted:pk04a` | 9/10, exit 1. Satu bug tes absensi UTC/Jakarta yang sudah diketahui. | Cleanup bawaan selesai. Semua tabel yang dipantau cocok dengan keadaan sebelum suite. |

Tes PK-04a mengisi absensi berdasarkan tanggal UTC dan mengharapkan
`["2026-11-26"]` di `hosted_pk04a_role_enforcement_test.mjs:360`. Saat itu
tanggal di Jakarta sudah 27 November. Filter server untuk Kasir memakai
tanggal Jakarta dan mengembalikan `[]` karena fixture belum punya absensi
untuk tanggal tersebut. Sembilan butir lain lulus. [Log PK-04a](<D:/Etoong-db-backups/20261127_014703_pra_h4/smoke-h4-continued/pk04a-run.log>)

PK-06c, QA Laci Bersama, dan H3 memakai hasil run awal. PK-02 dan v2 tidak
dijalankan. [Bukti regresi lanjutan](<D:/Etoong-db-backups/20261127_014703_pra_h4/smoke-h4-continued/report.json>)

### Rekonsiliasi akhir Gate 1

Pengukuran baca-saja pukul 02.14.57 WIB. Seluruh **11 ID register** dan **6 ID
perangkat** identik dengan Gate 1. Setiap baris yang bertambah berasal dari
run QA Laci Bersama `H3R-01aa19d4-cbbd-40f8-867a-d70bf259eecc` di toko
`ce49e89b-6f51-4204-a639-8c70e2b1f08e`. Empat suite lanjutan tidak menambah
selisih. Tidak ada penghapusan atau perubahan baris pada kolom yang
dibandingkan. [Bukti selisih akhir per baris](<D:/Etoong-db-backups/20261127_014703_pra_h4/smoke-h4-continued/report.json>)

| Tabel | Gate 1 | Akhir | Penjelasan |
|---|---:|---:|---|
| `auth.users` | 37 | 37 | Sama |
| `cash_shift_movements` | 4 | 7 | Kas masuk Rp300 dan kas keluar Rp100 serta Rp200 |
| `cash_shifts` | 11 | 13 | REG-01 dan REG-02 dibuka lalu ditutup |
| `daily_expenses` | 3 | 5 | Pengeluaran Rp100 dengan register dan Rp200 tanpa register |
| `financial_ledger_entries` | 128 | 136 | Delapan entri, dirinci di bawah |
| `profiles` | 37 | 37 | Sama |
| `registered_devices` | 6 | 6 | Semua ID sama |
| `registers` | 11 | 11 | Semua ID sama |
| `store_activity_log` | 84 | 93 | Dua buka kasir, dua tutup, dua pengeluaran, satu pergerakan kas, dan dua telemetri RPC v2 |
| `stores` | 24 | 24 | Sama |
| `transactions` | 9 | 10 | Satu penjualan tunai Rp2.000 oleh Kasir A |
| `user_pins` | 17 | 17 | Sama |

Tambahan `rpc_idempotency` 31 → 39 mencakup dua buka kasir, dua tutup, dua
pengeluaran, satu pergerakan kas, dan satu penjualan. ID setiap baris,
pelaku, serta tautan antarbaris ada di `final_delta_from_gate1` dalam
[laporan rekonsiliasi](<D:/Etoong-db-backups/20261127_014703_pra_h4/smoke-h4-continued/report.json>). Penambahan transaksi dan ledger
juga cocok dengan [manifest QA Laci Bersama](<D:/Etoong-db-backups/20261127_014703_pra_h4/smoke-h4/shared-register-shift-manifest.json>).

**Transaksi baru** `aa221204-b554-4adb-8047-af48e0c52e18`, invoice
`H3R-01aa19d4-cbbd-40f8-867a-d70bf259eecc-sale`, `completed`, tunai Rp2.000.
Laci `REG-01` (`ce49e89b-6f51-4204-a639-8c70e2b1f08e`), sesi kasir
`f2833873-deee-4984-930b-50525848554d`, Kasir A
`d127edc2-53ef-43a5-8f2f-8a1ae06b5455`.

| ID ledger | Akun | Arah | Rp | ID sumber |
|---|---|---|---:|---|
| `4c42cd61-5d66-4695-9016-519fc91e01c3` | `opening_cash` | `in` | 1 | `2baee56d-7853-4eef-a510-9bbe77c2d5e9` |
| `7efbec4b-e713-4203-9027-4f70b3edd1ec` | `cash_out` | `out` | 100 | `e6b9c7ce-1400-4c04-8509-2cabee640342` |
| `919c3053-e65d-4b92-ab9e-deded395e8c4` | `sales_revenue` | `in` | 2.000 | `aa221204-b554-4adb-8047-af48e0c52e18` |
| `b2db0dc5-614d-4493-a9c6-1dcf0ac8b740` | `payment_receipt` | `in` | 2.000 | `aa221204-b554-4adb-8047-af48e0c52e18` |
| `bfa553f9-fab5-4877-b420-b44f7f72b489` | `operating_expense` | `out` | 200 | `02adeffc-5d78-4087-a038-aabc95340e4f` |
| `ddb67fa7-cdc3-47e6-b571-8c8371a8e8da` | `cash_in` | `in` | 300 | `5f0518c1-c361-425c-8c52-80e4b4aa2839` |
| `dde93ebc-8a67-45b6-b423-ba3a9932cfa0` | `operating_expense` | `out` | 100 | `620c1918-a14b-4b17-8818-0a6eca98cf80` |
| `e4ee7dcf-7713-4301-aee4-f9201276fc25` | `cash_out` | `out` | 200 | `b60faab6-6b75-461a-a18b-4541cd4d6a19` |
