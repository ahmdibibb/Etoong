# H1a: paket review `db push` (PIN bawaan 123456)

**Belum dijalankan.** Fase A selesai dan terverifikasi lokal pada 25 November
2026. Tidak ada commit, push git, deploy Edge Function, atau koneksi ke
`Etoong Dev`. Fase B hanya setelah PO menulis persetujuan eksplisit dan Gate
0–3 di bawah hijau.

Pada 25 November 2026, PO mengizinkan edit langsung pada migration H1a
karena belum diterapkan ke database hosted mana pun.

## Perubahan yang akan direview

| Item | Bukti Fase A |
|---|---|
| Migration | `supabase/migrations/20261124000000_phase2_20_default_pin.sql`. SHA-256 `5B5C945F5CD85F44A9D5010239A31237BD8AF7A4CAFBAF36C010BBEF0DF90B11`. Replay dua kali di PGlite lulus. Lihat [gate lokal H1a](QUALITY.md#h1a-pin-bawaan-123456-lokal-25-november-2026). |
| Kolom | `user_pins.is_default` (default `FALSE`, tanpa backfill), `pin_proofs.used_default_pin`, `pin_proofs.store_id` (FK `stores`, `ON DELETE SET NULL`), `stores.show_owner_in_pos` (default `TRUE`). |
| Fungsi | `private_is_weak_pin`, `ensure_owner_default_pin`, `get_my_pin_status`, `verify_my_pin`, `private_consume_pin_proof`, `set_my_pin`, `change_my_pin`, `recover_my_pin`, `reset_user_pin`, `create_employee`, `set_employee_pin`, `create_employee_account` (8 argumen), `link_employee_account` (6 argumen), `private_device_login_subject`, `private_device_employees`, trigger `log_store_show_owner_change`. |
| Overload dihapus | `create_employee_account(uuid,uuid,text,text,uuid,uuid,text)` dan `link_employee_account(uuid,uuid,uuid,text,uuid)`. Pengganti memakai `p_is_default BOOLEAN DEFAULT FALSE`; `service_role` tetap satu-satunya pemegang EXECUTE. |
| Edge Function | `create-employee`, `migrate-employee`, `device-employees`, `device-login` berubah. `_shared/http.ts` menambah `DEFAULT_PIN`, `isWeakPin`, `WEAK_PIN_MESSAGE`. Uji lokal 62/62. |
| Data | Tidak ada DML pada data produksi saat push. Tidak ada backfill `is_default`; baris `user_pins` lama tetap `FALSE` (K2). |
| Grant | `authenticated` tetap memegang RPC PIN lama dan baru. `authenticated` hanya mendapat `UPDATE (show_owner_in_pos)` pada `stores`; kolom lain tidak berubah. `anon` tidak mendapat grant baru. |

## Risiko dan mitigasi

1. **Jeda migration → Edge baru.** Uji PGlite sebagai `service_role` membuktikan
   bahwa kedua RPC akun tetap menerima panggilan bernama dari Edge lama tanpa
   `p_is_default`. Hasilnya `is_default = FALSE` dan `must_change = FALSE`.
   Tambah/migrasi karyawan tetap kompatibel di SQL; PostgREST hosted belum
   diuji. Selama jeda, Edge lama masih bisa meneruskan hash PIN lemah yang
   diketik. Deploy keempat Edge Function segera dalam sesi Fase B yang sama,
   lalu jalankan smoke tambah/migrasi karyawan.
2. **Aplikasi lama mengirim PIN pilihan untuk reset.** PIN itu tetap dipakai
   bila valid dan tidak lemah; jika tidak, server menolak dengan `23514`.
   H1b menambahkan pilihan untuk mengosongkan PIN agar reset memakai 123456.
3. **Owner tampil di daftar perangkat.** `show_owner_in_pos` default `TRUE`
   memperlihatkan nama Owner pada daftar nama perangkat. Daftar ini hanya
   dapat dibaca dengan token perangkat. Risiko sudah diterima PO (D1, D9b).
4. **Log bawaan tidak lengkap tanpa cabang.** `pin.default_used` hanya ditulis
   bila bukti memiliki `store_id`. Konteks `service_role` tanpa
   `current_store_id()` tidak menulis log. Aksi pengguna normal selalu punya
   cabang karena `verify_my_pin` berjalan sebagai pengguna. Jika penulisan log
   gagal, server mencatat warning dengan SQLSTATE dan SQLERRM tanpa membatalkan aksi.
5. **Tanpa pencocokan bcrypt di SQL.** RPC akun tetap menerima hash dari Edge.
   RPC yang menerima PIN langsung di SQL memakai `extensions.crypt`. Klien
   tidak punya akses tulis langsung ke `pin_hash`.

## Gate 0. Lokal

1. `git status --short --branch`, `git diff --check`, dan
   `Get-FileHash -Algorithm SHA256 'supabase\migrations\20261124000000_phase2_20_default_pin.sql'`.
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

Gunakan project `Etoong Dev` yang tercatat di `supabase/.temp/project-ref` dan
target eksplisit. Semua perintah hanya SELECT.

| Pemeriksaan | Harapan, harus diukur |
|---|---|
| History migration | Hitung jumlah baris dan versi terakhir. Tidak boleh ada duplikat, versi tak dikenal, atau migration yang belum ada di repo. Catat baseline sebelum menambah satu versi baru. |
| Katalog | Jumlah tabel dan fungsi hosted. Pastikan belum ada `user_pins.is_default`, `pin_proofs.used_default_pin`, `pin_proofs.store_id`, `stores.show_owner_in_pos`, `private_is_weak_pin`, `ensure_owner_default_pin`, atau overload 8/6 argumen. Bila sudah ada, berhenti. |
| Signature lama | `create_employee_account(uuid,uuid,text,text,uuid,uuid,text)` dan `link_employee_account(uuid,uuid,uuid,text,uuid)` harus ada sebelum push, karena akan di-drop. Catat ACL `service_role`. |
| Deklarasi `stores` | Daftar kolom dan grant kolom `authenticated`. `show_owner_in_pos` belum boleh ada. |
| Row count | Ukur `user_pins`, `pin_proofs`, `stores`, `store_role_permissions`, `employees`, `auth.users`, dan tabel lain yang mungkin terdampak. Jangan mengasumsikan nol. |
| Hash PIN kosong | Hitung baris `user_pins` dengan `pin_hash = ''`, pisahkan Owner dan non-Owner dengan kueri di bawah. RPC hanya mengisi PIN milik pemanggil yang memiliki toko aktif. Baris milik non-Owner tidak disentuh. |
| Data dilindungi | Simpan fingerprint baris `user_pins` dan `pin_proofs` yang ada. Tidak boleh berubah setelah push (tidak ada backfill). |
| Trigger dan policy | Catat trigger/policy `stores`, `user_pins`, `pin_proofs`, serta grant tabel/kolom `anon`, `authenticated`, `service_role`. |
| Edge Function | `supabase functions list` untuk status keempat fungsi. Tidak men-deploy pada gate ini. |

Kueri preflight hash kosong hanya mengembalikan jumlah. Owner berarti tercatat
sebagai pemilik setidaknya satu toko, termasuk toko nonaktif.

```sql
WITH empty_pins AS (
  SELECT EXISTS (
    SELECT 1 FROM public.stores s WHERE s.owner_id = up.user_id
  ) AS is_owner
  FROM public.user_pins up
  WHERE up.pin_hash = ''
)
SELECT count(*) FILTER (WHERE is_owner) AS owner_empty_pins,
       count(*) FILTER (WHERE NOT is_owner) AS non_owner_empty_pins
FROM empty_pins;
```

## Gate 2. Backup

Samakan dengan pola paket sebelumnya: backup schema, history, data, katalog,
row count, dan ACL ke direktori di luar repo. Simpan kredensial dan log di luar
git. Verifikasi checksum dan sampel schema/data dapat dibaca.

## Gate 3. Dry-run dan push

```powershell
supabase db push --remote=<ref-etoong-dev> --dry-run
```

Harus tepat `20261124000000_phase2_20_default_pin.sql`, `seeds: []`,
`roles: []`, dan target yang benar. Jika daftar berbeda, jangan push.

Hanya setelah Gate 0–3 hijau dan approval PO tercatat:

```powershell
supabase db push --remote=<ref-etoong-dev> --yes
```

## Urutan deploy setelah push

1. `create-employee`
2. `migrate-employee`
3. `device-employees`
4. `device-login`
5. Rilis build aplikasi H1b hanya setelah migration dan keempat Edge Function di atas diterapkan.

Jangan menunda deploy Edge Function setelah migration agar penolakan PIN lemah
segera berlaku untuk tambah/migrasi karyawan.

## Verifikasi read-only setelah push

- History bertambah tepat satu versi, tanpa duplikat.
- Empat kolom baru ada dengan default yang benar; signature lama hilang;
  signature 8/6 argumen ada dan hanya `service_role` yang boleh EXECUTE.
- `authenticated` tidak mendapat EXECUTE pada `private_is_weak_pin` atau
  `private_consume_pin_proof`; `ensure_owner_default_pin` hanya
  `authenticated`.
- `show_owner_in_pos` dapat di-UPDATE oleh `authenticated`; kolom `stores`
  lain tidak mendapat grant baru.
- Row count `user_pins` dan `pin_proofs` sama dengan baseline; fingerprint tidak
  berubah.
- Trigger `log_store_show_owner_change` ada satu, policy lama tidak berubah.

## Smoke tulis setelah Edge deploy

Belum ada skrip hosted khusus H1a. Fase B minimal memeriksa lewat sesi nyata:

- Owner tanpa PIN (tanpa baris atau hash kosong): `ensure_owner_default_pin`
  mengisi 123456 dengan `is_default = true`, `must_change = false`, dan menulis
  satu log `pin.default_created`. Panggilan berikutnya mengembalikan
  `created = false`, tanpa mengubah PIN atau menambah log.
- Tambah karyawan dengan `initial_pin` kosong: PIN 123456 diterima, status
  `pin_is_default` benar di daftar perangkat.
- Tambah karyawan dengan PIN lemah: `400` "PIN terlalu mudah ditebak".
- Reset PIN: input kosong memakai 123456 (`is_default = true`); PIN kuat
  yang diisi dipakai (`is_default = false`); PIN lemah ditolak. Kedua reset
  yang berhasil menghasilkan `must_change = true` dan log dengan `is_default`
  yang sesuai. Gate ganti PIN saat masuk berikutnya diperiksa pada H1b.
- Void dengan PIN bawaan: `store_activity_log` memuat `pin.default_used`
  dengan `used_default_pin = true`.

Bersihkan seluruh fixture dan pastikan row count kembali ke baseline.
