-- ============================================================================
-- PHASE 2 / SPRINT 7 — P2-09 & P2-10: SESI SHIFT KASIR, REKONSILIASI,
-- HUBUNGAN TRANSAKSI–SHIFT, DAN PENJAGAAN VOID SETELAH TUTUP.
--
-- Additive & idempotent. Satu shift aktif per toko (constraint di DB).
-- Kas fisik hanya menghitung pembayaran tunai; EDC/Transfer dipisah.
-- ============================================================================

-- ── 1. Kebijakan shift per toko ───────────────────────────────────────────
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS require_open_shift BOOLEAN NOT NULL DEFAULT FALSE;

COMMENT ON COLUMN public.stores.require_open_shift IS
  'Bila TRUE, transaksi POS ditolak sampai shift kasir dibuka. Default FALSE agar perilaku Phase 1 tidak berubah otomatis.';

-- ── 2. Tabel shift ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.cash_shifts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  shift_number TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open',
  opening_cash INTEGER NOT NULL DEFAULT 0 CHECK (opening_cash >= 0),
  expected_cash INTEGER,
  closing_cash INTEGER,
  cash_difference INTEGER,
  cash_sales INTEGER NOT NULL DEFAULT 0,
  non_cash_sales INTEGER NOT NULL DEFAULT 0,
  voided_cash_total INTEGER NOT NULL DEFAULT 0,
  cash_in_total INTEGER NOT NULL DEFAULT 0,
  cash_out_total INTEGER NOT NULL DEFAULT 0,
  transaction_count INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  closing_notes TEXT,
  difference_reason TEXT,
  opened_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  closed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  opened_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  closed_at TIMESTAMPTZ,
  open_idempotency_key TEXT,
  close_idempotency_key TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_status_check'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts ADD CONSTRAINT cash_shifts_status_check
      CHECK (status IN ('open', 'closed'));
  END IF;
END
$$;

-- Kunci tunggal: satu shift aktif per toko (tolak pembukaan ganda konkuren).
CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shifts_one_open_per_store
  ON public.cash_shifts (store_id) WHERE status = 'open';

CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shifts_open_idempotency
  ON public.cash_shifts (store_id, open_idempotency_key)
  WHERE open_idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_cash_shifts_store_opened
  ON public.cash_shifts (store_id, opened_at DESC);

CREATE TABLE IF NOT EXISTS public.cash_shift_movements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  shift_id UUID NOT NULL REFERENCES public.cash_shifts(id) ON DELETE CASCADE,
  movement_type TEXT NOT NULL,
  amount INTEGER NOT NULL CHECK (amount > 0),
  reason TEXT NOT NULL,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shift_movements_type_check'
      AND conrelid = 'public.cash_shift_movements'::regclass
  ) THEN
    ALTER TABLE public.cash_shift_movements ADD CONSTRAINT cash_shift_movements_type_check
      CHECK (movement_type IN ('cash_in', 'cash_out'));
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_cash_shift_movements_shift
  ON public.cash_shift_movements (shift_id, created_at);

-- ── 3. Hubungkan transaksi ke shift ───────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_shift_id_fkey'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions ADD CONSTRAINT transactions_shift_id_fkey
      FOREIGN KEY (shift_id) REFERENCES public.cash_shifts(id) ON DELETE SET NULL;
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_transactions_store_shift
  ON public.transactions (store_id, shift_id);

-- ── 4. resolve_active_shift: implementasi nyata (menggantikan stub) ───────
CREATE OR REPLACE FUNCTION public.resolve_active_shift(p_store_id UUID)
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_shift UUID;
  v_required BOOLEAN := FALSE;
BEGIN
  IF p_store_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT COALESCE(require_open_shift, FALSE) INTO v_required
  FROM public.stores WHERE id = p_store_id;

  SELECT id INTO v_shift
  FROM public.cash_shifts
  WHERE store_id = p_store_id AND status = 'open'
  LIMIT 1;

  IF v_shift IS NULL AND COALESCE(v_required, FALSE) THEN
    RAISE EXCEPTION 'Shift kasir belum dibuka. Buka shift terlebih dahulu sebelum bertransaksi.';
  END IF;

  RETURN v_shift;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_active_shift(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_active_shift(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_active_cash_shift()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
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
  WHERE store_id = v_store AND status = 'open'
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'id', v_row.id,
    'shift_number', v_row.shift_number,
    'opened_at', v_row.opened_at,
    'opening_cash', v_row.opening_cash,
    'opened_by', v_row.opened_by,
    'status', v_row.status
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_active_cash_shift() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_active_cash_shift() TO authenticated;

-- ── 5. RPC buka shift ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.open_cash_shift(
  p_opening_cash INTEGER DEFAULT 0,
  p_notes TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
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

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext('shift-open:' || v_store::text || ':' || p_idempotency_key));

    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store AND scope = 'open_cash_shift'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  -- Lock seluruh shift toko: mencegah dua perangkat membuka bersamaan.
  PERFORM pg_advisory_xact_lock(hashtext('shift-store:' || v_store::text));

  SELECT id INTO v_existing
  FROM public.cash_shifts
  WHERE store_id = v_store AND status = 'open'
  LIMIT 1;

  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Sudah ada shift aktif (%). Tutup shift tersebut sebelum membuka shift baru.',
      v_existing;
  END IF;

  v_number := 'SH-' || to_char(NOW(), 'YYYYMMDD') || '-' ||
              upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));

  INSERT INTO public.cash_shifts (
    store_id, shift_number, status, opening_cash, notes, opened_by, open_idempotency_key
  )
  VALUES (
    v_store, v_number, 'open', p_opening_cash,
    NULLIF(btrim(COALESCE(p_notes, '')), ''), auth.uid(), p_idempotency_key
  )
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'shift.opened', 'cash_shift', v_id,
          jsonb_build_object('opening_cash', p_opening_cash));

  v_cached := jsonb_build_object(
    'id', v_id,
    'shift_number', v_number,
    'status', 'open',
    'opening_cash', p_opening_cash,
    'opened_at', NOW()
  );

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (store_id, scope, idempotency_key, response)
    VALUES (v_store, 'open_cash_shift', p_idempotency_key, v_cached)
    ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;

  RETURN v_cached;
END;
$$;

REVOKE ALL ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT) TO authenticated;

-- ── 6. RPC kas masuk/keluar ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.record_cash_movement(
  p_shift_id UUID,
  p_type TEXT,
  p_amount INTEGER,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_shift public.cash_shifts%ROWTYPE;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
  v_id UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.cash_movement');

  IF p_type NOT IN ('cash_in', 'cash_out') THEN
    RAISE EXCEPTION 'Jenis kas tidak valid: %', COALESCE(p_type, '(kosong)');
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'Nominal kas harus lebih dari 0';
  END IF;
  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan kas masuk/keluar wajib diisi';
  END IF;

  SELECT * INTO v_shift
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada toko ini';
  END IF;
  IF v_shift.status <> 'open' THEN
    RAISE EXCEPTION 'Shift sudah ditutup';
  END IF;
  IF v_shift.opened_by <> auth.uid()
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: hanya pemilik shift atau manajer yang dapat mencatat kas shift ini'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.cash_shift_movements (
    store_id, shift_id, movement_type, amount, reason, created_by
  )
  VALUES (v_store, p_shift_id, p_type, p_amount, v_reason, auth.uid())
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('id', v_id, 'type', p_type, 'amount', p_amount);
END;
$$;

REVOKE ALL ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT) TO authenticated;

-- ── 7. Ringkasan shift (dipakai UI sebelum/sesudah tutup) ─────────────────
CREATE OR REPLACE FUNCTION public.get_cash_shift_summary(p_shift_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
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
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  SELECT * INTO v_shift
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada toko ini';
  END IF;

  -- Kasir boleh melihat ringkasan shift miliknya sendiri (dibutuhkan untuk
  -- menutup shift); laporan seluruh shift butuh reports.view.
  IF v_shift.opened_by IS DISTINCT FROM auth.uid()
     AND NOT public.has_store_permission(v_store, 'reports.view')
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: izin reports.view diperlukan'
      USING ERRCODE = '42501';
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

  RETURN jsonb_build_object(
    'id', v_shift.id,
    'shift_number', v_shift.shift_number,
    'status', v_shift.status,
    'opened_at', v_shift.opened_at,
    'closed_at', v_shift.closed_at,
    'opening_cash', v_shift.opening_cash,
    'cash_sales', v_cash,
    'non_cash_sales', v_non_cash,
    'voided_cash_total', v_voided,
    'cash_in_total', v_cash_in,
    'cash_out_total', v_cash_out,
    'transaction_count', v_count,
    'expected_cash', v_expected,
    'closing_cash', v_shift.closing_cash,
    'cash_difference', v_shift.cash_difference
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_cash_shift_summary(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_cash_shift_summary(UUID) TO authenticated;

-- ── 8. RPC tutup shift (atomik, idempotent) ───────────────────────────────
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
SET search_path = public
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
  v_difference INTEGER;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_difference_reason, '')), '');
  v_cached JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'shift.close');

  IF p_closing_cash IS NULL OR p_closing_cash < 0 THEN
    RAISE EXCEPTION 'Kas fisik tidak boleh negatif';
  END IF;

  IF p_idempotency_key IS NOT NULL THEN
    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store AND scope = 'close_cash_shift'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  SELECT * INTO v_shift
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Shift tidak ditemukan pada toko ini';
  END IF;

  IF v_shift.status = 'closed' THEN
    IF p_idempotency_key IS NOT NULL
       AND v_shift.close_idempotency_key = p_idempotency_key THEN
      RETURN jsonb_build_object(
        'id', v_shift.id,
        'status', 'closed',
        'expected_cash', v_shift.expected_cash,
        'closing_cash', v_shift.closing_cash,
        'cash_difference', v_shift.cash_difference,
        'closed_at', v_shift.closed_at
      );
    END IF;
    RAISE EXCEPTION 'Shift sudah ditutup pada %', v_shift.closed_at;
  END IF;

  IF v_shift.opened_by <> auth.uid()
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: hanya pemilik shift atau manajer yang dapat menutup shift ini'
      USING ERRCODE = '42501';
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

  -- Kas fisik = kas awal + penjualan tunai + kas masuk - kas keluar.
  -- EDC/Transfer TIDAK pernah dihitung sebagai uang fisik.
  v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out;
  v_difference := p_closing_cash - v_expected;

  IF v_difference <> 0 AND v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan selisih kas wajib diisi (selisih %)', v_difference;
  END IF;

  UPDATE public.cash_shifts
  SET status = 'closed',
      closed_by = auth.uid(),
      closed_at = NOW(),
      cash_sales = v_cash,
      non_cash_sales = v_non_cash,
      voided_cash_total = v_voided,
      cash_in_total = v_cash_in,
      cash_out_total = v_cash_out,
      transaction_count = v_count,
      expected_cash = v_expected,
      closing_cash = p_closing_cash,
      cash_difference = v_difference,
      difference_reason = v_reason,
      closing_notes = NULLIF(btrim(COALESCE(p_closing_notes, '')), ''),
      close_idempotency_key = p_idempotency_key
  WHERE id = p_shift_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'shift.closed', 'cash_shift', p_shift_id,
          jsonb_build_object(
            'expected_cash', v_expected,
            'closing_cash', p_closing_cash,
            'difference', v_difference
          ));

  v_cached := jsonb_build_object(
    'id', p_shift_id,
    'status', 'closed',
    'opening_cash', v_shift.opening_cash,
    'cash_sales', v_cash,
    'non_cash_sales', v_non_cash,
    'voided_cash_total', v_voided,
    'cash_in_total', v_cash_in,
    'cash_out_total', v_cash_out,
    'transaction_count', v_count,
    'expected_cash', v_expected,
    'closing_cash', p_closing_cash,
    'cash_difference', v_difference,
    'closed_at', NOW()
  );

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (store_id, scope, idempotency_key, response)
    VALUES (v_store, 'close_cash_shift', p_idempotency_key, v_cached)
    ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;

  RETURN v_cached;
END;
$$;

REVOKE ALL ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT) TO authenticated;

-- ── 9. Void setelah shift ditutup: hanya shift.manage ────────────────────
CREATE OR REPLACE FUNCTION public.guard_void_after_shift_close()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_shift_status TEXT;
BEGIN
  IF NEW.status = 'voided' AND COALESCE(OLD.status, '') <> 'voided' THEN
    IF NEW.shift_id IS NOT NULL THEN
      SELECT status INTO v_shift_status
      FROM public.cash_shifts WHERE id = NEW.shift_id;

      IF v_shift_status = 'closed'
         AND NOT public.has_store_permission(NEW.store_id, 'shift.manage') THEN
        RAISE EXCEPTION
          'Transaksi milik shift yang sudah ditutup. Void hanya dapat dilakukan manajer/pemilik.'
          USING ERRCODE = '42501';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_void_after_shift_close ON public.transactions;
CREATE TRIGGER trg_guard_void_after_shift_close
  BEFORE UPDATE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.guard_void_after_shift_close();

-- ── 10. RLS ───────────────────────────────────────────────────────────────
ALTER TABLE public.cash_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_shift_movements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store can view cash shifts" ON public.cash_shifts;
CREATE POLICY "Store can view cash shifts"
  ON public.cash_shifts FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      public.has_store_permission(store_id, 'shift.open')
      OR public.has_store_permission(store_id, 'reports.view')
      OR opened_by = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Store can view cash shift movements" ON public.cash_shift_movements;
CREATE POLICY "Store can view cash shift movements"
  ON public.cash_shift_movements FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      public.has_store_permission(store_id, 'shift.open')
      OR public.has_store_permission(store_id, 'reports.view')
    )
  );

REVOKE INSERT, UPDATE, DELETE ON public.cash_shifts FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.cash_shift_movements FROM authenticated, anon;
GRANT SELECT ON public.cash_shifts TO authenticated;
GRANT SELECT ON public.cash_shift_movements TO authenticated;

COMMENT ON FUNCTION public.open_cash_shift IS
  'Buka shift: izin shift.open, satu shift aktif per toko (unique index), idempotent per kunci.';
COMMENT ON FUNCTION public.close_cash_shift IS
  'Tutup shift: expected = kas awal + tunai + kas masuk - kas keluar; EDC/transfer dipisah; idempotent per kunci.';
