-- Phase 3 B2/B3: register-aware RPC, mandatory shift, reconciliation, and
-- fail-closed legacy checkout cutover.

ALTER TABLE public.rpc_idempotency
  ADD COLUMN IF NOT EXISTS actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS register_id UUID REFERENCES public.registers(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS shift_id UUID REFERENCES public.cash_shifts(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS payload_hash TEXT;

CREATE INDEX IF NOT EXISTS idx_rpc_idempotency_actor_register
  ON public.rpc_idempotency (actor_id, register_id, created_at DESC);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_open_requires_register'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_open_requires_register
      CHECK (status <> 'open' OR register_id IS NOT NULL);
  END IF;
END
$$;

-- Preserve the tested pricing/tax/stock/ledger engine under a private name.
-- Replay-safe migration: on rerun the internal function already exists.
DO $$
BEGIN
  IF to_regprocedure(
       'public.create_transaction_with_items_internal(text,integer,text,uuid,jsonb,integer,boolean,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.create_transaction_with_items(
      TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
    ) RENAME TO create_transaction_with_items_internal;
  END IF;
END
$$;

REVOKE ALL ON FUNCTION public.create_transaction_with_items_internal(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon, authenticated;

-- Mandatory resolver. Only v2 sets the transaction-local register context.
CREATE OR REPLACE FUNCTION public.resolve_active_shift(p_store_id UUID)
RETURNS UUID
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_register_text TEXT := NULLIF(
    current_setting('app.phase3_register_id', TRUE),
    ''
  );
  v_register UUID;
  v_shift UUID;
BEGIN
  IF p_store_id IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF v_register_text IS NULL THEN
    RAISE EXCEPTION
      'Upgrade aplikasi diperlukan: checkout wajib membawa register aktif.'
      USING ERRCODE = '0A000';
  END IF;

  BEGIN
    v_register := v_register_text::UUID;
  EXCEPTION WHEN invalid_text_representation THEN
    RAISE EXCEPTION 'Register tidak valid' USING ERRCODE = '22023';
  END;

  IF NOT EXISTS (
    SELECT 1 FROM public.registers r
    WHERE r.id = v_register
      AND r.store_id = p_store_id
      AND r.is_active
  ) THEN
    RAISE EXCEPTION 'Register tidak aktif atau bukan milik cabang ini'
      USING ERRCODE = '42501';
  END IF;

  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id
    AND cs.register_id = v_register
    AND cs.status = 'open'
    AND cs.opened_by = auth.uid()
  FOR UPDATE;

  IF v_shift IS NULL THEN
    RAISE EXCEPTION
      'Shift kasir belum dibuka pada register ini atau bukan milik pengguna aktif.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN v_shift;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_active_shift(UUID)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.list_authorized_registers(
  p_include_inactive BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'store_id', r.store_id,
        'code', r.code,
        'name', r.name,
        'is_active', r.is_active,
        'active_shift_id', cs.id,
        'active_shift_owner_id', cs.opened_by
      ) ORDER BY r.name, r.code
    )
    FROM public.registers r
    LEFT JOIN public.cash_shifts cs
      ON cs.register_id = r.id AND cs.status = 'open'
    WHERE r.store_id = v_store
      AND (COALESCE(p_include_inactive, FALSE) OR r.is_active)
  ), '[]'::JSONB);
END;
$$;

CREATE OR REPLACE FUNCTION public.create_register(
  p_code TEXT,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_id UUID;
  v_code TEXT := upper(NULLIF(btrim(COALESCE(p_code, '')), ''));
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
BEGIN
  IF v_store IS NULL OR public.store_role_of(v_store) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Akses pengelolaan register ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION 'Kode dan nama register wajib diisi' USING ERRCODE = '23514';
  END IF;
  INSERT INTO public.registers (store_id, code, name, created_by)
  VALUES (v_store, v_code, v_name, auth.uid())
  RETURNING id INTO v_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'register.created', 'register', v_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );
  RETURN jsonb_build_object(
    'id', v_id, 'store_id', v_store, 'code', v_code,
    'name', v_name, 'is_active', TRUE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_register(
  p_register_id UUID,
  p_code TEXT,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_code TEXT := upper(NULLIF(btrim(COALESCE(p_code, '')), ''));
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
  v_active BOOLEAN;
BEGIN
  IF v_store IS NULL OR public.store_role_of(v_store) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Akses pengelolaan register ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION 'Kode dan nama register wajib diisi' USING ERRCODE = '23514';
  END IF;
  UPDATE public.registers
  SET code = v_code, name = v_name, updated_at = NOW()
  WHERE id = p_register_id AND store_id = v_store
  RETURNING is_active INTO v_active;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'register.updated', 'register', p_register_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'store_id', v_store, 'code', v_code,
    'name', v_name, 'is_active', v_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_register_active(
  p_register_id UUID,
  p_is_active BOOLEAN,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  IF v_store IS NULL OR public.store_role_of(v_store) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Akses pengelolaan register ditolak' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.registers
  WHERE id = p_register_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF v_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan penonaktifan register wajib diisi' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.cash_shifts
      WHERE register_id = p_register_id AND status = 'open'
    ) THEN
      RAISE EXCEPTION 'Register masih memiliki shift aktif' USING ERRCODE = '23514';
    END IF;
  END IF;
  UPDATE public.registers
  SET is_active = COALESCE(p_is_active, FALSE), updated_at = NOW()
  WHERE id = p_register_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(),
    CASE WHEN COALESCE(p_is_active, FALSE)
      THEN 'register.activated' ELSE 'register.deactivated' END,
    'register', p_register_id,
    jsonb_build_object('reason', v_reason)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.open_cash_shift_v2(
  p_register_id UUID,
  p_opening_cash INTEGER,
  p_notes TEXT,
  p_idempotency_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_existing UUID;
  v_id UUID;
  v_number TEXT;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.open');
  IF p_register_id IS NULL OR p_opening_cash IS NULL OR p_opening_cash < 0 THEN
    RAISE EXCEPTION 'Register wajib dan kas awal tidak boleh negatif';
  END IF;
  IF v_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.registers
    WHERE id = p_register_id AND store_id = v_store
  ) THEN
    RAISE EXCEPTION 'Register bukan milik cabang aktif' USING ERRCODE = '42501';
  END IF;
  v_hash := md5(jsonb_build_object(
    'register_id', p_register_id,
    'opening_cash', p_opening_cash,
    'notes', NULLIF(btrim(COALESCE(p_notes, '')), '')
  )::TEXT);
  PERFORM pg_advisory_xact_lock(hashtext(
    'shift-open-v2:' || v_store::TEXT || ':' || v_key
  ));
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'open_cash_shift_v2'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.register_id IS DISTINCT FROM p_register_id
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;

  PERFORM 1 FROM public.registers
  WHERE id = p_register_id AND store_id = v_store AND is_active
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak aktif' USING ERRCODE = '23514';
  END IF;
  SELECT id INTO v_existing FROM public.cash_shifts
  WHERE register_id = p_register_id AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Register sudah memiliki shift aktif (%)', v_existing;
  END IF;
  SELECT id INTO v_existing FROM public.cash_shifts
  WHERE opened_by = v_actor AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Kasir sudah memiliki shift aktif (%)', v_existing;
  END IF;

  v_number := 'SH-' || to_char(NOW(), 'YYYYMMDD') || '-' ||
    upper(substr(replace(gen_random_uuid()::TEXT, '-', ''), 1, 5));
  INSERT INTO public.cash_shifts (
    store_id, register_id, shift_number, status, opening_cash,
    notes, opened_by, open_idempotency_key
  ) VALUES (
    v_store, p_register_id, v_number, 'open', p_opening_cash,
    NULLIF(btrim(COALESCE(p_notes, '')), ''), v_actor, v_key
  ) RETURNING id INTO v_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'shift.opened', 'cash_shift', v_id,
    jsonb_build_object('register_id', p_register_id, 'opening_cash', p_opening_cash)
  );
  v_result := jsonb_build_object(
    'id', v_id, 'store_id', v_store, 'register_id', p_register_id,
    'shift_number', v_number, 'status', 'open',
    'opening_cash', p_opening_cash, 'opened_by', v_actor,
    'opened_at', NOW()
  );
  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'open_cash_shift_v2', v_key, v_actor, p_register_id,
    v_id, v_hash, v_result
  );
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_active_cash_shift_v2(
  p_register_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.registers
    WHERE id = p_register_id AND store_id = v_store
  ) THEN
    RAISE EXCEPTION 'Register bukan milik cabang aktif' USING ERRCODE = '42501';
  END IF;
  SELECT jsonb_build_object(
    'id', cs.id, 'store_id', cs.store_id, 'register_id', cs.register_id,
    'shift_number', cs.shift_number, 'status', cs.status,
    'opening_cash', cs.opening_cash, 'opened_by', cs.opened_by,
    'opened_at', cs.opened_at
  ) INTO v_result
  FROM public.cash_shifts cs
  WHERE cs.register_id = p_register_id AND cs.status = 'open';
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_transaction_with_items_v2(
  p_register_id UUID,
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
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_result JSONB;
  v_shift UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'pos.sell');
  IF p_cashier_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;
  IF v_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.registers
    WHERE id = p_register_id AND store_id = v_store
  ) THEN
    RAISE EXCEPTION 'Register bukan milik cabang aktif' USING ERRCODE = '42501';
  END IF;
  v_hash := md5(jsonb_build_object(
    'register_id', p_register_id,
    'invoice_number', p_invoice_number,
    'total_amount', p_total_amount,
    'payment_method', p_payment_method,
    'cashier_id', p_cashier_id,
    'items', p_items,
    'discount_amount', p_discount_amount,
    'is_tax_exempt', p_is_tax_exempt,
    'tax_exempt_reason', NULLIF(btrim(COALESCE(p_tax_exempt_reason, '')), '')
  )::TEXT);
  PERFORM pg_advisory_xact_lock(hashtext(
    'sale-v2:' || v_store::TEXT || ':' || v_key
  ));
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'create_transaction_v2'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.register_id IS DISTINCT FROM p_register_id
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.registers
    WHERE id = p_register_id AND store_id = v_store AND is_active
  ) THEN
    RAISE EXCEPTION 'Register tidak aktif' USING ERRCODE = '23514';
  END IF;

  PERFORM set_config('app.phase3_register_id', p_register_id::TEXT, TRUE);
  v_result := public.create_transaction_with_items_internal(
    p_invoice_number, p_total_amount, p_payment_method, p_cashier_id,
    p_items, p_discount_amount, p_is_tax_exempt, p_tax_exempt_reason,
    'phase3:' || v_key
  );
  v_shift := (v_result->>'shift_id')::UUID;
  v_result := v_result || jsonb_build_object('register_id', p_register_id);
  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'create_transaction_v2', v_key, v_actor, p_register_id,
    v_shift, v_hash, v_result
  );
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale_v2(
  p_register_id UUID,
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
DECLARE
  v_store UUID := public.current_store_id();
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_scoped_key TEXT;
  v_order public.saved_orders%ROWTYPE;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'pos.sell');
  IF v_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key wajib diisi' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO v_order FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_order.status = 'converted'
     AND v_order.checkout_idempotency_key IS DISTINCT FROM v_key THEN
    RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
      v_order.completed_transaction_id USING ERRCODE = '23505';
  END IF;
  IF v_order.status NOT IN ('held', 'resumed', 'converted') THEN
    RAISE EXCEPTION 'Pesanan tidak dapat dibayar dari status %', v_order.status;
  END IF;
  v_scoped_key := 'held:' || p_order_id::TEXT || ':' || v_key;
  v_result := public.create_transaction_with_items_v2(
    p_register_id, p_invoice_number, p_total_amount, p_payment_method,
    p_cashier_id, p_items, p_discount_amount, p_is_tax_exempt,
    p_tax_exempt_reason, v_scoped_key
  );
  IF v_order.status <> 'converted' THEN
    UPDATE public.saved_orders
    SET status = 'converted',
        completed_transaction_id = (v_result->>'id')::UUID,
        checkout_idempotency_key = v_key,
        version = v_order.version + 1,
        updated_at = timezone('utc'::TEXT, NOW())
    WHERE id = p_order_id AND store_id = v_store;
  END IF;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_cash_movement_v2(
  p_shift_id UUID,
  p_type TEXT,
  p_amount INTEGER,
  p_reason TEXT,
  p_idempotency_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_shift public.cash_shifts%ROWTYPE;
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.cash_movement');
  IF p_type NOT IN ('cash_in', 'cash_out') OR p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'Jenis atau nominal kas tidak valid';
  END IF;
  IF v_reason IS NULL OR v_key IS NULL THEN
    RAISE EXCEPTION 'Alasan dan idempotency key wajib diisi' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  v_hash := md5(jsonb_build_object(
    'shift_id', p_shift_id, 'type', p_type,
    'amount', p_amount, 'reason', v_reason
  )::TEXT);
  PERFORM pg_advisory_xact_lock(hashtext(
    'cash-movement-v2:' || v_store::TEXT || ':' || v_key
  ));
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'cash_movement_v2'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.shift_id IS DISTINCT FROM p_shift_id
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;
  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store
  FOR UPDATE;
  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Shift sudah ditutup';
  END IF;
  IF v_shift.opened_by IS DISTINCT FROM v_actor
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: shift bukan milik pengguna aktif'
      USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.cash_shift_movements (
    store_id, shift_id, movement_type, amount, reason, created_by
  ) VALUES (
    v_store, p_shift_id, p_type, p_amount, v_reason, v_actor
  ) RETURNING id INTO v_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'shift.cash_movement', 'cash_shift', p_shift_id,
    jsonb_build_object(
      'movement_id', v_id, 'type', p_type, 'amount', p_amount,
      'reason', v_reason, 'register_id', v_shift.register_id
    )
  );
  v_result := jsonb_build_object(
    'id', v_id, 'shift_id', p_shift_id, 'register_id', v_shift.register_id,
    'type', p_type, 'amount', p_amount, 'reason', v_reason
  );
  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'cash_movement_v2', v_key, v_actor, v_shift.register_id,
    p_shift_id, v_hash, v_result
  );
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_cash_shift_summary_v2(
  p_shift_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_shift public.cash_shifts%ROWTYPE;
  v_cash INTEGER := 0;
  v_non_cash INTEGER := 0;
  v_voided INTEGER := 0;
  v_cash_in INTEGER := 0;
  v_cash_out INTEGER := 0;
  v_count INTEGER := 0;
  v_expected INTEGER;
BEGIN
  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_shift.opened_by IS DISTINCT FROM auth.uid()
     AND NOT public.has_store_permission(v_store, 'reports.view')
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ringkasan shift ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_shift.status = 'closed' THEN
    v_cash := v_shift.cash_sales;
    v_non_cash := v_shift.non_cash_sales;
    v_voided := v_shift.voided_cash_total;
    v_cash_in := v_shift.cash_in_total;
    v_cash_out := v_shift.cash_out_total;
    v_count := v_shift.transaction_count;
    v_expected := v_shift.expected_cash;
  ELSE
    SELECT
      COALESCE(SUM(CASE WHEN payment_method = 'Cash' THEN total_amount END), 0),
      COALESCE(SUM(CASE WHEN payment_method <> 'Cash' THEN total_amount END), 0),
      COUNT(*)
    INTO v_cash, v_non_cash, v_count
    FROM public.transactions
    WHERE shift_id = p_shift_id AND status = 'completed';
    SELECT COALESCE(SUM(total_amount), 0) INTO v_voided
    FROM public.transactions
    WHERE shift_id = p_shift_id AND status = 'voided' AND payment_method = 'Cash';
    SELECT
      COALESCE(SUM(CASE WHEN movement_type = 'cash_in' THEN amount END), 0),
      COALESCE(SUM(CASE WHEN movement_type = 'cash_out' THEN amount END), 0)
    INTO v_cash_in, v_cash_out
    FROM public.cash_shift_movements
    WHERE shift_id = p_shift_id;
    v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out;
  END IF;
  RETURN jsonb_build_object(
    'id', v_shift.id, 'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number, 'status', v_shift.status,
    'opened_by', v_shift.opened_by, 'opened_at', v_shift.opened_at,
    'closed_by', v_shift.closed_by, 'closed_at', v_shift.closed_at,
    'opening_cash', v_shift.opening_cash,
    'cash_sales', v_cash, 'non_cash_sales', v_non_cash,
    'voided_cash_total', v_voided,
    'cash_in_total', v_cash_in, 'cash_out_total', v_cash_out,
    'transaction_count', v_count, 'expected_cash', v_expected,
    'closing_cash', v_shift.closing_cash,
    'cash_difference', v_shift.cash_difference,
    'difference_reason', v_shift.difference_reason,
    'closing_notes', v_shift.closing_notes
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.close_cash_shift_v2(
  p_shift_id UUID,
  p_closing_cash INTEGER,
  p_difference_reason TEXT,
  p_closing_notes TEXT,
  p_idempotency_key TEXT,
  p_manager_override_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_shift public.cash_shifts%ROWTYPE;
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_reason TEXT := NULLIF(btrim(COALESCE(p_difference_reason, '')), '');
  v_override TEXT := NULLIF(btrim(COALESCE(p_manager_override_reason, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_cash INTEGER := 0;
  v_non_cash INTEGER := 0;
  v_voided INTEGER := 0;
  v_cash_in INTEGER := 0;
  v_cash_out INTEGER := 0;
  v_count INTEGER := 0;
  v_expected INTEGER;
  v_difference INTEGER;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.close');
  IF p_closing_cash IS NULL OR p_closing_cash < 0 OR v_key IS NULL THEN
    RAISE EXCEPTION 'Kas fisik tidak boleh negatif dan idempotency key wajib';
  END IF;
  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  v_hash := md5(jsonb_build_object(
    'shift_id', p_shift_id, 'closing_cash', p_closing_cash,
    'difference_reason', v_reason,
    'closing_notes', NULLIF(btrim(COALESCE(p_closing_notes, '')), ''),
    'manager_override_reason', v_override
  )::TEXT);
  PERFORM pg_advisory_xact_lock(hashtext(
    'shift-close-v2:' || v_store::TEXT || ':' || v_key
  ));
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'close_cash_shift_v2'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.shift_id IS DISTINCT FROM p_shift_id
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;
  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store
  FOR UPDATE;
  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Shift sudah ditutup pada %', v_shift.closed_at;
  END IF;
  IF v_shift.opened_by IS DISTINCT FROM v_actor THEN
    IF NOT public.has_store_permission(v_store, 'shift.manage') THEN
      RAISE EXCEPTION 'Akses ditolak: shift bukan milik pengguna aktif'
        USING ERRCODE = '42501';
    END IF;
    IF v_override IS NULL THEN
      RAISE EXCEPTION 'Alasan manager override untuk forced close wajib diisi'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  SELECT
    COALESCE(SUM(CASE WHEN payment_method = 'Cash' THEN total_amount END), 0),
    COALESCE(SUM(CASE WHEN payment_method <> 'Cash' THEN total_amount END), 0),
    COUNT(*)
  INTO v_cash, v_non_cash, v_count
  FROM public.transactions
  WHERE shift_id = p_shift_id AND status = 'completed';
  SELECT COALESCE(SUM(total_amount), 0) INTO v_voided
  FROM public.transactions
  WHERE shift_id = p_shift_id AND status = 'voided' AND payment_method = 'Cash';
  SELECT
    COALESCE(SUM(CASE WHEN movement_type = 'cash_in' THEN amount END), 0),
    COALESCE(SUM(CASE WHEN movement_type = 'cash_out' THEN amount END), 0)
  INTO v_cash_in, v_cash_out
  FROM public.cash_shift_movements
  WHERE shift_id = p_shift_id;
  v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out;
  v_difference := p_closing_cash - v_expected;
  IF v_difference <> 0 AND v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan selisih kas wajib diisi (selisih %)', v_difference;
  END IF;
  UPDATE public.cash_shifts
  SET status = 'closed', closed_by = v_actor, closed_at = NOW(),
      cash_sales = v_cash, non_cash_sales = v_non_cash,
      voided_cash_total = v_voided,
      cash_in_total = v_cash_in, cash_out_total = v_cash_out,
      transaction_count = v_count, expected_cash = v_expected,
      closing_cash = p_closing_cash, cash_difference = v_difference,
      difference_reason = v_reason,
      closing_notes = NULLIF(btrim(COALESCE(p_closing_notes, '')), ''),
      close_idempotency_key = v_key
  WHERE id = p_shift_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'shift.closed', 'cash_shift', p_shift_id,
    jsonb_build_object(
      'register_id', v_shift.register_id,
      'expected_cash', v_expected, 'closing_cash', p_closing_cash,
      'difference', v_difference,
      'manager_override_reason', v_override
    )
  );
  v_result := jsonb_build_object(
    'id', p_shift_id, 'store_id', v_store,
    'register_id', v_shift.register_id, 'status', 'closed',
    'opening_cash', v_shift.opening_cash,
    'cash_sales', v_cash, 'non_cash_sales', v_non_cash,
    'voided_cash_total', v_voided,
    'cash_in_total', v_cash_in, 'cash_out_total', v_cash_out,
    'transaction_count', v_count, 'expected_cash', v_expected,
    'closing_cash', p_closing_cash, 'cash_difference', v_difference,
    'closed_at', NOW()
  );
  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'close_cash_shift_v2', v_key, v_actor, v_shift.register_id,
    p_shift_id, v_hash, v_result
  );
  RETURN v_result;
END;
$$;

-- Legacy mutating RPCs cannot infer a register after Phase 3 cutover.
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
    'Upgrade aplikasi diperlukan: checkout wajib membawa register aktif.'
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
    'Upgrade aplikasi diperlukan: checkout saved order wajib membawa register aktif.'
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
    'Upgrade aplikasi diperlukan: tutup shift wajib memakai kontrak register.'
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
    'Upgrade aplikasi diperlukan: pergerakan kas wajib idempotency key.'
    USING ERRCODE = '0A000';
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_default_register_to_legacy_shift
  ON public.cash_shifts;
DROP TRIGGER IF EXISTS trg_assign_register_from_legacy_shift
  ON public.transactions;
DROP FUNCTION IF EXISTS public.assign_default_register_to_legacy_shift();
DROP FUNCTION IF EXISTS public.assign_register_from_legacy_shift();

CREATE OR REPLACE FUNCTION public.assign_register_from_v2_context()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_context TEXT := NULLIF(
    current_setting('app.phase3_register_id', TRUE),
    ''
  );
  v_register UUID;
BEGIN
  IF NEW.shift_id IS NULL OR NEW.register_id IS NOT NULL THEN
    RETURN NEW;
  END IF;
  IF v_context IS NULL THEN
    RAISE EXCEPTION
      'Upgrade aplikasi diperlukan: transaksi wajib membawa register aktif.'
      USING ERRCODE = '0A000';
  END IF;
  v_register := v_context::UUID;
  IF NOT EXISTS (
    SELECT 1 FROM public.cash_shifts cs
    WHERE cs.id = NEW.shift_id
      AND cs.store_id = NEW.store_id
      AND cs.register_id = v_register
      AND cs.status = 'open'
      AND cs.opened_by = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Shift dan register transaksi tidak cocok'
      USING ERRCODE = '23514';
  END IF;
  NEW.register_id := v_register;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_register_from_v2_context
  ON public.transactions;
CREATE TRIGGER trg_assign_register_from_v2_context
  BEFORE INSERT ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.assign_register_from_v2_context();

REVOKE ALL ON FUNCTION public.assign_register_from_v2_context()
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.list_authorized_registers(BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_register(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_register(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_register_active(UUID, BOOLEAN, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.open_cash_shift_v2(UUID, INTEGER, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_cash_shift_v2(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_transaction_with_items_v2(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale_v2(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_cash_movement_v2(UUID, TEXT, INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_cash_shift_summary_v2(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.list_authorized_registers(BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_register(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_register(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_register_active(UUID, BOOLEAN, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.open_cash_shift_v2(UUID, INTEGER, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_cash_shift_v2(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items_v2(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale_v2(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cash_movement_v2(UUID, TEXT, INTEGER, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_cash_shift_summary_v2(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;
