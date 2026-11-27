# Paket review db push H6a: Karyawan di beberapa cabang (D15, K22–K26)

Fase A terverifikasi lokal. Tidak ada deploy Edge Function baru; hanya satu
migration SQL yang perlu dijalankan di Fase B. Build Flutter H6a disesuaikan
agar pilihan cabang untuk Kasir tidak lagi dikunci.

| Item | Nilai |
|---|---|
| Migration | [`20261202000000_phase2_28_employee_multi_branch_access.sql`](../supabase/migrations/20261202000000_phase2_28_employee_multi_branch_access.sql) |
| SHA-256 | `A1DB014601B16E1C339B60C282955F065D12890CBDDD12F307E81531ABCE7A67` |
| Edge Function | Tidak ada perubahan atau deploy Edge (`device-login`, `device-employees`, `create-employee` tetap). |
| Data | Backfill K23 idempoten melalui `private_sync_employee_branch_access` untuk karyawan internal aktif dengan penugasan multi-cabang. |
| Bukti lokal | Lihat bagian H6a di [QUALITY.md](QUALITY.md#h6a-kasir-di-beberapa-cabang). |

## Fungsi yang dibuat ulang

Semua fungsi dibuat ulang dari definisi terakhir yang sudah terverifikasi tanpa
mengubah signature maupun GRANT/REVOKE publik:

| Fungsi | Sumber terakhir | Perubahan |
|---|---|---|
| `upsert_store_member(text, text)` | `phase2_15:117` | Hapus guard "Kasir hanya boleh memiliki satu branch aktif". |
| `create_employee_account(12-arg)` | `phase2_26:147` | Hapus guard "Kasir hanya boleh memiliki satu branch aktif". |
| `activate_employee_account(uuid, uuid, uuid)` | `phase2_15:793` | Hapus pengecualian Kasir pada pemulihan `deactivated_branch_snapshot`; panggil `private_sync_employee_branch_access` sesudah pemulihan. |
| `deactivate_employee_account(uuid, uuid, uuid)` | `phase2_15:694` | Nonaktifkan `store_members` pengguna di **semua** cabang (kecuali baris Pemilik) dan cabut sesi perangkatnya di semua cabang. |
| `update_employee_access(uuid, uuid, text, uuid[])` | `phase2_15:1047` | Hapus guard Kasir satu cabang; tambah aturan `K27` (jika mengubah peran, wajib punya `staff.manage` di semua cabang asal, penugasan aktif, dan tujuan, termasuk saat `p_branch_ids` NULL); panggil `private_sync_employee_branch_access`; cabut sesi perangkat di cabang yang baru dicabut (K25); tambah `branches_granted` dan `branches_revoked` pada audit log. Seluruh guard lama tetap. |
| `private_device_bind_session(uuid, uuid, uuid)` | `phase2_16:465` | Setelah sesi baru terikat di perangkat cabang X, cabut sesi pengguna yang sama di perangkat milik cabang **lain** (K24); perangkat lain di cabang yang sama tidak disentuh. Berlaku untuk semua akun termasuk Pemilik. Respons `{"ok": true, "sessions_deleted": <bool>}` tetap. |

## Fungsi privat baru dan ACL

| Fungsi baru | Hak eksekusi (ACL) | Peran |
|---|---|---|
| `private_sync_employee_branch_access(uuid)` | `REVOKE ALL` dari `PUBLIC`, `anon`, `authenticated`, `service_role` (hanya pemilik fungsi via `SECURITY DEFINER`). | Menyelaraskan `store_members` di setiap `employee_branch_assignments` aktif sesuai peran cabang asal untuk karyawan internal aktif (mengisi `invited_by = NULL` karena kolom nullable dan disinkronkan sistem), serta menonaktifkan `store_members` cabang lain yang penugasannya tidak aktif lagi. Tidak menyentuh baris Pemilik (`stores.owner_id` / peran `owner`) maupun akun non-internal. Mengembalikan `UUID[]` cabang yang dicabut untuk K25. |
| `private_revoke_user_device_sessions(uuid, uuid[], uuid)` | `REVOKE ALL` dari `PUBLIC`, `anon`, `authenticated`, `service_role`. | Mencabut sesi di `auth.sessions` (best-effort) dan menandai `registered_device_sessions.revoked_at = now()` untuk perangkat di daftar cabang tertentu, selain `p_keep_session`. |

ACL keenam fungsi yang dibuat ulang tidak berubah:
- `authenticated`: `upsert_store_member`, `update_employee_access`
- `service_role`: `create_employee_account`, `activate_employee_account`, `deactivate_employee_account`, `private_device_bind_session`

## Backfill K23 dan kueri preflight Gate 1 Fase B

Migration menjalankan blok `DO` idempoten yang memanggil
`private_sync_employee_branch_access` untuk setiap karyawan internal aktif
yang memiliki baris `employee_branch_assignments` aktif di cabang selain cabang
asal (`eba.store_id <> e.store_id`). Jalankan kueri baca-saja berikut pada
Gate 1 sebelum `db push` untuk mencatat jumlah baris yang akan dibuat/diaktifkan
per peran serta baris yang perannya berbeda akan ditimpa ke peran cabang asal:

```sql
WITH home AS (
  SELECT
    e.id AS employee_id,
    e.user_id,
    e.store_id AS home_store_id,
    e.organization_id,
    home_sm.role AS home_role
  FROM public.employees e
  JOIN public.store_members home_sm
    ON home_sm.store_id = e.store_id
   AND home_sm.user_id = e.user_id
  WHERE e.is_active
    AND e.user_id IS NOT NULL
    AND home_sm.role <> 'owner'
    AND NOT EXISTS (
      SELECT 1 FROM public.stores st
      WHERE st.id = e.store_id AND st.owner_id = e.user_id
    )
    AND EXISTS (
      SELECT 1 FROM auth.users u
      WHERE u.id = e.user_id
        AND lower(btrim(u.email)) LIKE '%@etoong.internal'
        AND u.raw_app_meta_data->>'etoong_internal' = 'true'
    )
),
targets AS (
  SELECT
    h.home_role,
    sm.role AS existing_role,
    sm.is_active AS existing_active
  FROM home h
  JOIN public.employee_branch_assignments eba
    ON eba.employee_id = h.employee_id
   AND eba.is_active
   AND eba.store_id <> h.home_store_id
   AND eba.organization_id = h.organization_id
  LEFT JOIN public.store_members sm
    ON sm.store_id = eba.store_id
   AND sm.user_id = h.user_id
  WHERE NOT EXISTS (
    SELECT 1 FROM public.stores st
    WHERE st.id = eba.store_id AND st.owner_id = h.user_id
  )
    AND (sm.role IS NULL OR sm.role <> 'owner')
)
SELECT
  home_role AS role,
  count(*) FILTER (
    WHERE existing_role IS NULL OR existing_active IS DISTINCT FROM TRUE
  ) AS will_create_or_activate,
  count(*) FILTER (
    WHERE existing_role IS NOT NULL AND existing_role IS DISTINCT FROM home_role
  ) AS will_overwrite_role
FROM targets
GROUP BY home_role
ORDER BY home_role;
```

## Dampak K24, K27, dan risiko

1. **Dampak K24 pada Pemilik:** `private_device_bind_session` mencabut sesi
   perangkat aktif orang yang sama di cabang lain setiap kali masuk lewat
   `device-login`, termasuk untuk Pemilik. Jika Pemilik masuk memakai PIN di
   tablet kasir cabang B, sesi PIN Pemilik di perangkat kasir cabang A dicabut
   dan layar perangkat cabang A akan terkunci/kembali ke layar pilih karyawan.
   Perangkat kedua di cabang B tidak terdampak. Sesi email Pemilik yang tidak
   terikat lewat `registered_device_sessions` tidak ikut dicabut.
2. **Konsekuensi yang disengaja (K24 pada laci terbuka di cabang asal):** jika
   Kasir membuka laci di cabang A lalu masuk via `device-login` di perangkat
   cabang B, sesi perangkat Kasir di cabang A langsung dicabut sehingga Kasir
   keluar dari A. Laci di A tetap berstatus `open` (dan dapat menjadi `stale`
   jika melewati pergantian hari Asia/Jakarta). Kasir lain di A tetap tidak bisa
   menjual di laci pembuka sebelumnya, dan pemegang `shift.close` di A (Manajer,
   Pemilik, atau Kasir berizin) dapat menutupnya sesuai D20/H3R-a.
3. **Risiko login serentak di dua perangkat cabang berbeda:** bila pengguna yang
   sama masuk via `device-login` secara hampir bersamaan di perangkat cabang A
   dan perangkat cabang B, kedua transaksi `private_device_bind_session` dapat
   saling mencabut sesi perangkat cabang sebelumnya sehingga salah satu atau
   kedua perangkat perlu masuk ulang dengan PIN.
4. **Dampak K25 pada laci terbuka:** mencabut cabang dari karyawan langsung
   mematikan sesi perangkatnya di cabang tersebut; shift/laci yang terlanjur
   terbuka di cabang itu tetap berstatus `open` agar bisa ditutup oleh Manajer
   atau Pemilik (sesuai D20/H3R-a).
5. **Kewenangan ubah peran lintas cabang (K27):** mengubah peran di
   `update_employee_access` (`v_new_role` tidak NULL dan berbeda dari
   `v_target_role`) mensyaratkan izin `staff.manage` di seluruh cabang asal,
   penugasan aktif, dan cabang tujuan — termasuk saat `p_branch_ids` NULL.
   Manajer yang hanya mengelola sebagian cabang akan ditolak `42501`; perubahan
   peran tersebut harus dilakukan oleh Pemilik atau Manajer yang berizin di
   semua cabang tempat karyawan bertugas.
6. **Pencabutan `auth.sessions`:** mengikuti pola `private_revoke_device_sessions`,
   kegagalan `DELETE FROM auth.sessions` tidak membatalkan pencabutan sesi pada
   `registered_device_sessions`, melainkan mengembalikan `sessions_deleted = false`
   agar tercatat di log Edge `device-login`.
7. **Cakupan `deactivate_employee_account`:** penonaktifan karyawan kini
   mematikan `store_members` dan sesi perangkat di semua cabang sekaligus
   (kecuali baris Pemilik).
8. **Kompatibilitas klien:** klien Flutter lama yang memanggil
   `update_employee_access` dari cabang B tanpa mengirim `home_store_id` akan
   ditolak `P0002`, sedangkan klien H6a sudah mengirim `home_store_id` agar
   perubahan akses selalu diarahkan ke cabang asal karyawan.

## Catatan perubahan test lama

- [`phase2_15_employee_accounts.test.mjs`](../supabase/tests/phase2_15_employee_accounts.test.mjs):
  tiga test yang dulu menuntut penolakan Kasir dua cabang diubah ke kontrak D15/K22/K27:
  1. `update_employee_access: Kasir hanya boleh satu cabang aktif` -> menguji
     Kasir dua cabang berhasil dan `store_members` cabang kedua aktif sebagai `cashier`.
  2. `review PK06b: promosi Gudang dua cabang ke Kasir tanpa daftar ditolak` ->
     menguji aturan `K27`: Manajer tanpa izin di cabang kedua ditolak `42501`, lalu
     setelah diberi izin di semua cabang tugas, promosi ke Kasir tanpa daftar berhasil
     dan menyinkronkan akses.
  3. `review PK06b: lingkup cabang Kasir mencakup keanggotaan aktif di toko lain` ->
     menguji penyelarasan keanggotaan berdasarkan `employee_branch_assignments`.
- [`phase2_organization_branch.test.mjs`](../supabase/tests/phase2_organization_branch.test.mjs):
  test `Phase 2 membership: cashier kedua ditolak dan backfill replay tidak duplikat`
  diubah ke kontrak baru (baris 187) agar menegaskan `upsert_store_member`
  menerima Kasir lintas cabang (D15/H6a), sambil mempertahankan cek backfill replay.
- [`phase2_26_employee_profile_details.test.mjs`](../supabase/tests/phase2_26_employee_profile_details.test.mjs):
  fixture pra-migrasi `prior` pada uji backfill baris 217 melewati
  `20261202000000_phase2_28_employee_multi_branch_access.sql` karena
  `phase2_28` mendefinisikan ulang signature 12-arg `create_employee_account`
  yang dibuat ulang oleh `phase2_26`; tanpa perubahan assertion.
- [`hosted_pk06b_smoke_test.mjs`](../supabase/tests/hosted_pk06b_smoke_test.mjs):
  Test 9(a) disesuaikan dari mengharapkan `23514` menjadi mengharapkan sukses
  untuk Kasir dua cabang, dan Invariant 2 di Test 14 (batas `<= 1` cabang Kasir)
  dihapus. **Skrip `pk06b` tetap tidak dijalankan pada Fase A.**

## Urutan rilis

1. Gate 1 Fase B: backup pra-push, catat riwayat migration + hash LF file ini,
   dan jalankan kueri preflight Backfill K23 di atas untuk konfirmasi PO.
2. Terapkan **migration saja** (`supabase db push`) dengan persetujuan PO.
   Tidak ada deploy Edge Function baru.
3. Verifikasi baca-saja pasca-push (jumlah migration, ACL fungsi baru/lama,
   hasil `store_members` backfill).
4. Jalankan smoke hosted Fase B lalu suite regresi.
5. Rilis build Flutter H6a yang membuka pemilihan multi-cabang Kasir.

## Rencana smoke hosted Fase B

Gunakan dua cabang QA (A dan B) dan dua perangkat QA terdaftar (Dev A di A,
Dev B1 & Dev B2 di B) beserta satu Kasir uji internal:

1. **Kasir dua cabang di dua perangkat QA:** tetapkan Kasir bercabang asal A ke
   `[A, B]` via `update_employee_access`. Pastikan Kasir muncul di daftar
   perangkat B (`device-employees`), login via `device-login` di Dev B1, verifikasi
   `profiles.store_id = B`, buka laci di B dan catat transaksi uji.
2. **K24 (silang cabang vs sesama cabang):** saat Kasir sudah punya sesi aktif
   di Dev A dan Dev B1, login dengan akun yang sama di Dev B2 via `device-login`.
   Verifikasi sesi di Dev A dicabut (`revoked_at IS NOT NULL`), sesi di Dev B1
   tetap aktif, dan sesi Pemilik yang dicoba lintas A -> B ikut tercabut di A.
3. **K25 (pencabutan cabang):** cabut cabang B (`p_branch_ids = [A]`). Verifikasi
   `store_members` B nonaktif, sesi Kasir di perangkat B tercabut, nama hilang dari
   daftar Dev B, laci terbuka di B tetap `open`, dan akses di A tetap aktif.
4. **Ubah peran:** tugaskan ke `[A, B]` lagi dan ubah peran `cashier` -> `warehouse`
   -> `cashier`; pastikan `store_members.role` di A dan B ikut berubah serempak.
5. **Nonaktif & aktifkan kembali:** panggil `deactivate-employee` -> akses A & B
   nonaktif dan sesi dicabut; panggil `activate-employee` -> kedua cabang aktif lagi.
6. **Cleanup:** tutup/bersihkan transaksi/laci uji bila memakai toko uji sekali pakai,
   cabut perangkat & hapus binding sesi uji, kembalikan status/hapus karyawan uji,
   dan catat sisa audit append-only.

## Hasil Fase B di Etoong Dev, 27 November 2026

Backup `D:\Etoong-db-backups\20261127_224843_pra_h6a`: 325 checksum cocok.
Dry-run dan push ke `yxqfxlcduvbfbfyrpvbg` masing-masing mencantumkan tepat
`20261202000000_phase2_28_employee_multi_branch_access.sql`. Tidak ada deploy Edge.

Verifikasi baca-saja pasca-push: 41 migration, terakhir `20261202000000`, dan
218 fungsi publik. Pemilik, ACL, dan hak EXECUTE keenam fungsi yang dibuat ulang
sama dengan baseline. Kedua fungsi privat baru tidak memberi EXECUTE kepada
`anon`, `authenticated`, atau `service_role`. Backfill K23 tidak mengubah baris:
jumlah dan fingerprint `store_members` (25), `employee_branch_assignments` (9),
`employees` (9), `registered_devices` (13), `registered_device_sessions` (20),
dan `user_pins` (22) tetap. Hitungan `store_activity_log` tetap 136 sebelum smoke.

### Smoke tulis

| Kasus | Hasil run terakhir |
| --- | --- |
| a | Lulus: penugasan Kasir dan akses A/B tersinkron. |
| b | Lulus: roster B memuat Kasir, login B1 mengatur `profiles.store_id` ke B. |
| c | Lulus: sesi sesama cabang bertahan; login Kasir dan Pemilik lintas cabang mencabut sesi cabang lama. |
| d | Lulus: pencabutan akses B mencabut sesi B dan menghapus Kasir dari roster B; laci B tetap `open` dan akses A tetap aktif. |
| e | Lulus: peran tersinkron di A/B; Manajer yang hanya berwenang di A ditolak `42501`. |
| f | Lulus: nonaktif menutup akses kedua cabang; aktivasi memulihkannya. |
| g | Lulus untuk dua perangkat di B: 2/2 sesi bertahan dengan binding, tanpa HTTP 500. Login serentak lintas cabang belum diuji. |
| h | Hitungan cleanup run: 0 cabang, karyawan, akun Auth, keanggotaan, penugasan, sesi Auth, binding, dan bukti PIN. SQL baca-saja mengonfirmasi Pemilik kembali ke A dan cabang B hilang. |

Run terakhir menyisakan 15 baris audit di A. `product_categories` organisasi QA
tetap 2 pada run terakhir, dengan residu +1 dari percobaan awal (1 menjadi 2).
`expense_categories` A tetap 1; empat baris yang dibuat di B tersisa 0.
Skrip mencatat 8 bucket rate limit baru pada run terakhir. Angka itu adalah
jumlah bucket; jumlah hit pada bucket lama dan kuota Auth tidak diukur.

### Regresi hosted (status parsial)

| Suite | Hasil |
| --- | --- |
| `pk06c` | 9/9 lulus; cleanup selesai. |
| `shared-register-shift` | 9/9 lulus; 0 sesi tersisa, dengan residu fixture QA 8 entri ledger dan 1 transaksi. |
| `h2` | 7/7 lulus; sembilan hitungan kembali ke baseline setelah cleanup. |
| `h3` | 6/6 lulus; sepuluh hitungan kembali ke baseline setelah cleanup. |
| `h1` | Lulus; fixture hilang dan hitungan kembali ke baseline. |
| `pk06a` | 9/9 lulus; cleanup dijalankan. |
| `employee-profile-details` | Lulus a–i; semua hitungan residu yang diperiksa bernilai 0. |
| `device-pairing-codes` | Terinterupsi saat menunggu jendela kasus i, setelah a–h lulus. Kasus i/j dan cleanup belum selesai. |
| `pk04a` | Belum dijalankan untuk H6a: ditunda, jendela 00:00-07:00 WIB. |
| `pk06b` | Tidak dijalankan. |

SQL baca-saja setelah interupsi menemukan 6 kode dari run pairing (3 aktif,
2 dikonsumsi, 1 dicabut pada saat dicek), 2 perangkat hasil pairing dengan
0 binding, dan 1 sesi Auth Pemilik QA dari jendela run tersebut.
Fase B masih terbuka sampai regresi pairing beserta cleanup terverifikasi.
