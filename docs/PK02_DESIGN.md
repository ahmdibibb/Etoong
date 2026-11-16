# PK-02 (M2E) — Rancangan Fase A0

Laporan Tutup Kasir, PIN tutup kasir, cetak, dan gate "Buka Kasir".

Status dokumen: **rancangan (Fase A0)**. Belum ada migration, kode, atau sentuhan
hosted. Menunggu keputusan PO sebelum Fase A. Rujukan: `docs/plan_n_tasks.md`
PK-02 (T1–T7), `docs/PRODUCT_BLUEPRINT.md` A-04, D-13, D-14, Lampiran F, matriks
3.4 baris 9/10/12, `docs/PK06A_PIN_SERVER_DB_PUSH_REVIEW.md`.

Migration baru yang direncanakan: **satu file**,
`supabase/migrations/20261117000000_phase2_13_shift_close_report.sql`.
Tidak ada migration lama yang diubah (25 file, terakhir
`20261116000000_phase2_12_pin_server_side.sql`, SHA-256 `560cbb4d…0fbd`).

---

## 0. Ringkasan keputusan rancangan

| Butir | Keputusan penyusun | Perlu PO? |
|---|---|---|
| 1 | Kolom baru `cash_shifts.close_report` (jsonb) + `close_report_version` (int), diisi dalam transaksi yang sama dengan `status='closed'`; nilai lama tetap diisi | Konfirmasi |
| 2 | `close_cash_shift_v3` (6 arg) + `preview_shift_close` (read-only) + `get_shift_close_report`; satu helper bersama `private_build_shift_close_report` | Konfirmasi |
| 3 | Tiga lapis: v2 dijadikan stub `0A000`, legacy internal tetap tanpa grant, guard trigger menolak transisi ke `closed` di luar GUC | Konfirmasi |
| 4 | **TTL bukti PIN per tujuan**: `close_shift`/`force_close_shift` 10 menit, tujuan lain tetap 60 detik (opsi **b**) | **KEPUTUSAN PO** |
| 5 | Isi laporan 10 blok, semua angka dari tabel server, tidak ada yang dikarang | Konfirmasi |
| 6 | Pemilik shift / `reports.view` / `shift.manage`; Kasir hanya shift sendiri | Konfirmasi |
| 7 | 38 kasus test merah dalam 7 kelompok (A–G), termasuk konkurensi; file test baru + pindahkan 10 titik panggil helper v2 dan 4 panggilan SQL langsung di `phase3_multi_register` | Konfirmasi |
| 8 | 7 berkas baru + 5 berkas disentuh: alur tutup 4 langkah, gate overlay di POS, pakai ulang `PinPad` dan sheet buka shift | Konfirmasi |
| 9 | Thermal 58/80 mm lewat helper teks baru + PDF lewat `printing`; tanpa merek Majoo | Konfirmasi |
| 10 | Build aplikasi lama **gagal menutup shift** setelah migration; urutan DB dulu, aplikasi sesudahnya | Konfirmasi |
| 11 | 8 temuan di luar lingkup, dicatat tidak dikerjakan | Info |

---

## 1. Penyimpanan laporan beku

**Usulan awal dikonfirmasi, dengan satu tambahan kolom.**

```sql
ALTER TABLE public.cash_shifts
  ADD COLUMN IF NOT EXISTS close_report JSONB,
  ADD COLUMN IF NOT EXISTS close_report_version INTEGER;
```

- `close_report` menyimpan seluruh isi laporan butir 5 sebagai satu dokumen jsonb,
  termasuk `schema_version` di dalamnya.
- `close_report_version` adalah **versi format** laporan (bukan versi isi), mulai
  `1`. Dipisah dari jsonb supaya bisa difilter/di-`CHECK` di SQL dan supaya
  pembaca lama bisa menolak format yang tidak dikenal. Isi `close_report` tidak
  pernah ditulis ulang.
- Kedua kolom diisi di statement `UPDATE` yang sama dengan
  `status='closed'`, `closed_at`, `closed_by`, dan kolom snapshot lama
  (`cash_sales`, `non_cash_sales`, `voided_cash_total`, `prior_shift_void_cash`,
  `cash_in_total`, `cash_out_total`, `transaction_count`, `expected_cash`,
  `closing_cash`, `cash_difference`, `difference_reason`, `closing_notes`).
  Semua dalam satu transaksi implisit fungsi, jadi tidak ada keadaan "closed
  tanpa laporan".
- Baris lama yang ditutup sebelum PK-02 (hosted punya 2 baris `cash_shifts`
  pada baseline; statusnya diperiksa di Gate 1 Fase B) tetap
  `close_report IS NULL`. Tidak di-backfill: isinya tidak bisa direkonstruksi
  tanpa mengarang angka. `get_shift_close_report` mengembalikan
  `close_report: null` + `report_available: false` untuk baris seperti ini; UI
  menampilkan "Laporan beku tidak tersedia untuk shift ini (ditutup sebelum
  PK-02)" dan tetap boleh menampilkan angka snapshot lama dari `cash_shifts`
  seperti sekarang.

**Alternatif yang ditolak**

1. *Tabel baru `cash_shift_close_reports` (1:1).* Ditolak: menambah join dan
   membuka peluang baris shift tertutup tanpa laporan; tidak ada kebutuhan
   multi-laporan per shift karena cetak ulang harus identik.
2. *Hanya menyimpan hasil jadi (PDF/blob).* Ditolak: tidak bisa dipakai untuk
   pratinjau, tidak bisa diverifikasi, dan tidak bisa dipakai ulang untuk dua
   format cetak (thermal dan PDF).
3. *Menghitung ulang saat cetak ulang tanpa menyimpan.* Ditolak: melanggar
   prinsip P1 (snapshot beku) dan membuat cetak ulang berubah bila ada koreksi.

**Trigger beku diperluas.** `guard_closed_cash_shift` di-`CREATE OR REPLACE`
(isi baru, bukan edit file lama) supaya `close_report` dan
`close_report_version` masuk daftar kolom yang tidak boleh berubah saat
`OLD.status='closed'`. Tanpa ini, laporan beku masih bisa ditimpa lewat jalur
yang punya hak tulis.

---

## 2. Kontrak RPC

Semua di migration baru. Pola mengikuti `close_cash_shift_v2`
(`SECURITY DEFINER`, `SET search_path = pg_catalog, public`,
`rpc_idempotency`, `pg_advisory_xact_lock`, `store_activity_log`).

### 2.1 `private_build_shift_close_report(...)` — fungsi bersama

```sql
public.private_build_shift_close_report(
  p_shift_id UUID,
  p_closing_cash INTEGER,
  p_difference_reason TEXT,
  p_closing_notes TEXT,
  p_closed_by UUID,
  p_closed_at TIMESTAMPTZ
) RETURNS JSONB   -- STABLE, SECURITY DEFINER, tanpa grant klien
```

Satu-satunya tempat penyusunan laporan. Dipakai oleh pratinjau dan oleh v3,
sehingga angka pratinjau dan angka beku **tidak mungkin berbeda** (satu kode).
`REVOKE ALL ... FROM PUBLIC, anon, authenticated, service_role`.

### 2.2 `close_cash_shift_v3` — tutup final

```sql
public.close_cash_shift_v3(
  p_shift_id UUID,
  p_closing_cash INTEGER,
  p_difference_reason TEXT,
  p_closing_notes TEXT,
  p_idempotency_key TEXT,
  p_manager_override_reason TEXT
) RETURNS JSONB
```

Urutan eksekusi (ini yang menjawab "replay tidak mengonsumsi bukti PIN"):

1. `PERFORM public.require_store_permission(v_store, 'shift.close');`
2. Validasi: `p_closing_cash >= 0`, idempotency key wajib.
3. `pg_advisory_xact_lock(hashtext('shift-close-v3:'||store||':'||key))`.
4. **Cek idempotency lebih dulu.** Bila ada baris `rpc_idempotency`
   (`scope='close_cash_shift_v3'`, key sama): cocokkan `actor_id`, `shift_id`,
   `payload_hash`. Cocok → `RETURN response` **tanpa menyentuh `pin_proofs`**.
   Tidak cocok → `23505 CONFLICT`.
5. `SELECT ... FROM cash_shifts WHERE id = p_shift_id AND store_id = v_store FOR UPDATE`.
   Tidak ada → `P0002`. `status <> 'open'` → `0A000` (sudah ditutup, sertakan
   `closed_at`).
6. Tentukan tujuan bukti:
   - `opened_by IS NOT DISTINCT FROM auth.uid()` → `close_shift`;
   - selain itu → wajib `has_store_permission(store,'shift.manage')` (kalau tidak
     `42501`) **dan** `p_manager_override_reason` terisi (kalau tidak `23514`),
     lalu tujuan `force_close_shift`.
7. `PERFORM public.private_consume_pin_proof(v_actor, v_purpose);`
   Tidak ada bukti valid → `42501 'Verifikasi PIN diperlukan'`.
8. `v_report := private_build_shift_close_report(...)` dengan
   `p_closed_by = v_actor`, `p_closed_at = now()`.
9. `PERFORM set_config('etoong.shift_close_rpc','on',TRUE);`
   `UPDATE cash_shifts SET status='closed', ..., close_report = v_report,
   close_report_version = 1 WHERE id = p_shift_id;`
   `PERFORM set_config('etoong.shift_close_rpc','off',TRUE);`
10. `INSERT INTO store_activity_log (..., 'shift.closed', ...)` dengan detail
    `register_id`, `expected_cash`, `closing_cash`, `difference`,
    `manager_override_reason`, `report_version`, `pin_purpose`.
11. `INSERT INTO rpc_idempotency (scope='close_cash_shift_v3', ...)` dengan
    `response = v_result` (berisi laporan beku).
12. `RETURN v_result`.

**Perilaku rollback yang sebenarnya (dijelaskan apa adanya).** Langkah 7
menulis `pin_proofs.consumed_at` di dalam transaksi fungsi yang sama. Bila
langkah 8–12 gagal (mis. pelanggaran constraint, koneksi putus di tengah),
seluruh transaksi di-*rollback* oleh Postgres, **termasuk** penandaan bukti.
Jadi bukti **tidak** terpakai sia-sia saat gagal: pengguna bisa mengulang
tombol final dengan bukti yang sama selama belum kedaluwarsa. Yang tidak
mungkin terjadi adalah "bukti terpakai tetapi shift tidak tertutup", karena
keduanya commit bersama. Konsekuensi sebaliknya juga dicatat: bila klien
kehilangan jawaban setelah commit, bukti **sudah** terpakai; jalan keluarnya
bukan bukti baru, melainkan replay idempotency (langkah 4) yang mengembalikan
laporan beku yang sama.

**Respons** (kunci lama dipertahankan supaya pembaca lama tidak rusak):

```jsonc
{
  "id": "...", "store_id": "...", "register_id": "...",
  "shift_number": "SHIFT-...", "status": "closed",
  "opening_cash": 0, "cash_sales": 0, "non_cash_sales": 0,
  "voided_cash_total": 0, "prior_shift_void_cash": 0,
  "cash_in_total": 0, "cash_out_total": 0,
  "transaction_count": 0, "expected_cash": 0,
  "closing_cash": 0, "cash_difference": 0, "closed_at": "...",
  "close_report_version": 1,
  "close_report": { /* butir 5 */ },
  "idempotent_replay": false
}
```

`idempotent_replay` hanya `true` pada jalur langkah 4, supaya UI bisa
menampilkan "shift sudah ditutup sebelumnya, laporan dimuat ulang" tanpa
mencetak dua kali tanpa sadar.

### 2.3 `preview_shift_close` — pratinjau, read-only

```sql
public.preview_shift_close(p_shift_id UUID, p_closing_cash INTEGER)
RETURNS JSONB   -- STABLE
```

- Tanpa PIN, **tanpa tulis apa pun** (tidak menyentuh `pin_proofs`,
  `rpc_idempotency`, `store_activity_log`, `cash_shifts`).
- Izin: pemilik shift **dan** `shift.close`, atau `shift.manage`. `shift.close`
  saja tidak cukup untuk shift orang lain, konsisten dengan v3.
- Shift harus `status='open'`; selain itu `0A000`.
- Memanggil helper yang sama dengan `p_closed_by = auth.uid()`,
  `p_closed_at = now()`. Bedanya dengan hasil final hanya `closed_by`,
  `closed_at`, dan `report.schema_version` yang sama — angka tidak berubah.
- `p_closing_cash` wajib `>= 0`; alasan selisih tidak wajib di pratinjau
  (pratinjau menampilkan `difference_reason: null` + `difference_reason_required:
  true` bila selisih ≠ 0, supaya UI bisa memaksa isi sebelum tombol final).

### 2.4 `get_shift_close_report` — cetak ulang

```sql
public.get_shift_close_report(p_shift_id UUID)
RETURNS JSONB   -- STABLE
```

Mengembalikan:

```jsonc
{
  "shift_id": "...", "store_id": "...", "register_id": "...",
  "shift_number": "...", "status": "closed",
  "report_available": true,
  "close_report_version": 1,
  "close_report": { /* butir 5, apa adanya dari kolom */ },
  "post_close_corrections": { "count": 0, "cash_effect": 0, "items": [] },
  "ledger_check": { /* hasil get_shift_ledger_reconciliation */ }
}
```

- `close_report` **dibaca apa adanya** dari kolom. Tidak ada perhitungan ulang,
  sehingga cetak ulang identik byte-per-byte untuk bagian beku.
- `post_close_corrections` **dihitung langsung** saat dipanggil, memakai
  `public.cash_shift_post_close_corrections(p_shift_id)` yang sudah ada (sumber
  yang sama dengan `get_shift_ledger_reconciliation`). Ini blok terpisah: tidak
  mengubah `close_report`, dan bertambah bila ada void sesudah tutup.
- `ledger_check` hanya diisi bila pemanggil punya `reports.view` (dipanggil
  secara kondisional, karena `get_shift_ledger_reconciliation` mensyaratkan
  izin itu). `null` untuk Kasir pemilik shift.
- Izin: `opened_by = auth.uid()` **atau** `reports.view` **atau**
  `shift.manage`. Selain itu `42501`. Shift beda toko → `P0002`.
- Baris lama tanpa laporan: `report_available=false`, `close_report=null`,
  `post_close_corrections` tetap dihitung (kolom `closed_at` ada).

### 2.5 Telemetri

`report_phase3_client_capability` di-`CREATE OR REPLACE` dengan daftar putih
ditambah `'close_cash_shift_v3'` (sekarang hanya 4 nama v2). Dipanggil dari v3
setelah cek izin, seperti v2 sekarang.

### 2.6 Grant

| Fungsi | anon | authenticated |
|---|---|---|
| `close_cash_shift_v3` | tidak | ya |
| `preview_shift_close` | tidak | ya |
| `get_shift_close_report` | tidak | ya |
| `private_build_shift_close_report` | tidak | tidak |
| `cash_shift_post_close_corrections` (sudah ada) | tidak | tidak |

---

## 3. Menutup semua jalur lama (tidak boleh jadi jalan pintas PIN)

Daftar jalur penutupan shift yang ada hari ini dan statusnya **setelah**
migration baru:

| # | Jalur | Keadaan sekarang | Setelah `20261117000000` |
|---|---|---|---|
| 1 | `close_cash_shift(uuid,int,text,text,text)` (5 arg, wrapper) | Badan `0A000` "wajib memakai kontrak register v2", granted `authenticated` | Badan diganti `0A000` "wajib memakai kontrak laporan v3". Grant dipertahankan supaya build lama dapat pesan upgrade yang jelas, bukan "permission denied" |
| 2 | `close_cash_shift_legacy_internal(uuid,int,text,text,text)` | `REVOKE ALL` dari `PUBLIC, anon, authenticated, service_role` | Diverifikasi ulang: `REVOKE ALL` diulang di migration baru (idempoten). Tidak ada grant |
| 3 | `close_cash_shift_v2(uuid,int,text,text,text,text)` | Granted `authenticated`, menutup **tanpa PIN** | Badan **diganti stub** `0A000` "Upgrade aplikasi diperlukan: tutup shift wajib memakai close_cash_shift_v3". Grant dipertahankan (alasan sama dengan #1). Tidak ada lagi jalur tutup tanpa PIN |
| 4 | `UPDATE public.cash_shifts` langsung (PostgREST) | Grant `INSERT/UPDATE/DELETE` dicabut; hanya `SELECT`; RLS SELECT saja | Tetap. **Ditambah** guard trigger: `NEW.status='closed'` saat `OLD.status<>'closed'` dan GUC `etoong.shift_close_rpc <> 'on'` → `42501 'Tutup shift wajib lewat close_cash_shift_v3'` |
| 5 | `INSERT INTO cash_shifts` dengan `status='closed'` | Grant `INSERT` dicabut, tidak ada guard | Guard yang sama menolak `INSERT` dengan `status='closed'` di luar GUC |
| 6 | `service_role` / koneksi `postgres` (SQL editor, migrasi, pemulihan backup) | Bypass RLS dan grant | **Trigger guard tetap berlaku.** Hanya RLS dan GRANT yang dilewati; trigger `trg_guard_shift_close_rpc` **tidak** memeriksa role, jadi `service_role` dan `postgres` juga ditolak `42501` bila menulis `status='closed'` di luar GUC `etoong.shift_close_rpc`. Jalur resmi untuk keduanya: RPC v3, atau `set_config('etoong.shift_close_rpc','on',TRUE)` dalam transaksi eksplisit (dipakai `restore_rehearsal.mjs` saat memulihkan baris `cash_shifts` yang sudah tertutup) |

Pola GUC mengikuti `etoong.expense_rpc` di migration `20261114000000`:
`PERFORM set_config('etoong.shift_close_rpc','on',TRUE)` sebelum `UPDATE`,
`'off'` sesudahnya. Nilai `TRUE` membuatnya transaksi-lokal, sehingga tidak
bocor ke request lain di koneksi pool yang sama.

Dua fungsi trigger, keduanya baru di migration ini (tidak ada file lama diubah):

1. `guard_closed_cash_shift()` — `CREATE OR REPLACE` (badan baru, bukan edit
   file lama). Cabang lama dipertahankan apa adanya (snapshot tertutup beku,
   `0A000`, pesan sama supaya test PK-01 tetap berlaku) dan daftar kolom beku
   ditambah `close_report` serta `close_report_version`. Trigger
   `trg_guard_closed_cash_shift` (BEFORE UPDATE) tidak berubah.
2. `guard_shift_close_rpc()` — fungsi **baru**, trigger baru
   `trg_guard_shift_close_rpc` BEFORE **INSERT OR UPDATE** pada
   `public.cash_shifts`:

   ```sql
   IF NEW.status = 'closed'
      AND COALESCE(current_setting('etoong.shift_close_rpc', TRUE), '') <> 'on'
      AND (TG_OP = 'INSERT' OR COALESCE(OLD.status, '') <> 'closed') THEN
     RAISE EXCEPTION
       'Tutup shift wajib lewat close_cash_shift_v3' USING ERRCODE = '42501';
   END IF;
   ```

   Dipisah dari fungsi #1 karena #1 hanya BEFORE UPDATE dan pesan/cabangnya
   sudah dipakai test PK-01. `REVOKE ALL` untuk fungsi trigger baru, pola sama
   dengan `guard_expense_fund_source`.

**Catatan penting untuk implementasi:** jalur #4/#5 hanya bisa ditutup lewat
trigger, bukan grant, karena `close_cash_shift_v3` sendiri menulis
`status='closed'`. Karena itu GUC adalah satu-satunya penanda "ini RPC resmi".

---

## 4. Masalah waktu bukti PIN — **KEPUTUSAN PO**

> **Butir ini belum diputuskan. Penyusun merekomendasikan opsi (b). Fase A
> tidak boleh dimulai sebelum PO memilih a / b / c.**

Masalahnya nyata dan terukur: `verify_my_pin(p_pin, p_purpose)` menulis
`expires_at = now() + INTERVAL '60 seconds'`
(`20261116000000`, baris 330–331). Alur acuan Majoo pada Lampiran F adalah
PIN **di awal** (Tutup → PIN → hitung uang fisik → alasan selisih →
konfirmasi → baca pratinjau → tombol final). Menghitung uang laci, mengetik
alasan selisih, membaca pratinjau, dan memutuskan dua centang cetak hampir
pasti lebih dari 60 detik. Dengan TTL sekarang, bukti sudah kedaluwarsa saat
tombol final ditekan, dan pengguna melihat `42501` di langkah terakhir.

### Opsi (a) — PIN tepat di tombol final

- Urutan menjadi: hitung uang → konfirmasi → pratinjau → **PIN** → tombol final.
- **Kelebihan:** TTL 60 detik tidak perlu diubah; tidak ada perubahan pada
  PK-06a; jendela penyalahgunaan bukti tetap 60 detik.
- **Kekurangan:** menyimpang dari urutan acuan PO di Lampiran F (PIN di awal).
  Pengguna mengisi angka dan alasan dulu, lalu ditolak PIN di ujung — kerja
  input bisa hilang bila PIN terkunci 15 menit. Pratinjau jadi "terbuka" tanpa
  step-up, padahal pratinjau memuat angka penjualan.
- **Risiko:** rendah secara keamanan, sedang secara UX dan kepatuhan acuan.

### Opsi (b) — TTL bukti per tujuan (rekomendasi penyusun)

- `CREATE OR REPLACE public.verify_my_pin(text, text)` di migration baru:
  `close_shift` dan `force_close_shift` → `now() + INTERVAL '10 minutes'`;
  `reset_pin` dan `void_transaction` → tetap `60 seconds`.
- Bukti tetap **sekali pakai** (`consumed_at`), tetap terikat `user_id` dan
  `purpose`, tetap hanya bisa dibuat oleh sesi pengguna itu sendiri, dan tetap
  diverifikasi ulang di server saat dipakai. Yang berubah hanya panjang jendela.
- **Kelebihan:** urutan acuan PO (PIN di awal) tetap utuh; tidak ada PIN dua
  kali; satu tempat perubahan; tujuan sensitif lain tidak ikut melonggar.
- **Kekurangan:** jendela 10 menit berarti bukti `close_shift` yang dicuri dari
  sesi yang sama bisa dipakai sampai 10 menit. Dampaknya terbatas: pelaku harus
  sudah memegang sesi terautentikasi pengguna itu, dan penutupan shift tetap
  butuh `shift.close` + shift miliknya sendiri (atau `shift.manage` + alasan
  untuk shift orang lain). Efek bisnisnya "shift tertutup lebih awal", bukan
  kebocoran data atau uang.
- **Mitigasi tambahan yang disertakan:** bukti yang sudah dipakai dicatat di
  `store_activity_log` lewat `detail.pin_purpose`, dan `close_report` memuat
  `closed_by`; jadi penutupan yang tidak wajar tetap dapat ditelusuri.
- **Risiko:** rendah, dan merupakan kompromi paling kecil terhadap acuan.

### Opsi (c) — PIN dua kali

- PIN di awal sebagai gerbang UI, PIN lagi di tombol final sebagai bukti.
- **Kelebihan:** jendela bukti tetap 60 detik; urutan acuan "PIN di awal"
  secara harfiah terpenuhi.
- **Kekurangan:** dua kali memasukkan PIN 6 digit dalam satu alur adalah friksi
  besar di meja kasir, dan pengguna bisa bingung apakah PIN pertama "tidak
  tercatat". Setiap penolakan di PIN kedua menghabiskan percobaan
  (`failed_count` bersama dengan login/step-up lain, batas 5 lalu kunci 15
  menit), sehingga risiko terkunci lebih tinggi.
- **Risiko:** UX paling buruk dari ketiganya.

### Ringkasan perbandingan

| | (a) PIN di final | (b) TTL per tujuan — **rekomendasi** | (c) PIN dua kali |
|---|---|---|---|
| Sesuai urutan acuan Lampiran F | tidak | ya | ya |
| Perubahan server | tidak ada | `verify_my_pin` | tidak ada |
| Jendela bukti `close_shift` | 60 s | 10 menit | 60 s |
| Friksi pengguna | sedang | rendah | tinggi |
| Risiko terkunci karena PIN | sedang | rendah | tinggi |

**Yang diminta dari PO:** pilih (a), (b), atau (c). Bila PO memilih selain (b),
penyusun akan menyesuaikan kontrak v3 dan rencana test tanpa mengubah butir
lain.

---

## 5. Isi laporan (field, sumber data, aturan)

Satu dokumen `close_report` dengan `schema_version: 1`. Semua angka uang
`BIGINT` rupiah bulat, semua waktu `timestamptz` ISO-8601. Tidak ada angka yang
dihitung di klien.

### 5.1 `shift` — identitas

| Field | Sumber |
|---|---|
| `id`, `shift_number`, `store_id`, `register_id`, `opened_by`, `opened_at`, `closed_by`, `closed_at`, `status` | `cash_shifts` |
| `store_name`, `store_address`, `store_phone` | `stores` (disalin saat tutup, agar cetak ulang tidak berubah bila toko mengganti nama) |
| `register_name`, `register_code` | `registers` (disalin saat tutup) |
| `opened_by_name`, `closed_by_name` | `profiles.full_name` (disalin saat tutup; `null` bila profil sudah dihapus) |

Aturan: nama kosong ditampilkan sebagai `'-'` di UI, bukan dikarang.

### 5.2 `cash` — kas

| Field | Sumber |
|---|---|
| `opening_cash` | `cash_shifts.opening_cash` |
| `cash_sales` | `SUM(transactions.total_amount)` untuk `shift_id = S AND status='completed' AND payment_method='Cash'` |
| `non_cash_sales` | idem untuk `payment_method <> 'Cash'` |
| `cash_in_total`, `cash_out_total` | `SUM(cash_shift_movements.amount)` per `movement_type` |
| `voided_cash_total` | `SUM(total_amount)` transaksi shift ini, `status='voided'`, tunai |
| `prior_shift_void_cash` | `SUM(total_amount)` transaksi `void_shift_id = S AND shift_id <> S`, `status='voided'`, tunai |
| `expected_cash` | `opening_cash + cash_sales + cash_in_total − cash_out_total − prior_shift_void_cash` (rumus Lampiran F, sama dengan v2) |
| `closing_cash`, `cash_difference`, `difference_reason`, `closing_notes` | argumen RPC |

Aturan: rumus `expected_cash` **tidak diubah** dari v2 supaya angka PK-01 dan
ledger tetap konsisten.

### 5.3 `payments` — pendapatan per metode bayar

Per `payment_method` (Cash, EDC, Transfer) dari `transactions` shift ini yang
`status='completed'`:

| Field | Sumber |
|---|---|
| `method` | `transactions.payment_method` |
| `count` | `COUNT(*)` |
| `gross` | `SUM(total_amount)` |
| `tax` | `SUM(tax_amount)` |
| `net` | `SUM(subtotal − discount_amount)` |

Aturan: metode yang tidak punya transaksi tetap ditampilkan dengan nilai 0
supaya bentuk laporan stabil (Cash, EDC, Transfer selalu ada tiga baris).
`payments.total_gross` = `cash_sales + non_cash_sales`.

### 5.4 `expenses` — pengeluaran per sumber dana

| Field | Sumber |
|---|---|
| `drawer_total`, `non_drawer_total`, `total` | `SUM(daily_expenses.amount)` per `fund_source` untuk `shift_id = S` |
| `items[]` | satu baris per `daily_expenses` shift ini |

`items[]` berisi: `id`, `category` (`expense_categories.name`), `amount`,
`description`, `fund_source`, `fund_source_note`, `occurred_at`
(`daily_expenses.created_at`), `recorded_by_name` (`profiles.full_name` dari
`created_by`), `cash_movement_id`.

Aturan:
- Hanya pengeluaran yang **teratribusi** ke shift ini (`daily_expenses.shift_id = S`,
  diisi PK-01) yang masuk. Baris lama tanpa `shift_id` tidak diatribusikan dan
  **tidak** dimasukkan; laporan menyertakan `attributed_only: true` dan
  `unattributed_note` sebagai keterangan, bukan angka karangan.
- `drawer_total` juga sudah tercermin di `cash_out_total` (pengeluaran laci
  membuat kas keluar otomatis di PK-01). Keduanya ditampilkan dengan label
  berbeda supaya tidak terlihat seperti pengurangan ganda: `cash.cash_out_total`
  = "kas keluar (termasuk pengeluaran laci)", `expenses.drawer_total` =
  "pengeluaran dana laci".
- `non_drawer_total` tidak mengurangi kas; hanya informasi operasional (P3/P4).

### 5.5 `items_sold` — barang dan jasa terjual

| Field | Sumber |
|---|---|
| `lines[]` | `transaction_items` JOIN `transactions` (`shift_id = S AND status='completed'`), dikelompokkan per `product_name` |
| `lines[].product_name`, `quantity`, `subtotal` | `SUM(quantity)`, `SUM(subtotal)` |
| `lines[].is_service` | `products.is_service` (di-`LEFT JOIN`; `null` bila produk sudah dihapus) |
| `total_quantity`, `total_subtotal` | jumlah seluruh baris |
| `line_count` | jumlah baris |

Aturan:
- Hanya transaksi `completed`. Transaksi `voided` **tidak** masuk `items_sold`;
  void dilaporkan terpisah di `voids` (lihat 5.6).
- Tidak ada konsep *refund* di sistem ini (tidak ada alur uang kembali); satu-
  satunya pembatalan adalah void. Karena itu tidak ada blok refund, dan itu
  dinyatakan eksplisit di `notes` laporan.
- Pengelompokan memakai `product_name` (bukan `product_id`) mengikuti
  `get_financial_report`, supaya produk yang sudah dihapus tetap muncul dengan
  namanya saat terjual. Baris dengan nama sama digabung.

### 5.6 `voids` — pembatalan

| Field | Sumber |
|---|---|
| `voided_cash_total`, `prior_shift_void_cash` | sama dengan 5.2 |
| `items[]` | `transactions` (`shift_id = S` atau `void_shift_id = S`) `status='voided'`: `invoice_number`, `total_amount`, `payment_method`, `voided_at`, `void_reason`, `original_shift_number`, `carried` (bool: dibukukan dari shift lain) |

Aturan: `carried = true` untuk pembatalan transaksi shift lain yang dibukukan
ke shift ini (P2). Hanya yang tunai mengurangi kas.

### 5.7 `cash_movements` — kas masuk/keluar manual

`items[]` dari `cash_shift_movements`: `movement_type`, `amount`, `reason`,
`created_at`, `created_by_name`, `from_expense` (bool: `expense_id IS NOT NULL`,
artinya baris otomatis dari pengeluaran laci).

### 5.8 `saved_orders_warning` — pesanan tersimpan belum dibayar

| Field | Sumber |
|---|---|
| `synced_count`, `synced_total` | `saved_orders` untuk `store_id`, `status IN ('held','draft','resumed')` |
| `label` | konstanta `'sudah tersinkron'` |
| `blocking` | selalu `false` |

Aturan: **tidak memblokir tutup** (Lampiran F). Label "sudah tersinkron"
wajib tampil karena tabel server hanya memuat pesanan yang sudah tersinkron;
pesanan yang masih hanya ada di perangkat tidak terlihat dan tidak dihitung.
Angka ini disalin ke laporan beku (bukan dihitung ulang saat cetak ulang),
sesuai keputusan "isi laporan dibekukan".

### 5.9 `tax` — pajak

| Field | Sumber |
|---|---|
| `enabled`, `rate` | `stores.tax_enabled`, `stores.tax_rate` (disalin saat tutup) |
| `total` | `SUM(transactions.tax_amount)` transaksi `completed` shift ini |
| `source` | konstanta `'transactions.tax_amount'` |
| `is_estimate` | `false` |

Aturan: `tax_amount` **tersimpan** di `transactions` (dihitung server di
`create_transaction_with_items`), jadi sumbernya jelas dan tidak dikarang.
Baris historis tanpa pajak bernilai `0` (kolom `NOT NULL DEFAULT 0`), sehingga
jumlahnya tetap benar. Tidak ada biaya layanan (`D-14`), jadi tidak ada field
service charge di laporan dan itu dicatat di `notes`.

### 5.10 `notes` dan `meta`

- `notes`: array string keterangan tetap, mis. `"Tidak ada biaya layanan (D-14)."`,
  `"Pesanan tersimpan hanya yang sudah tersinkron."`,
  `"Pembatalan (void) tidak termasuk barang terjual."`
- `meta`: `schema_version: 1`, `generated_at`, `generated_by` (fungsi pemanggil),
  `app_contract: 'close_cash_shift_v3'`.

### 5.11 Yang **tidak** ada di laporan

- Hasil operasional (`penjualan bersih − semua pengeluaran`) — itu milik Laporan
  Keuangan (`get_financial_report`), bukan laporan tutup kasir. Tidak dimasukkan
  supaya tidak ada dua definisi yang bisa berbeda.
- Biaya layanan (`D-14`).
- Angka rekonsiliasi ledger (`get_shift_ledger_reconciliation`) — hanya di
  `ledger_check` pada `get_shift_close_report`, di luar `close_report` beku.

---

## 6. Izin

| Aksi | Siapa | Bukti PIN | Server |
|---|---|---|---|
| `preview_shift_close` shift sendiri | `shift.close` + pemilik shift | tidak | `opened_by = auth.uid()` |
| `preview_shift_close` shift orang lain | `shift.manage` | tidak | `has_store_permission('shift.manage')` |
| `close_cash_shift_v3` shift sendiri | `shift.close` | `close_shift` | `require_store_permission('shift.close')` |
| `close_cash_shift_v3` shift orang lain | `shift.close` + `shift.manage` + alasan override | `force_close_shift` | idem + `has_store_permission('shift.manage')` |
| `get_shift_close_report` | pemilik shift, atau `reports.view`, atau `shift.manage` | tidak | cek tiga arah |
| `ledger_check` di dalam laporan | hanya `reports.view` | tidak | panggilan kondisional |

Kesesuaian matriks Blueprint 3.4: baris 9 (Kasir ✔ tutup sendiri + PIN),
baris 10 (Owner/Manajer tutup paksa + PIN + alasan), baris 12 (Owner/Manajer
semua; Kasir shift sendiri). Kasir **tidak** mendapat `reports.view`, jadi
tidak bisa membaca laporan shift kasir lain.

Perbedaan yang perlu disadari: `shift.close` dimiliki Kasir, sedangkan
`get_shift_ledger_reconciliation` mensyaratkan `reports.view`. Karena itu
`ledger_check` tidak boleh menjadi syarat cetak ulang — dan memang bukan.

---

## 7. Rencana test merah

Berkas baru: `supabase/tests/phase2_shift_close_report.test.mjs`.
Pola: PGlite + `createPhase2Database` + `seedStore` (lihat
`phase2_pin_server.test.mjs`). PIN diuji dengan shim `extensions.crypt` PGlite
(`crypt(pin, salt) → pin`), jadi nilai `pin_hash` yang di-seed di fixture test
dapat diverifikasi lewat `verify_my_pin`. Ini **bukan** uji bcrypt dan tidak
memakai PIN nyata; lihat keterbatasan di bagian 12.

Helper baru di `supabase/tests/phase2_helpers.mjs`:
`seedPin(db, userId, pin)`, `grantPinProof(db, userId, purpose)`,
`closeShiftV3(db, shiftId, opts)`, `previewClose(db, shiftId, closingCash)`,
`getCloseReport(db, shiftId)`.

### Daftar kasus (semua harus **merah** sebelum migration ada)

**A. PIN sebagai syarat (step-up)**

1. Tanpa bukti apa pun → `close_cash_shift_v3` `42501`, shift tetap `open`,
   `close_report` tetap `null`.
2. PIN salah (`verify_my_pin` → `ok:false`) lalu v3 → `42501`; sisa percobaan
   turun dan tercatat di `user_pins.failed_count`.
3. Bukti tujuan salah (`void_transaction` disiapkan, lalu v3) → `42501`.
4. Bukti kedaluwarsa (`UPDATE pin_proofs SET expires_at = now() - 1s`) → `42501`.
5. Bukti milik pengguna lain → `42501`.
6. TTL per tujuan: `close_shift`/`force_close_shift` ≈ 600 detik,
   `reset_pin`/`void_transaction` tetap ≈ 60 detik.
7. Bukti sekali pakai: v3 pertama sukses, v3 kedua pada shift lain dengan bukti
   yang sama → `42501`.

**B. Laporan beku**

8. Tutup sukses → `status='closed'`, `close_report` terisi,
   `close_report_version=1`, kolom snapshot lama **juga** terisi dan nilainya
   sama dengan isi laporan.
9. `close_report` identik pada dua panggilan `get_shift_close_report`
   berurutan (deep-equal).
10. Cetak ulang setelah koreksi (void sesudah tutup) → `close_report` **tidak
    berubah** (deep-equal dengan sebelum koreksi), `post_close_corrections.count`
    naik, `cash_effect` sesuai.
11. Guard: `UPDATE cash_shifts SET close_report = ...` pada shift tertutup →
    `0A000` (snapshot beku).

**C. Idempotency dan konkurensi**

12. Replay: panggilan kedua dengan key + payload sama → respons identik,
    `idempotent_replay=true`, `rpc_idempotency` tetap 1 baris, dan **tidak**
    mengonsumsi bukti PIN kedua (jumlah `pin_proofs` dengan `consumed_at`
    tidak bertambah).
13. Replay dengan payload berbeda (closing_cash lain) → `23505`.
14. Konkurensi dua tutup paralel (`Promise.all` dua key berbeda, dua bukti
    berbeda) → tepat satu sukses, satu gagal (`0A000`/`42501`); `cash_shifts`
    satu baris tertutup; `rpc_idempotency` satu baris; entri
    `cash_variance` di ledger tidak dobel.
15. Konkurensi dua tutup dengan **key sama** → satu sukses, satu replay
    (respons sama), satu baris idempotency.

**D. Izin**

16. Shift orang lain tanpa `shift.manage` (walau punya bukti `close_shift`) →
    `42501`.
17. Shift orang lain dengan `shift.manage` tetapi tanpa
    `manager_override_reason` → `23514`.
18. Shift orang lain dengan `shift.manage` + alasan + bukti
    `force_close_shift` → sukses; `store_activity_log.detail.pin_purpose =
    'force_close_shift'`.
19. `get_shift_close_report`: Kasir lain → `42501`; Kasir pemilik → sukses tanpa
    `ledger_check`; Manajer (`reports.view`) → sukses dengan `ledger_check`.
20. Shift beda toko → `P0002` (bukan `42501`, supaya tidak membocorkan
    keberadaan shift).

**E. Jalur lama tertutup**

21. `close_cash_shift_v2` → `0A000` (pesan upgrade), shift tetap `open`.
22. `close_cash_shift` 5 arg → `0A000`.
23. `close_cash_shift_legacy_internal` dipanggil `authenticated` → `42501`
    (tanpa grant).
24. `UPDATE cash_shifts SET status='closed'` langsung → `42501` (guard).
25. `INSERT cash_shifts` dengan `status='closed'` langsung → `42501`.
26. `anon` tidak punya EXECUTE pada v3/preview/get_report; `authenticated`
    punya.

**F. Isi laporan**

27. `payments`: tiga metode selalu ada; `count`/`gross`/`tax`/`net` cocok dengan
    transaksi yang di-seed (Cash 18.000 + EDC 36.000).
28. `expenses`: drawer dan non_drawer terpisah, rincian kategori/keterangan/
    pencatat benar; pengeluaran shift lain tidak ikut.
29. `items_sold`: hanya transaksi `completed`; transaksi `voided` tidak muncul;
    qty dan subtotal digabung per nama.
30. `voids`: void lokal dan void dari shift lain (`carried`) terpisah.
31. `tax`: `SUM(tax_amount)` benar saat pajak aktif; `0` saat tidak aktif.
32. `saved_orders_warning`: `held`/`draft`/`resumed` dihitung, `converted`
    tidak; `blocking=false`; `label` tepat sama dengan `'sudah tersinkron'`.
33. `transaction_count` sama dengan jumlah transaksi `completed`.
34. `preview_shift_close` tidak menulis apa pun: `pin_proofs`,
    `rpc_idempotency`, `store_activity_log`, `cash_shifts` tidak berubah; angka
    sama dengan hasil final kecuali `closed_at`/`closed_by`.
35. `preview_shift_close` untuk shift yang sudah tutup → `0A000`.

**G. Integritas**

36. `migration_integrity.test.mjs`: tambahkan
    `20261117000000_phase2_13_shift_close_report.sql` ke array `expected`.
37. Migration dapat dijalankan dua kali tanpa error (pola test PK-06a).
38. `build_fresh_setup.mjs`: tambahkan `close_cash_shift_v3`,
    `preview_shift_close`, `get_shift_close_report` ke `expectFns`.

### Dampak ke test yang sudah ada (harus ikut diubah)

Karena `close_cash_shift_v2` dijadikan stub, **10 titik panggil** di 4 berkas
test lokal harus pindah ke v3 + bukti PIN (angka dari `grep -rn 'closeShiftV2('`,
tanpa baris `import`):

| Berkas | Titik panggil |
|---|---:|
| `supabase/tests/phase2_cash_shift.test.mjs` | 5 |
| `supabase/tests/phase2_financial_ledger.test.mjs` | 2 |
| `supabase/tests/phase2_data_hardening.test.mjs` | 2 |
| `supabase/tests/phase2_shift_correction.test.mjs` | 1 |

Selain itu `supabase/tests/phase3_multi_register.test.mjs` memanggil
`close_cash_shift_v2` langsung lewat SQL di **4 tempat** (baris 374, 883, 1041,
1047), dan satu di antaranya menguji telemetri `phase3.v2_rpc_used`. Keempatnya
pindah ke `close_cash_shift_v3` (nama baru masuk daftar putih telemetri).

Skrip hosted `hosted_v2_register_test.mjs` (4 panggilan) dan
`hosted_phase3_enforce_test.mjs` (1 panggilan) juga memanggil v2. Keduanya
**tidak** dijalankan di Fase A, tetapi harus diperbarui sebelum smoke tulis
Fase B; dicatat di paket review.

### Test Flutter (dijalankan di Fase A, bukan test merah server)

| Berkas | Kasus |
|---|---|
| `test/features/cash_shift/shift_close_flow_test.dart` (baru) | PIN salah menampilkan sisa percobaan; PIN terkunci menampilkan menit; langkah hitung uang mewajibkan alasan saat selisih ≠ 0; pratinjau menampilkan dua centang; tombol final menonaktifkan diri saat `_saving` dan hanya memanggil RPC sekali walau ditekan dua kali; kegagalan cetak tidak membatalkan penutupan; error jaringan menampilkan pesan offline |
| `test/features/cash_shift/shift_close_report_view_test.dart` (baru) | Blok koreksi setelah tutup tampil terpisah; `report_available=false` menampilkan keterangan "ditutup sebelum PK-02" |
| `test/screens/pos/pos_open_shift_gate_test.dart` (baru) | Gate tampil saat `activeShiftProvider` null; tidak tampil saat ada shift milik pengguna; shift milik orang lain menampilkan info + tombol Tutup paksa hanya untuk `shift.manage`; layout HP dan tablet (portrait & landscape) tidak meluber |
| `test/features/cash_shift/cash_shift_screen_test.dart` (diubah) | Sheet tutup membuka alur baru (bukan form lama); tombol "Cetak ulang laporan" ada di sheet detail shift tertutup |
| `test/features/cash_shift/cash_shift_provider_test.dart` (diubah) | Repository memanggil `close_cash_shift_v3`, `preview_shift_close`, `get_shift_close_report`; tidak ada lagi panggilan `close_cash_shift_v2` |

---

## 8. Rencana Flutter

### 8.1 Berkas baru

| Berkas | Isi |
|---|---|
| `lib/features/cash_shift/models/shift_close_report.dart` | DTO `ShiftCloseReport` + sub-blok (`ShiftCloseCash`, `ShiftClosePayments`, `ShiftCloseExpenses`, `ShiftCloseItemsSold`, `ShiftCloseVoids`, `ShiftCloseSavedOrders`, `ShiftCloseTax`) dengan `fromJson` toleran (kunci hilang → 0/null, tidak melempar) |
| `lib/features/cash_shift/screens/shift_close_flow_sheet.dart` | Satu `StatefulWidget` dengan 4 langkah: **PIN** → **Hitung uang** → **Konfirmasi** → **Pratinjau** |
| `lib/features/cash_shift/widgets/shift_close_report_view.dart` | Tampilan laporan yang dipakai pratinjau **dan** cetak ulang (satu widget, dua pemakaian) |
| `lib/features/cash_shift/widgets/open_shift_sheet.dart` | Ekstraksi sheet buka shift yang ada (`_OpenShiftCard` → widget publik) supaya bisa dipakai gate POS tanpa menduplikasi |
| `lib/services/receipt/thermal_text_utils.dart` | `wrapText`, `padRow`, `centerWrapped`, `cols(paperSize)` diekstrak dari `receipt_bluetooth_printer.dart` |
| `lib/services/receipt/shift_close_report_printer.dart` | Cetak thermal 58/80 mm untuk laporan tutup kasir dan daftar barang terjual |
| `lib/services/shift_close_report_pdf_service.dart` | PDF A4 (pratinjau/cetak/simpan) untuk laporan + daftar barang terjual |

### 8.2 Berkas yang disentuh

| Berkas | Perubahan |
|---|---|
| `lib/features/cash_shift/repositories/cash_shift_repository.dart` | `previewClose()` → `preview_shift_close`; `closeShift()` → `close_cash_shift_v3` (kembalikan `close_report`); `fetchCloseReport()` → `get_shift_close_report`; hapus `close_cash_shift_v2` |
| `lib/features/cash_shift/providers/cash_shift_providers.dart` | `shiftCloseReportProvider` (family); aksi `previewClose`, `closeShift` v3; pemetaan error: `42501` "Verifikasi PIN diperlukan" → pesan PIN, `0A000` → "Perbarui aplikasi", error jaringan → "Tutup kasir membutuhkan koneksi internet" |
| `lib/features/cash_shift/screens/cash_shift_screen.dart` | `_CloseShiftSheet` diganti alur baru; `_ShiftDetailSheet` dapat tombol **Cetak ulang laporan** (dan **Cetak barang terjual**) memakai `get_shift_close_report`; blok koreksi setelah tutup tetap tampil terpisah |
| `lib/screens/pos/pos_screen.dart` | Gate "Buka Kasir" sebagai overlay di atas konten POS |
| `lib/services/receipt/receipt_bluetooth_printer.dart` | Hanya refactor: helper teks pindah ke `thermal_text_utils.dart`; perilaku cetak struk tidak berubah |

### 8.3 Alur tutup (T4)

`_CloseShiftSheet` sekarang membuka `ShiftCloseFlowSheet` dengan langkah:

1. **PIN.** `PinPad` (komponen PK-06a, 6 digit) → `PinRepository.verify(pin, purpose: 'close_shift')`
   (atau `'force_close_shift'` bila shift bukan milik pengguna dan pengguna
   punya `shift.manage`; alasan override diminta di langkah ini juga).
   PIN salah → pesan dari `PinCheckResult.message` (sisa percobaan / kunci 15
   menit), PIN pad bisa dicoba lagi.
2. **Hitung uang.** Field kas fisik + (bila selisih ≠ 0) alasan selisih wajib,
   catatan opsional. Angka "uang seharusnya" dari `shiftSummaryProvider`
   (server), bukan rumus lokal.
3. **Konfirmasi.** Ringkas: kas seharusnya, kas dihitung, selisih, alasan.
   Tombol "Lihat pratinjau laporan".
4. **Pratinjau.** Memanggil `preview_shift_close` (read-only, tanpa PIN) dan
   menampilkan `ShiftCloseReportView` + dua centang:
   - ☑ "Cetak laporan"
   - ☑ "Cetak barang/jasa terjual"
   Tombol **"Tutup Kasir"** final.

Tombol final:
- `_saving` guard + idempotency key dibuat **sekali** saat sheet dibuka
  (`Idempotency.newKey('shift-close')`) dan dipakai ulang untuk retry;
- memanggil v3 → respons memuat `close_report`;
- shift baru berstatus tutup **setelah** panggilan ini berhasil (bukan di
  langkah 1–3, karena 1–3 tidak menulis);
- bila centang aktif → cetak thermal dan/atau PDF dari `close_report` yang
  dikembalikan server (bukan dari state lokal), lalu tutup sheet;
- bila cetak gagal (printer mati), shift **tetap** tertutup dan pengguna diberi
  aksi "Cetak ulang dari riwayat shift" — jangan pernah menggagalkan penutupan
  karena printer.

Offline: v3 dan pratinjau butuh jaringan. Bila RPC gagal karena jaringan,
pesan jelas "Tutup kasir membutuhkan koneksi internet. Sambungkan perangkat lalu
coba lagi." dan shift tidak berubah. (Buka shift memang sudah online-only.)

PIN salah / terkunci: pakai `PinCheckResult.message`; jangan menampilkan kode
SQL mentah.

### 8.4 Gate "Buka Kasir" (T5)

Overlay di `PosScreen` (bukan rute baru), di atas konten POS yang diredupkan:

- Tampil bila **tidak ada shift terbuka milik pengguna pada register aktif**
  (`activeShiftProvider` → `null` atau `shift.openedBy != currentUserId`).
- Isi: "Halo {nama}, sudah siap menerima pesanan?" (`profileProvider` →
  `fullName`; fallback `'-'`), tombol **"Buka Kasir"** → membuka
  `OpenShiftSheet` (sheet buka shift yang sudah ada, diekstrak).
- Kasus khusus yang **wajib** ditangani karena aturan server: register hanya
  boleh punya satu shift terbuka (`idx_cash_shifts_one_open_per_register`) dan
  transaksi baru mensyaratkan `opened_by = auth.uid()`. Jadi bila ada shift
  terbuka milik **orang lain** di register itu, overlay menampilkan
  "Shift register ini sedang dibuka oleh {nama}." dengan dua jalan:
  - pemegang `shift.manage`: tombol "Tutup paksa" → alur tutup paksa (PIN
    `force_close_shift` + alasan);
  - selain itu: "Minta Manajer menutup shift itu." Tanpa jalan ini, Kasir akan
    melihat tombol Buka Kasir yang pasti gagal.
- Alasan blokir memakai ulang `checkoutRegisterShiftBlockReason(...)` yang
  sudah ada di `lib/screens/pos/cart_screen.dart` (baris 40–62) supaya pesan
  gate dan pesan saat bayar tidak saling bertentangan. Gate hanya menambah
  jalur keluar (Buka Kasir / Tutup paksa), bukan aturan baru.
- Layout: HP (overlay penuh, kartu di tengah, scroll bila tinggi layar kecil)
  dan tablet (kartu maks. lebar 480, POS tetap terlihat redup di belakang).
- Overlay tidak muncul saat `activeShiftProvider` masih `loading`, dan
  menampilkan state error dengan tombol "Coba lagi" bila gagal memuat.

### 8.5 Cetak (T6)

| Kebutuhan | Implementasi |
|---|---|
| Thermal 58 mm / 80 mm, laporan tutup kasir | `ShiftCloseReportPrinter.printBluetooth(report, settings)`; lebar kolom dari `settings.paperSize` (32/48), pola connect + izin yang sama dengan `ReceiptBluetoothPrinter` |
| Thermal, daftar barang/jasa terjual | `ShiftCloseReportPrinter.printItemsSoldBluetooth(report, settings)` — nama, qty, subtotal, plus total |
| PDF laporan (A4) | `ShiftCloseReportPdfService.export(report)` lewat `Printing.layoutPdf` (dialog cetak sistem + simpan PDF) |
| PDF daftar barang terjual | `ShiftCloseReportPdfService.exportItemsSold(report)` |
| Cetak ulang dari riwayat | `_ShiftDetailSheet` → `get_shift_close_report` → cetak memakai `close_report` beku + blok koreksi dicetak **di bagian bawah, berlabel "Koreksi setelah tutup"** dan tidak menyatu dengan angka beku |

Tidak menyalin merek atau tata letak Majoo: header hanya nama toko, alamat,
nomor shift, waktu buka/tutup, nama kasir; tanpa logo, tanpa warna merek
pesaing, tanpa teks promosi.

---

## 9. Ringkasan cetak: apa yang dicetak

**Laporan tutup kasir (thermal & PDF)**

```
{toko}
{alamat} · {telepon}
LAPORAN TUTUP KASIR
Shift {shift_number} · {register_name}
Kasir: {opened_by_name} → {closed_by_name}
Buka : {opened_at}
Tutup: {closed_at}
--------------------------------
Modal awal            Rp …
Pendapatan
  Cash   {n}x         Rp …
  EDC    {n}x         Rp …
  Transfer {n}x       Rp …
  Pajak               Rp …
Pengeluaran
  Dana laci           Rp …
    - {kategori}: {ket} Rp …
  Non-laci            Rp …
Kas
  Kas seharusnya      Rp …
  Kas dihitung        Rp …
  Selisih             Rp …   ({alasan})
Kas masuk / keluar    Rp … / Rp …
Pembatalan tunai      Rp … (shift lain: Rp …)
Transaksi selesai     {n}
Pesanan tersimpan (sudah tersinkron): {n} · Rp …
--------------------------------
{catatan}
```

**Daftar barang/jasa terjual**

```
BARANG & JASA TERJUAL
Shift {shift_number}
--------------------------------
{nama}                {qty} x   Rp …
...
--------------------------------
Total {qty} item       Rp …
```

Blok "Koreksi setelah tutup" hanya muncul pada cetak ulang bila
`post_close_corrections.count > 0`, dengan judul terpisah dan keterangan
"tidak mengubah laporan beku".

---

## 10. Dampak pemasangan

**Build aplikasi lama akan gagal menutup shift.** Build yang masih memanggil
`close_cash_shift_v2` menerima `0A000` dengan pesan "Upgrade aplikasi
diperlukan: tutup shift wajib memakai close_cash_shift_v3". Konsekuensi:

- Menutup shift **tidak bisa** dilakukan build lama. Membuka shift, mencatat
  transaksi, kas masuk/keluar, dan laporan lain tetap berjalan.
- Karena shift tidak bisa ditutup, register bisa "macet" pada shift yang
  panjang. Ini alasan urutan pemasangan wajib: **database dulu, aplikasi
  sesudahnya, di jendela waktu singkat** (mis. di luar jam operasional atau
  saat semua register sedang tutup).
- `complete_fresh_setup.sql` diregenerasi dari sumber (bukan diedit tangan),
  sehingga snapshot fresh ikut memuat v3 dan guard.

Urutan yang direncanakan:

1. **Fase A (lokal):** migration + RPC + Flutter + test. Tidak menyentuh hosted.
2. **Fase B (hosted, setelah "approve Fase B PK-02"):** Gate 0 lokal ulang →
   Gate 1 state read-only (history 25/25, daftar shift terbuka, hak v2 sebelum)
   → Gate 2 backup ke `D:\Etoong-db-backups\<timestamp>_pra_PK02` → Gate 3
   dry-run tepat satu migration → **STOP** menunggu "approve push".
3. **Push:** `supabase db push --remote --yes` (tanpa `db reset`/`repair`).
4. **Verifikasi pasca-push read-only:** history 26/26, signature v3/preview/
   get_report ada, v2 menjadi stub, grant anon 0, row count baseline
   (organizations 5, stores 5, profiles 7, auth.users 7, products 8,
   transactions 4, cash_shifts 2, employees 0).
5. **Smoke tulis** hanya setelah "approve smoke tulis" terpisah.
6. **Rilis build aplikasi baru** setelah DB terpasang.

Rollback: tidak ada rollback otomatis. Bila terjadi masalah, jalannya adalah
restore dari backup Gate 2 (bukan `migration repair`). Dicatat sebagai risiko
yang diterima.

---

## 11. Temuan di luar lingkup (dicatat, tidak dikerjakan)

1. **`report_phase3_client_capability` daftar putih kaku.** Menambah RPC baru
   selalu butuh `CREATE OR REPLACE` fungsi telemetri. Untuk PK-02 ini
   dikerjakan karena wajib (v3 perlu telemetri), tetapi pola "satu nama per
   RPC" akan terus berulang. Usul jangka panjang: satu baris per RPC di tabel
   konfigurasi. Tidak dikerjakan sekarang.
2. **`_friendly(Object error)` di `CashShiftActionsNotifier` memakai regex
   `message: (...)`.** Rapuh terhadap perubahan format error PostgREST dan
   tidak membedakan `42501` dari `0A000`. Untuk PK-02 saya menambah pemetaan
   berbasis kode SQL khusus alur tutup; pembersihan menyeluruh di luar lingkup.
3. **Hapus pengeluaran masih `DELETE` langsung dari klien**
   (`rekap_kas_repository.dart`). Trigger `guard_expense_drawer_refund` sudah
   mengembalikan kas, tetapi tidak ada RPC/idempotency, dan penghapusan setelah
   shift tutup menempel sebagai koreksi setelah tutup. Perapian ke RPC masuk
   PK-04a (`expenses.manage`).
4. **`reset_user_pin` masih memakai `attendance.manage`**, bukan izin PIN
   khusus. Sudah tercatat di PK-06a; belum ditutup.
5. **`must_change` belum menggerbang router** (PIN awal wajib ganti). Masih
   terbuka dari PK-06a; menyentuh alur tutup kasir secara tidak langsung
   (pengguna bisa menutup shift dengan PIN yang seharusnya sudah diganti).
6. **Bukti PIN belum dipasang di void dan tutup paksa lain.** PK-02 memasang
   `close_shift`/`force_close_shift`; `void_transaction` masih menerima bukti
   tetapi belum diwajibkan oleh RPC void. Menutup `D-13` butir step-up secara
   penuh perlu paket terpisah.
7. **`saved_orders` di server hanya memuat pesanan tersinkron.** Peringatan
   "pesanan tersimpan" tidak bisa melihat pesanan yang masih lokal di
   perangkat. Ini keterbatasan nyata, bukan bug PK-02; label "sudah
   tersinkron" dipakai supaya tidak menyesatkan.
8. **Skrip hosted lama memanggil `close_cash_shift_v2`**
   (`hosted_v2_register_test.mjs` 4 panggilan,
   `hosted_phase3_enforce_test.mjs` 1 panggilan). Harus diperbarui sebelum
   smoke Fase B, dan `hosted_phase3_enforce_test.mjs` yang mengunci perilaku v2
   perlu ditinjau ulang. Tidak dijalankan di Fase A.

---

## 12. Keterbatasan yang akan dilaporkan apa adanya

- PGlite memakai shim `extensions.crypt(pin, salt) → pin`. Test PIN lokal
  **tidak** menguji bcrypt, hanya alur dan kontrak.
- PGlite berjalan satu koneksi: test konkurensi (`Promise.all`) menguji
  serialisasi di dalam satu sesi, bukan isolasi `FOR UPDATE` antar koneksi
  nyata. Konkurensi nyata diuji di hosted pada Fase B.
- Laporan belum diuji pada printer thermal fisik; hanya pada level unit/format
  teks dan PDF. Tidak ada klaim "device tested".
- Status yang boleh diklaim setelah Fase A: `implemented` dan
  `verified locally`. Bukan `device tested`, `UAT passed`, atau
  `production ready`.

---

## 13. Yang dibutuhkan dari PO sebelum Fase A

1. **Keputusan butir 4:** opsi (a), (b), atau (c) untuk TTL bukti PIN.
   Rekomendasi penyusun: **(b)** — 10 menit untuk `close_shift` dan
   `force_close_shift`, 60 detik untuk tujuan lain.
2. Konfirmasi butir 1–3 (penyimpanan laporan, kontrak RPC, penutupan jalur
   lama) atau koreksi.
3. Konfirmasi perilaku gate saat register punya shift terbuka milik orang lain
   (bagian 8.4): tampilkan info + "Tutup paksa" untuk `shift.manage`, bukan
   tombol Buka Kasir yang pasti gagal.
4. Konfirmasi bahwa perubahan 10 titik panggil helper test + 4 panggilan SQL
   langsung di `phase3_multi_register` + 5 panggilan skrip hosted ke v3
   termasuk lingkup PK-02.
