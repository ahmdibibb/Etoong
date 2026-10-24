-- ============================================
-- Phase 3: Discount structure, server-side tax calculation,
--          tax exemption, and void mechanism
-- Run AFTER add_tax_store_expense_guards.sql
-- Timezone for "today": Asia/Jakarta
-- ============================================

-- ═══════════════════════════════════════════
-- BAGIAN 1: STRUKTUR DISKON
-- ═══════════════════════════════════════════

-- ── 1.1 Diskon per item di transaction_items ──
ALTER TABLE public.transaction_items
  ADD COLUMN IF NOT EXISTS discount_amount INTEGER NOT NULL DEFAULT 0;

-- Constraint: diskon tidak boleh negatif
DO $$
BEGIN
  ALTER TABLE public.transaction_items
    ADD CONSTRAINT transaction_items_discount_non_negative
    CHECK (discount_amount >= 0);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.transaction_items.discount_amount IS 
'Diskon per item dalam rupiah. Subtotal setelah diskon = (product_price - discount_amount) × quantity';

-- ── 1.2 Diskon per transaksi di transactions ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS discount_amount INTEGER NOT NULL DEFAULT 0;

-- Constraint: diskon tidak boleh negatif
DO $$
BEGIN
  ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_discount_non_negative
    CHECK (discount_amount >= 0);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.transactions.discount_amount IS 
'Diskon per transaksi dalam rupiah. Total = (subtotal - discount_amount) + tax_amount';

-- ═══════════════════════════════════════════
-- BAGIAN 2: PENGATURAN PAJAK & TAX EXEMPTION
-- ═══════════════════════════════════════════

-- ── 2.1 Tabel stores (jika belum ada) ──
CREATE TABLE IF NOT EXISTS public.stores (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL DEFAULT 'Toko',
  owner_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ── 2.2 Tambah store_id ke profiles (jika belum ada) ──
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

-- ── 2.3 Tambah store_id ke transactions (jika belum ada) ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS store_id UUID;

-- ── 2.4 Buat store untuk user yang belum punya ──
-- Hanya buat store jika profile belum punya store_id
DO $$
DECLARE
  v_profile RECORD;
BEGIN
  FOR v_profile IN 
    SELECT id, full_name 
    FROM public.profiles 
    WHERE store_id IS NULL
  LOOP
    -- Insert store dengan id = profile id
    INSERT INTO public.stores (id, name, owner_id)
    VALUES (
      v_profile.id,
      COALESCE(NULLIF(btrim(v_profile.full_name), ''), 'Toko'),
      v_profile.id
    )
    ON CONFLICT (id) DO NOTHING;
    
    -- Update profile.store_id
    UPDATE public.profiles
    SET store_id = v_profile.id
    WHERE id = v_profile.id;
    
    -- Update transactions.store_id untuk transaksi lama
    UPDATE public.transactions
    SET store_id = v_profile.id
    WHERE cashier_id = v_profile.id
      AND store_id IS NULL;
  END LOOP;
END
$$;

-- ── 2.5 Enable RLS untuk stores ──
ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;

-- ── 2.6 Buat fungsi current_store_id() jika belum ada ──
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

-- ── 2.7 RLS policies untuk stores ──
DROP POLICY IF EXISTS "Users can view own store" ON public.stores;
CREATE POLICY "Users can view own store" ON public.stores
  FOR SELECT TO authenticated
  USING (id = public.current_store_id());

DROP POLICY IF EXISTS "Users can update own store" ON public.stores;
CREATE POLICY "Users can update own store" ON public.stores
  FOR UPDATE TO authenticated
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

-- ── 2.8 Tarif pajak per toko ──
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 0;

DO $$
BEGIN
  ALTER TABLE public.stores
    ADD CONSTRAINT stores_tax_rate_range
    CHECK (tax_rate >= 0 AND tax_rate <= 100);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.stores.tax_enabled IS 'Apakah toko ini mengenakan pajak otomatis';
COMMENT ON COLUMN public.stores.tax_rate IS 'Tarif pajak dalam persen (0-100)';

-- ── 2.9 Tax exemption (bebas pajak) di transactions ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS is_tax_exempt BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_exempt_reason TEXT;

COMMENT ON COLUMN public.transactions.is_tax_exempt IS 
'TRUE jika transaksi ini bebas pajak (tax override oleh kasir)';
COMMENT ON COLUMN public.transactions.tax_exempt_reason IS 
'Alasan mengapa transaksi ini bebas pajak (wajib diisi jika is_tax_exempt = TRUE)';

-- ═══════════════════════════════════════════
-- BAGIAN 3: STATUS VOID
-- ═══════════════════════════════════════════

-- ── 3.1 Status void (jika belum ada dari migrasi sebelumnya) ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS status TEXT,
  ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS voided_by UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS void_reason TEXT;

-- Set status default untuk transaksi lama
UPDATE public.transactions
SET status = 'completed'
WHERE status IS NULL;

ALTER TABLE public.transactions
  ALTER COLUMN status SET DEFAULT 'completed',
  ALTER COLUMN status SET NOT NULL;

-- Constraint status
DO $$
BEGIN
  ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_status_check
    CHECK (status IN ('completed', 'voided'));
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

CREATE INDEX IF NOT EXISTS idx_transactions_status
  ON public.transactions (store_id, status, created_at);

COMMENT ON COLUMN public.transactions.status IS 'Status transaksi: completed atau voided';
COMMENT ON COLUMN public.transactions.voided_at IS 'Waktu pembatalan transaksi';
COMMENT ON COLUMN public.transactions.voided_by IS 'User yang membatalkan transaksi';
COMMENT ON COLUMN public.transactions.void_reason IS 'Alasan pembatalan transaksi';

-- ═══════════════════════════════════════════
-- BAGIAN 4: RPC CREATE TRANSACTION (DENGAN DISKON & TAX EXEMPT)
-- ═══════════════════════════════════════════

-- Drop fungsi lama jika ada (semua versi)
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB);
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT);

-- Buat fungsi baru dengan signature lengkap
CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB,
  p_discount_amount INTEGER DEFAULT 0,
  p_is_tax_exempt BOOLEAN DEFAULT FALSE,
  p_tax_exempt_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_store UUID;
  v_tax_enabled BOOLEAN;
  v_tax_rate NUMERIC(5, 2);
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_qty INTEGER;
  v_price INTEGER;
  v_item_discount INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_final_tax_exempt BOOLEAN := FALSE;
  v_final_tax_exempt_reason TEXT;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI DASAR
  -- ══════════════════════════════════════════
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- Ambil data toko dan pengaturan pajak
  SELECT p.store_id, COALESCE(s.tax_enabled, FALSE), COALESCE(s.tax_rate, 0)
  INTO v_store, v_tax_enabled, v_tax_rate
  FROM public.profiles p
  LEFT JOIN public.stores s ON s.id = p.store_id
  WHERE p.id = v_uid;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %. Harus Cash, EDC, atau Transfer.', p_payment_method;
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Daftar item harus berupa array JSON';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaksi wajib memiliki minimal satu item';
  END IF;

  IF p_discount_amount IS NULL OR p_discount_amount < 0 THEN
    RAISE EXCEPTION 'Diskon transaksi tidak valid';
  END IF;

  -- ══════════════════════════════════════════
  -- HITUNG SUBTOTAL DARI ITEMS (HARGA DARI CLIENT)
  -- ══════════════════════════════════════════
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    v_qty := (v_item->>'quantity')::INTEGER;
    v_price := (v_item->>'product_price')::INTEGER;
    v_item_discount := COALESCE((v_item->>'discount_amount')::INTEGER, 0);

    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid';
    END IF;
    
    IF v_price IS NULL OR v_price < 0 THEN
      RAISE EXCEPTION 'Harga item tidak valid';
    END IF;

    IF COALESCE(btrim(v_item->>'product_name'), '') = '' THEN
      RAISE EXCEPTION 'Nama produk wajib diisi';
    END IF;

    IF v_item_discount < 0 THEN
      RAISE EXCEPTION 'Diskon item tidak boleh negatif';
    END IF;

    IF v_item_discount > v_price THEN
      RAISE EXCEPTION 'Diskon item tidak boleh melebihi harga item';
    END IF;

    -- Subtotal item = (harga - diskon item) × quantity
    v_line_sub := (v_price - v_item_discount) * v_qty;
    v_items_sum := v_items_sum + v_line_sub;
  END LOOP;

  IF v_items_sum < 0 THEN
    RAISE EXCEPTION 'Total subtotal item tidak boleh negatif';
  END IF;

  -- ══════════════════════════════════════════
  -- VALIDASI TAX EXEMPTION
  -- ══════════════════════════════════════════
  IF NOT v_tax_enabled THEN
    -- Jika pajak dinonaktifkan di toko: otomatis tax exempt
    v_final_tax_exempt := TRUE;
    v_final_tax_exempt_reason := 'Pajak dinonaktifkan di pengaturan toko';
    v_tax := 0;
  ELSIF p_is_tax_exempt THEN
    -- Jika kasir minta tax exempt: validasi alasan wajib diisi
    IF COALESCE(btrim(p_tax_exempt_reason), '') = '' THEN
      RAISE EXCEPTION 'Alasan bebas pajak wajib diisi';
    END IF;
    v_final_tax_exempt := TRUE;
    v_final_tax_exempt_reason := btrim(p_tax_exempt_reason);
    v_tax := 0;
  ELSE
    -- Pajak normal: hitung dari server
    -- Tax base = subtotal - diskon transaksi
    v_tax := ROUND(((v_items_sum - p_discount_amount) * v_tax_rate / 100.0)::numeric, 0)::integer;
    IF v_tax < 0 THEN
      v_tax := 0;
    END IF;
    v_final_tax_exempt := FALSE;
    v_final_tax_exempt_reason := NULL;
  END IF;

  -- ══════════════════════════════════════════
  -- HITUNG TOTAL AKHIR
  -- ══════════════════════════════════════════
  -- Total = subtotal - diskon transaksi + pajak
  v_total := v_items_sum - p_discount_amount + v_tax;

  IF v_total < 0 THEN
    RAISE EXCEPTION 'Total transaksi tidak boleh negatif';
  END IF;

  -- Validasi total dari client (toleransi ±1 rupiah karena pembulatan)
  IF p_total_amount IS NOT NULL AND ABS(p_total_amount - v_total) > 1 THEN
    RAISE EXCEPTION 'Total tidak sesuai dengan perhitungan server. Diharapkan: %, diterima: %', 
                    v_total, p_total_amount;
  END IF;

  -- ══════════════════════════════════════════
  -- SIMPAN TRANSAKSI
  -- ══════════════════════════════════════════
  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    discount_amount,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id,
    status,
    is_tax_exempt,
    tax_exempt_reason
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    p_discount_amount,
    v_tax,
    v_total,
    p_payment_method,
    v_uid,
    v_store,
    'completed',
    v_final_tax_exempt,
    v_final_tax_exempt_reason
  )
  RETURNING id INTO v_transaction_id;

  -- ══════════════════════════════════════════
  -- SIMPAN ITEM TRANSAKSI
  -- ══════════════════════════════════════════
  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    discount_amount,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    NULLIF(item->>'product_id', '')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    COALESCE((item->>'discount_amount')::INTEGER, 0),
    (item->>'quantity')::INTEGER,
    -- Subtotal = (price - discount_amount) × quantity
    ((item->>'product_price')::INTEGER - COALESCE((item->>'discount_amount')::INTEGER, 0)) 
      * (item->>'quantity')::INTEGER
  FROM jsonb_array_elements(p_items) AS item;

  -- ══════════════════════════════════════════
  -- RETURN HASIL TRANSAKSI
  -- ══════════════════════════════════════════
  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'subtotal', t.subtotal,
    'discount_amount', t.discount_amount,
    'tax_amount', t.tax_amount,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'store_id', t.store_id,
    'status', t.status,
    'is_tax_exempt', t.is_tax_exempt,
    'tax_exempt_reason', t.tax_exempt_reason,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'discount_amount', ti.discount_amount,
        'quantity', ti.quantity,
        'subtotal', ti.subtotal
      ))
      FROM public.transaction_items ti
      WHERE ti.transaction_id = t.id
    )
  ) INTO v_result
  FROM public.transactions t
  WHERE t.id = v_transaction_id;

  RETURN v_result;
END;
$$;

-- Grant permission
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) TO authenticated;

COMMENT ON FUNCTION public.create_transaction_with_items IS 
'Membuat transaksi baru dengan support diskon dan tax exemption. Harga dari client, pajak dihitung server.';

-- ═══════════════════════════════════════════
-- BAGIAN 5: RPC VOID TRANSACTION
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.void_transaction(
  p_transaction_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_store UUID;
  v_row public.transactions%ROWTYPE;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI DASAR
  -- ══════════════════════════════════════════
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  IF p_transaction_id IS NULL THEN
    RAISE EXCEPTION 'ID transaksi wajib diisi';
  END IF;

  IF COALESCE(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'Alasan pembatalan wajib diisi';
  END IF;

  -- ══════════════════════════════════════════
  -- CEK TRANSAKSI
  -- ══════════════════════════════════════════
  SELECT * INTO v_row
  FROM public.transactions
  WHERE id = p_transaction_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan';
  END IF;

  IF v_row.store_id <> v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;

  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan sebelumnya';
  END IF;

  -- ══════════════════════════════════════════
  -- UPDATE STATUS KE VOIDED
  -- ══════════════════════════════════════════
  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = btrim(p_reason)
  WHERE id = p_transaction_id;

  -- ══════════════════════════════════════════
  -- RETURN HASIL
  -- ══════════════════════════════════════════
  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid,
    'void_reason', btrim(p_reason)
  );
END;
$$;

-- Grant permission
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.void_transaction IS 
'Membatalkan transaksi (void) tanpa mengubah data keuangan asli. Hanya bisa dilakukan sekali per transaksi.';

-- ═══════════════════════════════════════════
-- BAGIAN 6: RINGKASAN HARIAN (DENGAN DISKON)
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.get_daily_summaries(p_days INTEGER DEFAULT 7)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_store UUID;
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::date;
  v_days INTEGER;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI
  -- ══════════════════════════════════════════
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));

  -- ══════════════════════════════════════════
  -- RINGKASAN HARIAN
  -- ══════════════════════════════════════════
  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::jsonb)
    FROM (
      SELECT
        d.day::date AS day,
        jsonb_build_object(
          'date', d.day::date,
          'total_income', COALESCE(t.income, 0),           -- Subtotal (sebelum diskon transaksi)
          'total_discount', COALESCE(t.discount, 0),       -- Diskon transaksi
          'total_tax', COALESCE(t.tax, 0),                 -- Pajak
          'gross_income', COALESCE(t.gross, 0),            -- Yang masuk ke kas (total_amount)
          'total_expenses', COALESCE(e.expense, 0),        -- Pengeluaran
          'net_profit', COALESCE(t.gross, 0) - COALESCE(e.expense, 0), -- Laba bersih
          'transaction_count', COALESCE(t.cnt, 0)          -- Jumlah transaksi
        ) AS row_data
      FROM generate_series(
             v_today - (v_days - 1),
             v_today,
             INTERVAL '1 day'
           ) AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', created_at))::date AS day,
          SUM(COALESCE(subtotal, 0))::int AS income,
          SUM(COALESCE(discount_amount, 0))::int AS discount,
          SUM(COALESCE(tax_amount, 0))::int AS tax,
          SUM(COALESCE(total_amount, 0))::int AS gross,
          COUNT(*)::int AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'completed'  -- Hanya transaksi completed
          AND (timezone('Asia/Jakarta', created_at))::date >= v_today - (v_days - 1)
        GROUP BY 1
      ) t ON t.day = d.day::date
      LEFT JOIN (
        SELECT expense_date AS day, SUM(amount)::int AS expense
        FROM public.daily_expenses
        WHERE store_id = v_store
          AND expense_date >= v_today - (v_days - 1)
        GROUP BY 1
      ) e ON e.day = d.day::date
    ) s
  );
END;
$$;

-- Grant permission
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER) TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries IS 
'Mengambil ringkasan harian dengan breakdown diskon dan pajak. Hanya menghitung transaksi completed.';

-- ═══════════════════════════════════════════
-- SELESAI
-- ═══════════════════════════════════════════
