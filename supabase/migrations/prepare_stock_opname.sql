-- ══════════════════════════════════════════════════════════════
-- Migration: Persiapan Stok Opname
-- Idempotent — aman dijalankan ulang
-- ══════════════════════════════════════════════════════════════

-- ── 1. Tambah kolom current_stock pada products ──
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS current_stock INTEGER NOT NULL DEFAULT 0;

-- ── 2. RPC create_transaction_with_items v5 ──
-- Perubahan dari v4: setelah insert transaction_items, kurangi current_stock.
-- Guard: jika stok hasil < 0, raise exception.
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
  v_new_stock INTEGER;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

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

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'product_id tidak valid';
    END;

    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Setiap item wajib memiliki product_id';
    END IF;

    v_qty := (v_item->>'quantity')::INTEGER;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid';
    END IF;

    SELECT pr.name, pr.price
    INTO v_db_name, v_db_price
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk tidak ditemukan atau bukan milik toko ini';
    END IF;

    v_line_sub := v_qty * v_db_price;
    v_items_sum := v_items_sum + v_line_sub;

    v_built_items := v_built_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'subtotal', v_line_sub
    ));
  END LOOP;

  IF v_tax_enabled AND v_tax_rate > 0 THEN
    v_tax := ROUND((v_items_sum * v_tax_rate / 100.0)::numeric, 0)::integer;
  ELSE
    v_tax := 0;
  END IF;

  v_total := v_items_sum + v_tax;

  IF p_total_amount IS NOT NULL AND p_total_amount <> v_total THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server (diharapkan %)', v_total;
  END IF;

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

  -- ── Kurangi stok setiap produk yang dijual ──
  FOR v_item IN SELECT value FROM jsonb_array_elements(v_built_items) AS t(value)
  LOOP
    v_product_id := (v_item->>'product_id')::UUID;
    v_qty := (v_item->>'quantity')::INTEGER;
    v_db_name := v_item->>'product_name';

    UPDATE public.products
    SET current_stock = current_stock - v_qty
    WHERE id = v_product_id
      AND store_id = v_store
    RETURNING current_stock INTO v_new_stock;

    IF v_new_stock < 0 THEN
      RAISE EXCEPTION 'Stok tidak cukup untuk produk %', v_db_name;
    END IF;
  END LOOP;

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

REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

-- ── 3. RPC void_transaction v4 ──
-- Perubahan dari v3: kembalikan stok (tambah kembali setiap item)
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
  v_item RECORD;
BEGIN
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
    RAISE EXCEPTION 'Transaksi sudah dibatalkan';
  END IF;

  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = NULLIF(btrim(COALESCE(p_reason, '')), '')
  WHERE id = p_transaction_id;

  -- ── Kembalikan stok setiap item ──
  FOR v_item IN
    SELECT product_id, quantity
    FROM public.transaction_items
    WHERE transaction_id = p_transaction_id
  LOOP
    UPDATE public.products
    SET current_stock = current_stock + v_item.quantity
    WHERE id = v_item.product_id
      AND store_id = v_store;
  END LOOP;

  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;
