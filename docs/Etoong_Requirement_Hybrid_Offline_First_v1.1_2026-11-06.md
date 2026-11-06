# Etoong — Hybrid Offline-First: Keputusan Produk, Requirement, dan Acceptance Criteria

**Versi:** 1.1 (keputusan bisnis disepakati, desain teknis target; belum implementasi)
**Tanggal:** 6 November 2026
**Basis:** percakapan product-owner + telaah statis `Etoong-master.zip`.
**Status:** spesifikasi produk target untuk OpenCode + GPT-5.6 Sol High; bukan bukti implementasi/UAT. Dokumen ini membedakan kebutuhan produk jangka panjang dari scope eksekusi Phase 0–1A.

## Perubahan penting dari v1.0

- **Tidak mengubah keputusan bisnis inti**: universal UMKM, owner multi-cabang, kasir per cabang, shift per register/laci, Hybrid Offline-First, dan No Stock, No Sale.
- **Menyelaraskan release plan dengan master prompt OpenCode**: Phase 0 → Phase 1A → Phase 1B → Phase 2 → Phase 3 → Phase 4 → Phase 5 → Phase 6.
- **Membedakan P0 requirement dengan prioritas eksekusi**: label P0 pada HYB-xx berarti kritis saat fiturnya dirilis, bukan perintah untuk mengimplementasikan semuanya pada Phase 1A.
- **Membatasi Phase 1A** pada local durable foundation dan saved orders; tidak boleh mengklaim offline cash sale atau reliable full sync selesai.
- **Menegaskan dependency shift**: offline cash sale hanya boleh dirilis setelah memiliki identitas register/shift stabil dan validasi mandatory shift untuk scope satu register; multi-register penuh baru di milestone selanjutnya.
- **Memisahkan automated baseline, manual UAT, dan production release**: manual UAT yang belum selesai tetap PENDING, bukan PASS; pengerjaan fondasi terisolasi boleh dilanjutkan bila tidak ada blocker P0 dan perubahan aman, tetapi tidak berarti sistem siap produksi.
- **Menambah aturan operasional** untuk pembayaran eksternal, pergantian akun, revokasi hak akses, sinkronisasi parsial, serta data recoverability.

## Prinsip dokumen dan hierarki keputusan

1. Dokumen ini menjelaskan **apa** yang harus dilakukan Etoong (requirements dan acceptance criteria). `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md` yang dibuat agent menjelaskan **bagaimana/kapan** implementasinya berdasarkan repository aktual.
2. Kode dan migrasi aktual adalah bukti keadaan **as-is**, bukan otomatis standar perilaku **to-be**.
3. Jika master prompt OpenCode atau implementation plan bertentangan dengan keputusan produk di dokumen ini, agent harus **melaporkan konflik** dan meminta keputusan Product Owner sebelum mengubah aturan bisnis.
4. Perubahan scope, acceptance criteria, atau kebijakan keselamatan transaksi harus dicatat secara eksplisit melalui revisi dokumen, bukan perubahan diam-diam pada kode.
5. `PASS` membutuhkan pengujian yang tepat. Unit/widget test, SQL/PGlite test, pengujian Supabase hosted, multi-device UAT, dan printer fisik adalah bukti yang berbeda.

## 0. Definisi dan batasan

- **Sumber kebenaran global:** PostgreSQL/Supabase setelah transaksi diterima/di-finalisasi.
- **Sumber kebenaran operasional lokal:** database persisten di perangkat untuk antrean operasi dan informasi yang terakhir diketahui, tidak otomatis sama dengan kondisi cabang secara real-time.
- **Local committed:** transaksi, pembayaran yang diterima, item, pergerakan stok sementara, dan operasi outbox tersimpan *atomik* di perangkat. Belum disetujui server.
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

## 5. Gap yang terlihat pada ZIP Etoong (static review, bukan runtime UAT)

- `lib/services/transaction_service.dart:41–68`: checkout online memanggil RPC langsung; belum ada durable offline queue.
- `lib/screens/pos/cart_screen.dart:1861–1890`: idempotency key ada dalam state screen, belum dipersist lintas force close.
- `lib/providers/saved_order_provider.dart:149–170`: `syncWithServer` mengganti state lokal dengan daftar dari server, berisiko menghilangkan draft lokal yang belum tersinkronisasi.
- `lib/providers/saved_order_provider.dart:181–232`: `SharedPreferences` digunakan untuk cache saved orders, bukan database transaksi/outbox.
- `lib/providers/cart_provider.dart:22–31` dan `lib/screens/pos/pos_screen.dart:31–40`: penjagaan stok di UI bergantung `inventoryEnabled && trackStock` dan nilai cached `currentStock`.
- `supabase/migrations/20261103_phase2_03_stock_ledger.sql:185–205`: stok dikunci `FOR UPDATE` dan saldo negatif ditolak pada jalur normal. Fondasi **online** bagus namun bukan solusi offline multidevice.
- `supabase/migrations/20261103_phase2_06_cash_shift.sql:57–59`: hanya satu open shift per store; perlu berubah agar multi-register.
- `lib/features/cash_shift/providers/cash_shift_providers.dart`: `shiftRequiredProvider` mengembalikan `false`; belum memenuhi shift wajib.
- `lib/providers/settings_provider.dart`: preferensi inventory masih dapat dimatikan; aturan `No Stock, No Sale` harus dibatasi ke produk tracked dan selaras UI/backend.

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

## 7. Tahapan delivery dan release gates (diselaraskan dengan OpenCode)

| Milestone | Scope yang diizinkan | Gate untuk lanjut | Yang belum boleh diklaim |
|---|---|---|---|
| **Phase 0 — Baseline & Security Readiness** | Inventaris kode dan migrasi, verifikasi toolchain/test, review tenant/RLS/RPC/ledger/saved order/shift, dokumentasi risiko | Tidak ada blocker keamanan/integritas **P0 yang belum ditangani** untuk pekerjaan berikutnya; report berbasis bukti. Manual UAT lama boleh tetap PENDING namun harus jelas dibatasi dari release. | UAT lengkap, kesiapan produksi, keamanan hosted terverifikasi tanpa tes hosted |
| **Phase 1A — Durable Local Foundation & Saved Order Persistence** | Local DB persisten (pilih teknologinya setelah evaluasi), user/store scoping, saved order restoration/merge, skema outbox minimum, test restart/relogin | Draft tidak hilang setelah restart/refresh, local commit atomik, isolasi akun/toko, regresi saved order checkout lulus. | Offline cash sales, sync server end-to-end, penjualan multi-device offline |
| **Phase 1B — Reliable Outbox & Sync Engine** | Worker retry, dependency queue, acknowledgement server, idempotency untuk tipe operasi yang didukung, status/observability | Retry setelah server commit dan timeout tak menggandakan operasi, pending tidak hilang, konflik eksplisit, online/offline tidak membuat status sukses palsu | Seluruh transaksi POS offline otomatis aman sebelum kontrak penjualan diuji |
| **Phase 2 — Offline Cash Sales (single-register ready)** | Local atomic sale + payment event, stock snapshot, server-side replay/reconciliation, struk provisional, register dan shift yang stabil untuk satu register | Force-close recovery, safe replay, no negative stock, aturan shift wajib, ack/reconciliation dan audit payment terbukti | Multi-register penuh, QRIS/EDC offline otomatis verified |
| **Phase 3 — Multi-Register & Shift Reconciliation** | Register/drawer per cabang, shift paralel per register, tutup lokal provisional, server final, laporan kas per laci | Dua atau lebih kasir lulus tes shift simultan, tidak mencampur kas, pending shift diselesaikan sebelum finalisasi | Multi-branch RLS lengkap jika belum dikerjakan |
| **Phase 4 — Multi-Branch Architecture** | Organization, branches, membership/RBAC, inventory dan laporan per cabang, migration strategy | Tenant/branch isolation dan akses owner lintas cabang teruji dengan dua akun/koneksi nyata | Cabang siap produksi tanpa UAT dan uji migrasi |
| **Phase 5 — Extended Offline Operations** | Perluasan terpilih: purchasing/receiving, stock opname, pengaturan, laporan, pencatatan pembayaran eksternal berbukti | Dependency dan resolusi konflik per modul terbukti, tidak ada lost/duplicate business events | Semua modul offline secara otomatis aman hanya karena engine umum lulus |
| **Phase 6 — Full Regression, Security & Operational Audit** | End-to-end UAT, dua koneksi Supabase hosted nyata, multidevice, printer fisik, migrasi staging, audit finansial/RLS | Tidak ada blocker rilis; bukti tertulis dari actual tests dan manual UAT | Klaim production-ready tanpa seluruh gate relevan |

**Penting:** sebelum offline cash sales dirilis, single-register shift harus benar-benar mempunyai `register_id`, `shift_id`, `cashier_id`, dan scope store/branch yang konsisten, termasuk saat offline. Implementasi multi-register lengkap boleh menunggu Phase 3; validasi wajib shift **tidak boleh** menunggu Phase 3.

**Ketergantungan krusial:** jika Phase 0 mengidentifikasi kelemahan tenant isolation/RLS yang bisa dieksploitasi, hentikan jalur yang terdampak; lakukan perbaikan terbatas, tambah regression tests, dan jangan mengembangkan penyimpanan lokal yang memberi akses lintas tenant.

**Kebijakan verifikasi:** UAT lama (termasuk TEST 01 checkpoint 06/07) tidak otomatis menjadi PASS karena agent mengubah kode. Statusnya dipertahankan PENDING sampai diuji secara nyata. Phase 1A dapat dilakukan pada branch development dengan isolasi lingkungan dan tanpa akses produksi jika tidak ada blocker P0 terkait.

## 8. Bukan bagian scope MVP

- Server LAN toko/offline peer-to-peer sebagai syarat wajib.
- Janji sinkronisasi real-time ketika OS menangguhkan aplikasi.
- Integrasi payment gateway / issuance QRIS langsung oleh Etoong.
- Fitur preorder/backorder dan pengiriman barang menyusul.
- Penjualan stok minus tanpa review/manajer.
- Refactor massal sebelum regression tests.

## 9. Requirement-to-phase traceability

| Requirement | Milestone mulai implementasi | Catatan |
|---|---|---|
| HYB-01, HYB-19 | Phase 1A → Phase 2 | Cache/cold-start dapat dibangun Phase 1A; izin offline checkout baru pada Phase 2. |
| HYB-02, HYB-03, HYB-07, HYB-08 | Phase 2 | Kontrak server dan reconciliation harus siap sebelum offline sales. |
| HYB-04, HYB-05, HYB-06, HYB-13, HYB-20 | Phase 1A → Phase 1B → Phase 2 | Schema/outbox dasar → engine dan server ack → uji final sale. |
| HYB-09, HYB-10 | Phase 2 → Phase 3 | Mandatory shift satu register dahulu; multi-register serta close provisional penuh berikutnya. |
| HYB-11 | Phase 2 (tunai) → Phase 5 (eksternal) | QRIS/EDC tidak otomatis terverifikasi hanya karena bukti screenshot. |
| HYB-12, HYB-17 | Phase 1B → Phase 3 | Status pending/confirmed dan laporan shift bertahap. |
| HYB-14 | Phase 0 → seluruh phase; multi-branch Phase 4 | Tenant isolation adalah prasyarat keamanan, bukan pekerjaan yang boleh ditunda. |
| HYB-15 | **Phase 1A** | Acceptance utama saved order persistence. |
| HYB-16 | Phase 2 | Harga/pajak/diskon immutable snapshot, policy mismatch. |
| HYB-18 | Phase 2 → Phase 5 | Rekonsiliasi pembayaran/stok dan audit trail diperluas per modul. |

### Definition of Done khusus Phase 1A

- Database lokal dan migrasinya dapat dibuat dan dibuka kembali; menulis `saved order + outbox record` (bila operasi memiliki outbox) dilakukan atomik.
- `saved order` yang **belum** acknowledged tidak hilang setelah refresh server, provider recreation, relaunch, dan interruption yang relevan.
- `saved order` untuk akun atau toko A tidak muncul pada akun/toko B, termasuk lewat cache/provider stale state. Data lokal yang tertinggal harus tidak dapat diakses akun lain; strategi logout/clearing/encryption harus didokumentasikan.
- Operasi pending memiliki stable ID dan status; tidak ada status `synced` tanpa bukti server acknowledgement.
- Jika kontrak server belum tersedia untuk jenis operasi tertentu, status tetap pending dan gap dicatat; **jangan** menampilkan sync success palsu.
- Existing saved-order checkout online, POS/cart, stock ledger, dan auth/onboarding tidak mengalami regresi pada test yang tersedia.
- Tests yang benar-benar dijalankan tercatat; keterbatasan simulasi force-close vs uji perangkat nyata dijelaskan.
- **Out of scope Phase 1A:** offline cash checkout, klaim full bidirectional sync, QRIS gateway, full multi-register, organization/branch migration, broad refactor.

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

## 12. Catatan penggunaan bersama master prompt OpenCode

1. Simpan dokumen ini sebagai `docs/Etoong_Requirement_Hybrid_Offline_First_v1.1_2026-11-06.md`.
2. Pada master prompt OpenCode, ganti nama file requirement versi lama dengan nama file ini; **jangan menyerahkan kedua versi sebagai dua spesifikasi aktif tanpa menjelaskan prioritasnya**.
3. Master prompt mengotorisasi **Phase 0 + conditional Phase 1A**. Semua requirement Phase 1B+ adalah perencanaan, bukan instruksi implementasi saat ini.
4. Agent wajib menghasilkan `docs/PRE_IMPLEMENTATION_BASELINE.md`, `docs/HYBRID_OFFLINE_IMPLEMENTATION_PLAN.md`, dan laporan Phase 1A jika memang diimplementasikan; no silent PASS.
5. Sebelum melanjutkan milestone berikutnya, lakukan independent review dan manual UAT sesuai risiko.
