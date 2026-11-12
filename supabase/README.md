# Supabase Etoong

Folder ini berisi source database, migration, test, dan alat operasi Etoong. Gunakan file ini sebagai entry point. Penjelasan status dan kebijakan tingkat proyek berada di `docs/DATABASE.md`.

## Pilih jalur yang sesuai

### Database baru dan kosong

Jalankan satu snapshot:

```text
supabase/complete_fresh_setup.sql
```

Snapshot ini generated dari baseline legacy dan seluruh migration aktif. Jangan menjalankannya pada database yang sudah berisi data operasional.

Regenerasi dan verifikasi:

```powershell
npm --prefix supabase/tests install --ignore-scripts
npm --prefix supabase/tests run build:fresh
npm --prefix supabase/tests run smoke:fresh
```

### Database existing atau hosted

Gunakan `supabase/migrations/` melalui alur Supabase CLI. Jangan memakai `complete_fresh_setup.sql`.

```powershell
supabase migration list --remote
supabase db push --dry-run --remote
```

Hosted mutation, `migration repair`, dan `db push` memerlukan verifikasi target, backup baru, review dry-run, dan approval eksplisit.

## Struktur yang harus dipertahankan

| Path | Fungsi |
|---|---|
| `schema.sql` | Baseline awal sebelum migration bertimestamp |
| `archive/legacy_sql/` | SQL baseline yang masih menjadi input generator fresh setup |
| `migrations/` | Migration resmi berurutan untuk database existing |
| `deferred_migrations/` | Migration yang sengaja tidak ikut push aktif (saat ini kosong) |
| `complete_fresh_setup.sql` | Snapshot generated untuk database kosong |
| `scripts/` | Script operasi reusable |
| `tests/` | Integrity, security, domain, fresh build, smoke, dan hosted tests |
| `.temp/` | State lokal Supabase CLI, di-ignore Git |

Migration tidak boleh dilebur menjadi satu file. Supabase membandingkan nama dan versi migration dengan history remote. Menggabungkan, mengganti nama, atau mengurutkan ulang file historis dapat membuat deployment salah atau mencoba menjalankan perubahan dua kali.

## Status Phase 3, Phase 4, dan Phase 5

- `20261109000000_phase3_register_foundation.sql` aktif.
- `20261109000100_phase3_register_expand.sql` aktif.
- `20261112000100_phase3_register_enforce.sql` aktif dan sudah diterapkan ke hosted `Etoong Dev`.
- `deferred_migrations/` kosong.
- `20261111000000_phase4_product_categories.sql` dan `20261112000000_phase5_employees_attendance.sql` sudah diterapkan ke hosted.
- Migration history hosted: 20 versi, latest `20261112000100`.
- Enforce memblokir legacy mutator dengan `0A000`; client hanya boleh memakai RPC `*_v2`.
- Gate Enforce untuk `Etoong Dev` memakai penyesuaian karena project belum melayani pengguna aktif (tanpa observation window telemetry legacy). Alasan dan batasannya dicatat di `docs/DATABASE.md`.

## Test commands

```powershell
npm --prefix supabase/tests install --ignore-scripts
npm --prefix supabase/tests run test:phase2
npm --prefix supabase/tests run test:phase3
npm --prefix supabase/tests run test:pglite
npm --prefix supabase/tests run build:fresh
npm --prefix supabase/tests run smoke:fresh
npm --prefix supabase/tests run test:hosted:phase45
```

Hosted test menjalankan mutasi nyata pada `Etoong Dev` dan wajib membersihkan fixture-nya. Jalankan hanya dengan approval eksplisit.

`node_modules` tidak disimpan di repository. Jalankan install kembali setelah clone atau setelah generated dependency dibersihkan.

## Aturan perubahan

- Tambahkan migration baru dengan timestamp 14 digit.
- Jangan mengedit migration yang sudah pernah dipakai.
- Jangan menaruh SQL bernama bebas di `migrations/`.
- Jangan memindahkan Enforce kembali ke `deferred_migrations` tanpa alasan dan approval baru; state hosted sudah memakai Enforce.
- Jalankan migration integrity, full PGlite, fresh build, dan smoke setelah perubahan schema.
- Jangan commit `.temp`, `.env`, backup, log, atau `node_modules`.
