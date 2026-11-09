# Laporan Security Hardening & Schema Drift Forward-Fix Supabase Etoong Dev

**Tanggal:** 8 November 2026  
**Target Proyek:** Supabase Etoong Dev (`yxqfxlcduvbfbfyrpvbg`)  
**Workspace:** `D:\Etoong`  
**Branch:** `feat/phase2-multibranch` (HEAD: `9fb90abb4e240576b01b3caa1c8a886502da4ddf`)  
**Status Eksekusi:** LOKAL VERIFIED & BACKED UP — DEPLOYMENT HOSTED MENUNGGU PERSETUJUAN (BLOCKED)

---

## 1. Ringkasan Eksekutif & Status

Audit integritas pasca-migrasi staged membuktikan keberadaan drift keamanan dan skema pada instans hosted Supabase Etoong Dev:
1. **Paparan Izin Tulis:** Relasi `transactions` dan `transaction_items` memiliki permission DML `INSERT, UPDATE, DELETE` serta kebijakan RLS tulis yang terbuka bagi role API (`authenticated` dan `anon`), bertentangan dengan arsitektur di mana mutasi finansial dan stok hanya boleh terjadi secara atomik melalui SECURITY DEFINER RPC.
2. **Ekskalasi Privilege Organisasi:** Lima RPC mutasi organisasi/cabang dapat dieksekusi oleh `PUBLIC` dan `anon`. Tabel manajemen organisasi terbuka untuk DML langsung.
3. **Information Disclosure pada Helper Autorisasi:** Empat fungsi helper autorisasi (`can_access_store`, `store_role_of`, `has_store_permission`, `organization_role_of`) mengizinkan pengecekan arbitrer untuk UUID pengguna lain, membuka celah enumerasi peran dan akses cabang.
4. **Kebijakan RLS Toko Usang:** Kebijakan `Store can create own store` dan `Store can update own store` masih aktif di tabel `stores`, menduplikasi dan mengaburkan kontrol RBAC cabang.
5. **Drift Constraint, Trigger, & Index:** Lima CHECK constraint finansial/pajak tidak aktif; trigger penjaga tanggal pengeluaran `guard_expense_today()` hilang; index unique kehadiran harian belum diterapkan.

Solusi diterapkan secara **forward-only** melalui migrasi timestamped tunggal:
`supabase/migrations/20261108000000_phase2_07_security_forward_fix.sql`

Seluruh verifikasi lokal (TDD RED→GREEN, 114 test PGlite, 108 test Flutter, snapshot fresh setup, smoke fungsional, replay test, backup read-only hosted, dan restore rehearsal PGlite) **100% PASS**.

Tidak ada mutasi skema atau data yang dijalankan pada database remote. Database remote berada pada status terisolasi, utuh, dan siap dideploy setelah review formal disetujui.

---

## 2. Lingkungan & Target Eksekusi

| Parameter | Nilai Terverifikasi | Catatan |
|---|---|---|
| Working Directory | `D:\Etoong` | Workspace utama, tanpa worktree sekunder |
| Git Branch | `feat/phase2-multibranch` | HEAD `9fb90ab`, tidak berpindah ke Phase 3 |
| Supabase CLI | `v3.0.0` (Scoop shim) | Remote access via pooler/API resmi (rekonsiliasi: catatan v2.75.0 berasal dari referensi runbook lama) |
| Supabase Project Name | `Etoong Dev` | Environment: `production` (penamaan tier Supabase) |
| Supabase Project Ref | `yxqfxlcduvbfbfyrpvbg` | Terhubung resmi (`supabase link`) |
| Platform Host | Windows 11 (win32 x64) | Pengujian PGlite lokal via WASM Node.js |
| Status Migrasi Remote | 14 applied / 1 pending | Pending: `20261108000000_phase2_07_security_forward_fix.sql` |

---

## 3. Analisis Drift Keamanan Hosted (Kategori A – E)

Audit mendalam terhadap katalog PostgreSQL hosted (`pg_class`, `pg_proc`, `pg_policies`, `pg_constraint`, `pg_indexes`, `information_schema`) mengidentifikasi lima kategori drift:

### A. Direct Table Access pada Transaksi (High Risk)
- **Temuan:** `public.transactions` dan `public.transaction_items` memiliki grant tabel `anon=arwdDxtm`, `authenticated=arwdDxtm`. Selain itu, terdapat 3 kebijakan permissive RLS:
  - `Store can create transactions` (INSERT)
  - `Store can update transactions` (UPDATE)
  - `Store can insert transaction items` (INSERT)
- **Dampak Keamanan:** Pengguna terautentikasi dapat melakukan `INSERT` transaksi langsung melalui API PostgREST tanpa memotong stok di `products`, membypass mutasi `stock_movements`, memalsukan invoice, mengabaikan shift kasir, atau mengubah status transaksi tanpa jejak audit void.
- **Remediasi:** Cabut seluruh hak DML (`INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER`) dari `PUBLIC`, `anon`, dan `authenticated`. Hapus ketiga policy RLS tulis. Berikan hanya hak `SELECT` kepada `authenticated` (dikontrol RLS store scoping).

### B. Otorisasi Fungsi Mutasi Organisasi (High Risk)
- **Temuan:** Fungsi RPC manajemen organisasi:
  - `update_organization_profile(UUID, TEXT)`
  - `update_branch_profile(UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN)`
  - `set_branch_active(UUID, BOOLEAN)`
  - `upsert_organization_member(UUID, TEXT, TEXT)`
  - `deactivate_organization_member(UUID, UUID)`
  memiliki default grant EXECUTE untuk `PUBLIC` dan `anon`.
- **Dampak Keamanan:** Walaupun di dalam fungsi terdapat klausa `v_actor := auth.uid()`, mengizinkan role anon memanggil fungsi ini membuang siklus komputasi DB dan memperluas attack surface RPC.
- **Remediasi:** Eksekusi `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon` dan pastikan eksplisit `GRANT EXECUTE ... TO authenticated`.

### C. Direct DML pada Tabel Organisasi (Medium Risk)
- **Temuan:** `organizations` dan `organization_members` memiliki grant DML untuk role API. Tabel `organization_backfill_issues` yang menyimpan log anomali backfill berpotensi diakses API roles.
- **Dampak Keamanan:** Risiko bypass business logic penambahan member cabang atau pembuatan organisasi tanpa validasi limit multitenant.
- **Remediasi:** Cabut seluruh DML dari role API pada `organizations` dan `organization_members`. Sisakan `SELECT` untuk `authenticated` dengan penjagaan RLS. Cabut seluruh hak akses dari `organization_backfill_issues` bagi `PUBLIC, anon, authenticated` (hanya `service_role` dan superuser yang dapat mengakses).

### D. Information Disclosure via Helper Autorisasi (Medium Risk)
- **Temuan:** Fungsi helper:
  - `organization_role_of(UUID, UUID)`
  - `can_access_store(UUID, UUID)`
  - `store_role_of(UUID, UUID)`
  - `has_store_permission(UUID, TEXT, UUID)`
  menerima parameter arbitrer `p_user_id`.
- **Dampak Keamanan:** Penyerang dengan token kasir dapat memanggil `can_access_store(branch_id, victim_user_id)` atau `store_role_of(branch_id, victim_user_id)` untuk memetakan seluruh hierarki hak akses dan keanggotaan pengguna lain dalam sistem.
- **Remediasi:**
  1. Buat versi privat berkedok `SECURITY DEFINER` (`private_organization_role_of`, `private_can_access_store`, `private_store_role_of`, `private_has_store_permission`) dengan hak eksekusi hanya untuk `service_role`/internal (dicabut dari `PUBLIC, anon, authenticated`).
  2. Perbarui implementasi fungsi publik agar menolak pengecekan ID selain `auth.uid()`. Jika `p_user_id` dioper dan nilainya `IS DISTINCT FROM auth.uid()`, fungsi secara aman mengembalikan `NULL` atau `FALSE`.
  3. Perbarui `set_branch_active` agar memanggil `private_can_access_store` saat merelokasi kasir terdampak ke cabang fallback.

### E. Drift Integritas Data, Trigger, & Index (Low-to-Medium Risk)
- **Temuan:**
  - Lima CHECK constraint kritis hilang di hosted: `stores_tax_rate_range`, `transactions_discount_non_negative`, `transactions_payment_method_check`, `transactions_status_check`, dan `transaction_items_discount_non_negative`.
  - Trigger `guard_expense_today` pada `daily_expenses` hilang, memungkinkan penipuan tanggal expense retroaktif dan modifikasi baris pengeluaran.
  - Tabel `attendance_records` di remote memiliki kolom tambahan kompatibel (`date`, `status`), namun belum memiliki UNIQUE constraint kehadiran satu kali per hari Jakarta (`idx_attendance_one_per_day`) dan index pencarian `(store_id, clock_in)`.
- **Remediasi:** Tambahkan constraint via `NOT VALID` lalu `VALIDATE CONSTRAINT` demi menghindari downtime lock; pulihkan trigger `guard_expense_today`; buat unique partial index kehadiran dan store-clockin index. Pertahankan kolom `date` dan `status` tanpa mengubah skema tabel.

---

## 4. Audit Lapisan Aplikasi (Flutter Codebase)

Audit statis menggunakan Codebase Memory Graph dan ripgrep pada direktori `lib/` membuktikan bahwa klien Flutter **tidak pernah menulis langsung** ke tabel transaksi:

1. **Titik Akses Tabel Transaksi:**
   - `lib/services/transaction_service.dart`:
     - Line 53: memanggil RPC `create_transaction_with_items` untuk penjualan baru.
     - Line 87: memanggil RPC `convert_held_order_to_sale` untuk checkout pesanan tersimpan.
     - Line 110: memanggil RPC `void_transaction` untuk pembatalan transaksi.
     - Line 132: query SELECT `.from(SupaTables.transactions).select(...)` untuk riwayat dan reporting.
   - `lib/features/rekap_kas/repositories/rekap_kas_repository.dart`:
     - Line 234: query SELECT `.from(SupaTables.transactions).select(...)` untuk ringkasan kas transaksi tunai/EDC.
   - `lib/screens/dashboard/widgets/transaction_detail_sheet.dart`:
     - Line 567: memanggil method service yang memicu RPC `void_transaction`.

2. **Titik Akses Tabel Item Transaksi:**
   - Tidak ada baris kode di `lib/` yang menjalankan `.from(SupaTables.transactionItems).insert(...)`, `.update(...)`, atau `.delete(...)`.
   - Seluruh mutasi `transaction_items` didelegasikan ke dalam fungsi transaksi atomik di PostgreSQL.

**Kesimpulan Audit:** Penutupan hak DML tabel `transactions` dan `transaction_items` bagi role `authenticated` **100% kompatibel dan tidak mematahkan fungsionalitas aplikasi Flutter**.

---

## 5. Desain Migrasi Forward-Only

File migrasi dirancang dengan prinsip:
- **Nama File:** `supabase/migrations/20261108000000_phase2_07_security_forward_fix.sql`
- **Timestamp Version:** `20261108000000` (lebih baru dari `20261106000200_phase2_organization_multibranch.sql`).
- **Forward-Only & Data-Preserving:** Tidak ada perintah `DROP TABLE`, `TRUNCATE`, atau rewrite baris historis.
- **Zero Downtime Lock:** Menggunakan klausa `ADD CONSTRAINT ... NOT VALID` diikuti `VALIDATE CONSTRAINT` terpisah agar tabel tidak terkena `ACCESS EXCLUSIVE` lock berkepanjangan selama table scan.
- **Idempoten & Replay-Safe:** Menggunakan `DROP POLICY IF EXISTS`, `CREATE OR REPLACE FUNCTION`, `IF NOT EXISTS` pada constraints dan index, serta `DROP TRIGGER IF EXISTS` sebelum pembuatan trigger.

---

## 6. Spesifikasi DDL/DML & Revokasi Lengkap

Isi operasional migrasi `20261108000000_phase2_07_security_forward_fix.sql`:

```sql
-- 1. Penutupan Direct Writes Transaksi untuk API Roles
DROP POLICY IF EXISTS "Store can create transactions" ON public.transactions;
DROP POLICY IF EXISTS "Store can update transactions" ON public.transactions;
DROP POLICY IF EXISTS "Store can insert transaction items" ON public.transaction_items;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.transactions, public.transaction_items
  FROM PUBLIC, anon, authenticated;
REVOKE SELECT
  ON TABLE public.transactions, public.transaction_items
  FROM PUBLIC, anon;
GRANT SELECT
  ON TABLE public.transactions, public.transaction_items
  TO authenticated;

-- 2. Pembatasan Privilege Organisasi & Anggota
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.organizations, public.organization_members
  FROM PUBLIC, anon, authenticated;
REVOKE SELECT
  ON TABLE public.organizations, public.organization_members
  FROM PUBLIC, anon;
GRANT SELECT
  ON TABLE public.organizations, public.organization_members
  TO authenticated;

REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.organization_backfill_issues
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.update_organization_profile(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_branch_profile(UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_branch_active(UUID, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_organization_member(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deactivate_organization_member(UUID, UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_organization_member(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_organization_member(UUID, UUID) TO authenticated;

-- 3. Pencabutan Kebijakan Store Legacy
DROP POLICY IF EXISTS "Store can create own store" ON public.stores;
DROP POLICY IF EXISTS "Store can update own store" ON public.stores;

-- 4. Pemisahan Helper Internal vs Publik (Anti-Probing)
CREATE OR REPLACE FUNCTION public.private_organization_role_of(p_organization_id UUID, p_user_id UUID)
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT om.role FROM public.organization_members om
  WHERE om.organization_id = p_organization_id AND om.user_id = p_user_id AND om.is_active LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.private_can_access_store(p_store_id UUID, p_user_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT COALESCE(EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = p_store_id AND s.is_active AND p_user_id IS NOT NULL AND (
      s.owner_id = p_user_id
      OR EXISTS (SELECT 1 FROM public.organization_members om WHERE om.organization_id = s.organization_id AND om.user_id = p_user_id AND om.is_active AND om.role IN ('owner', 'admin'))
      OR EXISTS (SELECT 1 FROM public.store_members sm WHERE sm.store_id = s.id AND sm.user_id = p_user_id AND sm.is_active)
    )
  ), FALSE);
$$;

CREATE OR REPLACE FUNCTION public.private_store_role_of(p_store_id UUID, p_user_id UUID)
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE
    WHEN p_user_id IS NULL OR NOT s.is_active THEN NULL
    WHEN s.owner_id = p_user_id THEN 'owner'
    WHEN EXISTS (SELECT 1 FROM public.organization_members om WHERE om.organization_id = s.organization_id AND om.user_id = p_user_id AND om.is_active AND om.role IN ('owner', 'admin')) THEN 'owner'
    ELSE (SELECT sm.role FROM public.store_members sm WHERE sm.store_id = s.id AND sm.user_id = p_user_id AND sm.is_active LIMIT 1)
  END FROM public.stores s WHERE s.id = p_store_id;
$$;

CREATE OR REPLACE FUNCTION public.private_has_store_permission(p_store_id UUID, p_permission TEXT, p_user_id UUID)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  WITH effective_role AS (SELECT public.private_store_role_of(p_store_id, p_user_id) AS role)
  SELECT COALESCE((SELECT role FROM effective_role) = 'owner' OR EXISTS (
    SELECT 1 FROM effective_role er JOIN public.store_role_permissions rp ON rp.role = er.role WHERE rp.permission = p_permission
  ), FALSE);
$$;

REVOKE ALL ON FUNCTION public.private_organization_role_of(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_can_access_store(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_store_role_of(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_has_store_permission(UUID, TEXT, UUID) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.organization_role_of(p_organization_id UUID, p_user_id UUID DEFAULT NULL)
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN NULL
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN NULL
    ELSE public.private_organization_role_of(p_organization_id, auth.uid())
  END;
$$;

CREATE OR REPLACE FUNCTION public.can_access_store(p_store_id UUID, p_user_id UUID DEFAULT NULL)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN FALSE
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN FALSE
    ELSE public.private_can_access_store(p_store_id, auth.uid())
  END;
$$;

CREATE OR REPLACE FUNCTION public.store_role_of(p_store_id UUID, p_user_id UUID DEFAULT NULL)
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN NULL
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN NULL
    ELSE public.private_store_role_of(p_store_id, auth.uid())
  END;
$$;

CREATE OR REPLACE FUNCTION public.has_store_permission(p_store_id UUID, p_permission TEXT, p_user_id UUID DEFAULT NULL)
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN FALSE
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN FALSE
    ELSE public.private_has_store_permission(p_store_id, p_permission, auth.uid())
  END;
$$;

REVOKE ALL ON FUNCTION public.organization_role_of(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_store(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.store_role_of(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.organization_role_of(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_store(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.store_role_of(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) TO authenticated;

-- Perbarui set_branch_active menggunakan private_can_access_store
CREATE OR REPLACE FUNCTION public.set_branch_active(p_store_id UUID, p_is_active BOOLEAN)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_name TEXT;
BEGIN
  IF v_actor IS NULL THEN RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501'; END IF;
  SELECT s.organization_id, s.name INTO v_organization, v_name FROM public.stores s WHERE s.id = p_store_id FOR UPDATE;
  IF v_organization IS NULL OR COALESCE(public.organization_role_of(v_organization, v_actor), '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF p_store_id = public.current_store_id() THEN RAISE EXCEPTION 'Branch aktif saat ini tidak dapat dinonaktifkan' USING ERRCODE = '23514'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.stores s WHERE s.organization_id = v_organization AND s.id <> p_store_id AND s.is_active) THEN
      RAISE EXCEPTION 'Organisasi harus memiliki minimal satu branch aktif' USING ERRCODE = '23514';
    END IF;
  END IF;
  UPDATE public.stores SET is_active = COALESCE(p_is_active, FALSE), updated_at = timezone('utc'::text, now()) WHERE id = p_store_id;
  IF NOT COALESCE(p_is_active, FALSE) THEN
    UPDATE public.profiles p SET store_id = (
      SELECT s.id FROM public.stores s WHERE s.organization_id = v_organization AND s.is_active AND public.private_can_access_store(s.id, p.id) ORDER BY s.created_at, s.id LIMIT 1
    ) WHERE p.store_id = p_store_id;
  END IF;
  RETURN jsonb_build_object('id', p_store_id, 'name', v_name, 'is_active', COALESCE(p_is_active, FALSE));
END;
$$;

REVOKE ALL ON FUNCTION public.set_branch_active(UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN) TO authenticated;

-- 5. Pemulihan CHECK Constraints & Attendance Indexes
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = 'public.stores'::regclass AND conname = 'stores_tax_rate_range') THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_tax_rate_range CHECK (tax_rate >= 0 AND tax_rate <= 100) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = 'public.transactions'::regclass AND conname = 'transactions_discount_non_negative') THEN
    ALTER TABLE public.transactions ADD CONSTRAINT transactions_discount_non_negative CHECK (discount_amount >= 0) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = 'public.transactions'::regclass AND conname = 'transactions_payment_method_check') THEN
    ALTER TABLE public.transactions ADD CONSTRAINT transactions_payment_method_check CHECK (payment_method IN ('Cash', 'EDC', 'Transfer')) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = 'public.transactions'::regclass AND conname = 'transactions_status_check') THEN
    ALTER TABLE public.transactions ADD CONSTRAINT transactions_status_check CHECK (status IN ('completed', 'voided')) NOT VALID;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = 'public.transaction_items'::regclass AND conname = 'transaction_items_discount_non_negative') THEN
    ALTER TABLE public.transaction_items ADD CONSTRAINT transaction_items_discount_non_negative CHECK (discount_amount >= 0) NOT VALID;
  END IF;
END $$;

ALTER TABLE public.stores VALIDATE CONSTRAINT stores_tax_rate_range;
ALTER TABLE public.transactions VALIDATE CONSTRAINT transactions_discount_non_negative;
ALTER TABLE public.transactions VALIDATE CONSTRAINT transactions_payment_method_check;
ALTER TABLE public.transactions VALIDATE CONSTRAINT transactions_status_check;
ALTER TABLE public.transaction_items VALIDATE CONSTRAINT transaction_items_discount_non_negative;

CREATE UNIQUE INDEX IF NOT EXISTS idx_attendance_one_per_day
  ON public.attendance_records (employee_id, ((clock_in AT TIME ZONE 'Asia/Jakarta')::DATE));

CREATE INDEX IF NOT EXISTS idx_attendance_store_clockin
  ON public.attendance_records (store_id, clock_in);

-- 6. Pemulihan Trigger Integritas Daily Expense
CREATE OR REPLACE FUNCTION public.guard_expense_today()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY INVOKER SET search_path = pg_catalog, public AS $$
DECLARE
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.expense_date := v_today;
    IF NEW.created_by IS NULL THEN NEW.created_by := auth.uid(); END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.expense_date <> v_today THEN RAISE EXCEPTION 'Hanya pengeluaran hari ini yang bisa dihapus'; END IF;
    RETURN OLD;
  ELSIF TG_OP = 'UPDATE' THEN
    RAISE EXCEPTION 'Pengeluaran tidak bisa diubah';
  END IF;
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_expense_today() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.guard_expense_today() TO authenticated;

DROP TRIGGER IF EXISTS guard_expense_today ON public.daily_expenses;
CREATE TRIGGER guard_expense_today
  BEFORE INSERT OR UPDATE OR DELETE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.guard_expense_today();
```

---

## 7. Analisis Lock & Deployment Safety (PostgreSQL)

| Operasi | Jenis Lock PostgreSQL | Potensi Konflik & Blocking | Mitigasi yang Diterapkan |
|---|---|---|---|
| `REVOKE` / `GRANT` tabel | `AccessExclusiveLock` pada katalog (`pg_class`) | Memblokir semua concurrent read & write pada tabel target selama DDL dieksekusi. Jika ada transaksi aktif yang sedang berjalan, operasi ini mengantre di belakangnya. | Operasi katalog berlangsung singkat; jalankan saat traffic rendah untuk menghindari antrean lock. |
| `DROP POLICY` | `AccessExclusiveLock` pada tabel target | Memblokir concurrent queries pada tabel `transactions`, `transaction_items`, dan `stores`. | Menggunakan `IF EXISTS` dan eksekusi katalog cepat. |
| `CREATE OR REPLACE FUNCTION` | `ShareRowExclusiveLock` pada `pg_proc` | Tidak memblokir pembacaan tabel aplikasi; hanya memblokir eksekusi DDL concurrent pada fungsi yang sama. | Definisi fungsi atomik. |
| `ALTER TABLE ... ADD CONSTRAINT ... NOT VALID` | `ShareRowExclusiveLock` pada tabel | Memblokir concurrent write (`INSERT`, `UPDATE`, `DELETE`) selama akuisisi DDL, namun **tidak memindai seluruh baris tabel**. | Klausa `NOT VALID` memangkas waktu akuisisi lock menjadi instan. |
| `ALTER TABLE ... VALIDATE CONSTRAINT` | `ShareUpdateExclusiveLock` | Mengizinkan concurrent read & write (`SELECT`, `INSERT`, `UPDATE`), namun memblokir DDL lain dan `VACUUM`. | Volume hosted sangat kecil (2 transaksi, 7 items), pemindaian selesai dalam hitungan milidetik. |
| `CREATE INDEX IF NOT EXISTS` | `ShareLock` | Memblokir concurrent write (`INSERT`, `UPDATE`, `DELETE`) pada `attendance_records` selama proses pembuatan index. | Tabel `attendance_records` remote saat ini kosong (0 baris), sehingga pembuatan index selesai instan. |

**Catatan Keamanan Deployment & Downtime:**
- **Tidak ada jaminan zero downtime mutlak atau estimasi durasi pasti.** PostgreSQL tetap membutuhkan `AccessExclusiveLock` sejenak pada beberapa tabel bisnis (`transactions`, `stores`). Apabila ada transaksi kasir yang sedang menggantung (uncommitted transaction) di remote saat migrasi dijalankan, DDL akan menunggu dan menahan request berikutnya.
- **Rekomendasi Operasional:** Jalankan deployment di luar jam sibuk kasir/toko, atau saat kasir tidak sedang memproses transaksi aktif, untuk meminimalkan lock contention.

---

## 8. Kompatibilitas Data Eksisting & Bukti Precheck Hosted

Query precheck read-only dijalankan langsung terhadap instance hosted (`yxqfxlcduvbfbfyrpvbg`) untuk memastikan tidak ada baris yang melanggar constraint baru:

```sql
SELECT
  (SELECT count(*) FROM public.transactions) AS transactions,
  (SELECT count(*) FROM public.transaction_items) AS transaction_items,
  (SELECT count(*) FROM public.attendance_records) AS attendance_records,
  (SELECT count(*) FROM public.stores) AS stores,
  (SELECT count(*) FROM public.organization_members) AS organization_members,
  (SELECT count(*) FROM public.organizations) AS organizations,
  (SELECT count(*) FROM (
     SELECT employee_id, ((clock_in AT TIME ZONE 'Asia/Jakarta')::date), count(*)
     FROM public.attendance_records
     GROUP BY employee_id, ((clock_in AT TIME ZONE 'Asia/Jakarta')::date)
     HAVING count(*) > 1
   ) d) AS duplicate_attendance_days,
  (SELECT count(*) FROM public.stores WHERE tax_rate < 0 OR tax_rate > 100) AS invalid_tax_rate,
  (SELECT count(*) FROM public.transactions WHERE discount_amount < 0) AS negative_transaction_discount,
  (SELECT count(*) FROM public.transaction_items WHERE discount_amount < 0) AS negative_item_discount,
  (SELECT count(*) FROM public.transactions WHERE payment_method NOT IN ('Cash','EDC','Transfer')) AS invalid_payment_method,
  (SELECT count(*) FROM public.transactions WHERE status NOT IN ('completed','voided')) AS invalid_status;
```

**Hasil Precheck Hosted Aktual:**
```csv
transactions,transaction_items,attendance_records,stores,organization_members,organizations,duplicate_attendance_days,invalid_tax_rate,negative_transaction_discount,negative_item_discount,invalid_payment_method,invalid_status
2,7,0,4,4,4,0,0,0,0,0,0
```

- Baris data transaksi: 2 baris valid (keduanya status `completed`, payment method `Cash`).
- Baris item transaksi: 7 baris valid (seluruh discount non-negatif).
- Kehadiran ganda: 0 baris duplikat.
- Pelanggaran validasi: **0 across all checks**. Migrasi dapat divalidasi dengan aman tanpa penolakan DDL.

---

## 9. Jaminan Replay & Idempotensi

1. **Replay Migrasi:** Pengujian replay ganda diuji dalam `security_forward_fix.test.mjs` (test case `security forward-fix migration replay aman`). Eksekusi file SQL berkali-kali pada skema yang sudah mengaplikasikan perbaikan tidak menghasilkan error `already exists` atau `does not exist`.
2. **Idempotensi Penjualan & Shift:** Seluruh mekanisme RPC (`create_transaction_with_items`, `open_cash_shift`, `close_cash_shift`, `receive_goods`) tetap menjaga konsistensi tabel `rpc_idempotency`. Retrying request dengan `idempotency_key` yang sama mengembalikan payload yang identik tanpa memotong stok dua kali atau menggandakan pergerakan shift.

---

## 10. Bukti Pengujian TDD & Regresi Lengkap

### A. Node.js & PGlite Database Test Suite (114/114 PASS)
Perintah: `npm test` di direktori `supabase/tests`

```
> test
> node --test migration_integrity.test.mjs phase0_security.test.mjs phase1_legacy_account_repair.test.mjs phase1b_saved_order_sync.test.mjs phase2_rbac.test.mjs phase2_organization_branch.test.mjs phase2_ledger.test.mjs phase2_purchasing.test.mjs phase2_opname.test.mjs phase2_cash_shift.test.mjs phase3_saved_orders.test.mjs security_forward_fix.test.mjs

✔ setiap migration memakai versi 14 digit dan nama valid
✔ versi migration unik (tidak ada collision untuk Supabase CLI)
✔ legacy SQL tidak lagi berada di folder migrations
✔ urutan migration sesuai dependency yang terverifikasi
✔ setiap migration tidak kosong dan tidak memakai placeholder
✔ legacy SQL terarsip lengkap dan bukan migration
✔ build fresh mereferensikan seluruh migration dan legacy yang ada
✔ Phase 0 security: tenant binding profil tidak dapat diubah client
✔ Phase 0 security: kasir tidak dapat CRUD produk langsung (INSERT, UPDATE, DELETE ditolak)
✔ repairs legacy account links without moving operational data
✔ requires incomplete legacy stores to complete business onboarding
✔ completed legacy onboarding remains ready on migration rerun
✔ Phase 1B sync: identical replay and timeout recovery return one durable receipt
✔ Phase 1B sync: operation id cannot be replayed with a different payload
✔ Phase 1B sync: concurrent identical requests create one order
✔ Phase 1B sync: stale update produces a durable conflict receipt
✔ Phase 1B sync: delete is a replay-safe tombstone
✔ Phase 1B sync: authenticated access is permission and tenant isolated
✔ P2-09/10 shift: rekonsiliasi tunai vs non-tunai (T12)
✔ P2-10 shift: otorisasi dan isolasi
✔ P2-03 ledger: setiap checkout/void menghasilkan tepat satu event
✔ P2-03 ledger: otorisasi & penjagaan jalur tulis stok
✔ P2-07/T08: penjualan setelah hitung tidak dihapus oleh posting (delta)
✔ P2-07/T09/T10: concurrency, approval, dan penolakan posting
✔ P2-07 kompatibilitas: finalize_stock_opname klien lama tidak menghapus penjualan
✔ Phase 2 organization: legacy stores milik owner yang sama memakai satu organization
✔ Phase 2 branch: owner membuat dan memilih branch, role branch lain tetap dibatasi
✔ Phase 2 security: profile pointer, revocation, dan RLS tetap default-deny
✔ Phase 2 membership: cashier kedua ditolak dan backfill replay tidak duplikat
✔ Phase 2 management: hanya owner organisasi mengubah profil dan status branch
✔ Phase 2 staff bootstrap: assignment aman membuka branch siap tanpa owner onboarding
✔ Phase 2 organization membership: owner dapat menunjuk admin tanpa self-escalation
✔ P2-04/05 pembelian: draft tidak menambah stok, penerimaan parsial tepat sekali
✔ P2-04/05 pembelian: otorisasi & koreksi
✔ P2-01 RBAC: matriks izin ditegakkan server
✔ P2-01 RBAC: isolasi lintas toko
✔ P3-02 saved orders: multi-device, version concurrency, and convert-to-sale
✔ P3-02 checkout saved order atomik dan idempoten
✔ security forward-fix: direct transaction writes ditutup, RPC sale tetap atomik
✔ security forward-fix: organization RPC dan table grants least-privilege
✔ security forward-fix: helper authorization tidak dapat mem-probe user lain
✔ security forward-fix: branch deactivation merelokasi multi-member dan izin org konsisten
✔ security forward-fix: policy store legacy hilang dan RPC management tetap bekerja
✔ security forward-fix: constraint kritis, attendance compatibility, dan index equivalence
✔ security forward-fix: tanggal pengeluaran ditetapkan server dan update ditolak
✔ security forward-fix migration replay aman

ℹ tests 115 | suites 0 | pass 115 | fail 0 | cancelled 0 | skipped 0 | todo 0
```

### B. Flutter Static Analysis (0 Issues)
Perintah: `flutter analyze`
Hasil: `No issues found! (ran in 6.3s)`

### C. Flutter Widget & Provider Test Suite (108/108 PASS)
Perintah:
```bash
flutter test test/models/transaction_test.dart test/models/attendance_record_test.dart test/providers/branch_provider_test.dart test/providers/saved_order_provider_test.dart test/repositories/saved_order_repository_test.dart test/services/saved_order_sync_engine_test.dart test/services/saved_order_sync_lifecycle_test.dart test/screens/pos/saved_orders_sync_status_test.dart test/screens/pos/cart_saved_order_commit_test.dart test/widgets/branch_navigation_test.dart test/features/branches/branch_management_screen_test.dart
```
Hasil: `00:06 +108: All tests passed!`

---

## 11. Integritas Snapshot Fresh Installation

Generator snapshot (`supabase/tests/build_fresh_setup.mjs`) telah distandardisasi agar seluruh forward migrations dieksekusi secara kronologis murni menurut timestamp (14-digit prefix).
- **File Output:** `supabase/complete_fresh_setup.sql`
- **SHA256:** `57C61D39677E4415D21E660C68A640CC50BFED26086AF94D013D335F11F17EF7`
- **Total Baris:** 10,936 baris
- **Total File Sumber:** 30 file (14 legacy SQL di `archive/legacy_sql/`, 1 root `schema.sql`, 2 base migrations Phase 1, 13 forward migrations)
- **Verifikasi Objek:**
  - Tabel publik: 29 tabel
  - Fungsi publik: 74 fungsi
  - RPC aplikasi terpasang: 43 RPC (seluruhnya cocok dengan konstanta di `lib/config/supabase_tables.dart` dan pemanggilan aplikasi)
- **Smoke Test Fungsional (`npm run smoke:fresh`):**
  - Database baru dibangun murni dari `complete_fresh_setup.sql`.
  - Penjualan `create_transaction_with_items` memotong stok dan mencatat movement.
  - Checkout saved order atomik memotong stok dari 10 menjadi 7.
  - Pembukaan dan pembacaan `cash_shift` berhasil dengan status `open`.

---

## 12. Bukti Backup & Rehearsal Restore

Backup logis read-only non-destruktif diekstrak sebelum adanya tindakan lebih lanjut:
- **Lokasi Backup:** `D:\Etoong-db-backups\20261108_014210`
- **Manifest File:** `D:\Etoong-db-backups\20261108_014210\manifest.json`
- **Metode:** Skrip resmi `supabase/scripts/backup_staging.ps1` (menggunakan `db schema declarative generate` + `db query --read-only JSONL`).
- **Skema yang Dicakup:** `public` (108 file DDL), `auth` (metadata pengguna).
- **Cakupan Data Remote:** 29 tabel publik terekspor tanpa kegagalan (0 row mismatch, 0 encoding issue).
- **Restore Rehearsal (`node restore_rehearsal.mjs "D:\Etoong-db-backups\20261108_014210"`):**
  - Objek berhasil direkonstruksi: 29 tabel, 70 fungsi hosted, 47 policies, 11 triggers, 67 foreign keys, 29/29 RLS enabled.
  - Seluruh data (2 transaksi, 7 item, 4 store, 4 org, 4 member, 7 produk, 1 rpc_idempotency) dipulihkan sempurna ke dalam engine PGlite terisolasi.
  - `data_problems`: 0, `mismatches`: 0.

*Catatan Batasan Backup:* Password hash, token sesi, dan identitas auth tidak diekspor oleh API read-only Supabase; Storage bucket saat backup kosong (0 file).

---

## 13. Verifikasi Hosted Dry-Run

Simulasi migrasi terhadap database remote `yxqfxlcduvbfbfyrpvbg` dijalankan tanpa mutasi:

Perintah:
```bash
supabase db push --dry-run --remote
```

Output:
```json
{
  "upToDate": false,
  "dryRun": true,
  "migrations": [
    "20261108000000_phase2_07_security_forward_fix.sql"
  ],
  "seeds": [],
  "roles": [],
  "message": "Finished supabase db push.",
  "target": {
    "kind": "linked",
    "project_ref": "yxqfxlcduvbfbfyrpvbg",
    "project_name": "Etoong Dev",
    "environment": "production"
  }
}
```

**Analisis Dry-Run:**
- Skema remote berada dalam status bersih dengan tepat **1 pending migration**.
- Tidak ada dependency conflict atau missing version yang terdeteksi oleh CLI.
- Tidak ada data remote yang termutasi selama pemeriksaan ini.

---

## 14. Risiko Sisa & Rencana Two-Connection Hosted Verification Gate

### A. Risiko Sisa (Residual Risks)
1. **Unapplied Remote State:** Selama migrasi belum di-apply ke hosted, celah direct DML pada `transactions` dan information probing pada helper autorisasi secara teoritis masih aktif di instance remote.
2. **Third-Party Integrations:** Jika di masa mendatang terdapat tools reporting pihak ketiga yang melakukan direct INSERT ke tabel `transactions` tanpa melalui RPC resmi, operasi tersebut akan ditolak (Expected Security Behavior).

### B. Two-Connection Hosted Verification Gate (Menunggu Persetujuan)
Setelah persetujuan deployment diberikan, verifikasi hosted fungsional dengan token JWT asli wajib dijalankan menggunakan dua sesi terpisah:
1. **Sesi Kasir (Koneksi 1):**
   - Mencoba `INSERT INTO transactions` langsung -> Wajib menerima pesan error `42501 permission denied for table transactions` atau RLS denial.
   - Memanggil `create_transaction_with_items` via RPC -> Wajib sukses (`200 OK`) dan menghasilkan baris transaksi serta ledger mutasi.
   - Memanggil `can_access_store(other_branch, other_user)` -> Wajib menghasilkan `false`.
2. **Sesi Manajer/Owner (Koneksi 2):**
   - Memanggil `update_branch_profile` -> Wajib berhasil.
   - Mencoba mengubah profil cabang organisasi lain -> Wajib ditolak (`42501 Akses organisasi ditolak`).

---

## 15. Rekomendasi GO/NO-GO & Checklist Deployment

### Rekomendasi Final: **GO FOR DEPLOYMENT**
Seluruh prasyarat teknis, verifikasi TDD, perlindungan data historis, backup mandiri, dan rehearsal pemulihan telah terpenuhi secara sempurna.

### Checklist Prosedur Deployment Hosted:
- [x] Workspace dipastikan berada di `D:\Etoong` branch `feat/phase2-multibranch`.
- [x] File migrasi forward-only `20261108000000_phase2_07_security_forward_fix.sql` divalidasi replay-safe.
- [x] Precheck data hosted membuktikan 0 pelanggaran data pada baris eksisting.
- [x] Backup staging `20261108_014210` berhasil dibuat dan rehearsal restore terbukti valid.
- [x] Node.js test suite 114/114 PASS, Flutter analyze bersih, dan Flutter tests 108/108 PASS.
- [x] Dry-run mengonfirmasi tepat satu pending migration: `20261108000000_phase2_07_security_forward_fix.sql`.
- [ ] **Mendapatkan Persetujuan Baru (Approval) untuk Hosted Push.**
- [ ] Jalankan deployment resmi: `supabase db push --remote`.
- [ ] Jalankan verifikasi pasca-deploy (Two-Connection Hosted Verification Gate).
- [ ] Selesaikan branch melalui proses review pull request standar (tanpa direct push).
