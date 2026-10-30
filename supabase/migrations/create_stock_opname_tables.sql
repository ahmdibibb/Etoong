-- ============================================
-- STOCK OPNAME TABLES & RPC
-- Fitur rekonsiliasi stok berkala
-- ============================================

-- ═══════════════════════════════════════════
-- 1. TABEL stock_opname_sessions
-- ═══════════════════════════════════════════

CREATE TABLE IF NOT EXISTS public.stock_opname_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  session_date DATE NOT NULL DEFAULT (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::date,
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'in_progress', 'completed', 'cancelled')),
  notes TEXT,
  created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
  started_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  cancelled_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stock_opname_sessions_store
  ON public.stock_opname_sessions (store_id, status, session_date DESC);

COMMENT ON TABLE public.stock_opname_sessions IS 
'Sesi stok opname untuk rekonsiliasi stok fisik vs sistem';

COMMENT ON COLUMN public.stock_opname_sessions.status IS 
'draft = baru dibuat; in_progress = sedang menghitung; completed = selesai & stok diupdate; cancelled = dibatalkan';

-- ═══════════════════════════════════════════
-- 2. TABEL stock_opname_items
-- ═══════════════════════════════════════════

CREATE TABLE IF NOT EXISTS public.stock_opname_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id UUID NOT NULL REFERENCES public.stock_opname_sessions(id) ON DELETE CASCADE,
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  product_name TEXT NOT NULL,
  system_stock INTEGER NOT NULL,
  physical_count INTEGER,
  notes TEXT,
  counted_at TIMESTAMPTZ,
  counted_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Generated column untuk selisih
ALTER TABLE public.stock_opname_items
  ADD COLUMN IF NOT EXISTS discrepancy INTEGER GENERATED ALWAYS AS (
    CASE 
      WHEN physical_count IS NULL THEN NULL 
      ELSE physical_count - system_stock 
    END
  ) STORED;

CREATE INDEX IF NOT EXISTS idx_stock_opname_items_session
  ON public.stock_opname_items (session_id);

CREATE INDEX IF NOT EXISTS idx_stock_opname_items_product
  ON public.stock_opname_items (product_id);

COMMENT ON TABLE public.stock_opname_items IS 
'Item produk dalam sesi stok opname dengan snapshot stok sistem dan hitungan fisik';

COMMENT ON COLUMN public.stock_opname_items.system_stock IS 
'Snapshot stok dari products.current_stock saat sesi dimulai';

COMMENT ON COLUMN public.stock_opname_items.physical_count IS 
'Hasil hitungan fisik stok (NULL = belum dihitung)';

COMMENT ON COLUMN public.stock_opname_items.discrepancy IS 
'Selisih = physical_count - system_stock (generated column)';

-- ═══════════════════════════════════════════
-- 3. TRIGGER AUTO-INJECT store_id & updated_at
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.set_stock_opname_session_store_id()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.store_id IS NULL THEN
    NEW.store_id := public.current_store_id();
  END IF;
  IF NEW.created_by IS NULL THEN
    NEW.created_by := auth.uid();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_stock_opname_session_store_id ON public.stock_opname_sessions;
CREATE TRIGGER trg_stock_opname_session_store_id
  BEFORE INSERT ON public.stock_opname_sessions
  FOR EACH ROW
  EXECUTE FUNCTION public.set_stock_opname_session_store_id();

-- Auto-update updated_at
CREATE OR REPLACE FUNCTION public.update_stock_opname_session_timestamp()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_update_stock_opname_session_timestamp ON public.stock_opname_sessions;
CREATE TRIGGER trg_update_stock_opname_session_timestamp
  BEFORE UPDATE ON public.stock_opname_sessions
  FOR EACH ROW
  EXECUTE FUNCTION public.update_stock_opname_session_timestamp();

-- ═══════════════════════════════════════════
-- 4. RLS POLICIES
-- ═══════════════════════════════════════════

ALTER TABLE public.stock_opname_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_opname_items ENABLE ROW LEVEL SECURITY;

-- Sessions: hanya toko sendiri
CREATE POLICY "Store can view own stock opname sessions"
  ON public.stock_opname_sessions FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

CREATE POLICY "Store can create own stock opname sessions"
  ON public.stock_opname_sessions FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can update own stock opname sessions"
  ON public.stock_opname_sessions FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can delete own stock opname sessions"
  ON public.stock_opname_sessions FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- Items: via parent session
CREATE POLICY "Store can view own stock opname items"
  ON public.stock_opname_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.stock_opname_sessions s
      WHERE s.id = stock_opname_items.session_id
        AND s.store_id = public.current_store_id()
    )
  );

CREATE POLICY "Store can insert own stock opname items"
  ON public.stock_opname_items FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.stock_opname_sessions s
      WHERE s.id = stock_opname_items.session_id
        AND s.store_id = public.current_store_id()
    )
  );

CREATE POLICY "Store can update own stock opname items"
  ON public.stock_opname_items FOR UPDATE TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.stock_opname_sessions s
      WHERE s.id = stock_opname_items.session_id
        AND s.store_id = public.current_store_id()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.stock_opname_sessions s
      WHERE s.id = stock_opname_items.session_id
        AND s.store_id = public.current_store_id()
    )
  );

-- ═══════════════════════════════════════════
-- 5. RPC start_stock_opname_session
-- Snapshot semua produk aktif ke session items
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.start_stock_opname_session(p_session_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_store UUID;
  v_session public.stock_opname_sessions%ROWTYPE;
  v_item_count INTEGER;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI
  -- ══════════════════════════════════════════
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan';
  END IF;

  -- Cek sesi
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

  IF v_session.status <> 'draft' THEN
    RAISE EXCEPTION 'Sesi sudah dimulai atau selesai (status: %)', v_session.status;
  END IF;

  -- ══════════════════════════════════════════
  -- SNAPSHOT PRODUK
  -- ══════════════════════════════════════════
  INSERT INTO public.stock_opname_items (
    session_id,
    product_id,
    product_name,
    system_stock
  )
  SELECT
    p_session_id,
    p.id,
    p.name,
    p.current_stock
  FROM public.products p
  WHERE p.store_id = v_store
  ORDER BY p.name;

  GET DIAGNOSTICS v_item_count = ROW_COUNT;

  -- ══════════════════════════════════════════
  -- UPDATE STATUS SESI
  -- ══════════════════════════════════════════
  UPDATE public.stock_opname_sessions
  SET
    status = 'in_progress',
    started_at = NOW()
  WHERE id = p_session_id;

  RETURN jsonb_build_object(
    'session_id', p_session_id,
    'status', 'in_progress',
    'item_count', v_item_count,
    'started_at', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.start_stock_opname_session(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.start_stock_opname_session(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.start_stock_opname_session(UUID) TO authenticated;

COMMENT ON FUNCTION public.start_stock_opname_session IS 
'Mulai sesi stok opname: snapshot semua produk aktif ke stock_opname_items';

-- ═══════════════════════════════════════════
-- 6. RPC finalize_stock_opname
-- Override stok produk ke physical_count
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.finalize_stock_opname(p_session_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_store UUID;
  v_session public.stock_opname_sessions%ROWTYPE;
  v_updated_count INTEGER;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI
  -- ══════════════════════════════════════════
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan';
  END IF;

  -- Cek sesi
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

  IF v_session.status <> 'in_progress' THEN
    RAISE EXCEPTION 'Sesi belum dimulai atau sudah selesai (status: %)', v_session.status;
  END IF;

  -- ══════════════════════════════════════════
  -- OVERRIDE STOK PRODUK
  -- ══════════════════════════════════════════
  -- Hanya update produk yang sudah dihitung (physical_count NOT NULL)
  UPDATE public.products p
  SET
    current_stock = i.physical_count,
    updated_at = NOW()
  FROM public.stock_opname_items i
  WHERE i.session_id = p_session_id
    AND i.product_id = p.id
    AND i.physical_count IS NOT NULL;

  GET DIAGNOSTICS v_updated_count = ROW_COUNT;

  -- ══════════════════════════════════════════
  -- UPDATE STATUS SESI
  -- ══════════════════════════════════════════
  UPDATE public.stock_opname_sessions
  SET
    status = 'completed',
    completed_at = NOW()
  WHERE id = p_session_id;

  RETURN jsonb_build_object(
    'session_id', p_session_id,
    'status', 'completed',
    'products_updated', v_updated_count,
    'completed_at', NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_stock_opname(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.finalize_stock_opname(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.finalize_stock_opname(UUID) TO authenticated;

COMMENT ON FUNCTION public.finalize_stock_opname IS 
'Finalisasi stok opname: override current_stock produk ke physical_count (absolute, bukan delta)';

-- ═══════════════════════════════════════════
-- SELESAI
-- ═══════════════════════════════════════════
