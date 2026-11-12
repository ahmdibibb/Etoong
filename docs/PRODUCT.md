# Produk Etoong

## Ringkasan

Etoong adalah ekosistem Point of Sale dan manajemen operasional bisnis untuk UMKM. Etoong menghubungkan transaksi, produk, persediaan, karyawan, absensi, register, shift, kas, dan laporan dalam satu sistem dengan isolasi tenant serta dukungan banyak cabang.

Etoong bukan hanya aplikasi kasir. Tujuan akhirnya adalah menjadi pusat kendali operasional usaha yang mencatat satu aktivitas sekali, kemudian memakai data yang sama secara konsisten di seluruh modul.

## Tujuan produk

- Mengurangi pencatatan dan rekap manual.
- Menjaga konsistensi penjualan, stok, shift, dan keuangan.
- Memungkinkan owner mengelola satu atau banyak cabang.
- Menyediakan audit trail untuk aktivitas penting.
- Menjaga operasional inti tetap berjalan ketika internet terganggu.
- Menyediakan laporan yang dapat digunakan untuk keputusan bisnis.

## Model bisnis

- `organization` adalah satu tenant atau usaha.
- `store` adalah cabang fisik milik organization.
- `register` adalah titik kasir dalam satu cabang.
- `cash_shift` adalah sesi operasional kasir pada satu register.
- `profiles.store_id` adalah penunjuk cabang aktif, bukan bukti otorisasi.
- Data tenant lain harus selalu tidak terlihat dan tidak dapat dimutasi.

## Aktor utama

### Owner

Mengelola organisasi, cabang, produk, karyawan, role, register, laporan gabungan, dan kebijakan bisnis.

### Manager

Mengelola aktivitas cabang sesuai permission, termasuk stok, shift, pengeluaran, dan laporan.

### Kasir

Mengakses POS, Saved Order, register, dan shift yang diizinkan. Kasir tidak boleh memilih cabang di luar assignment-nya.

### Petugas stok atau karyawan

Mengakses fungsi terbatas seperti penerimaan barang, stock opname, atau absensi sesuai permission.

## Modul produk

- Onboarding: registrasi, autentikasi, jenis usaha, identitas usaha, dan cabang awal.
- Dashboard: ringkasan penjualan, kas, stok, shift, dan performa cabang.
- POS: keranjang, harga, diskon, pajak, pembayaran, receipt, Saved Order, register, dan shift.
- Produk dan persediaan: SKU, barcode, kategori, harga, purchasing, receipt, ledger, dan opname.
- Karyawan dan absensi: identitas, assignment cabang, permission, clock-in/out, dan rekap.
- Keuangan operasional: penerimaan dan pengeluaran dengan sumber serta audit trail.
- Laporan: penjualan, produk, stok, kasir, shift, kas, cabang, PDF, dan target Excel.

## Prinsip produk

1. Satu kejadian operasional menghasilkan data yang dapat dipakai modul lain.
2. Harga, pajak, stok, permission, dan hasil finansial final ditentukan server.
3. Ledger stok dan keuangan bersifat append-only.
4. Organization dan store scope wajib ada pada setiap boundary.
5. Retry tidak boleh membuat transaksi atau ledger ganda.
6. Aktor, waktu, sumber, dan alasan perubahan harus dapat ditelusuri.
7. Hanya fitur yang memiliki kontrak sinkronisasi yang boleh diklaim offline.

## Kondisi implementasi

### Sudah tersedia

- Autentikasi dan onboarding usaha.
- Organization, multi-branch, membership, RBAC, dan branch switching.
- Produk, purchasing, goods receipt, stock ledger, dan stock opname online.
- Kategori produk per organization dengan filter POS dan tab katalog dinamis.
- POS online dengan pricing, tax, stock, serta checkout server-authoritative.
- Saved Order local-first dengan Drift, durable outbox, retry, conflict, dan tombstone.
- Register dan cash shift v2 pada client serta database.
- Pengelolaan register tersedia untuk owner; manager mendapat tampilan read-only sesuai permission `shift.manage`.
- Karyawan dan absensi: assignment cabang, clock-in/out, rekap harian, dan permission `attendance.*`.
- Rekap Kas harian: kategori pengeluaran, pencatatan pengeluaran, ringkasan kas masuk/keluar/sisa, serta riwayat.
- Laporan cabang aktif dan ekspor PDF.

### Belum lengkap

- Phase 3 sudah terverifikasi lokal dan hosted (termasuk Enforce), tetapi real-device smoke dan Product Owner UAT belum dilakukan.
- Kategori produk sudah universal per organization; layar pengelolaan kategori belum tersedia.
- Rekap Kas masih membaca `daily_expenses` dan agregasi transaksi, belum financial ledger append-only.
- Belum ada laporan gabungan organization yang server-authoritative.
- Belum ada ekspor Excel.
- Belum ada offline cash sale atau offline shift finalization.

## Batas klaim

- Real-time berarti data sudah tersedia di server.
- Saved Order offline tidak berarti cash sale offline tersedia.
- Local test tidak membuktikan hosted RLS, JWT, atau concurrency PostgreSQL nyata.
- Implementasi belum production ready sebelum hosted verification, device smoke, dan UAT selesai.
