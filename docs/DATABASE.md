# Database dan Operasi Supabase

## Prinsip

Folder Supabase tidak dapat dijadikan satu SQL untuk seluruh kebutuhan. Database existing membutuhkan migration berurutan, sedangkan database kosong dapat memakai snapshot gabungan. Test dan script operasi juga harus terpisah dari SQL deployment.

Entry point manusia adalah `supabase/README.md`. File ini menjelaskan kebijakan dan status operasional tingkat proyek.

## Struktur aktif

```text
supabase/
  schema.sql                  baseline schema lama
  archive/legacy_sql/         baseline lama yang masih menjadi input fresh setup
  migrations/                migration resmi untuk database existing
  deferred_migrations/       migration berisiko yang belum aktif
  complete_fresh_setup.sql    snapshot generated untuk database kosong
  scripts/                    script operasi reusable
  tests/                      migration, security, domain, build, dan smoke tests
  .temp/                      state lokal Supabase CLI, di-ignore Git
```

## Migration aktif

Migration resmi mencakup onboarding, RBAC, member backfill, product metadata, stock ledger, purchasing, opname, cash shift, Saved Order, sync engine, multi-branch, security forward fix, Register Foundation, dan Register Expand.

Nama migration memakai timestamp 14 digit dan tidak boleh diubah setelah digunakan. Menyatukan atau mengganti nama migration akan merusak perbandingan dengan `supabase_migrations.schema_migrations` pada hosted project.

## Deferred migration

`20261109000200_phase3_register_enforce.sql` tetap berada di `deferred_migrations`.

Enforce mengaktifkan mandatory shift universal, menutup legacy mutator, menghapus compatibility trigger, dan mempertahankan jalur v2. Enforce hanya boleh dipindahkan setelah rollout v2 terbukti, hosted JWT dan concurrency checks lulus, backup baru tersedia, dan Product Owner memberi approval khusus.

## Fresh database

Untuk database baru dan kosong, gunakan `supabase/complete_fresh_setup.sql`.

```powershell
npm --prefix supabase/tests install --ignore-scripts
npm --prefix supabase/tests run build:fresh
npm --prefix supabase/tests run smoke:fresh
```

Snapshot generated dari `schema.sql`, `archive/legacy_sql`, dan migration aktif. Jangan menjalankannya pada database yang sudah berisi data operasional.

## Database existing

1. Konfirmasi project reference.
2. Ambil fingerprint schema dan migration history secara read-only.
3. Buat dan verifikasi backup baru.
4. Jalankan migration preflight.
5. Jalankan `supabase db push --dry-run --remote`.
6. Bandingkan objek yang akan berubah.
7. Minta approval untuk hosted mutation.
8. Terapkan hanya migration aktif.
9. Verifikasi schema, RLS, grants, RPC, tenant isolation, dan data integrity.

`migration repair` hanya digunakan bila objek schema sudah terbukti ada tetapi history hosted belum merekamnya.

## Status hosted

- Security forward fix Phase 2 telah diterapkan dan diverifikasi pada staging.
- Functional test Phase 2 dan cleanup fixture QA pernah diselesaikan.
- Backup dan restore rehearsal pernah dilakukan, tetapi mendahului state Phase 3 saat ini.
- Foundation dan Expand Phase 3 belum diotorisasi untuk hosted rollout.
- Backup baru wajib dibuat sebelum rollout Phase 3.
- Enforce belum diotorisasi.

## Backup dan recovery

- Backup tidak disimpan di repository.
- Manifest mencatat project, waktu, schema, row counts, checksum, dan keterbatasan.
- Recovery memakai forward repair. Hindari rollback destruktif.
- Restore rehearsal lokal tidak membuktikan pemulihan hosted penuh.

## Aturan perubahan

- Tambahkan migration baru. Jangan mengedit migration historis.
- Jangan menaruh SQL bernama bebas di `migrations/`.
- Mutasi bisnis wajib memiliki test authorization dan tenant isolation.
- Perubahan schema wajib melewati migration integrity, PGlite, fresh build, dan smoke.
- Jangan commit `.temp`, backup, `.env`, `node_modules`, atau file log.
