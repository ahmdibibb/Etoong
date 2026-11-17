# PK-04a — Rancangan Fase A0

Penegakan role di server: `S-06`, `S-07`, `S-08`, `S-09`, `S-14`, plus bukti PIN
untuk void transaksi (tugas baru T8) dan Flutter minimum (T9).

Status dokumen: **rancangan Fase A0 yang disetujui dan telah diterapkan pada
Fase A dan Fase B**. Migration dipasang ke `Etoong Dev` pada 17 November 2026
setelah approval tertulis untuk push dan smoke tulis.

Rujukan: `docs/plan_n_tasks.md` PK-04 (baris 364–384),
`docs/PRODUCT_BLUEPRINT.md` 3.3/3.4, `D-08`, `D-09`, `D-13`, `S-06`…`S-14`,
Lampiran B, `docs/PK02_DESIGN.md` (pola dokumen), dan 26 migration ter-push.

Migration baru yang direncanakan: **satu file**,
`supabase/migrations/20261118000000_phase2_14_role_enforcement.sql`.

Tidak ada migration lama yang diubah. Keadaan terakhir yang terverifikasi:
26 file, terakhir `20261117000000_phase2_13_shift_close_report.sql`,
SHA-256 `80ecf555fa0625debd8307ba1a8097a69a0a3a96388d43017251afb748844bc9`.

---

## 0. Ringkasan keputusan rancangan

| # | Butir | Keputusan penyusun | Perlu PO? |
|---|---|---|---|
| 1 | Satu migration baru | `20261118000000_phase2_14_role_enforcement.sql`, idempoten, satu transaksi | tidak |
| 2 | Urutan internal | batas role target **dulu**, seed `staff.manage` Manajer **belakangan** | tidak |
| 3 | `S-06` hapus pengeluaran | **RPC baru** `delete_expense_v1` + `REVOKE DELETE`, bukan hanya policy | ya (alternatif policy-only) |
| 4 | `S-06` kategori pengeluaran | RPC `create_expense_category_v1` / `delete_expense_category_v1` + `REVOKE INSERT/DELETE` | ya |
| 5 | `S-06` baca pengeluaran | Kasir hanya baris miliknya (`created_by = auth.uid()`); Owner/Manajer semua | ya |
| 6 | `pos.discount` | dicek di `create_transaction_with_items_internal` (satu titik, mencakup semua jalur) | tidak |
| 7 | `store.tax` | trigger `BEFORE UPDATE ON stores` pada kolom pajak | tidak |
| 8 | `products.price.edit` | trigger `BEFORE UPDATE ON products` + GUC `etoong.product_price_rpc` untuk RPC sah | tidak |
| 9 | `attendance.report` | policy baca: `attendance.report` **atau** (`attendance.view` **dan** hari ini Jakarta) | ya |
| 10 | `S-09` register | mutasi → `store.settings`; baca tetap terbuka untuk pemegang `shift.open` | ya (menyimpang dari teks T5) |
| 11 | `staff.manage` Manajer | seed + guard target pada `upsert_store_member` dan `deactivate_store_member` | tidak |
| 12 | `create_employee` / `set_employee_pin` / `assign_employee_branch` | pindah dari `attendance.manage` ke `staff.manage` | ya |
| 13 | `reset_user_pin` | **tetap** `attendance.manage` (D-13), guard target sudah ada | ya |
| 14 | Audit `S-14`/`S-08`/`D-09` | trigger + penambahan di RPC yang sudah ada | tidak |
| 15 | Void + PIN (T8) | `void_transaction_v2` baru; `void_transaction` 2-arg jadi stub `0A000` | ya |
| 16 | Paritas empat tempat | test Node baru `role_permissions_parity.test.mjs` masuk `test:pglite` | tidak |
| 17 | T9 Flutter | hanya PIN void + pemetaan `42501`/`0A000` untuk pengeluaran | tidak |

Yang **tidak** dikerjakan di paket ini: gate rute/drawer/rail (`PK-04b`), layar
Karyawan baru (`PK-06b`), batas diskon per peran (kelas 2), pemisahan
pembuat/penyetuju opname (`S-10`, kelas 2), cek akses cabang tujuan pada
`assign_employee_branch` (`S-12`, kelas 2).

---

## 1. Fakta yang berbeda dari asumsi prompt

Semua butir di bawah sudah diverifikasi ulang langsung di kode sebelum
dokumen ini ditulis.

1. **Tidak ada objek server ber-`attendance.report`.** Izin itu hanya ada di
   seed (`20261112000000`, baris 252–260). Rekap harian membaca tabel
   `attendance_records` langsung (`attendance_repository.getDailyAttendance`,
   baris 173–195), dan policy bacanya `attendance.view`
   (`20261115000000`, baris 180–190). Karena itu `attendance.report` tidak bisa
   "dipasang di RPC" — harus lewat policy baca.
2. **`reset_user_pin` sudah berbatas actor/target** (`20261116000000`,
   baris 383–455): target `owner` selalu ditolak, Manajer hanya boleh target
   `cashier|warehouse|staff`, wajib bukti `reset_pin`, dan sudah menulis
   `store_activity_log` aksi `reset_user_pin`. Yang belum ada hanyalah seed
   `staff.manage` untuk Manajer (tidak relevan untuk RPC ini karena ia memakai
   `attendance.manage`).
3. **`set_employee_pin` sudah wajib bukti PIN** `reset_pin`
   (`20261116000000`, baris 513–553), dan `create_employee` versi terakhir
   (`20261116000000`, baris 458–513) sudah memakai `attendance.manage` dengan
   PIN 6 digit.
4. **`deactivate_store_member` hanya punya satu versi** (`20261103000000`,
   baris 319–356) dan tidak pernah ditimpa migration berikutnya. Ia hanya
   menolak target `owner` dan diri sendiri; **tidak** menolak Manajer
   menonaktifkan Manajer lain. Guard ini harus ditambahkan di migration baru.
5. **`list_authorized_registers` sudah aman untuk Kasir** (`20261109000100`,
   baris 612–646): hanya `current_store_id()` + `auth.uid()`, tanpa cek role.
   Kasir memang membutuhkannya untuk membuka shift. Yang salah hanya **mutasi**
   register yang memakai `store_role_of(...) IS DISTINCT FROM 'owner'`.
6. **Policy `products` sudah memakai `products.manage`** untuk
   INSERT/UPDATE/DELETE (`20261106000000`, baris 41–64); tidak ada trigger
   harga; `REVOKE UPDATE (current_stock)` ada di `20261103000300` baris 141.
   Artinya Gudang saat ini bisa mengubah `price` karena punya `products.manage`
   — persis celah `S-07`.
7. **Validasi diskon negatif sudah ada**, bukan celah baru:
   `create_transaction_with_items_internal` menolak `p_discount_amount < 0`
   (`20261109000100`, baris 326–328) dan `discount_amount` item negatif
   (baris 345–347). Jadi `pos.discount` tinggal menambah **cek izin**; tidak
   ada perbaikan validasi yang perlu dikerjakan.
8. **Tabel `employees` belum punya kolom role maupun `user_id`.**
   Karyawan tanpa akun hanya punya `name`, `pin_hash`, `is_active`,
   `store_id`, `organization_id`. Batas "Manajer hanya Kasir/Gudang/Staf"
   karenanya **hanya bisa** ditegakkan pada `store_members` (akun terdaftar)
   lewat `upsert_store_member`/`reset_user_pin`/`deactivate_store_member`.
9. **`store_activity_log` tidak punya trigger immutability.** Append-only
   hanya dijaga grant (`REVOKE INSERT/UPDATE/DELETE`, `GRANT SELECT`,
   `20261103000000` baris 388–389).
10. **`void_transaction` sudah menulis audit** `transaction.void`
    (`20261114000000`, baris 963–969). Yang belum ada hanya bukti PIN.
11. **Policy `daily_expenses` masih `store_id = current_store_id()` untuk
    semua peran** (`complete_fresh_setup.sql` 3714–3742, berasal dari
    `archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql` 470–493).
    INSERT tidak dijaga RLS melainkan trigger GUC `etoong.expense_rpc`
    (`20261114000000`, baris 1081–1102).
12. **Tidak ada `GRANT`/`REVOKE` tabel eksplisit** untuk `daily_expenses` dan
    `expense_categories` di rantai migration aktif (dicek dengan grep seluruh
    `supabase/**/*.sql`). Di hosted, hak `authenticated` atas kedua tabel
    karenanya berasal dari *default privilege* Supabase, bukan dari migration —
    ini **harus dibuktikan** di Fase B dengan
    `has_table_privilege('authenticated', …, 'DELETE')` sebelum dan sesudah.
    Di PGlite, `phase2_baseline.sql` tidak memberi grant apa pun (0 baris
    `GRANT`/`REVOKE`), sehingga tanpa simulasi default privilege test
    pencabutan hak akan hijau bahkan sebelum migration. Karena itu test T1
    memakai hook `beforeMigrations` untuk memberi
    `GRANT SELECT, INSERT, UPDATE, DELETE ON public.daily_expenses,
    public.expense_categories TO authenticated` (meniru hosted), sehingga
    assertion `REVOKE` benar-benar merah sebelum migration.
13. **`attendance_records.date` bersifat `NOT NULL`** sejak `20261112000000`
    (baris 29–32) dan diisi trigger `sync_attendance_record_scope`. Jadi policy
    baru boleh memakai `date` langsung tanpa `COALESCE`; kolom `clock_in`
    hanya perlu dipakai bila policy harus benar untuk baris pra-migration
    (tidak ada, karena backfill sudah dilakukan di baris 21–23).
14. **PGlite berjalan sebagai superuser.** Migration dan test dijalankan oleh
    role superuser, dan `phase2_baseline.sql` tidak memberi `GRANT` apa pun.
    Konsekuensinya: `REVOKE`/`GRANT` **tidak** berpengaruh pada test yang hanya
    memakai `actAs()` (yang hanya menyetel `request.jwt.claim.sub`). Untuk
    membuktikan pencabutan hak, test wajib memakai `SET ROLE authenticated`
    (pola `phase2_data_hardening.test.mjs` baris 131–148). Ini juga berarti
    `DELETE FROM public.daily_expenses` di test lama **tetap lolos** di PGlite
    walau grant dicabut — jadi test lama tidak otomatis merah, dan justru
    karena itu jalur RPC harus diuji eksplisit.
15. **Owner meloloskan semua izin** lewat `private_has_store_permission`
    (`20261108000000`, baris 155–179: `role = 'owner' OR EXISTS ...`). Baris
    owner untuk izin baru tetap ditambahkan supaya matriks dan test paritas
    jujur, bukan karena dibutuhkan server.
16. **`store_role_permissions` global per role, bukan per toko.** Satu baris
    seed baru langsung berlaku untuk semua toko di semua tenant. Ini
    konsekuensi yang harus disebut di laporan Fase B.
17. **Baseline hosted 17 November 2026:** `store_role_permissions` 70 baris
    (owner 26, manager 23, cashier 8, warehouse 9, staff 4); 35 tabel publik;
    144 fungsi publik.
18. **Manajer sudah memegang `pos.discount`, `products.price.edit`,
    `attendance.manage`, `attendance.report`, dan `shift.manage`.**
    Menegakkan izin-izin itu tidak mengubah perilaku Manajer; yang berubah
    hanya Gudang (harga), Kasir (diskon tetap boleh), dan Staf. Owner
    meloloskan semua izin (§1 butir 15).
19. **`store_activity_log` sudah memakai 18 aksi**, bukan 12:
    `branch.created`, `branch.switched`, `expense.recorded`,
    `goods_receipt.posted`, `member.deactivated`, `member.role_set`,
    `opname.approved`, `opname.posted`, `opname.rejected`,
    `phase3.legacy_rpc_used`, `register.activated`, `register.created`,
    `register.updated`, `reset_user_pin`, `shift.cash_movement`,
    `shift.closed`, `shift.opened`, `transaction.void`
    (dihitung ulang dari 26 migration). `register.deactivated` juga muncul
    sebagai hasil `CASE`, sehingga total nilai aksi yang mungkin = 19.
20. **PGlite hanya punya 34 tabel publik dan 133 fungsi publik**, bukan 35/144
    seperti hosted. Selisih itu berasal dari objek khusus Supabase
    (mis. `pg_catalog`/`storage` helper) dan tidak boleh dipakai sebagai angka
    pembanding; hitungan hosted tetap dari Gate 1/2 Fase B.
21. **`expense_categories` di PGlite tidak punya trigger `store_id` dan tidak
    punya unique index `(store_id, name)`.** `trg_expense_category_store_id`
    hanya berasal dari `archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql`
    (baris 250–268) yang ikut di `complete_fresh_setup.sql` (baris 3497–3515)
    tetapi **tidak** ada di rantai 26 migration yang dijalankan PGlite. Karena
    itu RPC kategori baru wajib mengisi `store_id` eksplisit, dan test tidak
    boleh mengandalkan unique constraint untuk menolak nama duplikat.
22. **RLS `daily_expenses`, `expense_categories`, dan `stores` mati di PGlite
    tetapi hidup di hosted.** Di hosted ketiganya `ENABLE ROW LEVEL SECURITY`
    (complete_fresh_setup baris 3715, 3687, 351/896), sedangkan di rantai
    migration PGlite hanya `products`, `attendance_records`, `employees`,
    `store_members`, `store_activity_log`, dan tabel Phase 2/3/4/5 lain yang
    di-`ENABLE`. Konsekuensi: policy baru untuk pengeluaran/kategori **tidak
    akan ditegakkan** di PGlite bila migration tidak menyalakannya sendiri.
    Karena itu migration baru memanggil
    `ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;` dan
    `ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;`
    (idempoten; di hosted tidak mengubah apa pun).

---

## 2. Peta matriks 3.4 → izin → objek penegak

Kolom **Sebelum** = penegakan yang ada hari ini. **Sesudah** = setelah
`20261118000000`. **Dampak build lama** = perilaku aplikasi versi sekarang
terhadap server baru.

| Baris 3.4 | Fitur | Izin | Objek penegak **sebelum** | Objek penegak **sesudah** | Dampak build lama |
|---|---|---|---|---|---|
| 2 | Diskon (`pos.discount`) | `pos.discount` | tidak ada; hanya `pos.sell` di `create_transaction_with_items_internal` | cek `pos.discount` di fungsi internal bila `p_discount_amount > 0` atau ada diskon item | Kasir/Owner/Manajer tidak berubah. Build lama yang mengirim diskon dari akun tanpa izin (tidak ada di UI) ditolak `42501`. |
| 3 | Bebas pajak + alasan wajib | `pos.discount` | alasan wajib di internal (382–387); izin tidak dicek | cek `pos.discount` bila `p_is_tax_exempt` | tidak berubah untuk pemegang izin |
| 5 | Void + alasan + PIN | `pos.void` + bukti `void_transaction` | `pos.void` + alasan; **tanpa PIN** | `void_transaction_v2` + `private_consume_pin_proof(uid,'void_transaction')` | **build lama gagal `0A000`** sampai upgrade (T9) |
| 13 | Kelola register | `store.settings` (mutasi), `shift.manage` (layar) | cek role `owner` di `create_register`/`update_register`/`set_register_active` | `require_store_permission(v_store,'store.settings')` | tidak berubah (hanya Owner punya `store.settings`) |
| 14 | Catat pengeluaran | `expenses.record` | `shift.cash_movement` hanya untuk `drawer`; tanpa izin untuk `non_drawer` | `require_store_permission('expenses.record')` di `record_expense_v1` + policy INSERT `WITH CHECK created_by = auth.uid()` | Gudang/Staf ditolak `42501` (sebelumnya bisa mencatat `non_drawer`) |
| 15 | Hapus pengeluaran hari ini | `expenses.manage` | policy DELETE `store_id = current_store_id()` untuk semua anggota | RPC `delete_expense_v1` + `REVOKE DELETE` | build lama (Kasir) ditolak; build lama Owner/Manajer juga ditolak karena `DELETE` dicabut → wajib upgrade (T9) |
| 16 | Kelola kategori pengeluaran | `expenses.manage` | policy INSERT/DELETE untuk semua anggota | RPC `create_expense_category_v1`/`delete_expense_category_v1` + `REVOKE INSERT/DELETE` | build lama ditolak → wajib upgrade (T9) |
| 17 | Lihat Rekap Kas & riwayat | `expenses.manage` (semua), `expenses.record` (miliknya) | policy SELECT semua anggota | SELECT: `expenses.manage` **atau** `created_by = auth.uid()` | Kasir hanya melihat pengeluaran yang ia catat |
| 20 | Ubah harga jual | `products.price.edit` | tidak ada; `products.manage` cukup | trigger `BEFORE UPDATE ON products` pada kolom `price` | Gudang ditolak `42501` saat mengubah harga; **mengisi harga saat membuat produk tetap boleh** |
| 33 | Kelola karyawan/anggota (`staff.manage`) | `staff.manage` | Manajer **tidak punya** izin | seed Manajer + guard target Manajer/Owner di `upsert_store_member`/`deactivate_store_member` | tidak berubah untuk build lama selain Manajer kini boleh mengelola Kasir/Gudang/Staf |
| 34 | Kelola absensi & reset PIN | `attendance.manage` | sudah berbatas actor/target | tidak berubah + audit tambahan | tidak berubah |
| 36 | Rekap absensi | `attendance.report` | hanya gate UI (`canWidget`) | policy SELECT `attendance.report` **atau** (`attendance.view` **dan** `date = hari ini Jakarta`) | Kasir tetap bisa melihat absensi hari ini (layar absen), riwayat tanggal lain kosong |
| 38 | Pajak | `store.tax` | `store.settings` di RLS + kolom `tax_enabled`,`tax_rate` di GRANT UPDATE | trigger `BEFORE UPDATE ON stores` pada kolom pajak | tidak berubah (hanya Owner punya `store.settings`) |
| 42 | Ganti cabang aktif | `can_access_store` | sudah benar | tidak berubah (PK-04b untuk UI) | tidak berubah |
| 44 | Daftarkan perangkat | cek role Owner | belum ada objek | di luar paket (`PK-06c`) | tidak berubah |
| `D-08` | Manajer mengelola anggota | `staff.manage` | tidak ada batas target | guard target + audit `member.role_set`/`member.deactivated` dengan `actor_role` | Manajer kini boleh; tidak ada jalur baru untuk menaikkan diri |
| `D-09` | Admin organisasi = owner | — | tanpa audit | audit aksi organisasi/cabang menyertakan `actor_role` (`owner`/`admin`) | tidak berubah |
| `S-14` | Audit | — | 18 aksi (lihat §1 butir 19) | + harga produk, pengaturan toko/pajak, supplier, karyawan, hapus pengeluaran/kategori, organisasi/cabang | tidak berubah |

Izin total setelah paket: **28** (26 lama + `expenses.record` +
`expenses.manage`). Baris seed: 70 → **76**.

---

## 3. Urutan satu migration `20261118000000_phase2_14_role_enforcement.sql`

Satu file, satu transaksi. Urutan dipilih supaya tidak pernah ada keadaan
setengah jadi di dalam transaksi dan supaya kegagalan di tengah tidak
meninggalkan izin lebih longgar dari sebelumnya.

1. **Header + preflight.**
   - `DO $$` yang gagal (`RAISE EXCEPTION`) bila:
     `count(*) store_role_permissions` ≠ 70; fungsi
     `upsert_store_member(text,text)`, `deactivate_store_member(uuid)`,
     `record_expense_v1`, `create_transaction_with_items_internal`,
     `void_transaction` tidak ada; `attendance_records.date` tidak ada atau
     masih boleh NULL; `products.price` dan `stores.tax_rate` ada.
   - Tujuan: migration tidak pernah berjalan di atas skema yang berbeda dari
     yang diverifikasi.
2. **Batas role target dulu (D-08), sebelum izin baru diberikan.**
   - `CREATE OR REPLACE FUNCTION public.upsert_store_member(text,text)`:
     tambahkan `v_actor_role := public.private_store_role_of(v_store, auth.uid())`.
     Bila `v_actor_role = 'manager'` dan (`v_existing IN ('manager','owner')`
     atau `v_role IN ('manager','owner')`) → `42501`
     `'Manajer tidak berwenang mengelola peran Manajer atau Pemilik'`.
     Guard `owner` dan guard "kasir satu cabang" dipertahankan.
   - `CREATE OR REPLACE FUNCTION public.deactivate_store_member(uuid)`:
     tolak bila aktor Manajer dan `v_role = 'manager'`.
   - Audit `member.role_set`/`member.deactivated` ditambah `actor_role`.
3. **Guard role-target untuk PIN (D-13) — verifikasi, bukan perubahan besar.**
   `reset_user_pin` tidak diubah isinya; hanya ditambahkan `COMMENT` bahwa
   batasnya mengikuti `D-13` dan berlaku untuk akun, bukan karyawan tanpa akun.
4. **`S-06`: pengeluaran.**
   - Seed `expenses.record` → owner, manager, cashier; `expenses.manage` →
     owner, manager (5 baris, `ON CONFLICT DO NOTHING`).
   - `record_expense_v1`: ganti cek `shift.cash_movement` untuk `drawer`
     menjadi `require_store_permission(v_store,'expenses.record')`; syarat
     shift untuk `drawer` tetap.
   - RPC baru `delete_expense_v1(p_expense_id UUID)`:
     `SECURITY DEFINER`, `require_store_permission('expenses.manage')`,
     `SELECT ... FOR UPDATE`, tolak bila `store_id` beda (`P0002`),
     biarkan `guard_expense_today` menolak selain hari ini, `DELETE`, lalu
     audit `expense.deleted`.
   - RPC baru `create_expense_category_v1(p_name TEXT, p_icon TEXT)` dan
     `delete_expense_category_v1(p_category_id UUID)`: keduanya
     `expenses.manage`, validasi nama, `store_id` **diisi eksplisit** dengan
     `v_store` (bukan mengandalkan trigger `trg_expense_category_store_id`,
     yang hanya ada di hosted dari `archive/legacy_sql` dan **tidak ada** di
     rantai migration/PGlite — lihat fakta butir 21), audit
     `expense_category.created`/`expense_category.deleted`.
   - `REVOKE INSERT, UPDATE, DELETE ON public.daily_expenses FROM authenticated, anon;`
     `REVOKE INSERT, UPDATE, DELETE ON public.expense_categories FROM authenticated, anon;`
   - `ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;` dan
     `ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;`
     (idempoten; wajib karena di rantai migration PGlite RLS keduanya masih
     mati — fakta butir 22 — sedangkan di hosted sudah hidup sehingga tidak
     mengubah apa pun).
   - Policy baru (drop + create, nama tetap agar mudah dicari):
     - `daily_expenses` SELECT:
       `store_id = current_store_id() AND (has_store_permission(...,'expenses.manage') OR created_by = auth.uid())`
     - `daily_expenses` INSERT:
       `WITH CHECK (store_id = current_store_id() AND created_by = auth.uid() AND has_store_permission(...,'expenses.record'))`
       (tetap tidak dapat dipakai langsung karena trigger `etoong.expense_rpc`).
     - `daily_expenses` UPDATE/DELETE: tidak dibuat (default deny).
     - `expense_categories` SELECT tetap `store_id = current_store_id()`.
5. **`S-07`: `pos.discount`.**
   `CREATE OR REPLACE FUNCTION public.create_transaction_with_items_internal(...)`
   dengan tambahan:
   - deklarasi `v_has_discount BOOLEAN := COALESCE(p_discount_amount, 0) > 0;`
   - di dalam loop item, setelah `v_item_discount` divalidasi:
     `IF v_item_discount > 0 THEN v_has_discount := TRUE; END IF;`
   - setelah loop, sebelum menghitung total:
     `IF v_has_discount OR COALESCE(p_is_tax_exempt, FALSE) THEN
      PERFORM public.require_store_permission(p_store_id, 'pos.discount');
      END IF;`
   Validasi diskon negatif **tidak** ditambah karena sudah ada (fakta butir 7).
   Semua jalur (`create_transaction_with_items` → internal,
   `create_transaction_with_items_v2` → internal baris 1055,
   `convert_held_order_to_sale_v2` → `_v2` → internal) melewati fungsi
   internal ini, jadi satu perubahan menutup semuanya. Tidak ada jalur checkout
   lain yang menulis `transactions` langsung (policy INSERT dicabut).
6. **`S-07`: `store.tax`.**
   - `guard_store_tax_permission()` `BEFORE UPDATE ON public.stores`:
     bila `NEW.tax_enabled IS DISTINCT FROM OLD.tax_enabled` atau
     `NEW.tax_rate IS DISTINCT FROM OLD.tax_rate`, maka wajib
     `has_store_permission(OLD.id,'store.tax')` atau
     `current_setting('etoong.store_tax_rpc',true) = 'on'`, kecuali
     `auth.uid() IS NULL` (service_role/restore).
   - Tidak ada RPC yang saat ini menulis kolom pajak, jadi GUC hanya
     disiapkan untuk masa depan (mis. `PK-07`).
7. **`S-07`: `products.price.edit` + audit harga.**
   - `guard_product_price_permission()` `BEFORE UPDATE ON public.products`:
     bila `NEW.price IS DISTINCT FROM OLD.price` dan
     `current_setting('etoong.product_price_rpc',true) <> 'on'` dan
     `auth.uid() IS NOT NULL` → wajib `products.price.edit`.
   - `log_product_price_change()` `AFTER UPDATE ON public.products`:
     bila harga berubah → `store_activity_log` aksi
     `product.price_changed`, detail `{old_price,new_price,product_name}`.
   - INSERT tidak disentuh: Gudang tetap boleh mengisi harga awal saat
     membuat produk (keputusan PO).
   - `post_goods_receipt` hanya menulis `purchase_price` (bukan `price`), dan
     `apply_stock_movement` hanya `current_stock`; keduanya tidak terpengaruh.
     GUC `etoong.product_price_rpc` disediakan untuk RPC sah masa depan
     (mis. ubah massal harga) dan disetel transaksi-lokal (`TRUE`).
8. **`S-07`: `attendance.report`.**
   - Drop policy `"PK03 attendance view"`, buat
     `"PK03 attendance view"` baru:
     `has_store_permission(store_id,'attendance.report') OR (has_store_permission(store_id,'attendance.view') AND attendance_records.date = (now() AT TIME ZONE 'Asia/Jakarta')::DATE)`
     dan `store_id = current_store_id()`.
   - `GRANT SELECT` tetap.
9. **Seed `staff.manage` untuk Manajer (D-08) — setelah guard aktif.**
   `INSERT ... ('manager','staff.manage') ON CONFLICT DO NOTHING;`
   Satu baris. Ini titik di mana Manajer pertama kali benar-benar boleh
   mengelola anggota.
10. **Pindahkan RPC karyawan ke `staff.manage`.**
    `create_employee`, `set_employee_pin`, `assign_employee_branch`:
    `require_store_permission(v_store,'staff.manage')`.
    Efektif tidak berubah karena Manajer memegang keduanya dan Owner
    meloloskan semua izin; perubahan ini membuat izin cocok dengan matriks
    3.3/3.4 baris 33.
    `list_employee_branches` tetap `attendance.view` (dipakai layar absensi).
11. **`S-09`: register.**
    `create_register`, `update_register`, `set_register_active`:
    ganti `store_role_of(v_store) IS DISTINCT FROM 'owner'` menjadi
    `require_store_permission(v_store,'store.settings')`.
    `list_authorized_registers` **tidak diubah** (Kasir butuh; lihat §6).
12. **T8: void + bukti PIN.**
    - `void_transaction_v2(p_transaction_id UUID, p_reason TEXT)`: seluruh
      isi `void_transaction` sekarang + `PERFORM public.private_consume_pin_proof(v_uid,'void_transaction')`
      setelah `require_store_permission('pos.void')` dan validasi alasan,
      sebelum `pg_advisory_xact_lock`. Audit `transaction.void` ditambah
      `pin_purpose`.
    - `void_transaction(uuid,text)` lama menjadi stub:
      `RAISE EXCEPTION 'Upgrade aplikasi: pembatalan transaksi memakai void_transaction_v2 dan PIN' USING ERRCODE = '0A000';`
      Grant dipertahankan supaya pesan sampai ke klien.
    - Grant `void_transaction_v2` ke `authenticated`, revoke dari `anon`.
13. **Audit `S-14`/`S-08`/`D-09` untuk aksi yang belum tercatat.**
    - `upsert_supplier`: `supplier.created`/`supplier.updated`.
    - `create_employee`/`set_employee_pin`/`assign_employee_branch`:
      `employee.created`/`employee.pin_set`/`employee.branch_assigned`
      (tanpa nilai PIN).
    - `update_organization_profile`/`update_branch_profile`/`set_branch_active`:
      `organization.profile_updated`/`branch.profile_updated`/
      `branch.activated`/`branch.deactivated`, detail menyertakan
      `actor_role` dari `organization_role_of` sehingga aksi admin
      organisasi dapat dibedakan dari owner (`D-09`).
    - `delete_expense_v1`: `expense.deleted` (lihat langkah 4).
14. **Grant/revoke + komentar.**
    Semua fungsi baru: `REVOKE ALL ... FROM PUBLIC, anon` lalu
    `GRANT EXECUTE ... TO authenticated`. Semua fungsi guard:
    `REVOKE ALL ... FROM PUBLIC, anon, authenticated, service_role`
    (pola `guard_expense_fund_source`).
    `COMMENT ON FUNCTION/TABLE` untuk jalur baru.
15. **Postflight `DO $$`.** Gagal bila: `store_role_permissions` ≠ 76;
    `manager` tidak punya `staff.manage`; `cashier` punya `expenses.manage`;
    `void_transaction` bukan stub; tiga RPC pengeluaran ada; policy
    `attendance_records` menyebut `attendance.report`.

Alasan urutan: guard target lebih dulu (butir 2) supaya tidak pernah ada
keadaan "Manajer punya `staff.manage` tanpa batas" — walau satu transaksi
sudah atomik, urutan ini juga membuat migration aman bila kelak dipecah.
Seed `staff.manage` sengaja setelah guard, sesuai keputusan PO.

---

## 4. `S-06` — pengeluaran

### 4.1 Izin

| Aksi | Izin | Owner | Manager | Kasir | Gudang | Staf |
|---|---|:-:|:-:|:-:|:-:|:-:|
| Catat pengeluaran (`record_expense_v1`) | `expenses.record` | ✔ | ✔ | ✔ | — | — |
| Hapus pengeluaran hari ini | `expenses.manage` | ✔ | ✔ | — | — | — |
| Buat/hapus kategori | `expenses.manage` | ✔ | ✔ | — | — | — |
| Lihat pengeluaran | `expenses.manage` (semua) / `expenses.record` (miliknya) | ✔ semua | ✔ semua | ◐ miliknya | — | — |

### 4.2 Kenapa RPC, bukan hanya policy

Alternatif termurah adalah menambah `has_store_permission(...,'expenses.manage')`
pada policy `DELETE` dan membiarkan klien tetap `DELETE` langsung. Ditolak
karena:

1. hapus pengeluaran `drawer` memicu `guard_expense_drawer_refund` yang
   membuat `cash_in` dan memeriksa pemilik shift — jalur ini lebih aman
   dibungkus satu RPC yang juga menulis audit;
2. `S-14` meminta audit hapus pengeluaran; policy tidak bisa menulis audit;
3. satu pintu masuk memudahkan idempotensi dan pesan error.

Konsekuensi: **build lama tidak bisa lagi menghapus pengeluaran atau mengelola
kategori** (grant dicabut). Ini disengaja dan masuk daftar upgrade (T9).

### 4.3 Test lama yang terpengaruh

`DELETE FROM public.daily_expenses` langsung dipakai sebagai jalur uji:

- `supabase/tests/phase2_shift_correction.test.mjs` baris 400, 448, 470, 623;
- `supabase/tests/security_forward_fix.test.mjs` baris 561 (INSERT kategori,
  bukan hapus).

Penting: keempat `DELETE` itu dijalankan setelah `actAs(...)`, tetapi `actAs`
**hanya** menyetel `request.jwt.claim.sub` — tidak berpindah role. Karena
PGlite berjalan sebagai superuser (fakta butir 14), `REVOKE DELETE` **tidak**
membuat test lama merah. Dua konsekuensi:

1. test lama tetap harus diubah ke `delete_expense_v1` supaya menguji jalur
   yang benar-benar dipakai aplikasi (kalau tidak, ia menguji jalur yang sudah
   tidak ada di produksi);
2. pencabutan grant **wajib** diuji terpisah dengan `SET ROLE authenticated`
   agar ada bukti yang gagal bila `REVOKE` lupa ditulis.

Kasus "kasir lain ditolak" (baris 448) tetap diuji, tetapi kini lewat RPC:
penolakan datang dari `expenses.manage` (`42501`), bukan dari
`guard_expense_drawer_refund`.

---

## 5. `pos.discount`, `store.tax`, `products.price.edit`, `attendance.report`

### 5.1 `pos.discount`

Satu titik: `create_transaction_with_items_internal`. Alasan: fungsi ini
dipanggil oleh tiga jalur publik (`create_transaction_with_items`,
`create_transaction_with_items_v2`, `convert_held_order_to_sale_v2`), sehingga
tidak ada jalur yang lolos.

Aturan: izin diminta **hanya bila ada diskon atau bebas pajak**, supaya Kasir
tanpa `pos.discount` tetap bisa menjual normal. Validasi diskon negatif tidak
perlu ditambah (sudah ada, fakta butir 7).

### 5.2 `store.tax`

Trigger dipilih karena kolom pajak ditulis lewat `UPDATE public.stores`
langsung dari `settings_provider` (`tax_enabled`, `tax_rate`) dan RLS-nya
memakai `store.settings`. Tanpa trigger, izin `store.tax` tetap mati.

Risiko yang dikendalikan: trigger hanya peduli dua kolom; `save_business_profile`,
`complete_business_onboarding`, `update_branch_profile`, dan
`set_branch_active` tidak menyentuh kolom pajak sehingga tidak terpengaruh.

### 5.3 `products.price.edit`

Mekanisme:

```
BEFORE UPDATE ON products
  IF NEW.price IS DISTINCT FROM OLD.price
     AND current_setting('etoong.product_price_rpc', true) <> 'on'
     AND auth.uid() IS NOT NULL
  THEN wajib products.price.edit
```

- **Insert tidak dijaga** → Gudang boleh mengisi harga awal (keputusan PO).
- **RPC sah**: tidak ada RPC hari ini yang menulis `products.price`; GUC
  transaksi-lokal `etoong.product_price_rpc` disiapkan untuk RPC masa depan.
  Pola ini sama dengan `app.stock_write` (`20261103000300` baris 207–214) dan
  `etoong.expense_rpc` (`20261114000000`), jadi konsisten dengan basis kode.
- **`auth.uid() IS NULL`** meloloskan `service_role`/`postgres` (restore,
  backfill, `restore_rehearsal.mjs` yang memakai
  `session_replication_role = replica` — trigger tetap mati di sana).
- `purchase_price` sengaja **tidak** dijaga: itu harga beli hasil penerimaan
  barang, bukan harga jual.

Residu yang harus dilaporkan: klien tidak bisa menyetel GUC lewat PostgREST
(tidak ada SQL arbitrer), tetapi kemampuan itu tidak dapat dibuktikan di
PGlite. Bukti harus diambil di hosted (§15.3).

### 5.4 `attendance.report`

Tidak ada RPC rekap, jadi penegakan lewat policy baca. Aturan:

```
store_id = current_store_id()
AND (
  has_store_permission(store_id,'attendance.report')
  OR (
    has_store_permission(store_id,'attendance.view')
    AND date = (now() AT TIME ZONE 'Asia/Jakarta')::DATE
  )
)
```

Kenapa begini: Kasir memegang `attendance.view` dan layar absensi memanggil
`getTodayRecord(employeeId)` (hari ini) serta `getDailyAttendance(date)`.
Tanpa klausa "hari ini", Kasir akan kehilangan data yang ia butuhkan untuk
clock-out. Riwayat tanggal lain hanya untuk `attendance.report`
(Owner/Manajer), yang juga satu-satunya pihak yang tombol Rekap Harian-nya
tampil (`attendance_screen.dart` baris 169).

Konsekuensi yang diterima: Kasir yang membuka `/absensi/rekap` secara manual
(tidak ada tombolnya) hanya melihat hari ini. Ini didokumentasikan, bukan bug.

---

## 6. `S-09` — register

| Objek | Sebelum | Sesudah |
|---|---|---|
| `create_register` | role `owner` | `store.settings` |
| `update_register` | role `owner` | `store.settings` |
| `set_register_active` | role `owner` | `store.settings` |
| `list_authorized_registers` | store + `auth.uid()` | **tidak diubah** |
| `get_active_cash_shift_v2` | store + register | **tidak diubah** |

Penyimpangan dari teks T5 ("melihat memakai `shift.manage`"): RPC baca
`list_authorized_registers` **tidak** boleh memakai `shift.manage`, karena
Kasir tidak punya izin itu dan membutuhkannya untuk membuka shift. Gate
"layar kelola register" tetap `shift.manage` di router
(`app_router.dart` baris 359–361) dan itu wilayah `PK-04b`. Yang ditegakkan
server adalah **mutasi**.

Efek: Manajer (punya `shift.manage`, tidak punya `store.settings`) tetap bisa
membuka layar dan melihat daftar register, tetapi setiap mutasi ditolak
`42501` — sesuai matriks baris 13 ("Manajer: lihat").

---

## 7. `staff.manage` dan `D-08`

### 7.1 Seed

`('manager','staff.manage')` → baris seed 71.

### 7.2 Batas target

| RPC | Aktor Manajer boleh | Aktor Manajer ditolak |
|---|---|---|
| `upsert_store_member(email, role)` | target Kasir/Gudang/Staf; role baru Kasir/Gudang/Staf | target Manajer/Owner; role baru Manajer/Owner; diri sendiri |
| `deactivate_store_member(user_id)` | target Kasir/Gudang/Staf | target Manajer/Owner; diri sendiri |
| `reset_user_pin(user_id, pin)` | target Kasir/Gudang/Staf | target Manajer/Owner; diri sendiri |
| `create_employee(name, pin)` | selalu (karyawan tanpa akun tidak punya role) | — |
| `set_employee_pin(employee_id, pin)` | selalu (batas: karyawan organisasi + cabang) | — |
| `assign_employee_branch(...)` | selalu (batas: organisasi sama) | — |

Catatan penting: `create_employee` **tidak bisa** dibatasi per role karena
tabel `employees` belum menyimpan role (fakta butir 8). Batas "Manajer hanya
Kasir/Gudang/Staf" untuk karyawan tanpa akun baru bisa ditegakkan di `PK-06b`
saat `employees.user_id`/role ada.

### 7.3 Perubahan izin RPC karyawan

| RPC | Sebelum | Sesudah | Alasan |
|---|---|---|---|
| `create_employee` | `attendance.manage` | `staff.manage` | matriks 3.3: "menambah karyawan memakai `staff.manage`" |
| `set_employee_pin` | `attendance.manage` | `staff.manage` | PIN awal = bagian dari pengelolaan staf |
| `assign_employee_branch` | `attendance.manage` | `staff.manage` | penempatan cabang = pengelolaan staf |
| `list_employee_branches` | `attendance.view` | tidak berubah | dipakai layar absensi |
| `reset_user_pin` | `attendance.manage` | **tidak berubah** | `D-13` menyebut `attendance.manage`; guard target sudah ada |

Efek nyata: nol, karena Manajer memegang kedua izin dan Owner meloloskan
semua. Perubahan ini untuk kejujuran matriks, bukan untuk membuka akses baru.

---

## 8. Audit `S-14`, `S-08`, `D-09`

Aksi baru di `store_activity_log`:

| Aksi | Pemicu | Detail |
|---|---|---|
| `product.price_changed` | trigger `AFTER UPDATE` `products` | `product_name`, `old_price`, `new_price` |
| `store.settings_updated` | trigger `AFTER UPDATE` `stores` (kolom nama/alamat/telepon/pajak/inventaris) | daftar kolom yang berubah + `old`/`new` untuk pajak |
| `supplier.created` / `supplier.updated` | `upsert_supplier` | `name` |
| `employee.created` | `create_employee` | `name` (tanpa PIN) |
| `employee.pin_set` | `set_employee_pin` | `must_change` (tanpa PIN) |
| `employee.branch_assigned` | `assign_employee_branch` | `employee_id`, `store_id`, `is_active` |
| `expense.deleted` | `delete_expense_v1` | `amount`, `category`, `fund_source`, `expense_date` |
| `expense_category.created` / `.deleted` | RPC kategori | `name` |
| `organization.profile_updated` | `update_organization_profile` | `actor_role` (`owner`/`admin`) |
| `branch.profile_updated` / `branch.activated` / `branch.deactivated` | RPC cabang | `actor_role`, `name`, `is_active` |

`D-09` (admin organisasi tetap setara owner): tidak ada perubahan otorisasi;
yang ditambahkan adalah `actor_role` pada audit aksi organisasi dan cabang
sehingga tindakan admin dapat diaudit terpisah dari owner. Ini juga
didokumentasikan di `docs/DATABASE.md` dan Blueprint `D-09`.

Risiko: trigger `stores` menulis satu baris audit pada setiap simpan
pengaturan. Dikendalikan dengan: hanya bila ada kolom yang berubah, dan
`INSERT` hanya satu baris per UPDATE (bukan per kolom).

---

## 9. Kontrak bukti PIN untuk void (T8)

### 9.1 Kontrak RPC

```
void_transaction_v2(p_transaction_id UUID, p_reason TEXT) RETURNS JSONB
```

Urutan di dalam fungsi:

1. `auth.uid()` dan `current_store_id()` wajib ada (`42501`).
2. `require_store_permission(v_store,'pos.void')` (`42501`).
3. Alasan wajib (`23514`).
4. `private_consume_pin_proof(v_uid,'void_transaction')` → `42501`
   `'Verifikasi PIN diperlukan'` bila tidak ada bukti hidup.
5. `pg_advisory_xact_lock`, `SELECT ... FOR UPDATE` transaksi, cek status,
   `FOR SHARE` shift asal, `resolve_correction_shift`, kembalikan stok,
   audit, kembalikan payload — **sama seperti versi lama**.

Klien wajib memanggil `verify_my_pin(p_pin, 'void_transaction')` lebih dulu
(TTL 60 detik, satu bukti hidup per pengguna+tujuan — sudah ada di
`20261117000000` baris 54–108). Bukti habis sekali pakai: dua void berurutan
memerlukan dua verifikasi.

### 9.2 Jalur lama

`void_transaction(uuid,text)` menjadi stub `0A000` dengan grant dipertahankan
(pola `close_cash_shift_v2` di PK-02). Pesan:
`'Upgrade aplikasi: pembatalan transaksi memakai void_transaction_v2 dan PIN'`.

Alasan memilih stub, bukan mengubah fungsi lama: build lama harus gagal
**dengan pesan yang dapat ditindaklanjuti**, bukan `42501` yang ambigu antara
"tidak punya izin" dan "belum verifikasi PIN".

### 9.3 Dampak ke test

`void_transaction(` dipanggil di 6 berkas test PGlite, 1 skrip hosted, dan
daftar `expectFns` build-fresh:

| Berkas | Baris | Perubahan |
|---|---|---|
| `phase2_cash_shift.test.mjs` | 92, 167 | → `void_transaction_v2` + `grantPinProof` (atau helper baru `voidTransaction`) |
| `phase2_financial_ledger.test.mjs` | 162 | idem |
| `phase2_ledger.test.mjs` | 88, 97, 131 | idem (baris 131 menguji penolakan Kasir: tetap `42501` dari `pos.void`, bukan dari PIN) |
| `phase2_shift_close_report.test.mjs` | 345, 348, 498, 1007, 1034, 1035 | idem |
| `phase2_shift_correction.test.mjs` | 72 | idem |
| `phase3_multi_register.test.mjs` | 1060 | idem |
| `hosted_pk02_shift_close_test.mjs` | 591 | → `void_transaction_v2`; verifikasi PIN `void_transaction` sudah ada di baris 453 |
| `build_fresh_setup.mjs` | 141 | tambah `void_transaction_v2` ke `expectFns` |

Helper baru di `supabase/tests/phase2_helpers.mjs`:
`voidTransactionV2(db, transactionId, reason)` yang menyiapkan bukti PIN untuk
pelaku aktif (pola `closeShiftV3`), supaya test angka tidak perlu tahu detail
PIN. Test kontrak PIN memakai `db.query` langsung.

---

## 10. Empat tempat selaras + test paritas

| Tempat | Isi |
|---|---|
| `docs/PRODUCT_BLUEPRINT.md` 3.3/3.4 | 28 izin; kolom "Sekarang" baris 2/3/5/13/14/15/16/17/20/33/36/38 menjadi `S` (atau `S,U` bila gate UI menyusul di PK-04b) |
| Seed `store_role_permissions` | 76 baris (migration baru) |
| `lib/config/permissions.dart` | konstanta `expensesRecord`, `expensesManage`; label; `rolePermissions` manager + `staffManage`, + dua izin pengeluaran; cashier + `expenses.record`; owner + dua izin |
| Test | `test/config/permissions_test.dart` (assertion Manajer `staff.manage` dibalik), test paritas Node baru |

**Usul test CI pembanding seed vs `permissions.dart`** (butir 11):
`supabase/tests/role_permissions_parity.test.mjs` masuk daftar `test:pglite`.

Cara kerja:

1. bangun PGlite dengan seluruh migration (pola `phase2_helpers`),
2. `SELECT role, permission FROM public.store_role_permissions ORDER BY 1,2`,
3. baca `lib/config/permissions.dart` sebagai teks, ekstrak blok
   `static const Map<String, List<String>> rolePermissions = {...}` lalu
   petakan konstanta (`posSell` → `'pos.sell'`) memakai blok
   `static const String <nama> = '<nilai>';`,
4. bandingkan sebagai himpunan per role; gagal dengan diff yang menyebut role
   dan izin yang berbeda,
5. juga assert jumlah: 28 izin, 76 baris, dan `Perm.labels` memuat semua kunci.

Test ini membuat "seed berubah tetapi Flutter tidak" (atau sebaliknya) menjadi
merah di gate lokal, bukan temuan saat UAT.

---

## 11. Rencana test merah (T1) dan perkiraan jumlah

Semua test ditulis **sebelum** migration ada dan harus merah. Berkas baru:
`supabase/tests/phase2_role_enforcement.test.mjs`. Pola: PGlite +
`createPhase2Database` + `seedStore`.

| Kelompok | Kasus | Perkiraan |
|---|---|---|
| A. Pengeluaran (`S-06`) | kasir boleh catat; gudang/staf ditolak `42501`; kasir tidak boleh hapus; kasir tidak boleh buat/hapus kategori; owner/manager boleh hapus; hapus selain hari ini ditolak; hapus drawer mengembalikan kas; hapus pengeluaran toko lain `P0002`; audit `expense.deleted`; `INSERT`/`DELETE` langsung `permission denied`; SELECT kasir hanya miliknya | 12 |
| B. Diskon & bebas pajak | diskon transaksi tanpa `pos.discount` `42501`; diskon item `42501`; bebas pajak `42501`; diskon 0 tetap boleh; Kasir dengan izin tetap bisa; (regresi) diskon negatif tetap `23514` | 6 |
| C. Harga produk | gudang ubah `price` `42501`; gudang ubah nama tetap boleh; gudang buat produk dengan harga boleh; owner/manager ubah harga boleh; GUC `etoong.product_price_rpc` meloloskan; audit `product.price_changed` (old/new benar); `purchase_price` tidak dijaga | 7 |
| D. Pajak | ubah `tax_rate`/`tax_enabled` tanpa `store.tax` `42501`; owner boleh; ubah nama toko tidak terpengaruh; audit `store.settings_updated`; tidak ada audit bila tak ada perubahan | 5 |
| E. Rekap absensi | kasir baca hari ini boleh; kasir baca kemarin kosong; manager baca kemarin boleh; staf baca hari ini boleh; baris hari ini tetap terlihat; audit tidak berubah | 6 |
| F. Register (`S-09`) | manager `create_register` `42501`; manager `update_register` `42501`; manager `set_register_active` `42501`; owner boleh; kasir `list_authorized_registers` tetap boleh; kasir buka shift tetap boleh | 6 |
| G. `staff.manage` (`D-08`) | manager tambah kasir boleh; manager tambah manager `42501`; manager ubah target manager `42501`; manager nonaktifkan manager `42501`; manager nonaktifkan owner `42501`; manager nonaktifkan kasir boleh; manager tidak bisa menaikkan diri; audit `actor_role` | 8 |
| H. Void + PIN (T8) | tanpa bukti `42501`; bukti tujuan lain `42501`; bukti kedaluwarsa `42501`; bukti terpakai `42501`; bukti sah sukses; `void_transaction` lama `0A000`; kasir tanpa `pos.void` tetap `42501`; audit `pin_purpose`; stok kembali | 9 |
| I. Audit `S-14`/`D-09` | supplier created/updated; employee created/pin_set/branch_assigned; organization/branch `actor_role`; tidak ada PIN di detail | 6 |
| J. Paritas | seed vs `permissions.dart` | 1 |
| **Total** | | **≈66** |

Perkiraan realistis: **60–70 test baru**. Test lama yang harus diubah
(assertion/grant) diperkirakan **20–25 titik** di 10 berkas (§12.2).

Test negatif memakai `expectError` dengan matcher pesan/`code` agar tidak
bergantung pada teks panjang. Test grant memakai pola `SET ROLE authenticated`
+ `RESET ROLE` (seperti `phase2_data_hardening.test.mjs` baris 131–148), karena
PGlite berjalan sebagai superuser dan tidak menegakkan RLS.

---

## 12. Dampak build lama dan berkas yang harus diperbarui (Fase A)

### 12.1 Migration dan skema

| Berkas | Perubahan |
|---|---|
| `supabase/migrations/20261118000000_phase2_14_role_enforcement.sql` | **baru** |
| `supabase/tests/migration_integrity.test.mjs` | array `expected` 26 → 27 file; `assertAfter` baru terhadap `20261117000000` |
| `supabase/complete_fresh_setup.sql` | **regenerasi** lewat `build:fresh`, jangan diedit tangan |
| `supabase/tests/build_fresh_setup.mjs` | `expectFns` + `delete_expense_v1`, `create_expense_category_v1`, `delete_expense_category_v1`, `void_transaction_v2`, `guard_product_price_permission`, `guard_store_tax_permission`, `log_product_price_change`; jumlah tabel tetap 35 |
| `supabase/tests/package.json` | `test:pglite` + `phase2_role_enforcement.test.mjs` + `role_permissions_parity.test.mjs` |

### 12.2 Test PGlite yang harus disesuaikan

| Berkas | Perubahan |
|---|---|
| `phase2_cash_shift.test.mjs` | `void_transaction` → v2 + bukti PIN |
| `phase2_financial_ledger.test.mjs` | idem; `UPDATE stores SET tax_enabled` sebagai owner tetap sah |
| `phase2_ledger.test.mjs` | idem (termasuk kasus penolakan Kasir) |
| `phase2_shift_close_report.test.mjs` | 6 panggilan void; `UPDATE stores` tanpa `actAs` tetap lolos karena `auth.uid() IS NULL` |
| `phase2_shift_correction.test.mjs` | 1 void; 4 `DELETE daily_expenses` → `delete_expense_v1` |
| `phase3_multi_register.test.mjs` | 1 void; tidak ada mutasi register oleh Manajer |
| `phase2_rbac.test.mjs` | tambah kasus Manajer→Manajer ditolak; kasus lama tetap sah |
| `phase2_organization_branch.test.mjs` | `upsert_store_member` oleh owner tetap sah |
| `security_forward_fix.test.mjs` | INSERT kategori oleh owner tetap sah (superuser fixture) |
| `phase2_data_hardening.test.mjs` | tidak berubah (attendance read oleh staf hari ini tetap lolos) |

### 12.3 Flutter

| Berkas | Perubahan |
|---|---|
| `lib/config/permissions.dart` | +2 konstanta, +label, matriks 5 peran |
| `test/config/permissions_test.dart` | Manajer **punya** `staff.manage` + dua izin pengeluaran; Kasir + `expenses.record`; jumlah izin 28 |
| `lib/services/transaction_service.dart` | `voidTransaction` → verifikasi PIN + `void_transaction_v2` |
| `lib/screens/dashboard/widgets/transaction_detail_sheet.dart` | dialog PIN step-up sebelum void |
| `lib/features/rekap_kas/repositories/rekap_kas_repository.dart` | `deleteExpense`/`createCategory`/`deleteCategory` → RPC |
| `lib/features/rekap_kas/screens/rekap_kas_screen.dart` | pesan `42501`/`0A000` |
| `lib/features/rekap_kas/screens/manage_categories_screen.dart` | idem |
| `test/features/pin/pin_flow_test.dart` atau test baru | alur PIN void |

### 12.4 Skrip hosted

| Berkas | Perubahan |
|---|---|
| `supabase/tests/hosted_pk02_shift_close_test.mjs` | `void_transaction` → v2 |
| `supabase/tests/hosted_pk06a_concurrency_test.mjs` | perbaikan toleransi `amr`: `ageSeconds >= -5` (skew jam server, sudah dilaporkan) |
| `supabase/tests/hosted_phase3_enforce_test.mjs`, `hosted_phase45_attendance_test.mjs` | tambah cek baru di Fase B: manager→manager ditolak, gudang ubah harga ditolak, kasir hapus pengeluaran ditolak |

### 12.5 Dokumen

`docs/plan_n_tasks.md` (tambah PK-04a.T8 & T9, centang, hasil, baris
pelacakan), `docs/PRODUCT_BLUEPRINT.md` (v0.16: 3.3, 3.4, `D-08`, `D-09`,
`D-13`, `S-06`…`S-14`, tabel paket, changelog), `docs/DATABASE.md`,
`docs/QUALITY.md`, `README.md`, `docs/README.md`, `ROADMAP.md`,
`docs/PK04A_ROLE_ENFORCEMENT_DB_PUSH_REVIEW.md`.

---

## 13. T9 — Flutter minimum

Ruang lingkup sengaja kecil: hanya yang **wajib** agar aplikasi tetap berfungsi
terhadap server baru. Gate rute/drawer tetap `PK-04b`.

### 13.1 Void + PIN

Alur:

1. `_confirmVoid` (`transaction_detail_sheet.dart` 573–605) → minta alasan
   (sudah ada) → **langkah baru**: minta PIN lewat `PinPad`
   (`lib/features/pin/widgets/pin_pad.dart`), pola sama dengan
   `shift_close_flow_sheet.dart` 197–260.
2. `PinRepository.verify(pin, purpose: 'void_transaction')`
   (`pin_repository.dart` baris 30–45, sudah ada).
3. Bila `ok == false`: tampilkan sisa percobaan / `locked_until`, jangan
   panggil RPC.
4. `TransactionService.voidTransaction(id, reason)` → `void_transaction_v2`.
5. Pemetaan error: `42501` → "PIN salah/kedaluwarsa atau izin ditolak";
   `0A000` → "Perbarui aplikasi"; `23514` → pesan alasan.

### 13.2 Pengeluaran & kategori

- `deleteExpense` → `delete_expense_v1`.
- `createCategory`/`deleteCategory` → RPC baru.
- Pemetaan pesan memakai `RekapKasRepository.serverMessage` (baris 223–227)
  yang sudah membuang pembungkus `PostgrestException`:
  - `42501` → "Hanya Pemilik atau Manajer yang dapat menghapus pengeluaran."
  - `0A000` → "Perbarui aplikasi."
  - `P0002` → "Pengeluaran tidak ditemukan."
  - `23514` → pesan server apa adanya (mis. "Hanya pengeluaran hari ini...").

### 13.3 Daftar berkas T9

| Berkas | Jenis |
|---|---|
| `lib/services/transaction_service.dart` | ubah |
| `lib/screens/dashboard/widgets/transaction_detail_sheet.dart` | ubah |
| `lib/features/pin/repositories/pin_repository.dart` | pakai (tanpa ubah) |
| `lib/features/rekap_kas/repositories/rekap_kas_repository.dart` | ubah |
| `lib/features/rekap_kas/screens/rekap_kas_screen.dart` | ubah (pesan) |
| `lib/features/rekap_kas/screens/manage_categories_screen.dart` | ubah (pesan) |
| `test/features/rekap_kas/add_expense_screen_test.dart` | sesuaikan |
| `test/features/pin/pin_flow_test.dart` | tambah kasus PIN void |

Tidak ada perubahan pada `attendance_repository.dart`: penegakan
`attendance.report` diselesaikan di server (§5.4).

---

## 14. Temuan di luar lingkup (dicatat, tidak dikerjakan)

| # | Temuan | Bukti | Paket usulan |
|---|---|---|---|
| 1 | `profiles.email` bisa diubah sendiri dan dipakai mencari anggota (`S-05`) | `phase0_security_readiness`, `upsert_store_member` | `PK-06b` |
| 2 | `employees` tanpa role/`user_id` → batas Manajer per karyawan tanpa akun belum bisa | `20261112000000` | `PK-06b` |
| 3 | Batas nominal diskon per peran ("kelas 2") | Blueprint 3.4 baris 2 | kelas 2 |
| 4 | `post_stock_opname` bisa menyetujui sendiri (`S-10`) | `20261103000500` | kelas 2 |
| 5 | `assign_employee_branch` bisa menugaskan ke cabang mana pun dalam organisasi (`S-12`) | `20261112000000` 656–717 | kelas 2 |
| 6 | `store_activity_log` tidak punya trigger immutability | `20261103000000` 388 | kelas 2 |
| 7 | Kasir bisa membaca **semua** pengeluaran shift lain lewat `get_financial_day_summary` (definer, `reports.view`) — tetap ditolak karena Kasir tanpa `reports.view`; namun `daily_expenses` SELECT store-wide sebelum paket ini | `20261113000100` 621+ | tertutup sebagian di §4 |
| 8 | Gate UI register memakai `shift.manage` sementara mutasi server `store.settings` | `app_router.dart` 359 | `PK-04b` |
| 9 | Tombol/menu untuk peran tanpa izin (drawer, rail) | Lampiran B | `PK-04b` |
| 10 | `void_transaction` tidak memeriksa apakah transaksi berasal dari shift yang sudah masuk laporan beku — perilaku sekarang disengaja (koreksi pasca-tutup) | `20261117000000` | — |

---

## 15. Risiko, keterbatasan PGlite, dan yang hanya bisa dibuktikan di hosted

### 15.1 Risiko

| # | Risiko | Mitigasi |
|---|---|---|
| R1 | Build lama kehilangan fungsi hapus pengeluaran/kategori dan void | T9 pada PK-04a mengganti klien ke `delete_expense_v1`, `create_expense_category_v1`, `delete_expense_category_v1`, dan `void_transaction_v2`; build baru dirilis setelah Fase B. PK-04b tidak perlu dirilis bersamaan. |
| R2 | Trigger `stores` memperbanyak `store_activity_log` | hanya kolom berubah, satu baris per UPDATE, tanpa no-op |
| R3 | Trigger `products` memblokir jalur sah yang belum terpetakan | GUC `etoong.product_price_rpc` + `auth.uid() IS NULL` untuk restore; diverifikasi dengan grep seluruh RPC penulis `products` (§5.3) |
| R4 | Policy `attendance_records` menyembunyikan riwayat untuk Kasir | disengaja; tombol Rekap Harian sudah tersembunyi untuk Kasir |
| R5 | `REVOKE` pengeluaran memutus skrip cleanup hosted yang memakai `authenticated` | cleanup memakai `service_role` (tidak terpengaruh); diverifikasi di Fase B |
| R6 | Migration baru mengubah hitungan `migration_integrity` | array diperbarui di Fase A, gate lokal membuktikan |
| R7 | Seed global per role langsung berlaku semua tenant | dihitung di Gate 1/2 Fase B (`70 → 76`) dan dilaporkan |
| R8 | Guard `store.tax` bisa memblokir onboarding bila kelak RPC menulis pajak | GUC `etoong.store_tax_rpc` disiapkan; saat ini tidak ada RPC yang menulis |
| R9 | Test lama bergantung pada `DELETE` langsung | 4 titik diperbarui; test baru menguji jalur RPC |
| R10 | RLS `daily_expenses`/`expense_categories` mati di PGlite, sehingga policy baru tidak diuji di sana | migration menyalakan RLS secara eksplisit (idempoten) dan test membaca `pg_class.relrowsecurity`; pembuktian akhir tetap di hosted |
| R11 | Trigger baru (`products`, `stores`) berjalan di dalam RPC yang sudah ada dan bisa menggagalkan jalur sah | `auth.uid() IS NULL` untuk service_role/restore + GUC; grep seluruh penulis `products`/`stores` sudah dilakukan (§5.3) |

### 15.2 Keterbatasan PGlite (tidak boleh diklaim lulus)

1. Satu koneksi → **tidak ada** uji konkurensi nyata (dua void paralel, dua
   update harga paralel).
2. Berjalan sebagai superuser → RLS **tidak** ditegakkan kecuali test memakai
   `SET ROLE authenticated`; grant diuji dengan pola itu.
3. `extensions.crypt` adalah shim → **bukan** uji bcrypt.
4. GUC `etoong.*` bisa disetel bebas di PGlite → klaim "klien tidak bisa
   menyetel GUC" **tidak** dapat dibuktikan di sini.
5. Tidak ada `pg_catalog` ACL Supabase asli → jumlah ACL hosted harus dihitung
   ulang di Fase B.

### 15.3 Yang hanya bisa dibuktikan di hosted (Fase B)

1. `42501` nyata lewat PostgREST + JWT: Gudang ubah `price`, Manajer tambah
   Manajer, Kasir hapus pengeluaran, Kasir baca rekap kemarin.
2. `0A000` nyata untuk `void_transaction` lama dari klien.
3. Policy `attendance_records` dengan JWT Kasir (hari ini vs kemarin).
4. `store_role_permissions` 76 baris; `pg_proc` bertambah sesuai perkiraan.
5. ACL tabel `daily_expenses`/`expense_categories`: `authenticated` tanpa
   `INSERT/UPDATE/DELETE`.
6. Trigger `products`/`stores` tidak dapat dilewati lewat PostgREST.
7. Konkurensi void/harga dengan dua sesi nyata.
8. bcrypt asli untuk bukti PIN void.

### 15.4 Gate lokal yang harus hijau di Fase A (dengan angka)

`flutter analyze` (0 isu), `flutter test`, `npm --prefix supabase/tests run
test:pglite`, `build:fresh`, `smoke:fresh`, `tool/verify.sh` (via
`"C:\Program Files\Git\bin\bash.exe"`), `git diff --check`.

---

## 16. Ringkasan yang perlu diputuskan PO

1. Hapus pengeluaran & kategori lewat **RPC baru + `REVOKE`** (bukan hanya
   policy) — konsekuensinya build lama harus upgrade. (§4.2)
2. `attendance.report` ditegakkan lewat policy "hari ini untuk
   `attendance.view`" (bukan RPC baru), supaya layar absensi Kasir tidak
   rusak. (§5.4)
3. `S-09`: mutasi register → `store.settings`; baca tetap terbuka untuk
   pemegang `shift.open` (menyimpang dari teks T5 yang menyebut `shift.manage`
   untuk "melihat"). (§6)
4. `create_employee`/`set_employee_pin`/`assign_employee_branch` pindah ke
   `staff.manage`; `reset_user_pin` **tetap** `attendance.manage` (`D-13`).
   (§7.3)
5. Void: `void_transaction_v2` + stub `0A000` untuk yang lama (bukan mengubah
   fungsi lama). (§9.2)
6. Kasir hanya melihat pengeluaran yang ia catat (`created_by = auth.uid()`).
   (§4.1)

Setelah keputusan ini diterima, Fase A dimulai dengan T1 (test merah) dan
**tidak ada** sentuhan hosted sampai ada approval tertulis terpisah.
