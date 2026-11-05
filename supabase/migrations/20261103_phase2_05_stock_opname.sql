-- ============================================================================
-- PHASE 2 / SPRINT 6 — P2-06/07/08: STOK OPNAME PROFESIONAL
--
-- Evolusi (bukan penulisan ulang) modul stock_opname existing:
--   draft -> counting -> review -> (recount) -> awaiting_approval -> posted
--                                               -> cancelled
--
-- INTI PERBAIKAN (bug B09): posting TIDAK lagi menimpa
-- `current_stock = physical_count`. Posting menambahkan DELTA variance:
--   variance = physical_count - expected_at_count
--   stok akhir = stok terkini + variance
-- sehingga penjualan yang terjadi setelah hitung tidak hilang.
-- ============================================================================

-- ── 1. Evolusi status & kolom sesi ────────────────────────────────────────
ALTER TABLE public.stock_opname_sessions
  DROP CONSTRAINT IF EXISTS stock_opname_sessions_status_check;

ALTER TABLE public.stock_opname_sessions
  ADD CONSTRAINT stock_opname_sessions_status_check
  CHECK (status IN (
    'draft', 'counting', 'in_progress', 'review', 'recount',
    'awaiting_approval', 'posted', 'completed', 'cancelled'
  ));

ALTER TABLE public.stock_opname_sessions
  ADD COLUMN IF NOT EXISTS reference_number TEXT,
  ADD COLUMN IF NOT EXISTS scope_category TEXT,
  ADD COLUMN IF NOT EXISTS approved_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT,
  ADD COLUMN IF NOT EXISTS posted_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS posted_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cancel_reason TEXT,
  ADD COLUMN IF NOT EXISTS requires_recount BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS recount_reason TEXT,
  ADD COLUMN IF NOT EXISTS recount_requested_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS variance_surplus INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS variance_deficit INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS variance_value INTEGER NOT NULL DEFAULT 0;

CREATE UNIQUE INDEX IF NOT EXISTS idx_stock_opname_sessions_store_reference
  ON public.stock_opname_sessions (store_id, btrim(reference_number))
  WHERE reference_number IS NOT NULL AND btrim(reference_number) <> '';

-- ── 2. Evolusi kolom item ────────────────────────────────────────────────
ALTER TABLE public.stock_opname_items
  ADD COLUMN IF NOT EXISTS expected_at_count INTEGER,
  ADD COLUMN IF NOT EXISTS expected_sequence BIGINT,
  ADD COLUMN IF NOT EXISTS variance INTEGER,
  ADD COLUMN IF NOT EXISTS variance_reason TEXT,
  ADD COLUMN IF NOT EXISTS count_version INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS first_physical_count INTEGER,
  ADD COLUMN IF NOT EXISTS recount_physical_count INTEGER,
  ADD COLUMN IF NOT EXISTS variance_value INTEGER;

CREATE UNIQUE INDEX IF NOT EXISTS idx_stock_opname_items_session_product
  ON public.stock_opname_items (session_id, product_id);

CREATE INDEX IF NOT EXISTS idx_stock_opname_items_uncounted
  ON public.stock_opname_items (session_id)
  WHERE physical_count IS NULL;

-- ── 3. RPC: buat sesi (draft, tanpa efek stok) ───────────────────────────
CREATE OR REPLACE FUNCTION public.create_stock_opname_session(
  p_notes TEXT DEFAULT NULL,
  p_reference_number TEXT DEFAULT NULL,
  p_scope_category TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_reference TEXT := NULLIF(btrim(COALESCE(p_reference_number, '')), '');
  v_scope TEXT := NULLIF(btrim(COALESCE(p_scope_category, '')), '');
  v_id UUID;
  v_overlap UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.count');

  IF v_reference IS NULL THEN
    v_reference := 'SO-' || to_char(NOW(), 'YYYYMMDD') || '-' ||
                   upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));
  END IF;

  -- Satu sesi aktif per scope; overlap tanpa kebijakan eksplisit ditolak.
  SELECT s.id INTO v_overlap
  FROM public.stock_opname_sessions s
  WHERE s.store_id = v_store
    AND s.status IN ('draft', 'counting', 'in_progress', 'review', 'recount', 'awaiting_approval')
    AND COALESCE(s.scope_category, '') = COALESCE(v_scope, '')
    AND s.session_date = CURRENT_DATE
  LIMIT 1;

  IF v_overlap IS NOT NULL THEN
    RAISE EXCEPTION 'Sudah ada sesi stok opname aktif untuk scope ini (%). Selesaikan atau batalkan sesi tersebut lebih dulu.',
      v_overlap;
  END IF;

  INSERT INTO public.stock_opname_sessions (
    store_id, notes, reference_number, scope_category, status, created_by
  )
  VALUES (v_store, NULLIF(btrim(COALESCE(p_notes, '')), ''), v_reference, v_scope, 'draft', auth.uid())
  RETURNING id INTO v_id;

  RETURN jsonb_build_object(
    'id', v_id,
    'reference_number', v_reference,
    'status', 'draft',
    'scope_category', v_scope
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_stock_opname_session(TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_stock_opname_session(TEXT, TEXT, TEXT) TO authenticated;

-- ── 4. RPC: mulai menghitung (snapshot + expected saat snapshot) ────────
CREATE OR REPLACE FUNCTION public.start_stock_opname_session(p_session_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_seq BIGINT;
  v_items INTEGER;
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.count');

  SELECT * INTO v_session
  FROM public.stock_opname_sessions
  WHERE id = p_session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status NOT IN ('draft') THEN
    RAISE EXCEPTION 'Sesi sudah dimulai (status: %)', v_session.status;
  END IF;

  SELECT COALESCE(MAX(sequence), 0) INTO v_seq
  FROM public.stock_movements WHERE store_id = v_store;

  INSERT INTO public.stock_opname_items (
    session_id, product_id, product_name, system_stock, expected_at_count, expected_sequence
  )
  SELECT
    p_session_id, p.id, p.name, p.current_stock, p.current_stock, v_seq
  FROM public.products p
  WHERE p.store_id = v_store
    AND p.track_stock
    AND NOT COALESCE(p.is_service, FALSE)
    AND COALESCE(p.is_active, TRUE)
    AND (
      v_session.scope_category IS NULL
      OR lower(btrim(p.category)) = lower(btrim(v_session.scope_category))
    )
  ORDER BY p.name
  ON CONFLICT (session_id, product_id) DO NOTHING;

  GET DIAGNOSTICS v_items = ROW_COUNT;

  UPDATE public.stock_opname_sessions
  SET status = 'counting',
      started_at = COALESCE(started_at, NOW())
  WHERE id = p_session_id;

  RETURN jsonb_build_object(
    'session_id', p_session_id,
    'status', 'counting',
    'item_count', v_items,
    'cutoff_sequence', v_seq
  );
END;
$$;

REVOKE ALL ON FUNCTION public.start_stock_opname_session(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_stock_opname_session(UUID) TO authenticated;

-- ── 5. RPC: catat hitungan dengan optimistic concurrency ────────────────
CREATE OR REPLACE FUNCTION public.record_opname_count(
  p_session_id UUID,
  p_item_id UUID,
  p_physical_count INTEGER,
  p_expected_version INTEGER DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_variance_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_item public.stock_opname_items%ROWTYPE;
  v_product public.products%ROWTYPE;
  v_seq BIGINT;
  v_expected INTEGER;
  v_variance INTEGER;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_variance_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.count');

  IF p_physical_count IS NULL OR p_physical_count < 0 THEN
    RAISE EXCEPTION 'Jumlah fisik harus 0 atau lebih (null berarti belum dihitung)';
  END IF;

  SELECT * INTO v_session
  FROM public.stock_opname_sessions
  WHERE id = p_session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status NOT IN ('counting', 'in_progress', 'recount') THEN
    RAISE EXCEPTION 'Sesi berstatus % tidak menerima hitungan', v_session.status;
  END IF;

  SELECT * INTO v_item
  FROM public.stock_opname_items
  WHERE id = p_item_id AND session_id = p_session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Item opname tidak ditemukan pada sesi ini';
  END IF;

  IF p_expected_version IS NOT NULL AND p_expected_version <> v_item.count_version THEN
    RAISE EXCEPTION
      'Data item sudah berubah (versi % -> %). Muat ulang sebelum menyimpan.',
      p_expected_version, v_item.count_version
      USING ERRCODE = '40001';
  END IF;

  SELECT * INTO v_product
  FROM public.products
  WHERE id = v_item.product_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Produk sudah tidak tersedia pada toko ini';
  END IF;

  SELECT COALESCE(MAX(sequence), 0) INTO v_seq
  FROM public.stock_movements WHERE store_id = v_store;

  v_expected := v_product.current_stock;
  v_variance := p_physical_count - v_expected;

  IF v_variance <> 0 AND v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan selisih wajib diisi bila hitungan fisik berbeda dari sistem (selisih %)',
      v_variance;
  END IF;

  UPDATE public.stock_opname_items
  SET physical_count = p_physical_count,
      expected_at_count = v_expected,
      expected_sequence = v_seq,
      variance = v_variance,
      variance_value = v_variance * COALESCE(v_product.purchase_price, v_product.price, 0),
      variance_reason = COALESCE(v_reason, variance_reason),
      notes = COALESCE(NULLIF(btrim(COALESCE(p_notes, '')), ''), notes),
      first_physical_count = COALESCE(first_physical_count, p_physical_count),
      recount_physical_count = CASE
        WHEN v_session.status = 'recount' THEN p_physical_count
        ELSE recount_physical_count
      END,
      counted_at = NOW(),
      counted_by = auth.uid(),
      count_version = count_version + 1
  WHERE id = p_item_id
  RETURNING * INTO v_item;

  RETURN jsonb_build_object(
    'item_id', v_item.id,
    'physical_count', v_item.physical_count,
    'expected_at_count', v_item.expected_at_count,
    'variance', v_item.variance,
    'variance_value', v_item.variance_value,
    'count_version', v_item.count_version,
    'counted_at', v_item.counted_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.record_opname_count(UUID, UUID, INTEGER, INTEGER, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_opname_count(UUID, UUID, INTEGER, INTEGER, TEXT, TEXT) TO authenticated;

-- ── 6. RPC: ajukan approval ─────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.submit_opname_for_approval(
  p_session_id UUID,
  p_allow_uncounted BOOLEAN DEFAULT FALSE,
  p_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_uncounted INTEGER;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.review');

  SELECT * INTO v_session
  FROM public.stock_opname_sessions
  WHERE id = p_session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status NOT IN ('counting', 'in_progress', 'recount') THEN
    RAISE EXCEPTION 'Sesi berstatus % tidak dapat diajukan', v_session.status;
  END IF;

  SELECT count(*)::INTEGER INTO v_uncounted
  FROM public.stock_opname_items
  WHERE session_id = p_session_id AND physical_count IS NULL;

  IF v_uncounted > 0 THEN
    IF NOT COALESCE(p_allow_uncounted, FALSE) THEN
      RAISE EXCEPTION 'Masih ada % item belum dihitung. Hitung semua item sebelum mengajukan.',
        v_uncounted;
    END IF;

    PERFORM public.require_store_permission(v_store, 'opname.exception');

    IF v_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan pengecualian item belum dihitung wajib diisi';
    END IF;
  END IF;

  UPDATE public.stock_opname_sessions
  SET status = 'awaiting_approval',
      rejection_reason = NULL,
      notes = CASE
        WHEN v_uncounted > 0 THEN concat_ws(' | ', notes, 'Pengecualian: ' || v_reason)
        ELSE notes
      END
  WHERE id = p_session_id;

  RETURN jsonb_build_object(
    'session_id', p_session_id,
    'status', 'awaiting_approval',
    'uncounted_items', v_uncounted
  );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_opname_for_approval(UUID, BOOLEAN, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_opname_for_approval(UUID, BOOLEAN, TEXT) TO authenticated;

-- ── 7. RPC: recount, approve, reject, cancel ────────────────────────────
CREATE OR REPLACE FUNCTION public.request_opname_recount(
  p_session_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.review');

  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan hitung ulang wajib diisi';
  END IF;

  SELECT * INTO v_session
  FROM public.stock_opname_sessions WHERE id = p_session_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status NOT IN ('counting', 'in_progress', 'review', 'awaiting_approval') THEN
    RAISE EXCEPTION 'Sesi berstatus % tidak dapat meminta hitung ulang', v_session.status;
  END IF;

  UPDATE public.stock_opname_sessions
  SET status = 'recount',
      requires_recount = TRUE,
      recount_reason = v_reason,
      recount_requested_at = NOW()
  WHERE id = p_session_id;

  RETURN jsonb_build_object('session_id', p_session_id, 'status', 'recount');
END;
$$;

CREATE OR REPLACE FUNCTION public.approve_opname(p_session_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.approve');

  SELECT * INTO v_session
  FROM public.stock_opname_sessions WHERE id = p_session_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status <> 'awaiting_approval' THEN
    RAISE EXCEPTION 'Sesi berstatus % tidak menunggu persetujuan', v_session.status;
  END IF;

  UPDATE public.stock_opname_sessions
  SET approved_by = auth.uid(), approved_at = NOW(), rejection_reason = NULL
  WHERE id = p_session_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id)
  VALUES (v_store, auth.uid(), 'opname.approved', 'stock_opname_session', p_session_id);

  RETURN jsonb_build_object('session_id', p_session_id, 'approved_at', NOW());
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_opname(
  p_session_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.approve');

  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan penolakan wajib diisi';
  END IF;

  SELECT * INTO v_session
  FROM public.stock_opname_sessions WHERE id = p_session_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status <> 'awaiting_approval' THEN
    RAISE EXCEPTION 'Sesi berstatus % tidak menunggu persetujuan', v_session.status;
  END IF;

  UPDATE public.stock_opname_sessions
  SET status = 'recount', rejection_reason = v_reason, requires_recount = TRUE,
      recount_reason = v_reason, recount_requested_at = NOW()
  WHERE id = p_session_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'opname.rejected', 'stock_opname_session', p_session_id,
          jsonb_build_object('reason', v_reason));

  RETURN jsonb_build_object('session_id', p_session_id, 'status', 'recount');
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_stock_opname_session(
  p_session_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.review');

  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan pembatalan sesi wajib diisi';
  END IF;

  SELECT * INTO v_session
  FROM public.stock_opname_sessions WHERE id = p_session_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status IN ('posted', 'completed') THEN
    RAISE EXCEPTION 'Sesi yang sudah diposting tidak dapat dibatalkan; buat koreksi baru';
  END IF;
  IF v_session.status = 'cancelled' THEN
    RAISE EXCEPTION 'Sesi sudah dibatalkan';
  END IF;

  UPDATE public.stock_opname_sessions
  SET status = 'cancelled', cancelled_at = NOW(), cancel_reason = v_reason
  WHERE id = p_session_id;

  RETURN jsonb_build_object('session_id', p_session_id, 'status', 'cancelled');
END;
$$;

REVOKE ALL ON FUNCTION public.request_opname_recount(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_opname(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_opname(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_stock_opname_session(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_opname_recount(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_opname(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_opname(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_stock_opname_session(UUID, TEXT) TO authenticated;

-- ── 8. RPC: posting delta (inti perbaikan B09) ──────────────────────────
CREATE OR REPLACE FUNCTION public.post_stock_opname(
  p_session_id UUID,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_cached JSONB;
  v_item RECORD;
  v_surplus INTEGER := 0;
  v_deficit INTEGER := 0;
  v_value INTEGER := 0;
  v_adjusted INTEGER := 0;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.post');

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext('opname-post:' || v_store::text || ':' || p_idempotency_key));

    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store AND scope = 'post_stock_opname'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  SELECT * INTO v_session
  FROM public.stock_opname_sessions
  WHERE id = p_session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status IN ('posted', 'completed') THEN
    RAISE EXCEPTION 'Sesi sudah diposting';
  END IF;
  IF v_session.status = 'cancelled' THEN
    RAISE EXCEPTION 'Sesi dibatalkan dan tidak dapat diposting';
  END IF;

  -- Sesi boleh langsung diposting bila operator punya izin approve
  -- (owner toko tunggal); selain itu wajib melewati approval.
  IF v_session.status <> 'awaiting_approval' THEN
    PERFORM public.require_store_permission(v_store, 'opname.approve');

    UPDATE public.stock_opname_sessions
    SET approved_by = COALESCE(approved_by, auth.uid()),
        approved_at = COALESCE(approved_at, NOW())
    WHERE id = p_session_id;
  ELSIF v_session.approved_at IS NULL THEN
    RAISE EXCEPTION 'Sesi belum disetujui approver';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.stock_opname_items
    WHERE session_id = p_session_id AND physical_count IS NULL
  ) THEN
    RAISE EXCEPTION 'Masih ada item belum dihitung pada sesi ini; posting diblokir';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('opname:' || p_session_id::text));

  FOR v_item IN
    SELECT id, product_id, physical_count, expected_at_count, count_version
    FROM public.stock_opname_items
    WHERE session_id = p_session_id
      AND physical_count IS NOT NULL
    ORDER BY id
  LOOP
    DECLARE
      v_product public.products%ROWTYPE;
      v_expected INTEGER;
      v_delta INTEGER;
      v_seq BIGINT;
    BEGIN
      SELECT * INTO v_product
      FROM public.products
      WHERE id = v_item.product_id AND store_id = v_store
      FOR UPDATE;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Produk % sudah tidak tersedia; batalkan item sebelum posting', v_item.product_id;
      END IF;

      -- Expected diambil dari ledger saat hitung; bila belum ada (sesi lama),
      -- pakai saldo terkini sehingga delta = 0 untuk item legacy tanpa hitung ulang.
      v_expected := COALESCE(v_item.expected_at_count, v_product.current_stock);
      v_delta := v_item.physical_count - v_expected;

      SELECT COALESCE(MAX(sequence), 0) INTO v_seq
      FROM public.stock_movements WHERE store_id = v_store;

      UPDATE public.stock_opname_items
      SET expected_at_count = v_expected,
          expected_sequence = COALESCE(expected_sequence, v_seq),
          variance = v_delta,
          variance_value = v_delta * COALESCE(v_product.purchase_price, v_product.price, 0)
      WHERE id = v_item.id;

      IF v_delta <> 0 THEN
        PERFORM public.apply_stock_movement(
          v_store,
          v_item.product_id,
          'opname_adjustment',
          v_delta,
          'stock_opname',
          p_session_id,
          v_item.id,
          'opname:' || v_item.id::text,
          'Penyesuaian stok opname (variance ' || v_delta || ')',
          auth.uid()
        );
        v_adjusted := v_adjusted + 1;
      END IF;

      IF v_delta > 0 THEN
        v_surplus := v_surplus + v_delta;
      ELSE
        v_deficit := v_deficit + abs(v_delta);
      END IF;

      v_value := v_value + (v_delta * COALESCE(v_product.purchase_price, v_product.price, 0));
    END;
  END LOOP;

  UPDATE public.stock_opname_sessions
  SET status = 'posted',
      completed_at = COALESCE(completed_at, NOW()),
      posted_at = NOW(),
      posted_by = auth.uid(),
      variance_surplus = v_surplus,
      variance_deficit = v_deficit,
      variance_value = v_value
  WHERE id = p_session_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'opname.posted', 'stock_opname_session', p_session_id,
          jsonb_build_object('surplus', v_surplus, 'deficit', v_deficit, 'adjusted', v_adjusted));

  v_result := jsonb_build_object(
    'session_id', p_session_id,
    'status', 'posted',
    'adjusted_items', v_adjusted,
    'variance_surplus', v_surplus,
    'variance_deficit', v_deficit,
    'variance_value', v_value
  );

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (store_id, scope, idempotency_key, response)
    VALUES (v_store, 'post_stock_opname', p_idempotency_key, v_result)
    ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.post_stock_opname(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_stock_opname(UUID, TEXT) TO authenticated;

-- ── 9. Compatibility layer: finalize_stock_opname (klien Phase 1) ────────
-- Klien lama menulis `physical_count` langsung tanpa `expected_at_count`.
-- Perilaku yang aman: sesuaikan saldo ke hitungan fisik PADA SAAT POSTING
-- (delta terhadap saldo terkini), bukan menimpa absolut dengan angka lama.
-- Penjualan yang terjadi sebelum posting tetap tercermin di saldo terkini,
-- dan setiap penyesuaian tetap tercatat di ledger.
CREATE OR REPLACE FUNCTION public.finalize_stock_opname(p_session_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_session public.stock_opname_sessions%ROWTYPE;
  v_item RECORD;
  v_product public.products%ROWTYPE;
  v_delta INTEGER;
  v_adjusted INTEGER := 0;
  v_surplus INTEGER := 0;
  v_deficit INTEGER := 0;
BEGIN
  PERFORM public.require_store_permission(v_store, 'opname.post');

  SELECT * INTO v_session
  FROM public.stock_opname_sessions
  WHERE id = p_session_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sesi stok opname tidak ditemukan';
  END IF;
  IF v_session.store_id <> v_store THEN
    RAISE EXCEPTION 'Sesi bukan milik toko ini';
  END IF;
  IF v_session.status IN ('posted', 'completed') THEN
    RAISE EXCEPTION 'Sesi sudah diposting';
  END IF;
  IF v_session.status = 'cancelled' THEN
    RAISE EXCEPTION 'Sesi dibatalkan dan tidak dapat diposting';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('opname:' || p_session_id::text));

  FOR v_item IN
    SELECT id, product_id, physical_count
    FROM public.stock_opname_items
    WHERE session_id = p_session_id AND physical_count IS NOT NULL
    ORDER BY id
  LOOP
    SELECT * INTO v_product
    FROM public.products
    WHERE id = v_item.product_id AND store_id = v_store
    FOR UPDATE;

    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    v_delta := v_item.physical_count - v_product.current_stock;

    UPDATE public.stock_opname_items
    SET expected_at_count = v_product.current_stock,
        variance = v_delta,
        variance_value = v_delta * COALESCE(v_product.purchase_price, v_product.price, 0)
    WHERE id = v_item.id;

    IF v_delta <> 0 THEN
      PERFORM public.apply_stock_movement(
        v_store, v_item.product_id, 'opname_adjustment', v_delta,
        'stock_opname', p_session_id, v_item.id,
        'opname:' || v_item.id::text,
        'Penyesuaian stok opname (kompatibilitas klien lama)', auth.uid()
      );
      v_adjusted := v_adjusted + 1;
    END IF;

    IF v_delta > 0 THEN
      v_surplus := v_surplus + v_delta;
    ELSE
      v_deficit := v_deficit + abs(v_delta);
    END IF;
  END LOOP;

  UPDATE public.stock_opname_sessions
  SET status = 'posted',
      completed_at = COALESCE(completed_at, NOW()),
      posted_at = NOW(),
      posted_by = auth.uid(),
      variance_surplus = v_surplus,
      variance_deficit = v_deficit
  WHERE id = p_session_id;

  RETURN jsonb_build_object(
    'session_id', p_session_id,
    'status', 'posted',
    'products_updated', v_adjusted,
    'variance_surplus', v_surplus,
    'variance_deficit', v_deficit,
    'completed_at', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_stock_opname(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_stock_opname(UUID) TO authenticated;

COMMENT ON FUNCTION public.post_stock_opname IS
  'Posting opname: variance = physical_count - expected_at_count, lalu saldo += variance (bukan set absolut). Idempotent per item lewat stock_movements.idempotency_key.';
COMMENT ON FUNCTION public.finalize_stock_opname IS
  'Compatibility layer Phase 1: meneruskan ke post_stock_opname (delta, bukan absolute overwrite).';
