# Arsitektur Etoong

## Stack

- Flutter dan Dart untuk aplikasi.
- Riverpod untuk state management.
- GoRouter untuk navigasi.
- Supabase Auth, PostgREST, dan PostgreSQL untuk backend.
- RLS dan RPC untuk authorization serta mutasi bisnis.
- Drift/SQLite untuk penyimpanan lokal dan durable outbox.
- PGlite untuk pengujian migration dan kontrak PostgreSQL lokal.

## Struktur aplikasi

```text
lib/
  config/       router, permission, constants, feature flags
  features/     modul bisnis dan UI per domain
  local/        Drift database dan tabel lokal
  models/       model domain bersama
  providers/    state dan orchestration Riverpod
  repositories/ persistence per fitur
  services/     Supabase RPC/query dan layanan lintas fitur
  screens/      layar yang belum dipindahkan ke feature module
  widgets/      komponen bersama, termasuk PermissionGateScreen
```

Widget yang hanya dipakai satu fitur ditempatkan di `features/<fitur>/widgets/` atau `screens/<modul>/widgets/`, bukan di file layar. File layar tetap menjadi pintu masuk publik di path lamanya.

## Hierarki tenant

```text
organization
  store atau cabang
    register
      cash shift
        transaction
          transaction items
          stock movements
          financial entries target
```

`stores.id` tetap menjadi identitas cabang karena seluruh data operasional telah menggunakannya. `organizations` berada di atas store. Tidak dibuat tabel branch paralel.

Katalog produk tetap per store (`products.store_id`), sedangkan `product_categories` berada pada scope organization agar satu usaha memakai daftar kategori yang sama di semua cabang. `products.category_id` adalah referensi canonical; kolom teks `products.category` hanya cermin kompatibilitas.

Karyawan memakai dua tingkat scope: `employees.organization_id` sebagai identitas lintas cabang, dan `employee_branch_assignments` sebagai daftar cabang tempat ia boleh absen. `employees.store_id` dipertahankan sebagai home branch untuk kompatibilitas dan tidak boleh dinonaktifkan assignment-nya. `attendance_records` tetap per cabang agar rekap harian dan RLS mengikuti cabang aktif.

## Authentication dan authorization

- Supabase Auth menentukan identitas pengguna.
- Organization membership menentukan akses tenant tingkat atas.
- Store membership dan permission menentukan akses cabang serta fitur.
- `profiles.store_id` hanya menyimpan cabang aktif.
- Perpindahan cabang dilakukan melalui RPC tervalidasi.
- RLS menjadi batas baca utama.
- Mutasi sensitif dilakukan melalui RPC dengan validasi actor, tenant, permission, dan payload.
- Helper internal `SECURITY DEFINER` tidak boleh executable oleh role API umum.

## Alur checkout online

1. Client memastikan perangkat mempunyai laci aktif yang terbuka di cabangnya. Pembuka tidak harus sama dengan kasir yang menjual.
2. Client mengirim item, pembayaran, diskon, tax exemption, dan idempotency key.
3. RPC v2 memvalidasi actor, store, register, shift, produk, harga, stok, diskon, dan pajak.
4. Server membuat transaction dan items secara atomik.
5. Server menulis stock ledger dan receipt idempotency.
6. Client menampilkan nilai canonical dari respons server.
7. Dashboard dan laporan membaca transaksi yang sudah committed.

Client tidak boleh mengganti total final dengan kalkulasi lokal setelah server merespons.

## Persediaan

- Stock movement adalah ledger append-only.
- Stok tidak berubah tanpa sumber yang dapat ditelusuri.
- Purchasing, goods receipt, sale, void, dan opname memakai jenis movement yang jelas.
- Negative stock tidak dibuat otomatis untuk menyembunyikan konflik.
- Koreksi dilakukan melalui reversal atau adjustment teraudit.

## Register dan shift

- Satu register hanya memiliki satu shift terbuka.
- Pilihan laci tersimpan lokal per instalasi dan cabang, bukan per orang. Penetapan di server menunggu H4.
- Checkout v2 memerlukan pasangan register dan shift yang valid.
- Expected cash dihitung server dari transaksi dan cash movement.
- Penutupan shift online bersifat final.
- `cashRegisterStatusProvider` menyatukan status POS, drawer, pembayaran, dan Rekap Kas. Rute lama dihapus; kas masuk/keluar ada di `/rekap-kas` dan riwayat penutupan ada di `/reports`.
- Penutupan offline nantinya provisional sampai operasi dependen tersinkronisasi.

## Karyawan dan absensi

- Identitas karyawan berada pada organization; assignment cabang menentukan lokasi absen yang sah.
- Home branch selalu memiliki assignment aktif dan tidak dapat dinonaktifkan lewat RPC.
- Clock-in memakai RPC server-authoritative dan idempoten per karyawan per hari `Asia/Jakarta`.
- Tanggal dan status record ditetapkan trigger server, bukan payload client.
- Clock-out hanya untuk record cabang aktif yang belum ditutup.
- Nonaktifkan karyawan atau assignment; tidak ada hard delete untuk role API.
- Rute `/absensi` dijaga `Perm.attendanceView` di `permissionForLocation`, bukan hanya disembunyikan di drawer.

## Register Enforce

- Sejak `20261112000100_phase3_register_enforce.sql`, setiap transaksi `completed` wajib memiliki register dan shift valid; trigger menolaknya bila tidak.
- Legacy mutator (`open_cash_shift`, `create_transaction_with_items`, `convert_held_order_to_sale`, `record_cash_movement`, `close_cash_shift`) ditolak `0A000`. Client memakai `open_cash_shift_v2`, `record_cash_movement_v2`, `create_transaction_with_items_v2`, `convert_held_order_to_sale_v2`, dan `close_cash_shift_v3` (PK-02).
- Compatibility trigger dan fungsinya sudah dihapus; tidak ada jalur tulis alternatif.
- Test fase transisi Expand harus meminta state Expand secara eksplisit; default PGlite memakai state final.

## Saved Order dan offline foundation

```text
UI action
  local transaction
    local saved order
    outbox operation
  sync engine
    RPC idempotent
    acknowledgement atau conflict
  local reconciliation
```

- Local entity dan outbox ditulis atomik.
- Operasi memiliki operation ID, payload hash, schema version, user scope, dan store scope.
- Retry memakai backoff dan tidak menghapus operasi terminal.
- Ack lama tidak boleh menimpa edit lokal lebih baru.
- Delete server direpresentasikan sebagai tombstone.
- Scope diperiksa sebelum claim, remote call, dan apply response.

## Target offline cash POS

Offline sale akan memakai local sale, items, payment, stock movement, receipt, dan outbox. Fase pertama hanya tunai. Server melakukan rekonsiliasi saat online. Konflik tidak boleh menghasilkan transaksi ganda atau menghilangkan transaksi lokal.

## Reporting

Agregasi laporan kini server-authoritative. RPC `get_financial_report` (organization/cabang/register/shift/metode bayar, batas tanggal Asia/Jakarta) dan `get_financial_day_summary` (Rekap Kas) mengembalikan satu payload; `lib/models/financial_report.dart` adalah satu-satunya DTO yang dipakai dashboard, layar Laporan, PDF, dan Excel. Tidak ada angka uang yang dihitung ulang di client.

Sumber angka: `financial_ledger_entries` append-only (M2C) yang diisi trigger dari transaksi, pengeluaran, dan movement kas dalam transaksi DB yang sama. Definisi: `penjualan_bersih = subtotal − diskon`, `pajak = total_amount − penjualan_bersih`, `penerimaan_bruto = total_amount`, `hasil_operasional = penjualan_bersih − pengeluaran`. Kas fisik hanya dari entri `cash_impact`; pengeluaran tidak mengurangi kas laci (D2).

## Onboarding, jenis usaha, dan wilayah

- Kebenaran daftar jenis usaha ada di tabel `business_types` dan dijaga FK
  `stores_business_type_fkey`. Klien membacanya lewat RPC `list_business_types`
  (tanpa grant tabel langsung) dan memakai satu penyedia, `businessTypesProvider`,
  untuk wizard, dialog cabang, dan Pengaturan.
- Dua RPC baca mengembalikan dua kunci: `business_type` berisi proyeksi kode lama
  untuk build lama, `business_type_code` berisi kode baru. Klien baru membaca
  kunci kedua.
- Template kategori per kelompok diterapkan lewat `apply_business_template`:
  hanya menambah, tidak menimpa, dan idempoten. Trigger seed kategori otomatis
  sudah dilepas.
- Wilayah berasal dari aset `assets/data/wilayah.json` (38 provinsi, 514
  kabupaten/kota) yang dibaca lewat `regionCatalogProvider`; tidak ada API atau
  tabel wilayah. Nilai tersimpan di `stores.province` dan `stores.city` sebagai
  teks.
- Onboarding berjalan dua langkah: `save_business_info` (langkah 1/2) lalu
  `save_initial_settings` (langkah 2/2), kemudian persiapan sistem otomatis
  memanggil `complete_business_onboarding`. Kedua RPC simpan menolak `23514`
  setelah toko berstatus `ready`.

## Keputusan aktif

1. Durable outbox dan server operation receipt untuk sinkronisasi.
2. Foreground lifecycle trigger, bukan klaim guaranteed background execution.
3. `stores` tetap cabang fisik dan `organizations` menjadi tenant di atasnya.
4. Migration bersifat additive dan forward-only.
5. Ledger tidak dimutasi secara destruktif.
6. Phase 3 memakai Foundation, Expand, lalu Enforce terpisah.
7. Enforce sudah aktif di `Etoong Dev` setelah rollout v2 terbukti dan hosted Enforce test lulus; legacy mutator kini ditolak `0A000`.
8. UI tetap adaptif untuk phone dan tablet, termasuk pada text scale 2.0.

## Invariant

- Data organisasi A tidak dapat dibaca atau dimutasi organisasi B.
- Kasir tidak dapat memilih cabang di luar assignment.
- Idempotency key sama dengan payload berbeda menghasilkan conflict.
- Saved Order tidak dapat dikonversi dua kali.
- Checkout tidak dapat melewati register dan shift guard.
- Void tidak menghapus sejarah finansial atau stok.
- Pergantian akun atau cabang tidak membawa state dari scope sebelumnya.
