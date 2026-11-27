-- ============================================================
-- ETOONG / KOPRAS — FRESH INSTALL SNAPSHOT
--   (Phase 1 + Phase 2 + Phase 3 Foundation/Expand/Enforce + Phase 4 + Phase 5)
-- Dihasilkan & diverifikasi oleh supabase/tests/build_fresh_setup.mjs
-- Sumber kebenaran: supabase/migrations/ + supabase/archive/legacy_sql/ (urutan di bawah).
-- Stage 3 Enforce sudah menjadi migration aktif terakhir dan termasuk snapshot ini.
-- Jalankan SEKALI pada project Supabase baru di SQL Editor.
-- ============================================================
--
-- Urutan file sumber:
-- 01. schema.sql
-- 02. archive/legacy_sql/create_kalkulasi_tables.sql
-- 03. archive/legacy_sql/add_tax_store_expense_guards.sql
-- 04. archive/legacy_sql/add_transfer_payment_method.sql
-- 05. archive/legacy_sql/fix_missing_subtotal_tax_columns.sql
-- 06. archive/legacy_sql/phase3_discount_tax_exempt_void.sql
-- 07. archive/legacy_sql/fix_security_audit_final.sql
-- 08. archive/legacy_sql/harden_pricing_tax_void.sql
-- 09. archive/legacy_sql/harden_create_transaction_rpc.sql
-- 10. archive/legacy_sql/create_attendance_tables.sql
-- 11. archive/legacy_sql/secure_employee_pin.sql
-- 12. archive/legacy_sql/lock_expense_categories.sql
-- 13. archive/legacy_sql/prepare_stock_opname.sql
-- 14. archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql
-- 15. archive/legacy_sql/create_stock_opname_tables.sql
-- 16. migrations/20261102000000_phase1_business_onboarding.sql
-- 17. migrations/20261102000100_phase1_require_legacy_business_profile.sql
-- 18. migrations/20261103000000_phase2_01_rbac.sql
-- 19. migrations/20261103000100_phase2_01b_member_backfill.sql
-- 20. migrations/20261103000200_phase2_02_product_metadata.sql
-- 21. migrations/20261103000300_phase2_03_stock_ledger.sql
-- 22. migrations/20261103000400_phase2_04_purchasing.sql
-- 23. migrations/20261103000500_phase2_05_stock_opname.sql
-- 24. migrations/20261103000600_phase2_06_cash_shift.sql
-- 25. migrations/20261104000000_phase3_01_saved_orders.sql
-- 26. migrations/20261105000000_phase3_02_saved_order_checkout_hardening.sql
-- 27. migrations/20261106000000_phase0_security_readiness.sql
-- 28. migrations/20261106000100_phase1b_saved_order_sync.sql
-- 29. migrations/20261106000200_phase2_organization_multibranch.sql
-- 30. migrations/20261108000000_phase2_07_security_forward_fix.sql
-- 31. migrations/20261109000000_phase3_register_foundation.sql
-- 32. migrations/20261109000100_phase3_register_expand.sql
-- 33. migrations/20261111000000_phase4_product_categories.sql
-- 34. migrations/20261112000000_phase5_employees_attendance.sql
-- 35. migrations/20261112000100_phase3_register_enforce.sql
-- 36. migrations/20261113000000_phase2_08_financial_ledger.sql
-- 37. migrations/20261113000100_phase2_09_financial_reports.sql
-- 38. migrations/20261114000000_phase2_10_shift_correction_and_expense_source.sql
-- 39. migrations/20261115000000_phase2_11_data_hardening.sql
-- 40. migrations/20261116000000_phase2_12_pin_server_side.sql
-- 41. migrations/20261117000000_phase2_13_shift_close_report.sql
-- 42. migrations/20261118000000_phase2_14_role_enforcement.sql
-- 43. migrations/20261119000000_phase2_15_employee_accounts.sql
-- 44. migrations/20261120000000_phase2_16_registered_devices.sql
-- 45. migrations/20261121000000_phase2_17_auto_lock_grant.sql
-- 46. migrations/20261122000000_phase2_18_business_types.sql
-- 47. migrations/20261123000000_phase2_19_product_lifecycle.sql
-- 48. migrations/20261124000000_phase2_20_default_pin.sql
-- 49. migrations/20261125000000_phase2_21_ensure_owner_pin_grant.sql
-- 50. migrations/20261126000000_phase2_22_device_auto_register.sql
-- 51. migrations/20261127000000_phase2_23_device_supervisor_flag.sql
-- 52. migrations/20261128000000_phase2_24_shared_register_shift.sql
-- 53. migrations/20261129000000_phase2_25_register_opener_guard.sql
-- 54. migrations/20261130000000_phase2_26_employee_profile_details.sql
--
-- ============================================================


-- ================= schema.sql =================

-- ============================================
-- ETOONG POS - Supabase Database Schema
-- ============================================

-- 1. Profiles table (auto-created on user signup)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  email TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Products table
CREATE TABLE IF NOT EXISTS public.products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  category TEXT NOT NULL CHECK (category IN ('Makanan', 'Minuman', 'Snack')),
  price INTEGER NOT NULL CHECK (price >= 0),
  description TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Transactions table
CREATE TABLE IF NOT EXISTS public.transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_number TEXT NOT NULL UNIQUE,
  total_amount INTEGER NOT NULL CHECK (total_amount >= 0),
  payment_method TEXT NOT NULL CHECK (payment_method IN ('Cash', 'EDC', 'Transfer')),
  cashier_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. Transaction Items table
CREATE TABLE IF NOT EXISTS public.transaction_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id UUID NOT NULL REFERENCES public.transactions(id) ON DELETE CASCADE,
  product_id UUID REFERENCES public.products(id) ON DELETE SET NULL,
  product_name TEXT NOT NULL,
  product_price INTEGER NOT NULL,
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  subtotal INTEGER NOT NULL CHECK (subtotal >= 0)
);

-- ============================================
-- INDEXES
-- ============================================
CREATE INDEX IF NOT EXISTS idx_products_category ON public.products(category);
CREATE INDEX IF NOT EXISTS idx_products_created_by ON public.products(created_by);
CREATE INDEX IF NOT EXISTS idx_transactions_cashier ON public.transactions(cashier_id);
CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON public.transactions(created_at);
CREATE INDEX IF NOT EXISTS idx_transactions_payment_method ON public.transactions(payment_method);
CREATE INDEX IF NOT EXISTS idx_transaction_items_transaction ON public.transaction_items(transaction_id);

-- ============================================
-- TRIGGER: Auto-update updated_at on products
-- ============================================
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_products_updated_at
  BEFORE UPDATE ON public.products
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();

-- ============================================
-- TRIGGER: Auto-create profile on signup
-- ============================================
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    NEW.email
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- ============================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================

-- Enable RLS
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;

-- Profiles: users can read/update their own profile
CREATE POLICY "Users can view own profile" ON public.profiles
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can update own profile" ON public.profiles
  FOR UPDATE USING (auth.uid() = id);

-- Products: users can only CRUD their own products
CREATE POLICY "Users can view own products" ON public.products
  FOR SELECT TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can create own products" ON public.products
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);

CREATE POLICY "Users can update own products" ON public.products
  FOR UPDATE TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can delete own products" ON public.products
  FOR DELETE TO authenticated USING (auth.uid() = created_by);

-- Transactions: users can only see/create their own transactions
CREATE POLICY "Users can view own transactions" ON public.transactions
  FOR SELECT TO authenticated USING (auth.uid() = cashier_id);

CREATE POLICY "Users can create own transactions" ON public.transactions
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = cashier_id);

-- Transaction Items: users can only see items from their own transactions
CREATE POLICY "Users can view own transaction items" ON public.transaction_items
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_id AND t.cashier_id = auth.uid()
    )
  );

CREATE POLICY "Users can create transaction items" ON public.transaction_items
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_id AND t.cashier_id = auth.uid()
    )
  );

-- ================= archive/legacy_sql/create_kalkulasi_tables.sql =================

-- ============================================
-- KALKULASI HARIAN - Database Schema
-- ============================================

-- 1. Expense Categories table
CREATE TABLE IF NOT EXISTS public.expense_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  icon TEXT,
  is_default BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Daily Expenses table
CREATE TABLE IF NOT EXISTS public.daily_expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  expense_date DATE NOT NULL,
  category_id UUID NOT NULL REFERENCES public.expense_categories(id) ON DELETE RESTRICT,
  amount INTEGER NOT NULL CHECK (amount > 0),
  description TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================
-- INDEXES
-- ============================================
CREATE INDEX IF NOT EXISTS idx_daily_expenses_date ON public.daily_expenses(expense_date);
CREATE INDEX IF NOT EXISTS idx_daily_expenses_category ON public.daily_expenses(category_id);
CREATE INDEX IF NOT EXISTS idx_daily_expenses_created_by ON public.daily_expenses(created_by);

-- ============================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;

-- Expense Categories: all authenticated users can read
CREATE POLICY "Authenticated users can view categories" ON public.expense_categories
  FOR SELECT TO authenticated USING (true);

-- Only admins can modify categories (untuk sementara semua user bisa, nanti bisa disesuaikan)
CREATE POLICY "Authenticated users can insert categories" ON public.expense_categories
  FOR INSERT TO authenticated WITH CHECK (true);

CREATE POLICY "Authenticated users can update categories" ON public.expense_categories
  FOR UPDATE TO authenticated USING (true);

CREATE POLICY "Authenticated users can delete categories" ON public.expense_categories
  FOR DELETE TO authenticated USING (true);

-- Daily Expenses: users can only CRUD their own expenses
CREATE POLICY "Users can view own expenses" ON public.daily_expenses
  FOR SELECT TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can create own expenses" ON public.daily_expenses
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);

CREATE POLICY "Users can update own expenses" ON public.daily_expenses
  FOR UPDATE TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can delete own expenses" ON public.daily_expenses
  FOR DELETE TO authenticated USING (auth.uid() = created_by);

-- ============================================
-- DEFAULT DATA - Insert 2 default categories
-- ============================================
INSERT INTO public.expense_categories (name, icon, is_default)
VALUES 
  ('Belanja', '🛒', true),
  ('Lain-lain', '📦', true)
ON CONFLICT DO NOTHING;

-- ================= archive/legacy_sql/add_tax_store_expense_guards.sql =================

-- ============================================
-- Phase 2: tax snapshot, store isolation, expense date lock,
--          and aggregated daily summaries.
-- Run AFTER harden_create_transaction_rpc.sql
-- Timezone for "today": Asia/Jakarta
-- ============================================

-- ── 1. Persist subtotal + tax on transactions ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS subtotal INTEGER,
  ADD COLUMN IF NOT EXISTS tax_amount INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS store_id UUID;

UPDATE public.transactions
SET subtotal = COALESCE(subtotal, total_amount),
    tax_amount = COALESCE(tax_amount, 0)
WHERE subtotal IS NULL;

ALTER TABLE public.transactions
  ALTER COLUMN subtotal SET DEFAULT 0;

-- ── 2. Stores + profile.store_id ──
CREATE TABLE IF NOT EXISTS public.stores (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL DEFAULT 'Toko',
  owner_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

-- One store per existing profile (store id = profile id) so current
-- single-user data stays owned by the same person.
INSERT INTO public.stores (id, name, owner_id)
SELECT p.id,
       COALESCE(NULLIF(btrim(p.full_name), ''), 'Toko'),
       p.id
FROM public.profiles p
WHERE NOT EXISTS (SELECT 1 FROM public.stores s WHERE s.id = p.id);

UPDATE public.profiles
SET store_id = id
WHERE store_id IS NULL;

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

ALTER TABLE public.daily_expenses
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

UPDATE public.products
SET store_id = created_by
WHERE store_id IS NULL AND created_by IS NOT NULL;

UPDATE public.transactions
SET store_id = cashier_id
WHERE store_id IS NULL AND cashier_id IS NOT NULL;

UPDATE public.daily_expenses
SET store_id = created_by
WHERE store_id IS NULL AND created_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_products_store ON public.products(store_id);
CREATE INDEX IF NOT EXISTS idx_transactions_store ON public.transactions(store_id);
CREATE INDEX IF NOT EXISTS idx_daily_expenses_store ON public.daily_expenses(store_id);
CREATE INDEX IF NOT EXISTS idx_profiles_store ON public.profiles(store_id);

ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;

-- ── 3. current_store_id() ──
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

-- ── 4. Auto-fill store_id on insert ──
CREATE OR REPLACE FUNCTION public.set_store_id_from_profile()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.store_id IS NULL THEN
      NEW.store_id := public.current_store_id();
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    NEW.store_id := OLD.store_id;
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

DROP TRIGGER IF EXISTS set_expenses_store_id ON public.daily_expenses;
CREATE TRIGGER set_expenses_store_id
  BEFORE INSERT OR UPDATE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

-- ── 5. Signup: create store for new users ──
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
    NEW.email
  );

  INSERT INTO public.stores (id, name, owner_id)
  VALUES (
    NEW.id,
    COALESCE(NULLIF(btrim(NEW.raw_user_meta_data->>'full_name'), ''), 'Toko'),
    NEW.id
  );

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id;

  RETURN NEW;
END;
$$;

-- ── 6. Expense: force today (Jakarta) on insert; block delete of older days ──
CREATE OR REPLACE FUNCTION public.guard_expense_today()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::date;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.expense_date := v_today;
    IF NEW.created_by IS NULL THEN
      NEW.created_by := auth.uid();
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.expense_date <> v_today THEN
      RAISE EXCEPTION 'Hanya pengeluaran hari ini yang bisa dihapus';
    END IF;
    RETURN OLD;
  ELSIF TG_OP = 'UPDATE' THEN
    RAISE EXCEPTION 'Pengeluaran tidak bisa diubah';
  END IF;
  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS guard_expense_today ON public.daily_expenses;
CREATE TRIGGER guard_expense_today
  BEFORE INSERT OR UPDATE OR DELETE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.guard_expense_today();

-- ── 7. RLS: isolate by store, not by individual cashier ──
DROP POLICY IF EXISTS "Users can view own store" ON public.stores;
DROP POLICY IF EXISTS "Users can update own store" ON public.stores;
CREATE POLICY "Users can view own store" ON public.stores
  FOR SELECT TO authenticated
  USING (id = public.current_store_id());
CREATE POLICY "Users can update own store" ON public.stores
  FOR UPDATE TO authenticated
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
CREATE POLICY "Users can view own profile" ON public.profiles
  FOR SELECT TO authenticated USING (auth.uid() = id);

DROP POLICY IF EXISTS "Users can view own products" ON public.products;
DROP POLICY IF EXISTS "Users can create own products" ON public.products;
DROP POLICY IF EXISTS "Users can update own products" ON public.products;
DROP POLICY IF EXISTS "Users can delete own products" ON public.products;

CREATE POLICY "Users can view store products" ON public.products
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Users can create store products" ON public.products
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() AND created_by = auth.uid());
CREATE POLICY "Users can update store products" ON public.products
  FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Users can delete store products" ON public.products
  FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

DROP POLICY IF EXISTS "Users can view own transactions" ON public.transactions;
DROP POLICY IF EXISTS "Users can create own transactions" ON public.transactions;

CREATE POLICY "Users can view store transactions" ON public.transactions
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Users can create store transactions" ON public.transactions
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() AND cashier_id = auth.uid());

DROP POLICY IF EXISTS "Users can view own transaction items" ON public.transaction_items;
DROP POLICY IF EXISTS "Users can create transaction items" ON public.transaction_items;

CREATE POLICY "Users can view store transaction items" ON public.transaction_items
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_id AND t.store_id = public.current_store_id()
    )
  );
CREATE POLICY "Users can create store transaction items" ON public.transaction_items
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_id AND t.store_id = public.current_store_id()
    )
  );

DROP POLICY IF EXISTS "Users can view own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can create own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can update own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can delete own expenses" ON public.daily_expenses;

CREATE POLICY "Users can view store expenses" ON public.daily_expenses
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());
CREATE POLICY "Users can create store expenses" ON public.daily_expenses
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id() AND created_by = auth.uid());
CREATE POLICY "Users can delete store expenses" ON public.daily_expenses
  FOR DELETE TO authenticated
  USING (store_id = public.current_store_id());

-- ── 8. RPC: create transaction (tax snapshot + store_id) ──
CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_store UUID;
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_qty INTEGER;
  v_price INTEGER;
  v_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT store_id INTO v_store FROM public.profiles WHERE id = v_uid;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Store not found for user';
  END IF;

  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id does not match the authenticated user';
  END IF;

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Invalid payment method: %. Must be Cash, EDC, or Transfer.', p_payment_method;
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Items must be a JSON array';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaction must have at least one item.';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    v_qty := (v_item->>'quantity')::INTEGER;
    v_price := (v_item->>'product_price')::INTEGER;
    v_sub := (v_item->>'subtotal')::INTEGER;

    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Invalid item quantity';
    END IF;
    IF v_price IS NULL OR v_price < 0 THEN
      RAISE EXCEPTION 'Invalid item price';
    END IF;
    IF COALESCE(btrim(v_item->>'product_name'), '') = '' THEN
      RAISE EXCEPTION 'Item product_name is required';
    END IF;
    IF v_sub IS NULL OR v_sub <> (v_qty * v_price) THEN
      RAISE EXCEPTION 'Item subtotal mismatch';
    END IF;

    v_items_sum := v_items_sum + v_sub;
  END LOOP;

  IF p_total_amount IS NULL OR p_total_amount < v_items_sum THEN
    RAISE EXCEPTION 'Total amount cannot be less than items subtotal';
  END IF;
  IF p_total_amount > v_items_sum * 2 THEN
    RAISE EXCEPTION 'Total amount exceeds allowed tax bound';
  END IF;

  v_tax := p_total_amount - v_items_sum;

  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    v_tax,
    p_total_amount,
    p_payment_method,
    v_uid,
    v_store
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    NULLIF(item->>'product_id', '')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(p_items) AS item;

  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'subtotal', t.subtotal,
    'tax_amount', t.tax_amount,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'store_id', t.store_id,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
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

REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

-- ── 9. Aggregated daily summaries (1 round-trip) ──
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
    RAISE EXCEPTION 'Not authenticated';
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
          SUM(total_amount)::int AS income,
          COUNT(*)::int AS cnt
        FROM public.transactions
        WHERE store_id = v_store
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

-- ================= archive/legacy_sql/add_transfer_payment_method.sql =================

-- Migration: Add 'Transfer' to payment_method constraint
-- Date: 2026-04-28

-- Drop the old constraint
ALTER TABLE public.transactions 
DROP CONSTRAINT IF EXISTS transactions_payment_method_check;

-- Add new constraint with Transfer included
ALTER TABLE public.transactions 
ADD CONSTRAINT transactions_payment_method_check 
CHECK (payment_method IN ('Cash', 'EDC', 'Transfer'));

-- ================= archive/legacy_sql/fix_missing_subtotal_tax_columns.sql =================

-- =======================================================
-- FIX: Tambahkan kolom subtotal dan tax_amount yang hilang
-- pada tabel transactions
-- =======================================================

-- 1. Tambah kolom subtotal dan tax_amount ke tabel transactions
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS subtotal INTEGER DEFAULT 0,
  ADD COLUMN IF NOT EXISTS tax_amount INTEGER NOT NULL DEFAULT 0;

-- 2. Backfill nilai subtotal & tax_amount untuk transaksi lama (jika ada)
UPDATE public.transactions
SET subtotal = COALESCE(subtotal, total_amount),
    tax_amount = COALESCE(tax_amount, 0)
WHERE subtotal IS NULL OR subtotal = 0;

-- 3. Beri komentar dokumentasi kolom
COMMENT ON COLUMN public.transactions.subtotal IS 'Subtotal sebelum diskon transaksi dan pajak';
COMMENT ON COLUMN public.transactions.tax_amount IS 'Nominal pajak transaksi';

-- ================= archive/legacy_sql/phase3_discount_tax_exempt_void.sql =================

-- ============================================
-- Phase 3: Discount structure, server-side tax calculation,
--          tax exemption, and void mechanism
-- Run AFTER add_tax_store_expense_guards.sql
-- Timezone for "today": Asia/Jakarta
-- ============================================

-- ═══════════════════════════════════════════
-- BAGIAN 1: STRUKTUR DISKON
-- ═══════════════════════════════════════════

-- ── 1.1 Diskon per item di transaction_items ──
ALTER TABLE public.transaction_items
  ADD COLUMN IF NOT EXISTS discount_amount INTEGER NOT NULL DEFAULT 0;

-- Constraint: diskon tidak boleh negatif
DO $$
BEGIN
  ALTER TABLE public.transaction_items
    ADD CONSTRAINT transaction_items_discount_non_negative
    CHECK (discount_amount >= 0);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.transaction_items.discount_amount IS 
'Diskon per item dalam rupiah. Subtotal setelah diskon = (product_price - discount_amount) × quantity';

-- ── 1.2 Diskon per transaksi di transactions ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS discount_amount INTEGER NOT NULL DEFAULT 0;

-- Constraint: diskon tidak boleh negatif
DO $$
BEGIN
  ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_discount_non_negative
    CHECK (discount_amount >= 0);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.transactions.discount_amount IS 
'Diskon per transaksi dalam rupiah. Total = (subtotal - discount_amount) + tax_amount';

-- ═══════════════════════════════════════════
-- BAGIAN 2: PENGATURAN PAJAK & TAX EXEMPTION
-- ═══════════════════════════════════════════

-- ── 2.1 Tabel stores (jika belum ada) ──
CREATE TABLE IF NOT EXISTS public.stores (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL DEFAULT 'Toko',
  owner_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ── 2.2 Tambah store_id ke profiles (jika belum ada) ──
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

-- ── 2.3 Tambah store_id ke transactions (jika belum ada) ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS store_id UUID;

-- ── 2.4 Buat store untuk user yang belum punya ──
-- Hanya buat store jika profile belum punya store_id
DO $$
DECLARE
  v_profile RECORD;
BEGIN
  FOR v_profile IN 
    SELECT id, full_name 
    FROM public.profiles 
    WHERE store_id IS NULL
  LOOP
    -- Insert store dengan id = profile id
    INSERT INTO public.stores (id, name, owner_id)
    VALUES (
      v_profile.id,
      COALESCE(NULLIF(btrim(v_profile.full_name), ''), 'Toko'),
      v_profile.id
    )
    ON CONFLICT (id) DO NOTHING;
    
    -- Update profile.store_id
    UPDATE public.profiles
    SET store_id = v_profile.id
    WHERE id = v_profile.id;
    
    -- Update transactions.store_id untuk transaksi lama
    UPDATE public.transactions
    SET store_id = v_profile.id
    WHERE cashier_id = v_profile.id
      AND store_id IS NULL;
  END LOOP;
END
$$;

-- ── 2.5 Enable RLS untuk stores ──
ALTER TABLE public.stores ENABLE ROW LEVEL SECURITY;

-- ── 2.6 Buat fungsi current_store_id() jika belum ada ──
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

-- ── 2.7 RLS policies untuk stores ──
DROP POLICY IF EXISTS "Users can view own store" ON public.stores;
CREATE POLICY "Users can view own store" ON public.stores
  FOR SELECT TO authenticated
  USING (id = public.current_store_id());

DROP POLICY IF EXISTS "Users can update own store" ON public.stores;
CREATE POLICY "Users can update own store" ON public.stores
  FOR UPDATE TO authenticated
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

-- ── 2.8 Tarif pajak per toko ──
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 0;

DO $$
BEGIN
  ALTER TABLE public.stores
    ADD CONSTRAINT stores_tax_rate_range
    CHECK (tax_rate >= 0 AND tax_rate <= 100);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.stores.tax_enabled IS 'Apakah toko ini mengenakan pajak otomatis';
COMMENT ON COLUMN public.stores.tax_rate IS 'Tarif pajak dalam persen (0-100)';

-- ── 2.9 Tax exemption (bebas pajak) di transactions ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS is_tax_exempt BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_exempt_reason TEXT;

COMMENT ON COLUMN public.transactions.is_tax_exempt IS 
'TRUE jika transaksi ini bebas pajak (tax override oleh kasir)';
COMMENT ON COLUMN public.transactions.tax_exempt_reason IS 
'Alasan mengapa transaksi ini bebas pajak (wajib diisi jika is_tax_exempt = TRUE)';

-- ═══════════════════════════════════════════
-- BAGIAN 3: STATUS VOID
-- ═══════════════════════════════════════════

-- ── 3.1 Status void (jika belum ada dari migrasi sebelumnya) ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS status TEXT,
  ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS voided_by UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS void_reason TEXT;

-- Set status default untuk transaksi lama
UPDATE public.transactions
SET status = 'completed'
WHERE status IS NULL;

ALTER TABLE public.transactions
  ALTER COLUMN status SET DEFAULT 'completed',
  ALTER COLUMN status SET NOT NULL;

-- Constraint status
DO $$
BEGIN
  ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_status_check
    CHECK (status IN ('completed', 'voided'));
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

CREATE INDEX IF NOT EXISTS idx_transactions_status
  ON public.transactions (store_id, status, created_at);

COMMENT ON COLUMN public.transactions.status IS 'Status transaksi: completed atau voided';
COMMENT ON COLUMN public.transactions.voided_at IS 'Waktu pembatalan transaksi';
COMMENT ON COLUMN public.transactions.voided_by IS 'User yang membatalkan transaksi';
COMMENT ON COLUMN public.transactions.void_reason IS 'Alasan pembatalan transaksi';

-- ═══════════════════════════════════════════
-- BAGIAN 4: RPC CREATE TRANSACTION (DENGAN DISKON & TAX EXEMPT)
-- ═══════════════════════════════════════════

-- Drop fungsi lama jika ada (semua versi)
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB);
DROP FUNCTION IF EXISTS public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT);

-- Buat fungsi baru dengan signature lengkap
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
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_qty INTEGER;
  v_price INTEGER;
  v_item_discount INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_final_tax_exempt BOOLEAN := FALSE;
  v_final_tax_exempt_reason TEXT;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI DASAR
  -- ══════════════════════════════════════════
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- Ambil data toko dan pengaturan pajak
  SELECT p.store_id, COALESCE(s.tax_enabled, FALSE), COALESCE(s.tax_rate, 0)
  INTO v_store, v_tax_enabled, v_tax_rate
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
    RAISE EXCEPTION 'Diskon transaksi tidak valid';
  END IF;

  -- ══════════════════════════════════════════
  -- HITUNG SUBTOTAL DARI ITEMS (HARGA DARI CLIENT)
  -- ══════════════════════════════════════════
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    v_qty := (v_item->>'quantity')::INTEGER;
    v_price := (v_item->>'product_price')::INTEGER;
    v_item_discount := COALESCE((v_item->>'discount_amount')::INTEGER, 0);

    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid';
    END IF;
    
    IF v_price IS NULL OR v_price < 0 THEN
      RAISE EXCEPTION 'Harga item tidak valid';
    END IF;

    IF COALESCE(btrim(v_item->>'product_name'), '') = '' THEN
      RAISE EXCEPTION 'Nama produk wajib diisi';
    END IF;

    IF v_item_discount < 0 THEN
      RAISE EXCEPTION 'Diskon item tidak boleh negatif';
    END IF;

    IF v_item_discount > v_price THEN
      RAISE EXCEPTION 'Diskon item tidak boleh melebihi harga item';
    END IF;

    -- Subtotal item = (harga - diskon item) × quantity
    v_line_sub := (v_price - v_item_discount) * v_qty;
    v_items_sum := v_items_sum + v_line_sub;
  END LOOP;

  IF v_items_sum < 0 THEN
    RAISE EXCEPTION 'Total subtotal item tidak boleh negatif';
  END IF;

  -- ══════════════════════════════════════════
  -- VALIDASI TAX EXEMPTION
  -- ══════════════════════════════════════════
  IF NOT v_tax_enabled THEN
    -- Jika pajak dinonaktifkan di toko: otomatis tax exempt
    v_final_tax_exempt := TRUE;
    v_final_tax_exempt_reason := 'Pajak dinonaktifkan di pengaturan toko';
    v_tax := 0;
  ELSIF p_is_tax_exempt THEN
    -- Jika kasir minta tax exempt: validasi alasan wajib diisi
    IF COALESCE(btrim(p_tax_exempt_reason), '') = '' THEN
      RAISE EXCEPTION 'Alasan bebas pajak wajib diisi';
    END IF;
    v_final_tax_exempt := TRUE;
    v_final_tax_exempt_reason := btrim(p_tax_exempt_reason);
    v_tax := 0;
  ELSE
    -- Pajak normal: hitung dari server
    -- Tax base = subtotal produk (tanpa dipotong diskon)
    v_tax := ROUND((v_items_sum * v_tax_rate / 100.0)::numeric, 0)::integer;
    IF v_tax < 0 THEN
      v_tax := 0;
    END IF;
    v_final_tax_exempt := FALSE;
    v_final_tax_exempt_reason := NULL;
  END IF;

  -- ══════════════════════════════════════════
  -- HITUNG TOTAL AKHIR
  -- ══════════════════════════════════════════
  -- Total = subtotal - diskon transaksi + pajak
  v_total := v_items_sum - p_discount_amount + v_tax;

  IF v_total < 0 THEN
    RAISE EXCEPTION 'Total transaksi tidak boleh negatif';
  END IF;

  -- Validasi total dari client (toleransi ±1 rupiah karena pembulatan)
  IF p_total_amount IS NOT NULL AND ABS(p_total_amount - v_total) > 1 THEN
    RAISE EXCEPTION 'Total tidak sesuai dengan perhitungan server. Diharapkan: %, diterima: %', 
                    v_total, p_total_amount;
  END IF;

  -- ══════════════════════════════════════════
  -- SIMPAN TRANSAKSI
  -- ══════════════════════════════════════════
  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    discount_amount,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id,
    status,
    is_tax_exempt,
    tax_exempt_reason
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    p_discount_amount,
    v_tax,
    v_total,
    p_payment_method,
    v_uid,
    v_store,
    'completed',
    v_final_tax_exempt,
    v_final_tax_exempt_reason
  )
  RETURNING id INTO v_transaction_id;

  -- ══════════════════════════════════════════
  -- SIMPAN ITEM TRANSAKSI
  -- ══════════════════════════════════════════
  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    discount_amount,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    NULLIF(item->>'product_id', '')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    COALESCE((item->>'discount_amount')::INTEGER, 0),
    (item->>'quantity')::INTEGER,
    -- Subtotal = (price - discount_amount) × quantity
    ((item->>'product_price')::INTEGER - COALESCE((item->>'discount_amount')::INTEGER, 0)) 
      * (item->>'quantity')::INTEGER
  FROM jsonb_array_elements(p_items) AS item;

  -- ══════════════════════════════════════════
  -- RETURN HASIL TRANSAKSI
  -- ══════════════════════════════════════════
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
        'discount_amount', ti.discount_amount,
        'quantity', ti.quantity,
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

-- Grant permission
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT) TO authenticated;

COMMENT ON FUNCTION public.create_transaction_with_items IS 
'Membuat transaksi baru dengan support diskon dan tax exemption. Harga dari client, pajak dihitung server.';

-- ═══════════════════════════════════════════
-- BAGIAN 5: RPC VOID TRANSACTION
-- ═══════════════════════════════════════════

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
  v_row public.transactions%ROWTYPE;
BEGIN
  -- ══════════════════════════════════════════
  -- VALIDASI DASAR
  -- ══════════════════════════════════════════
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

  IF COALESCE(btrim(p_reason), '') = '' THEN
    RAISE EXCEPTION 'Alasan pembatalan wajib diisi';
  END IF;

  -- ══════════════════════════════════════════
  -- CEK TRANSAKSI
  -- ══════════════════════════════════════════
  SELECT * INTO v_row
  FROM public.transactions
  WHERE id = p_transaction_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan';
  END IF;

  IF v_row.store_id <> v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;

  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan sebelumnya';
  END IF;

  -- ══════════════════════════════════════════
  -- UPDATE STATUS KE VOIDED
  -- ══════════════════════════════════════════
  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = btrim(p_reason)
  WHERE id = p_transaction_id;

  -- ══════════════════════════════════════════
  -- RETURN HASIL
  -- ══════════════════════════════════════════
  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid,
    'void_reason', btrim(p_reason)
  );
END;
$$;

-- Grant permission
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.void_transaction IS 
'Membatalkan transaksi (void) tanpa mengubah data keuangan asli. Hanya bisa dilakukan sekali per transaksi.';

-- ═══════════════════════════════════════════
-- BAGIAN 6: RINGKASAN HARIAN (DENGAN DISKON)
-- ═══════════════════════════════════════════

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
  -- ══════════════════════════════════════════
  -- VALIDASI
  -- ══════════════════════════════════════════
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));

  -- ══════════════════════════════════════════
  -- RINGKASAN HARIAN
  -- ══════════════════════════════════════════
  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::jsonb)
    FROM (
      SELECT
        d.day::date AS day,
        jsonb_build_object(
          'date', d.day::date,
          'total_income', COALESCE(t.income, 0),           -- Subtotal (sebelum diskon transaksi)
          'total_discount', COALESCE(t.discount, 0),       -- Diskon transaksi
          'total_tax', COALESCE(t.tax, 0),                 -- Pajak
          'gross_income', COALESCE(t.gross, 0),            -- Yang masuk ke kas (total_amount)
          'total_expenses', COALESCE(e.expense, 0),        -- Pengeluaran
          'net_profit', COALESCE(t.gross, 0) - COALESCE(e.expense, 0), -- Laba bersih
          'transaction_count', COALESCE(t.cnt, 0)          -- Jumlah transaksi
        ) AS row_data
      FROM generate_series(
             v_today - (v_days - 1),
             v_today,
             INTERVAL '1 day'
           ) AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', created_at))::date AS day,
          SUM(COALESCE(subtotal, 0))::int AS income,
          SUM(COALESCE(discount_amount, 0))::int AS discount,
          SUM(COALESCE(tax_amount, 0))::int AS tax,
          SUM(COALESCE(total_amount, 0))::int AS gross,
          COUNT(*)::int AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'completed'  -- Hanya transaksi completed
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

-- Grant permission
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER) TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries IS 
'Mengambil ringkasan harian dengan breakdown diskon dan pajak. Hanya menghitung transaksi completed.';

-- ═══════════════════════════════════════════
-- SELESAI
-- ═══════════════════════════════════════════

-- ================= archive/legacy_sql/fix_security_audit_final.sql =================

-- ============================================
-- ETOONG POS - Security Audit Fix (Final)
-- Memperbaiki 4 masalah keamanan:
-- 1. Harga produk diambil dari server (bukan dari client)
-- 2. Pajak dihitung di server dengan tarif tetap per toko
-- 3. Pemasukan dihitung dari subtotal (tanpa pajak)
-- 4. Void mechanism untuk pembatalan transaksi
--
-- Idempotent & aman dijalankan ulang
-- Zona waktu: Asia/Jakarta
-- ============================================

-- ═══════════════════════════════════════════
-- BAGIAN 1: SKEMA TABEL
-- ═══════════════════════════════════════════

-- ── 1.1 Tarif pajak per toko ──
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 11.00;

DO $$
BEGIN
  ALTER TABLE public.stores
    ADD CONSTRAINT stores_tax_rate_range
    CHECK (tax_rate >= 0 AND tax_rate <= 100);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

COMMENT ON COLUMN public.stores.tax_enabled IS 'Apakah toko ini mengenakan pajak';
COMMENT ON COLUMN public.stores.tax_rate IS 'Tarif pajak dalam persen (0-100), default 11%';

-- ── 1.2 Status void pada transaksi ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS status TEXT,
  ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS voided_by UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS void_reason TEXT;

-- Set status default untuk transaksi lama
UPDATE public.transactions
SET status = 'completed'
WHERE status IS NULL;

ALTER TABLE public.transactions
  ALTER COLUMN status SET DEFAULT 'completed',
  ALTER COLUMN status SET NOT NULL;

-- Constraint status
DO $$
BEGIN
  ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_status_check
    CHECK (status IN ('completed', 'voided'));
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

CREATE INDEX IF NOT EXISTS idx_transactions_status
  ON public.transactions (store_id, status, created_at);

COMMENT ON COLUMN public.transactions.status IS 'Status transaksi: completed atau voided';
COMMENT ON COLUMN public.transactions.voided_at IS 'Waktu pembatalan transaksi';
COMMENT ON COLUMN public.transactions.voided_by IS 'User yang membatalkan transaksi';
COMMENT ON COLUMN public.transactions.void_reason IS 'Alasan pembatalan transaksi';

-- ═══════════════════════════════════════════
-- BAGIAN 2: FUNGSI CHECKOUT (HARGA & PAJAK DI SERVER)
-- ═══════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB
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
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_product_id UUID;
  v_qty INTEGER;
  v_db_name TEXT;
  v_db_price INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_built_items JSONB := '[]'::jsonb;
BEGIN
  -- ── Validasi autentikasi ──
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- ── Ambil data toko dan tarif pajak ──
  SELECT p.store_id, COALESCE(s.tax_enabled, FALSE), COALESCE(s.tax_rate, 0)
  INTO v_store, v_tax_enabled, v_tax_rate
  FROM public.profiles p
  LEFT JOIN public.stores s ON s.id = p.store_id
  WHERE p.id = v_uid;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  -- ── Validasi cashier_id ──
  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;

  -- ── Validasi metode pembayaran ──
  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid: %. Harus Cash, EDC, atau Transfer.', p_payment_method;
  END IF;

  -- ── Validasi items ──
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Daftar item harus berupa array JSON';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaksi wajib memiliki minimal satu item';
  END IF;

  -- ══════════════════════════════════════════
  -- TUGAS 1: AMBIL HARGA DARI TABEL PRODUCTS
  -- ══════════════════════════════════════════
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    -- Parse product_id
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'product_id tidak valid: %', v_item->>'product_id';
    END;

    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Setiap item wajib memiliki product_id';
    END IF;

    -- Parse quantity
    v_qty := (v_item->>'quantity')::INTEGER;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid untuk produk %', v_product_id;
    END IF;

    -- Ambil harga dari database (BUKAN dari client!)
    SELECT pr.name, pr.price
    INTO v_db_name, v_db_price
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk % tidak ditemukan atau bukan milik toko ini', v_product_id;
    END IF;

    -- Hitung subtotal dengan harga dari database
    v_line_sub := v_qty * v_db_price;
    v_items_sum := v_items_sum + v_line_sub;

    -- Simpan item dengan harga yang benar (snapshot dari database)
    v_built_items := v_built_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'subtotal', v_line_sub
    ));
  END LOOP;

  -- ══════════════════════════════════════════
  -- TUGAS 2: HITUNG PAJAK DI SERVER
  -- ══════════════════════════════════════════
  IF v_tax_enabled AND v_tax_rate > 0 THEN
    v_tax := ROUND((v_items_sum * v_tax_rate / 100.0)::numeric, 0)::integer;
  ELSE
    v_tax := 0;
  END IF;

  v_total := v_items_sum + v_tax;

  -- p_total_amount dari client hanya untuk validasi, bukan sumber kebenaran
  IF p_total_amount IS NOT NULL AND p_total_amount <> v_total THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server. Diharapkan: %, diterima: %', v_total, p_total_amount;
  END IF;

  -- ── Simpan transaksi dengan status completed ──
  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id,
    status
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    v_tax,
    v_total,
    p_payment_method,
    v_uid,
    v_store,
    'completed'
  )
  RETURNING id INTO v_transaction_id;

  -- ── Simpan item transaksi (snapshot harga dari database) ──
  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    (item->>'product_id')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(v_built_items) AS item;

  -- ── Return hasil transaksi ──
  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'subtotal', t.subtotal,
    'tax_amount', t.tax_amount,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'store_id', t.store_id,
    'status', t.status,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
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

-- Grant permission
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

COMMENT ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) IS 
'Membuat transaksi baru dengan validasi harga dari database dan perhitungan pajak di server';

-- ═══════════════════════════════════════════
-- BAGIAN 3: FUNGSI VOID TRANSAKSI
-- ═══════════════════════════════════════════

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
  v_row public.transactions%ROWTYPE;
BEGIN
  -- ── Validasi autentikasi ──
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  -- ── Validasi parameter ──
  IF p_transaction_id IS NULL THEN
    RAISE EXCEPTION 'ID transaksi wajib diisi';
  END IF;

  -- ── Lock row untuk update ──
  SELECT * INTO v_row
  FROM public.transactions
  WHERE id = p_transaction_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan';
  END IF;

  -- ── Cek kepemilikan toko ──
  IF v_row.store_id <> v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;

  -- ── Cek status transaksi ──
  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan sebelumnya';
  END IF;

  -- ── Update status ke voided (bypass RLS dengan SECURITY DEFINER) ──
  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = NULLIF(btrim(COALESCE(p_reason, '')), '')
  WHERE id = p_transaction_id;

  -- ── Return hasil ──
  RETURN jsonb_build_object(
    'id', p_transaction_id,
    'status', 'voided',
    'voided_at', NOW(),
    'voided_by', v_uid,
    'void_reason', NULLIF(btrim(COALESCE(p_reason, '')), '')
  );
END;
$$;

-- Grant permission
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.void_transaction IS 
'Membatalkan transaksi (void) tanpa mengubah data keuangan asli. Hanya bisa dilakukan sekali per transaksi.';

-- ═══════════════════════════════════════════
-- BAGIAN 4: RINGKASAN HARIAN (PEMASUKAN TANPA PAJAK)
-- ═══════════════════════════════════════════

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
  -- ── Validasi autentikasi ──
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  -- ── Batasi rentang hari (1-90) ──
  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));

  -- ══════════════════════════════════════════
  -- TUGAS 3: PEMASUKAN = SUM(SUBTOTAL)
  -- ══════════════════════════════════════════
  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::jsonb)
    FROM (
      SELECT
        d.day::date AS day,
        jsonb_build_object(
          'date', d.day::date,
          'total_income', COALESCE(t.income, 0),          -- Pemasukan TANPA pajak (subtotal)
          'total_tax', COALESCE(t.tax, 0),                -- Total pajak (field baru)
          'gross_total', COALESCE(t.gross, 0),            -- Total kotor termasuk pajak (field baru)
          'total_expenses', COALESCE(e.expense, 0),       -- Total pengeluaran
          'net_profit', COALESCE(t.income, 0) - COALESCE(e.expense, 0), -- Laba bersih tanpa pajak
          'transaction_count', COALESCE(t.cnt, 0)         -- Jumlah transaksi
        ) AS row_data
      FROM generate_series(
             v_today - (v_days - 1),
             v_today,
             INTERVAL '1 day'
           ) AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', created_at))::date AS day,
          -- Pemasukan = SUM(subtotal), BUKAN total_amount
          SUM(COALESCE(subtotal, total_amount))::int AS income,
          SUM(COALESCE(tax_amount, 0))::int AS tax,
          SUM(total_amount)::int AS gross,
          COUNT(*)::int AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'completed'  -- TUGAS 4: Hanya hitung transaksi completed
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

-- Grant permission
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER) TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries IS 
'Mengambil ringkasan harian (pemasukan tanpa pajak, pengeluaran, laba bersih) dengan filter transaksi completed';

-- ═══════════════════════════════════════════
-- SELESAI
-- ═══════════════════════════════════════════

-- ================= archive/legacy_sql/harden_pricing_tax_void.sql =================

-- ============================================
-- Harga & pajak dihitung di server, pemasukan tanpa pajak,
-- pembatalan transaksi via void (bukan UPDATE RLS).
-- Idempotent. Zona waktu: Asia/Jakarta.
-- ============================================

-- ── 1. Tarif pajak per toko ──
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS tax_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS tax_rate NUMERIC(5, 2) NOT NULL DEFAULT 0;

DO $$
BEGIN
  ALTER TABLE public.stores
    ADD CONSTRAINT stores_tax_rate_range
    CHECK (tax_rate >= 0 AND tax_rate <= 100);
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

-- ── 2. Status void (tanpa policy UPDATE) ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS status TEXT,
  ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS voided_by UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS void_reason TEXT;

UPDATE public.transactions
SET status = 'completed'
WHERE status IS NULL;

ALTER TABLE public.transactions
  ALTER COLUMN status SET DEFAULT 'completed',
  ALTER COLUMN status SET NOT NULL;

DO $$
BEGIN
  ALTER TABLE public.transactions
    ADD CONSTRAINT transactions_status_check
    CHECK (status IN ('completed', 'voided'));
EXCEPTION
  WHEN duplicate_object THEN NULL;
END
$$;

CREATE INDEX IF NOT EXISTS idx_transactions_status
  ON public.transactions (store_id, status);

-- ── 3. RPC checkout: harga dari products, pajak dari stores ──
CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB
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
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_product_id UUID;
  v_qty INTEGER;
  v_db_name TEXT;
  v_db_price INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_built_items JSONB := '[]'::jsonb;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  SELECT p.store_id, COALESCE(s.tax_enabled, FALSE), COALESCE(s.tax_rate, 0)
  INTO v_store, v_tax_enabled, v_tax_rate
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

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'product_id tidak valid';
    END;

    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Setiap item wajib memiliki product_id';
    END IF;

    v_qty := (v_item->>'quantity')::INTEGER;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid';
    END IF;

    SELECT pr.name, pr.price
    INTO v_db_name, v_db_price
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk tidak ditemukan atau bukan milik toko ini';
    END IF;

    v_line_sub := v_qty * v_db_price;
    v_items_sum := v_items_sum + v_line_sub;

    v_built_items := v_built_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'subtotal', v_line_sub
    ));
  END LOOP;

  IF v_tax_enabled AND v_tax_rate > 0 THEN
    v_tax := ROUND((v_items_sum * v_tax_rate / 100.0)::numeric, 0)::integer;
  ELSE
    v_tax := 0;
  END IF;

  v_total := v_items_sum + v_tax;

  -- Client total hanya dicek, bukan sumber kebenaran.
  IF p_total_amount IS NOT NULL AND p_total_amount <> v_total THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server (diharapkan %)', v_total;
  END IF;

  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id,
    status
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    v_tax,
    v_total,
    p_payment_method,
    v_uid,
    v_store,
    'completed'
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    (item->>'product_id')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(v_built_items) AS item;

  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'subtotal', t.subtotal,
    'tax_amount', t.tax_amount,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'store_id', t.store_id,
    'status', t.status,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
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

REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

-- ── 4. Void transaksi (DEFINER, tanpa policy UPDATE) ──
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
  v_row public.transactions%ROWTYPE;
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

  IF v_row.store_id <> v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;

  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan';
  END IF;

  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = NULLIF(btrim(COALESCE(p_reason, '')), '')
  WHERE id = p_transaction_id;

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

-- ── 5. Ringkasan harian: pemasukan = SUM(subtotal), tanpa void ──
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

-- ================= archive/legacy_sql/harden_create_transaction_rpc.sql =================

-- ============================================
-- Harden create_transaction_with_items
-- SUPERSEDED for tax/store columns by:
--   supabase/migrations/add_tax_store_expense_guards.sql
-- Run that file AFTER this one (or only the later file if this
-- function already exists).
-- ============================================

CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID;
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_qty INTEGER;
  v_price INTEGER;
  v_sub INTEGER;
  v_items_sum INTEGER := 0;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Keep the parameter for API compatibility, but never trust it.
  IF p_cashier_id IS NOT NULL AND p_cashier_id <> v_uid THEN
    RAISE EXCEPTION 'cashier_id does not match the authenticated user';
  END IF;

  IF p_payment_method NOT IN ('Cash', 'EDC', 'Transfer') THEN
    RAISE EXCEPTION 'Invalid payment method: %. Must be Cash, EDC, or Transfer.', p_payment_method;
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION 'Items must be a JSON array';
  END IF;

  IF jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Transaction must have at least one item.';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    v_qty := (v_item->>'quantity')::INTEGER;
    v_price := (v_item->>'product_price')::INTEGER;
    v_sub := (v_item->>'subtotal')::INTEGER;

    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Invalid item quantity';
    END IF;
    IF v_price IS NULL OR v_price < 0 THEN
      RAISE EXCEPTION 'Invalid item price';
    END IF;
    IF COALESCE(btrim(v_item->>'product_name'), '') = '' THEN
      RAISE EXCEPTION 'Item product_name is required';
    END IF;
    IF v_sub IS NULL OR v_sub <> (v_qty * v_price) THEN
      RAISE EXCEPTION 'Item subtotal mismatch';
    END IF;

    v_items_sum := v_items_sum + v_sub;
  END LOOP;

  -- Total may include tax, but cannot be below items or more than 2x (abuse bound).
  IF p_total_amount IS NULL OR p_total_amount < v_items_sum THEN
    RAISE EXCEPTION 'Total amount cannot be less than items subtotal';
  END IF;
  IF p_total_amount > v_items_sum * 2 THEN
    RAISE EXCEPTION 'Total amount exceeds allowed tax bound';
  END IF;

  INSERT INTO public.transactions (
    invoice_number,
    total_amount,
    payment_method,
    cashier_id
  )
  VALUES (
    p_invoice_number,
    p_total_amount,
    p_payment_method,
    v_uid
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    NULLIF(item->>'product_id', '')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(p_items) AS item;

  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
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

REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

-- ================= archive/legacy_sql/create_attendance_tables.sql =================

-- ============================================
-- Migration: Create Attendance Tables
-- (employees + attendance_records)
-- Idempotent — safe to re-run.
-- Requires: stores table + profiles.store_id
--           from add_tax_store_expense_guards.sql
-- ============================================

-- ── 0. Ensure helper functions exist ──
-- CREATE OR REPLACE = idempotent; no harm if already present.

CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.set_store_id_from_profile()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.store_id IS NULL THEN
      NEW.store_id := public.current_store_id();
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    NEW.store_id := OLD.store_id;
  END IF;
  RETURN NEW;
END;
$$;

-- ── 1. Create employees table ──
CREATE TABLE IF NOT EXISTS public.employees (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name       TEXT NOT NULL,
  pin_hash   TEXT NOT NULL DEFAULT '',
  is_active  BOOLEAN NOT NULL DEFAULT true,
  store_id   UUID REFERENCES public.stores(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- If employees already exists but is missing columns:
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS store_id   UUID REFERENCES public.stores(id);
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_hash   TEXT NOT NULL DEFAULT '';

-- ── 2. Create attendance_records table ──
CREATE TABLE IF NOT EXISTS public.attendance_records (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  store_id    UUID REFERENCES public.stores(id),
  clock_in    TIMESTAMPTZ NOT NULL DEFAULT now(),
  clock_out   TIMESTAMPTZ,
  notes       TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- If attendance_records already exists but is missing store_id:
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

-- ── 3. Backfill store_id — MANUAL ──
-- Multi-store setup: backfill TIDAK dilakukan otomatis.
-- Jalankan query diagnostik ini dulu untuk melihat karyawan tanpa toko:
--
--   SELECT e.id, e.name, e.store_id
--   FROM public.employees e
--   WHERE e.store_id IS NULL;
--
-- Lalu lihat daftar toko yang tersedia:
--
--   SELECT s.id, s.name, s.owner_id, p.full_name
--   FROM public.stores s
--   JOIN public.profiles p ON p.id = s.owner_id;
--
-- Assign karyawan ke toko yang benar satu per satu:
--
--   UPDATE public.employees
--   SET store_id = '<store-uuid-here>'
--   WHERE id = '<employee-uuid-here>';
--
-- Atau assign semua sekaligus ke satu toko (jika memang milik toko yang sama):
--
--   UPDATE public.employees
--   SET store_id = '<store-uuid-here>'
--   WHERE store_id IS NULL;
--
-- Setelah employees di-assign, backfill attendance_records dari employee:
--
--   UPDATE public.attendance_records ar
--   SET store_id = e.store_id
--   FROM public.employees e
--   WHERE ar.employee_id = e.id
--     AND ar.store_id IS NULL;
--
-- ⚠️  PENTING: Karyawan dengan store_id NULL TIDAK akan terlihat di
--    aplikasi karena RLS policy memfilter berdasarkan store_id.
--    Pastikan semua karyawan sudah di-assign sebelum menggunakan fitur absensi.

-- ── 4. Enable RLS ──
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;

-- ── 5. Triggers: auto-fill store_id using existing function ──
DROP TRIGGER IF EXISTS set_employees_store_id ON public.employees;
CREATE TRIGGER set_employees_store_id
  BEFORE INSERT OR UPDATE ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

DROP TRIGGER IF EXISTS set_attendance_records_store_id ON public.attendance_records;
CREATE TRIGGER set_attendance_records_store_id
  BEFORE INSERT OR UPDATE ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

-- ── 6. RLS Policies: employees ──
-- SELECT
DROP POLICY IF EXISTS "Store can view employees" ON public.employees;
CREATE POLICY "Store can view employees" ON public.employees
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

-- INSERT
DROP POLICY IF EXISTS "Store can create employees" ON public.employees;
CREATE POLICY "Store can create employees" ON public.employees
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

-- UPDATE
DROP POLICY IF EXISTS "Store can update employees" ON public.employees;
CREATE POLICY "Store can update employees" ON public.employees
  FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

-- ── 7. RLS Policies: attendance_records ──
-- SELECT
DROP POLICY IF EXISTS "Store can view attendance" ON public.attendance_records;
CREATE POLICY "Store can view attendance" ON public.attendance_records
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

-- INSERT
DROP POLICY IF EXISTS "Store can create attendance" ON public.attendance_records;
CREATE POLICY "Store can create attendance" ON public.attendance_records
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

-- UPDATE (for clock_out)
DROP POLICY IF EXISTS "Store can update attendance" ON public.attendance_records;
CREATE POLICY "Store can update attendance" ON public.attendance_records
  FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

-- No DELETE policy for attendance_records (by design).

-- ── 8. Unique partial index: one clock-in per employee per Jakarta day ──
-- Drop first to make idempotent.
DROP INDEX IF EXISTS public.idx_attendance_one_per_day;
CREATE UNIQUE INDEX idx_attendance_one_per_day
  ON public.attendance_records (
    employee_id,
    ((clock_in AT TIME ZONE 'Asia/Jakarta')::date)
  );

-- ── 9. Performance indexes ──
CREATE INDEX IF NOT EXISTS idx_attendance_store_clockin
  ON public.attendance_records (store_id, clock_in);

CREATE INDEX IF NOT EXISTS idx_employees_store
  ON public.employees (store_id);

-- ================= archive/legacy_sql/secure_employee_pin.sql =================

-- ============================================
-- Migration: Secure Employee PIN
-- Hash plaintext PIN with pgcrypto bcrypt,
-- create server-side RPCs for all PIN and
-- clock-in/out operations.
-- Idempotent — safe to re-run.
-- ============================================

-- ── 1. Enable pgcrypto ──
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- ── 2. Migrate pin → pin_hash ──
-- If the old `pin` column exists, hash its values into `pin_hash`,
-- then drop the plaintext column.

DO $$
BEGIN
  -- Only migrate if `pin` column exists
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'employees'
      AND column_name = 'pin'
  ) THEN
    -- Ensure pin_hash column exists
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'employees'
        AND column_name = 'pin_hash'
    ) THEN
      ALTER TABLE public.employees ADD COLUMN pin_hash TEXT NOT NULL DEFAULT '';
    END IF;

    -- Hash existing plaintext PINs into pin_hash
    UPDATE public.employees
    SET pin_hash = extensions.crypt(pin, extensions.gen_salt('bf'))
    WHERE pin IS NOT NULL
      AND pin <> ''
      AND (pin_hash IS NULL OR pin_hash = '');

    -- Drop the plaintext column
    ALTER TABLE public.employees DROP COLUMN pin;
  END IF;
END;
$$;

-- ── 3. RPC: verify_employee_pin ──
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

-- ── 4. RPC: set_employee_pin ──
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

-- ── 5. RPC: create_employee ──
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

-- ── 6. RPC: employee_clock_in ──
-- Idempotent: if already clocked in today (Jakarta), return existing record.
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

  -- Verify employee belongs to this store and is active
  IF NOT EXISTS (
    SELECT 1 FROM public.employees
    WHERE id = p_employee_id AND store_id = v_store AND is_active = true
  ) THEN
    RAISE EXCEPTION 'Employee not found or inactive';
  END IF;

  v_today := (now() AT TIME ZONE 'Asia/Jakarta')::date;

  -- Check if already clocked in today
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
    -- Already clocked in today — return existing record
    RETURN v_existing;
  END IF;

  -- Create new clock-in record using server time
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

-- ── 7. RPC: employee_clock_out ──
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

  -- Update clock_out using server time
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

-- ================= archive/legacy_sql/lock_expense_categories.sql =================

-- ============================================
-- Migration: Lock Down Expense Categories
-- DROP INSERT/UPDATE/DELETE policies,
-- keep only SELECT for authenticated.
-- Add UNIQUE(name) after deduplication.
-- Idempotent — safe to re-run.
-- ============================================

-- ── 1. Deduplicate category names ──
-- Keep the oldest row per name; reassign daily_expenses references first.
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT name, (min(id::text))::uuid AS keep_id
    FROM public.expense_categories
    GROUP BY name
    HAVING count(*) > 1
  LOOP
    -- Point daily_expenses to the surviving category
    UPDATE public.daily_expenses
    SET category_id = r.keep_id
    WHERE category_id IN (
      SELECT id FROM public.expense_categories
      WHERE name = r.name AND id <> r.keep_id
    );

    -- Delete the duplicates
    DELETE FROM public.expense_categories
    WHERE name = r.name AND id <> r.keep_id;
  END LOOP;
END;
$$;

-- ── 2. Add UNIQUE constraint on name ──
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.expense_categories'::regclass
      AND contype = 'u'
      AND conname = 'expense_categories_name_key'
  ) THEN
    ALTER TABLE public.expense_categories
      ADD CONSTRAINT expense_categories_name_key UNIQUE (name);
  END IF;
END;
$$;

-- ── 3. Drop mutation policies (keep SELECT only) ──
DROP POLICY IF EXISTS "Authenticated users can insert categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can update categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can delete categories" ON public.expense_categories;

-- ================= archive/legacy_sql/prepare_stock_opname.sql =================

-- ══════════════════════════════════════════════════════════════
-- Migration: Persiapan Stok Opname
-- Idempotent — aman dijalankan ulang
-- ══════════════════════════════════════════════════════════════

-- ── 1. Tambah kolom current_stock pada products ──
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS current_stock INTEGER NOT NULL DEFAULT 0;

-- ── 2. RPC create_transaction_with_items v5 ──
-- Perubahan dari v4: setelah insert transaction_items, kurangi current_stock.
-- Guard: jika stok hasil < 0, raise exception.
CREATE OR REPLACE FUNCTION public.create_transaction_with_items(
  p_invoice_number TEXT,
  p_total_amount INTEGER,
  p_payment_method TEXT,
  p_cashier_id UUID,
  p_items JSONB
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
  v_transaction_id UUID;
  v_result JSONB;
  v_item JSONB;
  v_product_id UUID;
  v_qty INTEGER;
  v_db_name TEXT;
  v_db_price INTEGER;
  v_line_sub INTEGER;
  v_items_sum INTEGER := 0;
  v_tax INTEGER := 0;
  v_total INTEGER;
  v_built_items JSONB := '[]'::jsonb;
  v_new_stock INTEGER;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  SELECT p.store_id, COALESCE(s.tax_enabled, FALSE), COALESCE(s.tax_rate, 0)
  INTO v_store, v_tax_enabled, v_tax_rate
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

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) AS t(value)
  LOOP
    BEGIN
      v_product_id := NULLIF(btrim(v_item->>'product_id'), '')::UUID;
    EXCEPTION
      WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'product_id tidak valid';
    END;

    IF v_product_id IS NULL THEN
      RAISE EXCEPTION 'Setiap item wajib memiliki product_id';
    END IF;

    v_qty := (v_item->>'quantity')::INTEGER;
    IF v_qty IS NULL OR v_qty <= 0 THEN
      RAISE EXCEPTION 'Kuantitas item tidak valid';
    END IF;

    SELECT pr.name, pr.price
    INTO v_db_name, v_db_price
    FROM public.products pr
    WHERE pr.id = v_product_id
      AND pr.store_id = v_store;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Produk tidak ditemukan atau bukan milik toko ini';
    END IF;

    v_line_sub := v_qty * v_db_price;
    v_items_sum := v_items_sum + v_line_sub;

    v_built_items := v_built_items || jsonb_build_array(jsonb_build_object(
      'product_id', v_product_id,
      'product_name', v_db_name,
      'product_price', v_db_price,
      'quantity', v_qty,
      'subtotal', v_line_sub
    ));
  END LOOP;

  IF v_tax_enabled AND v_tax_rate > 0 THEN
    v_tax := ROUND((v_items_sum * v_tax_rate / 100.0)::numeric, 0)::integer;
  ELSE
    v_tax := 0;
  END IF;

  v_total := v_items_sum + v_tax;

  IF p_total_amount IS NOT NULL AND p_total_amount <> v_total THEN
    RAISE EXCEPTION 'Total tidak sesuai perhitungan server (diharapkan %)', v_total;
  END IF;

  INSERT INTO public.transactions (
    invoice_number,
    subtotal,
    tax_amount,
    total_amount,
    payment_method,
    cashier_id,
    store_id,
    status
  )
  VALUES (
    p_invoice_number,
    v_items_sum,
    v_tax,
    v_total,
    p_payment_method,
    v_uid,
    v_store,
    'completed'
  )
  RETURNING id INTO v_transaction_id;

  INSERT INTO public.transaction_items (
    transaction_id,
    product_id,
    product_name,
    product_price,
    quantity,
    subtotal
  )
  SELECT
    v_transaction_id,
    (item->>'product_id')::UUID,
    item->>'product_name',
    (item->>'product_price')::INTEGER,
    (item->>'quantity')::INTEGER,
    (item->>'subtotal')::INTEGER
  FROM jsonb_array_elements(v_built_items) AS item;

  -- ── Kurangi stok setiap produk yang dijual ──
  FOR v_item IN SELECT value FROM jsonb_array_elements(v_built_items) AS t(value)
  LOOP
    v_product_id := (v_item->>'product_id')::UUID;
    v_qty := (v_item->>'quantity')::INTEGER;
    v_db_name := v_item->>'product_name';

    UPDATE public.products
    SET current_stock = current_stock - v_qty
    WHERE id = v_product_id
      AND store_id = v_store
    RETURNING current_stock INTO v_new_stock;

    IF v_new_stock < 0 THEN
      RAISE EXCEPTION 'Stok tidak cukup untuk produk %', v_db_name;
    END IF;
  END LOOP;

  SELECT jsonb_build_object(
    'id', t.id,
    'invoice_number', t.invoice_number,
    'subtotal', t.subtotal,
    'tax_amount', t.tax_amount,
    'total_amount', t.total_amount,
    'payment_method', t.payment_method,
    'cashier_id', t.cashier_id,
    'store_id', t.store_id,
    'status', t.status,
    'created_at', t.created_at,
    'transaction_items', (
      SELECT jsonb_agg(jsonb_build_object(
        'id', ti.id,
        'transaction_id', ti.transaction_id,
        'product_id', ti.product_id,
        'product_name', ti.product_name,
        'product_price', ti.product_price,
        'quantity', ti.quantity,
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

REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(TEXT, INTEGER, TEXT, UUID, JSONB) TO authenticated;

-- ── 3. RPC void_transaction v4 ──
-- Perubahan dari v3: kembalikan stok (tambah kembali setiap item)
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

  IF v_row.store_id <> v_store THEN
    RAISE EXCEPTION 'Transaksi bukan milik toko ini';
  END IF;

  IF v_row.status = 'voided' THEN
    RAISE EXCEPTION 'Transaksi sudah dibatalkan';
  END IF;

  UPDATE public.transactions
  SET
    status = 'voided',
    voided_at = NOW(),
    voided_by = v_uid,
    void_reason = NULLIF(btrim(COALESCE(p_reason, '')), '')
  WHERE id = p_transaction_id;

  -- ── Kembalikan stok setiap item ──
  FOR v_item IN
    SELECT product_id, quantity
    FROM public.transaction_items
    WHERE transaction_id = p_transaction_id
  LOOP
    UPDATE public.products
    SET current_stock = current_stock + v_item.quantity
    WHERE id = v_item.product_id
      AND store_id = v_store;
  END LOOP;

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

-- ================= archive/legacy_sql/fix_rpc_overload_and_stock_pricing.sql =================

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

-- ================= archive/legacy_sql/create_stock_opname_tables.sql =================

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

-- ================= migrations/20261102000000_phase1_business_onboarding.sql =================

-- Phase 1: business onboarding state machine and safe legacy backfill.
-- Additive migration. Test on staging before applying to production.

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS business_type TEXT,
  ADD COLUMN IF NOT EXISTS years_in_business TEXT,
  ADD COLUMN IF NOT EXISTS onboarding_state TEXT NOT NULL DEFAULT 'needs_business_type',
  ADD COLUMN IF NOT EXISTS onboarding_completed_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stores_business_type_check'
      AND conrelid = 'public.stores'::regclass
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_business_type_check
      CHECK (business_type IS NULL OR business_type IN (
        'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
      ));
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stores_onboarding_state_check'
      AND conrelid = 'public.stores'::regclass
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_onboarding_state_check
      CHECK (onboarding_state IN (
        'needs_business_type',
        'needs_business_profile',
        'needs_initial_sync',
        'ready'
      ));
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_stores_onboarding_state
  ON public.stores(onboarding_state);

-- Keep unresolved legacy accounts visible to administrators without exposing
-- repair metadata through the public API.
CREATE TABLE IF NOT EXISTS public.legacy_account_repair_issues (
  auth_user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  profile_store_id UUID,
  candidate_store_ids UUID[] NOT NULL DEFAULT ARRAY[]::UUID[],
  operational_store_ids UUID[] NOT NULL DEFAULT ARRAY[]::UUID[],
  operational_row_count BIGINT NOT NULL DEFAULT 0,
  detected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.legacy_account_repair_issues ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.legacy_account_repair_issues FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.legacy_account_repair_issues TO service_role;

-- Repair legacy account ownership before deciding whether the onboarding
-- wizard is complete. Existing operational rows are never moved here.
DO $$
DECLARE
  v_user RECORD;
  v_profile_store UUID;
  v_linked_owner UUID;
  v_owned_store_ids UUID[];
  v_operational_store_ids UUID[];
  v_operational_row_count BIGINT;
  v_target_store UUID;
BEGIN
  FOR v_user IN
    SELECT id, email, raw_user_meta_data
    FROM auth.users
    ORDER BY id
  LOOP
    INSERT INTO public.profiles (id, full_name, email)
    VALUES (
      v_user.id,
      COALESCE(v_user.raw_user_meta_data->>'full_name', ''),
      COALESCE(v_user.email, '')
    )
    ON CONFLICT (id) DO UPDATE
    SET full_name = CASE
          WHEN NULLIF(btrim(public.profiles.full_name), '') IS NULL
            THEN EXCLUDED.full_name
          ELSE public.profiles.full_name
        END,
        email = CASE
          WHEN NULLIF(btrim(public.profiles.email), '') IS NULL
            THEN EXCLUDED.email
          ELSE public.profiles.email
        END;

    v_target_store := NULL;
    v_linked_owner := NULL;
    v_owned_store_ids := ARRAY[]::UUID[];
    v_operational_store_ids := ARRAY[]::UUID[];
    v_operational_row_count := 0;

    SELECT p.store_id
    INTO v_profile_store
    FROM public.profiles p
    WHERE p.id = v_user.id;

    IF v_profile_store IS NOT NULL THEN
      SELECT s.owner_id
      INTO v_linked_owner
      FROM public.stores s
      WHERE s.id = v_profile_store;

      IF NOT FOUND THEN
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'profile_store_missing', v_profile_store,
          ARRAY[]::UUID[], ARRAY[]::UUID[], 0, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      ELSIF v_linked_owner IS NULL OR v_linked_owner = v_user.id THEN
        UPDATE public.stores
        SET owner_id = v_user.id
        WHERE id = v_profile_store AND owner_id IS NULL;
        v_target_store := v_profile_store;
      ELSE
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'profile_store_owned_by_another', v_profile_store,
          ARRAY[v_profile_store], ARRAY[]::UUID[], 0, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      END IF;
    END IF;

    IF v_target_store IS NULL THEN
      SELECT COALESCE(array_agg(s.id ORDER BY s.id), ARRAY[]::UUID[])
      INTO v_owned_store_ids
      FROM public.stores s
      WHERE s.owner_id = v_user.id;

      IF cardinality(v_owned_store_ids) = 1 THEN
        v_target_store := v_owned_store_ids[1];
      ELSIF cardinality(v_owned_store_ids) > 1 THEN
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'multiple_owned_stores', v_profile_store,
          v_owned_store_ids, ARRAY[]::UUID[], 0, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      ELSE
        SELECT s.owner_id
        INTO v_linked_owner
        FROM public.stores s
        WHERE s.id = v_user.id;

        IF FOUND THEN
          IF v_linked_owner IS NULL THEN
            UPDATE public.stores
            SET owner_id = v_user.id
            WHERE id = v_user.id AND owner_id IS NULL;
            v_target_store := v_user.id;
          ELSE
            INSERT INTO public.legacy_account_repair_issues (
              auth_user_id, reason, profile_store_id, candidate_store_ids,
              operational_store_ids, operational_row_count, last_seen_at
            )
            VALUES (
              v_user.id, 'legacy_store_owned_by_another', v_profile_store,
              ARRAY[v_user.id], ARRAY[]::UUID[], 0, NOW()
            )
            ON CONFLICT (auth_user_id) DO UPDATE
            SET reason = EXCLUDED.reason,
                profile_store_id = EXCLUDED.profile_store_id,
                candidate_store_ids = EXCLUDED.candidate_store_ids,
                operational_store_ids = EXCLUDED.operational_store_ids,
                operational_row_count = EXCLUDED.operational_row_count,
                last_seen_at = NOW();
            CONTINUE;
          END IF;
        END IF;
      END IF;
    END IF;

    IF v_target_store IS NULL THEN
      SELECT
        COALESCE(
          array_agg(DISTINCT rows.store_id ORDER BY rows.store_id)
            FILTER (WHERE rows.store_id IS NOT NULL),
          ARRAY[]::UUID[]
        ),
        count(*)
      INTO v_operational_store_ids, v_operational_row_count
      FROM (
        SELECT p.store_id
        FROM public.products p
        WHERE p.created_by = v_user.id
        UNION ALL
        SELECT t.store_id
        FROM public.transactions t
        WHERE t.cashier_id = v_user.id
      ) AS rows;

      IF v_operational_row_count > 0 THEN
        INSERT INTO public.legacy_account_repair_issues (
          auth_user_id, reason, profile_store_id, candidate_store_ids,
          operational_store_ids, operational_row_count, last_seen_at
        )
        VALUES (
          v_user.id, 'operational_data_without_owned_store', v_profile_store,
          ARRAY[]::UUID[], v_operational_store_ids,
          v_operational_row_count, NOW()
        )
        ON CONFLICT (auth_user_id) DO UPDATE
        SET reason = EXCLUDED.reason,
            profile_store_id = EXCLUDED.profile_store_id,
            candidate_store_ids = EXCLUDED.candidate_store_ids,
            operational_store_ids = EXCLUDED.operational_store_ids,
            operational_row_count = EXCLUDED.operational_row_count,
            last_seen_at = NOW();
        CONTINUE;
      END IF;

      INSERT INTO public.stores (
        id, name, owner_id, inventory_enabled, onboarding_state
      )
      VALUES (
        v_user.id, 'Toko baru', v_user.id, FALSE, 'needs_business_type'
      );
      v_target_store := v_user.id;
    END IF;

    UPDATE public.profiles
    SET store_id = v_target_store
    WHERE id = v_user.id
      AND store_id IS DISTINCT FROM v_target_store;

    DELETE FROM public.legacy_account_repair_issues
    WHERE auth_user_id = v_user.id;
  END LOOP;
END
$$;

-- Preserve active legacy stores. A store is considered established only when
-- it has operational data or business contact details. Empty accounts resume
-- the new wizard instead of being marked ready from the old owner-name value.
UPDATE public.stores s
SET business_type = COALESCE(s.business_type, 'other'),
    onboarding_state = 'ready',
    onboarding_completed_at = COALESCE(s.onboarding_completed_at, NOW())
WHERE s.onboarding_state <> 'ready'
  AND (
    NULLIF(btrim(COALESCE(s.address, '')), '') IS NOT NULL
    OR NULLIF(btrim(COALESCE(s.phone, '')), '') IS NOT NULL
    OR EXISTS (SELECT 1 FROM public.products p WHERE p.store_id = s.id)
    OR EXISTS (SELECT 1 FROM public.transactions t WHERE t.store_id = s.id)
  );

-- New accounts keep personal and business identity separate.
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

  INSERT INTO public.stores (
    id, name, owner_id, inventory_enabled, onboarding_state
  )
  VALUES (NEW.id, 'Toko baru', NEW.id, FALSE, 'needs_business_type')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id AND store_id IS NULL;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

CREATE OR REPLACE FUNCTION public.assert_verified_owner()
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_store UUID;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_uid AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Email belum diverifikasi';
  END IF;
  SELECT p.store_id INTO v_store
  FROM public.profiles p
  WHERE p.id = v_uid;
  IF v_store IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = v_store AND s.owner_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Toko tidak ditemukan';
  END IF;
  RETURN v_store;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_result JSONB;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Tidak terautentikasi'; END IF;
  PERFORM public.assert_verified_owner();
  SELECT jsonb_build_object(
    'profile_id', p.id,
    'full_name', p.full_name,
    'email', p.email,
    'store_id', s.id,
    'store_name', s.name,
    'business_type', s.business_type,
    'address', s.address,
    'phone', s.phone,
    'years_in_business', s.years_in_business,
    'onboarding_state', s.onboarding_state,
    'onboarding_completed_at', s.onboarding_completed_at
  ) INTO v_result
  FROM public.profiles p
  JOIN public.stores s ON s.id = p.store_id
  WHERE p.id = v_uid AND s.owner_id = v_uid;
  IF v_result IS NULL THEN RAISE EXCEPTION 'Profil usaha tidak ditemukan'; END IF;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_business_type(p_business_type TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN RAISE EXCEPTION 'Jenis usaha tidak valid'; END IF;
  IF (SELECT onboarding_state FROM public.stores WHERE id = v_store) = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai';
  END IF;
  UPDATE public.stores
  SET business_type = p_business_type,
      onboarding_state = 'needs_business_profile',
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

CREATE OR REPLACE FUNCTION public.save_business_profile(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_years_in_business TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama usaha wajib diisi';
  END IF;
  IF (SELECT business_type FROM public.stores WHERE id = v_store) IS NULL THEN
    RAISE EXCEPTION 'Pilih jenis usaha terlebih dahulu';
  END IF;
  IF (SELECT onboarding_state FROM public.stores WHERE id = v_store) = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai';
  END IF;
  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      years_in_business = NULLIF(btrim(COALESCE(p_years_in_business, '')), ''),
      onboarding_state = 'needs_initial_sync',
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.stores
    WHERE id = v_store
      AND business_type IS NOT NULL
      AND NULLIF(btrim(name), '') IS NOT NULL
      AND onboarding_state IN ('needs_initial_sync', 'ready')
  ) THEN RAISE EXCEPTION 'Profil usaha belum lengkap'; END IF;
  UPDATE public.stores
  SET onboarding_state = 'ready',
      onboarding_completed_at = COALESCE(onboarding_completed_at, NOW()),
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

REVOKE ALL ON FUNCTION public.assert_verified_owner() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_business_onboarding() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_business_type(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_business_profile(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_business_onboarding() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_business_onboarding() TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_business_type(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_business_profile(TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_business_onboarding() TO authenticated;

-- Onboarding fields can only change through the validated RPC functions.
REVOKE UPDATE ON public.stores FROM authenticated;
GRANT UPDATE (
  name, address, phone, tax_enabled, tax_rate, inventory_enabled, updated_at
) ON public.stores TO authenticated;

-- ================= migrations/20261102000100_phase1_require_legacy_business_profile.sql =================

-- Correct legacy stores that were marked ready from operational data alone.
-- Products and transactions keep their existing store_id values.

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS business_profile_confirmed_at TIMESTAMPTZ;

COMMENT ON COLUMN public.stores.business_profile_confirmed_at IS
  'Set only after the owner explicitly completes business onboarding';

-- Existing stores with actual business details do not need to repeat the
-- wizard. A non-default type also proves an explicit selection was made.
UPDATE public.stores
SET business_profile_confirmed_at = COALESCE(
      business_profile_confirmed_at,
      onboarding_completed_at,
      NOW()
    )
WHERE onboarding_state = 'ready'
  AND business_profile_confirmed_at IS NULL
  AND (
    business_type IS DISTINCT FROM 'other'
    OR NULLIF(btrim(COALESCE(address, '')), '') IS NOT NULL
    OR NULLIF(btrim(COALESCE(phone, '')), '') IS NOT NULL
    OR NULLIF(btrim(COALESCE(years_in_business, '')), '') IS NOT NULL
  );

-- The previous backfill used products or transactions as proof that business
-- onboarding was complete. Those rows prove the store is active, but do not
-- prove that the owner supplied the new business profile.
UPDATE public.stores s
SET business_type = NULL,
    onboarding_state = 'needs_business_type',
    onboarding_completed_at = NULL,
    updated_at = NOW()
WHERE s.onboarding_state = 'ready'
  AND s.business_profile_confirmed_at IS NULL
  AND s.business_type = 'other'
  AND NULLIF(btrim(COALESCE(s.address, '')), '') IS NULL
  AND NULLIF(btrim(COALESCE(s.phone, '')), '') IS NULL
  AND NULLIF(btrim(COALESCE(s.years_in_business, '')), '') IS NULL
  AND (
    EXISTS (SELECT 1 FROM public.products p WHERE p.store_id = s.id)
    OR EXISTS (SELECT 1 FROM public.transactions t WHERE t.store_id = s.id)
  );

CREATE OR REPLACE FUNCTION public.complete_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.stores
    WHERE id = v_store
      AND business_type IS NOT NULL
      AND NULLIF(btrim(name), '') IS NOT NULL
      AND onboarding_state IN ('needs_initial_sync', 'ready')
  ) THEN RAISE EXCEPTION 'Profil usaha belum lengkap'; END IF;
  UPDATE public.stores
  SET onboarding_state = 'ready',
      onboarding_completed_at = COALESCE(onboarding_completed_at, NOW()),
      business_profile_confirmed_at = COALESCE(
        business_profile_confirmed_at,
        NOW()
      ),
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

REVOKE ALL ON FUNCTION public.complete_business_onboarding() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_business_onboarding() TO authenticated;

-- ================= migrations/20261103000000_phase2_01_rbac.sql =================

-- ============================================================================
-- PHASE 2 / SPRINT 4 — P2-01: RBAC SERVER (peran, izin, keanggotaan toko)
--
-- Additive & idempotent. Tidak mengubah tabel/kolom Phase 1.
-- Default deny: izin hanya diberikan lewat matriks store_role_permissions.
-- Menu di Flutter hanya UX; otorisasi sebenarnya ada di sini (RLS + RPC).
-- ============================================================================

-- ── 1. Keanggotaan toko ─────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.store_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'staff',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  invited_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'store_members_role_check'
      AND conrelid = 'public.store_members'::regclass
  ) THEN
    ALTER TABLE public.store_members ADD CONSTRAINT store_members_role_check
      CHECK (role IN ('owner', 'manager', 'cashier', 'warehouse', 'staff'));
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_store_members_store_user
  ON public.store_members (store_id, user_id);
CREATE INDEX IF NOT EXISTS idx_store_members_user
  ON public.store_members (user_id) WHERE is_active;

-- ── 2. Matriks izin per peran (sumber kebenaran) ────────────────────────────
CREATE TABLE IF NOT EXISTS public.store_role_permissions (
  role TEXT NOT NULL,
  permission TEXT NOT NULL,
  PRIMARY KEY (role, permission)
);

INSERT INTO public.store_role_permissions (role, permission) VALUES
  -- Owner: seluruh izin
  ('owner', 'store.settings'), ('owner', 'store.tax'),
  ('owner', 'staff.manage'),
  ('owner', 'pos.sell'), ('owner', 'pos.void'), ('owner', 'pos.discount'),
  ('owner', 'reports.view'),
  ('owner', 'products.manage'), ('owner', 'products.price.edit'),
  ('owner', 'purchasing.manage'), ('owner', 'purchasing.receive'),
  ('owner', 'inventory.view'), ('owner', 'inventory.adjust'),
  ('owner', 'opname.count'), ('owner', 'opname.review'),
  ('owner', 'opname.approve'), ('owner', 'opname.post'),
  ('owner', 'opname.exception'),
  ('owner', 'shift.open'), ('owner', 'shift.close'),
  ('owner', 'shift.manage'), ('owner', 'shift.cash_movement'),
  -- Manager: operasi harian, tanpa pengaturan toko/pajak/kelola staf
  ('manager', 'pos.sell'), ('manager', 'pos.void'), ('manager', 'pos.discount'),
  ('manager', 'reports.view'),
  ('manager', 'products.manage'), ('manager', 'products.price.edit'),
  ('manager', 'purchasing.manage'), ('manager', 'purchasing.receive'),
  ('manager', 'inventory.view'), ('manager', 'inventory.adjust'),
  ('manager', 'opname.count'), ('manager', 'opname.review'),
  ('manager', 'opname.approve'), ('manager', 'opname.post'),
  ('manager', 'opname.exception'),
  ('manager', 'shift.open'), ('manager', 'shift.close'),
  ('manager', 'shift.manage'), ('manager', 'shift.cash_movement'),
  -- Kasir: POS + shift miliknya sendiri
  ('cashier', 'pos.sell'), ('cashier', 'pos.discount'),
  ('cashier', 'inventory.view'),
  ('cashier', 'shift.open'), ('cashier', 'shift.close'),
  ('cashier', 'shift.cash_movement'),
  -- Gudang: produk, stok, penerimaan, hitung opname
  ('warehouse', 'products.manage'),
  ('warehouse', 'purchasing.manage'), ('warehouse', 'purchasing.receive'),
  ('warehouse', 'inventory.view'), ('warehouse', 'inventory.adjust'),
  ('warehouse', 'opname.count'), ('warehouse', 'opname.review'),
  -- Staf: baca stok + bantu hitung
  ('staff', 'inventory.view'), ('staff', 'opname.count')
ON CONFLICT (role, permission) DO NOTHING;

-- ── 3. Helper otorisasi ─────────────────────────────────────────────────────

-- Peran efektif user pada sebuah toko (owner menang atas membership).
CREATE OR REPLACE FUNCTION public.store_role_of(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid)
  SELECT CASE
    WHEN a.uid IS NULL OR p_store_id IS NULL THEN NULL
    WHEN EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.id = p_store_id AND s.owner_id = a.uid
    ) THEN 'owner'
    ELSE (
      SELECT m.role
      FROM public.store_members m
      WHERE m.store_id = p_store_id
        AND m.user_id = a.uid
        AND m.is_active
      LIMIT 1
    )
  END
  FROM actor a;
$$;

CREATE OR REPLACE FUNCTION public.has_store_permission(
  p_store_id UUID,
  p_permission TEXT,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid),
       r AS (
         SELECT public.store_role_of(p_store_id, (SELECT uid FROM actor)) AS role
       )
  SELECT COALESCE(
    (SELECT role FROM r) = 'owner'
    OR EXISTS (
      SELECT 1
      FROM r
      JOIN public.store_role_permissions rp ON rp.role = r.role
      WHERE rp.permission = p_permission
    ),
    FALSE
  );
$$;

-- Dipakai di dalam SECURITY DEFINER RPC: menolak dengan pesan yang tidak
-- membocorkan detail internal.
CREATE OR REPLACE FUNCTION public.require_store_permission(
  p_store_id UUID,
  p_permission TEXT
)
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF p_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;
  IF NOT public.has_store_permission(p_store_id, p_permission) THEN
    RAISE EXCEPTION 'Akses ditolak: izin % diperlukan', p_permission
      USING ERRCODE = '42501';
  END IF;
END;
$$;

-- Kompatibilitas: `current_store_id()` tetap dari migration Phase 1.
CREATE OR REPLACE FUNCTION public.current_store_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.store_role_of(public.current_store_id(), auth.uid());
$$;

REVOKE ALL ON FUNCTION public.store_role_of(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.require_store_permission(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.current_store_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.store_role_of(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.require_store_permission(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_store_role() TO authenticated;

-- ── 4. Trigger: pemilik toko selalu menjadi anggota ber-peran owner ─────────
CREATE OR REPLACE FUNCTION public.ensure_store_owner_membership()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NEW.owner_id IS NULL THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.store_members (store_id, user_id, role, is_active)
  VALUES (NEW.id, NEW.owner_id, 'owner', TRUE)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role = 'owner', is_active = TRUE, updated_at = NOW();

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_store_owner_membership ON public.stores;
CREATE TRIGGER trg_ensure_store_owner_membership
  AFTER INSERT OR UPDATE OF owner_id ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.ensure_store_owner_membership();

-- Backfill: pemilik toko existing menjadi anggota owner (tanpa menyentuh data lain).
INSERT INTO public.store_members (store_id, user_id, role, is_active)
SELECT s.id, s.owner_id, 'owner', TRUE
FROM public.stores s
WHERE s.owner_id IS NOT NULL
ON CONFLICT (store_id, user_id) DO UPDATE
  SET role = 'owner', is_active = TRUE, updated_at = NOW();

-- ── 5. RLS ─────────────────────────────────────────────────────────────────
ALTER TABLE public.store_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.store_role_permissions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view own membership" ON public.store_members;
CREATE POLICY "Members can view own membership"
  ON public.store_members FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      user_id = auth.uid()
      OR public.has_store_permission(store_id, 'staff.manage')
      OR public.has_store_permission(store_id, 'reports.view')
    )
  );

-- Tidak ada policy INSERT/UPDATE/DELETE: perubahan peran hanya lewat RPC
-- SECURITY DEFINER di bawah, sehingga user tidak bisa menaikkan perannya
-- sendiri (privilege escalation).
DROP POLICY IF EXISTS "Authenticated can read role permissions" ON public.store_role_permissions;
CREATE POLICY "Authenticated can read role permissions"
  ON public.store_role_permissions FOR SELECT TO authenticated
  USING (TRUE);

REVOKE INSERT, UPDATE, DELETE ON public.store_members FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.store_role_permissions FROM authenticated, anon;
GRANT SELECT ON public.store_members TO authenticated;
GRANT SELECT ON public.store_role_permissions TO authenticated;

-- ── 6. RPC pengelolaan anggota ─────────────────────────────────────────────

-- Tambahkan anggota berdasarkan email (dipakai hanya untuk pencarian saat
-- undangan; setelah tersimpan, relasi selalu memakai user id yang stabil).
CREATE OR REPLACE FUNCTION public.upsert_store_member(
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_user UUID;
  v_existing TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)');
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar';
  END IF;

  IF v_user = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran akun sendiri';
  END IF;

  SELECT m.role INTO v_existing
  FROM public.store_members m
  WHERE m.store_id = v_store AND m.user_id = v_user
  FOR UPDATE;

  IF v_existing = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik toko tidak dapat diubah';
  END IF;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (v_store, v_user, v_role, TRUE, auth.uid())
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role = EXCLUDED.role,
        is_active = TRUE,
        invited_by = auth.uid(),
        updated_at = NOW();

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (v_store, auth.uid(), 'member.role_set', v_user, jsonb_build_object('role', v_role));

  RETURN jsonb_build_object('user_id', v_user, 'role', v_role, 'store_id', v_store);
END;
$$;

CREATE OR REPLACE FUNCTION public.deactivate_store_member(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF p_user_id = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun sendiri';
  END IF;

  SELECT m.role INTO v_role
  FROM public.store_members m
  WHERE m.store_id = v_store AND m.user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Anggota tidak ditemukan';
  END IF;
  IF v_role = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik toko tidak dapat dinonaktifkan';
  END IF;

  UPDATE public.store_members
  SET is_active = FALSE, updated_at = NOW()
  WHERE store_id = v_store AND user_id = p_user_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id)
  VALUES (v_store, auth.uid(), 'member.deactivated', p_user_id);

  RETURN jsonb_build_object('user_id', p_user_id, 'is_active', FALSE);
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_store_member(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deactivate_store_member(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_store_member(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_store_member(UUID) TO authenticated;

-- ── 7. Audit aktivitas toko (dipakai RBAC, pembelian, opname, shift) ───────
CREATE TABLE IF NOT EXISTS public.store_activity_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  target_type TEXT,
  target_id UUID,
  detail JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_store_activity_log_store
  ON public.store_activity_log (store_id, created_at DESC);

ALTER TABLE public.store_activity_log ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Managers can view store activity" ON public.store_activity_log;
CREATE POLICY "Managers can view store activity"
  ON public.store_activity_log FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'reports.view')
  );

REVOKE INSERT, UPDATE, DELETE ON public.store_activity_log FROM authenticated, anon;
GRANT SELECT ON public.store_activity_log TO authenticated;

-- ── 8. Izin minimum untuk membaca daftar anggota pada layar tim ────────────
-- `staff.manage` (owner) dan `reports.view` (manager) sudah dicakup pada
-- policy di atas; kasir hanya melihat barisnya sendiri.

COMMENT ON TABLE public.store_members IS
  'Keanggotaan user pada toko beserta peran operasional (owner/manager/cashier/warehouse/staff).';
COMMENT ON TABLE public.store_role_permissions IS
  'Matriks izin server-side, default deny. Menambah izin = migration baru.';
COMMENT ON FUNCTION public.has_store_permission(UUID, TEXT, UUID) IS
  'Cek izin efektif user pada toko. Flutter hanya menyalin hasil ini untuk UX.';

-- ================= migrations/20261103000100_phase2_01b_member_backfill.sql =================

-- ============================================================================
-- PHASE 2 — backfill keanggotaan minimal untuk akun operasional lama.
--
-- Prinsip: default deny. User yang profilnya menunjuk toko milik orang lain
-- (skenario tim lama) diberi peran minimum `staff` agar tidak kehilangan
-- akses baca sama sekali. Promosi peran dilakukan pemilik lewat RPC
-- `upsert_store_member`, bukan otomatis di migrasi ini.
-- Idempoten: hanya menambah baris yang belum ada.
-- ============================================================================

INSERT INTO public.store_members (store_id, user_id, role, is_active)
SELECT p.store_id, p.id, 'staff', TRUE
FROM public.profiles p
JOIN public.stores s ON s.id = p.store_id
WHERE p.store_id IS NOT NULL
  AND s.owner_id IS DISTINCT FROM p.id
ON CONFLICT (store_id, user_id) DO NOTHING;

COMMENT ON TABLE public.store_members IS
  'Keanggotaan user pada toko. Pemilik toko otomatis berperan owner; akun lama tanpa peran eksplisit dicatat sebagai staff oleh migration Phase 2.';

-- ================= migrations/20261103000200_phase2_02_product_metadata.sql =================

-- ============================================================================
-- PHASE 2 / SPRINT 4 — P2-02: METADATA PRODUK
--
-- Additive & idempotent. Menambah SKU/barcode (unik per toko bila diisi),
-- satuan, harga beli, klasifikasi jasa, batas stok minimum, foto.
-- Tidak menyentuh produk existing selain backfill kolom baru secara aman.
-- ============================================================================

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS sku TEXT,
  ADD COLUMN IF NOT EXISTS barcode TEXT,
  ADD COLUMN IF NOT EXISTS unit TEXT,
  ADD COLUMN IF NOT EXISTS purchase_price INTEGER,
  ADD COLUMN IF NOT EXISTS is_service BOOLEAN,
  ADD COLUMN IF NOT EXISTS min_stock INTEGER,
  ADD COLUMN IF NOT EXISTS image_url TEXT,
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN;

-- Backfill sekali saja (kolom dibiarkan nullable sampai nilai aman terisi).
UPDATE public.products SET unit = 'pcs' WHERE unit IS NULL;
UPDATE public.products SET min_stock = 0 WHERE min_stock IS NULL;
UPDATE public.products SET is_active = TRUE WHERE is_active IS NULL;

-- Produk lama yang tidak melacak stok berperilaku seperti jasa/non-stok.
-- Harga beli TIDAK dikarang: tetap NULL sampai pemilik mengisi.
UPDATE public.products
SET is_service = NOT COALESCE(track_stock, FALSE)
WHERE is_service IS NULL;

ALTER TABLE public.products
  ALTER COLUMN unit SET DEFAULT 'pcs',
  ALTER COLUMN min_stock SET DEFAULT 0,
  ALTER COLUMN is_active SET DEFAULT TRUE,
  ALTER COLUMN is_service SET DEFAULT FALSE;

ALTER TABLE public.products
  ALTER COLUMN unit SET NOT NULL,
  ALTER COLUMN min_stock SET NOT NULL,
  ALTER COLUMN is_active SET NOT NULL,
  ALTER COLUMN is_service SET NOT NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'products_purchase_price_non_negative'
      AND conrelid = 'public.products'::regclass
  ) THEN
    ALTER TABLE public.products ADD CONSTRAINT products_purchase_price_non_negative
      CHECK (purchase_price IS NULL OR purchase_price >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'products_min_stock_non_negative'
      AND conrelid = 'public.products'::regclass
  ) THEN
    ALTER TABLE public.products ADD CONSTRAINT products_min_stock_non_negative
      CHECK (min_stock >= 0);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'products_unit_not_blank'
      AND conrelid = 'public.products'::regclass
  ) THEN
    ALTER TABLE public.products ADD CONSTRAINT products_unit_not_blank
      CHECK (btrim(unit) <> '');
  END IF;
END
$$;

-- SKU/barcode unik per toko HANYA bila diisi (string kosong = tidak diisi).
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_store_sku_unique
  ON public.products (store_id, upper(btrim(sku)))
  WHERE sku IS NOT NULL AND btrim(sku) <> '';

CREATE UNIQUE INDEX IF NOT EXISTS idx_products_store_barcode_unique
  ON public.products (store_id, btrim(barcode))
  WHERE barcode IS NOT NULL AND btrim(barcode) <> '';

CREATE INDEX IF NOT EXISTS idx_products_store_active
  ON public.products (store_id, is_active);

-- Sanitasi nilai kosong menjadi NULL supaya constraint unik tidak bertenista.
UPDATE public.products SET sku = NULL WHERE sku IS NOT NULL AND btrim(sku) = '';
UPDATE public.products SET barcode = NULL WHERE barcode IS NOT NULL AND btrim(barcode) = '';

COMMENT ON COLUMN public.products.sku IS 'Kode internal produk, unik per toko bila diisi.';
COMMENT ON COLUMN public.products.barcode IS 'Barcode produk, unik per toko bila diisi.';
COMMENT ON COLUMN public.products.purchase_price IS 'Harga beli terakhir/manual; NULL bila belum diketahui (jangan dikarang).';
COMMENT ON COLUMN public.products.is_service IS 'TRUE = jasa/non-stok; tidak pernah menghasilkan mutasi stok.';
COMMENT ON COLUMN public.products.min_stock IS 'Ambang peringatan stok rendah (bukan pembatas transaksi).';

-- ================= migrations/20261103000300_phase2_03_stock_ledger.sql =================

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

-- ================= migrations/20261103000400_phase2_04_purchasing.sql =================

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

-- ================= migrations/20261103000500_phase2_05_stock_opname.sql =================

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

-- ================= migrations/20261103000600_phase2_06_cash_shift.sql =================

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

-- ================= migrations/20261104000000_phase3_01_saved_orders.sql =================

-- ============================================================================
-- PHASE 3 — P3-02: SAVED / HELD ORDERS (Cross-device, multi-terminal, atomic)
--
-- Additive & idempotent. Does not modify or drop existing tables.
-- Shared per-outlet: HP and Tablet on same store see the same held orders.
-- Optimistic locking, version check, idempotent convert-to-sale.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.saved_orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  table_name TEXT NOT NULL,
  items JSONB NOT NULL DEFAULT '[]'::jsonb,
  total_amount BIGINT NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'held'
    CHECK (status IN ('draft', 'held', 'resumed', 'converted', 'cancelled')),
  version INT NOT NULL DEFAULT 1,
  device_id TEXT,
  completed_transaction_id UUID REFERENCES public.transactions(id) ON DELETE SET NULL,
  checkout_idempotency_key TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

ALTER TABLE public.saved_orders
  ADD COLUMN IF NOT EXISTS checkout_idempotency_key TEXT;

CREATE INDEX IF NOT EXISTS idx_saved_orders_store_status
  ON public.saved_orders (store_id, status)
  WHERE status IN ('held', 'resumed');

CREATE INDEX IF NOT EXISTS idx_saved_orders_created_at
  ON public.saved_orders (store_id, created_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS idx_saved_orders_checkout_idempotency
  ON public.saved_orders (store_id, checkout_idempotency_key)
  WHERE checkout_idempotency_key IS NOT NULL;

-- RLS
ALTER TABLE public.saved_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saved_orders FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "saved_orders_select_store_members" ON public.saved_orders;
CREATE POLICY "saved_orders_select_store_members"
  ON public.saved_orders
  FOR SELECT
  TO authenticated
  USING (
    public.has_store_permission(store_id, 'pos.sell')
    OR public.has_store_permission(store_id, 'inventory.view')
  );

-- RPC: Upsert / Save Held Order
CREATE OR REPLACE FUNCTION public.save_held_order(
  p_table_name TEXT,
  p_items JSONB,
  p_total_amount BIGINT,
  p_order_id UUID DEFAULT NULL,
  p_expected_version INT DEFAULT NULL,
  p_device_id TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID;
  v_user_id UUID;
  v_existing RECORD;
  v_res JSONB;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_store_id := public.current_store_id();
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;

  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  IF p_order_id IS NOT NULL THEN
    -- Prevent accessing other store's orders
    IF EXISTS (SELECT 1 FROM public.saved_orders WHERE id = p_order_id AND store_id != v_store_id) THEN
      RAISE EXCEPTION 'Akses ditolak: pesanan bukan milik toko Anda' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_existing
    FROM public.saved_orders
    WHERE id = p_order_id AND store_id = v_store_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
    END IF;

    -- Concurrency check: Cannot modify if already converted or cancelled
    IF v_existing.status = 'converted' THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar di kasir lain.' USING ERRCODE = '23505';
    END IF;
    IF v_existing.status = 'cancelled' THEN
      RAISE EXCEPTION 'Pesanan sudah dibatalkan.' USING ERRCODE = '22000';
    END IF;

    -- Optimistic locking check
    IF p_expected_version IS NOT NULL AND v_existing.version != p_expected_version THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan telah diperbarui oleh perangkat lain (versi lokal %, versi server %).'
        , p_expected_version, v_existing.version USING ERRCODE = '40001';
    END IF;

    UPDATE public.saved_orders
    SET table_name = p_table_name,
        items = p_items,
        total_amount = p_total_amount,
        status = 'held',
        version = v_existing.version + 1,
        device_id = p_device_id,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_order_id
    RETURNING to_jsonb(saved_orders.*) INTO v_res;

    RETURN v_res;
  ELSE
    INSERT INTO public.saved_orders (
      store_id, created_by, table_name, items, total_amount, status, version, device_id, updated_at
    ) VALUES (
      v_store_id, v_user_id, p_table_name, p_items, p_total_amount, 'held', 1, p_device_id, timezone('utc'::text, now())
    ) RETURNING to_jsonb(saved_orders.*) INTO v_res;

    RETURN v_res;
  END IF;
END;
$$;

-- RPC: Delete / Cancel Held Order
CREATE OR REPLACE FUNCTION public.delete_held_order(
  p_order_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID;
  v_existing RECORD;
BEGIN
  v_store_id := public.current_store_id();
  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF v_existing.status = 'converted' THEN
    RAISE EXCEPTION 'Pesanan yang sudah dibayar tidak dapat dihapus.';
  END IF;

  DELETE FROM public.saved_orders WHERE id = p_order_id;
END;
$$;

-- RPC: Convert Held Order to Sale
-- Signature lama hanya untuk kompatibilitas internal. Aplikasi memakai overload
-- atomik di bawah agar pembuatan transaksi dan perubahan status tidak terpisah.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
  p_transaction_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID;
  v_existing RECORD;
BEGIN
  v_store_id := public.current_store_id();
  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF v_existing.status = 'converted' THEN
    IF v_existing.completed_transaction_id = p_transaction_id THEN
      RETURN;
    END IF;
    RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
      v_existing.completed_transaction_id USING ERRCODE = '23505';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.transactions
    WHERE id = p_transaction_id AND store_id = v_store_id
  ) THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan pada toko ini' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.saved_orders
  SET status = 'converted',
      completed_transaction_id = p_transaction_id,
      version = v_existing.version + 1,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_order_id;
END;
$$;

-- Checkout saved order atomik. Row lock diambil SEBELUM transaksi dibuat,
-- sehingga dua kasir tidak dapat membuat dua sale dari order yang sama.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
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
  v_store_id UUID := public.current_store_id();
  v_existing public.saved_orders%ROWTYPE;
  v_result JSONB;
  v_scoped_key TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;
  IF p_idempotency_key IS NULL OR btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'Idempotency key checkout wajib diisi';
  END IF;

  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  v_scoped_key := 'held:' || p_order_id::text || ':' || btrim(p_idempotency_key);

  IF v_existing.status = 'converted' THEN
    IF v_existing.checkout_idempotency_key IS DISTINCT FROM btrim(p_idempotency_key) THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
        v_existing.completed_transaction_id USING ERRCODE = '23505';
    END IF;

    SELECT response INTO v_result
    FROM public.rpc_idempotency
    WHERE store_id = v_store_id
      AND scope = 'create_transaction'
      AND idempotency_key = v_scoped_key;

    IF v_result IS NULL THEN
      SELECT to_jsonb(t) || jsonb_build_object(
        'transaction_items', COALESCE((
          SELECT jsonb_agg(to_jsonb(ti))
          FROM public.transaction_items ti
          WHERE ti.transaction_id = t.id
        ), '[]'::jsonb)
      ) INTO v_result
      FROM public.transactions t
      WHERE t.id = v_existing.completed_transaction_id
        AND t.store_id = v_store_id;
    END IF;

    IF v_result IS NULL THEN
      RAISE EXCEPTION 'Transaksi hasil checkout tidak ditemukan';
    END IF;
    RETURN v_result;
  END IF;

  IF v_existing.status NOT IN ('held', 'resumed') THEN
    RAISE EXCEPTION 'Pesanan tidak dapat dibayar dari status %', v_existing.status;
  END IF;

  v_result := public.create_transaction_with_items(
    p_invoice_number,
    p_total_amount,
    p_payment_method,
    p_cashier_id,
    p_items,
    p_discount_amount,
    p_is_tax_exempt,
    p_tax_exempt_reason,
    v_scoped_key
  );

  UPDATE public.saved_orders
  SET status = 'converted',
      completed_transaction_id = (v_result->>'id')::UUID,
      checkout_idempotency_key = btrim(p_idempotency_key),
      version = v_existing.version + 1,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_order_id AND store_id = v_store_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.save_held_order(TEXT, JSONB, BIGINT, UUID, INT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_held_order(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.save_held_order(TEXT, JSONB, BIGINT, UUID, INT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_held_order(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;

-- ================= migrations/20261105000000_phase3_02_saved_order_checkout_hardening.sql =================

-- ============================================================================
-- PHASE 3 FOLLOW-UP: atomic and idempotent saved-order checkout
--
-- Additive/idempotent. Apply this migration to databases that already ran
-- 20261104_phase3_01_saved_orders.sql. Do not run the fresh snapshot on them.
-- ============================================================================

ALTER TABLE public.saved_orders
  ADD COLUMN IF NOT EXISTS checkout_idempotency_key TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS idx_saved_orders_checkout_idempotency
  ON public.saved_orders (store_id, checkout_idempotency_key)
  WHERE checkout_idempotency_key IS NOT NULL;

-- Harden the legacy two-argument function for internal/backward-compatible
-- callers. Authenticated clients are revoked below because this function
-- cannot make transaction creation and order conversion atomic.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
  p_transaction_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store_id UUID;
  v_existing RECORD;
BEGIN
  v_store_id := public.current_store_id();
  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF v_existing.status = 'converted' THEN
    IF v_existing.completed_transaction_id = p_transaction_id THEN
      RETURN;
    END IF;
    RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
      v_existing.completed_transaction_id USING ERRCODE = '23505';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.transactions
    WHERE id = p_transaction_id AND store_id = v_store_id
  ) THEN
    RAISE EXCEPTION 'Transaksi tidak ditemukan pada toko ini' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.saved_orders
  SET status = 'converted',
      completed_transaction_id = p_transaction_id,
      version = v_existing.version + 1,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_order_id;
END;
$$;

-- Atomic application RPC. It locks the held order before creating the sale.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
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
  v_store_id UUID := public.current_store_id();
  v_existing public.saved_orders%ROWTYPE;
  v_result JSONB;
  v_scoped_key TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini';
  END IF;
  IF p_idempotency_key IS NULL OR btrim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'Idempotency key checkout wajib diisi';
  END IF;

  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  SELECT * INTO v_existing
  FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  v_scoped_key := 'held:' || p_order_id::text || ':' || btrim(p_idempotency_key);

  IF v_existing.status = 'converted' THEN
    IF v_existing.checkout_idempotency_key IS DISTINCT FROM btrim(p_idempotency_key) THEN
      RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
        v_existing.completed_transaction_id USING ERRCODE = '23505';
    END IF;

    SELECT response INTO v_result
    FROM public.rpc_idempotency
    WHERE store_id = v_store_id
      AND scope = 'create_transaction'
      AND idempotency_key = v_scoped_key;

    IF v_result IS NULL THEN
      SELECT to_jsonb(t) || jsonb_build_object(
        'transaction_items', COALESCE((
          SELECT jsonb_agg(to_jsonb(ti))
          FROM public.transaction_items ti
          WHERE ti.transaction_id = t.id
        ), '[]'::jsonb)
      ) INTO v_result
      FROM public.transactions t
      WHERE t.id = v_existing.completed_transaction_id
        AND t.store_id = v_store_id;
    END IF;

    IF v_result IS NULL THEN
      RAISE EXCEPTION 'Transaksi hasil checkout tidak ditemukan';
    END IF;
    RETURN v_result;
  END IF;

  IF v_existing.status NOT IN ('held', 'resumed') THEN
    RAISE EXCEPTION 'Pesanan tidak dapat dibayar dari status %', v_existing.status;
  END IF;

  v_result := public.create_transaction_with_items(
    p_invoice_number,
    p_total_amount,
    p_payment_method,
    p_cashier_id,
    p_items,
    p_discount_amount,
    p_is_tax_exempt,
    p_tax_exempt_reason,
    v_scoped_key
  );

  UPDATE public.saved_orders
  SET status = 'converted',
      completed_transaction_id = (v_result->>'id')::UUID,
      checkout_idempotency_key = btrim(p_idempotency_key),
      version = v_existing.version + 1,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_order_id AND store_id = v_store_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;

COMMENT ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) IS 'Checkout saved order atomik: row lock sebelum sale, retry aman via idempotency key.';

-- ================= migrations/20261106000000_phase0_security_readiness.sql =================

-- ============================================================================
-- PHASE 0: SECURITY READINESS
--
-- 1. Tenant binding pada profiles.store_id tidak dapat diubah oleh client.
-- 2. Tulis produk memerlukan izin RBAC products.manage selain store scope.
--
-- Forward-only dan idempotent. Perubahan tenant tetap dilakukan oleh trigger
-- atau RPC SECURITY DEFINER yang diaudit, bukan lewat update tabel dari client.
-- ============================================================================

-- Profil tetap dapat dibaca oleh pemiliknya. Update client dibatasi ke data
-- profil non-tenant; id dan store_id tidak mendapat column privilege UPDATE.
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Users can update own profile"
  ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (
    id = auth.uid()
    AND store_id = public.current_store_id()
  );

REVOKE UPDATE ON public.profiles FROM authenticated, anon;
GRANT UPDATE (full_name, email) ON public.profiles TO authenticated;

-- Policy baca produk tidak diubah. Kasir dan staf yang sah tetap dapat membaca
-- katalog toko, tetapi mutasi langsung membutuhkan products.manage.
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can create own products" ON public.products;
DROP POLICY IF EXISTS "Users can update own products" ON public.products;
DROP POLICY IF EXISTS "Users can delete own products" ON public.products;
DROP POLICY IF EXISTS "Users can create store products" ON public.products;
DROP POLICY IF EXISTS "Users can update store products" ON public.products;
DROP POLICY IF EXISTS "Users can delete store products" ON public.products;
DROP POLICY IF EXISTS "Store can create products" ON public.products;
DROP POLICY IF EXISTS "Store can update products" ON public.products;
DROP POLICY IF EXISTS "Store can delete products" ON public.products;

CREATE POLICY "Store can create products"
  ON public.products FOR INSERT TO authenticated
  WITH CHECK (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  );

CREATE POLICY "Store can update products"
  ON public.products FOR UPDATE TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  )
  WITH CHECK (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  );

CREATE POLICY "Store can delete products"
  ON public.products FOR DELETE TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'products.manage')
  );

COMMENT ON POLICY "Users can update own profile" ON public.profiles IS
  'Client hanya dapat mengubah kolom profil non-tenant; store_id tidak memiliki UPDATE privilege.';
COMMENT ON POLICY "Store can create products" ON public.products IS
  'Insert produk memerlukan scope toko aktif dan izin products.manage.';
COMMENT ON POLICY "Store can update products" ON public.products IS
  'Update produk memerlukan scope toko aktif dan izin products.manage.';
COMMENT ON POLICY "Store can delete products" ON public.products IS
  'Delete produk memerlukan scope toko aktif dan izin products.manage.';

-- ================= migrations/20261106000100_phase1b_saved_order_sync.sql =================

-- Reliable saved-order operation receipts for foreground offline sync.
-- Additive: historical saved-order RPCs remain available during rollout.

CREATE TABLE IF NOT EXISTS public.saved_order_sync_operations (
  operation_id TEXT NOT NULL,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  operation_type TEXT NOT NULL
    CHECK (operation_type IN ('saved_order.upsert', 'saved_order.delete')),
  payload JSONB NOT NULL,
  payload_hash TEXT NOT NULL,
  occurred_at TIMESTAMPTZ NOT NULL,
  client_schema_version INT NOT NULL,
  device_id TEXT,
  dependency_ids TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
  outcome TEXT NOT NULL CHECK (outcome IN ('acknowledged', 'conflict')),
  conflict_code TEXT,
  aggregate_id UUID,
  aggregate_version INT,
  server_time TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  PRIMARY KEY (user_id, store_id, operation_id)
);

CREATE INDEX IF NOT EXISTS idx_saved_order_sync_operations_store_time
  ON public.saved_order_sync_operations (store_id, server_time DESC);

ALTER TABLE public.saved_order_sync_operations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saved_order_sync_operations FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.saved_order_sync_operations FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sync_saved_order_operation(
  p_operation_id TEXT,
  p_operation_type TEXT,
  p_payload JSONB,
  p_payload_hash TEXT,
  p_occurred_at TIMESTAMPTZ,
  p_client_schema_version INT,
  p_device_id TEXT,
  p_dependency_ids TEXT[]
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_store_id UUID;
  v_receipt public.saved_order_sync_operations%ROWTYPE;
  v_order public.saved_orders%ROWTYPE;
  v_aggregate_id UUID;
  v_expected_version INT;
  v_aggregate_version INT;
  v_outcome TEXT := 'acknowledged';
  v_conflict_code TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_store_id := public.current_store_id();
  IF v_store_id IS NULL THEN
    RAISE EXCEPTION 'Toko tidak ditemukan untuk pengguna ini' USING ERRCODE = '42501';
  END IF;
  PERFORM public.require_store_permission(v_store_id, 'pos.sell');

  IF p_operation_id IS NULL OR btrim(p_operation_id) = '' THEN
    RAISE EXCEPTION 'operation_id wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_operation_type NOT IN ('saved_order.upsert', 'saved_order.delete') THEN
    RAISE EXCEPTION 'operation_type tidak didukung' USING ERRCODE = '22023';
  END IF;
  IF p_payload IS NULL OR jsonb_typeof(p_payload) != 'object' THEN
    RAISE EXCEPTION 'payload harus berupa object JSON' USING ERRCODE = '22023';
  END IF;
  IF p_payload_hash IS NULL OR btrim(p_payload_hash) = '' THEN
    RAISE EXCEPTION 'payload_hash wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'occurred_at wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_client_schema_version != 1 THEN
    RAISE EXCEPTION 'client_schema_incompatible: versi %', p_client_schema_version
      USING ERRCODE = '22023';
  END IF;

  -- Serializes first application and replay, including two foreground triggers.
  PERFORM pg_advisory_xact_lock(
    hashtext(v_user_id::TEXT || ':' || v_store_id::TEXT),
    hashtext(p_operation_id)
  );

  SELECT * INTO v_receipt
  FROM public.saved_order_sync_operations
  WHERE user_id = v_user_id
    AND store_id = v_store_id
    AND operation_id = p_operation_id;

  IF FOUND THEN
    IF v_receipt.operation_type IS DISTINCT FROM p_operation_type
       OR v_receipt.payload_hash IS DISTINCT FROM p_payload_hash
       OR v_receipt.payload IS DISTINCT FROM p_payload THEN
      RAISE EXCEPTION 'payload_mismatch: operation_id telah dipakai untuk payload lain'
        USING ERRCODE = '22000';
    END IF;

    RETURN jsonb_build_object(
      'operation_id', v_receipt.operation_id,
      'payload_hash', v_receipt.payload_hash,
      'outcome', v_receipt.outcome,
      'conflict_code', v_receipt.conflict_code,
      'aggregate_id', v_receipt.aggregate_id,
      'aggregate_version', v_receipt.aggregate_version,
      'server_time', v_receipt.server_time
    );
  END IF;

  BEGIN
    v_aggregate_id := NULLIF(p_payload->>'server_id', '')::UUID;
    v_expected_version := NULLIF(p_payload->>'expected_version', '')::INT;
  EXCEPTION WHEN invalid_text_representation THEN
    RAISE EXCEPTION 'payload identifier atau version tidak valid' USING ERRCODE = '22023';
  END;

  IF p_operation_type = 'saved_order.upsert' THEN
    IF COALESCE(btrim(p_payload->>'table_name'), '') = '' THEN
      RAISE EXCEPTION 'table_name wajib diisi' USING ERRCODE = '22023';
    END IF;
    IF jsonb_typeof(p_payload->'items') IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'items harus berupa array' USING ERRCODE = '22023';
    END IF;
    IF NOT (p_payload ? 'total_amount') OR (p_payload->>'total_amount')::BIGINT < 0 THEN
      RAISE EXCEPTION 'total_amount tidak valid' USING ERRCODE = '22023';
    END IF;

    IF v_aggregate_id IS NULL THEN
      INSERT INTO public.saved_orders (
        store_id,
        created_by,
        table_name,
        items,
        total_amount,
        status,
        version,
        device_id,
        updated_at
      ) VALUES (
        v_store_id,
        v_user_id,
        p_payload->>'table_name',
        p_payload->'items',
        (p_payload->>'total_amount')::BIGINT,
        'held',
        1,
        p_device_id,
        timezone('utc'::text, now())
      )
      RETURNING id, version INTO v_aggregate_id, v_aggregate_version;
    ELSE
      SELECT * INTO v_order
      FROM public.saved_orders
      WHERE id = v_aggregate_id AND store_id = v_store_id
      FOR UPDATE;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
      END IF;

      IF v_order.status IN ('converted', 'cancelled') THEN
        v_outcome := 'conflict';
        v_conflict_code := 'terminal_status';
        v_aggregate_version := v_order.version;
      ELSIF v_expected_version IS NULL OR v_order.version != v_expected_version THEN
        v_outcome := 'conflict';
        v_conflict_code := 'stale_version';
        v_aggregate_version := v_order.version;
      ELSE
        UPDATE public.saved_orders
        SET table_name = p_payload->>'table_name',
            items = p_payload->'items',
            total_amount = (p_payload->>'total_amount')::BIGINT,
            status = 'held',
            version = v_order.version + 1,
            device_id = p_device_id,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_aggregate_id AND store_id = v_store_id
        RETURNING version INTO v_aggregate_version;
      END IF;
    END IF;
  ELSE
    IF v_aggregate_id IS NULL THEN
      RAISE EXCEPTION 'server_id wajib untuk delete' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_order
    FROM public.saved_orders
    WHERE id = v_aggregate_id AND store_id = v_store_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
    END IF;

    IF v_order.status = 'converted' THEN
      v_outcome := 'conflict';
      v_conflict_code := 'terminal_status';
      v_aggregate_version := v_order.version;
    ELSIF v_order.status = 'cancelled' THEN
      v_aggregate_version := v_order.version;
    ELSIF v_expected_version IS NULL OR v_order.version != v_expected_version THEN
      v_outcome := 'conflict';
      v_conflict_code := 'stale_version';
      v_aggregate_version := v_order.version;
    ELSE
      UPDATE public.saved_orders
      SET status = 'cancelled',
          version = v_order.version + 1,
          device_id = p_device_id,
          updated_at = timezone('utc'::text, now())
      WHERE id = v_aggregate_id AND store_id = v_store_id
      RETURNING version INTO v_aggregate_version;
    END IF;
  END IF;

  INSERT INTO public.saved_order_sync_operations (
    operation_id,
    user_id,
    store_id,
    operation_type,
    payload,
    payload_hash,
    occurred_at,
    client_schema_version,
    device_id,
    dependency_ids,
    outcome,
    conflict_code,
    aggregate_id,
    aggregate_version
  ) VALUES (
    p_operation_id,
    v_user_id,
    v_store_id,
    p_operation_type,
    p_payload,
    p_payload_hash,
    p_occurred_at,
    p_client_schema_version,
    p_device_id,
    COALESCE(p_dependency_ids, ARRAY[]::TEXT[]),
    v_outcome,
    v_conflict_code,
    v_aggregate_id,
    v_aggregate_version
  )
  RETURNING * INTO v_receipt;

  RETURN jsonb_build_object(
    'operation_id', v_receipt.operation_id,
    'payload_hash', v_receipt.payload_hash,
    'outcome', v_receipt.outcome,
    'conflict_code', v_receipt.conflict_code,
    'aggregate_id', v_receipt.aggregate_id,
    'aggregate_version', v_receipt.aggregate_version,
    'server_time', v_receipt.server_time
  );
END;
$$;

REVOKE ALL ON FUNCTION public.sync_saved_order_operation(
  TEXT, TEXT, JSONB, TEXT, TIMESTAMPTZ, INT, TEXT, TEXT[]
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.sync_saved_order_operation(
  TEXT, TEXT, JSONB, TEXT, TIMESTAMPTZ, INT, TEXT, TEXT[]
) TO authenticated;

-- ================= migrations/20261106000200_phase2_organization_multibranch.sql =================

-- Phase 2: organization layer above existing stores (stores remain branches).
-- Additive and forward-only. No operational store_id is rewritten.

CREATE TABLE IF NOT EXISTS public.organizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  created_by UUID REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT organizations_name_not_blank CHECK (btrim(name) <> '')
);

CREATE TABLE IF NOT EXISTS public.organization_members (
  organization_id UUID NOT NULL
    REFERENCES public.organizations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  PRIMARY KEY (organization_id, user_id),
  CONSTRAINT organization_members_role_check
    CHECK (role IN ('owner', 'admin', 'member'))
);

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS organization_id UUID
    REFERENCES public.organizations(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS public.organization_backfill_issues (
  store_id UUID PRIMARY KEY REFERENCES public.stores(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  detected_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_stores_organization_active
  ON public.stores (organization_id, is_active, name);
CREATE INDEX IF NOT EXISTS idx_organization_members_user_active
  ON public.organization_members (user_id, organization_id)
  WHERE is_active;

-- Deterministic legacy mapping: one default organization per store owner.
-- The earliest branch supplies the initial organization display name.
INSERT INTO public.organizations (id, name, created_by)
SELECT DISTINCT ON (s.owner_id)
  s.owner_id,
  COALESCE(NULLIF(btrim(s.name), ''), 'Organisasi'),
  s.owner_id
FROM public.stores s
JOIN public.profiles p ON p.id = s.owner_id
WHERE s.owner_id IS NOT NULL
ORDER BY s.owner_id, s.created_at, s.id
ON CONFLICT (id) DO NOTHING;

UPDATE public.stores s
SET organization_id = s.owner_id
WHERE s.organization_id IS NULL
  AND s.owner_id IS NOT NULL
  AND EXISTS (
    SELECT 1 FROM public.organizations o WHERE o.id = s.owner_id
  );

INSERT INTO public.organization_members (
  organization_id,
  user_id,
  role,
  is_active
)
SELECT DISTINCT s.organization_id, s.owner_id, 'owner', TRUE
FROM public.stores s
WHERE s.organization_id IS NOT NULL
  AND s.owner_id IS NOT NULL
ON CONFLICT (organization_id, user_id) DO UPDATE
SET role = 'owner',
    is_active = TRUE,
    updated_at = timezone('utc'::text, now());

INSERT INTO public.organization_backfill_issues (store_id, reason)
SELECT s.id, 'missing_owner'
FROM public.stores s
WHERE s.owner_id IS NULL
  AND s.organization_id IS NULL
ON CONFLICT (store_id) DO UPDATE
SET reason = EXCLUDED.reason,
    last_seen_at = timezone('utc'::text, now());

-- Organization and branch authorization helpers. Client identifiers are
-- lookup inputs only; authenticated membership remains the proof of access.
CREATE OR REPLACE FUNCTION public.organization_role_of(
  p_organization_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT om.role
  FROM public.organization_members om
  WHERE om.organization_id = p_organization_id
    AND om.user_id = COALESCE(p_user_id, auth.uid())
    AND om.is_active
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.can_access_store(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid)
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.stores s
    CROSS JOIN actor a
    WHERE s.id = p_store_id
      AND s.is_active
      AND a.uid IS NOT NULL
      AND (
        s.owner_id = a.uid
        OR EXISTS (
          SELECT 1
          FROM public.organization_members om
          WHERE om.organization_id = s.organization_id
            AND om.user_id = a.uid
            AND om.is_active
            AND om.role IN ('owner', 'admin')
        )
        OR EXISTS (
          SELECT 1
          FROM public.store_members sm
          WHERE sm.store_id = s.id
            AND sm.user_id = a.uid
            AND sm.is_active
        )
      )
  ), FALSE);
$$;

-- Every existing store-scoped policy now rejects stale, revoked, or inactive
-- profile pointers without requiring a rewrite of every operational table.
CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT p.store_id
  FROM public.profiles p
  WHERE p.id = auth.uid()
    AND public.can_access_store(p.store_id, p.id);
$$;

CREATE OR REPLACE FUNCTION public.store_role_of(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH actor AS (SELECT COALESCE(p_user_id, auth.uid()) AS uid)
  SELECT CASE
    WHEN a.uid IS NULL OR NOT s.is_active THEN NULL
    WHEN s.owner_id = a.uid THEN 'owner'
    WHEN EXISTS (
      SELECT 1 FROM public.organization_members om
      WHERE om.organization_id = s.organization_id
        AND om.user_id = a.uid
        AND om.is_active
        AND om.role IN ('owner', 'admin')
    ) THEN 'owner'
    ELSE (
      SELECT sm.role
      FROM public.store_members sm
      WHERE sm.store_id = s.id
        AND sm.user_id = a.uid
        AND sm.is_active
      LIMIT 1
    )
  END
  FROM public.stores s
  CROSS JOIN actor a
  WHERE s.id = p_store_id;
$$;

CREATE OR REPLACE FUNCTION public.has_store_permission(
  p_store_id UUID,
  p_permission TEXT,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH effective_role AS (
    SELECT public.store_role_of(p_store_id, COALESCE(p_user_id, auth.uid())) AS role
  )
  SELECT COALESCE(
    (SELECT role FROM effective_role) = 'owner'
    OR EXISTS (
      SELECT 1
      FROM effective_role er
      JOIN public.store_role_permissions rp ON rp.role = er.role
      WHERE rp.permission = p_permission
    ),
    FALSE
  );
$$;

CREATE OR REPLACE FUNCTION public.ensure_store_organization()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.organization_id IS NULL AND NEW.owner_id IS NOT NULL THEN
    INSERT INTO public.organizations (id, name, created_by)
    VALUES (
      NEW.owner_id,
      COALESCE(NULLIF(btrim(NEW.name), ''), 'Organisasi'),
      NEW.owner_id
    )
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.organization_members (
      organization_id, user_id, role, is_active
    )
    VALUES (NEW.owner_id, NEW.owner_id, 'owner', TRUE)
    ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = 'owner',
        is_active = TRUE,
        updated_at = timezone('utc'::text, now());

    NEW.organization_id := NEW.owner_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_store_organization ON public.stores;
CREATE TRIGGER trg_ensure_store_organization
  BEFORE INSERT OR UPDATE OF owner_id, organization_id ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.ensure_store_organization();

CREATE OR REPLACE FUNCTION public.list_authorized_branches()
RETURNS TABLE (
  id UUID,
  organization_id UUID,
  organization_name TEXT,
  name TEXT,
  address TEXT,
  phone TEXT,
  business_type TEXT,
  inventory_enabled BOOLEAN,
  is_active BOOLEAN,
  role TEXT,
  is_current BOOLEAN,
  can_manage BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT
    s.id,
    s.organization_id,
    o.name,
    s.name,
    s.address,
    s.phone,
    s.business_type,
    s.inventory_enabled,
    s.is_active,
    public.store_role_of(s.id, auth.uid()),
    s.id = public.current_store_id(),
    public.organization_role_of(s.organization_id, auth.uid()) IN ('owner', 'admin')
  FROM public.stores s
  LEFT JOIN public.organizations o ON o.id = s.organization_id
  WHERE auth.uid() IS NOT NULL
    AND public.can_access_store(s.id, auth.uid())
  ORDER BY (s.id = public.current_store_id()) DESC, s.name, s.id;
$$;

CREATE OR REPLACE FUNCTION public.create_branch(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_current UUID := public.current_store_id();
  v_organization UUID;
  v_owner UUID;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = v_current;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT om.user_id INTO v_owner
  FROM public.organization_members om
  WHERE om.organization_id = v_organization
    AND om.role = 'owner'
    AND om.is_active
  ORDER BY om.created_at, om.user_id
  LIMIT 1;

  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'Owner organisasi tidak ditemukan' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.stores (
    name, owner_id, organization_id, address, phone, business_type,
    inventory_enabled, onboarding_state, onboarding_completed_at, is_active
  )
  VALUES (
    btrim(p_name), v_owner, v_organization,
    NULLIF(btrim(COALESCE(p_address, '')), ''),
    NULLIF(btrim(COALESCE(p_phone, '')), ''),
    p_business_type, COALESCE(p_inventory_enabled, FALSE),
    'ready', timezone('utc'::text, now()), TRUE
  )
  RETURNING * INTO v_branch;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_branch.id, v_actor, 'branch.created', 'store', v_branch.id,
    jsonb_build_object('organization_id', v_organization)
  );

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.switch_active_branch(p_store_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_store_id IS NULL OR NOT public.can_access_store(p_store_id, v_actor) THEN
    RAISE EXCEPTION 'Akses branch ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_branch
  FROM public.stores s
  WHERE s.id = p_store_id AND s.is_active
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Branch tidak aktif atau tidak ditemukan' USING ERRCODE = '42501';
  END IF;

  UPDATE public.profiles
  SET store_id = v_branch.id
  WHERE id = v_actor;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id
  ) VALUES (
    v_branch.id, v_actor, 'branch.switched', 'store', v_branch.id
  );

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_organization_profile(
  p_organization_id UUID,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF COALESCE(public.organization_role_of(p_organization_id, v_actor), '')
     NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Nama organisasi wajib diisi' USING ERRCODE = '22023';
  END IF;

  UPDATE public.organizations
  SET name = v_name,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_organization_id;

  RETURN jsonb_build_object('id', p_organization_id, 'name', v_name);
END;
$$;

CREATE OR REPLACE FUNCTION public.update_branch_profile(
  p_store_id UUID,
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = p_store_id;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      business_type = p_business_type,
      inventory_enabled = COALESCE(p_inventory_enabled, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id
  RETURNING * INTO v_branch;

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'address', v_branch.address,
    'phone', v_branch.phone,
    'business_type', v_branch.business_type,
    'inventory_enabled', v_branch.inventory_enabled,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_branch_active(
  p_store_id UUID,
  p_is_active BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_name TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id, s.name INTO v_organization, v_name
  FROM public.stores s
  WHERE s.id = p_store_id
  FOR UPDATE;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF p_store_id = public.current_store_id() THEN
      RAISE EXCEPTION 'Branch aktif saat ini tidak dapat dinonaktifkan'
        USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.id <> p_store_id
        AND s.is_active
    ) THEN
      RAISE EXCEPTION 'Organisasi harus memiliki minimal satu branch aktif'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  UPDATE public.stores
  SET is_active = COALESCE(p_is_active, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    UPDATE public.profiles p
    SET store_id = (
      SELECT s.id
      FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.is_active
        AND public.can_access_store(s.id, p.id)
      ORDER BY s.created_at, s.id
      LIMIT 1
    )
    WHERE p.store_id = p_store_id;
  END IF;

  RETURN jsonb_build_object(
    'id', p_store_id,
    'name', v_name,
    'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

-- Existing registered-account staff workflow, hardened for branch policy.
CREATE OR REPLACE FUNCTION public.upsert_store_member(
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_user UUID;
  v_existing TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF v_role IS NULL OR v_role NOT IN (
    'manager', 'cashier', 'warehouse', 'staff'
  ) THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_user = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran akun sendiri'
      USING ERRCODE = '42501';
  END IF;

  SELECT sm.role INTO v_existing
  FROM public.store_members sm
  WHERE sm.store_id = v_store AND sm.user_id = v_user
  FOR UPDATE;

  IF v_existing = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik branch tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1
    FROM public.store_members sm
    WHERE sm.user_id = v_user
      AND sm.store_id <> v_store
      AND sm.role = 'cashier'
      AND sm.is_active
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.store_members (
    store_id, user_id, role, is_active, invited_by
  )
  VALUES (v_store, v_user, v_role, TRUE, auth.uid())
  ON CONFLICT (store_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      is_active = TRUE,
        invited_by = auth.uid(),
        updated_at = timezone('utc'::text, now());

  -- Registered staff accounts historically own an empty onboarding placeholder.
  -- Move only a null/unready pointer; never replace an established active business.
  UPDATE public.profiles p
  SET store_id = v_store
  WHERE p.id = v_user
    AND (
      p.store_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.stores current_branch
        WHERE current_branch.id = p.store_id
          AND current_branch.onboarding_state <> 'ready'
      )
    );

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_id, detail
  )
  VALUES (
    v_store, auth.uid(), 'member.role_set', v_user,
    jsonb_build_object('role', v_role)
  );

  RETURN jsonb_build_object(
    'user_id', v_user,
    'role', v_role,
    'store_id', v_store
  );
END;
$$;

-- App bootstrap must work for an authorized staff member on a ready branch;
-- mutation RPCs for onboarding remain owner-only.
CREATE OR REPLACE FUNCTION public.get_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Email belum diverifikasi' USING ERRCODE = '42501';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch aktif tidak tersedia' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'profile_id', p.id,
    'full_name', p.full_name,
    'email', p.email,
    'store_id', s.id,
    'store_name', s.name,
    'organization_id', s.organization_id,
    'business_type', s.business_type,
    'address', s.address,
    'phone', s.phone,
    'years_in_business', s.years_in_business,
    'onboarding_state', s.onboarding_state,
    'onboarding_completed_at', s.onboarding_completed_at
  ) INTO v_result
  FROM public.profiles p
  JOIN public.stores s ON s.id = v_store
  WHERE p.id = v_actor;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'Profil branch tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.upsert_organization_member(
  p_organization_id UUID,
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_user UUID;
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF public.organization_role_of(p_organization_id, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya owner organisasi yang dapat mengelola anggota organisasi'
      USING ERRCODE = '42501';
  END IF;
  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'Peran organisasi tidak valid' USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_user = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran organisasi akun sendiri'
      USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.organization_members om
    WHERE om.organization_id = p_organization_id
      AND om.user_id = v_user
      AND om.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Peran owner organisasi tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.organization_members (
    organization_id, user_id, role, is_active
  )
  VALUES (p_organization_id, v_user, v_role, TRUE)
  ON CONFLICT (organization_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      is_active = TRUE,
      updated_at = timezone('utc'::text, now());

  RETURN jsonb_build_object(
    'organization_id', p_organization_id,
    'user_id', v_user,
    'role', v_role,
    'is_active', TRUE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.deactivate_organization_member(
  p_organization_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_role TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF public.organization_role_of(p_organization_id, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya owner organisasi yang dapat mengelola anggota organisasi'
      USING ERRCODE = '42501';
  END IF;
  IF p_user_id = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun sendiri'
      USING ERRCODE = '42501';
  END IF;

  SELECT om.role INTO v_role
  FROM public.organization_members om
  WHERE om.organization_id = p_organization_id
    AND om.user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Anggota organisasi tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_role = 'owner' THEN
    RAISE EXCEPTION 'Owner organisasi tidak dapat dinonaktifkan'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.organization_members
  SET is_active = FALSE,
      updated_at = timezone('utc'::text, now())
  WHERE organization_id = p_organization_id
    AND user_id = p_user_id;

  RETURN jsonb_build_object(
    'organization_id', p_organization_id,
    'user_id', p_user_id,
    'is_active', FALSE
  );
END;
$$;

ALTER TABLE public.organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_backfill_issues ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Members can view organizations" ON public.organizations;
CREATE POLICY "Members can view organizations"
  ON public.organizations FOR SELECT TO authenticated
  USING (
    public.organization_role_of(id, auth.uid()) IS NOT NULL
  );

DROP POLICY IF EXISTS "Members can view own organization membership"
  ON public.organization_members;
CREATE POLICY "Members can view own organization membership"
  ON public.organization_members FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Authorized users can view stores" ON public.stores;
DROP POLICY IF EXISTS "Store can view own store" ON public.stores;
CREATE POLICY "Authorized users can view stores"
  ON public.stores FOR SELECT TO authenticated
  USING (public.can_access_store(id, auth.uid()));

DROP POLICY IF EXISTS "Authorized owners can update stores" ON public.stores;
DROP POLICY IF EXISTS "Store can own store" ON public.stores;
CREATE POLICY "Authorized owners can update stores"
  ON public.stores FOR UPDATE TO authenticated
  USING (public.has_store_permission(id, 'store.settings'))
  WITH CHECK (public.has_store_permission(id, 'store.settings'));

REVOKE ALL ON TABLE public.organizations FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.organization_members FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.organization_backfill_issues FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.organizations TO authenticated;
GRANT SELECT ON public.organization_members TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.stores FROM authenticated, anon;
GRANT UPDATE (name, address, phone, tax_enabled, tax_rate, inventory_enabled, updated_at)
  ON public.stores TO authenticated;

REVOKE ALL ON FUNCTION public.organization_role_of(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_store(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_authorized_branches() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_branch(TEXT, TEXT, TEXT, TEXT, BOOLEAN)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.switch_active_branch(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.organization_role_of(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_store(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_authorized_branches() TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_branch(TEXT, TEXT, TEXT, TEXT, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.switch_active_branch(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_business_onboarding() TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_organization_member(UUID, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_organization_member(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  TO authenticated;

-- ================= migrations/20261108000000_phase2_07_security_forward_fix.sql =================

-- Forward-only security fix. Business rows and historical transactions are not rewritten.
-- Transaction writes are RPC-only for API roles.

DROP POLICY IF EXISTS "Store can create transactions" ON public.transactions;
DROP POLICY IF EXISTS "Store can update transactions" ON public.transactions;
DROP POLICY IF EXISTS "Store can insert transaction items" ON public.transaction_items;

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.transactions, public.transaction_items
  FROM PUBLIC, anon, authenticated;
REVOKE SELECT
  ON TABLE public.transactions, public.transaction_items
  FROM PUBLIC, anon;
GRANT SELECT
  ON TABLE public.transactions, public.transaction_items
  TO authenticated;

-- Organization writes are RPC-only. Read access remains policy-scoped.

REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.organizations, public.organization_members
  FROM PUBLIC, anon, authenticated;
REVOKE SELECT
  ON TABLE public.organizations, public.organization_members
  FROM PUBLIC, anon;
GRANT SELECT
  ON TABLE public.organizations, public.organization_members
  TO authenticated;

REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN
  ON TABLE public.organization_backfill_issues
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.update_organization_profile(UUID, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_organization_member(UUID, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deactivate_organization_member(UUID, UUID)
  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_organization_member(UUID, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_organization_member(UUID, UUID)
  TO authenticated;

-- Remove permissive store policies superseded by RPCs and RBAC.

DROP POLICY IF EXISTS "Store can create own store" ON public.stores;
DROP POLICY IF EXISTS "Store can update own store" ON public.stores;

-- Existing helper signatures remain, but callers may only inspect auth.uid().
-- Private helpers support the one trusted branch-fallback lookup.

CREATE OR REPLACE FUNCTION public.private_organization_role_of(
  p_organization_id UUID,
  p_user_id UUID
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT om.role
  FROM public.organization_members om
  WHERE om.organization_id = p_organization_id
    AND om.user_id = p_user_id
    AND om.is_active
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.private_can_access_store(
  p_store_id UUID,
  p_user_id UUID
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.stores s
    WHERE s.id = p_store_id
      AND s.is_active
      AND p_user_id IS NOT NULL
      AND (
        s.owner_id = p_user_id
        OR EXISTS (
          SELECT 1
          FROM public.organization_members om
          WHERE om.organization_id = s.organization_id
            AND om.user_id = p_user_id
            AND om.is_active
            AND om.role IN ('owner', 'admin')
        )
        OR EXISTS (
          SELECT 1
          FROM public.store_members sm
          WHERE sm.store_id = s.id
            AND sm.user_id = p_user_id
            AND sm.is_active
        )
      )
  ), FALSE);
$$;

CREATE OR REPLACE FUNCTION public.private_store_role_of(
  p_store_id UUID,
  p_user_id UUID
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN p_user_id IS NULL OR NOT s.is_active THEN NULL
    WHEN s.owner_id = p_user_id THEN 'owner'
    WHEN EXISTS (
      SELECT 1
      FROM public.organization_members om
      WHERE om.organization_id = s.organization_id
        AND om.user_id = p_user_id
        AND om.is_active
        AND om.role IN ('owner', 'admin')
    ) THEN 'owner'
    ELSE (
      SELECT sm.role
      FROM public.store_members sm
      WHERE sm.store_id = s.id
        AND sm.user_id = p_user_id
        AND sm.is_active
      LIMIT 1
    )
  END
  FROM public.stores s
  WHERE s.id = p_store_id;
$$;

CREATE OR REPLACE FUNCTION public.private_has_store_permission(
  p_store_id UUID,
  p_permission TEXT,
  p_user_id UUID
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH effective_role AS (
    SELECT public.private_store_role_of(p_store_id, p_user_id) AS role
  )
  SELECT COALESCE(
    (SELECT role FROM effective_role) = 'owner'
    OR EXISTS (
      SELECT 1
      FROM effective_role er
      JOIN public.store_role_permissions rp ON rp.role = er.role
      WHERE rp.permission = p_permission
    ),
    FALSE
  );
$$;

REVOKE ALL ON FUNCTION public.private_organization_role_of(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_can_access_store(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_store_role_of(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_has_store_permission(UUID, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.organization_role_of(
  p_organization_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN NULL
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN NULL
    ELSE public.private_organization_role_of(p_organization_id, auth.uid())
  END;
$$;

CREATE OR REPLACE FUNCTION public.can_access_store(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN FALSE
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN FALSE
    ELSE public.private_can_access_store(p_store_id, auth.uid())
  END;
$$;

CREATE OR REPLACE FUNCTION public.store_role_of(
  p_store_id UUID,
  p_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN NULL
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN NULL
    ELSE public.private_store_role_of(p_store_id, auth.uid())
  END;
$$;

CREATE OR REPLACE FUNCTION public.has_store_permission(
  p_store_id UUID,
  p_permission TEXT,
  p_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN FALSE
    WHEN p_user_id IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() THEN FALSE
    ELSE public.private_has_store_permission(
      p_store_id,
      p_permission,
      auth.uid()
    )
  END;
$$;

REVOKE ALL ON FUNCTION public.organization_role_of(UUID, UUID)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_store(UUID, UUID)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.store_role_of(UUID, UUID)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_store_permission(UUID, TEXT, UUID)
  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.organization_role_of(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_access_store(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.store_role_of(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_store_permission(UUID, TEXT, UUID)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.set_branch_active(
  p_store_id UUID,
  p_is_active BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_name TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id, s.name INTO v_organization, v_name
  FROM public.stores s
  WHERE s.id = p_store_id
  FOR UPDATE;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF p_store_id = public.current_store_id() THEN
      RAISE EXCEPTION 'Branch aktif saat ini tidak dapat dinonaktifkan'
        USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.id <> p_store_id
        AND s.is_active
    ) THEN
      RAISE EXCEPTION 'Organisasi harus memiliki minimal satu branch aktif'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  UPDATE public.stores
  SET is_active = COALESCE(p_is_active, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    UPDATE public.profiles p
    SET store_id = (
      SELECT s.id
      FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.is_active
        AND public.private_can_access_store(s.id, p.id)
      ORDER BY s.created_at, s.id
      LIMIT 1
    )
    WHERE p.store_id = p_store_id;
  END IF;

  RETURN jsonb_build_object(
    'id', p_store_id,
    'name', v_name,
    'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  TO authenticated;

-- Hosted prechecks found no violations. NOT VALID avoids a scan during ADD.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.stores'::regclass
      AND conname = 'stores_tax_rate_range'
  ) THEN
    ALTER TABLE public.stores
      ADD CONSTRAINT stores_tax_rate_range
      CHECK (tax_rate >= 0 AND tax_rate <= 100) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.transactions'::regclass
      AND conname = 'transactions_discount_non_negative'
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_discount_non_negative
      CHECK (discount_amount >= 0) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.transactions'::regclass
      AND conname = 'transactions_payment_method_check'
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_payment_method_check
      CHECK (payment_method IN ('Cash', 'EDC', 'Transfer')) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.transactions'::regclass
      AND conname = 'transactions_status_check'
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_status_check
      CHECK (status IN ('completed', 'voided')) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.transaction_items'::regclass
      AND conname = 'transaction_items_discount_non_negative'
  ) THEN
    ALTER TABLE public.transaction_items
      ADD CONSTRAINT transaction_items_discount_non_negative
      CHECK (discount_amount >= 0) NOT VALID;
  END IF;
END
$$;

ALTER TABLE public.stores
  VALIDATE CONSTRAINT stores_tax_rate_range;
ALTER TABLE public.transactions
  VALIDATE CONSTRAINT transactions_discount_non_negative;
ALTER TABLE public.transactions
  VALIDATE CONSTRAINT transactions_payment_method_check;
ALTER TABLE public.transactions
  VALIDATE CONSTRAINT transactions_status_check;
ALTER TABLE public.transaction_items
  VALIDATE CONSTRAINT transaction_items_discount_non_negative;

-- employee_clock_in() relies on one row per employee per Jakarta day.
-- The second index supports store-scoped date-range reads.
CREATE UNIQUE INDEX IF NOT EXISTS idx_attendance_one_per_day
  ON public.attendance_records (
    employee_id,
    ((clock_in AT TIME ZONE 'Asia/Jakarta')::DATE)
  );

CREATE INDEX IF NOT EXISTS idx_attendance_store_clockin
  ON public.attendance_records (store_id, clock_in);

-- ---------------------------------------------------------------------------
-- 6. Restore missing daily expense integrity trigger.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.guard_expense_today()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.expense_date := v_today;
    IF NEW.created_by IS NULL THEN
      NEW.created_by := auth.uid();
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.expense_date <> v_today THEN
      RAISE EXCEPTION 'Hanya pengeluaran hari ini yang bisa dihapus';
    END IF;
    RETURN OLD;
  ELSIF TG_OP = 'UPDATE' THEN
    RAISE EXCEPTION 'Pengeluaran tidak bisa diubah';
  END IF;
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_expense_today() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.guard_expense_today() TO authenticated;

DROP TRIGGER IF EXISTS guard_expense_today ON public.daily_expenses;
CREATE TRIGGER guard_expense_today
  BEFORE INSERT OR UPDATE OR DELETE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.guard_expense_today();

-- ================= migrations/20261109000000_phase3_register_foundation.sql =================

-- Phase 3 B1: logical registers and historical-safe attribution.
-- Forward-only and replay-safe. No historical transaction is assigned to a
-- register unless its existing shift proves the attribution.

CREATE TABLE IF NOT EXISTS public.registers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE RESTRICT,
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT registers_code_not_blank CHECK (btrim(code) <> ''),
  CONSTRAINT registers_name_not_blank CHECK (btrim(name) <> '')
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_registers_store_normalized_code
  ON public.registers (store_id, upper(btrim(code)));

CREATE UNIQUE INDEX IF NOT EXISTS idx_registers_store_id_id
  ON public.registers (store_id, id);

CREATE INDEX IF NOT EXISTS idx_registers_store_active
  ON public.registers (store_id, is_active, name);

INSERT INTO public.registers (id, store_id, code, name, is_active, created_by)
SELECT s.id, s.id, 'REG-01', 'Kasir Utama', TRUE, s.owner_id
FROM public.stores s
ON CONFLICT (id) DO NOTHING;

CREATE OR REPLACE FUNCTION public.ensure_default_register_for_store()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.registers (
    id, store_id, code, name, is_active, created_by
  ) VALUES (
    NEW.id, NEW.id, 'REG-01', 'Kasir Utama', TRUE, NEW.owner_id
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_default_register ON public.stores;
CREATE TRIGGER trg_ensure_default_register
  AFTER INSERT ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.ensure_default_register_for_store();

ALTER TABLE public.cash_shifts
  ADD COLUMN IF NOT EXISTS register_id UUID;

ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS register_id UUID;

-- All existing shifts come from the single-register era and therefore map
-- unambiguously to the deterministic default register of their own store.
UPDATE public.cash_shifts cs
SET register_id = cs.store_id
WHERE cs.register_id IS NULL;

-- A historical transaction is attributed only when its existing shift proves
-- the register. Transactions without a shift remain legacy/unattributed.
UPDATE public.transactions t
SET register_id = cs.register_id
FROM public.cash_shifts cs
WHERE t.shift_id = cs.id
  AND t.register_id IS NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_store_register_fkey'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_store_register_fkey
      FOREIGN KEY (store_id, register_id)
      REFERENCES public.registers(store_id, id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_id_register_key'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_id_register_key UNIQUE (id, register_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_store_register_fkey'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_store_register_fkey
      FOREIGN KEY (store_id, register_id)
      REFERENCES public.registers(store_id, id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_shift_register_fkey'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_shift_register_fkey
      FOREIGN KEY (shift_id, register_id)
      REFERENCES public.cash_shifts(id, register_id)
      ON DELETE RESTRICT;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'transactions_shift_register_pair_check'
      AND conrelid = 'public.transactions'::regclass
  ) THEN
    ALTER TABLE public.transactions
      ADD CONSTRAINT transactions_shift_register_pair_check
      CHECK (
        (shift_id IS NULL AND register_id IS NULL)
        OR (shift_id IS NOT NULL AND register_id IS NOT NULL)
      );
  END IF;
END
$$;

-- Transitional compatibility for Foundation and Expand: the existing shift
-- RPC does not accept a register. The separately approved Enforce migration
-- removes this trigger after legacy client rollout is verified.
CREATE OR REPLACE FUNCTION public.assign_default_register_to_legacy_shift()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.register_id IS NULL THEN
    NEW.register_id := NEW.store_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_default_register_to_legacy_shift
  ON public.cash_shifts;
CREATE TRIGGER trg_assign_default_register_to_legacy_shift
  BEFORE INSERT ON public.cash_shifts
  FOR EACH ROW EXECUTE FUNCTION public.assign_default_register_to_legacy_shift();

CREATE OR REPLACE FUNCTION public.assign_register_from_legacy_shift()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.register_id IS NULL AND NEW.shift_id IS NOT NULL THEN
    SELECT cs.register_id INTO NEW.register_id
    FROM public.cash_shifts cs
    WHERE cs.id = NEW.shift_id;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_assign_register_from_legacy_shift
  ON public.transactions;
CREATE TRIGGER trg_assign_register_from_legacy_shift
  BEFORE INSERT ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.assign_register_from_legacy_shift();

-- Read-only preflight. The checks below only diagnose; they never close a shift,
-- delete a row, or invent counted cash. Violating data must be reconciled by a
-- human before this migration can apply.
DO $$
DECLARE
  v_problems TEXT[] := ARRAY[]::TEXT[];
  v_samples TEXT;
BEGIN
  SELECT string_agg(register_id::TEXT, ', ' ORDER BY register_id) INTO v_samples
  FROM (
    SELECT register_id
    FROM public.cash_shifts
    WHERE status = 'open'
    GROUP BY register_id
    HAVING count(*) > 1
    LIMIT 5
  ) duplicates;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'dua atau lebih shift open pada register yang sama (register_id: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(opened_by::TEXT, ', ' ORDER BY opened_by) INTO v_samples
  FROM (
    SELECT opened_by
    FROM public.cash_shifts
    WHERE status = 'open' AND opened_by IS NOT NULL
    GROUP BY opened_by
    HAVING count(*) > 1
    LIMIT 5
  ) duplicates;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'satu kasir memegang lebih dari satu shift open (opened_by: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(id::TEXT, ', ' ORDER BY id) INTO v_samples
  FROM (
    SELECT cs.id
    FROM public.cash_shifts cs
    LEFT JOIN public.profiles p ON p.id = cs.opened_by
    WHERE cs.status = 'open'
      AND (cs.opened_by IS NULL OR p.id IS NULL)
    LIMIT 5
  ) invalid_cashier;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'shift open tanpa kasir yang valid (shift_id: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(id::TEXT, ', ' ORDER BY id) INTO v_samples
  FROM (
    SELECT cs.id
    FROM public.cash_shifts cs
    LEFT JOIN public.registers r
      ON r.id = cs.register_id AND r.store_id = cs.store_id
    WHERE cs.status = 'open' AND r.id IS NULL
    LIMIT 5
  ) invalid_register;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'shift open tanpa register yang dapat dibackfill (shift_id: %s)',
      v_samples
    );
  END IF;

  SELECT string_agg(id::TEXT, ', ' ORDER BY id) INTO v_samples
  FROM (
    SELECT t.id
    FROM public.transactions t
    JOIN public.cash_shifts cs ON cs.id = t.shift_id
    WHERE t.store_id <> cs.store_id
       OR t.register_id IS DISTINCT FROM cs.register_id
    LIMIT 5
  ) mismatched;
  IF v_samples IS NOT NULL THEN
    v_problems := v_problems || format(
      'store/register/shift tidak konsisten pada transaksi (transaction_id: %s)',
      v_samples
    );
  END IF;

  IF array_length(v_problems, 1) > 0 THEN
    RAISE EXCEPTION
      'PREFLIGHT Phase 3 gagal: data shift/register perlu rekonsiliasi manual:%',
      E'\n- ' || array_to_string(v_problems, E'\n- ')
      USING ERRCODE = '23514';
  END IF;
END
$$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shifts_one_open_per_register
  ON public.cash_shifts (register_id)
  WHERE status = 'open';

CREATE UNIQUE INDEX IF NOT EXISTS idx_cash_shifts_one_open_per_cashier
  ON public.cash_shifts (opened_by)
  WHERE status = 'open' AND opened_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_cash_shifts_store_register_opened
  ON public.cash_shifts (store_id, register_id, opened_at DESC);

CREATE INDEX IF NOT EXISTS idx_transactions_store_register_shift
  ON public.transactions (store_id, register_id, shift_id);

-- The new guards are in place before the obsolete store-wide guard is removed,
-- so the migration transaction never exposes an unprotected open-shift state.
DROP INDEX IF EXISTS public.idx_cash_shifts_one_open_per_store;

ALTER TABLE public.registers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authorized users can view registers"
  ON public.registers;
CREATE POLICY "Authorized users can view registers"
  ON public.registers FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.can_access_store(store_id)
  );

REVOKE ALL ON TABLE public.registers FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.registers TO authenticated;

REVOKE ALL ON FUNCTION public.ensure_default_register_for_store()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assign_default_register_to_legacy_shift()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assign_register_from_legacy_shift()
  FROM PUBLIC, anon, authenticated;

COMMENT ON TABLE public.registers IS
  'Logical cash drawers per store. Device binding is local UX state, never authorization.';
COMMENT ON COLUMN public.transactions.register_id IS
  'Register attribution. NULL is retained only for legacy transactions without provable shift attribution.';

-- ================= migrations/20261109000100_phase3_register_expand.sql =================

-- Phase 3 Stage 2 EXPAND: register-aware RPC, isolated financial engine,
-- reconciliation, legacy compatibility telemetry, and private internal paths.
-- Legacy mutators remain available until the separately approved enforce stage.

ALTER TABLE public.rpc_idempotency
  ADD COLUMN IF NOT EXISTS actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS register_id UUID REFERENCES public.registers(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS shift_id UUID REFERENCES public.cash_shifts(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS payload_hash TEXT;

CREATE INDEX IF NOT EXISTS idx_rpc_idempotency_actor_register
  ON public.rpc_idempotency (actor_id, register_id, created_at DESC);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'cash_shifts_open_requires_register'
      AND conrelid = 'public.cash_shifts'::regclass
  ) THEN
    ALTER TABLE public.cash_shifts
      ADD CONSTRAINT cash_shifts_open_requires_register
      CHECK (status <> 'open' OR register_id IS NOT NULL);
  END IF;
END
$$;

-- The old checkout implementation owns a legacy idempotency cache. Rename it
-- once, then replace it with one financial core that has no receipt lookup.
DO $$
BEGIN
  IF to_regprocedure(
       'public.create_transaction_with_items_internal(uuid,uuid,uuid,uuid,text,integer,text,uuid,jsonb,integer,boolean,text)'
     ) IS NULL
     AND to_regprocedure(
       'public.create_transaction_with_items_legacy_engine(text,integer,text,uuid,jsonb,integer,boolean,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.create_transaction_with_items(
      TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
    ) RENAME TO create_transaction_with_items_legacy_engine;
  END IF;
END
$$;

-- Keep the Phase 2 implementations behind private names so the public legacy
-- signatures can add rollout telemetry without changing their behavior.
DO $$
BEGIN
  IF to_regprocedure(
       'public.open_cash_shift_legacy_internal(integer,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
      RENAME TO open_cash_shift_legacy_internal;
  END IF;
  IF to_regprocedure(
       'public.close_cash_shift_legacy_internal(uuid,integer,text,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
      RENAME TO close_cash_shift_legacy_internal;
  END IF;
  IF to_regprocedure(
       'public.record_cash_movement_legacy_internal(uuid,text,integer,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
      RENAME TO record_cash_movement_legacy_internal;
  END IF;
  IF to_regprocedure(
       'public.convert_held_order_to_sale_legacy_internal(uuid,text,integer,text,uuid,jsonb,integer,boolean,text,text)'
     ) IS NULL THEN
    ALTER FUNCTION public.convert_held_order_to_sale(
      UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
    ) RENAME TO convert_held_order_to_sale_legacy_internal;
  END IF;
END
$$;

REVOKE ALL ON FUNCTION public.open_cash_shift_legacy_internal(INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.close_cash_shift_legacy_internal(
  UUID, INTEGER, TEXT, TEXT, TEXT
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_cash_movement_legacy_internal(
  UUID, TEXT, INTEGER, TEXT
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale_legacy_internal(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon, authenticated, service_role;

ALTER FUNCTION public.open_cash_shift_legacy_internal(INTEGER, TEXT, TEXT)
  SET search_path = pg_catalog, public;
ALTER FUNCTION public.close_cash_shift_legacy_internal(
  UUID, INTEGER, TEXT, TEXT, TEXT
) SET search_path = pg_catalog, public;
ALTER FUNCTION public.record_cash_movement_legacy_internal(
  UUID, TEXT, INTEGER, TEXT
) SET search_path = pg_catalog, public;
ALTER FUNCTION public.convert_held_order_to_sale_legacy_internal(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) SET search_path = pg_catalog, public;

CREATE OR REPLACE FUNCTION public.record_phase3_legacy_rpc_usage(
  p_store_id UUID,
  p_rpc_name TEXT,
  p_register_id UUID DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF auth.uid() IS NULL
     OR p_store_id IS NULL
     OR public.current_store_id() IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Akses telemetry legacy ditolak' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    p_store_id, auth.uid(), 'phase3.legacy_rpc_used', 'rpc', NULL,
    jsonb_build_object(
      'rpc_name', p_rpc_name,
      'register_id', p_register_id,
      'recorded_at', NOW()
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.record_phase3_legacy_rpc_usage(UUID, TEXT, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- Enforce readiness needs positive evidence of v2 clients, not just the absence
-- of legacy telemetry. Each v2 write records one row per actor/store/RPC/day.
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
       'record_cash_movement_v2'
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
    RAISE EXCEPTION 'Akses shift aktif ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT cs.id INTO v_shift
  FROM public.cash_shifts cs
  JOIN public.registers r
    ON r.id = cs.register_id AND r.store_id = cs.store_id
  WHERE cs.store_id = p_store_id
    AND cs.register_id = p_register_id
    AND cs.status = 'open'
    AND cs.opened_by = p_actor_id
    AND r.is_active
  FOR UPDATE OF cs;

  IF v_shift IS NULL THEN
    RAISE EXCEPTION
      'Shift kasir belum dibuka pada register ini atau bukan milik pengguna aktif.'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN v_shift;
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_active_shift_v2(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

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
    RAISE EXCEPTION 'Register dan shift harus diberikan bersama'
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
      AND cs.opened_by = p_actor_id
      AND r.is_active
    FOR UPDATE OF cs;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Shift dan register transaksi tidak cocok atau sudah ditutup'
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

REVOKE ALL ON FUNCTION public.create_transaction_with_items_internal(
  UUID, UUID, UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.apply_stock_movement(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, UUID, TEXT, TEXT, UUID, BOOLEAN
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

DROP FUNCTION IF EXISTS public.create_transaction_with_items_legacy_engine(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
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
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_shift UUID;
  v_register UUID;
  v_shift_required BOOLEAN := FALSE;
  v_cached JSONB;
  v_result JSONB;
  v_hash TEXT;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_cashier_id IS NOT NULL AND p_cashier_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
  END IF;

  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'create_transaction_with_items', v_store
  );

  -- Same lock namespace as the v2 checkout so a retry that crosses a client
  -- upgrade serialises against the v2 path instead of racing it.
  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext(
      'sale-v2:' || v_store::TEXT || ':' || p_idempotency_key
    ));
    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store
      AND scope = 'create_transaction'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  SELECT COALESCE(require_open_shift, FALSE)
  INTO v_shift_required
  FROM public.stores
  WHERE id = v_store;

  SELECT cs.id, cs.register_id INTO v_shift, v_register
  FROM public.cash_shifts cs
  WHERE cs.store_id = v_store
    AND cs.register_id = v_store
    AND cs.status = 'open'
    AND cs.opened_by = v_actor
  FOR UPDATE;

  IF v_shift IS NULL AND v_shift_required THEN
    RAISE EXCEPTION
      'Shift kasir belum dibuka pada register legacy default.';
  END IF;

  v_result := public.create_transaction_with_items_internal(
    v_actor, v_store, v_register, v_shift,
    p_invoice_number, p_total_amount, p_payment_method, v_actor,
    p_items, p_discount_amount, p_is_tax_exempt, p_tax_exempt_reason
  );

  IF p_idempotency_key IS NOT NULL THEN
    -- Store the v2-compatible payload hash and context so a v2 retry can prove
    -- this receipt is the same business operation. Receipts written before the
    -- Expand stage keep NULL context and are never adopted by v2.
    v_hash := md5(jsonb_build_object(
      'register_id', v_store,
      'invoice_number', p_invoice_number,
      'total_amount', p_total_amount,
      'payment_method', p_payment_method,
      'cashier_id', v_actor,
      'items', p_items,
      'discount_amount', p_discount_amount,
      'is_tax_exempt', p_is_tax_exempt,
      'tax_exempt_reason', NULLIF(btrim(COALESCE(p_tax_exempt_reason, '')), '')
    )::TEXT);
    INSERT INTO public.rpc_idempotency (
      store_id, scope, idempotency_key, actor_id, register_id,
      shift_id, payload_hash, response
    ) VALUES (
      v_store, 'create_transaction', p_idempotency_key, v_actor, v_store,
      v_shift, v_hash, v_result
    ) ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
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

CREATE OR REPLACE FUNCTION public.list_authorized_registers(
  p_include_inactive BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  IF v_store IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  RETURN COALESCE((
    SELECT jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'store_id', r.store_id,
        'code', r.code,
        'name', r.name,
        'is_active', r.is_active,
        'active_shift_id', cs.id,
        'active_shift_owner_id', cs.opened_by
      ) ORDER BY r.name, r.code
    )
    FROM public.registers r
    LEFT JOIN public.cash_shifts cs
      ON cs.register_id = r.id AND cs.status = 'open'
    WHERE r.store_id = v_store
      AND (COALESCE(p_include_inactive, FALSE) OR r.is_active)
  ), '[]'::JSONB);
END;
$$;

CREATE OR REPLACE FUNCTION public.create_register(
  p_code TEXT,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_id UUID;
  v_code TEXT := upper(NULLIF(btrim(COALESCE(p_code, '')), ''));
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
BEGIN
  IF v_store IS NULL OR public.store_role_of(v_store) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Akses pengelolaan register ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION 'Kode dan nama register wajib diisi' USING ERRCODE = '23514';
  END IF;
  INSERT INTO public.registers (store_id, code, name, created_by)
  VALUES (v_store, v_code, v_name, auth.uid())
  RETURNING id INTO v_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'register.created', 'register', v_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );
  RETURN jsonb_build_object(
    'id', v_id, 'store_id', v_store, 'code', v_code,
    'name', v_name, 'is_active', TRUE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_register(
  p_register_id UUID,
  p_code TEXT,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_code TEXT := upper(NULLIF(btrim(COALESCE(p_code, '')), ''));
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
  v_active BOOLEAN;
BEGIN
  IF v_store IS NULL OR public.store_role_of(v_store) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Akses pengelolaan register ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION 'Kode dan nama register wajib diisi' USING ERRCODE = '23514';
  END IF;
  UPDATE public.registers
  SET code = v_code, name = v_name, updated_at = NOW()
  WHERE id = p_register_id AND store_id = v_store
  RETURNING is_active INTO v_active;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'register.updated', 'register', p_register_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'store_id', v_store, 'code', v_code,
    'name', v_name, 'is_active', v_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_register_active(
  p_register_id UUID,
  p_is_active BOOLEAN,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  IF v_store IS NULL OR public.store_role_of(v_store) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Akses pengelolaan register ditolak' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.registers
  WHERE id = p_register_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF v_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan penonaktifan register wajib diisi' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.cash_shifts
      WHERE register_id = p_register_id AND status = 'open'
    ) THEN
      RAISE EXCEPTION 'Register masih memiliki shift aktif' USING ERRCODE = '23514';
    END IF;
  END IF;
  UPDATE public.registers
  SET is_active = COALESCE(p_is_active, FALSE), updated_at = NOW()
  WHERE id = p_register_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(),
    CASE WHEN COALESCE(p_is_active, FALSE)
      THEN 'register.activated' ELSE 'register.deactivated' END,
    'register', p_register_id,
    jsonb_build_object('reason', v_reason)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'is_active', COALESCE(p_is_active, FALSE)
  );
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
  v_existing UUID;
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
  SELECT id INTO v_existing FROM public.cash_shifts
  WHERE register_id = p_register_id AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Register sudah memiliki shift aktif (%)', v_existing;
  END IF;
  SELECT id INTO v_existing FROM public.cash_shifts
  WHERE opened_by = v_actor AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Kasir sudah memiliki shift aktif (%)', v_existing;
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
  v_result JSONB;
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
  SELECT jsonb_build_object(
    'id', cs.id, 'store_id', cs.store_id, 'register_id', cs.register_id,
    'shift_number', cs.shift_number, 'status', cs.status,
    'opening_cash', cs.opening_cash, 'opened_by', cs.opened_by,
    'opened_at', cs.opened_at
  ) INTO v_result
  FROM public.cash_shifts cs
  WHERE cs.register_id = p_register_id AND cs.status = 'open';
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_transaction_with_items_v2(
  p_register_id UUID,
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
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_hash TEXT;
  v_receipt public.rpc_idempotency%ROWTYPE;
  v_result JSONB;
  v_shift UUID;
  v_transaction UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'pos.sell');
  PERFORM public.report_phase3_client_capability('create_transaction_with_items_v2');
  IF p_cashier_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'cashier_id tidak sesuai dengan pengguna yang login';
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
    'invoice_number', p_invoice_number,
    'total_amount', p_total_amount,
    'payment_method', p_payment_method,
    'cashier_id', p_cashier_id,
    'items', p_items,
    'discount_amount', p_discount_amount,
    'is_tax_exempt', p_is_tax_exempt,
    'tax_exempt_reason', NULLIF(btrim(COALESCE(p_tax_exempt_reason, '')), '')
  )::TEXT);
  PERFORM pg_advisory_xact_lock(hashtext(
    'sale-v2:' || v_store::TEXT || ':' || v_key
  ));
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'create_transaction_v2'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.register_id IS DISTINCT FROM p_register_id
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: idempotency key dipakai dengan scope atau payload berbeda'
        USING ERRCODE = '23505';
    END IF;

    BEGIN
      v_transaction := (v_receipt.response->>'id')::UUID;
    EXCEPTION WHEN invalid_text_representation OR null_value_not_allowed THEN
      RAISE EXCEPTION 'CONFLICT: receipt checkout v2 tidak valid'
        USING ERRCODE = '23505';
    END;
    IF v_receipt.shift_id IS NULL OR NOT EXISTS (
      SELECT 1
      FROM public.transactions t
      WHERE t.id = v_transaction
        AND t.store_id = v_store
        AND t.register_id = p_register_id
        AND t.shift_id = v_receipt.shift_id
        AND t.cashier_id = v_actor
    ) THEN
      RAISE EXCEPTION 'CONFLICT: receipt checkout v2 tidak sesuai transaksi tersimpan'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;

  -- Cross-version reconciliation. A client that upgraded after a legacy sale
  -- retries with the same operation key. The legacy receipt is adopted only
  -- when it was written after Expand (actor/register/shift/hash recorded), the
  -- payload hash is identical, and the persisted transaction proves the same
  -- store/register/shift/cashier. Anything else is a different operation or an
  -- unprovable one, so it fails closed for manual reconciliation instead of
  -- creating a second financial write.
  SELECT * INTO v_receipt FROM public.rpc_idempotency
  WHERE store_id = v_store
    AND scope = 'create_transaction'
    AND idempotency_key = v_key;
  IF FOUND THEN
    IF v_receipt.actor_id IS DISTINCT FROM v_actor
       OR v_receipt.register_id IS DISTINCT FROM p_register_id
       OR v_receipt.shift_id IS NULL
       OR v_receipt.payload_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'CONFLICT: key checkout dipakai operasi berbeda; rekonsiliasi manual diperlukan'
        USING ERRCODE = '23505';
    END IF;
    BEGIN
      v_transaction := (v_receipt.response->>'id')::UUID;
    EXCEPTION WHEN invalid_text_representation OR null_value_not_allowed THEN
      RAISE EXCEPTION 'CONFLICT: receipt legacy tidak valid untuk rekonsiliasi'
        USING ERRCODE = '23505';
    END;
    IF NOT EXISTS (
      SELECT 1
      FROM public.transactions t
      WHERE t.id = v_transaction
        AND t.store_id = v_store
        AND t.register_id = p_register_id
        AND t.shift_id = v_receipt.shift_id
        AND t.cashier_id = v_actor
    ) THEN
      RAISE EXCEPTION 'CONFLICT: receipt legacy tidak sesuai transaksi tersimpan'
        USING ERRCODE = '23505';
    END IF;
    RETURN v_receipt.response;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.registers
    WHERE id = p_register_id AND store_id = v_store AND is_active
  ) THEN
    RAISE EXCEPTION 'Register tidak aktif' USING ERRCODE = '23514';
  END IF;

  v_shift := public.resolve_active_shift_v2(v_actor, v_store, p_register_id);
  v_result := public.create_transaction_with_items_internal(
    v_actor, v_store, p_register_id, v_shift,
    p_invoice_number, p_total_amount, p_payment_method, p_cashier_id,
    p_items, p_discount_amount, p_is_tax_exempt, p_tax_exempt_reason
  );
  INSERT INTO public.rpc_idempotency (
    store_id, scope, idempotency_key, actor_id, register_id,
    shift_id, payload_hash, response
  ) VALUES (
    v_store, 'create_transaction_v2', v_key, v_actor, p_register_id,
    v_shift, v_hash, v_result
  );
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale_v2(
  p_register_id UUID,
  p_order_id UUID,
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
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_key TEXT := NULLIF(btrim(COALESCE(p_idempotency_key, '')), '');
  v_scoped_key TEXT;
  v_order public.saved_orders%ROWTYPE;
  v_result JSONB;
  v_transaction UUID;
BEGIN
  PERFORM public.require_store_permission(v_store, 'pos.sell');
  IF v_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key wajib diisi' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO v_order FROM public.saved_orders
  WHERE id = p_order_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pesanan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_order.status = 'converted'
     AND v_order.checkout_idempotency_key IS DISTINCT FROM v_key THEN
    RAISE EXCEPTION 'CONFLICT: Pesanan sudah dibayar oleh transaksi %',
      v_order.completed_transaction_id USING ERRCODE = '23505';
  END IF;
  IF v_order.status NOT IN ('held', 'resumed', 'converted') THEN
    RAISE EXCEPTION 'Pesanan tidak dapat dibayar dari status %', v_order.status;
  END IF;
  v_scoped_key := 'held:' || p_order_id::TEXT || ':' || v_key;
  v_result := public.create_transaction_with_items_v2(
    p_register_id, p_invoice_number, p_total_amount, p_payment_method,
    p_cashier_id, p_items, p_discount_amount, p_is_tax_exempt,
    p_tax_exempt_reason, v_scoped_key
  );

  BEGIN
    v_transaction := (v_result->>'id')::UUID;
  EXCEPTION WHEN invalid_text_representation OR null_value_not_allowed THEN
    RAISE EXCEPTION 'Hasil checkout Saved Order tidak memuat transaksi valid'
      USING ERRCODE = '23514';
  END;
  IF v_transaction IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.transactions t
    WHERE t.id = v_transaction
      AND t.store_id = v_store
      AND t.register_id = p_register_id
      AND t.shift_id = (v_result->>'shift_id')::UUID
      AND t.cashier_id = v_actor
      AND t.status = 'completed'
  ) THEN
    RAISE EXCEPTION 'Hasil checkout Saved Order tidak sesuai actor, cabang, register, atau shift'
      USING ERRCODE = '23514';
  END IF;

  IF v_order.status = 'converted'
     AND v_order.completed_transaction_id IS DISTINCT FROM v_transaction THEN
    RAISE EXCEPTION 'CONFLICT: receipt checkout tidak sesuai transaksi Saved Order'
      USING ERRCODE = '23505';
  END IF;
  IF v_order.status <> 'converted' THEN
    UPDATE public.saved_orders
    SET status = 'converted',
        completed_transaction_id = v_transaction,
        checkout_idempotency_key = v_key,
        version = v_order.version + 1,
        updated_at = timezone('utc'::TEXT, NOW())
    WHERE id = p_order_id AND store_id = v_store;
  END IF;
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
    RAISE EXCEPTION 'Shift tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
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
    RAISE EXCEPTION 'Shift sudah ditutup';
  END IF;
  IF v_shift.opened_by IS DISTINCT FROM v_actor
     AND NOT public.has_store_permission(v_store, 'shift.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: shift bukan milik pengguna aktif'
      USING ERRCODE = '42501';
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
  v_cash INTEGER := 0;
  v_non_cash INTEGER := 0;
  v_voided INTEGER := 0;
  v_cash_in INTEGER := 0;
  v_cash_out INTEGER := 0;
  v_count INTEGER := 0;
  v_expected INTEGER;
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
  IF v_shift.status = 'closed' THEN
    v_cash := v_shift.cash_sales;
    v_non_cash := v_shift.non_cash_sales;
    v_voided := v_shift.voided_cash_total;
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
    WHERE shift_id = p_shift_id AND status = 'voided' AND payment_method = 'Cash';
    SELECT
      COALESCE(SUM(CASE WHEN movement_type = 'cash_in' THEN amount END), 0),
      COALESCE(SUM(CASE WHEN movement_type = 'cash_out' THEN amount END), 0)
    INTO v_cash_in, v_cash_out
    FROM public.cash_shift_movements
    WHERE shift_id = p_shift_id;
    v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out;
  END IF;
  RETURN jsonb_build_object(
    'id', v_shift.id, 'store_id', v_shift.store_id,
    'register_id', v_shift.register_id,
    'shift_number', v_shift.shift_number, 'status', v_shift.status,
    'opened_by', v_shift.opened_by, 'opened_at', v_shift.opened_at,
    'closed_by', v_shift.closed_by, 'closed_at', v_shift.closed_at,
    'opening_cash', v_shift.opening_cash,
    'cash_sales', v_cash, 'non_cash_sales', v_non_cash,
    'voided_cash_total', v_voided,
    'cash_in_total', v_cash_in, 'cash_out_total', v_cash_out,
    'transaction_count', v_count, 'expected_cash', v_expected,
    'closing_cash', v_shift.closing_cash,
    'cash_difference', v_shift.cash_difference,
    'difference_reason', v_shift.difference_reason,
    'closing_notes', v_shift.closing_notes
  );
END;
$$;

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
  v_expected := v_shift.opening_cash + v_cash + v_cash_in - v_cash_out;
  v_difference := p_closing_cash - v_expected;
  IF v_difference <> 0 AND v_reason IS NULL THEN
    RAISE EXCEPTION 'Alasan selisih kas wajib diisi (selisih %)', v_difference;
  END IF;
  UPDATE public.cash_shifts
  SET status = 'closed', closed_by = v_actor, closed_at = NOW(),
      cash_sales = v_cash, non_cash_sales = v_non_cash,
      voided_cash_total = v_voided,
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

-- Stage 2 keeps the public legacy signatures operational. Each wrapper records
-- usage before delegating to the exact Phase 2 implementation.
CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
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
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'convert_held_order_to_sale', v_store
  );
  RETURN public.convert_held_order_to_sale_legacy_internal(
    p_order_id, p_invoice_number, p_total_amount, p_payment_method,
    p_cashier_id, p_items, p_discount_amount, p_is_tax_exempt,
    p_tax_exempt_reason, p_idempotency_key
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.open_cash_shift(
  p_opening_cash INTEGER DEFAULT 0,
  p_notes TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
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
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'open_cash_shift', v_store
  );

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtext(
      'shift-open:' || v_store::TEXT || ':' || p_idempotency_key
    ));
    SELECT response INTO v_cached
    FROM public.rpc_idempotency
    WHERE store_id = v_store
      AND scope = 'open_cash_shift'
      AND idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN v_cached;
    END IF;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext(
    'shift-register:' || v_store::TEXT || ':' || v_store::TEXT
  ));
  PERFORM 1 FROM public.registers
  WHERE id = v_store AND store_id = v_store AND is_active
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register legacy default tidak aktif' USING ERRCODE = '23514';
  END IF;

  SELECT id INTO v_existing
  FROM public.cash_shifts
  WHERE store_id = v_store AND register_id = v_store AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Register default sudah memiliki shift aktif (%)', v_existing;
  END IF;
  SELECT id INTO v_existing
  FROM public.cash_shifts
  WHERE opened_by = v_actor AND status = 'open';
  IF v_existing IS NOT NULL THEN
    RAISE EXCEPTION 'Kasir sudah memiliki shift aktif (%)', v_existing;
  END IF;

  v_number := 'SH-' || to_char(NOW(), 'YYYYMMDD') || '-' ||
    upper(substr(replace(gen_random_uuid()::TEXT, '-', ''), 1, 5));
  INSERT INTO public.cash_shifts (
    store_id, register_id, shift_number, status, opening_cash,
    notes, opened_by, open_idempotency_key
  ) VALUES (
    v_store, v_store, v_number, 'open', p_opening_cash,
    NULLIF(btrim(COALESCE(p_notes, '')), ''), v_actor, p_idempotency_key
  ) RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'shift.opened', 'cash_shift', v_id,
    jsonb_build_object('register_id', v_store, 'opening_cash', p_opening_cash)
  );
  v_cached := jsonb_build_object(
    'id', v_id, 'store_id', v_store, 'register_id', v_store,
    'shift_number', v_number, 'status', 'open',
    'opening_cash', p_opening_cash, 'opened_by', v_actor,
    'opened_at', NOW()
  );

  IF p_idempotency_key IS NOT NULL THEN
    INSERT INTO public.rpc_idempotency (
      store_id, scope, idempotency_key, response
    ) VALUES (
      v_store, 'open_cash_shift', p_idempotency_key, v_cached
    ) ON CONFLICT (store_id, scope, idempotency_key) DO NOTHING;
  END IF;
  RETURN v_cached;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_active_cash_shift()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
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
  WHERE store_id = v_store
    AND register_id = v_store
    AND status = 'open'
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;
  RETURN jsonb_build_object(
    'id', v_row.id, 'store_id', v_row.store_id,
    'register_id', v_row.register_id,
    'shift_number', v_row.shift_number, 'status', v_row.status,
    'opening_cash', v_row.opening_cash, 'opened_by', v_row.opened_by,
    'opened_at', v_row.opened_at
  );
END;
$$;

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
DECLARE
  v_store UUID := public.current_store_id();
  v_register UUID;
BEGIN
  SELECT register_id INTO v_register
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'close_cash_shift', v_register
  );
  RETURN public.close_cash_shift_legacy_internal(
    p_shift_id, p_closing_cash, p_difference_reason,
    p_closing_notes, p_idempotency_key
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_cash_movement(
  p_shift_id UUID,
  p_type TEXT,
  p_amount INTEGER,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_register UUID;
BEGIN
  SELECT register_id INTO v_register
  FROM public.cash_shifts
  WHERE id = p_shift_id AND store_id = v_store;
  PERFORM public.record_phase3_legacy_rpc_usage(
    v_store, 'record_cash_movement', v_register
  );
  RETURN public.record_cash_movement_legacy_internal(
    p_shift_id, p_type, p_amount, p_reason
  );
END;
$$;

REVOKE ALL ON FUNCTION public.list_authorized_registers(BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_register(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_register(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_register_active(UUID, BOOLEAN, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.open_cash_shift_v2(UUID, INTEGER, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_cash_shift_v2(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_transaction_with_items_v2(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale_v2(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_cash_movement_v2(UUID, TEXT, INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_cash_shift_summary_v2(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_cash_shift()
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  FROM PUBLIC, anon;

-- F-01: the legacy resolver returns the open shift of any store_id it is given
-- and is only needed by SECURITY DEFINER legacy paths, which run as the owner.
-- No API role may call it directly.
REVOKE ALL ON FUNCTION public.resolve_active_shift(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.list_authorized_registers(BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_register(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_register(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_register_active(UUID, BOOLEAN, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.open_cash_shift_v2(UUID, INTEGER, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_cash_shift_v2(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_transaction_with_items_v2(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale_v2(
  UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cash_movement_v2(UUID, TEXT, INTEGER, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_cash_shift_summary_v2(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_cash_shift_v2(UUID, INTEGER, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_cash_shift()
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  TO authenticated;

-- ================= migrations/20261111000000_phase4_product_categories.sql =================

-- Phase 4 (M2A): kategori produk menjadi data per organization.
--
-- Aditif dan forward-only:
--  * `products.category` (TEXT) tetap ada sebagai cermin kompatibilitas agar
--    client lama, import, dan laporan stok opname tetap berjalan.
--  * Sumber kebenaran baru adalah `product_categories` + `products.category_id`.
--  * Kolom teks diisi ulang oleh trigger, jadi tidak ada dua nilai yang berbeda.
--  * Hard delete tidak disediakan; nonaktifkan lewat `is_active = FALSE`.

CREATE TABLE IF NOT EXISTS public.product_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL
    REFERENCES public.organizations(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT product_categories_name_not_blank CHECK (btrim(name) <> '')
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_product_categories_org_name_unique
  ON public.product_categories (organization_id, lower(btrim(name)));

CREATE INDEX IF NOT EXISTS idx_product_categories_org_active
  ON public.product_categories (organization_id, is_active);

CREATE OR REPLACE FUNCTION public.set_product_categories_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
BEGIN
  NEW.updated_at := timezone('utc'::text, now());
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_product_categories_updated_at
  ON public.product_categories;
CREATE TRIGGER trg_product_categories_updated_at
  BEFORE UPDATE ON public.product_categories
  FOR EACH ROW EXECUTE FUNCTION public.set_product_categories_updated_at();

-- Organization baru langsung mendapat tiga kategori awal yang sama.
CREATE OR REPLACE FUNCTION public.seed_default_product_categories()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.product_categories (organization_id, name)
  VALUES (NEW.id, 'Makanan'), (NEW.id, 'Minuman'), (NEW.id, 'Snack')
  ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_seed_product_categories ON public.organizations;
CREATE TRIGGER trg_seed_product_categories
  AFTER INSERT ON public.organizations
  FOR EACH ROW EXECUTE FUNCTION public.seed_default_product_categories();

-- Seed tiga kategori F&B lama untuk setiap organization yang sudah ada,
-- lalu lengkapi dengan kategori lain yang benar-benar dipakai produk.
INSERT INTO public.product_categories (organization_id, name)
SELECT DISTINCT s.organization_id, c.name
FROM public.stores s
CROSS JOIN (VALUES ('Makanan'), ('Minuman'), ('Snack')) AS c(name)
WHERE s.organization_id IS NOT NULL
ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING;

INSERT INTO public.product_categories (organization_id, name)
SELECT DISTINCT s.organization_id, btrim(p.category)
FROM public.products p
JOIN public.stores s ON s.id = p.store_id
WHERE s.organization_id IS NOT NULL
  AND btrim(COALESCE(p.category, '')) <> ''
ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING;

ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS category_id UUID
    REFERENCES public.product_categories(id) ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS idx_products_category_id
  ON public.products (category_id);

UPDATE public.products p
SET category_id = c.id
FROM public.stores s, public.product_categories c
WHERE p.category_id IS NULL
  AND s.id = p.store_id
  AND s.organization_id IS NOT NULL
  AND c.organization_id = s.organization_id
  AND lower(btrim(c.name)) = lower(btrim(p.category));

-- Client lama masih mengirim nama kategori bebas; batasan nilai tetap
-- ditegakkan lewat tabel kategori, bukan lagi CHECK pada kolom teks.
ALTER TABLE public.products DROP CONSTRAINT IF EXISTS products_category_check;

CREATE OR REPLACE FUNCTION public.sync_product_category()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_org UUID;
  v_name TEXT;
  v_id UUID;
  v_category_org UUID;
BEGIN
  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = COALESCE(NEW.store_id, public.current_store_id());

  IF NEW.category_id IS NOT NULL THEN
    SELECT c.organization_id, c.name INTO v_category_org, v_name
    FROM public.product_categories c
    WHERE c.id = NEW.category_id;

    IF v_name IS NULL THEN
      RAISE EXCEPTION 'Kategori produk tidak ditemukan';
    END IF;
    IF v_org IS NOT NULL AND v_category_org IS DISTINCT FROM v_org THEN
      RAISE EXCEPTION 'Kategori produk bukan milik organisasi toko ini';
    END IF;

    NEW.category := v_name;
    RETURN NEW;
  END IF;

  v_name := NULLIF(btrim(COALESCE(NEW.category, '')), '');
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Kategori produk wajib diisi';
  END IF;

  -- Tanpa organization (mis. store belum ter-resolve) biarkan kolom teks apa
  -- adanya; trigger set_products_store_id yang berjalan lebih dulu sudah
  -- mengisi store_id pada alur normal.
  IF v_org IS NULL THEN
    NEW.category := v_name;
    RETURN NEW;
  END IF;

  SELECT c.id INTO v_id
  FROM public.product_categories c
  WHERE c.organization_id = v_org
    AND lower(btrim(c.name)) = lower(v_name)
  LIMIT 1;

  IF v_id IS NULL THEN
    INSERT INTO public.product_categories (organization_id, name)
    VALUES (v_org, v_name)
    ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING;

    SELECT c.id INTO v_id
    FROM public.product_categories c
    WHERE c.organization_id = v_org
      AND lower(btrim(c.name)) = lower(v_name)
    LIMIT 1;
  END IF;

  IF v_id IS NULL THEN
    RAISE EXCEPTION 'Kategori produk gagal disimpan';
  END IF;

  SELECT c.name INTO v_name
  FROM public.product_categories c
  WHERE c.id = v_id;

  NEW.category_id := v_id;
  NEW.category := v_name;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_product_category ON public.products;
CREATE TRIGGER sync_product_category
  BEFORE INSERT OR UPDATE OF category_id, category, store_id
  ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.sync_product_category();

ALTER TABLE public.product_categories ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authorized users can view product categories"
  ON public.product_categories FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.organization_id = product_categories.organization_id
        AND public.can_access_store(s.id)
    )
  );

CREATE POLICY "Store managers can create product categories"
  ON public.product_categories FOR INSERT TO authenticated
  WITH CHECK (
    organization_id = (
      SELECT s.organization_id FROM public.stores s
      WHERE s.id = public.current_store_id()
    )
    AND public.has_store_permission(
      public.current_store_id(),
      'products.manage'
    )
  );

CREATE POLICY "Store managers can update product categories"
  ON public.product_categories FOR UPDATE TO authenticated
  USING (
    organization_id = (
      SELECT s.organization_id FROM public.stores s
      WHERE s.id = public.current_store_id()
    )
    AND public.has_store_permission(
      public.current_store_id(),
      'products.manage'
    )
  )
  WITH CHECK (
    organization_id = (
      SELECT s.organization_id FROM public.stores s
      WHERE s.id = public.current_store_id()
    )
    AND public.has_store_permission(
      public.current_store_id(),
      'products.manage'
    )
  );

REVOKE ALL ON TABLE public.product_categories
  FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.product_categories
  TO authenticated;

REVOKE ALL ON FUNCTION public.sync_product_category()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_product_categories_updated_at()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.seed_default_product_categories()
  FROM PUBLIC, anon, authenticated;

COMMENT ON TABLE public.product_categories IS
  'Kategori produk per organization. Nonaktifkan lewat is_active, bukan DELETE.';
COMMENT ON COLUMN public.products.category_id IS
  'Kategori canonical. products.category hanya cermin teks untuk kompatibilitas.';

-- ================= migrations/20261112000000_phase5_employees_attendance.sql =================

-- Phase 5 (M2B): identitas karyawan dipisahkan dari assignment cabang,
-- ditambah permission serta isolasi tenant/cabang untuk absensi.
--
-- Aditif dan forward-only:
--  * `employees.organization_id` menjadi scope identitas karyawan.
--  * `employees.store_id` tetap ada sebagai home branch untuk kompatibilitas.
--  * `employee_branch_assignments` menjadi sumber kebenaran cabang tempat
--    karyawan boleh absen.
--  * Absensi tetap dicatat per cabang pada `attendance_records.store_id`.
--  * Hard delete tidak disediakan; nonaktifkan assignment atau karyawan.

-- ── 1. Kolom yang mungkin belum ada pada database lama ──
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS date DATE;
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS status TEXT;
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS organization_id UUID
    REFERENCES public.organizations(id) ON DELETE CASCADE;

UPDATE public.attendance_records
SET date = (clock_in AT TIME ZONE 'Asia/Jakarta')::date
WHERE date IS NULL;

UPDATE public.attendance_records
SET status = 'Hadir'
WHERE status IS NULL;

ALTER TABLE public.attendance_records
  ALTER COLUMN date SET DEFAULT ((now() AT TIME ZONE 'Asia/Jakarta')::date);
ALTER TABLE public.attendance_records
  ALTER COLUMN date SET NOT NULL;
ALTER TABLE public.attendance_records
  ALTER COLUMN status SET DEFAULT 'Hadir';
ALTER TABLE public.attendance_records
  ALTER COLUMN status SET NOT NULL;

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS organization_id UUID
    REFERENCES public.organizations(id) ON DELETE CASCADE;

UPDATE public.employees e
SET organization_id = s.organization_id
FROM public.stores s
WHERE s.id = e.store_id
  AND e.organization_id IS NULL;

UPDATE public.attendance_records ar
SET organization_id = e.organization_id
FROM public.employees e
WHERE e.id = ar.employee_id
  AND ar.organization_id IS NULL;

-- ── 2. Assignment cabang ──
CREATE TABLE IF NOT EXISTS public.employee_branch_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL
    REFERENCES public.organizations(id) ON DELETE CASCADE,
  employee_id UUID NOT NULL
    REFERENCES public.employees(id) ON DELETE CASCADE,
  store_id UUID NOT NULL
    REFERENCES public.stores(id) ON DELETE CASCADE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT employee_branch_assignments_unique
    UNIQUE (employee_id, store_id)
);

CREATE INDEX IF NOT EXISTS idx_employee_branch_assignments_store
  ON public.employee_branch_assignments (store_id, is_active);
CREATE INDEX IF NOT EXISTS idx_employee_branch_assignments_org
  ON public.employee_branch_assignments (organization_id, is_active);
CREATE INDEX IF NOT EXISTS idx_employees_organization
  ON public.employees (organization_id, is_active);
CREATE INDEX IF NOT EXISTS idx_attendance_store_date
  ON public.attendance_records (store_id, date);

-- Satu clock-in per karyawan per hari Jakarta. Sudah ada di database lama;
-- IF NOT EXISTS menjaga migration tetap aman dijalankan ulang.
CREATE UNIQUE INDEX IF NOT EXISTS idx_attendance_one_per_day
  ON public.attendance_records (
    employee_id,
    ((clock_in AT TIME ZONE 'Asia/Jakarta')::date)
  );

INSERT INTO public.employee_branch_assignments
  (organization_id, employee_id, store_id, is_active)
SELECT e.organization_id, e.id, e.store_id, TRUE
FROM public.employees e
WHERE e.organization_id IS NOT NULL
  AND e.store_id IS NOT NULL
ON CONFLICT (employee_id, store_id) DO NOTHING;

-- ── 3. Helper scope ──
CREATE OR REPLACE FUNCTION public.current_organization_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT s.organization_id
  FROM public.stores s
  WHERE s.id = public.current_store_id();
$$;

CREATE OR REPLACE FUNCTION public.employee_assigned_to_store(
  p_employee_id UUID,
  p_store_id UUID
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.employee_branch_assignments a
    WHERE a.employee_id = p_employee_id
      AND a.store_id = p_store_id
      AND a.is_active
  ), FALSE);
$$;

-- ── 4. Trigger konsistensi ──
CREATE OR REPLACE FUNCTION public.sync_employee_organization()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_org UUID;
BEGIN
  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = COALESCE(NEW.store_id, public.current_store_id());

  IF NEW.organization_id IS NULL THEN
    NEW.organization_id := v_org;
  ELSIF v_org IS NOT NULL AND NEW.organization_id IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Organisasi karyawan tidak sesuai dengan cabangnya'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_employee_organization ON public.employees;
CREATE TRIGGER sync_employee_organization
  BEFORE INSERT OR UPDATE OF store_id, organization_id ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.sync_employee_organization();

CREATE OR REPLACE FUNCTION public.ensure_home_branch_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.store_id IS NOT NULL AND NEW.organization_id IS NOT NULL THEN
    INSERT INTO public.employee_branch_assignments
      (organization_id, employee_id, store_id, is_active)
    VALUES (NEW.organization_id, NEW.id, NEW.store_id, TRUE)
    ON CONFLICT (employee_id, store_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS ensure_home_branch_assignment ON public.employees;
CREATE TRIGGER ensure_home_branch_assignment
  AFTER INSERT OR UPDATE OF store_id ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.ensure_home_branch_assignment();

CREATE OR REPLACE FUNCTION public.validate_employee_branch_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_employee_org UUID;
  v_store_org UUID;
BEGIN
  SELECT e.organization_id INTO v_employee_org
  FROM public.employees e
  WHERE e.id = NEW.employee_id;

  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = NEW.store_id;

  IF v_employee_org IS NULL OR v_store_org IS NULL
     OR v_employee_org IS DISTINCT FROM v_store_org THEN
    RAISE EXCEPTION 'Assignment cabang harus berada dalam organisasi karyawan'
      USING ERRCODE = '23514';
  END IF;

  NEW.organization_id := v_store_org;
  NEW.updated_at := timezone('utc'::text, now());
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS validate_employee_branch_assignment
  ON public.employee_branch_assignments;
CREATE TRIGGER validate_employee_branch_assignment
  BEFORE INSERT OR UPDATE ON public.employee_branch_assignments
  FOR EACH ROW EXECUTE FUNCTION public.validate_employee_branch_assignment();

CREATE OR REPLACE FUNCTION public.sync_attendance_record_scope()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store_org UUID;
BEGIN
  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = COALESCE(NEW.store_id, public.current_store_id());

  NEW.organization_id := v_store_org;
  NEW.store_id := COALESCE(NEW.store_id, public.current_store_id());
  NEW.date := (COALESCE(NEW.clock_in, now()) AT TIME ZONE 'Asia/Jakarta')::date;
  NEW.status := COALESCE(NULLIF(btrim(NEW.status), ''), 'Hadir');

  IF TG_OP = 'INSERT' THEN
    IF NOT public.employee_assigned_to_store(NEW.employee_id, NEW.store_id) THEN
      RAISE EXCEPTION 'Karyawan tidak memiliki assignment aktif pada cabang ini'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_attendance_record_scope
  ON public.attendance_records;
CREATE TRIGGER sync_attendance_record_scope
  BEFORE INSERT OR UPDATE OF employee_id, store_id, clock_in, status
  ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.sync_attendance_record_scope();

-- ── 5. Permission absensi ──
INSERT INTO public.store_role_permissions (role, permission) VALUES
  ('owner', 'attendance.view'), ('owner', 'attendance.manage'),
  ('owner', 'attendance.clock'), ('owner', 'attendance.report'),
  ('manager', 'attendance.view'), ('manager', 'attendance.manage'),
  ('manager', 'attendance.clock'), ('manager', 'attendance.report'),
  ('cashier', 'attendance.view'), ('cashier', 'attendance.clock'),
  ('warehouse', 'attendance.view'), ('warehouse', 'attendance.clock'),
  ('staff', 'attendance.view'), ('staff', 'attendance.clock')
ON CONFLICT (role, permission) DO NOTHING;

-- ── 6. RLS ──
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_branch_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store can view employees" ON public.employees;
DROP POLICY IF EXISTS "Store can create employees" ON public.employees;
DROP POLICY IF EXISTS "Store can update employees" ON public.employees;

CREATE POLICY "Attendance users can view assigned employees"
  ON public.employees FOR SELECT TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    )
    AND (
      public.employee_assigned_to_store(employees.id, public.current_store_id())
      OR employees.store_id = public.current_store_id()
    )
  );

CREATE POLICY "Attendance managers can create employees"
  ON public.employees FOR INSERT TO authenticated
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employees.organization_id = public.current_organization_id()
    AND employees.store_id = public.current_store_id()
  );

CREATE POLICY "Attendance managers can update employees"
  ON public.employees FOR UPDATE TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND (
      public.employee_assigned_to_store(employees.id, public.current_store_id())
      OR employees.store_id = public.current_store_id()
    )
  )
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employees.organization_id = public.current_organization_id()
  );

DROP POLICY IF EXISTS "Store can view attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Store can create attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Store can update attendance" ON public.attendance_records;

CREATE POLICY "Attendance users can view branch records"
  ON public.attendance_records FOR SELECT TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    )
    AND attendance_records.store_id = public.current_store_id()
  );

CREATE POLICY "Attendance users can clock in"
  ON public.attendance_records FOR INSERT TO authenticated
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.clock'
    )
    AND attendance_records.store_id = public.current_store_id()
    AND public.employee_assigned_to_store(
      attendance_records.employee_id,
      public.current_store_id()
    )
  );

CREATE POLICY "Attendance users can clock out"
  ON public.attendance_records FOR UPDATE TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.clock'
    )
    AND attendance_records.store_id = public.current_store_id()
  )
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.clock'
    )
    AND attendance_records.store_id = public.current_store_id()
  );

DROP POLICY IF EXISTS "Attendance users can view branch assignments"
  ON public.employee_branch_assignments;
DROP POLICY IF EXISTS "Attendance managers can write branch assignments"
  ON public.employee_branch_assignments;

CREATE POLICY "Attendance users can view branch assignments"
  ON public.employee_branch_assignments FOR SELECT TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  );

CREATE POLICY "Attendance managers can write branch assignments"
  ON public.employee_branch_assignments FOR INSERT TO authenticated
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  );

CREATE POLICY "Attendance managers can update branch assignments"
  ON public.employee_branch_assignments FOR UPDATE TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  )
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  );

REVOKE ALL ON TABLE public.employees
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.employee_branch_assignments
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.attendance_records
  FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT, UPDATE ON TABLE public.employees TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.employee_branch_assignments
  TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.attendance_records
  TO authenticated;

-- ── 7. RPC ──
CREATE OR REPLACE FUNCTION public.create_employee(
  p_name TEXT,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'Cabang tidak memiliki organisasi' USING ERRCODE = '23514';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama karyawan wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_pin IS NULL OR length(p_pin) < 4 THEN
    RAISE EXCEPTION 'PIN minimal 4 digit' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employees (name, pin_hash, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(p_pin, extensions.gen_salt('bf')),
    TRUE,
    v_store,
    v_org
  )
  RETURNING id INTO v_id;

  SELECT jsonb_build_object(
    'id', e.id,
    'name', e.name,
    'is_active', e.is_active,
    'created_at', e.created_at,
    'store_id', e.store_id,
    'organization_id', e.organization_id
  ) INTO v_result
  FROM public.employees e
  WHERE e.id = v_id;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');
  IF p_pin IS NULL OR length(p_pin) < 4 THEN
    RAISE EXCEPTION 'PIN minimal 4 digit' USING ERRCODE = '23514';
  END IF;

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf'))
  WHERE e.id = p_employee_id
    AND e.organization_id = public.current_organization_id()
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_hash TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  SELECT e.pin_hash INTO v_hash
  FROM public.employees e
  WHERE e.id = p_employee_id
    AND e.is_active
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF v_hash IS NULL OR v_hash = '' THEN
    RETURN FALSE;
  END IF;

  RETURN v_hash = extensions.crypt(p_pin, v_hash);
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.is_active
      AND e.organization_id = v_org
      AND (
        public.employee_assigned_to_store(e.id, v_store)
        OR e.store_id = v_store
      )
  ) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing;
  END IF;

  INSERT INTO public.attendance_records
    (employee_id, store_id, organization_id, clock_in, date, status)
  VALUES (p_employee_id, v_store, v_org, now(), v_today, 'Hadir')
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_record_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  UPDATE public.attendance_records ar
  SET clock_out = now()
  WHERE ar.id = p_record_id
    AND ar.store_id = v_store
    AND ar.clock_out IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record tidak ditemukan, bukan cabang ini, atau sudah clock out'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = p_record_id;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.assign_employee_branch(
  p_employee_id UUID,
  p_store_id UUID,
  p_is_active BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_employee_org UUID;
  v_home UUID;
  v_store_org UUID;
  v_id UUID;
  v_active BOOLEAN := COALESCE(p_is_active, TRUE);
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  SELECT e.organization_id, e.store_id INTO v_employee_org, v_home
  FROM public.employees e
  WHERE e.id = p_employee_id;

  IF v_employee_org IS NULL THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_employee_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  IF v_store_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Cabang tujuan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;
  IF NOT v_active AND p_store_id = v_home THEN
    RAISE EXCEPTION 'Cabang utama karyawan tidak boleh dinonaktifkan'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, v_active)
  ON CONFLICT (employee_id, store_id) DO UPDATE
  SET is_active = EXCLUDED.is_active,
      updated_at = timezone('utc'::text, now())
  RETURNING id INTO v_id;

  RETURN jsonb_build_object(
    'id', v_id,
    'employee_id', p_employee_id,
    'store_id', p_store_id,
    'is_active', v_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_employee_branches(
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.view');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.organization_id = v_org
  ) THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;

  RETURN COALESCE((
    SELECT jsonb_agg(jsonb_build_object(
      'id', a.id,
      'store_id', a.store_id,
      'store_name', s.name,
      'is_active', a.is_active,
      'assigned_at', a.assigned_at
    ) ORDER BY s.name)
    FROM public.employee_branch_assignments a
    JOIN public.stores s ON s.id = a.store_id
    WHERE a.employee_id = p_employee_id
  ), '[]'::JSONB);
END;
$$;

-- ── 8. Grant fungsi ──
REVOKE ALL ON FUNCTION public.current_organization_id()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_assigned_to_store(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.verify_employee_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_in(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assign_employee_branch(UUID, UUID, BOOLEAN)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.list_employee_branches(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_employee_organization()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.ensure_home_branch_assignment()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_employee_branch_assignment()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_attendance_record_scope()
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.current_organization_id()
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_assigned_to_store(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_employee_pin(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_employee_branch(UUID, UUID, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_employee_branches(UUID)
  TO authenticated;

COMMENT ON TABLE public.employee_branch_assignments IS
  'Cabang tempat karyawan boleh absen. Identitas karyawan tetap pada organization.';
COMMENT ON COLUMN public.employees.store_id IS
  'Home branch untuk kompatibilitas. Assignment cabang ada di employee_branch_assignments.';

-- ================= migrations/20261112000100_phase3_register_enforce.sql =================

-- Phase 3 Stage 3 ENFORCE.
-- This migration is intentionally outside supabase/migrations/. Apply it only
-- after client rollout verification and explicit Product Owner approval.

ALTER TABLE public.stores
  ALTER COLUMN require_open_shift SET DEFAULT TRUE;

UPDATE public.stores
SET require_open_shift = TRUE
WHERE require_open_shift IS DISTINCT FROM TRUE;

DROP TRIGGER IF EXISTS trg_assign_default_register_to_legacy_shift
  ON public.cash_shifts;
DROP TRIGGER IF EXISTS trg_assign_register_from_legacy_shift
  ON public.transactions;
DROP FUNCTION IF EXISTS public.assign_default_register_to_legacy_shift();
DROP FUNCTION IF EXISTS public.assign_register_from_legacy_shift();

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
    RAISE EXCEPTION 'Actor, cabang, register, dan shift transaksi tidak dapat diubah'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'completed'
     AND (NEW.register_id IS NULL OR NEW.shift_id IS NULL) THEN
    RAISE EXCEPTION 'Transaksi baru wajib memiliki register dan shift aktif'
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
      AND cs.opened_by = auth.uid()
      AND r.is_active
  ) THEN
    RAISE EXCEPTION 'Register dan shift transaksi tidak valid untuk actor aktif'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_phase3_transaction_context()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enforce_phase3_transaction_context
  ON public.transactions;
CREATE TRIGGER trg_enforce_phase3_transaction_context
  BEFORE INSERT OR UPDATE OF store_id, cashier_id, shift_id, register_id, status
  ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.enforce_phase3_transaction_context();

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
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: checkout wajib membawa register dan shift aktif.'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.convert_held_order_to_sale(
  p_order_id UUID,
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
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: checkout Saved Order wajib membawa register dan shift aktif.'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.open_cash_shift(
  p_opening_cash INTEGER DEFAULT 0,
  p_notes TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: buka shift wajib memilih register.'
    USING ERRCODE = '0A000';
END;
$$;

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
    'Upgrade aplikasi diperlukan: tutup shift wajib memakai kontrak register v2.'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.record_cash_movement(
  p_shift_id UUID,
  p_type TEXT,
  p_amount INTEGER,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi diperlukan: pergerakan kas wajib memakai kontrak register v2.'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_transaction_with_items(
  TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.convert_held_order_to_sale(
  UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.open_cash_shift(INTEGER, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_cash_shift(UUID, INTEGER, TEXT, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cash_movement(UUID, TEXT, INTEGER, TEXT)
  TO authenticated;

REVOKE ALL ON FUNCTION public.convert_held_order_to_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- ================= migrations/20261113000000_phase2_08_financial_ledger.sql =================

-- ============================================================================
-- M2C — FINANCIAL LEDGER (append-only, server-authoritative)
--
-- Satu ledger untuk penjualan, pajak, penerimaan uang, pengeluaran, pergerakan
-- kas, kas awal, dan selisih kas. Definisi angka (lihat
-- docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md):
--
--   penjualan_bersih  = subtotal - diskon_transaksi        (tanpa pajak)
--   pajak             = total_amount - penjualan_bersih
--   penerimaan_bruto  = penjualan_bersih + pajak = total_amount
--   hasil_operasional = penjualan_bersih - pengeluaran
--
-- Kas fisik HANYA dijumlahkan dari kolom cash_impact. Pembayaran EDC/Transfer
-- selalu cash_impact = 0. Pengeluaran juga cash_impact = 0 karena
-- daily_expenses tidak menyimpan sumber pembayaran (keputusan Product Owner).
--
-- Additive & idempotent. Tidak mengubah tabel/kolom lama, tidak menulis ulang
-- data historis kecuali lewat backfill eksplisit.
-- ============================================================================

-- ── 1. Tabel ledger ─────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.financial_ledger_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- NULL hanya bila cabang sumber belum punya organisasi (data legacy).
  -- Tidak pernah dikarang: nilai diambil apa adanya dari stores.organization_id.
  organization_id UUID REFERENCES public.organizations(id) ON DELETE SET NULL,
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  -- NULL untuk data historis yang memang tidak punya register/shift.
  register_id UUID,
  shift_id UUID,
  entry_group_id UUID NOT NULL,
  source_type TEXT NOT NULL,
  source_id UUID NOT NULL,
  source_reference TEXT,
  account TEXT NOT NULL,
  direction TEXT NOT NULL,
  amount INTEGER NOT NULL,
  cash_impact INTEGER NOT NULL DEFAULT 0,
  payment_method TEXT,
  actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  occurred_at TIMESTAMPTZ NOT NULL,
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  idempotency_key TEXT NOT NULL,
  reversal_of_group_id UUID,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT financial_ledger_amount_non_negative CHECK (amount >= 0),
  CONSTRAINT financial_ledger_direction_check CHECK (direction IN ('in', 'out')),
  CONSTRAINT financial_ledger_source_type_check CHECK (
    source_type IN (
      'sale', 'sale_void', 'expense', 'expense_void',
      'cash_movement', 'shift_open', 'shift_close'
    )
  ),
  CONSTRAINT financial_ledger_account_check CHECK (
    account IN (
      'sales_revenue', 'sales_tax', 'payment_receipt', 'operating_expense',
      'cash_in', 'cash_out', 'opening_cash', 'cash_variance'
    )
  ),
  CONSTRAINT financial_ledger_payment_method_check CHECK (
    payment_method IS NULL OR payment_method IN ('Cash', 'EDC', 'Transfer')
  ),
  CONSTRAINT financial_ledger_idempotency_unique UNIQUE (store_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS idx_financial_ledger_store_time
  ON public.financial_ledger_entries (store_id, occurred_at);
CREATE INDEX IF NOT EXISTS idx_financial_ledger_account_time
  ON public.financial_ledger_entries (store_id, account, occurred_at);
CREATE INDEX IF NOT EXISTS idx_financial_ledger_shift
  ON public.financial_ledger_entries (shift_id, occurred_at);
CREATE INDEX IF NOT EXISTS idx_financial_ledger_register
  ON public.financial_ledger_entries (register_id, occurred_at);
CREATE INDEX IF NOT EXISTS idx_financial_ledger_source
  ON public.financial_ledger_entries (source_type, source_id);
CREATE INDEX IF NOT EXISTS idx_financial_ledger_organization
  ON public.financial_ledger_entries (organization_id, occurred_at);

COMMENT ON TABLE public.financial_ledger_entries IS
  'Ledger keuangan append-only. Penulisan hanya lewat helper SECURITY DEFINER; UPDATE/DELETE ditolak trigger.';
COMMENT ON COLUMN public.financial_ledger_entries.cash_impact IS
  'Perubahan kas fisik bertanda. Non-tunai dan pengeluaran selalu 0.';
COMMENT ON COLUMN public.financial_ledger_entries.occurred_at IS
  'Waktu kejadian bisnis (created_at/voided_at/closed_at), bukan waktu insert.';

-- ── 2. Immutability ─────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.guard_financial_ledger_immutable()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  RAISE EXCEPTION
    'Ledger keuangan bersifat append-only: koreksi dilakukan lewat entri pembalik'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.guard_financial_ledger_immutable()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_financial_ledger_immutable
  ON public.financial_ledger_entries;
CREATE TRIGGER trg_financial_ledger_immutable
  BEFORE UPDATE OR DELETE ON public.financial_ledger_entries
  FOR EACH ROW EXECUTE FUNCTION public.guard_financial_ledger_immutable();

-- ── 3. RLS & hak akses ──────────────────────────────────────────────────────
ALTER TABLE public.financial_ledger_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store can view financial ledger"
  ON public.financial_ledger_entries;
CREATE POLICY "Store can view financial ledger"
  ON public.financial_ledger_entries FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND public.has_store_permission(store_id, 'reports.view')
  );

-- Tulis hanya lewat helper SECURITY DEFINER. Tidak ada policy INSERT/UPDATE/
-- DELETE, dan seluruh DML dicabut dari peran API.
REVOKE ALL ON TABLE public.financial_ledger_entries
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.financial_ledger_entries TO authenticated;

-- ── 4. Helper tulis (satu-satunya jalur INSERT) ─────────────────────────────
CREATE OR REPLACE FUNCTION public.ledger_append_entry(
  p_store_id UUID,
  p_register_id UUID,
  p_shift_id UUID,
  p_entry_group_id UUID,
  p_source_type TEXT,
  p_source_id UUID,
  p_source_reference TEXT,
  p_account TEXT,
  p_direction TEXT,
  p_amount INTEGER,
  p_cash_impact INTEGER,
  p_payment_method TEXT,
  p_actor_id UUID,
  p_occurred_at TIMESTAMPTZ,
  p_idempotency_key TEXT,
  p_reversal_of_group_id UUID DEFAULT NULL,
  p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_organization UUID;
  v_id UUID;
BEGIN
  IF p_store_id IS NULL OR p_source_id IS NULL
     OR p_idempotency_key IS NULL OR p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'Entri ledger membutuhkan cabang, sumber, kunci, dan waktu'
      USING ERRCODE = '23514';
  END IF;

  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = p_store_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Cabang % tidak ditemukan untuk entri ledger', p_store_id
      USING ERRCODE = '23503';
  END IF;

  INSERT INTO public.financial_ledger_entries (
    organization_id, store_id, register_id, shift_id, entry_group_id,
    source_type, source_id, source_reference, account, direction,
    amount, cash_impact, payment_method, actor_id, occurred_at,
    idempotency_key, reversal_of_group_id, metadata
  ) VALUES (
    v_organization, p_store_id, p_register_id, p_shift_id, p_entry_group_id,
    p_source_type, p_source_id, p_source_reference, p_account, p_direction,
    GREATEST(COALESCE(p_amount, 0), 0), COALESCE(p_cash_impact, 0),
    p_payment_method, p_actor_id, p_occurred_at,
    p_idempotency_key, p_reversal_of_group_id, COALESCE(p_metadata, '{}'::jsonb)
  )
  ON CONFLICT (store_id, idempotency_key) DO NOTHING
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_append_entry(
  UUID, UUID, UUID, UUID, TEXT, UUID, TEXT, TEXT, TEXT, INTEGER, INTEGER,
  TEXT, UUID, TIMESTAMPTZ, TEXT, UUID, JSONB
) FROM PUBLIC, anon, authenticated, service_role;

-- ── 5. Perekam peristiwa ────────────────────────────────────────────────────
-- Penjualan: tiga entri (penjualan bersih, pajak bila ada, penerimaan bruto).
CREATE OR REPLACE FUNCTION public.ledger_record_sale(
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
  v_group UUID := gen_random_uuid();
  v_net INTEGER;
  v_receipt INTEGER;
  v_tax INTEGER;
  v_cash INTEGER;
  v_actor UUID;
BEGIN
  SELECT * INTO v_row FROM public.transactions WHERE id = p_transaction_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  v_actor := COALESCE(p_actor_id, v_row.cashier_id);
  v_receipt := COALESCE(v_row.total_amount, 0);
  v_net := GREATEST(
    0,
    COALESCE(v_row.subtotal, v_row.total_amount, 0)
      - COALESCE(v_row.discount_amount, 0)
  );
  v_tax := GREATEST(0, v_receipt - v_net);
  v_cash := CASE WHEN v_row.payment_method = 'Cash' THEN v_receipt ELSE 0 END;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_row.shift_id, v_group,
    'sale', v_row.id, v_row.invoice_number, 'sales_revenue', 'in',
    v_net, 0, v_row.payment_method, v_actor, v_row.created_at,
    'sale:' || v_row.id::TEXT || ':revenue', NULL,
    jsonb_build_object(
      'subtotal', COALESCE(v_row.subtotal, 0),
      'discount_amount', COALESCE(v_row.discount_amount, 0)
    )
  );

  IF v_tax > 0 THEN
    PERFORM public.ledger_append_entry(
      v_row.store_id, v_row.register_id, v_row.shift_id, v_group,
      'sale', v_row.id, v_row.invoice_number, 'sales_tax', 'in',
      v_tax, 0, v_row.payment_method, v_actor, v_row.created_at,
      'sale:' || v_row.id::TEXT || ':tax', NULL,
      jsonb_build_object('tax_amount', v_tax, 'tax_exempt', v_row.is_tax_exempt)
    );
  END IF;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_row.shift_id, v_group,
    'sale', v_row.id, v_row.invoice_number, 'payment_receipt', 'in',
    v_receipt, v_cash, v_row.payment_method, v_actor, v_row.created_at,
    'sale:' || v_row.id::TEXT || ':receipt', NULL,
    jsonb_build_object('payment_method', v_row.payment_method)
  );
END;
$$;

-- Void: pembalik dari nilai yang TERSIMPAN, bukan hitung ulang harga produk.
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

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_row.shift_id, v_group,
    'sale_void', v_row.id, v_row.invoice_number, 'sales_revenue', 'out',
    v_net, 0, v_row.payment_method, v_actor, v_occurred,
    'sale-void:' || v_row.id::TEXT || ':revenue', v_original_group,
    jsonb_build_object('void_reason', v_row.void_reason)
  );

  IF v_tax > 0 THEN
    PERFORM public.ledger_append_entry(
      v_row.store_id, v_row.register_id, v_row.shift_id, v_group,
      'sale_void', v_row.id, v_row.invoice_number, 'sales_tax', 'out',
      v_tax, 0, v_row.payment_method, v_actor, v_occurred,
      'sale-void:' || v_row.id::TEXT || ':tax', v_original_group,
      jsonb_build_object('void_reason', v_row.void_reason)
    );
  END IF;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_row.shift_id, v_group,
    'sale_void', v_row.id, v_row.invoice_number, 'payment_receipt', 'out',
    v_receipt, v_cash, v_row.payment_method, v_actor, v_occurred,
    'sale-void:' || v_row.id::TEXT || ':receipt', v_original_group,
    jsonb_build_object('void_reason', v_row.void_reason)
  );
END;
$$;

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
      'cash_impact_reason', 'daily_expenses tidak menyimpan sumber pembayaran'
    )
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.ledger_record_expense_void(
  p_expense_id UUID,
  p_store_id UUID,
  p_amount INTEGER,
  p_occurred_at TIMESTAMPTZ,
  p_actor_id UUID,
  p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_original_group UUID;
  v_group UUID := gen_random_uuid();
BEGIN
  SELECT e.entry_group_id INTO v_original_group
  FROM public.financial_ledger_entries e
  WHERE e.store_id = p_store_id
    AND e.source_type = 'expense'
    AND e.source_id = p_expense_id
  LIMIT 1;

  IF v_original_group IS NULL THEN
    RETURN;
  END IF;

  PERFORM public.ledger_append_entry(
    p_store_id, NULL, NULL, v_group,
    'expense_void', p_expense_id, NULL, 'operating_expense', 'in',
    COALESCE(p_amount, 0), 0, NULL, p_actor_id,
    COALESCE(p_occurred_at, timezone('utc'::text, now())),
    'expense-void:' || p_expense_id::TEXT, v_original_group,
    COALESCE(p_metadata, '{}'::jsonb)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.ledger_record_cash_movement(
  p_movement_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_row public.cash_shift_movements%ROWTYPE;
  v_register UUID;
  v_group UUID := gen_random_uuid();
  v_direction TEXT;
  v_impact INTEGER;
BEGIN
  SELECT * INTO v_row FROM public.cash_shift_movements WHERE id = p_movement_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT cs.register_id INTO v_register
  FROM public.cash_shifts cs
  WHERE cs.id = v_row.shift_id;

  IF v_row.movement_type = 'cash_in' THEN
    v_direction := 'in';
    v_impact := COALESCE(v_row.amount, 0);
  ELSE
    v_direction := 'out';
    v_impact := -COALESCE(v_row.amount, 0);
  END IF;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_register, v_row.shift_id, v_group,
    'cash_movement', v_row.id, NULL, v_row.movement_type, v_direction,
    COALESCE(v_row.amount, 0), v_impact, NULL, v_row.created_by,
    COALESCE(v_row.created_at, timezone('utc'::text, now())),
    'cash-movement:' || v_row.id::TEXT, NULL,
    jsonb_build_object('reason', v_row.reason)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.ledger_record_shift_open(
  p_shift_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_row public.cash_shifts%ROWTYPE;
  v_group UUID := gen_random_uuid();
BEGIN
  SELECT * INTO v_row FROM public.cash_shifts WHERE id = p_shift_id;
  IF NOT FOUND OR COALESCE(v_row.opening_cash, 0) <= 0 THEN
    RETURN;
  END IF;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_row.id, v_group,
    'shift_open', v_row.id, v_row.shift_number, 'opening_cash', 'in',
    v_row.opening_cash, v_row.opening_cash, NULL, v_row.opened_by,
    COALESCE(v_row.opened_at, timezone('utc'::text, now())),
    'shift-open:' || v_row.id::TEXT, NULL,
    jsonb_build_object('shift_number', v_row.shift_number)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.ledger_record_shift_variance(
  p_shift_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_row public.cash_shifts%ROWTYPE;
  v_group UUID := gen_random_uuid();
  v_difference INTEGER;
  v_direction TEXT;
BEGIN
  SELECT * INTO v_row FROM public.cash_shifts WHERE id = p_shift_id;
  IF NOT FOUND OR v_row.status <> 'closed' THEN
    RETURN;
  END IF;

  v_difference := COALESCE(v_row.cash_difference, 0);
  IF v_difference = 0 THEN
    RETURN;
  END IF;
  v_direction := CASE WHEN v_difference > 0 THEN 'in' ELSE 'out' END;

  PERFORM public.ledger_append_entry(
    v_row.store_id, v_row.register_id, v_row.id, v_group,
    'shift_close', v_row.id, v_row.shift_number, 'cash_variance', v_direction,
    ABS(v_difference), v_difference, NULL, v_row.closed_by,
    COALESCE(v_row.closed_at, timezone('utc'::text, now())),
    'shift-close:' || v_row.id::TEXT || ':variance', NULL,
    jsonb_build_object(
      'expected_cash', v_row.expected_cash,
      'closing_cash', v_row.closing_cash,
      'difference_reason', v_row.difference_reason
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_record_sale(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.ledger_record_sale_void(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.ledger_record_expense(UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.ledger_record_expense_void(
  UUID, UUID, INTEGER, TIMESTAMPTZ, UUID, JSONB
) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.ledger_record_cash_movement(UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.ledger_record_shift_open(UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.ledger_record_shift_variance(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 6. Trigger: penulisan ledger selalu satu transaksi dengan sumbernya ─────
CREATE OR REPLACE FUNCTION public.ledger_on_transaction()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.status = 'completed' THEN
      PERFORM public.ledger_record_sale(NEW.id, NEW.cashier_id);
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE'
     AND COALESCE(OLD.status, '') = 'completed'
     AND NEW.status = 'voided' THEN
    PERFORM public.ledger_record_sale_void(NEW.id, NEW.voided_by);
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_on_transaction()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_ledger_transaction_insert ON public.transactions;
CREATE TRIGGER trg_ledger_transaction_insert
  AFTER INSERT ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_transaction();

DROP TRIGGER IF EXISTS trg_ledger_transaction_void ON public.transactions;
CREATE TRIGGER trg_ledger_transaction_void
  AFTER UPDATE OF status ON public.transactions
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_transaction();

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
        'deleted', TRUE
      )
    );
    RETURN OLD;
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_on_expense()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_ledger_expense_insert ON public.daily_expenses;
CREATE TRIGGER trg_ledger_expense_insert
  AFTER INSERT ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_expense();

DROP TRIGGER IF EXISTS trg_ledger_expense_delete ON public.daily_expenses;
CREATE TRIGGER trg_ledger_expense_delete
  AFTER DELETE ON public.daily_expenses
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_expense();

CREATE OR REPLACE FUNCTION public.ledger_on_cash_movement()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.ledger_record_cash_movement(NEW.id);
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_on_cash_movement()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_ledger_cash_movement ON public.cash_shift_movements;
CREATE TRIGGER trg_ledger_cash_movement
  AFTER INSERT ON public.cash_shift_movements
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_cash_movement();

CREATE OR REPLACE FUNCTION public.ledger_on_shift()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    PERFORM public.ledger_record_shift_open(NEW.id);
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE'
     AND NEW.status = 'closed'
     AND COALESCE(OLD.status, '') <> 'closed' THEN
    PERFORM public.ledger_record_shift_variance(NEW.id);
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.ledger_on_shift()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_ledger_shift_insert ON public.cash_shifts;
CREATE TRIGGER trg_ledger_shift_insert
  AFTER INSERT ON public.cash_shifts
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_shift();

DROP TRIGGER IF EXISTS trg_ledger_shift_close ON public.cash_shifts;
CREATE TRIGGER trg_ledger_shift_close
  AFTER UPDATE OF status ON public.cash_shifts
  FOR EACH ROW EXECUTE FUNCTION public.ledger_on_shift();

-- ── 7. Backfill idempoten (dry-run default) ─────────────────────────────────
-- Tidak mengarang atribusi: register_id/shift_id diambil apa adanya dari baris
-- sumber, termasuk bila NULL.
CREATE OR REPLACE FUNCTION public.backfill_financial_ledger(
  p_store_id UUID DEFAULT NULL,
  p_dry_run BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_dry BOOLEAN := COALESCE(p_dry_run, TRUE);
  v_scope UUID := p_store_id;
  v_pending_sales INTEGER := 0;
  v_pending_voids INTEGER := 0;
  v_pending_expenses INTEGER := 0;
  v_pending_movements INTEGER := 0;
  v_pending_shifts INTEGER := 0;
  v_applied INTEGER := 0;
  v_before INTEGER := 0;
  v_after INTEGER := 0;
  v_row RECORD;
  v_stores UUID[];
BEGIN
  IF v_actor IS NOT NULL THEN
    -- Pemanggil terautentikasi hanya boleh mem-backfill cabangnya sendiri.
    IF v_scope IS NULL THEN
      v_scope := public.current_store_id();
    END IF;
    PERFORM public.require_store_permission(v_scope, 'reports.view');
  END IF;

  SELECT COALESCE(array_agg(DISTINCT s.id), '{}'::UUID[]) INTO v_stores
  FROM public.stores s
  WHERE v_scope IS NULL OR s.id = v_scope;

  -- Hitung pekerjaan yang belum tercatat.
  -- Transaksi voided juga butuh entri asal agar pembaliknya punya grup asal
  -- dan net efeknya nol.
  SELECT COUNT(*) INTO v_pending_sales
  FROM public.transactions t
  WHERE t.status IN ('completed', 'voided')
    AND (v_scope IS NULL OR t.store_id = v_scope)
    AND NOT EXISTS (
      SELECT 1 FROM public.financial_ledger_entries e
      WHERE e.store_id = t.store_id
        AND e.source_type = 'sale'
        AND e.source_id = t.id
    );

  SELECT COUNT(*) INTO v_pending_voids
  FROM public.transactions t
  WHERE t.status = 'voided'
    AND (v_scope IS NULL OR t.store_id = v_scope)
    AND EXISTS (
      SELECT 1 FROM public.financial_ledger_entries e
      WHERE e.store_id = t.store_id
        AND e.source_type = 'sale'
        AND e.source_id = t.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.financial_ledger_entries e
      WHERE e.store_id = t.store_id
        AND e.source_type = 'sale_void'
        AND e.source_id = t.id
    );

  SELECT COUNT(*) INTO v_pending_expenses
  FROM public.daily_expenses d
  WHERE d.store_id IS NOT NULL
    AND (v_scope IS NULL OR d.store_id = v_scope)
    AND NOT EXISTS (
      SELECT 1 FROM public.financial_ledger_entries e
      WHERE e.store_id = d.store_id
        AND e.source_type = 'expense'
        AND e.source_id = d.id
    );

  SELECT COUNT(*) INTO v_pending_movements
  FROM public.cash_shift_movements m
  WHERE (v_scope IS NULL OR m.store_id = v_scope)
    AND NOT EXISTS (
      SELECT 1 FROM public.financial_ledger_entries e
      WHERE e.store_id = m.store_id
        AND e.source_type = 'cash_movement'
        AND e.source_id = m.id
    );

  SELECT COUNT(*) INTO v_pending_shifts
  FROM public.cash_shifts cs
  WHERE (v_scope IS NULL OR cs.store_id = v_scope)
    AND (
      (
        COALESCE(cs.opening_cash, 0) > 0
        AND NOT EXISTS (
          SELECT 1 FROM public.financial_ledger_entries e
          WHERE e.store_id = cs.store_id
            AND e.source_type = 'shift_open'
            AND e.source_id = cs.id
        )
      )
      OR (
        cs.status = 'closed'
        AND COALESCE(cs.cash_difference, 0) <> 0
        AND NOT EXISTS (
          SELECT 1 FROM public.financial_ledger_entries e
          WHERE e.store_id = cs.store_id
            AND e.source_type = 'shift_close'
            AND e.source_id = cs.id
        )
      )
    );

  IF v_dry THEN
    RETURN jsonb_build_object(
      'dry_run', TRUE,
      'pending', jsonb_build_object(
        'sales', v_pending_sales,
        'voids', v_pending_voids,
        'expenses', v_pending_expenses,
        'cash_movements', v_pending_movements,
        'shifts', v_pending_shifts
      ),
      'applied', jsonb_build_object('entries', 0),
      'stores', to_jsonb(v_stores)
    );
  END IF;

  SELECT COUNT(*) INTO v_before FROM public.financial_ledger_entries;

  -- Penjualan lebih dulu supaya pembalik punya grup asal.
  FOR v_row IN
    SELECT t.id
    FROM public.transactions t
    WHERE t.status IN ('completed', 'voided')
      AND (v_scope IS NULL OR t.store_id = v_scope)
      AND NOT EXISTS (
        SELECT 1 FROM public.financial_ledger_entries e
        WHERE e.store_id = t.store_id
          AND e.source_type = 'sale'
          AND e.source_id = t.id
      )
    ORDER BY t.created_at, t.id
  LOOP
    PERFORM public.ledger_record_sale(v_row.id, NULL);
  END LOOP;

  FOR v_row IN
    SELECT t.id
    FROM public.transactions t
    WHERE t.status = 'voided'
      AND (v_scope IS NULL OR t.store_id = v_scope)
      AND EXISTS (
        SELECT 1 FROM public.financial_ledger_entries e
        WHERE e.store_id = t.store_id
          AND e.source_type = 'sale'
          AND e.source_id = t.id
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.financial_ledger_entries e
        WHERE e.store_id = t.store_id
          AND e.source_type = 'sale_void'
          AND e.source_id = t.id
      )
    ORDER BY t.created_at, t.id
  LOOP
    PERFORM public.ledger_record_sale_void(v_row.id, NULL);
  END LOOP;

  FOR v_row IN
    SELECT d.id
    FROM public.daily_expenses d
    WHERE d.store_id IS NOT NULL
      AND (v_scope IS NULL OR d.store_id = v_scope)
      AND NOT EXISTS (
        SELECT 1 FROM public.financial_ledger_entries e
        WHERE e.store_id = d.store_id
          AND e.source_type = 'expense'
          AND e.source_id = d.id
      )
    ORDER BY d.created_at, d.id
  LOOP
    PERFORM public.ledger_record_expense(v_row.id);
  END LOOP;

  FOR v_row IN
    SELECT m.id
    FROM public.cash_shift_movements m
    WHERE (v_scope IS NULL OR m.store_id = v_scope)
      AND NOT EXISTS (
        SELECT 1 FROM public.financial_ledger_entries e
        WHERE e.store_id = m.store_id
          AND e.source_type = 'cash_movement'
          AND e.source_id = m.id
      )
    ORDER BY m.created_at, m.id
  LOOP
    PERFORM public.ledger_record_cash_movement(v_row.id);
  END LOOP;

  FOR v_row IN
    SELECT cs.id
    FROM public.cash_shifts cs
    WHERE (v_scope IS NULL OR cs.store_id = v_scope)
      AND (
        (
          COALESCE(cs.opening_cash, 0) > 0
          AND NOT EXISTS (
            SELECT 1 FROM public.financial_ledger_entries e
            WHERE e.store_id = cs.store_id
              AND e.source_type = 'shift_open'
              AND e.source_id = cs.id
          )
        )
        OR (
          cs.status = 'closed'
          AND COALESCE(cs.cash_difference, 0) <> 0
          AND NOT EXISTS (
            SELECT 1 FROM public.financial_ledger_entries e
            WHERE e.store_id = cs.store_id
              AND e.source_type = 'shift_close'
              AND e.source_id = cs.id
          )
        )
      )
    ORDER BY cs.opened_at, cs.id
  LOOP
    PERFORM public.ledger_record_shift_open(v_row.id);
    PERFORM public.ledger_record_shift_variance(v_row.id);
  END LOOP;

  SELECT COUNT(*) INTO v_after FROM public.financial_ledger_entries;
  v_applied := v_after - v_before;

  RETURN jsonb_build_object(
    'dry_run', FALSE,
    'pending', jsonb_build_object(
      'sales', v_pending_sales,
      'voids', v_pending_voids,
      'expenses', v_pending_expenses,
      'cash_movements', v_pending_movements,
      'shifts', v_pending_shifts
    ),
    'applied', jsonb_build_object('entries', v_applied),
    'stores', to_jsonb(v_stores)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.backfill_financial_ledger(UUID, BOOLEAN)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.backfill_financial_ledger(UUID, BOOLEAN)
  TO authenticated;

COMMENT ON FUNCTION public.backfill_financial_ledger(UUID, BOOLEAN) IS
  'Backfill ledger dari tabel sumber secara idempoten. Default dry-run; jalankan ulang tidak pernah menggandakan entri.';

-- ── 8. Rekonsiliasi ledger vs snapshot shift ────────────────────────────────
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
  v_cash INTEGER := 0;
  v_non_cash INTEGER := 0;
  v_voided INTEGER := 0;
  v_cash_in INTEGER := 0;
  v_cash_out INTEGER := 0;
  v_opening INTEGER := 0;
  v_variance INTEGER := 0;
  v_count INTEGER := 0;
  v_expected INTEGER := 0;
  v_on_hand INTEGER := 0;
  v_recorded_variance INTEGER := 0;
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

  -- Angka ledger. `cash_variance` dipisahkan supaya `expected_cash` tetap
  -- berarti kas yang SEHARUSNYA ada sebelum selisih hitung.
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
       AND direction = 'out' THEN amount
    END), 0),
    COALESCE(SUM(CASE WHEN account = 'cash_in' THEN amount END), 0),
    COALESCE(SUM(CASE WHEN account = 'cash_out' THEN amount END), 0),
    COALESCE(SUM(CASE WHEN account = 'opening_cash' THEN amount END), 0),
    COALESCE(SUM(CASE
      WHEN account = 'cash_variance' THEN
        CASE direction WHEN 'in' THEN amount ELSE -amount END
    END), 0)
  INTO v_cash, v_non_cash, v_voided, v_cash_in, v_cash_out, v_opening,
       v_variance
  FROM public.financial_ledger_entries
  WHERE store_id = v_store AND shift_id = p_shift_id;

  v_expected := v_opening + v_cash + v_cash_in - v_cash_out;
  v_on_hand := v_expected + v_variance;
  v_recorded_variance := CASE
    WHEN v_shift.status = 'closed'
      THEN COALESCE(v_shift.closing_cash, 0) - COALESCE(v_shift.expected_cash, 0)
    ELSE 0
  END;

  SELECT COUNT(DISTINCT source_id) INTO v_count
  FROM public.financial_ledger_entries
  WHERE store_id = v_store
    AND shift_id = p_shift_id
    AND source_type = 'sale';

  -- Pembanding: snapshot bila shift sudah ditutup, sumber bila masih terbuka.
  v_checks := jsonb_build_array(
    jsonb_build_object(
      'name', 'cash_sales',
      'ledger', v_cash,
      'recorded', CASE WHEN v_shift.status = 'closed' THEN v_shift.cash_sales ELSE v_cash END,
      'difference', CASE WHEN v_shift.status = 'closed' THEN v_cash - v_shift.cash_sales ELSE 0 END,
      'matches', v_shift.status <> 'closed' OR v_cash = v_shift.cash_sales
    ),
    jsonb_build_object(
      'name', 'non_cash_sales',
      'ledger', v_non_cash,
      'recorded', CASE WHEN v_shift.status = 'closed' THEN v_shift.non_cash_sales ELSE v_non_cash END,
      'difference', CASE WHEN v_shift.status = 'closed' THEN v_non_cash - v_shift.non_cash_sales ELSE 0 END,
      'matches', v_shift.status <> 'closed' OR v_non_cash = v_shift.non_cash_sales
    ),
    jsonb_build_object(
      'name', 'voided_cash_total',
      'ledger', v_voided,
      'recorded', CASE WHEN v_shift.status = 'closed' THEN v_shift.voided_cash_total ELSE v_voided END,
      'difference', CASE WHEN v_shift.status = 'closed' THEN v_voided - v_shift.voided_cash_total ELSE 0 END,
      'matches', v_shift.status <> 'closed' OR v_voided = v_shift.voided_cash_total
    ),
    jsonb_build_object(
      'name', 'cash_in_total',
      'ledger', v_cash_in,
      'recorded', CASE WHEN v_shift.status = 'closed' THEN v_shift.cash_in_total ELSE v_cash_in END,
      'difference', CASE WHEN v_shift.status = 'closed' THEN v_cash_in - v_shift.cash_in_total ELSE 0 END,
      'matches', v_shift.status <> 'closed' OR v_cash_in = v_shift.cash_in_total
    ),
    jsonb_build_object(
      'name', 'cash_out_total',
      'ledger', v_cash_out,
      'recorded', CASE WHEN v_shift.status = 'closed' THEN v_shift.cash_out_total ELSE v_cash_out END,
      'difference', CASE WHEN v_shift.status = 'closed' THEN v_cash_out - v_shift.cash_out_total ELSE 0 END,
      'matches', v_shift.status <> 'closed' OR v_cash_out = v_shift.cash_out_total
    ),
    jsonb_build_object(
      'name', 'transaction_count',
      'ledger', v_count,
      'recorded', CASE WHEN v_shift.status = 'closed' THEN v_shift.transaction_count ELSE v_count END,
      'difference', CASE WHEN v_shift.status = 'closed' THEN v_count - v_shift.transaction_count ELSE 0 END,
      'matches', v_shift.status <> 'closed' OR v_count = v_shift.transaction_count
    ),
    jsonb_build_object(
      'name', 'expected_cash',
      'ledger', v_expected,
      'recorded', CASE
        WHEN v_shift.status = 'closed' THEN v_shift.expected_cash
        ELSE v_expected
      END,
      'difference', CASE
        WHEN v_shift.status = 'closed' THEN v_expected - v_shift.expected_cash
        ELSE 0
      END,
      'matches', v_shift.status <> 'closed' OR v_expected = v_shift.expected_cash
    ),
    jsonb_build_object(
      'name', 'cash_variance',
      'ledger', v_variance,
      'recorded', v_recorded_variance,
      'difference', v_variance - v_recorded_variance,
      'matches', v_variance = v_recorded_variance
    ),
    jsonb_build_object(
      'name', 'cash_on_hand',
      'ledger', v_on_hand,
      'recorded', CASE
        WHEN v_shift.status = 'closed' THEN COALESCE(v_shift.closing_cash, 0)
        ELSE v_on_hand
      END,
      'difference', CASE
        WHEN v_shift.status = 'closed'
          THEN v_on_hand - COALESCE(v_shift.closing_cash, 0)
        ELSE 0
      END,
      'matches', v_shift.status <> 'closed'
        OR v_on_hand = COALESCE(v_shift.closing_cash, 0)
    )
  );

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
    )
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_shift_ledger_reconciliation(UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_shift_ledger_reconciliation(UUID)
  TO authenticated;

-- ── 9. Backfill satu kali saat deploy ───────────────────────────────────────
-- Idempoten: menjalankan migration ulang tidak menggandakan entri. Dry-run
-- tersedia lewat `backfill_financial_ledger(store, TRUE)` untuk pemeriksaan
-- sebelum/sesudah.
SELECT public.backfill_financial_ledger(NULL, FALSE);

-- ================= migrations/20261113000100_phase2_09_financial_reports.sql =================

-- ============================================================================
-- M3 — LAPORAN KEUANGAN SERVER-AUTHORITATIVE
--
-- Satu sumber angka untuk dashboard, layar Laporan, PDF, dan Excel:
--
--   penjualan_bersih  = subtotal - diskon_transaksi          (tanpa pajak)
--   pajak             = total_amount - penjualan_bersih
--   penerimaan_bruto  = penjualan_bersih + pajak
--   hasil_operasional = penjualan_bersih - pengeluaran
--
-- Batas tanggal memakai Asia/Jakarta dan rentang half-open
-- [start 00:00 WIB, hari setelah end 00:00 WIB).
--
-- Additive & idempotent. Definisi angka mengikuti keputusan Product Owner di
-- docs/M2C_M3_FINANCIAL_LEDGER_PLAN.md.
-- ============================================================================

-- ── 1. Resolusi cabang yang boleh dilaporkan ────────────────────────────────
CREATE OR REPLACE FUNCTION public.financial_scope_store_ids(
  p_scope TEXT,
  p_store_id UUID DEFAULT NULL
)
RETURNS UUID[]
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_current UUID := public.current_store_id();
  v_org UUID;
  v_stores UUID[];
  v_scope TEXT := lower(btrim(COALESCE(p_scope, 'store')));
BEGIN
  IF auth.uid() IS NULL OR v_current IS NULL THEN
    RAISE EXCEPTION 'Akses laporan ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_scope = 'store' THEN
    v_stores := ARRAY[COALESCE(p_store_id, v_current)];
  ELSIF v_scope = 'organization' THEN
    SELECT s.organization_id INTO v_org
    FROM public.stores s
    WHERE s.id = v_current;

    IF v_org IS NULL THEN
      RAISE EXCEPTION 'Cabang aktif belum terhubung ke organisasi'
        USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(array_agg(s.id ORDER BY s.name, s.id), '{}'::UUID[])
    INTO v_stores
    FROM public.stores s
    WHERE s.organization_id = v_org
      AND s.is_active
      AND public.can_access_store(s.id, auth.uid())
      AND public.has_store_permission(s.id, 'reports.view');
  ELSE
    RAISE EXCEPTION 'Scope laporan tidak dikenal: %', p_scope
      USING ERRCODE = '22023';
  END IF;

  IF v_stores IS NULL OR array_length(v_stores, 1) IS NULL THEN
    RAISE EXCEPTION 'Tidak ada cabang yang boleh dilaporkan'
      USING ERRCODE = '42501';
  END IF;

  IF p_store_id IS NOT NULL AND NOT (p_store_id = ANY (v_stores)) THEN
    RAISE EXCEPTION 'Cabang % tidak termasuk dalam scope laporan', p_store_id
      USING ERRCODE = '42501';
  END IF;

  -- Izin ditegakkan per cabang: scope 'store' hanya butuh satu pemeriksaan.
  IF NOT public.has_store_permission(v_stores[1], 'reports.view') THEN
    RAISE EXCEPTION 'Akses ditolak: izin reports.view diperlukan'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_stores;
END;
$$;

REVOKE ALL ON FUNCTION public.financial_scope_store_ids(TEXT, UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.financial_scope_store_ids(TEXT, UUID)
  TO authenticated;

-- ── 2. Laporan keuangan utama ───────────────────────────────────────────────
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

  -- Pengeluaran hanya bisa difilter per cabang; ia tidak punya register,
  -- shift, maupun metode bayar. Bila filter itu aktif, pengeluaran
  -- dikeluarkan dari laporan dan meta menyatakannya eksplisit.
  v_expenses_included := p_register_id IS NULL AND p_shift_id IS NULL;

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

  SELECT COALESCE(SUM(CASE direction WHEN 'out' THEN amount ELSE -amount END), 0)
  INTO v_expense_total
  FROM public.financial_ledger_entries
  WHERE store_id = ANY (v_stores)
    AND source_type IN ('expense', 'expense_void')
    AND account = 'operating_expense'
    AND v_expenses_included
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
    AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
    AND (v_method IS NULL OR t.payment_method = v_method);

  v_src_net := v_src_net_created - v_src_net_voided;
  v_src_tax := v_src_tax_created - v_src_tax_voided;
  v_src_gross := v_src_gross_created - v_voided_amount;
  v_discounts := v_src_discount_created - v_src_discount_voided;

  IF v_expenses_included THEN
    SELECT COALESCE(SUM(d.amount), 0) INTO v_src_expense
    FROM public.daily_expenses d
    WHERE d.store_id = ANY (v_stores)
      AND d.expense_date BETWEEN v_start AND v_end;
  END IF;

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
      AND (p_shift_id IS NULL OR t.shift_id = p_shift_id)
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
      AND v_expenses_included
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
  IF v_expenses_included THEN
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', d.id,
      'date', d.expense_date,
      'category_id', d.category_id,
      'category', COALESCE(c.name, 'Lain-lain'),
      'category_icon', c.icon,
      'description', d.description,
      'amount', d.amount,
      'store_id', d.store_id,
      'created_at', d.created_at
    ) ORDER BY d.expense_date, d.created_at), '[]'::JSONB)
    INTO v_expenses
    FROM public.daily_expenses d
    LEFT JOIN public.expense_categories c ON c.id = d.category_id
    WHERE d.store_id = ANY (v_stores)
      AND d.expense_date BETWEEN v_start AND v_end;
  ELSE
    v_expenses := '[]'::JSONB;
  END IF;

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

COMMENT ON FUNCTION public.get_financial_report(
  DATE, DATE, TEXT, UUID, UUID, UUID, TEXT
) IS
  'Laporan keuangan server-authoritative: penjualan bersih tanpa pajak, pajak terpisah, kas fisik hanya dari cash_impact, plus rekonsiliasi ledger vs sumber.';

-- ── 3. Ringkasan satu hari (Rekap Kas) ──────────────────────────────────────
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

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', d.id,
    'expense_date', d.expense_date,
    'category_id', d.category_id,
    'category_name', COALESCE(c.name, 'Lain-lain'),
    'category_icon', c.icon,
    'amount', d.amount,
    'description', d.description,
    'created_at', d.created_at
  ) ORDER BY d.created_at DESC), '[]'::JSONB)
  INTO v_expenses
  FROM public.daily_expenses d
  LEFT JOIN public.expense_categories c ON c.id = d.category_id
  WHERE d.store_id = v_store AND d.expense_date = p_date;

  RETURN jsonb_build_object(
    'date', p_date,
    'totals', v_report -> 'totals',
    'reconciliation', v_report -> 'reconciliation',
    'expenses', v_expenses
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_financial_day_summary(DATE, UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_day_summary(DATE, UUID)
  TO authenticated;

-- ── 4. get_daily_summaries: definisi angka disamakan ────────────────────────
-- Perubahan dari versi lama:
--   * pemasukan = SUM(subtotal - diskon) - pembalik void, bukan SUM(subtotal)
--   * total_discount dilaporkan (sebelumnya tidak ada)
--   * net_profit = pemasukan - pengeluaran (identitas sama, angka diskon benar)
--   * void dihitung pada tanggal void-nya, sama seperti entri pembalik ledger
CREATE OR REPLACE FUNCTION public.get_daily_summaries(p_days INTEGER DEFAULT 7)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
  v_days INTEGER;
  v_from DATE;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi';
  END IF;

  v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));
  v_from := v_today - (v_days - 1);

  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::JSONB)
    FROM (
      SELECT
        d.day::DATE AS day,
        jsonb_build_object(
          'date', d.day::DATE,
          'total_income', COALESCE(s.income, 0) - COALESCE(v.income, 0),
          'total_discount', COALESCE(s.discount, 0) - COALESCE(v.discount, 0),
          'total_tax', COALESCE(s.tax, 0) - COALESCE(v.tax, 0),
          'gross_total', COALESCE(s.gross, 0) - COALESCE(v.gross, 0),
          'gross_income', COALESCE(s.gross, 0) - COALESCE(v.gross, 0),
          'total_expenses', COALESCE(e.expense, 0),
          'net_profit',
            (COALESCE(s.income, 0) - COALESCE(v.income, 0))
            - COALESCE(e.expense, 0),
          'transaction_count', COALESCE(s.cnt, 0),
          'voided_count', COALESCE(v.cnt, 0),
          'voided_amount', COALESCE(v.gross, 0)
        ) AS row_data
      FROM generate_series(v_from, v_today, INTERVAL '1 day') AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', created_at))::DATE AS day,
          SUM(GREATEST(0, COALESCE(subtotal, total_amount, 0)
            - COALESCE(discount_amount, 0)))::INTEGER AS income,
          SUM(COALESCE(discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(tax_amount, 0))::INTEGER AS tax,
          SUM(total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND (timezone('Asia/Jakarta', created_at))::DATE >= v_from
        GROUP BY 1
      ) s ON s.day = d.day::DATE
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', voided_at))::DATE AS day,
          SUM(GREATEST(0, COALESCE(subtotal, total_amount, 0)
            - COALESCE(discount_amount, 0)))::INTEGER AS income,
          SUM(COALESCE(discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(tax_amount, 0))::INTEGER AS tax,
          SUM(total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions
        WHERE store_id = v_store
          AND status = 'voided'
          AND voided_at IS NOT NULL
          AND (timezone('Asia/Jakarta', voided_at))::DATE >= v_from
        GROUP BY 1
      ) v ON v.day = d.day::DATE
      LEFT JOIN (
        SELECT expense_date AS day, SUM(amount)::INTEGER AS expense
        FROM public.daily_expenses
        WHERE store_id = v_store
          AND expense_date >= v_from
        GROUP BY 1
      ) e ON e.day = d.day::DATE
    ) s
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER) TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries(INTEGER) IS
  'Ringkasan harian: pemasukan = subtotal - diskon (tanpa pajak) dikurangi pembalik void pada tanggal void, diskon dan pajak dilaporkan terpisah, laba = pemasukan - pengeluaran.';

-- ================= migrations/20261114000000_phase2_10_shift_correction_and_expense_source.sql =================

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

-- ================= migrations/20261115000000_phase2_11_data_hardening.sql =================

-- PK-03: hardening data H1.
--
-- Forward-only dan replay-safe. Migration ini tidak mengubah baris bisnis.
-- Policy lama dibuang berdasarkan tabel dan perintah karena nama policy pada
-- project hosted dapat berasal dari SQL legacy di luar migration aktif.

-- ── 1. Bersihkan policy lama tanpa bergantung pada nama ─────────────────────
DO $$
DECLARE
  v_table TEXT;
  v_command TEXT;
  v_policy RECORD;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'employees',
    'stock_opname_sessions',
    'stock_opname_items',
    'attendance_records',
    'transactions',
    'transaction_items',
    'cash_shifts',
    'cash_shift_movements'
  ]
  LOOP
    FOREACH v_command IN ARRAY ARRAY[
      'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALL'
    ]
    LOOP
      FOR v_policy IN
        SELECT policyname
        FROM pg_catalog.pg_policies
        WHERE schemaname = 'public'
          AND tablename = v_table
          AND cmd = v_command
      LOOP
        EXECUTE format(
          'DROP POLICY IF EXISTS %I ON public.%I',
          v_policy.policyname,
          v_table
        );
      END LOOP;
    END LOOP;
  END LOOP;
END
$$;

ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_opname_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_opname_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transaction_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_shift_movements ENABLE ROW LEVEL SECURITY;

-- Hapus hak tingkat tabel dan kolom yang mungkin terbawa dari default Supabase
-- atau SQL legacy. service_role sengaja tidak diubah.
REVOKE ALL PRIVILEGES ON TABLE
  public.employees,
  public.stock_opname_sessions,
  public.stock_opname_items,
  public.attendance_records,
  public.transactions,
  public.transaction_items,
  public.cash_shifts,
  public.cash_shift_movements
FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  v_table TEXT;
  v_columns TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'employees',
    'stock_opname_sessions',
    'stock_opname_items',
    'attendance_records',
    'transactions',
    'transaction_items',
    'cash_shifts',
    'cash_shift_movements'
  ]
  LOOP
    SELECT string_agg(format('%I', a.attname), ', ' ORDER BY a.attnum)
    INTO v_columns
    FROM pg_catalog.pg_attribute a
    WHERE a.attrelid = format('public.%I', v_table)::regclass
      AND a.attnum > 0
      AND NOT a.attisdropped;

    IF v_columns IS NOT NULL THEN
      EXECUTE format(
        'REVOKE SELECT (%1$s), INSERT (%1$s), UPDATE (%1$s), REFERENCES (%1$s) '
        'ON TABLE public.%2$I FROM PUBLIC, anon, authenticated',
        v_columns,
        v_table
      );
    END IF;
  END LOOP;
END
$$;

-- ── 2. H1 / S-01: kolom rahasia employees tidak tersedia ke klien ──────────
CREATE POLICY "PK03 employee view"
  ON public.employees FOR SELECT TO authenticated
  USING (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    ))
    AND (
      public.employee_assigned_to_store(
        employees.id,
        public.current_store_id()
      )
      OR employees.store_id = public.current_store_id()
    )
  );

CREATE POLICY "PK03 employee update safe columns"
  ON public.employees FOR UPDATE TO authenticated
  USING (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    ))
    AND (
      public.employee_assigned_to_store(
        employees.id,
        public.current_store_id()
      )
      OR employees.store_id = public.current_store_id()
    )
  )
  WITH CHECK (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    ))
    AND employees.organization_id = public.current_organization_id()
  );

GRANT SELECT (
  id,
  name,
  is_active,
  store_id,
  created_at,
  organization_id
) ON TABLE public.employees TO authenticated;

GRANT UPDATE (
  name,
  is_active
) ON TABLE public.employees TO authenticated;

-- ── 3. H2 / S-02: tabel opname read-only untuk anggota cabang ───────────────
CREATE POLICY "PK03 opname session view"
  ON public.stock_opname_sessions FOR SELECT TO authenticated
  USING (stock_opname_sessions.store_id = public.current_store_id());

CREATE POLICY "PK03 opname item view"
  ON public.stock_opname_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.stock_opname_sessions s
      WHERE s.id = stock_opname_items.session_id
        AND s.store_id = public.current_store_id()
    )
  );

GRANT SELECT ON TABLE
  public.stock_opname_sessions,
  public.stock_opname_items
TO authenticated;

-- ── 4. H3 / S-03: attendance_records hanya ditulis RPC definer ──────────────
CREATE POLICY "PK03 attendance view"
  ON public.attendance_records FOR SELECT TO authenticated
  USING (
    (SELECT public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    ))
    AND attendance_records.store_id = public.current_store_id()
  );

GRANT SELECT ON TABLE public.attendance_records TO authenticated;

-- ── 5. H4 / S-04: transaksi sesuai reports.view atau kasir hari ini ─────────
CREATE POLICY "PK03 transaction view"
  ON public.transactions FOR SELECT TO authenticated
  USING (
    transactions.store_id = public.current_store_id()
    AND (
      (SELECT public.has_store_permission(
        transactions.store_id,
        'reports.view'
      ))
      OR (
        transactions.cashier_id = auth.uid()
        AND (transactions.created_at AT TIME ZONE 'Asia/Jakarta')::DATE
          = (now() AT TIME ZONE 'Asia/Jakarta')::DATE
      )
    )
  );

CREATE POLICY "PK03 transaction item view"
  ON public.transaction_items FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.transactions t
      WHERE t.id = transaction_items.transaction_id
        AND t.store_id = public.current_store_id()
        AND (
          (SELECT public.has_store_permission(t.store_id, 'reports.view'))
          OR (
            t.cashier_id = auth.uid()
            AND (t.created_at AT TIME ZONE 'Asia/Jakarta')::DATE
              = (now() AT TIME ZONE 'Asia/Jakarta')::DATE
          )
        )
    )
  );

GRANT SELECT ON TABLE
  public.transactions,
  public.transaction_items
TO authenticated;

CREATE OR REPLACE FUNCTION public.get_daily_summaries(
  p_days INTEGER DEFAULT 7
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_user UUID := auth.uid();
  v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE;
  v_days INTEGER;
  v_from DATE;
  v_can_reports BOOLEAN;
  v_can_sell BOOLEAN;
BEGIN
  IF v_store IS NULL OR v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_can_reports := (
    SELECT public.has_store_permission(v_store, 'reports.view')
  );
  v_can_sell := (
    SELECT public.has_store_permission(v_store, 'pos.sell')
  );

  IF NOT v_can_reports AND NOT v_can_sell THEN
    RAISE EXCEPTION 'Akses ditolak' USING ERRCODE = '42501';
  END IF;

  IF v_can_reports THEN
    v_days := GREATEST(1, LEAST(COALESCE(p_days, 7), 90));
    v_from := v_today - (v_days - 1);
  ELSE
    v_days := 1;
    v_from := v_today;
  END IF;

  RETURN (
    SELECT COALESCE(jsonb_agg(row_data ORDER BY day DESC), '[]'::JSONB)
    FROM (
      SELECT
        d.day::DATE AS day,
        jsonb_build_object(
          'date', d.day::DATE,
          'total_income', COALESCE(s.income, 0) - COALESCE(v.income, 0),
          'total_discount',
            COALESCE(s.discount, 0) - COALESCE(v.discount, 0),
          'total_tax', COALESCE(s.tax, 0) - COALESCE(v.tax, 0),
          'gross_total', COALESCE(s.gross, 0) - COALESCE(v.gross, 0),
          'gross_income', COALESCE(s.gross, 0) - COALESCE(v.gross, 0),
          'total_expenses', COALESCE(e.expense, 0),
          'net_profit',
            (COALESCE(s.income, 0) - COALESCE(v.income, 0))
            - COALESCE(e.expense, 0),
          'transaction_count', COALESCE(s.cnt, 0),
          'voided_count', COALESCE(v.cnt, 0),
          'voided_amount', COALESCE(v.gross, 0)
        ) AS row_data
      FROM generate_series(v_from, v_today, INTERVAL '1 day') AS d(day)
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', t.created_at))::DATE AS day,
          SUM(GREATEST(
            0,
            COALESCE(t.subtotal, t.total_amount, 0)
              - COALESCE(t.discount_amount, 0)
          ))::INTEGER AS income,
          SUM(COALESCE(t.discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(t.tax_amount, 0))::INTEGER AS tax,
          SUM(t.total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions t
        WHERE t.store_id = v_store
          AND (timezone('Asia/Jakarta', t.created_at))::DATE >= v_from
          AND (v_can_reports OR t.cashier_id = v_user)
        GROUP BY 1
      ) s ON s.day = d.day::DATE
      LEFT JOIN (
        SELECT
          (timezone('Asia/Jakarta', t.voided_at))::DATE AS day,
          SUM(GREATEST(
            0,
            COALESCE(t.subtotal, t.total_amount, 0)
              - COALESCE(t.discount_amount, 0)
          ))::INTEGER AS income,
          SUM(COALESCE(t.discount_amount, 0))::INTEGER AS discount,
          SUM(COALESCE(t.tax_amount, 0))::INTEGER AS tax,
          SUM(t.total_amount)::INTEGER AS gross,
          COUNT(*)::INTEGER AS cnt
        FROM public.transactions t
        WHERE t.store_id = v_store
          AND t.status = 'voided'
          AND t.voided_at IS NOT NULL
          AND (timezone('Asia/Jakarta', t.voided_at))::DATE >= v_from
          AND (v_can_reports OR t.cashier_id = v_user)
        GROUP BY 1
      ) v ON v.day = d.day::DATE
      LEFT JOIN (
        SELECT de.expense_date AS day, SUM(de.amount)::INTEGER AS expense
        FROM public.daily_expenses de
        WHERE v_can_reports
          AND de.store_id = v_store
          AND de.expense_date >= v_from
        GROUP BY 1
      ) e ON e.day = d.day::DATE
    ) summaries
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_daily_summaries(INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_daily_summaries(INTEGER)
  TO authenticated;

COMMENT ON FUNCTION public.get_daily_summaries(INTEGER) IS
  'Ringkasan harian: reports.view melihat angka cabang; pos.sell tanpa reports.view hanya melihat transaksi sendiri hari ini tanpa pengeluaran.';

-- ── 6. H5 / S-11: shift dan movement milik sendiri atau pengelola ───────────
CREATE POLICY "PK03 cash shift view"
  ON public.cash_shifts FOR SELECT TO authenticated
  USING (
    cash_shifts.store_id = public.current_store_id()
    AND (
      cash_shifts.opened_by = auth.uid()
      OR (SELECT public.has_store_permission(
        cash_shifts.store_id,
        'reports.view'
      ))
      OR (SELECT public.has_store_permission(
        cash_shifts.store_id,
        'shift.manage'
      ))
    )
  );

CREATE POLICY "PK03 cash movement view"
  ON public.cash_shift_movements FOR SELECT TO authenticated
  USING (
    cash_shift_movements.store_id = public.current_store_id()
    AND (
      (SELECT public.has_store_permission(
        cash_shift_movements.store_id,
        'reports.view'
      ))
      OR (SELECT public.has_store_permission(
        cash_shift_movements.store_id,
        'shift.manage'
      ))
      OR EXISTS (
        SELECT 1
        FROM public.cash_shifts s
        WHERE s.id = cash_shift_movements.shift_id
          AND s.store_id = cash_shift_movements.store_id
          AND s.opened_by = auth.uid()
      )
    )
  );

GRANT SELECT ON TABLE
  public.cash_shifts,
  public.cash_shift_movements
TO authenticated;

-- ================= migrations/20261116000000_phase2_12_pin_server_side.sql =================

-- PK-06a: PIN per akun disimpan dan diverifikasi di server.
--
-- Forward-only dan replay-safe.
--  * PIN akun email: tabel `user_pins` (bcrypt), hanya RPC SECURITY DEFINER.
--  * PIN karyawan tanpa akun: kolom baru pada `employees`, tanpa grant klien.
--  * Hitungan gagal dan waktu kunci disimpan di Postgres, naik dalam statement
--    yang sama dengan pemeriksaan (tidak hilang karena exception).
--  * Semua verifikasi PIN mengembalikan jsonb; exception hanya otorisasi atau
--    validasi.
--  * Bukti PIN (`pin_proofs`): sekali pakai, 60 detik, tujuan terbatas.

-- ── 1. Kolom PIN server untuk karyawan tanpa akun ───────────────────────────
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_failed_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_locked_until TIMESTAMPTZ;
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_must_change BOOLEAN NOT NULL DEFAULT FALSE;

-- PIN lama (4-6 digit) tetap dapat diverifikasi, tetapi wajib diganti.
UPDATE public.employees
SET pin_must_change = TRUE
WHERE pin_hash IS NOT NULL AND pin_hash <> '';

-- Kontrak PK-03 dipertahankan: kolom baru tidak terbaca/ditulis klien.
REVOKE SELECT (pin_failed_count, pin_locked_until, pin_must_change)
  ON TABLE public.employees FROM anon, authenticated;
REVOKE UPDATE (pin_failed_count, pin_locked_until, pin_must_change)
  ON TABLE public.employees FROM anon, authenticated;

-- ── 2. Tabel PIN akun dan bukti PIN ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.user_pins (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  pin_hash TEXT NOT NULL,
  must_change BOOLEAN NOT NULL DEFAULT FALSE,
  failed_count INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.user_pins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.user_pins FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.pin_proofs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  purpose TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  consumed_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_pin_proofs_lookup
  ON public.pin_proofs (user_id, purpose, expires_at);

ALTER TABLE public.pin_proofs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.pin_proofs FROM PUBLIC, anon, authenticated;

-- ── 3. Pemeriksaan atomik ───────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_check_pin(
  p_kind TEXT,
  p_subject_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_hash TEXT;
  v_failed INTEGER;
  v_locked TIMESTAMPTZ;
BEGIN
  IF p_subject_id IS NULL OR p_kind NOT IN ('account', 'employee') THEN
    RAISE EXCEPTION 'Subjek PIN tidak valid' USING ERRCODE = '23514';
  END IF;

  IF p_kind = 'account' THEN
    SELECT up.pin_hash, up.failed_count, up.locked_until
    INTO v_hash, v_failed, v_locked
    FROM public.user_pins up
    WHERE up.user_id = p_subject_id
    FOR UPDATE;
  ELSE
    SELECT e.pin_hash, e.pin_failed_count, e.pin_locked_until
    INTO v_hash, v_failed, v_locked
    FROM public.employees e
    WHERE e.id = p_subject_id
    FOR UPDATE;
  END IF;

  IF NOT FOUND OR v_hash IS NULL OR v_hash = '' THEN
    RETURN jsonb_build_object(
      'ok', FALSE,
      'reason', 'no_pin',
      'remaining_attempts', 0,
      'locked_until', NULL
    );
  END IF;

  -- Terkunci: tidak menaikkan hitungan, tidak membandingkan PIN.
  IF v_locked IS NOT NULL AND v_locked > now() THEN
    RETURN jsonb_build_object(
      'ok', FALSE,
      'reason', 'locked',
      'remaining_attempts', 0,
      'locked_until', v_locked
    );
  END IF;

  -- Kunci sudah lewat: hitungan mulai dari nol.
  IF v_locked IS NOT NULL THEN
    v_failed := 0;
    v_locked := NULL;
  END IF;

  v_failed := COALESCE(v_failed, 0);

  IF v_hash = extensions.crypt(COALESCE(p_pin, ''), v_hash) THEN
    IF p_kind = 'account' THEN
      UPDATE public.user_pins
      SET failed_count = 0, locked_until = NULL, updated_at = now()
      WHERE user_id = p_subject_id;
    ELSE
      UPDATE public.employees
      SET pin_failed_count = 0, pin_locked_until = NULL
      WHERE id = p_subject_id;
    END IF;
    RETURN jsonb_build_object(
      'ok', TRUE,
      'reason', NULL,
      'remaining_attempts', 5,
      'locked_until', NULL
    );
  END IF;

  v_failed := v_failed + 1;
  IF v_failed >= 5 THEN
    v_locked := now() + INTERVAL '15 minutes';
  END IF;

  IF p_kind = 'account' THEN
    UPDATE public.user_pins
    SET failed_count = v_failed, locked_until = v_locked, updated_at = now()
    WHERE user_id = p_subject_id;
  ELSE
    UPDATE public.employees
    SET pin_failed_count = v_failed, pin_locked_until = v_locked
    WHERE id = p_subject_id;
  END IF;

  RETURN jsonb_build_object(
    'ok', FALSE,
    'reason', 'wrong_pin',
    'remaining_attempts', GREATEST(5 - v_failed, 0),
    'locked_until', v_locked
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.private_consume_pin_proof(
  p_user_id UUID,
  p_purpose TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_id UUID;
BEGIN
  WITH candidate AS (
    SELECT pp.id
    FROM public.pin_proofs pp
    WHERE pp.user_id = p_user_id
      AND pp.purpose = p_purpose
      AND pp.consumed_at IS NULL
      AND pp.expires_at > now()
    ORDER BY pp.expires_at
    LIMIT 1
    FOR UPDATE
  )
  UPDATE public.pin_proofs p
  SET consumed_at = now()
  FROM candidate c
  WHERE p.id = c.id
  RETURNING p.id INTO v_id;

  IF v_id IS NULL THEN
    RAISE EXCEPTION 'Verifikasi PIN diperlukan' USING ERRCODE = '42501';
  END IF;

  RETURN v_id;
END;
$$;

-- ── 4. RPC PIN akun ─────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_my_pin_status()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_hash TEXT;
  v_must BOOLEAN;
  v_locked TIMESTAMPTZ;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT up.pin_hash, up.must_change, up.locked_until
  INTO v_hash, v_must, v_locked
  FROM public.user_pins up
  WHERE up.user_id = v_user;

  RETURN jsonb_build_object(
    'has_pin', COALESCE(v_hash IS NOT NULL AND v_hash <> '', FALSE),
    'must_change', COALESCE(v_must, FALSE),
    'locked_until', v_locked
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_my_pin(p_new_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.user_pins up
    WHERE up.user_id = v_user AND up.pin_hash <> ''
  ) THEN
    RAISE EXCEPTION 'PIN sudah ada. Gunakan ganti PIN' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (v_user, extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)), FALSE)
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.change_my_pin(
  p_old_pin TEXT,
  p_new_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_check JSONB;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  v_check := public.private_check_pin('account', v_user, p_old_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.user_pins
  SET pin_hash = extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now()
  WHERE user_id = v_user;

  RETURN jsonb_build_object(
    'ok', TRUE, 'reason', NULL, 'remaining_attempts', 5, 'locked_until', NULL
  );
END;
$$;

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
    INSERT INTO public.pin_proofs (user_id, purpose, expires_at)
    VALUES (v_user, p_purpose, now() + INTERVAL '60 seconds')
    RETURNING id INTO v_proof;
    v_result := v_result || jsonb_build_object('proof_id', v_proof);
  END IF;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.recover_my_pin(p_new_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_claims JSONB;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  IF v_claims IS NULL OR NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
    WHERE amr->>'method' = 'password'
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        >= extract(epoch FROM now() - INTERVAL '15 minutes')
  ) THEN
    RAISE EXCEPTION 'Masuk ulang dengan kata sandi'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (v_user, extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)), FALSE)
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.reset_user_pin(
  p_user_id UUID,
  p_new_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
  v_actor_role TEXT;
  v_target_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF p_user_id = v_actor THEN
    RAISE EXCEPTION 'Gunakan ganti PIN untuk akun sendiri'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  v_actor_role := public.private_store_role_of(v_store, v_actor);
  v_target_role := public.private_store_role_of(v_store, p_user_id);

  IF v_target_role IS NULL THEN
    RAISE EXCEPTION 'Pengguna bukan anggota toko ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'PIN Pemilik hanya dapat dipulihkan sendiri'
      USING ERRCODE = '42501';
  END IF;
  IF v_actor_role = 'owner' THEN
    NULL;
  ELSIF v_actor_role = 'manager'
    AND v_target_role IN ('cashier', 'warehouse', 'staff') THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'Tidak berwenang mereset PIN pengguna ini'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (
    p_user_id,
    extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
    TRUE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = TRUE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  INSERT INTO public.store_activity_log
    (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (
    v_store, v_actor, 'reset_user_pin', 'user', p_user_id,
    jsonb_build_object('must_change', TRUE)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE);
END;
$$;

-- ── 5. RPC PIN karyawan tanpa akun ──────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.create_employee(
  p_name TEXT,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'Cabang tidak memiliki organisasi' USING ERRCODE = '23514';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama karyawan wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employees
    (name, pin_hash, pin_must_change, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(p_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    TRUE,
    v_store,
    v_org
  )
  RETURNING id INTO v_id;

  SELECT jsonb_build_object(
    'id', e.id,
    'name', e.name,
    'is_active', e.is_active,
    'created_at', e.created_at,
    'store_id', e.store_id,
    'organization_id', e.organization_id
  ) INTO v_result
  FROM public.employees e
  WHERE e.id = v_id;

  RETURN v_result;
END;
$$;

DROP FUNCTION IF EXISTS public.set_employee_pin(UUID, TEXT);

CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf', 10)),
      pin_must_change = TRUE,
      pin_failed_count = 0,
      pin_locked_until = NULL
  WHERE e.id = p_employee_id
    AND e.organization_id = public.current_organization_id()
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE);
END;
$$;

-- Jalur lama tanpa PIN dan tanpa hitungan dihapus.
DROP FUNCTION IF EXISTS public.verify_employee_pin(UUID, TEXT);
DROP FUNCTION IF EXISTS public.employee_clock_in(UUID);
DROP FUNCTION IF EXISTS public.employee_clock_out(UUID);

CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.is_active
      AND e.organization_id = v_org
      AND (
        public.employee_assigned_to_store(e.id, v_store)
        OR e.store_id = v_store
      )
  ) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing || jsonb_build_object('ok', TRUE);
  END IF;

  INSERT INTO public.attendance_records
    (employee_id, store_id, organization_id, clock_in, date, status)
  VALUES (p_employee_id, v_store, v_org, now(), v_today, 'Hadir')
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result || jsonb_build_object('ok', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.is_active
      AND e.organization_id = v_org
      AND (
        public.employee_assigned_to_store(e.id, v_store)
        OR e.store_id = v_store
      )
  ) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.attendance_records ar
  SET clock_out = now()
  WHERE ar.employee_id = p_employee_id
    AND ar.store_id = v_store
    AND ar.clock_out IS NULL
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Belum absen masuk, bukan cabang ini, atau sudah clock out'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  RETURN v_result || jsonb_build_object('ok', TRUE);
END;
$$;

-- ── 6. Grant ────────────────────────────────────────────────────────────────
REVOKE ALL ON FUNCTION public.private_check_pin(TEXT, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_consume_pin_proof(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_my_pin_status()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_my_pin(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.change_my_pin(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.verify_my_pin(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.recover_my_pin(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.reset_user_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_in(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.get_my_pin_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.change_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.recover_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reset_user_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID, TEXT) TO authenticated;

-- ================= migrations/20261117000000_phase2_13_shift_close_report.sql =================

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

-- ================= migrations/20261118000000_phase2_14_role_enforcement.sql =================

-- PK-04a Fase A: penegakan role di server (S-06, S-07, S-08, S-09, S-14)
-- plus bukti PIN untuk void transaksi (T8).
--
-- Satu file, satu transaksi. Urutan: preflight -> batas role target (D-08)
-- -> S-06/S-07/S-09/S-14 -> postflight. Guard target sengaja lebih dulu
-- supaya tidak pernah ada keadaan "Manajer punya staff.manage tanpa batas".
--
-- Idempoten: seluruh DDL memakai CREATE OR REPLACE / DROP IF EXISTS /
-- ON CONFLICT DO NOTHING, dan preflight menerima 70 baris (sebelum) maupun
-- 76 baris (sesudah) agar migration aman dijalankan ulang.

-- ═══════════════════════════════════════════════════════════════════════════
-- 1. Preflight
-- ═══════════════════════════════════════════════════════════════════════════
DO $$
DECLARE
  v_rows INTEGER;
  v_date_nullable TEXT;
BEGIN
  SELECT count(*) INTO v_rows FROM public.store_role_permissions;
  IF v_rows NOT IN (70, 76) THEN
    RAISE EXCEPTION
      'Preflight gagal: store_role_permissions berisi % baris (diharapkan 70 atau 76)',
      v_rows;
  END IF;

  IF to_regprocedure('public.upsert_store_member(text,text)') IS NULL
     OR to_regprocedure('public.deactivate_store_member(uuid)') IS NULL
     OR to_regprocedure('public.record_expense_v1(uuid,integer,text,text,text,text)') IS NULL
     OR to_regprocedure(
          'public.create_transaction_with_items_internal(uuid,uuid,uuid,uuid,text,integer,text,uuid,jsonb,integer,boolean,text)'
        ) IS NULL
     OR to_regprocedure('public.void_transaction(uuid,text)') IS NULL THEN
    RAISE EXCEPTION
      'Preflight gagal: fungsi prasyarat PK-04a tidak lengkap';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'attendance_records'
      AND column_name = 'date'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: attendance_records.date tidak ada';
  END IF;

  SELECT is_nullable INTO v_date_nullable
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'attendance_records'
    AND column_name = 'date';
  IF v_date_nullable IS DISTINCT FROM 'NO' THEN
    RAISE EXCEPTION 'Preflight gagal: attendance_records.date masih boleh NULL';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'products'
      AND column_name = 'price'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: products.price tidak ada';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'stores'
      AND column_name = 'tax_rate'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: stores.tax_rate tidak ada';
  END IF;
END;
$$;

-- ═══════════════════════════════════════════════════════════════════════════
-- 2. D-08: batas peran target (dipasang SEBELUM izin baru diberikan)
-- ═══════════════════════════════════════════════════════════════════════════
CREATE OR REPLACE FUNCTION public.upsert_store_member(
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_user UUID;
  v_existing TEXT;
  v_actor_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF v_role IS NULL OR v_role NOT IN (
    'manager', 'cashier', 'warehouse', 'staff'
  ) THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Pengguna dengan email tersebut belum terdaftar'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_user = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran akun sendiri'
      USING ERRCODE = '42501';
  END IF;

  SELECT sm.role INTO v_existing
  FROM public.store_members sm
  WHERE sm.store_id = v_store AND sm.user_id = v_user
  FOR UPDATE;

  -- D-08: Manajer tidak boleh menyentuh Manajer/Owner, baik sebagai target
  -- maupun sebagai peran baru. Guard owner di bawah tetap dipertahankan.
  v_actor_role := public.private_store_role_of(v_store, auth.uid());
  IF v_actor_role = 'manager'
     AND (v_existing IN ('manager', 'owner') OR v_role IN ('manager', 'owner')) THEN
    RAISE EXCEPTION 'Manajer tidak berwenang mengelola peran Manajer atau Pemilik'
      USING ERRCODE = '42501';
  END IF;

  IF v_existing = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik branch tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1
    FROM public.store_members sm
    WHERE sm.user_id = v_user
      AND sm.store_id <> v_store
      AND sm.role = 'cashier'
      AND sm.is_active
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.store_members (
    store_id, user_id, role, is_active, invited_by
  )
  VALUES (v_store, v_user, v_role, TRUE, auth.uid())
  ON CONFLICT (store_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      is_active = TRUE,
        invited_by = auth.uid(),
        updated_at = timezone('utc'::text, now());

  -- Registered staff accounts historically own an empty onboarding placeholder.
  -- Move only a null/unready pointer; never replace an established active business.
  UPDATE public.profiles p
  SET store_id = v_store
  WHERE p.id = v_user
    AND (
      p.store_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.stores current_branch
        WHERE current_branch.id = p.store_id
          AND current_branch.onboarding_state <> 'ready'
      )
    );

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_id, detail
  )
  VALUES (
    v_store, auth.uid(), 'member.role_set', v_user,
    jsonb_build_object(
      'role', v_role,
      'actor_role', v_actor_role,
      'previous_role', v_existing
    )
  );

  RETURN jsonb_build_object(
    'user_id', v_user,
    'role', v_role,
    'store_id', v_store
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.deactivate_store_member(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
  v_actor_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF p_user_id = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun sendiri';
  END IF;

  SELECT m.role INTO v_role
  FROM public.store_members m
  WHERE m.store_id = v_store AND m.user_id = p_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Anggota tidak ditemukan';
  END IF;

  v_actor_role := public.private_store_role_of(v_store, auth.uid());
  IF v_actor_role = 'manager' AND v_role IN ('manager', 'owner') THEN
    RAISE EXCEPTION 'Manajer tidak berwenang mengelola peran Manajer atau Pemilik'
      USING ERRCODE = '42501';
  END IF;
  IF v_role = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik toko tidak dapat dinonaktifkan';
  END IF;

  UPDATE public.store_members
  SET is_active = FALSE, updated_at = NOW()
  WHERE store_id = v_store AND user_id = p_user_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_id, detail
  )
  VALUES (
    v_store, auth.uid(), 'member.deactivated', p_user_id,
    jsonb_build_object('actor_role', v_actor_role, 'role', v_role)
  );

  RETURN jsonb_build_object('user_id', p_user_id, 'is_active', FALSE);
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_store_member(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deactivate_store_member(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_store_member(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_store_member(UUID) TO authenticated;

-- ═══════════════════════════════════════════════════════════════════════════
-- 3. S-06: izin pengeluaran
-- ═══════════════════════════════════════════════════════════════════════════
INSERT INTO public.store_role_permissions (role, permission) VALUES
  ('owner', 'expenses.record'), ('owner', 'expenses.manage'),
  ('manager', 'expenses.record'), ('manager', 'expenses.manage'),
  ('cashier', 'expenses.record')
ON CONFLICT (role, permission) DO NOTHING;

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

  -- S-06: satu izin untuk semua sumber dana. Syarat "harus punya shift untuk
  -- dana laci" tetap ditegakkan oleh resolve_expense_shift di bawah.
  PERFORM public.require_store_permission(v_store, 'expenses.record');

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

-- ── 3.1 Hapus pengeluaran (expenses.manage) ────────────────────────────────
CREATE OR REPLACE FUNCTION public.delete_expense_v1(p_expense_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_row public.daily_expenses%ROWTYPE;
  v_category TEXT;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  IF p_expense_id IS NULL THEN
    RAISE EXCEPTION 'ID pengeluaran wajib diisi' USING ERRCODE = '23514';
  END IF;

  PERFORM public.require_store_permission(v_store, 'expenses.manage');

  SELECT * INTO v_row
  FROM public.daily_expenses
  WHERE id = p_expense_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pengeluaran tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT c.name INTO v_category
  FROM public.expense_categories c
  WHERE c.id = v_row.category_id;

  -- guard_expense_today menolak penghapusan selain hari ini; trigger
  -- guard_expense_drawer_refund mengembalikan dana laci lewat cash_in.
  DELETE FROM public.daily_expenses WHERE id = p_expense_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'expense.deleted', 'expense', p_expense_id,
    jsonb_build_object(
      'amount', v_row.amount,
      'category', v_category,
      'fund_source', v_row.fund_source,
      'expense_date', v_row.expense_date
    )
  );

  RETURN jsonb_build_object(
    'id', v_row.id,
    'amount', v_row.amount,
    'category', v_category,
    'fund_source', v_row.fund_source,
    'expense_date', v_row.expense_date
  );
END;
$$;

REVOKE ALL ON FUNCTION public.delete_expense_v1(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_expense_v1(UUID) TO authenticated;

-- ── 3.2 Kategori pengeluaran (expenses.manage) ─────────────────────────────
CREATE OR REPLACE FUNCTION public.create_expense_category_v1(
  p_name TEXT,
  p_icon TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
  v_icon TEXT := NULLIF(btrim(COALESCE(p_icon, '')), '');
  v_id UUID;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;

  PERFORM public.require_store_permission(v_store, 'expenses.manage');

  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Nama kategori wajib diisi' USING ERRCODE = '23514';
  END IF;

  -- store_id diisi eksplisit: trigger trg_expense_category_store_id hanya
  -- ada di hosted (archive/legacy_sql), tidak ada di rantai migration.
  INSERT INTO public.expense_categories (name, icon, is_default, store_id)
  VALUES (v_name, v_icon, FALSE, v_store)
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'expense_category.created', 'expense_category', v_id,
    jsonb_build_object('name', v_name, 'icon', v_icon)
  );

  RETURN jsonb_build_object(
    'id', v_id,
    'name', v_name,
    'icon', v_icon,
    'is_default', FALSE,
    'store_id', v_store
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_expense_category_v1(p_category_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_row public.expense_categories%ROWTYPE;
BEGIN
  IF v_actor IS NULL OR v_store IS NULL THEN
    RAISE EXCEPTION 'Akses cabang ditolak' USING ERRCODE = '42501';
  END IF;
  IF p_category_id IS NULL THEN
    RAISE EXCEPTION 'ID kategori wajib diisi' USING ERRCODE = '23514';
  END IF;

  PERFORM public.require_store_permission(v_store, 'expenses.manage');

  SELECT * INTO v_row
  FROM public.expense_categories
  WHERE id = p_category_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kategori pengeluaran tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  DELETE FROM public.expense_categories WHERE id = p_category_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'expense_category.deleted', 'expense_category',
    p_category_id, jsonb_build_object('name', v_row.name)
  );

  RETURN jsonb_build_object('id', p_category_id, 'name', v_row.name);
END;
$$;

REVOKE ALL ON FUNCTION public.create_expense_category_v1(TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_expense_category_v1(UUID)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_expense_category_v1(TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_expense_category_v1(UUID)
  TO authenticated;

-- ── 3.3 Cabut jalur tulis langsung + nyalakan RLS ─────────────────────────
REVOKE INSERT, UPDATE, DELETE ON public.daily_expenses
  FROM authenticated, anon;
REVOKE INSERT, UPDATE, DELETE ON public.expense_categories
  FROM authenticated, anon;

ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;

-- Buang policy permisif warisan hosted supaya pembatasan di bawah berlaku.
DROP POLICY IF EXISTS "Users can view own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can create own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can update own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can delete own expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can view store expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can create store expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Users can delete store expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can view expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can create expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can update expenses" ON public.daily_expenses;
DROP POLICY IF EXISTS "Store can delete expenses" ON public.daily_expenses;

DROP POLICY IF EXISTS "Authenticated users can view categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can insert categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can update categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can delete categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Allow read access for all users" ON public.expense_categories;
DROP POLICY IF EXISTS "Store can view categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Store can create categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Store can update categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Store can delete categories" ON public.expense_categories;

DROP POLICY IF EXISTS "expenses select store or own" ON public.daily_expenses;
CREATE POLICY "expenses select store or own"
  ON public.daily_expenses FOR SELECT TO authenticated
  USING (
    store_id = public.current_store_id()
    AND (
      public.has_store_permission(store_id, 'expenses.manage')
      OR created_by = auth.uid()
    )
  );

DROP POLICY IF EXISTS "expenses insert by recorder" ON public.daily_expenses;
CREATE POLICY "expenses insert by recorder"
  ON public.daily_expenses FOR INSERT TO authenticated
  WITH CHECK (
    store_id = public.current_store_id()
    AND created_by = auth.uid()
    AND public.has_store_permission(store_id, 'expenses.record')
  );

DROP POLICY IF EXISTS "categories select store" ON public.expense_categories;
CREATE POLICY "categories select store"
  ON public.expense_categories FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

COMMENT ON TABLE public.daily_expenses IS
  'Pengeluaran harian. Tulis hanya lewat record_expense_v1/delete_expense_v1 (PK-04a).';
COMMENT ON TABLE public.expense_categories IS
  'Kategori pengeluaran. Mutasi hanya lewat create_expense_category_v1/delete_expense_category_v1 (PK-04a).';

-- ═══════════════════════════════════════════════════════════════════════════
-- 4. S-07: pos.discount di mesin checkout internal
-- ═══════════════════════════════════════════════════════════════════════════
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
    RAISE EXCEPTION 'Register dan shift harus diberikan bersama'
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
      AND cs.opened_by = p_actor_id
      AND r.is_active
    FOR UPDATE OF cs;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Shift dan register transaksi tidak cocok atau sudah ditutup'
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

REVOKE ALL ON FUNCTION public.create_transaction_with_items_internal(
  UUID, UUID, UUID, UUID, TEXT, INTEGER, TEXT, UUID, JSONB, INTEGER, BOOLEAN, TEXT
) FROM PUBLIC, anon, authenticated, service_role;

-- ═══════════════════════════════════════════════════════════════════════════
-- 5. S-07: store.tax + products.price.edit + attendance.report
-- ═══════════════════════════════════════════════════════════════════════════
CREATE OR REPLACE FUNCTION public.guard_store_tax_permission()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.tax_enabled IS NOT DISTINCT FROM OLD.tax_enabled
     AND NEW.tax_rate IS NOT DISTINCT FROM OLD.tax_rate THEN
    RETURN NEW;
  END IF;
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;
  IF current_setting('etoong.store_tax_rpc', TRUE) = 'on' THEN
    RETURN NEW;
  END IF;
  IF NOT public.has_store_permission(OLD.id, 'store.tax') THEN
    RAISE EXCEPTION 'Akses ditolak: izin store.tax diperlukan'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_store_tax_permission()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS guard_store_tax_permission ON public.stores;
CREATE TRIGGER guard_store_tax_permission
  BEFORE UPDATE ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.guard_store_tax_permission();

CREATE OR REPLACE FUNCTION public.log_store_settings_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_changed TEXT[] := ARRAY[]::TEXT[];
  v_old JSONB := '{}'::JSONB;
  v_new JSONB := '{}'::JSONB;
BEGIN
  IF NEW.name IS DISTINCT FROM OLD.name THEN
    v_changed := array_append(v_changed, 'name');
    v_old := v_old || jsonb_build_object('name', OLD.name);
    v_new := v_new || jsonb_build_object('name', NEW.name);
  END IF;
  IF NEW.address IS DISTINCT FROM OLD.address THEN
    v_changed := array_append(v_changed, 'address');
  END IF;
  IF NEW.phone IS DISTINCT FROM OLD.phone THEN
    v_changed := array_append(v_changed, 'phone');
  END IF;
  IF NEW.business_type IS DISTINCT FROM OLD.business_type THEN
    v_changed := array_append(v_changed, 'business_type');
  END IF;
  IF NEW.inventory_enabled IS DISTINCT FROM OLD.inventory_enabled THEN
    v_changed := array_append(v_changed, 'inventory_enabled');
    v_old := v_old || jsonb_build_object('inventory_enabled', OLD.inventory_enabled);
    v_new := v_new || jsonb_build_object('inventory_enabled', NEW.inventory_enabled);
  END IF;
  IF NEW.tax_enabled IS DISTINCT FROM OLD.tax_enabled THEN
    v_changed := array_append(v_changed, 'tax_enabled');
    v_old := v_old || jsonb_build_object('tax_enabled', OLD.tax_enabled);
    v_new := v_new || jsonb_build_object('tax_enabled', NEW.tax_enabled);
  END IF;
  IF NEW.tax_rate IS DISTINCT FROM OLD.tax_rate THEN
    v_changed := array_append(v_changed, 'tax_rate');
    v_old := v_old || jsonb_build_object('tax_rate', OLD.tax_rate);
    v_new := v_new || jsonb_build_object('tax_rate', NEW.tax_rate);
  END IF;

  IF array_length(v_changed, 1) IS NULL THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    NEW.id, auth.uid(), 'store.settings_updated', 'store', NEW.id,
    jsonb_build_object('changed', to_jsonb(v_changed), 'old', v_old, 'new', v_new)
  );

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.log_store_settings_change()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS log_store_settings_change ON public.stores;
CREATE TRIGGER log_store_settings_change
  AFTER UPDATE ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.log_store_settings_change();

CREATE OR REPLACE FUNCTION public.guard_product_price_permission()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.price IS NOT DISTINCT FROM OLD.price THEN
    RETURN NEW;
  END IF;
  IF auth.uid() IS NULL THEN
    RETURN NEW;
  END IF;
  IF current_setting('etoong.product_price_rpc', TRUE) = 'on' THEN
    RETURN NEW;
  END IF;
  IF NOT public.has_store_permission(OLD.store_id, 'products.price.edit') THEN
    RAISE EXCEPTION 'Akses ditolak: izin products.price.edit diperlukan'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_product_price_permission()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS guard_product_price_permission ON public.products;
CREATE TRIGGER guard_product_price_permission
  BEFORE UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.guard_product_price_permission();

CREATE OR REPLACE FUNCTION public.log_product_price_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    NEW.store_id, auth.uid(), 'product.price_changed', 'product', NEW.id,
    jsonb_build_object(
      'product_name', NEW.name,
      'old_price', OLD.price,
      'new_price', NEW.price
    )
  );
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.log_product_price_change()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS log_product_price_change ON public.products;
CREATE TRIGGER log_product_price_change
  AFTER UPDATE ON public.products
  FOR EACH ROW
  WHEN (NEW.price IS DISTINCT FROM OLD.price)
  EXECUTE FUNCTION public.log_product_price_change();

-- attendance.report: rekap lewat policy baca (tidak ada RPC rekap).
DROP POLICY IF EXISTS "PK03 attendance view" ON public.attendance_records;
CREATE POLICY "PK03 attendance view"
  ON public.attendance_records FOR SELECT TO authenticated
  USING (
    attendance_records.store_id = public.current_store_id()
    AND (
      public.has_store_permission(
        attendance_records.store_id, 'attendance.report'
      )
      OR (
        public.has_store_permission(
          attendance_records.store_id, 'attendance.view'
        )
        AND attendance_records.date =
          (now() AT TIME ZONE 'Asia/Jakarta')::DATE
      )
    )
  );

GRANT SELECT ON TABLE public.attendance_records TO authenticated;

COMMENT ON POLICY "PK03 attendance view" ON public.attendance_records IS
  'PK-04a: attendance.report melihat semua tanggal; attendance.view hanya hari ini (Jakarta).';

-- ═══════════════════════════════════════════════════════════════════════════
-- 6. D-08: seed staff.manage Manajer (setelah guard aktif)
-- ═══════════════════════════════════════════════════════════════════════════
INSERT INTO public.store_role_permissions (role, permission)
VALUES ('manager', 'staff.manage')
ON CONFLICT (role, permission) DO NOTHING;

-- ═══════════════════════════════════════════════════════════════════════════
-- 7. RPC karyawan -> staff.manage + audit (S-14)
-- ═══════════════════════════════════════════════════════════════════════════
CREATE OR REPLACE FUNCTION public.create_employee(
  p_name TEXT,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'Cabang tidak memiliki organisasi' USING ERRCODE = '23514';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama karyawan wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employees
    (name, pin_hash, pin_must_change, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(p_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    TRUE,
    v_store,
    v_org
  )
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'employee.created', 'employee', v_id,
    jsonb_build_object('name', btrim(p_name), 'organization_id', v_org)
  );

  SELECT jsonb_build_object(
    'id', e.id,
    'name', e.name,
    'is_active', e.is_active,
    'created_at', e.created_at,
    'store_id', e.store_id,
    'organization_id', e.organization_id
  ) INTO v_result
  FROM public.employees e
  WHERE e.id = v_id;

  RETURN v_result;
END;
$$;

DROP FUNCTION IF EXISTS public.set_employee_pin(UUID, TEXT);

CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf', 10)),
      pin_must_change = TRUE,
      pin_failed_count = 0,
      pin_locked_until = NULL
  WHERE e.id = p_employee_id
    AND e.organization_id = public.current_organization_id()
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'employee.pin_set', 'employee', p_employee_id,
    jsonb_build_object('must_change', TRUE)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.assign_employee_branch(
  p_employee_id UUID,
  p_store_id UUID,
  p_is_active BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_employee_org UUID;
  v_home UUID;
  v_store_org UUID;
  v_id UUID;
  v_active BOOLEAN := COALESCE(p_is_active, TRUE);
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  SELECT e.organization_id, e.store_id INTO v_employee_org, v_home
  FROM public.employees e
  WHERE e.id = p_employee_id;

  IF v_employee_org IS NULL THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_employee_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  IF v_store_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Cabang tujuan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;
  IF NOT v_active AND p_store_id = v_home THEN
    RAISE EXCEPTION 'Cabang utama karyawan tidak boleh dinonaktifkan'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, v_active)
  ON CONFLICT (employee_id, store_id) DO UPDATE
  SET is_active = EXCLUDED.is_active,
      updated_at = timezone('utc'::text, now())
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'employee.branch_assigned', 'employee',
    p_employee_id,
    jsonb_build_object(
      'store_id', p_store_id,
      'is_active', v_active,
      'assignment_id', v_id
    )
  );

  RETURN jsonb_build_object(
    'id', v_id,
    'employee_id', p_employee_id,
    'store_id', p_store_id,
    'is_active', v_active
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.assign_employee_branch(UUID, UUID, BOOLEAN)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_employee_branch(UUID, UUID, BOOLEAN)
  TO authenticated;

COMMENT ON FUNCTION public.reset_user_pin(UUID, TEXT) IS
  'D-13: tetap attendance.manage (bukan staff.manage) dengan batas peran target Manajer/Owner.';

-- ═══════════════════════════════════════════════════════════════════════════
-- 8. S-09: mutasi register -> store.settings
-- ═══════════════════════════════════════════════════════════════════════════
CREATE OR REPLACE FUNCTION public.create_register(
  p_code TEXT,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_id UUID;
  v_code TEXT := upper(NULLIF(btrim(COALESCE(p_code, '')), ''));
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'store.settings');
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION 'Kode dan nama register wajib diisi' USING ERRCODE = '23514';
  END IF;
  INSERT INTO public.registers (store_id, code, name, created_by)
  VALUES (v_store, v_code, v_name, auth.uid())
  RETURNING id INTO v_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'register.created', 'register', v_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );
  RETURN jsonb_build_object(
    'id', v_id, 'store_id', v_store, 'code', v_code,
    'name', v_name, 'is_active', TRUE
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_register(
  p_register_id UUID,
  p_code TEXT,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_code TEXT := upper(NULLIF(btrim(COALESCE(p_code, '')), ''));
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
  v_active BOOLEAN;
BEGIN
  PERFORM public.require_store_permission(v_store, 'store.settings');
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION 'Kode dan nama register wajib diisi' USING ERRCODE = '23514';
  END IF;
  UPDATE public.registers
  SET code = v_code, name = v_name, updated_at = NOW()
  WHERE id = p_register_id AND store_id = v_store
  RETURNING is_active INTO v_active;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'register.updated', 'register', p_register_id,
    jsonb_build_object('code', v_code, 'name', v_name)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'store_id', v_store, 'code', v_code,
    'name', v_name, 'is_active', v_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_register_active(
  p_register_id UUID,
  p_is_active BOOLEAN,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'store.settings');
  PERFORM 1 FROM public.registers
  WHERE id = p_register_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF v_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan penonaktifan register wajib diisi' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.cash_shifts
      WHERE register_id = p_register_id AND status = 'open'
    ) THEN
      RAISE EXCEPTION 'Register masih memiliki shift aktif' USING ERRCODE = '23514';
    END IF;
  END IF;
  UPDATE public.registers
  SET is_active = COALESCE(p_is_active, FALSE), updated_at = NOW()
  WHERE id = p_register_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(),
    CASE WHEN COALESCE(p_is_active, FALSE)
      THEN 'register.activated' ELSE 'register.deactivated' END,
    'register', p_register_id,
    jsonb_build_object('reason', v_reason)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_register(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_register(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_register_active(UUID, BOOLEAN, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_register(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_register(UUID, TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_register_active(UUID, BOOLEAN, TEXT)
  TO authenticated;

-- ═══════════════════════════════════════════════════════════════════════════
-- 9. T8: void_transaction_v2 + stub 0A000 untuk kontrak lama
-- ═══════════════════════════════════════════════════════════════════════════
CREATE OR REPLACE FUNCTION public.void_transaction_v2(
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

  -- Periksa transaksi LEBIH DULU: bukti PIN tidak boleh terpakai bila fungsi
  -- tidak akan mengubah apa pun (tidak ada, beda toko, sudah dibatalkan).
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

  -- Konsumsi bukti PIN tepat sebelum aksi yang mengubah data.
  PERFORM public.private_consume_pin_proof(v_uid, 'void_transaction');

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
            'original_shift_id', v_row.shift_id,
            'pin_purpose', 'void_transaction'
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

REVOKE ALL ON FUNCTION public.void_transaction_v2(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.void_transaction_v2(UUID, TEXT) TO authenticated;

-- Kontrak lama: stub yang dapat ditindaklanjuti (pola close_cash_shift_v2).
CREATE OR REPLACE FUNCTION public.void_transaction(
  p_transaction_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  RAISE EXCEPTION
    'Upgrade aplikasi: pembatalan transaksi memakai void_transaction_v2 dan PIN'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.void_transaction(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.void_transaction(UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.void_transaction_v2(UUID, TEXT) IS
  'PK-04a T8: void transaksi + bukti PIN void_transaction (sekali pakai, TTL 60 detik).';
COMMENT ON FUNCTION public.void_transaction(UUID, TEXT) IS
  'Kontrak lama; selalu 0A000. Gunakan void_transaction_v2.';

-- ═══════════════════════════════════════════════════════════════════════════
-- 10. S-14 / S-08 / D-09: audit aksi yang belum tercatat
-- ═══════════════════════════════════════════════════════════════════════════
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

    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      v_store, auth.uid(), 'supplier.created', 'supplier', v_id,
      jsonb_build_object('name', v_name)
    );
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

    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      v_store, auth.uid(), 'supplier.updated', 'supplier', v_id,
      jsonb_build_object('name', v_name)
    );
  END IF;

  RETURN jsonb_build_object('id', v_id, 'name', v_name);
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_supplier(UUID, TEXT, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_supplier(UUID, TEXT, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.update_organization_profile(
  p_organization_id UUID,
  p_name TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_name TEXT := NULLIF(btrim(COALESCE(p_name, '')), '');
  v_actor_role TEXT;
  v_store UUID := public.current_store_id();
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_actor_role := public.organization_role_of(p_organization_id, v_actor);
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF v_name IS NULL THEN
    RAISE EXCEPTION 'Nama organisasi wajib diisi' USING ERRCODE = '22023';
  END IF;

  UPDATE public.organizations
  SET name = v_name,
      updated_at = timezone('utc'::text, now())
  WHERE id = p_organization_id;

  IF v_store IS NOT NULL THEN
    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      v_store, v_actor, 'organization.profile_updated', 'organization',
      p_organization_id,
      jsonb_build_object('actor_role', v_actor_role, 'name', v_name)
    );
  END IF;

  RETURN jsonb_build_object('id', p_organization_id, 'name', v_name);
END;
$$;

CREATE OR REPLACE FUNCTION public.update_branch_profile(
  p_store_id UUID,
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_actor_role TEXT;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = p_store_id;

  v_actor_role := public.organization_role_of(v_organization, v_actor);
  IF v_organization IS NULL
     OR COALESCE(v_actor_role, '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF p_business_type NOT IN (
    'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      business_type = p_business_type,
      inventory_enabled = COALESCE(p_inventory_enabled, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id
  RETURNING * INTO v_branch;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    p_store_id, v_actor, 'branch.profile_updated', 'store', p_store_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'name', v_branch.name,
      'is_active', v_branch.is_active
    )
  );

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'address', v_branch.address,
    'phone', v_branch.phone,
    'business_type', v_branch.business_type,
    'inventory_enabled', v_branch.inventory_enabled,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_branch_active(
  p_store_id UUID,
  p_is_active BOOLEAN
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_name TEXT;
  v_actor_role TEXT;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id, s.name INTO v_organization, v_name
  FROM public.stores s
  WHERE s.id = p_store_id
  FOR UPDATE;

  v_actor_role := public.organization_role_of(v_organization, v_actor);
  IF v_organization IS NULL
     OR COALESCE(v_actor_role, '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF p_store_id = public.current_store_id() THEN
      RAISE EXCEPTION 'Branch aktif saat ini tidak dapat dinonaktifkan'
        USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.id <> p_store_id
        AND s.is_active
    ) THEN
      RAISE EXCEPTION 'Organisasi harus memiliki minimal satu branch aktif'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  UPDATE public.stores
  SET is_active = COALESCE(p_is_active, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id;

  IF NOT COALESCE(p_is_active, FALSE) THEN
    UPDATE public.profiles p
    SET store_id = (
      SELECT s.id
      FROM public.stores s
      WHERE s.organization_id = v_organization
        AND s.is_active
        AND public.private_can_access_store(s.id, p.id)
      ORDER BY s.created_at, s.id
      LIMIT 1
    )
    WHERE p.store_id = p_store_id;
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    p_store_id, v_actor,
    CASE WHEN COALESCE(p_is_active, FALSE)
      THEN 'branch.activated' ELSE 'branch.deactivated' END,
    'store', p_store_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'name', v_name,
      'is_active', COALESCE(p_is_active, FALSE)
    )
  );

  RETURN jsonb_build_object(
    'id', p_store_id,
    'name', v_name,
    'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.update_organization_profile(UUID, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_branch_active(UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_organization_profile(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_branch_active(UUID, BOOLEAN)
  TO authenticated;

-- ═══════════════════════════════════════════════════════════════════════════
-- 11. Postflight
-- ═══════════════════════════════════════════════════════════════════════════
DO $$
DECLARE
  v_rows INTEGER;
  v_def TEXT;
  v_qual TEXT;
BEGIN
  SELECT count(*) INTO v_rows FROM public.store_role_permissions;
  IF v_rows <> 76 THEN
    RAISE EXCEPTION
      'Postflight gagal: store_role_permissions berisi % baris (diharapkan 76)',
      v_rows;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.store_role_permissions
    WHERE role = 'manager' AND permission = 'staff.manage'
  ) THEN
    RAISE EXCEPTION 'Postflight gagal: manager tidak memegang staff.manage';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.store_role_permissions
    WHERE role = 'cashier' AND permission = 'expenses.manage'
  ) THEN
    RAISE EXCEPTION 'Postflight gagal: cashier memegang expenses.manage';
  END IF;

  IF to_regprocedure('public.delete_expense_v1(uuid)') IS NULL
     OR to_regprocedure('public.create_expense_category_v1(text,text)') IS NULL
     OR to_regprocedure('public.delete_expense_category_v1(uuid)') IS NULL
     OR to_regprocedure('public.void_transaction_v2(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Postflight gagal: RPC baru PK-04a tidak lengkap';
  END IF;

  SELECT prosrc INTO v_def FROM pg_proc
  WHERE oid = 'public.void_transaction(uuid,text)'::regprocedure;
  IF v_def NOT LIKE '%0A000%' THEN
    RAISE EXCEPTION 'Postflight gagal: void_transaction lama bukan stub 0A000';
  END IF;

  SELECT qual INTO v_qual FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'attendance_records'
    AND policyname = 'PK03 attendance view';
  IF v_qual IS NULL OR v_qual NOT LIKE '%attendance.report%' THEN
    RAISE EXCEPTION 'Postflight gagal: policy attendance tidak memakai attendance.report';
  END IF;
END;
$$;

-- ================= migrations/20261119000000_phase2_15_employee_accounts.sql =================

-- PK-06b Fase A: Karyawan Tanpa Email â€” Employee Accounts
-- Menutup: P-05, P-06, S-05, S-13, D-05
-- Bergantung pada: phase2_12_pin_server_side, phase2_14_role_enforcement
--
-- Satu file, idempoten: seluruh DDL memakai CREATE OR REPLACE / ADD COLUMN IF NOT EXISTS /
-- ON CONFLICT DO NOTHING. Preflight menolak jika prasyarat tidak terpenuhi.

-- 1. Preflight
DO $$
BEGIN
  IF to_regprocedure('public.private_has_store_permission(uuid,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_has_store_permission tidak ada (prasyarat phase2_07)';
  END IF;

  IF to_regprocedure('public.private_store_role_of(uuid,uuid)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_store_role_of tidak ada (prasyarat phase2_07)';
  END IF;

  IF to_regprocedure('public.private_check_pin(text,uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_check_pin tidak ada (prasyarat phase2_12)';
  END IF;

  IF to_regprocedure('public.private_consume_pin_proof(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: private_consume_pin_proof tidak ada (prasyarat phase2_12)';
  END IF;

  IF to_regprocedure('public.employee_clock_in(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'Preflight gagal: employee_clock_in tidak ada (prasyarat phase2_12)';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'employees'
      AND column_name = 'pin_hash'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: employees.pin_hash tidak ada (prasyarat phase5_employees)';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'user_pins'
      AND column_name = 'must_change'
  ) THEN
    RAISE EXCEPTION 'Preflight gagal: user_pins.must_change tidak ada (prasyarat phase2_12)';
  END IF;
END;
$$;

-- 2. Kolom baru pada employees

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS user_id UUID
    UNIQUE
    REFERENCES auth.users(id) ON DELETE SET NULL;

-- Karyawan yang sudah ditautkan ke akun tidak lagi memakai employees.pin_hash
ALTER TABLE public.employees
  ALTER COLUMN pin_hash DROP NOT NULL;

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS deactivated_branch_snapshot JSONB;

-- 3. S-05: Keamanan email profiles
-- Phase0 memberi: GRANT UPDATE (full_name, email) ON public.profiles TO authenticated.
-- S-05 mencabut akses UPDATE kolom email: authenticated hanya boleh UPDATE full_name.
REVOKE UPDATE (email) ON public.profiles FROM authenticated;

-- Indeks unik partial lower(email): mencegah duplikat case-insensitive.
CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_email_unique
  ON public.profiles (lower(btrim(email)))
  WHERE email IS NOT NULL AND email <> '';

-- 4. handle_new_user: AND bukan OR
-- Akun internal harus memenuhi DUA syarat (AND):
--   - raw_user_meta_data->>'etoong_internal' = 'true' (penanda meta)
--   - email berakhiran @etoong.internal (domain dikontrol server)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
BEGIN
  -- Selalu buat profil (upsert).
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    COALESCE(NEW.email, '')
  )
  ON CONFLICT (id) DO UPDATE
    SET full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
        email     = COALESCE(EXCLUDED.email, profiles.email);

  -- Akun internal: lewati bootstrap toko.
  -- WAJIB keduanya terpenuhi (AND): penanda meta DAN domain @etoong.internal.
  IF lower(COALESCE(NEW.raw_user_meta_data->>'etoong_internal', 'false')) = 'true'
     AND lower(COALESCE(NEW.email, '')) LIKE '%@etoong.internal'
  THEN
    RETURN NEW;
  END IF;

  -- Bootstrap toko untuk akun biasa (tidak berubah).
  INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
  VALUES (NEW.id, 'Toko baru', NEW.id, FALSE, 'needs_business_type')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id AND store_id IS NULL;

  RETURN NEW;
END;
$$;

-- 5. upsert_store_member: pesan error seragam (S-13 Opsi B)
-- Fungsi tetap aktif untuk akun email yang sudah ada. Pensiun di PK-06c.
CREATE OR REPLACE FUNCTION public.upsert_store_member(
  p_email TEXT,
  p_role TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_email TEXT := NULLIF(btrim(lower(COALESCE(p_email, ''))), '');
  v_role TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_user UUID;
  v_existing TEXT;
  v_actor_role TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  IF v_email IS NULL THEN
    RAISE EXCEPTION 'Email anggota wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF v_role IS NULL OR v_role NOT IN (
    'manager', 'cashier', 'warehouse', 'staff'
  ) THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '22023';
  END IF;

  SELECT p.id INTO v_user
  FROM public.profiles p
  WHERE lower(btrim(p.email)) = v_email
  LIMIT 1;

  IF v_user IS NULL THEN
    -- S-13: pesan seragam (tidak membocorkan apakah email ada atau tidak)
    RAISE EXCEPTION 'Penambahan anggota gagal. Periksa kembali informasi yang diberikan.'
      USING ERRCODE = 'P0002';
  END IF;
  IF v_user = auth.uid() THEN
    RAISE EXCEPTION 'Tidak dapat mengubah peran akun sendiri'
      USING ERRCODE = '42501';
  END IF;

  SELECT sm.role INTO v_existing
  FROM public.store_members sm
  WHERE sm.store_id = v_store AND sm.user_id = v_user
  FOR UPDATE;

  v_actor_role := public.private_store_role_of(v_store, auth.uid());
  IF v_actor_role = 'manager'
     AND (v_existing IN ('manager', 'owner') OR v_role IN ('manager', 'owner')) THEN
    RAISE EXCEPTION 'Manajer tidak berwenang mengelola peran Manajer atau Pemilik'
      USING ERRCODE = '42501';
  END IF;

  IF v_existing = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik branch tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1
    FROM public.store_members sm
    WHERE sm.user_id = v_user
      AND sm.store_id <> v_store
      AND sm.role = 'cashier'
      AND sm.is_active
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.store_members (
    store_id, user_id, role, is_active, invited_by
  )
  VALUES (v_store, v_user, v_role, TRUE, auth.uid())
  ON CONFLICT (store_id, user_id) DO UPDATE
  SET role = EXCLUDED.role,
      is_active = TRUE,
      invited_by = auth.uid(),
      updated_at = timezone('utc'::text, now());

  UPDATE public.profiles p
  SET store_id = v_store
  WHERE p.id = v_user
    AND (
      p.store_id IS NULL
      OR EXISTS (
        SELECT 1
        FROM public.stores current_branch
        WHERE current_branch.id = p.store_id
          AND current_branch.onboarding_state <> 'ready'
      )
    );

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_id, detail
  )
  VALUES (
    v_store, auth.uid(), 'member.role_set', v_user,
    jsonb_build_object(
      'role', v_role,
      'actor_role', v_actor_role,
      'previous_role', v_existing
    )
  );

  RETURN jsonb_build_object(
    'user_id', v_user,
    'role', v_role,
    'store_id', v_store
  );
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_store_member(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_store_member(TEXT, TEXT) TO authenticated;

-- 6. employee_clock_in/out: routing PIN via user_id (Â§9.1)
-- Routing:
--   - user_id IS NULL: karyawan lama â†’ private_check_pin('employee', employees.id, pin)
--   - user_id IS NOT NULL: karyawan ditautkan â†’ private_check_pin('account', user_id, pin)
-- must_change_pin = user_pins.must_change OR employees.pin_must_change

CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
  v_user_id UUID;
  v_pin_must_change BOOLEAN;
  v_account_must_change BOOLEAN;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  SELECT e.user_id, e.user_id IS NULL AND e.pin_must_change
  INTO v_user_id, v_pin_must_change
  FROM public.employees e
  WHERE e.id = p_employee_id
    AND e.is_active
    AND e.organization_id = v_org
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    v_check := public.private_check_pin('account', v_user_id, p_pin);
  ELSE
    v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  END IF;

  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  IF v_user_id IS NOT NULL THEN
    SELECT up.must_change INTO v_account_must_change
    FROM public.user_pins up
    WHERE up.user_id = v_user_id;
  ELSE
    v_account_must_change := FALSE;
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing
      || jsonb_build_object(
           'ok', TRUE,
           'must_change_pin', COALESCE(v_account_must_change, FALSE) OR COALESCE(v_pin_must_change, FALSE)
         );
  END IF;

  INSERT INTO public.attendance_records
    (employee_id, store_id, organization_id, clock_in, date, status)
  VALUES (p_employee_id, v_store, v_org, now(), v_today, 'Hadir')
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result
    || jsonb_build_object(
         'ok', TRUE,
         'must_change_pin', COALESCE(v_account_must_change, FALSE) OR COALESCE(v_pin_must_change, FALSE)
       );
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_result JSONB;
  v_user_id UUID;
  v_pin_must_change BOOLEAN;
  v_account_must_change BOOLEAN;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  SELECT e.user_id, e.user_id IS NULL AND e.pin_must_change
  INTO v_user_id, v_pin_must_change
  FROM public.employees e
  WHERE e.id = p_employee_id
    AND e.is_active
    AND e.organization_id = v_org
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    v_check := public.private_check_pin('account', v_user_id, p_pin);
  ELSE
    v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  END IF;

  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.attendance_records ar
  SET clock_out = now()
  WHERE ar.employee_id = p_employee_id
    AND ar.store_id = v_store
    AND ar.clock_out IS NULL
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Belum absen masuk, bukan cabang ini, atau sudah clock out'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    SELECT up.must_change INTO v_account_must_change
    FROM public.user_pins up
    WHERE up.user_id = v_user_id;
  ELSE
    v_account_must_change := FALSE;
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  RETURN v_result
    || jsonb_build_object(
         'ok', TRUE,
         'must_change_pin', COALESCE(v_account_must_change, FALSE) OR COALESCE(v_pin_must_change, FALSE)
       );
END;
$$;

REVOKE ALL ON FUNCTION public.employee_clock_in(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID, TEXT) TO authenticated;

-- 7. RPC khusus service_role
-- Semua fungsi di bagian ini: REVOKE dari PUBLIC/anon/authenticated,
-- GRANT hanya ke service_role. auth.uid() selalu NULL saat service role
-- memanggil, sehingga izin diperiksa via private_has_store_permission(p_actor).

-- â”€â”€â”€ 7.0 guard bersama izin staf + batas D-08 â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Mengembalikan peran actor. Dipakai create/deactivate/activate/link/ubah akses
-- supaya pesan galat dan batas peran tidak berbeda antar jalur.
CREATE OR REPLACE FUNCTION public.private_employee_admin_guard(
  p_store_id    UUID,
  p_actor       UUID,
  p_target_role TEXT DEFAULT NULL,
  p_new_role    TEXT DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor_role TEXT;
BEGIN
  IF NOT public.private_has_store_permission(p_store_id, 'staff.manage', p_actor) THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage'
      USING ERRCODE = '42501';
  END IF;

  v_actor_role := public.private_store_role_of(p_store_id, p_actor);

  IF v_actor_role = 'manager'
     AND (p_target_role IN ('manager', 'owner') OR p_new_role IN ('manager', 'owner')) THEN
    RAISE EXCEPTION 'Manajer tidak berwenang mengelola akun Manajer atau Pemilik'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_actor_role;
END;
$$;

REVOKE ALL ON FUNCTION public.private_employee_admin_guard(UUID, UUID, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.authorize_employee_creation(
  p_actor UUID, p_store_id UUID, p_role TEXT
)
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  PERFORM public.private_employee_admin_guard(
    p_store_id, p_actor, NULL, lower(btrim(p_role))
  );
END;
$$;

REVOKE ALL ON FUNCTION public.authorize_employee_creation(UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.authorize_employee_creation(UUID, UUID, TEXT)
  TO service_role;

-- â”€â”€â”€ 7a. check_employee_exists â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Helper idempotensi untuk EF: cek apakah employees.user_id sudah terisi.
CREATE OR REPLACE FUNCTION public.check_employee_exists(
  p_employee_id UUID
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.employees
    WHERE id = p_employee_id AND user_id IS NOT NULL
  );
$$;

REVOKE ALL ON FUNCTION public.check_employee_exists(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_employee_exists(UUID) TO service_role;

-- â”€â”€â”€ 7b. find_internal_user_by_email â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Helper idempotensi: cari auth user orphan berdasarkan email sintetis.
-- Verifikasi penanda internal (app_metadata->>'etoong_internal' = 'true').
CREATE OR REPLACE FUNCTION public.find_internal_user_by_email(
  p_email TEXT
)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT jsonb_build_object(
    'user_id', u.id,
    'is_internal', (u.raw_app_meta_data->>'etoong_internal')::text = 'true'
  )
  FROM auth.users u
  WHERE lower(btrim(u.email)) = lower(btrim(p_email))
    AND (u.raw_app_meta_data->>'etoong_internal')::text = 'true'
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.find_internal_user_by_email(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.find_internal_user_by_email(TEXT) TO service_role;

-- â”€â”€â”€ 7c. create_employee_account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Dipanggil oleh EF create-employee setelah admin.createUser berhasil.
-- Satu transaksi: validasi â†’ konsumsi bukti PIN â†’ data.
CREATE OR REPLACE FUNCTION public.create_employee_account(
  p_actor          UUID,     -- auth.uid() pemanggil dari EF
  p_store_id       UUID,
  p_name           TEXT,
  p_role           TEXT,
  p_employee_id    UUID,     -- kunci idempotensi; digenerate EF sebelum createUser
  p_auth_user_id   UUID,     -- user_id dari admin.createUser
  p_initial_pin_hash TEXT    -- bcrypt hash PIN awal
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name         TEXT := btrim(COALESCE(p_name, ''));
  v_role         TEXT := btrim(lower(COALESCE(p_role, '')));
  v_org          UUID;
  v_existing_uid UUID;
  v_actor_role   TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor, NULL, v_role);

  IF char_length(v_name) = 0 THEN
    RAISE EXCEPTION 'Nama karyawan tidak boleh kosong'
      USING ERRCODE = '23514';
  END IF;
  IF char_length(v_name) > 100 THEN
    RAISE EXCEPTION 'Nama karyawan maksimal 100 karakter'
      USING ERRCODE = '23514';
  END IF;

  IF v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '23514';
  END IF;

  -- Idempotensi: cek apakah employee_id sudah ada
  SELECT e.user_id INTO v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF FOUND AND v_existing_uid = p_auth_user_id THEN
    -- Replay sukses: kembalikan data yang ada tanpa mengonsumsi bukti PIN
    RETURN jsonb_build_object(
      'employee_id', p_employee_id,
      'name', v_name,
      'role', v_role,
      'store_id', p_store_id,
      'must_change_pin', true,
      'idempotent', true
    );
  END IF;

  -- Guard Kasir satu cabang (D-08)
  IF v_role = 'cashier' AND EXISTS (
    SELECT 1 FROM public.store_members sm
    WHERE sm.user_id = p_auth_user_id
      AND sm.role = 'cashier'
      AND sm.is_active
      AND sm.store_id <> p_store_id
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  -- Konsumsi bukti reset_pin SETELAH semua validasi yang bisa menolak,
  -- SEBELUM perubahan data, dalam transaksi yang sama.
  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  -- Update profil (handle_new_user sudah INSERT saat createUser)
  UPDATE public.profiles
  SET full_name = v_name,
      store_id  = p_store_id
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (p_store_id, p_auth_user_id, v_role, TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role       = EXCLUDED.role,
        is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  INSERT INTO public.employees (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, TRUE, NULL)
  ON CONFLICT (id) DO UPDATE
    SET user_id       = p_auth_user_id,
        name          = v_name,
        pin_must_change = TRUE,
        pin_hash      = NULL;

  -- PIN awal dengan must_change=true
  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (p_auth_user_id, p_initial_pin_hash, TRUE)
  ON CONFLICT (user_id) DO NOTHING;

  -- Branch assignment awal (cabang utama)
  INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, TRUE)
  ON CONFLICT (employee_id, store_id) DO UPDATE
    SET is_active = TRUE;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.created', p_employee_id,
    jsonb_build_object(
      'name', v_name,
      'role', v_role,
      'actor_role', v_actor_role
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'role', v_role,
    'store_id', p_store_id,
    'must_change_pin', true
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee_account(UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT)
  TO service_role;

-- â”€â”€â”€ 7d. deactivate_employee_account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
CREATE OR REPLACE FUNCTION public.deactivate_employee_account(
  p_actor       UUID,
  p_employee_id UUID,
  p_store_id    UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_target_uid   UUID;
  v_target_role  TEXT;
  v_actor_role   TEXT;
  v_snapshot     JSONB;
BEGIN
  -- Ambil user_id target dulu (diperlukan untuk cek diri sendiri)
  SELECT e.user_id INTO v_target_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  -- Cek diri sendiri SEBELUM cek izin (agar pesan lebih spesifik)
  IF v_target_uid IS NOT NULL AND v_target_uid = p_actor THEN
    RAISE EXCEPTION 'Tidak dapat menonaktifkan akun diri sendiri'
      USING ERRCODE = '42501';
  END IF;

  IF v_target_uid IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_target_uid
    FOR UPDATE;
  END IF;

  v_actor_role := public.private_employee_admin_guard(
    p_store_id, p_actor, v_target_role
  );

  -- Owner tidak bisa dinonaktifkan
  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Peran pemilik tidak dapat dinonaktifkan'
      USING ERRCODE = '42501';
  END IF;

  -- Ambil snapshot branch aktif sebelum nonaktif
  SELECT jsonb_agg(
    jsonb_build_object('store_id', eba.store_id, 'is_active', eba.is_active)
  ) INTO v_snapshot
  FROM public.employee_branch_assignments eba
  WHERE eba.employee_id = p_employee_id
    AND eba.is_active;

  UPDATE public.employees
  SET is_active = FALSE,
      deactivated_branch_snapshot = COALESCE(v_snapshot, '[]'::jsonb)
  WHERE id = p_employee_id;

  IF v_target_uid IS NOT NULL THEN
    UPDATE public.store_members
    SET is_active = FALSE,
        updated_at = now()
    WHERE user_id = v_target_uid
      AND store_id = p_store_id;
  END IF;

  UPDATE public.employee_branch_assignments
  SET is_active = FALSE
  WHERE employee_id = p_employee_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.deactivated', p_employee_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'target_role', v_target_role,
      'snapshot', v_snapshot
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'is_active', FALSE,
    'user_id', v_target_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.deactivate_employee_account(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_employee_account(UUID, UUID, UUID)
  TO service_role;

-- â”€â”€â”€ 7e. activate_employee_account â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
CREATE OR REPLACE FUNCTION public.activate_employee_account(
  p_actor       UUID,
  p_employee_id UUID,
  p_store_id    UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_target_uid   UUID;
  v_target_role  TEXT;
  v_actor_role   TEXT;
  v_snapshot     JSONB;
  v_entry        JSONB;
  v_entry_store  UUID;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor);

  -- Ambil data target
  SELECT e.user_id, e.deactivated_branch_snapshot
  INTO v_target_uid, v_snapshot
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  -- Ambil role target dari store_members
  IF v_target_uid IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_target_uid
    FOR UPDATE;
  END IF;

  v_actor_role := public.private_employee_admin_guard(
    p_store_id, p_actor, v_target_role
  );

  UPDATE public.employees
  SET is_active = TRUE
  WHERE id = p_employee_id;

  IF v_target_uid IS NOT NULL THEN
    UPDATE public.store_members
    SET is_active = TRUE,
        updated_at = now()
    WHERE user_id = v_target_uid
      AND store_id = p_store_id;
  END IF;

  -- Pulihkan branch assignments dari snapshot
  -- Hanya yang ada di snapshot; cek aturan Kasir satu cabang
  IF v_snapshot IS NOT NULL AND jsonb_array_length(v_snapshot) > 0 THEN
    FOR v_entry IN SELECT jsonb_array_elements(v_snapshot) LOOP
      v_entry_store := (v_entry->>'store_id')::UUID;

      -- Aturan Kasir satu cabang: skip jika sudah aktif di cabang lain
      IF v_target_role = 'cashier' AND EXISTS (
        SELECT 1 FROM public.store_members sm2
        WHERE sm2.user_id = v_target_uid
          AND sm2.role = 'cashier'
          AND sm2.is_active
          AND sm2.store_id <> v_entry_store
      ) THEN
        CONTINUE;
      END IF;

      UPDATE public.employee_branch_assignments
      SET is_active = TRUE
      WHERE employee_id = p_employee_id
        AND store_id = v_entry_store;
    END LOOP;
  END IF;

  UPDATE public.employees
  SET deactivated_branch_snapshot = NULL
  WHERE id = p_employee_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.activated', p_employee_id,
    jsonb_build_object('actor_role', v_actor_role)
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'is_active', TRUE,
    'user_id', v_target_uid
  );
END;
$$;

REVOKE ALL ON FUNCTION public.activate_employee_account(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.activate_employee_account(UUID, UUID, UUID)
  TO service_role;

-- â”€â”€â”€ 7f. link_employee_account (migrate-employee) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Tautkan karyawan lama ke akun Auth baru.
-- Konsumsi bukti reset_pin, NULL-kan pin_hash lama, insert user_pins.
-- Izin diperiksa SEBELUM baris employees dibaca atau status tautan dikembalikan.
DROP FUNCTION IF EXISTS public.link_employee_account(UUID, UUID, UUID, TEXT);

CREATE OR REPLACE FUNCTION public.link_employee_account(
  p_actor        UUID,
  p_employee_id  UUID,
  p_auth_user_id UUID,
  p_pin_hash     TEXT,   -- bcrypt hash PIN baru dari aktor
  p_store_id     UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_emp_name   TEXT;
  v_store_id   UUID;
  v_org        UUID;
  v_existing_uid UUID;
  v_actor_role TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.name, e.store_id, e.organization_id, e.user_id
  INTO v_emp_name, v_store_id, v_org, v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND OR v_store_id IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_existing_uid IS NOT NULL THEN
    PERFORM public.private_employee_admin_guard(
      p_store_id, p_actor, COALESCE(
        public.private_store_role_of(p_store_id, v_existing_uid),
        (SELECT sm.role FROM public.store_members sm
         WHERE sm.store_id = p_store_id AND sm.user_id = v_existing_uid)
      )
    );
    RETURN jsonb_build_object('already_linked', TRUE, 'employee_id', p_employee_id);
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  UPDATE public.profiles
  SET full_name = v_emp_name
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (v_store_id, p_auth_user_id, 'staff', TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  -- Tautkan user_id, NULL-kan pin_hash lama
  UPDATE public.employees
  SET user_id       = p_auth_user_id,
      pin_hash      = NULL,
      pin_must_change = FALSE
  WHERE id = p_employee_id;

  -- PIN baru dengan must_change=true
  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (p_auth_user_id, p_pin_hash, TRUE)
  ON CONFLICT (user_id) DO UPDATE
    SET pin_hash    = EXCLUDED.pin_hash,
        must_change = TRUE,
        updated_at  = now();

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    v_store_id, p_actor, 'employee.linked', p_employee_id,
    jsonb_build_object('actor_role', v_actor_role, 'auth_user_id', p_auth_user_id)
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'linked', TRUE,
    'must_change_pin', TRUE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.link_employee_account(UUID, UUID, UUID, TEXT, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_employee_account(UUID, UUID, UUID, TEXT, UUID)
  TO service_role;

-- â”€â”€â”€ 7g. employee_link_state â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Satu RPC untuk migrate-employee: izin diperiksa dulu, baru membaca karyawan.
CREATE OR REPLACE FUNCTION public.employee_link_state(
  p_actor       UUID,
  p_store_id    UUID,
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name    TEXT;
  v_store   UUID;
  v_user_id UUID;
BEGIN
  PERFORM public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.name, e.store_id, e.user_id
  INTO v_name, v_store, v_user_id
  FROM public.employees e
  WHERE e.id = p_employee_id;

  IF NOT FOUND OR v_store IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_user_id IS NOT NULL THEN
    PERFORM public.private_employee_admin_guard(
      p_store_id, p_actor, COALESCE(
        public.private_store_role_of(p_store_id, v_user_id),
        (SELECT sm.role FROM public.store_members sm
         WHERE sm.store_id = p_store_id AND sm.user_id = v_user_id)
      )
    );
  END IF;

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'already_linked', v_user_id IS NOT NULL
  );
END;
$$;

REVOKE ALL ON FUNCTION public.employee_link_state(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_link_state(UUID, UUID, UUID)
  TO service_role;

-- â”€â”€â”€ 7h. update_employee_access â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- RPC authenticated: ubah peran + cabang aktif akun internal dalam satu
-- transaksi. Cabang memakai assign_employee_branch; peran ditulis langsung
-- karena assign_employee_branch tidak menyentuh store_members.
CREATE OR REPLACE FUNCTION public.update_employee_access(
  p_employee_id UUID,
  p_store_id    UUID,
  p_role        TEXT,
  p_branch_ids  UUID[] DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor        UUID := auth.uid();
  v_actor_role   TEXT;
  v_target_uid   UUID;
  v_target_role  TEXT;
  v_home_store   UUID;
  v_org          UUID;
  v_new_role     TEXT := NULLIF(btrim(lower(COALESCE(p_role, ''))), '');
  v_active       UUID[];
  v_branch       UUID;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, v_actor);

  SELECT e.user_id, e.store_id, e.organization_id
  INTO v_target_uid, v_home_store, v_org
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND OR v_home_store IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_target_uid IS NOT NULL AND v_target_uid = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat mengelola akun diri sendiri'
      USING ERRCODE = '42501';
  END IF;

  IF v_target_uid IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_target_uid
    FOR UPDATE;
  END IF;

  IF v_target_role = 'owner' OR EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = v_home_store AND s.owner_id = v_target_uid
  ) THEN
    RAISE EXCEPTION 'Peran pemilik tidak dapat diubah'
      USING ERRCODE = '42501';
  END IF;

  IF v_target_uid IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_target_uid
      AND lower(btrim(u.email)) LIKE '%@etoong.internal'
      AND u.raw_app_meta_data->>'etoong_internal' = 'true'
  ) THEN
    RAISE EXCEPTION 'Akses hanya dapat diubah untuk karyawan internal'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_employee_admin_guard(
    p_store_id, v_actor, v_target_role, v_new_role
  );

  IF v_new_role IS NOT NULL AND v_new_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', v_new_role
      USING ERRCODE = '23514';
  END IF;

  SELECT array_agg(branch_id ORDER BY branch_id) INTO v_active
  FROM (
    SELECT v_home_store AS branch_id
    UNION
    SELECT b FROM unnest(p_branch_ids) AS branches(b) WHERE b IS NOT NULL
    UNION
    SELECT eba.store_id
    FROM public.employee_branch_assignments eba
    WHERE p_branch_ids IS NULL AND eba.employee_id = p_employee_id AND eba.is_active
  ) AS active_branches;

  IF p_branch_ids IS NOT NULL THEN
    IF EXISTS (
      SELECT 1 FROM unnest(v_active) AS b
      WHERE NOT EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = b AND s.organization_id = v_org
      )
    ) THEN
      RAISE EXCEPTION 'Cabang tujuan bukan milik organisasi ini'
        USING ERRCODE = '42501';
    END IF;

    IF EXISTS (
      SELECT 1 FROM unnest(v_active) AS branches(b)
      WHERE NOT public.private_has_store_permission(b, 'staff.manage', v_actor)
    ) THEN
      RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage di cabang tujuan'
        USING ERRCODE = '42501';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = p_employee_id
        AND eba.is_active
        AND eba.store_id <> v_home_store
        AND NOT (eba.store_id = ANY(v_active))
        AND NOT public.private_has_store_permission(eba.store_id, 'staff.manage', v_actor)
    ) THEN
      RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage di cabang yang dicabut'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF COALESCE(v_new_role, v_target_role) = 'cashier' AND (
    SELECT count(*)
    FROM (
      SELECT unnest(v_active) AS store_id
      UNION
      SELECT sm.store_id
      FROM public.store_members sm
      WHERE sm.user_id = v_target_uid AND sm.role = 'cashier' AND sm.is_active
    ) AS cashier_branches
  ) > 1 THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  IF p_branch_ids IS NOT NULL THEN
    FOREACH v_branch IN ARRAY v_active LOOP
      PERFORM public.assign_employee_branch(p_employee_id, v_branch, TRUE);
    END LOOP;

    FOR v_branch IN
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = p_employee_id
        AND eba.is_active
        AND eba.store_id <> v_home_store
        AND NOT (eba.store_id = ANY(v_active))
    LOOP
      PERFORM public.assign_employee_branch(p_employee_id, v_branch, FALSE);
    END LOOP;
  END IF;

  IF v_new_role IS NOT NULL AND v_target_uid IS NOT NULL THEN
    UPDATE public.store_members
    SET role = v_new_role,
        updated_at = now()
    WHERE store_id = p_store_id AND user_id = v_target_uid;
  END IF;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, v_actor, 'employee.access_updated', p_employee_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'target_role', v_target_role,
      'role', COALESCE(v_new_role, v_target_role),
      'branch_ids', COALESCE(to_jsonb(v_active), '[]'::jsonb)
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'role', COALESCE(v_new_role, v_target_role),
    'branch_ids', COALESCE(to_jsonb(v_active), '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.update_employee_access(UUID, UUID, TEXT, UUID[])
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_employee_access(UUID, UUID, TEXT, UUID[])
  TO authenticated;

-- 8. RPC authenticated: list_team_members, list_employees_for_attendance

-- â”€â”€â”€ 8a. list_team_members â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Menggabungkan tiga sumber:
--   (a) store_members dengan employees row yang sudah ditautkan
--   (b) store_members tanpa employees row (akun email lama yang belum di-migrate)
--   (c) employees dengan user_id IS NULL (karyawan lama belum ditautkan)
-- Nama selalu dari employees.name jika ada, atau profiles.full_name untuk akun email.
-- Email sintetis tidak pernah dikembalikan.
CREATE OR REPLACE FUNCTION public.list_team_members(p_store_id UUID)
RETURNS TABLE (
  employee_id  UUID,
  user_id      UUID,
  name         TEXT,
  role         TEXT,
  branch_names TEXT[],
  branch_ids   UUID[],
  is_active    BOOLEAN,
  status       TEXT,
  is_internal  BOOLEAN,
  has_account  BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.has_store_permission(p_store_id, 'staff.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  -- Sumber (a): store_members yang punya employees row (akun internal/ditautkan)
  SELECT
    e.id                                    AS employee_id,
    e.user_id                               AS user_id,
    e.name                                  AS name,
    sm.role                                 AS role,
    ARRAY(
      SELECT s.name
      FROM public.employee_branch_assignments eba
      JOIN public.stores s ON s.id = eba.store_id
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_names,
    ARRAY(
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_ids,
    e.is_active                             AS is_active,
    CASE
      WHEN NOT e.is_active                              THEN 'inactive'
      WHEN up.locked_until > now()                       THEN 'locked'
      WHEN up.must_change                               THEN 'must_change_pin'
      ELSE 'active'
    END                                     AS status,
    -- is_internal: email berakhiran @etoong.internal
    lower(COALESCE(p.email, '')) LIKE '%@etoong.internal' AS is_internal,
    TRUE                                    AS has_account
  FROM public.store_members sm
  JOIN public.employees e ON e.user_id = sm.user_id
  JOIN public.profiles p ON p.id = sm.user_id
  LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
  WHERE sm.store_id = p_store_id
    AND e.user_id IS NOT NULL

  UNION ALL

  -- Sumber (b): store_members tanpa employees row (akun email belum di-migrate)
  SELECT
    NULL::UUID                              AS employee_id,
    sm.user_id                              AS user_id,
    p.full_name                             AS name,
    sm.role                                 AS role,
    ARRAY[]::TEXT[]                         AS branch_names,
    ARRAY[]::UUID[]                         AS branch_ids,
    sm.is_active                            AS is_active,
    CASE
      WHEN NOT sm.is_active                             THEN 'inactive'
      WHEN up.locked_until IS NOT NULL AND up.locked_until > now() THEN 'locked'
      WHEN COALESCE(up.must_change, FALSE)              THEN 'must_change_pin'
      ELSE 'active'
    END                                     AS status,
    FALSE                                   AS is_internal,
    TRUE                                    AS has_account
  FROM public.store_members sm
  JOIN public.profiles p ON p.id = sm.user_id
  LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
  WHERE sm.store_id = p_store_id
    AND NOT EXISTS (
      SELECT 1 FROM public.employees e2
      WHERE e2.user_id = sm.user_id
    )

  UNION ALL

  -- Sumber (c): karyawan lama belum ditautkan (user_id IS NULL)
  SELECT
    e.id                                    AS employee_id,
    NULL::UUID                              AS user_id,
    e.name                                  AS name,
    NULL::TEXT                              AS role,
    ARRAY(
      SELECT s.name
      FROM public.employee_branch_assignments eba
      JOIN public.stores s ON s.id = eba.store_id
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_names,
    ARRAY(
      SELECT eba.store_id
      FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = e.id AND eba.is_active
    )                                       AS branch_ids,
    e.is_active                             AS is_active,
    CASE
      WHEN NOT e.is_active                                  THEN 'inactive'
      WHEN e.pin_locked_until IS NOT NULL AND e.pin_locked_until > now() THEN 'locked'
      WHEN e.pin_must_change                                THEN 'must_change_pin'
      ELSE 'active'
    END                                     AS status,
    FALSE                                   AS is_internal,
    FALSE                                   AS has_account
  FROM public.employees e
  WHERE e.user_id IS NULL
    AND (e.store_id = p_store_id OR EXISTS (
      SELECT 1 FROM public.employee_branch_assignments eba
      WHERE eba.employee_id = e.id AND eba.store_id = p_store_id
    ))

  ORDER BY name;
END;
$$;

REVOKE ALL ON FUNCTION public.list_team_members(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_team_members(UUID) TO authenticated;

-- â”€â”€â”€ 8b. list_employees_for_attendance â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
-- Dipakai layar absensi. Izin: attendance.view atau attendance.clock.
CREATE OR REPLACE FUNCTION public.list_employees_for_attendance(
  p_store_id UUID DEFAULT public.current_store_id()
)
RETURNS TABLE (
  employee_id    UUID,
  name           TEXT,
  is_active      BOOLEAN,
  has_account    BOOLEAN,
  pin_locked_until TIMESTAMPTZ,
  created_at     TIMESTAMPTZ,
  store_id       UUID,
  organization_id UUID
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT (
    public.has_store_permission(p_store_id, 'attendance.view')
    OR public.has_store_permission(p_store_id, 'attendance.clock')
  ) THEN
    RAISE EXCEPTION 'Akses ditolak'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    e.id          AS employee_id,
    e.name        AS name,
    e.is_active   AS is_active,
    (e.user_id IS NOT NULL) AS has_account,
    CASE
      WHEN e.user_id IS NOT NULL THEN
        (SELECT up.locked_until FROM public.user_pins up WHERE up.user_id = e.user_id)
      ELSE
        e.pin_locked_until
    END           AS pin_locked_until,
    e.created_at  AS created_at,
    e.store_id    AS store_id,
    e.organization_id AS organization_id
  FROM public.employees e
  WHERE e.is_active
    AND (
      e.store_id = p_store_id
      OR EXISTS (
        SELECT 1 FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.store_id = p_store_id AND eba.is_active
      )
    )
  ORDER BY e.name;
END;
$$;

REVOKE ALL ON FUNCTION public.list_employees_for_attendance(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_employees_for_attendance(UUID) TO authenticated;

-- ================= migrations/20261120000000_phase2_16_registered_devices.sql =================

-- PK-06c: perangkat terdaftar, masuk nama + PIN, kunci otomatis.
--
-- Forward-only dan replay-safe.
--  * `registered_devices` menyimpan hash SHA-256 token; nol grant klien.
--  * `registered_device_sessions` menautkan sesi Auth tercatat ke perangkat.
--  * `security_rate_limits` menghitung batas laju tanpa pg_cron (bersih
--    oportunistik pada setiap tulis).
--  * Pendaftaran dan pencabutan perangkat hanya Pemilik dengan klaim `amr`
--    password <= 5 menit.

-- ── 1. Tabel ────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.registered_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 60),
  token_hash TEXT NOT NULL UNIQUE CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_used_at TIMESTAMPTZ,
  blocked_until TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ,
  revoked_by UUID REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_registered_devices_active_name
  ON public.registered_devices (store_id, lower(btrim(name)))
  WHERE revoked_at IS NULL;

ALTER TABLE public.registered_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.registered_devices FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.registered_device_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id UUID NOT NULL REFERENCES public.registered_devices(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id UUID NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_registered_device_sessions_lookup
  ON public.registered_device_sessions (device_id, revoked_at);

ALTER TABLE public.registered_device_sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.registered_device_sessions
  FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.security_rate_limits (
  kind TEXT NOT NULL CHECK (kind IN ('store', 'ip', 'device', 'device_fail', 'admin')),
  key TEXT NOT NULL,
  window_seconds INTEGER NOT NULL DEFAULT 300 CHECK (window_seconds > 0),
  window_start TIMESTAMPTZ NOT NULL,
  count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (kind, key, window_seconds, window_start)
);

ALTER TABLE public.security_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.security_rate_limits FROM PUBLIC, anon, authenticated;

-- ── 2. Batas laju dan klaim ─────────────────────────────────────────────────
-- Satu jendela tetap; kenaikan atomik lewat ON CONFLICT.
CREATE OR REPLACE FUNCTION public.private_rate_limit_hit(
  p_kind TEXT,
  p_key TEXT,
  p_window_seconds INTEGER,
  p_limit INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_start TIMESTAMPTZ;
  v_count INTEGER;
BEGIN
  IF p_kind IS NULL OR p_key IS NULL OR p_key = ''
     OR p_window_seconds IS NULL OR p_window_seconds <= 0 OR p_limit IS NULL THEN
    RAISE EXCEPTION 'Parameter batas laju tidak valid' USING ERRCODE = '23514';
  END IF;

  v_start := to_timestamp(
    floor(extract(epoch FROM now()) / p_window_seconds) * p_window_seconds
  );

  INSERT INTO public.security_rate_limits (kind, key, window_seconds, window_start, count)
  VALUES (p_kind, p_key, p_window_seconds, v_start, 1)
  ON CONFLICT (kind, key, window_seconds, window_start)
  DO UPDATE SET count = public.security_rate_limits.count + 1
  RETURNING count INTO v_count;

  -- Bersih oportunistik: jendela lama untuk kunci yang sama tidak berguna.
  DELETE FROM public.security_rate_limits
  WHERE kind = p_kind
    AND key = p_key
    AND window_start < now() - INTERVAL '2 hours';

  RETURN jsonb_build_object(
    'allowed', v_count <= p_limit,
    'count', v_count,
    'retry_after', GREATEST(
      1,
      CEIL(extract(epoch FROM v_start + make_interval(secs => p_window_seconds) - now()))::INTEGER
    )
  );
END;
$$;

-- Klaim `amr` password: umur <= p_max_seconds, toleransi skew -5 detik.
CREATE OR REPLACE FUNCTION public.private_assert_password_amr(
  p_max_seconds INTEGER DEFAULT 300
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_claims JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  IF v_claims IS NULL OR NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
    WHERE amr->>'method' = 'password'
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        >= extract(epoch FROM now()) - p_max_seconds - 5
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        <= extract(epoch FROM now()) + 5
  ) THEN
    RAISE EXCEPTION 'Masuk ulang dengan kata sandi' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.private_assert_session_active()
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_claims JSONB;
  v_session UUID;
  v_revoked_at TIMESTAMPTZ;
BEGIN
  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;
  IF v_claims IS NULL OR auth.uid() IS NULL THEN
    RETURN;
  END IF;

  v_session := NULLIF(v_claims->>'session_id', '')::UUID;
  SELECT rds.revoked_at INTO v_revoked_at
  FROM public.registered_device_sessions rds
  WHERE rds.session_id = v_session;
  IF FOUND THEN
    IF v_revoked_at IS NOT NULL THEN
      RAISE EXCEPTION 'Sesi perangkat sudah dicabut' USING ERRCODE = '42501';
    END IF;
    RETURN;
  END IF;

  IF lower(v_claims->>'email') LIKE '%@etoong.internal'
     AND NOT EXISTS (
       SELECT 1
       FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
       WHERE amr->>'method' = 'password'
     ) THEN
    RAISE EXCEPTION 'Sesi perangkat tidak aktif' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_session_active()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  PERFORM public.private_assert_session_active();
  RETURN NEW;
END;
$$;

-- Penegakan untuk RPC bernilai tinggi yang menulis tabel ini. RPC baru di
-- bawah memanggil helper secara langsung.
DO $$
DECLARE
  v_table TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'transactions', 'cash_shifts', 'daily_expenses', 'stock_movements',
    'store_members', 'employees', 'stores', 'user_pins'
  ] LOOP
    EXECUTE format(
      'DROP TRIGGER IF EXISTS guard_session_active ON public.%I', v_table
    );
    EXECUTE format(
      'CREATE TRIGGER guard_session_active
         BEFORE INSERT OR UPDATE ON public.%I
         FOR EACH ROW EXECUTE FUNCTION public.guard_session_active()',
      v_table
    );
  END LOOP;
END;
$$;

-- ── 3. Kunci otomatis ───────────────────────────────────────────────────────
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS auto_lock_minutes SMALLINT NOT NULL DEFAULT 5;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stores_auto_lock_minutes_check'
      AND conrelid = 'public.stores'::regclass
  ) THEN
    ALTER TABLE public.stores
      ADD CONSTRAINT stores_auto_lock_minutes_check
      CHECK (auto_lock_minutes IN (0, 1, 2, 5, 10, 15));
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.log_store_auto_lock_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.auto_lock_minutes IS DISTINCT FROM OLD.auto_lock_minutes THEN
    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      NEW.id, auth.uid(), 'store.settings_updated', 'store', NEW.id,
      jsonb_build_object(
        'changed', jsonb_build_array('auto_lock_minutes'),
        'old', jsonb_build_object('auto_lock_minutes', OLD.auto_lock_minutes),
        'new', jsonb_build_object('auto_lock_minutes', NEW.auto_lock_minutes)
      )
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS log_store_auto_lock_change ON public.stores;
CREATE TRIGGER log_store_auto_lock_change
  AFTER UPDATE ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.log_store_auto_lock_change();

-- ── 4. RPC perangkat (authenticated, Pemilik) ───────────────────────────────
CREATE OR REPLACE FUNCTION public.register_device(
  p_name TEXT,
  p_token_hash TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
  v_id UUID;
  v_limit JSONB;
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_role := public.private_store_role_of(v_store, auth.uid());
  IF v_role IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mendaftarkan perangkat'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_assert_password_amr(300);

  IF p_name IS NULL OR char_length(btrim(p_name)) NOT BETWEEN 1 AND 60 THEN
    RAISE EXCEPTION 'Nama perangkat wajib 1-60 karakter' USING ERRCODE = '23514';
  END IF;
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Hash token tidak valid' USING ERRCODE = '23514';
  END IF;

  v_limit := public.private_rate_limit_hit('admin', v_store::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400',
            DETAIL = (v_limit->>'retry_after');
  END IF;

  INSERT INTO public.registered_devices (
    store_id, name, token_hash, created_by
  ) VALUES (
    v_store, btrim(p_name), p_token_hash, auth.uid()
  )
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('device_id', v_id, 'name', btrim(p_name));
END;
$$;

CREATE OR REPLACE FUNCTION public.list_devices()
RETURNS TABLE (
  id UUID,
  name TEXT,
  created_at TIMESTAMPTZ,
  last_used_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh melihat perangkat'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT d.id, d.name, d.created_at, d.last_used_at
  FROM public.registered_devices d
  WHERE d.store_id = v_store
    AND d.revoked_at IS NULL
  ORDER BY d.name;
END;
$$;

-- Mencabut sesi aktif perangkat. Kegagalan hapus `auth.sessions` (hak ditolak)
-- tidak membatalkan pencabutan lokal; pemanggil melaporkannya.
CREATE OR REPLACE FUNCTION public.private_revoke_device_sessions(
  p_device_id UUID,
  p_keep_session UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted BOOLEAN := TRUE;
  v_session UUID;
BEGIN
  FOR v_session IN
    SELECT rds.session_id
    FROM public.registered_device_sessions rds
    WHERE rds.device_id = p_device_id
      AND rds.revoked_at IS NULL
      AND rds.session_id IS DISTINCT FROM p_keep_session
  LOOP
    BEGIN
      DELETE FROM auth.sessions s WHERE s.id = v_session;
    EXCEPTION WHEN OTHERS THEN
      v_deleted := FALSE;
    END;
  END LOOP;

  UPDATE public.registered_device_sessions
  SET revoked_at = now()
  WHERE device_id = p_device_id
    AND revoked_at IS NULL
    AND session_id IS DISTINCT FROM p_keep_session;

  RETURN v_deleted;
END;
$$;

CREATE OR REPLACE FUNCTION public.revoke_device(p_device_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_deleted BOOLEAN;
  v_limit JSONB;
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mencabut perangkat'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_assert_password_amr(300);

  v_limit := public.private_rate_limit_hit('admin', v_store::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400', DETAIL = (v_limit->>'retry_after');
  END IF;

  UPDATE public.registered_devices
  SET revoked_at = now(), revoked_by = auth.uid()
  WHERE id = p_device_id AND store_id = v_store AND revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  v_deleted := public.private_revoke_device_sessions(p_device_id);

  RETURN jsonb_build_object('ok', TRUE, 'sessions_deleted', v_deleted);
END;
$$;

-- Membuka blokir perangkat tanpa menunggu 15 menit.
CREATE OR REPLACE FUNCTION public.unlock_device(p_device_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh membuka blokir perangkat'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_assert_password_amr(300);

  UPDATE public.registered_devices
  SET blocked_until = NULL
  WHERE id = p_device_id AND store_id = v_store AND revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  DELETE FROM public.security_rate_limits
  WHERE kind IN ('device', 'device_fail')
    AND (key = p_device_id::TEXT OR key LIKE p_device_id::TEXT || ':%');

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

-- Edge Function memanggil setelah verifyOtp; sesi dicatat dan sesi lama perangkat
-- dicabut dalam transaksi yang sama. Penghapusan `auth.sessions` yang ditolak tidak
-- membatalkan login: catatan sesi lama tetap dicabut dan `sessions_deleted` dilaporkan.
-- Hanya service_role yang boleh mengeksekusi.
CREATE OR REPLACE FUNCTION public.private_device_bind_session(
  p_device_id UUID,
  p_user_id UUID,
  p_session_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted BOOLEAN;
BEGIN
  IF p_device_id IS NULL OR p_user_id IS NULL OR p_session_id IS NULL THEN
    RAISE EXCEPTION 'Parameter sesi tidak valid' USING ERRCODE = '23514';
  END IF;

  -- Serialize login with other logins and with revoke_device on this row.
  PERFORM 1 FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF NOT (public.private_device_login_subject(p_device_id, p_user_id)->>'eligible')::BOOLEAN THEN
    RAISE EXCEPTION 'Akun tidak dapat masuk di perangkat ini' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.registered_device_sessions (device_id, user_id, session_id)
  VALUES (p_device_id, p_user_id, p_session_id)
  ON CONFLICT (session_id) DO NOTHING;

  IF NOT EXISTS (
    SELECT 1 FROM public.registered_device_sessions rds
    WHERE rds.session_id = p_session_id
      AND rds.device_id = p_device_id
      AND rds.user_id = p_user_id
      AND rds.revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Sesi perangkat tidak valid' USING ERRCODE = '42501';
  END IF;

  v_deleted := public.private_revoke_device_sessions(p_device_id, p_session_id);

  UPDATE public.registered_devices
  SET last_used_at = now()
  WHERE id = p_device_id;

  RETURN jsonb_build_object('ok', TRUE, 'sessions_deleted', v_deleted);
END;
$$;

-- ── 5. RPC khusus service_role (Edge Function) ──────────────────────────────
CREATE OR REPLACE FUNCTION public.private_device_lookup(p_token_hash TEXT)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT jsonb_build_object(
    'id', d.id,
    'store_id', d.store_id,
    'token_hash', d.token_hash,
    'revoked', d.revoked_at IS NOT NULL
  )
  FROM public.registered_devices d
  WHERE d.token_hash = p_token_hash;
$$;

-- Kelayakan masuk + email untuk generateLink; dipindah toko bila multi-cabang.
CREATE OR REPLACE FUNCTION public.private_device_login_subject(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
  v_member BOOLEAN;
  v_email TEXT;
  v_must BOOLEAN;
  v_has_pin BOOLEAN;
BEGIN
  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  JOIN public.stores s ON s.id = d.store_id
  WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active;

  IF v_store IS NULL THEN
    RETURN jsonb_build_object('eligible', FALSE);
  END IF;

  SELECT
    (
      EXISTS (
        SELECT 1 FROM public.store_members sm
        WHERE sm.store_id = v_store
          AND sm.user_id = p_user_id
          AND sm.is_active
      )
      OR EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = v_store AND s.owner_id = p_user_id
      )
    ) AND NOT EXISTS (
      SELECT 1 FROM public.employees e
      WHERE e.user_id = p_user_id AND NOT e.is_active
    ),
    (SELECT u.email FROM auth.users u WHERE u.id = p_user_id),
    COALESCE((SELECT up.must_change FROM public.user_pins up WHERE up.user_id = p_user_id), FALSE),
    EXISTS (SELECT 1 FROM public.user_pins up WHERE up.user_id = p_user_id)
  INTO v_member, v_email, v_must, v_has_pin;

  RETURN jsonb_build_object(
    'eligible', v_member AND v_has_pin AND COALESCE(v_email, '') <> '',
    'email', v_email,
    'must_change', COALESCE(v_must, FALSE)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.private_device_align_store(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
BEGIN
  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF NOT (public.private_device_login_subject(p_device_id, p_user_id)->>'eligible')::BOOLEAN THEN
    RAISE EXCEPTION 'Akun tidak dapat masuk di perangkat ini' USING ERRCODE = '42501';
  END IF;

  UPDATE public.profiles p
  SET store_id = v_store
  WHERE p.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profil tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  RETURN jsonb_build_object('store_id', v_store);
END;
$$;

-- Daftar nama untuk layar masuk; tanpa email dan tanpa peran.
CREATE OR REPLACE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT s.owner_id AS user_id
    FROM public.stores s JOIN device d ON d.store_id = s.id
    UNION
    SELECT sm.user_id
    FROM public.store_members sm JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now())
  FROM subjects sub
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE NOT EXISTS (
    SELECT 1 FROM public.employees e2
    WHERE e2.user_id = sub.user_id AND NOT e2.is_active
  )
  ORDER BY 2;
$$;

CREATE OR REPLACE FUNCTION public.private_device_dummy_pin(p_pin TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, extensions
AS $$
BEGIN
  PERFORM extensions.crypt(p_pin, extensions.gen_salt('bf', 10));
END;
$$;

CREATE OR REPLACE FUNCTION public.private_device_failure(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_bucket TIMESTAMPTZ;
  v_failures INTEGER;
  v_accounts INTEGER;
  v_blocked_until TIMESTAMPTZ;
BEGIN
  SELECT d.blocked_until INTO v_blocked_until
  FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND OR v_blocked_until > now() THEN
    RETURN public.private_device_blocked(p_device_id);
  END IF;

  v_bucket := to_timestamp(floor(extract(epoch FROM now()) / 900) * 900);

  INSERT INTO public.security_rate_limits (kind, key, window_seconds, window_start, count)
  VALUES (
    'device_fail',
    p_device_id::TEXT || ':' || p_user_id::TEXT,
    900,
    v_bucket,
    1
  )
  ON CONFLICT (kind, key, window_seconds, window_start)
  DO UPDATE SET count = public.security_rate_limits.count + 1;

  DELETE FROM public.security_rate_limits
  WHERE kind = 'device_fail'
    AND window_start < now() - INTERVAL '1 hour';

  SELECT COALESCE(SUM(count), 0), COUNT(DISTINCT key)
  INTO v_failures, v_accounts
  FROM public.security_rate_limits
  WHERE kind = 'device_fail'
    AND key LIKE p_device_id::TEXT || ':%'
    AND window_start = v_bucket;

  IF v_failures >= 15 OR v_accounts >= 10 THEN
    UPDATE public.registered_devices
    SET blocked_until = now() + INTERVAL '15 minutes'
    WHERE id = p_device_id;
    RETURN jsonb_build_object('blocked', TRUE, 'retry_after', 900);
  END IF;
  RETURN jsonb_build_object(
    'blocked', FALSE, 'retry_after', 0
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.private_device_blocked(p_device_id UUID)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT jsonb_build_object(
    'blocked', COALESCE(d.blocked_until > now(), FALSE),
    'retry_after', GREATEST(0, CEIL(extract(epoch FROM d.blocked_until - now()))::INTEGER)
  )
  FROM public.registered_devices d WHERE d.id = p_device_id;
$$;

-- Membersihkan hitungan keamanan; dijalankan manual, tanpa pg_cron.
CREATE OR REPLACE FUNCTION public.cleanup_security_records()
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH a AS (
    DELETE FROM public.pin_proofs
    WHERE expires_at < now() - INTERVAL '1 hour'
       OR consumed_at < now() - INTERVAL '1 hour'
  ), b AS (
    DELETE FROM public.security_rate_limits
    WHERE window_start < now() - INTERVAL '1 hour'
  ), c AS (
    DELETE FROM public.registered_device_sessions
    WHERE revoked_at < now() - INTERVAL '30 days'
  )
  SELECT jsonb_build_object('ok', TRUE);
$$;

-- ── 6. Grant ────────────────────────────────────────────────────────────────
REVOKE ALL ON FUNCTION public.private_rate_limit_hit(TEXT, TEXT, INTEGER, INTEGER)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_assert_password_amr(INTEGER)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_assert_session_active()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_session_active()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.log_store_auto_lock_change()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.private_device_lookup(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_login_subject(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_align_store(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_dummy_pin(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_failure(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_blocked(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cleanup_security_records()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.register_device(TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_devices() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.revoke_device(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unlock_device(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.private_revoke_device_sessions(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.private_device_bind_session(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.register_device(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_devices() TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_device(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unlock_device(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_bind_session(UUID, UUID, UUID)
  TO service_role;

GRANT EXECUTE ON FUNCTION public.private_rate_limit_hit(TEXT, TEXT, INTEGER, INTEGER)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_check_pin(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_lookup(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_login_subject(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_align_store(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_dummy_pin(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_failure(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_blocked(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.cleanup_security_records() TO service_role;

-- ================= migrations/20261121000000_phase2_17_auto_lock_grant.sql =================

GRANT UPDATE (auto_lock_minutes) ON public.stores TO authenticated;

-- ================= migrations/20261122000000_phase2_18_business_types.sql =================

-- PK-05 Fase A: jenis usaha, template per kelompok, lokasi usaha, dan
-- pembersih akun tak terverifikasi.
--
-- Aditif: tidak ada tabel atau kolom yang dihapus. Satu constraint diganti
-- (CHECK jenis usaha menjadi foreign key ke business_types) setelah data lama
-- dipetakan, dan satu trigger kategori produk dilepas.
--
-- Urutan di dalam file ini: referensi, seed, kolom stores, fungsi proyeksi,
-- pemetaan data, lalu RPC. Pemetaan data berjalan setelah CHECK lama dilepas
-- karena CHECK itu menolak kode baru.

-- ── 1. Tabel referensi ──────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.business_group_templates (
  group_code TEXT PRIMARY KEY,
  label TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  inventory_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  is_service_default BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT business_group_templates_code_check
    CHECK (group_code ~ '^[a-z0-9_]+$'),
  CONSTRAINT business_group_templates_label_check CHECK (btrim(label) <> '')
);

CREATE TABLE IF NOT EXISTS public.business_types (
  code TEXT PRIMARY KEY,
  label TEXT NOT NULL,
  group_code TEXT NOT NULL
    REFERENCES public.business_group_templates(group_code)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  sort_order INTEGER NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT business_types_code_check CHECK (code ~ '^[a-z0-9_]+$'),
  CONSTRAINT business_types_label_check CHECK (btrim(label) <> ''),
  CONSTRAINT business_types_group_sort_key UNIQUE (group_code, sort_order)
);

CREATE TABLE IF NOT EXISTS public.business_template_product_categories (
  group_code TEXT NOT NULL
    REFERENCES public.business_group_templates(group_code)
    ON UPDATE RESTRICT ON DELETE CASCADE,
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  PRIMARY KEY (group_code, name),
  CONSTRAINT business_template_product_categories_name_check
    CHECK (btrim(name) <> '')
);

CREATE TABLE IF NOT EXISTS public.business_template_expense_categories (
  group_code TEXT NOT NULL
    REFERENCES public.business_group_templates(group_code)
    ON UPDATE RESTRICT ON DELETE CASCADE,
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  PRIMARY KEY (group_code, name),
  CONSTRAINT business_template_expense_categories_name_check
    CHECK (btrim(name) <> '')
);

-- RLS aktif tanpa policy dan tanpa grant klien: satu-satunya jalan baca adalah
-- RPC SECURITY DEFINER di bawah.
ALTER TABLE public.business_group_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_template_product_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_template_expense_categories ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.business_group_templates FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.business_types FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.business_template_product_categories
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.business_template_expense_categories
  FROM PUBLIC, anon, authenticated;

GRANT SELECT ON public.business_group_templates TO service_role;
GRANT SELECT ON public.business_types TO service_role;
GRANT SELECT ON public.business_template_product_categories TO service_role;
GRANT SELECT ON public.business_template_expense_categories TO service_role;

-- ── 2. Seed referensi ───────────────────────────────────────────────────────

INSERT INTO public.business_group_templates (
  group_code, label, sort_order, inventory_enabled, is_service_default
) VALUES
  ('food_beverage', 'Kuliner', 1, FALSE, FALSE),
  ('retail', 'Retail', 2, TRUE, FALSE),
  ('service', 'Jasa', 3, FALSE, TRUE),
  ('other', 'Lainnya', 4, FALSE, FALSE)
ON CONFLICT (group_code) DO NOTHING;

INSERT INTO public.business_types (code, label, group_code, sort_order) VALUES
  ('fnb_restaurant', 'Restoran / Rumah Makan', 'food_beverage', 1),
  ('fnb_cafe', 'Kafe / Kedai Kopi (coffee shop)', 'food_beverage', 2),
  ('fnb_pizza', 'Toko Pizza dan Makanan Cepat Saji', 'food_beverage', 3),
  ('fnb_food_stall', 'Warung dan Kedai Makanan', 'food_beverage', 4),
  ('fnb_drink_stall', 'Warung dan Kedai Minuman', 'food_beverage', 5),
  ('fnb_bakery', 'Toko Kue (Bakery)', 'food_beverage', 6),
  ('fnb_catering', 'Katering', 'food_beverage', 7),
  ('fnb_other', 'Usaha Makanan dan Minuman Lainnya', 'food_beverage', 8),
  ('retail_grocery', 'Toko Kelontong', 'retail', 1),
  ('retail_books', 'Toko Buku dan Alat Tulis', 'retail', 2),
  ('retail_packaged_food', 'Toko Makanan dan Minuman Kemasan', 'retail', 3),
  ('retail_pharmacy', 'Toko Obat / Apotek', 'retail', 4),
  ('retail_cosmetics', 'Toko Kosmetik', 'retail', 5),
  ('retail_fashion', 'Toko Pakaian dan Tekstil', 'retail', 6),
  ('retail_electronics', 'Toko Perangkat Elektronik', 'retail', 7),
  ('retail_other', 'Toko Lainnya', 'retail', 8),
  ('service_automotive', 'Bengkel dan Otomotif', 'service', 1),
  ('service_beauty', 'Salon dan Barbershop', 'service', 2),
  ('service_laundry', 'Laundry', 'service', 3),
  ('service_other', 'Usaha Jasa Lainnya', 'service', 4),
  ('other', 'Lainnya', 'other', 1)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.business_template_product_categories (group_code, name, sort_order) VALUES
  ('food_beverage', 'Makanan', 1),
  ('food_beverage', 'Minuman', 2),
  ('food_beverage', 'Snack', 3),
  ('retail', 'Umum', 1),
  ('service', 'Layanan', 1),
  ('service', 'Suku Cadang atau Bahan', 2),
  ('other', 'Umum', 1)
ON CONFLICT (group_code, name) DO NOTHING;

INSERT INTO public.business_template_expense_categories (group_code, name, sort_order) VALUES
  ('food_beverage', 'Bahan Baku', 1),
  ('food_beverage', 'Gas dan Listrik', 2),
  ('food_beverage', 'Upah', 3),
  ('food_beverage', 'Transport', 4),
  ('food_beverage', 'Kemasan', 5),
  ('food_beverage', 'Lain-lain', 6),
  ('retail', 'Pembelian Barang', 1),
  ('retail', 'Listrik dan Air', 2),
  ('retail', 'Upah', 3),
  ('retail', 'Transport', 4),
  ('retail', 'Lain-lain', 5),
  ('service', 'Bahan dan Suku Cadang', 1),
  ('service', 'Listrik dan Air', 2),
  ('service', 'Upah', 3),
  ('service', 'Transport', 4),
  ('service', 'Lain-lain', 5),
  ('other', 'Operasional', 1),
  ('other', 'Upah', 2),
  ('other', 'Transport', 3),
  ('other', 'Lain-lain', 4)
ON CONFLICT (group_code, name) DO NOTHING;

-- ── 3. Lokasi usaha pada stores ─────────────────────────────────────────────

ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS province TEXT,
  ADD COLUMN IF NOT EXISTS city TEXT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.stores'::regclass
      AND conname = 'stores_province_check'
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_province_check
      CHECK (
        province IS NULL
        OR (btrim(province) <> '' AND length(province) <= 100)
      );
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.stores'::regclass
      AND conname = 'stores_city_check'
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_city_check
      CHECK (
        city IS NULL
        OR (btrim(city) <> '' AND length(city) <= 100)
      );
  END IF;
END $$;

-- ── 4. Fungsi proyeksi kode ────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.canonical_business_type_code(p_code TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE p_code
    WHEN 'culinary_cafe' THEN 'fnb_cafe'
    WHEN 'retail_store' THEN 'retail_other'
    WHEN 'minimarket' THEN 'retail_grocery'
    WHEN 'services' THEN 'service_other'
    ELSE p_code
  END;
$$;

-- Proyeksi ke lima kode yang dikenal build lama. Cabang retail_grocery harus
-- diperiksa sebelum pola retail\_% agar tidak jatuh ke retail_store.
CREATE OR REPLACE FUNCTION public.legacy_business_type_code(p_code TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT CASE
    WHEN p_code IS NULL THEN NULL
    WHEN p_code IN (
      'culinary_cafe', 'retail_store', 'minimarket', 'services', 'other'
    ) THEN p_code
    WHEN p_code = 'retail_grocery' THEN 'minimarket'
    WHEN p_code LIKE 'fnb\_%' THEN 'culinary_cafe'
    WHEN p_code LIKE 'retail\_%' THEN 'retail_store'
    WHEN p_code LIKE 'service\_%' THEN 'services'
    ELSE 'other'
  END;
$$;

REVOKE ALL ON FUNCTION public.canonical_business_type_code(TEXT)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.legacy_business_type_code(TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 5. Pemetaan data dan penggantian CHECK menjadi foreign key ─────────────

DO $$
DECLARE
  v_unknown TEXT;
BEGIN
  SELECT s.business_type INTO v_unknown
  FROM public.stores s
  WHERE s.business_type IS NOT NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.business_types bt
      WHERE bt.code = public.canonical_business_type_code(s.business_type)
    )
  LIMIT 1;
  IF v_unknown IS NOT NULL THEN
    RAISE EXCEPTION
      'Jenis usaha % tidak dikenal; perbaiki data sebelum migration', v_unknown
      USING ERRCODE = '23514';
  END IF;
END $$;

ALTER TABLE public.stores DROP CONSTRAINT IF EXISTS stores_business_type_check;

-- Audit trigger tidak perlu mencatat pemetaan mekanis ini; ia menyala lagi
-- setelah UPDATE selesai.
ALTER TABLE public.stores DISABLE TRIGGER log_store_settings_change;

UPDATE public.stores
SET business_type = public.canonical_business_type_code(business_type),
    updated_at = timezone('utc'::text, now())
WHERE business_type IS NOT NULL
  AND business_type IS DISTINCT FROM public.canonical_business_type_code(business_type);

ALTER TABLE public.stores ENABLE TRIGGER log_store_settings_change;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.stores'::regclass
      AND conname = 'stores_business_type_fkey'
  ) THEN
    ALTER TABLE public.stores ADD CONSTRAINT stores_business_type_fkey
      FOREIGN KEY (business_type) REFERENCES public.business_types(code)
      ON UPDATE RESTRICT ON DELETE RESTRICT;
  END IF;
END $$;

-- ── 6. Kategori produk tidak lagi diisi saat organisasi dibuat ─────────────

DROP TRIGGER IF EXISTS trg_seed_product_categories ON public.organizations;

COMMENT ON FUNCTION public.seed_default_product_categories() IS
  'PK-05: tidak lagi dipasang sebagai trigger sejak phase2_18. Kategori produk awal kini berasal dari business_template_product_categories lewat apply_business_template.';

-- ── 7. Otorisasi pemilik usaha ─────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.assert_business_owner()
RETURNS UUID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID;
  v_organization UUID;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Email belum diverifikasi' USING ERRCODE = '42501';
  END IF;
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch aktif tidak tersedia' USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id INTO v_organization
  FROM public.stores s WHERE s.id = v_store;

  IF NOT EXISTS (
    SELECT 1 FROM public.stores s WHERE s.id = v_store AND s.owner_id = v_actor
  ) AND COALESCE(
    public.organization_role_of(v_organization, v_actor), ''
  ) <> 'owner' THEN
    RAISE EXCEPTION 'Hanya pemilik usaha yang boleh mengubah profil usaha'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_store;
END;
$$;

-- ── 8. Baca referensi jenis usaha ──────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.list_business_types()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_result JSONB;
BEGIN
  SELECT jsonb_build_object(
    'groups', (
      SELECT COALESCE(jsonb_agg(
        jsonb_build_object(
          'code', g.group_code,
          'label', g.label,
          'sort_order', g.sort_order
        ) ORDER BY g.sort_order
      ), '[]'::jsonb)
      FROM public.business_group_templates g
    ),
    'types', (
      SELECT COALESCE(jsonb_agg(
        jsonb_build_object(
          'code', t.code,
          'label', t.label,
          'group_code', t.group_code,
          'sort_order', t.sort_order
        ) ORDER BY g.sort_order, t.sort_order
      ), '[]'::jsonb)
      FROM public.business_types t
      JOIN public.business_group_templates g USING (group_code)
      WHERE t.is_active
    ),
    'templates', (
      SELECT COALESCE(jsonb_object_agg(
        g.group_code,
        jsonb_build_object(
          'inventory_enabled', g.inventory_enabled,
          'is_service_default', g.is_service_default,
          'product_categories', (
            SELECT COALESCE(jsonb_agg(tp.name ORDER BY tp.sort_order), '[]'::jsonb)
            FROM public.business_template_product_categories tp
            WHERE tp.group_code = g.group_code
          ),
          'expense_categories', (
            SELECT COALESCE(jsonb_agg(te.name ORDER BY te.sort_order), '[]'::jsonb)
            FROM public.business_template_expense_categories te
            WHERE te.group_code = g.group_code
          )
        )
      ), '{}'::jsonb)
      FROM public.business_group_templates g
    )
  ) INTO v_result;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_store_setup_defaults()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch aktif tidak tersedia' USING ERRCODE = '42501';
  END IF;
  SELECT jsonb_build_object(
    'business_type_code', s.business_type,
    'business_group', COALESCE(bt.group_code, 'other'),
    'inventory_enabled', COALESCE(s.inventory_enabled, FALSE),
    'is_service_default', COALESCE(g.is_service_default, FALSE)
  ) INTO v_result
  FROM public.stores s
  LEFT JOIN public.business_types bt ON bt.code = s.business_type
  LEFT JOIN public.business_group_templates g ON g.group_code = bt.group_code
  WHERE s.id = v_store;
  RETURN v_result;
END;
$$;

-- ── 9. Template kategori ───────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.apply_business_template(
  p_store_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := COALESCE(p_store_id, public.current_store_id());
  v_business_type TEXT;
  v_organization UUID;
  v_group TEXT;
  v_product_added INTEGER := 0;
  v_expense_added INTEGER := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch tidak ditemukan' USING ERRCODE = '42501';
  END IF;
  IF NOT public.has_store_permission(v_store, 'store.settings') THEN
    RAISE EXCEPTION 'Akses ditolak: izin pengaturan toko diperlukan'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_type, s.organization_id
  INTO v_business_type, v_organization
  FROM public.stores s
  WHERE s.id = v_store;

  IF v_business_type IS NULL THEN
    RAISE EXCEPTION 'Jenis usaha belum diisi' USING ERRCODE = '23514';
  END IF;

  SELECT bt.group_code INTO v_group
  FROM public.business_types bt
  WHERE bt.code = v_business_type;
  v_group := COALESCE(v_group, 'other');

  INSERT INTO public.product_categories (organization_id, name)
  SELECT v_organization, tp.name
  FROM public.business_template_product_categories tp
  WHERE tp.group_code = v_group
  ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING;
  GET DIAGNOSTICS v_product_added = ROW_COUNT;

  -- Indeks unik kategori pengeluaran bersifat case-sensitive, jadi varian
  -- huruf diperiksa sendiri sebelum menyisipkan.
  INSERT INTO public.expense_categories (store_id, name, is_default)
  SELECT v_store, te.name, TRUE
  FROM public.business_template_expense_categories te
  WHERE te.group_code = v_group
    AND NOT EXISTS (
      SELECT 1 FROM public.expense_categories ec
      WHERE ec.store_id = v_store
        AND lower(btrim(ec.name)) = lower(btrim(te.name))
    );
  GET DIAGNOSTICS v_expense_added = ROW_COUNT;

  RETURN jsonb_build_object(
    'business_group', v_group,
    'product_categories_added', v_product_added,
    'expense_categories_added', v_expense_added
  );
END;
$$;

-- ── 10. Simpan profil usaha ───────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.save_business_info(
  p_owner_name TEXT,
  p_business_name TEXT,
  p_business_type TEXT,
  p_province TEXT DEFAULT NULL,
  p_city TEXT DEFAULT NULL,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.assert_business_owner();
  v_before public.stores%ROWTYPE;
  v_code TEXT;
  v_owner_name TEXT := btrim(COALESCE(p_owner_name, ''));
  v_business_name TEXT := btrim(COALESCE(p_business_name, ''));
  v_province TEXT := NULLIF(btrim(COALESCE(p_province, '')), '');
  v_city TEXT := NULLIF(btrim(COALESCE(p_city, '')), '');
  v_address TEXT := NULLIF(btrim(COALESCE(p_address, '')), '');
  v_phone TEXT := NULLIF(btrim(COALESCE(p_phone, '')), '');
  v_changed TEXT[] := ARRAY[]::TEXT[];
  v_template JSONB;
BEGIN
  SELECT * INTO v_before
  FROM public.stores s
  WHERE s.id = v_store
  FOR UPDATE;

  IF v_before.onboarding_state = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai' USING ERRCODE = '23514';
  END IF;

  IF v_owner_name = '' THEN
    RAISE EXCEPTION 'Nama pemilik wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF length(v_owner_name) > 120 THEN
    RAISE EXCEPTION 'Nama pemilik maksimal 120 karakter' USING ERRCODE = '22023';
  END IF;
  IF v_business_name = '' THEN
    RAISE EXCEPTION 'Nama usaha wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF length(v_business_name) > 120 THEN
    RAISE EXCEPTION 'Nama usaha maksimal 120 karakter' USING ERRCODE = '22023';
  END IF;
  IF NULLIF(btrim(COALESCE(p_business_type, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Jenis usaha wajib dipilih' USING ERRCODE = '22023';
  END IF;

  v_code := public.canonical_business_type_code(btrim(p_business_type));
  IF NOT EXISTS (
    SELECT 1 FROM public.business_types bt
    WHERE bt.code = v_code AND bt.is_active
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  IF p_province IS NOT NULL AND btrim(p_province) = '' THEN
    RAISE EXCEPTION 'Provinsi tidak boleh hanya berisi spasi'
      USING ERRCODE = '22023';
  END IF;
  IF length(COALESCE(v_province, '')) > 100 THEN
    RAISE EXCEPTION 'Provinsi maksimal 100 karakter' USING ERRCODE = '22023';
  END IF;
  IF p_city IS NOT NULL AND btrim(p_city) = '' THEN
    RAISE EXCEPTION 'Kota atau kabupaten tidak boleh hanya berisi spasi'
      USING ERRCODE = '22023';
  END IF;
  IF length(COALESCE(v_city, '')) > 100 THEN
    RAISE EXCEPTION 'Kota atau kabupaten maksimal 100 karakter'
      USING ERRCODE = '22023';
  END IF;

  IF v_before.name IS DISTINCT FROM v_business_name THEN
    v_changed := array_append(v_changed, 'name');
  END IF;
  IF v_before.business_type IS DISTINCT FROM v_code THEN
    v_changed := array_append(v_changed, 'business_type');
  END IF;
  IF v_before.address IS DISTINCT FROM v_address THEN
    v_changed := array_append(v_changed, 'address');
  END IF;
  IF v_before.phone IS DISTINCT FROM v_phone THEN
    v_changed := array_append(v_changed, 'phone');
  END IF;
  IF v_before.province IS DISTINCT FROM v_province THEN
    v_changed := array_append(v_changed, 'province');
  END IF;
  IF v_before.city IS DISTINCT FROM v_city THEN
    v_changed := array_append(v_changed, 'city');
  END IF;

  UPDATE public.profiles
  SET full_name = v_owner_name
  WHERE id = v_actor;

  UPDATE public.stores
  SET name = v_business_name,
      business_type = v_code,
      province = v_province,
      city = v_city,
      address = v_address,
      phone = v_phone,
      onboarding_state = CASE
        WHEN onboarding_state IN ('needs_business_type', 'needs_business_profile')
          THEN 'needs_initial_sync'
        ELSE onboarding_state
      END,
      updated_at = timezone('utc'::text, now())
  WHERE id = v_store;

  UPDATE public.organizations
  SET name = v_business_name,
      updated_at = timezone('utc'::text, now())
  WHERE id = v_before.organization_id
    AND name IS DISTINCT FROM v_business_name;

  v_template := public.apply_business_template(v_store);

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'onboarding.business_info_saved', 'store', v_store,
    jsonb_build_object(
      'business_type_code', v_code,
      'keys_changed', to_jsonb(v_changed),
      'template', jsonb_build_object(
        'product_categories_added', v_template->'product_categories_added',
        'expense_categories_added', v_template->'expense_categories_added'
      )
    )
  );

  RETURN public.get_business_onboarding();
END;
$$;

-- ── 11. Simpan pengaturan awal ────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.save_initial_settings(
  p_inventory_enabled BOOLEAN,
  p_tax_enabled BOOLEAN,
  p_tax_rate NUMERIC DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.assert_business_owner();
  v_business_type TEXT;
  v_state TEXT;
BEGIN
  SELECT s.business_type, s.onboarding_state
  INTO v_business_type, v_state
  FROM public.stores s
  WHERE s.id = v_store
  FOR UPDATE;

  IF v_business_type IS NULL THEN
    RAISE EXCEPTION 'Jenis usaha belum diisi' USING ERRCODE = '23514';
  END IF;
  IF v_state = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai' USING ERRCODE = '23514';
  END IF;
  IF p_tax_rate IS NOT NULL AND (p_tax_rate < 0 OR p_tax_rate > 100) THEN
    RAISE EXCEPTION 'Tarif pajak harus antara 0 dan 100'
      USING ERRCODE = '22023';
  END IF;
  IF p_tax_rate IS NOT NULL AND round(p_tax_rate, 2) <> p_tax_rate THEN
    RAISE EXCEPTION 'Tarif pajak maksimal 2 desimal' USING ERRCODE = '22023';
  END IF;

  UPDATE public.stores
  SET inventory_enabled = COALESCE(p_inventory_enabled, FALSE),
      tax_enabled = COALESCE(p_tax_enabled, FALSE),
      tax_rate = COALESCE(p_tax_rate, 0),
      updated_at = timezone('utc'::text, now())
  WHERE id = v_store;

  RETURN public.get_business_onboarding();
END;
$$;

-- ── 12. RPC lama yang tetap melayani build lama ───────────────────────────

CREATE OR REPLACE FUNCTION public.save_business_type(p_business_type TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
  v_code TEXT;
BEGIN
  v_code := public.canonical_business_type_code(
    NULLIF(btrim(COALESCE(p_business_type, '')), '')
  );
  IF v_code IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.business_types bt WHERE bt.code = v_code
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;
  IF (SELECT onboarding_state FROM public.stores WHERE id = v_store) = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai' USING ERRCODE = '23514';
  END IF;
  UPDATE public.stores
  SET business_type = v_code,
      onboarding_state = 'needs_business_profile',
      updated_at = NOW()
  WHERE id = v_store;
  RETURN public.get_business_onboarding();
END;
$$;

CREATE OR REPLACE FUNCTION public.save_business_profile(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_years_in_business TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.assert_verified_owner();
BEGIN
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama usaha wajib diisi' USING ERRCODE = '22023';
  END IF;
  IF (SELECT business_type FROM public.stores WHERE id = v_store) IS NULL THEN
    RAISE EXCEPTION 'Pilih jenis usaha terlebih dahulu' USING ERRCODE = '23514';
  END IF;
  IF (SELECT onboarding_state FROM public.stores WHERE id = v_store) = 'ready' THEN
    RAISE EXCEPTION 'Onboarding sudah selesai' USING ERRCODE = '23514';
  END IF;
  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      years_in_business = NULLIF(btrim(COALESCE(p_years_in_business, '')), ''),
      onboarding_state = 'needs_initial_sync',
      updated_at = NOW()
  WHERE id = v_store;
  PERFORM public.apply_business_template(v_store);
  RETURN public.get_business_onboarding();
END;
$$;

-- ── 13. Cabang: terima kode lama dan baru ─────────────────────────────────

CREATE OR REPLACE FUNCTION public.create_branch(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_current UUID := public.current_store_id();
  v_organization UUID;
  v_owner UUID;
  v_code TEXT;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  v_code := public.canonical_business_type_code(
    NULLIF(btrim(COALESCE(p_business_type, '')), '')
  );
  IF v_code IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.business_types bt WHERE bt.code = v_code
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = v_current;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  SELECT om.user_id INTO v_owner
  FROM public.organization_members om
  WHERE om.organization_id = v_organization
    AND om.role = 'owner'
    AND om.is_active
  ORDER BY om.created_at, om.user_id
  LIMIT 1;

  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'Owner organisasi tidak ditemukan' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.stores (
    name, owner_id, organization_id, address, phone, business_type,
    inventory_enabled, onboarding_state, onboarding_completed_at, is_active
  )
  VALUES (
    btrim(p_name), v_owner, v_organization,
    NULLIF(btrim(COALESCE(p_address, '')), ''),
    NULLIF(btrim(COALESCE(p_phone, '')), ''),
    v_code, COALESCE(p_inventory_enabled, FALSE),
    'ready', timezone('utc'::text, now()), TRUE
  )
  RETURNING * INTO v_branch;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_branch.id, v_actor, 'branch.created', 'store', v_branch.id,
    jsonb_build_object(
      'organization_id', v_organization,
      'business_type_code', v_code
    )
  );

  PERFORM public.apply_business_template(v_branch.id);

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'is_active', v_branch.is_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_branch_profile(
  p_store_id UUID,
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
  v_actor_role TEXT;
  v_code TEXT;
  v_branch public.stores%ROWTYPE;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  SELECT s.organization_id INTO v_organization
  FROM public.stores s
  WHERE s.id = p_store_id;

  v_actor_role := public.organization_role_of(v_organization, v_actor);
  IF v_organization IS NULL
     OR COALESCE(v_actor_role, '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama branch wajib diisi' USING ERRCODE = '22023';
  END IF;
  v_code := public.canonical_business_type_code(
    NULLIF(btrim(COALESCE(p_business_type, '')), '')
  );
  IF v_code IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.business_types bt WHERE bt.code = v_code
  ) THEN
    RAISE EXCEPTION 'Jenis usaha tidak valid' USING ERRCODE = '22023';
  END IF;

  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      business_type = v_code,
      inventory_enabled = COALESCE(p_inventory_enabled, FALSE),
      updated_at = timezone('utc'::text, now())
  WHERE id = p_store_id
  RETURNING * INTO v_branch;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    p_store_id, v_actor, 'branch.profile_updated', 'store', p_store_id,
    jsonb_build_object(
      'actor_role', v_actor_role,
      'name', v_branch.name,
      'is_active', v_branch.is_active
    )
  );

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'address', v_branch.address,
    'phone', v_branch.phone,
    'business_type', v_branch.business_type,
    'inventory_enabled', v_branch.inventory_enabled,
    'is_active', v_branch.is_active
  );
END;
$$;

-- ── 14. RPC baca yang dipakai build lama dan baru ─────────────────────────

DROP FUNCTION IF EXISTS public.list_authorized_branches();

CREATE FUNCTION public.list_authorized_branches()
RETURNS TABLE (
  id UUID,
  organization_id UUID,
  organization_name TEXT,
  name TEXT,
  address TEXT,
  phone TEXT,
  business_type TEXT,
  business_type_code TEXT,
  inventory_enabled BOOLEAN,
  is_active BOOLEAN,
  role TEXT,
  is_current BOOLEAN,
  can_manage BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT
    s.id,
    s.organization_id,
    o.name,
    s.name,
    s.address,
    s.phone,
    public.legacy_business_type_code(s.business_type),
    s.business_type,
    s.inventory_enabled,
    s.is_active,
    public.store_role_of(s.id, auth.uid()),
    s.id = public.current_store_id(),
    public.organization_role_of(s.organization_id, auth.uid()) IN ('owner', 'admin')
  FROM public.stores s
  LEFT JOIN public.organizations o ON o.id = s.organization_id
  WHERE auth.uid() IS NOT NULL
    AND public.can_access_store(s.id, auth.uid())
  ORDER BY (s.id = public.current_store_id()) DESC, s.name, s.id;
$$;

CREATE OR REPLACE FUNCTION public.get_business_onboarding()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_actor AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Email belum diverifikasi' USING ERRCODE = '42501';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch aktif tidak tersedia' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'profile_id', p.id,
    'full_name', p.full_name,
    'email', p.email,
    'store_id', s.id,
    'store_name', s.name,
    'organization_id', s.organization_id,
    'business_type', public.legacy_business_type_code(s.business_type),
    'business_type_code', s.business_type,
    'province', s.province,
    'city', s.city,
    'address', s.address,
    'phone', s.phone,
    'years_in_business', s.years_in_business,
    'onboarding_state', s.onboarding_state,
    'onboarding_completed_at', s.onboarding_completed_at
  ) INTO v_result
  FROM public.profiles p
  JOIN public.stores s ON s.id = v_store
  WHERE p.id = v_actor;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'Profil branch tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  RETURN v_result;
END;
$$;

-- ── 15. Pembersih akun tak terverifikasi (P-02) ───────────────────────────

CREATE OR REPLACE FUNCTION public.list_stale_unverified_accounts(
  p_min_age_days INTEGER DEFAULT 7
)
RETURNS TABLE (
  user_id UUID,
  email_masked TEXT,
  created_at TIMESTAMPTZ,
  reason TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_days INTEGER := GREATEST(COALESCE(p_min_age_days, 7), 1);
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
BEGIN
  IF auth.uid() IS NOT NULL
     AND v_jwt_role <> 'service_role'
     AND COALESCE(current_setting('role', true), '') <> 'service_role' THEN
    RAISE EXCEPTION 'Hanya service_role yang boleh membaca daftar ini'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    u.id,
    CASE
      WHEN COALESCE(u.email, '') = '' THEN NULL
      ELSE substr(split_part(u.email, '@', 1), 1, 2)
        || '***@' || split_part(u.email, '@', 2)
    END,
    u.created_at,
    'email belum diverifikasi'
  FROM auth.users u
  WHERE u.email_confirmed_at IS NULL
    AND u.created_at < now() - make_interval(days => v_days)
    AND COALESCE(u.email, '') NOT ILIKE '%@etoong.internal'
    AND COALESCE(u.raw_app_meta_data->>'is_internal', '') <> 'true'
    AND NOT EXISTS (
      SELECT 1 FROM public.transactions t WHERE t.cashier_id = u.id OR t.voided_by = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.cash_shifts cs
      WHERE cs.opened_by = u.id OR cs.closed_by = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.registered_devices rd WHERE rd.created_by = u.id OR rd.revoked_by = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.employees e WHERE e.user_id = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.saved_orders so WHERE so.created_by = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.saved_order_sync_operations so WHERE so.user_id = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.user_pins up WHERE up.user_id = u.id
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.legacy_account_repair_issues l
      WHERE l.auth_user_id = u.id
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.organizations o
      WHERE o.created_by = u.id
        AND (
          o.id <> u.id
          OR EXISTS (
            SELECT 1 FROM public.stores s
            WHERE s.organization_id = o.id AND s.owner_id IS DISTINCT FROM u.id
          )
          OR EXISTS (
            SELECT 1 FROM public.organization_members om
            WHERE om.organization_id = o.id AND om.user_id <> u.id
          )
          OR EXISTS (SELECT 1 FROM public.product_categories pc WHERE pc.organization_id = o.id)
          OR EXISTS (SELECT 1 FROM public.employees e WHERE e.organization_id = o.id)
          OR EXISTS (SELECT 1 FROM public.attendance_records a WHERE a.organization_id = o.id)
          OR EXISTS (
            SELECT 1 FROM public.financial_ledger_entries fl WHERE fl.organization_id = o.id
          )
        )
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.stores s
      WHERE s.owner_id = u.id
        AND (
          EXISTS (SELECT 1 FROM public.products p WHERE p.store_id = s.id)
          OR EXISTS (SELECT 1 FROM public.transactions t WHERE t.store_id = s.id)
          OR EXISTS (SELECT 1 FROM public.cash_shifts cs WHERE cs.store_id = s.id)
          OR EXISTS (SELECT 1 FROM public.attendance_records a WHERE a.store_id = s.id)
          OR EXISTS (SELECT 1 FROM public.saved_orders so WHERE so.store_id = s.id)
          OR EXISTS (
            SELECT 1 FROM public.saved_order_sync_operations so WHERE so.store_id = s.id
          )
          OR EXISTS (SELECT 1 FROM public.suppliers sp WHERE sp.store_id = s.id)
          OR EXISTS (
            SELECT 1 FROM public.profiles p WHERE p.store_id = s.id AND p.id <> u.id
          )
          OR EXISTS (
            SELECT 1 FROM public.registers r
            WHERE r.store_id = s.id AND (
              r.id <> s.id OR r.code <> 'REG-01' OR r.name <> 'Kasir Utama'
              OR NOT r.is_active OR r.created_by IS DISTINCT FROM u.id
            )
          )
          OR EXISTS (
            SELECT 1 FROM public.rpc_idempotency ri WHERE ri.store_id = s.id
          )
          OR EXISTS (
            SELECT 1 FROM public.store_members m
            WHERE m.store_id = s.id AND m.user_id <> u.id
          )
          OR EXISTS (
            SELECT 1 FROM public.organization_members om
            WHERE om.organization_id = s.organization_id AND om.user_id <> u.id
          )
          OR EXISTS (
            SELECT 1 FROM public.daily_expenses de WHERE de.store_id = s.id
          )
          OR EXISTS (
            SELECT 1 FROM public.purchase_invoices pi WHERE pi.store_id = s.id
          )
          OR EXISTS (
            SELECT 1 FROM public.stock_opname_sessions so WHERE so.store_id = s.id
          )
          OR EXISTS (
            SELECT 1 FROM public.employees e WHERE e.store_id = s.id
          )
          OR EXISTS (
            SELECT 1 FROM public.registered_devices rd WHERE rd.store_id = s.id
          )
          OR EXISTS (
            SELECT 1 FROM public.financial_ledger_entries fl
            WHERE fl.store_id = s.id
          )
        )
    )
  ORDER BY u.created_at, u.id;
END;
$$;

-- Keep operational RESTRICT FKs. Only an eligible delete can dismantle the
-- default register and personal organization that signup created.
CREATE OR REPLACE FUNCTION public.cleanup_stale_signup_before_auth_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF OLD.created_at IS NULL OR OLD.created_at >= now() - INTERVAL '1 day' THEN
    RETURN OLD;
  END IF;

  -- Lock FK parents before rechecking so new references cannot race cleanup.
  PERFORM 1 FROM public.profiles p WHERE p.id = OLD.id FOR UPDATE;
  PERFORM 1 FROM public.organizations o WHERE o.created_by = OLD.id ORDER BY o.id FOR UPDATE;
  PERFORM 1 FROM public.stores s WHERE s.owner_id = OLD.id ORDER BY s.id FOR UPDATE;
  PERFORM 1 FROM public.registers r
  JOIN public.stores s ON s.id = r.store_id
  WHERE s.owner_id = OLD.id ORDER BY r.id FOR UPDATE OF r;

  IF NOT EXISTS (
    SELECT 1 FROM public.list_stale_unverified_accounts(1) c WHERE c.user_id = OLD.id
  ) THEN
    RETURN OLD;
  END IF;

  DELETE FROM public.registers r
  USING public.stores s
  WHERE s.owner_id = OLD.id AND r.store_id = s.id AND r.id = s.id;

  UPDATE public.profiles p SET store_id = NULL
  FROM public.stores s
  WHERE p.id = OLD.id AND p.store_id = s.id AND s.owner_id = OLD.id;

  DELETE FROM public.stores s WHERE s.owner_id = OLD.id;
  DELETE FROM public.organizations o WHERE o.id = OLD.id AND o.created_by = OLD.id;
  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_stale_signup_before_auth_delete()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE TRIGGER trg_cleanup_stale_signup
  BEFORE DELETE ON auth.users
  FOR EACH ROW WHEN (OLD.email_confirmed_at IS NULL)
  EXECUTE FUNCTION public.cleanup_stale_signup_before_auth_delete();

-- ── 16. Hak eksekusi ──────────────────────────────────────────────────────

REVOKE ALL ON FUNCTION public.assert_business_owner() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_business_types() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_store_setup_defaults() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.apply_business_template(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_business_info(
  TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_initial_settings(
  BOOLEAN, BOOLEAN, NUMERIC
) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_stale_unverified_accounts(INTEGER)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.list_authorized_branches() FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.list_business_types() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_store_setup_defaults() TO authenticated;
GRANT EXECUTE ON FUNCTION public.apply_business_template(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_business_info(
  TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_initial_settings(
  BOOLEAN, BOOLEAN, NUMERIC
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_stale_unverified_accounts(INTEGER)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.list_authorized_branches() TO authenticated;

-- ================= migrations/20261123000000_phase2_19_product_lifecycle.sql =================

DO $$
DECLARE
  v_table text;
  v_mirrors bigint;
  v_refs text[];
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'products', 'product_categories', 'stores', 'store_activity_log',
    'store_role_permissions', 'transactions', 'transaction_items',
    'stock_movements', 'purchase_invoice_items', 'goods_receipt_items',
    'stock_opname_items', 'saved_orders'
  ]
  LOOP
    IF to_regclass('public.' || v_table) IS NULL THEN
      RAISE EXCEPTION 'PK-08: tabel public.% tidak ditemukan.', v_table;
    END IF;
  END LOOP;
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.products'::regclass AND tgname = 'sync_product_category'
      AND tgenabled = 'O' AND NOT tgisinternal
  ) OR to_regprocedure('public.require_store_permission(uuid,text)') IS NULL THEN
    RAISE EXCEPTION 'PK-08: trigger kategori atau fungsi izin dari migration lama tidak tersedia.';
  END IF;
  SELECT array_agg(format('%s:%s:%s:%s', c.relname, a.attname, dst.attname, fk.confdeltype)
                   ORDER BY c.relname, a.attname)
    INTO v_refs
  FROM pg_constraint fk
  JOIN pg_class c ON c.oid = fk.conrelid
  JOIN pg_attribute a ON a.attrelid = fk.conrelid AND a.attnum = fk.conkey[1]
  JOIN pg_attribute dst ON dst.attrelid = fk.confrelid AND dst.attnum = fk.confkey[1]
  WHERE fk.contype = 'f' AND fk.confrelid = 'public.products'::regclass
    AND cardinality(fk.conkey) = 1 AND c.relnamespace = 'public'::regnamespace;
  IF v_refs IS DISTINCT FROM ARRAY[
    'goods_receipt_items:product_id:id:r', 'purchase_invoice_items:product_id:id:r',
    'stock_movements:product_id:id:r', 'stock_opname_items:product_id:id:r',
    'transaction_items:product_id:id:n'
  ] OR (SELECT count(*) FROM pg_constraint
        WHERE contype = 'f' AND confrelid = 'public.products'::regclass) <> 5 THEN
    RAISE EXCEPTION 'PK-08: daftar atau aksi FK ke products berbeda dari rancangan: %.', v_refs;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.products p
    JOIN public.product_categories c ON c.id = p.category_id
    LEFT JOIN public.stores s ON s.id = p.store_id
    WHERE s.organization_id IS DISTINCT FROM c.organization_id
  ) THEN
    RAISE EXCEPTION 'PK-08: ada produk dengan kategori dari organisasi lain.';
  END IF;
  SELECT count(*) INTO v_mirrors
  FROM public.products p JOIN public.product_categories c ON c.id = p.category_id
  WHERE p.category IS DISTINCT FROM c.name;
  RAISE NOTICE 'PK-08: % produk memiliki teks kategori lama yang berbeda; tidak diubah.', v_mirrors;
END
$$;

INSERT INTO public.store_role_permissions (role, permission)
VALUES ('owner', 'products.delete'), ('manager', 'products.delete')
ON CONFLICT DO NOTHING;

CREATE OR REPLACE FUNCTION public.pk08_category_name(p_name text)
RETURNS text LANGUAGE plpgsql IMMUTABLE SET search_path = pg_catalog, public AS $$
DECLARE
  v_name text := regexp_replace(coalesce(p_name, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g');
BEGIN
  IF v_name = '' THEN
    RAISE EXCEPTION 'Nama kategori wajib diisi.' USING ERRCODE = '23514';
  ELSIF char_length(v_name) > 80 THEN
    RAISE EXCEPTION 'Nama kategori paling banyak 80 karakter.' USING ERRCODE = '23514';
  ELSIF v_name ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION 'Nama kategori harus ditulis dalam satu baris.' USING ERRCODE = '23514';
  END IF;
  RETURN v_name;
END
$$;

CREATE OR REPLACE FUNCTION public.pk08_audit_category(
  p_store uuid, p_category public.product_categories, p_action text, p_detail jsonb
)
RETURNS void LANGUAGE sql SET search_path = pg_catalog, public AS $$
  INSERT INTO public.store_activity_log(store_id, actor_id, action, target_type, target_id, detail)
  SELECT p_store, auth.uid(), p_action, 'product_category', p_category.id,
         p_detail || jsonb_build_object(
           'organization_id', p_category.organization_id,
           'product_count', count(p.id),
           'branch_count', count(DISTINCT p.store_id)
         )
  FROM public.products p
  WHERE p.category_id = p_category.id
$$;

CREATE OR REPLACE FUNCTION public.create_product_category_v1(p_name text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := public.current_store_id();
  v_org uuid;
  v_row public.product_categories%ROWTYPE;
BEGIN
  PERFORM public.require_store_permission(v_store, 'products.manage');
  SELECT organization_id INTO v_org FROM public.stores WHERE id = v_store;
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'Organisasi cabang tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;
  INSERT INTO public.product_categories (organization_id, name)
  VALUES (v_org, public.pk08_category_name(p_name))
  ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING
  RETURNING * INTO v_row;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Nama kategori sudah dipakai.' USING ERRCODE = '23505';
  END IF;
  PERFORM public.pk08_audit_category(v_store, v_row, 'product_category.created',
    jsonb_build_object('name', v_row.name));
  RETURN jsonb_build_object('id', v_row.id, 'name', v_row.name, 'is_active', v_row.is_active);
END
$$;

CREATE OR REPLACE FUNCTION public.rename_product_category_v1(p_category_id uuid, p_name text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := public.current_store_id();
  v_row public.product_categories%ROWTYPE;
  v_name text;
  v_old_name text;
  v_constraint text;
BEGIN
  PERFORM public.require_store_permission(v_store, 'products.manage');
  SELECT c.* INTO v_row
  FROM public.product_categories c
  JOIN public.stores s ON s.organization_id = c.organization_id
  WHERE c.id = p_category_id AND s.id = v_store
  FOR UPDATE OF c;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kategori produk tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;
  v_name := public.pk08_category_name(p_name);
  v_old_name := v_row.name;
  IF v_name IS DISTINCT FROM v_old_name THEN
    BEGIN
      UPDATE public.product_categories SET name = v_name WHERE id = v_row.id
        RETURNING * INTO v_row;
    EXCEPTION WHEN unique_violation THEN
      GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
      IF v_constraint IS DISTINCT FROM 'idx_product_categories_org_name_unique' THEN RAISE; END IF;
      RAISE EXCEPTION 'Nama kategori sudah dipakai.' USING ERRCODE = '23505';
    END;
    UPDATE public.products p SET category = v_name
    FROM public.stores s
    WHERE p.category_id = v_row.id AND p.store_id = s.id
      AND s.organization_id = v_row.organization_id AND p.category IS DISTINCT FROM v_name;
    PERFORM public.pk08_audit_category(v_store, v_row, 'product_category.renamed',
      jsonb_build_object('old_name', v_old_name, 'name', v_name));
  END IF;
  RETURN jsonb_build_object('id', v_row.id, 'name', v_row.name, 'is_active', v_row.is_active);
END
$$;

CREATE OR REPLACE FUNCTION public.set_product_category_active_v1(p_category_id uuid, p_is_active boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := public.current_store_id();
  v_row public.product_categories%ROWTYPE;
BEGIN
  PERFORM public.require_store_permission(v_store, 'products.manage');
  IF p_is_active IS NULL THEN
    RAISE EXCEPTION 'Pilih status kategori.' USING ERRCODE = '23514';
  END IF;
  SELECT c.* INTO v_row
  FROM public.product_categories c
  JOIN public.stores s ON s.organization_id = c.organization_id
  WHERE c.id = p_category_id AND s.id = v_store
  FOR UPDATE OF c;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kategori produk tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;
  IF v_row.is_active IS DISTINCT FROM p_is_active THEN
    UPDATE public.product_categories SET is_active = p_is_active WHERE id = v_row.id
      RETURNING * INTO v_row;
    PERFORM public.pk08_audit_category(v_store, v_row,
      CASE WHEN p_is_active THEN 'product_category.reactivated' ELSE 'product_category.deactivated' END,
      jsonb_build_object('name', v_row.name, 'is_active', p_is_active));
  END IF;
  RETURN jsonb_build_object('id', v_row.id, 'name', v_row.name, 'is_active', v_row.is_active);
END
$$;

CREATE OR REPLACE FUNCTION public.list_product_categories_v1()
RETURNS TABLE(id uuid, name text, is_active boolean, product_count bigint)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog, public AS $$
  SELECT c.id, c.name, c.is_active, count(p.id)
  FROM public.stores s
  JOIN public.product_categories c ON c.organization_id = s.organization_id
  LEFT JOIN public.products p ON p.category_id = c.id AND p.store_id = s.id
  WHERE s.id = public.current_store_id()
  GROUP BY c.id
  ORDER BY lower(c.name), c.id
$$;

CREATE OR REPLACE FUNCTION public.sync_product_category()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := coalesce(NEW.store_id, public.current_store_id());
  v_org uuid;
  v_row public.product_categories%ROWTYPE;
  v_name text;
  v_inserted boolean;
  v_old_category uuid;
BEGIN
  SELECT organization_id INTO v_org FROM public.stores WHERE id = v_store;
  IF TG_OP = 'UPDATE' AND NEW.store_id IS NOT DISTINCT FROM OLD.store_id THEN
    v_old_category := OLD.category_id;
  END IF;
  IF NEW.category_id IS NOT NULL THEN
    SELECT * INTO v_row FROM public.product_categories WHERE id = NEW.category_id FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Kategori produk tidak ditemukan.' USING ERRCODE = 'P0002';
    ELSIF v_row.organization_id IS DISTINCT FROM v_org THEN
      RAISE EXCEPTION 'Kategori produk bukan milik organisasi toko ini.' USING ERRCODE = '23514';
    END IF;
    IF TG_OP = 'UPDATE' AND NEW.category_id = v_old_category
      AND NEW.category IS DISTINCT FROM OLD.category
      AND lower(regexp_replace(coalesce(NEW.category, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g'))
        IS DISTINCT FROM lower(btrim(v_row.name)) THEN
      v_row := NULL;
    END IF;
  END IF;
  IF v_row.id IS NULL THEN
    v_name := public.pk08_category_name(NEW.category);
    IF v_org IS NULL THEN
      NEW.category := v_name;
      RETURN NEW;
    END IF;
    SELECT * INTO v_row FROM public.product_categories
    WHERE organization_id = v_org AND lower(btrim(name)) = lower(v_name)
    FOR SHARE;
    IF NOT FOUND THEN
      INSERT INTO public.product_categories (organization_id, name)
      VALUES (v_org, v_name)
      ON CONFLICT (organization_id, lower(btrim(name))) DO NOTHING
      RETURNING * INTO v_row;
      v_inserted := FOUND;
      IF NOT v_inserted THEN
        SELECT * INTO v_row FROM public.product_categories
        WHERE organization_id = v_org AND lower(btrim(name)) = lower(v_name)
        FOR SHARE;
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Nama kategori baru saja berubah. Coba lagi.' USING ERRCODE = '40001';
        END IF;
      ELSIF auth.uid() IS NOT NULL THEN
        PERFORM public.pk08_audit_category(v_store, v_row, 'product_category.created',
          jsonb_build_object('name', v_name));
      END IF;
    END IF;
  END IF;
  IF NOT v_row.is_active AND v_row.id IS DISTINCT FROM v_old_category THEN
    RAISE EXCEPTION 'Kategori ini nonaktif. Pilih kategori lain atau aktifkan kembali.'
      USING ERRCODE = '23514';
  END IF;
  NEW.category_id := v_row.id;
  NEW.category := v_row.name;
  RETURN NEW;
END
$$;

CREATE OR REPLACE FUNCTION public.pk08_guard_product_status()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF (TG_OP = 'INSERT' AND NEW.is_active IS NOT FALSE)
     OR (TG_OP = 'UPDATE' AND NEW.is_active IS NOT DISTINCT FROM OLD.is_active) THEN
    RETURN NEW;
  END IF;
  IF auth.uid() IS NOT NULL THEN
    PERFORM public.require_store_permission(NEW.store_id, 'products.delete');
    INSERT INTO public.store_activity_log(store_id, actor_id, action, target_type, target_id, detail)
    VALUES (NEW.store_id, auth.uid(),
      CASE WHEN NEW.is_active THEN 'product.reactivated' ELSE 'product.deactivated' END,
      'product', NEW.id, jsonb_build_object('name', NEW.name));
  END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_pk08_guard_product_status ON public.products;
CREATE TRIGGER trg_pk08_guard_product_status BEFORE INSERT OR UPDATE OF is_active ON public.products
FOR EACH ROW EXECUTE FUNCTION public.pk08_guard_product_status();

CREATE OR REPLACE FUNCTION public.pk08_require_active_product()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_active boolean;
BEGIN
  SELECT p.is_active INTO v_active
  FROM public.products p
  JOIN public.transactions t ON t.store_id = p.store_id
  WHERE p.id = NEW.product_id AND t.id = NEW.transaction_id
  FOR SHARE OF p;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Produk tidak tersedia. Keluarkan dari keranjang.' USING ERRCODE = 'P0002';
  ELSIF NOT v_active THEN
    RAISE EXCEPTION 'Produk ini nonaktif. Keluarkan dari keranjang.'
      USING ERRCODE = '23514', DETAIL = 'PK08_PRODUCT_INACTIVE:' || NEW.product_id::text;
  END IF;
  RETURN NEW;
END
$$;

DROP TRIGGER IF EXISTS trg_pk08_require_active_product ON public.transaction_items;
CREATE TRIGGER trg_pk08_require_active_product BEFORE INSERT ON public.transaction_items
FOR EACH ROW WHEN (NEW.product_id IS NOT NULL) EXECUTE FUNCTION public.pk08_require_active_product();

CREATE OR REPLACE FUNCTION public.delete_product_v1(p_product_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := public.current_store_id();
  v_product public.products%ROWTYPE;
BEGIN
  PERFORM public.require_store_permission(v_store, 'products.delete');
  SELECT * INTO v_product FROM public.products WHERE id = p_product_id AND store_id = v_store
    FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Produk tidak ditemukan di cabang ini.' USING ERRCODE = 'P0002';
  END IF;
  -- Check in a separate statement to see references committed while the lock waited.
  IF EXISTS (SELECT 1 FROM public.transaction_items WHERE product_id = p_product_id)
     OR EXISTS (SELECT 1 FROM public.stock_movements WHERE product_id = p_product_id)
     OR EXISTS (SELECT 1 FROM public.purchase_invoice_items WHERE product_id = p_product_id)
     OR EXISTS (SELECT 1 FROM public.goods_receipt_items WHERE product_id = p_product_id)
     OR EXISTS (SELECT 1 FROM public.stock_opname_items WHERE product_id = p_product_id)
     OR EXISTS (
       SELECT 1 FROM public.saved_orders so
       CROSS JOIN LATERAL jsonb_array_elements(
         CASE WHEN jsonb_typeof(so.items) = 'array' THEN so.items ELSE '[]'::jsonb END
       ) AS entry(item)
       WHERE so.store_id = v_store AND so.status NOT IN ('converted', 'cancelled')
         AND (lower(entry.item #>> '{product,id}') = p_product_id::text
           OR lower(entry.item ->> 'product_id') = p_product_id::text)
     ) THEN
    RAISE EXCEPTION 'Produk ini sudah pernah dipakai. Pilih Nonaktifkan.'
      USING ERRCODE = '23514', DETAIL = 'PK08_PRODUCT_IN_USE';
  END IF;
  DELETE FROM public.products WHERE id = p_product_id AND store_id = v_store;
  INSERT INTO public.store_activity_log(store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'product.deleted', 'product', p_product_id,
    jsonb_build_object('name', v_product.name));
  RETURN jsonb_build_object('id', p_product_id, 'name', v_product.name);
END
$$;

DROP POLICY IF EXISTS "Store managers can create product categories" ON public.product_categories;
DROP POLICY IF EXISTS "Store managers can update product categories" ON public.product_categories;
REVOKE INSERT, UPDATE, DELETE ON public.product_categories FROM PUBLIC, anon, authenticated;
REVOKE INSERT (id, organization_id, name, is_active, created_at, updated_at),
       UPDATE (id, organization_id, name, is_active, created_at, updated_at)
  ON public.product_categories FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "Store can delete products" ON public.products;
REVOKE DELETE ON public.products FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.pk08_category_name(text),
  public.pk08_audit_category(uuid, public.product_categories, text, jsonb),
  public.pk08_guard_product_status(), public.pk08_require_active_product(),
  public.sync_product_category()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.create_product_category_v1(text),
  public.rename_product_category_v1(uuid, text), public.set_product_category_active_v1(uuid, boolean),
  public.list_product_categories_v1(), public.delete_product_v1(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.create_product_category_v1(text),
  public.rename_product_category_v1(uuid, text), public.set_product_category_active_v1(uuid, boolean),
  public.list_product_categories_v1(), public.delete_product_v1(uuid)
TO authenticated;

-- ================= migrations/20261124000000_phase2_20_default_pin.sql =================

-- H1: PIN bawaan 123456.
--
-- Forward-only dan replay-safe.
--  * `user_pins.is_default` menandai PIN bawaan 123456. Baris lama tetap FALSE
--    (K2), tanpa backfill.
--  * PIN lemah ditolak saat orang memilih PIN baru. PIN bawaan 123456 hanya
--    dibuat oleh jalur server (Edge / ensure_owner_default_pin), bukan oleh
--    ketikan orang.
--  * Reset memakai 123456 bila PIN kosong dan selalu mewajibkan ganti (D9c).
--  * `pin_proofs` menyimpan used_default_pin dan store_id supaya penggunaan
--    PIN bawaan tercatat di log saat bukti dikonsumsi (D19c).

-- ── 1. Penanda PIN bawaan ───────────────────────────────────────────────────
ALTER TABLE public.user_pins
  ADD COLUMN IF NOT EXISTS is_default BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.pin_proofs
  ADD COLUMN IF NOT EXISTS used_default_pin BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.pin_proofs
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id) ON DELETE SET NULL;

-- ── 2. Pengaturan toko: tampilkan Owner di daftar PIN perangkat ─────────────
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS show_owner_in_pos BOOLEAN NOT NULL DEFAULT TRUE;

GRANT UPDATE (show_owner_in_pos) ON public.stores TO authenticated;

CREATE OR REPLACE FUNCTION public.log_store_show_owner_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.show_owner_in_pos IS DISTINCT FROM OLD.show_owner_in_pos THEN
    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      NEW.id, auth.uid(), 'store.settings_updated', 'store', NEW.id,
      jsonb_build_object(
        'changed', jsonb_build_array('show_owner_in_pos'),
        'old', jsonb_build_object('show_owner_in_pos', OLD.show_owner_in_pos),
        'new', jsonb_build_object('show_owner_in_pos', NEW.show_owner_in_pos)
      )
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS log_store_show_owner_change ON public.stores;
CREATE TRIGGER log_store_show_owner_change
  AFTER UPDATE ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.log_store_show_owner_change();

REVOKE ALL ON FUNCTION public.log_store_show_owner_change()
  FROM PUBLIC, anon, authenticated;

-- ── 3. Aturan PIN lemah ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_is_weak_pin(p_pin TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN FALSE
    WHEN p_pin ~ '^([0-9])\1{5}$' THEN TRUE
    ELSE (
      SELECT bool_and(
               substr(p_pin, i, 1)::INTEGER
                 - substr(p_pin, i - 1, 1)::INTEGER = 1
             )
             OR bool_and(
               substr(p_pin, i, 1)::INTEGER
                 - substr(p_pin, i - 1, 1)::INTEGER = -1
             )
      FROM generate_series(2, 6) AS i
    )
  END;
$$;

REVOKE ALL ON FUNCTION public.private_is_weak_pin(TEXT)
  FROM PUBLIC, anon, authenticated;

-- ── 4. Bukti PIN dan status ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_consume_pin_proof(
  p_user_id UUID,
  p_purpose TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_id UUID;
  v_default BOOLEAN;
  v_store UUID;
BEGIN
  WITH candidate AS (
    SELECT pp.id
    FROM public.pin_proofs pp
    WHERE pp.user_id = p_user_id
      AND pp.purpose = p_purpose
      AND pp.consumed_at IS NULL
      AND pp.expires_at > now()
    ORDER BY pp.expires_at
    LIMIT 1
    FOR UPDATE
  )
  UPDATE public.pin_proofs p
  SET consumed_at = now()
  FROM candidate c
  WHERE p.id = c.id
  RETURNING p.id, p.used_default_pin, p.store_id
  INTO v_id, v_default, v_store;

  IF v_id IS NULL THEN
    RAISE EXCEPTION 'Verifikasi PIN diperlukan' USING ERRCODE = '42501';
  END IF;

  -- Penanda D19c. Kegagalan menulis log tidak boleh menggagalkan aksi utama.
  IF COALESCE(v_default, FALSE) AND v_store IS NOT NULL THEN
    BEGIN
      INSERT INTO public.store_activity_log
        (store_id, actor_id, action, target_type, target_id, detail)
      VALUES (
        v_store, p_user_id, 'pin.default_used', 'user', p_user_id,
        jsonb_build_object(
          'used_default_pin', TRUE,
          'purpose', p_purpose
        )
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'Gagal mencatat pin.default_used (SQLSTATE %): %',
        SQLSTATE, SQLERRM;
    END;
  END IF;

  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_pin_status()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_hash TEXT;
  v_must BOOLEAN;
  v_locked TIMESTAMPTZ;
  v_default BOOLEAN;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT up.pin_hash, up.must_change, up.locked_until, up.is_default
  INTO v_hash, v_must, v_locked, v_default
  FROM public.user_pins up
  WHERE up.user_id = v_user;

  RETURN jsonb_build_object(
    'has_pin', COALESCE(v_hash IS NOT NULL AND v_hash <> '', FALSE),
    'must_change', COALESCE(v_must, FALSE),
    'is_default', COALESCE(v_default, FALSE),
    'locked_until', v_locked
  );
END;
$$;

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
  v_default BOOLEAN;
  v_store UUID;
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

    SELECT COALESCE(up.is_default, FALSE) INTO v_default
    FROM public.user_pins up
    WHERE up.user_id = v_user;

    v_store := public.current_store_id();

    UPDATE public.pin_proofs pp
    SET consumed_at = now()
    WHERE pp.user_id = v_user
      AND pp.purpose = p_purpose
      AND pp.consumed_at IS NULL;

    INSERT INTO public.pin_proofs
      (user_id, purpose, expires_at, used_default_pin, store_id)
    VALUES (v_user, p_purpose, now() + v_ttl, COALESCE(v_default, FALSE), v_store)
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

-- ── 5. PIN akun: pilih, ganti, pulihkan ─────────────────────────────────────
CREATE OR REPLACE FUNCTION public.set_my_pin(p_new_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.user_pins up
    WHERE up.user_id = v_user AND up.pin_hash <> ''
  ) THEN
    RAISE EXCEPTION 'PIN sudah ada. Gunakan ganti PIN' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    v_user,
    extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    FALSE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      is_default = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.change_my_pin(
  p_old_pin TEXT,
  p_new_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_check JSONB;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  v_check := public.private_check_pin('account', v_user, p_old_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.user_pins
  SET pin_hash = extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
      must_change = FALSE,
      is_default = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now()
  WHERE user_id = v_user;

  RETURN jsonb_build_object(
    'ok', TRUE, 'reason', NULL, 'remaining_attempts', 5, 'locked_until', NULL
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.recover_my_pin(p_new_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_claims JSONB;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  IF v_claims IS NULL OR NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
    WHERE amr->>'method' = 'password'
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        >= extract(epoch FROM now() - INTERVAL '15 minutes')
  ) THEN
    RAISE EXCEPTION 'Masuk ulang dengan kata sandi'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    v_user,
    extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    FALSE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      is_default = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

-- ── 6. Reset PIN akun: wajib ganti (D9c) ─────────────────────────────────────
CREATE OR REPLACE FUNCTION public.reset_user_pin(
  p_user_id UUID,
  p_new_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
  v_actor_role TEXT;
  v_target_role TEXT;
  v_pin TEXT := NULLIF(btrim(p_new_pin), '');
  v_is_default BOOLEAN := v_pin IS NULL;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_user_id = v_actor THEN
    RAISE EXCEPTION 'Gunakan ganti PIN untuk akun sendiri'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  v_actor_role := public.private_store_role_of(v_store, v_actor);
  v_target_role := public.private_store_role_of(v_store, p_user_id);

  IF v_target_role IS NULL THEN
    RAISE EXCEPTION 'Pengguna bukan anggota toko ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'PIN Pemilik hanya dapat dipulihkan sendiri'
      USING ERRCODE = '42501';
  END IF;
  IF v_actor_role = 'owner' THEN
    NULL;
  ELSIF v_actor_role = 'manager'
    AND v_target_role IN ('cashier', 'warehouse', 'staff') THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'Tidak berwenang mereset PIN pengguna ini'
      USING ERRCODE = '42501';
  END IF;

  IF NOT v_is_default AND v_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(v_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_user_id,
    extensions.crypt(COALESCE(v_pin, '123456'), extensions.gen_salt('bf', 10)),
    TRUE,
    v_is_default
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = TRUE,
      is_default = EXCLUDED.is_default,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  INSERT INTO public.store_activity_log
    (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (
    v_store, v_actor, 'reset_user_pin', 'user', p_user_id,
    jsonb_build_object('must_change', TRUE, 'is_default', v_is_default)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE, 'is_default', v_is_default);
END;
$$;

-- ── 7. Owner lama tanpa PIN ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.ensure_owner_default_pin()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_store UUID;
  v_has BOOLEAN;
  v_written INTEGER;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_store
  FROM public.stores s
  WHERE s.owner_id = v_user AND s.is_active
  ORDER BY (s.id = public.current_store_id()) DESC, s.created_at
  LIMIT 1;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Hanya Pemilik toko aktif yang dapat memakai PIN bawaan'
      USING ERRCODE = '42501';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.user_pins up
    WHERE up.user_id = v_user AND up.pin_hash <> ''
  ) INTO v_has;

  IF v_has THEN
    RETURN jsonb_build_object('ok', TRUE, 'created', FALSE);
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    v_user,
    extensions.crypt('123456', extensions.gen_salt('bf', 10)),
    FALSE,
    TRUE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      is_default = TRUE,
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now()
  WHERE public.user_pins.pin_hash = '';

  GET DIAGNOSTICS v_written = ROW_COUNT;
  IF v_written > 0 THEN
    INSERT INTO public.store_activity_log
      (store_id, actor_id, action, target_type, target_id)
    VALUES (v_store, v_user, 'pin.default_created', 'user', v_user);
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'created', v_written > 0);
END;
$$;

-- ── 8. PIN karyawan tanpa akun ──────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.create_employee(
  p_name TEXT,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_pin TEXT := NULLIF(btrim(COALESCE(p_pin, '')), '');
  v_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'Cabang tidak memiliki organisasi' USING ERRCODE = '23514';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama karyawan wajib diisi' USING ERRCODE = '23514';
  END IF;

  IF v_pin IS NULL THEN
    v_pin := '123456';
  ELSE
    IF v_pin !~ '^[0-9]{6}$' THEN
      RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
    END IF;
    IF public.private_is_weak_pin(v_pin) THEN
      RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  INSERT INTO public.employees
    (name, pin_hash, pin_must_change, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(v_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    TRUE,
    v_store,
    v_org
  )
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'employee.created', 'employee', v_id,
    jsonb_build_object('name', btrim(p_name), 'organization_id', v_org)
  );

  SELECT jsonb_build_object(
    'id', e.id,
    'name', e.name,
    'is_active', e.is_active,
    'created_at', e.created_at,
    'store_id', e.store_id,
    'organization_id', e.organization_id
  ) INTO v_result
  FROM public.employees e
  WHERE e.id = v_id;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
  v_pin TEXT := NULLIF(btrim(p_pin), '');
  v_is_default BOOLEAN := v_pin IS NULL;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  IF NOT v_is_default AND v_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(v_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(COALESCE(v_pin, '123456'), extensions.gen_salt('bf', 10)),
      pin_must_change = TRUE,
      pin_failed_count = 0,
      pin_locked_until = NULL
  WHERE e.id = p_employee_id
    AND e.organization_id = public.current_organization_id()
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan pada cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, v_actor, 'employee.pin_set', 'employee', p_employee_id,
    jsonb_build_object('must_change', TRUE, 'is_default', v_is_default)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE, 'is_default', v_is_default);
END;
$$;

-- ── 9. Akun karyawan: PIN awal dari Edge ────────────────────────────────────
DROP FUNCTION IF EXISTS public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT
);

CREATE OR REPLACE FUNCTION public.create_employee_account(
  p_actor            UUID,
  p_store_id         UUID,
  p_name             TEXT,
  p_role             TEXT,
  p_employee_id      UUID,
  p_auth_user_id     UUID,
  p_initial_pin_hash TEXT,
  p_is_default       BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name         TEXT := btrim(COALESCE(p_name, ''));
  v_role         TEXT := btrim(lower(COALESCE(p_role, '')));
  v_org          UUID;
  v_existing_uid UUID;
  v_actor_role   TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor, NULL, v_role);

  IF char_length(v_name) = 0 THEN
    RAISE EXCEPTION 'Nama karyawan tidak boleh kosong'
      USING ERRCODE = '23514';
  END IF;
  IF char_length(v_name) > 100 THEN
    RAISE EXCEPTION 'Nama karyawan maksimal 100 karakter'
      USING ERRCODE = '23514';
  END IF;

  IF v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '23514';
  END IF;

  SELECT e.user_id INTO v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF FOUND AND v_existing_uid = p_auth_user_id THEN
    RETURN jsonb_build_object(
      'employee_id', p_employee_id,
      'name', v_name,
      'role', v_role,
      'store_id', p_store_id,
      'must_change_pin', FALSE,
      'idempotent', TRUE
    );
  END IF;

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1 FROM public.store_members sm
    WHERE sm.user_id = p_auth_user_id
      AND sm.role = 'cashier'
      AND sm.is_active
      AND sm.store_id <> p_store_id
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  UPDATE public.profiles
  SET full_name = v_name,
      store_id  = p_store_id
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (p_store_id, p_auth_user_id, v_role, TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role       = EXCLUDED.role,
        is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  INSERT INTO public.employees
    (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, FALSE, NULL)
  ON CONFLICT (id) DO UPDATE
    SET user_id         = p_auth_user_id,
        name            = v_name,
        pin_must_change = FALSE,
        pin_hash        = NULL;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_auth_user_id,
    p_initial_pin_hash,
    FALSE,
    COALESCE(p_is_default, FALSE)
  )
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, TRUE)
  ON CONFLICT (employee_id, store_id) DO UPDATE
    SET is_active = TRUE;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.created', p_employee_id,
    jsonb_build_object(
      'name', v_name,
      'role', v_role,
      'actor_role', v_actor_role
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'role', v_role,
    'store_id', p_store_id,
    'must_change_pin', FALSE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN
) TO service_role;

DROP FUNCTION IF EXISTS public.link_employee_account(UUID, UUID, UUID, TEXT, UUID);

CREATE OR REPLACE FUNCTION public.link_employee_account(
  p_actor        UUID,
  p_employee_id  UUID,
  p_auth_user_id UUID,
  p_pin_hash     TEXT,
  p_store_id     UUID,
  p_is_default   BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_emp_name   TEXT;
  v_store_id   UUID;
  v_org        UUID;
  v_existing_uid UUID;
  v_actor_role TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.name, e.store_id, e.organization_id, e.user_id
  INTO v_emp_name, v_store_id, v_org, v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND OR v_store_id IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_existing_uid IS NOT NULL THEN
    PERFORM public.private_employee_admin_guard(
      p_store_id, p_actor, COALESCE(
        public.private_store_role_of(p_store_id, v_existing_uid),
        (SELECT sm.role FROM public.store_members sm
         WHERE sm.store_id = p_store_id AND sm.user_id = v_existing_uid)
      )
    );
    RETURN jsonb_build_object('already_linked', TRUE, 'employee_id', p_employee_id);
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  UPDATE public.profiles
  SET full_name = v_emp_name
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (v_store_id, p_auth_user_id, 'staff', TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  UPDATE public.employees
  SET user_id        = p_auth_user_id,
      pin_hash       = NULL,
      pin_must_change = FALSE
  WHERE id = p_employee_id;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_auth_user_id,
    p_pin_hash,
    FALSE,
    COALESCE(p_is_default, FALSE)
  )
  ON CONFLICT (user_id) DO UPDATE
    SET pin_hash    = EXCLUDED.pin_hash,
        must_change = FALSE,
        is_default  = EXCLUDED.is_default,
        updated_at  = now();

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    v_store_id, p_actor, 'employee.linked', p_employee_id,
    jsonb_build_object('actor_role', v_actor_role, 'auth_user_id', p_auth_user_id)
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'linked', TRUE,
    'must_change_pin', FALSE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.link_employee_account(
  UUID, UUID, UUID, TEXT, UUID, BOOLEAN
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_employee_account(
  UUID, UUID, UUID, TEXT, UUID, BOOLEAN
) TO service_role;

-- ── 10. Daftar perangkat ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_device_login_subject(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
  v_member BOOLEAN;
  v_email TEXT;
  v_must BOOLEAN;
  v_default BOOLEAN;
  v_has_pin BOOLEAN;
BEGIN
  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  JOIN public.stores s ON s.id = d.store_id
  WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active;

  IF v_store IS NULL THEN
    RETURN jsonb_build_object('eligible', FALSE);
  END IF;

  SELECT
    (
      EXISTS (
        SELECT 1 FROM public.store_members sm
        WHERE sm.store_id = v_store
          AND sm.user_id = p_user_id
          AND sm.is_active
      )
      OR EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = v_store AND s.owner_id = p_user_id
      )
    ) AND NOT EXISTS (
      SELECT 1 FROM public.employees e
      WHERE e.user_id = p_user_id AND NOT e.is_active
    ),
    (SELECT u.email FROM auth.users u WHERE u.id = p_user_id),
    COALESCE((SELECT up.must_change FROM public.user_pins up WHERE up.user_id = p_user_id), FALSE),
    COALESCE((SELECT up.is_default FROM public.user_pins up WHERE up.user_id = p_user_id), FALSE),
    EXISTS (SELECT 1 FROM public.user_pins up WHERE up.user_id = p_user_id)
  INTO v_member, v_email, v_must, v_default, v_has_pin;

  RETURN jsonb_build_object(
    'eligible', v_member AND v_has_pin AND COALESCE(v_email, '') <> '',
    'email', v_email,
    'must_change', COALESCE(v_must, FALSE),
    'pin_is_default', COALESCE(v_default, FALSE)
  );
END;
$$;

DROP FUNCTION IF EXISTS public.private_device_employees(UUID);

CREATE OR REPLACE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id, s.owner_id, s.show_owner_in_pos
    FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT s.owner_id AS user_id
    FROM public.stores s
    JOIN device d ON d.store_id = s.id
    WHERE d.show_owner_in_pos
    UNION
    SELECT sm.user_id
    FROM public.store_members sm
    JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
      AND (d.show_owner_in_pos OR sm.user_id <> d.owner_id)
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now()),
    COALESCE(up.is_default, FALSE)
  FROM subjects sub
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE NOT EXISTS (
    SELECT 1 FROM public.employees e2
    WHERE e2.user_id = sub.user_id AND NOT e2.is_active
  )
  ORDER BY 2;
$$;

REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;

-- ── 11. Grant RPC ───────────────────────────────────────────────────────────
GRANT EXECUTE ON FUNCTION public.ensure_owner_default_pin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_pin_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.change_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.recover_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reset_user_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;

COMMENT ON COLUMN public.user_pins.is_default IS
  'TRUE bila PIN masih bawaan 123456. Baris lama tetap FALSE (K2).';
COMMENT ON COLUMN public.pin_proofs.used_default_pin IS
  'PIN yang diverifikasi saat bukti dibuat adalah PIN bawaan.';
COMMENT ON COLUMN public.pin_proofs.store_id IS
  'Cabang aktif saat bukti dibuat; dipakai log pin.default_used.';
COMMENT ON COLUMN public.stores.show_owner_in_pos IS
  'Tampilkan Owner di daftar nama PIN perangkat (D1).';

-- ================= migrations/20261125000000_phase2_21_ensure_owner_pin_grant.sql =================

-- H1: menutup grant default Supabase untuk anon yang terlewat di
-- phase2_20_default_pin.sql. `ensure_owner_default_pin()` dibuat tanpa
-- `REVOKE ALL ... FROM PUBLIC, anon`, jadi `anon` memegang EXECUTE dari dua
-- jalur: grant default Supabase (anon=X eksplisit di proacl hosted) dan
-- grant default PostgreSQL ke PUBLIC. Fungsi tetap SECURITY DEFINER yang
-- menolak uid NULL dengan 42501; migration ini hanya menyempitkan permukaan
-- panggilan agar sesuai kontrak review (hanya `authenticated`; `service_role`
-- tidak dicabut).
REVOKE ALL ON FUNCTION public.ensure_owner_default_pin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ensure_owner_default_pin() TO authenticated;

-- ================= migrations/20261126000000_phase2_22_device_auto_register.sql =================

-- H2 Fase A: perangkat terhubung otomatis setelah setup atau Masuk.
--
-- `register_device` tetap (TEXT, TEXT). Tanpa kata sandi segar, pendaftaran
-- hanya boleh untuk perangkat pertama di seluruh usaha selama 30 menit sejak
-- setup cabang selesai (K3 + K14). Nama otomatis "Perangkat N · [usaha]"
-- dihitung per cabang dan diamankan kunci baris `stores`.

CREATE OR REPLACE FUNCTION public.private_has_fresh_password_amr(
  p_max_seconds INTEGER DEFAULT 300
)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_claims JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN FALSE;
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  RETURN COALESCE((
    SELECT EXISTS (
      SELECT 1
      FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
      WHERE amr->>'method' = 'password'
        AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
          >= extract(epoch FROM now()) - p_max_seconds - 5
        AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
          <= extract(epoch FROM now()) + 5
    )
  ), FALSE);
END;
$$;

REVOKE ALL ON FUNCTION public.private_has_fresh_password_amr(INTEGER)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.register_device(
  p_name TEXT,
  p_token_hash TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
  v_id UUID;
  v_limit JSONB;
  v_org UUID;
  v_base TEXT;
  v_name TEXT;
  v_n INTEGER := 1;
  v_path TEXT;
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_role := public.private_store_role_of(v_store, auth.uid());
  IF v_role IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mendaftarkan perangkat'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = v_store;

  -- Kunci usaha dulu agar dua cabang tidak sama-sama lolos sebagai perangkat pertama.
  IF v_org IS NOT NULL THEN
    PERFORM 1 FROM public.organizations WHERE id = v_org FOR UPDATE;
  END IF;
  PERFORM 1 FROM public.stores WHERE id = v_store FOR UPDATE;

  IF public.private_has_fresh_password_amr(300) THEN
    v_path := 'password';
  ELSE
    IF NOT EXISTS (
      SELECT 1
      FROM public.stores s
      WHERE s.id = v_store
        AND s.onboarding_completed_at IS NOT NULL
        AND s.onboarding_completed_at >= now() - INTERVAL '30 minutes'
    ) OR EXISTS (
      SELECT 1
      FROM public.registered_devices rd
      JOIN public.stores s ON s.id = rd.store_id
      WHERE rd.revoked_at IS NULL
        AND (
          (v_org IS NOT NULL AND s.organization_id = v_org)
          OR (v_org IS NULL AND s.id = v_store)
        )
    ) THEN
      RAISE EXCEPTION 'Masuk ulang dengan kata sandi' USING ERRCODE = '42501';
    END IF;
    v_path := 'first_device';
  END IF;

  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Hash token tidak valid' USING ERRCODE = '23514';
  END IF;

  v_limit := public.private_rate_limit_hit('admin', v_store::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400',
            DETAIL = (v_limit->>'retry_after');
  END IF;

  IF p_name IS NULL OR btrim(p_name) = '' THEN
    SELECT COALESCE(NULLIF(btrim(o.name), ''), s.name)
      INTO v_base
    FROM public.stores s
    LEFT JOIN public.organizations o ON o.id = s.organization_id
    WHERE s.id = v_store;

    -- Bila organizations.name kosong, pakai stores.name (bukan v_base kosong).
    IF v_base IS NULL OR btrim(v_base) = '' THEN
      SELECT s.name INTO v_base FROM public.stores s WHERE s.id = v_store;
    END IF;

    LOOP
      v_name := btrim(left('Perangkat ' || v_n || ' · ' || v_base, 60));
      EXIT WHEN NOT EXISTS (
        SELECT 1
        FROM public.registered_devices d
        WHERE d.store_id = v_store
          AND d.revoked_at IS NULL
          AND lower(btrim(d.name)) = lower(v_name)
      );
      v_n := v_n + 1;
    END LOOP;
  ELSE
    IF char_length(btrim(p_name)) NOT BETWEEN 1 AND 60 THEN
      RAISE EXCEPTION 'Nama perangkat wajib 1-60 karakter' USING ERRCODE = '23514';
    END IF;
    v_name := btrim(p_name);
  END IF;

  INSERT INTO public.registered_devices (
    store_id, name, token_hash, created_by
  ) VALUES (
    v_store, v_name, p_token_hash, auth.uid()
  )
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'device.registered', 'registered_device', v_id,
    jsonb_build_object('name', v_name, 'path', v_path)
  );

  RETURN jsonb_build_object('device_id', v_id, 'name', v_name);
END;
$$;

-- ================= migrations/20261127000000_phase2_23_device_supervisor_flag.sql =================

DROP FUNCTION public.private_device_employees(UUID);

CREATE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN,
  can_supervise BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id, s.owner_id, s.show_owner_in_pos
    FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT d.owner_id AS user_id FROM device d WHERE d.show_owner_in_pos
    UNION
    SELECT sm.user_id
    FROM public.store_members sm
    JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
      AND (d.show_owner_in_pos OR sm.user_id <> d.owner_id)
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now()),
    COALESCE(up.is_default, FALSE),
    COALESCE(r.role = 'owner', FALSE) OR EXISTS (
      SELECT 1 FROM public.store_role_permissions srp
      WHERE srp.role = r.role AND srp.permission = 'shift.manage'
    )
  FROM subjects sub
  CROSS JOIN device d
  CROSS JOIN LATERAL (
    SELECT public.private_store_role_of(d.store_id, sub.user_id) AS role
  ) r
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE NOT EXISTS (
    SELECT 1 FROM public.employees e2
    WHERE e2.user_id = sub.user_id AND NOT e2.is_active
  )
  ORDER BY 2;
$$;

REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;

-- ================= migrations/20261128000000_phase2_24_shared_register_shift.sql =================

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

-- ================= migrations/20261129000000_phase2_25_register_opener_guard.sql =================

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
    AND cs.opened_by = p_actor_id
    AND r.is_active
  FOR UPDATE OF cs;

  IF v_shift IS NULL THEN
    IF EXISTS (
      SELECT 1 FROM public.cash_shifts cs
      JOIN public.registers r
        ON r.id = cs.register_id AND r.store_id = cs.store_id
      WHERE cs.store_id = p_store_id
        AND cs.register_id = p_register_id
        AND cs.status = 'open'
        AND cs.opened_by IS DISTINCT FROM p_actor_id
        AND r.is_active
    ) THEN
      RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
        USING ERRCODE = 'P0001';
    END IF;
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
      AND cs.opened_by = p_actor_id
      AND r.is_active
    FOR UPDATE OF cs;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
        USING ERRCODE = 'P0001';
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
      AND cs.opened_by = auth.uid()
      AND r.is_active
  ) THEN
    RAISE EXCEPTION 'Laci transaksi tidak valid atau kasir sudah ditutup'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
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
  IF v_shift.opened_by IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
      USING ERRCODE = '42501';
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
  v_opened_by UUID;
  v_open_count INTEGER;
  v_actor_open_count INTEGER;
BEGIN
  IF p_register_id IS NOT NULL THEN
    SELECT cs.id, cs.opened_by INTO v_shift, v_opened_by
    FROM public.cash_shifts cs
    WHERE cs.store_id = p_store_id
      AND cs.register_id = p_register_id
      AND cs.status = 'open';
    IF v_shift IS NULL THEN
      RAISE EXCEPTION 'Buka kasir dulu di laci ini sebelum mencatat pengeluaran.'
        USING ERRCODE = 'P0001';
    END IF;
    IF v_opened_by IS DISTINCT FROM p_actor_id THEN
      RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
        USING ERRCODE = 'P0001';
    END IF;
    RETURN v_shift;
  END IF;

  SELECT COUNT(*),
         COUNT(*) FILTER (WHERE cs.opened_by = p_actor_id),
         (array_agg(cs.id) FILTER (WHERE cs.opened_by = p_actor_id))[1]
  INTO v_open_count, v_actor_open_count, v_shift
  FROM public.cash_shifts cs
  WHERE cs.store_id = p_store_id AND cs.status = 'open';
  IF v_open_count = 0 THEN
    RAISE EXCEPTION 'Buka kasir dulu sebelum mencatat pengeluaran.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_actor_open_count = 0 THEN
    RAISE EXCEPTION 'Laci ini dibuka oleh kasir lain. Tutup kasir dulu untuk mulai kasir baru.'
      USING ERRCODE = 'P0001';
  END IF;
  IF v_actor_open_count > 1 THEN
    RAISE EXCEPTION
      'Ada lebih dari satu laci terbuka. Catat pengeluaran dari perangkat di laci yang dimaksud.'
      USING ERRCODE = 'P0001';
  END IF;

  RETURN v_shift;
END;
$$;

-- guard_expense_drawer_refund tetap mengikuti laci asal saat pengeluaran dihapus oleh pemegang izin.

CREATE OR REPLACE FUNCTION public.set_register_active(
  p_register_id UUID,
  p_is_active BOOLEAN,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_reason TEXT := NULLIF(btrim(COALESCE(p_reason, '')), '');
BEGIN
  PERFORM public.require_store_permission(v_store, 'store.settings');
  -- Kunci per cabang agar dua laci terakhir tidak dinonaktifkan bersamaan.
  PERFORM pg_advisory_xact_lock(hashtext('register-active:' || v_store::TEXT));
  PERFORM 1 FROM public.registers
  WHERE id = p_register_id AND store_id = v_store
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Register tidak ditemukan pada cabang ini' USING ERRCODE = 'P0002';
  END IF;
  IF NOT COALESCE(p_is_active, FALSE) THEN
    IF v_reason IS NULL THEN
      RAISE EXCEPTION 'Alasan penonaktifan register wajib diisi' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.cash_shifts
      WHERE register_id = p_register_id AND status = 'open'
    ) THEN
      RAISE EXCEPTION 'Tutup kasir di laci ini sebelum menonaktifkannya.' USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.registers
      WHERE store_id = v_store AND id <> p_register_id AND is_active
      FOR SHARE
    ) THEN
      RAISE EXCEPTION 'Cabang harus punya minimal satu laci aktif.' USING ERRCODE = '23514';
    END IF;
  END IF;
  UPDATE public.registers
  SET is_active = COALESCE(p_is_active, FALSE), updated_at = NOW()
  WHERE id = p_register_id;
  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(),
    CASE WHEN COALESCE(p_is_active, FALSE)
      THEN 'register.activated' ELSE 'register.deactivated' END,
    'register', p_register_id,
    jsonb_build_object('reason', v_reason)
  );
  RETURN jsonb_build_object(
    'id', p_register_id, 'is_active', COALESCE(p_is_active, FALSE)
  );
END;
$$;

DROP FUNCTION public.private_device_employees(UUID);

CREATE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN,
  can_supervise BOOLEAN,
  locked_until TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id, s.owner_id
    FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT d.owner_id AS user_id FROM device d
    UNION
    SELECT sm.user_id
    FROM public.store_members sm
    JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now()),
    COALESCE(up.is_default, FALSE),
    COALESCE(r.role = 'owner', FALSE) OR EXISTS (
      SELECT 1 FROM public.store_role_permissions srp
      WHERE srp.role = r.role AND srp.permission = 'shift.manage'
    ),
    CASE WHEN up.locked_until > now() THEN up.locked_until END
  FROM subjects sub
  CROSS JOIN device d
  CROSS JOIN LATERAL (
    SELECT public.private_store_role_of(d.store_id, sub.user_id) AS role
  ) r
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE NOT EXISTS (
    SELECT 1 FROM public.employees e2
    WHERE e2.user_id = sub.user_id AND NOT e2.is_active
  )
  ORDER BY 2;
$$;

REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;

-- ================= migrations/20261130000000_phase2_26_employee_profile_details.sql =================

ALTER TABLE public.employees
  ADD COLUMN position TEXT,
  ADD COLUMN phone TEXT,
  ADD COLUMN employee_number TEXT,
  ADD COLUMN contact_email TEXT,
  ADD CONSTRAINT employees_position_format CHECK (
    position = regexp_replace(position, '^[[:space:]]+|[[:space:]]+$', '', 'g')
    AND char_length(position) BETWEEN 1 AND 60
  ),
  ADD CONSTRAINT employees_phone_format CHECK (
    phone COLLATE "C" ~ '^(08|[+]?62)[0-9]{8,13}$'
  ),
  ADD CONSTRAINT employees_number_format CHECK (
    employee_number COLLATE "C" ~ '^[A-Z0-9]{4,20}$'
  ),
  ADD CONSTRAINT employees_contact_email_format CHECK (
    contact_email = lower(contact_email)
    AND char_length(contact_email) <= 254
    AND contact_email ~ '^[^[:space:]@]+@[^[:space:]@.]+([.][^[:space:]@.]+)+$'
  );

CREATE UNIQUE INDEX employees_organization_number_unique
  ON public.employees (organization_id, upper(employee_number))
  WHERE employee_number IS NOT NULL;

CREATE FUNCTION public.private_employee_number_prefix(p_name TEXT)
RETURNS TEXT
LANGUAGE sql
STABLE
SET search_path = pg_catalog
AS $$
  SELECT rpad(upper(regexp_replace(p_name COLLATE "C", '[^A-Za-z]', '', 'g')), 2, 'X')
    || to_char(transaction_timestamp() AT TIME ZONE 'Asia/Jakarta', 'YY');
$$;

REVOKE ALL ON FUNCTION public.private_employee_number_prefix(TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.private_next_employee_number(p_organization_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_prefix TEXT;
  v_next INTEGER;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('employee-number:' || p_organization_id::TEXT, 0));

  SELECT public.private_employee_number_prefix(o.name) INTO STRICT v_prefix
  FROM public.organizations o
  WHERE o.id = p_organization_id;

  SELECT COALESCE(MAX(substring(e.employee_number FROM 5 FOR 4)::INTEGER), 0) + 1
  INTO v_next
  FROM public.employees e
  WHERE e.organization_id = p_organization_id
    AND e.employee_number COLLATE "C" ~ ('^' || v_prefix || '[0-9]{4}$');

  IF v_next > 9999 THEN
    RAISE EXCEPTION 'Nomor otomatis tahun ini habis. Isi NIP secara manual.'
      USING ERRCODE = '23514';
  END IF;
  RETURN v_prefix || lpad(v_next::TEXT, 4, '0');
END;
$$;
REVOKE ALL ON FUNCTION public.private_next_employee_number(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.private_assign_employee_number()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.organization_id IS NOT NULL THEN
    IF NEW.employee_number IS NULL THEN
      NEW.employee_number := public.private_next_employee_number(NEW.organization_id);
    ELSE
      PERFORM pg_advisory_xact_lock(hashtextextended('employee-number:' || NEW.organization_id::TEXT, 0));
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.private_assign_employee_number()
  FROM PUBLIC, anon, authenticated, service_role;

-- Trigger berjalan setelah sync_employee_organization mengisi ID organisasi.
CREATE TRIGGER zz_assign_employee_number
  BEFORE INSERT ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.private_assign_employee_number();

WITH numbered AS (
  SELECT e.id, public.private_employee_number_prefix(o.name) AS prefix,
         row_number() OVER (PARTITION BY e.organization_id ORDER BY e.created_at, e.id) AS seq
  FROM public.employees e
  JOIN public.organizations o ON o.id = e.organization_id
  WHERE e.employee_number IS NULL
)
UPDATE public.employees e
SET employee_number = n.prefix || to_char(n.seq, 'FM0000')
FROM numbered n
WHERE e.id = n.id;

CREATE FUNCTION public.private_normalize_employee_profile(
  p_position TEXT, p_phone TEXT, p_employee_number TEXT, p_contact_email TEXT
)
RETURNS TABLE ("position" TEXT, phone TEXT, employee_number TEXT, contact_email TEXT)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog
AS $$
BEGIN
  "position" := NULLIF(regexp_replace(p_position, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  phone := NULLIF(regexp_replace(p_phone, '[[:space:]-]', '', 'g'), '');
  employee_number := NULLIF(regexp_replace(p_employee_number, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  contact_email := NULLIF(lower(regexp_replace(p_contact_email, '^[[:space:]]+|[[:space:]]+$', '', 'g')), '');

  IF char_length("position") > 60 THEN
    RAISE EXCEPTION 'Posisi maksimal 60 karakter.' USING ERRCODE = '23514';
  END IF;
  IF (phone IS NULL AND p_phone ~ '[^[:space:]]')
     OR phone COLLATE "C" !~ '^(08|[+]?62)[0-9]{8,13}$' THEN
    RAISE EXCEPTION 'No ponsel harus 10-15 digit dan diawali 08, 62, atau +62.'
      USING ERRCODE = '23514';
  END IF;
  IF employee_number COLLATE "C" !~ '^[A-Za-z0-9]{4,20}$' THEN
    RAISE EXCEPTION 'NIP harus 4-20 karakter, hanya huruf A-Z dan angka.'
      USING ERRCODE = '23514';
  END IF;
  employee_number := upper(employee_number COLLATE "C");
  IF char_length(contact_email) > 254
     OR contact_email !~ '^[^[:space:]@]+@[^[:space:]@.]+([.][^[:space:]@.]+)+$' THEN
    RAISE EXCEPTION 'Email kontak tidak valid. Panjang maksimal 254 karakter.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEXT;
END;
$$;
REVOKE ALL ON FUNCTION public.private_normalize_employee_profile(TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

DROP FUNCTION public.create_employee_account(UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN);

CREATE FUNCTION public.create_employee_account(
  p_actor            UUID,
  p_store_id         UUID,
  p_name             TEXT,
  p_role             TEXT,
  p_employee_id      UUID,
  p_auth_user_id     UUID,
  p_initial_pin_hash TEXT,
  p_is_default       BOOLEAN DEFAULT FALSE,
  p_position         TEXT DEFAULT NULL,
  p_phone            TEXT DEFAULT NULL,
  p_employee_number  TEXT DEFAULT NULL,
  p_contact_email    TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name         TEXT := btrim(COALESCE(p_name, ''));
  v_role         TEXT := btrim(lower(COALESCE(p_role, '')));
  v_org          UUID;
  v_existing_uid UUID;
  v_existing_store UUID;
  v_existing_org UUID;
  v_actor_role   TEXT;
  v_detail       RECORD;
  v_constraint   TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor, NULL, v_role);

  IF char_length(v_name) = 0 THEN
    RAISE EXCEPTION 'Nama karyawan tidak boleh kosong'
      USING ERRCODE = '23514';
  END IF;
  IF char_length(v_name) > 100 THEN
    RAISE EXCEPTION 'Nama karyawan maksimal 100 karakter'
      USING ERRCODE = '23514';
  END IF;

  IF v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '23514';
  END IF;

  SELECT * INTO STRICT v_detail
  FROM public.private_normalize_employee_profile(p_position, p_phone, p_employee_number, p_contact_email);

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  SELECT e.user_id, e.store_id, e.organization_id INTO v_existing_uid, v_existing_store, v_existing_org
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  -- ID karyawan dari cabang/usaha lain tidak boleh ditimpa.
  IF FOUND AND (v_existing_store IS DISTINCT FROM p_store_id
                OR v_existing_org IS DISTINCT FROM v_org) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;

  IF FOUND AND v_existing_uid = p_auth_user_id THEN
    RETURN jsonb_build_object(
      'employee_id', p_employee_id,
      'name', v_name,
      'role', v_role,
      'store_id', p_store_id,
      'must_change_pin', FALSE,
      'idempotent', TRUE
    );
  END IF;

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1 FROM public.store_members sm
    WHERE sm.user_id = p_auth_user_id
      AND sm.role = 'cashier'
      AND sm.is_active
      AND sm.store_id <> p_store_id
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  UPDATE public.profiles
  SET full_name = v_name,
      store_id  = p_store_id
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (p_store_id, p_auth_user_id, v_role, TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role       = EXCLUDED.role,
        is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  INSERT INTO public.employees
    (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash,
     position, phone, employee_number, contact_email)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, FALSE, NULL,
          v_detail.position, v_detail.phone, v_detail.employee_number, v_detail.contact_email)
  ON CONFLICT (id) DO UPDATE
    SET user_id         = p_auth_user_id,
        name            = v_name,
        pin_must_change = FALSE,
        pin_hash        = NULL,
        position        = COALESCE(EXCLUDED.position, employees.position),
        phone           = COALESCE(EXCLUDED.phone, employees.phone),
        employee_number = COALESCE(v_detail.employee_number, employees.employee_number, EXCLUDED.employee_number),
        contact_email   = COALESCE(EXCLUDED.contact_email, employees.contact_email);

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_auth_user_id,
    p_initial_pin_hash,
    FALSE,
    COALESCE(p_is_default, FALSE)
  )
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, TRUE)
  ON CONFLICT (employee_id, store_id) DO UPDATE
    SET is_active = TRUE;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.created', p_employee_id,
    jsonb_build_object(
      'name', v_name,
      'role', v_role,
      'actor_role', v_actor_role
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'role', v_role,
    'store_id', p_store_id,
    'must_change_pin', FALSE
  );
EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
  IF v_constraint = 'employees_organization_number_unique' THEN
    RAISE EXCEPTION 'NIP sudah dipakai karyawan lain.' USING ERRCODE = '23514';
  END IF;
  RAISE;
END;
$$;
REVOKE ALL ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
) TO service_role;

CREATE FUNCTION public.update_employee_profile(
  p_store_id UUID, p_employee_id UUID, p_position TEXT, p_phone TEXT,
  p_employee_number TEXT, p_contact_email TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_actor_role TEXT;
  v_target_role TEXT;
  v_employee public.employees%ROWTYPE;
  v_detail RECORD;
  v_changed TEXT[];
  v_constraint TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, v_actor);

  SELECT e.* INTO v_employee
  FROM public.employees e
  WHERE e.id = p_employee_id AND e.store_id = p_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;
  IF v_employee.user_id = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat mengelola akun diri sendiri.' USING ERRCODE = '42501';
  END IF;

  IF v_employee.user_id IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_employee.user_id
    FOR UPDATE;
  END IF;

  IF v_target_role = 'owner' OR EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = p_store_id AND s.owner_id = v_employee.user_id
  ) THEN
    RAISE EXCEPTION 'Data Pemilik tidak dapat diubah di sini.' USING ERRCODE = '42501';
  END IF;
  IF v_employee.user_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_employee.user_id
      AND lower(btrim(u.email)) LIKE '%@etoong.internal'
      AND u.raw_app_meta_data->>'etoong_internal' = 'true'
  ) THEN
    RAISE EXCEPTION 'Data hanya dapat diubah untuk karyawan internal.' USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_employee_admin_guard(p_store_id, v_actor, v_target_role);
  IF v_actor_role = 'manager' AND (v_target_role IS NULL OR v_target_role NOT IN ('cashier', 'warehouse', 'staff')) THEN
    RAISE EXCEPTION 'Manajer hanya boleh mengubah data Kasir, Gudang, dan Staf.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO STRICT v_detail
  FROM public.private_normalize_employee_profile(p_position, p_phone, p_employee_number, p_contact_email);
  v_detail.employee_number := COALESCE(v_detail.employee_number, v_employee.employee_number);
  v_changed := array_remove(ARRAY[
    CASE WHEN v_employee.position IS DISTINCT FROM v_detail.position THEN 'position' END,
    CASE WHEN v_employee.phone IS DISTINCT FROM v_detail.phone THEN 'phone' END,
    CASE WHEN v_employee.employee_number IS DISTINCT FROM v_detail.employee_number THEN 'employee_number' END,
    CASE WHEN v_employee.contact_email IS DISTINCT FROM v_detail.contact_email THEN 'contact_email' END
  ], NULL);

  IF cardinality(v_changed) > 0 THEN
    IF 'employee_number' = ANY(v_changed) AND v_employee.organization_id IS NOT NULL THEN
      PERFORM pg_advisory_xact_lock(hashtextextended('employee-number:' || v_employee.organization_id::TEXT, 0));
    END IF;
    UPDATE public.employees
    SET position = v_detail.position,
        phone = v_detail.phone,
        employee_number = v_detail.employee_number,
        contact_email = v_detail.contact_email
    WHERE id = v_employee.id;

    INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
    VALUES (p_store_id, v_actor, 'employee.profile_updated', 'employee', v_employee.id,
            jsonb_build_object('changed_fields', v_changed));
  END IF;

  RETURN jsonb_build_object('employee_id', v_employee.id, 'changed_fields', v_changed);
EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
  IF v_constraint = 'employees_organization_number_unique' THEN
    RAISE EXCEPTION 'NIP sudah dipakai karyawan lain.' USING ERRCODE = '23514';
  END IF;
  RAISE;
END;
$$;
REVOKE ALL ON FUNCTION public.update_employee_profile(UUID, UUID, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_employee_profile(UUID, UUID, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;

DROP FUNCTION public.list_team_members(UUID);

CREATE FUNCTION public.list_team_members(p_store_id UUID)
RETURNS TABLE (
  employee_id  UUID,
  user_id      UUID,
  name         TEXT,
  role         TEXT,
  branch_names TEXT[],
  branch_ids   UUID[],
  is_active    BOOLEAN,
  status       TEXT,
  is_internal  BOOLEAN,
  has_account  BOOLEAN,
  "position"   TEXT,
  phone        TEXT,
  employee_number TEXT,
  contact_email TEXT,
  home_store_id UUID
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.has_store_permission(p_store_id, 'staff.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH team AS (
    SELECT
      e.id AS employee_id, e.user_id, e.name, sm.role,
      ARRAY(
        SELECT s.name
        FROM public.employee_branch_assignments eba
        JOIN public.stores s ON s.id = eba.store_id
        WHERE eba.employee_id = e.id AND eba.is_active
      ) AS branch_names,
      ARRAY(
        SELECT eba.store_id
        FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.is_active
      ) AS branch_ids,
      e.is_active,
      CASE
        WHEN NOT e.is_active THEN 'inactive'
        WHEN up.locked_until > now() THEN 'locked'
        WHEN up.must_change THEN 'must_change_pin'
        ELSE 'active'
      END AS status,
      lower(COALESCE(p.email, '')) LIKE '%@etoong.internal' AS is_internal,
      TRUE AS has_account
    FROM public.store_members sm
    JOIN public.employees e ON e.user_id = sm.user_id
    JOIN public.profiles p ON p.id = sm.user_id
    LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
    WHERE sm.store_id = p_store_id
      AND e.user_id IS NOT NULL

    UNION ALL

    SELECT
      NULL::UUID, sm.user_id, p.full_name, sm.role, ARRAY[]::TEXT[],
      ARRAY[]::UUID[], sm.is_active,
      CASE
        WHEN NOT sm.is_active THEN 'inactive'
        WHEN up.locked_until IS NOT NULL AND up.locked_until > now() THEN 'locked'
        WHEN COALESCE(up.must_change, FALSE) THEN 'must_change_pin'
        ELSE 'active'
      END,
      FALSE, TRUE
    FROM public.store_members sm
    JOIN public.profiles p ON p.id = sm.user_id
    LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
    WHERE sm.store_id = p_store_id
      AND NOT EXISTS (
        SELECT 1 FROM public.employees e2 WHERE e2.user_id = sm.user_id
      )

    UNION ALL

    SELECT
      e.id, NULL::UUID, e.name, NULL::TEXT,
      ARRAY(
        SELECT s.name
        FROM public.employee_branch_assignments eba
        JOIN public.stores s ON s.id = eba.store_id
        WHERE eba.employee_id = e.id AND eba.is_active
      ),
      ARRAY(
        SELECT eba.store_id
        FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.is_active
      ),
      e.is_active,
      CASE
        WHEN NOT e.is_active THEN 'inactive'
        WHEN e.pin_locked_until IS NOT NULL AND e.pin_locked_until > now() THEN 'locked'
        WHEN e.pin_must_change THEN 'must_change_pin'
        ELSE 'active'
      END,
      FALSE, FALSE
    FROM public.employees e
    WHERE e.user_id IS NULL
      AND (e.store_id = p_store_id OR EXISTS (
        SELECT 1 FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.store_id = p_store_id
      ))
  )
  SELECT team.*, e.position, e.phone, e.employee_number, e.contact_email, e.store_id AS home_store_id
  FROM team
  JOIN public.stores branch ON branch.id = p_store_id
  LEFT JOIN public.employees e ON e.id = team.employee_id
    AND e.organization_id = branch.organization_id
    AND team.role IS DISTINCT FROM 'owner'
    AND team.user_id IS DISTINCT FROM branch.owner_id
  ORDER BY team.name;
END;
$$;
REVOKE ALL ON FUNCTION public.list_team_members(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_team_members(UUID) TO authenticated;
