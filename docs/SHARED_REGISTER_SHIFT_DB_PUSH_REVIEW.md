# Laci bersama: paket review `db push`

H3R-a. Fase A terverifikasi lokal. Fase B mengikuti persetujuan bertahap di bawah; backup dan dry-run bukan persetujuan push.

| Item | Nilai |
|---|---|
| Migration | [`20261128000000_phase2_24_shared_register_shift.sql`](../supabase/migrations/20261128000000_phase2_24_shared_register_shift.sql) |
| SHA-256 | `6A0C0DFC52CF27273044E66A951E7968904DB6F55F5772DEEECC7ED89FCC60AC` |
| Perubahan skema | 14 fungsi, dua signature diganti tanpa overload ganda, indeks `idx_cash_shifts_one_open_per_cashier` dihapus. `idx_cash_shifts_one_open_per_register` tetap. |
| Data | Tidak ada DML di tingkat migration dan tidak ada backfill. Semua shift dan laporan lama tetap ada. Ledger keuangan, fungsi dan trigger ledger, RLS, grant tabel, matriks izin, dan `can_supervise` tidak berubah. |
| Aplikasi dan Edge | Tidak berubah. `can_supervise` tetap dikirim untuk build lama, tetapi tidak diperlukan oleh alur D20. |
| Bukti | [Gate lokal dan daftar perubahan test](QUALITY.md#h3r-a-laci-bersama-di-server-fase-a). |

## Fungsi dan ACL

ACL lokal diperiksa di katalog PGlite sebelum dan sesudah migration, termasuk setelah replay. `Klien` = `EXECUTE` untuk `postgres` dan `authenticated`; `Privat` = hanya `postgres`. Di PGlite, ke-14 fungsi tidak memberi `EXECUTE` ke PUBLIC, `anon`, atau `service_role`. Hosted bisa memiliki grant `service_role` bawaan pada fungsi klien; bandingkan ACL aktual sebelum dan sesudah di Fase B, jangan gunakan ACL PGlite sebagai baseline hosted.

| Fungsi | Sumber terakhir sebelum migration | Dampak | ACL lokal sebelum → sesudah |
|---|---|---|---|
| `resolve_active_shift_v2(uuid, uuid, uuid)` | `phase3_register_expand:182` | Sesi, cabang, register aktif, dan status terbuka tetap wajib; pembuka tidak diperiksa. | Privat → Privat |
| `create_transaction_with_items_internal` | `phase2_14_role_enforcement:654` | Shift tervalidasi per laci; `pos.sell` dan `cashier_id = actor` tetap. | Privat → Privat |
| `enforce_phase3_transaction_context()` | `phase3_register_enforce:19` | Menolak konteks laci tidak valid atau kasir sudah tutup, tanpa membandingkan pembuka. | Privat → Privat |
| `open_cash_shift_v2(uuid, integer, text, text)` | `phase3_register_expand:779` | Menghapus batas satu shift per pembuka. Cek laci dan kuncinya tetap. Konflik laci terbuka tetap `P0001`, dengan pesan tanpa UUID yang bisa ditampilkan build lama. | Klien → Klien |
| `preview_shift_close(uuid, integer)` | `phase2_13_shift_close_report:711` | Pemegang `shift.close` di cabang aktif boleh pratinjau. Tetap read-only. | Klien → Klien |
| `close_cash_shift_v3(uuid, integer, text, text, text, text)` | `phase2_13_shift_close_report:526` | `shift.close`, bukti `close_shift` atau cadangan `force_close_shift`, alasan tambahan opsional. Waktu tutup diambil setelah memperoleh kunci laci agar pengeluaran yang sudah masuk laporan tidak terbaca sebagai koreksi pasca-tutup. Susunan laporan dan audit tetap. | Klien → Klien |
| `record_cash_movement_v2(uuid, text, integer, text, text)` | `phase3_register_expand:1161` | `shift.cash_movement` di cabang aktif tetap wajib; pembuka tidak diperiksa. | Klien → Klien |
| `resolve_expense_shift(uuid, uuid[, uuid])` | `phase2_10_shift_correction_and_expense_source:223` | Dua argumen diganti signature tiga argumen dengan register opsional. Pilih laci terbuka yang diminta atau tepat satu di cabang. | Privat → Privat |
| `record_expense_v1(uuid, integer, text, text, text, text[, uuid])` | `phase2_14_role_enforcement:263` | Enam argumen diganti signature tujuh argumen. `p_register_id` opsional; tanpa register hash lama tetap cocok. | Klien → Klien |
| `guard_expense_drawer_refund()` | `phase2_10_shift_correction_and_expense_source:1108` | Kembalikan kas ke shift asal, lalu laci asal, lalu satu laci terbuka di cabang. Tidak mengubah izin hapus pengeluaran. | Privat → Privat |
| `resolve_correction_shift(uuid, uuid, uuid)` | `phase2_10_shift_correction_and_expense_source:146` | Void pasca-tutup mengikuti register transaksi. Tanpa register, urutan lama per cabang tetap. | Privat → Privat |
| `get_active_cash_shift_v2(uuid)` | `phase2_10_shift_correction_and_expense_source:478` | Ringkasan lengkap sesuai izin baca; `is_stale` memakai tanggal Jakarta dari server. | Klien → Klien |
| `get_cash_shift_summary_v2(uuid)` | `phase2_10_shift_correction_and_expense_source:448` | Baca ringkasan dengan `shift.open`, `shift.close`, `reports.view`, atau `shift.manage` di cabang aktif. | Klien → Klien |
| `get_shift_close_report(uuid)` | `phase2_13_shift_close_report:785` | Izin baca sama dengan ringkasan v2; rekonsiliasi ledger tetap khusus `reports.view`. | Klien → Klien |

Untuk fungsi lama yang signature-nya tetap, `CREATE OR REPLACE` mempertahankan ACL. Dua signature lama pengeluaran dihapus. Signature privat baru mencabut `EXECUTE` dari PUBLIC, `anon`, `authenticated`, dan `service_role`; RPC pengeluaran mencabut PUBLIC dan `anon`, lalu memberi `EXECUTE` ke `authenticated`, mengikuti migration asal. Simulasi default ACL Supabase di PGlite mempertahankan `service_role` pada RPC pengeluaran dan tidak membukanya pada resolver privat.

## Dampak, risiko, dan urutan rilis

1. **Migration dulu, lalu build H3R-b.** Build H3R-b membutuhkan kontrak laci bersama, `is_stale`, dan parameter `p_register_id`. Tidak ada Edge Function yang perlu di-deploy ulang untuk H3R-a.
2. **Build aplikasi lama tetap jalan dengan server baru, lebih ketat dari perlu.** Kontrak jual, tutup biasa, dan tutup paksa yang sudah memakai RPC v2/v3 tetap diterima. UI lama masih bisa menghalangi jual di laci pembuka lain, meminta penutupan sebelum keluar, atau meminta alasan tutup paksa. Pengeluaran baru dari build lama yang tidak mengirim register hanya bisa dicatat jika tepat satu laci terbuka. Selama masih memakai build lama, jalankan maksimal satu laci terbuka di cabang yang perlu mencatat pengeluaran melalui aplikasi. Build sangat lama yang sudah ditolak stubs `0A000` tidak didukung kembali.
3. **Data baca antarorang di satu cabang bertambah lewat RPC.** Pengguna pemegang izin kas dapat membaca ringkasan atau laporan laci cabang aktif. RLS tabel dan hak baca ledger tidak ikut dilonggarkan. `get_cash_shift_summary` legacy dan dua mutator internal yang tidak diberikan ke klien tetap membawa aturan lama. Jalur mutasi legacy yang sudah ditutup tetap ditolak.
4. **Balapan antarpermintaan belum diuji dengan koneksi PostgreSQL terpisah.** Indeks per register dan kunci pembukaan/penutupan tetap ada. Pengeluaran dan pengembalian kas mengunci shift dengan kondisi masih terbuka sebelum mencatat uang. PGlite membuktikan batas waktu laporan pada urutan pengeluaran lalu tutup, bukan perebutan kunci di dua koneksi.
5. **Jangan pasang ulang indeks per orang sebagai rollback.** Setelah rilis, seseorang bisa memiliki dua laci terbuka, sehingga indeks lama bisa gagal dibuat. Gunakan perbaikan forward-only bila perlu.

## Gate calon Fase B

1. **Lokal:** ulangi perintah gate Fase A dan cocokkan SHA-256. Pastikan perubahan yang siap dirilis tepat satu migration dan tidak mencakup seed, role, atau Edge Function baru.
2. **Target, backup, dan preflight:** verifikasi target `Etoong Dev` dan history read-only. Bukti terakhir H3 mencatat 36 migration dengan versi terakhir `20261127000000`; ukur lagi sebelum menentukan baseline. Buat dan verifikasi backup di luar repo. Catat signature, owner, `proacl`, dan hak efektif ke-14 fungsi; periksa default ACL `postgres`, indeks register, RLS, trigger serta fingerprint dan jumlah baris `cash_shifts`, `transactions`, `daily_expenses`, `cash_shift_movements`, `financial_ledger_entries`, dan `rpc_idempotency`. Jika grant dua signature yang diganti tidak sesuai kontrak, hentikan sebelum push.
3. **Dry-run:** daftar pending harus hanya `20261128000000_phase2_24_shared_register_shift.sql`, tanpa seed atau role. Minta persetujuan tertulis PO sebelum push. Jangan menjalankan `db reset` atau `migration repair`.
4. **Sesudah push, sebelum rilis H3R-b:** satu versi baru, tanpa mismatch. Cocokkan ACL sebelum/sesudah; signature lama hilang, signature baru tunggal, helper tetap tertutup. Cocokkan fingerprint, jumlah baris, trigger ledger, RLS, dan indeks unik per register.
5. **Smoke dengan persetujuan terpisah:** verifikasi `test:hosted:shared-register-shift` di satu toko QA permanen. Uji konkurensi dua koneksi belum termasuk smoke ini.

## Keputusan PO untuk Fase B (26 November 2026)

- Selama transisi build lama, maksimal satu laci terbuka per cabang yang mencatat pengeluaran dari build tersebut.
- `hosted_pk02_shift_close_test.mjs` dan `hosted_v2_register_test.mjs` hanya untuk database uji sekali pakai. Keduanya tidak dijalankan di `Etoong Dev` karena meninggalkan ledger di toko baru setiap run.
- Urutan regresi di `Etoong Dev`: `test:hosted:pk06c` sekali, setelah minimal lima menit tanpa login PIN; lalu `test:hosted:shared-register-shift`, `test:hosted:h3`, `test:hosted:h1`, `test:hosted:h2`, `test:hosted:pk06a`, dan `test:hosted:pk04a`.
- Smoke D20 memakai ulang toko `QA Laci Bersama`. REG-01 menolak pembukaan kedua tanpa entri ledger baru. Kasir A membuka REG-02 saat REG-01 masih terbuka, lalu menutup REG-02 dengan PIN lewat RPC resmi. Modal awal uji Rp1 menghasilkan satu entri ledger REG-02; tidak ada selisih saat tutup. REG-02 ditutup sebelum uji pengeluaran build lama. Manifest memuat ID toko, jumlah dan rincian baris ledger serta transaksi baru, termasuk yang tersisa bila run gagal.
- Rahasia fixture 32 byte berada di `%LOCALAPPDATA%\Etoong\qa\h3r_qa_secret`, di luar repo, dengan ACL hanya untuk pengguna Windows saat ini. Skrip memakai file tersebut atau `H3R_QA_SECRET` dari environment proses. Nilai rahasia tidak dicetak dan tidak disimpan di manifest atau log.

## Fase B Tahap 2: backup dan dry-run (26 November 2026)

Persetujuan PO: `approve backup dan dry-run H3R-a`.

- **Backup:** `D:\Etoong-db-backups\20261126_144549_pra_h3r_a`, target `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`). SHA-256 **313/313 cocok**, tanpa file hilang. Ada 257 file skema `public` dan `auth`, 42 file JSONL tabel `public`, dan 36 versi history sampai `20261127000000`. Validasi encoding, jumlah baris, dan JSON: nol masalah. Jumlah baris publik yang dicatat di Gate 1 tetap sama. Data akun Auth dan objek Storage tidak tercakup; ini bukan bukti restore hosted penuh.
- **Dry-run:** exit 0, `dryRun: true`, target `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`), hanya `20261128000000_phase2_24_shared_register_shift.sql`, `seeds: []`, `roles: []`, dan `--skip-vault`. Kueri baca-saja setelahnya masih menunjukkan 36 versi, terakhir `20261127000000`, dan belum ada versi H3R-a.
- **Skrip:** `node --check` lulus untuk smoke D20 dan regresi v2. Guard smoke D20 keluar kode 2 tanpa approval. Belum ada smoke tulis, toko QA belum dibuat, dan persetujuan Tahap 3 masih ditunggu.

## Fase B Tahap 3: push, verifikasi, dan regresi hosted (26 November 2026)

Persetujuan PO: `approve push dan smoke H3R-a`.

- **Push:** exit 0 pukul `2026-11-26T07:58:31Z`–`07:58:33Z`, target `Etoong Dev` (`yxqfxlcduvbfbfyrpvbg`), `--skip-vault`, tepat `20261128000000_phase2_24_shared_register_shift.sql`, `seeds: []`, `roles: []`.
- **Verifikasi read-only:** history **37**, terakhir `20261128000000`; `idx_cash_shifts_one_open_per_cashier` hilang; `idx_cash_shifts_one_open_per_register` ada (unik dan valid); ACL 14 fungsi cocok (8 RPC klien `authenticated`+`service_role`, 6 privat hanya `postgres`, tanpa `anon`/`PUBLIC`); row count publik sama dengan Gate 1. Tiga laci `open` di tiga register/cabang; tidak ada register atau cabang dengan dua laci terbuka.
- **Cacat skrip tes (run pertama).** `verifyCatalog` memakai `ARRAY(...) AS grants`; CLI `db query --output-format json` menyerialkan array Postgres sebagai teks, sehingga `f.grants.join(',')` melempar `TypeError` (bukan `SmokeError`, jadi `manifest.failure` kosong). Run pertama tidak menulis apa pun. Perbaikan: `coalesce(to_jsonb(ARRAY(...)), '[]'::jsonb)`; ditambah `check(Array.isArray(f.grants))`; catch utama mencatat `failedStep` dan pesan untuk semua jenis galat tanpa token/kunci/PIN/rahasia. Tidak ada kueri `sql()` lain yang mengembalikan array Postgres; `residue()` sudah memakai `jsonb_agg`.
- **Smoke D20 (percobaan ulang):** **9/9 lulus** (a–i), exit 0, di toko permanen `QA Laci Bersama` (`ce49e89b-6f51-4204-a639-8c70e2b1f08e`). REG-01 menolak pembukaan kedua tanpa entri ledger; Kasir A membuka lalu menutup REG-02 saat REG-01 masih terbuka.
- **Residu toko QA:** `financial_ledger_entries` **+8**, `transactions` **+1** (invoice `H3R-…-sale`, Rp2.000), `cash_shifts` **+2** (`closed`), `rpc_idempotency` **+8**. Toko QA menambah 4 akun (pemilik, Kasir A, Kasir B, Staf), 1 cabang, 2 register, 1 perangkat, dan 4 PIN. Cleanup menghapus 5 bukti PIN dan 3 bucket toko; 0 sesi tersisa. Shift, transaksi, dan toko QA tidak dihapus (residu append-only yang diterima, P5).
- **Regresi hosted:** `pk06c` **9/9**; `shared-register-shift` **9/9**; `h3` **6/6**; `h1` **7/7** (cleanup lulus); `h2` **7/7**; `pk06a` **9/9**; `pk04a` **10/10**. `test:hosted:v2` tidak dijalankan (hanya database uji sekali pakai). `pk04a` lulus hari ini karena tanggal UTC dan Jakarta masih sama; bug test tanggal tetap ada.
- **Cleanup h2/h3.** Skrip cleanup h3 dan h2 masing-masing keluar kode 1 hanya pada banding row count global, karena keduanya dijalankan mendahului cleanup-nya sendiri (fixture h2 ikut terhitung di baseline h3 dan sebaliknya). Verifikasi read-only memastikan seluruh user dan perangkat fixture h2 maupun h3 sudah hilang. Angka akhir = Gate 1 + toko permanen `QA Laci Bersama`. **Residu selain toko QA: nol.**

### Rekonsiliasi register dan perangkat (pemeriksaan baca-saja)

- **Register: total 11, delta +2 (bukan +1).** Toko QA memiliki tepat 2 register: `ce49e89b-6f51-4204-a639-8c70e2b1f08e` (`REG-01`, dibuat `2026-11-26T08:10:37.036Z`; id dan cap waktunya sama dengan `stores.created_at`, jadi berasal dari trigger register bawaan) dan `2dbb23b5-6ad3-4bb6-8f29-2c7b99323256` (`REG-02`, dibuat `08:10:42.066Z`, dari `create_register`). Sembilan register lain semuanya `REG-01`, dibuat `2026-11-10T09:24:37Z`–`2026-11-26T05:36:21Z`; setiap `store_id` mereka ada di `open_by_store` Gate 1 (23 toko), dan ketiga ID di `open_by_register` Gate 1 masih ada. Jadi hitungan Gate 1 = **9**, akhir **11**, delta **+2**. Laporan sebelumnya “10→11 (+1)” keliru karena hanya menghitung REG-02.
- **Batasan bukti register.** `preflight.json` Gate 1 tidak menyimpan daftar atau jumlah `registers`; hanya `open_by_register` (3 ID) dan `open_by_store` (23 ID). Perbandingan himpunan ID penuh tidak bisa langsung dari file itu. Kesimpulan 9 register bersandar pada: (a) 23 toko Gate 1 masih utuh, (b) 9 register non-QA memetakan ke 9 toko Gate 1 dan dibuat sebelum penulisan fase ini, (c) `h3` mencatat baseline 11 register sesudah smoke, dan (d) cleanup fixture mengembalikan `stores` ke 23+1.
- **Perangkat: 3, dua sudah ada sebelum fase.** `cb363800-337e-4986-b368-e89cb4e9af36` (`Tab Kasir`, toko `1bf8451b-…`, `2026-11-24T13:07:07Z`) dan `27ff8e8d-2238-4675-8887-188fe5a77bd8` (`Perangkat 1 · Laut Meriah`, toko `16562136-…`, `2026-11-26T05:38:45Z`) — keduanya dibuat sebelum Gate 1 (`07:28:16Z`) dan sebelum push (`07:58Z`). Perangkat ketiga `d5e7921b-2932-439c-82fc-3d8152ee05fe` (`Perangkat QA Laci Bersama`, toko QA, `08:10:42Z`) milik smoke. `preflight.json` Gate 1 juga tidak mencatat inventaris perangkat; keberadaan dua perangkat lama bersandar pada `created_at` sebelum Gate 1 dan `h3` baseline 3 perangkat.
