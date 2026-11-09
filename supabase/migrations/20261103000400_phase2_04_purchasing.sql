-- ============================================================================
-- PHASE 2 / SPRINT 5 — P2-04 & P2-05: SUPPLIER, FAKTUR PEMBELIAN,
-- PENERIMAAN BARANG (PARSIAL), DAN RIWAYAT MUTASI.
--
-- Additive & idempotent. Faktur `draft` TIDAK mengubah stok. Stok hanya
-- bertambah saat penerimaan diposting, atomik bersama ledger.
-- ============================================================================

-- ── 1. Supplier ───────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.suppliers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  phone TEXT,
  email TEXT,
  address TEXT,
  notes TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_suppliers_store_name
  ON public.suppliers (store_id, lower(btrim(name)));

-- ── 2. Faktur pembelian ───────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.purchase_invoices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  invoice_number TEXT NOT NULL,
  supplier_id UUID NOT NULL REFERENCES public.suppliers(id) ON DELETE RESTRICT,
  invoice_date DATE NOT NULL DEFAULT CURRENT_DATE,
  due_date DATE,
  status TEXT NOT NULL DEFAULT 'draft',
  subtotal INTEGER NOT NULL DEFAULT 0,
  tax_amount INTEGER NOT NULL DEFAULT 0,
  total_amount INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  cancelled_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  cancelled_at TIMESTAMPTZ,
  cancel_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'purchase_invoices_status_check'
      AND conrelid = 'public.purchase_invoices'::regclass
  ) THEN
    ALTER TABLE public.purchase_invoices ADD CONSTRAINT purchase_invoices_status_check
      CHECK (status IN ('draft', 'partial', 'received', 'cancelled'));
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_purchase_invoices_store_number
  ON public.purchase_invoices (store_id, btrim(invoice_number));
CREATE INDEX IF NOT EXISTS idx_purchase_invoices_store_status
  ON public.purchase_invoices (store_id, status, invoice_date DESC);

CREATE TABLE IF NOT EXISTS public.purchase_invoice_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id UUID NOT NULL REFERENCES public.purchase_invoices(id) ON DELETE CASCADE,
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  description TEXT,
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  unit_cost INTEGER NOT NULL CHECK (unit_cost >= 0),
  received_quantity INTEGER NOT NULL DEFAULT 0,
  subtotal INTEGER NOT NULL,
  line_no INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'purchase_invoice_items_received_check'
      AND conrelid = 'public.purchase_invoice_items'::regclass
  ) THEN
    ALTER TABLE public.purchase_invoice_items ADD CONSTRAINT purchase_invoice_items_received_check
      CHECK (received_quantity >= 0 AND received_quantity <= quantity);
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_purchase_invoice_items_invoice
  ON public.purchase_invoice_items (invoice_id);
CREATE INDEX IF NOT EXISTS idx_purchase_invoice_items_product
  ON public.purchase_invoice_items (product_id);

-- ── 3. Penerimaan barang ──────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.goods_receipts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  receipt_number TEXT NOT NULL,
  invoice_id UUID NOT NULL REFERENCES public.purchase_invoices(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'posted',
  received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  received_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  notes TEXT,
  idempotency_key TEXT,
  reversed_at TIMESTAMPTZ,
  reversed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  reversal_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'goods_receipts_status_check'
      AND conrelid = 'public.goods_receipts'::regclass
  ) THEN
    ALTER TABLE public.goods_receipts ADD CONSTRAINT goods_receipts_status_check
      CHECK (status IN ('posted', 'reversed'));
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_goods_receipts_store_number
  ON public.goods_receipts (store_id, btrim(receipt_number));
CREATE UNIQUE INDEX IF NOT EXISTS idx_goods_receipts_idempotency
  ON public.goods_receipts (store_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_goods_receipts_invoice
  ON public.goods_receipts (invoice_id, received_at DESC);

CREATE TABLE IF NOT EXISTS public.goods_receipt_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  receipt_id UUID NOT NULL REFERENCES public.goods_receipts(id) ON DELETE CASCADE,
  invoice_item_id UUID NOT NULL REFERENCES public.purchase_invoice_items(id) ON DELETE RESTRICT,
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  quantity_received INTEGER NOT NULL CHECK (quantity_received > 0),
  unit_cost INTEGER NOT NULL CHECK (unit_cost >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_goods_receipt_items_receipt
  ON public.goods_receipt_items (receipt_id);
CREATE INDEX IF NOT EXISTS idx_goods_receipt_items_invoice_item
  ON public.goods_receipt_items (invoice_item_id);

-- ── 4. RLS: baca sesuai izin, tulis hanya lewat RPC ───────────────────────
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchase_invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchase_invoice_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.goods_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.goods_receipt_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store can view suppliers" ON public.suppliers;
CREATE POLICY "Store can view suppliers"
  ON public.suppliers FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      public.has_store_permission(store_id, 'purchasing.manage')
      OR public.has_store_permission(store_id, 'purchasing.receive')
    )
  );

DROP POLICY IF EXISTS "Store can view purchase invoices" ON public.purchase_invoices;
CREATE POLICY "Store can view purchase invoices"
  ON public.purchase_invoices FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      public.has_store_permission(store_id, 'purchasing.manage')
      OR public.has_store_permission(store_id, 'purchasing.receive')
      OR public.has_store_permission(store_id, 'reports.view')
    )
  );

DROP POLICY IF EXISTS "Store can view purchase invoice items" ON public.purchase_invoice_items;
CREATE POLICY "Store can view purchase invoice items"
  ON public.purchase_invoice_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.purchase_invoices i
      WHERE i.id = purchase_invoice_items.invoice_id
        AND i.store_id = public.current_store_id()
        AND (
          public.has_store_permission(i.store_id, 'purchasing.manage')
          OR public.has_store_permission(i.store_id, 'purchasing.receive')
          OR public.has_store_permission(i.store_id, 'reports.view')
        )
    )
  );

DROP POLICY IF EXISTS "Store can view goods receipts" ON public.goods_receipts;
CREATE POLICY "Store can view goods receipts"
  ON public.goods_receipts FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      public.has_store_permission(store_id, 'purchasing.receive')
      OR public.has_store_permission(store_id, 'purchasing.manage')
      OR public.has_store_permission(store_id, 'inventory.view')
    )
  );

DROP POLICY IF EXISTS "Store can view goods receipt items" ON public.goods_receipt_items;
CREATE POLICY "Store can view goods receipt items"
  ON public.goods_receipt_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.goods_receipts r
      WHERE r.id = goods_receipt_items.receipt_id
        AND r.store_id = public.current_store_id()
        AND (
          public.has_store_permission(r.store_id, 'purchasing.receive')
          OR public.has_store_permission(r.store_id, 'purchasing.manage')
          OR public.has_store_permission(r.store_id, 'inventory.view')
        )
    )
  );

REVOKE INSERT, UPDATE, DELETE ON public.suppliers FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.purchase_invoices FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.purchase_invoice_items FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.goods_receipts FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.goods_receipt_items FROM authenticated, anon;

GRANT SELECT ON public.suppliers TO authenticated;
GRANT SELECT ON public.purchase_invoices TO authenticated;
GRANT SELECT ON public.purchase_invoice_items TO authenticated;
GRANT SELECT ON public.goods_receipts TO authenticated;
GRANT SELECT ON public.goods_receipt_items TO authenticated;

-- ── 5. RPC supplier ───────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.upsert_supplier(
  p_supplier_id UUID DEFAULT NULL,
  p_name TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_email TEXT DEFAULT NULL,
  p_address TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
  v_id UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'purchasing.manage');

  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Nama supplier wajib diisi';
  END IF;

  IF p_supplier_id IS NULL THEN
    INSERT INTO public.suppliers (store_id, name, phone, email, address, notes, created_by)
    VALUES (v_store, v_name, NULLIF(btrim(COALESCE(p_phone, '')), ''),
            NULLIF(btrim(COALESCE(p_email, '')), ''),
            NULLIF(btrim(COALESCE(p_address, '')), ''),
            NULLIF(btrim(COALESCE(p_notes, '')), ''), auth.uid())
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.suppliers
    SET name = v_name,
        phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
        email = NULLIF(btrim(COALESCE(p_email, '')), ''),
        address = NULLIF(btrim(COALESCE(p_address, '')), ''),
        notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
        updated_at = NOW()
    WHERE id = p_supplier_id AND store_id = v_store
    RETURNING id INTO v_id;

    IF v_id IS NULL THEN
      RAISE EXCEPTION 'Supplier tidak ditemukan pada toko ini';
    END IF;
  END IF;

  RETURN jsonb_build_object('id', v_id, 'name', v_name);
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_supplier(UUID, TEXT, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_supplier(UUID, TEXT, TEXT, TEXT, TEXT, TEXT) TO authenticated;

-- ── 6. RPC faktur pembelian (draft, tanpa efek stok) ──────────────────────
CREATE OR REPLACE FUNCTION public.save_purchase_invoice(
  p_invoice_id UUID DEFAULT NULL,
  p_supplier_id UUID DEFAULT NULL,
  p_invoice_number TEXT DEFAULT NULL,
  p_invoice_date DATE DEFAULT NULL,
  p_due_date DATE DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_items JSONB DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_status TEXT;
  v_number TEXT := NULLIF(btrim(COALESCE(p_invoice_number, '')), '');
  v_id UUID;
  v_item JSONB;
  v_product UUID;
  v_qty INTEGER;
  v_cost INTEGER;
  v_line INTEGER := 0;
  v_item_count INTEGER := 0;
  v_subtotal INTEGER := 0;
  v_description TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'purchasing.manage');

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Faktur pembelian wajib memiliki minimal satu item';
  END IF;

  IF p_supplier_id IS NULL THEN
    RAISE EXCEPTION 'Supplier wajib dipilih';
  END IF;

  PERFORM 1 FROM public.suppliers
    WHERE id = p_supplier_id AND store_id = v_store AND is_active;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Supplier tidak ditemukan atau tidak aktif pada toko ini';
  END IF;

  IF v_number IS NULL THEN
    v_number := 'PB-' || to_char(COALESCE(p_invoice_date, CURRENT_DATE), 'YYYYMMDD') || '-' ||
                upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
  END IF;

  IF p_invoice_id IS NULL THEN
    INSERT INTO public.purchase_invoices (
      store_id, invoice_number, supplier_id, invoice_date, due_date, notes, created_by
    )
    VALUES (
      v_store, v_number, p_supplier_id, COALESCE(p_invoice_date, CURRENT_DATE),
      p_due_date, NULLIF(btrim(COALESCE(p_notes, '')), ''), auth.uid()
    )
    RETURNING id INTO v_id;
  ELSE
    SELECT status INTO v_status
    FROM public.purchase_invoices
    WHERE id = p_invoice_id AND store_id = v_store
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Faktur pembelian tidak ditemukan pada toko ini';
    END IF;
    IF v_status <> 'draft' THEN
      RAISE EXCEPTION 'Faktur dengan status % tidak dapat diubah', v_status;
    END IF;

    UPDATE public.purchase_invoices
    SET invoice_number = v_number,
        supplier_id = p_supplier_id,
        invoice_date = COALESCE(p_invoice_date, invoice_date),
        due_date = p_due_date,
        notes = NULLIF(btrim(COALESCE(p_notes, '')), ''),
        updated_by = auth.uid(),
        updated_at = NOW()
    WHERE id = p_invoice_id;

    DELETE FROM public.purchase_invoice_items WHERE invoice_id = p_invoice_id;
    v_id := p_invoice_id;
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    v_line := v_line + 1;
    BEGIN
      v_product := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'product_id tidak valid pada baris %', v_line;
    END;

    v_qty := (v_item->>'quantity')::INTEGER;
    v_cost := COALESCE((v_item->>'unit_cost')::INTEGER, 0);
    v_description := NULLIF(btrim(COALESCE(v_item->>'description', '')), '');

    IF v_product IS NULL THEN
      RAISE EXCEPTION 'Setiap baris wajib memiliki product_id yang valid';
    END IF;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas pesan harus lebih dari 0';
    END IF;
    IF v_cost < 0 THEN
      RAISE EXCEPTION 'Harga beli tidak boleh negatif';
    END IF;

    PERFORM 1 FROM public.products
      WHERE id = v_product AND store_id = v_store;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk % bukan milik toko ini', v_product;
    END IF;

    INSERT INTO public.purchase_invoice_items (
      invoice_id, product_id, description, quantity, unit_cost, subtotal, line_no
    )
    VALUES (v_id, v_product, v_description, v_qty, v_cost, v_qty * v_cost, v_line);

    v_item_count := v_item_count + 1;
    v_subtotal := v_subtotal + (v_qty * v_cost);
  END LOOP;

  UPDATE public.purchase_invoices
  SET subtotal = v_subtotal,
      total_amount = v_subtotal + COALESCE(tax_amount, 0),
      updated_at = NOW()
  WHERE id = v_id;

  RETURN jsonb_build_object(
    'id', v_id,
    'invoice_number', v_number,
    'status', 'draft',
    'item_count', v_item_count,
    'subtotal', v_subtotal,
    'stock_changed', FALSE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.save_purchase_invoice(UUID, UUID, TEXT, DATE, DATE, TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_purchase_invoice(UUID, UUID, TEXT, DATE, DATE, TEXT, JSONB) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_purchase_invoice(
  p_invoice_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_row public.purchase_invoices%ROWTYPE;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
  v_received INTEGER;
BEGIN
  PERFORM public.require_store_permission(v_store, 'purchasing.manage');

  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan pembatalan faktur wajib diisi';
  END IF;

  SELECT * INTO v_row
  FROM public.purchase_invoices
  WHERE id = p_invoice_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Faktur pembelian tidak ditemukan pada toko ini';
  END IF;
  IF v_row.status = 'cancelled' THEN
    RAISE EXCEPTION 'Faktur sudah dibatalkan';
  END IF;
  IF v_row.status = 'received' THEN
    RAISE EXCEPTION 'Faktur yang sudah diterima penuh tidak dapat dibatalkan; gunakan dokumen pembalik penerimaan';
  END IF;

  SELECT COALESCE(SUM(received_quantity), 0)::INTEGER INTO v_received
  FROM public.purchase_invoice_items WHERE invoice_id = p_invoice_id;

  IF v_received > 0 THEN
    RAISE EXCEPTION 'Faktur sudah memiliki penerimaan barang; gunakan pembalik penerimaan, bukan pembatalan';
  END IF;

  UPDATE public.purchase_invoices
  SET status = 'cancelled',
      cancelled_at = NOW(),
      cancelled_by = auth.uid(),
      cancel_reason = v_reason,
      updated_at = NOW()
  WHERE id = p_invoice_id;

  RETURN jsonb_build_object('id', p_invoice_id, 'status', 'cancelled');
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_purchase_invoice(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_purchase_invoice(UUID, TEXT) TO authenticated;

-- ── 7. RPC penerimaan barang (idempotent, atomik dengan ledger) ──────────
CREATE OR REPLACE FUNCTION public.post_goods_receipt(
  p_invoice_id UUID,
  p_items JSONB,
  p_idempotency_key TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_invoice public.purchase_invoices%ROWTYPE;
  v_receipt_id UUID;
  v_receipt_number TEXT;
  v_cached JSONB;
  v_item JSONB;
  v_item_id UUID;
  v_qty INTEGER;
  v_line public.purchase_invoice_items%ROWTYPE;
  v_outstanding INTEGER;
  v_remaining INTEGER;
  v_total_outstanding INTEGER;
  v_received_now INTEGER := 0;
  v_keys UUID[] := ARRAY[]::UUID[];
  v_result JSONB;
  v_status TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'purchasing.receive');

  IF p_invoice_id IS NULL THEN
    RAISE EXCEPTION 'Faktur pembelian wajib dipilih';
  END IF;
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Penerimaan wajib memiliki minimal satu baris';
  END IF;

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext('receipt:' || v_store::text || ':' || p_idempotency_key));

    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store AND scope = 'post_goods_receipt'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  SELECT * INTO v_invoice
  FROM public.purchase_invoices
  WHERE id = p_invoice_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Faktur pembelian tidak ditemukan pada toko ini';
  END IF;
  IF v_invoice.status IN ('cancelled', 'received') THEN
    RAISE EXCEPTION 'Faktur berstatus % tidak dapat menerima barang', v_invoice.status;
  END IF;

  v_receipt_number := 'TRM-' || to_char(NOW(), 'YYYYMMDD') || '-' ||
                      upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  INSERT INTO public.goods_receipts (
    store_id, receipt_number, invoice_id, status, received_by, notes, idempotency_key
  )
  VALUES (
    v_store, v_receipt_number, p_invoice_id, 'posted', auth.uid(),
    NULLIF(btrim(COALESCE(p_notes, '')), ''), p_idempotency_key
  )
  RETURNING id INTO v_receipt_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    BEGIN
      v_item_id := NULLIF(btrim(v_item->>'invoice_item_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'invoice_item_id tidak valid';
    END;

    v_qty := (v_item->>'quantity_received')::INTEGER;

    IF v_item_id IS NULL THEN
      RAISE EXCEPTION 'Setiap baris penerimaan wajib memiliki invoice_item_id';
    END IF;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas diterima harus lebih dari 0';
    END IF;
    IF v_item_id = ANY (v_keys) THEN
      RAISE EXCEPTION 'Baris faktur yang sama tidak boleh dikirim dua kali dalam satu penerimaan';
    END IF;
    v_keys := v_keys || v_item_id;

    SELECT * INTO v_line
    FROM public.purchase_invoice_items
    WHERE id = v_item_id AND invoice_id = p_invoice_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Baris faktur % tidak ditemukan pada faktur ini', v_item_id;
    END IF;

    v_outstanding := v_line.quantity - v_line.received_quantity;
    IF v_qty > v_outstanding THEN
      RAISE EXCEPTION 'Kuantitas diterima (%) melebihi sisa pesanan (%) untuk produk %',
        v_qty, v_outstanding, v_line.product_id;
    END IF;

    INSERT INTO public.goods_receipt_items (
      receipt_id, invoice_item_id, product_id, quantity_received, unit_cost
    )
    VALUES (v_receipt_id, v_item_id, v_line.product_id, v_qty, v_line.unit_cost);

    UPDATE public.purchase_invoice_items
    SET received_quantity = received_quantity + v_qty
    WHERE id = v_item_id;

    -- Stok hanya bertambah untuk qty yang benar-benar diterima.
    PERFORM public.apply_stock_movement(
      v_store,
      v_line.product_id,
      'purchase_receipt',
      v_qty,
      'goods_receipt',
      v_receipt_id,
      v_item_id,
      'receipt:' || v_receipt_id::text || ':' || v_item_id::text,
      'Penerimaan barang ' || v_receipt_number,
      auth.uid()
    );

    -- Harga beli terakhir disimpan untuk nilai variance stok opname.
    UPDATE public.products
    SET purchase_price = v_line.unit_cost,
        updated_at = NOW()
    WHERE id = v_line.product_id AND store_id = v_store;

    v_received_now := v_received_now + v_qty;
  END LOOP;

  SELECT COALESCE(SUM(quantity - received_quantity), 0)::INTEGER INTO v_total_outstanding
  FROM public.purchase_invoice_items WHERE invoice_id = p_invoice_id;

  v_status := CASE WHEN v_total_outstanding = 0 THEN 'received' ELSE 'partial' END;

  UPDATE public.purchase_invoices
  SET status = v_status, updated_by = auth.uid(), updated_at = NOW()
  WHERE id = p_invoice_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'goods_receipt.posted', 'goods_receipt', v_receipt_id,
          jsonb_build_object('invoice_id', p_invoice_id, 'received', v_received_now, 'status', v_status));

  v_result := jsonb_build_object(
    'receipt_id', v_receipt_id,
    'receipt_number', v_receipt_number,
    'invoice_id', p_invoice_id,
    'invoice_status', v_status,
    'received_quantity', v_received_now,
    'remaining_quantity', v_total_outstanding
  );

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (store_id, scope, idempotency_key, response)
    VALUES (v_store, 'post_goods_receipt', p_idempotency_key, v_result)
    ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.post_goods_receipt(UUID, JSONB, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_goods_receipt(UUID, JSONB, TEXT, TEXT) TO authenticated;

-- ── 8. Pembalik penerimaan (koreksi terotorisasi, ledger tidak dihapus) ──
CREATE OR REPLACE FUNCTION public.reverse_goods_receipt(
  p_receipt_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_receipt public.goods_receipts%ROWTYPE;
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
  v_item RECORD;
  v_remaining INTEGER;
  v_status TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'purchasing.manage');

  IF v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan pembalik penerimaan wajib diisi';
  END IF;

  SELECT * INTO v_receipt
  FROM public.goods_receipts
  WHERE id = p_receipt_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Penerimaan tidak ditemukan pada toko ini';
  END IF;
  IF v_receipt.status = 'reversed' THEN
    RAISE EXCEPTION 'Penerimaan sudah dibalik';
  END IF;

  FOR v_item IN
    SELECT id, product_id, invoice_item_id, quantity_received
    FROM public.goods_receipt_items
    WHERE receipt_id = p_receipt_id
  LOOP
    PERFORM public.apply_stock_movement(
      v_store, v_item.product_id, 'receipt_reversal', -v_item.quantity_received,
      'goods_receipt', p_receipt_id, v_item.id,
      'receipt_reversal:' || v_item.id::text,
      'Pembalik penerimaan: ' || v_reason, auth.uid()
    );

    UPDATE public.purchase_invoice_items
    SET received_quantity = GREATEST(0, received_quantity - v_item.quantity_received)
    WHERE id = v_item.invoice_item_id;
  END LOOP;

  UPDATE public.goods_receipts
  SET status = 'reversed', reversed_at = NOW(), reversed_by = auth.uid(),
      reversal_reason = v_reason
  WHERE id = p_receipt_id;

  SELECT COALESCE(SUM(quantity - received_quantity), 0)::INTEGER INTO v_remaining
  FROM public.purchase_invoice_items WHERE invoice_id = v_receipt.invoice_id;

  v_status := CASE
    WHEN EXISTS (
      SELECT 1 FROM public.purchase_invoice_items
      WHERE invoice_id = v_receipt.invoice_id AND received_quantity > 0
    ) THEN 'partial'
    ELSE 'draft'
  END;

  UPDATE public.purchase_invoices
  SET status = v_status, updated_at = NOW()
  WHERE id = v_receipt.invoice_id;

  RETURN jsonb_build_object('receipt_id', p_receipt_id, 'status', 'reversed', 'invoice_status', v_status);
END;
$$;

REVOKE ALL ON FUNCTION public.reverse_goods_receipt(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reverse_goods_receipt(UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.post_goods_receipt IS
  'Penerimaan barang atomik & idempotent: validasi sisa qty, row lock faktur/baris/produk, update received_quantity + current_stock + stock_movements dalam satu transaksi.';
