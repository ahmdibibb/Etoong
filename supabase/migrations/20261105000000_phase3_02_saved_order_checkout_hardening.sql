-- ============================================================================
-- PHASE 3 FOLLOW-UP: atomic and idempotent saved-order checkout
--
-- Additive/idempotent. Apply this migration to databases that already ran
-- 20261104_phase3_01_saved_orders.sql. Do not run the fresh snapshot on them.
-- ============================================================================

ALTER TABLE public.saved_orders
  ADD COLUMN IF NOT EXISTS checkout_idempotency_key TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS idx_saved_orders_checkout_idempotency
  ON public.saved_orders (store_id, checkout_idempotency_key)
  WHERE checkout_idempotency_key IS NOT NULL;

-- Harden the legacy two-argument function for internal/backward-compatible
-- callers. Authenticated clients are revoked below because this function
-- cannot make transaction creation and order conversion atomic.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
  p_transaction_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID;
  v_existing RECORD;
BEGIN
  v_store_id := public.current_store_id();
  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF v_existing.status = 'converted' THEN
    IF v_existing.completed_transaction_id = p_transaction_id THEN
      RETURN;
    END IF;
    RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
      v_existing.completed_transaction_id USING ERRCODE = '23505';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.transactions
    WHERE id = p_transaction_id AND store_id = v_store_id
  ) THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan pada toko ini' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.saved_orders
  SET status = 'converted',
      completed_transaction_id = p_transaction_id,
      version = v_existing.version + 1,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_order_id;
END;
$$;

-- Atomic application RPC. It locks the held order before creating the sale.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB,
  p_discount_amount INTEGER DEFAULT 0,
  p_is_tax_exempt BOOLEAN DEFAULT FALSE,
  p_tax_exempt_reason TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID := public.current_store_id();
  v_existing public.saved_orders%ROWTYPE;
  v_result JSONB;
  v_scoped_key TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;
  IF p_idempotency_key IS NULL OR btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'Idempotency key checkout wajib diisi';
  END IF;

  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  v_scoped_key := 'held:' || p_order_id::text || ':' || btrim(p_idempotency_key);

  IF v_existing.status = 'converted' THEN
    IF v_existing.checkout_idempotency_key IS DISTINCT FROM btrim(p_idempotency_key) THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
        v_existing.completed_transaction_id USING ERRCODE = '23505';
    END IF;

    SELECT response INTO v_result
    FROM public.rpc_idempotency
    WHERE store_id = v_store_id
      AND scope = 'create_transaction'
      AND idempotency_key = v_scoped_key;

    IF v_result IS NULL THEN
      SELECT to_jsonb(t) || jsonb_build_object(
        'transaction_items', COALESCE((
          SELECT jsonb_agg(to_jsonb(ti))
          FROM public.transaction_items ti
          WHERE ti.transaction_id = t.id
        ), '[]'::jsonb)
      ) INTO v_result
      FROM public.transactions t
      WHERE t.id = v_existing.completed_transaction_id
        AND t.store_id = v_store_id;
    END IF;

    IF v_result IS NULL THEN
      RAISE EXCEPTION 'Transaksi hasil checkout tidak ditemukan';
    END IF;
    RETURN v_result;
  END IF;

  IF v_existing.status NOT IN ('held', 'resumed') THEN
    RAISE EXCEPTION 'Pesanan tidak dapat dibayar dari status %', v_existing.status;
  END IF;

  v_result := public.create_transaction_with_items(
    p_invoice_number,
    p_total_amount,
    p_payment_method,
    p_cashier_id,
    p_items,
    p_discount_amount,
    p_is_tax_exempt,
    p_tax_exempt_reason,
    v_scoped_key
  );

  UPDATE public.saved_orders
  SET status = 'converted',
      completed_transaction_id = (v_result->>'id')::UUID,
      checkout_idempotency_key = btrim(p_idempotency_key),
      version = v_existing.version + 1,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_order_id AND store_id = v_store_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;

COMMENT ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) IS 'Checkout saved order atomik: row lock sebelum sale, retry aman via idempotency key.';
