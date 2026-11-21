# PK-08: paket review `db push`

**Fase B dijalankan 21 November 2026 setelah PO menulis `approve Fase B PK-08`.** Target: **Etoong Dev**, ref `yxqfxlcduvbfbfyrpvbg`. Hasil aktual ada di bagian [Hasil Fase B](#hasil-fase-b-21-november-2026); bagian Gate 0 sampai Gate 3 di bawah tetap menjadi rencana yang diikuti. Smoke tulis memakai `APPROVE_SMOKE_TULIS=1`. Lapis 3 hanya dengan persetujuan tambahan **`setuju satu penjualan hosted PK-08`**; persetujuan itu tidak diberikan, jadi Lapis 3 tidak dijalankan. Tidak ada koneksi PostgreSQL langsung, password database, atau transaksi rollback-only di hosted. Desain: [PK08_DESIGN.md](PK08_DESIGN.md).

## Perubahan yang akan direview

| Item | Bukti Fase A |
|---|---|
| Migration | `supabase/migrations/20261123000000_phase2_19_product_lifecycle.sql`, 372 baris. SHA-256 `5dcef2f777ff1a99e4a497909225897fd4243f9751cbf90c8b403d1bf6ac0fdd`. Replay dua kali lulus di PGlite. Gate 1 tetap wajib mengukur prasyarat hosted. |
| Objek | RPC create/rename/status/list kategori, RPC hapus produk, trigger status produk dan penolak item jual, fungsi sinkronisasi kategori. Tanpa tabel atau kolom baru, tanpa trigger JSON atau draf pembelian. |
| Data dan ACL | Tidak ada DML pada produk/kategori atau riwayat saat push. `store_role_permissions` naik 76 → 78 (29 izin), satu-satunya delta jumlah baris yang diharapkan. Kategori SELECT tetap; kategori INSERT/UPDATE dan produk DELETE dari API dicabut. |
| Kompatibilitas | DB dulu baru Flutter. Aplikasi lama kehilangan hard delete via tabel, dan checkout nonaktif ditolak meski masih terlihat dari cache. Alur produk aktif, template dan struk/riwayat tidak dimigrasikan. Jangan membuka kembali jalur DELETE untuk mendukung klien lama. |
| Edge Function | Tidak ada perubahan `supabase/functions/`. Uji lokal 56/56; status hosted belum diperiksa. Jangan deploy ulang. |

## Gate 0. Lokal

1. Jalankan `git status --short --branch`, `git diff --check` dan `Get-FileHash -Algorithm SHA256 'supabase\migrations\20261123000000_phase2_19_product_lifecycle.sql'`. SHA-256 harus sama dengan catatan Fase A. Tidak harus clean bila kerja Fase A belum di-commit, tetapi tidak boleh ada perubahan tak terduga. Tidak ada commit, push git atau staging `.exvisit/` maupun `graphify-out/`.
2. `supabase --version` harus `3.0.0`; abaikan banner update. Verifikasi `supabase\.temp\project-ref` dan target eksplisit pada setiap perintah. Tidak menjalankan `supabase db reset`, `migration repair`, upgrade CLI, atau edit file lama.
3. Baca bukti Fase A: hasil merah/hijau, gate lengkap, matriks ACL, katalog FK, dan skrip smoke dengan manifest cleanup. PGlite tidak membuktikan balapan lintas koneksi; ini bukan blocker yang ditambahkan ke Gate 0. Jangan mengisi hasil gate dari baseline.

## Gate 1. Hosted read-only, sebelum push

Jalankan file SQL pemeriksaan (hanya SELECT) dengan:

```powershell
supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json -f <file.sql> 2>$null
```

Simpan JSON aktual, status keluar dan stderr terpisah bila ada kegagalan. Jika perintah nonzero, periksa artefak/error untuk membedakan banner dan SQL yang gagal. Lakukan `supabase functions list --project-ref yxqfxlcduvbfbfyrpvbg` untuk status Edge, bukan deploy.

| Pemeriksaan | Harapan sebelum PK-08, harus diukur |
|---|---|
| Migration dan katalog | History 31, versi terakhir `20261122000000`, tanpa duplikat/versi tak dikenal; 42 tabel dan 193 fungsi menurut baseline hosted, definisi hitung eksplisit dan dipakai lagi sesudah push; 6 Edge Function ACTIVE. |
| Row count | Hitung persis 42 tabel publik lama dan tabel Auth yang relevan. Acuan: `products=8`, `product_categories=24`, `transactions=4`, `cash_shifts=2`, `store_activity_log=11`, `auth.users=27`, `profiles=27`, `organizations=19`, `stores=19`, `store_role_permissions=76`. **Ukur** `transaction_items`, `stock_movements`, saved orders/receipt, pembelian/penerimaan, opname, ledger, idempotency dan semua tabel lain. Jangan mengasumsikan nol. |
| Data dilindungi | Ambil sidik jari konten produk dan kategori existing berdasarkan urutan ID, bukan hanya count (JSONB deterministik); simpan daftar PK baseline di bukti terbatas. Simpan snapshot baris shift `2c969903-a908-4b96-8c1b-74476905354c` dan pastikan `status=open`; tidak boleh dipakai atau ditutup. Simpan fingerprint data lain yang mungkin terdampak. |
| FK ke produk | `pg_constraint`: `contype='f' AND confrelid='public.products'::regclass`, proyeksikan schema/tabel, kolom melalui `conkey`/`confkey`, nama, def dan `confdeltype` terurut. Bandingkan dengan lima FK baseline PGlite, bukan hanya jumlah. Catat inbound store/org/Auth yang mempengaruhi cleanup. |
| Non-FK | Inventaris kolom produk-ID/JSON di `information_schema.columns`, bentuk riil `saved_orders.items`, `saved_order_sync_operations.payload.items` (status/outcome + jalur), receipt checkout/convert `rpc_idempotency.response`, log/snapshot/ledger. Laporkan jumlah per jenis dan bentuk tidak dikenal saja; tidak menampilkan payload pelanggan. Bila ada rujukan baru yang tidak dijaga, berhenti. |
| Policy, trigger, ACL | `pg_policies` dan `pg_trigger`/`pg_get_triggerdef` di `products`, `product_categories`, `transaction_items`, pembelian, saved order dan tabel terkait. Periksa mode enable, fungsi/owner, trigger timestamp/guard/stok/audit serta absennya trigger seed lama. `has_table_privilege`, `has_column_privilege`, `has_function_privilege` untuk `anon`, `authenticated`, `service_role` dengan signature eksplisit; cek ACL tabel dan kolom, default grants, RLS. Jalankan pemeriksaan owner/`TRIGGER` dengan role migrasi yang benar (`postgres` jika terkonfirmasi), bukan menganggap `current_user` read-only sebagai migrator. |
| Preflight data | Tiru predikat preflight migration dalam SELECT: schema/tipe/FK/trigger sesuai, cabang aktif dan organisasi valid, kategori tidak silang, benturan seed, nama/ID yang tidak dikenali dan drift cermin. Tidak menormalisasi baris lama. Laporkan drift; berhenti bila bertentangan dengan preflight atau butuh keputusan PO. |
| Prasyarat smoke | Tinjau akses Auth Admin/REST untuk fixture, grant cleanup, dan lokasi manifest. Jangan mencetak token atau rahasia. |

Jika project, katalog, backup atau baseline menyimpang, berhenti dan catat selisih. Jangan menyesuaikan angka secara diam-diam atau menyentuh data existing.

## Gate 2. Backup

Pakai `powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg` sesuai pola PK-05. Simpan di `D:\Etoong-db-backups\<ts>_pra_pk08` (ubah nama direktori hasil backup di luar repo). Ambil dump schema, history, data, katalog, `catalog/row_counts_exact.csv` dan `catalog/relacl_before.csv`; pertahankan kredensial/log di luar git. Cocokkan `checksums.sha256` dengan berkas, laporkan jumlah yang dicek, hilang dan mismatch; verifikasi backup dan sampel schema/data dapat dibaca. Jangan pakai `-RelaclAfter` pada backup awal; ambil `relacl_after.csv` **setelah push**.

## Gate 3. Dry-run dan push

```powershell
supabase db push --remote=yxqfxlcduvbfbfyrpvbg --dry-run
```

Harus tepat `20261123000000_phase2_19_product_lifecycle.sql`, `seeds: []`, `roles: []`, nama/ref target tepat. Jika daftar berbeda, jangan push. Hanya setelah Gate 0–3 hijau dan approval tercatat:

```powershell
supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes
```

Simpan stdout, stderr dan exit code. Jika status tidak jelas, query history sebelum memikirkan percobaan kedua; jangan repair atau menjalankan ulang secara buta.

## Verifikasi read-only setelah push, sebelum smoke

- History `32/32`, versi baru tepat satu, tidak ada duplikat/data migration lain berubah. Inventaris tabel/fungsi dan signature cocok dengan delta Fase A; catat jumlah nyata. Trigger, policy, indeks dan FK asli sesuai kontrak; lima FK inbound tetap.
- `has_function_privilege('anon', signature, 'EXECUTE')=false` untuk `create_product_category_v1(text)`, `rename_product_category_v1(uuid,text)`, `set_product_category_active_v1(uuid,boolean)`, `list_product_categories_v1()`, `delete_product_v1(uuid)` dan seluruh fungsi internal baru. Verifikasi grant `authenticated` pada RPC API saja; `service_role` tidak memperoleh EXECUTE tambahan tanpa kebutuhan disetujui. Fungsi trigger internal tetap tertutup, fungsi read tetap invoker.
- `has_table_privilege`: `authenticated` tetap SELECT kategori; kategori INSERT/UPDATE/DELETE false, produk DELETE false; cek juga `anon`. `has_column_privilege`: periksa UPDATE/INSERT kolom `product_categories.{name,is_active,organization_id}` false, dan hak kolom produk (mis. `is_active`, `category_id`, harga/stok) dibandingkan baseline. ACL `is_active.UPDATE` yang masih true bukan bukti Gudang boleh mengubahnya: uji trigger dengan JWT Gudang. Untuk seed, verifikasi tepat `owner`, `manager`, tidak ada role lain.
- `relacl_after.csv` diambil **sekarang** dari query katalog yang sama dengan `relacl_before.csv`. Row count tabel lama harus sama, kecuali dua baris seed. Fingerprint produk/kategori dan baris shift terlindungi harus identik.
- Jika ada kegagalan, hentikan sebelum smoke. Tidak men-deploy Edge Function bila tidak berubah.

## Smoke tulis khusus PK-08

Skrip `supabase/tests/hosted_pk08_smoke_test.mjs` disiapkan di Fase A. Saat Fase B, jalankan **hanya** setelah prasyarat dan izin tulis terpenuhi:

```powershell
$env:APPROVE_SMOKE_TULIS = '1'
node supabase/tests/hosted_pk08_smoke_test.mjs run <path-manifest-baru>
```

Sediakan `PK08_ANON_KEY` dan `PK08_SERVICE_ROLE_KEY` dari Etoong Dev melalui environment lokal, jangan masukkan ke command line atau manifest. Mode `run` menjalankan Lapis 2; `cleanup <manifest>` hanya memeriksa/membersihkan fixture run tersebut. Skrip mencatat penanda sebelum mutasi dan ID hasil setelah respons. Auth Admin/REST tepercaya untuk fixture, pembersihan dan verifikasi independen; operasi fitur memakai JWT anggota atau anon.

Jika persetujuan tambahan Lapis 3 ada, ikat `PK08_APPROVE_ONE_SALE` ke **path absolut manifest baru yang sudah dicatat sebagai bukti approval**, dan gunakan `run-with-sale <path-yang-sama>` alih-alih `run`. Jangan hapus atau ganti path untuk mengulang approval tersebut. Percobaan kedua pada path yang sama ditolak sebelum akses HTTP; jika hasil tidak jelas, gunakan manifest dan pembacaan HTTP untuk rekonsiliasi. Skrip menguji penolakan produk nonaktif sebelum mencoba penjualan aktif agar kegagalan guard tidak membuat dua penjualan.

| Skenario | Bukti yang direkam |
|---|---|
| Lapis 1: PGlite | SQL migration yang sama: penjualan nonaktif per tipe termasuk campur, rollback atomik, penolakan tiap referensi, grant dan cascade. Catat hasil lokal, jangan mengulang suite lama di hosted. |
| Lapis 2: hosted HTTP JWT | Buat/rename/nonaktif/aktif kategori tiap peran yang berhak; penolakan Kasir/Staf/anon/org asing dan DML langsung; cermin lintas cabang (harga/stok dan audit harga tetap; `updated_at` boleh berubah), duplikat, hitungan dan audit. Status produk per peran, hapus unused, tolak hapus karena faktur dan mutasi stok yang dibuat via RPC resmi tanpa ledger keuangan. Dua request HTTP paralel hapus vs pembelian: catat dua hasil dan cek tanpa item yatim. Ini bukan bukti dua sesi SQL terkontrol. |
| Lapis 3: satu penjualan dengan persetujuan tambahan | Fixture terpisah dan shift baru, checkout asli aktif sukses **tepat satu kali**, checkout nonaktif ditolak dan hapus produk yang sudah terjual ditolak. Catat ID dan jumlah baris yang sengaja tertinggal, termasuk ledger dan toko. Jangan ulang penjualan untuk rerun; baca manifest dan cek status. Jika persetujuan tambahan tidak ada, tulis “Lapis 3 tidak dijalankan”. |

Cleanup Lapis 2 memeriksa ownership, ID dan penanda sebelum DELETE, mencatat daftar ID yang akan dibuang, lalu menghapus dengan filter ID dan scope. Baris di luar manifest menghentikan cleanup. Hapus dependensi sebelum produk, register sebelum toko, lepas profil fixture bila perlu, baru toko, organisasi dan akun. Jangan mematikan trigger, mengubah FK, atau menghapus ledger. Jangan menjalankan suite hosted lama (pk02/enforce/v2/pk04a/pk05/pk06*) tanpa alasan tertulis. Query read-only independen setelah cleanup membandingkan sisa fixture per tabel dan seluruh hitungan pasca-push. Nol untuk Lapis 2; Lapis 3 hanya menyisakan fixture berizin dengan ID dan jumlah per tabel. Fingerprint produk/kategori baseline dan shift existing tetap identik. Uji HTTP tiruan `hosted_pk08_safety.test.mjs` tidak menguji grant, katalog, atau cleanup aktual di hosted.

## Hasil Fase B (21 November 2026)

Status yang boleh diklaim: `implemented`, `verified locally`, dan **`hosted smoke`** untuk Lapis 2. Bukan `device tested`, `UAT passed`, atau `production ready`. Tidak ada commit atau push git.

### Gate 0 hasil. Lokal

| Perintah | Hasil |
|---|---|
| `Get-FileHash -Algorithm SHA256` migration | `5DCEF2F777FF1A99E4A497909225897FD4243F9751CBF90C8B403D1BF6AC0FDD`, sama dengan catatan Fase A |
| `git status --short --branch` | `## master...origin/master`, tanpa perubahan tertunda; commit terakhir `5faa9ae upd-features` |
| `git -c core.safecrlf=false diff --check` | Exit 0 |
| `supabase --version` | `3.0.0`; banner menawarkan `v3.2.0`, tidak di-update |
| `supabase\.temp\project-ref` | `yxqfxlcduvbfbfyrpvbg` |

### Gate 1 hasil. Read-only sebelum push

Query bukti memakai `supabase db query --remote=yxqfxlcduvbfbfyrpvbg --read-only -o json -f <file>` dan keluar 0.

| Pemeriksaan | Hasil terukur |
|---|---|
| Migration history | 31 baris, 31 versi unik, terakhir `20261122000000` |
| Tabel dan fungsi publik | 42 tabel, 193 fungsi |
| Edge Function | 6, semuanya `ACTIVE` versi 1 (`activate-employee`, `device-login`, `create-employee`, `migrate-employee`, `deactivate-employee`, `device-employees`) |
| Row count | `products` 8, `product_categories` 24, `transactions` 4, `cash_shifts` 2, `store_activity_log` 11, `store_role_permissions` 76, `auth.users` 27, `profiles` 27, `organizations` 19, `stores` 19, `transaction_items` 9, `financial_ledger_entries` 106, `rpc_idempotency` 7, `business_types` 21, `business_template_expense_categories` 20, `business_template_product_categories` 7, `user_pins` 6, `pin_proofs` 9, `registers` 5, `store_members` 7, `organization_members` 5, `cash_shift_movements` 1, `daily_expenses` 1, `stock_opname_sessions` 1, `business_group_templates` 4; 18 tabel publik lain 0 (`saved_orders`, `saved_order_sync_operations`, `stock_movements`, `purchase_invoices`, `purchase_invoice_items`, `goods_receipts`, `goods_receipt_items`, `stock_opname_items`, `suppliers`, `employees`, `attendance_records`, `employee_branch_assignments`, `expense_categories`, `registered_devices`, `registered_device_sessions`, `security_rate_limits`, `legacy_account_repair_issues`, `organization_backfill_issues`) |
| Fingerprint | produk `md5 0b298aee02a375b960027594cd13f7b2` (8 baris), kategori `md5 480f0aaab7047bb9102c7ebc91387356` (24 baris), keduanya dari `to_jsonb` terurut `id` |
| Shift terlindungi | `2c969903-a908-4b96-8c1b-74476905354c` ada dengan `status=open`, `closed_at` NULL, `transaction_count` 0, `notes` `ZZ SPIKE PK-06S` |
| FK ke `public.products` | Tepat 5: `goods_receipt_items` (r), `purchase_invoice_items` (r), `stock_movements` (r), `stock_opname_items` (r), `transaction_items` (n), semua `ON DELETE RESTRICT` kecuali `transaction_items` `SET NULL` |
| Trigger | `sync_product_category` aktif (`BEFORE INSERT OR UPDATE OF category_id, category, store_id`), plus `trg_product_categories_updated_at`, `guard_product_price_permission`, `log_product_price_change`, `set_products_store_id`, `trg_guard_stock_column_write`, `trg_record_product_opening_stock` |
| `require_store_permission(uuid,text)` | Ada, `SECURITY DEFINER`, `search_path=public` |
| Kategori lintas organisasi | 0 produk; produk tanpa kategori 0 |
| Drift cermin teks | 0 baris berbeda antara `products.category` dan `product_categories.name` |
| Grant tabel | `products`: `anon` dan `authenticated` masih `DELETE,INSERT,MAINTAIN,REFERENCES,SELECT,TRIGGER,TRUNCATE,UPDATE`; `product_categories`: `authenticated` `INSERT,SELECT,UPDATE`; `transaction_items`: `authenticated` `SELECT` |
| Policy | `products` SELECT/INSERT/UPDATE/DELETE untuk `authenticated` (termasuk "Store can delete products"); `product_categories` SELECT/INSERT/UPDATE untuk `authenticated` |
| Seed peran | 76 baris; `owner` 28, `manager` 26, `cashier` 9, `warehouse` 9, `staff` 4 |

Catatan: query ACL pertama gagal `42703` karena alias kolom `relowner` hilang di CTE; diperbaiki dan dijalankan ulang. Tidak ada perubahan data.

### Gate 2 hasil. Backup

`powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1 -ProjectRef yxqfxlcduvbfbfyrpvbg` selesai exit 0, direktori hasil `D:\Etoong-db-backups\20261121_133811` diubah nama di luar repo menjadi `20261121_133811_pra_pk08`.

- 300 berkas di manifest, checksum diperiksa: 300 cocok, 0 hilang, 0 mismatch.
- Validasi skrip: 0 masalah encoding, 0 masalah row count, 0 masalah JSON.
- `catalog\row_counts_exact.csv` dan `catalog\relacl_before.csv` (72 baris) tersimpan; `relacl_after.csv` tidak dibuat pada tahap ini.
- Sampel terbaca: baris `products.jsonl` dan header `relacl_before.csv`; dump schema `auth`/`public` ada.
- Keterbatasan: `catalog\grants.csv` dan `catalog\column_grants.csv` berukuran 0 byte (query `information_schema` itu kosong untuk peran tersebut di sesi read-only ini), sama seperti backup PK-05. Bukti grant diambil dari query `aclexplode` terpisah.
- `auth.users` password hash dan token tidak diekspor, sesuai batasan skrip.

### Gate 3 hasil. Dry-run dan push

`supabase db push --remote=yxqfxlcduvbfbfyrpvbg --dry-run` keluar 0:

```
Would push these migrations:
 • 20261123000000_phase2_19_product_lifecycle.sql
{"upToDate":false,"dryRun":true,"migrations":["20261123000000_phase2_19_product_lifecycle.sql"],"seeds":[],"roles":[]...}
```

`supabase db push --remote=yxqfxlcduvbfbfyrpvbg --yes` keluar 0:

```
Confirmed by --yes: Apply 1 migration on project Etoong Dev (yxqfxlcduvbfbfyrpvbg) · production
Applying migration 20261123000000_phase2_19_product_lifecycle.sql...
{"upToDate":false,"dryRun":false,"migrations":["20261123000000_phase2_19_product_lifecycle.sql"],"seeds":[],"roles":[]...}
```

### Verifikasi read-only setelah push

| Pemeriksaan | Hasil terukur |
|---|---|
| History | 32 baris, 32 versi unik, terakhir `20261123000000`, tepat 1 baris untuk versi baru |
| Tabel dan fungsi | 42 tabel tetap; 202 fungsi (193 + 9: `pk08_category_name`, `pk08_audit_category`, `create_product_category_v1`, `rename_product_category_v1`, `set_product_category_active_v1`, `list_product_categories_v1`, `pk08_guard_product_status`, `pk08_require_active_product`, `delete_product_v1`) |
| Trigger baru | `trg_pk08_guard_product_status` pada `products`, `trg_pk08_require_active_product` pada `transaction_items`, keduanya enabled `O` |
| `has_function_privilege` `anon` | `false` untuk 10 fungsi yang diperiksa: 9 fungsi baru PK-08 dan `sync_product_category` |
| EXECUTE `authenticated` | Tepat 5: `create_product_category_v1(text)`, `rename_product_category_v1(uuid,text)`, `set_product_category_active_v1(uuid,boolean)`, `list_product_categories_v1()`, `delete_product_v1(uuid)`; internal (`pk08_*`, `sync_product_category`) tanpa EXECUTE |
| EXECUTE `service_role` | `false` untuk kelima RPC API dan seluruh fungsi internal PK-08 |
| ACL fungsi | Kelima RPC API: `postgres:EXECUTE; authenticated:EXECUTE`; internal: `postgres:EXECUTE` saja |
| Delta ACL fungsi lama | `sync_product_category()` kehilangan EXECUTE `service_role` (sebelum push `true`, sesudah `false`) karena migration mencabut ALL dari PUBLIC dan keempat peran; `anon` dan `authenticated` sudah `false` sebelumnya. `require_store_permission` tidak berubah |
| `has_table_privilege` | `authenticated` kategori SELECT `true`, INSERT/UPDATE/DELETE `false`; `anon` kategori semuanya `false` termasuk SELECT; `products` DELETE `false` untuk `anon` dan `authenticated` |
| `has_column_privilege` | `authenticated` UPDATE `name`/`is_active`/`organization_id` `false`; INSERT `name` `false` |
| Kolom produk | Tidak ada ACL kolom eksplisit (`attacl` 0 baris); `is_active`, `category_id`, `price`, `current_stock` masih `UPDATE`/`INSERT` `true` untuk `anon`/`authenticated` lewat grant tabel, sama seperti baseline. Batas Gudang dijaga trigger: smoke membuktikan `PATCH is_active` oleh Gudang ditolak `42501`, sedangkan Owner dan Manager berhasil |
| relacl | `product_categories`: `authenticated` turun dari `arw` ke `r`. `products`: `anon`/`authenticated` turun dari `arwdDxtm` ke `arwDxtm`. Dari 71 objek (`public`+`auth`), 69 identik dan 2 berubah; header tidak berubah. |
| Seed | `store_role_permissions` 78 baris; `products.delete` hanya untuk `owner` dan `manager`; total per peran `owner` 29, `manager` 27, `cashier` 9, `warehouse` 9, `staff` 4 |
| Row count 42 tabel | 41 tabel identik baseline; satu-satunya delta `store_role_permissions` 76 → 78 |
| Fingerprint | produk dan kategori identik baseline (`0b298aee…`, `480f0aaa…`), 8 dan 24 baris |
| Shift terlindungi | Tetap `open`, isi baris identik baseline |
| Policy | Policy INSERT/UPDATE `product_categories` dan DELETE `products` hilang; policy SELECT `products`/`product_categories` serta INSERT/UPDATE `products` tetap |
| FK ke produk | Tetap lima dengan aksi yang sama |

### Smoke tulis hosted (Lapis 2)

Perintah (key diambil dari `supabase projects api-keys`, disimpan hanya di environment proses, tidak dicetak):

```
$env:APPROVE_SMOKE_TULIS='1'
node supabase/tests/hosted_pk08_smoke_test.mjs run D:\Etoong-pk08-faseb\manifest_pk08_faseb.json
```

Keluaran lengkap, exit 0:

```
Target yxqfxlcduvbfbfyrpvbg; manifest D:\Etoong-pk08-faseb\manifest_pk08_faseb.json
PASS kategori owner
PASS kategori manager
PASS kategori warehouse
PASS izin status, hapus dan jalur langsung
PASS pembelian/mutasi dan dua HTTP paralel: hapus=200, pembelian=400
Lapis 3 tidak dijalankan.
PASS cleanup dasar: akun, produk, kategori dan dependensi fixture tersisa 0
```

Manifest `runId` `qa_pk08_mwq1i43i_d36a02e3`: 1 grup, 6 akun (owner, manager, warehouse, cashier, staff, organisasi asing), 1 cabang, 2 organisasi, 147 operasi tercatat, 37 ID cleanup (4 kategori, 6 produk, 3 register, 1 pemasok, 1 faktur, 1 item faktur, 1 mutasi stok, 20 audit). Run berjalan satu kali; tidak ada percobaan ulang.

Pada uji dua HTTP paralel, hapus menang (`200`) dan pembelian ditolak (`400`), tanpa item faktur yatim; hasil ini bukan bukti dua sesi SQL terkontrol. Query rujukan produk terpisah mengonfirmasi 0 produk fixture tersisa dan 0 baris pada kelima tabel FK produk (termasuk `transaction_items` dengan `product_id` NULL), serta 0 item faktur/penerimaan yatim.

### Residu setelah smoke

Query read-only independen (`08_residue.sql`) atas 31 predikat: 0 baris untuk `auth.users`, `profiles`, `stores`, `organizations`, `organization_members`, `store_members`, `product_categories`, `products`, `suppliers`, `purchase_invoices`, `purchase_invoice_items`, `stock_movements`, `registers`, `cash_shifts`, `transactions`, `financial_ledger_entries`, `saved_orders`, `saved_order_sync_operations`, `goods_receipts`, `stock_opname_sessions`, `attendance_records`, `employees`, `employee_branch_assignments`, `user_pins`, `pin_proofs`, `registered_devices`, `daily_expenses`, `expense_categories`, `organization_backfill_issues`, `rpc_idempotency`, `store_activity_log`. Total baris di luar manifest: 0. Lapis 3 tidak dijalankan sehingga tidak ada residu penjualan, ledger, atau toko.

Row count 42 tabel sesudah smoke dibandingkan baseline: 41 identik, hanya `store_role_permissions` 76 → 78. Fingerprint produk `0b298aee02a375b960027594cd13f7b2` dan kategori `480f0aaab7047bb9102c7ebc91387356` identik. Shift `2c969903-a908-4b96-8c1b-74476905354c` tetap `open` dengan isi identik. `relacl` pasca-smoke identik dengan `relacl_after.csv`.

### Yang tidak dijalankan

Lapis 3 (satu penjualan hosted) tidak dijalankan karena persetujuan tambahan `setuju satu penjualan hosted PK-08` tidak diberikan. Tidak dijalankan juga: suite hosted lama (pk02/enforce/v2/pk04a/pk05/pk06*), `supabase db reset`, `migration repair`, update CLI, deploy ulang Edge Function, uji dua sesi SQL terkontrol, perangkat nyata, dan UAT. Tidak ada commit atau push git.

## Penutupan Fase B

Catat gate yang **benar-benar** dijalankan, bukti backup, SHA-256, delta schema/ACL/count, setiap percobaan smoke (termasuk yang gagal dengan penyebab yang teruji), status Edge Function, serta sisa fixture yang nyata. Jika satu tahap gagal, berhenti; jangan menutupi dengan rerun suite lawas atau mengubah history. Pemulihan dibahas sebagai perubahan maju terpisah dengan PO; backup bukan izin restore otomatis. Status yang boleh dilaporkan: `implemented`, `verified locally`, dan `hosted smoke` sesuai bukti. Tidak ada commit/push git, perangkat nyata, UAT, atau klaim kesiapan produksi.
