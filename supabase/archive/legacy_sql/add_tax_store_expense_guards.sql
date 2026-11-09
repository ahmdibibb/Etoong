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
