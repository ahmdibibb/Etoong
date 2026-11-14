# Paket Review `db push` — M2C Financial Ledger & M3 Laporan

Status: **sudah di-push ke hosted `Etoong Dev` dan smoke jalur tulis sudah
dijalankan pada 2026-11-12**. Kedua migration diterapkan lewat
`supabase db push --remote --yes` setelah Gate 0–3 lulus. Backup pra-push:
`D:\Etoong-db-backups\20261112_135415_pra_M2C_M3`. Hasil verifikasi pasca-push
dan smoke ada di bagian 9/9a; item yang belum diuji dicatat eksplisit.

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

## 9. Hasil eksekusi 2026-11-12

Target: `Etoong Dev`, ref `yxqfxlcduvbfbfyrpvbg` (dikonfirmasi dari
`supabase/.temp/linked-project.json` sebelum tiap perintah remote).

| Tahap | Status | Bukti |
|---|---|---|
| Gate 0 — lokal | PASS | SHA-256 kedua file cocok persis (`EA7815…C2D91`, `3095B5…8D120`); HEAD `ba6fc1f17b6293784934beabc25ac847c668bac9`; working tree bersih; `flutter analyze` no issues; `flutter test` 434/434; PGlite 180/180, 0 fail. |
| Gate 1 — target & state | PASS | Remote 20 versi, latest `20261112000100`, dua `20261113*` belum ada; `ledger_table = NULL`; `tx_amount_negatif = 0`; baseline transaksi 2, expenses 0, cash_movements 0, cash_shifts 0, tx tanpa register 2, tx tanpa shift 2. |
| Gate 2 — backup | PASS | `D:\Etoong-db-backups\20261112_135415_pra_M2C_M3`; 192 file; checksum 192/192 valid, 0 bad; 32 row count manifest cocok baseline; validasi encoding/row count/JSON 0 masalah. |
| Gate 3 — dry-run | PASS | Tepat dua migration, urut `20261113000000_phase2_08_financial_ledger.sql` lalu `20261113000100_phase2_09_financial_reports.sql`. |
| Push | PASS | CLI menerapkan kedua migration dan melaporkan `Finished supabase db push`; `migration list` pasca-push 22/22. |
| a — history | PASS | 22 versi, latest `20261113000100`, remote applied 22, local/remote mismatch 0. |
| b — tabel, RLS, grant | PASS | `financial_ledger_entries` ada; RLS aktif; `authenticated` hanya SELECT (INSERT/UPDATE/DELETE/TRUNCATE false); `anon` semua false; `trg_financial_ledger_immutable` enabled `O`. |
| c — trigger | PASS | 7 trigger ledger enabled `O`: `trg_ledger_transaction_insert`, `trg_ledger_transaction_void`, `trg_ledger_expense_insert`, `trg_ledger_expense_delete`, `trg_ledger_cash_movement`, `trg_ledger_shift_insert`, `trg_ledger_shift_close`. Total trigger non-internal pada empat tabel sumber = 12 (7 baru + 5 existing). |
| d — fungsi | PASS | `get_financial_report` 7 parameter, `get_financial_day_summary`, `get_shift_ledger_reconciliation`, `financial_scope_store_ids`, `backfill_financial_ledger` ada dengan argumen sesuai. `get_daily_summaries` memuat `total_discount`, `voided_count`, `voided_amount` (diverifikasi dari definisi fungsi di migration). |
| e — rekonsiliasi per sumber | PASS | `ledger_entries_total = 4` dari 2 transaksi; `transactions_missing_sale_entry = 0`, `voided_missing_reversal = 0`, `expenses_missing_entry = 0`, `movements_missing_entry = 0`, `shifts_missing_open_entry = 0`, `closed_variance_missing_entry = 0`, `duplicate_idempotency_keys = 0`. |
| f — backfill pending | SEBAGIAN | Panggilan langsung `backfill_financial_ledger(NULL, TRUE)` ditolak role query read-only (`42501`). Dihitung manual dengan logika yang sama: pending sales 0, voids 0, expenses 0, cash_movements 0, shifts 0. |
| g — rekonsiliasi shift | PASS | Shift smoke `SH-20261112-D9795` (closed) balanced `true`; 9 check (`cash_sales`, `non_cash_sales`, `voided_cash_total`, `cash_in_total`, `cash_out_total`, `transaction_count`, `expected_cash`, `cash_variance`, `cash_on_hand`) semua `difference = 0`. |
| h — row count lain | PASS | Sebelum smoke: 32 tabel existing sama dengan baseline, hanya `financial_ledger_entries = 4`. Setelah smoke: perubahan hanya pada tabel yang ditulis smoke (lihat bagian 9a). |
| i — isolasi tenant & `reports.view` | PASS | Impersonasi runtime via `SET ROLE authenticated` + `request.jwt.claims`: tenant Bengkel melihat 8 entri, 0 entri tenant lain; tenant bob's cafe melihat 2 entri, 0 entri tenant lain. `get_financial_report` sebagai non-member ditolak `42501: Akses laporan ditolak`. `get_daily_summaries` mengembalikan 7 hari dengan `total_discount`, `voided_count`, `voided_amount`. |
| Smoke tulis hosted | PASS | Buka shift → penjualan → pengeluaran → kas masuk → tutup shift berhasil; 6 entri ledger baru, tidak ada trigger yang menggagalkan transaksi. Detail dan sisa data di bagian 9a. |

### Baseline vs pasca-push (row count)

| Tabel | Baseline | Pasca-push |
|---|---:|---:|
| `transactions` | 2 | 2 |
| `transaction_items` | 7 | 7 |
| `registers` | 4 | 4 |
| `rpc_idempotency` | 1 | 1 |
| `stock_opname_sessions` | 1 | 1 |
| `organizations` | 4 | 4 |
| `organization_members` | 4 | 4 |
| `profiles` | 4 | 4 |
| `stores` | 4 | 4 |
| `store_members` | 4 | 4 |
| `store_role_permissions` | 70 | 70 |
| `product_categories` | 12 | 12 |
| `products` | 7 | 7 |
| `financial_ledger_entries` | — (tabel belum ada) | 4 |

Sebelum smoke tulis, seluruh tabel lain yang baseline-nya 0 tetap 0
(`daily_expenses`, `cash_shift_movements`, `cash_shifts`, `employees`,
`attendance_records`, `employee_branch_assignments`, `goods_receipts`,
`purchase_invoices`, dan lainnya). Perubahan setelah smoke ada di bagian 9a.

### 9a. Smoke jalur tulis hosted (2026-11-12)

Dijalankan setelah approval user, sebagai owner `Bengkel Yanto` lewat
impersonasi `SET ROLE authenticated` + `request.jwt.claims`. Semua langkah
berada dalam satu `DO` block, jadi kegagalan satu langkah akan membatalkan
seluruhnya.

| Langkah | Hasil |
|---|---|
| Buka shift | `SH-20261112-D9795`, opening cash 100000 |
| Penjualan tunai | `SMOKE-M2C-M3-20261112`, 110000, 1 item, shift terisi |
| Pengeluaran | 25000, tanggal server 2026-11-12 |
| Kas masuk | 50000 |
| Tutup shift | closing 259000, expected 260000, selisih -1000 |

Ledger yang ditulis: `opening_cash` 100000, `sales_revenue` 110000,
`payment_receipt` 110000, `operating_expense` 25000, `cash_in` 50000,
`cash_variance` -1000. Total ledger hosted menjadi **10** (4 backfill + 6
smoke). Rekonsiliasi per sumber tetap 0 untuk semua selisih; duplikat
idempotency 0.

Sisa data smoke (permanen, tidak dihapus karena ledger append-only):

| Tabel | Sebelum smoke | Setelah smoke |
|---|---:|---:|
| `financial_ledger_entries` | 4 | 10 |
| `transactions` | 2 | 3 |
| `transaction_items` | 7 | 8 |
| `cash_shifts` | 0 | 1 |
| `cash_shift_movements` | 0 | 1 |
| `daily_expenses` | 0 | 1 |
| `rpc_idempotency` | 1 | 5 |
| `store_activity_log` | 0 | 7 |

Tabel lain tidak berubah. `products.current_stock` tidak berubah karena kedua
produk `track_stock = false`.

### Anomali

- Tidak ada selisih rekonsiliasi maupun duplikat idempotency.
- Dua transaksi historis memiliki `register_id`/`shift_id` NULL, sehingga empat
  entri ledger juga beratribusi register/shift NULL. Ini sesuai aturan backfill,
  bukan anomali.
- Catatan: brief verifikasi menyebut "delapan trigger baru", sedangkan migration
  dan hasil hosted menunjukkan **7** trigger ledger. Yang terpasang sudah
  diverifikasi satu per satu.

### Belum diverifikasi

- Panggilan langsung `backfill_financial_ledger(NULL, TRUE)` sebagai role
  `authenticated` (diblokir mode read-only); hasil ekuivalen manual sudah 0.
- Trigger `trg_ledger_transaction_void` dan `trg_ledger_expense_delete` belum
  dijalankan pada smoke (tidak ada void/delete); trigger insert, cash movement,
  shift open, dan shift close sudah terbukti.
- Real-device smoke, UAT, dan layar pengelolaan kategori produk.
