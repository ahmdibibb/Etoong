-- ============================================================================
-- PHASE 2 / SPRINT 4 — P2-03: STOCK LEDGER SEBAGAI SATU-SATUNYA JEJAK MUTASI
--
-- Additive & idempotent terhadap skema Phase 1.
--
-- Kontrak:
--  * Setiap perubahan `products.current_stock` wajib menghasilkan TEPAT satu
--    baris `stock_movements`, di transaksi DB yang sama (commit/rollback bersama).
--  * `apply_stock_movement()` adalah satu-satunya penulis stok. Fungsi ini
--    tidak dapat dipanggil `authenticated`; hanya RPC resmi (SECURITY DEFINER).
--  * Trigger `guard_stock_write` menolak UPDATE `products.current_stock` di luar
--    jalur ledger, termasuk UPDATE langsung lewat PostgREST.
--  * Idempotency: `(store_id, idempotency_key)` unik → retry jaringan/klik ganda
--    tidak menggandakan mutasi.
-- ============================================================================

-- ── 1. Tabel ledger ────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.stock_movements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sequence BIGINT GENERATED ALWAYS AS IDENTITY,
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  movement_type TEXT NOT NULL,
  quantity_delta INTEGER NOT NULL,
  balance_after INTEGER NOT NULL,
  source_type TEXT,
  source_id UUID,
  source_item_id UUID,
  actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  idempotency_key TEXT,
  notes TEXT,
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stock_movements_type_check'
      AND conrelid = 'public.stock_movements'::regclass
  ) THEN
    ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_type_check
      CHECK (movement_type IN (
        'opening_balance', 'sale', 'void', 'purchase_receipt', 'receipt_reversal',
        'opname_adjustment', 'adjustment', 'transfer_in', 'transfer_out', 'refund'
      ));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stock_movements_nonzero_delta'
      AND conrelid = 'public.stock_movements'::regclass
  ) THEN
    ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_nonzero_delta
      CHECK (quantity_delta <> 0);
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_stock_movements_idempotency
  ON public.stock_movements (store_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_stock_movements_store_seq
  ON public.stock_movements (store_id, sequence DESC);
CREATE INDEX IF NOT EXISTS idx_stock_movements_product_seq
  ON public.stock_movements (product_id, sequence DESC);
CREATE INDEX IF NOT EXISTS idx_stock_movements_source
  ON public.stock_movements (source_type, source_id);

COMMENT ON TABLE public.stock_movements IS
  'Ledger mutasi stok append-only. Saldo products.current_stock wajib sama dengan saldo movement terakhir.';
COMMENT ON COLUMN public.stock_movements.sequence IS
  'Urutan global (identity) untuk membandingkan cutoff hitung opname dengan penjualan.';
COMMENT ON COLUMN public.stock_movements.balance_after IS
  'Saldo produk setelah mutasi ini terjadi (audit trail).';

-- ── 2. Idempotency RPC (hasil response disimpan) ──────────────────────────
CREATE TABLE IF NOT EXISTS public.rpc_idempotency (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  scope TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  response JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (store_id, scope, idempotency_key)
);

ALTER TABLE public.rpc_idempotency ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.rpc_idempotency FROM PUBLIC, anon, authenticated;

-- ── 3. Placeholder resolusi shift (diisi ulang oleh migration Sprint 7) ────
-- Dipakai create_transaction_with_items agar urutan migration tetap aman.
CREATE OR REPLACE FUNCTION public.resolve_active_shift(p_store_id UUID)
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_active_shift(UUID) FROM PUBLIC, anon;

-- Kolom shift pada transaksi (FK ditambahkan oleh migration Sprint 7).
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS shift_id UUID;

CREATE INDEX IF NOT EXISTS idx_transactions_shift
  ON public.transactions (shift_id);

-- ── 4. Penjaga kolom stok ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.guard_stock_column_write()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.current_stock IS DISTINCT FROM OLD.current_stock
     AND COALESCE(current_setting('app.stock_write', TRUE), '') <> 'on' THEN
    RAISE EXCEPTION
      'Stok hanya dapat diubah melalui ledger stok (RPC resmi). Gunakan penerimaan barang, transaksi, atau stok opname.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_stock_column_write ON public.products;
CREATE TRIGGER trg_guard_stock_column_write
  BEFORE UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.guard_stock_column_write();

-- Klien tidak boleh mengirim `current_stock` pada UPDATE produk. Insert produk
-- baru tetap diizinkan (stok awal dicatat oleh trigger saldo awal di bawah).
REVOKE UPDATE (current_stock) ON public.products FROM authenticated, anon;

-- ── 5. Fungsi inti ledger ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.apply_stock_movement(
  p_store_id UUID,
  p_product_id UUID,
  p_movement_type TEXT,
  p_delta INTEGER,
  p_source_type TEXT DEFAULT NULL,
  p_source_id UUID DEFAULT NULL,
  p_source_item_id UUID DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_actor_id UUID DEFAULT NULL,
  p_allow_negative BOOLEAN DEFAULT FALSE
)
RETURNS public.stock_movements
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_existing public.stock_movements%ROWTYPE;
  v_product public.products%ROWTYPE;
  v_balance INTEGER;
  v_actor UUID := COALESCE(p_actor_id, auth.uid());
  v_movement public.stock_movements%ROWTYPE;
BEGIN
  IF p_store_id IS NULL OR p_product_id IS NULL THEN
    RAISE EXCEPTION 'Toko dan produk wajib diisi';
  END IF;
  IF p_delta IS NULL OR p_delta = 0 THEN
    RAISE EXCEPTION 'Perubahan stok tidak boleh nol';
  END IF;

  IF p_idempotency_key IS NOT NULL THEN
    SELECT * INTO v_existing
    FROM public.stock_movements
    WHERE store_id = p_store_id AND idempotency_key = p_idempotency_key;

    IF FOUND THEN
      RETURN v_existing;
    END IF;
  END IF;

  SELECT * INTO v_product
  FROM public.products
  WHERE id = p_product_id AND store_id = p_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Produk tidak ditemukan pada toko ini';
  END IF;

  IF v_product.is_service OR NOT v_product.track_stock THEN
    RAISE EXCEPTION 'Produk % tidak melacak stok (jasa/non-stok)', v_product.name;
  END IF;

  v_balance := v_product.current_stock + p_delta;

  IF v_balance < 0 AND NOT COALESCE(p_allow_negative, FALSE) THEN
    RAISE EXCEPTION 'Stok tidak cukup untuk produk % (saldo: %, diminta: %)',
      v_product.name, v_product.current_stock, p_delta
      USING ERRCODE = '23514';
  END IF;

  PERFORM set_config('app.stock_write', 'on', TRUE);

  UPDATE public.products
  SET current_stock = v_balance,
      updated_at = NOW()
  WHERE id = v_product.id;

  PERFORM set_config('app.stock_write', 'off', TRUE);

  BEGIN
    INSERT INTO public.stock_movements (
      store_id, product_id, movement_type, quantity_delta, balance_after,
      source_type, source_id, source_item_id, actor_id, idempotency_key, notes
    )
    VALUES (
      p_store_id, p_product_id, p_movement_type, p_delta, v_balance,
      p_source_type, p_source_id, p_source_item_id, v_actor,
      p_idempotency_key, NULLIF(btrim(COALESCE(p_notes, '')), '')
    )
    RETURNING * INTO v_movement;
  EXCEPTION
    WHEN unique_violation THEN
      -- Retry bersamaan dengan idempotency key yang sama: pakai baris pemenang.
      SELECT * INTO v_movement
      FROM public.stock_movements
      WHERE store_id = p_store_id AND idempotency_key = p_idempotency_key;
      RETURN v_movement;
  END;

  RETURN v_movement;
END;
$$;

REVOKE ALL ON FUNCTION public.apply_stock_movement(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, UUID, TEXT, TEXT, UUID, BOOLEAN
) FROM PUBLIC, anon, authenticated;

-- ── 6. Saldo awal untuk data yang sudah ada (bukan riwayat palsu) ─────────
INSERT INTO public.stock_movements (
  store_id, product_id, movement_type, quantity_delta, balance_after,
  source_type, actor_id, idempotency_key, notes, occurred_at
)
SELECT p.store_id,
       p.id,
       'opening_balance',
       p.current_stock,
       p.current_stock,
       'migration',
       p.created_by,
       'opening:' || p.id::text,
       'Saldo awal saat ledger stok Phase 2 diaktifkan',
       NOW()
FROM public.products p
WHERE p.store_id IS NOT NULL
  AND p.track_stock
  AND NOT p.is_service
  AND p.current_stock <> 0
  AND NOT EXISTS (
    SELECT 1 FROM public.stock_movements m
    WHERE m.product_id = p.id AND m.store_id = p.store_id
  )
ON CONFLICT (store_id, idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;

-- Stok awal produk baru (INSERT) dicatat otomatis sebagai opening_balance.
CREATE OR REPLACE FUNCTION public.record_product_opening_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.current_stock IS NOT NULL
     AND NEW.current_stock <> 0
     AND NEW.store_id IS NOT NULL
     AND NEW.track_stock
     AND NOT COALESCE(NEW.is_service, FALSE) THEN
    INSERT INTO public.stock_movements (
      store_id, product_id, movement_type, quantity_delta, balance_after,
      source_type, actor_id, idempotency_key, notes
    )
    VALUES (
      NEW.store_id, NEW.id, 'opening_balance', NEW.current_stock, NEW.current_stock,
      'product', COALESCE(NEW.created_by, auth.uid()),
      'opening:' || NEW.id::text, 'Stok awal produk baru'
    )
    ON CONFLICT (store_id, idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_record_product_opening_stock ON public.products;
CREATE TRIGGER trg_record_product_opening_stock
  AFTER INSERT ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.record_product_opening_stock();

-- ── 7. RPC stok awal produk (pengganti edit current_stock dari klien) ────
CREATE OR REPLACE FUNCTION public.set_product_opening_stock(
  p_product_id UUID,
  p_quantity INTEGER,
  p_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_product public.products%ROWTYPE;
  v_delta INTEGER;
  v_movement public.stock_movements%ROWTYPE;
BEGIN
  PERFORM public.require_store_permission(v_store, 'inventory.adjust');

  IF p_quantity IS NULL OR p_quantity < 0 THEN
    RAISE EXCEPTION 'Jumlah stok tidak valid';
  END IF;

  SELECT * INTO v_product
  FROM public.products
  WHERE id = p_product_id AND store_id = v_store
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Produk tidak ditemukan pada toko ini';
  END IF;
  IF v_product.is_service OR NOT v_product.track_stock THEN
    RAISE EXCEPTION 'Produk jasa/non-stok tidak memiliki saldo stok';
  END IF;

  v_delta := p_quantity - v_product.current_stock;
  IF v_delta = 0 THEN
    RETURN jsonb_build_object('product_id', p_product_id, 'balance', p_quantity, 'changed', FALSE);
  END IF;

  v_movement := public.apply_stock_movement(
    v_store, p_product_id, 'adjustment', v_delta,
    'manual_adjustment', NULL, NULL,
    'adjust:' || p_product_id::text || ':' || extract(epoch FROM clock_timestamp())::text,
    COALESCE(NULLIF(btrim(COALESCE(p_reason, '')), ''), 'Penyesuaian stok manual oleh pengguna berizin')
  );

  RETURN jsonb_build_object(
    'product_id', p_product_id,
    'balance', v_movement.balance_after,
    'delta', v_movement.quantity_delta,
    'movement_id', v_movement.id,
    'changed', TRUE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_product_opening_stock(UUID, INTEGER, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_product_opening_stock(UUID, INTEGER, TEXT) TO authenticated;

-- ── 8. RLS ledger & riwayat ───────────────────────────────────────────────
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store can view stock movements" ON public.stock_movements;
CREATE POLICY "Store can view stock movements"
  ON public.stock_movements FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'inventory.view')
  );

REVOKE INSERT, UPDATE, DELETE ON public.stock_movements FROM authenticated, anon;
GRANT SELECT ON public.stock_movements TO authenticated;

-- ── 9. create_transaction_with_items v7 ───────────────────────────────────
-- Signature lama (8 argumen) dipertahankan namanya; parameter idempotency
-- ditambahkan dengan DEFAULT sehingga pemanggil lama tetap kompatibel.
DROP FUNCTION IF EXISTS public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT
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
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_store UUID;
  v_tax_enabled BOOLEAN;
  v_tax_rate NUMERIC(5, 2);
  v_inventory_enabled BOOLEAN;
  v_shift UUID;
  v_transaction_id UUID;
  v_cached JSONB;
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
  v_current_stock INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_taxable_base INTEGER;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_final_tax_exempt BOOLEAN := FALSE;
  v_final_tax_exempt_reason TEXT;
  v_built_items JSONB := '[]'::jsonb;
  v_key TEXT;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  SELECT p.store_id,
         COALESCE(s.tax_enabled, FALSE),
         COALESCE(s.tax_rate, 0),
         COALESCE(s.inventory_enabled, FALSE)
  INTO v_store, v_tax_enabled, v_tax_rate, v_inventory_enabled
  FROM public.profiles p
  LEFT JOIN public.stores s ON s.id = p.store_id
  WHERE p.id = v_uid;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  PERFORM public.require_store_permission(v_store, 'pos.sell');

  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %. Harus Cash, EDC, atau Transfer.', p_payment_method;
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

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext('txn:' || v_store::text || ':' || p_idempotency_key));

    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store
      AND scope = 'create_transaction'
      AND idempotency_key = p_idempotency_key;

    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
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

    SELECT pr.name, pr.price, pr.track_stock,
           COALESCE(pr.is_service, FALSE)
    INTO v_db_name, v_db_price, v_track_stock, v_is_service
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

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
    RAISE EXCEPTION 'Diskon transaksi (%) melebihi total subtotal item (%)', p_discount_amount, v_items_sum;
  END IF;

  v_taxable_base := GREATEST(0, v_items_sum - p_discount_amount);

  IF p_is_tax_exempt THEN
    v_final_tax_exempt := TRUE;
    v_final_tax_exempt_reason := NULLIF(btrim(p_tax_exempt_reason), '');
    IF v_final_tax_exempt_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan bebas pajak wajib diisi jika transaksi bebas pajak diaktifkan';
    END IF;
    v_tax := 0;
  ELSIF v_tax_enabled AND v_tax_rate > 0 THEN
    v_final_tax_exempt := FALSE;
    v_final_tax_exempt_reason := NULL;
    v_tax := ROUND((v_taxable_base * v_tax_rate / 100.0)::numeric, 0)::integer;
    IF v_tax < 0 THEN
      v_tax := 0;
    END IF;
  ELSE
    v_final_tax_exempt := FALSE;
    v_final_tax_exempt_reason := NULL;
    v_tax := 0;
  END IF;

  v_total := v_taxable_base + v_tax;

  IF v_total < 0 THEN
    RAISE EXCEPTION 'Total transaksi tidak boleh bernilai negatif';
  END IF;

  IF p_total_amount IS NOT NULL
     AND ABS(p_total_amount - v_total) > 1
     AND ABS(p_total_amount - v_taxable_base) > 1 THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server (diharapkan: %, diterima: %)',
                    v_total, p_total_amount;
  END IF;

  v_shift := public.resolve_active_shift(v_store);

  INSERT INTO public.transactions (
    invoice_number, subtotal, discount_amount, tax_amount, total_amount,
    payment_method, cashier_id, store_id, status,
    is_tax_exempt, tax_exempt_reason, shift_id
  )
  VALUES (
    p_invoice_number, v_items_sum, p_discount_amount, v_tax, v_total,
    p_payment_method, v_uid, v_store, 'completed',
    v_final_tax_exempt, v_final_tax_exempt_reason, v_shift
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.transaction_items (
    transaction_id, product_id, product_name, product_price,
    quantity, discount_amount, subtotal
  )
  SELECT
    v_transaction_id,
    (item->>'product_id')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    COALESCE((item->>'discount_amount')::INTEGER, 0),
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(v_built_items) AS item;

  -- Ledger: tepat satu event `sale` per baris transaksi yang melacak stok.
  IF COALESCE(v_inventory_enabled, FALSE) THEN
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
      WHERE pr.id = v_line.product_id
        AND pr.store_id = v_store;

      IF FOUND AND v_track_stock AND NOT v_is_service THEN
        v_key := 'sale:' || v_transaction_id::text || ':' || v_line.id::text;
        PERFORM public.apply_stock_movement(
          v_store,
          v_line.product_id,
          'sale',
          -v_line.quantity,
          'transaction',
          v_transaction_id,
          v_line.id,
          v_key,
          NULL,
          v_uid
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
    'is_tax_exempt', t.is_tax_exempt,
    'tax_exempt_reason', t.tax_exempt_reason,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
        'discount_amount', ti.discount_amount,
        'subtotal', ti.subtotal
      ))
      FROM public.transaction_items ti
      WHERE ti.transaction_id = t.id
    )
  ) INTO v_result
  FROM public.transactions t
  WHERE t.id = v_transaction_id;

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (store_id, scope, idempotency_key, response)
    VALUES (v_store, 'create_transaction', p_idempotency_key, v_result)
    ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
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

-- ── 10. void_transaction v6 (izin + ledger) ───────────────────────────────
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

  UPDATE public.transactions
  SET status = 'voided',
      voided_at = NOW(),
      voided_by = v_uid,
      void_reason = v_reason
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
          jsonb_build_object('reason', v_reason));

  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.create_transaction_with_items IS
  'Checkout atomik: validasi izin pos.sell, harga server, stok+ledger dalam satu transaksi, idempotent via p_idempotency_key.';
COMMENT ON FUNCTION public.void_transaction IS
  'Void atomik: izin pos.void, alasan wajib, pengembalian stok dicatat sebagai event ledger `void`.';
