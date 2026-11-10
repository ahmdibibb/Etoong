-- ============================================================================
-- MIGRATION: fix_rpc_overload_and_stock_pricing.sql (SELF-CONTAINED & IDEMPOTENT)
--
-- Strict tenant isolation + stock opt-in + isolasi kategori pengeluaran.
--
-- 1. Fondasi skema: profiles.store_id, stores, products, transactions,
--    transaction_items, expense_categories, daily_expenses.
-- 2. RLS STRICT: semua data operasional hanya dapat diakses lewat
--    store_id = public.current_store_id(). Tidak ada lagi klausa
--    "OR created_by = auth.uid()" maupun "OR store_id IS NULL".
-- 3. stocks: inventory_enabled (toko) + track_stock/current_stock (produk).
--    Default OFF agar F&B/jasa tidak terblokir.
-- 4. RPC create_transaction_with_items: otoritas harga server, lookup produk
--    STRICT per toko, pemotongan stok bersyarat.
-- 5. RPC void_transaction: restore stok bersyarat.
-- 6. expense_categories: store_id per toko + unique (store_id, name).
-- ============================================================================

-- ── 1. PONDASI TABEL STORES & STORE_ID PADA PROFILES ──
CREATE TABLE IF NOT EXISTS public.stores (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL DEFAULT 'Toko',
  owner_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  address TEXT,
  phone TEXT,
  tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 0,
  inventory_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS name TEXT NOT NULL DEFAULT 'Toko',
  ADD COLUMN IF NOT EXISTS owner_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS address TEXT,
  ADD COLUMN IF NOT EXISTS phone TEXT,
  ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS inventory_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

-- Buat store default untuk profil yang belum memiliki store_id
INSERT INTO public.stores (id, name, owner_id)
SELECT p.id,
       COALESCE(NULLIF(btrim(p.full_name), ''), 'Toko'),
       p.id
FROM public.profiles p
WHERE NOT EXISTS (SELECT 1 FROM public.stores s WHERE s.id = p.id)
  AND (p.store_id IS NULL);

UPDATE public.profiles
SET store_id = id
WHERE store_id IS NULL;

-- Fungsi pembantu: current_store_id()
-- SECURITY DEFINER agar RLS pada profiles tidak menyebabkan rekursi.
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

-- ── 1b. OTOMATISASI SIGNUP USER BARU ──
-- Self-contained: pendaftaran baru selalu mendapat profil + toko default
-- (inventory_enabled = FALSE) dan profiles.store_id ter-link ke toko itu.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles AS p (id, full_name, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    NEW.email
  )
  ON CONFLICT (id) DO UPDATE
    SET full_name = COALESCE(EXCLUDED.full_name, p.full_name),
        email = COALESCE(EXCLUDED.email, p.email);

  INSERT INTO public.stores (id, name, owner_id, inventory_enabled)
  VALUES (
    NEW.id,
    COALESCE(NULLIF(btrim(NEW.raw_user_meta_data->>'full_name'), ''), 'Toko'),
    NEW.id,
    FALSE
  )
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id
    AND store_id IS NULL;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ── 2. KOLOM PRODUCTS & BACKFILL ──
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id),
  ADD COLUMN IF NOT EXISTS current_stock INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS track_stock BOOLEAN NOT NULL DEFAULT FALSE;

UPDATE public.products pr
SET store_id = COALESCE(p.store_id, pr.created_by)
FROM public.profiles p
WHERE pr.created_by = p.id
  AND pr.store_id IS NULL;

UPDATE public.products
SET store_id = (SELECT id FROM public.stores ORDER BY created_at LIMIT 1)
WHERE store_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_products_store ON public.products(store_id);
CREATE INDEX IF NOT EXISTS idx_products_store_stock ON public.products(store_id, current_stock);

-- ── 3. KOLOM TRANSAKSI & TRANSACTION ITEMS ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id),
  ADD COLUMN IF NOT EXISTS subtotal INTEGER DEFAULT 0,
  ADD COLUMN IF NOT EXISTS discount_amount INTEGER DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tax_amount INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'completed',
  ADD COLUMN IF NOT EXISTS is_tax_exempt BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_exempt_reason TEXT,
  ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS voided_by UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS void_reason TEXT;

UPDATE public.transactions t
SET store_id = COALESCE(p.store_id, t.cashier_id)
FROM public.profiles p
WHERE t.cashier_id = p.id
  AND t.store_id IS NULL;

UPDATE public.transactions
SET store_id = (SELECT id FROM public.stores ORDER BY created_at LIMIT 1)
WHERE store_id IS NULL;

UPDATE public.transactions
SET subtotal = COALESCE(subtotal, total_amount),
    status = COALESCE(status, 'completed'),
    discount_amount = COALESCE(discount_amount, 0),
    tax_amount = COALESCE(tax_amount, 0)
WHERE subtotal IS NULL OR status IS NULL OR discount_amount IS NULL OR tax_amount IS NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_store ON public.transactions(store_id);
CREATE INDEX IF NOT EXISTS idx_transactions_status ON public.transactions(store_id, status);

ALTER TABLE public.transaction_items
  ADD COLUMN IF NOT EXISTS discount_amount INTEGER NOT NULL DEFAULT 0;

-- ── 4. KATEGORI PENGELUARAN: ISOLASI TOTAL PER TOKO ──
CREATE TABLE IF NOT EXISTS public.expense_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  icon TEXT,
  is_default BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.expense_categories
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS is_default BOOLEAN DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT NOW();

-- Hapus UNIQUE(name) global lama (jika ada)
ALTER TABLE public.expense_categories
  DROP CONSTRAINT IF EXISTS expense_categories_name_key;

-- Ganti dengan unique per toko: nama boleh sama di toko berbeda
CREATE UNIQUE INDEX IF NOT EXISTS idx_expense_categories_name_per_store
  ON public.expense_categories (store_id, name);

CREATE INDEX IF NOT EXISTS idx_expense_categories_store
  ON public.expense_categories (store_id);

-- ── 4a. PONDASI DAILY EXPENSES (harus ada sebelum backfill kategori) ──
CREATE TABLE IF NOT EXISTS public.daily_expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  expense_date DATE NOT NULL,
  category_id UUID REFERENCES public.expense_categories(id) ON DELETE RESTRICT,
  amount INTEGER NOT NULL CHECK (amount > 0),
  description TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.daily_expenses
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE;

UPDATE public.daily_expenses de
SET store_id = COALESCE(p.store_id, de.created_by)
FROM public.profiles p
WHERE de.created_by = p.id
  AND de.store_id IS NULL;

UPDATE public.daily_expenses
SET store_id = (SELECT id FROM public.stores ORDER BY created_at LIMIT 1)
WHERE store_id IS NULL;

CREATE INDEX IF NOT EXISTS idx_daily_expenses_store
  ON public.daily_expenses (store_id, expense_date);

-- Backfill: duplikasi kategori global lama ke SETIAP toko
INSERT INTO public.expense_categories (name, icon, is_default, store_id)
SELECT c.name, c.icon, COALESCE(c.is_default, FALSE), s.id
FROM public.expense_categories c
CROSS JOIN public.stores s
WHERE c.store_id IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.expense_categories e
    WHERE e.store_id = s.id AND e.name = c.name
  );

-- Re-point pengeluaran lama ke kategori milik toko masing-masing
UPDATE public.daily_expenses de
SET category_id = owned.id
FROM public.expense_categories legacy, public.expense_categories owned
WHERE de.category_id = legacy.id
  AND legacy.store_id IS NULL
  AND owned.store_id = de.store_id
  AND owned.name = legacy.name;

-- Hapus kategori global yang sudah tidak dipakai
DELETE FROM public.expense_categories c
WHERE c.store_id IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.daily_expenses de WHERE de.category_id = c.id
  );

-- Trigger auto-inject store_id saat INSERT kategori
CREATE OR REPLACE FUNCTION public.set_expense_category_store_id()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.store_id IS NULL THEN
    NEW.store_id := public.current_store_id();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_expense_category_store_id ON public.expense_categories;
CREATE TRIGGER trg_expense_category_store_id
  BEFORE INSERT ON public.expense_categories
  FOR EACH ROW
  EXECUTE FUNCTION public.set_expense_category_store_id();

-- ── 6. TRIGGER OTOMATIS store_id (produk & transaksi) ──
CREATE OR REPLACE FUNCTION public.set_store_id_from_profile()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.store_id IS NULL THEN
      NEW.store_id := public.current_store_id();
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    NEW.store_id := COALESCE(NEW.store_id, OLD.store_id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_products_store_id ON public.products;
CREATE TRIGGER set_products_store_id
  BEFORE INSERT OR UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

DROP TRIGGER IF EXISTS set_transactions_store_id ON public.transactions;
CREATE TRIGGER set_transactions_store_id
  BEFORE INSERT OR UPDATE ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

CREATE OR REPLACE FUNCTION public.set_daily_expense_store_id()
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

DROP TRIGGER IF EXISTS trg_set_daily_expense_store_id ON public.daily_expenses;
CREATE TRIGGER trg_set_daily_expense_store_id
  BEFORE INSERT ON public.daily_expenses
  FOR EACH ROW
  EXECUTE FUNCTION public.set_daily_expense_store_id();

-- ============================================================================
-- 7. RLS STRICT — DATA TOKO A TIDAK BISA DIBACA TOKO B
-- ============================================================================

-- PURGE SEMUA POLICY lama pada tabel operasional. Policy bersifat OR, jadi
-- satu policy permisif yang tertinggal cukup untuk membocorkan data toko lain.
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN (
        'stores', 'products', 'transactions', 'transaction_items',
        'expense_categories', 'daily_expenses'
      )
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', r.policyname, r.tablename);
  END LOOP;
END;
$$;

-- ── 7.1 stores ──
ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Owner can view own store"      ON public.stores;
DROP POLICY IF EXISTS "Owner can update own store"    ON public.stores;
DROP POLICY IF EXISTS "Store can view own store"      ON public.stores;
DROP POLICY IF EXISTS "Store can update own store"    ON public.stores;
DROP POLICY IF EXISTS "Store can own store"           ON public.stores;
DROP POLICY IF EXISTS "Public can view stores"        ON public.stores;
DROP POLICY IF EXISTS "Enable read access for all"    ON public.stores;

CREATE POLICY "Store can view own store"
  ON public.stores FOR SELECT TO authenticated
  USING (owner_id = auth.uid() OR id = public.current_store_id());

CREATE POLICY "Store can own store"
  ON public.stores FOR UPDATE TO authenticated
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

CREATE POLICY "Store can create own store"
  ON public.stores FOR INSERT TO authenticated
  WITH CHECK (owner_id = auth.uid());

-- ── 7.2 products (STRICT, tanpa OR) ──
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own products"      ON public.products;
DROP POLICY IF EXISTS "Users can view store products"    ON public.products;
DROP POLICY IF EXISTS "Users can create store products"  ON public.products;
DROP POLICY IF EXISTS "Users can update store products"  ON public.products;
DROP POLICY IF EXISTS "Users can delete store products"  ON public.products;
DROP POLICY IF EXISTS "Store can view products"          ON public.products;
DROP POLICY IF EXISTS "Store can create products"        ON public.products;
DROP POLICY IF EXISTS "Store can update products"        ON public.products;
DROP POLICY IF EXISTS "Store can delete products"        ON public.products;

CREATE POLICY "Store can view products"
  ON public.products FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

CREATE POLICY "Store can create products"
  ON public.products FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can update products"
  ON public.products FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can delete products"
  ON public.products FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- ── 7.3 transactions (STRICT) — INSERT hanya via RPC SECURITY DEFINER ──
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own transactions"      ON public.transactions;
DROP POLICY IF EXISTS "Users can view store transactions"    ON public.transactions;
DROP POLICY IF EXISTS "Users can create transactions"        ON public.transactions;
DROP POLICY IF EXISTS "Users can create own transactions"    ON public.transactions;
DROP POLICY IF EXISTS "Users can update store transactions"  ON public.transactions;
DROP POLICY IF EXISTS "Users can update own transactions"    ON public.transactions;
DROP POLICY IF EXISTS "Store can view transactions"          ON public.transactions;
DROP POLICY IF EXISTS "Store can update transactions"        ON public.transactions;

CREATE POLICY "Store can view transactions"
  ON public.transactions FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

CREATE POLICY "Store can update transactions"
  ON public.transactions FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

-- ── 7.4 transaction_items (STRICT, via parent) ──
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own transaction items"     ON public.transaction_items;
DROP POLICY IF EXISTS "Users can view store transaction items"   ON public.transaction_items;
DROP POLICY IF EXISTS "Users can create transaction items"       ON public.transaction_items;
DROP POLICY IF EXISTS "Store can view transaction items"         ON public.transaction_items;

CREATE POLICY "Store can view transaction items"
  ON public.transaction_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_items.transaction_id
        AND t.store_id = public.current_store_id()
    )
  );

-- ── 7.5 expense_categories (STRICT) ──
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can insert categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Allow read access for all users"         ON public.expense_categories;
DROP POLICY IF EXISTS "Store can view categories"               ON public.expense_categories;
DROP POLICY IF EXISTS "Store can create categories"             ON public.expense_categories;
DROP POLICY IF EXISTS "Store can update categories"             ON public.expense_categories;
DROP POLICY IF EXISTS "Store can delete categories"             ON public.expense_categories;

CREATE POLICY "Store can view categories"
  ON public.expense_categories FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

CREATE POLICY "Store can create categories"
  ON public.expense_categories FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can update categories"
  ON public.expense_categories FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can delete categories"
  ON public.expense_categories FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- ── 7.6 daily_expenses (STRICT, tanpa celah created_by) ──
ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view store expenses"      ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can create store expenses"    ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can update store expenses"    ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can delete store expenses"    ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can view own expenses"        ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can view expenses"            ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can create expenses"          ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can update expenses"          ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can delete expenses"          ON public.daily_expenses;

CREATE POLICY "Store can view expenses"
  ON public.daily_expenses FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

CREATE POLICY "Store can create expenses"
  ON public.daily_expenses FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can update expenses"
  ON public.daily_expenses FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can delete expenses"
  ON public.daily_expenses FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- ── 7.7 employees & attendance_records: buang policy lama berbasis created_by ──
DROP POLICY IF EXISTS "Users can view own employees"  ON public.employees;
DROP POLICY IF EXISTS "Users can view own attendance" ON public.attendance_records;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
             WHERE table_schema = 'public' AND table_name = 'employees' AND column_name = 'store_id') THEN
    EXECUTE 'ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY';
    EXECUTE 'DROP POLICY IF EXISTS "Store can view employees" ON public.employees';
    EXECUTE 'CREATE POLICY "Store can view employees" ON public.employees FOR SELECT TO authenticated USING (store_id = public.current_store_id())';
  END IF;

  IF EXISTS (SELECT 1 FROM information_schema.columns
             WHERE table_schema = 'public' AND table_name = 'attendance_records' AND column_name = 'store_id') THEN
    EXECUTE 'ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY';
    EXECUTE 'DROP POLICY IF EXISTS "Store can view attendance" ON public.attendance_records';
    EXECUTE 'CREATE POLICY "Store can view attendance" ON public.attendance_records FOR SELECT TO authenticated USING (store_id = public.current_store_id())';
  END IF;
END;
$$;

-- ============================================================================
-- 8. RPC create_transaction_with_items — OTORITAS SERVER + STOK BERSYARAT
-- ============================================================================

-- Hapus semua versi overload lama
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB);
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT);
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, BIGINT, TEXT, UUID, JSONB);
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, BIGINT, TEXT, UUID, JSONB, BIGINT, BOOLEAN, TEXT);

CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB,
  p_discount_amount INTEGER DEFAULT 0,
  p_is_tax_exempt BOOLEAN DEFAULT FALSE,
  p_tax_exempt_reason TEXT DEFAULT NULL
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
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_product_id UUID;
  v_qty INTEGER;
  v_item_discount INTEGER;
  v_db_name TEXT;
  v_db_price INTEGER;
  v_track_stock BOOLEAN;
  v_current_stock INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_taxable_base INTEGER;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_final_tax_exempt BOOLEAN := FALSE;
  v_final_tax_exempt_reason TEXT;
  v_built_items JSONB := '[]'::jsonb;
BEGIN
  -- ── Otentikasi ──
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- ── Data toko, pajak, dan status inventaris (STRICT dari profil) ──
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

  -- ── Iterasi item: harga dari database, lookup produk STRICT per toko ──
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

    -- Lookup produk milik toko ini. TIDAK ADA fallback: bukan produk toko
    -- sendiri berarti tidak ditemukan.
    SELECT pr.name, pr.price, pr.track_stock
    INTO v_db_name, v_db_price, v_track_stock
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk % tidak ditemukan atau bukan milik toko ini', v_product_id;
    END IF;

    IF v_item_discount > (v_qty * v_db_price) THEN
      RAISE EXCEPTION 'Diskon item (%) melebihi subtotal produk (%) untuk %',
                      v_item_discount, (v_qty * v_db_price), v_db_name;
    END IF;

    -- ── Pemotongan stok BERSYARAT ──
    -- Hanya jika toko mengaktifkan inventaris DAN produk melacak stok.
    IF v_inventory_enabled AND COALESCE(v_track_stock, FALSE) THEN
      SELECT pr.current_stock INTO v_current_stock
      FROM public.products pr
      WHERE pr.id = v_product_id AND pr.store_id = v_store
      FOR UPDATE;

      IF v_current_stock IS NULL OR v_current_stock < v_qty THEN
        RAISE EXCEPTION 'Stok tidak cukup untuk produk % (sisa: %)',
                        v_db_name, COALESCE(v_current_stock, 0);
      END IF;

      UPDATE public.products
      SET current_stock = current_stock - v_qty
      WHERE id = v_product_id AND store_id = v_store;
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

  -- ── Validasi diskon transaksi & basis kena pajak ──
  IF p_discount_amount > v_items_sum THEN
    RAISE EXCEPTION 'Diskon transaksi (%) melebihi total subtotal item (%)', p_discount_amount, v_items_sum;
  END IF;

  v_taxable_base := GREATEST(0, v_items_sum - p_discount_amount);

  -- ── Perhitungan pajak ──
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

  -- ── Simpan transaksi ──
  INSERT INTO public.transactions (
    invoice_number, subtotal, discount_amount, tax_amount, total_amount,
    payment_method, cashier_id, store_id, status,
    is_tax_exempt, tax_exempt_reason
  )
  VALUES (
    p_invoice_number, v_items_sum, p_discount_amount, v_tax, v_total,
    p_payment_method, v_uid, v_store, 'completed',
    v_final_tax_exempt, v_final_tax_exempt_reason
  )
  RETURNING id INTO v_transaction_id;

  -- ── Simpan item transaksi ──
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

  -- ── Return hasil transaksi lengkap ──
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

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) TO authenticated;

-- ============================================================================
-- 9. RPC void_transaction — RESTORE STOK BERSYARAT
-- ============================================================================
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
  v_uid UUID;
  v_store UUID;
  v_inventory_enabled BOOLEAN;
  v_row public.transactions%ROWTYPE;
  v_item RECORD;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  IF p_transaction_id IS NULL THEN
    RAISE EXCEPTION 'ID transaksi wajib diisi';
  END IF;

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

  SELECT COALESCE(inventory_enabled, FALSE)
  INTO v_inventory_enabled
  FROM public.stores
  WHERE id = v_store;

  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = NULLIF(btrim(COALESCE(p_reason, '')), '')
  WHERE id = p_transaction_id;

  -- Restore stok hanya jika toko & produk mengaktifkan pelacakan stok
  IF COALESCE(v_inventory_enabled, FALSE) THEN
    FOR v_item IN
      SELECT product_id, quantity
      FROM public.transaction_items
      WHERE transaction_id = p_transaction_id
    LOOP
      UPDATE public.products
      SET current_stock = current_stock + v_item.quantity
      WHERE id = v_item.product_id
        AND store_id = v_store
        AND track_stock = TRUE;
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;

-- ── SELESAI ──
