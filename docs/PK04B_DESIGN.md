# PK-04b — Rancangan Fase A0

Gate rute, menu, dan tombol Flutter sesuai matriks izin.

Status: **disetujui PO dan selesai diimplementasikan (Fase A) pada 2026-11-17**.
Dokumen ini hanya membahas Flutter. Tidak ada migration, perubahan server, akses
hosted, commit, atau push Git. PO menetapkan Rekap Kas dalam **dua mode pada
rute yang sama**, berdasarkan izin efektif. Bukti gate lokal ada di §16 dan di
`docs/QUALITY.md`.

Rujukan utama:

- `docs/PRODUCT_BLUEPRINT.md` §3.4, `D-08`, `D-09`, `D-13`, `P-15`, `P-22`,
  dan Lampiran B;
- `docs/PK04A_DESIGN.md` §4, §5, §6, dan §7;
- `lib/config/app_router.dart`, `permissions.dart`, drawer, rail, provider RBAC,
  cabang, akses, settings, register, POS, produk, opname, pembelian, absensi,
  shift, laporan, dan Rekap Kas.

## 0. Ringkasan keputusan rancangan

| ID | Keputusan | Status |
|---|---|---|
| `PK04B-D01` | Satu katalog tujuan navigasi dipakai drawer dan rail. | selesai |
| `PK04B-D02` | Satu tabel kebijakan rute memakai pencocokan segmen, bukan `startsWith`. | selesai |
| `PK04B-D03` | Akses belum dimuat atau gagal dimuat selalu ditolak dahulu. | selesai |
| `PK04B-D04` | `/rekap-kas` memakai dua mode: layar penuh untuk `reports.view`, layar ringkas hari ini untuk `expenses.record` tanpa `reports.view`. | selesai |
| `PK04B-D05` | Settings menyembunyikan bagian tanpa hak; register Manajer menjadi pengecualian read-only. | selesai |
| `PK04B-D06` | Menu Cabang tampil hanya bila dapat mengelola atau memiliki lebih dari satu cabang. | selesai |
| `PK04B-D07` | Izin disegarkan saat login/auth berubah, cabang berganti, aplikasi kembali aktif, dan berkala saat foreground. | selesai |

Prinsipnya tetap: UI mengurangi jalan buntu, tetapi server adalah penentu akhir.
Tidak ada tombol yang sengaja ditampilkan bila hasil yang diketahui pasti adalah
penolakan server.

## 1. Model kebijakan akses Flutter

### 1.1 Bentuk aturan

Kebijakan rute dan tujuan navigasi memakai predikat berikut:

- `anyOf`: cukup memiliki satu izin;
- `allOf`: wajib memiliki seluruh izin;
- `featureFlag`: fitur tetap tampak terkunci bila pengguna secara izin berhak,
  tetapi flag dimatikan;
- `branchPredicate`: khusus Cabang, memakai daftar cabang yang diizinkan server;
- tanpa izin: tersedia bagi semua akun siap pakai.

`Perm.rolePermissions` hanya dipakai sebagai fixture/test matriks. Keputusan UI
saat runtime selalu memakai `StoreAccess` hasil server.

Loading dan error:

1. `storeAccessProvider.loading`: semua rute terlindungi masuk
   `/permission-loading?continue=...`; tombol dan menu berizin tidak aktif atau
   belum ditampilkan.
2. `storeAccessProvider.error`: masuk layar kegagalan izin dengan tombol
   **Coba lagi**, bukan membuka tujuan dan bukan memakai cache lama.
3. Izin selesai dimuat tetapi tidak cukup: kembali ke Dashboard dengan pesan
   singkat bahwa akses berubah/tidak tersedia.
4. Kebijakan Cabang mengikuti aturan yang sama terhadap `branchesProvider`.

### 1.2 Inventaris seluruh rute operasional

Legenda peran: `O` Owner, `M` Manajer, `K` Kasir, `G` Gudang, `S` Staf.
Kolom peran adalah hasil `Perm.rolePermissions`; Cabang memakai kondisi data
cabang. Semua rute auth/onboarding tetap memakai `appAccessProvider` dan tidak
diubah oleh PK-04b.

| Rute | Aturan target | Peran akhir | Kondisi sekarang | Perubahan Fase A |
|---|---|---|---|---|
| `/dashboard` | akun `ready` | O M K G S | tanpa izin | tetap; pintasan digate (§5) |
| `/pos` | `anyOf(pos.sell)` | O M K | tanpa guard | tambah guard |
| `/cart` | `anyOf(pos.sell)` | O M K | tanpa guard | tambah guard |
| `/products` | katalog, tanpa izin tambahan | O M K G S | tanpa guard | tetap read-only bagi non-pengelola |
| `/products/create` | `anyOf(products.manage)` | O M G | tanpa guard | tambah guard |
| `/products/edit/:id` | `anyOf(products.manage)` | O M G | tanpa guard | tambah guard; harga punya gate tambahan |
| `/all-transactions` | `anyOf(reports.view, pos.sell)` | O M K | tanpa guard; filter Kasir sudah dibatasi | tambah guard; K tetap miliknya hari ini |
| `/rekap-kas` | flag + `anyOf(reports.view, expenses.record)`; mode dipilih dari izin | O M K | flag saja; seluruh layar bergantung pada `dailySummaryProvider` yang memerlukan `reports.view` | layar penuh O/M; layar ringkas K memakai `getExpensesByDate` |
| `/rekap-kas/tambah` | flag + `anyOf(expenses.record)` | O M K | flag induk saja | tambah guard; menjadi aksi utama mode ringkas |
| `/rekap-kas/riwayat` | flag + `anyOf(reports.view)` | O M | flag induk saja | tambah guard |
| `/rekap-kas/kategori` | flag + `anyOf(expenses.manage)` | O M | flag induk saja | tambah guard |
| `/absensi` | flag + `anyOf(attendance.view)` | O M K G S | root `attendance.view` | pertahankan dengan pencocokan tepat |
| `/absensi/rekap` | flag + `anyOf(attendance.report)` | O M | hanya tombol digate; URL manual lolos | tambah guard |
| `/absensi/karyawan` | flag + `anyOf(staff.manage, attendance.manage)` | O M | hanya tombol `attendance.manage` | tambah guard; aksi dibedakan §6.2 |
| `/stock-opname` | `anyOf(opname.count)` | O M G S | tanpa guard; rail saja digate | tambah guard |
| `/stock-opname/:id` | `anyOf(opname.count)` | O M G S | tanpa guard | tambah guard |
| `/stock-opname/:id/review` | `anyOf(opname.review)` | O M G | tanpa guard | tambah guard; approve/post tetap gate tombol |
| `/purchasing` | `anyOf(purchasing.manage, purchasing.receive)` | O M G | sudah any-of | pertahankan, pindah ke tabel kebijakan |
| `/purchasing/create` | `anyOf(purchasing.manage)` | O M G | guard induk terlalu lebar | aturan khusus |
| `/purchasing/:id/edit` | `anyOf(purchasing.manage)` | O M G | guard induk terlalu lebar | aturan khusus |
| `/purchasing/:id` | `anyOf(purchasing.manage, purchasing.receive)` | O M G | sudah any-of | pertahankan |
| `/inventory` | `anyOf(inventory.view)` | O M K G S | sudah ada | pertahankan |
| `/cash-shift` | `anyOf(shift.open, shift.close, shift.manage, shift.cash_movement)` | O M K | hanya `shift.open` | nyatakan kemampuan layar; tombol tetap granular |
| `/access` | `anyOf(staff.manage)` | O M | sudah ada | pertahankan, perbaiki batas target D-08 |
| `/branches` | `canManage || authorizedBranches.length > 1` | dinamis; O selalu, M/G/S bila multi-cabang, K tidak menurut aturan server | tanpa guard | tambah guard berbasis cabang |
| `/reports` | `anyOf(reports.view)` | O M | tanpa guard | tambah guard |
| `/settings` | akun `ready`; isi per bagian | O M K G S | terbuka, hampir semua bagian tampil | tetap; filter bagian §9 |
| `/settings/tax` | `anyOf(store.tax)` | O | tanpa guard | tambah guard |
| `/settings/receipt` | `anyOf(pos.sell)` sebagai kelompok perangkat O/M/K | O M K | tanpa guard | tambah guard; pengaturan lokal perangkat |
| `/settings/registers` | `anyOf(shift.manage)` untuk melihat | O M | sudah ada | pertahankan; mutasi `store.settings` |

Catatan:

- Tidak ada rute di atas yang memerlukan `allOf`. `allOf` tetap didukung agar
  kebijakan tombol seperti aksi gabungan tidak perlu ditulis ad hoc.
- `products.price.edit` bukan guard rute edit produk, karena Gudang berhak
  mengubah atribut produk dan mengisi harga pada saat pembuatan.
- Cetak ulang struk tidak punya izin terpisah. Akses mengikuti transaksi yang
  dapat dibaca: `reports.view`, atau transaksi Kasir sendiri pada hari ini.
- `/settings/receipt` memakai `pos.sell` karena matriks perangkat tepat
  Owner/Manajer/Kasir dan belum ada izin perangkat tersendiri.

### 1.3 Inventaris menu dan tombol berizin

| Area / kontrol | Aturan target | Sekarang | Perubahan |
|---|---|---|---|
| Drawer/rail: POS | `pos.sell` | tampil semua | katalog bersama menyaring |
| Drawer/rail: Produk | semua peran | tampil semua | tetap |
| Drawer/rail: Opname | `opname.count` | drawer semua; rail digate | konsisten |
| Drawer/rail: Pembelian | `anyOf(purchasing.manage, purchasing.receive)` | drawer/rail hanya `manage` | pakai any-of |
| Drawer/rail: Mutasi | `inventory.view` | konsisten | tetap |
| Drawer/rail: Shift | kemampuan shift any-of | hanya `shift.open` | pakai kebijakan layar |
| Drawer/rail: Rekap Kas | flag + `reports.view` atau `expenses.record` | tampil semua, hanya flag | sesuai keputusan D04 |
| Drawer/rail: Absensi | flag + `attendance.view` | tampil semua, hanya flag | tambah izin, tetap tampil terkunci bila flag mati |
| Drawer/rail: Laporan | `reports.view` | tampil semua | sembunyikan tanpa izin |
| Drawer/rail: Settings | semua peran | tampil semua | tetap; isi disaring |
| Drawer/rail: Cabang | `canManage || branches.length > 1` | tampil semua | dinamis dan fail-closed |
| Drawer/rail: Kelola Akses | `staff.manage` | hanya drawer | hadir pada keduanya |
| Drawer/rail: Riwayat Transaksi | `reports.view || pos.sell` | drawer untuk semua; rail tidak ada | hadir pada keduanya bagi O/M/K |
| Drawer/rail: Keluar Akun | semua peran | drawer/settings; rail tidak ada | footer tetap pada keduanya |
| Dashboard: pintasan POS | `pos.sell` | semua | per peran |
| Dashboard: pintasan Produk | katalog bagi semua | semua | tetap |
| Dashboard: pintasan Shift | kemampuan shift any-of | semua | per peran |
| Dashboard: pintasan Riwayat | `reports.view || pos.sell` | semua | per peran |
| Dashboard kosong: Tambah produk | `products.manage` | semua | hanya O/M/G; lainnya melihat empty state tanpa CTA |
| POS/Cart: buka layar dan bayar | `pos.sell` | route bebas; server menolak saat checkout | route + aksi digate |
| Cart: diskon nominal | `pos.discount` | semua | sembunyikan/disable tanpa izin dan nolkan state lama |
| Cart: Bebas Pajak + alasan | `pos.discount` | semua | sembunyikan/disable tanpa izin dan nolkan state lama |
| Detail transaksi: Batalkan | `pos.void` + PIN | semua transaksi aktif | hanya O/M |
| Detail transaksi: Cetak Ulang | transaksi terlihat menurut baris matriks #6/#7 | semua transaksi yang termuat | tetap; rute membatasi O/M/K dan server membatasi baris K |
| Produk: tombol tambah/header/empty | `products.manage` | semua | hanya O/M/G |
| Produk: buka form edit dan Simpan | `products.manage` | semua | hanya O/M/G |
| Produk edit: Harga Jual | `products.price.edit` | dapat diubah O/M/G | editable O/M; read-only G dengan alasan |
| Produk buat: Harga Jual | `products.manage` | dapat diisi O/M/G | tetap editable O/M/G sesuai keputusan PO |
| Produk edit: koreksi stok | `inventory.adjust` | sudah digate | tetap |
| Produk edit: Hapus | target Owner/Manajer | semua editor O/M/G | sembunyikan dari G; celah server dicatat §14 |
| Pembelian: Faktur Baru, pemasok tambah/edit, ubah/batal faktur, balik penerimaan | `purchasing.manage` | sebagian sudah digate | pertahankan dan lengkapi test |
| Pembelian: Terima Barang | `purchasing.receive` | sudah digate | tetap |
| Inventory: koreksi stok FAB | `inventory.adjust` | sudah digate | tetap |
| Opname: Sesi Baru, Mulai, Simpan hitungan | `opname.count` | Sesi Baru dan Simpan belum digate | gate seluruh aksi hitung |
| Opname: Review/Ajukan/minta hitung ulang/batalkan | `opname.review` | sebagian digate | konsisten |
| Opname: Setujui/Tolak | `opname.approve` | sudah digate | tetap |
| Opname: Posting | `opname.post` | sudah digate | tetap |
| Opname: pengecualian selisih | `opname.exception` | sudah digate di alur | tetap |
| Shift: Buka | `shift.open` | sudah digate | tetap |
| Shift: Tutup sendiri | `shift.close` + PIN | sudah digate | tetap |
| Shift: kas masuk/keluar | `shift.cash_movement` | sudah digate | tetap |
| Shift: Tutup paksa shift orang lain | `shift.manage` + PIN + alasan | alur mengenali forced close tetapi pintu perlu test eksplisit | gate dan test O/M saja |
| Shift: laporan tutup sendiri/semua | data server; K milik sendiri, O/M semua | server menyaring | tombol hanya pada baris yang terbaca |
| Rekap: Catat Pengeluaran | `expenses.record` | semua | hanya O/M/K; hari ini dan shift terbuka |
| Rekap: Hapus/swipe pengeluaran | `expenses.manage` | semua selama hari tidak terkunci | hanya O/M; termasuk meniadakan `Dismissible` |
| Rekap: Kelola/Buat/Hapus Kategori | `expenses.manage` | semua | hanya O/M |
| Rekap: Riwayat/tanggal lampau/ringkasan | `reports.view` | semua | hanya O/M |
| Absensi: clock in/out | `attendance.clock` | dicek ketika kartu ditekan | tetap; tombol/kartu tidak menawarkan aksi bila tak berhak |
| Absensi: Rekap Harian | `attendance.report` | sudah digate tombol | tambah guard rute |
| Absensi: Kelola Karyawan | `staff.manage || attendance.manage` | tombol hanya `attendance.manage` | tampil O/M; aksi granular §6.2 |
| Absensi empty state: Tambah Karyawan | `staff.manage` | tampil tanpa gate | gate |
| Kelola Akses: Tambah anggota/ubah role/nonaktifkan | `staff.manage` + batas target D-08 | Manager dapat memilih/menyentuh target terlarang | perbaiki §6.1 |
| Settings: Profil toko/jenis/metode transaksi/pengiriman | `store.settings` | semua | Owner saja |
| Settings: Pajak | `store.tax` | semua | Owner saja |
| Settings: metode bayar/info bank | Owner; direpresentasikan `store.settings` | semua, lokal | Owner saja |
| Settings: Format Struk/Printer | kelompok perangkat O/M/K (`pos.sell`) | semua | hanya O/M/K |
| Settings: Register, lihat | `shift.manage` | tile terkunci tetap tampil semua | tile hanya O/M |
| Register: tambah/ubah/aktif/nonaktif | `store.settings` | cek role Owner di layar dan provider | ganti ke izin |
| Settings: Hak Akses | `staff.manage` | tile terkunci tampil semua | hanya O/M |
| Settings: akun, PIN sendiri, keluar | semua peran | semua | tetap |
| Cabang: Tambah/Ubah | `branch.canManage` | sudah dibatasi | tetap |
| Cabang: Gunakan cabang | memiliki cabang itu dan jumlah akses > 1 | sudah tidak memakai `canManage` | tetap; P-22 sebagian usang |
| Laporan: buka, filter, PDF, Excel | `reports.view` | route/menu bebas | route/menu O/M |

Pesan hard-coded “Hanya Pemilik atau Manajer...” pada Rekap Kas dan kategori
diganti pesan berbasis kemampuan, misalnya “Anda tidak memiliki izin mengelola
pengeluaran.” Label peran boleh dipakai sebagai penjelasan, bukan sebagai
keputusan otorisasi.

## 2. Satu sumber kebenaran navigasi

### 2.1 Katalog

Diusulkan `lib/config/app_navigation.dart` dengan model data immutable:

```dart
class AppDestination {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String route;
  final List<String> anyOf;
  final List<String> allOf;
  final AppFeatureFlag? featureFlag;
  final AppDestinationGroup group;
  final bool Function(NavigationContext context)? extraPredicate;
}
```

Drawer dan rail hanya merender hasil fungsi murni
`visibleDestinations(access, branches, flags)`. Keduanya tidak lagi menyimpan
daftar atau pemeriksaan izin sendiri. Pencocokan item aktif memakai matcher
segmen yang sama dengan router.

Urutan akhir:

1. utama: Beranda, Kasir, Produk, Pembelian, Opname, Mutasi, Shift, Rekap Kas,
   Absensi, Laporan;
2. pengelolaan: Pengaturan, Cabang, Kelola Akses;
3. cepat: Riwayat Transaksi;
4. footer tetap: Keluar Akun.

Rekap Kas dan Absensi tetap dirender dengan status **Terkunci** ketika flag
fiturnya mati, tetapi hanya untuk peran yang secara izin memang berhak melihat
destinasi itu. Klik tidak menavigasi.

Rail tablet memakai katalog dan urutan yang sama. Label boleh dipendekkan hanya
oleh properti presentasi katalog, bukan dengan daftar kedua. **Kelola Akses** dan
**Riwayat Transaksi** masuk area scroll rail; **Keluar Akun** berada di footer
rail bersama profil. Tidak dibuat layar Karyawan baru: `/access` tetap “Kelola
Akses” sampai PK-06b menggantikannya.

### 2.2 Daftar akhir per peran

`Cabang*` berarti hanya bila `canManage` atau akses ke lebih dari satu cabang.

| Peran | Destinasi drawer dan rail, urut |
|---|---|
| Owner | Beranda, Kasir, Produk, Pembelian, Opname, Mutasi, Shift, Rekap Kas, Absensi, Laporan, Pengaturan, Cabang, Kelola Akses, Riwayat Transaksi, Keluar Akun |
| Manajer | Beranda, Kasir, Produk, Pembelian, Opname, Mutasi, Shift, Rekap Kas, Absensi, Laporan, Pengaturan, Cabang*, Kelola Akses, Riwayat Transaksi, Keluar Akun |
| Kasir | Beranda, Kasir, Produk, Mutasi, Shift, Rekap Kas, Absensi, Pengaturan, Riwayat Transaksi, Keluar Akun |
| Gudang | Beranda, Produk, Pembelian, Opname, Mutasi, Absensi, Pengaturan, Cabang*, Keluar Akun |
| Staf | Beranda, Produk, Opname, Mutasi, Absensi, Pengaturan, Cabang*, Keluar Akun |

## 3. Pencocokan rute berbasis segmen

`startsWith` diganti matcher URI yang:

1. memakai `Uri.parse(location).path`, sehingga query tidak ikut dibandingkan;
2. memecah path menjadi segmen non-kosong;
3. mencocokkan segmen literal secara tepat dan `:parameter` sebagai satu
   wildcard;
4. memilih pola paling spesifik lebih dulu;
5. membolehkan turunan hanya bila aturan menyatakannya.

Contoh:

- `/access` cocok `/access`, tetapi tidak `/access-error` atau `/access-old`;
- `/products/edit/abc` cocok `/products/edit/:id`;
- `/stock-opname/abc/review` memilih aturan review, bukan detail;
- `/settings/registers?from=settings` tetap cocok register;
- slash akhir dinormalisasi.

Test matcher meliputi sibling-prefix (`/access-error`, `/absensi-old`,
`/purchasing-old`), parameter kosong, query, slash akhir, dan prioritas pola
anak.

## 4. Keputusan PO: dua mode Rekap Kas

Layar sekarang membungkus seluruh isi dengan `dailySummaryProvider`, yang
memanggil `get_financial_day_summary`. RPC itu mewajibkan `reports.view`.
Karena Kasir hanya mempunyai `expenses.record`, memakai layar penuh untuk Kasir
akan menghasilkan `42501` sebelum daftar pengeluaran dapat dirender.

Rute `/rekap-kas` karena itu memilih mode dari izin efektif:

### Mode penuh

Syarat: `reports.view`.

- Tetap memakai `dailySummaryProvider`.
- Menampilkan total penjualan, kartu ringkasan toko, sumber agregat, pemilih
  tanggal, Riwayat, dan daftar pengeluaran toko.
- Kelola Kategori dan Hapus pengeluaran tetap memerlukan `expenses.manage`.
- Catat Pengeluaran tetap memerlukan `expenses.record`.

Mode ini dipakai Owner dan Manajer menurut matriks saat ini.

### Mode ringkas

Syarat: tidak mempunyai `reports.view`, tetapi mempunyai `expenses.record`.

- Tidak membaca `dailySummaryProvider`.
- Memuat pengeluaran hari ini melalui
  `RekapKasRepository.getExpensesByDate(DateRange.nowJakarta())`.
- Policy `daily_expenses` membatasi hasil ke `created_by = auth.uid()` bagi
  Kasir.
- Menampilkan judul “Pengeluaran Saya Hari Ini”, tombol Catat Pengeluaran, dan
  daftar pengeluaran milik pengguna pada hari ini.
- Tidak menampilkan total penjualan, kartu ringkasan toko, sumber agregat,
  pemilih tanggal, Riwayat, Kelola Kategori, atau Hapus.
- Error `42501` palsu dari `dailySummaryProvider` tidak boleh memengaruhi mode
  ringkas karena provider itu tidak diamati.

Kasir tetap wajib mempunyai shift terbuka untuk mencatat, sesuai server.
Tidak ada migration atau perubahan server.

## 5. Pintasan Dashboard per peran

Katalog pintasan memakai aturan izin yang sama, bukan daftar hard-coded empat
item.

| Peran | Pintasan |
|---|---|
| Owner | Kasir POS, Katalog, Shift Kasir, Riwayat |
| Manajer | Kasir POS, Katalog, Shift Kasir, Riwayat |
| Kasir | Kasir POS, Katalog, Shift Kasir, Riwayat milik sendiri hari ini |
| Gudang | Katalog, Pembelian, Stok Opname, Mutasi Stok |
| Staf | Katalog, Stok Opname, Mutasi Stok, Absensi |

Empty state produk:

- O/M/G: tombol **Tambah produk** menuju `/products/create`;
- K/S: katalog kosong tetap dijelaskan, tetapi tanpa CTA tambah produk;
- saat izin loading/error, CTA tidak muncul.

PK-04b tidak merancang ulang metrik Dashboard. Ketidaksesuaian isi Dashboard per
role dicatat di §14.

## 6. Tim, Kelola Akses, dan karyawan

### 6.1 Kelola Akses dan D-08

| Aktor | Role yang ditawarkan | Baris yang dapat diedit |
|---|---|---|
| Owner | Manajer, Kasir, Gudang, Staf | semua anggota aktif selain Owner/diri sendiri sesuai kontrak server |
| Manajer | Kasir, Gudang, Staf | hanya target Kasir, Gudang, Staf aktif; bukan diri sendiri |

Baris Owner, Manajer, diri sendiri, dan anggota nonaktif tetap terlihat tetapi
tanpa menu aksi. Tampilkan alasan kontekstual, misalnya:

- “Hanya Pemilik yang dapat mengubah Manajer.”
- “Akun Pemilik tidak dapat diubah dari layar ini.”
- “Anda tidak dapat mengubah akses sendiri.”
- “Akses anggota ini sudah nonaktif.”

Dialog tambah/edit Manajer tidak pernah menawarkan Owner. Bila server tetap
menjawab `42501` karena data berubah di antara render dan simpan:

1. tampilkan pesan server yang dipetakan menjadi pesan akses singkat;
2. jangan menutup dialog bila input masih dapat diperbaiki;
3. refresh `storeMembersProvider` dan `storeAccessProvider`;
4. router mengalihkan bila hak pelaku sendiri ternyata sudah berubah.

### 6.2 `manage_employees_screen`

Tidak membuat layar Karyawan baru PK-06b. Layar lama hanya diselaraskan dengan
kontrak PK-04a §7.3:

| Aksi | Izin |
|---|---|
| buka daftar pengelolaan | `staff.manage || attendance.manage` |
| tambah karyawan (`create_employee`) | `staff.manage` |
| set PIN karyawan legacy (`set_employee_pin`) | `staff.manage` |
| atur cabang (`assign_employee_branch`) | `staff.manage` |
| ubah nama/status absensi | `attendance.manage` |
| reset PIN akun terkait (`reset_user_pin`, bila jalur ini dipakai) | `attendance.manage` + batas target D-08 |

FAB dan empty-state CTA memakai `staff.manage`, bukan
`attendance.manage`. Sheet edit hanya merender aksi yang izinnya ada. Owner dan
Manajer saat ini mempunyai kedua izin, tetapi pemisahan tetap ditulis agar UI
tidak bergantung pada kebetulan matriks hari ini.

## 7. Produk

1. `/products` tetap katalog bagi semua peran.
2. Tambah, buka form edit, dan Simpan membutuhkan `products.manage`.
3. Pada produk baru, harga jual tetap dapat diisi O/M/G.
4. Pada produk yang sudah ada:
   - O/M (`products.price.edit`): field harga editable;
   - G: field read-only dengan teks “Perubahan harga jual memerlukan izin
     khusus. Anda tetap dapat mengubah data produk lainnya.”
5. Payload update dibangun dari diff. Bila harga tidak berubah, kunci `price`
   tidak dikirim. Ini mencegah trigger server menganggap update biasa sebagai
   upaya perubahan harga.
6. Koreksi stok tetap membutuhkan `inventory.adjust`.
7. Tombol Hapus disembunyikan dari Gudang. Karena tidak ada izin
   `products.delete`, Flutter memakai batas role O/M untuk mencerminkan matriks;
   celah server dicatat, bukan diperbaiki di paket ini.

## 8. POS dan riwayat transaksi

- `/pos` dan `/cart`: `pos.sell`.
- Diskon dan Bebas Pajak: hanya `pos.discount`. Bila izin hilang saat keranjang
  terbuka, provider diskon direset ke nol/tidak bebas pajak sebelum checkout.
- Batalkan transaksi: hanya `pos.void`; alasan dan PIN tetap wajib.
- Cetak ulang:
  - O/M dapat mencetak transaksi yang dapat dibaca;
  - K hanya transaksi miliknya pada hari ini;
  - G/S tidak dapat membuka riwayat.
- Filter tanggal tetap tersembunyi dari Kasir. Pesan “Anda hanya melihat
  transaksi Anda hari ini” dipertahankan.

Server tetap memvalidasi penjualan, diskon, pajak, kepemilikan transaksi, dan
void.

## 9. Pengaturan dan register

Prinsip presentasi:

- bagian yang tidak relevan dan tidak dapat dipakai **disembunyikan**, bukan
  ditampilkan sebagai daftar gembok panjang;
- read-only hanya dipakai bila matriks memberi hak melihat, yaitu register
  Manajer;
- akun, PIN sendiri, dan keluar selalu tersedia;
- saat akses loading/error, bagian berizin tidak dirender.

| Bagian | Owner | Manajer | Kasir | Gudang | Staf |
|---|---|---|---|---|---|
| Profil toko, jenis usaha, metode transaksi/pengiriman (`store.settings`) | edit | — | — | — | — |
| Pajak (`store.tax`) | edit | — | — | — | — |
| Metode bayar dan info bank (`store.settings`, lokal saat ini) | edit | — | — | — | — |
| Format struk dan printer perangkat | edit | edit | edit | — | — |
| Register (`shift.manage`) | lihat + mutasi | read-only | — | — | — |
| Hak Akses (`staff.manage`) | edit | edit terbatas | — | — | — |
| Detail akun, PIN sendiri, keluar | ya | ya | ya | ya | ya |

Register:

- route dan baca daftar tetap `shift.manage`;
- tombol tambah/ubah/aktif/nonaktif memakai `store.settings`;
- cek `currentRole == owner` di layar dan provider diganti pemeriksaan izin;
- pesan read-only Manajer berbunyi “Anda dapat memantau register; perubahan
  memerlukan izin pengaturan toko,” bukan “Hanya pemilik”;
- error `42501` tetap ditampilkan bila ada race dengan perubahan izin.

## 10. Cabang dan `P-22`

Hasil verifikasi:

- tombol **Tambah/Ubah** memang memakai `branch.canManage`;
- tombol **Gunakan cabang** tidak memakai `canManage`; semua cabang nonaktif
  yang dikembalikan server dapat dipilih;
- `BranchesNotifier.switchBranch` sudah memanggil RPC, memuat ulang profil, lalu
  menaikkan `authEpoch`;
- jadi klaim `P-22` bahwa tombol ganti cabang dibatasi `canManage` **sudah tidak
  nyata**. Masalah yang tersisa adalah menu/rute Cabang terlalu terbuka.

Aturan target:

1. menu/rute Cabang tampil bila `branches.length > 1` atau ada
   `branch.canManage`;
2. **Gunakan cabang** tersedia bagi semua anggota yang mempunyai lebih dari
   satu cabang;
3. Kasir tidak mendapat menu karena server hanya mengizinkannya satu cabang;
4. Tambah/Ubah tetap `canManage`;
5. loading/error daftar cabang menolak rute dulu.

Setelah switch berhasil:

1. profil aktif dimuat ulang;
2. `authEpoch` dinaikkan;
3. `storeAccessProvider`, settings, produk, transaksi, register, dan provider
   scoped toko dibangun ulang;
4. router mengevaluasi lokasi saat ini;
5. bila izin di cabang baru tidak cukup, pengguna dialihkan ke Dashboard dengan
   pesan “Akses halaman berubah setelah ganti cabang.”

## 11. Refresh izin dan kehilangan hak di tengah sesi

`storeAccessProvider` tetap sumber runtime, tetapi siklus refresh diperjelas:

1. build awal setelah auth siap;
2. setiap perubahan `authEpoch` (login/logout dan switch cabang);
3. setelah operasi anggota/role yang berhasil pada perangkat ini;
4. saat aplikasi kembali `resumed`;
5. setiap 60 detik selama aplikasi foreground untuk menangkap perubahan role
   dari perangkat lain; timer berhenti saat background/dispose;
6. tombol **Coba lagi** pada layar kegagalan izin.

Saat refresh dimulai, Riverpod 3 mempertahankan nilai terakhir di dalam
`AsyncValue` (`hasValue` tetap true). Karena itu aturan yang berlaku:

1. **Cold start** (belum pernah ada nilai): state loading mengunci rute dan
   kontrol berizin — layar tujuan tidak dibangun sama sekali.
2. **Refresh berjalan dengan nilai lama**: nilai terakhir tetap dipakai supaya
   layar tidak di-unmount dan isian formulir yang sedang dikerjakan tidak
   hilang.
3. **Refresh gagal**: error selalu menang atas nilai lama. Gate rute, menu,
   tombol, dan aksi mutasi menolak lebih dulu; izin basi tidak pernah dipakai.

`GoRouter` sudah mendengar `storeAccessProvider`; ketika hasil baru datang:

- izin tetap ada: lokasi dipertahankan;
- izin hilang: lokasi terlindungi dialihkan ke Dashboard;
- fetch gagal: lokasi terlindungi masuk layar error izin.

Timer 60 detik dimiliki `PermissionRefreshHost` yang membungkus
`MaterialApp.router`, bukan `MainShell`. Alasannya: banyak rute berizin berada
di luar `ShellRoute` (`/cart`, `/products/create|edit`, `/purchasing/*`,
`/rekap-kas/*`, `/absensi/*`, `/stock-opname/:id`, `/all-transactions`,
`/settings/tax|receipt`), sehingga timer di dalam shell akan mati saat pengguna
berada di rute tersebut. Menempatkannya di dalam shell juga menggandakan
polling ketika rute shell aktif.

Interval 60 detik bukan pengganti server. Aksi yang terjadi sebelum refresh
tetap diperiksa dan dapat ditolak server.

## 12. Rencana test Fase A

Semua test perilaku baru ditulis dahulu dan disaksikan merah sebelum perubahan
implementasi.

### 12.1 Unit dan router

1. Tabel 30 rute operasional × 5 peran = **150 assertion** menggunakan
   `Perm.rolePermissions`.
2. Matcher segmen: sekitar **15 assertion** termasuk `/access-error`.
3. Paritas seed ↔ `permissions.dart` yang sudah ada tetap dijalankan; tidak
   mengubah angka 28 izin/76 pasangan.
4. Redirect:
   - loading;
   - error;
   - ditolak;
   - izin berubah dari boleh menjadi tidak;
   - branch loading/error;
   - switch cabang menghilangkan izin;
   - feature flag terkunci.
   Perkiraan **12–16 widget test**.

### 12.2 Navigasi

- drawer: lima peran, daftar label persis;
- rail: lima peran, daftar label persis;
- variasi cabang tunggal/multi/canManage;
- Rekap Kas/Absensi flag mati tetap terkunci;
- Kelola Akses, Riwayat, Cabang, dan Keluar ada di lokasi yang ditetapkan.

Perkiraan **16–20 widget test**.

### 12.3 Tombol

Minimal mencakup:

- Batalkan transaksi;
- diskon dan Bebas Pajak;
- harga produk create/edit dan payload tanpa `price`;
- tambah/edit/hapus produk;
- catat/hapus pengeluaran dan kategori;
- Rekap Harian dan clock;
- Tutup paksa;
- tambah/edit/nonaktif Kelola Akses, termasuk target Manajer;
- FAB dan aksi Karyawan;
- register read-only/mutasi;
- aksi opname dan pembelian;
- switch/tambah/ubah cabang.

Perkiraan **35–45 widget/unit test** dengan beberapa assertion per test.

### 12.4 Layout

Layar yang berubah diuji pada:

- HP 360×800;
- tablet 1280×800;
- text scale 1.0 dan 2.0;
- portrait dan landscape yang relevan;
- daftar panjang dan label izin terpanjang.

Target **20–28 kombinasi layout** tanpa overflow. Implementasi mengikuti prompt
PK-04b (1.0 dan 2.0); gate proyek yang sudah mencakup 1.5 tetap dipertahankan.

Perkiraan total: **85–105 test case baru/diubah**, sekitar **230–270 assertion**.
Angka akhir dilaporkan dari runner, bukan dari perkiraan ini.

## 13. Berkas, risiko, dan keterbatasan

### 13.1 Berkas yang direncanakan

Baru:

- `lib/config/app_navigation.dart` — katalog tujuan dan matcher;
- `lib/config/route_access_policy.dart` — kebijakan rute murni;
- test unit kebijakan rute/katalog;
- test widget drawer/rail, tombol, refresh, dan layout.

Diubah:

- router, drawer, rail, main shell, provider RBAC/cabang;
- Dashboard, POS Cart, detail transaksi;
- produk list/form;
- Rekap Kas, tambah pengeluaran, kategori;
- absensi, kelola/edit karyawan;
- settings dan register;
- opname, pembelian, shift, laporan, dan cabang yang membutuhkan gate;
- dokumentasi yang diwajibkan prompt Fase A.

Daftar ini batas rencana, bukan izin memperluas fitur.

### 13.2 Risiko regresi

| Risiko | Mitigasi |
|---|---|
| Kasir kehilangan jalan mencatat pengeluaran | keputusan D04 + test alur Kasir dari menu sampai daftar miliknya |
| state diskon/bebas pajak lama terbawa setelah izin hilang | reset provider saat gate berubah dan test checkout |
| Gudang gagal menyimpan atribut produk karena payload masih mengirim `price` | payload diff + unit test |
| redirect berulang saat refresh | simpan `continue`, bedakan loading/error/denied, test loop |
| drawer dan rail kembali berbeda | keduanya wajib memakai katalog yang sama; test daftar persis |
| rail terlalu panjang | rail tetap scrollable, footer keluar tetap terjangkau |
| ganti cabang meninggalkan data cabang lama | `authEpoch` + invalidasi provider scoped toko + test |
| Manajer melihat aksi target terlarang sebelum data role selesai | fail-closed dan target predicate murni |
| polling akses menambah request | interval konservatif, hanya foreground, satu request aktif |

### 13.3 Keterbatasan verifikasi

- tidak ada perangkat nyata;
- tidak ada JWT/RLS hosted nyata;
- test memakai `StoreAccess` dan daftar cabang tiruan;
- tidak ada UAT per role;
- tidak membuktikan konfigurasi printer;
- polling hanya memperkecil jendela perubahan role; server tetap menolak aksi
  pada jendela tersebut.

## 14. Temuan di luar lingkup — dicatat, tidak dikerjakan

1. Matriks #21 membatasi hapus produk ke Owner/Manajer, tetapi tidak ada izin
   `products.delete` dan Blueprint masih menandai server `-`. Flutter dapat
   menyembunyikan tombol dari Gudang, tetapi server tetap perlu paket terpisah.
2. Isi Dashboard belum mengikuti §12.1 sepenuhnya: layar metrik finansial yang
   sama masih dibangun untuk semua role. PK-04b hanya menggate pintasan dan
   tidak membuat Dashboard role-specific baru.
3. Dua layar tim (`/access` berbasis email dan `/absensi/karyawan`) tetap
   terpisah. Penyatuan menjadi layar Karyawan tanpa email adalah PK-06b.
4. `profiles.email`/alur anggota email lama (`S-05`) tetap menunggu PK-06b.
5. Hard delete produk (`P-16`), layar kategori produk (`P-23`), dan filter
   opname (`P-12`) bukan bagian paket ini.
6. Sejumlah settings lokal/dekoratif belum mempunyai kontrak server penuh.
   PK-04b hanya menyembunyikannya sesuai matriks, bukan membuat fiturnya.
7. Admin organisasi tetap setara Owner untuk cabang (`D-09`); PK-04b memakai
   `canManage` hasil server dan tidak mengubah model otorisasi.
8. Pintasan Dashboard masih memakai daftar role manual di
   `dashboardShortcutsFor` (bukan turunan `Perm`). Ini fragile bila matriks
   berubah, tetapi bukan gate keamanan karena server tetap memeriksa; dicatat
   untuk paket berikutnya.
9. `product_form_screen._canDelete` dan `_assignableRoles` di Kelola Akses
   membandingkan `role` secara langsung. Keduanya hanya menyembunyikan kontrol;
   server tetap penentu akhir. Dicatat sebagai fragility yang sama.

## 15. Gate dan titik berhenti

Fase A memakai TDD dan menjalankan gate lokal lengkap yang ditentukan prompt.
PGlite tidak diubah dan harus tetap 358 test. Tidak ada hosted/Fase B untuk
PK-04b.

**A0 disetujui:** PO menyetujui rancangan keseluruhan dan mengoreksi Rekap Kas
menjadi dua mode pada rute yang sama. Implementasi Fase A dimulai setelah
rencana implementasi ditinjau.

## 16. Status implementasi dan bukti Fase A

Sepuluh task rencana selesai tanpa commit (batasan paket). Ledger RED/GREEN ada
di `.superpowers/sdd/2026-11-17-pk04b-flutter-access-gates/progress.md`.

| Area | Hasil |
|---|---|
| Kebijakan rute | `lib/config/route_access_policy.dart`: 30 pola rute (29 diuji dalam matriks × 5 peran; `/branches` diuji terpisah sebagai konteks cabang), pencocokan segmen, fail-closed saat loading/error |
| Resolusi rute | `/permission-loading` dan `/permission-error` dengan tombol coba lagi; rute terlindungi tidak dirender sebelum izin diketahui |
| Navigasi | `lib/config/app_navigation.dart` sebagai katalog tunggal drawer dan rail, termasuk Cabang, Kelola Akses, Riwayat, dan Keluar Akun |
| Refresh izin | `PermissionRefreshHost` (di atas `MaterialApp.router`) memiliki `PermissionRefreshCoordinator`: resume, perubahan auth/`authEpoch`, ganti cabang, operasi role, dan polling 60 detik saat foreground tanpa tumpang tindih. `MainShell` tidak lagi memiliki timer agar rute di luar `ShellRoute` tetap ter-refresh dan polling tidak berganda |
| Gate fail-closed | `canProvider`, `canWidget`, `PermissionGate`, `currentRoleProvider`, drawer, rail, pintasan Dashboard, diskon POS, form produk, dan mutasi register menolak saat `hasError`; nilai terakhir hanya dipakai selama refresh berjalan |
| Dashboard dan POS | Pintasan per role, gate diskon/Bebas Pajak dengan reset state, gate Batalkan dengan PIN |
| Produk | Gate CTA dan form, harga read-only tanpa `products.price.edit`, payload update hanya field berubah, hapus hanya O/M |
| Rekap Kas | Mode penuh (`reports.view`) dan mode ringkas (`expenses.record`) pada rute yang sama; loading/error izin memakai `PermissionGateScreen.loading()`/`.error()` dengan retry, bukan copy penolakan |
| Tim dan Settings | Bagian Settings tanpa hak disembunyikan; register read-only berbasis `store.settings`; alasan baris terkunci di Kelola Akses |
| Domain lain | Gate pembelian/pemasok, opname granular, tutup paksa shift (termasuk shift `opened_by` NULL yang wajib `shift.manage`), dan laporan `reports.view` |

Bukti gate lokal (17 November 2026, termasuk tindak lanjut review):

- `flutter analyze`: **0 isu**;
- `flutter test`: **846/846 lulus** (baseline PK-04a 538/538; sebelum tindak
  lanjut review 812/812);
- test khusus PK-04b (18 berkas): **299/299 lulus**; ditambah 8 berkas regresi
  tindak lanjut review, total **357/357 lulus**;
- `test/layout/pk04b_permission_layout_test.dart`: **29/29 lulus** pada
  360×800 dan 1280×800, text scale 1.0 dan 2.0;
- `test:pglite`: **358/358 lulus** (tidak berubah);
- `build:fresh`: 42 sumber, 35 tabel, 152 fungsi, PASS;
- `smoke:fresh`: PASS register, shift, penjualan, Saved Order, stok, ledger;
- `flutter build apk --debug`: **exit 0**;
- `git diff --check`: **exit 0**; tidak ada perubahan pada
  `supabase/migrations/`, `graphify-out/`, atau `.agents/`.

Tindak lanjut review fresh-context menutup tiga temuan major dan lima minor:

1. `resolveRoutePermission` memakai urutan `hasError` → `isLoading && !hasValue`
   → `value == null`, sehingga refresh periodik tidak lagi meng-unmount layar
   berisi isian formulir, sementara error tetap fail-closed.
2. Seluruh gate izin memeriksa `hasError` eksplisit; `isLoading` saja tidak
   cukup karena Riverpod 3 mempertahankan nilai lama.
3. Coordinator dipindah ke `PermissionRefreshHost` di atas router sehingga
   rute di luar `ShellRoute` ikut ter-refresh dan polling tidak berganda.
4. Rekap Kas memakai layar loading/error yang dapat di-retry.
5. `BranchesNotifier.refresh()` memakai in-flight guard.
6. Shift `opened_by` NULL diperlakukan sebagai penutupan paksa sesuai
   `close_cash_shift_v3`.
7. Komentar `report_screen.dart` dikoreksi ke `defaultRouteAccessPolicy`.

Setiap perbaikan dibuktikan merah lebih dulu dengan mutasi balik sementara pada
kode produksi, lalu dipulihkan; ledger mencatat perintah dan hasilnya.

Perbaikan layout produksi yang terbukti dari test merah: footer "Keluar Akun"
(`app_drawer.dart`), `_RailLogout` (`app_nav_rail.dart`), judul dan trailing
(`setting_group_card.dart`, `setting_item_tile.dart`), header dan badge printer
(`settings_screen.dart`), serta scaffold penolakan laporan yang kini scrollable.

Keterbatasan tetap seperti §13.3: ini widget test, bukan perangkat nyata; tidak
ada JWT/RLS hosted nyata, uji perangkat, atau UAT per peran. Status bukan
`device tested`, `UAT passed`, atau `production ready`.
