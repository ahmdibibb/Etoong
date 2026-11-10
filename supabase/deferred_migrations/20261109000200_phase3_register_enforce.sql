-- Phase 3 Stage 3 ENFORCE.
-- This migration is intentionally outside supabase/migrations/. Apply it only
-- after client rollout verification and explicit Product Owner approval.

ALTER TABLE public.stores
  ALTER COLUMN require_open_shift SET DEFAULT TRUE;

UPDATE public.stores
SET require_open_shift = TRUE
WHERE require_open_shift IS DISTINCT FROM TRUE;

DROP TRIGGER IF EXISTS trg_assign_default_register_to_legacy_shift
  ON public.cash_shifts;
DROP TRIGGER IF EXISTS trg_assign_register_from_legacy_shift
  ON public.transactions;
DROP FUNCTION IF EXISTS public.assign_default_register_to_legacy_shift();
DROP FUNCTION IF EXISTS public.assign_register_from_legacy_shift();

CREATE OR REPLACE FUNCTION public.enforce_phase3_transaction_context()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND (
    NEW.store_id IS DISTINCT FROM OLD.store_id
    OR NEW.cashier_id IS DISTINCT FROM OLD.cashier_id
    OR NEW.shift_id IS DISTINCT FROM OLD.shift_id
    OR NEW.register_id IS DISTINCT FROM OLD.register_id
  ) THEN
    RAISE EXCEPTION 'Actor, cabang, register, dan shift transaksi tidak dapat diubah'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'completed'
     AND (NEW.register_id IS NULL OR NEW.shift_id IS NULL) THEN
    RAISE EXCEPTION 'Transaksi baru wajib memiliki register dan shift aktif'
      USING ERRCODE = '23514';
  END IF;

  IF TG_OP = 'INSERT' AND NEW.status = 'completed' AND NOT EXISTS (
    SELECT 1
    FROM public.cash_shifts cs
    JOIN public.registers r
      ON r.id = cs.register_id AND r.store_id = cs.store_id
    WHERE cs.id = NEW.shift_id
      AND cs.store_id = NEW.store_id
      AND cs.register_id = NEW.register_id
      AND cs.status = 'open'
      AND cs.opened_by = auth.uid()
      AND r.is_active
  ) THEN
    RAISE EXCEPTION 'Register dan shift transaksi tidak valid untuk actor aktif'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_phase3_transaction_context()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enforce_phase3_transaction_context
  ON public.transactions;
CREATE TRIGGER trg_enforce_phase3_transaction_context
  BEFORE INSERT OR UPDATE OF store_id, cashier_id, shift_id, register_id, status
  ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.enforce_phase3_transaction_context();

CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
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
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: checkout wajib membawa register dan shift aktif.'
    USING ERRCODE = '0A000';
END;
$$;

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
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: checkout Saved Order wajib membawa register dan shift aktif.'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.open_cash_shift(
  p_opening_cash INTEGER DEFAULT 0,
  p_notes TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: buka shift wajib memilih register.'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.close_cash_shift(
  p_shift_id UUID,
  p_closing_cash INTEGER,
  p_difference_reason TEXT DEFAULT NULL,
  p_closing_notes TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: tutup shift wajib memakai kontrak register v2.'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.record_cash_movement(
  p_shift_id UUID,
  p_type TEXT,
  p_amount INTEGER,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: pergerakan kas wajib memakai kontrak register v2.'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  TO authenticated;

REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;
