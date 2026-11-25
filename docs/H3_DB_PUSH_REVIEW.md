# H3: paket review `db push` (sesi kasir)

Fase A saja. Tidak ada backup, dry-run, push, deploy, atau smoke di hosted.

| Item | Perubahan |
|---|---|
| Migration | `supabase/migrations/20261127000000_phase2_23_device_supervisor_flag.sql` |
| SHA-256 | `4B4618B3B30F409C2EF9CF6F968B75F21F4B65B88D529124BE7BC7F000AE3305` |
| Fungsi | `private_device_employees(uuid)` dibuat ulang karena hasil tabel bertambah `can_supervise boolean`. Pemilik atau peran dengan `shift.manage` pada cabang perangkat bernilai `true`. |
| ACL | `REVOKE ALL` dari PUBLIC, `anon`, dan `authenticated`; `EXECUTE` eksplisit untuk `service_role`. Tidak ada perubahan izin tabel/kolom. |
| Data | Tidak ada DML atau backfill. Pemilik tersembunyi, karyawan nonaktif, urutan, dan nilai PIN bawaan tetap mengikuti aturan lama. Tidak mengubah aturan D2, indeks shift, atau RPC status register. |
| Edge | Hanya `device-employees`: meneruskan `can_supervise` sebagai boolean; `store_id` tingkat respons berasal dari pemeriksaan token untuk K5-email. Tidak mengirim email, `owner_id`, atau hash token. |

## Risiko dan urutan rilis

1. **Migration dahulu.** Edge lama mengabaikan kolom baru; klien lama tetap bisa masuk. Karena `DROP` lalu `CREATE` mengganti OID fungsi, cek ACL sesudah push dan sebelum deploy Edge.
2. **Deploy `device-employees` setelah migration**, dengan konfigurasi `verify_jwt=false` seperti versi sebelumnya. Permintaan tetap wajib memakai token perangkat yang valid.
3. **Rilis build H3 setelah Edge.** Tanpa Edge baru, `can_supervise` tidak tersedia sehingga daftar pengawas H3 kosong; `store_id` untuk memeriksa Pemilik juga tidak tersedia. Jangan rilis build lebih awal.
4. **K5-email** mengadopsi sesi Pemilik hanya setelah ID cocok dengan `owner_id` cabang perangkat. Sesi kasir tidak disimpan untuk dipulihkan dari UI, tetapi tidak dicabut di server oleh jalur email; pengikatan `device-login` berikutnya tetap memakai mekanisme pencabutan yang ada.
5. **Downgrade klien.** H3 membaca token format lama. Build sebelum H3 tidak membaca format token + ID H3; uji sambung ulang bila harus menurunkan build. Perangkat lama yang tidak menyimpan ID memberi arahan cabut manual, bukan menebak perangkat yang akan dicabut.
6. **Offline.** K15 tetap mengunci sesi perangkat yang dipulihkan; PIN lokal belum tersedia. K17 tidak menutup atau memeriksa shift di laci lain. D2 tetap mencegah orang yang sama membuka shift kedua.

## Gate calon Fase B

- **Gate 0:** cocokkan checksum; baca [hasil gate lokal](QUALITY.md); pastikan hanya satu migration baru dan perubahan Edge sesuai tabel.
- **Gate 1, baca saja:** target eksplisit `Etoong Dev`; pastikan history berakhir di `20261126000000` bila belum ada paket lain. Catat signature dan ACL roster, versi Edge, baseline row count perangkat, sesi perangkat, shift, anggota, profil dan `auth.users`.
- **Gate 2:** setelah persetujuan PO, buat backup di luar repo dan verifikasi checksum, history, katalog dan data.
- **Gate 3:** dry-run hanya `20261127000000_phase2_23_device_supervisor_flag.sql`, tanpa seed atau role. Minta persetujuan tertulis lagi sebelum push, deploy Edge, atau smoke tulis.
- **Sesudah push:** satu versi history baru, hasil roster lima kolom dan ACL benar, row count tidak berubah. Deploy Edge, lalu periksa `can_supervise` boolean, cabang benar, dan tidak ada data pribadi di respons.
- **Smoke yang belum dijalankan:** shift sendiri memblokir keluar sampai tutup sukses; PIN pengawas atau K5-email yang sah mengganti sesi tanpa menutup shift awal; akun lain tidak mengganti sesi; legacy token tanpa ID memberi arahan pencabutan. Bersihkan fixture dengan penanda dan bandingkan row count dengan baseline. Jalankan `pk06c` sebelum suite `device-login` lain, setelah setidaknya 5 menit tanpa login PIN.
