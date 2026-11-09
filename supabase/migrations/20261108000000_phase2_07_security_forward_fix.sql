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

