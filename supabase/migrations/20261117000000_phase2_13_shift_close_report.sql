-- ============================================================================
-- PK-02 (M2E) — LAPORAN TUTUP KASIR, PIN TUTUP KASIR, DAN PENUTUPAN JALUR LAMA
--
-- Forward-only dan replay-safe. Tidak mengubah satu pun migration lama.
--
-- Ringkasan:
--  1. Kolom beku `cash_shifts.close_report` (jsonb) + `close_report_version`.
--  2. `private_build_shift_close_report` — satu-satunya penyusun laporan,
--     dipakai pratinjau dan penutupan final (angka tidak mungkin berbeda).
--  3. `close_cash_shift_v3` — tutup final + bukti PIN + laporan beku.
--  4. `preview_shift_close` — read-only, tanpa PIN, tanpa tulis apa pun.
--  5. `get_shift_close_report` — cetak ulang dari laporan beku.
--  6. Bukti PIN per tujuan: 10 menit untuk close_shift/force_close_shift,
--     60 detik untuk tujuan lain; satu bukti hidup per pengguna+tujuan.
--  7. Enam jalur penutupan lama ditutup (v2 & wrapper 5-arg jadi stub 0A000,
--     legacy internal tetap tanpa grant, UPDATE/INSERT langsung dijaga trigger).
--  8. Trigger guard TIDAK memeriksa role: service_role dan postgres juga kena.
--     Yang dilewati hanya RLS dan GRANT. Jalur resmi keduanya adalah RPC v3
--     atau GUC `etoong.shift_close_rpc` dalam transaksi eksplisit (dipakai
--     restore_rehearsal.mjs saat memulihkan baris yang sudah tertutup).
-- ============================================================================

-- ── 1. Kolom laporan beku ───────────────────────────────────────────────────
ALTER TABLE public.cash_shifts
  ADD COLUMN IF NOT EXISTS close_report JSONB,
  ADD COLUMN IF NOT EXISTS close_report_version INTEGER;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_close_report_version_check'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_close_report_version_check
      CHECK (close_report_version IS NULL OR close_report_version >= 1);
  END IF;
END
$$;

COMMENT ON COLUMN public.cash_shifts.close_report IS
  'Laporan tutup kasir beku (jsonb, schema_version 1). Ditulis sekali saat shift ditutup; tidak pernah dihitung ulang. NULL untuk shift yang ditutup sebelum PK-02.';
COMMENT ON COLUMN public.cash_shifts.close_report_version IS
  'Versi format close_report. NULL untuk shift yang ditutup sebelum PK-02.';

-- ── 2. Bukti PIN per tujuan + satu bukti hidup per pengguna+tujuan ──────────
-- Keputusan PO butir 4 opsi (b): jendela 10 menit untuk tutup shift (pengguna
-- menghitung uang fisik dan membaca pratinjau lebih dari 60 detik), 60 detik
-- untuk tujuan lain yang lebih sensitif.
-- Syarat tambahan PO butir 2: bukti lama yang belum terpakai untuk pengguna
-- dan tujuan yang sama dibatalkan (diisi consumed_at) saat bukti baru dibuat,
-- sehingga hanya ada satu bukti hidup per (user_id, purpose).
CREATE OR REPLACE FUNCTION public.verify_my_pin(
  p_pin TEXT,
  p_purpose TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_result JSONB;
  v_proof UUID;
  v_ttl INTERVAL;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_purpose IS NOT NULL AND p_purpose NOT IN (
    'reset_pin', 'close_shift', 'force_close_shift', 'void_transaction'
  ) THEN
    RAISE EXCEPTION 'Tujuan verifikasi PIN tidak dikenal'
      USING ERRCODE = '23514';
  END IF;

  v_result := public.private_check_pin('account', v_user, p_pin);

  IF (v_result->>'ok')::BOOLEAN AND p_purpose IS NOT NULL THEN
    v_ttl := CASE
      WHEN p_purpose IN ('close_shift', 'force_close_shift')
        THEN INTERVAL '10 minutes'
      ELSE INTERVAL '60 seconds'
    END;

    -- Satu bukti hidup per pengguna+tujuan: bukti lama yang belum terpakai
    -- dibatalkan dalam transaksi yang sama dengan penerbitan bukti baru.
    UPDATE public.pin_proofs pp
    SET consumed_at = now()
    WHERE pp.user_id = v_user
      AND pp.purpose = p_purpose
      AND pp.consumed_at IS NULL;

    INSERT INTO public.pin_proofs (user_id, purpose, expires_at)
    VALUES (v_user, p_purpose, now() + v_ttl)
    RETURNING id INTO v_proof;
    v_result := v_result || jsonb_build_object(
      'proof_id', v_proof,
      'purpose', p_purpose,
      'expires_at', now() + v_ttl
    );
  END IF;

  RETURN v_result;
END;
$$;

-- ── 3. Penyusun laporan bersama ─────────────────────────────────────────────
-- Satu-satunya tempat angka laporan dihitung. Pratinjau dan penutupan final
-- memanggil fungsi yang sama sehingga angkanya tidak mungkin berbeda.
CREATE OR REPLACE FUNCTION public.private_build_shift_close_report(
  p_shift_id UUID,
  p_closing_cash INTEGER,
  p_difference_reason TEXT,
  p_closing_notes TEXT,
  p_closed_by UUID,
  p_closed_at TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_shift public.cash_shifts%ROWTYPE;
  v_store_name TEXT;
  v_store_address TEXT;
  v_store_phone TEXT;
  v_tax_enabled BOOLEAN := FALSE;
  v_tax_rate NUMERIC := 0;
  v_register_name TEXT;
  v_register_code TEXT;
  v_opened_name TEXT;
  v_closed_name TEXT;
  v_cash BIGINT := 0;
  v_non_cash BIGINT := 0;
  v_count INTEGER := 0;
  v_voided BIGINT := 0;
  v_prior BIGINT := 0;
  v_cash_in BIGINT := 0;
  v_cash_out BIGINT := 0;
  v_tax_total BIGINT := 0;
  v_expected BIGINT;
  v_difference BIGINT;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_difference_reason, '')), '');
  v_notes TEXT := NULLIF(btrim(COALESCE(p_closing_notes, '')), '');
  v_methods JSONB := '[]'::JSONB;
  v_drawer BIGINT := 0;
  v_non_drawer BIGINT := 0;
  v_expense_items JSONB := '[]'::JSONB;
  v_lines JSONB := '[]'::JSONB;
  v_line_count INTEGER := 0;
  v_qty BIGINT := 0;
  v_subtotal BIGINT := 0;
  v_void_items JSONB := '[]'::JSONB;
  v_movement_items JSONB := '[]'::JSONB;
  v_saved_count INTEGER := 0;
  v_saved_total BIGINT := 0;
BEGIN
  SELECT * INTO v_shift FROM public.cash_shifts WHERE id = p_shift_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.name, s.address, s.phone, s.tax_enabled, s.tax_rate
  INTO v_store_name, v_store_address, v_store_phone, v_tax_enabled, v_tax_rate
  FROM public.stores s WHERE s.id = v_shift.store_id;

  IF v_shift.register_id IS NOT NULL THEN
    SELECT r.name, r.code INTO v_register_name, v_register_code
    FROM public.registers r WHERE r.id = v_shift.register_id;
  END IF;

  SELECT p.full_name INTO v_opened_name
  FROM public.profiles p WHERE p.id = v_shift.opened_by;
  SELECT p.full_name INTO v_closed_name
  FROM public.profiles p WHERE p.id = p_closed_by;

  -- Kas: rumus Lampiran F, sama persis dengan close_cash_shift_v2.
  SELECT
    COALESCE(SUM(CASE WHEN payment_method = 'Cash' THEN total_amount END), 0),
    COALESCE(SUM(CASE WHEN payment_method <> 'Cash' THEN total_amount END), 0),
    COUNT(*),
    COALESCE(SUM(tax_amount), 0)
  INTO v_cash, v_non_cash, v_count, v_tax_total
  FROM public.transactions
  WHERE shift_id = p_shift_id AND status = 'completed';

  SELECT COALESCE(SUM(total_amount), 0) INTO v_voided
  FROM public.transactions
  WHERE shift_id = p_shift_id AND status = 'voided' AND payment_method = 'Cash';

  SELECT COALESCE(SUM(total_amount), 0) INTO v_prior
  FROM public.transactions
  WHERE void_shift_id = p_shift_id
    AND shift_id IS DISTINCT FROM p_shift_id
    AND status = 'voided'
    AND payment_method = 'Cash';

  SELECT
    COALESCE(SUM(CASE WHEN movement_type = 'cash_in' THEN amount END), 0),
    COALESCE(SUM(CASE WHEN movement_type = 'cash_out' THEN amount END), 0)
  INTO v_cash_in, v_cash_out
  FROM public.cash_shift_movements
  WHERE shift_id = p_shift_id;

  v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out - v_prior;
  v_difference := COALESCE(p_closing_cash, 0) - v_expected;

  -- Pendapatan per metode bayar: tiga metode selalu ada agar bentuk stabil.
  SELECT COALESCE(jsonb_agg(row_json ORDER BY ord), '[]'::JSONB) INTO v_methods
  FROM (
    SELECT m.ord,
      jsonb_build_object(
        'method', m.method,
        'count', COALESCE(t.cnt, 0),
        'gross', COALESCE(t.gross, 0),
        'tax', COALESCE(t.tax, 0),
        'net', COALESCE(t.net, 0)
      ) AS row_json
    FROM (VALUES ('Cash', 1), ('EDC', 2), ('Transfer', 3)) AS m(method, ord)
    LEFT JOIN (
      SELECT
        x.payment_method,
        COUNT(*)::INTEGER AS cnt,
        COALESCE(SUM(x.total_amount), 0)::BIGINT AS gross,
        COALESCE(SUM(x.tax_amount), 0)::BIGINT AS tax,
        COALESCE(SUM(COALESCE(x.subtotal, 0) - COALESCE(x.discount_amount, 0)), 0)::BIGINT AS net
      FROM public.transactions x
      WHERE x.shift_id = p_shift_id AND x.status = 'completed'
      GROUP BY x.payment_method
    ) t ON t.payment_method = m.method
  ) s;

  -- Pengeluaran yang teratribusi ke shift ini (PK-01 mengisi shift_id).
  SELECT
    COALESCE(SUM(e.amount) FILTER (WHERE e.fund_source = 'drawer'), 0),
    COALESCE(SUM(e.amount) FILTER (WHERE e.fund_source <> 'drawer'), 0),
    COALESCE(jsonb_agg(jsonb_build_object(
      'id', e.id,
      'category', c.name,
      'amount', e.amount,
      'description', e.description,
      'fund_source', e.fund_source,
      'fund_source_note', e.fund_source_note,
      'occurred_at', e.created_at,
      'recorded_by_name', pr.full_name,
      'cash_movement_id', e.cash_movement_id
    ) ORDER BY e.created_at, e.id), '[]'::JSONB)
  INTO v_drawer, v_non_drawer, v_expense_items
  FROM public.daily_expenses e
  LEFT JOIN public.expense_categories c ON c.id = e.category_id
  LEFT JOIN public.profiles pr ON pr.id = e.created_by
  WHERE e.shift_id = p_shift_id;

  -- Barang/jasa terjual: hanya transaksi completed, digabung per nama produk.
  SELECT
    COUNT(*),
    COALESCE(SUM(g.quantity), 0),
    COALESCE(SUM(g.subtotal), 0),
    COALESCE(jsonb_agg(jsonb_build_object(
      'product_name', g.product_name,
      'quantity', g.quantity,
      'subtotal', g.subtotal,
      'is_service', g.is_service
    ) ORDER BY g.product_name), '[]'::JSONB)
  INTO v_line_count, v_qty, v_subtotal, v_lines
  FROM (
    SELECT
      ti.product_name,
      SUM(ti.quantity)::BIGINT AS quantity,
      SUM(ti.subtotal)::BIGINT AS subtotal,
      bool_or(p.is_service) FILTER (WHERE p.id IS NOT NULL) AS is_service
    FROM public.transaction_items ti
    JOIN public.transactions t ON t.id = ti.transaction_id
    LEFT JOIN public.products p ON p.id = ti.product_id
    WHERE t.shift_id = p_shift_id AND t.status = 'completed'
    GROUP BY ti.product_name
  ) g;

  -- Pembatalan: lokal (shift ini) dan yang dibukukan dari shift lain.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'invoice_number', t.invoice_number,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'voided_at', t.voided_at,
    'void_reason', t.void_reason,
    'original_shift_number', os.shift_number,
    'carried', t.shift_id IS DISTINCT FROM p_shift_id
  ) ORDER BY t.voided_at, t.id), '[]'::JSONB)
  INTO v_void_items
  FROM public.transactions t
  LEFT JOIN public.cash_shifts os ON os.id = t.shift_id
  WHERE t.status = 'voided'
    AND (t.shift_id = p_shift_id OR t.void_shift_id = p_shift_id);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'movement_type', m.movement_type,
    'amount', m.amount,
    'reason', m.reason,
    'created_at', m.created_at,
    'created_by_name', pr.full_name,
    'from_expense', m.expense_id IS NOT NULL
  ) ORDER BY m.created_at, m.id), '[]'::JSONB)
  INTO v_movement_items
  FROM public.cash_shift_movements m
  LEFT JOIN public.profiles pr ON pr.id = m.created_by
  WHERE m.shift_id = p_shift_id;

  -- Pesanan tersimpan: hanya yang sudah tersinkron ke server, tidak memblokir.
  SELECT COUNT(*), COALESCE(SUM(o.total_amount), 0)
  INTO v_saved_count, v_saved_total
  FROM public.saved_orders o
  WHERE o.store_id = v_shift.store_id
    AND o.status IN ('held', 'draft', 'resumed');

  RETURN jsonb_build_object(
    'schema_version', 1,
    'shift', jsonb_build_object(
      'id', v_shift.id,
      'shift_number', v_shift.shift_number,
      'store_id', v_shift.store_id,
      'register_id', v_shift.register_id,
      'opened_by', v_shift.opened_by,
      'opened_at', v_shift.opened_at,
      'closed_by', p_closed_by,
      'closed_at', p_closed_at,
      'status', 'closed',
      'store_name', v_store_name,
      'store_address', v_store_address,
      'store_phone', v_store_phone,
      'register_name', v_register_name,
      'register_code', v_register_code,
      'opened_by_name', v_opened_name,
      'closed_by_name', v_closed_name
    ),
    'cash', jsonb_build_object(
      'opening_cash', v_shift.opening_cash,
      'cash_sales', v_cash,
      'non_cash_sales', v_non_cash,
      'cash_in_total', v_cash_in,
      'cash_out_total', v_cash_out,
      'voided_cash_total', v_voided,
      'prior_shift_void_cash', v_prior,
      'expected_cash', v_expected,
      'transaction_count', v_count,
      'closing_cash', p_closing_cash,
      'cash_difference', v_difference,
      'difference_reason', v_reason,
      'closing_notes', v_notes
    ),
    'payments', jsonb_build_object(
      'methods', v_methods,
      'total_gross', v_cash + v_non_cash,
      'total_tax', v_tax_total
    ),
    'expenses', jsonb_build_object(
      'drawer_total', v_drawer,
      'non_drawer_total', v_non_drawer,
      'total', v_drawer + v_non_drawer,
      'attributed_only', TRUE,
      'unattributed_note',
        'Hanya pengeluaran yang teratribusi ke shift ini yang dihitung.',
      'items', v_expense_items
    ),
    'items_sold', jsonb_build_object(
      'lines', v_lines,
      'line_count', v_line_count,
      'total_quantity', v_qty,
      'total_subtotal', v_subtotal
    ),
    'voids', jsonb_build_object(
      'voided_cash_total', v_voided,
      'prior_shift_void_cash', v_prior,
      'items', v_void_items
    ),
    'cash_movements', jsonb_build_object('items', v_movement_items),
    'saved_orders_warning', jsonb_build_object(
      'synced_count', v_saved_count,
      'synced_total', v_saved_total,
      'label', 'sudah tersinkron',
      'blocking', FALSE
    ),
    'tax', jsonb_build_object(
      'enabled', COALESCE(v_tax_enabled, FALSE),
      'rate', COALESCE(v_tax_rate, 0),
      'total', v_tax_total,
      'source', 'transactions.tax_amount',
      'is_estimate', FALSE
    ),
    'notes', jsonb_build_array(
      'Tidak ada biaya layanan (D-14).',
      'Pesanan tersimpan hanya yang sudah tersinkron.',
      'Pembatalan (void) tidak termasuk barang terjual.'
    ),
    'meta', jsonb_build_object(
      'schema_version', 1,
      'generated_at', now(),
      'generated_by', 'private_build_shift_close_report',
      'app_contract', 'close_cash_shift_v3'
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.private_build_shift_close_report(
  UUID, INTEGER, TEXT, TEXT, UUID, TIMESTAMPTZ
) FROM PUBLIC, anon, authenticated, service_role;

-- ── 4. Guard: penutupan shift hanya boleh lewat RPC v3 ──────────────────────
-- Trigger ini TIDAK memeriksa role. service_role dan postgres juga terkena;
-- yang dilewati untuk mereka hanya RLS dan GRANT.
CREATE OR REPLACE FUNCTION public.guard_shift_close_rpc()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.status = 'closed'
     AND COALESCE(current_setting('etoong.shift_close_rpc', TRUE), '') <> 'on'
     AND (TG_OP = 'INSERT' OR COALESCE(OLD.status, '') <> 'closed') THEN
    RAISE EXCEPTION
      'Tutup shift wajib lewat close_cash_shift_v3' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_shift_close_rpc()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_guard_shift_close_rpc ON public.cash_shifts;
CREATE TRIGGER trg_guard_shift_close_rpc
  BEFORE INSERT OR UPDATE ON public.cash_shifts
  FOR EACH ROW EXECUTE FUNCTION public.guard_shift_close_rpc();

-- Daftar kolom beku ditambah close_report dan close_report_version.
CREATE OR REPLACE FUNCTION public.guard_closed_cash_shift()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF OLD.status = 'closed' AND (
       NEW.status IS DISTINCT FROM OLD.status
    OR NEW.opening_cash IS DISTINCT FROM OLD.opening_cash
    OR NEW.cash_sales IS DISTINCT FROM OLD.cash_sales
    OR NEW.non_cash_sales IS DISTINCT FROM OLD.non_cash_sales
    OR NEW.voided_cash_total IS DISTINCT FROM OLD.voided_cash_total
    OR NEW.prior_shift_void_cash IS DISTINCT FROM OLD.prior_shift_void_cash
    OR NEW.cash_in_total IS DISTINCT FROM OLD.cash_in_total
    OR NEW.cash_out_total IS DISTINCT FROM OLD.cash_out_total
    OR NEW.transaction_count IS DISTINCT FROM OLD.transaction_count
    OR NEW.expected_cash IS DISTINCT FROM OLD.expected_cash
    OR NEW.closing_cash IS DISTINCT FROM OLD.closing_cash
    OR NEW.cash_difference IS DISTINCT FROM OLD.cash_difference
    OR NEW.difference_reason IS DISTINCT FROM OLD.difference_reason
    OR NEW.closing_notes IS DISTINCT FROM OLD.closing_notes
    OR NEW.closed_at IS DISTINCT FROM OLD.closed_at
    OR NEW.close_report IS DISTINCT FROM OLD.close_report
    OR NEW.close_report_version IS DISTINCT FROM OLD.close_report_version
  ) THEN
    RAISE EXCEPTION
      'Shift sudah ditutup: snapshot bersifat beku. Koreksi dibukukan sebagai koreksi setelah tutup.'
      USING ERRCODE = '0A000';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_closed_cash_shift()
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 5. Telemetri: v3 masuk daftar putih ─────────────────────────────────────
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
       'record_cash_movement_v2',
       'close_cash_shift_v3'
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

-- ── 6. Tutup final: close_cash_shift_v3 ─────────────────────────────────────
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
  v_purpose TEXT;
  v_proof UUID;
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
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Shift sudah ditutup pada %', v_shift.closed_at
      USING ERRCODE = '0A000';
  END IF;

  IF v_shift.opened_by IS NOT DISTINCT FROM v_actor THEN
    v_purpose := 'close_shift';
  ELSE
    IF NOT public.has_store_permission(v_store, 'shift.manage') THEN
      RAISE EXCEPTION 'Akses ditolak: shift bukan milik pengguna aktif'
        USING ERRCODE = '42501';
    END IF;
    IF v_override IS NULL THEN
      RAISE EXCEPTION 'Alasan manager override untuk forced close wajib diisi'
        USING ERRCODE = '23514';
    END IF;
    v_purpose := 'force_close_shift';
  END IF;

  -- Angka kas dihitung SEKALI oleh penyusun laporan bersama. Semua kolom
  -- snapshot di bawah diambil dari laporan itu, sehingga snapshot dan
  -- close_report mustahil berbeda.
  v_closed_at := now();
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

  v_proof := public.private_consume_pin_proof(v_actor, v_purpose);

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

REVOKE ALL ON FUNCTION public.close_cash_shift_v3(
  UUID, INTEGER, TEXT, TEXT, TEXT, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_cash_shift_v3(
  UUID, INTEGER, TEXT, TEXT, TEXT, TEXT
) TO authenticated;

-- ── 7. Pratinjau: read-only, tanpa PIN, tanpa tulis apa pun ─────────────────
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
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;

  IF v_shift.opened_by IS NOT DISTINCT FROM v_actor THEN
    IF NOT public.has_store_permission(v_store, 'shift.close') THEN
      RAISE EXCEPTION 'Akses pratinjau tutup shift ditolak' USING ERRCODE = '42501';
    END IF;
  ELSE
    IF NOT public.has_store_permission(v_store, 'shift.manage') THEN
      RAISE EXCEPTION 'Akses pratinjau tutup shift ditolak' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Shift sudah ditutup pada %', v_shift.closed_at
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

REVOKE ALL ON FUNCTION public.preview_shift_close(UUID, INTEGER)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.preview_shift_close(UUID, INTEGER)
  TO authenticated;

-- ── 8. Cetak ulang: baca laporan beku apa adanya ────────────────────────────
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
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;

  IF v_shift.opened_by IS DISTINCT FROM v_actor
     AND NOT public.has_store_permission(v_store, 'reports.view')
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses laporan tutup shift ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_shift.status <> 'closed' THEN
    RAISE EXCEPTION 'Shift belum ditutup' USING ERRCODE = '0A000';
  END IF;

  -- Rekonsiliasi ledger mensyaratkan reports.view; Kasir pemilik shift tidak
  -- memilikinya, jadi blok ini opsional dan tidak pernah menjadi syarat cetak.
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

REVOKE ALL ON FUNCTION public.get_shift_close_report(UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_shift_close_report(UUID)
  TO authenticated;

-- ── 9. Menutup jalur penutupan lama ─────────────────────────────────────────
-- Jalur #1: wrapper 5-arg. Grant dipertahankan supaya build lama menerima
-- pesan upgrade yang jelas, bukan "permission denied".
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
    'Upgrade aplikasi diperlukan: tutup shift wajib memakai close_cash_shift_v3.'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  TO authenticated;

-- Jalur #2: legacy internal. Diverifikasi ulang tanpa grant apa pun.
REVOKE ALL ON FUNCTION public.close_cash_shift_legacy_internal(
  UUID, INTEGER, TEXT, TEXT, TEXT
) FROM PUBLIC, anon, authenticated, service_role;

-- Jalur #3: v2 dijadikan stub. Grant dipertahankan agar build lama menerima
-- pesan upgrade, bukan "permission denied". Tidak ada lagi jalur tutup tanpa PIN.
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
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: tutup shift wajib memakai close_cash_shift_v3.'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;
