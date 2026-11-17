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
