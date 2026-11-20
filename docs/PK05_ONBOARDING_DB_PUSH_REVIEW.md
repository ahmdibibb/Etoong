# PK-05: Catatan Fase A dan Rencana Fase B

**Status:** revisi Fase A diterima PO. **Fase B dieksekusi** ke `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`) pada 20 November 2026: Gate 0–3 lulus, `db push` menerapkan satu migration, verifikasi pasca-push lulus, smoke tulis **18/18**, cleanup penuh. Bukti di bagian 4–12. Tidak ada commit/push git.

Dokumen ini menggantikan judul "DB push review" untuk sementara: isinya bukti Fase A dan daftar periksa yang harus dilengkapi sebelum push, bukan bukti push.

## 1. Yang dibuat migration `20261122000000_phase2_18_business_types.sql`

| Objek | Isi |
|---|---|
| `business_group_templates` | Kuliner (`food_beverage`), Retail (`retail`), Jasa (`service`), Lainnya (`other`) |
| `business_types` | 21 kode dengan label, kelompok, dan urutan persis [Lampiran D](PRODUCT_BLUEPRINT.md#lampiran-d-jenis-usaha-dan-template-dikunci-pk-05-d-06); unik `(group_code, sort_order)`, FK ke kelompok |
| `business_template_product_categories` | 7 baris |
| `business_template_expense_categories` | 20 baris |
| `stores.province`, `stores.city` | `TEXT NULL` + `CHECK` panjang maksimal 100 |
| `stores_business_type_check` | `DROP`, diganti `stores_business_type_fkey` |
| `trg_seed_product_categories` | `DROP` + `COMMENT` pada fungsinya |
| `trg_cleanup_stale_signup` | `BEFORE DELETE` di `auth.users`; membersihkan bootstrap kandidat akun kosong dalam transaksi penghapusan, tanpa mengubah FK |
| Fungsi | `canonical_business_type_code`, `legacy_business_type_code`, `assert_business_owner`, `list_business_types`, `get_store_setup_defaults`, `apply_business_template`, `save_business_info`, `save_initial_settings`, `list_stale_unverified_accounts` |
| Fungsi diganti | `save_business_type`, `save_business_profile`, `create_branch`, `update_branch_profile`, `list_authorized_branches`, `get_business_onboarding` |

Semua RPC baru `SECURITY DEFINER` dengan `REVOKE ALL` dari `PUBLIC` dan `anon`; hanya `list_stale_unverified_accounts` yang diberikan ke `service_role`.

Laporan Fase A sebelumnya tidak mencatat bahwa delapan kode seed berbeda dari Lampiran D. Revisi memperbaiki seed dan menambahkan uji yang membaca Lampiran D langsung, karena hitungan 21 baris saja tidak mendeteksi perbedaan itu. Lampiran D tidak diubah.

## 2. Dampak ke database hosted bila Fase B disetujui

| Hal | Perkiraan dampak |
|---|---|
| Pemetaan 5 kode lama di `stores` | `culinary_cafe` → `fnb_cafe`, `minimarket` → `retail_grocery`, `retail_store` → `retail_other`, `services` → `service_other`, `other` → `other`. Cabang `retail_grocery` diperiksa sebelum pola `retail\_%` supaya tidak salah petakan |
| Kategori produk lama | 24 baris tidak disentuh. Trigger seed berhenti, jadi organisasi baru tidak mendapat 3 kategori saat signUp |
| Kategori pengeluaran | Tidak ada backfill; tombol "Terapkan template" di Profil Toko menambah milik toko satu per satu |
| Nama organisasi | `save_business_info` menolak `23514` setelah `ready`, sebelum perubahan data atau template |
| Penghapusan akun | Migration tidak menghapus akun. Fase B hanya mode kering; penghapusan riil melalui Auth Admin API memerlukan approval terpisah |

## 3. Daftar periksa Fase B (sudah dijalankan)

1. **Gate 1 (read-only, setelah approval):** backup hosted dengan `catalog/relacl_before.csv`. Cek `pg_trigger` untuk `log_store_settings_change` pada `public.stores`: harus tepat satu baris, `tgisinternal = false` dan `tgenabled = 'O'` (aktif normal, mode yang dipulihkan migration). Catat pemilik tabel (`pg_class.relowner`) dan pastikan role efektif yang menjalankan migration punya hak pemilik (`pg_has_role(current_user, relowner, 'USAGE')`, atau superuser). Trigger non-internal dapat di-`DISABLE` oleh pemilik tabel; grant DML saja tidak cukup. Jangan menjalankan `DISABLE` saat Gate 1. Cek juga hak `TRIGGER` pada `auth.users` untuk pemasangan `trg_cleanup_stale_signup`. Hentikan gate bila salah satu prasyarat gagal.
2. `db push --dry-run --remote` harus menyebut tepat satu migration, `20261122000000`.
3. Approval tertulis terpisah untuk `push`, lalu untuk smoke tulis.
4. Post-push read-only: cocokkan katalog dengan Lampiran D, `stores.business_type` tanpa nilai di luar 21 kode, CHECK lama hilang, FK ada, `trg_seed_product_categories` tidak ada, `log_store_settings_change` dan `trg_cleanup_stale_signup` aktif, `has_function_privilege('anon', …)` = false untuk semua RPC baru.
5. Smoke tulis dengan akun uji baru: `save_business_info` (Kuliner) menghasilkan 3 kategori produk dan 6 kategori pengeluaran, pemanggilan kedua sebelum `ready` menambah 0; setelah `ready`, `save_business_info` dan `save_initial_settings` menolak `23514`; `apply_business_template` idempoten.
6. Konkurensi dua `save_business_info` paralel memakai klien `pg`. PGlite hanya dapat membuktikan urutan serial dan `SAVEPOINT`, bukan konkurensi nyata.
7. Setelah smoke: row count dibandingkan dengan backup, akun dan data uji dicatat.

## 4. Risiko yang belum tertutup

- Konkurensi nyata belum diuji; penguncian `SELECT … FOR UPDATE` baru terbukti secara logika.
- `stores.province` dan `city` belum punya jalur ubah setelah onboarding.
- Aset wilayah statis: perubahan wilayah tidak ikut sampai aset diperbarui.
- Tidak ada uji perangkat, `UAT passed`, atau `production ready`.

Hasil gate lokal dan daftar uji yang berubah ada di [QUALITY.md](QUALITY.md#pk-05-fase-a-lokal-20-november-2026).

## 4. Gate 0 — lokal (20 November 2026)

| Pemeriksaan | Perintah | Hasil |
|---|---|---|
| SHA-256 migration | `certutil -hashfile supabase\migrations\20261122000000_phase2_18_business_types.sql SHA256` | `5367935d76241bc316a646cd323b772774d51c532d867f89c9a411462cc8cbb8` — **cocok** dengan nilai yang disetujui |
| Pohon kerja | `git status --short` | kosong; branch `master`; HEAD `2f45e00` |
| CLI | `supabase --version` | `3.0.0`. Update tidak dijalankan (dilarang) |
| Target | isi `supabase\.temp\project-ref` | `yxqfxlcduvbfbfyrpvbg` |

Gate lokal lengkap (`flutter analyze`, `flutter test`, `test:pglite`, `test:functions`, `build:fresh`, `smoke:fresh`, `git diff --check`) adalah bukti Fase A di `QUALITY.md`; **tidak dijalankan ulang** pada Fase B. Tidak ada perubahan kode setelah Fase A, sehingga hash migration menjadi satu-satunya gate lokal Fase B yang diminta.

## 5. Gate 1 — read-only hosted sebelum push

Semua perintah `supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o csv "<SQL>"`.

| Pemeriksaan | Hasil |
|---|---|
| Migration history | `30`, `first=20261102000000`, `latest=20261121000000` |
| Tabel publik | `38` |
| Fungsi publik | `183` |
| Trigger `log_store_settings_change` di `public.stores` | tepat satu baris: `tgisinternal=false`, `tgenabled=O`, fungsi `log_store_settings_change`, owner `postgres` |
| Hak role migrasi | `stores_owner=postgres`, `pg_has_role('postgres', relowner, 'USAGE')=true`, `has_table_privilege('postgres','public.stores','TRIGGER')=true`, `has_table_privilege('postgres','auth.users','TRIGGER')=true` |
| Role | `postgres rolsuper=false rolbypassrls=true`; `auth.users` owner `supabase_auth_admin` |
| `stores.business_type` | `<NULL>` **16**, `culinary_cafe` **1**, `minimarket` **1**, `other` **1**. Tidak ada nilai lain |
| Shift terbuka | **1**: `2c969903-a908-4b96-8c1b-74476905354c`, store `58c3489d-7f9e-4884-8088-0956beddb8ce`, `opened_by` `b375ca09-6520-405a-9a6b-0485738b6e29`, `2026-11-15 11:11:01.758797+00` |

Catatan: koneksi `db query --read-only` memakai `supabase_read_only_user`, sehingga kolom `current_is_owner` bernilai `false` pada baris trigger. Itu bukan role migrasi. Role migrasi `postgres` adalah pemilik `stores` dan memiliki hak `TRIGGER` pada `stores` maupun `auth.users`, jadi prasyarat `DISABLE` terpenuhi. Tidak ada `DISABLE` yang dijalankan.

## 6. Gate 2 — backup pra-push

Perintah: `powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1`.

| Item | Nilai |
|---|---|
| Path | `D:\Etoong-db-backups\20261120_205702_pra_pk05` (dibuat sebagai `20261120_205702`, lalu direname) |
| Berkas | **282** terdaftar di manifest; **286** berkas total di direktori (4 berkas metadata tidak masuk checksum) |
| Validasi skrip | encoding **0 masalah**, row count **0 masalah**, JSON **0 masalah** |
| Verifikasi checksum | **282** diperiksa, **0 salah**, **0 hilang** |
| `catalog/relacl_before.csv` | **68 baris** |
| `migration_history.csv` | **31 baris** (header + 30 versi) |
| `catalog/row_counts_exact.csv` | **39 baris** (header + 38 tabel) |

Row count baseline (38 tabel): `organizations=19`, `stores=19`, `profiles=27`, `product_categories=24`, `products=8`, `transactions=4`, `transaction_items=9`, `cash_shifts=2`, `cash_shift_movements=1`, `daily_expenses=1`, `stock_opname_sessions=1`, `organization_members=5`, `registers=5`, `rpc_idempotency=7`, `store_activity_log=11`, `store_members=7`, `store_role_permissions=76`, `financial_ledger_entries=106`, `pin_proofs=9`, `user_pins=6`, sisanya `0`.

## 7. Gate 3 — dry-run

```text
DRY RUN: migrations will *not* be pushed to the database.
Would push these migrations:
 • 20261122000000_phase2_18_business_types.sql
{"upToDate":false,"dryRun":true,"migrations":["20261122000000_phase2_18_business_types.sql"],"seeds":[],"roles":[],"message":"Finished supabase db push.","target":{"kind":"linked","project_ref":"yxqfxlcduvbfbfyrpvbg","project_name":"Etoong Dev","environment":"production"}}
```

Tepat satu migration; `seeds: []`, `roles: []`.

## 8. Push

Perintah: `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes`.

```text
Confirmed by --yes: Apply 1 migration on project Etoong Dev (yxqfxlcduvbfbfyrpvbg) · production
Applying migration 20261122000000_phase2_18_business_types.sql...
{"upToDate":false,"dryRun":false,"migrations":["20261122000000_phase2_18_business_types.sql"],"seeds":[],"roles":[],"message":"Finished supabase db push.", ...}
```

Tidak ada error SQL. Exit code shell `1` hanya karena banner CLI di stderr, sama seperti pada probe dan dry-run.

**Deploy Edge Function:** tidak dijalankan. Fungsi yang ditambahkan migration adalah RPC database (`pg_proc`), bukan Edge Function. Isi `supabase/functions/` (employee/device login) tidak berubah dalam revisi Fase A.

## 9. Verifikasi pasca-push (read-only)

| Pemeriksaan | Hasil |
|---|---|
| History | `31`, `latest=20261122000000`, `newer_than_target=0`, tidak ada duplikat versi |
| Tabel / fungsi | `42` / `193` |
| Grant 4 tabel baru | `business_group_templates`, `business_types`, `business_template_product_categories`, `business_template_expense_categories`: `SELECT/INSERT/UPDATE/DELETE` untuk `anon` dan `authenticated` **semuanya false** |
| Kolom `stores` | `province`, `city`, `business_type` bertipe `text`, nullable; `has_column_privilege(..., 'UPDATE')` untuk `anon` dan `authenticated` **false** pada ketiganya |
| `has_function_privilege('anon', …)` | **false** untuk ke-16 fungsi PK-05. `service_role` hanya true untuk `list_stale_unverified_accounts` |
| Seed | grup **4**, jenis usaha **21**, template produk **7**, template pengeluaran **20** |
| `stores.business_type` | `<NULL>` **16**, `fnb_cafe` **1**, `other` **1**, `retail_grocery` **1**; baris di luar `business_types` **0** |
| Constraint | `stores_business_type_check` **tidak ada**; `stores_business_type_fkey` ada (`ON UPDATE RESTRICT ON DELETE RESTRICT`) |
| Trigger | `trg_seed_product_categories` **tidak ada**; `log_store_settings_change` (`stores`, `O`) dan `trg_cleanup_stale_signup` (`auth.users`, `O`) aktif |
| `catalog/relacl_after.csv` | **72 baris** (68 sebelum + 4 tabel baru), diambil setelah push |

Status `31/31` juga terbaca dari `migration_history.csv` backup (30 sebelum) dan query pasca-push (31 sesudah); tidak ada mismatch yang dilaporkan CLI.

### Pemetaan data lama

Sumber nilai pra-push dari `data/stores.jsonl` backup; nilai sesudah dari query hosted:

| Toko | Sebelum | Sesudah | Proyeksi `legacy_business_type_code` |
|---|---|---|---|
| `bob's cafe` | `culinary_cafe` | `fnb_cafe` | `culinary_cafe` |
| `Bengkel Yanto` | `minimarket` | `retail_grocery` | `minimarket` |
| `retail yahaha` | `other` | `other` | `other` |

Eksekusi langsung `legacy_business_type_code` dari `db query --read-only` ditolak `42501` karena fungsi sengaja dibatasi untuk owner (`anon`, `authenticated`, `service_role` semua false) dan `--read-only` melarang `SET ROLE`. Pembuktian di hosted memakai `pg_get_functiondef`: cabang `retail_grocery → minimarket` mendahului pola `retail\_%`, dan `fnb\_% → culinary_cafe`. Eksekusi riil fungsi ini sudah dibuktikan oleh test PGlite Fase A. Ini dicatat sebagai keterbatasan pembuktian, bukan kegagalan.

## 10. Smoke tulis

Script baru: `supabase/tests/hosted_pk05_smoke_test.mjs`, dijalankan dengan `APPROVE_SMOKE_TULIS=1 node supabase\tests\hosted_pk05_smoke_test.mjs`. Akun uji dibuat lewat Auth Admin API (`email_confirm=true`) sehingga trigger `on_auth_user_created` membuat bootstrap asli; JWT diperoleh lewat `/auth/v1/token`.

**Percobaan pertama: 8/18.** Semua panggilan RPC gagal dengan `PGRST102` karena body dikirim sebagai array posisional; PostgREST mensyaratkan objek bernama parameter. Cleanup percobaan ini tetap berjalan dan terverifikasi `0` baris sisa. Script diperbaiki memakai `{ p_owner_name: … }`, dan set template Retail dikoreksi ke `1` produk + `5` pengeluaran sesuai tabel referensi hosted.

**Percobaan kedua: 18/18 lulus:**

| # | Skenario | Bukti |
|---|---|---|
| 1 | signUp → bootstrap | store `f9fa04c8-…`, `onboarding_state=needs_business_type`, profil ada |
| 2 | signIn | JWT dengan `sub` = uid fixture |
| 3 | `save_business_info` Kuliner | `product_categories=3`, `expense_categories=6`, `business_type=fnb_cafe`, state `needs_initial_sync` |
| 4 | `save_business_info` kedua sebelum `ready` | `product=3`, `expense=6` (0 tambahan) |
| 5 | `apply_business_template` dua kali | `product=3`, `expense=6` (idempoten) |
| 6 | Kode usaha tak dikenal | ditolak `400 / 22023` |
| 7 | `save_initial_settings` | `inventory=true`, `tax=false` |
| 8 | `complete_business_onboarding` | state `ready`, `onboarding_completed_at` terisi |
| 9 | `save_business_info` setelah `ready` | ditolak `400 / 23514`, data tidak berubah |
| 10 | `save_initial_settings` setelah `ready` | ditolak `400 / 23514` |
| 11 | `anon` | ditolak `401 / 42501` |
| 12 | non-Owner | ditolak `403 / 42501` |
| 13 | Konkurensi dua `save_business_info` paralel | dua `200`, `product=1`, `expense=5` (Retail; tanpa duplikasi) |
| 14 | Fixture akun tak terverifikasi | user `1821f8e8-…` dibuat |
| 15 | `list_stale_unverified_accounts` oleh `anon` | ditolak `401 / 42501` |
| 16 | `list_stale_unverified_accounts` oleh `authenticated` | ditolak `403 / 42501` |
| 17 | `list_stale_unverified_accounts` oleh `service_role`, `p_min_age_days=0` | `200`, `rows=0`, jumlah akun tidak berubah selama pemanggilan; fixture stale masih ada, definisi fungsi tanpa `DELETE` |
| 18 | Cleanup | sisa fixture `0` pada semua tabel yang diperiksa |

**Daftar persis sisa fixture setelah cleanup (query pasca-smoke):** `auth.users=0`, `stores=0`, `profiles=0`, `organizations=0`, `product_categories=0`, `expense_categories=0`, `store_members=0`, `registers=0`. Query terpisah `email like 'qa_pk05_%@etoong.test'` juga menghasilkan `0` untuk kedua percobaan.

Query hosted independen setelah cleanup mencatat **27 akun** di `auth.users`, sama dengan baseline. Angka `31` pada log smoke adalah hitungan ketika akun fixture masih ada, bukan jumlah setelah cleanup. Nol pada daftar di atas adalah jumlah **sisa fixture**, bukan jumlah seluruh akun.

## 11. Keadaan akhir

| Pemeriksaan | Hasil |
|---|---|
| History | `31`, latest `20261122000000` |
| Row count 38 tabel lama | **semuanya sama persis dengan baseline** Gate 2 |
| Tabel baru | `business_group_templates=4`, `business_types=21`, `business_template_product_categories=7`, `business_template_expense_categories=20` |
| `stores.business_type` | `<NULL>=16`, `fnb_cafe=1`, `other=1`, `retail_grocery=1` (tidak berubah setelah smoke) |
| Shift terbuka | `2c969903-a908-4b96-8c1b-74476905354c` masih `open`, store/register/pengguna/opened_at identik dengan Gate 1 |
| Fixture PK-05 | `0` baris |

## 12. Yang tidak dijalankan dan batasan

- Tidak ada `supabase db reset`, `migration repair`, update CLI, edit migration ter-push, cleanup script `--apply`, penutupan shift `2c969903-…`, atau regresi pk02/enforce/v2.
- Tidak ada commit atau push git. `.exvisit/` tidak di-stage.
- Uji perangkat nyata, `UAT passed`, dan status `production ready` tidak diklaim; tidak termasuk lingkup paket ini.
- Eksekusi hosted langsung atas `legacy_business_type_code` tidak mungkin dengan role read-only (lihat bagian 9); dibuktikan lewat definisi fungsi di hosted dan test PGlite.
- Konkurensi dibuktikan lewat dua permintaan HTTP paralel di hosted, bukan dua koneksi `pg` langsung seperti yang direncanakan di bagian 3 butir 6; hasilnya tetap menunjukkan tidak ada duplikasi kategori.
- `relacl_after` tidak diambil sebelum push; hanya tersedia setelah push sesuai syarat.
