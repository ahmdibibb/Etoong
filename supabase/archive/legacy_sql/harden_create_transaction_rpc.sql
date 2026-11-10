-- ============================================
-- Harden create_transaction_with_items
-- SUPERSEDED for tax/store columns by:
--   supabase/migrations/add_tax_store_expense_guards.sql
-- Run that file AFTER this one (or only the later file if this
-- function already exists).
-- ============================================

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
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_qty INTEGER;
  v_price INTEGER;
  v_sub INTEGER;
  v_items_sum INTEGER := 0;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Keep the parameter for API compatibility, but never trust it.
  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id does not match the authenticated user';
  END IF;

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Invalid payment method: %. Must be Cash, EDC, or Transfer.', p_payment_method;
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Items must be a JSON array';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaction must have at least one item.';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    v_qty := (v_item->>'quantity')::INTEGER;
    v_price := (v_item->>'product_price')::INTEGER;
    v_sub := (v_item->>'subtotal')::INTEGER;

    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Invalid item quantity';
    END IF;
    IF v_price IS NULL OR v_price < 0 THEN
      RAISE EXCEPTION 'Invalid item price';
    END IF;
    IF COALESCE(btrim(v_item->>'product_name'), '') = '' THEN
      RAISE EXCEPTION 'Item product_name is required';
    END IF;
    IF v_sub IS NULL OR v_sub <> (v_qty * v_price) THEN
      RAISE EXCEPTION 'Item subtotal mismatch';
    END IF;

    v_items_sum := v_items_sum + v_sub;
  END LOOP;

  -- Total may include tax, but cannot be below items or more than 2x (abuse bound).
  IF p_total_amount IS NULL OR p_total_amount < v_items_sum THEN
    RAISE EXCEPTION 'Total amount cannot be less than items subtotal';
  END IF;
  IF p_total_amount > v_items_sum * 2 THEN
    RAISE EXCEPTION 'Total amount exceeds allowed tax bound';
  END IF;

  INSERT INTO public.transactions (
    invoice_number,
    total_amount,
    payment_method,
    cashier_id
  )
  VALUES (
    p_invoice_number,
    p_total_amount,
    p_payment_method,
    v_uid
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
    NULLIF(item->>'product_id', '')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(p_items) AS item;

  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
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
