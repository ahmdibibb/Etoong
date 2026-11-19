# PK-06b — Karyawan Tanpa Email

**Status:** Fase A sedang diverifikasi lokal. Fase B (hosted) belum dijalankan.
**Menutup:** `P-05`, `P-06`, `S-05`, `S-13`, `D-05`
**Bergantung pada:** PK-06a (deployed), PK-04 (deployed), PK-06s (GO bersyarat)

---

## Keputusan PO

| ID | Keputusan |
|---|---|
| D-PK06B-01 | **Opsi B**: server tutup S-05 sekarang; `/access` tetap (label "Akun Email") sampai PK-06c. |
| D-PK06B-02 | Aktifkan kembali: pulihkan **hanya** penempatan cabang yang aktif saat dinonaktifkan. Kasir tetap satu cabang. Manajer tidak boleh mengaktifkan Manajer/Owner. |
| D-PK06B-03 | Bukti `reset_pin` milik pemberi wajib, baik saat buat karyawan baru maupun `migrate-employee`. |
| D-PK06B-04 | Tambah "Karyawan" di bawah Pengaturan; `/access` tetap dengan label "Akun Email". |

---

## 1. Model Data

```sql
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS user_id UUID UNIQUE
    REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.employees ALTER COLUMN pin_hash DROP NOT NULL;
ALTER TABLE public.employees ADD COLUMN IF NOT EXISTS deactivated_branch_snapshot JSONB;
```

- `user_id` NULL = karyawan lama belum ditautkan; `UNIQUE` = satu akun satu karyawan;
  `ON DELETE SET NULL` menjaga baris karyawan bila akun Auth dikompensasi.
- `pin_hash` nullable karena setelah ditautkan PIN pindah ke `user_pins`.
- Routing PIN: `employees.user_id IS NULL` → `private_check_pin('employee', ...)` (employees.pin_hash);
  selain itu → `private_check_pin('account', user_id, ...)` (user_pins.pin_hash).

Hubungan: `auth.users` ← `profiles`/`store_members`/`user_pins`/`employees.user_id`.
`employees` → `employee_branch_assignments` → `attendance_records`.

**Email sintetis:** `emp-<employees.id>@etoong.internal`. Domain `*.internal` tanpa MX,
deterministik (idempoten), tidak pernah tampil di UI. `email_confirm: true` tidak mengirim email
(spike PK-06s kriteria 8 lulus).

**Penanda akun internal:** `handle_new_user` mewajibkan **AND** —
`raw_user_meta_data->>'etoong_internal' = 'true'` **dan** email berakhiran `@etoong.internal`.
Akun biasa tetap membuat toko + mengisi `profiles.store_id`.

---

## 2. RPC SQL

Semua di bawah `SECURITY DEFINER`, `SET search_path`, dan hanya `service_role` yang boleh
`EXECUTE` kecuali disebut lain.

| Fungsi | Pemanggil | Inti |
|---|---|---|
| `create_employee_account(actor, store, name, role, employee_id, auth_user_id, pin_hash)` | service_role | Validasi izin `staff.manage`; Manajer tidak boleh membuat Manajer/Owner; bukti `reset_pin` pemberi wajib. |
| `deactivate_employee_account(actor, employee_id, store)` | service_role | Tolak diri sendiri **sebelum** cek izin; Manajer tidak boleh menonaktifkan Manajer/Owner; simpan `deactivated_branch_snapshot`. |
| `activate_employee_account(actor, employee_id, store)` | service_role | Pulihkan hanya cabang dari snapshot; hormati aturan Kasir satu cabang. |
| `employee_link_state(actor, store, employee_id)` | service_role | Cek `staff.manage` sebelum membaca nama atau status tautan. |
| `link_employee_account(actor, employee_id, auth_user_id, pin_hash, store)` | service_role | Cek izin sebelum membaca status tautan. Konsumsi bukti PIN untuk tautan baru dan hapus hash PIN lama. |
| `update_employee_access(employee_id, store, role, branch_ids)` | authenticated | Terapkan batas D-08, gunakan `assign_employee_branch`, dan audit peran/cabang tanpa PIN atau email. |
| `check_employee_exists(employee_id)` | service_role | `user_id IS NOT NULL`. |
| `find_internal_user_by_email(email)` | service_role | Cari `auth.users` domisili internal. |
| `list_team_members(store)` | authenticated | UNION: (a) `store_members` + employees, (b) `store_members` tanpa employees, (c) employees `user_id IS NULL`. Tanpa email sintetis di output. |
| `list_employees_for_attendance(store)` | authenticated | Daftar untuk layar absensi. |
| `upsert_store_member(email, role)` | authenticated | S-13: pesan error seragam untuk email tidak dikenal. |

---

## 3. Keamanan S-05 / S-13

**S-05** (migration `20261119000000`):

```sql
REVOKE UPDATE (email) ON public.profiles FROM authenticated;
```

Phase0 sudah memberi `GRANT UPDATE (full_name, email)`. Hasil akhir: `authenticated` hanya
boleh UPDATE `full_name`. Tanpa table-level GRANT — hak tabel tidak boleh dipasang.

**Indeks unik** `idx_profiles_email_unique ON profiles (lower(btrim(email))) WHERE email <> ''`
mencegah duplikat case-insensitive.

**S-13**: `upsert_store_member` memakai satu pesan error untuk semua kegagalan email
(mencegah enumerasi akun). Jalur email dipensiun di PK-06c.

---

## 4. Edge Function (Fase A lokal)

```
supabase/functions/
  create-employee/     # buat auth.users + employees + RPC create_employee_account
  deactivate-employee/ # RPC deactivate_employee_account
  activate-employee/   # RPC activate_employee_account
  migrate-employee/    # tautkan karyawan lama; PIN baru + bukti reset_pin
```

- Tiap fungsi punya `handler.ts` dengan dependensi yang bisa diganti di test Node,
  dan `index.ts` sebagai pintu masuk Deno. `_shared/edge.ts` menangani HTTP, CORS,
  konfigurasi, dan verifikasi pemanggil.
- Klien membuat `employee_id` sekali per isian. Create memeriksa sudah ada sebelum
  membuat akun Auth. Benturan email hanya bisa memakai ulang akun dengan penanda
  internal di `app_metadata`.
- Kegagalan persiapan akun atau penolakan RPC memicu kompensasi hanya untuk akun
  yang dibuat pemanggilan itu. Kegagalan pembersihan dicatat tanpa data akun.
- Klien menerima pesan umum berdasarkan kode, bukan teks mentah DB atau GoTrue.

---

## 5. Flutter dan absensi (Fase A lokal)

| Rute | Isi |
|---|---|
| `/settings/karyawan` | Daftar tim, status akun, tombol tambah karyawan (tanpa email), gate per peran. |
| `/access` | Tetap; label "Kelola Akses" → "Akun Email"; tambah P-06 fix tombol Keluar di `/access-error`. |
| `/absensi/karyawan` | Tetap sampai PK-06c. |

Tombol Buat Akun untuk karyawan `has_account=false` memanggil `migrate-employee`.
Daftar dan filter menggunakan Riverpod. PIN awal dan reset menggunakan `PinPad`.
Aktifkan dan nonaktifkan tidak meminta PIN aktor.
Layar absensi mengambil karyawan lewat `list_employees_for_attendance`; akun yang
belum tertaut tetap tersedia. Pengingat ganti PIN muncul setelah absensi berhasil.

Pedoman Flutter dari pencarian `ui-ux-pro-max --stack flutter` yang dipakai:

1. Bangun daftar secara lazy dengan `ListView.separated`.
2. Beri baris karyawan `ValueKey` untuk menjaga identitas saat filter berubah.
3. Gunakan `Semantics` untuk label nama, peran, status, dan cabang.
4. Gunakan `Column` dan `Row` untuk susunan linear.
5. Pisahkan jarak dengan `SizedBox` dan token spasi tema.
6. Gunakan `Expanded` agar daftar dan teks menyesuaikan ruang yang tersedia.

---

## 6. Uji

- Gate lokal: `npm run test:pglite` di `supabase/tests`, `npm run test:functions`
  di root, serta Flutter analyze dan test. Hasil gate dicatat terpisah.
- Bukti S-05 di PGlite setelah semua migration:
  `has_column_privilege('authenticated','public.profiles', …,'UPDATE')` →
  `full_name=true`, `email/store_id/id/created_at=false`, `has_table_privilege(...)=false`.
- Baseline test mencerminkan hosted: `auth.users.raw_app_meta_data` ada, dan policy
  `Users can view own profile` (SELECT) ada. Keduanya milik fixture, **bukan** migration produksi.
- Yang hanya bisa dibuktikan di hosted: GoTrue `createUser`, JWT nyata, CORS, deploy.

## 7. Rollout

`/access` tetap sebagai jalur cadangan. Pensiun `/access` dan `/absensi/karyawan` di PK-06c
setelah login nama+PIN tersedia. Rollback: migration forward-only; fungsi baru tidak
menyentuh jalur lama.
