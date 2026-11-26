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

Tahap 3 menunggu `approve push dan deploy H4`. Push, deploy, dan smoke hosted
belum dijalankan.
