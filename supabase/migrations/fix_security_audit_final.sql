-- ============================================
-- KOPRAS POS - Security Audit Fix (Final)
-- Memperbaiki 4 masalah keamanan:
-- 1. Harga produk diambil dari server (bukan dari client)
-- 2. Pajak dihitung di server dengan tarif tetap per toko
-- 3. Pemasukan dihitung dari subtotal (tanpa pajak)
-- 4. Void mechanism untuk pembatalan transaksi
--
-- Idempotent & aman dijalankan ulang
-- Zona waktu: Asia/Jakarta
-- ============================================

-- ═══════════════════════════════════════════
-- BAGIAN 1: SKEMA TABEL
-- ═══════════════════════════════════════════

-- ── 1.1 Tarif pajak per toko ──
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 11.00;

DO $$
BEGIN
  ALTER TABLE public.stores
    ADD CONSTRAINT stores_tax_rate_range
    CHECK (tax_rate >= 0 AND tax_rate <= 100);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.stores.tax_enabled IS 'Apakah toko ini mengenakan pajak';
COMMENT ON COLUMN public.stores.tax_rate IS 'Tarif pajak dalam persen (0-100), default 11%';

-- ── 1.2 Status void pada transaksi ──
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
-- BAGIAN 2: FUNGSI CHECKOUT (HARGA & PAJAK DI SERVER)
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB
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
  v_product_id UUID;
  v_qty INTEGER;
  v_db_name TEXT;
  v_db_price INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_built_items JSONB := '[]'::jsonb;
BEGIN
  -- ── Validasi autentikasi ──
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- ── Ambil data toko dan tarif pajak ──
  SELECT p.store_id, COALESCE(s.tax_enabled, FALSE), COALESCE(s.tax_rate, 0)
  INTO v_store, v_tax_enabled, v_tax_rate
  FROM public.profiles p
  LEFT JOIN public.stores s ON s.id = p.store_id
  WHERE p.id = v_uid;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  -- ── Validasi cashier_id ──
  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;

  -- ── Validasi metode pembayaran ──
  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %. Harus Cash, EDC, atau Transfer.', p_payment_method;
  END IF;

  -- ── Validasi items ──
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Daftar item harus berupa array JSON';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaksi wajib memiliki minimal satu item';
  END IF;

  -- ══════════════════════════════════════════
  -- TUGAS 1: AMBIL HARGA DARI TABEL PRODUCTS
  -- ══════════════════════════════════════════
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    -- Parse product_id
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'product_id tidak valid: %', v_item->>'product_id';
    END;

    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Setiap item wajib memiliki product_id';
    END IF;

    -- Parse quantity
    v_qty := (v_item->>'quantity')::INTEGER;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid untuk produk %', v_product_id;
    END IF;

    -- Ambil harga dari database (BUKAN dari client!)
    SELECT pr.name, pr.price
    INTO v_db_name, v_db_price
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk % tidak ditemukan atau bukan milik toko ini', v_product_id;
    END IF;

    -- Hitung subtotal dengan harga dari database
    v_line_sub := v_qty * v_db_price;
    v_items_sum := v_items_sum + v_line_sub;

    -- Simpan item dengan harga yang benar (snapshot dari database)
    v_built_items := v_built_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'subtotal', v_line_sub
    ));
  END LOOP;

  -- ══════════════════════════════════════════
  -- TUGAS 2: HITUNG PAJAK DI SERVER
  -- ══════════════════════════════════════════
  IF v_tax_enabled AND v_tax_rate > 0 THEN
    v_tax := ROUND((v_items_sum * v_tax_rate / 100.0)::numeric, 0)::integer;
  ELSE
    v_tax := 0;
  END IF;

  v_total := v_items_sum + v_tax;

  -- p_total_amount dari client hanya untuk validasi, bukan sumber kebenaran
  IF p_total_amount IS NOT NULL AND p_total_amount <> v_total THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server. Diharapkan: %, diterima: %', v_total, p_total_amount;
  END IF;

  -- ── Simpan transaksi dengan status completed ──
  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id,
    status
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    v_tax,
    v_total,
    p_payment_method,
    v_uid,
    v_store,
    'completed'
  )
  RETURNING id INTO v_transaction_id;

  -- ── Simpan item transaksi (snapshot harga dari database) ──
  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    (item->>'product_id')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(v_built_items) AS item;

  -- ── Return hasil transaksi ──
  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'subtotal', t.subtotal,
    'tax_amount', t.tax_amount,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'store_id', t.store_id,
    'status', t.status,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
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
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

COMMENT ON FUNCTION public.create_transaction_with_items IS 
'Membuat transaksi baru dengan validasi harga dari database dan perhitungan pajak di server';

-- ═══════════════════════════════════════════
-- BAGIAN 3: FUNGSI VOID TRANSAKSI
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
  -- ── Validasi autentikasi ──
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  -- ── Validasi parameter ──
  IF p_transaction_id IS NULL THEN
    RAISE EXCEPTION 'ID transaksi wajib diisi';
  END IF;

  -- ── Lock row untuk update ──
  SELECT * INTO v_row
  FROM public.transactions
  WHERE id = p_transaction_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan';
  END IF;

  -- ── Cek kepemilikan toko ──
  IF v_row.store_id <> v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;

  -- ── Cek status transaksi ──
  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan sebelumnya';
  END IF;

  -- ── Update status ke voided (bypass RLS dengan SECURITY DEFINER) ──
  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = NULLIF(btrim(COALESCE(p_reason, '')), '')
  WHERE id = p_transaction_id;

  -- ── Return hasil ──
  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid,
    'void_reason', NULLIF(btrim(COALESCE(p_reason, '')), '')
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
-- BAGIAN 4: RINGKASAN HARIAN (PEMASUKAN TANPA PAJAK)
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
  -- ── Validasi autentikasi ──
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- ── Batasi rentang hari (1-90) ──
  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));

  -- ══════════════════════════════════════════
  -- TUGAS 3: PEMASUKAN = SUM(SUBTOTAL)
  -- ══════════════════════════════════════════
  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::jsonb)
    FROM (
      SELECT
        d.day::date AS day,
        jsonb_build_object(
          'date', d.day::date,
          'total_income', COALESCE(t.income, 0),          -- Pemasukan TANPA pajak (subtotal)
          'total_tax', COALESCE(t.tax, 0),                -- Total pajak (field baru)
          'gross_total', COALESCE(t.gross, 0),            -- Total kotor termasuk pajak (field baru)
          'total_expenses', COALESCE(e.expense, 0),       -- Total pengeluaran
          'net_profit', COALESCE(t.income, 0) - COALESCE(e.expense, 0), -- Laba bersih tanpa pajak
          'transaction_count', COALESCE(t.cnt, 0)         -- Jumlah transaksi
        ) AS row_data
      FROM generate_series(
             v_today - (v_days - 1),
             v_today,
             INTERVAL '1 day'
           ) AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', created_at))::date AS day,
          -- Pemasukan = SUM(subtotal), BUKAN total_amount
          SUM(COALESCE(subtotal, total_amount))::int AS income,
          SUM(COALESCE(tax_amount, 0))::int AS tax,
          SUM(total_amount)::int AS gross,
          COUNT(*)::int AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'completed'  -- TUGAS 4: Hanya hitung transaksi completed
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
'Mengambil ringkasan harian (pemasukan tanpa pajak, pengeluaran, laba bersih) dengan filter transaksi completed';

-- ═══════════════════════════════════════════
-- SELESAI
-- ═══════════════════════════════════════════
