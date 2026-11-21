# PK-08: paket review `db push`

**Rencana Fase B setelah keputusan PO, bukan bukti eksekusi.** Target: **Etoong Dev**, ref `yxqfxlcduvbfbfyrpvbg`. Jangan menghubungi hosted dalam Fase A. Jalankan Fase B hanya setelah PO menulis **`approve Fase B PK-08`**. Smoke tulis memakai `APPROVE_SMOKE_TULIS=1`. Lapis 3 perlu persetujuan tambahan **`setuju satu penjualan hosted PK-08`** bersama persetujuan Fase B. Dilarang memakai koneksi PostgreSQL langsung, password database, atau transaksi rollback-only di hosted. Desain: [PK08_DESIGN.md](PK08_DESIGN.md).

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

## Penutupan Fase B

Catat gate yang **benar-benar** dijalankan, bukti backup, SHA-256, delta schema/ACL/count, setiap percobaan smoke (termasuk yang gagal dengan penyebab yang teruji), status Edge Function, serta sisa fixture yang nyata. Jika satu tahap gagal, berhenti; jangan menutupi dengan rerun suite lawas atau mengubah history. Pemulihan dibahas sebagai perubahan maju terpisah dengan PO; backup bukan izin restore otomatis. Status yang boleh dilaporkan: `implemented`, `verified locally`, dan `hosted smoke` sesuai bukti. Tidak ada commit/push git, perangkat nyata, UAT, atau klaim kesiapan produksi.
