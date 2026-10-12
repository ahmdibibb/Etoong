-- ============================================
-- KOPRAS POS - Atomic Transaction RPC
-- ============================================
-- This function creates a transaction and all its items
-- in a single atomic database transaction.
-- If any part fails, everything is rolled back.
--
-- Run this in Supabase SQL Editor (Dashboard > SQL Editor > New query)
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
  v_transaction_id UUID;
  v_result JSONB;
BEGIN
  -- Validate payment method
  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Invalid payment method: %. Must be Cash, EDC, or Transfer.', p_payment_method;
  END IF;

  -- Validate items array is not empty
  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaction must have at least one item.';
  END IF;

  -- Insert transaction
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
    p_cashier_id
  )
  RETURNING id INTO v_transaction_id;

  -- Insert all items atomically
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
  FROM jsonb_array_elements(p_items) AS item;

  -- Return the complete transaction with items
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
