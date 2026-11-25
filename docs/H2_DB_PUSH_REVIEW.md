# H2: paket review `db push` (perangkat terhubung otomatis)

**Fase A saja. Belum dijalankan.** Dokumen ini rencana review untuk Fase B;
belum ada `db push`, deploy, atau smoke hosted pada H2. Tidak ada commit atau
push git. Pola mengikuti [H1_DB_PUSH_REVIEW.md](H1_DB_PUSH_REVIEW.md).

## Perubahan yang akan direview

| Item | Bukti Fase A |
|---|---|
| Migration | `supabase/migrations/20261126000000_phase2_22_device_auto_register.sql`. SHA-256 `6811be06ff8a0c043713f71427d5df0fb4211ad1e96aa2cf6f3069afa8ebb7b3`. Replay di PGlite lulus. Lihat [gate lokal H2](QUALITY.md#h2-perangkat-terhubung-otomatis-lokal-25-november-2026). |
| Fungsi baru | `private_has_fresh_password_amr(p_max_seconds INTEGER DEFAULT 300) RETURNS BOOLEAN`. `REVOKE ALL ... FROM PUBLIC, anon, authenticated` sebelum grant internal. |
| Fungsi ditulis ulang | `register_device(p_name TEXT, p_token_hash TEXT)` lewat `CREATE OR REPLACE`, sehingga signature dan ACL `authenticated` lama bertahan. Tidak ada overload baru. |
| Data | Tidak ada DML. Tidak ada backfill. Login/perangkat lama tidak disentuh. |
| Grant | Tidak ada grant tabel/kolom baru. `authenticated` tetap memegang `EXECUTE` `register_device` seperti sebelumnya. `private_has_fresh_password_amr` hanya untuk `postgres`/`service_role` (tanpa `anon`/`authenticated`). |
| Edge Function | Tidak berubah. H2 hanya mengubah server RPC dan klien Flutter. |

## Risiko dan mitigasi

1. **Jendela 30 menit K3/K14.** Selama 30 menit setelah setup cabang tujuan,
   sesi email Owner yang dicuri bisa mendaftarkan perangkat tanpa kata sandi
   bila usaha belum punya perangkat aktif. Perangkat aktif di cabang nonaktif
   pun menutup pengecualian (PO, 25 November 2026).
2. **Pendaftaran bersamaan.** `register_device` mengambil `FOR UPDATE` dengan
   urutan tetap: baris `organizations` bila ada, lalu baris `stores` cabang
   aktif. Kedua kunci diambil sebelum pemeriksaan AMR, K3/K14, batas laju, dan
   penomoran. Kunci usaha menjaga pengecualian lintas cabang; kunci cabang
   menjaga penomoran, dengan indeks unik sebagai pengaman tambahan. Kasus
   PGlite a–k lulus, tetapi tidak menguji transaksi paralel.
3. **Jeda migration → build klien.** `register_device` kini mengembalikan
   `{device_id, name}` (dulu `device_id` saja). Klien lama yang hanya membaca
   `device_id` tetap jalan; klien H2 memakai `name` dan perlu migration dulu.
4. **Pemanggil lama dengan kata sandi.** `DeviceSettingsScreen` tetap mengirim
   `p_name`; jalur kata sandi tidak berubah. Nama kosong kini menjadi nama
   otomatis server, bukan galat.
5. **Respons pendaftaran hilang.** Bila server sudah mencatat perangkat tetapi
   respons tidak sampai, token belum tersimpan di perangkat. Pendaftaran ulang
   meminta kata sandi jika tidak ada klaim kata sandi segar, karena perangkat
   yang tercatat sudah menutup pengecualian. Owner dapat mencabut perangkat
   yatim di Pengaturan > Perangkat.

## Gate 0. Lokal

1. `git status --short --branch`, `git diff --check`, dan
   `Get-FileHash -Algorithm SHA256 'supabase\migrations\20261126000000_phase2_22_device_auto_register.sql'`.
   SHA-256 harus sama dengan catatan di atas. Kerja Fase A boleh belum
   di-commit, tetapi tidak boleh ada perubahan tak terduga.
2. `supabase --version` dan target eksplisit pada setiap perintah. Jangan
   menjalankan `supabase db reset`, `migration repair`, atau mengedit migration
   lama.
3. Jalankan ulang gate Fase A pada pohon kerja yang sama: `flutter analyze`,
   `flutter test`, `test:pglite`, `build:fresh`, `smoke:fresh`,
   `test:functions`, dan `git diff --check`. Jangan menyalin angka dari laporan
   Fase A.

## Gate 1. Hosted read-only, sebelum push

Project `Etoong Dev` dari `supabase/.temp/project-ref`, target eksplisit,
hanya SELECT.

| Pemeriksaan | Harapan, harus diukur |
|---|---|
| History migration | Jumlah baris dan versi terakhir. Baseline sebelum menambah satu versi baru. Tidak boleh ada duplikat atau versi tak dikenal. |
| Katalog | Jumlah tabel dan fungsi hosted. Pastikan `private_has_fresh_password_amr` belum ada. Bila sudah ada, berhenti. |
| Signature lama | `register_device(text, text)` harus ada sebelum push, dengan ACL `authenticated`/`service_role`. Catat `proacl`. |
| Row count | Ukur `registered_devices`, `stores`, `organizations`, `store_activity_log`, `user_pins`, `auth.users`, dan tabel lain yang mungkin terdampak. Jangan mengasumsikan nol. |
| Data dilindungi | Fingerprint baris `registered_devices` dan `stores` (termasuk `onboarding_completed_at`). Tidak boleh berubah setelah push (tidak ada DML). |
| Trigger dan policy | Catat trigger/policy `registered_devices`, `stores`, `store_activity_log`, serta grant tabel/kolom `anon`, `authenticated`, `service_role`. |
| Edge Function | `supabase functions list`. Tidak men-deploy pada gate ini. |

## Gate 2. Backup

Pola paket sebelumnya: backup schema, history, data, katalog, row count, dan
ACL ke direktori di luar repo. Simpan kredensial dan log di luar git.
Verifikasi checksum dan sampel schema/data dapat dibaca.

## Gate 3. Dry-run dan push

```powershell
supabase db push --remote=<ref-etoong-dev> --dry-run
```

Harus tepat `20261126000000_phase2_22_device_auto_register.sql`, `seeds: []`,
`roles: []`, dan target yang benar. Jika daftar berbeda, jangan push.

Hanya setelah Gate 0–3 hijau dan approval PO tercatat:

```powershell
supabase db push --remote=<ref-etoong-dev> --yes
```

## Urutan rilis

1. Push migration `20261126000000_phase2_22_device_auto_register.sql`.
2. Verifikasi read-only setelah push (di bawah).
3. Rilis build aplikasi H2 **setelah** migration diterapkan, karena klien
   menunggu `name` dari respons `register_device` dan layar `/device-connect`
   bergantung pada pengecualian K3/K14 server.

Tidak ada Edge Function yang perlu di-deploy ulang untuk H2.

## Verifikasi read-only setelah push

- History bertambah tepat satu versi, tanpa duplikat.
- `register_device(text, text)` tetap ada dengan ACL `authenticated` seperti
  sebelum push (CREATE OR REPLACE tidak mengubah ACL).
- `private_has_fresh_password_amr(integer)` ada; `anon` dan `authenticated`
  tidak memegang EXECUTE.
- Row count dan fingerprint `registered_devices`, `stores`, `organizations`,
  `store_activity_log` sama dengan baseline (tidak ada DML).

## Smoke tulis setelah push (rencana)

Belum dijalankan. Rencana pemeriksaan lewat sesi nyata bila PO menyetujui Fase B:

- Owner baru setelah setup <30 menit dan usaha tanpa perangkat aktif: pendaftaran
  tanpa kata sandi berhasil, nama otomatis `Perangkat N · [usaha]`, dan log
  `device.registered` dengan `path = 'first_device'`.
- Owner pada usaha yang sudah punya perangkat aktif: tanpa kata sandi segar
  ditolak `42501` "Masuk ulang dengan kata sandi"; dengan kata sandi segar
  berhasil dan `path = 'password'`.
- `p_name` kosong memakai nama otomatis; `p_name` 61 karakter ditolak.

Bersihkan seluruh fixture dan pastikan row count kembali ke baseline.

## Status

Fase A: `implemented`, `verified locally`. Belum di-push, belum smoke hosted,
bukan `device tested`, bukan `UAT passed`, bukan `production ready`.
