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

## Hasil Gate Fase B (baca saja, 26 November 2026)

- **Gate 0:** HEAD `20dbd8e H3-FaseA-Cashier`; `git status` bersih kecuali `skills-lock.json`; migration terlacak; SHA-256 cocok `4B4618B3B30F409C2EF9CF6F968B75F21F4B65B88D529124BE7BC7F000AE3305`.
- **Gate lokal:** `flutter analyze` bersih; `flutter test` 1420 lulus/18 dilewati; `test:pglite` 550/550; `build:fresh` dan `smoke:fresh` lulus; `test:functions` 62/62; `npm test` lulus.
- **Gate 1 hosted** (`Etoong Dev`, `yxqfxlcduvbfbfyrpvbg`): history 35, terakhir `20261126000000`.
- **Signature roster sebelum push:** `private_device_employees(p_device_id uuid)` mengembalikan `TABLE(employee_id uuid, name text, locked boolean, pin_is_default boolean)`, `SECURITY DEFINER`, owner `postgres`. Belum ada `can_supervise`.
- **ACL roster sebelum push:** `anon` FALSE, `authenticated` FALSE, `PUBLIC` FALSE, `service_role` TRUE.
- **`device-employees`:** ACTIVE, versi 2, `verify_jwt=false`.
- **Row count baseline:** `registered_devices` 1, `registered_device_sessions` 0, `store_activity_log` 24, `stores` 21, `organizations` 20, `registers` 7, `user_pins` 9, `profiles` 29, `auth.users` 29, `store_members` 10.
- **Kontrak `device-employees` berubah di H3:** respons menambah `store_id` tingkat atas (UUID cabang) dan `can_supervise` per baris; `hosted_pk06c_smoke_test.mjs` mengunci daftar kunci persis dan `store_id`.
- **Smoke H3 baru:** `hosted_h3_smoke_test.mjs` (`test:hosted:h3`) — manifest, penanda `qa_h3_run`, `APPROVE_SMOKE_TULIS=1`, cleanup dari `hosted_h1_cleanup_order.mjs`, `deleteAuthUser` idempoten, baseline bucket `ip` pola H1.
- **Gate 2 backup:** `D:\Etoong-db-backups\20261126_012829_pra_h3` — 313 berkas, checksum cocok 313/313, skema `public`+`auth` (257 berkas), 42 berkas data JSONL, history 35 baris (terakhir `20261126000000`), validasi encoding/row count/JSON bersih.
- **Gate 3 dry-run:** exit 0, tepat `["20261127000000_phase2_23_device_supervisor_flag.sql"]`, `seeds: []`, `roles: []`, target benar; Vault dilewati (`--skip-vault`). Tidak ada yang di-push.
- **Perbaikan skrip H3 (permintaan PO):** kasus d tidak lagi membuka shift — INSERT `cash_shifts` memicu `trg_ledger_shift_insert` ke `financial_ledger_entries` yang append-only (`trg_financial_ledger_immutable` menolak DELETE termasuk CASCADE), meninggalkan residu permanen seperti PK-02. "Shift tetap terbuka setelah pengawas masuk" dibuktikan di test Flutter H3 dan uji perangkat. Cleanup menolak hapus toko bila `financial_ledger_entries` cabang fixture != 0. Guard tanpa `APPROVE_SMOKE_TULIS=1` keluar kode 2.

## Push, deploy, dan regresi hosted (26 November 2026)

Persetujuan PO: "approve push dan deploy H3".

- **Push migration:** `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --skip-vault --yes`, exit 0, menerapkan hanya `20261127000000_phase2_23_device_supervisor_flag.sql`. Waktu `01:37:35–01:37:37` (WIB). Tidak ada seed atau role.
- **Deploy Edge:** `supabase functions deploy --no-verify-jwt --use-api --yes device-employees`, exit 0, selesai `01:37:41`; `device-employees` ACTIVE versi **3**, `verify_jwt=false`. Jeda push ke deploy **4,1 detik**.
- **Verifikasi baca saja sesudah push:**
  - History **36**, terakhir `20261127000000`, satu baris H3.
  - Signature: `private_device_employees(p_device_id uuid)` → `TABLE(employee_id uuid, name text, locked boolean, pin_is_default boolean, can_supervise boolean)`, `SECURITY DEFINER`.
  - ACL: `anon` FALSE, `authenticated` FALSE, `PUBLIC` FALSE, `service_role` TRUE.
  - Row count sama dengan baseline (tidak ada DML): `registered_devices` 1, `registered_device_sessions` 0, `store_activity_log` 24, `stores` 21, `organizations` 20, `registers` 7, `user_pins` 9, `profiles` 29, `auth.users` 29, `store_members` 10.

### Regresi hosted (urutan wajib)

| Langkah | Hasil |
|---|---|
| `test:hosted:pk06c` (paling awal, jendela bersih ≥5 menit) | **9/9 lulus**, exit 0 |
| `test:hosted:h3` run + cleanup | **6/6 lulus** + cleanup exit 0, row count kembali ke baseline |
| `test:hosted:h1` | 7/7 lulus, exit 0 |
| `test:hosted:h2` run + cleanup | 7/7 lulus, cleanup exit 0 (2 bucket IP baru dihapus) |
| `test:hosted:pk06a` | 9/9 lulus, exit 0 |
| `test:hosted:pk04a` | **9/10**; butir `attendance_records` gagal, lihat catatan |
| `test:hosted:pk06b` | tidak dijalankan (hanya bila diminta) |

Bukti H3 `6/6`: kasus (a) fixture lengkap; (b) `can_supervise` Owner/Manajer `true`, Kasir/Gudang `false`, `store_id` = UUID cabang; (c) `show_owner_in_pos` FALSE menyembunyikan Owner, Manajer tetap pengawas; (d) device-login Manajer mencabut sesi Kasir (baris `auth.sessions` hilang), hanya sesi Manajer aktif, `verify_my_pin 'force_close_shift'` berhasil; (e) ACL roster tertutup untuk anon/authenticated/PUBLIC, `service_role` bisa.

### Catatan kegagalan yang bukan regresi H3

- **`pk04a` 9/10 — butir "Kasir hanya melihat absensi hari ini; Manajer melihat riwayat".** Uji membentuk tanggal dari `Date().toISOString()` (UTC) lalu menulis `clock_in` harian itu. Policy `PK03 attendance view` membandingkan `attendance_records.date` dengan `(now() AT TIME ZONE 'Asia/Jakarta')::DATE`. Regresi berjalan `01:37 WIB` (= `2026-11-25` UTC), sehingga tanggal UTC uji berada satu hari di belakang tanggal Jakarta server; Kasir (hanya `attendance.view`) tidak melihat baris "hari ini" dan hasilnya `[]`. Ini batas tengah malam UTC/Jakarta, bukan perubahan H3 (H3 hanya menambah `can_supervise` pada roster dan tidak menyentuh absensi). Butir yang sama lulus `10/10` pada paket H2 di jendela berbeda.

### Insiden dan pemulihan (jujur)

1. **Run pertama (`qa_h3_reg`).** Kegagalan `create-employee manager: HTTP 401`. Penyebab: helper `edge()` di skrip H3 mengirim `create-employee` tanpa header `Authorization`; H1 mengirim JWT Pemilik. Diperbaiki: `edge(jwt, name, body)`; `create-employee` memakai JWT Pemilik, `device-login`/`device-employees` tetap publik (`jwt = null`). Run/cleanup pertama meninggalkan fixture (Owner, store, device, 2 log `store_activity_log`, 1 register default); dibersihkan lewat `cleanup` setelah perbaikan; row count kembali ke baseline.
2. **Cleanup gagal `store_activity_log di luar fixture`.** `store_activity_log` tidak punya kolom `user_id`, dan baris `store.settings_updated` punya `actor_id` NULL. Diperbaiki: `owner == null || authIds.includes(owner)`.
3. **Run kedua (`qa_h3_reg2`).** `6/6 lulus`, tetapi cleanup gagal memverifikasi akun karyawan. Penyebab: `create-employee` tidak memasang penanda `qa_h3_run` (hanya `etoong_internal`). Diperbaiki: `verifyOwnerAuth` (penanda `qa_h3_run` + ID) dan `verifyEmployeeAuth` (`COALESCE(raw_user_meta_data, raw_app_meta_data)->>'etoong_internal'` + ID). Kolom `auth.users` yang benar `raw_app_meta_data`, bukan `app_metadata`.
4. **Run final (`qa_h3_final`).** `run` 6/6 exit 0 dan `cleanup` exit 0; tidak ada residu.

Tidak ada perbaikan yang dilakukan pada skema atau Edge hosted; semua perbaikan hanya di berkas test lokal.

### Status

`implemented`, `verified locally`, `deployed ke Etoong Dev`, dan `hosted smoke`. Bukan `device tested`, `UAT passed`, atau `production ready`. **Build aplikasi H3 belum dirilis**; rilis build setelah Edge. Tidak ada commit atau push git.
