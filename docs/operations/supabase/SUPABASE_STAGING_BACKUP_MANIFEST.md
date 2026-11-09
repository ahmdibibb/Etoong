# Supabase Staging — Backup Manifest

**Project:** Etoong Dev
**Project Reference:** `yxqfxlcduvbfbfyrpvbg`
**Region:** `ap-southeast-1`
**Environment:** Development / Staging (branch utama project)
**Backup dibuat:** 2026-11-07 02:40:06 lokal (2026-11-06T19:40:56Z)
**Status backup:** `BACKUP CREATED` + `BACKUP FILE VERIFIED` + `RESTORE VERIFIED`

Dokumen ini tidak memuat isi dump, credential, password hash, token, atau data pribadi massal.

---

## 1. Lokasi backup

```
D:\Etoong-db-backups\20261107_024006\
```

Di luar repository `D:\Etoong`. Tidak ada file dump di dalam Git working tree.

### Struktur

| Path | Isi |
| --- | --- |
| `schema/` | 87 file DDL deklaratif (tables, functions, policies, grants, FK, index, trigger) |
| `data/` | 24 file JSONL (satu objek JSON per baris per tabel) |
| `catalog/` | 12 file CSV katalog objek (fungsi, policy, grant, constraint, index, trigger, RLS, kolom, role, row count eksak) |
| `migration_history.csv` | Status riwayat migration (`NO_HISTORY_TABLE`) |
| `manifest.json` | Manifest lengkap + daftar file + SHA-256 |
| `checksums.sha256` | Checksum format `sha256sum` |
| `backup.log` | Log eksekusi + hasil validasi internal |
| `schema_export.log` | Log ekspor schema dari CLI |

**Total:** 124 file terdaftar di manifest, 253.8 KB (259.729 byte).

---

## 2. Metode backup

`supabase db dump` **tidak dapat digunakan** pada host ini:

```
{"error":{"code":"DockerRunError","message":"docker: command not found (podman also not found)"}}
```

`docker`, `pg_dump`, dan `psql` tidak terpasang; pemasangan software sistem tidak dilakukan karena memerlukan approval terpisah.

Backup dibuat dengan dua jalur resmi Supabase CLI yang **tidak membutuhkan Docker**:

1. **Schema (DDL):**
   ```
   supabase db schema declarative generate --remote=yxqfxlcduvbfbfyrpvbg \
     --schema public,auth --output-dir <backup>/schema
   ```
2. **Data (JSONL):**
   ```
   supabase db query --remote --read-only -o csv \
     "select to_jsonb(t)::text as line from public.<table> t;"
   ```

Seluruh query berjalan dengan `--read-only` di bawah role `supabase_read_only_user`. Tidak ada DDL/DML.

Skrip: `supabase/scripts/backup_staging.ps1`

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1
```

### Mengapa JSONL, bukan CSV

Percobaan awal memakai `db query -o csv`. Ditemukan dua cacat yang membuat CSV **tidak dapat dipulihkan**:

1. Kolom `jsonb` ditulis dengan representasi driver Go (`map[cashier_id:... ]`) — bukan JSON valid.
2. Kolom `boolean`/`numeric` dikirim sebagai string sehingga `INSERT` gagal (`Invalid input for boolean type`).

`to_jsonb(t)::text` menghasilkan JSON kanonik yang dipulihkan lossless via `jsonb_populate_record()`. Format akhir: **JSONL UTF-8 tanpa BOM**.

---

## 3. Verifikasi checksum

```
$ cd D:\Etoong-db-backups\20261107_024006
$ sha256sum -c checksums.sha256
```

Hasil verifikasi ulang: **124 file diperiksa, 0 mismatch, 0 file `.stderr` tersisa**.

Validasi internal skrip (tercatat di `backup.log`):

| Validasi | Hasil |
| --- | --- |
| Encoding file data (UTF-16 / BOM) | 0 masalah |
| Kecocokan row count file vs `count(*)` aktual | 0 masalah |
| Setiap baris JSON valid | 0 masalah |

---

## 4. Cakupan backup

### 4.1 Schema yang diekspor

| Schema | Isi |
| --- | --- |
| `public` | 24 tabel, 54 fungsi, 43 policy, 10 trigger, 57 foreign key, 24 tabel dengan RLS aktif |
| `auth` | Hanya definisi trigger `on_auth_user_created` pada `auth.users` |
| `_cluster/extensions` | `pgcrypto`, `uuid-ossp` |

### 4.2 Data (row count eksak)

| Tabel | Baris |
| --- | --- |
| `store_role_permissions` | 56 |
| `products` | 7 |
| `transaction_items` | 7 |
| `profiles` | 4 |
| `stores` | 4 |
| `store_members` | 4 |
| `transactions` | 2 |
| `rpc_idempotency` | 1 |
| `stock_opname_sessions` | 1 |
| `attendance_records`, `cash_shifts`, `cash_shift_movements`, `daily_expenses`, `employees`, `expense_categories`, `goods_receipts`, `goods_receipt_items`, `legacy_account_repair_issues`, `purchase_invoices`, `purchase_invoice_items`, `stock_movements`, `stock_opname_items`, `store_activity_log`, `suppliers` | 0 |
| **Total** | **86** |

### 4.3 Metadata Auth & Storage

| Objek | Jumlah | Status backup |
| --- | --- | --- |
| `auth.users` | 4 | **Metadata saja** (id, email) — password hash & token TIDAK diekspor |
| `auth.identities` | 4 | Tidak diekspor (data sensitif provider) |
| `storage.buckets` | 0 | Tidak ada objek |
| `storage.objects` | 0 | Tidak ada objek |

---

## 5. Keterbatasan backup (WAJIB dibaca)

Backup ini **BUKAN full-project backup**. Yang tersedia adalah backup logis schema `public` + data `public` + DDL `auth`.

| Keterbatasan | Dampak | Mitigasi |
| --- | --- | --- |
| `auth.users` hanya id + email | Tidak dapat memulihkan password/kredensial | Akun harus di-recreate lewat Supabase Auth; gunakan Supabase Auth export terpisah bila perlu |
| `auth.identities` tidak diekspor | Provider identity hilang | Sama seperti di atas |
| `storage.*` kosong saat backup | Risiko rendah | Verifikasi ulang jika bucket dibuat nanti |
| Schema `realtime`, `vault`, `graphql`, `graphql_public` tidak diekspor | Objek platform | Dikelola Supabase; tidak relevan untuk recovery aplikasi |
| Extension `pgcrypto`/`uuid-ossp` tidak tersedia di PGlite | Rehearsal melewati 2 file extension | Extension tersedia di PostgreSQL hosted |
| Riwayat migration hosted tidak ada (`NO_HISTORY_TABLE`) | Tidak ada baseline history | Akan dibuat oleh `migration repair` (menunggu approval) |
| Restore diuji di PGlite, bukan PostgreSQL 17 native | Cakupan pengujian terbatas | PGlite = PostgreSQL 17.5 WASM; dianggap representatif untuk DDL + data |

---

## 6. Restore rehearsal

Skrip: `supabase/tests/restore_rehearsal.mjs`

```powershell
node supabase\tests\restore_rehearsal.mjs "D:\Etoong-db-backups\20261107_024006"
```

Rehearsal berjalan pada **PGlite terisolasi** (PostgreSQL 17.5 WASM, in-memory). Tidak menyentuh Etoong Dev.

### Urutan pemulihan

1. Shim Supabase: schema `auth`/`extensions`, role `anon`/`authenticated`/`service_role`, tabel `auth.users`, fungsi `auth.uid()`
2. `CREATE TABLE` diurutkan topologis menurut dependency foreign key
3. Index, `ENABLE RLS`, comment tabel/kolom
4. Fungsi (54) dengan `check_function_bodies = false`
5. Policy (43) + trigger (10) + comment
6. GRANT/REVOKE + `ALTER DEFAULT PRIVILEGES`
7. Foreign key (57, termasuk file `*.fk.sql` yang memutus siklus `stores` ↔ `profiles`)
8. Data JSONL via `jsonb_populate_record`
9. Trigger `auth.users` → `handle_new_user` (dipasang setelah data)

### Hasil

| Kriteria | Hasil |
| --- | --- |
| File DDL dieksekusi | 682 statement, **0 gagal** |
| Tabel dipulihkan | 24 / 24 |
| Fungsi dipulihkan | 54 / 54 |
| Policy dipulihkan | 43 / 43 |
| Trigger dipulihkan | 10 / 10 |
| Foreign key | 57 |
| Tabel dengan RLS | 24 / 24 |
| Row count cocok manifest | **24 / 24 tabel, 0 mismatch** |
| FK orphan setelah restore | **0** |
| Fidelity hash (backup vs restore) | **0 mismatch** |
| Shim `auth.users` | 4 baris |

**Status: `RESTORE VERIFIED`** (PGlite terisolasi).

### Uji negatif (membuktikan uji tidak selalu PASS)

| Skenario | Deteksi |
| --- | --- |
| Timestamp diubah (`+00:00` → `+07:00`) | `fidelity_mismatches` → FAIL |
| Satu baris `products` dihapus | `row_count_mismatches` + `fk_violations` (orphan `transaction_items`) → FAIL |

### Batasan rehearsal

- Extension `pgcrypto` dan `uuid-ossp` dilewati (tidak tersedia di PGlite). Fungsi yang memakai `crypt()` hanya memanggilnya di dalam body PL/pgSQL sehingga DDL tetap valid.
- Password hash tidak ada, sehingga fungsi `verify_employee_pin` tidak diuji end-to-end pada rehearsal.
- Rehearsal membuktikan **DDL + data** dapat dipulihkan, bukan membuktikan kredensial Auth dapat dipulihkan.

---

## 7. Recovery procedure

Bila Etoong Dev perlu dipulihkan dari backup ini:

1. **Jangan** menjalankan `complete_fresh_setup.sql` pada database existing.
2. Buat project Supabase baru (bukan menimpa Etoong Dev).
3. Terapkan `schema/` berurutan: tables → functions → policies/triggers → grants → FK.
4. Muat `data/` per tabel dengan `jsonb_populate_record` (FK trigger dimatikan sementara, verifikasi ulang setelahnya).
5. Recreate akun Auth (password tidak tersedia di backup) atau pulihkan dari Supabase Auth export.
6. Jalankan verifikasi: row count, FK orphan, RLS aktif, policy count.
7. Baru arahkan aplikasi ke project hasil restore.

**RTO estimasi:** 30–60 menit untuk volume data saat ini (86 baris).
**RPO:** titik backup 2026-11-07 02:40 lokal. Tidak ada WAL/PITR — backup ini adalah snapshot logis.

---

## 8. Integritas manifest

`manifest.json` memuat:

- `generated_at_utc`, `project_ref`, `project_name`, `method`, `data_format`
- `schemas`, `limitations`, `row_counts`, `row_counts_exact`
- `validation` (encoding, row count, JSON)
- `files[]` dengan `path`, `bytes`, `sha256` per file

`checksums.sha256` menggunakan format standar `sha256sum` sehingga dapat diverifikasi dengan tool apa pun.

---

## 9. Ringkasan status

| Item | Status |
| --- | --- |
| Target terverifikasi | `yxqfxlcduvbfbfyrpvbg` = Etoong Dev |
| Backup dibuat | ✅ 2026-11-07 02:40 lokal |
| File terverifikasi | ✅ 124 file, 0 checksum mismatch |
| Cakupan memadai untuk deployment | ✅ schema + data `public` lengkap |
| Restore rehearsal | ✅ `RESTORE VERIFIED` (PGlite terisolasi) |
| Full-project backup | ❌ Tidak — `auth.users` kredensial & Storage tidak termasuk |
| Backup di luar repo | ✅ `D:\Etoong-db-backups\` |
