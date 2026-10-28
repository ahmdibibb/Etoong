-- ============================================================================
-- ETOONG POS — COMPLETE MASTER SCHEMA FOR FRESH DATABASE SETUP
-- ============================================================================
-- File: supabase/complete_fresh_setup.sql
--
-- Jalankan file ini SEKALI di SQL Editor pada project Supabase baru yang masih KOSONG.
-- File ini sudah mencakup 100% dari:
-- 1. Tabel Master: profiles, stores, products, transactions, transaction_items
-- 2. Modul Rekap Kas: expense_categories, daily_expenses
-- 3. Modul Absensi: employees (PIN hashed), attendance_records
-- 4. Semua Trigger Otomatis: Auto-signup store, timestamps, store_id auto-assign
-- 5. Semua Fungsi RPC: create_transaction_with_items, void_transaction,
--    get_daily_summaries, verify_employee_pin, create_employee, clock_in, clock_out
-- 6. Strict Tenant Isolation RLS: Data toko A tidak bisa dibaca toko B
-- ============================================================================

-- ── 0. EKSTENSI CRYPTO ──
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- ── 1. PROFILES & STORES ──
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL DEFAULT '',
  email TEXT NOT NULL DEFAULT '',
  store_id UUID,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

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

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS fk_profiles_store,
  ADD CONSTRAINT fk_profiles_store FOREIGN KEY (store_id) REFERENCES public.stores(id) ON DELETE SET NULL;

-- Helper: current_store_id()
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

-- Trigger: auto link profile & store on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    COALESCE(NEW.email, '')
  )
  ON CONFLICT (id) DO UPDATE
    SET full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
        email = COALESCE(EXCLUDED.email, profiles.email);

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

-- ── 2. PRODUCTS ──
CREATE TABLE IF NOT EXISTS public.products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'Makanan',
  price INTEGER NOT NULL CHECK (price >= 0),
  description TEXT,
  current_stock INTEGER NOT NULL DEFAULT 0,
  track_stock BOOLEAN NOT NULL DEFAULT FALSE,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_products_store ON public.products(store_id);
CREATE INDEX IF NOT EXISTS idx_products_store_stock ON public.products(store_id, current_stock);

CREATE OR REPLACE FUNCTION public.set_products_store_id()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.store_id IS NULL THEN
    NEW.store_id := public.current_store_id();
  END IF;
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_products_store_id ON public.products;
CREATE TRIGGER set_products_store_id
  BEFORE INSERT OR UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.set_products_store_id();

-- ── 3. TRANSACTIONS & ITEMS ──
CREATE TABLE IF NOT EXISTS public.transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  invoice_number TEXT NOT NULL UNIQUE,
  total_amount INTEGER NOT NULL CHECK (total_amount >= 0),
  subtotal INTEGER NOT NULL DEFAULT 0,
  discount_amount INTEGER NOT NULL DEFAULT 0,
  tax_amount INTEGER NOT NULL DEFAULT 0,
  payment_method TEXT NOT NULL,
  cashier_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  status TEXT NOT NULL DEFAULT 'completed',
  is_tax_exempt BOOLEAN DEFAULT FALSE,
  tax_exempt_reason TEXT,
  voided_at TIMESTAMPTZ,
  voided_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  void_reason TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_transactions_store ON public.transactions(store_id);
CREATE INDEX IF NOT EXISTS idx_transactions_status ON public.transactions(store_id, status);

CREATE TABLE IF NOT EXISTS public.transaction_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id UUID NOT NULL REFERENCES public.transactions(id) ON DELETE CASCADE,
  product_id UUID REFERENCES public.products(id) ON DELETE SET NULL,
  product_name TEXT NOT NULL,
  product_price INTEGER NOT NULL CHECK (product_price >= 0),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  discount_amount INTEGER NOT NULL DEFAULT 0,
  subtotal INTEGER NOT NULL CHECK (subtotal >= 0)
);

CREATE INDEX IF NOT EXISTS idx_transaction_items_tx ON public.transaction_items(transaction_id);

-- ── 4. EXPENSE CATEGORIES & DAILY EXPENSES ──
CREATE TABLE IF NOT EXISTS public.expense_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  icon TEXT,
  is_default BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_expense_categories_name_per_store
  ON public.expense_categories (store_id, name);
CREATE INDEX IF NOT EXISTS idx_expense_categories_store
  ON public.expense_categories (store_id);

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

DROP TRIGGER IF EXISTS trg_set_expense_category_store_id ON public.expense_categories;
CREATE TRIGGER trg_set_expense_category_store_id
  BEFORE INSERT ON public.expense_categories
  FOR EACH ROW
  EXECUTE FUNCTION public.set_expense_category_store_id();

CREATE TABLE IF NOT EXISTS public.daily_expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  expense_date DATE NOT NULL,
  category_id UUID REFERENCES public.expense_categories(id) ON DELETE RESTRICT,
  amount INTEGER NOT NULL CHECK (amount > 0),
  description TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_daily_expenses_store
  ON public.daily_expenses (store_id, expense_date);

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

-- Guard: hanya pengeluaran hari ini (WIB) yang boleh diubah/dihapus
CREATE OR REPLACE FUNCTION public.guard_expense_today()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::date;
BEGIN
  IF TG_OP = 'UPDATE' OR TG_OP = 'DELETE' THEN
    IF OLD.expense_date < v_today THEN
      RAISE EXCEPTION 'Pengeluaran masa lalu tidak dapat diubah atau dihapus';
    END IF;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_expense_today ON public.daily_expenses;
CREATE TRIGGER trg_guard_expense_today
  BEFORE UPDATE OR DELETE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.guard_expense_today();

-- ── 5. EMPLOYEES & ATTENDANCE ──
CREATE TABLE IF NOT EXISTS public.employees (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  pin_hash TEXT NOT NULL DEFAULT '',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_employees_store ON public.employees(store_id);

CREATE TABLE IF NOT EXISTS public.attendance_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID REFERENCES public.stores(id) ON DELETE CASCADE,
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  clock_in TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  clock_out TIMESTAMPTZ,
  date DATE NOT NULL DEFAULT CURRENT_DATE,
  status TEXT NOT NULL DEFAULT 'Hadir',
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_attendance_records_store_emp
  ON public.attendance_records(store_id, employee_id, clock_in);

-- ── 6. ROW LEVEL SECURITY (RLS) — STRICT TENANT ISOLATION ──
ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;

-- Stores
CREATE POLICY "Store can view own store" ON public.stores FOR SELECT TO authenticated
  USING (owner_id = auth.uid() OR id = public.current_store_id());
CREATE POLICY "Store can update own store" ON public.stores FOR UPDATE TO authenticated
  USING (owner_id = auth.uid()) WITH CHECK (owner_id = auth.uid());
CREATE POLICY "Store can create own store" ON public.stores FOR INSERT TO authenticated
  WITH CHECK (owner_id = auth.uid());

-- Profiles
CREATE POLICY "Users can view own profile" ON public.profiles FOR SELECT TO authenticated
  USING (auth.uid() = id);
CREATE POLICY "Users can update own profile" ON public.profiles FOR UPDATE TO authenticated
  USING (auth.uid() = id);

-- Products
CREATE POLICY "Store can view products" ON public.products FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Store can create products" ON public.products FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() OR (store_id IS NULL AND public.current_store_id() IS NOT NULL));
CREATE POLICY "Store can update products" ON public.products FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id()) WITH CHECK (store_id = public.current_store_id());
CREATE POLICY "Store can delete products" ON public.products FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- Transactions & Items
CREATE POLICY "Store can view transactions" ON public.transactions FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Store can create transactions" ON public.transactions FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() OR (store_id IS NULL AND public.current_store_id() IS NOT NULL));
CREATE POLICY "Store can update transactions" ON public.transactions FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id()) WITH CHECK (store_id = public.current_store_id());

CREATE POLICY "Store can view transaction items" ON public.transaction_items FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.transactions t
    WHERE t.id = transaction_id AND t.store_id = public.current_store_id()
  ));
CREATE POLICY "Store can insert transaction items" ON public.transaction_items FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.transactions t
    WHERE t.id = transaction_id AND t.store_id = public.current_store_id()
  ));

-- Expense Categories & Daily Expenses
CREATE POLICY "Store can view categories" ON public.expense_categories FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Store can create categories" ON public.expense_categories FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() OR (store_id IS NULL AND public.current_store_id() IS NOT NULL));
CREATE POLICY "Store can update categories" ON public.expense_categories FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id()) WITH CHECK (store_id = public.current_store_id());
CREATE POLICY "Store can delete categories" ON public.expense_categories FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

CREATE POLICY "Store can view expenses" ON public.daily_expenses FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Store can create expenses" ON public.daily_expenses FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() OR (store_id IS NULL AND public.current_store_id() IS NOT NULL));
CREATE POLICY "Store can update expenses" ON public.daily_expenses FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id()) WITH CHECK (store_id = public.current_store_id());
CREATE POLICY "Store can delete expenses" ON public.daily_expenses FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- Employees & Attendance
CREATE POLICY "Store can view employees" ON public.employees FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Store can update employees" ON public.employees FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Store can view attendance" ON public.attendance_records FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

-- ── 7. RPC: create_transaction_with_items (V3 AKTIF) ──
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

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %. Harus Cash, EDC, atau Transfer.', p_payment_method;
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Daftar item harus berupa array JSON';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaksi harus memiliki minimal 1 item';
  END IF;

  IF COALESCE(p_discount_amount, 0) < 0 THEN
    RAISE EXCEPTION 'Nominal diskon tidak boleh negatif';
  END IF;

  -- Iterasi & verifikasi item langsung ke database (Anti Price Tampering & Stok)
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    v_product_id := (v_item->>'product_id')::UUID;
    v_qty := (v_item->>'quantity')::INTEGER;
    v_item_discount := COALESCE((v_item->>'discount_amount')::INTEGER, 0);

    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Item transaksi wajib menyertakan product_id yang valid';
    END IF;

    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas produk harus lebih besar dari 0';
    END IF;

    IF v_item_discount < 0 THEN
      RAISE EXCEPTION 'Diskon per item tidak boleh negatif';
    END IF;

    SELECT name, price, COALESCE(track_stock, FALSE), COALESCE(current_stock, 0)
    INTO v_db_name, v_db_price, v_track_stock, v_current_stock
    FROM public.products
    WHERE id = v_product_id
      AND store_id = v_store
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk tidak ditemukan atau bukan milik toko ini (ID: %)', v_product_id;
    END IF;

    -- Validasi stok hanya jika fitur inventaris toko ON & produk ditandai track_stock = TRUE
    IF v_inventory_enabled AND v_track_stock THEN
      IF v_current_stock < v_qty THEN
        RAISE EXCEPTION 'Stok tidak mencukupi untuk % (sisa %, diminta %)',
          v_db_name, v_current_stock, v_qty;
      END IF;

      UPDATE public.products
      SET current_stock = current_stock - v_qty
      WHERE id = v_product_id;
    END IF;

    v_line_sub := (v_db_price * v_qty) - v_item_discount;
    IF v_line_sub < 0 THEN
      v_line_sub := 0;
    END IF;

    v_items_sum := v_items_sum + v_line_sub;

    v_built_items := v_built_items || jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'discount_amount', v_item_discount,
      'subtotal', v_line_sub
    );
  END LOOP;

  IF p_discount_amount > v_items_sum THEN
    RAISE EXCEPTION 'Diskon transaksi (%) melebihi subtotal item (%)', p_discount_amount, v_items_sum;
  END IF;

  v_taxable_base := v_items_sum;

  IF v_tax_enabled THEN
    IF p_is_tax_exempt THEN
      v_final_tax_exempt := TRUE;
      v_final_tax_exempt_reason := NULLIF(btrim(COALESCE(p_tax_exempt_reason, '')), '');
      IF v_final_tax_exempt_reason IS NULL THEN
        RAISE EXCEPTION 'Alasan bebas pajak wajib diisi jika transaksi bebas pajak';
      END IF;
      v_tax := 0;
    ELSE
      v_tax := ROUND(v_taxable_base * (v_tax_rate / 100.0));
    END IF;
  ELSE
    v_tax := 0;
    v_final_tax_exempt := FALSE;
    v_final_tax_exempt_reason := NULL;
  END IF;

  v_total := (v_items_sum - p_discount_amount) + v_tax;
  IF v_total < 0 THEN
    v_total := 0;
  END IF;

  INSERT INTO public.transactions (
    store_id,
    invoice_number,
    total_amount,
    subtotal,
    discount_amount,
    tax_amount,
    payment_method,
    cashier_id,
    status,
    is_tax_exempt,
    tax_exempt_reason
  )
  VALUES (
    v_store,
    p_invoice_number,
    v_total,
    v_items_sum,
    p_discount_amount,
    v_tax,
    p_payment_method,
    v_uid,
    'completed',
    v_final_tax_exempt,
    v_final_tax_exempt_reason
  )
  RETURNING id INTO v_transaction_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(v_built_items)
  LOOP
    INSERT INTO public.transaction_items (
      transaction_id,
      product_id,
      product_name,
      product_price,
      quantity,
      discount_amount,
      subtotal
    )
    VALUES (
      v_transaction_id,
      (v_item->>'product_id')::UUID,
      v_item->>'product_name',
      (v_item->>'product_price')::INTEGER,
      (v_item->>'quantity')::INTEGER,
      (v_item->>'discount_amount')::INTEGER,
      (v_item->>'subtotal')::INTEGER
    );
  END LOOP;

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

-- ── 8. RPC: void_transaction ──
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

  -- Restore stok jika inventaris toko aktif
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

-- ── 9. RPC: get_daily_summaries ──
CREATE OR REPLACE FUNCTION public.get_daily_summaries(p_days INTEGER DEFAULT 7)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_store UUID;
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::date;
  v_days INTEGER;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));

  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::jsonb)
    FROM (
      SELECT
        d.day::date AS day,
        jsonb_build_object(
          'date', d.day::date,
          'total_income', COALESCE(t.income, 0),
          'total_tax', COALESCE(t.tax, 0),
          'gross_total', COALESCE(t.gross, 0),
          'total_expenses', COALESCE(e.expense, 0),
          'net_profit', COALESCE(t.income, 0) - COALESCE(e.expense, 0),
          'transaction_count', COALESCE(t.cnt, 0)
        ) AS row_data
      FROM generate_series(
             v_today - (v_days - 1),
             v_today,
             INTERVAL '1 day'
           ) AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', created_at))::date AS day,
          SUM(COALESCE(subtotal, total_amount))::int AS income,
          SUM(COALESCE(tax_amount, 0))::int AS tax,
          SUM(total_amount)::int AS gross,
          COUNT(*)::int AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'completed'
          AND (timezone('Asia/Jakarta', created_at))::date >= v_today - (v_days - 1)
        GROUP BY 1
      ) t ON t.day = d.day::date
      LEFT JOIN (
        SELECT expense_date AS day, SUM(amount)::int AS expense
        FROM public.daily_expenses
        WHERE store_id = v_store
          AND expense_date >= v_today - (v_days - 1)
        GROUP BY 1
      ) e ON e.day = d.day::date
    ) s
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER) TO authenticated;

-- ── 10. RPC: EMPLOYEES & PIN ATTENDANCE ──
CREATE OR REPLACE FUNCTION public.verify_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_store UUID;
  v_hash TEXT;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT pin_hash INTO v_hash
  FROM public.employees
  WHERE id = p_employee_id
    AND store_id = v_store
    AND is_active = true;

  IF v_hash IS NULL THEN
    RETURN false;
  END IF;

  RETURN v_hash = crypt(p_pin, v_hash);
END;
$$;

REVOKE ALL ON FUNCTION public.verify_employee_pin(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.verify_employee_pin(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.verify_employee_pin(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_store UUID;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  UPDATE public.employees
  SET pin_hash = crypt(p_pin, gen_salt('bf'))
  WHERE id = p_employee_id
    AND store_id = v_store;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Employee not found in your store';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_employee(
  p_name TEXT,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_store UUID;
  v_id UUID;
  v_result JSONB;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF COALESCE(btrim(p_name), '') = '' THEN
    RAISE EXCEPTION 'Employee name is required';
  END IF;

  IF p_pin IS NULL OR length(p_pin) < 4 THEN
    RAISE EXCEPTION 'PIN must be at least 4 digits';
  END IF;

  INSERT INTO public.employees (name, pin_hash, is_active, store_id)
  VALUES (btrim(p_name), crypt(p_pin, gen_salt('bf')), true, v_store)
  RETURNING id INTO v_id;

  SELECT jsonb_build_object(
    'id', e.id,
    'name', e.name,
    'is_active', e.is_active,
    'created_at', e.created_at
  ) INTO v_result
  FROM public.employees e
  WHERE e.id = v_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID;
  v_today DATE;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.employees
    WHERE id = p_employee_id AND store_id = v_store AND is_active = true
  ) THEN
    RAISE EXCEPTION 'Employee not found or inactive';
  END IF;

  v_today := (now() AT TIME ZONE 'Asia/Jakarta')::date;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND ar.store_id = v_store
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing;
  END IF;

  INSERT INTO public.attendance_records (employee_id, store_id, clock_in)
  VALUES (p_employee_id, v_store, now())
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.employee_clock_in(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.employee_clock_in(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_record_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID;
  v_result JSONB;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  UPDATE public.attendance_records
  SET clock_out = now()
  WHERE id = p_record_id
    AND store_id = v_store
    AND clock_out IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record not found, not in your store, or already clocked out';
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = p_record_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.employee_clock_out(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID) TO authenticated;

-- ============================================================================
-- SELESAI — Database siap digunakan 100% untuk Etoong POS
-- ============================================================================
