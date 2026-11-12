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
  deferred_migrations/       migration berisiko yang belum aktif (saat ini kosong)
  complete_fresh_setup.sql    snapshot generated untuk database kosong
  scripts/                    script operasi reusable
  tests/                      migration, security, domain, build, dan smoke tests
  .temp/                      state lokal Supabase CLI, di-ignore Git
```

## Migration aktif

Migration resmi mencakup onboarding, RBAC, member backfill, product metadata, stock ledger, purchasing, opname, cash shift, Saved Order, sync engine, multi-branch, security forward fix, Register Foundation, Register Expand, kategori produk Phase 4, karyawan/absensi Phase 5, Register Enforce Phase 3, financial ledger M2C, dan laporan keuangan M3.

`deferred_migrations/` sekarang kosong. Enforce dipindahkan ke `migrations/20261112000100_phase3_register_enforce.sql` (setelah Phase 5) dan sudah diterapkan ke hosted `Etoong Dev`.

## Kategori produk

- `product_categories` menyimpan kategori per organization dengan unique name case-insensitive dan `is_active` untuk soft deactivation.
- `products.category_id` adalah referensi canonical; `products.category` tetap diisi trigger sebagai cermin teks untuk client lama, import, dan filter stok opname.
- Produk baru dengan nama kategori yang belum ada akan membuat kategori otomatis di organization toko tersebut.
- Trigger menolak `category_id` milik organization lain.
- Tidak ada grant DELETE untuk `authenticated`; nonaktifkan lewat `is_active`.
- Tiga kategori awal (`Makanan`, `Minuman`, `Snack`) di-seed untuk setiap organization baru.

## Karyawan dan absensi

- `employees.organization_id` adalah scope identitas karyawan; `employees.store_id` tetap home branch untuk kompatibilitas.
- `employee_branch_assignments` adalah sumber kebenaran cabang tempat karyawan boleh absen. Unique per `(employee_id, store_id)`; home branch tidak boleh dinonaktifkan.
- Assignment lintas organization ditolak trigger dan RPC.
- `attendance_records` menyimpan `organization_id`, `date` (default tanggal `Asia/Jakarta`), dan `status` (default `Hadir`).
- Satu clock-in per karyawan per hari Jakarta lewat unique index; `employee_clock_in` idempoten dan mengembalikan record yang sama.
- Permission baru: `attendance.view`, `attendance.manage`, `attendance.clock`, `attendance.report`. Owner dan manager mendapat keempatnya; cashier, warehouse, dan staff mendapat `view` dan `clock`.
- RLS memakai `has_store_permission`; `authenticated` hanya mendapat SELECT/INSERT/UPDATE (tanpa DELETE) pada ketiga tabel.
- `create_employee`, `set_employee_pin`, dan `verify_employee_pin` tetap memakai bcrypt server-side.
- Feature flag Absensi sudah `true` per 2026-11-11; rute `/absensi` dijaga `attendance.view` di `permissionForLocation`. Gate yang belum lulus hanya real-device smoke dan UAT.

Nama migration memakai timestamp 14 digit dan tidak boleh diubah setelah digunakan. Menyatukan atau mengganti nama migration akan merusak perbandingan dengan `supabase_migrations.schema_migrations` pada hosted project.

## Register Enforce Phase 3

`20261112000100_phase3_register_enforce.sql` aktif di `migrations/` dan sudah diterapkan ke hosted.

Enforce mengaktifkan mandatory shift universal, menutup legacy mutator, menghapus compatibility trigger, dan mempertahankan jalur v2. Bukti yang mendahuluinya: hosted write tests v2 20/20 lulus, hosted JWT/RLS/concurrency diperiksa pada dua koneksi, backup `D:\Etoong-db-backups\20261111_215738` tersedia, dan approval eksplisit diberikan.

Gate asli mensyaratkan telemetry legacy nol dalam observation window. Untuk `Etoong Dev` gate itu disesuaikan karena project ini belum melayani pengguna aktif sehingga tidak akan pernah menghasilkan telemetry legacy alami; sebagai gantinya dipakai bukti bahwa seluruh klien di repository hanya memanggil `*_v2` dan hosted Enforce test membuktikan legacy mutator ditolak `0A000`. Penyesuaian ini tidak boleh dipakai sebagai preseden untuk production yang sudah melayani pengguna.

Konsekuensi test: PGlite default kini memakai state final (Enforce aktif). Test fase transisi Expand harus meminta `createPhase2Database({ expandOnly: true })` secara eksplisit.

## Financial ledger M2C

`20261113000000_phase2_08_financial_ledger.sql` aktif di `migrations/`, **belum** diterapkan ke hosted.

- `financial_ledger_entries` append-only: organization, store, register, shift, sumber event, akun, arah, nominal, metode bayar, actor, `occurred_at`, `idempotency_key`.
- Unik `(store_id, idempotency_key)`; trigger `trg_financial_ledger_immutable` menolak UPDATE/DELETE dengan `0A000`.
- Hanya SELECT untuk `authenticated`, dengan policy `store_id = current_store_id() AND has_store_permission(store_id,'reports.view')`; DML dicabut.
- Helper `ledger_append_entry`/`ledger_record_*` dipanggil dari trigger pada `transactions`, `daily_expenses`, `cash_shift_movements`, dan `cash_shifts`, sehingga penulisan terjadi dalam transaksi DB yang sama dengan sumbernya.
- Akun: `sales_revenue`, `sales_tax`, `payment_receipt`, `operating_expense`, `cash_in`, `cash_out`, `opening_cash`, `cash_variance`.
- `backfill_financial_ledger` default dry-run, idempoten; atribusi register/shift hanya diisi bila sumbernya ada, tidak dikarang.
- `get_shift_ledger_reconciliation` membandingkan ledger dengan `cash_shifts`.

## Laporan keuangan M3

`20261113000100_phase2_09_financial_reports.sql` aktif di `migrations/`, **belum** diterapkan ke hosted.

- `get_financial_report(p_start_date, p_end_date, p_scope, p_store_id, p_register_id, p_shift_id, p_payment_method)` — agregasi server-authoritative untuk satu cabang atau organisasi; batas hari `Asia/Jakarta` half-open; permission `reports.view` per cabang.
- `get_financial_day_summary(p_date)` — ringkasan satu hari untuk Rekap Kas.
- `get_daily_summaries` diperbaiki ke definisi penjualan bersih (`subtotal − diskon`, pembalik void di tanggal void) dan menambah `total_discount`/`voided_count`/`voided_amount`.
- `financial_scope_store_ids` membatasi cabang yang ikut diagregasi sesuai akses.
- Definisi angka: `penjualan_bersih = subtotal − diskon`, `pajak = total_amount − penjualan_bersih`, `penerimaan_bruto = total_amount`, `hasil_operasional = penjualan_bersih − pengeluaran`.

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

- Project linked: `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`), region ap-southeast-1, PostgreSQL 17.11. Database production tidak tersambung.
- Migration history hosted: **20 versi**, latest `20261112000100` (Register Enforce). Mencakup Foundation, Expand, kategori produk Phase 4, karyawan/absensi Phase 5, dan Enforce.
- Repo lokal kini punya **22 migration**; dua tambahan (`20261113000000_phase2_08_financial_ledger.sql`, `20261113000100_phase2_09_financial_reports.sql`) **belum** diterapkan ke hosted. `db push` menunggu approval terpisah.
- Backup (tidak disimpan di repository):
  - `D:\Etoong-db-backups\20261111_184742` — pra-Phase 4/5 (30 tabel).
  - `D:\Etoong-db-backups\20261111_210638` — pasca Phase 4/5 (30 tabel, history 17).
  - `D:\Etoong-db-backups\20261111_215738` — pra-Enforce (32 tabel, history 19).
- Verifikasi schema hosted pasca-push: `product_categories` 12 baris (3/org × 4 org), `products.category_id` 0 NULL, 12 policy, RLS aktif pada 4 tabel, 6 trigger, `idx_attendance_one_per_day` ada, default `attendance_records.date` = `((now() AT TIME ZONE 'Asia/Jakarta'::text))::date`, grant DELETE dicabut, 10 fungsi Phase 4/5 ada.
- Hosted write tests:
  - `supabase/tests/hosted_v2_register_test.mjs` — 20/20 lulus (dua tenant, tiga register, dua shift, checkout, Saved Order, kas, RLS, idempotency, concurrency).
  - `supabase/tests/hosted_phase45_attendance_test.mjs` — 27/27 lulus (`npm run test:hosted:phase45`).
  - `supabase/tests/hosted_phase3_enforce_test.mjs` — 9/9 lulus: `open_cash_shift`, `create_transaction_with_items`, `convert_held_order_to_sale` ditolak `0A000`; jalur v2 (checkout, replay idempoten, close shift) tetap berfungsi; insert `completed` tanpa register/shift ditolak trigger.
- Status Enforce hosted: `all_require_shift=true`, `enforce_trigger=true`, `compat_trigger=false`, `compat_fns=0`.
- Baseline hosted final: 4 organization, 4 store, 4 profile, 4 auth user, 7 produk, 12 kategori, 0 karyawan, 0 attendance, 0 assignment, 2 transaksi, 4 register.
- Cleanup: `supabase/tests/hosted_qa_cleanup.mjs` melaporkan "Tidak ada fixture QA tertinggal." Semua fixture pengujian ini sudah dihapus dan row count kembali ke baseline.
- Keterbatasan: verifikasi hosted di atas adalah test SQL/HTTP langsung. Klik nyata pada perangkat Android belum dilakukan.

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
