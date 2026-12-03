# Database dan Operasi Supabase

Migration lokal PK-06b `20261119000000_phase2_15_employee_accounts.sql` menambah tautan
karyawan ke akun, RPC pengelolaan, dan daftar absensi. S-05 mencabut hanya
`UPDATE (email)` dari `authenticated`; bukan hak tingkat tabel atau DDL pada
`auth.users`. Lihat [review lokal](PK06B_EMPLOYEE_ACCOUNTS_DB_PUSH_REVIEW.md).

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

Migration resmi mencakup onboarding, RBAC, member backfill, product metadata, stock ledger, purchasing, opname, cash shift, Saved Order, sync engine, multi-branch, security forward fix, Register Foundation, Register Expand, kategori produk Phase 4, karyawan/absensi Phase 5, Register Enforce Phase 3, financial ledger M2C, laporan keuangan M3, koreksi shift/sumber dana M2D, hardening data PK-03, PIN server PK-06a, laporan tutup kasir PK-02, penegakan role PK-04a, perangkat terdaftar PK-06c, dan jenis usaha PK-05 (`20261122000000_phase2_18_business_types.sql`, belum di-push).

`deferred_migrations/` sekarang kosong. Enforce dipindahkan ke `migrations/20261112000100_phase3_register_enforce.sql` (setelah Phase 5) dan sudah diterapkan ke hosted `Etoong Dev`.

## Kategori produk

- `product_categories` menyimpan kategori per organization dengan unique name case-insensitive dan `is_active` untuk soft deactivation.
- `products.category_id` adalah referensi canonical; `products.category` tetap diisi trigger sebagai cermin teks untuk client lama, import, dan filter stok opname.
- Produk baru dengan nama kategori yang belum ada akan membuat kategori otomatis di organization toko tersebut.
- Trigger menolak `category_id` milik organization lain.
- Tidak ada grant DELETE untuk `authenticated`; nonaktifkan lewat `is_active`.
- Tiga kategori awal (`Makanan`, `Minuman`, `Snack`) tidak lagi di-seed saat organisasi dibuat sejak PK-05. Trigger `trg_seed_product_categories` di-`DROP`; kategori awal datang dari `apply_business_template` sesuai kelompok jenis usaha, dipanggil saat langkah onboarding 1/2 disimpan atau lewat tombol "Terapkan template" di Profil Toko. Organisasi lama tidak diubah.

## Karyawan dan absensi

- `employees.organization_id` adalah scope identitas karyawan; `employees.store_id` tetap home branch untuk kompatibilitas.
- `employee_branch_assignments` adalah sumber kebenaran cabang tempat karyawan boleh absen. Unique per `(employee_id, store_id)`; home branch tidak boleh dinonaktifkan.
- Assignment lintas organization ditolak trigger dan RPC.
- `attendance_records` menyimpan `organization_id`, `date` (default tanggal `Asia/Jakarta`), dan `status` (default `Hadir`).
- Satu clock-in per karyawan per hari Jakarta lewat unique index; `employee_clock_in` idempoten dan mengembalikan record yang sama.
- Permission baru: `attendance.view`, `attendance.manage`, `attendance.clock`, `attendance.report`. Owner dan manager mendapat keempatnya; cashier, warehouse, dan staff mendapat `view` dan `clock`.
- Setelah migration PK-03 diterapkan ke `Etoong Dev`, `employees` hanya membuka kolom aman untuk SELECT dan `name`/`is_active` untuk UPDATE; `pin_hash` tidak memiliki grant klien. `attendance_records` read-only bagi klien dan hanya ditulis lewat RPC. `employee_branch_assignments` tetap mengikuti grant Phase 5.
- Sejak PK-06a (deployed 16 November 2026), `create_employee` dan `set_employee_pin` memakai bcrypt server-side dengan PIN baru 6 digit; `verify_employee_pin` sudah dihapus dan digantikan `employee_clock_in/out(p_employee_id, p_pin)`.
- Feature flag Absensi sudah `true` per 2026-11-11; rute `/absensi` dijaga `attendance.view` di `permissionForLocation`. Gate yang belum lulus hanya real-device smoke dan UAT.

### Detail karyawan (Fase A, 27 November 2026)

`20261130000000_phase2_26_employee_profile_details.sql` menambahkan detail
profil tanpa menyentuh email Auth. Fase A terverifikasi lokal; **belum
diterapkan ke hosted**.

- Empat kolom opsional di `employees`: `position` (1–60 karakter tanpa spasi
  tepi), `phone` (`08`, `62`, atau `+62`; 10–15 digit), `employee_number`
  (4–20 huruf A–Z/angka), `contact_email` (huruf kecil, maksimal 254 karakter).
  CHECK menjaga format; spasi dan tanda hubung ponsel dibersihkan RPC.
- `employees_organization_number_unique` unik pada
  `(organization_id, upper(employee_number))` untuk baris yang punya NIP.
  Benturan dipetakan ke `23514` dengan pesan `NIP sudah dipakai karyawan lain.`
- `private_employee_number_prefix(name)`, `private_next_employee_number(org)`,
  dan trigger `zz_assign_employee_number` mengisi NIP otomatis
  `2 huruf + 2 digit tahun Jakarta + 4 digit urut`. Nomor dihitung per
  organisasi dan diserialisasi `pg_advisory_xact_lock`. Batas 9999 per tahun
  menghasilkan `23514`.
- `private_normalize_employee_profile` memvalidasi dan menormalkan keempat
  nilai untuk `create_employee_account` dan `update_employee_profile`.
  Helper internal ini tanpa EXECUTE klien.
- `create_employee_account` mendapat empat parameter default tambahan
  (`p_position`, `p_phone`, `p_employee_number`, `p_contact_email`). Signature
  8-arg dihapus; ACL tetap hanya `service_role`. ID karyawan dari cabang atau
  organisasi lain ditolak `P0002` agar baris tidak tertimpa.
- `update_employee_profile(p_store_id, p_employee_id, p_position, p_phone,
  p_employee_number, p_contact_email)` untuk `authenticated`. Owner boleh
  semua karyawan yang memenuhi syarat; Manager hanya Kasir, Gudang, dan Staf.
  Diri sendiri, Pemilik, dan karyawan noninternal ditolak `42501`. NIP kosong
  mempertahankan nilai lama. Audit `employee.profile_updated` hanya memuat
  `changed_fields`.
- `list_team_members` mengembalikan `position`, `phone`, `employee_number`,
  `contact_email`, dan `home_store_id`. Baris Pemilik atau non-karyawan
  bernilai `null`. Guard `staff.manage` dan ACL tidak berubah.
- Backfill memakai tahun saat migration dijalankan (`Asia/Jakarta`) dan urutan
  `created_at` lalu `id` per organisasi. Empat kolom tidak membuka grant
  kolom baru untuk `anon`/`authenticated`; nilai hanya dibaca lewat RPC.

### PIN server-side (PK-06a, 16 November 2026)

`20261116000000_phase2_12_pin_server_side.sql` menambahkan objek berikut. Fase A
terverifikasi lokal; **sudah diterapkan ke hosted `Etoong Dev`** pada
16 November 2026 setelah Gate 0–3 dan approval PO.

- `user_pins`: PIN akun email. PK `user_id` → `auth.users`, `pin_hash` bcrypt,
  `must_change`, `failed_count`, `locked_until`, `updated_at`. RLS aktif, tanpa
  grant apa pun untuk `anon`/`authenticated`.
- `pin_proofs`: bukti PIN sekali pakai. Kolom `user_id`, `purpose`, `expires_at`,
  `consumed_at`; indeks `(user_id, purpose, expires_at)`. Tujuan dibatasi
  `reset_pin`, `close_shift`, `force_close_shift`, `void_transaction`; umur 60
  detik. Tanpa grant klien.
- `employees.pin_failed_count`, `employees.pin_locked_until`,
  `employees.pin_must_change`: hitungan dan kunci PIN karyawan tanpa akun.
  Kolom ini dicabut dari `anon`/`authenticated`; `pin_hash` tetap tertutup.
- Baris karyawan yang sudah punya `pin_hash` ditandai `pin_must_change = TRUE`
  agar PIN lama 4-6 digit wajib diganti.
- `private_check_pin(kind, subject_id, pin)` dan
  `private_consume_pin_proof(user_id, purpose)` adalah helper internal
  `SECURITY DEFINER` tanpa EXECUTE untuk klien. Pemeriksaan mengunci baris
  `FOR UPDATE`, sehingga hitungan gagal naik dalam statement yang sama.
- RPC untuk klien: `get_my_pin_status`, `set_my_pin`, `change_my_pin`,
  `verify_my_pin`, `recover_my_pin`, `reset_user_pin`, `set_employee_pin`,
  `employee_clock_in`, `employee_clock_out`.
- Semua verifikasi PIN mengembalikan
  `jsonb {ok, reason, remaining_attempts, locked_until}`. Exception hanya untuk
  otorisasi (`42501`), validasi (`23514`), dan data tidak ditemukan (`P0002`).
- `employee_clock_in(uuid)`, `employee_clock_out(uuid)`, dan
  `verify_employee_pin(uuid, text)` dihapus. Penggantinya wajib
  `(p_employee_id, p_pin)`.
- `set_employee_pin` wajib bukti `reset_pin` milik pelaku; `reset_user_pin`
  mewajibkan bukti yang sama dan mencatat `store_activity_log` tanpa PIN.
- `recover_my_pin` hanya berjalan bila klaim `amr` memuat metode `password`
  berumur maksimal 15 menit; selain itu `42501` "Masuk ulang dengan kata sandi".
  Klaim ini terbukti ada pada JWT hosted hasil login sandi (smoke konkurensi).

Verifikasi hosted pasca-push (read-only): 25/25 migration tanpa mismatch;
`user_pins`/`pin_proofs` ada dengan RLS aktif dan 0 hak tabel serta 0 hak kolom
untuk `anon`/`authenticated`; tiga kolom PIN baru `employees` tertutup;
`verify_employee_pin`, `employee_clock_in(uuid)`, dan `employee_clock_out(uuid)`
tidak ada; signature 2-arg ada; `private_check_pin` dan
`private_consume_pin_proof` tanpa EXECUTE klien; 33 tabel lama pada row count
baseline. Smoke tulis hosted: Phase 4/5 29/29, konkurensi PK-06a 9/9, fixture
dibersihkan sampai baseline.

Nama migration memakai timestamp 14 digit dan tidak boleh diubah setelah digunakan. Menyatukan atau mengganti nama migration akan merusak perbandingan dengan `supabase_migrations.schema_migrations` pada hosted project.

## Register Enforce Phase 3

`20261112000100_phase3_register_enforce.sql` aktif di `migrations/` dan sudah diterapkan ke hosted.

Enforce mengaktifkan mandatory shift universal, menutup legacy mutator, menghapus compatibility trigger, dan mempertahankan jalur v2. Bukti yang mendahuluinya: hosted write tests v2 20/20 lulus, hosted JWT/RLS/concurrency diperiksa pada dua koneksi, backup `D:\Etoong-db-backups\20261111_215738` tersedia, dan approval eksplisit diberikan.

Gate asli mensyaratkan telemetry legacy nol dalam observation window. Untuk `Etoong Dev` gate itu disesuaikan karena project ini belum melayani pengguna aktif sehingga tidak akan pernah menghasilkan telemetry legacy alami; sebagai gantinya dipakai bukti bahwa seluruh klien di repository hanya memanggil `*_v2` dan hosted Enforce test membuktikan legacy mutator ditolak `0A000`. Penyesuaian ini tidak boleh dipakai sebagai preseden untuk production yang sudah melayani pengguna.

Konsekuensi test: PGlite default kini memakai state final (Enforce aktif). Test fase transisi Expand harus meminta `createPhase2Database({ expandOnly: true })` secara eksplisit.

## Financial ledger M2C

`20261113000000_phase2_08_financial_ledger.sql` aktif di `migrations/` dan **sudah** diterapkan ke hosted `Etoong Dev` pada 2026-11-12.

- `financial_ledger_entries` append-only: organization, store, register, shift, sumber event, akun, arah, nominal, metode bayar, actor, `occurred_at`, `idempotency_key`.
- Unik `(store_id, idempotency_key)`; trigger `trg_financial_ledger_immutable` menolak UPDATE/DELETE dengan `0A000`.
- Hanya SELECT untuk `authenticated`, dengan policy `store_id = current_store_id() AND has_store_permission(store_id,'reports.view')`; DML dicabut.
- Helper `ledger_append_entry`/`ledger_record_*` dipanggil dari trigger pada `transactions`, `daily_expenses`, `cash_shift_movements`, dan `cash_shifts`, sehingga penulisan terjadi dalam transaksi DB yang sama dengan sumbernya.
- Akun: `sales_revenue`, `sales_tax`, `payment_receipt`, `operating_expense`, `cash_in`, `cash_out`, `opening_cash`, `cash_variance`.
- `backfill_financial_ledger` default dry-run, idempoten; atribusi register/shift hanya diisi bila sumbernya ada, tidak dikarang.
- `get_shift_ledger_reconciliation` membandingkan ledger dengan `cash_shifts`.

## Laporan keuangan M3

`20261113000100_phase2_09_financial_reports.sql` aktif di `migrations/` dan **sudah** diterapkan ke hosted `Etoong Dev` pada 2026-11-12.

- `get_financial_report(p_start_date, p_end_date, p_scope, p_store_id, p_register_id, p_shift_id, p_payment_method)` — agregasi server-authoritative untuk satu cabang atau organisasi; batas hari `Asia/Jakarta` half-open; permission `reports.view` per cabang.
- `get_financial_day_summary(p_date)` — ringkasan satu hari untuk Rekap Kas.
- `get_daily_summaries` diperbaiki ke definisi penjualan bersih (`subtotal − diskon`, pembalik void di tanggal void) dan menambah `total_discount`/`voided_count`/`voided_amount`.
- `financial_scope_store_ids` membatasi cabang yang ikut diagregasi sesuai akses.
- Definisi angka: `penjualan_bersih = subtotal − diskon`, `pajak = total_amount − penjualan_bersih`, `penerimaan_bruto = total_amount`, `hasil_operasional = penjualan_bersih − pengeluaran`.

## Koreksi shift dan sumber dana M2D

Uraian ini mencatat kontrak awal M2D. Untuk pemilihan laci dan izin baca terbaru, lihat [laci bersama](#laci-bersama-h3r-a).

`20261114000000_phase2_10_shift_correction_and_expense_source.sql` aktif di
`migrations/` dan **sudah diterapkan** ke hosted `Etoong Dev` pada 15 November
2026. SHA-256:
`223e8884213bbd8bc5ab9ed8a862ae92cf73adf2ade95d5c81ae87c85b67ba79`.
Paket bukti: `docs/PK01_M2D_DB_PUSH_REVIEW.md`.

- `cash_shifts.prior_shift_void_cash` (check ≥ 0) dan `transactions.void_shift_id` + index parsial: void tanpa shift terbuka dibukukan ke shift terakhir sebagai koreksi setelah tutup.
- `guard_closed_cash_shift` menolak perubahan snapshot shift tertutup dengan `0A000`; `closed_by` dikecualikan karena FK `ON DELETE SET NULL`.
- `cash_shift_post_close_corrections`, `cash_shift_summary_payload`, `get_cash_shift_summary_v2`, `get_active_cash_shift_v2`, `close_cash_shift_v2`, `get_shift_ledger_reconciliation`, `void_transaction`, dan `ledger_record_sale_void` membaca/menulis angka shift dari server. `get_active_cash_shift_v2` hanya mengirim 8 kunci identitas untuk pengguna tanpa hak.
- `daily_expenses.fund_source` (`drawer`/`non_drawer`, default `non_drawer` untuk baris lama), `shift_id`, `register_id`, `cash_movement_id`; `cash_shift_movements.expense_id` + unique parsial.
- `record_expense_v1` membuat kas keluar otomatis untuk `drawer`, mengembalikan kas saat pengeluaran dihapus (`guard_expense_drawer_refund`), dan idempoten per `(store_id, idempotency_key)` dengan hash payload. `guard_expense_fund_source` menolak insert langsung `drawer` di luar RPC (GUC `etoong.expense_rpc`).
- `get_financial_report` dan `get_financial_day_summary` menambah `drawer_expenses`, `non_drawer_expenses`, dan `cash_remaining`; pembatalan menempel ke shift tempat dibukukan.

## Laporan tutup kasir PK-02

Uraian ini mencatat kontrak awal PK-02. Syarat pembuka, alasan tambahan, dan pemilihan bukti PIN diperbarui di [laci bersama](#laci-bersama-h3r-a).

`20261117000000_phase2_13_shift_close_report.sql` (Fase A dan Fase B,
17 November 2026; **sudah di-push ke hosted `Etoong Dev`**). 906 baris. SHA-256:
`80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9`.
Push hosted: history **26/26** tanpa mismatch, 2 baris `cash_shifts` lama tetap
`close_report = NULL`, ACL tabel tidak berubah (756 vs 756), row count 35 tabel
identik baseline. Smoke tulis hosted **18/18** lulus.

- `cash_shifts.close_report` (jsonb, `NULL` untuk shift yang ditutup sebelum
  PK-02) dan `cash_shifts.close_report_version` (int, `CHECK >= 1`, mulai 1).
  Laporan dibekukan saat tutup; koreksi setelah tutup **tidak** mengubahnya.
- `private_build_shift_close_report(uuid, integer, text, text, uuid, timestamptz)`
  adalah satu-satunya penyusun isi laporan. Dipakai `close_cash_shift_v3`
  (menyimpan), `preview_shift_close` (read-only, tanpa PIN), dan
  `get_shift_close_report` (cetak ulang). Tidak ada EXECUTE untuk klien.
- `close_cash_shift_v3(uuid, integer, text, text, text, text)` adalah
  **satu-satunya** jalur penutupan: `shift.close`, bukti PIN
  `close_shift`/`force_close_shift` dikonsumsi lewat `private_consume_pin_proof`,
  validasi yang bisa gagal (alasan selisih wajib, override) dijalankan
  **sebelum** bukti PIN dikonsumsi, dan laporan ditulis dalam transaksi yang sama
  dengan `status='closed'`. Angka kas dihitung **sekali** oleh
  `private_build_shift_close_report`; semua kolom snapshot
  (`cash_sales`, `non_cash_sales`, `voided_cash_total`,
  `prior_shift_void_cash`, `cash_in_total`, `cash_out_total`,
  `transaction_count`, `expected_cash`, `cash_difference`) diambil dari
  `v_report->'cash'`, sehingga snapshot dan `close_report.cash` mustahil berbeda.
- `preview_shift_close(uuid, integer)` read-only: hanya untuk pemilik shift
  (`shift.close`) atau `shift.manage`, tanpa PIN, tanpa menulis apa pun.
- `get_shift_close_report(uuid)` mengembalikan laporan beku + blok
  `post_close_corrections` terpisah (`report_available=false` bila shift lama).
- `verify_my_pin(text, text)` menerbitkan bukti dengan TTL per tujuan: 10 menit
  untuk `close_shift`/`force_close_shift`, 60 detik untuk
  `reset_pin`/`void_transaction`. Saat bukti baru terbit, **bukti lama yang belum
  terpakai untuk pengguna+tujuan yang sama dimatikan** (`consumed_at`), sehingga
  hanya ada satu bukti hidup per pengguna+tujuan.
- Trigger `guard_shift_close_rpc` (BEFORE INSERT OR UPDATE pada `cash_shifts`)
  menolak INSERT `status='closed'` dan UPDATE penutupan di luar RPC, kecuali
  `current_setting('etoong.shift_close_rpc', true) = 'on'`. **Trigger ini tetap
  berlaku untuk `service_role` dan `postgres`**; yang dilewati hanya RLS dan
  grant. `guard_closed_cash_shift` (BEFORE UPDATE) diperluas agar
  `close_report`/`close_report_version` ikut beku.
- Jalur lama ditutup: `close_cash_shift_v2` menjadi stub `0A000` (grant
  dipertahankan agar pesannya jelas), wrapper 5-argumen `0A000`,
  `close_cash_shift_legacy_internal` tetap tanpa grant.
- Idempotency: scope `rpc_idempotency` = `close_cash_shift_v3`. Replay dengan
  kunci dan hash payload sama mengembalikan respons tersimpan apa adanya dan
  menambahkan `idempotent_replay=true` lewat `jsonb_set` pada **salinan**;
  respons tersimpan tidak pernah ditulis ulang.
- `report_phase3_client_capability` daftar putih kini 5 nama, termasuk
  `close_cash_shift_v3`.
- Bukti: `supabase/tests/phase2_shift_close_report.test.mjs` 42/42 (grup A–G,
  termasuk B8b yang membandingkan setiap kolom snapshot dengan `close_report` dan
  B8c yang membuktikan bukti PIN utuh saat validasi gagal) dan
  `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md`.

## Hardening data PK-03

`20261115000000_phase2_11_data_hardening.sql` sudah diterapkan ke hosted
`Etoong Dev` pada 15 November 2026 setelah Gate 0 sampai Gate 3 dan approval
push terpisah. Paket bukti:
`docs/PK03_DATA_HARDENING_DB_PUSH_REVIEW.md`.

- Tepat satu migration forward-only dan replay-safe. Policy lama pada delapan
  tabel dibuang melalui iterasi `pg_policies` berdasarkan tabel dan perintah,
  bukan nama policy.
- `employees.pin_hash` tidak dapat dibaca atau diubah role API.
  `authenticated` hanya SELECT kolom aman dan UPDATE `name`/`is_active`, dengan
  RLS `attendance.*`; RPC karyawan dan PIN tetap `SECURITY DEFINER`.
- `stock_opname_sessions`, `stock_opname_items`, dan `attendance_records`
  read-only bagi klien. Seluruh mutasi tetap melalui RPC yang sudah ada.
- `transactions` dan `transaction_items`: pemegang `reports.view` melihat
  seluruh transaksi cabang; pengguna `pos.sell` tanpa izin laporan hanya
  transaksi sendiri pada hari Jakarta berjalan.
- `get_daily_summaries` menjadi `SECURITY DEFINER` dengan pemeriksaan izin:
  `reports.view` mendapat angka cabang termasuk pengeluaran; `pos.sell` tanpa
  izin laporan hanya angka transaksi sendiri hari ini dan pengeluaran 0; role
  lain ditolak `42501`.
- Kasir hanya membaca `cash_shifts` dan `cash_shift_movements` miliknya.
  `reports.view` atau `shift.manage` melihat semua dalam cabang.
- `service_role` sengaja tidak diubah. Grant `PUBLIC`, `anon`, dan
  `authenticated` direset lalu `authenticated` hanya mendapat hak minimum.
- Verifikasi pasca-push dilakukan read-only: history 24/24 tanpa mismatch,
  sembilan policy PK-03 tanpa policy lama, hak tabel dan kolom `anon` 0/0,
  `pin_hash` tertutup, fungsi definer sesuai ACL, dan row count 33/33 tidak
  berubah. Smoke tulis serta uji JWT/RLS hosted dengan sesi pengguna belum
  dijalankan.

## Penegakan role PK-04a

`20261118000000_phase2_14_role_enforcement.sql` adalah migration ke-27 dan
sudah diterapkan ke hosted `Etoong Dev` pada 17 November 2026.

- Matriks akhir memuat 28 izin dan 76 pasangan role-izin. Izin baru:
  `expenses.record` dan `expenses.manage`.
- Mutasi pengeluaran dan kategori hanya lewat `record_expense_v1`,
  `delete_expense_v1`, `create_expense_category_v1`, dan
  `delete_expense_category_v1`. DML langsung dicabut dari role API.
- `pos.discount`, `products.price.edit`, `store.tax`, dan
  `attendance.report` ditegakkan di server.
- Manajer memegang `staff.manage`, tetapi tidak dapat mengelola target
  Manager atau Owner dan tidak dapat menetapkan role tersebut.
- `void_transaction_v2` memeriksa transaksi sebelum mengonsumsi bukti PIN.
  Fungsi lama `void_transaction` selalu mengembalikan `0A000`.
- Preflight menerima 70 baris sebelum migration atau 76 baris setelahnya,
  sehingga replay aman. Postflight mewajibkan 76 baris.

SHA-256 migration:
`d5f5758ab464c2ac21e3d9f42184c9e4129ac01d5e398f11f695bfbd94ffb662`.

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
- Migration history hosted terakhir yang diverifikasi: **30 versi**, latest
  `20261121000000` (`phase2_17_auto_lock_grant`, PK-06c-grant). Lokal memuat 31
  berkas termasuk revisi `20261122000000_phase2_18_business_types.sql` (PK-05),
  yang menunggu review ulang Fase A dan belum di-push. Snapshot lokal setelah
  31 migration: 42 tabel publik dan 193 fungsi publik; angka hosted tetap
  mengikuti 30 migration yang terpasang.
- Lokal dan hosted sama-sama memuat **26 migration**. PK-02
  (`20261117000000_phase2_13_shift_close_report.sql`, 35 tabel, 144 fungsi)
  sudah **di-push** ke `Etoong Dev` pada 17 November 2026 setelah Gate 0–3 dan
  tiga approval PO. Backup pra-push
  `D:\Etoong-db-backups\20261116_151208_pra_PK02`. Detail:
  `docs/PK02_SHIFT_CLOSE_REPORT_DB_PUSH_REVIEW.md` bagian 12–18.
- `db push` PK-02 selesai 17 November 2026: tepat satu migration diterapkan.
  Verifikasi pasca-push read-only: history 26/26 tanpa mismatch; kolom
  `close_report` (jsonb) dan `close_report_version` (integer) ada dengan 2 baris
  lama tetap `NULL`; `close_cash_shift_v3`, `preview_shift_close`,
  `get_shift_close_report`, `private_build_shift_close_report`, dan
  `private_consume_pin_proof` ada; `close_cash_shift_v2` dan wrapper 5-arg
  memuat `0A000`; `trg_guard_shift_close_rpc` terpasang; ACL tabel tidak berubah
  (756 vs 756); TTL bukti 10 menit/60 detik; row count 35 tabel identik
  baseline. Smoke tulis hosted **18/18** lulus; regresi Phase 4/5 29/29,
  enforce 9/9, v2 register 21/21, PK-06a 8/9 (kegagalan `amr` murni skew jam).
  Sisa fixture yang ditahan ledger append-only dilaporkan persis di bagian 17.2
  dokumen PK-02.
- `db push` PK-06a selesai 16 November 2026 setelah Gate 0–3 lulus dan approval
  PO. Tepat satu migration diterapkan. Verifikasi pasca-push read-only: history
  25/25 tanpa mismatch; `user_pins` dan `pin_proofs` ada dengan RLS aktif dan 0
  hak tabel maupun kolom untuk `anon`/`authenticated`; kolom PIN baru
  `employees` tertutup; `verify_employee_pin`, `employee_clock_in(uuid)`, dan
  `employee_clock_out(uuid)` hilang; signature 2-arg ada; `private_*` tanpa
  EXECUTE klien; row count 33 tabel lama tidak berubah. Smoke tulis hosted
  dijalankan dengan approval terpisah: Phase 4/5 29/29 dan konkurensi PK-06a
  9/9 lulus, fixture dibersihkan. Detail:
  `docs/PK06A_PIN_SERVER_DB_PUSH_REVIEW.md` bagian 13–14.
- Urutan pemasangan yang wajib: database lebih dulu, build aplikasi baru
  sesudahnya, karena migration menghapus `verify_employee_pin` dan signature
  clock-in/out lama. Replay migration menandai `pin_must_change = TRUE` pada
  karyawan yang sudah punya hash.
- `db push` M2C/M3 selesai 2026-11-12 setelah Gate 0–3 lulus. Verifikasi pasca-push: ledger 4 baris dari 2 transaksi, seluruh selisih rekonsiliasi 0, RLS aktif dengan grant SELECT saja, 7 trigger ledger enabled, dan row count 32 tabel lain tidak berubah. Smoke tulis kemudian menambah 6 entri ledger (total 10). Detail: `docs/M2C_M3_DB_PUSH_REVIEW.md` bagian 9/9a.
- Backup (tidak disimpan di repository):
  - `D:\Etoong-db-backups\20261111_184742` — pra-Phase 4/5 (30 tabel).
  - `D:\Etoong-db-backups\20261111_210638` — pasca Phase 4/5 (30 tabel, history 17).
  - `D:\Etoong-db-backups\20261111_215738` — pra-Enforce (32 tabel, history 19).
  - `D:\Etoong-db-backups\20261112_135415_pra_M2C_M3` — pra-M2C/M3 (32 tabel, 192 file, checksum valid).
  - `D:\Etoong-db-backups\20261114_002908_pra_M2D` — pra-M2D (33 tabel,
    212 file, checksum 212/212 valid, row count 33/33 cocok).
  - `D:\Etoong-db-backups\20261115_152401` — pra-PK-03 (33 tabel, 221 file,
    checksum 221/221 valid, row count 33/33 cocok), termasuk snapshot ACL
    `catalog\relacl_before.csv`.
  - `D:\Etoong-db-backups\20261115_221352` — pra-PK-06a Fase B (33 tabel,
    221 file, checksum 221/221 valid, row count 33/33 cocok), termasuk snapshot
    ACL efektif `catalog\relacl_before.csv` (724 baris).
  - `D:\Etoong-db-backups\20261116_151208_pra_PK02` — pra-PK-02 Fase B (35
    tabel, 232 file, checksum 0 salah/0 hilang, row count 35/35 cocok),
    termasuk snapshot ACL efektif `catalog\relacl_before.csv` (756 baris).
- Verifikasi schema hosted pasca-push: `product_categories` 12 baris (3/org × 4 org), `products.category_id` 0 NULL, 12 policy, RLS aktif pada 4 tabel, 6 trigger, `idx_attendance_one_per_day` ada, default `attendance_records.date` = `((now() AT TIME ZONE 'Asia/Jakarta'::text))::date`, grant DELETE dicabut, 10 fungsi Phase 4/5 ada.
- Hosted write tests:
  - `supabase/tests/hosted_v2_register_test.mjs` — 20/20 lulus (dua tenant, tiga register, dua shift, checkout, Saved Order, kas, RLS, idempotency, concurrency).
  - `supabase/tests/hosted_phase45_attendance_test.mjs` — 29/29 lulus pada 16 November 2026 dengan kontrak PIN baru (`npm run test:hosted:phase45`).
  - `supabase/tests/hosted_pk06a_concurrency_test.mjs` — 9/9 lulus pada 16 November 2026: hitungan PIN berhenti di 5 pada 10 permintaan paralel (karyawan non-akun dan akun email), PIN benar saat terkunci ditolak, bukti sekali pakai pada dua pemanggil paralel, clock-in tepat satu catatan, dan klaim `amr` password terbaca dari JWT (`npm run test:hosted:pk06a` dengan `APPROVE_SMOKE_TULIS=1`).
  - `supabase/tests/hosted_phase3_enforce_test.mjs` — 9/9 lulus: `open_cash_shift`, `create_transaction_with_items`, `convert_held_order_to_sale` ditolak `0A000`; jalur v2 (checkout, replay idempoten, close shift) tetap berfungsi; insert `completed` tanpa register/shift ditolak trigger.
  - `supabase/tests/hosted_pk06a_cleanup_ids.mjs` — pembersih fixture per ID untuk sisa run yang cleanup-nya gagal; hanya menyentuh ID yang diberikan.
  - `supabase/tests/hosted_pk02_shift_close_test.mjs` — 18/18 lulus pada 17 November 2026 (PK-02 Fase B): PIN salah/tanpa bukti/tujuan salah, alasan selisih `23514` dengan bukti tetap hidup, snapshot = `close_report.cash`, cetak ulang identik + koreksi pasca-tutup terpisah, replay idempoten + payload beda `23505`, dua tutup paralel, dua pemakai bukti paralel, tutup paksa + penolakan kasir, stub `0A000` + UPDATE langsung ditolak, TTL 10 menit/60 detik, dan penjualan bersamaan tutup.
  - `supabase/tests/hosted_pk02_cleanup_ids.mjs` — pembersih fixture per ID untuk sisa run PK-02 (urutan FK benar; tidak memaksa baris ledger append-only).
- Verifikasi pasca-push M2D: 8 kolom dan 2 indeks baru ada; 18 fungsi
  baru/terganti terdeteksi; trigger `trg_guard_closed_cash_shift`,
  `guard_expense_fund_source`, dan `guard_expense_drawer_refund` enabled;
  RLS, empat policy, dan grant tabel `daily_expenses` tidak berubah; helper
  internal tidak executable oleh `anon` atau `authenticated`; seluruh row
  count 33 tabel tidak berubah dari baseline.
- Verifikasi pasca-push PK-03 dilakukan read-only: sembilan policy `PK03 ...`
  terpasang dan policy lama pada delapan tabel tidak tersisa; hak efektif
  tabel/kolom `anon` 0/0; `authenticated` tidak dapat SELECT atau UPDATE
  `employees.pin_hash`; `get_daily_summaries(integer)` adalah
  `SECURITY DEFINER` dengan EXECUTE bagi `authenticated` dan `service_role`
  sebagai grantee non-owner; row count 33 tabel tidak berubah. Smoke tulis dan
  uji JWT/RLS hosted dengan sesi pengguna belum dijalankan.
- Status Enforce hosted: `all_require_shift=true`, `enforce_trigger=true`, `compat_trigger=false`, `compat_fns=0`.
- Baseline hosted sebelum smoke M2C/M3: 4 organization, 4 store, 4 profile, 4 auth user, 7 produk, 12 kategori, 0 karyawan, 0 attendance, 0 assignment, 2 transaksi, 4 register. Setelah smoke M2C/M3: 3 transaksi, 1 shift, 1 movement, 1 pengeluaran, 10 entri ledger.
- Cleanup: `supabase/tests/hosted_qa_cleanup.mjs` melaporkan "Tidak ada fixture QA tertinggal." Semua fixture pengujian ini sudah dihapus dan row count kembali ke baseline.
- Keterbatasan: verifikasi hosted di atas adalah test SQL/HTTP langsung. Klik nyata pada perangkat Android belum dilakukan.
- Smoke jalur tulis M2C/M3 hosted sudah dijalankan 2026-11-12: buka shift, penjualan tunai 110000, pengeluaran 25000, kas masuk 50000, tutup shift dengan selisih -1000. Semua trigger insert/close berhasil, rekonsiliasi shift `balanced = true`, isolasi tenant runtime terbukti (tenant lain 0 baris), dan non-member ditolak `42501`. Sisa data permanen: 1 transaksi, 1 item, 1 shift, 1 movement, 1 pengeluaran, 6 entri ledger, 4 baris idempotency, 7 baris activity log. Trigger void dan delete pengeluaran belum dijalankan pada smoke.

### PIN bawaan 123456 (H1a, 25 November 2026)

`20261124000000_phase2_20_default_pin.sql` menambahkan:

- `user_pins.is_default BOOLEAN NOT NULL DEFAULT FALSE`: penanda PIN masih
  bawaan 123456. Baris lama tetap `FALSE`, tanpa backfill (K2).
- `pin_proofs.used_default_pin` dan `pin_proofs.store_id`: PIN yang diverifikasi
  saat bukti dibuat dan cabang aktif saat itu. `private_consume_pin_proof`
  menulis `pin.default_used` bila `used_default_pin` benar dan `store_id` tidak
  NULL. Kegagalan log memunculkan warning dengan SQLSTATE dan SQLERRM tanpa
  menggagalkan aksi utama.
- `stores.show_owner_in_pos BOOLEAN NOT NULL DEFAULT TRUE`: kolom pengaturan
  (pola `auto_lock_minutes`), grant `UPDATE` kolom, dan trigger log
  `store.settings_updated`. H1 menyembunyikan Pemilik dari daftar saat nilainya
  `FALSE`. H4 membatalkan perilaku itu dan mempertahankan kolomnya.
- `private_is_weak_pin(text)`: menolak enam angka sama dan urutan naik/turun.
  Berlaku untuk PIN yang dipilih di `set_my_pin`, `change_my_pin`,
  `recover_my_pin`, `create_employee`, `set_employee_pin`, dan `reset_user_pin`.
- `get_my_pin_status()` mengembalikan `is_default`; `verify_my_pin` menyimpan
  penanda bawaan dan `current_store_id()` ke bukti.
- `ensure_owner_default_pin()`: idempoten, hanya Owner toko aktif, hanya bila
  belum ada hash, tidak menimpa PIN yang ada.
- `create_employee(p_name, p_pin)`: PIN kosong/NULL menjadi 123456,
  `pin_must_change = FALSE`. Kedua argumen tetap wajib dikirim.
- `set_employee_pin` dan `reset_user_pin` tetap memerlukan bukti `reset_pin`.
  PIN kosong/NULL memakai 123456; PIN yang diisi harus 6 digit dan tidak lemah.
  Reset selalu menetapkan `must_change = TRUE`. Respons dan log menandai
  `is_default` sesuai PIN yang dipakai; untuk akun, penanda juga disimpan di
  `user_pins`.
- `create_employee_account` menjadi 8 argumen dan `link_employee_account`
  6 argumen, dengan `p_is_default BOOLEAN DEFAULT FALSE`; overload lama dihapus.
  Default `FALSE` menjaga pemanggil lama yang tidak mengirim penanda.
- `private_device_login_subject` mengembalikan `pin_is_default`;
  `private_device_employees` mengembalikan kolom `pin_is_default`.
- Edge Function `create-employee` dan `migrate-employee`: `initial_pin` opsional
  (kosong → hash 123456, `p_is_default = true`), PIN ketikan lemah ditolak
  `400` sebelum Auth/RPC. `device-login` meneruskan `pin_is_default`.

### Perangkat terhubung otomatis (H2, 25 November 2026)

`20261126000000_phase2_22_device_auto_register.sql` menambahkan:

- `private_has_fresh_password_amr(p_max_seconds INTEGER DEFAULT 300)`:
  versi boolean dari `private_assert_password_amr`. Mengembalikan `TRUE`
  hanya bila klaim `amr` memuat method `password` dalam jendela waktu itu.
  `REVOKE ALL ... FROM PUBLIC, anon, authenticated` sebelum grant internal
  (pelajaran PK-06a/H1: default privilege Supabase memberi `anon` EXECUTE).
- `register_device(p_name TEXT, p_token_hash TEXT)` tetap dua parameter lewat
  `CREATE OR REPLACE`, sehingga ACL `authenticated` lama bertahan. Perubahan:
  - Tanpa kata sandi segar, pendaftaran diizinkan hanya bila pemanggil Owner,
    **seluruh usaha** belum punya perangkat aktif di cabang mana pun (K14),
    dan `stores.onboarding_completed_at` cabang aktif `>= now() - 30 menit`
    (K3). Selain itu `RAISE 'Masuk ulang dengan kata sandi'` (SQLSTATE 42501).
  - `p_name` NULL/kosong = nama otomatis `Perangkat N · [organizations.name]`
    (`left(...,60)` lalu `btrim`; fallback `stores.name` bila nama usaha
    kosong). N = nomor terkecil ≥1 yang belum dipakai perangkat aktif cabang
    itu, dibandingkan dengan `lower(btrim(name))` seperti unique index
    `idx_registered_devices_active_name`.
  - `FOR UPDATE` mengunci baris `organizations` bila ada, lalu baris `stores`
    cabang aktif, sebelum cek AMR, K3/K14, batas laju, dan penomoran.
  - `p_name` diisi: 1–60 karakter. Batas laju tetap.
  - `store_activity_log` mencatat `'device.registered'` pada perangkat baru
    dengan `detail = {name, path: 'password' | 'first_device'}`.
  - Respons menjadi `{device_id, name}` (dulu `device_id` saja).

### Pengelolaan perangkat lintas cabang (K51, D1)

Migration `20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql`:

- `list_devices(p_store_id UUID DEFAULT NULL)` mengembalikan
  `(id, name, created_at, last_used_at, store_id, store_name)` untuk perangkat
  yang belum dicabut. Daftar dibatasi ke cabang aktif di organisasi saat ini
  tempat akun berperan Pemilik. Filter cabang di luar cakupan ditolak
  (`42501`). Panggilan tanpa argumen tetap didukung lewat parameter default.
- `revoke_device(p_device_id UUID)` dan `unlock_device(p_device_id UUID)` memakai
  peran Pemilik di cabang perangkat. Sesi harus aktif dan klaim kata sandi
  maksimal 300 detik. Perangkat yang tidak tersedia atau di luar wewenang
  mendapat `42501` dengan pesan yang sama. Cabut memakai bucket `admin` per
  cabang perangkat dan mencabut sesi perangkat. Buka blokir membersihkan
  blokir dan hitungan perangkat.

### Sesi kasir dan daftar pengawas (H3)

`20261127000000_phase2_23_device_supervisor_flag.sql` membuat ulang
`private_device_employees(uuid)` untuk menambah `can_supervise boolean`.
Nilai `true` berlaku untuk Pemilik atau peran dengan `shift.manage` di
cabang perangkat; peran pada cabang lain tidak dihitung. Filter anggota,
`show_owner_in_pos`, urutan nama, dan `pin_is_default` tetap berlaku.
Fungsi menolak EXECUTE dari PUBLIC, `anon`, dan `authenticated`; jalur Edge
memakai `service_role`. Tidak ada DML, tabel baru, perubahan RLS, atau fungsi baca baru.

`device-employees` meneruskan boolean itu dan `store_id` hasil pemeriksaan
token. K5-email menggunakan `store_id` untuk memeriksa `stores.owner_id`
dengan sesi terpisah, sebelum mengganti sesi aktif. Pada H3, K17 hanya memakai
status register terpilih, dan D2 masih membatasi satu shift terbuka per
pengguna. D20 mengganti aturan ini. Lihat [paket review H3](H3_DB_PUSH_REVIEW.md).

### Laci bersama (H3R-a)

`20261128000000_phase2_24_shared_register_shift.sql` menerapkan D20 dan sudah
terpasang di Etoong Dev. Satu shift terbuka per register; indeks per pembuka
dihapus. Login, cabang aktif, register aktif, dan `pos.sell` tetap diperiksa saat
jual; `transactions.cashier_id` tetap orang yang login. `opened_by` dan
`closed_by` tetap dicatat. Kas masuk/keluar tetap perlu `shift.cash_movement`.

- `preview_shift_close` dan `close_cash_shift_v3`: `shift.close` di cabang
  aktif. Penutupan memakai bukti `close_shift` sekali pakai, atau
  `force_close_shift` bila bukti biasa tidak tersedia. Alasan tambahan lama
  opsional dan tetap dicatat bila diisi. Alasan selisih tetap wajib bila ada
  selisih; laporan tutup tetap beku. `closed_at` diambil setelah kunci laci
  diperoleh agar pengeluaran yang masuk laporan tidak dihitung sebagai
  koreksi setelah tutup.
- `get_active_cash_shift_v2`, `get_cash_shift_summary_v2`, dan
  `get_shift_close_report`: data lengkap bagi `shift.open`, `shift.close`,
  `reports.view`, atau `shift.manage`. Status aktif menambah `is_stale` bila
  tanggal buka di Asia/Jakarta sebelum tanggal server hari ini. Pengguna tanpa
  izin baca lengkap masih mendapat payload status minimal pada RPC aktif.
  `ledger_check` hanya untuk `reports.view`.
- `record_expense_v1` punya satu signature dengan `p_register_id UUID DEFAULT
  NULL` di akhir; panggilan lama tetap cocok. Kedua sumber dana butuh laci
  terbuka: register yang diminta, atau tepat satu laci terbuka di cabang bila
  register tidak dikirim. Helper `resolve_expense_shift` tetap privat.
- Penghapusan pengeluaran laci mengembalikan kas ke shift asal bila terbuka,
  lalu ke shift terbuka di register asal, lalu ke satu-satunya laci terbuka di
  cabang. Izin `expenses.manage` tetap. Void pasca-tutup mendahulukan laci
  transaksi, bukan laci pembuka atau pelaku void.
- Ledger dan trigger ledger, RLS tabel, snapshot laporan, dan
  `get_cash_shift_summary` versi lama tidak berubah. `can_supervise` masih
  tersedia untuk klien lama dan tidak lagi diperlukan oleh alur D20.

Lihat [paket review `db push`](SHARED_REGISTER_SHIFT_DB_PUSH_REVIEW.md) untuk
ACL sebelum/sesudah dan urutan rilis.

### Penjagaan laci dan daftar perangkat (H4)

`20261129000000_phase2_25_register_opener_guard.sql` terverifikasi lokal di
Fase A. Server memeriksa `cash_shifts.opened_by` saat membuat penjualan baru,
membayar pesanan tersimpan, mencatat kas masuk/keluar, dan memilih laci untuk
pengeluaran baru. Izin tiap operasi tetap wajib. Tanpa `p_register_id`,
`record_expense_v1` memakai satu-satunya laci terbuka yang dibuka pelaku di
cabang aktif. Dua laci milik pelaku memerlukan register. Kedua sumber dana
memakai resolver yang sama. Pengulangan permintaan lama dengan bukti
idempotensi yang cocok tetap bisa membaca hasilnya tanpa pencatatan ulang.

Pemegang `shift.close` tetap bisa melihat status, ringkasan, pratinjau, dan
laporan serta menutup laci orang lain di cabang aktif. Penghapusan pengeluaran
dan void mengikuti laci asal sesuai izin koreksi serta mencatat pelaku.
Indeks unik per register tetap berlaku dan satu orang boleh membuka beberapa
laci berbeda. `set_register_active` menyerialkan perubahan status per cabang
dan menolak penonaktifan laci aktif terakhir dengan `23514`.

`private_device_employees(uuid)` memasukkan Pemilik ke daftar tanpa membaca
`show_owner_in_pos`. Fungsi mengirim `locked_until TIMESTAMPTZ` dari
`user_pins` selama kunci masih berlaku, dan `NULL` setelahnya. ACL fungsi
dibuat ulang untuk `service_role` dengan hak klien tetap tertutup. Edge
`device-employees` meneruskan batas waktu sebagai ISO 8601 atau `null`.
Penetapan laci perangkat di server ditunda. Lihat [paket review H4](REGISTER_OPENER_GUARD_DB_PUSH_REVIEW.md).

### Kode pasang perangkat (H5a)

`20261201000000_phase2_27_device_pairing_codes.sql` sudah di `Etoong Dev`
(Fase B, 27 November 2026); verifikasi baca-saja, smoke hosted a–j, dan suite
regresi lulus. `device_pairing_codes` menyimpan SHA-256 kode (unik), cabang, pembuat,
masa berlaku 48 jam, status pencabutan/pemakaian, dan ID perangkat hasil
penukaran. RLS aktif; role API tidak punya hak tabel langsung.

- `create_pairing_code(uuid)` meminta sesi aktif dan klaim kata sandi usia
  maksimal 300 detik. Hanya Pemilik cabang aktif. Kunci baris cabang menjaga
  batas lima kode aktif. Pembuatan berbagi bucket `admin` 10/jam per cabang
  dengan `register_device`. Hanya respons pembuatan membawa kode `ABC-DEF`.
- `list_pairing_codes(uuid)` mengembalikan ID dan waktu kode aktif.
  `revoke_pairing_code(uuid)` idempoten dan mencatat audit hanya jika status
  berubah. Keduanya hanya untuk Pemilik, tanpa kata sandi segar.
- `private_redeem_pairing_code(text,text)` hanya untuk `service_role`. Kunci
  kode lalu cabang, periksa pembuat masih Pemilik, lalu buat perangkat dan
  tandai kode terpakai dalam satu transaksi. Status gagal selalu `{"ok":false}`.
  Audit tidak menyimpan kode atau hash. Perangkat tidak diikat ke laci server.
- `private_insert_registered_device` dipakai penukaran dan `register_device`.
  Pendaftaran lama mempertahankan nama otomatis maupun manual, bentuk hasil,
  izin, batas laju, dan jalur `password`/`first_device`.
- `security_rate_limits_kind_check` menerima `pair_ip` dan `pair_global`.
  Edge `device-pair` menghitung keduanya sebelum membaca body: 5/IP dan
  100 global per jendela tetap 900 detik. IP kosong memakai bucket `unknown`.

Lihat [bukti Fase B](DEVICE_PAIRING_CODES_DB_PUSH_REVIEW.md#bukti-fase-b).

### Karyawan di beberapa cabang (H6a)

`20261202000000_phase2_28_employee_multi_branch_access.sql` terverifikasi lokal di
Fase A (tanpa perubahan Edge Function). Menghapus guard satu cabang untuk peran
Kasir dan menyelaraskan akses cabang melalui `store_members`:

- `private_sync_employee_branch_access(uuid)`: fungsi privat (`REVOKE ALL` dari
  `PUBLIC`, `anon`, `authenticated`, `service_role`) yang mengaktifkan
  `store_members` di setiap `employee_branch_assignments` aktif sesuai peran
  cabang asal (untuk karyawan internal aktif) dengan `invited_by = NULL`
  (sinkronisasi sistem, bukan undangan pengguna) dan menonaktifkan cabang lain
  yang penugasannya dicabut. Baris Pemilik (`stores.owner_id` / peran `owner`)
  dan akun non-internal tidak pernah disentuh. Mengembalikan array cabang yang
  dicabut (K25).
- `private_revoke_user_device_sessions(uuid, uuid[], uuid)`: fungsi privat
  (`REVOKE ALL` dari `PUBLIC`, `anon`, `authenticated`, `service_role`) untuk
  mencabut sesi perangkat pengguna pada daftar cabang tertentu (`auth.sessions`
  best-effort dan `registered_device_sessions.revoked_at`).
- `upsert_store_member(text, text)`, `create_employee_account` (12-arg),
  `activate_employee_account(uuid, uuid, uuid)`, dan
  `update_employee_access(uuid, uuid, text, uuid[])`: dibuat ulang dari versi
  terakhir tanpa pembatasan Kasir satu cabang. Jika `update_employee_access`
  mengubah peran (`v_new_role` tidak NULL dan berbeda dari `v_target_role`),
  pemanggil wajib memegang `staff.manage` di seluruh cabang asal, penugasan
  aktif, dan cabang tujuan — termasuk saat `p_branch_ids` NULL (K27).
  `update_employee_access` dan `activate_employee_account` memanggil
  `private_sync_employee_branch_access`; pencabutan cabang di
  `update_employee_access` langsung mencabut sesi perangkat di cabang tersebut
  (K25; laci terbuka tetap ada) serta mencatat `branches_granted` dan
  `branches_revoked` di audit.
- `deactivate_employee_account(uuid, uuid, uuid)`: menonaktifkan `store_members`
  pengguna di seluruh cabang (kecuali baris Pemilik) dan mencabut sesi
  perangkatnya di seluruh cabang.
- `private_device_bind_session(uuid, uuid, uuid)`: setelah binding berhasil,
  mencabut sesi perangkat pengguna yang sama pada perangkat milik cabang **lain**
  (K24), tanpa menyentuh perangkat lain di cabang yang sama. Berlaku untuk
  semua akun termasuk Pemilik.
- Backfill K23 idempoten menyinkronkan penugasan multi-cabang yang sudah ada.
  Laci terbuka di cabang lain tidak menghalangi Buka Kasir di cabang perangkat
  (K26). Lihat [paket review H6a](EMPLOYEE_MULTI_BRANCH_ACCESS_DB_PUSH_REVIEW.md).

### Wizard cabang baru dan salin katalog (H6b-a)

`20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql` terverifikasi lokal di
Fase A (server saja, tanpa perubahan Flutter atau Edge Function):

- `create_branch`: signature 5-arg lama (`TEXT, TEXT, TEXT, TEXT, BOOLEAN`) di-drop
  dan diganti signature 9-arg dengan 4 parameter opsional di akhir (`p_province`,
  `p_city`, `p_tax_enabled`, `p_tax_rate`, semua `DEFAULT NULL`). Nilai pajak yang
  `NULL` meniru cabang aktif pemanggil (`current_store_id()`); nilai pajak eksplisit
  divalidasi rentang 0–100 dan maksimal 2 desimal. `p_city` mensyaratkan
  `p_province` terisi; teks kosong menjadi `NULL`. Panggilan 5 named argumen build
  lama tetap kompatibel, termasuk kode jenis usaha lama (`canonical_business_type_code`),
  `REG-01`, anggota Pemilik, template `apply_business_template()`, `onboarding_state`
  `'ready'`, dan log `branch.created`. Trigger `guard_store_tax_permission` dan
  `log_store_settings_change` hanya berjalan pada `UPDATE` tabel `stores`, sehingga
  `INSERT` lewat `create_branch` lolos dan diaudit via `branch.created`. Hak
  eksekusi tetap hanya `authenticated`.
- `pk08_guard_product_status()` & `sync_product_category()`: diperbarui agar saat GUC
  transaksi-lokal `etoong.catalog_copy_rpc = 'on'`, salinan produk nonaktif tidak
  memicu log `product.deactivated` dan produk berkategori nonaktif satu organisasi
  tetap dapat disalin. Kedua fungsi trigger tetap `REVOKE ALL` dari semua peran API.
- `copy_catalog(uuid, uuid)`: RPC `SECURITY DEFINER` (`authenticated` saja) untuk
  menyalin seluruh produk sumber (aktif & nonaktif) satu organisasi ke cabang tujuan
  yang masih kosong dengan `current_stock = 0` dan nol baris `stock_movements`.
  Mensyaratkan sesi perangkat aktif (`private_assert_session_active()`), peran
  Pemilik di kedua cabang, dan kedua cabang aktif. Mengunci kedua baris `stores`
  dalam urutan UUID (`FOR SHARE` sumber, `FOR UPDATE` tujuan), menolak `23514` bila
  tujuan sudah berisi produk non-salinan, bersifat idempoten lewat entri
  `catalog.copied` di `store_activity_log`, dan menyalin `image_url` (berdasarkan
  bukti bahwa belum ada bucket Storage privat per `store_id`). Lihat
  [paket review H6b-a](BRANCH_WIZARD_AND_CATALOG_COPY_DB_PUSH_REVIEW.md).

### Laci terbuka dan WhatsApp pemilik (L2 dan L3)

`20261204000000_phase2_30_open_shifts_overview_and_owner_whatsapp.sql` (sudah diterapkan di `Etoong Dev` lewat Fase B gabungan, 30 November 2026) menambah:

- `list_open_shifts(uuid[] DEFAULT NULL)`: RPC baca `STABLE` dan `SECURITY DEFINER`, hanya `authenticated`. Setelah pemeriksaan sesi, fungsi membatasi hasil ke cabang aktif dalam organisasi cabang aktif pemanggil dengan `reports.view` atau `shift.manage`. ID masukan di luar lingkup diabaikan. Hasil hanya memuat identitas cabang, laci, shift, pembuka, dan waktu buka tanpa angka kas, catatan, atau email. `is_stale` mengikuti tanggal server di Asia/Jakarta. Policy `cash_shifts` tetap berlaku seperti sebelumnya.
- `profiles.whatsapp TEXT NULL`, dengan CHECK `profiles_whatsapp_format` (`whatsapp IS NULL OR whatsapp COLLATE "C" ~ '^(08|[+]?62)[0-9]{8,13}$'`) untuk nomor sudah ternormalisasi tanpa spasi atau tanda hubung. `private_normalize_indonesian_phone` tetap mencabut `EXECUTE` dari seluruh peran API (`REVOKE ALL`) dan hanya dipanggil sebagai pemilik fungsi oleh `handle_new_user` dan `private_normalize_employee_profile` (`SECURITY DEFINER`). `handle_new_user` mengisi dari metadata `whatsapp` untuk akun biasa; input kosong atau tidak valid menghasilkan `NULL`. Akun internal dan pendaftaran dari build lama tetap didukung. `private_normalize_employee_profile` memakai aturan nomor yang sama dan tetap menolak nomor karyawan yang salah.
- Policy baca profil yang berlaku tetap `auth.uid() = id`. PGlite menguji dengan SELECT tingkat tabel untuk `authenticated`: pemilik baris dapat membaca nomornya; anggota dan karyawan lain tidak melihat baris. Hak UPDATE `authenticated` dipersempit ke `full_name`, jadi `whatsapp` hanya ditulis trigger daftar atau `service_role`; PGlite membuktikan `UPDATE full_name` oleh `authenticated` tetap berhasil, pemanggilan `private_normalize_indonesian_phone` oleh `authenticated` ditolak `42501`, dan UPDATE WhatsApp oleh pemilik ditolak `42501`.

Lihat [paket review L2 dan L3](OPEN_SHIFTS_OVERVIEW_AND_OWNER_WHATSAPP_DB_PUSH_REVIEW.md).

### Log aktivitas Owner (L4)

`20261205000000_phase2_31_activity_log_overview.sql` sudah diterapkan di `Etoong Dev` pada 30 November 2026 (Fase B gabungan bersama `20261204000000`; riwayat migration `44` terakhir `20261205000000`, `43` tabel publik, `222` definisi fungsi / `221` nama unik, `37` policy, `49` trigger, MD5 `handle_new_user` `253461ee19fc0a46150e527e9bd225c9`):

- `list_activity_log(p_store_ids UUID[] DEFAULT NULL, p_actor_id UUID DEFAULT NULL, p_actions TEXT[] DEFAULT NULL, p_before_created_at TIMESTAMPTZ DEFAULT NULL, p_before_id UUID DEFAULT NULL, p_limit INTEGER DEFAULT 50, p_exclude_actions TEXT[] DEFAULT NULL)`: RPC baca `STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`, `EXECUTE` hanya `authenticated` di antara peran API. Memeriksa `private_assert_session_active()` dan `auth.uid() IS NOT NULL`.
- Membatasi hasil pada cabang aktif dalam `current_organization_id()` yang memiliki `reports.view` (`private_has_store_permission`). Jika `p_store_ids` diisi, diiriskan dengan cabang berizin; ID tidak berizin atau lintas organisasi diabaikan diam-diam. `p_exclude_actions` mengecualikan aksi tertentu di server sehingga filter *Lainnya* dapat mengambil aksi tak terpetakan lintas halaman secara utuh.
- Paginasi keyset `(created_at, id) < (p_before_created_at, p_before_id)` dengan urutan `created_at DESC, id DESC`; pasangan `before` tidak lengkap ditolak `22023`, `p_limit` dirapikan ke `1..100` (default `50`). `actor_name` mengambil paling banyak satu baris `employees` per pelaku melalui `LEFT JOIN LATERAL` (prioritas aktif, lalu `created_at DESC, id DESC`) agar tidak menggandakan baris maupun merusak kursor keyset, atau `profiles.full_name` (keduanya tanpa `@`).
- Audit seluruh `INSERT INTO public.store_activity_log` membuktikan tidak ada nilai kredensial mentah di `detail`. RPC tetap menerapkan pelucutan defensif untuk key sensitif (`pin`, `pin_hash`, `hash`, `password`, `phone`, `whatsapp`, `email`, `token`, `secret`, `otp`, serta `code` kecuali pada `register.created`/`register.updated`).
- Bukti `EXPLAIN ANALYZE` pada 5.000 baris uji menunjukkan `(store_id, created_at DESC, id DESC)` tidak dipilih perencana kueri untuk `store_id = ANY(...)`; indeks `idx_store_activity_log_store` yang sudah ada tetap dipakai sehingga tidak ada indeks baru.

Lihat [paket review L4](ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md).

### Struktur per peran (R1–R4, Fase A lokal, 1 Desember 2026)

`20261206000000_phase2_32_owner_off_outlet_devices_and_business_overview.sql` terverifikasi lokal di Fase A dan diterapkan ke `Etoong Dev` pada 2 Desember 2026 (lihat bukti Fase B pada paket review):

- `private_device_employees(p_device_id)`: mengecualikan anggota/pemilik yang `private_store_role_of(store, user) = 'owner'` (termasuk `stores.owner_id`, `organization_members owner/admin`, dan `store_members owner`). Signature dan 6 kolom keluaran tetap.
- `private_device_login_subject(p_device_id, p_user_id)`: mengembalikan `eligible = FALSE` bila peran pengguna pada cabang perangkat adalah `'owner'`, sehingga `device-login` dan `private_device_align_store` menolak seragam tanpa membocorkan status Pemilik.
- Pencabutan sesi idempoten di blok `DO $$`: setiap `registered_device_sessions` aktif milik akun `'owner'` pada cabang perangkatnya dicabut melalui `private_revoke_user_device_sessions`.
- `get_business_overview(p_days INTEGER DEFAULT 7)`: RPC baca `STABLE SECURITY DEFINER`, `search_path = pg_catalog, public`, `EXECUTE` hanya `authenticated` di antara peran API. Memeriksa `private_assert_session_active()`, membatasi ke cabang aktif dalam `current_organization_id()` yang dapat diakses dan memiliki `reports.view`, menjepit `p_days` `1..31`, menghitung hari & rentang dengan zona `Asia/Jakarta` serta definisi penjualan bersih identik dengan `get_daily_summaries` (subtotal minus diskon, void pada tanggal void). Mengembalikan `generated_at`, `days`, `totals`, dan daftar `stores` berikut deret `daily`, `open_shift_count`, `stale_open_shift_count` (`list_open_shifts`), dan `low_stock_count` (`is_active AND track_stock AND current_stock <= min_stock`), tanpa nominal kas laci.
- Edge `create-employee`: menolak peran `'staff'` di `allowedRoles` (hanya `manager`, `cashier`, `warehouse`). `link_employee_account` serta seed `store_role_permissions` `'staff'` tetap utuh sementara sesuai K50.

Lihat [paket review `db push`](ROLE_WORKSPACES_DB_PUSH_REVIEW.md).

### Pemantauan Pemilik dan laporan laci (Fase 2, lokal)

[`20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql`](../supabase/migrations/20261207000000_phase2_33_owner_monitoring_logs_and_shift_reports.sql) menambah objek berikut. Fungsi memakai `SECURITY DEFINER` dan `search_path = pg_catalog, public`; kedua fungsi trigger tidak dapat dieksekusi peran API, dan ketiga RPC baru hanya untuk `authenticated`. RPC memeriksa `private_assert_session_active()`.

| Objek | Kontrak |
|---|---|
| `private_log_device_login()` / `log_device_login` | `AFTER INSERT` pada `registered_device_sessions`: `employee.device_login`, outlet dan nama perangkat, aktor `NEW.user_id`. Kesalahan tulis log memberi peringatan tanpa menggagalkan binding. |
| `private_log_attendance()` / `log_attendance_clock_in`, `log_attendance_clock_out` | `AFTER INSERT` dan `AFTER UPDATE` hanya saat `clock_out` berubah dari NULL ke nilai. Aksi `attendance.clocked_in` / `attendance.clocked_out`, aktor pengguna karyawan atau `auth.uid()`, tanpa detail. Kesalahan log tidak membatalkan absensi. |
| `log_cashier_exit()` | Hanya mencatat `employee.cashier_exit` dari JWT dengan sesi perangkat aktif milik pemanggil. `security_rate_limits` menerima `cashier_exit`; batas tetap 30 per pengguna per jam, kelebihan diabaikan. |
| `list_cash_shift_reports(uuid[], date, date, timestamptz, uuid, integer)` | Cakupan `list_open_shifts` (`reports.view` atau `shift.manage`). Tanggal buka WIB dalam rentang, ditambah shift terbuka lama bila rentang memuat hari ini. Urutan `opened_at DESC, id DESC`, pasangan kursor wajib lengkap (`22023`), bawaan 30 dan batas `1..100`. Nama tanpa `@`; nominal dari kolom server, termasuk snapshot kas shift tertutup. |
| `list_product_category_usage()` | Kategori organisasi × outlet aktif yang dapat dilihat melalui `products.manage`, `reports.view`, atau `inventory.view`. Mengembalikan hitungan aktif/total, termasuk kategori tanpa produk dan grup `category_id = NULL`. |
| `list_activity_log(...)` | Signature, izin, dan paginasi tetap. `detail.register_code` berasal dari sumber register/shift tepercaya di outlet yang sama. |
| `list_organization_branches()` | Seluruh cabang aktif & nonaktif organisasi pemanggil (`id, name, address, phone, province, city, is_active, business_type_code, created_at`), urut aktif dulu lalu nonaktif. Wajib `private_assert_session_active()` dan `organization_role_of IN ('owner', 'admin')`; `EXECUTE` hanya `authenticated`; `list_authorized_branches()` tetap tidak diubah. |
| `ensure_default_register_for_store()` & backfill K2 | Fungsi trigger laci bawaan (tanpa `EXECUTE` klien) kini memakai nama `'Laci 1'` pada `REG-01`. Backfill `UPDATE public.registers SET name = 'Laci 1' WHERE code = 'REG-01' AND name = 'Kasir Utama'` membiarkan laci yang sudah dinamai ulang oleh pengguna (`0` log audit). `list_stale_unverified_accounts(INTEGER)` (tetap hanya `service_role`) menerima `'Kasir Utama'` maupun `'Laci 1'`. |

Lihat [paket review Fase B](OWNER_MONITORING_LOGS_AND_SHIFT_REPORTS_DB_PUSH_REVIEW.md).

### Pembaruan wilayah outlet pada `update_branch_profile` (UI-4 / U4-3)

[`20261208000000_phase2_34_update_branch_region.sql`](../supabase/migrations/20261208000000_phase2_34_update_branch_region.sql) mengganti overload 6 argumen `update_branch_profile` dengan satu signature 9 argumen `(p_store_id, p_name, p_address, p_phone, p_business_type, p_inventory_enabled, p_province DEFAULT NULL, p_city DEFAULT NULL, p_set_region DEFAULT FALSE)` (`SECURITY DEFINER`, `search_path = pg_catalog, public`, `REVOKE ALL FROM PUBLIC, anon`, `GRANT EXECUTE TO authenticated`), tanpa menambah fungsi baru (tetap `229` pada snapshot fresh / `228` pada hosted):

- Bila `p_set_region = FALSE` (termasuk panggilan 6 argumen klien lama), kolom `province` dan `city` lama dipertahankan.
- Bila `p_set_region = TRUE`, `province` dan `city` dibersihkan dengan `btrim`, dibatasi maksimal 100 karakter, dan kota tanpa provinsi ditolak (`22023`), lalu disimpan (`NULL` menghapus wilayah) dan dikembalikan di JSON hasil tanpa mengubah hak akses, validasi jenis usaha, maupun log `branch.profile_updated`.
- `private_assert_session_active()` dijalankan sebelum pemeriksaan peran. Sesi perangkat yang dicabut mendapat `42501`, termasuk bila pengguna adalah Pemilik. Paket ISO-1 menambah regresi PGlite untuk jalur ini tanpa mengubah migrasi UI-4.
- Verifikasi hosted setelah deploy bersama ISO-1 menemukan satu overload sembilan argumen. ACL-nya mengikuti keputusan G0 di bawah.

### ISO-1: kategori produk dan karyawan per outlet

[`20261209000000_phase2_35_outlet_isolation.sql`](../supabase/migrations/20261209000000_phase2_35_outlet_isolation.sql) mewajibkan `product_categories.store_id`. FK komposit `(store_id, organization_id)` ke `stores(id, organization_id)` menjamin kedua identitas konsisten dan meneruskan perubahan/penghapusan store. Nama unik dengan kunci `(store_id, lower(btrim(name)))`; RLS SELECT memakai `current_store_id()` yang memvalidasi akses ke outlet. Mutasi kategori tetap lewat RPC dengan `products.manage`. Produk boleh tanpa kategori. Bila terisi, FK komposit dan `sync_product_category` mencegah rujukan ke outlet berbeda (`22023`).

Backfill berjalan dalam satu transaksi dan menjaga ID kategori asli serta teks `products.category`. Kategori yang dipakai produk berada di outlet pemakai terbanyak; seri memakai `stores.created_at` lalu `id`. Outlet pemakai lain menerima salinan nama/status dan ID produknya dipetakan ulang. Kategori yang belum dipakai masuk ke outlet pertama usaha dengan urutan yang sama. Outlet aktif tanpa kategori memakai template jenis usahanya bila `business_type` terisi. Produk dan kategori yang sudah ada tetap dipertahankan.

`create_branch`, `save_business_info`, dan perubahan jenis usaha memakai `apply_business_template` untuk outlet tujuan. `copy_catalog` memetakan nama ke kategori di tujuan dan membuat kategori yang belum ada dengan status dari sumber. RPC klien mempertahankan nama dan parameter. `list_product_category_usage()` mempertahankan lima kolom lama dan menambah `category_name` dan `category_is_active` untuk daftar per outlet. Pemeriksaan kategori di `list_stale_unverified_accounts` tetap berlaku karena `organization_id` dipertahankan. Laporan produk terlaris yang ada mengelompokkan `transaction_items.product_name`; laporan biaya memakai kategori pengeluaran, terpisah dari kategori produk.

`list_team_members` menampilkan outlet asal dan penugasan aktif. `list_employees_for_attendance` sudah memakai cakupan itu. `list_employee_branches` membatasi pembacaan non-Pemilik ke outlet aktif. `assign_employee_branch` hanya mengizinkan Pemilik (termasuk admin usaha) menambah penugasan lintas outlet baru; identitas, NIP, dan PIN tetap satu.

#### ACL RPC klien (G0, 4 Desember 2026)

Gate hosted: `authenticated` punya `EXECUTE`, `anon` tidak, dan tidak ada grant `PUBLIC`. PO menerima grant `service_role` yang sudah ada. Verifikasi menemukan grant tersebut pada `update_branch_profile` (9 argumen), `create_branch`, dan `save_business_info`. Grant ini tidak menambah akses bisnis tanpa user: dua RPC cabang menolak `auth.uid()` kosong, dan `save_business_info` melakukan pemeriksaan yang sama melalui `assert_business_owner()`. Ketiganya tetap memeriksa izin Pemilik. Sepuluh RPC kategori dan karyawan lainnya yang diperiksa hanya memberi `EXECUTE` kepada `authenticated` di antara role API. Di katalog hosted, 109 dari 130 fungsi `SECURITY DEFINER` yang bisa dieksekusi `authenticated` juga memberi `EXECUTE` ke `service_role`.

UI-4 dan ISO-1 dipasang bersama dari satu backup; lihat [hasil hosted](QUALITY.md#hasil-hosted). Keputusan G0 tidak mengubah ACL atau migrasi yang sudah terpasang.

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
