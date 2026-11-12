# Paket Review `db push` — M2C Financial Ledger & M3 Laporan

Status: **menunggu approval eksplisit**. Dokumen ini disiapkan agar migration
M2C/M3 bisa direview sebelum ada mutation ke Supabase hosted. Belum ada
perubahan yang dijalankan ke `Etoong Dev`.

## 1. Berkas migration

| Berkas | Baris | SHA-256 |
|---|---|---|
| `supabase/migrations/20261113000000_phase2_08_financial_ledger.sql` | 1130 | `EA7815CAC7509AADAF958D0F0DD0B1CAD7DDC6F9E6CAB8A7792915D1602C2D91` |
| `supabase/migrations/20261113000100_phase2_09_financial_reports.sql` | 710 | `3095B5C4CEC8E63B270BDA7B30157A9BC68DD4FE3A1F76C1BE4D54FD2FF8D120` |

Keduanya additive: tidak mengubah migration historis dan tidak menghapus objek
yang sudah ada. `complete_fresh_setup.sql` sudah diregenerasi oleh `build:fresh`.

## 2. Objek yang dibuat atau diubah

### M2C — `20261113000000_phase2_08_financial_ledger.sql`

Dibuat:

- Tabel `public.financial_ledger_entries` (append-only).
- Indeks `idx_financial_ledger_store_time`, `idx_financial_ledger_account_time`,
  `idx_financial_ledger_shift`, `idx_financial_ledger_register`,
  `idx_financial_ledger_source`, `idx_financial_ledger_organization`.
- Fungsi `guard_financial_ledger_immutable`, `ledger_append_entry`,
  `ledger_record_sale`, `ledger_record_sale_void`, `ledger_record_expense`,
  `ledger_record_expense_void`, `ledger_record_cash_movement`,
  `ledger_record_shift_open`, `ledger_record_shift_variance`,
  `ledger_on_transaction`, `ledger_on_expense`, `ledger_on_cash_movement`,
  `ledger_on_shift`, `backfill_financial_ledger`,
  `get_shift_ledger_reconciliation`.
- Trigger immutability `trg_financial_ledger_immutable`.
- Policy `Store can view financial ledger`; `GRANT SELECT` ke `authenticated`,
  seluruh DML dicabut.

Trigger baru pada tabel yang **sudah ada** (perilaku insert/update berubah):

- `trg_ledger_transaction_insert`, `trg_ledger_transaction_void` pada `transactions`.
- `trg_ledger_expense_insert`, `trg_ledger_expense_delete` pada `daily_expenses`.
- `trg_ledger_cash_movement` pada `cash_shift_movements`.
- `trg_ledger_shift_insert`, `trg_ledger_shift_close` pada `cash_shifts`.

Setiap trigger menulis entri ledger **dalam transaksi DB yang sama** dengan
sumbernya, sehingga gagal tulis sumber = gagal tulis ledger.

### M3 — `20261113000100_phase2_09_financial_reports.sql`

- Fungsi baru `financial_scope_store_ids`, `get_financial_report` (7 parameter),
  `get_financial_day_summary`.
- **Mengganti** `get_daily_summaries(p_days INTEGER)` dengan definisi penjualan
  bersih (`subtotal − diskon`), pembalik void pada tanggal void, serta kolom
  `total_discount`, `voided_count`, `voided_amount`.
- Tidak ada perubahan skema tabel.

## 3. Dampak ke data existing

- Migration M2C memanggil `backfill_financial_ledger(NULL, FALSE)` sekali di
  akhir migration. Ini **menulis** entri ledger untuk seluruh transaksi,
  pengeluaran, movement kas, dan shift yang sudah ada.
- Backfill idempoten: aman dijalankan ulang tanpa menggandakan entri
  (unique `(store_id, idempotency_key)`).
- Atribusi register/shift diambil apa adanya dari baris sumber. Baris historis
  tanpa register/shift tetap `NULL`; tidak ada atribusi yang dikarang.
- Dampak ukuran: baseline hosted tercatat 2 transaksi dan 4 register. Jumlah
  `daily_expenses`, `cash_shift_movements`, dan `cash_shifts` perlu dihitung
  lewat preflight read-only (bagian 6) sebelum push.
- `get_daily_summaries` yang berubah dipakai Rekap Kas dan dashboard. Setelah
  push, angka "pemasukan" menjadi penjualan bersih (tanpa pajak) — sesuai D1.

## 4. Bukti test lokal

Dijalankan pada source final 2026-11-12:

- `flutter analyze`: No issues found.
- `flutter test`: 434/434 pass.
- `test/layout/report_screen_layout_test.dart`: 18/18 pass (5 viewport × text
  scale 1.0/1.5/2.0, data panjang, nominal ratusan juta).
- `test/layout/phase3_responsive_test.dart`: 36/36 pass.
- `test/models/financial_report_test.dart`: 12/12.
- `test/services/report_excel_service_test.dart`: 11/11 (decode `.xlsx`).
- `test/screens/reports/report_dimension_filter_test.dart`: 5/5.
- Full PGlite: 180/180 pass, 0 fail — termasuk ledger, backfill, idempotency,
  concurrency, tenant isolation, permission, tanggal Jakarta, rekonsiliasi.
- `npm run build:fresh`: PASS — 37 file sumber, 33 tabel, 124 fungsi, 52 RPC,
  Enforce aktif.
- `npm run smoke:fresh`: PASS — register, shift, penjualan, Saved Order, stok,
  ledger.
- `flutter build apk --debug`: berhasil.

Test PGlite menjalankan migration yang sama pada database kosong dan pada data
historis (termasuk fixture tanpa register/shift), jadi jalur backfill sudah
teruji.

## 5. Rencana backup, dry-run, push, verifikasi

Urutan yang diusulkan setelah approval:

1. **Backup baru** hosted (schema + data) ke
   `D:\Etoong-db-backups\<timestamp>_pra_M2C_M3`, plus manifest row count dan
   checksum. Backup lama tetap disimpan.
2. **Preflight read-only**: jalankan query bagian 6, catat jumlah baris yang
   akan di-backfill dan pastikan tidak ada data anomali (mis. `total_amount`
   lebih kecil dari diskon).
3. **Dry-run**: `supabase db push --dry-run --remote` dan bandingkan daftar
   objek dengan bagian 2. Hentikan bila ada objek di luar daftar.
4. **Approval** eksplisit sebelum mutation.
5. **Push** `supabase db push --remote --yes` (hanya dua migration baru).
6. **Verifikasi pasca-push**:
   - migration history = 22 versi, latest `20261113000100`;
   - `financial_ledger_entries` ada, RLS aktif, grant hanya SELECT;
   - jumlah entri ledger = hasil dry-run backfill (tidak dobel);
   - `backfill_financial_ledger(NULL, TRUE)` melaporkan pending = 0;
   - `get_shift_ledger_reconciliation` balanced untuk shift yang ada;
   - tenant isolation + permission `reports.view` diuji dengan dua tenant;
   - baseline row count tidak berubah selain penambahan baris ledger.
7. **Smoke aplikasi** read-only: buka Rekap Kas dan Laporan, bandingkan angka
   dengan query ledger.

## 6. Preflight read-only (jalankan sebelum push)

```sql
-- Objek yang sudah ada (harus kosong sebelum push)
SELECT to_regclass('public.financial_ledger_entries') AS ledger_table;

-- Volume backfill
SELECT
  (SELECT count(*) FROM public.transactions)            AS transactions,
  (SELECT count(*) FROM public.daily_expenses)          AS expenses,
  (SELECT count(*) FROM public.cash_shift_movements)    AS cash_movements,
  (SELECT count(*) FROM public.cash_shifts)             AS cash_shifts,
  (SELECT count(*) FROM public.transactions WHERE register_id IS NULL) AS tx_tanpa_register,
  (SELECT count(*) FROM public.transactions WHERE shift_id IS NULL)    AS tx_tanpa_shift;

-- Anomali angka
SELECT count(*) AS tx_amount_negatif
FROM public.transactions
WHERE total_amount < 0 OR COALESCE(discount_amount, 0) < 0;
```

## 7. Rollback dan pemulihan

- Migration bersifat forward-only. Bila push gagal di tengah, Supabase
  menjalankan migration dalam transaksi per berkas; kegagalan membatalkan
  berkas tersebut.
- Bila verifikasi pasca-push gagal, jangan `db reset`. Pulihkan dari backup
  bagian 5 langkah 1, atau lakukan forward-fix migration baru.
- Entri ledger tidak boleh dihapus manual; koreksi dilakukan lewat event
  pembalik.

## 8. Risiko dan keputusan yang masih terbuka

- `daily_expenses` tidak menyimpan metode pembayaran, sehingga pengeluaran tidak
  bisa diatribusikan ke kas fisik (alasan D2).
- Transaksi historis tanpa register/shift hanya bisa direkonsiliasi per cabang.
- Backfill menulis baris dalam jumlah sebanding data existing; pada `Etoong Dev`
  volume kecil, tetapi tetap perlu preflight.
- `get_daily_summaries` berubah perilaku; pastikan tidak ada klien lama di luar
  repo yang memakai arti `total_income` lama.
- Belum ada `device tested` maupun UAT; semua bukti UI adalah widget test.
