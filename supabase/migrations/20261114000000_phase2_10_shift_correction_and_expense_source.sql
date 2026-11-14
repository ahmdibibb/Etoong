-- PK-01 (M2D): shift tertutup beku, koreksi setelah tutup, sumber dana
-- pengeluaran, dan angka shift dari server.
--
-- Kontrak: docs/PRODUCT_BLUEPRINT.md Lampiran F dan G.
--   P1  Snapshot shift tertutup tidak pernah berubah.
--   P2  Void tanpa shift terbuka dibukukan ke "shift terakhir" sebagai
--       koreksi setelah tutup.
--   P3  Semua pengeluaran butuh shift terbuka. `drawer` mengurangi kas laci;
--       `non_drawer` hanya mengurangi hasil operasional.
--   P4  Rekap Kas hanya menampilkan pengeluaran. Ringkasan pendapatan dan
--       hasil operasional berada di Laporan.
--
-- Forward-only. Tidak mengubah migration yang sudah ada. Baris lama diperlakukan
-- sebagai `non_drawer`. Entri ledger yang sudah ada tidak diubah.

-- ── 1. Kolom baru ───────────────────────────────────────────────────────────
ALTER TABLE public.cash_shifts
  ADD COLUMN IF NOT EXISTS prior_shift_void_cash INTEGER NOT NULL DEFAULT 0;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_prior_void_non_negative'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_prior_void_non_negative
      CHECK (prior_shift_void_cash >= 0);
  END IF;
END
$$;

COMMENT ON COLUMN public.cash_shifts.prior_shift_void_cash IS
  'Pembatalan tunai dari shift lain yang dibukukan ke shift ini. Mengurangi kas seharusnya. Dibekukan saat tutup.';

ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS void_shift_id UUID
    REFERENCES public.cash_shifts(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_void_shift
  ON public.transactions (void_shift_id)
  WHERE void_shift_id IS NOT NULL;

COMMENT ON COLUMN public.transactions.void_shift_id IS
  'Shift tempat pembatalan dibukukan. Sama dengan shift_id bila shift asal masih terbuka; selain itu hasil resolve_correction_shift.';

ALTER TABLE public.daily_expenses
  ADD COLUMN IF NOT EXISTS fund_source TEXT NOT NULL DEFAULT 'non_drawer',
  ADD COLUMN IF NOT EXISTS shift_id UUID
    REFERENCES public.cash_shifts(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS register_id UUID,
  ADD COLUMN IF NOT EXISTS cash_movement_id UUID,
  ADD COLUMN IF NOT EXISTS fund_source_note TEXT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'daily_expenses_fund_source_check'
      AND conrelid = 'public.daily_expenses'::regclass
  ) THEN
    ALTER TABLE public.daily_expenses
      ADD CONSTRAINT daily_expenses_fund_source_check
      CHECK (fund_source IN ('drawer', 'non_drawer'));
  END IF;
END
$$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'daily_expenses_fund_source_note_length'
      AND conrelid = 'public.daily_expenses'::regclass
  ) THEN
    ALTER TABLE public.daily_expenses
      ADD CONSTRAINT daily_expenses_fund_source_note_length
      CHECK (fund_source_note IS NULL OR char_length(fund_source_note) <= 100);
  END IF;
END
$$;

COMMENT ON COLUMN public.daily_expenses.fund_source IS
  'drawer = uang laci (mengurangi kas laci); non_drawer = di luar laci. Semua pengeluaran mengurangi hasil operasional.';

COMMENT ON COLUMN public.daily_expenses.fund_source_note IS
  'Keterangan bebas sumber dana, opsional, maksimal 100 karakter.';

ALTER TABLE public.cash_shift_movements
  ADD COLUMN IF NOT EXISTS expense_id UUID;

CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shift_movements_expense
  ON public.cash_shift_movements (expense_id, movement_type)
  WHERE expense_id IS NOT NULL;

COMMENT ON COLUMN public.cash_shift_movements.expense_id IS
  'Pengeluaran asal bila pergerakan kas ini dibuat otomatis dari pengeluaran laci. Tanpa FK karena pengeluaran dapat dihapus.';

-- ── 2. Shift tertutup beku (P1) ─────────────────────────────────────────────
-- `closed_by` sengaja tidak dijaga: FK ON DELETE SET NULL menulis kolom itu.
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

DROP TRIGGER IF EXISTS trg_guard_closed_cash_shift ON public.cash_shifts;
CREATE TRIGGER trg_guard_closed_cash_shift
  BEFORE UPDATE ON public.cash_shifts
  FOR EACH ROW EXECUTE FUNCTION public.guard_closed_cash_shift();

-- ── 3. Resolusi "shift terakhir" ────────────────────────────────────────────
-- Urutan: (1) shift terbuka milik pelaku; (2) shift terbuka pada register
-- acuan; (3) tanpa register acuan, satu-satunya shift terbuka di toko;
-- (4) shift terbaru pada register itu (atau di toko), boleh berstatus tutup;
-- (5) tidak ada.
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

  IF p_actor_id IS NOT NULL THEN
    SELECT cs.id INTO v_shift
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id
      AND cs.status = 'open'
      AND cs.opened_by = p_actor_id
    ORDER BY cs.opened_at DESC, cs.id
    LIMIT 1;
    IF v_shift IS NOT NULL THEN
      RETURN v_shift;
    END IF;
  END IF;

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

REVOKE ALL ON FUNCTION public.resolve_correction_shift(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- Resolusi khusus pengeluaran tidak pernah memakai shift tertutup.
CREATE OR REPLACE FUNCTION public.resolve_expense_shift(
  p_store_id UUID,
  p_actor_id UUID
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
  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id
    AND cs.status = 'open'
    AND cs.opened_by = p_actor_id
  ORDER BY cs.opened_at DESC, cs.id
  LIMIT 1;
  IF v_shift IS NOT NULL THEN
    RETURN v_shift;
  END IF;

  SELECT COUNT(*)
  INTO v_open_count
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id
    AND cs.status = 'open';

  IF v_open_count = 0 THEN
    RAISE EXCEPTION 'Buka kasir dulu sebelum mencatat pengeluaran.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_open_count > 1 THEN
    RAISE EXCEPTION
      'Ada lebih dari satu shift terbuka; buka kasir sendiri dulu.'
      USING ERRCODE = 'P0001';
  END IF;
  IF NOT public.has_store_permission(p_store_id, 'shift.manage') THEN
    RAISE EXCEPTION
      'Akses ditolak: shift milik pengguna lain; izin shift.manage diperlukan.'
      USING ERRCODE = '42501';
  END IF;

  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id
    AND cs.status = 'open'
  LIMIT 1;

  RETURN v_shift;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_expense_shift(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 4. Ringkasan shift dari server ──────────────────────────────────────────
-- Koreksi setelah tutup: entri ledger pada shift tertutup yang terjadi
-- setelah `closed_at`. Snapshot shift tidak pernah berubah.
CREATE OR REPLACE FUNCTION public.cash_shift_post_close_corrections(
  p_shift_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_shift public.cash_shifts%ROWTYPE;
  v_count INTEGER := 0;
  v_effect BIGINT := 0;
  v_items JSONB := '[]'::JSONB;
BEGIN
  SELECT * INTO v_shift FROM public.cash_shifts WHERE id = p_shift_id;
  IF NOT FOUND OR v_shift.status <> 'closed' OR v_shift.closed_at IS NULL THEN
    RETURN NULL;
  END IF;

  WITH grouped AS (
    SELECT
      e.entry_group_id,
      MIN(e.source_type) AS source_type,
      MIN(e.source_reference) AS source_reference,
      MIN(e.occurred_at) AS occurred_at,
      SUM(e.cash_impact)::BIGINT AS cash_impact,
      MAX(e.amount) FILTER (
        WHERE e.account IN ('payment_receipt', 'cash_in', 'cash_out')
      ) AS amount,
      MIN(COALESCE(e.metadata ->> 'void_reason', e.metadata ->> 'reason')) AS reason
    FROM public.financial_ledger_entries e
    WHERE e.store_id = v_shift.store_id
      AND e.shift_id = p_shift_id
      AND e.occurred_at > v_shift.closed_at
    GROUP BY e.entry_group_id
  )
  SELECT
    COUNT(*)::INTEGER,
    COALESCE(SUM(g.cash_impact), 0),
    COALESCE(jsonb_agg(jsonb_build_object(
      'type', g.source_type,
      'reference', g.source_reference,
      'occurred_at', g.occurred_at,
      'amount', COALESCE(g.amount, 0),
      'cash_impact', g.cash_impact,
      'reason', g.reason
    ) ORDER BY g.occurred_at), '[]'::JSONB)
  INTO v_count, v_effect, v_items
  FROM grouped g;

  RETURN jsonb_build_object(
    'count', v_count,
    'cash_effect', v_effect,
    'items', v_items
  );
END;
$$;

REVOKE ALL ON FUNCTION public.cash_shift_post_close_corrections(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.cash_shift_summary_payload(
  p_shift_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_shift public.cash_shifts%ROWTYPE;
  v_cash INTEGER := 0;
  v_non_cash INTEGER := 0;
  v_voided INTEGER := 0;
  v_prior INTEGER := 0;
  v_cash_in INTEGER := 0;
  v_cash_out INTEGER := 0;
  v_count INTEGER := 0;
  v_expected INTEGER;
BEGIN
  SELECT * INTO v_shift FROM public.cash_shifts WHERE id = p_shift_id;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  IF v_shift.status = 'closed' THEN
    v_cash := v_shift.cash_sales;
    v_non_cash := v_shift.non_cash_sales;
    v_voided := v_shift.voided_cash_total;
    v_prior := v_shift.prior_shift_void_cash;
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
    WHERE shift_id = p_shift_id
      AND status = 'voided'
      AND payment_method = 'Cash';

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
  END IF;

  RETURN jsonb_build_object(
    'id', v_shift.id,
    'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number,
    'status', v_shift.status,
    'opened_by', v_shift.opened_by,
    'opened_at', v_shift.opened_at,
    'closed_by', v_shift.closed_by,
    'closed_at', v_shift.closed_at,
    'opening_cash', v_shift.opening_cash,
    'cash_sales', v_cash,
    'non_cash_sales', v_non_cash,
    'voided_cash_total', v_voided,
    'prior_shift_void_cash', v_prior,
    'cash_in_total', v_cash_in,
    'cash_out_total', v_cash_out,
    'transaction_count', v_count,
    'expected_cash', v_expected,
    'closing_cash', v_shift.closing_cash,
    'cash_difference', v_shift.cash_difference,
    'difference_reason', v_shift.difference_reason,
    'closing_notes', v_shift.closing_notes,
    'post_close_corrections', CASE
      WHEN v_shift.status = 'closed'
        THEN public.cash_shift_post_close_corrections(p_shift_id)
      ELSE NULL
    END
  );
END;
$$;

REVOKE ALL ON FUNCTION public.cash_shift_summary_payload(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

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
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_shift.opened_by IS DISTINCT FROM auth.uid()
     AND NOT public.has_store_permission(v_store, 'reports.view')
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ringkasan shift ditolak' USING ERRCODE = '42501';
  END IF;
  RETURN public.cash_shift_summary_payload(p_shift_id);
END;
$$;

-- Shift aktif pada register. Pemilik shift, `reports.view`, dan `shift.manage`
-- menerima angka lengkap; pengguna lain hanya identitas shift (kompatibel
-- dengan bentuk lama).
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

  IF v_shift.opened_by IS NOT DISTINCT FROM auth.uid()
     OR public.has_store_permission(v_store, 'reports.view')
     OR public.has_store_permission(v_store, 'shift.manage') THEN
    RETURN public.cash_shift_summary_payload(v_shift.id);
  END IF;

  RETURN jsonb_build_object(
    'id', v_shift.id, 'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number, 'status', v_shift.status,
    'opening_cash', v_shift.opening_cash, 'opened_by', v_shift.opened_by,
    'opened_at', v_shift.opened_at
  );
END;
$$;

-- ── 5. Tutup shift: ikut membekukan pembatalan dari shift lain ──────────────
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
  v_prior INTEGER := 0;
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
  -- Pembatalan tunai dari shift lain yang dibukukan ke shift ini (P2).
  SELECT COALESCE(SUM(total_amount), 0) INTO v_prior
  FROM public.transactions
  WHERE void_shift_id = p_shift_id
    AND shift_id IS DISTINCT FROM p_shift_id
    AND status = 'voided'
    AND payment_method = 'Cash';
  v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out - v_prior;
  v_difference := p_closing_cash - v_expected;
  IF v_difference <> 0 AND v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan selisih kas wajib diisi (selisih %)', v_difference;
  END IF;
  UPDATE public.cash_shifts
  SET status = 'closed', closed_by = v_actor, closed_at = NOW(),
      cash_sales = v_cash, non_cash_sales = v_non_cash,
      voided_cash_total = v_voided,
      prior_shift_void_cash = v_prior,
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
    'prior_shift_void_cash', v_prior,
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

REVOKE ALL ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;

-- ── 6. Rekonsiliasi ledger vs snapshot shift ────────────────────────────────
-- Entri koreksi setelah tutup dikeluarkan dari pembandingan snapshot dan
-- dikembalikan sebagai blok terpisah. Pembalik yang dibukukan dari shift lain
-- ("carried") dipisahkan dari void lokal.
CREATE OR REPLACE FUNCTION public.get_shift_ledger_reconciliation(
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
  v_closed BOOLEAN;
  v_net_cash BIGINT := 0;
  v_net_non_cash BIGINT := 0;
  v_voided BIGINT := 0;
  v_carried_cash BIGINT := 0;
  v_carried_non_cash BIGINT := 0;
  v_cash_in BIGINT := 0;
  v_cash_out BIGINT := 0;
  v_opening BIGINT := 0;
  v_variance BIGINT := 0;
  v_count BIGINT := 0;
  v_cash_sales BIGINT;
  v_non_cash_sales BIGINT;
  v_expected BIGINT;
  v_on_hand BIGINT;
  v_recorded_variance BIGINT;
  v_checks JSONB;
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Akses rekonsiliasi ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_shift FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;

  PERFORM public.require_store_permission(v_store, 'reports.view');

  v_closed := v_shift.status = 'closed';

  SELECT
    COALESCE(SUM(CASE
      WHEN account = 'payment_receipt' AND payment_method = 'Cash' THEN
        CASE direction WHEN 'in' THEN amount ELSE -amount END
    END), 0),
    COALESCE(SUM(CASE
      WHEN account = 'payment_receipt' AND payment_method <> 'Cash' THEN
        CASE direction WHEN 'in' THEN amount ELSE -amount END
    END), 0),
    COALESCE(SUM(CASE
      WHEN account = 'payment_receipt' AND payment_method = 'Cash'
       AND direction = 'out'
       AND COALESCE(metadata ->> 'carried', 'false') <> 'true' THEN amount
    END), 0),
    COALESCE(SUM(CASE
      WHEN account = 'payment_receipt' AND payment_method = 'Cash'
       AND direction = 'out'
       AND COALESCE(metadata ->> 'carried', 'false') = 'true' THEN amount
    END), 0),
    COALESCE(SUM(CASE
      WHEN account = 'payment_receipt' AND payment_method <> 'Cash'
       AND direction = 'out'
       AND COALESCE(metadata ->> 'carried', 'false') = 'true' THEN amount
    END), 0),
    COALESCE(SUM(CASE WHEN account = 'cash_in' THEN amount END), 0),
    COALESCE(SUM(CASE WHEN account = 'cash_out' THEN amount END), 0),
    COALESCE(SUM(CASE WHEN account = 'opening_cash' THEN amount END), 0),
    COALESCE(SUM(CASE
      WHEN account = 'cash_variance' THEN
        CASE direction WHEN 'in' THEN amount ELSE -amount END
    END), 0)
  INTO v_net_cash, v_net_non_cash, v_voided, v_carried_cash,
       v_carried_non_cash, v_cash_in, v_cash_out, v_opening, v_variance
  FROM public.financial_ledger_entries
  WHERE store_id = v_store
    AND shift_id = p_shift_id
    AND (NOT v_closed OR occurred_at <= v_shift.closed_at);

  -- Transaksi dihitung bila penjualannya ada di shift ini dan belum dibatalkan
  -- sampai saat tutup (snapshot hanya menghitung status completed).
  SELECT COUNT(DISTINCT e.source_id) INTO v_count
  FROM public.financial_ledger_entries e
  WHERE e.store_id = v_store
    AND e.shift_id = p_shift_id
    AND e.source_type = 'sale'
    AND NOT EXISTS (
      SELECT 1 FROM public.financial_ledger_entries v
      WHERE v.store_id = e.store_id
        AND v.source_type = 'sale_void'
        AND v.source_id = e.source_id
        AND (NOT v_closed OR v.occurred_at <= v_shift.closed_at)
    );

  v_cash_sales := v_net_cash + v_carried_cash;
  v_non_cash_sales := v_net_non_cash + v_carried_non_cash;
  v_expected := v_opening + v_net_cash + v_cash_in - v_cash_out;
  v_on_hand := v_expected + v_variance;
  v_recorded_variance := CASE
    WHEN v_closed
      THEN COALESCE(v_shift.closing_cash, 0) - COALESCE(v_shift.expected_cash, 0)
    ELSE 0
  END;

  SELECT jsonb_agg(jsonb_build_object(
    'name', c.name,
    'ledger', c.ledger,
    'recorded', c.recorded,
    'difference', c.ledger - c.recorded,
    'matches', (NOT v_closed) OR c.ledger = c.recorded
  ) ORDER BY c.ord)
  INTO v_checks
  FROM (
    VALUES
      (1, 'cash_sales', v_cash_sales,
        CASE WHEN v_closed THEN v_shift.cash_sales::BIGINT ELSE v_cash_sales END),
      (2, 'non_cash_sales', v_non_cash_sales,
        CASE WHEN v_closed THEN v_shift.non_cash_sales::BIGINT ELSE v_non_cash_sales END),
      (3, 'voided_cash_total', v_voided,
        CASE WHEN v_closed THEN v_shift.voided_cash_total::BIGINT ELSE v_voided END),
      (4, 'prior_shift_void_cash', v_carried_cash,
        CASE WHEN v_closed THEN v_shift.prior_shift_void_cash::BIGINT ELSE v_carried_cash END),
      (5, 'cash_in_total', v_cash_in,
        CASE WHEN v_closed THEN v_shift.cash_in_total::BIGINT ELSE v_cash_in END),
      (6, 'cash_out_total', v_cash_out,
        CASE WHEN v_closed THEN v_shift.cash_out_total::BIGINT ELSE v_cash_out END),
      (7, 'transaction_count', v_count,
        CASE WHEN v_closed THEN v_shift.transaction_count::BIGINT ELSE v_count END),
      (8, 'expected_cash', v_expected,
        CASE WHEN v_closed THEN COALESCE(v_shift.expected_cash, 0)::BIGINT ELSE v_expected END),
      (9, 'cash_variance', v_variance, v_recorded_variance),
      (10, 'cash_on_hand', v_on_hand,
        CASE WHEN v_closed THEN COALESCE(v_shift.closing_cash, 0)::BIGINT ELSE v_on_hand END)
  ) AS c(ord, name, ledger, recorded);

  RETURN jsonb_build_object(
    'shift_id', v_shift.id,
    'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number,
    'status', v_shift.status,
    'expected_cash', v_expected,
    'cash_variance', v_variance,
    'cash_on_hand', v_on_hand,
    'checks', v_checks,
    'balanced', NOT EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_checks) c
      WHERE NOT COALESCE((c ->> 'matches')::BOOLEAN, FALSE)
    ),
    'post_close_corrections',
      public.cash_shift_post_close_corrections(p_shift_id)
  );
END;
$$;

-- ── 7. Void: dibukukan ke shift asal bila masih terbuka, selain itu ke ──────
-- "shift terakhir" (P2). Ledger memakai void_shift_id.
CREATE OR REPLACE FUNCTION public.void_transaction(
  p_transaction_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_row public.transactions%ROWTYPE;
  v_item RECORD;
  v_product RECORD;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
  v_origin_status TEXT;
  v_void_shift UUID;
  v_voided_at TIMESTAMPTZ;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;
  IF p_transaction_id IS NULL THEN
    RAISE EXCEPTION 'ID transaksi wajib diisi';
  END IF;

  PERFORM public.require_store_permission(v_store, 'pos.void');

  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan pembatalan wajib diisi';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('void:' || p_transaction_id::text));

  SELECT * INTO v_row
  FROM public.transactions
  WHERE id = p_transaction_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan';
  END IF;
  IF v_row.store_id IS DISTINCT FROM v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;
  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan';
  END IF;

  -- Kunci bersama pada shift menunggu penutupan yang sedang berjalan, supaya
  -- pembatalan tidak lolos dari snapshot yang sedang dibekukan.
  IF v_row.shift_id IS NOT NULL THEN
    SELECT status INTO v_origin_status
    FROM public.cash_shifts
    WHERE id = v_row.shift_id
    FOR SHARE;
  END IF;

  IF v_origin_status = 'open' THEN
    v_void_shift := v_row.shift_id;
  ELSE
    v_void_shift := public.resolve_correction_shift(
      v_store, v_uid, v_row.register_id
    );
    IF v_void_shift IS NOT NULL
       AND v_void_shift IS DISTINCT FROM v_row.shift_id THEN
      PERFORM 1 FROM public.cash_shifts WHERE id = v_void_shift FOR SHARE;
    END IF;
  END IF;

  v_voided_at := clock_timestamp();

  UPDATE public.transactions
  SET status = 'voided',
      voided_at = v_voided_at,
      voided_by = v_uid,
      void_reason = v_reason,
      void_shift_id = v_void_shift
  WHERE id = p_transaction_id;

  FOR v_item IN
    SELECT id, product_id, quantity
    FROM public.transaction_items
    WHERE transaction_id = p_transaction_id
  LOOP
    IF v_item.product_id IS NULL THEN
      CONTINUE;
    END IF;

    SELECT pr.track_stock, COALESCE(pr.is_service, FALSE) AS is_service
    INTO v_product
    FROM public.products pr
    WHERE pr.id = v_item.product_id AND pr.store_id = v_store;

    IF FOUND AND v_product.track_stock AND NOT v_product.is_service THEN
      PERFORM public.apply_stock_movement(
        v_store,
        v_item.product_id,
        'void',
        v_item.quantity,
        'transaction',
        p_transaction_id,
        v_item.id,
        'void:' || p_transaction_id::text || ':' || v_item.id::text,
        'Pembatalan transaksi',
        v_uid
      );
    END IF;
  END LOOP;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, v_uid, 'transaction.void', 'transaction', p_transaction_id,
          jsonb_build_object(
            'reason', v_reason,
            'void_shift_id', v_void_shift,
            'original_shift_id', v_row.shift_id
          ));

  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', v_voided_at,
    'voided_by', v_uid,
    'void_shift_id', v_void_shift
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.ledger_record_sale_void(
  p_transaction_id UUID,
  p_actor_id UUID DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_row public.transactions%ROWTYPE;
  v_original_group UUID;
  v_group UUID := gen_random_uuid();
  v_net INTEGER;
  v_receipt INTEGER;
  v_tax INTEGER;
  v_cash INTEGER;
  v_actor UUID;
  v_occurred TIMESTAMPTZ;
  v_shift UUID;
  v_meta JSONB;
BEGIN
  SELECT * INTO v_row FROM public.transactions WHERE id = p_transaction_id;
  IF NOT FOUND OR v_row.status <> 'voided' THEN
    RETURN;
  END IF;

  -- Penjualan historis yang belum di-backfill tetap punya jejak lengkap:
  -- entri asal ditulis lebih dulu dari baris transaksi yang tersimpan, lalu
  -- dibalik. Net efeknya nol, jadi tidak ada angka yang dikarang.
  PERFORM public.ledger_record_sale(v_row.id, p_actor_id);

  SELECT e.entry_group_id INTO v_original_group
  FROM public.financial_ledger_entries e
  WHERE e.store_id = v_row.store_id
    AND e.source_type = 'sale'
    AND e.source_id = v_row.id
  LIMIT 1;

  IF v_original_group IS NULL THEN
    RETURN;
  END IF;

  v_actor := COALESCE(p_actor_id, v_row.voided_by, v_row.cashier_id);
  v_occurred := COALESCE(v_row.voided_at, timezone('utc'::text, now()));
  v_receipt := COALESCE(v_row.total_amount, 0);
  v_net := GREATEST(
    0,
    COALESCE(v_row.subtotal, v_row.total_amount, 0)
      - COALESCE(v_row.discount_amount, 0)
  );
  v_tax := GREATEST(0, v_receipt - v_net);
  v_cash := CASE WHEN v_row.payment_method = 'Cash' THEN -v_receipt ELSE 0 END;

  -- Pembalik menempel ke shift tempat pembatalan dibukukan. Tanpa
  -- void_shift_id (data lama atau tidak ada shift), perilaku lama berlaku.
  v_shift := COALESCE(v_row.void_shift_id, v_row.shift_id);
  v_meta := jsonb_build_object('void_reason', v_row.void_reason);
  IF v_row.void_shift_id IS NOT NULL
     AND v_row.void_shift_id IS DISTINCT FROM v_row.shift_id THEN
    v_meta := v_meta || jsonb_build_object(
      'carried', TRUE,
      'original_shift_id', v_row.shift_id
    );
  END IF;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_shift, v_group,
    'sale_void', v_row.id, v_row.invoice_number, 'sales_revenue', 'out',
    v_net, 0, v_row.payment_method, v_actor, v_occurred,
    'sale-void:' || v_row.id::TEXT || ':revenue', v_original_group,
    v_meta
  );

  IF v_tax > 0 THEN
    PERFORM public.ledger_append_entry(
      v_row.store_id, v_row.register_id, v_shift, v_group,
      'sale_void', v_row.id, v_row.invoice_number, 'sales_tax', 'out',
      v_tax, 0, v_row.payment_method, v_actor, v_occurred,
      'sale-void:' || v_row.id::TEXT || ':tax', v_original_group,
      v_meta
    );
  END IF;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_shift, v_group,
    'sale_void', v_row.id, v_row.invoice_number, 'payment_receipt', 'out',
    v_receipt, v_cash, v_row.payment_method, v_actor, v_occurred,
    'sale-void:' || v_row.id::TEXT || ':receipt', v_original_group,
    v_meta
  );
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_record_sale_void(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 8. Pengeluaran: sumber dana (P3) ────────────────────────────────────────
-- Semua sumber hanya boleh dicatat lewat record_expense_v1, yang menandai
-- transaksi dengan GUC lokal.
CREATE OR REPLACE FUNCTION public.guard_expense_fund_source()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF COALESCE(current_setting('etoong.expense_rpc', TRUE), '') <> 'on' THEN
    RAISE EXCEPTION
      'Semua pengeluaran hanya dapat dicatat lewat record_expense_v1'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_expense_fund_source()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS guard_expense_fund_source ON public.daily_expenses;
CREATE TRIGGER guard_expense_fund_source
  BEFORE INSERT ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.guard_expense_fund_source();

-- Menghapus pengeluaran drawer mengembalikan kas lewat kas masuk pada shift
-- asal bila masih terbuka, selain itu pada shift hasil resolusi. Snapshot
-- shift tertutup tidak diubah. Hapus tanpa pengguna (administratif, cascade)
-- tidak membuat pergerakan kas.
CREATE OR REPLACE FUNCTION public.guard_expense_drawer_refund()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_shift UUID;
  v_shift_owner UUID;
  v_shift_open BOOLEAN := FALSE;
BEGIN
  IF OLD.fund_source IS DISTINCT FROM 'drawer'
     OR OLD.cash_movement_id IS NULL
     OR v_actor IS NULL THEN
    RETURN OLD;
  END IF;

  IF OLD.shift_id IS NOT NULL THEN
    SELECT TRUE INTO v_shift_open
    FROM public.cash_shifts
    WHERE id = OLD.shift_id AND status = 'open';
    v_shift_open := COALESCE(v_shift_open, FALSE);
  END IF;

  IF v_shift_open THEN
    v_shift := OLD.shift_id;
  ELSE
    v_shift := public.resolve_expense_shift(OLD.store_id, v_actor);
  END IF;

  SELECT opened_by INTO v_shift_owner
  FROM public.cash_shifts
  WHERE id = v_shift
  FOR UPDATE;

  IF v_shift_owner IS DISTINCT FROM v_actor
     AND NOT public.has_store_permission(OLD.store_id, 'shift.manage') THEN
    RAISE EXCEPTION
      'Akses ditolak: kas pengeluaran laci dikembalikan ke shift milik pengguna lain'
      USING ERRCODE = '42501';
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

REVOKE ALL ON FUNCTION public.guard_expense_drawer_refund()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS guard_expense_drawer_refund ON public.daily_expenses;
CREATE TRIGGER guard_expense_drawer_refund
  BEFORE DELETE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.guard_expense_drawer_refund();

-- Entri ledger pengeluaran membawa sumber dana. Entri pengeluaran tetap
-- `cash_impact = 0`; pengurangan kas laci dicatat sekali oleh pergerakan kas.
CREATE OR REPLACE FUNCTION public.ledger_record_expense(
  p_expense_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_row public.daily_expenses%ROWTYPE;
  v_group UUID := gen_random_uuid();
  v_category TEXT;
BEGIN
  SELECT * INTO v_row FROM public.daily_expenses WHERE id = p_expense_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT c.name INTO v_category
  FROM public.expense_categories c
  WHERE c.id = v_row.category_id;

  PERFORM public.ledger_append_entry(
    v_row.store_id, NULL, NULL, v_group,
    'expense', v_row.id, NULL, 'operating_expense', 'out',
    COALESCE(v_row.amount, 0), 0, NULL, v_row.created_by,
    COALESCE(v_row.created_at, timezone('utc'::text, now())),
    'expense:' || v_row.id::TEXT, NULL,
    jsonb_build_object(
      'expense_date', v_row.expense_date,
      'category_id', v_row.category_id,
      'category', v_category,
      'description', v_row.description,
      'fund_source', v_row.fund_source,
      'fund_source_note', v_row.fund_source_note,
      'shift_id', v_row.shift_id,
      'register_id', v_row.register_id,
      'cash_movement_id', v_row.cash_movement_id,
      'cash_impact_reason',
        'kas laci berkurang lewat pergerakan kas, bukan lewat entri pengeluaran'
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_record_expense(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.ledger_on_expense()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.ledger_record_expense(NEW.id);
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    PERFORM public.ledger_record_expense_void(
      OLD.id, OLD.store_id, OLD.amount,
      timezone('utc'::text, now()), auth.uid(),
      jsonb_build_object(
        'expense_date', OLD.expense_date,
        'deleted', TRUE,
        'fund_source', OLD.fund_source,
        'fund_source_note', OLD.fund_source_note,
        'shift_id', OLD.shift_id,
        'register_id', OLD.register_id
      )
    );
    RETURN OLD;
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_on_expense()
  FROM PUBLIC, anon, authenticated, service_role;

-- Catat pengeluaran. `drawer` butuh shift (urutan resolusi di atas) dan
-- membuat kas keluar otomatis; `non_drawer` tidak menyentuh laci.
CREATE OR REPLACE FUNCTION public.record_expense_v1(
  p_category_id UUID,
  p_amount INTEGER,
  p_description TEXT,
  p_fund_source TEXT,
  p_idempotency_key TEXT,
  p_fund_source_note TEXT DEFAULT NULL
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

  IF v_source = 'drawer' THEN
    PERFORM public.require_store_permission(v_store, 'shift.cash_movement');
  END IF;

  SELECT * INTO v_category
  FROM public.expense_categories
  WHERE id = p_category_id
    AND (store_id = v_store OR store_id IS NULL);
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kategori pengeluaran tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  v_hash := md5(jsonb_build_object(
    'category_id', p_category_id,
    'amount', p_amount,
    'description', v_desc,
    'fund_source', v_source,
    'fund_source_note', v_source_note
  )::TEXT);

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

  v_shift_id := public.resolve_expense_shift(v_store, v_actor);
  SELECT * INTO v_shift
  FROM public.cash_shifts
  WHERE id = v_shift_id AND store_id = v_store AND status = 'open'
  FOR UPDATE;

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

REVOKE ALL ON FUNCTION public.record_expense_v1(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_expense_v1(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;

-- ── 9. Laporan: pembatalan menempel ke shift tempat dibukukan ───────────────
CREATE OR REPLACE FUNCTION public.get_financial_report(
  p_start_date DATE,
  p_end_date DATE,
  p_scope TEXT DEFAULT 'store',
  p_store_id UUID DEFAULT NULL,
  p_register_id UUID DEFAULT NULL,
  p_shift_id UUID DEFAULT NULL,
  p_payment_method TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_stores UUID[];
  v_start DATE := p_start_date;
  v_end DATE := p_end_date;
  v_start_ts TIMESTAMPTZ;
  v_end_ts TIMESTAMPTZ;
  v_method TEXT := NULLIF(btrim(COALESCE(p_payment_method, '')), '');
  v_expenses_included BOOLEAN;
  v_expenses_scope TEXT;
  v_days INTEGER;
  v_totals JSONB;
  v_methods JSONB;
  v_daily JSONB;
  v_hourly JSONB;
  v_products JSONB;
  v_expenses JSONB;
  v_checks JSONB;
  v_store_names JSONB;
  v_net_sales BIGINT := 0;
  v_tax BIGINT := 0;
  v_gross BIGINT := 0;
  v_cash BIGINT := 0;
  v_non_cash BIGINT := 0;
  v_expense_total BIGINT := 0;
  v_drawer_expenses BIGINT := 0;
  v_non_drawer_expenses BIGINT := 0;
  v_tx_count BIGINT := 0;
  v_voided_count BIGINT := 0;
  v_voided_amount BIGINT := 0;
  v_discounts BIGINT := 0;
  v_product_subtotal BIGINT := 0;
  v_product_qty BIGINT := 0;
  v_cash_ledger_net BIGINT := 0;
  v_opening BIGINT := 0;
  v_src_net BIGINT := 0;
  v_src_tax BIGINT := 0;
  v_src_gross BIGINT := 0;
  v_src_expense BIGINT := 0;
  v_src_net_created BIGINT := 0;
  v_src_net_voided BIGINT := 0;
  v_src_tax_created BIGINT := 0;
  v_src_tax_voided BIGINT := 0;
  v_src_gross_created BIGINT := 0;
  v_src_discount_created BIGINT := 0;
  v_src_discount_voided BIGINT := 0;
BEGIN
  IF v_start IS NULL OR v_end IS NULL THEN
    RAISE EXCEPTION 'Tanggal mulai dan akhir wajib diisi'
      USING ERRCODE = '23514';
  END IF;
  IF v_end < v_start THEN
    RAISE EXCEPTION 'Tanggal akhir tidak boleh sebelum tanggal mulai'
      USING ERRCODE = '23514';
  END IF;
  IF (v_end - v_start) > 366 THEN
    RAISE EXCEPTION 'Rentang laporan maksimal 366 hari'
      USING ERRCODE = '23514';
  END IF;
  IF v_method IS NOT NULL AND v_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %', v_method
      USING ERRCODE = '23514';
  END IF;

  v_stores := public.financial_scope_store_ids(p_scope, p_store_id);

  -- Pengeluaran M2D membawa shift/register di metadata ledger dan kolom
  -- sumber. Data lama tanpa shift tidak ikut bila filter aktif.
  v_expenses_included := TRUE;
  v_expenses_scope := CASE
    WHEN p_register_id IS NULL AND p_shift_id IS NULL THEN 'all'
    ELSE 'shift_filtered'
  END;

  v_start_ts := (v_start::timestamp AT TIME ZONE 'Asia/Jakarta');
  v_end_ts := ((v_end + 1)::timestamp AT TIME ZONE 'Asia/Jakarta');
  v_days := (v_end - v_start) + 1;

  SELECT COALESCE(jsonb_agg(s.name ORDER BY s.name, s.id), '[]'::JSONB)
  INTO v_store_names
  FROM public.stores s
  WHERE s.id = ANY (v_stores);

  -- ── Totals dari ledger ───────────────────────────────────────────────────
  SELECT
    COALESCE(SUM(CASE WHEN account = 'sales_revenue'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'sales_tax'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'payment_receipt'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'payment_receipt' AND payment_method = 'Cash'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(CASE WHEN account = 'payment_receipt' AND payment_method <> 'Cash'
      THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0),
    COALESCE(SUM(cash_impact), 0),
    COALESCE(SUM(CASE WHEN account = 'opening_cash' THEN amount END), 0),
    COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END)
  INTO v_net_sales, v_tax, v_gross, v_cash, v_non_cash, v_cash_ledger_net,
       v_opening, v_tx_count
  FROM public.financial_ledger_entries
  WHERE store_id = ANY (v_stores)
    AND occurred_at >= v_start_ts
    AND occurred_at < v_end_ts
    AND (p_register_id IS NULL OR register_id = p_register_id)
    AND (p_shift_id IS NULL OR shift_id = p_shift_id)
    AND (v_method IS NULL OR payment_method = v_method);

  SELECT
    COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END), 0),
    COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END)
      FILTER (WHERE metadata ->> 'fund_source' = 'drawer'), 0),
    COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END)
      FILTER (WHERE COALESCE(metadata ->> 'fund_source', 'non_drawer') <> 'drawer'), 0)
  INTO v_expense_total, v_drawer_expenses, v_non_drawer_expenses
  FROM public.financial_ledger_entries
  WHERE store_id = ANY (v_stores)
    AND source_type IN ('expense', 'expense_void')
    AND account = 'operating_expense'
    AND (
      p_register_id IS NULL
      OR (metadata ->> 'register_id')::UUID = p_register_id
    )
    AND (
      p_shift_id IS NULL
      OR (metadata ->> 'shift_id')::UUID = p_shift_id
    )
    AND ((metadata ->> 'expense_date')::DATE) BETWEEN v_start AND v_end;

  -- ── Pembanding dari tabel sumber ─────────────────────────────────────────
  -- Sumber dihitung dengan aturan waktu yang sama seperti ledger:
  -- penjualan memakai created_at, pembalik memakai voided_at.
  SELECT
    COALESCE(SUM(GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
      - COALESCE(t.discount_amount, 0))), 0),
    COALESCE(SUM(GREATEST(0, COALESCE(t.total_amount, 0)
      - GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
        - COALESCE(t.discount_amount, 0)))), 0),
    COALESCE(SUM(t.total_amount), 0),
    COALESCE(SUM(t.discount_amount), 0)
  INTO v_src_net_created, v_src_tax_created, v_src_gross_created,
       v_src_discount_created
  FROM public.transactions t
  WHERE t.store_id = ANY (v_stores)
    AND t.created_at >= v_start_ts
    AND t.created_at < v_end_ts
    AND (p_register_id IS NULL OR t.register_id = p_register_id)
    AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
    AND (v_method IS NULL OR t.payment_method = v_method);

  SELECT
    COUNT(*),
    COALESCE(SUM(t.total_amount), 0),
    COALESCE(SUM(GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
      - COALESCE(t.discount_amount, 0))), 0),
    COALESCE(SUM(GREATEST(0, COALESCE(t.total_amount, 0)
      - GREATEST(0, COALESCE(t.subtotal, t.total_amount, 0)
        - COALESCE(t.discount_amount, 0)))), 0),
    COALESCE(SUM(t.discount_amount), 0)
  INTO v_voided_count, v_voided_amount, v_src_net_voided,
       v_src_tax_voided, v_src_discount_voided
  FROM public.transactions t
  WHERE t.store_id = ANY (v_stores)
    AND t.status = 'voided'
    AND t.voided_at >= v_start_ts
    AND t.voided_at < v_end_ts
    AND (p_register_id IS NULL OR t.register_id = p_register_id)
    AND (p_shift_id IS NULL OR COALESCE(t.void_shift_id, t.shift_id) = p_shift_id)
    AND (v_method IS NULL OR t.payment_method = v_method);

  v_src_net := v_src_net_created - v_src_net_voided;
  v_src_tax := v_src_tax_created - v_src_tax_voided;
  v_src_gross := v_src_gross_created - v_voided_amount;
  v_discounts := v_src_discount_created - v_src_discount_voided;

  SELECT COALESCE(SUM(d.amount), 0) INTO v_src_expense
  FROM public.daily_expenses d
  WHERE d.store_id = ANY (v_stores)
    AND d.expense_date BETWEEN v_start AND v_end
    AND (p_register_id IS NULL OR d.register_id = p_register_id)
    AND (p_shift_id IS NULL OR d.shift_id = p_shift_id);

  -- ── Produk: penjualan periode dikurangi pembalik void periode ────────────
  WITH sold AS (
    SELECT ti.product_name,
           SUM(ti.quantity)::BIGINT AS qty,
           SUM(ti.subtotal)::BIGINT AS revenue
    FROM public.transaction_items ti
    JOIN public.transactions t ON t.id = ti.transaction_id
    WHERE t.store_id = ANY (v_stores)
      AND t.created_at >= v_start_ts
      AND t.created_at < v_end_ts
      AND (p_register_id IS NULL OR t.register_id = p_register_id)
      AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
      AND (v_method IS NULL OR t.payment_method = v_method)
    GROUP BY ti.product_name
  ), voided AS (
    SELECT ti.product_name,
           SUM(ti.quantity)::BIGINT AS qty,
           SUM(ti.subtotal)::BIGINT AS revenue
    FROM public.transaction_items ti
    JOIN public.transactions t ON t.id = ti.transaction_id
    WHERE t.store_id = ANY (v_stores)
      AND t.status = 'voided'
      AND t.voided_at >= v_start_ts
      AND t.voided_at < v_end_ts
      AND (p_register_id IS NULL OR t.register_id = p_register_id)
      AND (p_shift_id IS NULL OR COALESCE(t.void_shift_id, t.shift_id) = p_shift_id)
      AND (v_method IS NULL OR t.payment_method = v_method)
    GROUP BY ti.product_name
  ), merged AS (
    SELECT COALESCE(s.product_name, v.product_name) AS product_name,
           COALESCE(s.qty, 0) - COALESCE(v.qty, 0) AS qty,
           COALESCE(s.revenue, 0) - COALESCE(v.revenue, 0) AS revenue
    FROM sold s
    FULL OUTER JOIN voided v ON v.product_name = s.product_name
  )
  SELECT
    COALESCE(jsonb_agg(jsonb_build_object(
      'product_name', product_name,
      'quantity', qty,
      'revenue', revenue
    ) ORDER BY qty DESC, revenue DESC, product_name), '[]'::JSONB),
    COALESCE(SUM(revenue), 0),
    COALESCE(SUM(qty), 0)
  INTO v_products, v_product_subtotal, v_product_qty
  FROM merged
  WHERE qty <> 0 OR revenue <> 0;

  -- ── Breakdown metode bayar ───────────────────────────────────────────────
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'method', method,
    'count', tx_count,
    'net_sales', net_sales,
    'tax', tax,
    'gross', gross,
    'cash_impact', cash_impact
  ) ORDER BY method), '[]'::JSONB)
  INTO v_methods
  FROM (
    SELECT
      payment_method AS method,
      COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END) AS tx_count,
      COALESCE(SUM(CASE WHEN account = 'sales_revenue'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS net_sales,
      COALESCE(SUM(CASE WHEN account = 'sales_tax'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS tax,
      COALESCE(SUM(CASE WHEN account = 'payment_receipt'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS gross,
      COALESCE(SUM(cash_impact), 0) AS cash_impact
    FROM public.financial_ledger_entries
    WHERE store_id = ANY (v_stores)
      AND occurred_at >= v_start_ts
      AND occurred_at < v_end_ts
      AND payment_method IS NOT NULL
      AND (p_register_id IS NULL OR register_id = p_register_id)
      AND (p_shift_id IS NULL OR shift_id = p_shift_id)
      AND (v_method IS NULL OR payment_method = v_method)
    GROUP BY payment_method
  ) m;

  -- ── Deret harian (selalu lengkap, termasuk hari nol) ─────────────────────
  WITH days AS (
    SELECT generate_series(v_start, v_end, INTERVAL '1 day')::DATE AS day
  ), ledger_day AS (
    SELECT
      (occurred_at AT TIME ZONE 'Asia/Jakarta')::DATE AS day,
      COALESCE(SUM(CASE WHEN account = 'sales_revenue'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS net_sales,
      COALESCE(SUM(CASE WHEN account = 'sales_tax'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS tax,
      COALESCE(SUM(CASE WHEN account = 'payment_receipt'
        THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS gross,
      COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END) AS tx_count
    FROM public.financial_ledger_entries
    WHERE store_id = ANY (v_stores)
      AND occurred_at >= v_start_ts
      AND occurred_at < v_end_ts
      AND (p_register_id IS NULL OR register_id = p_register_id)
      AND (p_shift_id IS NULL OR shift_id = p_shift_id)
      AND (v_method IS NULL OR payment_method = v_method)
    GROUP BY 1
  ), expense_day AS (
    SELECT
      ((metadata ->> 'expense_date')::DATE) AS day,
      COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END), 0) AS expenses
    FROM public.financial_ledger_entries
    WHERE store_id = ANY (v_stores)
      AND source_type IN ('expense', 'expense_void')
      AND account = 'operating_expense'
      AND (
        p_register_id IS NULL
        OR (metadata ->> 'register_id')::UUID = p_register_id
      )
      AND (
        p_shift_id IS NULL
        OR (metadata ->> 'shift_id')::UUID = p_shift_id
      )
      AND ((metadata ->> 'expense_date')::DATE) BETWEEN v_start AND v_end
    GROUP BY 1
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'date', d.day,
    'net_sales', COALESCE(l.net_sales, 0),
    'tax', COALESCE(l.tax, 0),
    'gross', COALESCE(l.gross, 0),
    'expenses', COALESCE(e.expenses, 0),
    'operating_result', COALESCE(l.net_sales, 0) - COALESCE(e.expenses, 0),
    'transaction_count', COALESCE(l.tx_count, 0)
  ) ORDER BY d.day), '[]'::JSONB)
  INTO v_daily
  FROM days d
  LEFT JOIN ledger_day l ON l.day = d.day
  LEFT JOIN expense_day e ON e.day = d.day;

  -- ── Deret per jam (hanya bila rentang satu hari) ─────────────────────────
  -- Grafik "Tren Pendapatan" harian memakai deret ini supaya bentuk grafik
  -- dan angkanya berasal dari server, bukan dihitung ulang dari daftar
  -- transaksi di perangkat.
  IF v_days = 1 THEN
    WITH hours AS (
      SELECT generate_series(0, 23) AS hour
    ), ledger_hour AS (
      SELECT
        EXTRACT(HOUR FROM (occurred_at AT TIME ZONE 'Asia/Jakarta'))::INT AS hour,
        COALESCE(SUM(CASE WHEN account = 'sales_revenue'
          THEN CASE direction WHEN 'in' THEN amount ELSE -amount END END), 0) AS net_sales,
        COUNT(DISTINCT CASE WHEN source_type = 'sale' THEN source_id END) AS tx_count
      FROM public.financial_ledger_entries
      WHERE store_id = ANY (v_stores)
        AND occurred_at >= v_start_ts
        AND occurred_at < v_end_ts
        AND (p_register_id IS NULL OR register_id = p_register_id)
        AND (p_shift_id IS NULL OR shift_id = p_shift_id)
        AND (v_method IS NULL OR payment_method = v_method)
      GROUP BY 1
    )
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'hour', h.hour,
      'net_sales', COALESCE(l.net_sales, 0),
      'transaction_count', COALESCE(l.tx_count, 0)
    ) ORDER BY h.hour), '[]'::JSONB)
    INTO v_hourly
    FROM hours h
    LEFT JOIN ledger_hour l ON l.hour = h.hour;
  ELSE
    v_hourly := '[]'::JSONB;
  END IF;

  -- ── Daftar pengeluaran (untuk tabel laporan dan Excel) ───────────────────
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', d.id,
    'date', d.expense_date,
    'category_id', d.category_id,
    'category', COALESCE(c.name, 'Lain-lain'),
    'category_icon', c.icon,
    'description', d.description,
    'amount', d.amount,
    'store_id', d.store_id,
    'fund_source', d.fund_source,
    'fund_source_note', d.fund_source_note,
    'shift_id', d.shift_id,
    'register_id', d.register_id,
    'created_at', d.created_at
  ) ORDER BY d.expense_date, d.created_at), '[]'::JSONB)
  INTO v_expenses
  FROM public.daily_expenses d
  LEFT JOIN public.expense_categories c ON c.id = d.category_id
  WHERE d.store_id = ANY (v_stores)
    AND d.expense_date BETWEEN v_start AND v_end
    AND (p_register_id IS NULL OR d.register_id = p_register_id)
    AND (p_shift_id IS NULL OR d.shift_id = p_shift_id);

  -- ── Rekonsiliasi ledger vs tabel sumber ──────────────────────────────────
  v_checks := jsonb_build_array(
    jsonb_build_object(
      'name', 'net_sales',
      'ledger', v_net_sales,
      'source', v_src_net,
      'difference', v_net_sales - v_src_net,
      'matches', v_net_sales = v_src_net
    ),
    jsonb_build_object(
      'name', 'tax',
      'ledger', v_tax,
      'source', v_src_tax,
      'difference', v_tax - v_src_tax,
      'matches', v_tax = v_src_tax
    ),
    jsonb_build_object(
      'name', 'gross_receipts',
      'ledger', v_gross,
      'source', v_src_gross,
      'difference', v_gross - v_src_gross,
      'matches', v_gross = v_src_gross
    ),
    jsonb_build_object(
      'name', 'expenses',
      'ledger', v_expense_total,
      'source', v_src_expense,
      'difference', v_expense_total - v_src_expense,
      'matches', v_expense_total = v_src_expense
    ),
    jsonb_build_object(
      'name', 'product_bridge',
      'ledger', v_net_sales,
      'source', v_product_subtotal - v_discounts,
      'difference', v_net_sales - (v_product_subtotal - v_discounts),
      'matches', v_net_sales = (v_product_subtotal - v_discounts)
    )
  );

  v_totals := jsonb_build_object(
    'net_sales', v_net_sales,
    'discounts', v_discounts,
    'tax', v_tax,
    'gross_receipts', v_gross,
    'cash_receipts', v_cash,
    'non_cash_receipts', v_non_cash,
    'expenses', v_expense_total,
    'drawer_expenses', v_drawer_expenses,
    'non_drawer_expenses', v_non_drawer_expenses,
    'cash_remaining', v_cash - v_drawer_expenses,
    'operating_result', v_net_sales - v_expense_total,
    'transaction_count', v_tx_count,
    'average_ticket', CASE WHEN v_tx_count > 0
      THEN (v_net_sales / v_tx_count) ELSE 0 END,
    'voided_count', v_voided_count,
    'voided_amount', v_voided_amount,
    'product_subtotal', v_product_subtotal,
    'product_quantity', v_product_qty,
    'cash_ledger_net', v_cash_ledger_net,
    'opening_cash_total', v_opening
  );

  RETURN jsonb_build_object(
    'meta', jsonb_build_object(
      'start_date', v_start,
      'end_date', v_end,
      'timezone', 'Asia/Jakarta',
      'scope', lower(btrim(COALESCE(p_scope, 'store'))),
      'store_ids', to_jsonb(v_stores),
      'store_names', v_store_names,
      'register_id', p_register_id,
      'shift_id', p_shift_id,
      'payment_method', v_method,
      'payment_method_applies_to', 'sales',
      'expenses_included', v_expenses_included,
      'expenses_scope', v_expenses_scope,
      'days', v_days,
      'generated_at', timezone('utc'::text, now())
    ),
    'totals', v_totals,
    'payment_methods', v_methods,
    'daily', v_daily,
    'hourly', v_hourly,
    'products', v_products,
    'expenses', v_expenses,
    'reconciliation', jsonb_build_object(
      'balanced', NOT EXISTS (
        SELECT 1 FROM jsonb_array_elements(v_checks) c
        WHERE NOT COALESCE((c ->> 'matches')::BOOLEAN, FALSE)
      ),
      'checks', v_checks
    )
  );
END;
$$;


REVOKE ALL ON FUNCTION public.get_financial_report(
  DATE, DATE, TEXT, UUID, UUID, UUID, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_report(
  DATE, DATE, TEXT, UUID, UUID, UUID, TEXT
) TO authenticated;

-- ── 10. Rekap Kas harian (P4) ───────────────────────────────────────────────
-- Sisa kas tunai = penjualan tunai bersih - pengeluaran laci (tanpa modal
-- awal). Hasil operasional = penjualan bersih - semua pengeluaran. Keduanya
-- angka terpisah.
CREATE OR REPLACE FUNCTION public.get_financial_day_summary(
  p_date DATE,
  p_store_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_report JSONB;
  v_expenses JSONB;
  v_drawer BIGINT := 0;
  v_non_drawer BIGINT := 0;
  v_cash_receipts BIGINT := 0;
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Akses rekap kas ditolak' USING ERRCODE = '42501';
  END IF;
  IF p_date IS NULL THEN
    RAISE EXCEPTION 'Tanggal rekap wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_store_id IS NOT NULL AND p_store_id <> v_store THEN
    RAISE EXCEPTION 'Rekap kas hanya untuk cabang aktif'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.require_store_permission(v_store, 'reports.view');

  v_report := public.get_financial_report(
    p_date, p_date, 'store', v_store, NULL, NULL, NULL
  );

  SELECT
    COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END) FILTER (
      WHERE metadata ->> 'fund_source' = 'drawer'
    ), 0),
    COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END) FILTER (
      WHERE COALESCE(metadata ->> 'fund_source', 'non_drawer') <> 'drawer'
    ), 0)
  INTO v_drawer, v_non_drawer
  FROM public.financial_ledger_entries
  WHERE store_id = v_store
    AND source_type IN ('expense', 'expense_void')
    AND account = 'operating_expense'
    AND ((metadata ->> 'expense_date')::DATE) = p_date;

  v_cash_receipts := COALESCE((v_report -> 'totals' ->> 'cash_receipts')::BIGINT, 0);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', d.id,
    'expense_date', d.expense_date,
    'category_id', d.category_id,
    'category_name', COALESCE(c.name, 'Lain-lain'),
    'category_icon', c.icon,
    'amount', d.amount,
    'description', d.description,
    'fund_source', d.fund_source,
    'fund_source_note', d.fund_source_note,
    'shift_id', d.shift_id,
    'created_at', d.created_at
  ) ORDER BY d.created_at DESC), '[]'::JSONB)
  INTO v_expenses
  FROM public.daily_expenses d
  LEFT JOIN public.expense_categories c ON c.id = d.category_id
  WHERE d.store_id = v_store AND d.expense_date = p_date;

  RETURN jsonb_build_object(
    'date', p_date,
    'totals', (v_report -> 'totals') || jsonb_build_object(
      'drawer_expenses', v_drawer,
      'non_drawer_expenses', v_non_drawer,
      'cash_remaining', v_cash_receipts - v_drawer
    ),
    'reconciliation', v_report -> 'reconciliation',
    'expenses', v_expenses
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_financial_day_summary(DATE, UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_day_summary(DATE, UUID)
  TO authenticated;
