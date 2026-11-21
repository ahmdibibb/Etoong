# PK-08: paket review `db push`

**Rencana A0, bukan bukti eksekusi.** Target: **Etoong Dev**, ref `yxqfxlcduvbfbfyrpvbg`. Jangan menghubungi hosted dalam Fase A. Tidak ada gate hosted, backup, dry-run, push atau smoke yang dijalankan pada A0. Jalankan Fase B sendiri, hanya setelah Fase A berhenti dan PO menulis persis **`approve Fase B PK-08`**. Smoke tulis juga membutuhkan izin tulis terdokumentasi dan `APPROVE_SMOKE_TULIS=1`. Desain dan keputusan terbuka: [PK08_DESIGN.md](PK08_DESIGN.md).

## Perubahan yang akan direview

| Item | Usulan A0; isi bukti aktual di Fase A |
|---|---|
| Migration | `supabase/migrations/20261123000000_phase2_19_product_lifecycle.sql`. Tepat satu; SHA-256 belum ada. Catat hash, jumlah baris, hasil replay dua kali, dan masukan preflight sebelum meminta Fase B. |
| Objek | RPC create/rename/status/list kategori, RPC hapus produk, trigger status dan audit produk, trigger penolakan item jual, penyelarasan dan guard update kategori/cermin, marker pemakaian beserta trigger internal bila disetujui. Daftar final signature, owner, mode SECURITY, daftar trigger/policy, tabel, kolom dan grant dilengkapi setelah Fase A. |
| Data dan ACL | Tidak ada DML pada produk/kategori atau riwayat yang sudah ada saat push. Pengecualian untuk **row count tabel lama**: `store_role_permissions` hanya bertambah 2 pasangan apabila `products.delete` disetujui, 76 → 78; semua baris lama harus identik. Tabel marker baru boleh diisi dari rujukan lama yang masih dapat dibuktikan, tanpa mengubah baris sumber. Kategori SELECT tetap; kategori INSERT/UPDATE dan produk DELETE dari API harus dicabut. |
| Kompatibilitas | DB dulu baru Flutter. Aplikasi lama kehilangan hard delete via tabel, dan checkout nonaktif ditolak meski masih terlihat dari cache. Alur produk aktif, template dan struk/riwayat tidak dimigrasikan. Jangan membuka kembali jalur DELETE untuk mendukung klien lama. |
| Edge Function | Tidak direncanakan ada perubahan. Catat hash/diff `supabase/functions/` dan daftar status hosted; deploy hanya bila benar-benar ada perubahan yang direview dan disetujui. |

## Gate 0. Lokal

1. Jalankan `git status --short --branch`, `git diff --check` dan `Get-FileHash -Algorithm SHA256 'supabase\migrations\20261123000000_phase2_19_product_lifecycle.sql'`. SHA-256 harus sama dengan catatan Fase A. Tidak harus clean bila kerja Fase A belum di-commit, tetapi tidak boleh ada perubahan tak terduga. Tidak ada commit, push git atau staging `.exvisit/` maupun `graphify-out/`.
2. `supabase --version` harus `3.0.0`; abaikan banner update. Verifikasi `supabase\.temp\project-ref` dan target eksplisit pada setiap perintah. Tidak menjalankan `supabase db reset`, `migration repair`, upgrade CLI, atau edit file lama.
3. Baca bukti Fase A: hasil merah/hijau, full gate, matriks ACL, dump katalog FK source, dan rehearsal fixture rollback/cleanup. Jika konkurensi lokal belum teruji atau smoke tidak bisa dijalankan tanpa ledger tersisa, bawa ke PO sebelum lanjut. Jangan mengisi hasil gate dari baseline.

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
| Prasyarat smoke | Rehearsal lokal untuk alur SQL rollback-only dan cleanup. Sebelum push pastikan sarana dua sesi SQL pada target yang benar tersedia secara sah, termasuk TLS, `SET LOCAL ROLE authenticated` dengan konteks fixture, dukungan transaksi eksplisit, dan observer lock; bukti kemampuan yang membutuhkan tulis hanya lewat latihan disposable atau setelah izin smoke, tidak di Gate 1. Jangan mencetak rahasia. |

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

- History `32/32`, versi baru tepat satu, tidak ada duplikat/data migration lain berubah. Inventaris tabel/fungsi dan signature cocok dengan delta Fase A; catat jumlah nyata. Trigger, policy, indeks dan FK asli sesuai kontrak. Bila tabel marker disetujui, bandingkan FK inbound baru dengan snapshot PGlite pasca-migration.
- `has_function_privilege('anon', signature, 'EXECUTE')=false` untuk `create_product_category_v1(text)`, `rename_product_category_v1(uuid,text)`, `set_product_category_active_v1(uuid,boolean)`, `list_product_categories_v1()`, `delete_product_v1(uuid)` dan seluruh fungsi internal baru. Verifikasi grant `authenticated` pada RPC API saja; `service_role` tidak memperoleh EXECUTE tambahan tanpa kebutuhan disetujui. Fungsi trigger internal tetap tertutup, fungsi read tetap invoker.
- `has_table_privilege`: `authenticated` tetap SELECT kategori; kategori INSERT/UPDATE/DELETE false, produk DELETE false; cek juga `anon` dan marker internal. `has_column_privilege`: periksa UPDATE/INSERT kolom `product_categories.{name,is_active,organization_id}` false, dan hak yang relevan pada kolom produk (mis. `is_active`, `category_id`, harga/stok) dibandingkan baseline. ACL `is_active.UPDATE` yang masih true bukan bukti Gudang boleh mengubahnya: uji trigger dengan JWT Gudang. Periksa semua kolom baru bila desain berubah. Untuk seed, verifikasi row tepat `owner`, `manager`, tidak ada role lain, serta akses tabel seed tidak menjadi jalur eskalasi.
- `relacl_after.csv` diambil **sekarang** dari query katalog yang sama dengan `relacl_before.csv`. Row count tabel lama harus sama, kecuali delta seed terdokumentasi; row baru di tabel marker, bila ada, dibandingkan sumber. Fingerprint produk/kategori dan baris shift terlindungi harus identik.
- Jika ada kegagalan, hentikan sebelum smoke. Tidak men-deploy Edge Function bila tidak berubah.

## Smoke tulis khusus PK-08

Skrip `supabase/tests/hosted_pk08_smoke_test.mjs` disiapkan di Fase A. Saat Fase B, jalankan **hanya** setelah prasyarat dan izin tulis terpenuhi:

```powershell
$env:APPROVE_SMOKE_TULIS = '1'
node supabase/tests/hosted_pk08_smoke_test.mjs
```

Skrip wajib menolak target lain, merekam ID semua fixture dengan penanda unik `qa_pk08_<run>_…` sebelum mutasi berikutnya, dan tidak menerima ID produksi sebagai target fixture. Buat akun, cabang, organisasi, register, produk dan kategori terpisah; gunakan JWT anggota fixture dengan peran nyata (termasuk anon tanpa token, bukan service role untuk tindakan pengguna). Setiap request PostgREST memakai **objek parameter bernama**, mis. `{ "p_category_id": "...", "p_name": "qa_pk08_nama" }`, tidak mengirim array posisional. Service/database owner hanya untuk setup, observer dan cleanup terjaga.

| Skenario | Bukti yang direkam |
|---|---|
| Kategori: buat, rename, nonaktif, aktifkan kembali | Masing-masing untuk Pemilik/Manajer/Gudang. Tolak keempat mutasi untuk Kasir/Staf, anon dan org asing; cek cabang kedua satu org bisa mengelola sesuai keputusan PO, pengguna multi-org tidak melihat data salah. `SELECT` sah, DML langsung tetap ditolak. |
| Cermin, validasi dan audit | Rename lintas cabang; `category_id`, harga, stok, timestamp produk tetap, tidak ada audit harga/gerak stok; audit kategori cocok actor/cabang. Validasi kosong, duplikat trim/case, panjang, kategori nonaktif untuk assignment baru; form legacy/text-free masih dapat membuat kategori, template tidak menghidupkan ulang. Hitungan cabang sesuai RLS. Jika ada race nama/cermin, rekam hasil paralel dan keadaan akhir. |
| Status produk dan checkout | Pemilik/Manajer boleh nonaktif/aktif, Gudang/Kasir/Staf ditolak; kategori nonaktif pada produk aktif tetap laku. RPC `create_transaction_with_items_v2` dan `convert_held_order_to_sale_v2` asli: produk nonaktif menolak termasuk keranjang campur, state pesanan, header, item, saldo, mutasi, ledger dan idempotency tidak berubah. Produk aktif sukses dan masuk riwayat. Jangan memakai shift existing. |
| Hapus permanen | RPC sukses untuk produk unused, aktif atau nonaktif sesuai desain, dan audit tepat satu. Gudang/Kasir/Staf/anon/aktor toko asing ditolak; role Pemilik juga tidak dapat `.delete()` langsung. Coba satu produk per rujukan: transaksi, `opening_balance`, koreksi stok, faktur, penerimaan, opname, saved order bentuk lama/baru, marker/receipt tanpa baris sumber sesuai desain. Buat rujukan penjualan, mutasi, pembelian, penerimaan dan opname melalui RPC resmi, bukan menaruh ID palsu. Cek hasil “Nonaktifkan” dan bukti baris sumber utuh. |
| Balapan | Dua request/koneksi sungguh overlap: delete vs penjualan, pembelian dan saved order, dengan atau tanpa marker. Catat blocker (`pg_blocking_pids` atau bukti setara), pihak menang/kalah, SQLSTATE, dan cek produk, rujukan serta ketiadaan item yatim/`SET NULL`. Uji dua urutan untuk pembelian serta saved order legacy dan sync. Bedakan sale yang sempat sukses di transaksi tetapi di-rollback dari sale yang commit (lihat strategi). |
| Cleanup | `finally` dan rollback yang nyata; query read-only independen mengukur sisa fixture per tabel dan membandingkan total lama/pasca-push. Gagal bila ada residu, fingerprint produk/kategori baseline berubah, atau shift existing disentuh. |

### Cara mencegah ledger permanen

PGlite A0 membuktikan ledger penjualan yang sudah dibuat menolak DELETE (`0A000`). FK `NO ACTION` / `RESTRICT` pada produk, profil, register dan organisasi juga membuat `DELETE store` mentah bukan cleanup umum. Jangan mengubah produksi untuk test, jangan menonaktifkan trigger, jangan membuat RPC test hosted, jangan menggunakan void sebagai penghapusan ledger. Tidak menjalankan suite hosted lama (pk02/enforce/v2/pk04a/pk05/pk06*) tanpa alasan tertulis.

Sebelum smoke, petakan dan uji rehearsal di database disposable. **HTTP/commit** hanya untuk kategori dan ACL, status produk, delete unused, serta referensi draf pembelian/pesanan yang diperlukan untuk menguji dua urutan commit. **SQL/rollback-only** untuk pembuatan shift, seluruh penjualan/convert, koreksi, penerimaan, opname, dan uji rujukan lain yang tidak diperlukan untuk balapan commit. Bila ragu suatu tindakan menulis ledger, masukkan ke jalur rollback-only. Simulasikan proses berhenti setelah commit fixture HTTP: jalankan ulang cleanup dari manifest exact ID, pastikan Auth, profil, toko/cabang, draft pembelian, order, receipt, audit dan dependensi yang disiapkan kembali nol. Hasil rehearsal, termasuk satu interrupted run, adalah prasyarat izin smoke, bukan hasil yang diasumsikan dari `finally`.

1. Siapkan fixture non-ledger yang ringan dengan ID/log run. Pakai API JWT untuk kasus grant dan operasi aman yang dapat dihapus. Untuk skenario **yang bisa** menulis ledger, buka koneksi PostgreSQL terpisah dan `BEGIN`; `SET LOCAL ROLE authenticated` dengan klaim pengguna fixture, lalu panggil RPC produksi dengan parameter bernama. Shift baru dibuat dalam transaksi yang sama. Dalam transaksi itu uji checkout yang sukses dan riwayat, penolakan hapus produk bertransaksi, mutasi/penerimaan dan ketidakberubahan setelah kegagalan dengan savepoint. Di `finally` `ROLLBACK`, lalu observer independen memeriksa nol untuk ID itu. Catat bahwa ini menguji RPC dan SQL role di hosted, **bukan** JWT HTTP untuk jalur sukses yang ber-ledger. Jangan mengandalkan `Prefer: tx=rollback` kecuali terbukti diizinkan pada target tanpa perubahan konfigurasi.
2. **Delete mendahului sale:** pada koneksi A hapus produk unused dalam transaksi fixture yang boleh commit; koneksi B sudah memiliki shift fixture **di transaksi rollback-only** dan menjalankan sale paralel. Jaga A belum commit sampai B terbukti menunggu lock; setelah A commit, B gagal dan di-rollback. Tidak ada sale atau ledger fixture yang persisten. **Sale mendahului delete:** A berhasil jual dalam transaksi rollback-only; B terbukti menunggu produk yang sama, dengan timeout terbatas; di A, pemilik pada transaksi yang sama harus mendapat penolakan karena produk terpakai. A di-rollback, lalu cek tanpa residu. Jalur *sale commit → delete membaca rujukan sesudah menunggu* harus diuji di PostgreSQL lokal disposable, bukan dengan meng-commit ledger di Etoong Dev. Bila PO menuntut sale commit sungguhan di hosted, tahan smoke sampai ada target disposable yang disetujui. Pembelian draf dan saved order dapat diuji dua urutan commit di fixture hanya setelah rehearsal memastikan cleanup tanpa ledger dan tanpa DDL.
3. Cleanup fixture non-ledger memakai ID exact dan cek ownership/prefix di setiap langkah; hentikan bila ada baris dari luar fixture terhubung. Urutkan penghapusan sesuai FK hosted yang terukur, bukan `DELETE WHERE name LIKE ...`. Untuk transaksi historis non-ledger, delete transaksi memicu cascade item; bersihkan rujukan fixture lain sebelum produk, register sebelum store, lepas profil fixture bila perlu; toko sebelum organisasi sebelum akun. Gunakan Auth Admin API untuk akun dan inventaris autentikasi yang diperlukan. Rekam daftar ID, jumlah dihapus, perintah, dan hasil pemeriksaan setelah rollback/cleanup. Jika tanda pemakaian ada, periksa cascade marker dari produk fixture. Tidak menghapus ledger atau audit lama. Bila hak, koneksi atau cleanup tidak bisa dibuktikan sebelum write smoke, **jangan mulai smoke**.

Setelah cleanup laporkan secara terpisah **(a)** sisa fixture exact per tabel, termasuk Auth, profile/membership, store/org, produk/kategori/marker, register/shift, transaksi/item, stock/purchasing/opname, order/sync receipt, audit, idempotency, financial ledger, dan **(b)** row count seluruh tabel lama dan tabel baru terhadap baseline sesudah push. Periksa isi produk/kategori dan detail shift dengan fingerprint yang sama. Jangan mengganti pemeriksaan ID dengan hanya delta count. Jika perlu pembanding sisa Auth yang tidak bisa dibaca oleh role read-only, buktikan lewat Auth Admin API read-only dan tulis keterbatasannya.

## Penutupan Fase B

Catat gate yang **benar-benar** dijalankan, bukti backup, SHA-256, delta schema/ACL/count, setiap percobaan smoke (termasuk yang gagal dengan penyebab yang teruji), status Edge Function, serta sisa fixture yang nyata. Jika satu tahap gagal, berhenti; jangan menutupi dengan rerun suite lawas atau mengubah history. Pemulihan dibahas sebagai perubahan maju terpisah dengan PO; backup bukan izin restore otomatis. Status yang boleh dilaporkan: `implemented`, `verified locally`, dan `hosted smoke` sesuai bukti. Tidak ada commit/push git, perangkat nyata, UAT, atau klaim kesiapan produksi.
