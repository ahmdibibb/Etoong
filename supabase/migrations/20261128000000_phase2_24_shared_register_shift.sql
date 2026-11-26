-- Satu laci boleh dipakai bergantian; indeks per laci tetap berlaku.
DROP INDEX IF EXISTS public.idx_cash_shifts_one_open_per_cashier;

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
    AND r.is_active
  FOR UPDATE OF cs;

  IF v_shift IS NULL THEN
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
      AND r.is_active
    FOR UPDATE OF cs;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Laci transaksi tidak cocok atau kasir sudah ditutup'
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
      AND r.is_active
  ) THEN
    RAISE EXCEPTION 'Laci transaksi tidak valid atau kasir sudah ditutup'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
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
  IF EXISTS (
    SELECT 1 FROM public.cash_shifts
    WHERE register_id = p_register_id AND status = 'open'
  ) THEN
    RAISE EXCEPTION 'Kasir sudah terbuka di laci ini. Muat ulang untuk melihatnya.';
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

CREATE OR REPLACE FUNCTION public.preview_shift_close(
  p_shift_id UUID,
  p_closing_cash INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_shift public.cash_shifts%ROWTYPE;
  v_report JSONB;
  v_difference INTEGER;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  IF p_closing_cash IS NULL OR p_closing_cash < 0 THEN
    RAISE EXCEPTION 'Kas fisik tidak boleh negatif' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi kasir tidak ditemukan di cabang ini' USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.has_store_permission(v_store, 'shift.close') THEN
    RAISE EXCEPTION 'Akses pratinjau tutup kasir ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Kasir sudah ditutup pada %', v_shift.closed_at
      USING ERRCODE = '0A000';
  END IF;

  v_report := public.private_build_shift_close_report(
    p_shift_id, p_closing_cash, NULL, NULL, v_actor, now()
  );
  v_difference := (v_report->'cash'->>'cash_difference')::INTEGER;

  RETURN jsonb_build_object(
    'shift_id', p_shift_id,
    'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number,
    'status', v_shift.status,
    'expected_cash', (v_report->'cash'->>'expected_cash')::INTEGER,
    'closing_cash', p_closing_cash,
    'cash_difference', v_difference,
    'difference_reason', NULL,
    'difference_reason_required', v_difference <> 0,
    'close_report_version', 1,
    'close_report', v_report,
    'idempotent_replay', FALSE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.close_cash_shift_v3(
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
  v_notes TEXT := NULLIF(btrim(COALESCE(p_closing_notes, '')), '');
  v_override TEXT := NULLIF(btrim(COALESCE(p_manager_override_reason, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_purpose TEXT := 'close_shift';
  v_closed_at TIMESTAMPTZ;
  v_report JSONB;
  v_expected INTEGER;
  v_difference INTEGER;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.close');
  PERFORM public.report_phase3_client_capability('close_cash_shift_v3');
  IF p_closing_cash IS NULL OR p_closing_cash < 0 OR v_key IS NULL THEN
    RAISE EXCEPTION 'Kas fisik tidak boleh negatif dan idempotency key wajib'
      USING ERRCODE = '23514';
  END IF;

  v_hash := md5(jsonb_build_object(
    'shift_id', p_shift_id, 'closing_cash', p_closing_cash,
    'difference_reason', v_reason, 'closing_notes', v_notes,
    'manager_override_reason', v_override
  )::TEXT);

  PERFORM pg_advisory_xact_lock(hashtext(
    'shift-close-v3:' || v_store::TEXT || ':' || v_key
  ));

  -- Replay diperiksa lebih dulu supaya bukti PIN tidak terpakai dua kali dan
  -- respons tersimpan tidak pernah diubah.
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'close_cash_shift_v3'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.shift_id IS DISTINCT FROM p_shift_id
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;
    RETURN jsonb_set(v_receipt.response, '{idempotent_replay}', 'true'::JSONB, TRUE);
  END IF;

  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi kasir tidak ditemukan di cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Kasir sudah ditutup pada %', v_shift.closed_at
      USING ERRCODE = '0A000';
  END IF;

  -- Ambil waktu setelah laci terkunci agar kas yang masuk saat menunggu
  -- tidak terbaca sebagai koreksi setelah tutup.
  v_closed_at := clock_timestamp();
  v_report := public.private_build_shift_close_report(
    p_shift_id, p_closing_cash, v_reason, v_notes, v_actor, v_closed_at
  );
  v_expected := (v_report->'cash'->>'expected_cash')::INTEGER;
  v_difference := (v_report->'cash'->>'cash_difference')::INTEGER;

  -- Validasi yang bisa ditolak dilakukan SEBELUM bukti PIN dikonsumsi, supaya
  -- permintaan yang pasti gagal tidak menghabiskan bukti (dan tidak memaksa
  -- pengguna memasukkan PIN ulang hanya karena lupa alasan selisih).
  IF v_difference <> 0 AND v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan selisih kas wajib diisi (selisih %)', v_difference
      USING ERRCODE = '23514';
  END IF;

  -- Aplikasi lama masih meminta bukti PIN tutup paksa.
  BEGIN
    PERFORM public.private_consume_pin_proof(v_actor, v_purpose);
  EXCEPTION WHEN insufficient_privilege THEN
    v_purpose := 'force_close_shift';
    PERFORM public.private_consume_pin_proof(v_actor, v_purpose);
  END;

  -- Penanda "ini RPC resmi" untuk trigger guard. Transaksi-lokal (TRUE),
  -- sehingga tidak bocor ke request lain pada koneksi pool yang sama.
  PERFORM set_config('etoong.shift_close_rpc', 'on', TRUE);
  UPDATE public.cash_shifts
  SET status = 'closed', closed_by = v_actor, closed_at = v_closed_at,
      cash_sales = (v_report->'cash'->>'cash_sales')::INTEGER,
      non_cash_sales = (v_report->'cash'->>'non_cash_sales')::INTEGER,
      voided_cash_total = (v_report->'cash'->>'voided_cash_total')::INTEGER,
      prior_shift_void_cash = (v_report->'cash'->>'prior_shift_void_cash')::INTEGER,
      cash_in_total = (v_report->'cash'->>'cash_in_total')::INTEGER,
      cash_out_total = (v_report->'cash'->>'cash_out_total')::INTEGER,
      transaction_count = (v_report->'cash'->>'transaction_count')::INTEGER,
      expected_cash = v_expected,
      closing_cash = p_closing_cash, cash_difference = v_difference,
      difference_reason = v_reason,
      closing_notes = v_notes,
      close_idempotency_key = v_key,
      close_report = v_report,
      close_report_version = 1
  WHERE id = p_shift_id;
  PERFORM set_config('etoong.shift_close_rpc', 'off', TRUE);

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'shift.closed', 'cash_shift', p_shift_id,
    jsonb_build_object(
      'register_id', v_shift.register_id,
      'expected_cash', v_expected, 'closing_cash', p_closing_cash,
      'difference', v_difference,
      'manager_override_reason', v_override,
      'report_version', 1,
      'pin_purpose', v_purpose
    )
  );

  v_result := jsonb_build_object(
    'id', p_shift_id, 'store_id', v_store,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number, 'status', 'closed',
    'opening_cash', v_shift.opening_cash,
    'cash_sales', (v_report->'cash'->>'cash_sales')::INTEGER,
    'non_cash_sales', (v_report->'cash'->>'non_cash_sales')::INTEGER,
    'voided_cash_total', (v_report->'cash'->>'voided_cash_total')::INTEGER,
    'prior_shift_void_cash', (v_report->'cash'->>'prior_shift_void_cash')::INTEGER,
    'cash_in_total', (v_report->'cash'->>'cash_in_total')::INTEGER,
    'cash_out_total', (v_report->'cash'->>'cash_out_total')::INTEGER,
    'transaction_count', (v_report->'cash'->>'transaction_count')::INTEGER,
    'expected_cash', v_expected,
    'closing_cash', p_closing_cash, 'cash_difference', v_difference,
    'closed_at', v_closed_at,
    'close_report_version', 1,
    'close_report', v_report,
    'idempotent_replay', FALSE
  );

  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'close_cash_shift_v3', v_key, v_actor, v_shift.register_id,
    p_shift_id, v_hash, v_result
  );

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

DROP FUNCTION IF EXISTS public.record_expense_v1(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT);
DROP FUNCTION IF EXISTS public.resolve_expense_shift(UUID, UUID);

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
  v_open_count INTEGER;
BEGIN
  -- Pemanggil sudah memeriksa izin; p_actor_id tidak menentukan laci.
  IF p_register_id IS NOT NULL THEN
    SELECT cs.id INTO v_shift
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id
      AND cs.register_id = p_register_id
      AND cs.status = 'open';
    IF v_shift IS NULL THEN
      RAISE EXCEPTION 'Buka kasir dulu di laci ini sebelum mencatat pengeluaran.'
        USING ERRCODE = 'P0001';
    END IF;
    RETURN v_shift;
  END IF;

  SELECT COUNT(*), (array_agg(cs.id))[1]
  INTO v_open_count, v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id AND cs.status = 'open';
  IF v_open_count = 0 THEN
    RAISE EXCEPTION 'Buka kasir dulu sebelum mencatat pengeluaran.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_open_count > 1 THEN
    RAISE EXCEPTION
      'Ada lebih dari satu laci terbuka. Catat pengeluaran dari perangkat di laci yang dimaksud.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN v_shift;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_expense_shift(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.record_expense_v1(
  p_category_id UUID,
  p_amount INTEGER,
  p_description TEXT,
  p_fund_source TEXT,
  p_idempotency_key TEXT,
  p_fund_source_note TEXT DEFAULT NULL,
  p_register_id UUID DEFAULT NULL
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
  v_source TEXT := lower(btrim(COALESCE(p_fund_source, '')));
  v_desc TEXT := NULLIF(btrim(COALESCE(p_description, '')), '');
  v_source_note TEXT := NULLIF(btrim(COALESCE(p_fund_source_note, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_category public.expense_categories%ROWTYPE;
  v_shift public.cash_shifts%ROWTYPE;
  v_shift_id UUID;
  v_expense_id UUID := gen_random_uuid();
  v_movement_id UUID;
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
  v_result JSONB;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_source NOT IN ('drawer', 'non_drawer') THEN
    RAISE EXCEPTION 'Sumber dana tidak valid: pilih drawer atau non_drawer'
      USING ERRCODE = '23514';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'Nominal pengeluaran harus lebih dari 0'
      USING ERRCODE = '23514';
  END IF;
  IF v_key IS NULL OR p_category_id IS NULL THEN
    RAISE EXCEPTION 'Kategori dan idempotency key wajib diisi'
      USING ERRCODE = '23514';
  END IF;
  IF char_length(v_source_note) > 100 THEN
    RAISE EXCEPTION 'Keterangan sumber dana maksimal 100 karakter'
      USING ERRCODE = '23514';
  END IF;

  -- Kedua sumber dana perlu kasir terbuka.
  PERFORM public.require_store_permission(v_store, 'expenses.record');

  SELECT * INTO v_category
  FROM public.expense_categories
  WHERE id = p_category_id
    AND (store_id = v_store OR store_id IS NULL);
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kategori pengeluaran tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  -- Tanpa register, pertahankan hash agar permintaan lama bisa diulang.
  v_hash := md5((jsonb_build_object(
    'category_id', p_category_id,
    'amount', p_amount,
    'description', v_desc,
    'fund_source', v_source,
    'fund_source_note', v_source_note
  ) || CASE WHEN p_register_id IS NULL THEN '{}'::JSONB
            ELSE jsonb_build_object('register_id', p_register_id) END)::TEXT);

  PERFORM pg_advisory_xact_lock(hashtext(
    'expense-v1:' || v_store::TEXT || ':' || v_key
  ));
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'record_expense_v1'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;

  v_shift_id := public.resolve_expense_shift(v_store, v_actor, p_register_id);
  SELECT * INTO v_shift
  FROM public.cash_shifts
  WHERE id = v_shift_id AND store_id = v_store AND status = 'open'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kasir sudah ditutup. Buka kasir dulu sebelum mencatat pengeluaran.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_source = 'drawer' THEN
    INSERT INTO public.cash_shift_movements (
      store_id, shift_id, movement_type, amount, reason, created_by,
      created_at, expense_id
    ) VALUES (
      v_store, v_shift_id, 'cash_out', p_amount,
      'Pengeluaran: ' || v_category.name || COALESCE(' - ' || v_desc, ''),
      v_actor, clock_timestamp(), v_expense_id
    ) RETURNING id INTO v_movement_id;
  END IF;

  PERFORM set_config('etoong.expense_rpc', 'on', TRUE);
  INSERT INTO public.daily_expenses (
    id, expense_date, category_id, amount, description, created_by,
    store_id, fund_source, fund_source_note, shift_id, register_id,
    cash_movement_id
  ) VALUES (
    v_expense_id, v_today, p_category_id, p_amount, v_desc, v_actor,
    v_store, v_source, v_source_note,
    v_shift_id,
    v_shift.register_id,
    v_movement_id
  );
  PERFORM set_config('etoong.expense_rpc', 'off', TRUE);

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'expense.recorded', 'expense', v_expense_id,
    jsonb_build_object(
      'amount', p_amount, 'fund_source', v_source,
      'fund_source_note', v_source_note,
      'category', v_category.name, 'shift_id', v_shift_id
    )
  );

  v_result := jsonb_build_object(
    'id', v_expense_id,
    'expense_date', v_today,
    'category_id', p_category_id,
    'amount', p_amount,
    'description', v_desc,
    'fund_source', v_source,
    'fund_source_note', v_source_note,
    'shift_id', v_shift_id,
    'register_id', v_shift.register_id,
    'cash_movement_id', v_movement_id
  );

  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'record_expense_v1', v_key, v_actor,
    v_shift.register_id,
    v_shift_id,
    v_hash, v_result
  );

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.record_expense_v1(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT, UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_expense_v1(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT, UUID)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_expense_drawer_refund()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_shift UUID;
BEGIN
  IF OLD.fund_source IS DISTINCT FROM 'drawer'
     OR OLD.cash_movement_id IS NULL
     OR v_actor IS NULL THEN
    RETURN OLD;
  END IF;

  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = OLD.store_id AND cs.status = 'open'
    AND (cs.id = OLD.shift_id OR cs.register_id = (
      SELECT orig.register_id FROM public.cash_shifts orig
      WHERE orig.id = OLD.shift_id AND orig.store_id = OLD.store_id
    ))
  FOR UPDATE;

  IF v_shift IS NULL THEN
    SELECT id INTO v_shift
    FROM public.cash_shifts
    WHERE id = public.resolve_expense_shift(OLD.store_id, v_actor, NULL)
      AND status = 'open'
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Kasir sudah ditutup. Buka kasir dulu sebelum menghapus pengeluaran.'
        USING ERRCODE = 'P0001';
    END IF;
  END IF;

  INSERT INTO public.cash_shift_movements (
    store_id, shift_id, movement_type, amount, reason, created_by,
    created_at, expense_id
  ) VALUES (
    OLD.store_id, v_shift, 'cash_in', OLD.amount,
    'Pembatalan pengeluaran laci' || COALESCE(': ' || OLD.description, ''),
    v_actor, clock_timestamp(), OLD.id
  );

  RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.resolve_correction_shift(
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
  v_open_count INTEGER;
BEGIN
  IF p_store_id IS NULL THEN
    RETURN NULL;
  END IF;

  -- p_actor_id dipertahankan untuk pemanggil lama; koreksi mengikuti laci.
  IF p_register_id IS NOT NULL THEN
    SELECT cs.id INTO v_shift
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id
      AND cs.status = 'open'
      AND cs.register_id = p_register_id
    ORDER BY cs.opened_at DESC, cs.id
    LIMIT 1;
    IF v_shift IS NOT NULL THEN
      RETURN v_shift;
    END IF;

    SELECT cs.id INTO v_shift
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id
      AND cs.register_id = p_register_id
    ORDER BY cs.opened_at DESC, cs.created_at DESC, cs.id
    LIMIT 1;
    RETURN v_shift;
  END IF;

  SELECT COUNT(*) INTO v_open_count
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id AND cs.status = 'open';
  IF v_open_count = 1 THEN
    SELECT cs.id INTO v_shift
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id AND cs.status = 'open'
    LIMIT 1;
    RETURN v_shift;
  END IF;

  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id
  ORDER BY cs.opened_at DESC, cs.created_at DESC, cs.id
  LIMIT 1;
  RETURN v_shift;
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
  v_shift public.cash_shifts%ROWTYPE;
  v_stale BOOLEAN;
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

  SELECT * INTO v_shift
  FROM public.cash_shifts cs
  WHERE cs.register_id = p_register_id AND cs.status = 'open';
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  v_stale := (v_shift.opened_at AT TIME ZONE 'Asia/Jakarta')::DATE
           < (now() AT TIME ZONE 'Asia/Jakarta')::DATE;

  IF public.has_store_permission(v_store, 'shift.open')
     OR public.has_store_permission(v_store, 'shift.close')
     OR public.has_store_permission(v_store, 'reports.view')
     OR public.has_store_permission(v_store, 'shift.manage') THEN
    RETURN public.cash_shift_summary_payload(v_shift.id)
      || jsonb_build_object('is_stale', v_stale);
  END IF;

  RETURN jsonb_build_object(
    'id', v_shift.id, 'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number, 'status', v_shift.status,
    'opening_cash', v_shift.opening_cash, 'opened_by', v_shift.opened_by,
    'opened_at', v_shift.opened_at, 'is_stale', v_stale
  );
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
BEGIN
  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi kasir tidak ditemukan di cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF NOT public.has_store_permission(v_store, 'shift.open')
     AND NOT public.has_store_permission(v_store, 'shift.close')
     AND NOT public.has_store_permission(v_store, 'reports.view')
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ringkasan kasir ditolak' USING ERRCODE = '42501';
  END IF;
  RETURN public.cash_shift_summary_payload(p_shift_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_shift_close_report(
  p_shift_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_shift public.cash_shifts%ROWTYPE;
  v_ledger JSONB := NULL;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi kasir tidak ditemukan di cabang ini' USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.has_store_permission(v_store, 'shift.open')
     AND NOT public.has_store_permission(v_store, 'shift.close')
     AND NOT public.has_store_permission(v_store, 'reports.view')
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses laporan tutup kasir ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_shift.status <> 'closed' THEN
    RAISE EXCEPTION 'Kasir belum ditutup' USING ERRCODE = '0A000';
  END IF;

  -- Untuk cetak ulang, pemeriksaan ledger hanya tampil bila ada reports.view.
  IF public.has_store_permission(v_store, 'reports.view') THEN
    v_ledger := public.get_shift_ledger_reconciliation(p_shift_id);
  END IF;

  RETURN jsonb_build_object(
    'shift_id', v_shift.id,
    'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number,
    'status', v_shift.status,
    'closed_at', v_shift.closed_at,
    'closed_by', v_shift.closed_by,
    'report_available', v_shift.close_report IS NOT NULL,
    'close_report_version', v_shift.close_report_version,
    'close_report', v_shift.close_report,
    'post_close_corrections',
      public.cash_shift_post_close_corrections(p_shift_id),
    'ledger_check', v_ledger
  );
END;
$$;
