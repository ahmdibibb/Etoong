-- Phase 3 Stage 2 EXPAND: register-aware RPC, isolated financial engine,
-- reconciliation, legacy compatibility telemetry, and private internal paths.
-- Legacy mutators remain available until the separately approved enforce stage.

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

-- The old checkout implementation owns a legacy idempotency cache. Rename it
-- once, then replace it with one financial core that has no receipt lookup.
DO $$
BEGIN
  IF to_regprocedure(
       'public.create_transaction_with_items_internal(uuid,uuid,uuid,uuid,text,integer,text,uuid,jsonb,integer,boolean,text)'
     ) IS NULL
     AND to_regprocedure(
       'public.create_transaction_with_items_legacy_engine(text,integer,text,uuid,jsonb,integer,boolean,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.create_transaction_with_items(
      TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
    ) RENAME TO create_transaction_with_items_legacy_engine;
  END IF;
END
$$;

-- Keep the Phase 2 implementations behind private names so the public legacy
-- signatures can add rollout telemetry without changing their behavior.
DO $$
BEGIN
  IF to_regprocedure(
       'public.open_cash_shift_legacy_internal(integer,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
      RENAME TO open_cash_shift_legacy_internal;
  END IF;
  IF to_regprocedure(
       'public.close_cash_shift_legacy_internal(uuid,integer,text,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
      RENAME TO close_cash_shift_legacy_internal;
  END IF;
  IF to_regprocedure(
       'public.record_cash_movement_legacy_internal(uuid,text,integer,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
      RENAME TO record_cash_movement_legacy_internal;
  END IF;
  IF to_regprocedure(
       'public.convert_held_order_to_sale_legacy_internal(uuid,text,integer,text,uuid,jsonb,integer,boolean,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.convert_held_order_to_sale(
      UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
    ) RENAME TO convert_held_order_to_sale_legacy_internal;
  END IF;
END
$$;

REVOKE ALL ON FUNCTION public.open_cash_shift_legacy_internal(INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.close_cash_shift_legacy_internal(
  UUID, INTEGER, TEXT, TEXT, TEXT
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_cash_movement_legacy_internal(
  UUID, TEXT, INTEGER, TEXT
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale_legacy_internal(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon, authenticated, service_role;

ALTER FUNCTION public.open_cash_shift_legacy_internal(INTEGER, TEXT, TEXT)
  SET search_path = pg_catalog, public;
ALTER FUNCTION public.close_cash_shift_legacy_internal(
  UUID, INTEGER, TEXT, TEXT, TEXT
) SET search_path = pg_catalog, public;
ALTER FUNCTION public.record_cash_movement_legacy_internal(
  UUID, TEXT, INTEGER, TEXT
) SET search_path = pg_catalog, public;
ALTER FUNCTION public.convert_held_order_to_sale_legacy_internal(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) SET search_path = pg_catalog, public;

CREATE OR REPLACE FUNCTION public.record_phase3_legacy_rpc_usage(
  p_store_id UUID,
  p_rpc_name TEXT,
  p_register_id UUID DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF auth.uid() IS NULL
     OR p_store_id IS NULL
     OR public.current_store_id() IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Akses telemetry legacy ditolak' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    p_store_id, auth.uid(), 'phase3.legacy_rpc_used', 'rpc', NULL,
    jsonb_build_object(
      'rpc_name', p_rpc_name,
      'register_id', p_register_id,
      'recorded_at', NOW()
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.record_phase3_legacy_rpc_usage(UUID, TEXT, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- Enforce readiness needs positive evidence of v2 clients, not just the absence
-- of legacy telemetry. Each v2 write records one row per actor/store/RPC/day.
CREATE OR REPLACE FUNCTION public.report_phase3_client_capability(
  p_rpc_name TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses telemetry klien ditolak' USING ERRCODE = '42501';
  END IF;
  IF p_rpc_name IS NULL
     OR p_rpc_name NOT IN (
       'create_transaction_with_items_v2',
       'open_cash_shift_v2',
       'close_cash_shift_v2',
       'record_cash_movement_v2'
     ) THEN
    RAISE EXCEPTION 'Nama RPC telemetry tidak dikenal' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  )
  SELECT v_store, v_actor, 'phase3.v2_rpc_used', 'rpc', NULL,
         jsonb_build_object('rpc_name', p_rpc_name, 'recorded_at', NOW())
  WHERE NOT EXISTS (
    SELECT 1 FROM public.store_activity_log
    WHERE store_id = v_store
      AND actor_id = v_actor
      AND action = 'phase3.v2_rpc_used'
      AND detail->>'rpc_name' = p_rpc_name
      AND created_at >= date_trunc('day', NOW())
  );
END;
$$;

REVOKE ALL ON FUNCTION public.report_phase3_client_capability(TEXT)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.report_phase3_client_capability(TEXT)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.resolve_active_shift_v2(
  p_actor_id UUID,
  p_store_id UUID,
  p_register_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_shift UUID;
BEGIN
  IF p_actor_id IS NULL
     OR auth.uid() IS DISTINCT FROM p_actor_id
     OR public.current_store_id() IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Akses shift aktif ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  JOIN public.registers r
    ON r.id = cs.register_id AND r.store_id = cs.store_id
  WHERE cs.store_id = p_store_id
    AND cs.register_id = p_register_id
    AND cs.status = 'open'
    AND cs.opened_by = p_actor_id
    AND r.is_active
  FOR UPDATE OF cs;

  IF v_shift IS NULL THEN
    RAISE EXCEPTION
      'Shift kasir belum dibuka pada register ini atau bukan milik pengguna aktif.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN v_shift;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_active_shift_v2(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.create_transaction_with_items_internal(
  p_actor_id UUID,
  p_store_id UUID,
  p_register_id UUID,
  p_shift_id UUID,
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB,
  p_discount_amount INTEGER,
  p_is_tax_exempt BOOLEAN,
  p_tax_exempt_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_tax_enabled BOOLEAN;
  v_tax_rate NUMERIC(5, 2);
  v_inventory_enabled BOOLEAN;
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_line RECORD;
  v_product_id UUID;
  v_qty INTEGER;
  v_line_no INTEGER := 0;
  v_item_discount INTEGER;
  v_db_name TEXT;
  v_db_price INTEGER;
  v_track_stock BOOLEAN;
  v_is_service BOOLEAN;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_taxable_base INTEGER;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_final_tax_exempt BOOLEAN := FALSE;
  v_final_tax_exempt_reason TEXT;
  v_built_items JSONB := '[]'::JSONB;
  v_stock_key TEXT;
BEGIN
  IF p_actor_id IS NULL
     OR auth.uid() IS DISTINCT FROM p_actor_id
     OR public.current_store_id() IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Konteks actor atau cabang transaksi tidak sah'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.require_store_permission(p_store_id, 'pos.sell');

  IF p_cashier_id IS DISTINCT FROM p_actor_id THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login'
      USING ERRCODE = '42501';
  END IF;
  IF (p_register_id IS NULL) IS DISTINCT FROM (p_shift_id IS NULL) THEN
    RAISE EXCEPTION 'Register dan shift harus diberikan bersama'
      USING ERRCODE = '23514';
  END IF;

  IF p_shift_id IS NOT NULL THEN
    PERFORM 1
    FROM public.cash_shifts cs
    JOIN public.registers r
      ON r.id = cs.register_id AND r.store_id = cs.store_id
    WHERE cs.id = p_shift_id
      AND cs.store_id = p_store_id
      AND cs.register_id = p_register_id
      AND cs.status = 'open'
      AND cs.opened_by = p_actor_id
      AND r.is_active
    FOR UPDATE OF cs;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Shift dan register transaksi tidak cocok atau sudah ditutup'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  SELECT COALESCE(s.tax_enabled, FALSE),
         COALESCE(s.tax_rate, 0),
         COALESCE(s.inventory_enabled, FALSE)
  INTO v_tax_enabled, v_tax_rate, v_inventory_enabled
  FROM public.stores s
  WHERE s.id = p_store_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %. Harus Cash, EDC, atau Transfer.',
      p_payment_method;
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Daftar item harus berupa array JSON';
  END IF;
  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaksi wajib memiliki minimal satu item';
  END IF;
  IF p_discount_amount IS NULL OR p_discount_amount < 0 THEN
    RAISE EXCEPTION 'Diskon transaksi tidak boleh bernilai negatif';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION WHEN invalid_text_representation THEN
      RAISE EXCEPTION 'product_id tidak valid';
    END;
    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Setiap item wajib memiliki product_id yang valid';
    END IF;

    v_qty := (v_item->>'quantity')::INTEGER;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid (harus > 0)';
    END IF;
    v_item_discount := COALESCE((v_item->>'discount_amount')::INTEGER, 0);
    IF v_item_discount < 0 THEN
      RAISE EXCEPTION 'Diskon item tidak boleh negatif';
    END IF;

    SELECT pr.name, pr.price, pr.track_stock, COALESCE(pr.is_service, FALSE)
    INTO v_db_name, v_db_price, v_track_stock, v_is_service
    FROM public.products pr
    WHERE pr.id = v_product_id AND pr.store_id = p_store_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk % tidak ditemukan atau bukan milik toko ini', v_product_id;
    END IF;
    IF v_is_service AND v_track_stock THEN
      RAISE EXCEPTION 'Produk % dikonfigurasi sebagai jasa tetapi melacak stok', v_db_name;
    END IF;
    IF v_item_discount > (v_qty * v_db_price) THEN
      RAISE EXCEPTION 'Diskon item (%) melebihi subtotal produk (%) untuk %',
        v_item_discount, (v_qty * v_db_price), v_db_name;
    END IF;

    v_line_sub := (v_qty * v_db_price) - v_item_discount;
    v_items_sum := v_items_sum + v_line_sub;
    v_built_items := v_built_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'discount_amount', v_item_discount,
      'subtotal', v_line_sub
    ));
  END LOOP;

  IF p_discount_amount > v_items_sum THEN
    RAISE EXCEPTION 'Diskon transaksi (%) melebihi total subtotal item (%)',
      p_discount_amount, v_items_sum;
  END IF;
  v_taxable_base := GREATEST(0, v_items_sum - p_discount_amount);
  IF p_is_tax_exempt THEN
    v_final_tax_exempt := TRUE;
    v_final_tax_exempt_reason := NULLIF(btrim(p_tax_exempt_reason), '');
    IF v_final_tax_exempt_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan bebas pajak wajib diisi jika transaksi bebas pajak diaktifkan';
    END IF;
  ELSIF v_tax_enabled AND v_tax_rate > 0 THEN
    v_tax := GREATEST(
      0,
      ROUND((v_taxable_base * v_tax_rate / 100.0)::NUMERIC, 0)::INTEGER
    );
  END IF;
  v_total := v_taxable_base + v_tax;

  IF p_total_amount IS NOT NULL
     AND ABS(p_total_amount - v_total) > 1
     AND ABS(p_total_amount - v_taxable_base) > 1 THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server (diharapkan: %, diterima: %)',
      v_total, p_total_amount;
  END IF;

  INSERT INTO public.transactions (
    invoice_number, subtotal, discount_amount, tax_amount, total_amount,
    payment_method, cashier_id, store_id, status,
    is_tax_exempt, tax_exempt_reason, shift_id, register_id
  ) VALUES (
    p_invoice_number, v_items_sum, p_discount_amount, v_tax, v_total,
    p_payment_method, p_actor_id, p_store_id, 'completed',
    v_final_tax_exempt, v_final_tax_exempt_reason, p_shift_id, p_register_id
  ) RETURNING id INTO v_transaction_id;

  INSERT INTO public.transaction_items (
    transaction_id, product_id, product_name, product_price,
    quantity, discount_amount, subtotal
  )
  SELECT v_transaction_id,
         (item->>'product_id')::UUID,
         item->>'product_name',
         (item->>'product_price')::INTEGER,
         (item->>'quantity')::INTEGER,
         COALESCE((item->>'discount_amount')::INTEGER, 0),
         (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(v_built_items) AS item;

  IF v_inventory_enabled THEN
    FOR v_line IN
      SELECT id, product_id, quantity
      FROM public.transaction_items
      WHERE transaction_id = v_transaction_id
      ORDER BY id
    LOOP
      v_line_no := v_line_no + 1;
      SELECT pr.track_stock, COALESCE(pr.is_service, FALSE)
      INTO v_track_stock, v_is_service
      FROM public.products pr
      WHERE pr.id = v_line.product_id AND pr.store_id = p_store_id;

      IF FOUND AND v_track_stock AND NOT v_is_service THEN
        v_stock_key := 'sale:' || v_transaction_id::TEXT || ':' || v_line.id::TEXT;
        PERFORM public.apply_stock_movement(
          p_store_id, v_line.product_id, 'sale', -v_line.quantity,
          'transaction', v_transaction_id, v_line.id, v_stock_key,
          NULL, p_actor_id
        );
      END IF;
    END LOOP;
  END IF;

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
    'shift_id', t.shift_id,
    'register_id', t.register_id,
    'is_tax_exempt', t.is_tax_exempt,
    'tax_exempt_reason', t.tax_exempt_reason,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
        'discount_amount', ti.discount_amount,
        'subtotal', ti.subtotal
      )), '[]'::JSONB)
      FROM public.transaction_items ti
      WHERE ti.transaction_id = t.id
    )
  ) INTO v_result
  FROM public.transactions t
  WHERE t.id = v_transaction_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.create_transaction_with_items_internal(
  UUID, UUID, UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.apply_stock_movement(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, UUID, TEXT, TEXT, UUID, BOOLEAN
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

DROP FUNCTION IF EXISTS public.create_transaction_with_items_legacy_engine(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
);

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
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_shift UUID;
  v_register UUID;
  v_shift_required BOOLEAN := FALSE;
  v_cached JSONB;
  v_result JSONB;
  v_hash TEXT;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_cashier_id IS NOT NULL AND p_cashier_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;

  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'create_transaction_with_items', v_store
  );

  -- Same lock namespace as the v2 checkout so a retry that crosses a client
  -- upgrade serialises against the v2 path instead of racing it.
  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext(
      'sale-v2:' || v_store::TEXT || ':' || p_idempotency_key
    ));
    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store
      AND scope = 'create_transaction'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  SELECT COALESCE(require_open_shift, FALSE)
  INTO v_shift_required
  FROM public.stores
  WHERE id = v_store;

  SELECT cs.id, cs.register_id INTO v_shift, v_register
  FROM public.cash_shifts cs
  WHERE cs.store_id = v_store
    AND cs.register_id = v_store
    AND cs.status = 'open'
    AND cs.opened_by = v_actor
  FOR UPDATE;

  IF v_shift IS NULL AND v_shift_required THEN
    RAISE EXCEPTION
      'Shift kasir belum dibuka pada register legacy default.';
  END IF;

  v_result := public.create_transaction_with_items_internal(
    v_actor, v_store, v_register, v_shift,
    p_invoice_number, p_total_amount, p_payment_method, v_actor,
    p_items, p_discount_amount, p_is_tax_exempt, p_tax_exempt_reason
  );

  IF p_idempotency_key IS NOT NULL THEN
    -- Store the v2-compatible payload hash and context so a v2 retry can prove
    -- this receipt is the same business operation. Receipts written before the
    -- Expand stage keep NULL context and are never adopted by v2.
    v_hash := md5(jsonb_build_object(
      'register_id', v_store,
      'invoice_number', p_invoice_number,
      'total_amount', p_total_amount,
      'payment_method', p_payment_method,
      'cashier_id', v_actor,
      'items', p_items,
      'discount_amount', p_discount_amount,
      'is_tax_exempt', p_is_tax_exempt,
      'tax_exempt_reason', NULLIF(btrim(COALESCE(p_tax_exempt_reason, '')), '')
    )::TEXT);
    INSERT INTO public.rpc_idempotency (
      store_id, scope, idempotency_key, actor_id, register_id,
      shift_id, payload_hash, response
    ) VALUES (
      v_store, 'create_transaction', p_idempotency_key, v_actor, v_store,
      v_shift, v_hash, v_result
    ) ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;
  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;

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
  PERFORM public.report_phase3_client_capability('open_cash_shift_v2');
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
  v_transaction UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'pos.sell');
  PERFORM public.report_phase3_client_capability('create_transaction_with_items_v2');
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

    BEGIN
      v_transaction := (v_receipt.response->>'id')::UUID;
    EXCEPTION WHEN invalid_text_representation OR null_value_not_allowed THEN
      RAISE EXCEPTION 'CONFLICT: receipt checkout v2 tidak valid'
        USING ERRCODE = '23505';
    END;
    IF v_receipt.shift_id IS NULL OR NOT EXISTS (
      SELECT 1
      FROM public.transactions t
      WHERE t.id = v_transaction
        AND t.store_id = v_store
        AND t.register_id = p_register_id
        AND t.shift_id = v_receipt.shift_id
        AND t.cashier_id = v_actor
    ) THEN
      RAISE EXCEPTION 'CONFLICT: receipt checkout v2 tidak sesuai transaksi tersimpan'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;

  -- Cross-version reconciliation. A client that upgraded after a legacy sale
  -- retries with the same operation key. The legacy receipt is adopted only
  -- when it was written after Expand (actor/register/shift/hash recorded), the
  -- payload hash is identical, and the persisted transaction proves the same
  -- store/register/shift/cashier. Anything else is a different operation or an
  -- unprovable one, so it fails closed for manual reconciliation instead of
  -- creating a second financial write.
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'create_transaction'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.register_id IS DISTINCT FROM p_register_id
       OR v_receipt.shift_id IS NULL
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: key checkout dipakai operasi berbeda; rekonsiliasi manual diperlukan'
        USING ERRCODE = '23505';
    END IF;
    BEGIN
      v_transaction := (v_receipt.response->>'id')::UUID;
    EXCEPTION WHEN invalid_text_representation OR null_value_not_allowed THEN
      RAISE EXCEPTION 'CONFLICT: receipt legacy tidak valid untuk rekonsiliasi'
        USING ERRCODE = '23505';
    END;
    IF NOT EXISTS (
      SELECT 1
      FROM public.transactions t
      WHERE t.id = v_transaction
        AND t.store_id = v_store
        AND t.register_id = p_register_id
        AND t.shift_id = v_receipt.shift_id
        AND t.cashier_id = v_actor
    ) THEN
      RAISE EXCEPTION 'CONFLICT: receipt legacy tidak sesuai transaksi tersimpan'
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

  v_shift := public.resolve_active_shift_v2(v_actor, v_store, p_register_id);
  v_result := public.create_transaction_with_items_internal(
    v_actor, v_store, p_register_id, v_shift,
    p_invoice_number, p_total_amount, p_payment_method, p_cashier_id,
    p_items, p_discount_amount, p_is_tax_exempt, p_tax_exempt_reason
  );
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
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_scoped_key TEXT;
  v_order public.saved_orders%ROWTYPE;
  v_result JSONB;
  v_transaction UUID;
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

  BEGIN
    v_transaction := (v_result->>'id')::UUID;
  EXCEPTION WHEN invalid_text_representation OR null_value_not_allowed THEN
    RAISE EXCEPTION 'Hasil checkout Saved Order tidak memuat transaksi valid'
      USING ERRCODE = '23514';
  END;
  IF v_transaction IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.transactions t
    WHERE t.id = v_transaction
      AND t.store_id = v_store
      AND t.register_id = p_register_id
      AND t.shift_id = (v_result->>'shift_id')::UUID
      AND t.cashier_id = v_actor
      AND t.status = 'completed'
  ) THEN
    RAISE EXCEPTION 'Hasil checkout Saved Order tidak sesuai actor, cabang, register, atau shift'
      USING ERRCODE = '23514';
  END IF;

  IF v_order.status = 'converted'
     AND v_order.completed_transaction_id IS DISTINCT FROM v_transaction THEN
    RAISE EXCEPTION 'CONFLICT: receipt checkout tidak sesuai transaksi Saved Order'
      USING ERRCODE = '23505';
  END IF;
  IF v_order.status <> 'converted' THEN
    UPDATE public.saved_orders
    SET status = 'converted',
        completed_transaction_id = v_transaction,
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
  PERFORM public.report_phase3_client_capability('record_cash_movement_v2');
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
  PERFORM public.report_phase3_client_capability('close_cash_shift_v2');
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

-- Stage 2 keeps the public legacy signatures operational. Each wrapper records
-- usage before delegating to the exact Phase 2 implementation.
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
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'convert_held_order_to_sale', v_store
  );
  RETURN public.convert_held_order_to_sale_legacy_internal(
    p_order_id, p_invoice_number, p_total_amount, p_payment_method,
    p_cashier_id, p_items, p_discount_amount, p_is_tax_exempt,
    p_tax_exempt_reason, p_idempotency_key
  );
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
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_existing UUID;
  v_id UUID;
  v_number TEXT;
  v_cached JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.open');
  IF p_opening_cash IS NULL OR p_opening_cash < 0 THEN
    RAISE EXCEPTION 'Kas awal tidak boleh negatif';
  END IF;
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'open_cash_shift', v_store
  );

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext(
      'shift-open:' || v_store::TEXT || ':' || p_idempotency_key
    ));
    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store
      AND scope = 'open_cash_shift'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext(
    'shift-register:' || v_store::TEXT || ':' || v_store::TEXT
  ));
  PERFORM 1 FROM public.registers
  WHERE id = v_store AND store_id = v_store AND is_active
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register legacy default tidak aktif' USING ERRCODE = '23514';
  END IF;

  SELECT id INTO v_existing
  FROM public.cash_shifts
  WHERE store_id = v_store AND register_id = v_store AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Register default sudah memiliki shift aktif (%)', v_existing;
  END IF;
  SELECT id INTO v_existing
  FROM public.cash_shifts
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
    v_store, v_store, v_number, 'open', p_opening_cash,
    NULLIF(btrim(COALESCE(p_notes, '')), ''), v_actor, p_idempotency_key
  ) RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'shift.opened', 'cash_shift', v_id,
    jsonb_build_object('register_id', v_store, 'opening_cash', p_opening_cash)
  );
  v_cached := jsonb_build_object(
    'id', v_id, 'store_id', v_store, 'register_id', v_store,
    'shift_number', v_number, 'status', 'open',
    'opening_cash', p_opening_cash, 'opened_by', v_actor,
    'opened_at', NOW()
  );

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (
      store_id, scope, idempotency_key, response
    ) VALUES (
      v_store, 'open_cash_shift', p_idempotency_key, v_cached
    ) ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;
  RETURN v_cached;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_active_cash_shift()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_row public.cash_shifts%ROWTYPE;
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT * INTO v_row
  FROM public.cash_shifts
  WHERE store_id = v_store
    AND register_id = v_store
    AND status = 'open'
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;
  RETURN jsonb_build_object(
    'id', v_row.id, 'store_id', v_row.store_id,
    'register_id', v_row.register_id,
    'shift_number', v_row.shift_number, 'status', v_row.status,
    'opening_cash', v_row.opening_cash, 'opened_by', v_row.opened_by,
    'opened_at', v_row.opened_at
  );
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
DECLARE
  v_store UUID := public.current_store_id();
  v_register UUID;
BEGIN
  SELECT register_id INTO v_register
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'close_cash_shift', v_register
  );
  RETURN public.close_cash_shift_legacy_internal(
    p_shift_id, p_closing_cash, p_difference_reason,
    p_closing_notes, p_idempotency_key
  );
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
DECLARE
  v_store UUID := public.current_store_id();
  v_register UUID;
BEGIN
  SELECT register_id INTO v_register
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'record_cash_movement', v_register
  );
  RETURN public.record_cash_movement_legacy_internal(
    p_shift_id, p_type, p_amount, p_reason
  );
END;
$$;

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
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_cash_shift()
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  FROM PUBLIC, anon;

-- F-01: the legacy resolver returns the open shift of any store_id it is given
-- and is only needed by SECURITY DEFINER legacy paths, which run as the owner.
-- No API role may call it directly.
REVOKE ALL ON FUNCTION public.resolve_active_shift(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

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
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_cash_shift()
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  TO authenticated;
