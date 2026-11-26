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
    RAISE EXCEPTION 'Akses kasir ditolak' USING ERRCODE = '42501';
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
    IF EXISTS (
      SELECT 1 FROM public.cash_shifts cs
      JOIN public.registers r
        ON r.id = cs.register_id AND r.store_id = cs.store_id
      WHERE cs.store_id = p_store_id
        AND cs.register_id = p_register_id
        AND cs.status = 'open'
        AND cs.opened_by IS DISTINCT FROM p_actor_id
        AND r.is_active
    ) THEN
      RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
        USING ERRCODE = 'P0001';
    END IF;
    RAISE EXCEPTION 'Buka kasir dulu di laci ini.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN v_shift;
END;
$$;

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
  v_has_discount BOOLEAN := COALESCE(p_discount_amount, 0) > 0;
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
    RAISE EXCEPTION 'Laci dan sesi kasir harus ditentukan bersama'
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
      RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
        USING ERRCODE = 'P0001';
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
    IF v_item_discount > 0 THEN
      v_has_discount := TRUE;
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

  -- S-07: izin hanya diminta bila memang ada diskon atau bebas pajak, supaya
  -- Kasir tanpa pos.discount tetap bisa menjual normal.
  IF v_has_discount OR COALESCE(p_is_tax_exempt, FALSE) THEN
    PERFORM public.require_store_permission(p_store_id, 'pos.discount');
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
    RAISE EXCEPTION 'Pelaku, cabang, laci, dan sesi kasir transaksi tidak dapat diubah'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'completed'
     AND (NEW.register_id IS NULL OR NEW.shift_id IS NULL) THEN
    RAISE EXCEPTION 'Transaksi baru harus dicatat di laci yang kasirnya terbuka'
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
    RAISE EXCEPTION 'Laci transaksi tidak valid atau kasir sudah ditutup'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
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
    RAISE EXCEPTION 'Sesi kasir tidak ditemukan di cabang ini' USING ERRCODE = 'P0002';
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
    RAISE EXCEPTION 'Kasir sudah ditutup';
  END IF;
  IF v_shift.opened_by IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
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

CREATE OR REPLACE FUNCTION public.resolve_expense_shift(
  p_store_id UUID,
  p_actor_id UUID,
  p_register_id UUID DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_shift UUID;
  v_opened_by UUID;
  v_open_count INTEGER;
  v_actor_open_count INTEGER;
BEGIN
  IF p_register_id IS NOT NULL THEN
    SELECT cs.id, cs.opened_by INTO v_shift, v_opened_by
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id
      AND cs.register_id = p_register_id
      AND cs.status = 'open';
    IF v_shift IS NULL THEN
      RAISE EXCEPTION 'Buka kasir dulu di laci ini sebelum mencatat pengeluaran.'
        USING ERRCODE = 'P0001';
    END IF;
    IF v_opened_by IS DISTINCT FROM p_actor_id THEN
      RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
        USING ERRCODE = 'P0001';
    END IF;
    RETURN v_shift;
  END IF;

  SELECT COUNT(*),
         COUNT(*) FILTER (WHERE cs.opened_by = p_actor_id),
         (array_agg(cs.id) FILTER (WHERE cs.opened_by = p_actor_id))[1]
  INTO v_open_count, v_actor_open_count, v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id AND cs.status = 'open';
  IF v_open_count = 0 THEN
    RAISE EXCEPTION 'Buka kasir dulu sebelum mencatat pengeluaran.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_actor_open_count = 0 THEN
    RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_actor_open_count > 1 THEN
    RAISE EXCEPTION
      'Ada lebih dari satu laci terbuka. Catat pengeluaran dari perangkat di laci yang dimaksud.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN v_shift;
END;
$$;

-- guard_expense_drawer_refund tetap mengikuti laci asal saat pengeluaran dihapus oleh pemegang izin.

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
  PERFORM public.require_store_permission(v_store, 'store.settings');
  -- Kunci per cabang agar dua laci terakhir tidak dinonaktifkan bersamaan.
  PERFORM pg_advisory_xact_lock(hashtext('register-active:' || v_store::TEXT));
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
      RAISE EXCEPTION 'Tutup kasir di laci ini sebelum menonaktifkannya.' USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.registers
      WHERE store_id = v_store AND id <> p_register_id AND is_active
      FOR SHARE
    ) THEN
      RAISE EXCEPTION 'Cabang harus punya minimal satu laci aktif.' USING ERRCODE = '23514';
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

DROP FUNCTION public.private_device_employees(UUID);

CREATE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN,
  can_supervise BOOLEAN,
  locked_until TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id, s.owner_id
    FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT d.owner_id AS user_id FROM device d
    UNION
    SELECT sm.user_id
    FROM public.store_members sm
    JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now()),
    COALESCE(up.is_default, FALSE),
    COALESCE(r.role = 'owner', FALSE) OR EXISTS (
      SELECT 1 FROM public.store_role_permissions srp
      WHERE srp.role = r.role AND srp.permission = 'shift.manage'
    ),
    CASE WHEN up.locked_until > now() THEN up.locked_until END
  FROM subjects sub
  CROSS JOIN device d
  CROSS JOIN LATERAL (
    SELECT public.private_store_role_of(d.store_id, sub.user_id) AS role
  ) r
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE NOT EXISTS (
    SELECT 1 FROM public.employees e2
    WHERE e2.user_id = sub.user_id AND NOT e2.is_active
  )
  ORDER BY 2;
$$;

REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;
