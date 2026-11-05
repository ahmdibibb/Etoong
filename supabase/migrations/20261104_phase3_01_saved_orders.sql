-- ============================================================================
-- PHASE 3 — P3-02: SAVED / HELD ORDERS (Cross-device, multi-terminal, atomic)
--
-- Additive & idempotent. Does not modify or drop existing tables.
-- Shared per-outlet: HP and Tablet on same store see the same held orders.
-- Optimistic locking, version check, idempotent convert-to-sale.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.saved_orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  table_name TEXT NOT NULL,
  items JSONB NOT NULL DEFAULT '[]'::jsonb,
  total_amount BIGINT NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'held'
    CHECK (status IN ('draft', 'held', 'resumed', 'converted', 'cancelled')),
  version INT NOT NULL DEFAULT 1,
  device_id TEXT,
  completed_transaction_id UUID REFERENCES public.transactions(id) ON DELETE SET NULL,
  checkout_idempotency_key TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

ALTER TABLE public.saved_orders
  ADD COLUMN IF NOT EXISTS checkout_idempotency_key TEXT;

CREATE INDEX IF NOT EXISTS idx_saved_orders_store_status
  ON public.saved_orders (store_id, status)
  WHERE status IN ('held', 'resumed');

CREATE INDEX IF NOT EXISTS idx_saved_orders_created_at
  ON public.saved_orders (store_id, created_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS idx_saved_orders_checkout_idempotency
  ON public.saved_orders (store_id, checkout_idempotency_key)
  WHERE checkout_idempotency_key IS NOT NULL;

-- RLS
ALTER TABLE public.saved_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saved_orders FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "saved_orders_select_store_members" ON public.saved_orders;
CREATE POLICY "saved_orders_select_store_members"
  ON public.saved_orders
  FOR SELECT
  TO authenticated
  USING (
    public.has_store_permission(store_id, 'pos.sell')
    OR public.has_store_permission(store_id, 'inventory.view')
  );

-- RPC: Upsert / Save Held Order
CREATE OR REPLACE FUNCTION public.save_held_order(
  p_table_name TEXT,
  p_items JSONB,
  p_total_amount BIGINT,
  p_order_id UUID DEFAULT NULL,
  p_expected_version INT DEFAULT NULL,
  p_device_id TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID;
  v_user_id UUID;
  v_existing RECORD;
  v_res JSONB;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store_id := public.current_store_id();
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  IF p_order_id IS NOT NULL THEN
    -- Prevent accessing other store's orders
    IF EXISTS (SELECT 1 FROM public.saved_orders WHERE id = p_order_id AND store_id != v_store_id) THEN
      RAISE EXCEPTION 'Akses ditolak: pesanan bukan milik toko Anda' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_existing
    FROM public.saved_orders
    WHERE id = p_order_id AND store_id = v_store_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
    END IF;

    -- Concurrency check: Cannot modify if already converted or cancelled
    IF v_existing.status = 'converted' THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar di kasir lain.' USING ERRCODE = '23505';
    END IF;
    IF v_existing.status = 'cancelled' THEN
      RAISE EXCEPTION 'Pesanan sudah dibatalkan.' USING ERRCODE = '22000';
    END IF;

    -- Optimistic locking check
    IF p_expected_version IS NOT NULL AND v_existing.version != p_expected_version THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan telah diperbarui oleh perangkat lain (versi lokal %, versi server %).'
        , p_expected_version, v_existing.version USING ERRCODE = '40001';
    END IF;

    UPDATE public.saved_orders
    SET table_name = p_table_name,
        items = p_items,
        total_amount = p_total_amount,
        status = 'held',
        version = v_existing.version + 1,
        device_id = p_device_id,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_order_id
    RETURNING to_jsonb(saved_orders.*) INTO v_res;

    RETURN v_res;
  ELSE
    INSERT INTO public.saved_orders (
      store_id, created_by, table_name, items, total_amount, status, version, device_id, updated_at
    ) VALUES (
      v_store_id, v_user_id, p_table_name, p_items, p_total_amount, 'held', 1, p_device_id, timezone('utc'::text, now())
    ) RETURNING to_jsonb(saved_orders.*) INTO v_res;

    RETURN v_res;
  END IF;
END;
$$;

-- RPC: Delete / Cancel Held Order
CREATE OR REPLACE FUNCTION public.delete_held_order(
  p_order_id UUID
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
    RETURN;
  END IF;

  IF v_existing.status = 'converted' THEN
    RAISE EXCEPTION 'Pesanan yang sudah dibayar tidak dapat dihapus.';
  END IF;

  DELETE FROM public.saved_orders WHERE id = p_order_id;
END;
$$;

-- RPC: Convert Held Order to Sale
-- Signature lama hanya untuk kompatibilitas internal. Aplikasi memakai overload
-- atomik di bawah agar pembuatan transaksi dan perubahan status tidak terpisah.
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

-- Checkout saved order atomik. Row lock diambil SEBELUM transaksi dibuat,
-- sehingga dua kasir tidak dapat membuat dua sale dari order yang sama.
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

REVOKE ALL ON FUNCTION public.save_held_order(TEXT, JSONB, BIGINT, UUID, INT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_held_order(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.save_held_order(TEXT, JSONB, BIGINT, UUID, INT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_held_order(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
