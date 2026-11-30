# PK-09: Penjualan tunai offline

Catatan desain untuk keputusan PO setelah UAT. Targetnya penjualan tunai
yang dapat dilanjutkan saat jaringan putus dan direkonsiliasi tanpa penjualan
ganda atau uang fisik yang tidak tercatat. PRD saat ini hanya menjanjikan
Saved Order offline dan menempatkan PK-09 setelah UAT
(`docs/PRD.md:382–388,393–415`).

## 1. Kondisi sekarang

| Area | Kontrak saat ini |
|---|---|
| Drift/SQLite | `LocalSavedOrders` dan `SyncOutbox` adalah dua tabel lokal. Outbox hanya menerima `saved_order.upsert` dan `saved_order.delete`; operasi punya scope pengguna/toko, ID, hash, lease, status, dan jadwal retry. Mesin memeriksa scope sebelum kirim dan terapkan hasil, serta membedakan retry, conflict, dan blocked. Tidak ada rekaman pembayaran offline (`lib/local/app_database.dart:14–76`, `lib/services/saved_order_sync_engine.dart:30–140`). |
| Keranjang dan pembayaran | `cartProvider` dan `ticketTotalsProvider` menyiapkan item dan total; POS mengecek pengguna, produk nonaktif, register, shift, dan pembuka. `TransactionService` memanggil `create_transaction_with_items_v2` atau `convert_held_order_to_sale_v2` untuk Saved Order di server. Invoice berawalan `INV` dan key checkout disimpan sebagai state layar untuk retry sampai checkout dan cleanup lokal berhasil. Struk akhir memakai transaksi dan total dari server (`lib/screens/pos/cart_checkout_actions.dart:17–38,64–88`, `lib/screens/pos/cart_screen.dart:1092–1120,1126–1187,1195–1239`, `lib/services/transaction_service.dart:48–115`). |
| RPC checkout | Legacy `create_transaction_with_items` ditolak sejak Enforce. Wrapper `create_transaction_with_items_v2` mengikat key ke cabang, pelaku, register, dan hash payload; replay yang cocok mengembalikan receipt, mismatch ditolak. Penjualan baru memilih shift aktif **saat RPC dipanggil**; signature tidak menerima ID shift asal dari klien. Definisi terbaru `create_transaction_with_items_internal` memeriksa shift/pembuka, membaca harga dari `products`, menghitung pajak/total, lalu menulis transaksi, item, dan mutasi stok. Tidak aman memutar ulang penjualan lama sebagai checkout baru pada shift berikutnya (`supabase/migrations/20261112000100_phase3_register_enforce.sql:72–91`, `supabase/migrations/20261109000100_phase3_register_expand.sql:920–1006,1047–1069`, `supabase/migrations/20261129000000_phase2_25_register_opener_guard.sql:53–67,112–145,159–293`). |
| Void, tutup, dan ledger | Void memakai alasan dan PIN step-up, lalu `void_transaction_v2`; tutup memakai `close_cash_shift_v3` dengan bukti PIN dan laporan beku. Ledger finansial dan stok menjadi sumber angka server. Saat offline, tutup belum tersedia; Keluar Kasir dengan laci sendiri terbuka menawarkan kunci layar atau batal (`lib/screens/dashboard/widgets/transaction_detail_sheet.dart:643–655`, `lib/services/transaction_service.dart:119–130`, `lib/features/cash_shift/repositories/cash_shift_repository.dart:115–139`, `supabase/migrations/20261128000000_phase2_24_shared_register_shift.sql:595–638`, `supabase/migrations/20261113000000_phase2_08_financial_ledger.sql:576–586`, `docs/ALUR_PRODUK.md:260–270,417–434`). |
| Kunci dan sesi | K15 mengunci sesi yang dipulihkan pada perangkat bertoken. PIN sendiri memanggil `verify_my_pin`; masuk atau ganti pengguna memakai `device-login`, yang memerlukan GoTrue dan pencatatan sesi server. Saat offline, panel kunci tetap nonaktif untuk masuk; kunci otomatis karena diam ditunda. Secure storage saat ini menyimpan token perangkat, tanpa menyimpan PIN atau kata sandi (`docs/PLAN_ALUR_PRODUK.md:83`, `docs/ALUR_PRODUK.md:207–226`, `lib/features/devices/widgets/employee_pin_entry_panel.dart:182–249`, `lib/features/pin/repositories/pin_repository.dart:36–48`, `lib/features/devices/services/device_service.dart:64–93`, `lib/features/devices/services/device_storage.dart:8–27`, `docs/PK06C_DESIGN.md:118–125`). |

## 2. Rancangan minimum untuk antrean tunai

Usulan ini mengikuti target arsitektur local sale, item, pembayaran, receipt,
mutasi stok lokal, dan outbox (`docs/ARCHITECTURE.md:107–129`). Seluruh
keputusan bisnis di bagian ini masih perlu persetujuan.

| Topik | Usulan dan kondisi gagal |
|---|---|
| Simpan sebelum mengosongkan keranjang | Tulis penjualan, item, uang diterima, kembalian, bukti lokal, dan operasi outbox dalam satu transaksi SQLite. Simpan scope organisasi, cabang, perangkat, register, shift asal, dan pelaku asli. Hanya tunai. Jika simpan gagal, pertahankan keranjang dan tampilkan bahwa pembayaran belum tercatat. |
| Idempotensi | Buat ID operasi sekali dan simpan payload serta hash sebelum percobaan kirim pertama. Retry karena timeout/putus jaringan mengirim ID dan payload yang sama, termasuk setelah restart. Server menyimpan hasil dalam transaksi yang sama dengan penjualan dan menolak key sama dengan payload/scope berbeda. Gunakan checkout online yang ada sebagai acuan kontrak, dengan validasi shift asal untuk offline. Saved Order sumber hanya boleh dikonversi sekali; konflik tidak boleh menghidupkan kembali pesanan lama. |
| Stok, harga, dan pajak | Simpan snapshot yang dipakai kasir dan selisih stok lokal sebagai perkiraan, bukan ledger resmi. Saat sinkron, server periksa izin, produk aktif, harga, pajak, stok, dan shift. Jika nilai berubah atau stok kurang, tandai konflik, jangan mengubah uang yang sudah diterima atau memaksakan stok minus. PO memilih kebijakan penetapan ulang, pengembalian uang fisik, atau koreksi oleh Manajer dengan jejak audit. Jangan mengandalkan `products.updated_at` sebagai satu-satunya versi katalog; lihat drift di `docs/PLAN_ALUR_PRODUK.md:557`. |
| Laci dan shift | Mulai offline hanya dari perangkat yang sebelumnya online, pada register/shift yang terakhir diketahui terbuka untuk pembukanya. Jangan buka atau ganti laci offline. Saat sinkronisasi, cocokkan shift asal; jika ditutup perangkat lain, hentikan commit dan tampilkan konflik untuk rekonsiliasi. Gate lokal saja tidak dapat menjamin laci tetap terbuka di server. **Keputusan PO:** apakah diperlukan reservasi sementara yang diketahui server, siapa yang boleh menutup saat masa offline berlaku, dan jalur darurat jika perangkat hilang. |
| Struk dan ledger | Pertahankan ID struk sementara yang unik dan stabil per operasi dan tandai **Menunggu sinkronisasi**. Setelah commit, kaitkan dengan nomor resmi dari server; cetak ulang tidak membuat penjualan baru. Tentukan aturan penomoran termasuk bukti yang sudah diserahkan ke pembeli. Ledger serta laporan resmi hanya menerima transaksi yang berhasil committed; pisahkan estimasi kas dan stok lokal. |
| Void, tutup, dan pergantian | Untuk cakupan awal, blokir void resmi dan tutup kasir selama ada penjualan tertunda yang relevan. Tampilkan alasan dan arahkan ke sinkron/review. Jika kas sudah diterima, pembatalan lokal tetap menyimpan jejak koreksi; jangan hapus antrean. Tutup atau void tidak memakai PIN lokal sebagai bukti. PO menentukan apakah penutupan provisional diperlukan nanti; tutup final saat ini membekukan laporan (`docs/ARCHITECTURE.md:80–88`, `docs/ALUR_PRODUK.md:427–434`). |
| Kuota dan gagal permanen | Batasi jumlah/ukuran dan usia antrean dengan nilai yang ditetapkan PO setelah pengukuran perangkat. Jika hampir penuh beri peringatan; jika penuh, tahan transaksi baru sebelum menerima pembayaran. Jangan membuang penjualan yang sudah tersimpan. Retry hanya kegagalan sementara, lalu tandai blocked/conflict dengan alasan, scope, dan audit. Untuk akses dicabut, shift ditutup, atau payload rusak, Manajer mengikuti prosedur rekonsiliasi yang mempertahankan pelaku asal; jangan kirim penjualan atas identitas pengganti. |

## 3. Uang dan waktu server

Aturan 8 menetapkan uang dihitung server dan tanggal bisnis memakai waktu
server Asia/Jakarta (`docs/PLAN_ALUR_PRODUK.md:46`). Klien saat ini membuat
nomor invoice dari jam perangkat dan mengirim total keranjang. Server
menyimpan nomor itu, lalu nilai transaksi yang disimpan berasal dari
perhitungannya sendiri
(`lib/screens/pos/cart_screen.dart:1129–1155`,
`supabase/migrations/20261129000000_phase2_25_register_opener_guard.sql:182–249`).

- **Tanpa pengecualian:** offline menyimpan pesanan dan menunggu online untuk
  mengutip total, menerima pembayaran, dan menerbitkan struk final. Ini
  mempertahankan aturan 8, tetapi tidak memenuhi kebutuhan menjual tunai
  saat putus jaringan.
- **Pengecualian provisional terbatas:** PO mengizinkan klien menampilkan
  total dan kembalian sementara dari snapshot yang disetujui, dengan batas
  usia dan scope. Server tetap menghitung final dan menolak konflik;
  selisih harus direkonsiliasi secara eksplisit. Simpan waktu observasi
  klien terpisah dari waktu commit/server. Waktu perangkat tidak menentukan
  hari buku, `is_stale`, izin shift, atau periode laporan. Jika offline lewat
  tengah malam Jakarta, PO memilih apakah penjualan resmi dibukukan pada
  hari commit atau hari asal yang divalidasi server; jangan memindah tanggal
  secara diam-diam. Bila memilih hari asal, definisikan juga perlakuan shift
  yang sudah ditutup.

## 4. Verifikasi PIN lokal

Usulan untuk cakupan B/C, bukan kemampuan saat ini. Daftarkan saat terbaru
online dan terverifikasi: otorisasi offline terbatas untuk pengguna,
perangkat, cabang, peran, dan masa berlaku. Simpan verifier lokal yang
diturunkan dengan salt unik dan KDF tahan brute force, dengan material
pengikat perangkat di penyimpanan aman; jangan menyimpan PIN mentah,
hash server, atau token Auth orang lain. PIN enam digit tetap berentropi
rendah jika perangkat/verifier disalin. Identitas lokal tidak menerbitkan JWT
dan tidak menggantikan step-up server.

- Simpan hitungan gagal dan lockout per pengguna/perangkat secara persisten.
  Peraturan online saat ini adalah lima percobaan dan kunci 15 menit
  (`docs/ALUR_PRODUK.md:223–226`). Batas offline dan mekanisme waktu perlu
  diputuskan. Restart/jam mundur tidak boleh reset penghitung; jika umur
  otorisasi atau status lockout tak bisa dipercaya, wajib online.
- Pencabutan perangkat, perubahan peran, reset PIN, dan deaktivasi tidak
  langsung terlihat ketika jaringan mati. Batasi masa berlaku; pada
  reconnect periksa ulang, hapus verifier/scope yang dicabut, dan tahan
  operasi yang belum sah. Jangan memindahkan verifier lewat cadangan
  perangkat. C membuka lebih banyak verifier lokal dan menambah risiko
  salah pelaku serta pergantian akun di laci orang lain.
- **K15:** pertahankan layar terkunci pada cold start. B atau C perlu
  pengecualian eksplisit agar sesi perangkat yang dipulihkan bisa dibuka
  offline; A tetap menunggu online setelah terkunci.
- **D19:** PIN bawaan diketahui umum; usulan B/C adalah tidak menerbitkan
  otorisasi offline sampai PIN diganti secara online. Pengingat **Ganti**
  dan **Nanti** tetap diuji untuk alur online. Penanda D19c untuk void,
  tutup, tutup paksa, dan reset tetap berasal dari bukti server; verifier
  offline tidak dapat menandai sendiri aksi resmi
  (`docs/PLAN_ALUR_PRODUK.md:79,83,199,578`,
  `docs/QUALITY.md:1970–1979`).

## 5. Opsi cakupan

Perkiraan berikut untuk memilih cakupan setelah UAT, tanpa penambahan paket
ke plan. Rekomendasi: mulai dari A jika PO menerima batas setelah sesi
terkunci dan kebijakan pembayaran provisional. Ambil B jika pemulihan
sesudah aplikasi tertutup merupakan syarat utama. C butuh pembuktian perilaku
perangkat dan laci yang lebih luas.

| Opsi | Paket perkiraan | Risiko dan implikasi uji |
|---|---|---|
| A: antrean tunai, tanpa buka kunci offline | PK-09a server, PK-09b antrean klien, UAT (2 paket + UAT). | Migration forward-only untuk kontrak sinkron/idempotensi/shift; migration Drift untuk antrean. K15 tetap dapat menghentikan penjualan setelah aplikasi terkunci. Uji PGlite konflik harga/stok, shift tutup di perangkat lain, jam Jakarta, dan transaksi atomik; Flutter uji restart, timeout setelah commit, antrean penuh, dan struk sementara. |
| B: A + buka kunci pengguna sendiri | Tambah PK-09c PIN offline (3 paket + UAT). | Perlu persetujuan pengecualian K15 dan rancangan penyimpanan aman; kebutuhan migration server tergantung kontrak pendaftaran/pencabutan. Uji PIN bawaan, percobaan berulang, reboot, jam mundur, expiry, serta perangkat dicabut. Layout layar kunci, status offline, dan pesan gagal diuji. |
| C: B + ganti pengguna offline | Pisahkan pergantian offline dari PK-09c bila kontraknya tidak muat (3–4 paket + UAT). | Perlu scope otorisasi per orang, transisi akun tanpa JWT baru, dan aturan kepemilikan laci. Uji nama, keranjang, antrean, pencabutan, dan audit pelaku lintas akun. Tidak meniadakan larangan memakai laci pembuka lain (`docs/ALUR_PRODUK.md:417–425`). |

Di semua opsi, uji layar pembayaran, antrean, konflik, struk, dan penguncian
yang berubah pada HP dan tablet di matriks layout yang diwajibkan repo.
UAT mencakup putus jaringan ketika menekan bayar, cold start, pengiriman
ulang, lintas hari, dan pemulihan setelah antrean selesai. Gunakan gate lokal
dan orientasi produk yang berlaku (`docs/PLAN_ALUR_PRODUK.md:37–50,485–490`,
`docs/QUALITY.md:1942–1947,1970–1984`).

## 6. Pertanyaan untuk PO

**Keputusan PO**

1. P1: cakupan A, B, atau C, dan apakah restart tanpa jaringan harus didukung sejak rilis pertama?
2. P2: apakah kas boleh diterima dengan total dan struk sementara? Bagaimana nomor resmi dan koreksi selisih disampaikan?
3. P3: hari buku mana yang berlaku saat lewat tengah malam Jakarta, dan bagaimana menangani shift yang sudah ditutup?
4. P4: siapa yang menyelesaikan konflik stok/harga atau pembayaran yang tidak bisa disinkronkan, dan kapan boleh menutup laci dari perangkat lain?
5. P5: batas durasi offline, kapasitas antrean, dan retensi bukti lokal; jika B/C dipilih, syarat PIN, masa berlaku, lockout, dan pengecualian K15/D19.
6. P6: perangkat dan printer acuan serta kriteria UAT untuk lanjut atau berhenti.

**Belum diketahui**

1. PU1: volume penjualan, durasi gangguan, dan kapasitas penyimpanan perangkat nyata.
2. PU2: batas keamanan penyimpanan dan penguncian offline pada perangkat target setelah reboot, perubahan waktu, atau perangkat hilang.
3. PU3: ketentuan nomor struk/hari buku per klien dan frekuensi konflik lintas perangkat.
4. PU4: jumlah migration dan paket final sampai cakupan dan kontrak sinkron dipilih.
