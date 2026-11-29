# Paket review db push H6b-a: Perluasan `create_branch` dan `copy_catalog` (D5, D6, K9, K28–K30)

Fase A terverifikasi lokal (server saja). Tidak ada perubahan Flutter atau Edge
Function dalam paket server ini. Pengerjaan lokal wizard Flutter H6b-b mendahului
Fase B. Rilis Flutter menunggu migration dan verifikasi Fase B.

| Item | Nilai |
|---|---|
| Migration | [`20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql`](../supabase/migrations/20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql) |
| SHA-256 (LF, isi Git) | `D7739DFAF61B94C9E39C7CEA3CFAD5F3DDE4E0151AB7B42B8317B81983014839` |
| Edge Function | Tidak ada perubahan atau deploy Edge Function. |
| Klien Flutter | Tidak ada perubahan di H6b-a; kompatibel dengan build aplikasi lama maupun wizard H6b-b mendatang. |
| Bukti lokal | Lihat bagian H6b-a di [QUALITY.md](QUALITY.md#h6b-a-perluasan-create_branch-dan-copy_catalog). |

SHA-256 sebelumnya: `D595930C513A03E30D8F3716818ADC7D2E065044A3ED9711F7D3AF2C9EF79AE2`
(`9dc2065`). File dikoreksi dengan persetujuan PO agar percobaan salin dari sumber
kosong tidak menandai katalog sudah disalin. Sebelum edit, kueri baca-saja pada
`supabase_migrations.schema_migrations` di Etoong Dev menghasilkan 41 migration,
versi terakhir `20261202000000`, dan 0 entri `20261203000000`.

## Fungsi yang dibuat ulang dan fungsi baru

| Fungsi | Sumber terakhir | Perubahan |
|---|---|---|
| `create_branch(9-arg)` | `phase2_18` / `phase2_07` (5-arg) | Signature 5-arg lama (`TEXT, TEXT, TEXT, TEXT, BOOLEAN`) di-`DROP FUNCTION IF EXISTS` lalu dibuat ulang dengan 4 parameter opsional berurutan di akhir (`p_province`, `p_city`, `p_tax_enabled`, `p_tax_rate`, semua `DEFAULT NULL`, mengikuti pola H3/`phase2_26`). Pajak yang `NULL` meniru cabang aktif pemanggil (`current_store_id()`). |
| `pk08_guard_product_status()` | `phase2_19:161` | Diperbarui dengan `CREATE OR REPLACE`: melewati guard izin hapus dan penulisan log `product.deactivated` saat GUC transaksi-lokal `etoong.catalog_copy_rpc = 'on'`, agar produk nonaktif dapat disalin tanpa audit berisi nama produk. |
| `sync_product_category()` | `phase2_19` | Diperbarui dengan `CREATE OR REPLACE`: mengizinkan salinan produk tetap terhubung ke `category_id` arsip satu organisasi saat `etoong.catalog_copy_rpc = 'on'`. |
| `copy_catalog(uuid, uuid)` | Baru | `SECURITY DEFINER`, `SET search_path = pg_catalog, public`. Menyalin katalog cabang sumber ke cabang tujuan dalam satu organisasi milik Pemilik secara idempoten dengan `current_stock = 0`. |

## Hak eksekusi (ACL)

| Fungsi | `anon` | `authenticated` | `service_role` | Catatan |
|---|---|---|---|---|
| `create_branch(9-arg)` | Tidak | Ya | Ya | Sama persis dengan `create_branch(5-arg)` di Etoong Dev: `REVOKE ALL FROM PUBLIC, anon`, `GRANT TO authenticated`. `service_role` tetap memegang `EXECUTE` dari default privilege Postgres (terbukti pada baseline `20261128_122819_baseline_h6b`), jadi bukan hak baru dan bukan regresi. |
| `copy_catalog(uuid, uuid)` | Tidak | Ya | Tidak | Hanya Pemilik terautentikasi (`REVOKE ALL FROM PUBLIC, anon, authenticated, service_role`, `GRANT TO authenticated`). |
| `pk08_guard_product_status()` | Tidak | Tidak | Tidak | Trigger function (`REVOKE ALL FROM PUBLIC, anon, authenticated, service_role`). |
| `sync_product_category()` | Tidak | Tidak | Tidak | Trigger function (`REVOKE ALL FROM PUBLIC, anon, authenticated, service_role`). |

## Kompatibilitas build aplikasi lama

- **Panggilan 5 named argument dan positional 1–5 argumen tetap berjalan:**
  build aplikasi lama yang memanggil `create_branch(p_name => ..., p_address => ..., p_phone => ..., p_business_type => ..., p_inventory_enabled => ...)` termasuk kode jenis usaha lama (seperti `'minimarket'`) tetap memanggil fungsi baru karena keempat parameter baru berada di akhir dan bertipe `DEFAULT NULL`.
- **Perilaku lama tetap:** kode jenis usaha dipetakan lewat `canonical_business_type_code()` dan boleh berbeda dari cabang lain dalam satu organisasi (`D5`), `REG-01` (`Kasir Utama`) tetap dibuat otomatis oleh `trg_ensure_default_register`, Pemilik tetap didaftarkan di `store_members` oleh `trg_ensure_store_owner_membership`, kategori template diisi oleh `apply_business_template()`, `onboarding_state` langsung `'ready'`, log `branch.created` tercatat, dan objek JSONB keluaran tetap memuat `id`, `organization_id`, `name`, `is_active` (ditambah field baru `business_type`, `inventory_enabled`, `province`, `city`, `tax_enabled`, `tax_rate` yang aman diabaikan oleh klien lama).
- **Pewarisan & validasi pajak serta lokasi (`K29`):** bila `p_tax_enabled` atau `p_tax_rate` bernilai `NULL`, nilainya meniru cabang aktif pemanggil (`current_store_id()`). Tarif pajak divalidasi `0 <= rate <= 100` dan maksimal 2 desimal (konsisten dengan `stores_tax_rate_range` dan jalur ubah pajak di `phase2_18`). `p_province` dan `p_city` dirapikan dengan `btrim`; string kosong/spasi menjadi `NULL`; panjang maksimal 100 karakter; mengisi `p_city` tanpa `p_province` ditolak `22023`.
- **Perubahan perilaku sesi perangkat:** `create_branch` kini memanggil `private_assert_session_active()`, termasuk untuk panggilan 5 argumen dari build lama. Sesi perangkat Pemilik yang dicabut ditolak `42501`; sesi aktif tetap bisa membuat cabang.

## Trigger pajak dan audit `stores` saat `create_branch`

Pemeriksaan pada [`20261118000000_phase2_14_role_enforcement.sql`](../supabase/migrations/20261118000000_phase2_14_role_enforcement.sql#L935-L1030) membuktikan:

1. `guard_store_tax_permission` dipasang **`BEFORE UPDATE ON public.stores`**.
2. `log_store_settings_change` dipasang **`AFTER UPDATE ON public.stores`**.

Karena keduanya hanya berjalan pada `UPDATE` (bukan `INSERT`), `INSERT INTO public.stores` dari dalam `create_branch` tetap lolos tanpa mengaktifkan GUC `etoong.store_tax_rpc` dan tidak memicu entri `store.settings_updated`. Sebagai audit pembentukan cabang, `create_branch` langsung menulis baris `branch.created` ke `store_activity_log` lengkap dengan `organization_id`, `business_type_code`, `inventory_enabled`, `tax_enabled`, `tax_rate`, `province`, dan `city`.

## Kolom tabel `public.products` dan aturan `copy_catalog`

Berikut seluruh 20 kolom tabel `public.products` pada snapshot terbaru (`complete_fresh_setup.sql` / `information_schema.columns`):

| Kolom | Disalin? | Nilai / Alasan |
|---|---|---|
| `id` | Tidak (baru) | `gen_random_uuid()` otomatis untuk baris baru di cabang tujuan. |
| `store_id` | Tidak (tujuan) | Diisi `p_to_store` milik cabang tujuan. |
| `category_id` | Ya | Referensi `product_categories.id` milik organisasi yang sama (`K9`), tetap valid lintas cabang satu usaha. |
| `name` | Ya | Bagian inti katalog (`K9`). |
| `category` | Ya | Nama kategori produk, diselaraskan oleh trigger `sync_product_category`. |
| `price` | Ya | Harga jual ikut disalin (`K9`). |
| `description` | Ya | Metadata deskripsi katalog. |
| `sku` | Ya | Kode SKU produk ikut disalin (indeks unik per `store_id`). |
| `barcode` | Ya | Kode barcode produk ikut disalin (indeks unik per `store_id`). |
| `unit` | Ya | Satuan produk (`NOT NULL`, default `'pcs'`). |
| `purchase_price` | Ya | Harga beli acuan produk. |
| `is_service` | Ya | Penanda produk jasa / non-stok. |
| `min_stock` | Ya | Batas stok minimum sebagai konfigurasi katalog (bukan saldo stok). |
| `image_url` | Ya | URL gambar produk (lihat keputusan `image_url` di bawah). |
| `is_active` | Ya | Status aktif maupun nonaktif dipertahankan persis seperti sumber (`K9`). |
| `track_stock` | Ya | Konfigurasi pelacakan stok ikut disalin. |
| `current_stock` | Tidak (`0`) | Selalu diisi `0` (`K9`); cabang baru mulai dari stok nol. Trigger `trg_record_product_opening_stock` hanya menulis `stock_movements` bila `NEW.current_stock <> 0`, sehingga **nol** baris `opening_balance` maupun baris `stock_movements` lain terbuat di cabang tujuan. |
| `created_by` | Tidak (pemanggil) | Diisi `auth.uid()` (Pemilik yang menjalankan `copy_catalog`). |
| `created_at` | Tidak (baru) | Default `now()` saat penyalinan di cabang tujuan. |
| `updated_at` | Tidak (baru) | Default `now()` saat penyalinan di cabang tujuan. |

### Tabel lain yang menunjuk ke `public.products` (FK PostgreSQL)

Kueri katalog constraint (`pg_constraint` di skema `public` dengan `confrelid = 'public.products'::regclass`) menemukan tepat **5 tabel**:

1. `goods_receipt_items (product_id)` — `ON DELETE RESTRICT`
2. `purchase_invoice_items (product_id)` — `ON DELETE RESTRICT`
3. `stock_movements (product_id)` — `ON DELETE RESTRICT`
4. `stock_opname_items (product_id)` — `ON DELETE RESTRICT`
5. `transaction_items (product_id)` — `ON DELETE SET NULL`

Kelimanya adalah tabel transaksi/mutasi stok operasional cabang asal, bukan definisi katalog, sehingga **tidak ada yang disalin**.

## Keputusan `image_url` (bukti dari kode)

`copy_catalog` **menyalin nilai `image_url`** dari cabang sumber. Buktinya:

- Pemeriksaan seluruh migrasi SQL (`supabase/migrations/`), snapshot (`supabase/complete_fresh_setup.sql`), Edge Functions (`supabase/functions/`), dan aplikasi Flutter (`lib/`) menunjukkan **tidak ada bucket Supabase Storage maupun kebijakan RLS pada `storage.objects`** untuk berkas gambar produk.
- Kolom `products.image_url` (`20261103000200_phase2_02_product_metadata.sql:16`, `lib/models/product.dart`, `lib/services/product_service.dart`) hanya menyimpan string URL opsional biasa. Karena URL tidak merujuk berkas terisolasi per `store_id` yang dijaga policy Storage, menyalin URL tidak melanggar akses antartoko maupun menghasilkan tautan buntu milik toko lain. *(Catatan: bila suatu saat sistem menambahkan unggahan berkas ke bucket Storage privat berpath `store_id`, logika salin `image_url` harus diperbarui.)*

## Keamanan, konkurensi, dan sesi perangkat

1. **Guard kepemilikan & sesi:** `copy_catalog` memanggil `private_assert_session_active()` (sesi perangkat aktif Pemilik diizinkan; sesi perangkat yang dicabut ditolak `42501`), lalu mensyaratkan pemanggil berwenang sebagai Pemilik di kedua cabang (`stores.owner_id`, `organization_members` owner/admin aktif, atau `store_members` owner aktif), kedua cabang berbeda, keduanya aktif (`23514`), dan berasal dari organisasi yang sama (`42501`). Pengecekan kepemilikan pra-kunci membaca kolom secara langsung alih-alih `private_store_role_of` karena `private_store_role_of` mengembalikan `NULL` untuk toko nonaktif (`phase2_07:132`), sehingga cabang nonaktif tetap mengembalikan galat jelas `'Kedua cabang harus aktif'` (`23514`).
2. **Penguncian baris (`FOR SHARE` / `FOR UPDATE`):** baris `stores` sumber (`FOR SHARE`) dan tujuan (`FOR UPDATE`) dikunci dalam urutan UUID untuk mencegah deadlock dan race condition antara dua pemanggilan `copy_catalog` paralel ke cabang tujuan yang sama.
3. **Idempotensi & anti-timpa (`K30`):** bila `store_activity_log` tujuan sudah memiliki entri `'catalog.copied'` dengan `detail->>'from_store' = p_from_store`, fungsi mengembalikan `{"ok": true, "copied": 0, "already_copied": true}` tanpa menulis produk maupun log tambahan. Bila cabang tujuan sudah memiliki baris `products` (aktif maupun nonaktif) dan bukan hasil salinan pasangan tersebut, transaksi ditolak `23514` (`'Katalog cabang tujuan sudah berisi produk'`).
4. **Satu transaksi & sumber kosong:** `INSERT INTO public.products ... SELECT ...` mencatat satu entri `catalog.copied` berdetail `{from_store, count}` hanya bila ada produk tersalin. Sumber kosong mengembalikan `{"ok": true, "copied": 0, "already_copied": false}` tanpa log, sehingga penyalinan setelah sumber diisi tetap berjalan. Baris tujuan terkunci `FOR UPDATE` selama transaksi. Katalog besar berisiko mengenai batas waktu PostgREST karena trigger dan indeks dievaluasi per baris.

## Risiko dan dampak

- **Klien Flutter lama:** panggilan `create_branch` 5 argumen dan struktur hasil tetap kompatibel. Sesi perangkat yang dicabut kini harus masuk lagi sebelum membuat cabang.
- **Test lama:** seluruh suite PGlite lama (termasuk test cabang, produk, stok, kategori, dan karyawan) lulus tanpa mengubah satu assertion pun.
- **Bypass trigger lewat GUC `etoong.catalog_copy_rpc`:** hanya diset transaksi-lokal (`set_config(..., TRUE)`) di dalam fungsi `SECURITY DEFINER` `copy_catalog`. Panggilan SQL langsung oleh `authenticated` ke tabel `products` tidak membypass guard status/kategori karena klien tidak memegang hak memanggil trigger atau menjalankan blok SQL bebas lewat PostgREST.

## Urutan rilis (Fase B)

1. **Gate 1 Fase B:** backup pra-push `Etoong Dev` + verifikasi checksum, catat daftar migration terakhir (`20261202000000`), dan jalankan dry-run.
2. Terapkan **migration saja** (`supabase db push` untuk `20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql`) setelah approval eksplisit PO. Tidak ada deploy Edge Function.
3. Verifikasi baca-saja pasca-push: jumlah migration bertambah 1, signature `create_branch` 9-arg dan `copy_catalog(uuid, uuid)` terpasang, `anon` tidak punya `EXECUTE` pada keduanya, `service_role` hanya pada `create_branch` seperti baseline, fungsi trigger tetap `REVOKE ALL`.
4. Jalankan smoke hosted Fase B (skenario di bawah) lalu suite regresi.
5. Rilis Flutter H6b-b sesudah Fase B lulus.

## Rencana smoke hosted Fase B

Gunakan akun Pemilik QA, cabang sumber QA A (yang memiliki produk aktif/nonaktif dan kategori), serta buat cabang uji sementara B dan C:

1. **Kompatibilitas lama & parameter baru `create_branch`:** buat cabang uji sementara B memakai parameter baru (`p_province`, `p_city`, `p_tax_enabled`, `p_tax_rate`), dan pastikan panggilan 5 named argumen lama pada test regresi tetap berhasil dengan pewarisan pajak.
2. **`copy_catalog` pertama kali (`A -> B`):** pastikan respons `{ok: true, copied: N, already_copied: false}`, produk aktif dan nonaktif ikut tersalin dengan harga/kategori/SKU/barcode/unit/`image_url` sumber, semua `current_stock = 0`, nol baris `stock_movements` di B, produk A utuh, dan log `catalog.copied` tercipta di B.
3. **Idempotensi replay (`A -> B`):** panggil `copy_catalog(A, B)` lagi; pastikan respons `{ok: true, copied: 0, already_copied: true}` dan jumlah produk di B tetap `N`.
4. **Target berisi & guard otorisasi:** buat 1 produk di cabang sementara C lalu panggil `copy_catalog(A, C)` -> harus ditolak `23514`; panggil sebagai non-Pemilik / Manajer -> ditolak `42501`.
5. **Cleanup:** hapus produk uji, register, dan cabang sementara B/C (atau kembalikan ke baseline hosted), verifikasi tidak ada fixture QA tertinggal dan baseline kembali bersih.

## Hasil Fase B di Etoong Dev (29 November 2026)

Status: **H6b deployed ke server (`Etoong Dev`, `yxqfxlcduvbfbfyrpvbg`)**; build
aplikasi H6b-b menunggu rilis. Tidak ada deploy Edge Function.

- **Backup & dry-run (Tahap 1–2, 28 November 2026):**
  `D:\Etoong-db-backups\20261128_130112_pra_h6b` (327 berkas, 327 checksum
  SHA-256 cocok, 43 tabel, `migration_history.csv` 41 baris terakhir
  `20261202000000`), dry-run tepat satu migration
  `20261203000000_phase2_29_branch_wizard_and_catalog_copy.sql`, smoke
  `--dry-run` lulus baca-saja.
- **Push & verifikasi baca-saja (Tahap 3, 29 November 2026):**
  `supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes` menerapkan tepat satu
  migration. Pasca-push read-only (`.dart_tool/h6b_post_push_verify.json` vs
  `baseline.json`): riwayat **42/42** (terakhir `20261203000000`), fungsi publik
  **219**, `create_branch` 9-arg (`anon`/`PUBLIC` tanpa `EXECUTE`,
  `authenticated`/`postgres`/`service_role` sesuai baseline 5-arg),
  `copy_catalog(uuid, uuid)` hanya `authenticated` (`postgres` pemilik,
  `anon`/`service_role`/`PUBLIC` `false`), trigger `pk08_guard_product_status()`
  dan `sync_product_category()` ACL `{postgres=X/postgres}` identik baseline,
  sidik jari 9 tabel dan baris QA `QA Laci Bersama` identik 100%.

### Smoke tulis hosted H6b (`run=0797c76d-234e-40f2-9eae-d8e0e68b37ea`)

Log: `.dart_tool/h6b-phase-b-regressions/branch-wizard-catalog-copy.log` (exit
code `0`). Prefiks run: `"QA Branch Wizard 0797c76d-234e-40f2-9eae-d8e0e68b37ea"`;
9 cabang uji: `Lama`, `Profil`, `Sumber`, `Berisi`, `Sumber Kosong`, `Ulangan`,
`Serentak`, `Ditolak`, `Pengaman`.

| Kasus | Hasil |
|---|---|
| a | Lulus: `create_branch` 5 argumen lama (`p_business_type: 'minimarket'`) memetakan ke `'retail_grocery'`, mewarisi `tax_enabled`/`tax_rate`/`inventory_enabled` toko QA aktif, membuat `REG-01` dan keanggotaan Pemilik aktif. |
| b | Lulus: `create_branch` 9 argumen memangkas spasi profil, menyimpan pengaturan eksplisit (`other`, `!inventory_enabled`, `Jawa Barat`, `Kota Bandung`, `!tax_enabled`, `7.5`), dan menolak `101`, `7.125`, dan kota tanpa provinsi dengan `22023`. |
| c | Lulus: Manajer & Kasir via `device-login` ditolak `42501` pada `create_branch` (`Akses organisasi ditolak`) dan `copy_catalog` (`Hanya Pemilik yang boleh menyalin katalog`). Jatah rate limit login terpakai: `store/300s: 2/25`, `store/3600s: 2/300`, `device/300s: 2/25` (IP bucket kedaluwarsa alami tanpa `H6B_SMOKE_CLIENT_IP`). |
| d | Lulus: `copy_catalog` menyalin 3 produk (termasuk nonaktif & jasa) dengan atribut sumber dan ID baru, `current_stock = 0`, **`0` baris `stock_movements` (`opening_balance`)** di cabang tujuan, katalog sumber utuh, audit `catalog.copied` `{from_store, count: 3}`, dan **`0` audit `product.%`**. |
| e | Lulus: replay mengembalikan `{ok: true, copied: 0, already_copied: true}` tanpa duplikasi; tujuan berisi ditolak `23514`; sumber kosong `{ok: true, copied: 0, already_copied: false}` tanpa audit lalu berhasil menyalin 1 produk setelah diisi. |
| f | Lulus: dua pemanggilan `Promise.allSettled([copy, copy])` ke tujuan `Serentak` menghasilkan tepat satu `{ok: true, copied: 3, already_copied: false}` dan satu `{ok: true, copied: 0, already_copied: true}`, tujuan berisi 3 produk (bukan 6) dan 1 audit. |
| g | Lulus: cabang nonaktif ditolak `23514` (`Kedua cabang harus aktif`); lintas organisasi antar-Pemilik QA ditolak `42501`; kasus sesama Pemilik lintas usaha di-SKIP (fixture tidak tersedia; tercakup PGlite). |
| h | Lulus: cleanup selesai; `Sisa cleanup`: seluruh 15 metrik residu (`assignments`, `audit`, `auth_sessions`, `auth_users`, `branches`, `buckets`, `device_sessions`, `devices`, `employees`, `expense_categories`, `members`, `pin_proofs`, `products`, `registers`, `stock_movements`) = `0`, `owner_restored = 1`. |

Verifikasi baca-saja pasca-cleanup (`.dart_tool/h6b_post_smoke_verify.json`): 9
cabang uji hilang (`0`), `profiles.store_id` Pemilik QA kembali ke
`ce49e89b-6f51-4204-a639-8c70e2b1f08e`, delta `product_categories` organisasi QA
`0` (tetap 34), delta `expense_categories` `0` (tetap 18), audit residu `0`
(`store_activity_log` tetap 213), dan sidik jari seluruh 9 tabel + baris QA
identik 100% dengan baseline.

### Regresi hosted (setelah jeda >= 5 menit)

Seluruh 9 suite dijalankan berurutan pada 29 November 2026 (`12:25–12:33 WIB`):

| Suite | Hasil | Log |
|---|---|---|
| `pk06c` | **9/9 lulus** (exit `0`), cleanup selesai | `.dart_tool/h6b-phase-b-regressions/pk06c.log` |
| `shared-register-shift` | **9/9 lulus** (exit `0`), cleanup sesi/PIN/bucket selesai; residu append-only di toko QA permanen `8` ledger + `1` transaksi + `12` audit | `.dart_tool/h6b-phase-b-regressions/shared-register-shift.log` |
| `h2` | **7/7 lulus** (exit `0`); cleanup via manifest `qa_h2_mx1edc7r_969281db.json` menghapus seluruh fixture & 2 IP bucket (exit `1` hanya pada perbandingan akhir `store_activity_log` 225 vs 240 akibat residu append-only suite lain) | `.dart_tool/h6b-phase-b-regressions/h2.log` |
| `h3` | **6/6 lulus** (exit `0`); cleanup via manifest `qa_h3_mx1edgrq_a738a83f.json` menghapus seluruh fixture & 6 IP bucket (exit `1` hanya pada perbandingan akhir `store_activity_log` 233 vs 248 akibat residu append-only suite lain) | `.dart_tool/h6b-phase-b-regressions/h3.log` |
| `h1` | **7/7 lulus** (exit `0`), cleanup selesai | `.dart_tool/h6b-phase-b-regressions/h1.log` |
| `pk06a` | **9/9 lulus** (exit `0`), cleanup selesai | `.dart_tool/h6b-phase-b-regressions/pk06a.log` |
| `employee-profile-details` | **a–i lulus** (exit `0`), semua hitungan sisa cleanup `0` | `.dart_tool/h6b-phase-b-regressions/employee-profile-details.log` |
| `employee-multi-branch-access` | **a–h & g2 (5/5) lulus** (exit `0`), temuan g2 `0/5` 500/40P01 & `0/5` dua cabang hidup, sisa cleanup `0`, residu audit cabang A `15`, rate limit terpakai `13` | `.dart_tool/h6b-phase-b-regressions/employee-multi-branch-access.log` |
| `pk04a` | **10/10 lulus** (exit `0`), cleanup selesai | `.dart_tool/h6b-phase-b-regressions/pk04a.log` |

`device-pairing-codes` dan `pk06b` tidak dijalankan. Pemeriksaan baca-saja akhir
(`.dart_tool/h6b_post_regressions_verify.json`): 8 tabel (`stores` 28,
`products` 12, `product_categories` 34, `expense_categories` 18,
`stock_movements` 4, `store_members` 25, `employees` 9) serta `qa` identik 100%
dengan baseline; `registered_devices` 13 ID identik (hanya pembaruan timestamp
perangkat QA); `store_activity_log` 213 → 240 (+27 baris append-only: 12 dari
`shared-register-shift` + 15 dari `employee-multi-branch-access`); `0` akun Auth
sementara baru dari run ini tertinggal.
