# Rencana Implementasi M2C (Financial Ledger) dan M3 (Dashboard, Laporan, Excel)

Dokumen ini adalah kontrak implementasi. Semua angka di dashboard, laporan, PDF,
dan Excel berasal dari satu definisi di sini.

Status per 2026-11-12: **selesai, terverifikasi lokal, sudah di-push ke hosted
`Etoong Dev`, dan smoke jalur tulis hosted sudah dijalankan**. Lihat bagian 9
untuk hasil implementasi dan bukti aktual, serta `M2C_M3_DB_PUSH_REVIEW.md`
bagian 9/9a untuk hasil push dan sisa data smoke.

## 1. Keputusan bisnis yang mengikat

Dua keputusan berikut diambil eksplisit oleh Product Owner pada sesi ini dan
menggantikan definisi lama di kode.

| Nomor | Keputusan | Konsekuensi |
|---|---|---|
| D1 | **Penjualan = subtotal − diskon transaksi, tanpa pajak** (penjualan bersih). Pajak adalah kewajiban, bukan pendapatan. | `totalSales` di Laporan berubah dari `SUM(total_amount)` menjadi penjualan bersih. Rekap Kas dan Laporan memakai angka yang sama. |
| D2 | **Pengeluaran tidak mengurangi kas fisik laci.** `expected_cash` shift tetap `kas awal + penjualan tunai + kas masuk - kas keluar`. | Ledger mencatat pengeluaran sebagai bucket pengeluaran dengan `cash_impact = 0`. Selisih yang muncul dijelaskan di laporan rekonsiliasi. |

> **D2 digantikan PK-01 (M2D), 13 November 2026.** Pengeluaran bersumber
> `drawer` sekarang mengurangi kas laci lewat `record_expense_v1` dan
> pergerakan kas; `non_drawer` tetap `cash_impact = 0`. Kontrak berlaku:
> `docs/PRODUCT_BLUEPRINT.md` Lampiran F (P3/P4). Lampiran C `DOC-06`
> ditutup oleh M2D.

Turunan D1 yang dipakai di seluruh sistem:

```text
penjualan_bersih = subtotal − diskon_transaksi
pajak            = total_amount − penjualan_bersih      (≥ 0)
penerimaan_bruto = penjualan_bersih + pajak = total_amount
hasil_operasional = penjualan_bersih − pengeluaran
```

Untuk baris lama yang kolom `subtotal`-nya sudah diisi `total_amount` oleh
migration perbaikan, `penjualan_bersih` menjadi `total_amount − diskon` dan
`pajak` menjadi 0. Tidak ada angka yang dikarang: identitas
`penjualan_bersih + pajak = total_amount` selalu benar.

## 2. Kontrak data ledger (M2C)

### 2.1 Tabel `public.financial_ledger_entries` (append-only)

| Kolom | Tipe | Aturan |
|---|---|---|
| `id` | UUID | PK |
| `organization_id` | UUID | NOT NULL, diresolusi dari `stores.organization_id` |
| `store_id` | UUID | NOT NULL, scope tenant |
| `register_id` | UUID | NULL bila sumber tidak punya register (data historis) |
| `shift_id` | UUID | NULL bila sumber tidak punya shift (data historis) |
| `entry_group_id` | UUID | Mengelompokkan entri dari satu peristiwa bisnis |
| `source_type` | TEXT | `sale`, `sale_void`, `expense`, `expense_void`, `cash_movement`, `shift_open`, `shift_close` |
| `source_id` | UUID | Id baris sumber (transaksi, pengeluaran, movement, shift) |
| `source_reference` | TEXT | Nomor invoice / nomor shift untuk jejak audit |
| `account` | TEXT | Lihat 2.2 |
| `direction` | TEXT | `in` atau `out` |
| `amount` | INTEGER | Rupiah, `>= 0` |
| `cash_impact` | INTEGER | Perubahan kas fisik bertanda; 0 untuk non-tunai |
| `payment_method` | TEXT | `Cash`/`EDC`/`Transfer`, NULL untuk pengeluaran |
| `actor_id` | UUID | Pelaku peristiwa |
| `occurred_at` | TIMESTAMPTZ | Waktu kejadian bisnis, bukan waktu insert |
| `recorded_at` | TIMESTAMPTZ | Waktu insert (audit) |
| `idempotency_key` | TEXT | Unik per `(store_id, idempotency_key)` |
| `reversal_of_group_id` | UUID | Diisi untuk entri pembalik |
| `metadata` | JSONB | Konteks tambahan (kategori, alasan, selisih) |

Aturan append-only ditegakkan tiga lapis:

1. Trigger `BEFORE UPDATE OR DELETE` menolak dengan `0A000`.
2. `REVOKE INSERT/UPDATE/DELETE/TRUNCATE` dari `authenticated`, `anon`, `PUBLIC`.
3. Penulisan hanya lewat helper `SECURITY DEFINER` yang tidak diekspos ke client.

### 2.2 Akun ledger dan arti setiap angka

| `account` | `direction` | Arti | `cash_impact` |
|---|---|---|---|
| `sales_revenue` | `in` | Penjualan bersih (subtotal − diskon) | 0 |
| `sales_tax` | `in` | Pajak keluaran, kewajiban bukan pendapatan | 0 |
| `payment_receipt` | `in` | Uang diterima bruto per metode bayar | `+amount` bila `Cash`, selain itu 0 |
| `operating_expense` | `out` | Pengeluaran operasional | 0 untuk `non_drawer`; `drawer` mengurangi kas laci lewat pergerakan kas (M2D) |
| `cash_in` | `in` | Kas masuk manual pada shift | `+amount` |
| `cash_out` | `out` | Kas keluar manual pada shift | `−amount` |
| `opening_cash` | `in` | Kas awal shift | `+amount` |
| `cash_variance` | `in`/`out` | Selisih hitung kas saat tutup shift | `±|selisih|` |

Konsekuensi: **tidak ada angka yang dihitung dua kali**.

- Penjualan hanya dihitung dari `sales_revenue`.
- Pajak hanya dihitung dari `sales_tax`; tidak pernah masuk penjualan.
- Penerimaan uang bruto hanya dihitung dari `payment_receipt`, dan
  `payment_receipt = sales_revenue + sales_tax` per transaksi.
- Pengeluaran hanya dihitung dari `operating_expense`; `cash_impact`-nya 0
  sehingga tidak menggeser kas fisik. Sejak M2D, pengeluaran `drawer`
  menggeser kas laci lewat baris `cash_shift_movements`, bukan lewat entri
  pengeluaran.
- Kas fisik hanya dijumlahkan dari `cash_impact`, sehingga EDC/Transfer tidak
  pernah menambah laci.
- Refund/void tidak mengurangi penjualan secara langsung; ia menulis entri
  pembalik sehingga penjualan bersih periode = penjualan − pembalik.

### 2.3 Sumber event dan titik penulisan atomik

| Sumber | Fungsi/trigger | Entri yang ditulis | Idempotency key |
|---|---|---|---|
| Penjualan | `create_transaction_with_items_internal` | `sales_revenue`, `sales_tax`, `payment_receipt` | `sale:<tx>:revenue`, `:tax`, `:receipt` |
| Void | `void_transaction` | pembalik ketiga akun | `sale-void:<tx>:revenue`, `:tax`, `:receipt` |
| Pengeluaran | trigger `AFTER INSERT` pada `daily_expenses` | `operating_expense` | `expense:<id>` |
| Hapus pengeluaran | trigger `AFTER DELETE` pada `daily_expenses` | pembalik `operating_expense` | `expense-void:<id>` |
| Kas masuk/keluar | `record_cash_movement_v2` | `cash_in`/`cash_out` | `cash-movement:<id>` |
| Buka shift | `open_cash_shift_v2` | `opening_cash` | `shift-open:<shift>` |
| Tutup shift | `close_cash_shift_v2` | `cash_variance` (hanya bila selisih ≠ 0) | `shift-close:<shift>:variance` |

Semua penulisan berada di transaksi database yang sama dengan operasi
sumbernya. Tidak ada jalur tulis ledger dari client.

### 2.4 Aturan koreksi

- Koreksi selalu berupa entri pembalik baru dengan `reversal_of_group_id`
  menunjuk grup asal. Tidak ada `UPDATE`/`DELETE` pada ledger.
- Pembalik memakai nominal yang **tersimpan** pada baris sumber, bukan hasil
  hitung ulang, sehingga perubahan harga produk di masa depan tidak mengubah
  sejarah.
- Void setelah shift ditutup tetap ditolak oleh `guard_void_after_shift_close`
  (perilaku lama dipertahankan).

### 2.5 Backfill

`public.backfill_financial_ledger(p_store_id UUID DEFAULT NULL, p_dry_run BOOLEAN DEFAULT TRUE)`
mengembalikan JSONB:

```json
{
  "dry_run": true,
  "pending": {"sales": 0, "voids": 0, "expenses": 0, "cash_movements": 0, "shifts": 0},
  "applied": {"entries": 0},
  "stores": ["<uuid>"]
}
```

- Idempoten: kunci idempotency deterministik + `ON CONFLICT DO NOTHING`, jadi
  menjalankan ulang tidak pernah menggandakan entri.
- Tidak mengarang atribusi: `register_id`/`shift_id` historis dibiarkan NULL
  bila baris sumbernya memang NULL.
- `p_dry_run = TRUE` (default) hanya menghitung baris yang belum punya entri
  ledger dan tidak menulis apa pun.

### 2.6 Rekonsiliasi

Dua permukaan rekonsiliasi:

1. `get_financial_report(...).reconciliation` — membandingkan total ledger
   dengan agregasi tabel sumber untuk periode/filter yang sama.
2. `get_shift_ledger_reconciliation(p_shift_id)` — membandingkan angka ledger
   dengan snapshot `cash_shifts` (kas penjualan, non-tunai, void tunai, kas
   masuk/keluar, jumlah transaksi, kas diharapkan, kas fisik).

Setiap selisih dikembalikan sebagai angka `ledger`, `recorded`, `difference`,
dan `matches`. Selisih **tidak** diperbaiki diam-diam; UI menampilkan peringatan
tekstual (bukan hanya warna) dan penyebab yang mungkin.

Penanganan selisih yang dinyatakan eksplisit:

- Selisih kas fisik saat tutup shift dicatat sebagai `cash_variance` sehingga
  total kas ledger = kas fisik yang dihitung.
- Selisih ledger vs sumber hanya boleh berasal dari data historis tanpa
  register/shift, atau dari baris yang dibuat sebelum migration ini dan belum
  di-backfill. Setelah backfill, selisih harus 0 dan test menegakkannya.

## 3. Kontrak laporan server (M3)

### 3.1 `public.get_financial_report(...)`

```sql
get_financial_report(
  p_start_date DATE,
  p_end_date DATE,
  p_scope TEXT DEFAULT 'store',        -- 'store' | 'organization'
  p_store_id UUID DEFAULT NULL,        -- filter satu cabang di dalam scope
  p_register_id UUID DEFAULT NULL,
  p_shift_id UUID DEFAULT NULL,
  p_payment_method TEXT DEFAULT NULL   -- 'Cash' | 'EDC' | 'Transfer'
) RETURNS JSONB
```

Batas tanggal memakai Asia/Jakarta dan half-open:

```text
occurred_at >= (p_start_date::timestamp AT TIME ZONE 'Asia/Jakarta')
occurred_at <  ((p_end_date + 1)::timestamp AT TIME ZONE 'Asia/Jakarta')
```

Izin:

- `p_scope='store'`: `require_store_permission(store, 'reports.view')`.
- `p_scope='organization'`: hanya organisasi dari cabang aktif, dan setiap
  cabang yang ikut diagregasi harus lolos `can_access_store` **dan**
  `has_store_permission(...,'reports.view')`.
- `p_store_id` di luar cabang yang boleh diakses ditolak `42501`.

Bentuk keluaran:

```json
{
  "meta": {
    "start_date": "2026-11-01", "end_date": "2026-11-30",
    "timezone": "Asia/Jakarta", "scope": "store",
    "store_ids": ["..."], "store_names": ["..."],
    "register_id": null, "shift_id": null, "payment_method": null,
    "generated_at": "...", "expenses_included": true,
    "days": 30
  },
  "totals": {
    "net_sales": 0, "discounts": 0, "tax": 0, "gross_receipts": 0,
    "cash_receipts": 0, "non_cash_receipts": 0,
    "expenses": 0, "operating_result": 0,
    "transaction_count": 0, "average_ticket": 0,
    "voided_count": 0, "voided_amount": 0,
    "product_subtotal": 0, "product_quantity": 0,
    "cash_ledger_net": 0, "opening_cash_total": 0
  },
  "payment_methods": [{"method":"Cash","count":0,"net_sales":0,"tax":0,"gross":0,"cash_impact":0}],
  "daily": [{"date":"2026-11-01","net_sales":0,"tax":0,"gross":0,"expenses":0,"operating_result":0,"transaction_count":0}],
  "products": [{"product_name":"...","quantity":0,"revenue":0}],
  "expenses": [{"id":"...","date":"2026-11-01","category":"...","description":"...","amount":0,"store_id":"..."}],
  "reconciliation": {
    "balanced": true,
    "checks": [{"name":"net_sales","ledger":0,"source":0,"difference":0,"matches":true}]
  }
}
```

`daily` selalu memuat setiap tanggal dalam rentang (termasuk nol) agar grafik
dan Excel tidak berlubang. `products[].revenue` adalah subtotal item **sebelum**
diskon tingkat transaksi; jembatannya tersedia di `totals.product_subtotal`
dan `totals.discounts` sehingga `product_subtotal − discounts = net_sales`.

### 3.2 `public.get_financial_day_summary(p_date DATE)`

Ringkasan satu hari untuk Rekap Kas: `totals` + `expenses[]` + `reconciliation`,
memakai definisi angka dan timezone yang sama.

### 3.3 `public.get_shift_ledger_reconciliation(p_shift_id UUID)`

Membandingkan ledger dengan `cash_shifts`:

```json
{
  "shift_id": "...", "status": "open", "register_id": "...",
  "checks": [
    {"name":"cash_sales","ledger":0,"recorded":0,"difference":0,"matches":true},
    {"name":"non_cash_sales","ledger":0,"recorded":0,"difference":0,"matches":true},
    {"name":"voided_cash_total","ledger":0,"recorded":0,"difference":0,"matches":true},
    {"name":"cash_in_total","ledger":0,"recorded":0,"difference":0,"matches":true},
    {"name":"cash_out_total","ledger":0,"recorded":0,"difference":0,"matches":true},
    {"name":"transaction_count","ledger":0,"recorded":0,"difference":0,"matches":true},
    {"name":"expected_cash","ledger":0,"recorded":0,"difference":0,"matches":true}
  ],
  "balanced": true
}
```

Untuk shift yang masih `open`, `recorded` dihitung dari sumber (transaksi +
movement) karena snapshot belum diisi. Untuk shift `closed`, `recorded` memakai
snapshot tersimpan.

### 3.4 DTO tunggal di Flutter

`lib/models/financial_report.dart` adalah satu-satunya bentuk data yang dipakai
dashboard, layar Laporan, PDF, dan Excel. Tidak ada agregasi ulang di client
untuk angka uang.

## 4. Ekspor Excel

- Paket: `excel ^4.0.6` dengan `archive 3.6.1` (override `archive` dilepas
  karena `excel` tidak kompatibel dengan `archive 4.x`).
- Sheet: `Ringkasan`, `Harian`, `Metode Bayar`, `Produk`, `Pengeluaran`,
  `Transaksi`, `Rekonsiliasi`.
- Angka memakai `IntCellValue`/`DoubleCellValue`, tanggal memakai
  `DateCellValue` (tipe sel tanggal asli, bukan teks).
- Setiap sheet mencantumkan judul kolom jelas, periode, cabang, register,
  shift, dan metode bayar yang aktif di baris header.
- Total di sheet = total di laporan; diverifikasi oleh test yang membaca ulang
  workbook (`Excel.decodeBytes`).
- Berbagi file memakai `Printing.sharePdf`-nya tidak berlaku untuk xlsx;
  dipakai `share_plus` (`SharePlus.instance.share`) dengan file sementara dari
  `path_provider`.

## 5. State UI

Setiap permukaan data wajib punya empat keadaan yang bisa dibedakan tanpa warna:

1. **Loading** — indikator progres + teks "Memuat laporan…".
2. **Error** — pesan sebab + tombol "Coba lagi" (fokus keyboard masuk akal).
3. **Empty** — teks "Belum ada data pada periode ini" + saran ubah filter.
4. **Data** — angka + banner rekonsiliasi bila `balanced = false`.

Filter baru (cabang, register, shift, metode bayar) memakai kontrol yang bisa
disentuh minimal 44x44, punya label teks, dan bisa dioperasikan keyboard.

## 6. Acceptance criteria

Wajib lulus sebelum M2C/M3 dinyatakan selesai:

1. Penjualan menulis tiga entri ledger dalam satu transaksi DB; gagal checkout
   tidak menyisakan entri.
2. Void menulis pembalik dan penjualan bersih periode kembali ke nilai sebelum
   penjualan; jejak audit asli tetap ada.
3. Retry dengan idempotency key yang sama tidak menggandakan entri ledger.
4. Pengeluaran mengurangi hasil operasional tetapi tidak mengubah
   `expected_cash`.
5. Backfill dijalankan dua kali tidak menggandakan entri.
6. Data historis tanpa register/shift tetap NULL di ledger.
7. `get_financial_report` untuk tanggal Jakarta memakai batas hari yang benar
   (transaksi 23:59 WIB masuk hari itu, 00:01 WIB masuk hari berikutnya).
8. Tenant isolation: cabang lain tidak bisa membaca laporan/ledger.
9. Permission: peran tanpa `reports.view` ditolak.
10. Rekonsiliasi ledger vs sumber dan ledger vs shift = 0 selisih setelah
    backfill.
11. Angka laporan = angka PDF = angka Excel (diverifikasi dengan membaca ulang
    workbook).
12. Semua test layout lulus tanpa overflow pada text scale 2.0, portrait dan
    landscape, HP dan tablet.

## 7. Urutan pengerjaan

1. Migration M2C: tabel ledger, helper tulis, trigger immutability, RLS,
   integrasi ke RPC sumber, backfill, rekonsiliasi shift.
2. Migration M3: `get_financial_report`, `get_financial_day_summary`,
   `get_shift_ledger_reconciliation`, perbaikan `get_daily_summaries` ke
   definisi penjualan bersih + `total_discount`.
3. Perbarui generator fresh setup, helper test, dan daftar integritas migration.
4. Test PGlite: ledger, backfill, idempotency, concurrency, tenant, permission,
   tanggal Jakarta, rekonsiliasi, konsistensi angka.
5. Flutter: DTO, service, provider, layar laporan, dashboard, Rekap Kas, PDF,
   Excel.
6. Test Flutter: model, provider, layout (HP/tablet, portrait/landscape,
   text scale 2.0), isi workbook.
7. Gate lengkap + dokumentasi + `SESSION_MEMORY.md`.

## 8. Risiko sisa yang dinyatakan terbuka

- `daily_expenses` tidak menyimpan metode pembayaran, sehingga pengeluaran
  tidak bisa diatribusikan ke kas fisik. Ini alasan keputusan D2 dan dicatat di
  laporan rekonsiliasi. **Sejak M2D** `daily_expenses` menyimpan `fund_source`,
  `shift_id`, `register_id`, dan `cash_movement_id`; risiko ini tinggal untuk
  baris lama yang dianggap `non_drawer`.
- Transaksi historis tanpa `register_id`/`shift_id` tidak bisa direkonsiliasi
  per shift; hanya bisa direkonsiliasi per cabang.
- Migration ini sudah diterapkan ke Supabase hosted `Etoong Dev` pada
  2026-11-12; status hosted dan sisa data smoke ada di bagian 9.6.

## 9. Hasil implementasi (2026-11-12)

### 9.1 Migration baru

| Berkas | Isi |
|---|---|
| `supabase/migrations/20261113000000_phase2_08_financial_ledger.sql` | Tabel `financial_ledger_entries`, trigger immutability `0A000`, RLS SELECT + REVOKE DML, helper `ledger_append_entry`/`ledger_record_*`, trigger pada `transactions`/`daily_expenses`/`cash_shift_movements`/`cash_shifts`, `backfill_financial_ledger` (dry-run default, idempoten), `get_shift_ledger_reconciliation`, backfill sekali di akhir migration. |
| `supabase/migrations/20261113000100_phase2_09_financial_reports.sql` | `financial_scope_store_ids`, `get_financial_report` (7 parameter), `get_financial_day_summary`, `get_daily_summaries` (definisi penjualan bersih + `total_discount`/`voided_count`/`voided_amount`), payload `expenses[]` + `category_id`/`category_icon`/`created_at`, blok `hourly` 24 jam saat rentang 1 hari. |

Migration historis tidak diubah. `build_fresh_setup.mjs` memuat
`financial_ledger_entries` dan 9 fungsi baru; snapshot fresh kini 37 file
sumber, 33 tabel, 124 fungsi.

### 9.2 Perubahan Flutter

- `lib/models/financial_report.dart` — DTO tunggal untuk dashboard, laporan,
  PDF, Excel, dan Rekap Kas.
- `lib/services/financial_report_service.dart`, `lib/providers/report_provider.dart`
  — panggilan RPC + `ReportFilterState` (scope, store, register, shift, metode
  bayar) + `reportTransactionsProvider`.
- `lib/services/report_excel_service.dart` — 7 sheet: Ringkasan, Harian,
  Metode Bayar, Produk, Pengeluaran, Transaksi, Rekonsiliasi.
- `lib/utils/report_labels.dart` — label periode dan nama berkas terpusat.
- Layar laporan ditulis ulang: filter dimensi, banner rekonsiliasi, state
  loading/error/empty/retry, riwayat transaksi, ekspor PDF/Excel dengan
  indikator sibuk.
- `RekapKasRepository.getDailySummary` memakai `get_financial_day_summary`.
- `TransactionService.getTodayStats`/`getDailySalesSummary` memakai
  `total_income` + field `gross`/`discount`/`tax`/`expenses`/`netProfit`.
- Dashboard: kartu memakai label "Penjualan Bersih Hari Ini" dengan keterangan
  bruto/pajak; grafik "Tren Penjualan Bersih 7 Hari/Mingguan".

### 9.3 Acceptance criteria — status

| # | Kriteria | Status | Bukti |
|---|---|---|---|
| 1 | Penjualan menulis entri ledger atomik; gagal checkout tidak menyisakan entri | Lulus | `phase2_financial_ledger.test.mjs` |
| 2 | Void menulis pembalik; jejak audit tetap | Lulus | `phase2_financial_ledger.test.mjs` |
| 3 | Retry idempotency key tidak menggandakan entri | Lulus | unique `(store_id, idempotency_key)` + test |
| 4 | Pengeluaran tidak mengubah `expected_cash` | Lulus | `cash_impact = 0` + test rekonsiliasi |
| 5 | Backfill dua kali tidak menggandakan | Lulus | test backfill idempoten |
| 6 | Data historis tanpa register/shift tetap NULL | Lulus | test backfill |
| 7 | Batas tanggal Jakarta benar | Lulus | test tanggal Jakarta |
| 8 | Tenant isolation | Lulus | test RLS/tenant |
| 9 | Permission `reports.view` ditegakkan | Lulus | test permission |
| 10 | Rekonsiliasi ledger vs sumber dan vs shift = 0 | Lulus | `get_shift_ledger_reconciliation` + test |
| 11 | Angka laporan = PDF = Excel | Lulus | `report_excel_service_test.dart` (decode `.xlsx`) |
| 12 | Layout tanpa overflow, text scale 2.0, HP/tablet | Lulus | `report_screen_layout_test.dart` 18/18, `phase3_responsive_test.dart` |

### 9.4 Bukti verifikasi lokal

Dijalankan pada source final 2026-11-12:

- `flutter analyze` (termasuk `test/`): **No issues found**.
- `flutter test`: **434/434 pass**.
- `test/layout/report_screen_layout_test.dart`: **18/18 pass** — 5 viewport ×
  3 text scale (1.0/1.5/2.0), data panjang, nominal ratusan juta, banner
  rekonsiliasi, empty state, label definisi angka.
- `test/layout/phase3_responsive_test.dart`: 36/36 pass.
- `test/models/financial_report_test.dart`: 12/12.
- `test/services/report_excel_service_test.dart`: 11/11 (membaca ulang workbook
  dengan `Excel.decodeBytes`).
- `test/screens/reports/report_dimension_filter_test.dart`: 5/5.
- Full PGlite: **180/180 pass, 0 fail**.
- `npm run build:fresh`: PASS — 37 file sumber, 33 tabel, 124 fungsi, 52 RPC,
  Enforce aktif.
- `npm run smoke:fresh`: PASS — register, shift, penjualan, Saved Order, stok,
  ledger.
- `flutter build apk --debug`: berhasil (`build/app/outputs/flutter-apk/app-debug.apk`).

### 9.5 Perbaikan overflow laporan

Test `report_screen_layout_test.dart` menemukan overflow nyata pada text scale
2.0; diperbaiki di kode produksi, bukan di test:

- Header laporan: aksi ekspor jadi ikon-saja + tooltip (`_HeaderAction` dengan
  `IconButton` 44×44); tombol berlabel penuh tetap ada di footer.
- `_InfoRow`/`_SummaryRow`, total pengeluaran, tile pengeluaran, produk, metode
  bayar, badge status, dan legenda grafik memakai `Flexible`+`FittedBox`.
- Header pengeluaran, produk, dan riwayat transaksi memakai `Wrap` sehingga
  kontrol pindah baris alih-alih memotong judul.

### 9.6 Status hosted dan pekerjaan tersisa

- Migration M2C/M3 sudah diterapkan ke `Etoong Dev` pada 2026-11-12; hosted
  sekarang 22 versi, latest `20261113000100`. Tabel ledger dan RPC baru sudah ada.
- `db push` selesai setelah Gate 0–3 lulus. Backup pra-push:
  `D:\Etoong-db-backups\20261112_135415_pra_M2C_M3`.
- Smoke tulis hosted sudah dijalankan: 6 entri ledger baru, rekonsiliasi shift
  balanced, isolasi tenant terbukti. Data uji permanen karena ledger append-only;
  rincian di `M2C_M3_DB_PUSH_REVIEW.md` bagian 9a.
- Trigger void dan delete pengeluaran belum diuji pada smoke.
- Belum ada `device tested` maupun UAT; seluruh bukti UI adalah widget test.
- Layar pengelolaan kategori produk masih belum ada (di luar scope M2C/M3).
