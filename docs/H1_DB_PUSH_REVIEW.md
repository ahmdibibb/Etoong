# H1a: paket review `db push` (PIN bawaan 123456)

**Fase B dijalankan bertahap pada 25 November 2026.** Push migration
`20261124000000` dan deploy empat Edge Function selesai; verifikasi read-only
menemukan satu deviasi grant (di bawah), lalu PO memilih menambalnya dengan
migration forward-only `20261125000000` sebelum smoke tulis. Ringkasan hasil
aktual ada di [Hasil Fase B](#hasil-fase-b-25-november-2026). Gate 0–3 di bawah
tetap menjadi rencana yang diikuti. Tidak ada commit atau push git.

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
  `authenticated`. Di hosted, `anon` ternyata juga memegang EXECUTE lewat
  PUBLIC; ditambal `20261125000000_phase2_21_ensure_owner_pin_grant.sql`
  (lihat [deviasi grant](#deviasi-grant-ensure_owner_default_pin-25-november-2026)).
- `show_owner_in_pos` dapat di-UPDATE oleh `authenticated`; kolom `stores`
  lain tidak mendapat grant baru.
- Row count `user_pins` dan `pin_proofs` sama dengan baseline; fingerprint tidak
  berubah.
- Trigger `log_store_show_owner_change` ada satu, policy lama tidak berubah.

## Deviasi grant `ensure_owner_default_pin` (25 November 2026)

Setelah push `20261124000000` dan deploy empat Edge Function, verifikasi
read-only menemukan `anon` juga memegang `EXECUTE` pada
`public.ensure_owner_default_pin()`:

```
proacl={=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}
has_function_privilege('anon', 'public.ensure_owner_default_pin()', 'EXECUTE') = true
```

**Penyebab.** `phase2_20_default_pin.sql` hanya menulis
`GRANT EXECUTE ... TO authenticated` (baris 1007) tanpa
`REVOKE ALL ... FROM PUBLIC, anon`. Default privilege Supabase/PostgreSQL
memberi `EXECUTE` ke PUBLIC saat fungsi dibuat, sehingga `anon` mewarisinya.
Fungsi lain (`get_my_pin_status`, `verify_my_pin`, `reset_user_pin`,
`private_is_weak_pin`, `private_consume_pin_proof`) tidak terpengaruh karena
migration sebelumnya sudah mencabut PUBLIC.

**Dampak.** Nol perubahan data dan nol kebocoran. Fungsi tetap `SECURITY
DEFINER` dengan `v_user := auth.uid()`; dipanggil `anon`, `auth.uid()` NULL
dan fungsi menolak dengan `42501`. Yang salah hanya permukaan panggilan.

**Tambalan.**
`supabase/migrations/20261125000000_phase2_21_ensure_owner_pin_grant.sql`,
forward-only, isi hanya dua pernyataan:

```sql
REVOKE ALL ON FUNCTION public.ensure_owner_default_pin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ensure_owner_default_pin() TO authenticated;
```

SHA-256 `334A968671F0A8E698AE3A3BD9965A3F12AC340D9D32AC2C283E7A190DDCEEB1`.
`service_role` tidak dicabut. Uji merah→hijau ada di
`supabase/tests/phase2_20_default_pin.test.mjs` (`H1.T8`); PGlite tidak
meniru default privilege Supabase, jadi test itu hanya menutup jalur PUBLIC
dan bukti `anon` eksplisit diambil read-only di hosted setelah push tambalan.

## Smoke tulis setelah Edge deploy

Fase B memakai skrip `supabase/tests/hosted_h1_smoke_test.mjs` (mode
`run <manifest>` dan `cleanup <manifest>`, interlock `APPROVE_SMOKE_TULIS=1`,
kunci dari environment). Rencana pemeriksaan lewat sesi nyata:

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

## Hasil Fase B (25 November 2026)

Target: `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`), CLI `3.0.0`. Urutan approval PO:
`approve backup dan dry-run H1`, `approve push dan deploy H1`,
`approve push grant fix dan smoke H1`, `approve jalankan ulang regresi hosted
pk06a, pk06b, pk06c, pk04a` (opsi 1), lalu
`approve jalankan ulang test:hosted:pk06b dan test:hosted:pk06c`.
Tidak ada commit atau push git. Tidak ada perubahan migration, SQL, Edge, atau
Flutter setelah push; hanya berkas test di `supabase/tests/`.

### Gate 0–3

| Gate | Hasil |
|---|---|
| 0 Lokal | `flutter analyze` 0 isu; `flutter test` 1347 lulus/18 dilewati; `test:pglite` 535/535 (536/536 setelah `H1.T8` ditambahkan); `build:fresh` 42 tabel/205 fungsi; `smoke:fresh` lulus; `test:functions` 62/62; `git diff --check` exit 0 |
| 1 Read-only | history 32 (terakhir `20261123000000`); 42 tabel/202 fungsi; kolom dan fungsi H1 belum ada; baseline `user_pins` 9, `pin_proofs` 10, `stores` 21, `store_activity_log` 24, `registers` 7, `employees` 1, `store_role_permissions` 78 |
| 2 Backup | `D:\Etoong-db-backups\20261125_160714_pra_h1` (309 berkas, checksum cocok 309/309) dan `D:\Etoong-db-backups\20261125_162708_pra_h1_grant` (312 berkas, checksum cocok 312/312). Keduanya memuat `migration_history.csv`, `manifest.json`, `catalog/`, `schema/`, 42 berkas data JSONL |
| 3 Dry-run | `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --dry-run` exit 0, tepat `["20261124000000_phase2_20_default_pin.sql"]`, `seeds: []`, `roles: []`, target benar. Dry-run tambalan: tepat `20261125000000_phase2_21_ensure_owner_pin_grant.sql` |

### Push dan deploy

| Item | Nilai |
|---|---|
| `db push` migration `20261124000000` | 16:17:27→16:17:29 (+07:00), exit 0, 1 migration, `{"dryRun":false,...,"target":{"project_ref":"yxqfxlcduvbfbfyrpvbg","project_name":"Etoong Dev"}}` |
| `db push` migration `20261125000000` | 16:58:11→16:58:13 (+07:00), exit 0, 1 migration |

Deploy Edge setelah push (`--no-verify-jwt --use-api --yes`, urut):
`create-employee` 16:17:41→45, `migrate-employee` 16:17:45→48,
`device-employees` 16:17:48→51, `device-login` 16:17:51→55; keempat exit 0
(`Deployed Functions.`). Jeda migration→Edge ≈ 12–26 detik; selama jeda itu
Edge lama masih meneruskan hash PIN lemah (risiko 1). `functions list`: 6
fungsi ACTIVE; keempat target naik ke versi 2, `verify_jwt=false` semua.

Verifikasi read-only setelah push: history 33 → **34** (terakhir
`20261125000000`, duplikat 0); 42 tabel/**205 fungsi**; empat kolom baru dengan
default benar; overload lama 7-arg/5-arg hilang, 8-arg/6-arg ada dengan ACL
`anon=false, authenticated=false, service_role=true`; `private_is_weak_pin`
dan `private_consume_pin_proof` `anon`/`authenticated` = false; `stores`
UPDATE kolom `authenticated` = set lama + `show_owner_in_pos`; trigger
`log_store_show_owner_change` ada satu dan policy lama tidak berubah. Migration
`20261124000000` tidak memuat DML: seluruh baris lama pada kolom baru bernilai
default (`is_default`/`used_default_pin` false, `store_id` null,
`show_owner_in_pos` true), dibuktikan juga dengan set `pin_hash`,
`pin_proofs.id`, dan `stores.id` identik dengan backup.

### Deviasi grant dan tambalannya

Read-only pasca-push pertama menemukan `anon` memegang `EXECUTE` pada
`ensure_owner_default_pin()` lewat dua jalur: grant default Supabase
(`anon=X` eksplisit di proacl) dan grant default PostgreSQL ke PUBLIC. Dampak
nol (fungsi `SECURITY DEFINER`, `auth.uid()` NULL → `42501`), tetapi kontrak
review menuntut hanya `authenticated`. PO memilih migration forward-only
tambalan `20261125000000_phase2_21_ensure_owner_pin_grant.sql` (SHA-256
`334A968671F0A8E698AE3A3BD9965A3F12AC340D9D32AC2C283E7A190DDCEEB1`). Sesudah
push: `proacl={postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`,
`anon=false`, `authenticated=true`, `service_role=true`. Uji merah→hijau lokal
`H1.T8` di `phase2_20_default_pin.test.mjs` menutup jalur PUBLIC; bukti `anon`
eksplisit diambil read-only di hosted.

### Smoke tulis hosted

`npm --prefix supabase/tests run test:hosted:h1` (16:58:50→16:59:18, exit 0),
7/7 lulus: (a) `ensure_owner_default_pin` idempoten, (b) karyawan tanpa
`initial_pin` masuk dengan 123456, (c) PIN lemah ditolak / kuat diterima,
(d) reset bawaan dan reset pilihan wajib ganti, (e) `change_my_pin` lemah →
`23514`, (f) log `pin.default_used` 4 baris, (g) saklar `show_owner_in_pos`.
`cleanup <manifest>` lulus: fixture H1 terhapus, row count kembali ke baseline.
Skrip cleanup dibuat idempoten (`deleteAuthUser` menerima HTTP 404) agar
`cleanup` dapat dijalankan ulang pada manifest yang sudah bersih.

### Regresi hosted

| Tes | Hasil akhir | Jalankan awal (sebelum perbaikan test) |
|---|---|---|
| `test:hosted:pk06a` | exit 0, **9/9** | exit 0, 9/9 |
| `test:hosted:pk06b` | exit 0, **13/13 (1 dilewati)** | exit 1, 10/14 |
| `test:hosted:pk06c` | exit 0, **9/9** | exit 1, 8/9 |
| `test:hosted:pk04a` | exit 0, **10/10** | exit 1, 9/10 |

Kegagalan awal dan penyebabnya:

1. **PIN fixture lemah.** Regresi memakai `123456`, `112233`, `654321`,
   `223344`, `334455`, `123123`, `445566`, `556677`, yang semuanya ditolak
   aturan PIN lemah H1 (`23514`). Diperbarui ke PIN kuat (`580274`, `530918`,
   `647291`, `205817`, `391562`, `418073`, `724905`, `836140`; PIN salah
   `000000` → `901247`). Tidak ada assertion diubah selain yang disebut berikut.
2. **Ekspektasi `must_change` usang (H1 D9/K1).** `hosted_pk06b_smoke_test.mjs`
   `:392/:393/:462/:470/:674` mengasumsikan PIN awal/pilihan wajib ganti. H1
   menetapkan PIN awal bawaan maupun pilihan tidak wajib ganti; query kini juga
   memilih `up.is_default` dan mengasumsikan `false`.
3. **Daftar kunci `device-employees` usang (H1.T9).**
   `hosted_pk06c_smoke_test.mjs:320` kini menuntut kunci persis
   `['employee_id','locked','name','pin_is_default']` plus
   `typeof row.pin_is_default === 'boolean'`.
4. **Konstanta pk04a tidak diperbarui saat PK-08.**
   `hosted_pk04a_role_enforcement_test.mjs:280` menuntut 28 izin/76 pasangan;
   database sudah 29/78 sejak sebelum H1 (backup pra-H1 sudah memuat 29/78)
   karena `products.delete` untuk Owner dan Manajer ditambahkan
   `phase2_19_product_lifecycle.sql`. Judul dan ekspektasi diperbarui ke 29/78.
5. **`signUp` publik `email_address_invalid`.** Pemeriksaan
   `Pendaftaran publik: signUp ...` gagal `400 email_address_invalid` untuk
   domain fixture `@etoong.test` (tanpa penulisan DB, `auth.users` email itu 0).
   Pola ini sama dengan kasus `PK06C_REGISTERED_DEVICES_DB_PUSH_REVIEW.md:128`
   (penolakan sementara di sisi GoTrue). Run ulang sekali setelah jeda ≥15
   menit (17:40:31) memberi exit 0 dengan 13/13 lulus dan **1 dilewati**:
   pemeriksaan signUp dilewati sendiri karena `/auth/v1/signup` mengembalikan
   `429` batas kirim surel. Jadi signup publik masih belum terbukti lulus di
   hosted; hanya jalur skip-nya yang bekerja.

### Residu data

Read-only pasca-regresi sama dengan baseline kedua backup: `profiles` 29 =
`auth.users` 29, `stores` 21, `user_pins` 9, `pin_proofs` 10, `organizations`
20, `registers` 7, `store_activity_log` 24, `registered_devices` 1. Fixture
`qa_h1_%`, `qa_pk06b_%`, `qa_pk06c_%` = 0. Tidak ada baris yang tak bisa
dihapus. Satu baris lama `emp-...@etoong.internal` dan `pk06_rows` 1 sudah ada
sebelum Fase B.

### Status

`implemented`, `verified locally`, `deployed ke Etoong Dev`, dan `hosted smoke`
(migration + 4 Edge Function + smoke H1 7/7 + regresi). Bukan `device tested`,
bukan `UAT passed`, bukan `production ready`. Build aplikasi H1b belum dirilis;
build itu wajib dirilis setelah migration karena `lib/services/store_service.dart`
membaca kolom `stores.show_owner_in_pos`.
