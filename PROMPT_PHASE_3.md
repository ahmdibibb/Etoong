PROMPT PHASE 3 — POS/UX POLISH, DASHBOARD, REPORTING, SETTINGS, RESPONSIVE QA & CONTROLLED P2 BACKLOG
Gunakan seluruh isi dokumen ini sebagai SATU prompt untuk coding agent.
0. Peran, input, tujuan, batas pekerjaan
Kamu adalah Senior Flutter UI/UX Engineer, POS Workflow Engineer, Supabase Integration Engineer, dan QA/Release Engineer. IMPLEMENTASIKAN Phase 3/Sprint 8–9 secara bertahap pada repository Kopras/Etoong yang sudah mempunyai hasil Phase 1 dan Phase 2. Tujuan Phase 3 adalah memperbaiki fitur parsial agar lebih profesional dan responsif di HP serta tablet, menyelesaikan masalah lintas perangkat, melakukan hardening/regression final, dan mengelola item P2 secara terkendali.

Sumber acuan wajib dibaca: repository & handoff Phase 1 dan 2, RENCANA_IMPLEMENTASI_KOPRAS.md khusus Sprint 8–9, matrix backlog, responsive & DoD, laporan_perbaikan_kopras.md khusus B01–B08, B10–B12, C05–C09, design-saya.zip sebagai visual produk, referensi_design.zip untuk pola interaksi Majoo tanpa menyalin aset, merek, atau UI pixel-perfect.

Yang harus dihasilkan: alur POS→keranjang→checkout→struk konsisten; dashboard & laporan memakai data asli; saved order bisa dipakai lintas HP/tablet bila dua perangkat pada outlet yang sama; settings terintegrasi ke profil usaha dan pajak; status printer/shift/fitur diperlihatkan secara benar; layout enam viewport lolos; regresi Phase 1–2 tetap hijau. Fitur P2 ditindaklanjuti hanya sesuai keputusan prioritas dan dependensi, tidak dengan menambah modul spekulatif.
1. Aturan yang wajib dipatuhi
1. Jangan menulis ulang auth/email verification/onboarding dari Phase 1, RBAC, ledger, pembelian, opname profesional, shift, atau transaksi atomic dari Phase 2. Bila ada regresi atau ketidaksesuaian kontrak, berikan patch kecil + tes, bukan mengganti arsitektur tanpa alasan kuat.
2. Pertahankan aturan registrasi empat field inti dan verifikasi melalui link email Supabase. Tidak ada field WA/OTP di registrasi, tidak ada OTP numerik email, dan tidak ada permintaan verifikasi telepon. Kontak usaha di profil tidak berarti OTP.
3. Semua saldo, pembayaran, pajak, diskon, stok, order shared dan role mengikuti otoritas server yang sudah ada. UI tidak boleh menghitung/memutuskan hasil finansial final sendiri secara kontradiktif.
4. Aset Majoo tidak boleh disalin; gunakan identitas Kopras/Etoong dan design-saya sebagai arah desain. Jangan membuat screenshot statis sebagai pengganti widget operasional.
5. Prioritaskan P1 / Sprint 8 dan pengujian seluruh phase. Sprint 9/P2 adalah backlog bersyarat: jangan membangun refund, marketplace, order online, promo, provider SMS/WA/email otomatis atau integrasi biaya pihak ketiga tanpa keputusan bisnis, desain API, otorisasi dan skenario tes yang jelas. Tetap dokumentasikan semuanya dan implementasikan hanya P2 yang aman, jelas, dan telah disetujui dalam handoff/konfigurasi produk.
6. Jangan membuka FeatureFlags.isRekapKasEnabled / FeatureFlags.isAbsensiEnabled tanpa audit keamanan, validasi backend, tes modul dan keputusan rilis. Jangan menampilkan tombol yang berpura-pura fungsional; aksi harus bekerja atau benar-benar ditandai unavailable.
7. Jangan mengubah migrasi historis/dropping data; perubahan data model baru menggunakan migrasi aditif, RLS, tes staging. Jangan menyimpan secrets, service_role atau PIN plaintext di aplikasi.
8. Semua layar adaptif sesuai ruang aktual, bukan asumsi ukuran perangkat. Hindari fixed 380dp cart panel atau search 320dp pada tablet portrait sempit. Jangan membuat dua implementasi bisnis terpisah untuk HP dan tablet.
9. Jangan mengklaim tes lulus tanpa menjalankan perintah, emulator/perangkat, backend atau printer yang diperlukan. Jika tidak tersedia, beri status BLOCKED/NOT RUN dan prosedur verifikasi.
10. Jangan keluar dari Phase 3 dan jangan mengubah arsitektur besar untuk mengejar tampilan mirip referensi.
2. Pra-eksekusi & gap traceability
Task P3-00 — konfirmasi handoff dan audit UI yang benar-benar ada
- Catat branch/commit terakhir, hasil Phase 1/2, migrations, endpoints, role permissions, skema shift/ledger, masalah yang belum selesai; blokir transaksi berisiko jika gerbang Phase 2 belum lulus.
- Inspeksi: lib/screens/pos/pos_screen.dart, cart_screen.dart, lib/screens/pos/widgets/cart_panel.dart, saved_orders_sheet.dart, lib/providers/cart_provider.dart, ticket_provider.dart, saved_order_provider.dart, lib/services/transaction_service.dart, lib/services/receipt/*, lib/services/receipt_service.dart, lib/screens/dashboard/*, lib/screens/reports/*, lib/services/report_pdf_service.dart, lib/screens/settings/*, lib/services/store_service.dart, lib/widgets/app_drawer.dart, app_nav_rail.dart, lib/config/app_theme.dart, lib/utils/responsive.dart, lib/config/feature_flags.dart, test/layout/*.
- Klasifikasikan setiap elemen yang sudah benar, parsial, dekoratif, terkunci, dan belum ada. Bangun task-to-file mapping sebelum patch. Jangan membuat widget duplikat jika existing dapat diperbaiki.
- Definisikan satu design system Kopras/Etoong (token warna, typography, radius, spacing, surfaces, status, icon, validation, forms, dialogs, skeleton, empty/error state). Jika design-saya dan kode saat ini berbeda warna, pilih satu arah dari mockup milik user dan konsisten, tanpa mengambil branding Majoo.
Checkpoint: keluarkan UI audit matrix, daftar file yang akan diubah, dan risiko integrasi. Lanjutkan hanya pada scope yang jelas.
3. Sprint 8 — perbaikan fitur parsial P1 secara bertahap
Task P3-01 — POS & keranjang [B01, B02]
- Rapikan alur nyata Pilih kategori → Produk → Keranjang → Ringkasan diskon/pajak → Pilih metode pembayaran → Proses → Sukses → Struk. Tidak perlu membuat POS baru.
- Pertahankan pricing server dari Phase 2. Tampilkan status qty/stok, harga, diskon, pajak, total, error, loading, item habis, keranjang kosong dan retry dengan jelas; jangan hitung total visual yang berbeda dari backend.
- Cegah double-submit di client dan server menggunakan idempotency/reconciliation Phase 2. Tangani network timeout dengan pemeriksaan status transaksi by request ID sebelum retry, bukan langsung charge dua kali.
- HP: grid adaptif dan cart halaman/bottom sheet dengan tombol bayar aman safe area. Tablet luas: katalog + cart berdampingan bila cukup lebar; tablet portrait 600dp harus fallback satu panel/two-step jika ruang tidak cukup.
Task P3-02 — saved order lintas perangkat [B12]
- Saat audit, lib/providers/saved_order_provider.dart menyimpan orders di SharedPreferences per user, sehingga tidak otomatis berbagi ke tablet/HP lain. Ubah ke penyimpanan server per outlet jika requirement shared order aktif, dengan opsi cache lokal terikat user/store/device.
- Model order memiliki id, owner, outlet, item snapshot dan/atau canonical reference, status (draft, held, resumed, converted, cancelled sesuai kontrak), version/updated_at, transaksi final, dan audit.
- Tambahkan optimistic locking/update conflict, freshness check, RLS, permission, dedup idempotent convert to sale. Order yang sudah dibayar tidak bisa dijual ulang dari perangkat lain.
- Migrasi order lokal secara aman hanya untuk akun/outlet yang cocok dan setelah validasi; tidak boleh membagikan saved order tenant A ke tenant B. Bersihkan cache saat logout/switch account; tampilkan sync conflict UI.
- Uji 2 perangkat serentak mengedit/checkout saved order sama, reconnect/offline serta data lama; jangan hanya menyimpan order ke cloud tanpa concurrency.
Task P3-03 — receipt, printer & aksi share dasar [B03, C08 terbatas]
- Pertahankan cetak PDF/thermal existing; tingkatkan status koneksi printer, printer belum dipilih, kertas/BT unavailable bila sinyal tersedia, permission, loading dan retry dengan error yang dapat dipahami.
- Cek setting format struk, preview dan hasil cetak dengan transaksi yang sama (nama toko, item, diskon, pajak, metode pembayaran, referensi, tanggal). Hindari cetak duplikat otomatis setelah timeout kecuali aksi user eksplisit.
- Bila dependensi platform sudah mendukung, gunakan share sheet standar perangkat untuk membagikan PDF/teks struk. Integrasi pengiriman langsung via akun WA/SMTP/SMS gateway tidak otomatis diimplementasikan; catat sebagai C08 P2 dengan kontrak/izin yang dibutuhkan.
- Pengaturan checker/dapur/label hanya spesifikasikan sebagai backlog jika printer/flow belum tersedia; jangan mengarang status hardware.
Task P3-04 — dashboard operasional nyata [B04, B05]
- Gunakan data asli dari backend/report providers: KPI penjualan, ringkasan tren, transaksi terakhir, stok rendah, informasi toko, dan shift yang terhubung ke model shift Phase 2. Hindari angka/placeholder seolah real.
- Layar toko baru menampilkan empty state Tambah produk pertama, grafik kosong tidak menipu. Tampilkan loading, error server dan retry.
- Semua tombol/icon seperti search/notifikasi/shift memiliki aksi relevan dengan route nyata; bila belum ada fitur, hilangkan/disable+label jujur. Jangan menambahkan pusat notifikasi palsu.
- HP KPI/grid sederhana 1–2 kolom; tablet grid 2–4 kolom dan panel konten bila lebar tersisa cukup. Perhatikan widget chart dan overflow legend/filter.
Task P3-05 — laporan & PDF [B06]
- Kembangkan laporan dasar yang sudah ada, jangan buat layanan laporan paralel. Filter tanggal, outlet (bila didukung), kasir/role, status transaksi, metode bayar dan produk sesuai izin server.
- Sinkronkan perhitungan dengan transaksi valid, void, shift, pembelian dan adjustment opname sesuai sifat laporan; jangan memasukkan void sebagai penjualan aktif, jangan menggabungkan kas fisik dengan non-tunai.
- Tampilkan ringkasan, detail, tabel/grapik adaptif, empty state, export/cetak PDF konsisten dengan filter dan data yang sama. Pada tabel lebar, gunakan scroll horizontal terarah/kolom adaptif, bukan overflow.
- Uji timezone lokal (WIB/Jakarta sesuai kebijakan aplikasi), batas tanggal inklusif/eksklusif, data 0/banyak, pengelompokan status, role karyawan, dan migrasi data lama.
Task P3-06 — settings, produk, karyawan & navigasi [B07, B08, B10, B11]
- Pengaturan profil bisnis mengambil dan menyimpan data yang dibuat oleh onboarding Phase 1; perubahan nama usaha tidak mengubah profiles.full_name.
- Rapikan setting pajak/diskon/metode pembayaran/struk/printer dengan validasi dari model server; UI tidak boleh menyimpan perhitungan pajak sendiri jika berbeda dari RPC checkout.
- Tampilkan produk yang telah diperkaya Phase 2 (SKU, barcode, satuan, harga beli bila berizin, kategori, track_stock) tanpa mengulang data model.
- Karyawan: permission UI harus mengikuti role server dari Phase 2; hanya yang diizinkan dapat melihat/edit role dan perform action; jangan membuka fitur attendance yang masih terkunci kecuali gerbangnya lulus.
- Void: UI alasan wajib, konfirmasi, status dan bukti audit; gunakan RPC yang sudah dikeraskan, bukan membuat jalur pembatalan baru; beda dengan refund.
- Navigasi drawer HP dan navigation rail tablet rapi untuk POS, Produk, Inventori/Pembelian/Opname, Laporan, Karyawan, Pengaturan; tampilkan menu sesuai permission, fitur belum siap terkunci/hidden dengan jujur. Route access server tetap wajib; hiding menu tidak cukup.
Task P3-07 — penyelarasan visual dan responsif lintas aplikasi [seluruh B dan D]
- Konsolidasikan typography, spacing, button, input, card, dialog, drawer, rail, icon dan empty states di design system existing. Prioritaskan kesesuaian design-saya.zip dengan widget fungsional, bukan copy tampilan Majoo.
- Kurangi hardcoded widths/heights. LayoutBuilder mempertimbangkan lebar yang TERSISA setelah rail, padding, cart, keyboard. Pada tablet 600dp jangan memaksakan 3 kolom plus rail/cart.
- Setiap screen terkait di Phase 1–3 wajib diuji di enam viewport, text scale 1.0/1.3/1.6, text panjang, keyboard active, scroll, modal, empty/error, layar penuh form di HP dan rotasi tablet.
- Tetapkan kebijakan orientasi konsisten dengan existing (HP portrait, tablet portrait+landscape). Jika perangkat produksi harus mendukung mode lain, catat terpisah, jangan mengubah diam-diam.
Sprint 8 acceptance: setiap fitur yang terlihat memiliki action nyata atau status unavailable yang benar; POS->struk tetap atomic, saved order lintas perangkat aman, dashboard/report/setting konsisten server, layout no overflow.
4. Sprint 9 — backlog P2 TERKENDALI [C05–C09]
Aturan keputusan: untuk setiap item P2, buat P2_DECISION_REGISTER yang berisi masalah pengguna, dependensi data/API/permission, risiko/biaya, acceptance, status APPROVED / DEFERRED / BLOCKED. Tanpa keputusan eksplisit APPROVED yang tercatat dari user/handoff, implementasikan hanya analisis/spesifikasi, bukan modul penuh. Jangan menganggap screenshot Majoo sebagai persetujuan menambah seluruh fiturnya.
Task P3-08 — C05 Refund (P2)
- Spesifikasikan lifecycle refund berbeda dari void, full/partial, otorisasi, metode pembayaran reversal, dampak shift dan stock ledger, audit, batas nilai dan idempotency. Implementasikan hanya jika disetujui dan payment integration/finance policy jelas. Jika tidak, buat backlog detail + tes acceptance, status DEFERRED.
Task P3-09 — C06 Pilihan bahasa (P2)
- Jika disetujui, gunakan Flutter localization untuk Bahasa Indonesia/Inggris secara menyeluruh, persistensi per akun/perangkat dan pengujian overflow panjang teks. Jangan sekadar menambahkan toggle yang tidak menerjemahkan layar.
Task P3-10 — C07 Pusat sinkronisasi/notifikasi (P2)
- Jika disetujui, buat status sinkronisasi berdasar job real (last sync, pending count, failed task, retry, conflict) dan notifikasi stok/shift dengan event server nyata; jangan animasi/notification palsu, jangan klaim push notification tanpa provider/credential.
Task P3-11 — C08 Share struk lanjut (P2)
- Share sheet umum dari P3-03 boleh menjadi perbaikan P1 bila sudah didukung. Integrasi otomatis WA/email/SMS butuh consent, provider credentials, keamanan data penerima, error handling, biaya, dan opt-in; jika belum disetujui, buat spesifikasi teknis dan tandai deferred. Jangan memasukkan verifikasi WhatsApp/OTP ke registrasi.
Task P3-12 — C09 Promo/online order/marketplace (P2)
- Buat discovery dan backlog berdasarkan jenis usaha, payment/logistics, stock reservation, API pihak ketiga, sinkronisasi order, otorisasi dan risiko. Tidak otomatis membangun online store, promosi, marketplace, atau checkout baru. Catat DEFERRED bila scope/API belum disetujui.
Sprint 9 acceptance: semua C05–C09 memiliki status keputusan dan task spesifikasi yang bisa dieksekusi kelak; hanya fitur APPROVED benar-benar dikodekan, diuji, dan diberi feature flag. Tidak ada penambahan integrasi spekulatif atau bocor scope.
5. Matriks responsif QA wajib untuk HP/tablet
Viewport logical dp	Target pengujian
360×800 HP kecil	Tidak ada overflow, navbar/CTA/keyboard aman, POS/cart, filter, form bisa scroll
390×844 HP umum	Touch target, checkout, dashboard, modal, empty/error, laporan
430×932 HP besar	Konten tidak terlalu melebar, alignment dan whitespace konsisten
600×960 tablet portrait kecil	Jangan memaksa 380dp cart panel + rail; layout fallback aman
800×1280 tablet portrait	KPI adaptif, pos/table/tabel berukuran cukup, wizard usable
1280×800 tablet landscape	Nav rail + katalog + cart, dashboard dua panel, tabel/laporan aman


Untuk keenam viewport: font scale 1.0, 1.3, 1.6, tema sesuai scope, keyboard aktif, landscape tablet, safe area, high text density, scroll posisi terakhir, dialog besar/kecil, 0/1/banyak data, network offline/error, permission denied. Gunakan widget/golden test plus smoke test emulator/perangkat; berikan bukti pengujian, tidak cukup menyatakan “responsive”.
6. Skenario regresi lintas Phase 1–3 (release gate)
- T01–T05 wajib tidak regresi: register tepat 4 field + email link, login -> wizard resume, bootstrap per-device, akun lama aman.
- T06–T11 wajib tidak regresi: role/RLS deny, checkout/void/ledger, pembelian parsial, opname expected-at-count dan posting delta, konflik dua perangkat & idempotensi.
- T12 shift cash vs EDC vs transfer dan tutup kasir tetap benar.
- T13 enam viewport/fonst scaling/keyboard/rotasi; audit screenshot tiap fitur kritis.
- T14 logout akun A→B tidak membocorkan cache, orders, permission dan store.
- T15 transaksi timeout/retry checkout/receiving/post opname/shift tidak menggandakan stok/uang.
- Tambahkan T16 POS: qty+diskon+pajak menghasilkan total server = UI = struk = laporan; cek promo khusus hanya jika fitur approved.
- Tambahkan T17 saved order: HP buat hold → tablet resume → transaksi final sekali → HP melihat status paid, tidak bisa jual lagi; konflik edit tertangani.
- Tambahkan T18 printer: izin BT/thermal, gagal print, print retry eksplisit, PDF preview dan share sheet berfungsi bila hardware tersedia; jika tidak, NOT RUN.
- Tambahkan T19 RBAC UI: menu tersembunyi/disabled sesuai role, tapi RPC unauthorized tetap ditolak.
- Tambahkan T20 dashboard-report parity: KPI/data laporan dan shift konsisten untuk date range, void, empty store, 2 user.
- Tambahkan T21 data/migrations: migrasi staging dengan salinan anon data existing, no destructive drift, import / app upgrade lama.
Jalankan dart format, flutter analyze, flutter test, test SQL/RLS/integration, debug Android/iOS build sesuai lingkungan, smoke test HP+tablet, dan pemeriksaan regresi printer jika tersedia. Catat bukti status hasil dan tool/environment. Jangan menambahkan dependency baru besar kecuali benar-benar diperlukan dan versi kompatibel.
7. Definition of Done & release control
Phase 3 selesai bila seluruh perbaikan P1/Sprint 8 telah diimplementasikan dan diuji, seluruh C05–C09 memiliki keputusan scope yang jelas (APPROVED/DEFERRED/BLOCKED), tidak ada UI dummy yang terlihat fungsional, tidak ada kebocoran data lintas akun, tidak ada double transaction, opname dan shift aman, dan tes responsif + regresi lulus di lingkungan yang tersedia.

Jangan klaim production-ready bila server staging/auth callback/release build/printer tidak diuji. Jangan rilis/hapus data/aktifkan integrasi berbiaya tanpa approval. Jika phase 2 belum lolos gerbang stok/uang, Phase 3 boleh menyempurnakan UI non-sensitif namun release transaksi harus BLOCKED sampai perbaikan inti lulus. DEFERRED P2 bukan kegagalan selama terdokumentasi sesuai master plan.
8. Format pengerjaan, hasil, dan handoff (WAJIB)
Urutan: P3-00 → P3-01/02/03 → P3-04/05/06 → P3-07 → P3-08..12 decision register → test & regression → release checklist. Setelah tiap blok buat ringkasan file yang berubah dan tes; jangan diam-diam memperluas scope.

Laporan akhir harus memuat:
1. Ringkasan Phase 3 dan status Sprint 8/9 (DONE/PARTIAL/BLOCKED/DEFERRED) beserta hasil fitur parsial.
2. Tabel task P3-00…P3-12 dengan gap ID B/C, status, file aktual yang berubah, dan bukti.
3. P2_DECISION_REGISTER untuk C05–C09: apa yang dibangun dan apa yang ditunda + alasan/approval.
4. Before/after UI secara deskriptif atau screenshot yang benar-benar dihasilkan, matriks 6 viewport, font scale 1.0/1.3/1.6, HP/tablet portrait & landscape sesuai policy.
5. Hasil T01–T21 dengan perintah, environment, PASS/FAIL/BLOCKED/NOT RUN, termasuk data SQL/RLS, device dan printer bila tersedia.
6. Daftar migrasi/API/feature flags yang berubah, risiko kompatibilitas, data migration saved order, status staging/production sebenarnya.
7. Daftar regresi untuk auth email, onboarding, stock ledger, pembelian, opname, tutup kasir, RLS/role, POS, struk, laporan dan settings.
8. Known issues, blocked work, keputusan yang butuh persetujuan, rekomendasi release gate, dan backlog tersisa; jangan menyatakan produksi siap tanpa bukti.
Utamakan stabilitas, traceability ke gap report, perangkat HP/tablet, dan kejujuran hasil pengujian di atas jumlah fitur.