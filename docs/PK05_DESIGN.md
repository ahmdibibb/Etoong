# PK-05: Onboarding dan Jenis Usaha

**Fase:** A direvisi setelah penolakan sementara dan diajukan untuk review ulang. Fase B (hosted) belum dimulai.
**Menutup:** P-01, P-02 (mitigasi), P-03, P-07.
**Bergantung pada:** PK-04 (role), PK-06c (perangkat). Keduanya selesai dan terpasang.
**Batas klaim:** angka uji di dokumen ini hanya yang benar-benar dijalankan (bagian 0 dan 13). Status bukan `device tested`, `UAT passed`, atau `production ready`; migration belum di-push ke hosted.

## 0. Audit dan bukti

Diperiksa di working tree, 20 November 2026:

| Objek | Fakta |
|---|---|
| Migration | 30 berkas, terakhir `20261121000000_phase2_17_auto_lock_grant.sql` (`ls supabase/migrations | wc -l` = 30) |
| `stores_business_type_check` | `20261102000000_phase1_business_onboarding.sql:17-21`, 5 kode lama |
| RPC onboarding | `get_business_onboarding` (phase1:356, diganti `20261106000200:702`), `save_business_type` (phase1:390), `save_business_profile` (phase1:414), `complete_business_onboarding` (phase1:449, diganti `20261102000100:46`) |
| RPC cabang | `create_branch` (`20261106000200:300`), `update_branch_profile` (`20261106000200:460`, diganti `20261118000000:1753`) — keduanya memvalidasi 5 kode lama |
| Trigger seed kategori | `20261111000000_phase4_product_categories.sql:45-61`, `AFTER INSERT ON organizations` |
| `expense_categories` | Dibuat di `supabase/archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql:171`; unik `(store_id, name)` (indeks `idx_expense_categories_name_per_store`); 0 baris di hosted |
| Daftar jenis usaha tersebar | Audit 20 November 2026 menemukan 5 tempat: `businessTypeOptions` di model onboarding, ikon per kode di layar jenis usaha, `_businessTypes` di dialog cabang, CHECK `stores_business_type_check`, dan 3 RPC. Semua sudah diganti: sumber tunggal sekarang tabel `business_types` lewat `businessTypesProvider` |
| Layar wizard | Saat audit 4 layar: layar jenis usaha, layar profil usaha, `initial_setup_screen`, `setup_complete_screen`; state di `lib/config/app_access.dart`; rute (`/business-type`, `/business-profile`, `/initial-setup`, `/setup-complete`). Setelah Fase A layar pertama dan kedua digabung menjadi `business_info_screen.dart`, dan rute bertambah `/setup-progress` |
| Izin dan audit | `has_store_permission` (`20261106000200:198`), `store_role_of` (163), `store_activity_log` (`20261103000000:364`), guard `store.tax` (`20261118000000:935-966`) |
| Harness uji | `supabase/tests/fresh_setup_helpers.mjs` memuat `complete_fresh_setup.sql`; `migration_integrity.test.mjs:44-87` mencocokkan daftar 30 nama migration **persis** |
| Uji lama yang menyentuh seed | `phase4_product_categories.test.mjs:20-33` (kategori seed), `:66-69` (duplikat `MAKANAN`), `:77-82` (kategori lintas organisasi), `hosted_phase45_attendance_test.mjs:363` |
| `graphify` | Tersedia di `C:\Users\ahmad\.local\bin\graphify.cmd`. Dijalankan 20 November 2026 dari `D:\Etoong` dan keluar 0: `graphify-out` ditulis ulang menjadi 6.855 node, 10.911 edge, 300 komunitas. Direktori itu ada di `.gitignore:62` dan tidak di-commit. Peringatan yang keluar: 48 berkas `.sql` tidak masuk graf karena `tree_sitter_sql` tidak terpasang, jadi graf tidak memuat migration. |

Berkas skill dibaca lewat shell dari path absolut `C:\Users\ahmad\.agents\skills\` pada 20 November 2026: `antislop`, `antislop-code`, `antislop-human`, `antislop-copywriting`, `antislop-ui`, `antislop-layoutmobile`, dan `ui-ux-pro-max`. Pedoman yang mengikat bagian 8 dan hasil tinjauannya ada di bagian 8.1.

**Dependensi implementasi:** phase2_18 harus berjalan setelah phase2_17 dan setelah phase4 (kategori produk), legacy `expense_categories`, `organizations`/`organization_members`, RBAC (`store_role_of`, `has_store_permission`, `store_activity_log`), serta `assert_verified_owner`. Itulah urutan migration yang sudah ada; tidak ada migration lama yang disentuh.

**Urutan kerja Fase A** (mengikuti dependensi): Tahap 0 (skill, graphify, `docs/plan_n_tasks.md`) → Tahap 1 (migration `20261122000000_phase2_18_business_types.sql` + uji PGlite) → Tahap 2 (Flutter: picker, aset wilayah, layar 1/2–2/2, persiapan otomatis, sukses, satu sumber daftar jenis usaha, router) → Tahap 3 (dokumen) → gate akhir.

---

## 1. Model data

Empat tabel data, dua kolom baru, satu constraint diganti. Semua aditif; tidak ada `DROP TABLE`, tidak ada kolom dihapus.

| Tabel | Kolom | Aturan |
|---|---|---|
| `business_types` | `code` PK, `label`, `group_code`, `sort_order`, `is_active`, `created_at`, `updated_at` | `code` cocok `^[a-z0-9_]+$`; `group_code IN ('food_beverage','retail','service','other')`; FK `group_code → business_group_templates`; unik `(group_code, sort_order)` |
| `business_group_templates` | `group_code` PK, `label`, `sort_order`, `inventory_enabled` NOT NULL, `is_service_default` NOT NULL, `updated_at` | 4 baris tetap |
| `business_template_product_categories` | `group_code`, `name`, `sort_order`; PK `(group_code, name)` | 7 baris |
| `business_template_expense_categories` | `group_code`, `name`, `sort_order`; PK `(group_code, name)` | 20 baris |

- **RLS aktif, tanpa policy, tanpa grant ke klien.** Alasannya sama dengan `registered_devices`: RLS aktif + nol hak = nol akses, dan tidak ada policy yang perlu diaudit. `GRANT SELECT` hanya untuk `service_role`. Pembacaan klien lewat RPC `SECURITY DEFINER` (keputusan PO: "hak baca lewat RPC, tanpa hak tabel langsung untuk anon").
- **Seed di migration sendiri** (`INSERT ... ON CONFLICT (code) DO NOTHING` / `ON CONFLICT (group_code, name) DO NOTHING`), sehingga replay tidak mengubah label yang sudah ada dan tidak error saat dijalankan ulang.
- Sumber seed: [Lampiran D](PRODUCT_BLUEPRINT.md#lampiran-d-jenis-usaha-dan-template-dikunci-pk-05-d-06). Uji PGlite membaca tabel Markdown langsung dan mencocokkan 21 kode aktif beserta label, kelompok, dan urutan, baik pada tabel hasil migration maupun respons RPC. Urutan kelompok: Kuliner, Retail, Jasa, Lainnya.
- **Kolom baru `stores.province`, `stores.city`**: `TEXT NULL`, `CHECK (… IS NULL OR (btrim(…) <> '' AND length(…) <= 100))`. Tidak masuk daftar `GRANT UPDATE (kolom)` untuk `authenticated`; penulisan hanya lewat RPC. Konsekuensi: setelah onboarding, provinsi/kota tidak dapat diubah dari layar Pengaturan (di luar lingkup, catat di bagian 12).
- **Pengganti CHECK jenis usaha: FK, bukan validasi RPC saja.** Urutan: (1) seed 21 kode, (2) petakan 5 kode lama pada data, (3) `DROP CONSTRAINT stores_business_type_check`, (4) `ADD CONSTRAINT stores_business_type_fkey FOREIGN KEY (business_type) REFERENCES business_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT`. Alasan: FK menutup jalur tulis mana pun (termasuk service_role dan skrip admin) dan tetap mengizinkan `NULL` untuk akun yang belum onboarding; validasi RPC saja tidak menutup jalur tulis lain dan sudah terbukti bocor di PK-02. Pemetaan data total karena CHECK lama hanya mengizinkan 5 nilai; preflight berhenti dengan pesan jelas bila ada nilai di luar itu.
- **Proyeksi kompatibilitas untuk build lama.** Kolom `stores.business_type` hanya berisi kode baru. Dua RPC baca (`list_authorized_branches`, `get_business_onboarding`) mengembalikan **dua** kunci: `business_type` = kode lama hasil proyeksi (`fnb_*`→`culinary_cafe`, `retail_grocery`→`minimarket`, `retail_*`→`retail_store`, `service_*`→`services`, `other`→`other`) dan `business_type_code` = kode baru. Alasan: build lama memasang `DropdownButtonFormField` cabang dengan 5 kunci; nilai di luar daftar item melempar assertion di mode debug, jadi build lama akan rusak di dialog cabang. Proyeksi bolak-balik identik untuk 5 kode lama (diuji). Klien baru membaca `business_type_code`. Ini pola yang sama dengan cermin `products.category`.
- `business_types` dibaca juga oleh `get_store_setup_defaults()` (bagian 2) supaya form produk baru tahu `is_service` awal dari kelompok tokonya tanpa grant tabel.

## 2. RPC

Semua `SECURITY DEFINER`, `SET search_path = pg_catalog, public`, `REVOKE ALL … FROM PUBLIC, anon`, `GRANT EXECUTE … TO authenticated` (kecuali pembersih P-02: `service_role`). Kode galat mengikuti konvensi yang ada: `42501` otorisasi, `22023` nilai tidak valid, `23514` aturan bisnis, `P0002` tidak ditemukan.

**I. `list_business_types()` → jsonb.** `{groups:[{code,label,sort_order}], types:[{code,label,group_code,sort_order}], templates:{<group>:{product_categories:[…],expense_categories:[…],inventory_enabled,is_service_default}}}`. Satu round trip untuk wizard (picker + pratinjau template 2/2). Hanya tipe `is_active`, diurutkan menurut urutan kelompok lalu urutan tipe di dalamnya. Ditolak untuk `anon`.

**II. `save_business_info(p_owner_name, p_business_name, p_business_type, p_province, p_city, p_address, p_phone)` → jsonb (bentuk `get_business_onboarding`).** Satu transaksi:

1. Otorisasi: `auth.uid()` ada, email terverifikasi, `store = current_store_id()`, dan (`stores.owner_id = auth.uid()` **atau** `organization_role_of(organization_id, auth.uid()) = 'owner'`). `admin` tidak boleh: ini langkah pemilik usaha.
2. Kunci toko dengan `SELECT … FOR UPDATE` sebelum memeriksa state. **Keputusan revisi (a):** jika `onboarding_state = 'ready'`, tolak dengan `23514` (`Onboarding sudah selesai`), seperti `save_initial_settings`. RPC ini hanya untuk onboarding; tidak mengubah profil/toko/organisasi, tidak menjalankan template, dan tidak mencatat audit sukses setelah `ready`.
3. Validasi: nama pemilik dan nama usaha wajib, ≤ 120 karakter; `p_business_type` harus ada di `business_types` dan `is_active` → selain itu `22023`; provinsi/kota opsional, ≤ 100 karakter, tidak boleh hanya spasi.
4. Tulis `profiles.full_name`, `stores.name/business_type/province/city/address/phone/updated_at`, dan `organizations.name = nama usaha` jika nama berubah.
5. `apply_business_template(v_store)` (bagian 4).
6. State tidak pernah mundur: `needs_business_type`/`needs_business_profile` → `needs_initial_sync`; `needs_initial_sync` tetap. `complete_business_onboarding` tetap pemilik transisi ke `ready`.
7. `store_activity_log` aksi `onboarding.business_info_saved`, `detail` = `{business_type_code, keys_changed[], template:{product_categories_added, expense_categories_added}}`. Tanpa nama/telepon di log.
8. Kembalikan `get_business_onboarding()`.

Sebelum `ready`, pemanggilan ulang dengan isian yang sama tidak menambah kategori atau mengubah state. Pemetaan galat klien: `22023` → pesan field; `42501` → "Hanya pemilik usaha…"; `23514` → pesan aturan; lainnya → pesan umum + coba lagi.

**III. `save_initial_settings(p_inventory_enabled boolean, p_tax_enabled boolean, p_tax_rate numeric)` → jsonb.** Otorisasi seperti II langkah 1, ditambah `business_type IS NOT NULL` dan `onboarding_state <> 'ready'` (`23514` "Onboarding sudah selesai"). Validasi tarif: `0 ≤ p_tax_rate ≤ 100`, maksimal 2 desimal; `p_tax_rate` `NULL` dianggap 0. Menulis `inventory_enabled`, `tax_enabled`, `tax_rate`. Guard `guard_store_tax_permission` dan `log_store_settings_change` yang sudah ada tetap berlaku dan tidak dimatikan (pemanggil adalah Owner, jadi lolos dengan izin `store.tax` yang sama). Mengembalikan `get_business_onboarding()`.

`complete_business_onboarding()` tidak diubah. Ia tetap dipanggil alur persiapan sistem seperti sekarang (dan mengisi `business_profile_confirmed_at`).

**IV. `apply_business_template(p_store_id uuid DEFAULT NULL)` → jsonb `{product_categories_added, expense_categories_added, business_group}`.** Lihat bagian 4.

**V. `get_store_setup_defaults()` → jsonb `{business_type_code, business_group, inventory_enabled, is_service_default}`** untuk toko aktif. Dipakai form produk baru (`is_service` awal) dan layar 2/2.

**VI. `list_stale_unverified_accounts(p_min_age_days integer DEFAULT 7)`** — bagian 7, hanya `service_role`.

## 3. RPC lama (build lama) — tetap bekerja

| RPC | Perilaku baru |
|---|---|
| `save_business_type(p_business_type)` | Menerima 5 kode lama **dan** 21 kode baru; kode lama dipetakan (culinary_cafe→fnb_cafe, retail_store→retail_other, minimarket→retail_grocery, services→service_other, other→other) lalu disimpan sebagai kode baru. State → `needs_business_profile` seperti sekarang. Kode tak dikenal → `22023` "Jenis usaha tidak valid" (pesan lama dipertahankan). Tidak menerapkan template (langkahnya baru selesai di `save_business_profile`). |
| `save_business_profile(p_name, p_address, p_phone, p_years_in_business)` | Signature 4 argumen **tidak diubah**. Setelah menulis profil, memanggil `apply_business_template` sehingga akun yang onboarding lewat build lama tetap mendapat template. `years_in_business` tetap disimpan (kolom dibiarkan). |
| `complete_business_onboarding()` | Tidak berubah. |
| `create_branch(...)`, `update_branch_profile(...)` | Menerima kode lama dan baru; menyimpan kode baru. `create_branch` menerapkan template **kategori pengeluaran** cabang baru; `update_branch_profile` **tidak** menerapkan template (keputusan g: mengubah jenis usaha tidak mengubah data). |

## 4. Template: `apply_business_template`

Data (Lampiran D, final):

| Kelompok | Kategori produk | Kategori pengeluaran | `inventory_enabled` | `is_service_default` |
|---|---|---|---|---|
| Kuliner `food_beverage` | Makanan, Minuman, Snack | Bahan Baku, Gas dan Listrik, Upah, Transport, Kemasan, Lain-lain | false | false |
| Retail `retail` | Umum | Pembelian Barang, Listrik dan Air, Upah, Transport, Lain-lain | true | false |
| Jasa `service` | Layanan, Suku Cadang atau Bahan | Bahan dan Suku Cadang, Listrik dan Air, Upah, Transport, Lain-lain | false | true |
| Lainnya `other` | Umum | Operasional, Upah, Transport, Lain-lain | false | false |

Aturan:

- **Hanya menambah, tidak menimpa, tidak menghapus.** Kategori produk: `INSERT … SELECT … ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING` (indeks unik sudah ada). Kategori pengeluaran: `INSERT … SELECT … WHERE NOT EXISTS (lower(btrim(name)) = lower(btrim(baru))) ON CONFLICT DO NOTHING` — indeks unik `(store_id, name)` bersifat case-sensitive, jadi `NOT EXISTS` mencegah duplikat "Upah"/"upah" buatan Owner tanpa menambah indeks baru (menambah indeks bisa gagal bila data lama sudah punya varian huruf).
- **Kelompok ditentukan dari `stores.business_type` tokonya**, bukan argumen bebas; `p_store_id` hanya boleh toko yang aktor boleh kelola (`has_store_permission(store,'store.settings')`), `NULL` = toko aktif.
- Kategori produk per organisasi (dipanggil sekali, cabang baru tidak menambah), kategori pengeluaran per toko (cabang baru mendapat miliknya).
- Mengembalikan jumlah baris yang benar-benar ditambah; `0/0` pada pemanggilan ulang = idempoten.
- **Keputusan butir 4 (rekomendasi: tanpa backfill otomatis).** Toko lama tidak mendapat template otomatis; hanya tindakan Owner lewat `apply_business_template` yang dipicu tombol "Terapkan template" di Pengaturan → Profil Toko. Alasan: hosted punya 0 baris `expense_categories`, jadi tidak ada kerusakan yang perlu ditambal; backfill otomatis akan menyentuh 19 toko tanpa persetujuan pemiliknya dan mengubah data yang bukan urusan migration. Tombol ini bagian dari Tahap 2 (satu `ListTile` + konfirmasi berisi jumlah yang akan ditambah).
- Default saklar di layar 2/2 diambil dari `templates[group]`, bukan dari percabangan kode per jenis.

## 5. Menghentikan trigger seed kategori produk

**Pilihan: `DROP TRIGGER trg_seed_product_categories ON public.organizations`** di phase2_18, bukan membuat fungsi jadi no-op. Alasan: satu pernyataan, mudah diaudit, dan tidak meninggalkan jalur tulis yang "kelihatan aktif". Fungsi `seed_default_product_categories` dibiarkan ada dan diberi `COMMENT` bahwa ia tidak lagi dipasang sebagai trigger sejak PK-05 — supaya migration phase4 tetap dapat diputar ulang apa adanya dan tidak ada dua versi fungsi yang berbeda.

Organisasi lama tidak diubah: 24 baris `product_categories` hosted tetap.

**Dampak ke uji lama** (aturan 1b; akan didaftarkan ulang di laporan Fase A):

| Berkas | Asersi lama | Asersi baru | Alasan |
|---|---|---|---|
| `phase4_product_categories.test.mjs:20-33` | organisasi baru punya `['Makanan','Minuman','Snack','Umum']` | `['Umum']` (hanya dari produk), ditambah uji baru: setelah `save_business_info` kelompok Kuliner → `['Makanan','Minuman','Snack','Umum']` | Seed pindah ke langkah onboarding (keputusan g) |
| `phase4_product_categories.test.mjs:66-69` | duplikat `'MAKANAN'` ditolak | duplikat `'UMUM'` ditolak | Kategori sumber berubah |
| `phase4_product_categories.test.mjs:77-82` | kategori lintas organisasi memakai `'Makanan'` | memakai `'Umum'` | Sama |
| `hosted_phase45_attendance_test.mjs:363` | mengharapkan 3 kategori seed | dipensiunkan dari regresi hosted PK-05 (di luar area), disebut di laporan | Uji hosted, bukan gate lokal |

**Dampak ke build lama:** akun baru dari build lama tidak lagi mendapat 3 kategori saat signUp, tetapi mendapatkannya di akhir `save_business_profile`; layar produk tidak dapat dibuka sebelum onboarding selesai, jadi tidak ada jendela kosong yang terlihat.

## 6. P-03: nama organisasi

`organizations.name` diisi dari nama usaha saat langkah 1/2 disimpan (bagian 2 langkah 4), hanya bila state belum `ready`, dan `ensure_store_organization` (yang menamai organisasi dari `stores.name`) tetap apa adanya. Tidak ada backfill: 19 organisasi hosted dibiarkan; selisih nama hanya kosmetik dan terbaca di `list_authorized_branches.organization_name`. Tidak ada perubahan pada `update_organization_profile`.

## 7. P-02: pembersih akun tak terverifikasi

- **Kandidat** (`list_stale_unverified_accounts`, `service_role` saja; `anon`/`authenticated` → `42501`): email belum terverifikasi, usia melewati batas (default 7 hari; input di bawah 1 dipatok ke 1 hari), bukan akun internal, dan tidak punya data bisnis. Transaksi dan shift diperiksa melalui aktor terkait **dan** `store_id` toko yang dimiliki, termasuk ketika aktor kosong atau berbeda. Toko/organisasi yang dipakai orang lain, register selain bawaan signup, dan dependensi bisnis seperti saved order juga mengecualikan akun.
- **Mode kering mengembalikan** `(user_id, email_masked, created_at, reason)`; `email_masked` = `substr(local,1,2) || '***@' || domain`. Fungsi tidak menghapus apa pun (tidak ada `DELETE` di body; diuji dengan row count sebelum/sesudah).
- **Jalur operasional tetap Auth Admin API.** Skrip `supabase/scripts/cleanup_unverified_accounts.mjs` default `--dry-run`; `--apply` butuh `APPROVE_DELETE_UNVERIFIED=1`. Skrip membaca ulang daftar sebelum tiap DELETE dan berhenti pada galat pertama. Tidak ada grant DELETE baru atau RPC penghapusan.
- **FK signup tetap dipertahankan.** Pada DELETE akun tak terverifikasi di `auth.users`, trigger `trg_cleanup_stale_signup` mengunci baris profil, organisasi, toko, dan register, lalu memeriksa ulang syarat kandidat dengan batas minimum 1 hari. Untuk kandidat, trigger menghapus register bawaan dan toko kosong serta organisasi pribadi yang dibuat saat signup, dalam transaksi DELETE yang sama. FK `stores.owner_id`, `organizations.created_by`, dan `registers.store_id` tidak dilonggarkan. Uji PGlite memakai signup dari fresh snapshot, lalu DELETE `auth.users` dan memeriksa bahwa akun serta baris bootstrap hilang. Uji terpisah memastikan register nonbawaan melindungi akun.
- Fase B menjalankan **mode kering saja**; penghapusan menunggu approval terpisah (keputusan e).
- Tanpa `pg_cron`, tanpa jadwal.

## 8. Flutter

**Alur layar**

| Langkah | Rute | Layar | Isi |
|---|---|---|---|
| 1/2 | `/business-profile` (`/business-type` → redirect ke sini) | `BusinessInfoScreen` (gabungan `business_type_screen` + `business_profile_screen`) | Nama pemilik (terisi `profiles.full_name`, dapat diubah), Nama usaha (wajib), Jenis usaha (picker berpencarian, 21 + kelompok), Provinsi (picker), Kota/Kabupaten (picker, tersaring provinsi), Alamat jalan (opsional), Telepon (opsional). "Lama beroperasi" dihapus. Satu RPC `save_business_info`. |
| 2/2 | `/initial-setup` | `InitialSetupScreen` (ditulis ulang sebagai form) | Kelola stok (default kelompok), Pajak aktif + tarif (izin `store.tax`; saat onboarding aktornya Owner), pratinjau template (kategori produk + pengeluaran), CTA "Simpan dan siapkan sistem" → `save_initial_settings` |
| — | `/setup-progress` (baru) | `SystemPreparationScreen` | Progres `bootstrapProvider` yang sudah ada (2 tahap), tanpa tombol manual; sukses → `/setup-complete` |
| Sukses | `/setup-complete` | `SetupCompleteScreen` | Pesan sukses, tombol "Daftarkan perangkat ini" (→ `/settings/perangkat`, membatalkan timer) dan "Lewati"; otomatis ke `/dashboard` setelah 2,5 detik (Blueprint baris 181: "layar sukses boleh tampil singkat") |

**Router dan gate.** `AppAccessState` tidak berubah (tidak ada state baru). `redirectForAccess`: `needsBusinessType` dan `needsBusinessProfile` → `/business-profile`; `needsInitialSync` → `/initial-setup` atau `/setup-progress`; `setup` mencakup `/setup-progress`. `/business-type` tetap ada sebagai redirect supaya tautan lama dan `app_access_test` tidak putus; `/business-profile` sekarang memuat layar 1/2.

**Satu sumber daftar jenis usaha.** `businessTypesProvider` (async, dari `list_business_types`) dipakai wizard, `branch_form_dialog.dart`, dan Pengaturan cabang; `businessTypeOptions` dan `_businessTypes` dihapus. Empat ikon tetap memakai `group_code`, sehingga jenis yang diganti tetap memperoleh ikon sesuai kelompoknya. Uji Dart mencakup keempat kelompok dan pemilihan Bengkel dan Otomotif di wizard.

**Komponen bersama.** `SearchablePickerSheet` (modal berpencarian) untuk tiga daftar; memakai `showAdaptiveSheet` + `AppTheme.kMaxModalWidth` yang sudah ada (bottom sheet di ponsel, dialog di tablet). Fitur: pencarian tanpa aksen/huruf besar-kecil, fokus awal di kolom pencarian, Tab berurutan mengikuti daftar, Escape menutup, Enter memilih baris, keadaan kosong ("Tidak ada hasil") dan galat, baris terpilih ditandai ikon centang dan `Semantics(selected: true)` sehingga tidak bergantung pada warna, target sentuh ≥ 48 dp. Aturan 48 dp berlaku juga untuk tombol simpan dan tombol kembali.

**Aset wilayah.** `assets/data/wilayah.json` (opsi a: tanpa tabel, tanpa API):

```json
{"source":"…","retrieved":"2026-11-…","provinces":[{"code":"11","name":"Aceh","regencies":[{"code":"11.01","name":"Kabupaten Simeulue"}]}]}
```

Sumber resmi: dokumen kode wilayah Kemendagri (Kepmendagri) — nomor dan tanggal dicatat di `source`/`retrieved` saat aset dibuat. Target jumlah: **38 provinsi, 514 kabupaten/kota (416 kabupaten + 98 kota)**; angka ini berasal dari dua sumber sekunder yang saling cocok (apiindonesia.id, SalzBytes/wilayah_indonesia, diambil 20 Nov 2026) dan **wajib diperiksa ulang terhadap berkas resmi** sebelum aset dipakai. Perkiraan ukuran: ±45 KB JSON mentah, ±12 KB terkompresi. Dimuat sekali dengan `rootBundle.loadString` + `FutureProvider`, tanpa cache disk (aset ikut bundel). Wajib ditambahkan `assets/data/` ke `pubspec.yaml`.

**Validasi.** Nama usaha dan nama pemilik wajib (≤120, sesuai batas server); telepon memakai pola yang sudah ada (`^[+0-9()\-\s]{7,20}$`); tarif pajak 0–100 (koma atau titik diterima); kota hanya dapat dipilih setelah provinsi; provinsi/kota opsional.

**Keadaan.** Loading: kerangka form + tombol nonaktif. Galat RPC: SnackBar + isian tidak hilang (pakai `AsyncValue` dipertahankan seperti komentar di `app_router.dart:414-417`). Offline: pesan "Periksa koneksi" dan tombol coba lagi, tanpa antrean tulis (di luar lingkup PK-09). Keadaan kosong disediakan untuk pratinjau template (kelompok tanpa kategori) dan untuk daftar kota sebelum provinsi dipilih, masing-masing dengan teks yang menyebut sebabnya. Isian yang difokuskan digulir ke atas papan tuts, bukan hanya diberi ruang.

**Warna dan ikon.** Semua warna dari token `AppTheme`; tidak ada hex baru di layar. Ikon kelompok memakai ikon Material yang sudah dipakai repo, ukuran dari tema, tanpa emoji.

**Teks.** Tanpa em dash, tanpa tanda seru, tanpa klaim "dengan mudah". Pesan galat menyebut tindakan berikutnya. Pengalihan otomatis dibatalkan oleh interaksi apa pun; tombol "Lanjut ke Dashboard" tetap ada.

**Layout HP/tablet.** Memakai pola repo: `LayoutBuilder` dengan ambang 600/760/900, lebar maksimum 780 (form) dan 980 (daftar/lembar), `MediaQuery.viewInsetsOf` untuk keyboard, `SafeArea`. Diuji pada lebar 360/420/600/768/1024/1280, lanskap ponsel, dan skala teks 1,0/1,5/2,0 seperti uji layout Fase 2.

**Device:** tombol "Daftarkan perangkat ini" hanya muncul bila fitur perangkat aktif dan belum ada perangkat aktif untuk akun ini (`registeredDevicesProvider` yang ada), bukan percabangan baru.

## 8.1 Tinjauan bagian 8 terhadap skill

Pedoman yang mengikat, dibaca 20 November 2026 dari berkas skill di `C:\Users\ahmad\.agents\skills\`:

| Sumber | Butir yang mengikat bagian 8 |
|---|---|
| `antislop` | R-03 tata letak ponsel bukan versi mengecil; R-25 kontras 4,5:1 teks normal dan 3:1 teks besar; R-26 tidak ada kontrol tanpa aksi; R-27 setiap tampilan data punya keadaan kosong, memuat, dan galat; R-32 fokus terlihat, Tab berurutan, Escape menutup modal; R-39 nama aksesibel dan keadaan disabled; C-5 bukti mengalahkan klaim; R-35 jalankan sebelum menyatakan selesai |
| `antislop-layoutmobile` | Titik henti mengikuti tempat isi rusak, bukan daftar perangkat; dua keadaan saja meninggalkan pita 600–1024 px tanpa desain; target sentuh minimal 44 pt / 48 dp dan tidak berdempetan; papan tuts tidak menutupi isian |
| `antislop-human` | Kontras, fokus, dan label isian harus nyata; umpan balik tidak boleh hanya warna; kontrol ikon wajib punya nama aksesibel; hormati pilihan kurangi gerak |
| `antislop-ui` | Ikon vektor, bukan emoji, ukuran dari token; satu aksen pada momen kunci; ornamen dekoratif tanpa fungsi dihapus |
| `antislop-copywriting` | Tanpa kosakata kosong, tanpa klaim tanpa bukti, tanpa em dash, tanpa huruf tebal berlebihan, tanpa penutup ala chatbot |
| `antislop-code` | Komentar hanya bila menambah fakta; satu komentar per blok logis |
| `ui-ux-pro-max` | Target sentuh 44 pt iOS / 48 dp Android; kontrol native berikut perannya; keadaan disabled jelas; umpan balik tekan 80–150 ms; urutan fokus pembaca layar sama dengan urutan visual; uji 375 px, lanskap, Dynamic Type terbesar, safe area; warna lewat token |

Hasil tinjauan. Kolom terakhir adalah perubahan yang sudah masuk ke bagian 8.

| # | Temuan | Pedoman | Perbaikan |
|---|---|---|---|
| 1 | `SearchablePickerSheet` hanya menyebut `Semantics(selected, button)`; Escape, urutan Tab, dan fokus awal tidak diatur | R-32 | Fokus awal di kolom pencarian, Tab berurutan mengikuti daftar, Escape menutup, Enter memilih baris |
| 2 | Keadaan terpilih hanya sorotan warna | `antislop-human` | Tambah ikon centang dan `Semantics(selected: true)` |
| 3 | Target sentuh 48 dp hanya disebut untuk picker | `antislop-layoutmobile`, `ui-ux-pro-max` | Berlaku untuk semua kontrol baru, termasuk tombol simpan dan tombol kembali |
| 4 | Keadaan kosong hanya ada di picker | R-27 | Tambah keadaan kosong untuk pratinjau template dan untuk kota sebelum provinsi dipilih, dengan teks yang menyebut sebabnya |
| 5 | Papan tuts hanya diberi ruang lewat `viewInsetsOf` | `antislop-human` | Isian yang difokuskan digulir ke atas papan tuts |
| 6 | Pengalihan otomatis ke Dashboard setelah 2,5 detik | R-32, WCAG 2.2.1 | Timer batal oleh interaksi apa pun; tombol "Lanjut ke Dashboard" tetap ada supaya tidak bergantung pada waktu |
| 7 | "Ikon per `group_code`" tanpa menetapkan jenis ikon | `antislop-ui` | Ikon Material bawaan repo, ukuran dari tema, tanpa emoji, tanpa campuran isi dan garis pada tingkat yang sama |
| 8 | Warna tidak disebut | R-25, `ui-ux-pro-max` | Wajib token `AppTheme`; tidak ada hex baru di layar |
| 9 | Teks tombol dan pesan belum diatur | `antislop-copywriting` | Tanpa em dash, tanpa tanda seru, tanpa klaim "dengan mudah"; pesan galat menyebut tindakan berikutnya |
| 10 | Ambang 600/760/900 sudah tiga keadaan | `antislop-layoutmobile` | Dipertahankan dan ditambah uji lanskap ponsel |
| 11 | Berkas baru | `antislop-code` | Satu komentar per blok logis, tanpa pemisah dekoratif |

---

## 9. Dampak ke build lama dan akun di tengah onboarding

| Keadaan | Build lama | Build baru |
|---|---|---|
| Akun baru signUp | Tetap dapat toko/organisasi/register; **tidak** dapat 3 kategori produk sampai onboarding selesai | Sama |
| `needs_business_type` / `needs_business_profile` | Masih dapat menyelesaikan onboarding (RPC lama); setelah 1/2 tersimpan, state = `needs_initial_sync` sehingga build lama melihat layar 1/2 dengan jenis usaha tidak tersorot (proyeksi 5 kode tanpa pilihan yang cocok) — dapat dilanjutkan, tidak rusak | Layar 1/2 terisi |
| `needs_initial_sync` | Lanjut seperti sekarang (`initial-setup` → `setup-complete`) | Layar 2/2 → persiapan otomatis |
| Dialog cabang | Aman karena `business_type` diproyeksikan ke 5 kode lama | Membaca `business_type_code` (21 kode) |
| Form produk | `productCategoriesProvider` kosong → kategori bebas teks tetap bisa (autocomplete), tidak ada perubahan | Sama, `is_service` awal dari kelompok |

Akun yang sudah `ready` tidak berubah sama sekali.

## 10. Rencana uji (merah dulu)

**PGlite** — baru `phase2_18_business_types.test.mjs` (± 52 test):

- Seed: 21 `business_types`, 4 kelompok, 7 kategori produk, 20 kategori pengeluaran, label dan urutan sesuai Lampiran D; replay migration dua kali tanpa galat.
- Constraint: kode tak dikenal → FK `23503`; `NULL` tetap boleh; CHECK lama hilang.
- Pemetaan data: 5 kode lama pada `stores` menjadi kode baru; proyeksi bolak-balik identik.
- Hak: `has_table_privilege` untuk `anon`/`authenticated` = false pada 4 tabel baru; `has_column_privilege` `province`/`city`/`business_type` UPDATE = false; `has_function_privilege('anon', …)` = false untuk semua RPC baru.
- `list_business_types`: 21 tipe, `anon` ditolak, isi template benar.
- `save_business_info`: Owner sukses sebelum `ready`; non-Owner dan `admin` ditolak; jenis tak dikenal ditolak; state maju ke `needs_initial_sync`; `ready` ditolak `23514` tanpa perubahan data, kategori, atau audit; pemanggilan ulang sebelum `ready` menambah 0 kategori; kategori buatan Owner tidak tertimpa.
- Waktu/urutan: panggilan kedua paralel (PGlite satu koneksi — diuji sebagai dua panggilan berturut dan dua transaksi bersarang dengan `SAVEPOINT`) tidak menggandakan kategori; konkurensi nyata diuji di Fase B.
- Template: `apply_business_template` idempoten, menambah tanpa menghapus, menolak non-Owner; `create_branch` memberi kategori pengeluaran kelompok cabang; cabang baru tidak menggandakan kategori produk.
- Seed trigger berhenti: organisasi baru 0 kategori; setelah `save_business_info` kelompok Kuliner = 3 (+ yang sudah ada).
- `save_initial_settings`: menulis stok/pajak; guard `store.tax` tetap menolak non-Owner; `ready` ditolak `23514`; tarif di luar 0–100 ditolak.
- P-02: `authenticated` ditolak `42501`; mode kering tidak menghapus; umur minimum 1 hari; transaksi/shift tanpa aktor tetap mengecualikan pemilik toko; penghapusan signup kosong lolos FK di fresh snapshot dan register nonbawaan tidak dihapus.
- Kompatibilitas: `save_business_type` dengan 5 kode lama memetakan benar; `save_business_profile` 4 argumen tetap jalan dan menerapkan template; `list_authorized_branches` memuat `business_type` (lama) + `business_type_code` (baru).

**Flutter** — ± 38 test baru: picker (cari, kosong, pilih, keyboard, Semantics), layar 1/2 (validasi wajib, prefill, simpan, galat+jeda), layar 2/2 (default kelompok, validasi pajak, pratinjau, simpan), persiapan otomatis + sukses (timer, tombol perangkat membatalkan timer), router (`needsBusinessType`→1/2, `needsInitialSync`→2/2 dan `/setup-progress`, `ready` mengalihkan), aset wilayah (38/514, kode unik, prefiks kota = provinsi, nama tidak kosong), satu sumber daftar di form cabang (21 item), layout 4 layar × 6 lebar × 3 skala teks tanpa overflow.

**Hosted (Fase B, smoke tulis)** — 12 skenario sesuai prompt + konkurensi (`pg`) dua `save_business_info` paralel.

**Perkiraan gate akhir:** `flutter analyze` 0, `flutter test` 892 + ±38, `test:pglite` 455 + ±52, `test:functions` 56, `build:fresh`, `smoke:fresh`, `tool/verify.sh`, `git diff --check`.

## 11. Berkas, risiko, keterbatasan

**Dibuat:** `supabase/migrations/20261122000000_phase2_18_business_types.sql`; `lib/features/business_onboarding/{models/business_type.dart, providers/business_types_provider.dart, repositories/business_types_repository.dart, onboarding_error.dart, screens/business_info_screen.dart, screens/system_preparation_screen.dart, widgets/searchable_picker_sheet.dart, widgets/business_group_icon.dart, widgets/onboarding_feedback.dart, widgets/reveal_on_focus.dart}`; `lib/features/regions/{models/region.dart, providers/region_provider.dart}`; `assets/data/wilayah.json` (dibangun `tool/build_wilayah.mjs`); `supabase/scripts/cleanup_unverified_accounts.mjs`; `supabase/tests/phase2_18_business_types.test.mjs`; uji Dart `test/features/business_onboarding/{business_types_catalog_test.dart, searchable_picker_sheet_test.dart, business_info_screen_test.dart, initial_setup_screen_test.dart, setup_complete_screen_test.dart, pk05_fixtures.dart}`, `test/features/branches/branch_form_dialog_test.dart`, `test/features/regions/region_asset_test.dart`, `test/layout/pk05_onboarding_layout_test.dart`; `docs/PK05_ONBOARDING_DB_PUSH_REVIEW.md` (Tahap 3).

**Diubah:**

- Rute dan gerbang akses: `lib/config/app_router.dart`, `lib/config/app_access.dart`.
- Model, penyedia, dan repositori onboarding: `lib/features/business_onboarding/models/business_onboarding.dart`, `lib/features/business_onboarding/providers/business_onboarding_provider.dart`, `lib/features/business_onboarding/repositories/business_onboarding_repository.dart`.
- Layar wizard: `lib/features/business_onboarding/screens/business_type_screen.dart` (digabung ke layar 1/2), `business_profile_screen.dart`, `initial_setup_screen.dart`, `setup_complete_screen.dart`.
- Layanan bootstrap: `lib/services/bootstrap_service.dart` membaca `business_type_code`.
- Cabang: `lib/features/branches/widgets/branch_form_dialog.dart`, `lib/services/branch_service.dart`, `lib/models/branch.dart`.
- Produk: `lib/screens/products/product_form_screen.dart` mengambil `is_service` awal dari kelompok.
- Pengaturan: `lib/screens/settings/sheets/outlet_settings_sheet.dart` (Profil Toko) mendapat tombol "Terapkan template".
- Uji yang disesuaikan: `test/config/app_access_test.dart` (rute 1/2 dan `/setup-progress`), `test/layout/phase1_onboarding_layout_test.dart` (teks sukses baru dan timer), `supabase/tests/phase4_product_categories.test.mjs`, `supabase/tests/phase2_organization_branch.test.mjs`, `supabase/tests/fixtures/phase2_baseline.sql`, `supabase/tests/phase2_helpers.mjs`.
- Aset dan manifes: `pubspec.yaml` menambah `assets/data/`.
- Harness SQL: `supabase/tests/migration_integrity.test.mjs`, `supabase/tests/build_fresh_setup.mjs`, `supabase/tests/package.json`, dan `supabase/complete_fresh_setup.sql` (regenerasi).
- Dokumen: `README.md`, `docs/README.md`, `docs/ARCHITECTURE.md`, `docs/DATABASE.md`, `docs/QUALITY.md`, `docs/PRODUCT_BLUEPRINT.md`, `docs/PRD.md`, `docs/ROADMAP.md`, `docs/plan_n_tasks.md`.
- Migration lama tidak disentuh, termasuk `20261102000100`.

**Risiko regresi:** (1) daftar migration di `migration_integrity.test.mjs` harus ditambah tepat satu nama; (2) `complete_fresh_setup.sql` harus diregenerasi lewat `build:fresh` agar uji PGlite memuat migration baru; (3) FK jenis usaha membuat penulisan `business_type` di fixture lama gagal bila memakai kode lama — `seedStore` memakai `'ready'` tanpa jenis usaha, jadi aman, tetapi akan diperiksa; (4) dialog cabang build lama.

**Penyimpangan yang tercatat:** `SystemPreparationScreen` tidak memakai tombol mulai, tetapi tetap menampilkan tombol "Ulangi tahap yang gagal" pada keadaan galat. Alasannya R-27: keadaan galat wajib punya jalan keluar. Tombol itu tidak muncul selama persiapan berjalan normal.

**Keterbatasan:** tanpa perangkat nyata; wilayah dari aset statis (tidak menyesuaikan perubahan wilayah sampai aset diperbarui); provinsi/kota tidak dapat diubah setelah onboarding; konkurensi nyata hanya dibuktikan di Fase B.

## 12. Temuan di luar lingkup

1. `stores.province`/`city` tidak punya jalur ubah setelah onboarding (perlu izin `GRANT UPDATE (province, city)` atau RPC kecil di paket berikutnya).
2. Layar Hak Akses per role dan layar input modal awal (Blueprint butir 10) tidak dikerjakan.
3. `/access` belum dipensiunkan; kartu "Langkah berikutnya" di Dashboard (kelas 2) belum ada.
4. `lib/config/app_constants.dart` masih menyimpan daftar kategori produk lama; form produk sudah memakai `productCategoriesProvider`, jadi konstanta itu calon dead code — dibersihkan hanya bila tidak ada pemakai lain.
5. Graf tidak memuat SQL: `graphify` melaporkan 48 berkas `.sql` dilewati karena `tree_sitter_sql` tidak terpasang, sehingga perubahan migration hanya terlihat di kode dan uji, bukan di graf.

---

## Butir keputusan PO (sudah dijawab)

| Butir | Rekomendasi penyusun | Alasan singkat |
|---|---|---|
| 1 | FK ke `business_types` + proyeksi `business_type_code` pada 2 RPC baca | Menutup semua jalur tulis; build lama tetap menampilkan kode yang dikenalnya |
| 4 | Tanpa backfill otomatis; tombol Owner "Terapkan template" | Hosted 0 baris; menghindari perubahan data 19 toko tanpa persetujuan |
| 5 | `DROP TRIGGER` + `COMMENT` pada fungsi seed | Eksplisit; migration phase4 tetap dapat diputar ulang |
| 7 | Mode kering via RPC `service_role`; penghapusan lewat skrip Admin API ber-interlock | `DELETE ON auth.users` dari SQL tidak dibuktikan dan berisiko |

Keempat butir dijawab PO pada 20 November 2026 dengan "ikut rekomendasi penyusun", dengan tambahan: proyeksi 5 kode lama di SQL wajib menulis cabang `retail_grocery` lebih dulu sebelum pola `retail\_%`.

## 13. Hasil Fase A (lokal, 20 November 2026)

Keenam gate di bawah dijalankan ulang dari `D:\Etoong` pada working tree revisi.

| Gate | Perintah | Hasil |
|---|---|---|
| Analisis statis | `flutter analyze` | `No issues found!` |
| Uji Flutter | `flutter test` | 1.024 lulus, 0 gagal |
| Uji PGlite | `npm --prefix supabase/tests run test:pglite` | 504 lulus, 0 gagal, 0 dilewati |
| Uji Edge Function | `npm run test:functions` | 56 lulus, 0 gagal |
| Snapshot baru | `npm --prefix supabase/tests run build:fresh` | PASS, 46 sumber, 42 tabel publik, 193 fungsi publik |
| Smoke snapshot | `npm --prefix supabase/tests run smoke:fresh` | PASS (shift, penjualan, saved order, stok, ledger) |

Revisi menambah 5 uji PGlite (T46–T50) dan 1 uji Dart (ikon empat kelompok). T01 dan T15 sebelumnya hanya memeriksa jumlah; keduanya sekarang membandingkan katalog dengan Lampiran D langsung. Detail regresi dan asersi uji lama yang berubah ada di [QUALITY.md](QUALITY.md#pk-05-fase-a-lokal-20-november-2026).

Aset wilayah dan graf tidak dibangun ulang sebagai bagian dari gate revisi.

Belum dijalankan di Fase A: `db push`, verifikasi hosted, smoke tulis hosted, uji perangkat, UAT per peran. Keputusan Fase B ada di `docs/PK05_ONBOARDING_DB_PUSH_REVIEW.md`.
