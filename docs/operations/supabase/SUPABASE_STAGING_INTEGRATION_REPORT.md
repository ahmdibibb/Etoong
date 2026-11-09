# Supabase Staging Integration Report — Etoong Dev

**Tanggal:** 2026-11-07
**Branch:** `feat/phase2-multibranch`
**Status akhir:** `LOCAL MIGRATION RECOVERY PASS`
**Hosted deployment:** `DEPLOYED` — post-deployment verification menemukan schema/security drift

Dokumen ini tidak memuat credential, password, token, atau data pribadi pengguna.

---

## 1. Executive summary

| Area | Status |
| --- | --- |
| Preflight & verifikasi target | ✅ PASS |
| Konfigurasi permission OpenCode v2 | ✅ PASS |
| Backup read-only Etoong Dev | ✅ `BACKUP FILE VERIFIED` |
| Restore rehearsal | ✅ `RESTORE VERIFIED` (PGlite terisolasi) |
| Rekonsiliasi migration (read-only) | ✅ PASS |
| Quality gates lokal | ✅ 107/107 PGlite, 29 tabel/70 fungsi, `flutter analyze` bersih |
| Migration history hosted | ✅ **PASS** — 14 lokal = 14 remote |
| Deployment 4 migration hosted | ✅ **COMPLETED BY PO** |
| Hosted schema verification | ❌ **FAIL** — objek migration baru cocok, tetapi schema legacy drift dari fresh schema |
| Hosted security inspection | ❌ **FAIL** — grant/policy tidak least-privilege; detail §14.4 |
| Hosted functional RLS/RPC | ⏸ **BLOCKED** — belum ada approval fixture/RPC write |
| Phase 3 | ⛔ Tidak dimulai (sesuai instruksi) |

Product Owner menjalankan repair dan deployment melalui terminal interaktif. Verifikasi agent setelah deployment hanya menggunakan operasi read-only. Ringkasan lengkap dan status final ada di §14.

---

## 2. Staging target (terverifikasi)

| Item | Nilai |
| --- | --- |
| Project name | `Etoong Dev` |
| Project reference | `yxqfxlcduvbfbfyrpvbg` |
| Region | `ap-southeast-1` |
| Environment | Development / Staging |
| Repository | `D:\Etoong` |
| Branch | `feat/phase2-multibranch` |
| CLI | Supabase 3.0.0 |
| Project ter-link | ✅ `supabase/.temp/project-ref` = `yxqfxlcduvbfbfyrpvbg` |
| Jumlah project di akun | 1 (tidak ada risiko salah target) |
| Koneksi database | ✅ read-only berhasil |

> CLI 3.0.0 memberi label `production` pada project. Label ini merujuk pada **branch utama** Supabase, bukan production bisnis. Etoong Dev adalah satu-satunya project yang tersedia pada akun ini, dan tidak ada akses ke production.

### Isolasi environment aplikasi

| Item | Nilai | Status |
| --- | --- | --- |
| `SUPABASE_URL` | `https://yxqf...supabase.co` | ✅ menunjuk Etoong Dev |
| `SUPABASE_ANON_KEY` | JWT role `anon`, `ref` = `yxqfxlcduvbfbfyrpvbg` | ✅ publishable key, bukan `service_role` |
| `.env` di `.gitignore` | ✅ ya | ✅ tidak ter-commit |
| `service_role` / DB password di Flutter | Tidak ada | ✅ |
| `supabase/.temp/` | Ditambahkan ke `.gitignore` | ✅ (berisi project ref, linked project, pooler URL) |

---

## 3. Konfigurasi permission OpenCode

**Versi:** OpenCode v2.2.5 → menggunakan skema `permissions` + `shell` (bukan V1 `permission` + `bash`).

**File:** `C:\Users\ahmad\.config\opencode\opencode.jsonc`

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "permissions": [
    { "action": "shell", "resource": "*", "effect": "ask" },

    { "action": "shell", "resource": "git status *", "effect": "allow" },
    { "action": "shell", "resource": "git diff *", "effect": "allow" },
    { "action": "shell", "resource": "git log *", "effect": "allow" },
    { "action": "shell", "resource": "git branch *", "effect": "allow" },
    { "action": "shell", "resource": "git ls-files *", "effect": "allow" },
    { "action": "shell", "resource": "git show *", "effect": "allow" },

    { "action": "shell", "resource": "supabase --version", "effect": "allow" },
    { "action": "shell", "resource": "supabase projects list *", "effect": "allow" },
    { "action": "shell", "resource": "supabase migration list *", "effect": "allow" },
    { "action": "shell", "resource": "supabase db push --dry-run *", "effect": "allow" },
    { "action": "shell", "resource": "supabase db query --remote --read-only *", "effect": "allow" },
    { "action": "shell", "resource": "supabase db dump --dry-run *", "effect": "allow" },
    { "action": "shell", "resource": "supabase db schema declarative generate *", "effect": "allow" },

    { "action": "shell", "resource": "psql *", "effect": "deny" },
    { "action": "shell", "resource": "supabase db reset *", "effect": "deny" },
    { "action": "shell", "resource": "supabase db reset", "effect": "deny" },
    { "action": "shell", "resource": "supabase stop *", "effect": "deny" },

    { "action": "shell", "resource": "supabase db push *", "effect": "ask" },
    { "action": "shell", "resource": "supabase migration repair *", "effect": "ask" },
    { "action": "shell", "resource": "supabase db query --remote *", "effect": "ask" },
    { "action": "shell", "resource": "supabase db execute *", "effect": "ask" },
    { "action": "shell", "resource": "supabase db dump *", "effect": "ask" }
  ]
}
```

Tervalidasi dengan `opencode debug config`. Default `ask` untuk semua shell; tidak ada blanket allow untuk operasi write. Approval OpenCode **tidak menggantikan** approval Product Owner.

---

## 4. Backup

Ringkasan; detail lengkap di `SUPABASE_STAGING_BACKUP_MANIFEST.md`.

| Item | Nilai |
| --- | --- |
| Lokasi | `D:\Etoong-db-backups\20261107_024006` (di luar repo) |
| Timestamp | 2026-11-07 02:40:06 lokal / 2026-11-06T19:40:56Z |
| Metode | `db schema declarative generate` + `db query --read-only` (JSONL) |
| File | 124 (87 schema, 24 data, 12 katalog, 1 history + manifest/checksums/log) |
| Ukuran | 253.8 KB |
| Checksum | ✅ 0 mismatch dari 124 file |
| Validasi encoding / row count / JSON | ✅ 0 masalah |
| Status | `BACKUP CREATED` + `BACKUP FILE VERIFIED` |

### Keterbatasan (jujur)

- **Bukan full-project backup.** `auth.users` hanya id + email; password hash, token, dan `auth.identities` tidak diekspor.
- `storage.buckets` / `storage.objects` = 0 saat backup.
- Schema `realtime`, `vault`, `graphql`, `graphql_public` tidak diekspor (dikelola platform).
- `supabase db dump` **tidak dapat dipakai** (Docker tidak tersedia) — pemasangan Docker tidak dilakukan karena memerlukan approval terpisah.

---

## 5. Restore rehearsal

| Item | Hasil |
| --- | --- |
| Skrip | `supabase/tests/restore_rehearsal.mjs` |
| Target | PGlite terisolasi (PostgreSQL 17.5 WASM, in-memory) |
| Menyentuh hosted | ❌ Tidak |
| DDL dieksekusi | 682 statement, **0 gagal** |
| Tabel / fungsi / policy / trigger | 24/24, 54/54, 43/43, 10/10 |
| Foreign key | 57 |
| Row count | 24/24 tabel cocok, 0 mismatch |
| FK orphan | 0 |
| Fidelity hash (backup vs restore) | **0 mismatch** |
| Status | **`RESTORE VERIFIED`** |

### Uji negatif (bukti uji tidak selalu PASS)

| Skenario | Deteksi |
| --- | --- |
| Timestamp diubah (`+00:00` → `+07:00`) | `fidelity_mismatches` → FAIL |
| Satu baris `products` dihapus | `row_count_mismatches` + `fk_violations` → FAIL |

### Batasan

- Extension `pgcrypto`/`uuid-ossp` tidak tersedia di PGlite (2 file dilewati). Tersedia di PostgreSQL hosted.
- Password hash tidak ada → fungsi `verify_employee_pin` tidak diuji end-to-end.
- Rehearsal membuktikan DDL + data `public` pulih; **bukan** bukti kredensial Auth pulih.

---

## 6. Migration history & rekonsiliasi (snapshot pra-deployment)

> Bagian §6 merekam kondisi sebelum Product Owner menyelesaikan deployment. Kondisi aktual pasca-deployment ada di §14 dan menjadi status yang berlaku.

### 6.1 History hosted

```
supabase_migrations.schema_migrations → TIDAK ADA
```

Dikonfirmasi ulang via `to_regclass(...) is not null` = `false`, dan pada backup (`migration_history.csv` = `NO_HISTORY_TABLE`).

### 6.2 Inventaris lokal: 14 migration, 0 duplikat

| # | Versi | File | Status hosted | Aksi |
| --- | --- | --- | --- | --- |
| 1 | `20261102000000` | phase1_business_onboarding | ada | repair applied |
| 2 | `20261102000100` | phase1_require_legacy_business_profile | ada | repair applied |
| 3 | `20261103000000` | phase2_01_rbac | ada | repair applied |
| 4 | `20261103000100` | phase2_01b_member_backfill | ada | repair applied |
| 5 | `20261103000200` | phase2_02_product_metadata | ada | repair applied |
| 6 | `20261103000300` | phase2_03_stock_ledger | ada | repair applied |
| 7 | `20261103000400` | phase2_04_purchasing | ada | repair applied |
| 8 | `20261103000500` | phase2_05_stock_opname | ada | repair applied |
| 9 | `20261103000600` | phase2_06_cash_shift | ada | repair applied |
| 10 | `20261106000000` | phase0_security_readiness | ada | repair applied |
| 11 | `20261104000000` | phase3_01_saved_orders | **belum** | db push |
| 12 | `20261105000000` | phase3_02_saved_order_checkout_hardening | **belum** | db push |
| 13 | `20261106000100` | phase1b_saved_order_sync | **belum** | db push |
| 14 | `20261106000200` | phase2_organization_multibranch | **belum** | db push |

### 6.3 Verifikasi bahwa 10 migration benar-benar sudah direpresentasikan

Bukan hanya "tabelnya ada" — invarian data juga diperiksa.

| Migration | Bukti |
| --- | --- |
| `20261102000000` | 5 kolom onboarding pada `stores` (5/5) |
| `20261102000100` | kolom `require_open_shift` (1/1) |
| `20261103000000` | `store_members` + `store_role_permissions` (2/2), matriks 56 baris, 22 permission unik |
| `20261103000100` | `store_members` = 4 baris; **0 kandidat backfill tertinggal**; 0 profile menunjuk toko orang lain |
| `20261103000200` | 4 kolom metadata `products` (4/4) |
| `20261103000300` | 3 tabel stock ledger (3/3) |
| `20261103000400` | 5 tabel purchasing (5/5) |
| `20261103000500` | 10 fungsi opname |
| `20261103000600` | 2 tabel cash shift (2/2) |
| `20261106000000` | 5 fungsi otorisasi; `profiles.store_id` UPDATE = **false**; `profiles` table UPDATE = **false**; `profiles.full_name` UPDATE = true |

### 6.4 Invarian data hosted (read-only)

| Invarian | Nilai | Harapan |
| --- | --- | --- |
| `stores` | 4 | — |
| `store_members` | 4 | — |
| Store tanpa owner member | 0 | 0 |
| Owner member ≠ `stores.owner_id` | 0 | 0 |
| Store member orphan (store) | 0 | 0 |
| Store member orphan (user) | 0 | 0 |
| Profile tanpa store | 0 | 0 |
| Profile → store tidak ada | 0 | 0 |
| `products` orphan store | 0 | 0 |
| `transactions` orphan store | 0 | 0 |
| `transaction_items` orphan transaksi | 0 | 0 |
| Role yang ada | `owner` saja | — |
| `store_role_permissions` | 56 baris / 22 permission | — |

### 6.5 Baseline hosted terverifikasi ulang

| Metrik | Nilai |
| --- | --- |
| Tabel `public` | 24 |
| Fungsi `public` (`pg_proc`) | 54 |
| Policy `public` | 43 |
| Trigger `public` (non-internal) | 10 |
| Foreign key `public` | 57 |
| Tabel dengan RLS | 24 / 24 |
| `auth.users` | 4 |
| `storage.buckets` / `objects` | 0 / 0 |

> `information_schema.routines` hanya menampilkan 12 fungsi karena privilege `supabase_read_only_user`. Angka sebenarnya dari `pg_proc` = 54.

### 6.6 Objek yang belum ada (membuktikan 4 migration pending)

Tabel: `saved_orders`, `saved_order_sync_operations`, `organizations`, `organization_members`, `organization_backfill_issues` — semua `to_regclass` = NULL.

Fungsi: `sync_saved_order_operation`, `list_authorized_branches`, `switch_active_branch`, `create_branch`, `upsert_organization_member`, `save_held_order`, `delete_held_order`, `convert_held_order_to_sale`, `can_access_store`, `organization_role_of`, `ensure_store_organization`, `update_organization_profile`, `update_branch_profile`, `set_branch_active`, `deactivate_organization_member` — semua **tidak ada**.

### 6.7 Dry-run

```
supabase db push --dry-run --remote
→ 14 migration akan dipush
```

Ini **normal dan diharapkan**: history hosted kosong sehingga CLI menganggap semua migration pending. Setelah `migration repair` untuk 10 versi, dry-run harus menyusut menjadi **tepat 4**.

### 6.8 Idempotensi 4 migration pending

| File | `CREATE TABLE` non-IF | `CREATE INDEX` non-IF | `ADD COLUMN` non-IF |
| --- | --- | --- | --- |
| `20261104000000` | 0 | 0 | 0 |
| `20261105000000` | 0 | 0 | 0 |
| `20261106000100` | 0 | 0 | 0 |
| `20261106000200` | 0 | 0 | 0 |

### 6.9 Dampak data 4 migration

| Migration | Perubahan data |
| --- | --- |
| `20261104000000` | Tidak ada (DDL + RLS + RPC) |
| `20261105000000` | Tidak ada (RPC + GRANT/REVOKE) |
| `20261106000100` | Tidak ada (tabel receipt + RPC) |
| `20261106000200` | **Ada backfill:** `INSERT organizations` (1 per owner), `UPDATE stores SET organization_id`, `INSERT organization_members` (owner), `INSERT organization_backfill_issues` (hanya bila ada store tanpa owner) |

**Estimasi dampak pada data saat ini:**

| Objek | Baris terdampak | Catatan |
| --- | --- | --- |
| `organizations` | +4 | 1 per owner store (4 owner unik) |
| `stores.organization_id` | 4 di-update | kolom baru, tidak mengubah kolom lama |
| `organization_members` | +4 | role `owner`, `is_active` true |
| `organization_backfill_issues` | 0 | tidak ada store tanpa owner |

Tidak ada `DELETE`, `DROP TABLE`, `DROP COLUMN`, atau `TRUNCATE`.

### 6.10 Dampak kompatibilitas ke belakang

| Perubahan | Risiko | Mitigasi |
| --- | --- | --- |
| `REVOKE INSERT, UPDATE, DELETE ON stores FROM authenticated, anon` | Klien yang menulis langsung ke `stores` akan gagal | Aplikasi saat ini hanya `SELECT` dari `stores` (diverifikasi di `bootstrap_service.dart`); penulisan lewat RPC `update_branch_profile`/`save_business_*` |
| `DROP POLICY "Store can view own store"` → `"Authorized users can view stores"` | Policy diganti, bukan dihapus | Policy baru memakai `can_access_store()` |
| `current_store_id()` di-`CREATE OR REPLACE` | Perubahan semantik internal | Signature sama; dipakai policy yang juga di-replace |
| Overload `convert_held_order_to_sale` | Dua signature | Signature lama di-`REVOKE` dari `authenticated`, hanya untuk kompatibilitas internal |
| `saved_orders` baru | Tidak ada | Tabel baru, tidak menyentuh tabel lama |

**Tidak ada kolom `NOT NULL` tanpa default yang ditambahkan ke tabel existing** → rollback aplikasi tetap aman.

---

## 7. Deployment proposal dan handoff (historical)

> Proposal ini sudah dijalankan langsung oleh Product Owner. Bukti aktual pasca-deployment ada di §14.

Detail command ada di `SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md`.

### 7.1 Tiga belas poin proposal

| # | Item | Nilai |
| --- | --- | --- |
| 1 | Project Reference | `yxqfxlcduvbfbfyrpvbg` |
| 2 | Environment | Etoong Dev (Development / Staging) |
| 3 | Backup location | `D:\Etoong-db-backups\20261107_024006` |
| 4 | Backup verification | `BACKUP FILE VERIFIED` — 124 file, 0 checksum mismatch |
| 5 | Restore verification | `RESTORE VERIFIED` — PGlite, 0 fidelity mismatch |
| 6 | Migration history sebelum | `TIDAK ADA` (`NO_HISTORY_TABLE`) |
| 7 | 10 versi akan ditandai applied | `20261102000000`, `20261102000100`, `20261103000000`, `20261103000100`, `20261103000200`, `20261103000300`, `20261103000400`, `20261103000500`, `20261103000600`, `20261106000000` |
| 8 | 4 migration akan dijalankan | `20261104000000`, `20261105000000`, `20261106000100`, `20261106000200` |
| 9 | Expected DDL/RLS | +5 tabel (29 total), +16 fungsi (70 total), +4 policy, +2 trigger, +3 tabel RLS; `REVOKE` tulis langsung ke `stores`; `REVOKE` `profiles.store_id` UPDATE |
| 10 | Expected data | +4 organizations, 4 stores ter-update `organization_id`, +4 organization_members, 0 backfill issues |
| 11 | Backward compatibility | Lihat §6.10 — aman, aplikasi hanya SELECT `stores` |
| 12 | Recovery | Forward-repair (runbook §7); restore penuh hanya ke project baru |
| 13 | Exact commands | Runbook §6 Step 1 & Step 2 |

### 7.2 Approval #1 — DITERIMA, EKSEKUSI DIBLOKIR CLI

**Status: `BLOCKED` — bukan karena kebijakan, tetapi karena Supabase CLI 3.0.0 menolak hosted mutation dari agent session.**

Approval #1 diterima dan semua mandatory safety check PASS. Namun eksekusi `migration repair` gagal dengan:

```
HostedMutationConsentRequiredError: Confirmation required: Mark 1 migration as applied
(target: project Etoong Dev (yxqfxlcduvbfbfyrpvbg) · production).
This run can't ask because it is running in agent mode. Nothing was changed.
suggestion: This is an agent run: ask the user before re-running with --yes.
```

`--agent no` juga gagal: `This run can't ask because stdout is not a terminal. Nothing was changed. Re-run with --yes to confirm.` Tidak ada TTY helper (`winpty`, `script`, `mintty`) di host ini. Satu-satunya jalur yang disarankan CLI adalah `--yes`/`SUPABASE_YES`, keduanya **dilarang** kebijakan PO.

**Bukti tidak ada perubahan:** history table masih `NULL`, baseline objek masih 24/54/43/10/57/24, 14 migration masih `remote=''`, dry-run masih 14 migration.

**Jalur penyelesaian:** PO menjalankan 10 perintah `migration repair --status applied <versi> --remote` secara interaktif di terminal lokal (satu per satu, jawab konfirmasi manual tanpa `--yes`), lalu agent memverifikasi read-only. Detail di `SUPABASE_DATABASE_DEPLOYMENT_RUNBOOK.md` §6 Step 1.

**Catatan penting:** Step 2 (`db push`) menghadapi blocker yang sama. Setelah Approval #2, perintah itu juga harus dijalankan PO sendiri.

Perintah aman satu-per-satu dan urutan sepuluh versi tercantum di runbook. Jika satu perintah gagal, PO harus berhenti; tidak ada loop yang melanjutkan otomatis.

### 7.3 Command yang akan dijalankan setelah approval #2

> Blocker agent mode juga berlaku untuk `db push --remote`. Perintah ini harus dijalankan PO secara interaktif setelah Approval #2; agent hanya melakukan dry-run dan verifikasi.

```powershell
& $sx db push --remote 2>&1 | Select-Object -Last 40
```

Tanpa `--yes`, tanpa `--include-all`.

---

## 8. Hosted PostgreSQL / RLS / RPC testing

**Static inspection:** selesai; hasil **FAIL** karena temuan grant/policy pada §14.4.

**Functional testing dengan JWT authenticated independen:** `BLOCKED`; memerlukan approval fixture dan RPC write terpisah.

### 8.1 Rencana pengujian (setelah deployment + approval fixtures)

**Security scenarios:**

| # | Skenario | Metode |
| --- | --- | --- |
| 1 | Owner Organization A mengakses 3 cabang | Client A `list_authorized_branches` → 3 baris |
| 2 | Cashier hanya cabang tugasnya | Client B `select` produk cabang lain → 0 baris |
| 3 | Manager hanya cabang ditugaskan | Client C `switch_active_branch` ke cabang lain → error |
| 4 | Organization B tidak baca data A | Client D `select` dari store A → 0 baris |
| 5 | Organization B tidak ubah data A | Client D `update` → 0 baris affected |
| 6 | Cashier tidak ganti `profiles.store_id` | Client B `update profiles set store_id` → error privilege |
| 7 | Cashier tidak self-role escalation | Client B `upsert_store_member` → error |
| 8 | Cashier tidak ubah produk tanpa izin | Client B `update products` → 0 baris |
| 9 | Unauthorized branch switching | Client B `switch_active_branch` cabang asing → error |
| 10 | Membership revocation memblokir akses | Deactivate member → client kehilangan akses |
| 11 | Inactive branch memblokir operasi | `set_branch_active(false)` → operasi ditolak |

**RPC scenarios:** `list_authorized_branches`, `switch_active_branch`, `create_branch`, `update_branch_profile`, `set_branch_active`, `update_organization_profile`, `upsert_organization_member`, `deactivate_organization_member`, `sync_saved_order_operation`.

**Saved Order Sync:** initial operation, identical replay, duplicate operation ID, payload mismatch, server ack, stale-version conflict, delete tombstone, unauthorized tenant access, cross-branch isolation, retry after timeout.

### 8.2 Prasyarat yang dibutuhkan (butuh approval terpisah)

| Item | Detail |
| --- | --- |
| Akun uji | 4–6 akun Auth baru, namespace `staging.test.*@etoong.test` |
| Data uji | 2 organization, 4 branch, produk dummy, member per peran |
| Tabel terdampak | `auth.users`, `profiles`, `stores`, `store_members`, `organizations`, `organization_members`, `products`, `saved_orders`, `saved_order_sync_operations` |
| Cleanup | Manual, setelah approval (tidak ada auto-delete) |
| Akun existing | **Tidak** digunakan sebagai akun uji |

**Tidak menggunakan `service_role` sebagai bukti RLS bekerja.** Semua uji memakai sesi `authenticated` dengan JWT pengguna nyata.

### 8.3 Yang tidak dapat diuji di host ini

- iOS / iPad: memerlukan macOS/Xcode. Tidak tersedia di Windows.

---

## 9. Quality gates lokal

| Gate | Hasil |
| --- | --- |
| `npm test` (migration integrity + PGlite) | ✅ **107/107 PASS**, 0 fail |
| `build_fresh_setup.mjs` | ✅ 29 tabel publik, 70 fungsi publik, 43 RPC dipakai `lib/` |
| `smoke_fresh_setup.mjs` | ✅ penjualan memotong stok, ledger tercatat, shift terbuka, saved order checkout atomik |
| `flutter analyze` | ✅ **No issues found** (9.7s) |
| Flutter test relevan | ✅ **26/26 PASS** — saved-order provider, sync engine, branch provider |
| `restore_rehearsal.mjs` | ✅ `RESTORE VERIFIED` |

### Perubahan tooling pada sesi ini

| File | Perubahan |
| --- | --- |
| `supabase/scripts/backup_staging.ps1` | Baru. Backup read-only tanpa Docker; JSONL lossless; validasi encoding/row count/JSON; manifest + SHA-256 |
| `supabase/tests/restore_rehearsal.mjs` | Baru. Restore rehearsal PGlite; DDL berlapis + topological sort; fidelity hash; uji negatif |
| `supabase/tests/package.json` | Tambah script `restore:rehearsal` |
| `.gitignore` | Tambah `supabase/.temp/`, `*.dump`, `*.dump.gz` |

---

## 10. Error & risiko yang belum terselesaikan

| # | Item | Dampak | Status |
| --- | --- | --- | --- |
| 1 | `supabase db dump` gagal (`DockerRunError`) | Tidak ada dump PostgreSQL native | ✅ Dimigrasi ke jalur declarative + JSONL; **tidak akan diulang** |
| 2 | CSV `db query` tidak fidelity untuk `jsonb`/boolean/numeric | Backup tidak dapat dipulihkan | ✅ Diperbaiki (JSONL `to_jsonb`) |
| 3 | PowerShell 5.1 menulis UTF-16LE saat redirect native command | File backup tidak terbaca | ✅ Diperbaiki (`Write-Utf8NoBom`) |
| 4 | `information_schema.routines` hanya 12 fungsi | Under-count | ✅ Gunakan `pg_proc` (54) |
| 5 | `db query` exit code selalu 1 meski sukses | False negative di CI | ⚠️ Diketahui; jangan andalkan exit code |
| 6 | `auth.users` credential tidak di-backup | Tidak dapat memulihkan login | ⚠️ Diterima; catat di manifest; gunakan Auth export terpisah bila perlu |
| 7 | PGlite tidak punya `pgcrypto`/`uuid-ossp` | Rehearsal melewati 2 extension | ⚠️ Diterima; extension ada di hosted |
| 8 | iOS/iPad tidak dapat diuji di Windows | Cakupan UAT terbatas | ⚠️ Dijadwalkan Phase 6 |
| 9 | 4 migration di PostgreSQL hosted | Deployment | ✅ Diterapkan PO; objek target diperiksa read-only |
| 10 | Overload `convert_held_order_to_sale` (2 signature) | Potensi ambiguitas | ✅ Signature lama tidak executable oleh `authenticated`; signature atomik sesuai repo |
| 11 | `HostedMutationConsentRequiredError` pada agent session | Agent tidak dapat melakukan hosted write interaktif | ⚠️ Diterima; PO menjalankan hosted mutation secara interaktif |
| 12 | Hosted schema legacy drift dari fresh schema | Constraint/trigger/index/policy tidak identik dengan repo | ❌ **OPEN** — perlu forward-fix terpisah (§14.2) |
| 13 | Lima RPC write organisasi executable oleh `anon` | Tidak least-privilege; guard internal menolak `auth.uid() IS NULL`, tetapi surface tidak perlu terbuka | ❌ **OPEN** — perlu REVOKE forward-fix (§14.4) |
| 14 | Direct authenticated transaction INSERT/UPDATE policy masih ada | Dapat melewati jalur RPC transaksi/ledger yang diharapkan | ❌ **OPEN / HIGH** — perlu forward-fix dan functional negative test |

---

## 11. Required approvals

| # | Operasi | Target | Dampak | Risiko | Status |
| --- | --- | --- | --- | --- | --- |
| 1 | `migration repair --status applied` × 10 | `yxqfxlcduvbfbfyrpvbg` | Menulis history saja | Rendah | ✅ **COMPLETED BY PO** |
| 2 | `db push --remote --include-all` × 4 | `yxqfxlcduvbfbfyrpvbg` | Schema baru + organization backfill | Sedang | ✅ **COMPLETED BY PO** |
| 3 | Forward-fix schema/security | `yxqfxlcduvbfbfyrpvbg` | REVOKE grant, hapus policy direct transaction, rekonsiliasi drift terpilih | Sedang–tinggi | ⏸ **APPROVAL BARU DIPERLUKAN** |
| 4 | Test fixtures hosted | `yxqfxlcduvbfbfyrpvbg` | Buat akun dan data dummy namespace test | Sedang | ⏸ **APPROVAL TERPISAH DIPERLUKAN** |
| 5 | Functional RLS/RPC write testing | `yxqfxlcduvbfbfyrpvbg` | Mutasi data fixture melalui beberapa JWT | Sedang | ⏸ **APPROVAL TERPISAH DIPERLUKAN** |

---

## 12. Final Git status

Branch: `feat/phase2-multibranch`. HEAD tetap `9fb90ab` (`1B`). **Tidak ada commit/push dan tidak ada worktree baru yang dibuat pada tugas ini.** Git mencatat satu worktree lama di luar repo untuk branch `phase0-phase1a-readiness`; worktree tersebut tidak disentuh.

### Working tree summary

`git status --porcelain=v1`: **77 entries** = 17 modified, 27 deleted, 33 untracked. Perubahan ini mencakup pekerjaan yang sudah ada sebelum verifikasi; tidak direvert atau dibuang.

`supabase/complete_fresh_setup.sql` diregenerasi oleh quality gate `build:fresh`. Laporan ini tetap untracked: `docs/SUPABASE_STAGING_INTEGRATION_REPORT.md`.

### Deleted (27)

14 migration versi lama (rename ke 14 digit) + 13 file legacy SQL yang dipindahkan ke `supabase/archive/legacy_sql/`.

> Rename migration tampak sebagai delete + untracked sampai di-stage. Ini normal dan bukan kehilangan data.

### Untracked (33)

Dokumen baru (`docs/SUPABASE_*.md`, `docs/PHASE2_*.md`), 14 migration final 14 digit, `supabase/archive/legacy_sql/`, `supabase/scripts/`, `supabase/tests/restore_rehearsal.mjs`, `supabase/tests/migration_integrity.test.mjs`, `supabase/tests/phase2_organization_branch.test.mjs`, fitur branch (`lib/features/branches/`, `lib/models/branch.dart`, `lib/providers/branch_provider.dart`, `lib/services/branch_service.dart`), test terkait.

### Tidak lagi untracked

`supabase/.temp/` (berisi project ref, linked project, pooler URL) kini di `.gitignore`.

---

## 13. Kesiapan phase berikutnya

| Prasyarat | Status |
| --- | --- |
| Backup terverifikasi | ✅ |
| Restore teruji | ✅ |
| Migration lokal tervalidasi | ✅ 14 versi, 0 duplikat, idempoten |
| Migration hosted | ✅ 14/14, 0 pending |
| Organization backfill | ✅ 4/4/4, 0 issue |
| Hosted schema identik dengan fresh schema | ❌ drift legacy ditemukan |
| Hosted security inspection | ❌ grant/policy perlu forward-fix |
| Permission gate terkonfigurasi | ✅ |
| Quality gates lokal | ✅ |
| Hosted functional JWT test | ⏸ blocked oleh approval fixture/write |

**Rekomendasi:** siapkan forward-fix lokal untuk temuan §14.2 dan §14.4, review SQL dan impact, lalu minta approval hosted terpisah. Setelah security fix diterapkan, minta approval fixture dan functional JWT tests.

**Phase 3 tidak dimulai.** Deep Manual UAT dijadwalkan Phase 6.

---

## 14. Post-deployment hosted verification

Verifikasi ini dilakukan setelah Product Owner menyelesaikan repair dan deployment. Seluruh operasi agent pada tahap ini bersifat read-only. Katalog hosted diekstrak dari `pg_catalog`/`pg_policies` dan dibandingkan dengan `supabase/complete_fresh_setup.sql` yang diregenerasi dari source chain repo.

### 14.1 Migration history dan target

| Pemeriksaan | Hasil |
| --- | --- |
| Linked project | ✅ `Etoong Dev` / `yxqfxlcduvbfbfyrpvbg` / `ACTIVE_HEALTHY` |
| Deployment oleh PO | ✅ `db push --remote --include-all`; diterapkan: `20261104000000`, `20261105000000`, `20261106000100`, `20261106000200` |
| History table | ✅ 14 baris, 14 versi unik, 0 format versi invalid |
| Local vs remote | ✅ 14/14 cocok, termasuk nama migration |
| Pending migration | ✅ 0 |
| `db push --dry-run --remote` | ✅ `Remote database is up to date`, `migrations=[]` |

**Status:** `HOSTED MIGRATION: PASS`.

### 14.2 Hosted schema aktual

| Objek | Hosted aktual | Fresh schema repo | Catatan |
| --- | ---: | ---: | --- |
| Tabel public | 29 | 29 | Nama tabel cocok 29/29 |
| Kolom | 321 | 319 | Hosted punya tambahan `attendance_records.date` dan `attendance_records.status` |
| Function signatures (`pg_proc` rows) | 70 | 71 | Hosted: 69 nama unik; fresh: 70 nama unik karena overload |
| Constraints | 129 | 133 | 31 CHECK, 67 FK, 29 PK, 2 UNIQUE; semuanya validated |
| Triggers non-internal | 11 | 16 | Drift legacy; trigger organization baru tersedia |
| Indexes | 80 | 90 | 0 invalid, 0 not-ready |
| Policies | 47 | 47 | Jumlah sama, tetapi set policy berbeda |
| RLS enabled | 29/29 | 29/29 | Semua tabel public memakai RLS |

#### Objek empat migration yang baru diterapkan

- Lima tabel baru tersedia dengan schema yang sesuai: `saved_orders`, `saved_order_sync_operations`, `organizations`, `organization_members`, `organization_backfill_issues`.
- Untuk lima tabel tersebut, **43/43 kolom, 19/19 constraint, 10/10 index, dan 3/3 policy** cocok dengan fresh schema.
- Dua puluh signature/body fungsi target dari migration saved-order, sync, dan organization cocok dengan definisi repo, termasuk kedua overload `convert_held_order_to_sale`.
- Seluruh **43 RPC** yang direferensikan oleh `lib/` tersedia di hosted.
- Trigger `stores.trg_ensure_store_organization` dan `stores.trg_ensure_store_owner_membership` tersedia.

#### Drift hosted terhadap fresh schema

| Kategori | Perbedaan |
| --- | --- |
| Function | Expected-only: `set_store_id_from_profile()`, `update_updated_at_column()`; hosted-only: `set_products_store_id()` |
| Constraint | Tujuh expected-only, termasuk non-negative discount, payment/status transaction, dan tax-rate range; tiga hosted-only. FK profile hosted bernama berbeda dan memakai `ON DELETE SET NULL` |
| Trigger | Tujuh expected-only dan dua hosted-only; sebagian adalah rename/equivalent legacy, tetapi employee/attendance/transaction store-binding dan product updated-at tidak identik |
| Index | Dua belas expected-only dan dua hosted-only |
| Policy | Expected-only: dua attendance write policy dan satu employee create policy. Hosted-only: direct transaction INSERT, transaction-item INSERT, dan stale store UPDATE policy |

Precheck data untuk constraint yang expected-only menghasilkan **0 pelanggaran**: category produk, tax rate, discount negatif, payment method, dan transaction status semuanya valid pada data saat ini. Ini bukan izin untuk menambahkan constraint tanpa review/approval.

Karena seluruh hosted schema tidak identik dengan fresh schema repo, **status keseluruhan schema adalah FAIL**, walaupun objek empat migration baru cocok.

### 14.3 Organization backfill

| Pemeriksaan | Aktual | Expected |
| --- | ---: | ---: |
| Store existing | 4 | 4 |
| Organizations | 4 | 4 |
| Active owner memberships | 4 | 4 |
| Store tanpa organization | 0 | 0 |
| `organization_backfill_issues` | 0 | 0 |
| Store tanpa owner | 0 | 0 |
| Store dengan organization ≠ legacy owner | 0 | 0 |
| Store tanpa row organization | 0 | 0 |
| Store tanpa active owner membership | 0 | 0 |
| Organization dengan creator invalid | 0 | 0 |

Keempat store diperiksa satu per satu secara anonim sebagai ordinal 1–4; semuanya memiliki owner, organization yang ada, mapping organization=legacy owner, dan active owner membership. Tidak ada identifier/email pengguna dicetak ke laporan.

**Status backfill:** PASS.

### 14.4 RLS, grants, policies, dan function security

#### Pemeriksaan yang lulus

- `authenticated` tidak memiliki table-level UPDATE pada `profiles`.
- `authenticated` tidak memiliki column UPDATE pada `profiles.store_id`; hanya `full_name` dan `email` yang dapat di-update.
- `authenticated` tidak memiliki table-level INSERT/UPDATE/DELETE pada `stores`; column UPDATE hanya tersedia untuk kolom profil branch yang diizinkan. `owner_id`, `organization_id`, dan `is_active` tidak dapat di-update langsung.
- `organizations`, `organization_members`, dan `organization_backfill_issues` memakai RLS. Policy organization mengikat akses ke membership aktif; membership SELECT hanya untuk `user_id = auth.uid()`.
- `saved_orders` dan `saved_order_sync_operations` memakai **ENABLE + FORCE RLS**. Receipt table tidak memiliki direct table grant untuk `anon`/`authenticated`; akses write hanya melalui RPC.
- Semua SECURITY DEFINER function hosted memiliki explicit `search_path`; tidak ditemukan definer function tanpa `search_path`.
- Static body inspection pada RPC organization dan saved-order memakai `auth.uid()`, active membership/current store, role/permission checks, dan store predicates. Tidak ditemukan jalur body yang sengaja mempercayai tenant ID dari client sebagai bukti akses.

#### Temuan security

1. **Lima RPC write organization executable oleh `anon`:**
   - `update_organization_profile(UUID,TEXT)`
   - `update_branch_profile(UUID,TEXT,TEXT,TEXT,TEXT,BOOLEAN)`
   - `set_branch_active(UUID,BOOLEAN)`
   - `upsert_organization_member(UUID,TEXT,TEXT)`
   - `deactivate_organization_member(UUID,UUID)`

   Body masing-masing menolak `auth.uid() IS NULL`, sehingga static inspection tidak menunjukkan anonymous write berhasil. Namun grant ini melanggar least privilege dan berbeda dari intent migration. Penyebabnya: function baru mendapat default grant `PUBLIC`/`anon`, sedangkan migration hanya melakukan `GRANT ... TO authenticated` tanpa `REVOKE ... FROM PUBLIC, anon` untuk lima function tersebut.

2. **Direct DML grant pada organization tables terlalu luas.** `authenticated` efektif memiliki INSERT/UPDATE/DELETE pada `organizations` dan `organization_members`. RLS saat ini hanya memiliki SELECT policy sehingga direct write tetap default-deny, tetapi grant harus direvoke untuk defense in depth.

3. **Direct transaction path masih terbuka untuk authenticated.** Hosted memiliki policy `Store can create transactions`, `Store can update transactions`, dan `Store can insert transaction items`, serta table grants yang mendukungnya. Ini dapat melewati RPC transaksi yang menegakkan ledger, idempotency, stock mutation, dan shift invariants. Fresh schema tidak memiliki tiga policy tersebut. Ini adalah temuan berisiko tinggi.

4. **Policy store legacy masih ada.** `Store can update own store` bersifat permissive dan dapat meng-OR policy `Authorized owners can update stores`; column grants tetap membatasi kolom, tetapi policy lama melemahkan intent `has_store_permission(..., 'store.settings')`. `Store can create own store` juga masih ada, walau table INSERT sudah direvoke.

5. Grant legacy secara umum masih luas: `anon` memiliki grant nominal SELECT pada 23 tabel dan INSERT/DELETE pada 11 tabel; `authenticated` memiliki INSERT/DELETE pada 13 tabel. RLS tetap menentukan akses efektif, tetapi grant surface tidak least-privilege.

6. Helper `organization_role_of`, `can_access_store`, `store_role_of`, dan `has_store_permission` menerima `p_user_id` dari caller. Policy internal selalu memasukkan `auth.uid()`, sehingga tidak terlihat sebagai policy bypass, tetapi authenticated caller dapat memakai helper tersebut untuk mem-probe role/access UUID lain. Ini perlu keputusan eksplisit: hilangkan parameter client-facing, batasi EXECUTE, atau dokumentasikan metadata disclosure yang diterima.

Static inspection menunjukkan guard tenant/role di function body, tetapi **tidak menggantikan pengujian dua JWT authenticated yang independen**. Tidak ada klaim functional RLS PASS.

**Status:** `HOSTED SECURITY INSPECTION: FAIL`.

### 14.5 Saved Order Sync inspection

| Aspek | Hasil inspeksi |
| --- | --- |
| Table schema | ✅ 15 kolom receipt sesuai migration; saved order 13 kolom termasuk checkout key |
| Idempotency identity | ✅ PK `(user_id, store_id, operation_id)` |
| Operation constraints | ✅ type hanya `saved_order.upsert/delete`; outcome hanya `acknowledged/conflict` |
| Direct access | ✅ receipt table FORCE RLS, 0 policy, 0 direct grant untuk anon/authenticated |
| RPC signature/body | ✅ cocok dengan repo; authenticated execute=true, anon=false |
| Authentication/authorization | ✅ static: `auth.uid()`, `current_store_id()`, `require_store_permission(...,'pos.sell')` |
| Replay | ✅ receipt yang sama dikembalikan; payload/type/hash berbeda menghasilkan `payload_mismatch` |
| Concurrency | ✅ advisory xact lock untuk operation identity; aggregate update juga memakai `FOR UPDATE` |
| Version conflict | ✅ stale/terminal state disimpan sebagai durable conflict receipt |
| Tenant isolation | ✅ semua lookup aggregate memakai `id + current store_id` |
| Sync delete | ✅ tombstone: status menjadi `cancelled`, version bertambah; replay aman |

Catatan:

- `dependency_ids` disimpan tetapi belum dipakai untuk dependency-order enforcement.
- `aggregate_id` pada receipt tidak memiliki FK; konsistensi bergantung pada RPC.
- RPC legacy `delete_held_order` melakukan physical DELETE, sedangkan jalur `sync_saved_order_operation` memakai tombstone. Aplikasi masih mendefinisikan adapter legacy tersebut, walau tidak ditemukan caller produksi di `lib/` selain implementasinya.
- Hosted saat verifikasi memiliki 0 saved order dan 0 receipt, sehingga tidak ada data nyata untuk menguji replay/version/tombstone secara read-only.

### 14.6 Hosted functional test plan

Functional test belum dijalankan. Rencana memerlukan enam akun Auth baru dengan JWT/sesi independen:

| Session | Fixture role | Tujuan |
| --- | --- | --- |
| A1 | Owner organization A | Dua branch A1/A2, organization management |
| A2 | Manager organization A | Branch management sesuai role |
| A3 | Cashier branch A1 | POS/saved-order pada satu branch |
| A4 | Cashier branch A2 | Cross-branch denial dan concurrency |
| B1 | Owner organization B | Cross-organization isolation |
| B2 | Cashier branch B1 | Negative cross-tenant tests |

Skenario wajib:

1. Owner melihat/mengelola branch dalam organization sendiri, tidak organization lain.
2. Manager hanya menjalankan operasi yang diizinkan.
3. Cashier tidak mengubah `profiles.store_id` langsung, tidak self-escalate, dan tidak menulis transaction/items langsung.
4. Dua JWT organization berbeda saling mendapat 0 row/permission denied pada SELECT/UPDATE/RPC.
5. Branch switching menolak branch asing, revoked membership, dan inactive branch.
6. Saved-order initial operation, identical replay, payload mismatch, stale version, terminal-state conflict, tombstone delete, dan retry setelah timeout.
7. Dua session menjalankan operation ID yang sama bersamaan: satu durable receipt dan satu identical replay.
8. Dua operation ID berbeda mengubah aggregate/version yang sama: satu update dan satu stale conflict.

Fixture scope: `auth.users`, `profiles`, `stores`, `store_members`, `organizations`, `organization_members`, `products`, `saved_orders`, `saved_order_sync_operations`, dan data transaksi/idempotency yang dibuat RPC. Semua akun menggunakan namespace `staging.test.*@etoong.test`; akun existing tidak digunakan. Cleanup juga merupakan write dan harus tercakup approval.

### 14.7 Regression gates pasca-deployment

| Gate | Hasil aktual |
| --- | --- |
| Migration integrity + PGlite | ✅ 107/107 PASS |
| Fresh schema build | ✅ 29 tabel, 70 nama fungsi, 43 RPC aplikasi tersedia |
| Fresh schema smoke | ✅ sale/stock ledger, saved-order checkout atomik, cash shift |
| `flutter analyze` | ✅ No issues found |
| Flutter tests relevan | ✅ 26/26 PASS |

### 14.8 Approval berikutnya

Approval berikutnya **diperlukan**, dengan dua scope terpisah:

1. **Forward-fix schema/security:** migration baru yang direview untuk mencabut anon/PUBLIC execute pada lima RPC organization, mencabut direct DML grant organization, menutup direct transaction/items policy, menghapus stale store policy, dan merekonsiliasi drift constraint/trigger/index yang benar-benar diperlukan. Tidak boleh mengedit migration yang sudah applied.
2. **Hosted functional fixtures/RPC testing:** pembuatan enam akun/data dummy, mutasi melalui JWT independen, concurrency tests, dan cleanup terkontrol.

Tidak ada forward-fix, fixture, RPC write, cleanup, migration repair, atau `db push` tambahan yang dijalankan dalam verifikasi ini.

### 14.9 Final post-deployment status

1. `HOSTED MIGRATION: PASS`
2. `HOSTED SCHEMA: FAIL`
3. `HOSTED SECURITY INSPECTION: FAIL`
4. `HOSTED FUNCTIONAL RLS/RPC: BLOCKED`
5. `NEXT APPROVAL REQUIRED: YES`
