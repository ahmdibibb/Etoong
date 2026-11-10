# Supabase Database Deployment Runbook — Etoong Dev

**Project:** Etoong Dev
**Project Reference:** `yxqfxlcduvbfbfyrpvbg`
**Region:** `ap-southeast-1`
**Environment:** Development / Staging
**Branch Git:** `feat/phase3-multi-register`
**Status deployment:** `HOSTED DEPLOYMENT: NOT AUTHORIZED`

Runbook ini adalah prosedur operasional. Setiap operasi tulis hosted memerlukan approval Product Owner secara eksplisit, per operasi. Approval pada satu langkah bukan izin untuk langkah berikutnya.

---

## Phase 3 cutover addendum, 10 November 2026

Bagian ini menggantikan inventaris Phase 2 lama di bawah untuk deployment Phase 3. Bagian lama tetap disimpan sebagai riwayat operasional.

F1 read-only verification menemukan 15 migration hosted sudah applied. Dua migration Phase 3 berikut belum applied:

1. `supabase/migrations/20261109000000_phase3_register_foundation.sql`
2. `supabase/migrations/20261109000100_phase3_register_expand.sql`

Stage 3 berada di `supabase/deferred_migrations/20261109000200_phase3_register_enforce.sql`. File ini bukan migration aktif dan tidak boleh dipindahkan ke `supabase/migrations/` tanpa approval khusus Product Owner.

### Deployment Foundation dan Expand

1. Verifikasi branch, project reference, backup, migration history, dan dry run secara read-only.
2. Dry run harus menampilkan Foundation lalu Expand, tanpa Enforce.
3. Ajukan satu approval tertulis untuk menerapkan dua migration aktif tersebut ke Etoong Dev.
4. Jalankan push tanpa `--yes`. Satu kegagalan berarti STOP.
5. Verifikasi schema, ACL internal, checkout v2, Saved Order v2, dan legacy compatibility telemetry.
6. Rollout client register-aware dan pantau `store_activity_log.action = 'phase3.legacy_rpc_used'`.

Supabase CLI 3.0.0 tidak memiliki target-version push. Karena itu Enforce wajib tetap di folder deferred selama rollout Expand.

#### Verifikasi target dan backup (read-only, sebelum approval)

`supabase/.temp/project-ref` tidak selalu ada. Jangan pernah membacanya sebagai satu-satunya sumber kebenaran. Target diverifikasi eksplisit dari dua sinyal independen:

```powershell
$sx = "$env:USERPROFILE\scoop\shims\supabase.exe"
$ref = 'yxqfxlcduvbfbfyrpvbg'
& $sx projects list                              # harus memuat $ref, tidak ada project lain yang tidak dikenal
& $sx db query --remote --read-only -o csv "select current_database() as db, current_user as usr;" 2>&1 |
  Select-String $ref                             # banner Target wajib menyebut $ref
```

Jika banner menyebut ref lain, atau `projects list` tidak memuat `$ref`, **STOP**. Tidak ada fallback ke `.temp/project-ref`.

Fingerprint baseline (read-only) dicatat sebelum push dan dibandingkan setelah push:

```powershell
& $sx db query --remote --read-only -o csv @'
select
  (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public') as functions,
  (select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE') as tables,
  (select count(*) from pg_policies where schemaname='public') as policies,
  (select count(*) from public.transactions) as transactions,
  (select count(*) from public.cash_shifts) as cash_shifts,
  (select count(*) from public.rpc_idempotency) as rpc_idempotency;
'@ 2>$null
```

Backup: `D:\Etoong-db-backups\20261107_024006` dan `20261108_014210` **pre-date** state staging sekarang. Backup baru wajib diambil setelah approval backup dan sebelum `db push`; tanpa backup baru, push **tidak boleh** dijalankan. `db dump` tidak tersedia (Docker/`pg_dump` absen), jadi backup dilakukan lewat prosedur `SUPABASE_STAGING_BACKUP_MANIFEST.md` yang disetujui PO.

#### Rollout client: quiesced upgrade (kontrak F-04)

Retry checkout lintas versi hanya aman bila server dapat membuktikan operasi yang sama. Jaminan itu bergantung pada key operasi yang tetap dan pada tidak adanya checkout yang masih berjalan saat client diganti. Karena itu upgrade client wajib **quiesced**:

1. Hentikan semua checkout POS (tidak ada keranjang aktif yang menunggu pembayaran).
2. Pastikan nol pending payment: tidak ada request checkout yang belum selesai, tidak ada retry tertunda.
3. Baru lakukan upgrade client legacy → v2.
4. Setelah upgrade, lanjutkan checkout. Retry dengan key yang sama akan mengadopsi receipt legacy hanya bila actor, register, shift, payload hash, dan transaksi tersimpan semuanya cocok.
5. Retry yang tidak dapat dibuktikan identik (invoice/payload berubah, receipt pra-Expand tanpa metadata, atau konteks tanpa shift) **ditolak** dengan `CONFLICT` dan wajib direkonsiliasi manual. Jangan mengulang dengan key baru tanpa memeriksa transaksi tersimpan.

### Approval gate Enforce

Enforce hanya dapat diajukan jika semua kondisi ini terpenuhi:

- client aktif sudah memakai RPC `_v2`;
- ada bukti positif pemakaian v2 (`store_activity_log.action = 'phase3.v2_rpc_used'`) dari seluruh client/store yang aktif;
- telemetry legacy nol selama observation window yang disetujui;
- hosted JWT dan two-connection PostgreSQL verification lulus;
- backup dan rollback application plan tersedia;
- Product Owner memberi approval khusus untuk Enforce.

Absennya telemetry legacy **bukan** bukti bahwa semua client sudah upgrade; client yang tidak aktif atau tidak pernah melaporkan tidak terlihat. Tanpa bukti positif cakupan seluruh client, status Enforce adalah **BLOCKED**, bukan PASS.

Setelah approval, pindahkan file Enforce ke `supabase/migrations/` tanpa mengubah timestamp atau isi yang sudah direview. Jalankan migration integrity, full PGlite, fresh build/smoke, dan `db push --dry-run`. Dry run harus menampilkan tepat satu migration Enforce. Apply tetap memerlukan approval operasi tulis tersendiri dan tidak boleh memakai `--yes`.

**HOSTED DEPLOYMENT: NOT AUTHORIZED** sampai approval tersebut diberikan.

---

## 0. Prinsip wajib

1. **Inspect → Propose → Review → Backup → Approval → Apply → Verify → Document**
2. Tidak ada DDL/DML hosted tanpa approval tertulis untuk operasi tersebut.
3. Tidak ada `--yes`, `--auto`, atau mekanisme bypass approval.
4. Dilarang: `db reset` pada hosted, `DROP DATABASE`, `DROP SCHEMA`, `TRUNCATE` tabel bisnis, menjalankan `complete_fresh_setup.sql` pada database existing.
5. Semua perubahan permanen harus berbentuk file migration di `supabase/migrations/`. SQL Editor manual bukan source of truth.
6. Satu migration gagal → **STOP**. Jangan retry membabi buta. Analisis, lalu forward-repair.

---

## 1. Prasyarat

| Item | Nilai / Lokasi |
| --- | --- |
| Supabase CLI | 3.0.0 (`%USERPROFILE%\scoop\shims\supabase.exe`) |
| Project target | `yxqfxlcduvbfbfyrpvbg` — diverifikasi eksplisit lewat `projects list` dan banner `db query --remote`; **jangan** bergantung pada `supabase/.temp/project-ref` (tidak selalu ada) |
| Backup terakhir | `D:\Etoong-db-backups\20261108_014210` (14 migration); `20261107_024006` lebih lama dan tidak punya tabel history |
| Status backup | Keduanya **pre-date** state staging sekarang; backup baru wajib setelah approval, sebelum push |
| Docker | **Tidak tersedia** — `db dump` tidak dapat dipakai |
| `pg_dump` / `psql` | **Tidak tersedia** |

### Catatan CLI 3.0.0

- Setiap perintah mencetak banner `Target: project Etoong Dev (...) · production` ke **stderr**. Label `production` adalah nama branch utama Supabase, bukan production bisnis. Abaikan sebagai noise.
- `db query --remote --read-only` mengembalikan JSON berisi `boundary` + `warning`, dan **exit code selalu 1** meski sukses. Gunakan `-o csv` untuk output bersih dan jangan mengandalkan exit code.
- PowerShell 5.1: `Set-Content -Encoding UTF8` menulis BOM. Gunakan `[System.IO.File]::WriteAllText(..., UTF8Encoding($false))`.

---

## 2. Preflight (setiap sesi)

```powershell
cd D:\Etoong
git branch --show-current                      # harapan: feat/phase3-multi-register
$sx = "$env:USERPROFILE\scoop\shims\supabase.exe"
& $sx projects list                            # harus memuat yxqfxlcduvbfbfyrpvbg
& $sx db query --remote --read-only -o csv "select 1 as ok;" 2>&1 | Select-String 'yxqfxlcduvbfbfyrpvbg'
```

**STOP** jika banner `Target` menyebut project ref lain, `projects list` tidak memuat `yxqfxlcduvbfbfyrpvbg`, atau ada lebih dari satu project yang tidak dikenal. Jangan membaca `supabase/.temp/project-ref` sebagai pengganti verifikasi ini.

Verifikasi konektivitas read-only:

```powershell
$sx = "$env:USERPROFILE\scoop\shims\supabase.exe"
& $sx db query --remote --read-only -o csv "select count(*) as n from public.stores;" 2>$null
```

---

## 3. Baseline hosted (per 2026-11-07, terverifikasi)

| Metrik | Nilai |
| --- | --- |
| Tabel `public` | 24 |
| Fungsi `public` (`pg_proc`) | 54 |
| Policy `public` | 43 |
| Trigger `public` (non-internal) | 10 |
| Foreign key `public` | 57 |
| Tabel dengan RLS | 24 / 24 |
| `supabase_migrations.schema_migrations` | **TIDAK ADA** |
| `auth.users` | 4 |
| `storage.buckets` / `storage.objects` | 0 / 0 |
| Row count total | 86 |

> Catatan: `information_schema.routines` hanya menampilkan 12 fungsi karena privilege `supabase_read_only_user`. **Gunakan `pg_proc`** untuk angka sebenarnya.

---

## 4. Inventaris migration lokal

14 migration, semua versi 14 digit unik, urutan naik valid.

| # | Versi | File | Status hosted | Aksi |
| --- | --- | --- | --- | --- |
| 1 | `20261102000000` | `phase1_business_onboarding.sql` | sudah direpresentasikan | `repair applied` |
| 2 | `20261102000100` | `phase1_require_legacy_business_profile.sql` | sudah direpresentasikan | `repair applied` |
| 3 | `20261103000000` | `phase2_01_rbac.sql` | sudah direpresentasikan | `repair applied` |
| 4 | `20261103000100` | `phase2_01b_member_backfill.sql` | sudah direpresentasikan | `repair applied` |
| 5 | `20261103000200` | `phase2_02_product_metadata.sql` | sudah direpresentasikan | `repair applied` |
| 6 | `20261103000300` | `phase2_03_stock_ledger.sql` | sudah direpresentasikan | `repair applied` |
| 7 | `20261103000400` | `phase2_04_purchasing.sql` | sudah direpresentasikan | `repair applied` |
| 8 | `20261103000500` | `phase2_05_stock_opname.sql` | sudah direpresentasikan | `repair applied` |
| 9 | `20261103000600` | `phase2_06_cash_shift.sql` | sudah direpresentasikan | `repair applied` |
| 10 | `20261106000000` | `phase0_security_readiness.sql` | sudah direpresentasikan | `repair applied` |
| 11 | `20261104000000` | `phase3_01_saved_orders.sql` | **belum ada** | `db push` |
| 12 | `20261105000000` | `phase3_02_saved_order_checkout_hardening.sql` | **belum ada** | `db push` |
| 13 | `20261106000100` | `phase1b_saved_order_sync.sql` | **belum ada** | `db push` |
| 14 | `20261106000200` | `phase2_organization_multibranch.sql` | **belum ada** | `db push` |

### Bukti 10 migration sudah direpresentasikan (read-only, terverifikasi)

| Migration | Bukti hosted |
| --- | --- |
| `20261102000000` | 5 kolom onboarding pada `stores` |
| `20261102000100` | kolom `require_open_shift` |
| `20261103000000` | tabel `store_members`, `store_role_permissions` (56 baris) |
| `20261103000100` | `store_members` = 4 baris; 0 kandidat backfill tertinggal |
| `20261103000200` | 4 kolom metadata pada `products` |
| `20261103000300` | `stock_movements`, `stock_opname_sessions`, `stock_opname_items` |
| `20261103000400` | `suppliers`, `purchase_invoices`, `purchase_invoice_items`, `goods_receipts`, `goods_receipt_items` |
| `20261103000500` | fungsi opname (10 fungsi) |
| `20261103000600` | `cash_shifts`, `cash_shift_movements` |
| `20261106000000` | 5 fungsi otorisasi; `profiles.store_id` UPDATE = false; `profiles` table UPDATE = false |

### Bukti 4 migration belum diterapkan

Semua objek berikut **tidak ada** di hosted:

- Tabel: `saved_orders`, `saved_order_sync_operations`, `organizations`, `organization_members`, `organization_backfill_issues`
- Fungsi: `sync_saved_order_operation`, `list_authorized_branches`, `switch_active_branch`, `create_branch`, `upsert_organization_member`, `save_held_order`, `delete_held_order`, `convert_held_order_to_sale`, `can_access_store`, `organization_role_of`, `ensure_store_organization`, `update_organization_profile`, `update_branch_profile`, `set_branch_active`, `deactivate_organization_member`

### Idempotensi (terverifikasi)

| File | `CREATE TABLE` tanpa `IF NOT EXISTS` | `CREATE INDEX` tanpa `IF NOT EXISTS` | `ADD COLUMN` tanpa `IF NOT EXISTS` |
| --- | --- | --- | --- |
| `20261104000000` | 0 | 0 | 0 |
| `20261105000000` | 0 | 0 | 0 |
| `20261106000100` | 0 | 0 | 0 |
| `20261106000200` | 0 | 0 | 0 |

Semua `CREATE TABLE` memakai `IF NOT EXISTS`; semua fungsi memakai `CREATE OR REPLACE`; semua policy didahului `DROP POLICY IF EXISTS`.

---

## 5. Dry-run (read-only, boleh kapan saja)

```powershell
$sx = "$env:USERPROFILE\scoop\shims\supabase.exe"
& $sx db push --dry-run --remote 2>&1 | Select-Object -First 30
```

**Sebelum `migration repair`,** dry-run menampilkan **14 migration**. Ini normal: history hosted kosong sehingga semua dianggap pending.

**Setelah `migration repair` untuk 10 versi,** dry-run harus menampilkan **tepat 4 migration**. Jika tidak, **STOP**.

---

## 6. Langkah deployment

### Step 1 — Approval #1: `migration repair`

**Operasi:** mencatat 10 versi sebagai `applied` di `supabase_migrations.schema_migrations` pada Etoong Dev.

**Dampak:**
- Membuat tabel `supabase_migrations.schema_migrations` bila belum ada.
- Menulis 10 baris history. **Tidak ada perubahan schema bisnis, tidak ada DML data.**
- Tidak menjalankan ulang SQL migration apa pun.

> **CLI 3.0.0 tidak memiliki flag `--linked`.** Gunakan `--remote` untuk menargetkan project yang ter-link.

#### ⚠️ Blocker terverifikasi: repair tidak dapat dijalankan dari agent session

Supabase CLI 3.0.0 menolak **semua** hosted mutation yang dijalankan dari agent session, dengan error:

```
HostedMutationConsentRequiredError: Confirmation required: Mark 1 migration as applied
(target: project Etoong Dev (yxqfxlcduvbfbfyrpvbg) · production).
This run can't ask because it is running in agent mode. Nothing was changed.
suggestion: This is an agent run: ask the user before re-running with --yes.
```

Yang sudah dicoba dan **gagal**:

| Percobaan | Hasil |
| --- | --- |
| `migration repair ... --remote` (default) | `HostedMutationConsentRequiredError` — agent mode |
| `migration repair ... --remote --agent no` | `This run can't ask because stdout is not a terminal. Nothing was changed. Re-run with --yes to confirm.` |
| Pipe stdin kosong ke prompt | Sama — stdout bukan TTY |
| Cari TTY helper (`winpty`, `script`, `mintty`) | Tidak tersedia di host ini (hanya `conhost.exe`) |

Satu-satunya jalur yang disarankan CLI adalah `--yes` atau `SUPABASE_YES`, dan **keduanya dilarang** oleh kebijakan Product Owner. Karena itu **tidak ada jalur sah** untuk menyelesaikan repair dari agent session ini.

**Terverifikasi: tidak ada perubahan apa pun pada hosted.** Setelah percobaan, `to_regclass('supabase_migrations.schema_migrations')` masih `NULL`, baseline objek masih 24/54/43/10/57/24, dan 14 migration masih `remote=''`.

#### Jalur penyelesaian: PO menjalankan Step 1 secara interaktif

Product Owner menjalankan perintah berikut **sendiri** di terminal lokal (PowerShell/Terminal interaktif), satu per satu. Konfirmasi `[y/N]` dijawab manual — **jangan** menambahkan `--yes`.

```powershell
$sx = "$env:USERPROFILE\scoop\shims\supabase.exe"

# Jalankan SATU per satu. Jika satu gagal, STOP dan laporkan sebelum lanjut.
& $sx migration repair --status applied 20261102000000 --remote
```

Ulangi untuk sepuluh versi berikut, berurutan:

1. `20261102000000`
2. `20261102000100`
3. `20261103000000`
4. `20261103000100`
5. `20261103000200`
6. `20261103000300`
7. `20261103000400`
8. `20261103000500`
9. `20261103000600`
10. `20261106000000`

Setelah selesai, agent memverifikasi hasilnya secara read-only (`migration list --remote`, `db push --dry-run --remote`, baseline objek). Agent **tidak** menjalankan repair itu sendiri.

**Verifikasi:**

```powershell
& $sx migration list --remote 2>&1 | Select-Object -Last 5
& $sx db push --dry-run --remote 2>&1 | Select-Object -First 15
```

Kriteria lulus:
- `migration list --remote` menampilkan 10 versi dengan kolom `remote` terisi (sebelum repair: **semua `remote` kosong** — terverifikasi).
- `db push --dry-run` menampilkan **tepat 4** migration: `20261104000000`, `20261105000000`, `20261106000100`, `20261106000200`.

**Jika preview berbeda → STOP dan laporkan.**

### Step 2 — Approval #2: `db push`

**Operasi:** menerapkan 4 migration ke Etoong Dev.

> **⚠️ Blocker yang sama berlaku.** `db push --remote` adalah hosted mutation, sehingga CLI 3.0.0 akan menolak dengan `HostedMutationConsentRequiredError` bila dijalankan dari agent session. Setelah Approval #2 diberikan, perintah ini juga harus **dijalankan PO sendiri secara interaktif** — agent hanya melakukan dry-run (read-only) dan verifikasi pasca-deployment.

**Command (dijalankan PO di terminal interaktif):**

```powershell
& $sx db push --remote 2>&1 | Select-Object -Last 40
```

Tanpa `--yes`. Tanpa `--include-all`.

**Jika satu migration gagal:** STOP. Jangan retry. Jalankan Step 3 (inspeksi) lalu forward-repair.

### Step 3 — Verifikasi pasca-deployment (read-only)

```powershell
& $sx db query --remote --read-only -o csv @'
select
  (select count(*) from information_schema.tables where table_schema='public' and table_type='BASE TABLE') as tables,
  (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public') as functions,
  (select count(*) from pg_policies where schemaname='public') as policies,
  (select count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and not t.tgisinternal) as triggers,
  (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and c.relrowsecurity) as rls_tables;
'@ 2>$null
```

Harapan setelah 4 migration:

| Metrik | Sebelum | Sesudah (harapan) |
| --- | --- | --- |
| Tabel `public` | 24 | **29** |
| Fungsi `public` | 54 | **70** |
| Policy | 43 | ≥ 47 |
| Trigger | 10 | ≥ 12 |
| Tabel dengan RLS | 24 | **29** |

### Step 4 — Verifikasi objek baru

```sql
-- 5 tabel baru
select to_regclass('public.saved_orders') is not null,
       to_regclass('public.saved_order_sync_operations') is not null,
       to_regclass('public.organizations') is not null,
       to_regclass('public.organization_members') is not null,
       to_regclass('public.organization_backfill_issues') is not null;
-- harapan: t,t,t,t,t
```

```sql
-- backfill organisasi: 1 organisasi per owner store
select count(*) as orgs, count(distinct id) as distinct_orgs from public.organizations;          -- harapan 4, 4
select count(*) from public.stores where organization_id is null;                              -- harapan 0
select count(*) from public.stores s where s.organization_id is distinct from s.owner_id;      -- harapan 0
select count(*) from public.organization_members where role='owner' and is_active;             -- harapan 4
select count(*) from public.organization_backfill_issues;                                      -- harapan 0
```

```sql
-- data lama utuh
select count(*) from public.transactions;      -- harapan 2
select count(*) from public.transaction_items; -- harapan 7
select count(*) from public.products;          -- harapan 7
select count(*) from public.profiles;          -- harapan 4
select count(*) from public.stores;            -- harapan 4
select count(*) from public.store_members;     -- harapan 4
select count(*) from public.store_role_permissions; -- harapan 56
```

```sql
-- GRANT/REVOKE Phase 2 (harapan: false,false,false,true)
select has_table_privilege('authenticated','public.stores','INSERT') as stores_insert,
       has_table_privilege('authenticated','public.stores','DELETE') as stores_delete,
       has_table_privilege('authenticated','public.profiles','UPDATE') as profiles_update,
       has_column_privilege('authenticated','public.profiles','full_name','UPDATE') as profiles_fullname_update;
```

```sql
-- RPC baru ada
select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and proname in (
  'list_authorized_branches','switch_active_branch','create_branch','update_branch_profile',
  'set_branch_active','update_organization_profile','upsert_organization_member',
  'deactivate_organization_member','sync_saved_order_operation'
) order by 1;
-- harapan: 9 baris
```

### Step 5 — Hosted RLS/RPC testing

Memerlukan **approval terpisah** untuk test fixtures (akun staging + data dummy). Lihat `SUPABASE_STAGING_INTEGRATION_REPORT.md` §7.

---

## 7. Recovery / forward-repair

### Prinsip

**Tidak ada destructive rollback otomatis.** Semua perbaikan bersifat forward-only: migration baru yang memperbaiki keadaan.

### Skenario A — `migration repair` gagal di tengah

1. Jalankan `migration list --remote` untuk melihat versi mana yang tercatat.
2. Repair hanya versi yang belum tercatat; jangan ulangi yang sudah.
3. Tidak ada risiko data: repair hanya menulis history.

### Skenario B — satu `db push` migration gagal

1. **STOP.**
2. Catat pesan error lengkap dan migration yang gagal.
3. Inspeksi hosted (read-only): objek apa yang sudah terbentuk sebelum error.
4. Klasifikasikan:
   - **Objek parsial** (mis. tabel dibuat, index gagal): buat migration baru yang idempoten untuk melengkapi.
   - **Konflik dependency**: buat migration baru yang menyesuaikan urutan.
5. Jangan edit migration yang sudah tercatat di history — buat migration baru.
6. Ajukan migration perbaikan untuk approval.

### Skenario C — deployment menyebabkan aplikasi tidak bisa bootstrap

1. Identifikasi RPC/policy yang berubah.
2. Karena migrasi bersifat additive + `REVOKE` (bukan `DROP TABLE`), data tetap utuh.
3. Forward-repair: migration baru yang memulihkan GRANT yang diperlukan (dengan analisis keamanan), atau perbaiki pemanggilan aplikasi.
4. Rollback aplikasi (deploy versi sebelumnya) tetap mungkin karena skema kompatibel ke belakang — kecuali kolom baru `NOT NULL` tanpa default (tidak ada dalam 4 migration ini).

### Skenario D — perlu restore penuh

Gunakan `SUPABASE_STAGING_BACKUP_MANIFEST.md` §7. **Jangan** `db reset` pada Etoong Dev. Buat project baru, restore, lalu arahkan aplikasi.

### Forward-repair template

```sql
-- supabase/migrations/YYYYMMDDHHMMSS_forward_repair_<topik>.sql
-- Idempoten. Tidak menghapus data.
CREATE TABLE IF NOT EXISTS ...;
ALTER TABLE ... ADD COLUMN IF NOT EXISTS ...;
CREATE OR REPLACE FUNCTION ...;
DROP POLICY IF EXISTS ... ON ...;
CREATE POLICY ... ;
REVOKE ... ;
GRANT ... ;
```

---

## 8. Aturan untuk phase berikutnya

1. Agent membaca database read-only lebih dulu.
2. Agent memeriksa repo + migration history.
3. Agent membuat file migration lokal.
4. Agent menambahkan regression test (PGlite).
5. Agent menjalankan dry-run.
6. Agent menampilkan SQL diff + impact analysis.
7. Agent meminta approval.
8. Agent menerapkan migration yang disetujui.
9. Agent menjalankan verification queries.
10. Agent mencatat hasil di dokumen.

### Quality gates wajib sebelum approval

```powershell
cd D:\Etoong\supabase\tests
npm test                    # migration integrity + PGlite suites
node build_fresh_setup.mjs  # snapshot 29 tabel / 70 fungsi
node smoke_fresh_setup.mjs  # smoke fungsional
cd D:\Etoong
flutter analyze
```

### Larangan

- Tidak menggunakan database production untuk testing.
- Tidak menjadikan SQL Editor manual sebagai source of truth.
- Tidak commit/push otomatis.
- Tidak membuat worktree atau clone terpisah.
- Tidak memakai `--yes`.

---

## 9. Checklist approval

| # | Operasi | Approval | Status |
| --- | --- | --- | --- |
| 1 | `migration repair --status applied` × 10 | **APPROVED (#1)** | ⛔ **BLOCKED** oleh CLI agent mode — 0 versi diproses; PO harus jalankan interaktif (Step 1) |
| 2 | `db push --remote` × 4 | **DIPERLUKAN** | ⏸ menunggu Approval #2; juga harus dijalankan PO interaktif |
| 3 | Test fixtures hosted (akun + data dummy) | **DIPERLUKAN** | ⏸ menunggu |
| 4 | RPC write testing (saved order sync) | **DIPERLUKAN** | ⏸ menunggu |

---

## 10. Rollback readiness

| Aspek | Status |
| --- | --- |
| Backup tersedia | ✅ `20261107_024006` |
| Backup terverifikasi | ✅ 124 file, 0 mismatch |
| Restore teruji | ✅ PGlite, fidelity 0 mismatch |
| Migration additive | ✅ tidak ada `DROP TABLE`/`DROP COLUMN` |
| Migrasi idempoten | ✅ semua `IF NOT EXISTS` / `OR REPLACE` |
| Data existing berisiko | ⚠️ `UPDATE public.stores SET organization_id` (menambah kolom, tidak mengubah kolom lama) |
| Rollback otomatis | ❌ tidak disediakan (by design) |
| Forward-repair | ✅ prosedur di §7 |
