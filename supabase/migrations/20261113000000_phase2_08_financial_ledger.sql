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
