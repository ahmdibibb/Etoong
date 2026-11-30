# Review DB push: log aktivitas Owner (L4)

Fase A lokal. Fase B menunggu review dan persetujuan PO.

Migration forward-only: [`20261205000000_phase2_31_activity_log_overview.sql`](../supabase/migrations/20261205000000_phase2_31_activity_log_overview.sql).

SHA-256: `53C35764E7BC0327C8DE5A73EAF0D9D7E1DE131AD9CBBDCE2FFD7E2EE44A9534`.

## Objek dan akses

| Objek | Perubahan |
|---|---|
| `public.list_activity_log(uuid[], uuid, text[], timestamptz, uuid, integer, text[])` | `STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`, bahasa PL/pgSQL; `EXECUTE` hanya `authenticated` di antara peran API (`REVOKE ALL` dari `PUBLIC`, `anon`, `service_role`). Memanggil `private_assert_session_active()` dan menolak `auth.uid() IS NULL` dengan `42501`. Parameter ketujuh `p_exclude_actions TEXT[] DEFAULT NULL` (L4.T5) menyaring pengecualian aksi terpetakan di server sehingga filter *Lainnya* tetap menjaring aksi lama/tak terpetakan pada halaman pertama. |
| Cakupan cabang | Cabang aktif dalam `current_organization_id()` tempat pemanggil memiliki izin `reports.view` (`private_has_store_permission`). Bila `p_store_ids` diisi, diiriskan dengan cabang berizin; ID asing, tidak berizin, atau lintas organisasi diabaikan diam-diam. `NULL` memuat semua cabang berizin. |
| Paginasi keyset & batas | `p_before_created_at` dan `p_before_id` wajib diisi bersama atau keduanya `NULL` (jika tidak lengkap, `22023`). Kondisi `(sal.created_at, sal.id) < (p_before_created_at, p_before_id)`, urut `created_at DESC, id DESC`. `p_limit` dirapikan ke rentang `1..100`, `NULL` memakai `50`. |
| Kolom & nama pelaku | Mengembalikan `id, store_id, store_name, actor_id, actor_name, action, target_type, target_id, detail, created_at`. `actor_name` diambil via `LEFT JOIN LATERAL` satu baris dari `employees` (prioritas `is_active DESC, created_at DESC, id DESC LIMIT 1`, L4.T6) lalu `profiles.full_name`, keduanya dengan nama berisi `@` diabaikan agar email tidak pernah dikembalikan serta bebas duplikasi baris/kerusakan kursor keyset. Read-only (tanpa mutasi tabel). |
| Grant tabel `store_activity_log` | Tidak ada perubahan grant atau RLS pada `store_activity_log`. |

## Audit payload `detail` di migration yang ada

Seluruh `INSERT INTO public.store_activity_log` pada `supabase/migrations/*.sql` diaudit tanpa mengubah migration lama:

| Aksi | Kunci `detail` yang pernah ditulis | Kunci sensitif (PIN/hash/telp/email/kode) | Perlakuan di `list_activity_log` |
|---|---|---|---|
| `member.role_set` | `role`, `actor_role`, `previous_role` | Tidak ada | Dikembalikan (dikupas bila ada kunci sensitif injeksi) |
| `member.deactivated` | *(kosong)* / `actor_role`, `role` | Tidak ada | Dikembalikan aman |
| `transaction.void` | `reason`, `void_shift_id`, `original_shift_id`, `pin_purpose` | Tidak ada (`pin_purpose` hanya nama tujuan `'void_transaction'`) | Dikembalikan aman |
| `goods_receipt.posted` | `invoice_id`, `received`, `status` | Tidak ada | Dikembalikan aman |
| `opname.approved` | *(kosong)* | Tidak ada | `detail = '{}'` |
| `opname.rejected` | `reason` | Tidak ada | Dikembalikan aman |
| `opname.posted` | `surplus`, `deficit`, `adjusted` | Tidak ada | Dikembalikan aman |
| `shift.opened` | `register_id`, `opening_cash` | Tidak ada | Dikembalikan aman |
| `shift.closed` | `register_id`, `expected_cash`, `closing_cash`, `difference`, `manager_override_reason`, `report_version`, `pin_purpose` | Tidak ada (`pin_purpose` hanya `'close_shift'` / `'force_close_shift'`) | Dikembalikan aman |
| `shift.cash_movement` | `movement_id`, `type`, `amount`, `reason`, `register_id` | Tidak ada | Dikembalikan aman |
| `expense.recorded` | `amount`, `fund_source`, `fund_source_note`, `category`, `shift_id` | Tidak ada | Dikembalikan aman |
| `expense.deleted` | `amount`, `category`, `fund_source` | Tidak ada | Dikembalikan aman |
| `expense_category.created` / `.deleted` | `name`, `icon` | Tidak ada | Dikembalikan aman |
| `reset_user_pin` | `must_change`, `is_default` | **Terkait PIN** (boolean status, bukan nilai/hash PIN) | `must_change` dan `is_default` dipertahankan untuk badge PIN bawaan; key `pin`, `pin_hash`, `hash`, `password`, `code`, `token`, `secret`, `otp`, `phone`, `whatsapp`, `email` dibuang |
| `pin.default_used` | `used_default_pin`, `purpose` | Boolean penanda D19c, bukan nilai PIN | Dipertahankan untuk badge PIN bawaan |
| `pin.default_created` | *(kosong)* | Tidak ada | `detail = '{}'` |
| `employee.created` | `name`, `organization_id` / `name`, `role`, `actor_role` | Tidak ada | Dikembalikan aman |
| `employee.activated` | `actor_role` | Tidak ada | Dikembalikan aman |
| `employee.deactivated` | `actor_role`, `target_role`, `snapshot` (`[{store_id, is_active}]`) | Tidak ada (tidak memuat nomor/email) | Dikembalikan aman |
| `employee.linked` | `actor_role`, `auth_user_id` | Tidak ada (`auth_user_id` hanya UUID) | Dikembalikan aman |
| `employee.access_updated` | `actor_role`, `target_role`, `role`, `branch_ids`, `branches_granted`, `branches_revoked` | Tidak ada | Dikembalikan aman |
| `employee.profile_updated` | `changed_fields` (daftar nama kolom saja, tanpa nilai) | Tidak ada (tanpa nilai ponsel/email) | Dikembalikan aman |
| `employee.branch_assigned` | `store_id`, `is_active` | Tidak ada | Dikembalikan aman |
| `employee.pin_set` | `must_change`, `is_default` | Boolean status saja | Sama seperti `reset_user_pin` |
| `device.registered` | `name`, `path` | Tidak ada (`token_hash` tidak pernah masuk ke log) | Dikembalikan aman |
| `pairing_code.created` / `.revoked` | *(kosong)* | Tidak ada (`code_hash` tidak masuk ke log) | `detail = '{}'` |
| `pairing_code.consumed` | `code_id`, `device_id` | `code_id` adalah UUID baris kode, bukan string kode pasang | Dikembalikan aman; key `code` dibuang |
| `register.created` / `.updated` | `code`, `name` | **`code`** = kode laci kasir (mis. `REG-01`), bukan kode pasang/OTP | Key `code` hanya diizinkan pada kedua aksi ini; aksi lain selalu membuang `code` |
| `register.activated` / `.deactivated` | `reason` | Tidak ada | Dikembalikan aman |
| `product.price_changed` | `product_name`, `old_price`, `new_price` | Tidak ada | Dikembalikan aman |
| `product.reactivated` / `.deactivated` / `.deleted` | `name` | Tidak ada | Dikembalikan aman |
| `product_category.*` | `name`, `old_name`, `is_active`, `organization_id`, `product_count`, `branch_count` | Tidak ada | Dikembalikan aman |
| `supplier.created` / `.updated` | `name` | Tidak ada | Dikembalikan aman |
| `store.settings_updated` | `changed`, `old`, `new` (`auto_lock_minutes`, `show_owner_in_pos`) | Tidak ada | Dikembalikan aman |
| `organization.profile_updated` | `actor_role`, `name` | Tidak ada | Dikembalikan aman |
| `branch.created` / `.switched` / `.profile_updated` / `.activated` / `.deactivated` | `organization_id`, `business_type_code`, `inventory_enabled`, `tax_enabled`, `actor_role`, `name`, `is_active` | Tidak ada | Dikembalikan aman |
| `catalog.copied` | `from_store`, `count` | Tidak ada | Dikembalikan aman |
| `onboarding.business_info_saved` | `business_type_code`, `keys_changed`, `template` | Tidak ada | Dikembalikan aman |
| `phase3.legacy_rpc_used` / `phase3.v2_rpc_used` | `rpc_name`, `register_id`, `recorded_at` | Tidak ada | Dikembalikan aman |

**Ringkasan sensitivitas:** tidak ada migration yang menulis nilai mentah PIN, hash PIN, kata sandi, token perangkat, nomor telepon/WhatsApp, email, atau teks kode pasang ke `store_activity_log.detail`. Sebagai pengaman berlapis di server, `list_activity_log` tetap membuang kunci `pin`, `pin_hash`, `hash`, `password`, `phone`, `whatsapp`, `email`, `token`, `secret`, `otp`, dan `code` (kecuali `code` milik `register.created`/`register.updated`), yang dibuktikan di `phase2_31_activity_log_overview.test.mjs`. Di UI Flutter, layar memakai whitelist field per aksi (K37) dan tidak pernah merender JSON mentah.

## Keputusan indeks (bukti `EXPLAIN ANALYZE`)

Pengujian lokal pada PGlite dengan 5.000 baris uji di dua cabang (`store_id = ANY($1::uuid[]) AND (created_at, id) < (...) ORDER BY created_at DESC, id DESC LIMIT 50`) menunjukkan:

- **Dengan indeks `(store_id, created_at DESC, id DESC)`:** PostgreSQL tetap memilih `Bitmap Index Scan on idx_store_activity_log_store` + `Sort (top-N heapsort, 24kB)` (waktu eksekusi `7.809 ms` multi-cabang, `4.561 ms` satu cabang) — indeks baru tidak pernah disentuh karena klausa `store_id = ANY(...)` tidak dapat menghilangkan pengurutan lintas cabang memakai indeks yang diawali `store_id`.
- **Tanpa indeks ekstra (memakai `idx_store_activity_log_store` yang sudah ada):** rencana eksekusi identik (`Bitmap Index Scan on idx_store_activity_log_store` + `top-N heapsort`, `8.140 ms` multi-cabang, `3.518 ms` satu cabang).
- Indeks global `(created_at DESC, id DESC)` tanpa awalan `store_id` memang menghilangkan sort pada dua cabang tunggal (`0.182 ms`), tetapi tidak dipakai karena pada skema multi-tenant hosted dengan banyak organisasi lain yang aktif menulis log, pemindaian indeks global berisiko memfilter banyak baris tenant lain.

Karena `idx_store_activity_log_store (store_id, created_at DESC)` sudah memenuhi pemindaian per cabang dan `(store_id, created_at DESC, id DESC)` tidak dipakai perencana kueri, **tidak ada indeks baru yang ditambahkan**.

## Risiko dan urutan rilis Fase B

- **Risiko:** RPC hanya baca sehingga tidak ada risiko korupsi data; risiko utamanya kebocoran lintas tenant atau kebocoran kunci sensitif jika ada migrasi mendatang yang menambah kunci sensitif baru — dimitigasi dengan pemeriksaan `current_organization_id()` + `private_has_store_permission(..., 'reports.view')` dan pelucutan kunci sensitif di server serta whitelist K37 di klien.
- **Urutan rilis:** (1) setelah approval PO: backup, preflight read-only, dry-run; (2) `db push` migration `20261205000000_phase2_31_activity_log_overview.sql` (tidak ada Edge Function baru); (3) smoke hosted: cek `list_activity_log` sebagai Pemilik (multi-cabang), Manajer (berizin saja), Kasir (nol baris), penolakan kursor tidak lengkap (`22023`), dan pembersihan sesi dicabut; (4) rilis build Flutter baru yang memuat layar Log Aktivitas dan K35 final.

---

## Fase B gabungan `20261204000000` + `20261205000000`

Pada baseline sebelum push, `Etoong Dev` memiliki 42 entri migration, dengan versi terakhir `20261203000000`. Kedua migration diterapkan pada 30 November 2026; lihat bukti Fase B di bawah.

| Migration | Berkas | SHA-256 |
|---|---|---|
| L2 + L3 (`phase2_30`) | [`20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql`](../supabase/migrations/20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql) | `14FDDB2D4D014D56992A71509152066AE35CA051D1EB90C130BEA436474E5649` |
| L4 (`phase2_31`) | [`20261205000000_phase2_31_activity_log_overview.sql`](../supabase/migrations/20261205000000_phase2_31_activity_log_overview.sql) | `53C35764E7BC0327C8DE5A73EAF0D9D7E1DE131AD9CBBDCE2FFD7E2EE44A9534` |

### Hitungan pasca-push

- Riwayat migration hosted (`supabase_migrations.schema_migrations`): **`42 -> 44`** baris, versi terakhir **`20261205000000`**.
- Etoong Dev: **43 tabel publik, 221 nama fungsi unik, 222 definisi fungsi**. `build:fresh`: **43 tabel publik, 222 nama fungsi unik**.
- Edge Function baru: **tidak ada** (tidak ada deploy Edge Function pada paket gabungan ini).

### Urutan tahap eksekusi (masing-masing butuh approval tertulis PO terpisah)

1. **Tahap B1 (baseline baca-saja, backup, dry-run):**
   - Ambil baseline baca-saja (`schema_migrations`, jumlah tabel/fungsi, ACL `profiles`/`list_*`).
   - Jalankan backup read-only:
     ```powershell
     powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg
     ```
   - Jalankan dry-run ke remote `yxqfxlcduvbfbfyrpvbg` dan pastikan keluarannya menampilkan **TEPAT** dua migration (`20261204000000` dan `20261205000000`):
     ```powershell
     supabase db push --dry-run --remote=yxqfxlcduvbfbfyrpvbg
     ```
2. **Tahap B2 (`db push`):**
   - Setelah approval B2 PO:
     ```powershell
     supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes
     ```
   - Lanjutkan verifikasi katalog baca-saja (riwayat `44`, versi terakhir `20261205000000`, signature & ACL, `profiles.whatsapp` + `profiles_whatsapp_format`, serta dry-run skrip smoke: `node supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs --dry-run`).
3. **Tahap B3 (smoke hosted baru + regresi):**
   - Setelah approval B3 PO, jalankan skrip smoke baru ([hosted_open_shifts_and_activity_log_smoke_test.mjs](../supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs)):
     ```powershell
     # Syarat env: H3R_QA_SECRET (atau %LOCALAPPDATA%\Etoong\qa\h3r_qa_secret), LOCALAPPDATA, dan optional SUPABASE_ANON_KEY / H6B_SMOKE_CLIENT_IP
     $env:APPROVE_SMOKE_TULIS = '1'
     npm --prefix supabase/tests run test:hosted:open-shifts-activity-log
     # Cleanup ulang bila terputus di tengah jalan:
     # $env:APPROVE_SMOKE_TULIS = '1'; node supabase/tests/hosted_open_shifts_and_activity_log_smoke_test.mjs --cleanup-run=<runId>
     ```
   - Lalu jalankan suite regresi hosted berikut:
     - `test:hosted:pk06c`, `test:hosted:shared-register-shift`, `test:hosted:h2`, `test:hosted:h3`, `test:hosted:h1`, `test:hosted:pk06a`, `test:hosted:employee-profile-details`, `test:hosted:employee-multi-branch-access`, `test:hosted:branch-wizard-catalog-copy`, dan `test:hosted:pk04a`.
     - **`pk06b` tidak dijalankan** dan **signup publik dengan WhatsApp tidak diuji otomatis di hosted** karena jalur signup Auth mengirim email konfirmasi nyata serta terbentur batas laju Auth GoTrue (`pk06b`). Katalog `profiles.whatsapp`, `profiles_whatsapp_format`, dan `private_normalize_indonesian_phone` diperiksa pada butir `a` skrip smoke; pengujian signup nyata dialihkan ke UAT B/Q/T.
     - **`pk04a` dijalankan hanya dengan approval tertulis, pada 07:00–23:30 WIB** (tes memakai tanggal UTC, sementara policy absensi memakai tanggal Jakarta).

### Risiko, rollback, dan urutan rilis

- **Migration forward-only:** Kedua migration bersifat forward-only; **rollback = membuat migration perbaikan baru**, bukan mengedit migration yang sudah diterapkan ke `Etoong Dev`.
- **Dampak terhadap build 4:**
  - Bila **`20261204000000` belum ada** saat build 4 dipakai: kartu *Laci terbuka* di dashboard akan gagal memuat karena RPC `list_open_shifts` belum ada di server, dan metadata `whatsapp` saat signup Owner tidak tersimpan ke `profiles.whatsapp`.
  - Bila **`20261205000000` belum ada** saat build 4 dipakai: layar *Log Aktivitas* gagal memuat karena RPC `list_activity_log` belum ada.
- **Urutan rilis:** (1) database (`20261204000000` + `20261205000000`) + verifikasi B1–B3, (2) tidak ada deploy Edge Function baru, (3) rilis build 4 untuk UAT putaran 2.

---

## Bukti Fase B gabungan (`20261204000000` + `20261205000000`, 30 November 2026)

Persetujuan tertulis PO diterima untuk `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`): `supabase db push` tepat dua migration, skrip smoke baru (`APPROVE_SMOKE_TULIS=1`), 10 suite regresi hosted, `PUSH_GIT`, dan `INSTALL_APK`. Emulator tidak disentuh.

- **Backup pra-push:** `D:\Etoong-db-backups\20261130_200534`, `checksums.sha256` SHA-256 `A8D9D5139AB9B22D8A304783D0031612CAFA8AB2B75A4A1AADFE7E5056019738`; `catalog\policies.csv` `37`, `catalog\triggers.csv` `49`.
- **Dry-run & push:** `supabase db push --dry-run --remote=yxqfxlcduvbfbfyrpvbg` menampilkan tepat dua berkas:
  - `20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql` (SHA-256 `14FDDB2D4D014D56992A71509152066AE35CA051D1EB90C130BEA436474E5649`)
  - `20261205000000_phase2_31_activity_log_overview.sql` (SHA-256 `53C35764E7BC0327C8DE5A73EAF0D9D7E1DE131AD9CBBDCE2FFD7E2EE44A9534`)
  - `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes` exit `0`.
- **Verifikasi katalog baca-saja pasca-push:**
  - `schema_migrations`: `42 -> 44`, terbaru `20261205000000`.
  - Katalog `public`: `43` tabel, `222` definisi `pg_proc` (`221` nama unik; 1 overload historis `convert_held_order_to_sale`), `37` policy, `49` trigger (identik snapshot pra-push `20261130_200534`).
  - `profiles.whatsapp` (`text`, nullable `YES`), CHECK `profiles_whatsapp_format` = `CHECK (((whatsapp IS NULL) OR ((whatsapp COLLATE "C") ~ '^(08|[+]?62)[0-9]{8,13}$'::text)))`, nilai non-null `0` dari `47`.
  - ACL RPC: `list_open_shifts(uuid[])` dan `list_activity_log(uuid[], uuid, text[], timestamp with time zone, uuid, integer, text[])` (tanpa overload 6 argumen) `owner=postgres`, `definer=true`, `anon=false`, `authenticated=true`, `service=false`; `private_normalize_indonesian_phone(text)` `owner=postgres`, `definer=false`, `anon=false`, `authenticated=false`, `service=false`.
  - `handle_new_user` MD5: `43486207c0b934850e2b44d1b2e9c16e` -> `253461ee19fc0a46150e527e9bd225c9`.
- **Smoke baru `test:hosted:open-shifts-activity-log`:**
  - `--dry-run`: PASS butir `a` + `PASS dry-run baca-saja: migrated=["20261204000000","20261205000000"]`.
  - Percobaan 1 (`run=b76e53d4-6dc7-4deb-a713-d0e5432d33ba`) gagal di butir `b` & `cleanup` karena dua bug skrip uji (pemakaian 1 perangkat bersama untuk Manajer & Kasir mencabut sesi Manajer saat Kasir login, dan `DO $cleanup$` belum menghapus `public.rpc_idempotency` sebelum `cash_shifts`). Skrip diperbaiki sekali (2 perangkat terpisah `dev-mgr`/`dev-cash` + hapus `rpc_idempotency`), lalu `b76e53d4` dibersihkan dengan `--cleanup-run` (`0` residu, `owner_restored=1`).
  - Percobaan 2 (`run=fb0a6df2-d5db-4bde-a694-860e635418a7`, exit `0`): PASS `a`, PASS `b` (`is_stale=true` SKIP: tidak ada shift hari sebelumnya Asia/Jakarta; dicakup PGlite dan dicek di UAT W bila ada shift hari sebelumnya), PASS `c`, SKIP `d` (signup publik WhatsApp dialihkan ke UAT B/Q/T karena email konfirmasi dan batas laju Auth), PASS `e` (`{"audit":0,"auth_sessions":0,"auth_users":0,"branches":0,"buckets":0,"device_sessions":0,"devices":0,"employees":0,"idempotency":0,"ledger":0,"pin_proofs":0,"registers":0,"shifts":0}; owner_restored=1`).
- **Regresi hosted berurutan (cleanup per suite):**
  1. `test:hosted:pk06c` (`mx3fuj01f2b5f6`): `9/9` lulus, cleanup selesai.
  2. `test:hosted:shared-register-shift` (`H3R-13d80d1c-1a8e-4fec-aa7e-61f3d268d0bb`): `9/9` (`a–i`) lulus; residu append-only sesuai rancangan (`ledger: 8`, `transactions: 1`).
  3. `hosted_h2_smoke_test.mjs`: `7/7` lulus; cleanup mengembalikan 9 row count ke baseline.
  4. `hosted_h3_smoke_test.mjs`: `6/6` lulus; cleanup mengembalikan 10 row count ke baseline.
  5. `hosted_h1_smoke_test.mjs`: `7/7` (`a–g`) lulus; cleanup mengembalikan row count ke baseline.
  6. `test:hosted:pk06a` (`mx3haprtf24edd`): `9/9` lulus; row count sesudah == sebelum.
  7. `test:hosted:employee-profile-details` (`575786a1-e24e-4e45-9bbd-0651cf4c521d`): `9/9` (`a–i`) lulus; sisa cleanup `0`.
  8. `test:hosted:employee-multi-branch-access` (`9c4a32ab-b7b0-41a0-8b1b-99593d901513`): `a–h` + `g2` (`dua cabang hidup 0/5`, `500/40P01 2/5`) lulus; sisa cleanup `0`, audit residu cabang A `15`.
  9. `test:hosted:branch-wizard-catalog-copy` (`53042c89-c97e-4cf7-b44e-1361c069d2f9`): `a–h` (`SKIP guard sesama Pemilik lintas usaha: fixture tidak tersedia; dicakup PGlite`) lulus; sisa cleanup `0`, `owner_restored: 1`.
  10. `pk04a` belum dijalankan. Pada 30 November, pengecekan `23:37:42 WIB` di luar jendela `07:00–23:30 WIB`. Pada penutupan paket, approval tertulis PO belum diberikan.
- **Rekonsiliasi baca-saja akhir:** `schema_migrations=44` (`20261205000000`), `profiles=47`, `stores=28`, `organizations=27`, `employees=12`, `pin_proofs=28`, `registered_devices=14`, `cash_shifts=27`, semua prefiks QA sementara (`stores`, `devices`, `employees`, `auth.users`, `cash_shifts`, `rpc_idempotency`) `= 0`. Catatan lama juga memuat `qa_laci_owner_restored=4`; SQL asal angka itu belum ditemukan.

### Pemeriksaan profil QA

Skrip smoke menghitung satu profil Pemilik yang kembali ke toko fixture. Ini subkueri persis dari pemeriksaan cleanup; skrip mengisi `fixture.owner` dan `fixture.store`:

```sql
(SELECT count(*)::int FROM public.profiles WHERE id='${fixture.owner}' AND store_id='${fixture.store}') AS owner_restored
```

Backup lokal sebelum push sudah memuat **4 profil** dengan `store_id` toko
aktif `QA Laci Bersama` yang siap onboarding, dan hanya **1 profil** setelah
ditambah filter `profiles.id = stores.owner_id`. Padanan SQL untuk hitungan
yang dicek pada berkas backup lokal:

```sql
SELECT count(*)::int AS profiles_at_store,
       count(*) FILTER (WHERE p.id = s.owner_id)::int AS owner_at_store
FROM public.profiles p
JOIN public.stores s ON s.id = p.store_id
WHERE s.name = 'QA Laci Bersama' AND s.is_active AND s.onboarding_state = 'ready';
```

Angka 4 dapat muncul dari hitungan seluruh profil toko. Kecocokan ini belum
membuktikan bahwa rekonsiliasi akhir memakai filter itu. Smoke sendiri
mencatat `owner_restored=1` dan nol residu fixture sementara.

### Drift legacy hosted vs fresh

Pasca-push 30 November 2026, Etoong Dev memiliki 43 tabel publik, 221 nama
fungsi unik, dan 222 definisi fungsi karena overload historis
`convert_held_order_to_sale`. Build fresh memiliki 43 tabel publik dan 222 nama
fungsi unik. Objek legacy di luar migration aktif:

- Hanya fresh: `set_store_id_from_profile` (`supabase/archive/legacy_sql/`)
  dan `update_updated_at_column` (`supabase/schema.sql:59–70`).
- Hanya hosted: `set_products_store_id`.

Tabel `products` di hosted tidak memiliki trigger `set_products_updated_at`,
sehingga `updated_at` tidak otomatis berubah saat produk diedit. Dampak ke
aplikasi belum dinilai.
