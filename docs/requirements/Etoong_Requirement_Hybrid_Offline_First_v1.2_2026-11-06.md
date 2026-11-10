# Etoong — Hybrid Offline-First: Keputusan Produk, Requirement, dan Acceptance Criteria

**Versi:** 1.2 — revisi strategi delivery dan dependency; requirement bisnis HYB-01 s.d. HYB-20 dipertahankan  
**Tanggal:** 6 November 2026  
**Basis:** keputusan Product Owner, requirements v1.1, laporan `PHASE1A_IMPLEMENTATION_REPORT.md` (6 Nov 2026), dan arsip baseline `Etoong-master.zip`.  
**Status:** **ACTIVE TARGET REQUIREMENTS**, bukan klaim bahwa seluruh kemampuan sudah diimplementasikan atau diuji.

## Perubahan v1.1 → v1.2

- **Strategi delivery disetujui:** selesaikan milestone fungsional secara bertahap, dengan automated/integration/security gate di setiap milestone; **deep manual UAT dan independent full audit dilakukan sesudah feature freeze pada Phase 6**. Smoke test terarah tetap wajib pada risiko keamanan, migrasi, transaksi, dan perangkat sebelum gate relevan dilewati.
- **Urutan dependency diperbaiki:** Phase 1B (saved order sync) → Phase 2 (organization/branch foundation) → Phase 3 (register + mandatory shift) → Phase 4 (offline cash sales) → Phase 5 (extended offline) → Phase 6 (feature freeze, deep UAT, independent audit). Identitas/scope masa depan harus dibakukan sebelum menyelesaikan kontrak Phase 1B.
- **Status Phase 0/1A dicatat dengan sumbernya:** agent melaporkan 233/233 Flutter, 80/80 PGlite, analyze bersih, dan commit/merge lokal selesai. Ini adalah **hasil laporan agent**, bukan verifikasi independen terhadap source repo terbaru atau UAT hosted/perangkat.
- **Catatan batasan Phase 1A:** Drift/SQLite dipakai untuk saved orders + outbox minimum; worker auto-retry, korelasi operasi server yang idempotent setelah response timeout, enkripsi local DB, dan checkout tunai offline belum selesai.
- **Security staging gate:** `20261106_phase0_security_readiness.sql` masuk repo tetapi **belum diterapkan/diuji pada Supabase hosted** menurut laporan terakhir. Ini wajib dilakukan pada lingkungan dev/staging terisolasi sebelum klaim security hosted atau pengujian sinkronisasi server bermakna.
- **Dokumen pelaksana baru:** `FEATURE_TRACEABILITY_MATRIX.md`, `DEVELOPMENT_QUALITY_GATES.md`, dan rencana usulan `HYBRID_OFFLINE_IMPLEMENTATION_PLAN_v2_PROPOSED.md`.

## Hierarki sumber dan aturan perubahan

1. Dokumen ini adalah standar perilaku produk **apa** yang harus dicapai, bukan bukti keadaan aplikasi saat ini. 20 HYB requirements di bawah tetap menjadi target.
2. `HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md` yang **ada di D:\Etoong** memuat execution plan agent aktual tetapi belum dilampirkan di sesi ini; draft v2 dari paket ini **harus dibandingkan/reconciled** dengan plan tersebut, tidak boleh ditimpa tanpa diff review.
3. Kode dan migration repository aktual adalah bukti keadaan **as-is**. Laporan agent adalah bukti laporan; pengujian independen dan perangkat diberi status tersendiri.
4. Tidak ada perubahan kebijakan finansial, stok, izin, atau scope fase melalui implementasi tersembunyi. Jika bertentangan, buat decision record dan minta persetujuan Product Owner.
5. Development gate ≠ release gate. Hasil automated PASS boleh melanjutkan milestone development secara terkontrol; klaim production-ready memerlukan bukti hosted, perangkat nyata, dan deep UAT sesuai scope.

## 0. Definisi dan batasan

- **Sumber kebenaran global:** PostgreSQL/Supabase setelah transaksi diterima/di-finalisasi.
- **Sumber kebenaran operasional lokal:** database persisten di perangkat untuk antrean operasi dan informasi yang terakhir diketahui, tidak otomatis sama dengan kondisi cabang secara real-time.
- **Local committed (target offline cash sale):** transaksi, item, bukti pembayaran diterima, pergerakan stok sementara, dan outbox tersimpan *atomik* di perangkat. Belum disetujui server. **Pada Phase 1A hanya saved order + outbox yang tercakup**, bukan transaksi penjualan.
- **Synced/final:** server menerima dan memproses operasi sesuai kontrak bisnis dan otorisasi.
- **Needs reconciliation:** server tidak dapat menyelesaikan operasi secara otomatis; bukti transaksi dan pembayaran tidak boleh hilang.
- **Hybrid offline:** penjualan barang *stock-tracked* boleh offline hanya dengan stok lokal cukup dan verifikasi keberadaan barang fisik; overselling disengaja dilarang, overselling akibat salinan stok terisolasi harus ditangani sebagai konflik.
- **Tidak ada jaminan sinkronisasi seketika saat aplikasi dibunuh/OS menunda background work**; retry saat startup, foreground/resume, koneksi kembali, dan scheduler bila OS mengizinkan.

## 1. Requirement fungsional yang ditetapkan

| ID | Prioritas | Aturan/Requirement | Acceptance criteria |
|---|---|---|---|
| HYB-01 | P0 | POS dapat menggunakan katalog terakhir yang sah saat offline | Buka POS dan cari barang tanpa internet setelah sinkronisasi awal berhasil; terlihat kapan data terakhir diperbarui. |
| HYB-02 | P0 | Untuk barang `track_stock=true` dengan inventory aktif: stok lokal >= jumlah dan barang fisik tersedia | Stok lokal 0/kurang: penambahan dan checkout diblokir. Barang fisik tidak ditemukan: kasir membatalkan, tidak boleh menandai penjualan selesai. |
| HYB-03 | P0 | Produk jasa/tidak melacak stok bukan barang stok-0 | Jasa boleh dijual tanpa pemotongan stok bila aktif dan diizinkan. Mode tanpa inventaris perlu aturan eksplisit dan konsisten UI/RPC. |
| HYB-04 | P0 | Transaksi offline dicatat di local database dan outbox dalam satu transaksi atomik | Setelah local commit tetapi sebelum sync, force close lalu buka lagi: penjualan, item, pembayaran, shift, dan status pending pulih; tidak ada transaksi separuh. |
| HYB-05 | P0 | Setiap operasi memiliki `operation_id` unik permanen, `idempotency_key`, payload immutable/hash | Retry bersamaan atau setelah timeout tidak menghasilkan penjualan/mutasi stok/pembayaran ganda; key sama + payload berbeda ditolak. |
| HYB-06 | P0 | Punya status terpisah local committed, queued, syncing, synced, needs_reconciliation | UI menampilkan status yang benar; tidak menampilkan `Tersinkronisasi` tanpa server acknowledgment. |
| HYB-07 | P0 | Konflik stok tidak menghapus transaksi/bukti pembayaran | Dua perangkat offline melihat stok 1 dan masing-masing menjual: satu dapat diterima, yang lain berstatus butuh rekonsiliasi; data asli tersedia untuk manajer. |
| HYB-08 | P0 | Tidak mem-posting stok negatif secara otomatis dan tanpa otorisasi | RPC menolak overdraft normal; kasus konflik diproses lewat prosedur koreksi stok berbukti atau refund/void yang tercatat; tidak membuat stok fiktif. |
| HYB-09 | P0 | Audit kas dan shift per register/laci; buka shift sebelum penjualan | Shift lokal memiliki ID permanen, register_id, cashier_id, branch_id; hanya satu shift aktif per register, beberapa register cabang dapat aktif bersamaan. |
| HYB-10 | P0 | Penutupan shift tidak menghilangkan transaksi pending | Close lokal boleh provisional dengan hitung kas; finalisasi server ditunda sampai operasi terkait selesai sinkron/review; laporan menandai pending. |
| HYB-11 | P0 | Pembayaran tunai offline dapat dicatat; non-tunai harus terbukti berhasil pada kanal merchant | Tanpa bukti pembayaran QRIS/EDC/transfer yang bisa diverifikasi melalui perangkat/kanal merchant: jangan catat `paid`. Keberhasilan koneksi Etoong tidak cukup untuk membuktikan sukses pembayaran. |
| HYB-12 | P0 | Tidak menggandakan penjualan di laporan pusat dan lokal | Dashboard cabang memisahkan `confirmed`, `pending`, `exception`; laporan final tidak memasukkan item pending dua kali dan tidak menghilangkan uang lokal. |
| HYB-13 | P0 | Kegagalan sync punya error terklasifikasi | Timeout/jaringan retry otomatis; konflik bisnis masuk review; invalid authorization berhenti retry dan harus ditangani aman; tidak silent failure. |
| HYB-14 | P0 | Pengguna/tenant/cabang/perangkat divalidasi | Tidak dapat membaca/menulis data cabang lain lewat manipulasi client; akun dicabut saat offline memiliki batas kemampuan dan operasi harus direvalidasi ketika tersambung. |
| HYB-15 | P1 | Saved order offline tidak tertimpa oleh refresh server | Pesanan lokal yang belum terkirim tetap ada meskipun refresh server mengembalikan daftar yang tidak memuatnya; penggabungan berbasis versi/operasi. |
| HYB-16 | P1 | Kontrak harga, pajak, diskon, konfigurasi dapat diaudit | Snapshot harga dan version/cutoff konfigurasi disimpan saat checkout lokal; perubahan harga server tidak mengubah jumlah yang telah dibayar diam-diam; selisih masuk rekonsiliasi sesuai policy. |
| HYB-17 | P1 | Visibilitas sinkronisasi per shift dan perangkat | Kasir/manajer melihat pending count, umur antrean, waktu sync terakhir, error terakhir, dan aksi retry yang aman. |
| HYB-18 | P1 | Tersedia rekonsiliasi stok/kas dengan alasan dan otorisasi | Resolusi konflik memiliki actor, timestamp server, alasan, bukti, hasil, dan audit trail append-only; tidak langsung overwrite saldo. |
| HYB-19 | P1 | Sinkronisasi awal harus lengkap sebelum mengizinkan penjualan offline | Perangkat baru tanpa cache tidak boleh membuat penjualan offline; aplikasi menampilkan data awal belum siap. |
| HYB-20 | P1 | Operasi satu perangkat dikerjakan berurutan berdasarkan dependensi | `open shift` sebelum `sale`, `sale` sebelum `close shift`; dependensi eksplisit, paralel aman untuk perangkat lain. |

## 2. Keputusan pembayaran dan pemenuhan

1. Kasir verifikasi stok fisik sebelum menagih pelanggan. Barang kosong: **No Stock, No Sale** pada checkout normal; tidak perlu backorder/preorder fase ini.
2. **Tunai offline:** kasir menerima uang, konfirmasi fisik pembayaran, aplikasi melakukan local commit atomik, lalu memberi struk dengan label `Tercatat lokal—belum sinkron` dan nomor transaksi perangkat yang stabil. Retur/void harus tercatat sebagai operasi baru, bukan menghapus transaksi.
3. **QRIS statis atau QRIS/EDC dari penyedia merchant:** Etoong hanya **mencatat** transaksi; bukan membuat klaim pembayaran otomatis. Kasir wajib memeriksa konfirmasi berhasil dari kanal/EDC merchant. Jika tidak bisa dibuktikan, pembayaran tidak berstatus paid dan penjualan tidak boleh difinalisasi.
4. Konfirmasi pembayaran eksternal bisa datang sebelum commit database Etoong; jika commit ditolak server karena konflik, buat exception terhubung ke pembayaran untuk ditangani (refund/prosedur pemenuhan yang diotorisasi), jangan hilangkan bukti bayar.
5. `item_fulfillment_status` perlu membedakan `handed_over` dari `not_handed_over`; transaksi tercatat secara lokal tidak sama dengan validasi stok pusat.
6. Saat kasir offline, kebijakan harga dan pajak didasarkan pada snapshot yang telah disinkronkan; server memverifikasi versinya. Tidak boleh diam-diam mengganti jumlah terbayar dengan harga terbaru.

## 3. Contoh kejadian konflik stok

A dan B masing-masing offline dengan snapshot stok Mouse=1. A menjual 1 dan menyerahkan barang. B juga mencatat penjualan 1 karena tidak mengetahui A; ini mungkin *secara sistem*, meski satu barang fisik tidak mungkin diserahkan kepada dua orang sekaligus. Saat reconnect:

- Operasi A diterima bila seluruh validasi lolos, stok server menjadi 0.
- Operasi B **jangan dipaksakan sebagai transaksi final yang membuat stok negatif**. Simpan operasi lokal beserta status konflik dan bukti pembayaran; minta manajer memastikan apakah B benar-benar menyerahkan unit lain, membuat transaksi keliru, atau perlu refund/void.
- Bila ada barang tambahan yang terbukti ada tetapi belum tercatat, manager dapat melakukan koreksi stok **berdasar bukti yang sah**, baru memproses sale secara aman. Jangan menyisipkan stok +1 fiktif hanya untuk meloloskan transaksi.
- Jika barang tidak diserahkan tetapi uang sudah diterima, lakukan refund tercatat dengan referensi ke transaksi asal.

**Trade-off yang diterima:** stok lokal cukup bukan jaminan global; disiplin penyerahan fisik + reconciliation flow diperlukan. Menjamin nol oversell antardevice yang benar-benar terisolasi mustahil tanpa otoritas bersama, reservasi/alokasi sebelumnya, atau memblokir penjualan offline.

## 4. Rancangan arsitektur (target)

```
Flutter UI (Riverpod)
  -> Application use cases (CheckoutSale, OpenShift, CloseShift, SaveHeldOrder)
  -> Repositories (single access point)
     -> Local data source (SQLite/Drift, encrypted where appropriate)
        * products, prices/config snapshots, per-branch known stock
        * local_sales, sale_items, payment_events
        * register_shifts, local_stock_movements
        * sync_outbox, sync_checkpoints, conflicts
     -> Sync engine (ordered queue, backoff, idempotency, bidirectional pull)
     -> Supabase RPC + RLS (authoritative business invariants)
        * stores/branches, members, registers, shifts
        * transactions, items, payments, stock_movements
        * operation_inbox / idempotency, reconciliation_cases, audit_events
```

**Catatan desain:** nama tabel usulan, bukan instruksi menimpa tabel Etoong yang sudah ada. Pertahankan `transactions` / `transaction_items` / `stock_movements` jika kompatibel; lakukan migrasi aditif dan backward-compatible.

**Kolom kunci outbox lokal:** `operation_id`, `user_id`, `organization_id`, `branch_id`, `device_id`, `register_id`, `shift_id`, `operation_type`, `payload_json`, `payload_hash`, `local_created_at`, `dependencies`, `sync_status`, `retry_count`, `last_error`, `server_ack_at`, `server_reference_id`.

**Invariant:** transaksi final terikat ke cabang yang benar, tidak ada pengurangan stok tanpa ledger, satu operasi tidak boleh diproses dua kali, tidak ada orphaned payment, tidak ada overwrite history, tidak ada cross-tenant access.

## 5. Status as-is terkini dan gap (berdasarkan laporan Phase 1A; verifikasi ulang pada repository)

**Sumber:** laporan Phase 0–1A tertanggal 6 November 2026; bukan eksekusi tes langsung oleh penulis dokumen ini. Tidak menggantikan inspeksi terhadap commit master yang sudah di-merge.

| Area | Status yang **dilaporkan** | Yang masih tertunda / konsekuensi |
|---|---|---|
| Phase 0 security | Migration baru `20261106_phase0_security_readiness.sql` menutup edit `profiles.store_id` dan produk tanpa `products.manage` pada fresh PGlite snapshot | Migrasi belum diterapkan ke hosted staging; hosted role `authenticated`, RLS dua akun/tenant belum terverifikasi |
| Phase 1A local DB | Drift/SQLite v1 (`local_saved_orders`, `sync_outbox`), local commit atomik, account/store scope, restore pending, tombstone delete | Data-at-rest belum dienkripsi; real force-stop/storage penuh belum diuji |
| Saved Orders | Local stable ID, nullable server ID, remote refresh tidak menghapus pending; dua regression defects diperbaiki | Timeout sesudah server commit belum punya korelasi ID operasi yang andal; worker replay masih Phase 1B |
| Tests | Agent melaporkan Flutter 233/233, PGlite 80/80, analyze, fresh-build/smoke PASS pada worktree, lalu regression PASS di master | Manual device UAT, hosted Supabase, printer dan konflik multidevice tetap PENDING |
| Cash shift | Implementasi lama memiliki batas satu shift terbuka per store dan kebijakan wajib shift belum sesuai target | Phase 3: register per drawer, shift wajib, provisional close; desain identitas distabilkan sebelum offline sales |
| Checkout offline | Checkout online dan stock ledger memiliki fondasi atomik; offline cash sale **belum diimplementasi** | Phase 4: local sale + shift/payment + replay + stock reconciliation |
| Multi-branch | Aplikasi sudah mempunyai `stores`/membership per toko, belum model owner lintas cabang end-to-end | Phase 2: organization/branch semantics, migration RLS, inventory per branch |
| Legacy UI | Rekap Kas/Attendance pernah menghasilkan RenderFlex overflow pada log tests | Tidak diklaim lulus UAT; jika modul tetap nonaktif, klasifikasikan technical debt, bukan otomatis blocker core POS |

**Baseline Git terakhir yang dilaporkan pengguna:** implementasi commit `15d53069263badd8f3e4ccd345eabac5ad78b2ef`, merge ke `master` commit `13cc0a04232fa7ee3ccf826fe9d47cb1a9fa0592`; working tree utama bersih, dua commit belum di-push pada saat laporan. Sebelum coding baru, periksa ulang `git status` dan commits aktual.

## 6. UAT wajib sebelum menyatakan HYB-01..20 PASS

1. Cold launch perangkat baru tanpa internet, belum memiliki katalog: blokir sale, tampilkan alasan.
2. Cache katalog tersedia, perangkat offline, jual 1 item tracked; transaksi tersimpan lokal.
3. Force close tepat setelah local commit; buka ulang: data/shift/payment/outbox pulih.
4. Force close sebelum local commit: tidak boleh ada status sukses palsu, kasir diberi prosedur pengecekan pembayaran.
5. Reconnect berulang dan timeout setelah server commit: hanya 1 sale, 1 debit stok, 1 referensi pembayaran.
6. `idempotency_key` sama dengan payload berbeda: operasi ditolak untuk review.
7. Stok lokal 0, barang fisik ada: tanpa koreksi stok yang diotorisasi, normal checkout ditolak.
8. Stok lokal 1, fisik 0: blokir sale; buat laporan selisih.
9. Dua perangkat offline dengan stok 1: konflik terdeteksi; kedua bukti operasi tidak hilang.
10. Dua perangkat online menjual unit terakhir: maksimal satu normal checkout berhasil tanpa stok negatif.
11. Dua register pada cabang sama membuka shift; expected cash dan movement per laci benar.
12. Tutup shift saat ada pending local sale: shift provisional, server final menunggu.
13. QRIS/EDC tanpa bukti sukses: jangan mencatat paid; laporan pisahkan tunai/non-tunai.
14. Akun dinonaktifkan selama offline: saat reconnect operasi tidak otomatis menjadi sah; exception tercatat, pembayaran tidak hilang.
15. Perpindahan user/branch: cache dan outbox tidak bocor ke toko lain.
16. Saved order offline lalu sync: draft tidak hilang, duplikasi checkout dicegah.
17. Server mengganti harga saat terminal offline: nominal pembayaran lokal tidak ditimpa diam-diam.
18. Uji jaringan putus/nyambung, app ditutup paksa, baterai mati, relogin dan storage penuh.

## 7. Roadmap delivery yang disetujui (development-first, continuous verification)

> Semua milestone **masih target** kecuali Phase 0 dan 1A yang berstatus **automated PASS menurut laporan agent**. Tidak ada status rilis produksi yang disetujui. Detail task/ownership wajib direkonsiliasi dengan implementation plan aktual di repository.

| Phase | Tujuan dan scope | Exit gate untuk *development* | Larangan klaim |
|---|---|---|---|
| **0 — Baseline & Security** | Pemetaan repo, RLS/tenant, regression security, migration security aditif | Automated local security gate dilaporkan PASS; hosted staging verification dicatat sebagai prerequisite server sync | Security hosted PASS tanpa tes nyata |
| **1A — Local Foundation** | Drift SQLite saved orders, outbox minimum, local-first persistence, tenant-scoped queries | 233 Flutter + 80 PGlite + analyze PASS menurut agent; pending local survive refresh/restart simulasi | Automatic sync, offline cash sales atau force-close nyata PASS |
| **1B — Saved Order Sync Engine** | Durable worker/outbox untuk `saved_order.upsert/delete`, korelasi operation ID ke server, server idempotency, version/tombstone/ack, retry/backoff, observability, migrasi RPC aditif | Simulasi timeout-after-commit, duplicate replay, conflict dan delete/recreate lulus; hosted staging security/sync smoke wajib untuk klaim integrasi | Sync seluruh modul/penjualan offline sudah aman |
| **2 — Organization & Branch Foundation** | Ownership lintas cabang, role/membership branch, branch switching aman, inventory per branch, compatibility mapping ke tabel `stores` jika layak | RLS role/tenant/branch, owner lintas cabang, cashier satu cabang, migrasi existing store dan rollback rehearsal lulus di staging | Multi-branch production ready tanpa UAT final |
| **3 — Multi-Register & Mandatory Shift** | Register/drawer per branch; shift per register; penjualan wajib shift; shift attribution, kas tunai/non-tunai, provisional/final close contract | Dua register satu branch, pemisahan uang, aturan shift wajib, transaksi lama kompatibel, staging tests lulus | Offline cash sales aman tanpa Phase 4 |
| **4 — Offline Cash POS** | Offline cached catalog & stock, atomic local sale/payment/outbox, stable IDs, receipt provisional, stock conflicts, replay dan reconciliation dengan shift/branch | Force-close simulasi dan smoke perangkat nyata pada alur keuangan, idempotency, conflict stock, payment evidence, no negative stock, reporting status lulus | Zero oversell global, QRIS otomatis tervalidasi |
| **5 — Extended Offline & Flow Closure** | Prioritaskan purchasing/receiving, stock opname, inventory, dashboard/reports, settings; jelaskan offline capability per modul; harden edge cases | E2E integration per alur lintas modul, dependent outbox, no double posting, audit trace, cross-module consistency lulus | Semua aksi termasuk approval sensitif aman offline tanpa keputusan khusus |
| **6 — Feature Freeze, Deep Manual UAT & Independent Full Audit** | Hentikan fitur baru, lakukan deep UAT seluruh fitur, hosted Supabase multi-connection, multi-device offline, fisik printer, security, migration, performance, recovery | Release gate baru PASS setelah bukti actual dan severity blockers ditutup; Claude Opus audit independen setelah implementasi stabil | Production-ready berdasarkan unit test saja |

**Perubahan dari v1.1:** multi-branch **dan** multi-register didahulukan sebelum membangun offline cash sale. Alasannya: hindari perubahan ulang payload outbox, tenant keys, idempotency identity, shift assignment, serta ledger setelah offline sale terlanjur dirilis.

**Prasyarat lintas fase:** sebelum finalisasi Phase 1B, tetapkan *identity envelope* kompatibel masa depan (`organization_id`, `branch/store_id`, `user_id`, `device_id`, optional `register_id`, optional `shift_id`, `operation_id`, `payload_hash`). Kolom yang belum tersedia tidak perlu langsung diisi secara fiktif; dokumentasikan cara mapping/migrasinya. Hindari membocorkan grant akses hanya karena client bisa mengirim branch ID.

**Kebijakan UAT:** deep exploratory/manual UAT menyeluruh memang ditunda sampai Phase 6 sesuai keputusan Product Owner, **namun targeted smoke/integration test tidak boleh ditunda** jika ada perubahan keamanan hosted, migrasi identity, register, atau transaksi finansial. Jika lingkungan staging belum siap, laporkan blocker; jangan asumsikan PASS dari PGlite.

**Release freeze:** setelah Phase 5, tutup scope fitur baru dan siapkan seed scenario end-to-end, testcase prioritas, baseline metrics, issue log, reproducibility video/log, dan audit package. Selesaikan P0/P1 sebelum rilis produksi.

## 8. Bukan bagian scope MVP

- Server LAN toko/offline peer-to-peer sebagai syarat wajib.
- Janji sinkronisasi real-time ketika OS menangguhkan aplikasi.
- Integrasi payment gateway / issuance QRIS langsung oleh Etoong.
- Fitur preorder/backorder dan pengiriman barang menyusul.
- Penjualan stok minus tanpa review/manajer.
- Refactor massal sebelum regression tests.

## 9. Requirement-to-phase traceability (target baru)

| Requirement | Milestone utama | Bukti utama yang wajib tersedia |
|---|---|---|
| HYB-01, HYB-19 | Phase 4; cache initial design Phase 1B | Katalog offline berscope branch + kesiapan cold-start |
| HYB-02, HYB-03, HYB-07, HYB-08 | Phase 4 | Validasi stok lokal, server ledger, multi-device conflict review |
| HYB-04 | Phase 4 (fondasi outbox Phase 1A/1B) | Local sale/payment/shift/outbox atomik dan force-close recovery |
| HYB-05, HYB-06, HYB-13, HYB-20 | Phase 1B untuk Saved Orders; perluasan Phase 4/5 | Server acknowledged idempotent, ordered retries, scope-based status |
| HYB-09, HYB-10 | Phase 3 → Phase 4 | Register + mandatory shift sebelum offline sale, provisional close saat offline |
| HYB-11 | Phase 4 tunai → Phase 5 eksternal bila disetujui | Bukti pembayaran sesuai kanal merchant; exception/refund audit |
| HYB-12, HYB-17 | Phase 1B telemetry awal → Phase 4/5 laporan gabungan | Pending vs confirmed vs exception tidak double-count |
| HYB-14 | Phase 0 → Phase 2 dan seluruh fase | Hosted RLS, branch membership, device/cached tenant isolation |
| HYB-15 | Phase 1A → Phase 1B | Pending local saved order aman, server correlation/merge/delete robust |
| HYB-16 | Phase 4 | Immutable price/tax snapshot dan mismatch policy |
| HYB-18 | Phase 4 → Phase 5 | Reconciliation case dengan actor/reason/evidence/append-only trail |

Lihat `FEATURE_TRACEABILITY_MATRIX.md` untuk relasi setiap fitur existing, tabel/RPC, fase, dan cross-module gate.

### Catatan DoD Phase 0/1A (historis)

- Agent melaporkan local saved order + outbox write atomik, isolated user/store, tombstone pending delete, stale-ID exception, regression local/PGlite PASS.
- Belum ada worker retry; status `pending` **tidak** sama dengan `synced`.
- Force-close fisik, hosted RLS, printer, pembatalan transaksi dalam kondisi offline, enkripsi database lokal, dan UAT onboarding/dashboard belum dibuktikan.
- Tidak ada permintaan membuka kembali Phase 1A hanya karena roadmap berubah; temuan baru dengan impact kritis ditangani sebagai bugfix terukur disertai regression tests.

## 10. Aturan yang harus dikunci sebelum rilis offline sale

1. **Jaminan stok:** `No Stock, No Sale` berlaku untuk barang tracked yang diketahui kosong. Pada perangkat saling terisolasi, stok lokal dapat stale; perlu physical check dan jalur exception. Tidak boleh menjanjikan jaminan nol konflik global.
2. **Urutan checkout:** barang tersedia → pembayaran terkonfirmasi sesuai kanal → local commit durable → baru UI boleh menandai `tersimpan di perangkat`. `Synced` hanya setelah acknowledgment server. Jika pembayaran sudah terjadi tetapi local commit gagal, harus ada prosedur recovery/payment exception yang bisa diaudit.
3. **Data penjualan immutable:** nominal pembayaran yang diterima dan snapshot item tidak boleh diubah diam-diam oleh harga terkini server. Bila ditolak, simpan evidence dan antrikan rekonsiliasi.
4. **Kondisi rekonsiliasi:** operasi konflik tidak diposting sebagai penjualan final/stok negatif. Case resolver mencatat sebab, pemeriksa, bukti, hasil, dan tindakan kompensasi (refund/void/reversal bila diperlukan).
5. **Keamanan offline:** tenant scoping lokal, otorisasi saat reconnect, peraturan expiry/revocation, dan kebijakan logout belum final. Jangan memperlakukan cache identitas lokal sebagai bukti izin permanen.
6. **Shift close:** local provisional closure bukan finalisasi server. Semua pending financial operations terkait shift harus diselesaikan/review dahulu.
7. **Recovery:** application restart, force close, crash sesaat sebelum/sesudah commit, storage penuh, login ulang, dan duplicate sync harus diuji. Jangan menyebut force-close test `PASS` hanya karena provider unit test lulus.

## 11. Keputusan terbuka dan default kerja yang aman

- **Usia maksimum offline / revalidasi izin:** belum diputuskan. Untuk Phase 1A jangan mengizinkan penjualan offline; rancangkan policy yang configurable tanpa mengarang angka 24/72 jam sebagai keputusan final.
- **Konfirmasi fisik stok kritis:** perlu keputusan UX sebelum Phase 2. Sementara ini dukung checklist konfirmasi persediaan dan blokir saat barang tidak tersedia; jangan klaim cek fisik dapat diverifikasi oleh sistem.
- **QRIS/EDC ketika Etoong offline:** tidak termasuk offline-sale pertama. Catatan pembayaran eksternal dapat dikembangkan hanya setelah policy bukti dari kanal merchant, payment exception, dan audit dirancang.
- **Struk lokal:** nomor stabil berbasis perangkat/register adalah usulan, bukan final; struk provisional tidak boleh menyatakan pembayaran sudah terkonfirmasi server.
- **Local DB encryption/retention:** teknologi dan mekanisme dipilih berdasar threat model, kompatibilitas Flutter, serta aturan logout/transfer perangkat. Rahasia/kunci harus disimpan secara aman.
- **Kebijakan server terhadap operasi yang dibuat saat izin masih valid tetapi dicabut sebelum sync:** perlu keputusan produk + security; defaultnya jangan finalisasi otomatis, buat exception yang bisa ditinjau.

## 12. Penggunaan dokumen dan kontrak dengan coding agent

1. Simpan dokumen ini sebagai `docs/requirements/Etoong_Requirement_Hybrid_Offline_First_v1.2_2026-11-06.md`; biarkan v1.1 sebagai referensi historis di `docs/archive/requirements/`, tetapi jangan jadikan dua versi aktif.
2. **Jangan langsung mengganti** `docs/architecture/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md` yang sekarang berada di repository. Bandingkan dengan draft `HYBRID_OFFLINE_IMPLEMENTATION_PLAN_v2_PROPOSED.md` di `docs/archive/plans/` dan buat revisi dengan mempertahankan temuan serta keputusan teknis yang sudah diverifikasi agent.
3. Gunakan `FEATURE_TRACEABILITY_MATRIX.md` sebagai checklist impact lintas modul dan `../quality/DEVELOPMENT_QUALITY_GATES.md` sebagai gate tiap phase.
4. Prompt engineering lama yang hanya mengotorisasi Phase 0/1A bersifat **historis**. Prompt berikutnya harus spesifik mengotorisasi **Phase 1B saja** setelah preflight, tidak seluruh roadmap sekaligus.
5. Pelaksanaan Phase 1B diawali design validation atas scope tenant/branch/register ID dan pengujian perubahan migration security pada hosted staging; jangan menyamakan local PGlite PASS dengan hosted RLS PASS.
6. UAT final Phase 6 adalah target testing mendalam, tetapi minimal staging/security/financial smoke tetap diperlukan sebelum melanjutkan fase yang berdampak pada data nyata.
