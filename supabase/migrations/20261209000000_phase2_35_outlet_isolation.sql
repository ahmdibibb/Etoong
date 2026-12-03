-- ISO-1: kategori produk milik outlet, tanpa menghapus produk atau kategori.
BEGIN;

LOCK TABLE public.stores, public.products, public.product_categories IN SHARE ROW EXCLUSIVE MODE;
ALTER TABLE public.product_categories ADD COLUMN store_id UUID;
ALTER TABLE public.stores ADD CONSTRAINT stores_id_organization_key
  UNIQUE (id, organization_id);
DROP INDEX public.idx_product_categories_org_name_unique;
CREATE UNIQUE INDEX idx_product_categories_store_name_unique
  ON public.product_categories (store_id, lower(btrim(name)));

WITH usage AS (
  SELECT category_id, store_id, count(*) AS total
  FROM public.products
  WHERE category_id IS NOT NULL
  GROUP BY category_id, store_id
), home AS (
  SELECT DISTINCT ON (c.id) c.id, s.id AS store_id
  FROM public.product_categories c
  JOIN public.stores s ON s.organization_id = c.organization_id
  LEFT JOIN usage u ON u.category_id = c.id AND u.store_id = s.id
  WHERE c.store_id IS NULL
  ORDER BY c.id, u.total DESC NULLS LAST, s.created_at, s.id
)
UPDATE public.product_categories c SET store_id = h.store_id
FROM home h WHERE h.id = c.id;

INSERT INTO public.product_categories (store_id, organization_id, name, is_active)
SELECT DISTINCT p.store_id, c.organization_id, c.name, c.is_active
FROM public.products p
JOIN public.product_categories c ON c.id = p.category_id
WHERE p.store_id <> c.store_id
ON CONFLICT (store_id, lower(btrim(name))) DO NOTHING;

-- Alihkan ID saja. Trigger biasa ikut menulis ulang cermin teks.
ALTER TABLE public.products DISABLE TRIGGER sync_product_category;
UPDATE public.products p SET category_id = target.id
FROM public.product_categories source, public.product_categories target
WHERE source.id = p.category_id
  AND target.store_id = p.store_id
  AND lower(btrim(target.name)) = lower(btrim(source.name))
  AND source.store_id <> p.store_id;
ALTER TABLE public.products ENABLE TRIGGER sync_product_category;

INSERT INTO public.product_categories (store_id, organization_id, name)
SELECT s.id, s.organization_id, t.name
FROM public.stores s
JOIN public.business_types b ON b.code = s.business_type
JOIN public.business_template_product_categories t ON t.group_code = b.group_code
WHERE s.is_active AND NOT EXISTS (
  SELECT FROM public.product_categories c WHERE c.store_id = s.id
)
ON CONFLICT (store_id, lower(btrim(name))) DO NOTHING;

ALTER TABLE public.product_categories
  ALTER COLUMN store_id SET NOT NULL,
  ADD CONSTRAINT product_categories_store_organization_fkey
    FOREIGN KEY (store_id, organization_id)
    REFERENCES public.stores (id, organization_id) ON UPDATE CASCADE ON DELETE CASCADE,
  ADD CONSTRAINT product_categories_id_store_key UNIQUE (id, store_id);
DROP INDEX public.idx_product_categories_org_active;
CREATE INDEX idx_product_categories_store_active ON public.product_categories (store_id, is_active);
CREATE INDEX idx_product_categories_organization ON public.product_categories (organization_id);

ALTER TABLE public.products
  DROP CONSTRAINT products_category_id_fkey,
  ADD CONSTRAINT products_category_id_fkey FOREIGN KEY (category_id, store_id)
    REFERENCES public.product_categories (id, store_id) ON DELETE RESTRICT;

DROP POLICY "Authorized users can view product categories" ON public.product_categories;
CREATE POLICY "Authorized users can view product categories"
  ON public.product_categories FOR SELECT TO authenticated
  USING (store_id = (SELECT public.current_store_id()));

CREATE OR REPLACE FUNCTION public.seed_default_product_categories()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_product_category_v1(p_name text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := public.current_store_id();
  v_row public.product_categories%ROWTYPE;
BEGIN
  PERFORM public.private_assert_session_active();
  PERFORM public.require_store_permission(v_store, 'products.manage');
  INSERT INTO public.product_categories (store_id, organization_id, name)
  SELECT s.id, s.organization_id, public.pk08_category_name(p_name)
  FROM public.stores s WHERE s.id = v_store
  ON CONFLICT (store_id, lower(btrim(name))) DO NOTHING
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
  PERFORM public.private_assert_session_active();
  PERFORM public.require_store_permission(v_store, 'products.manage');
  SELECT * INTO v_row FROM public.product_categories
  WHERE id = p_category_id AND store_id = v_store FOR UPDATE;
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
      IF v_constraint IS DISTINCT FROM 'idx_product_categories_store_name_unique' THEN RAISE; END IF;
      RAISE EXCEPTION 'Nama kategori sudah dipakai.' USING ERRCODE = '23505';
    END;
    UPDATE public.products SET category = v_name
    WHERE category_id = v_row.id AND store_id = v_store AND category IS DISTINCT FROM v_name;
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
  PERFORM public.private_assert_session_active();
  PERFORM public.require_store_permission(v_store, 'products.manage');
  IF p_is_active IS NULL THEN
    RAISE EXCEPTION 'Pilih status kategori.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO v_row FROM public.product_categories
  WHERE id = p_category_id AND store_id = v_store FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kategori produk tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;
  IF v_row.is_active IS DISTINCT FROM p_is_active THEN
    UPDATE public.product_categories SET is_active = p_is_active WHERE id = v_row.id
      RETURNING * INTO v_row;
    PERFORM public.pk08_audit_category(v_store, v_row,
      CASE WHEN p_is_active THEN 'product_category.reactivated' ELSE 'product_category.deactivated' END,
      jsonb_build_object('name', v_row.name, 'is_active', v_row.is_active));
  END IF;
  RETURN jsonb_build_object('id', v_row.id, 'name', v_row.name, 'is_active', v_row.is_active);
END
$$;

CREATE OR REPLACE FUNCTION public.list_product_categories_v1()
RETURNS TABLE(id uuid, name text, is_active boolean, product_count bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public.private_assert_session_active();
  RETURN QUERY
  SELECT c.id, c.name, c.is_active, count(p.id)
  FROM public.product_categories c
  LEFT JOIN public.products p ON p.category_id = c.id AND p.store_id = c.store_id
  WHERE c.store_id = public.current_store_id()
  GROUP BY c.id
  ORDER BY lower(c.name), c.id;
END
$$;

CREATE OR REPLACE FUNCTION public.sync_product_category()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store uuid := NEW.store_id;
  v_org uuid;
  v_row public.product_categories%ROWTYPE;
  v_name text;
  v_old_category uuid;
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.store_id IS NOT DISTINCT FROM OLD.store_id THEN
    v_old_category := OLD.category_id;
  END IF;
  IF NEW.category_id IS NOT NULL THEN
    SELECT * INTO v_row FROM public.product_categories WHERE id = NEW.category_id FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Kategori produk tidak ditemukan.' USING ERRCODE = 'P0002';
    ELSIF v_row.store_id IS DISTINCT FROM v_store THEN
      RAISE EXCEPTION 'Kategori produk bukan milik outlet ini.' USING ERRCODE = '22023';
    END IF;
    IF TG_OP = 'UPDATE' AND NEW.category_id = v_old_category
      AND NEW.category IS DISTINCT FROM OLD.category
      AND lower(regexp_replace(coalesce(NEW.category, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g'))
        IS DISTINCT FROM lower(btrim(v_row.name)) THEN
      v_row := NULL;
    END IF;
  END IF;
  IF v_row.id IS NULL THEN
    IF coalesce(NEW.category, '') ~ '^[[:space:]]*$' THEN
      NEW.category_id := NULL;
      NEW.category := '';
      RETURN NEW;
    END IF;
    v_name := public.pk08_category_name(NEW.category);
    SELECT organization_id INTO v_org FROM public.stores WHERE id = v_store;
    IF v_org IS NULL THEN
      NEW.category := v_name;
      RETURN NEW;
    END IF;
    SELECT * INTO v_row FROM public.product_categories
    WHERE store_id = v_store AND lower(btrim(name)) = lower(v_name)
    FOR SHARE;
    IF NOT FOUND THEN
      INSERT INTO public.product_categories (store_id, organization_id, name)
      VALUES (v_store, v_org, v_name)
      ON CONFLICT (store_id, lower(btrim(name))) DO NOTHING
      RETURNING * INTO v_row;
      IF NOT FOUND THEN
        SELECT * INTO v_row FROM public.product_categories
        WHERE store_id = v_store AND lower(btrim(name)) = lower(v_name)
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
  IF NOT v_row.is_active AND v_row.id IS DISTINCT FROM v_old_category
    AND coalesce(current_setting('etoong.catalog_copy_rpc', true), '') <> 'on' THEN
    RAISE EXCEPTION 'Kategori ini nonaktif. Pilih kategori lain atau aktifkan kembali.'
      USING ERRCODE = '23514';
  END IF;
  NEW.category_id := v_row.id;
  NEW.category := v_row.name;
  RETURN NEW;
END
$$;

CREATE OR REPLACE FUNCTION public.apply_business_template(p_store_id UUID DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store UUID := coalesce(p_store_id, public.current_store_id());
  v_business_type TEXT;
  v_organization UUID;
  v_group TEXT;
  v_product_added INTEGER;
  v_expense_added INTEGER;
BEGIN
  PERFORM public.private_assert_session_active();
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Branch tidak ditemukan' USING ERRCODE = '42501';
  END IF;
  IF NOT public.has_store_permission(v_store, 'store.settings') THEN
    RAISE EXCEPTION 'Akses ditolak: izin pengaturan toko diperlukan' USING ERRCODE = '42501';
  END IF;
  SELECT s.business_type, s.organization_id, coalesce(b.group_code, 'other')
  INTO v_business_type, v_organization, v_group
  FROM public.stores s LEFT JOIN public.business_types b ON b.code = s.business_type
  WHERE s.id = v_store;
  IF v_business_type IS NULL THEN
    RAISE EXCEPTION 'Jenis usaha belum diisi' USING ERRCODE = '23514';
  END IF;
  INSERT INTO public.product_categories (store_id, organization_id, name)
  SELECT v_store, v_organization, t.name
  FROM public.business_template_product_categories t WHERE t.group_code = v_group
  ON CONFLICT (store_id, lower(btrim(name))) DO NOTHING;
  GET DIAGNOSTICS v_product_added = ROW_COUNT;

  INSERT INTO public.expense_categories (store_id, name, is_default)
  SELECT v_store, t.name, true FROM public.business_template_expense_categories t
  WHERE t.group_code = v_group AND NOT EXISTS (
    SELECT FROM public.expense_categories e
    WHERE e.store_id = v_store AND lower(btrim(e.name)) = lower(btrim(t.name))
  );
  GET DIAGNOSTICS v_expense_added = ROW_COUNT;
  RETURN jsonb_build_object(
    'business_group', v_group,
    'product_categories_added', v_product_added,
    'expense_categories_added', v_expense_added
  );
END;
$$;

DROP FUNCTION public.list_product_category_usage();
CREATE FUNCTION public.list_product_category_usage()
RETURNS TABLE (
  category_id UUID, store_id UUID, store_name TEXT, active_product_count BIGINT,
  total_product_count BIGINT, category_name TEXT, category_is_active BOOLEAN
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_owner BOOLEAN := coalesce(public.organization_role_of(v_org, v_actor) IN ('owner', 'admin'), false);
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  WITH outlets AS MATERIALIZED (
    SELECT s.id, s.name FROM public.stores s
    WHERE s.organization_id = v_org AND s.is_active
      AND (v_owner OR (s.id = v_store AND (
        public.private_has_store_permission(s.id, 'products.manage', v_actor)
        OR public.private_has_store_permission(s.id, 'reports.view', v_actor)
        OR public.private_has_store_permission(s.id, 'inventory.view', v_actor)
      )))
  ), rows AS (
    SELECT c.id, s.id AS outlet_id, s.name AS outlet_name, c.name, c.is_active
    FROM outlets s JOIN public.product_categories c ON c.store_id = s.id
    UNION ALL
    SELECT NULL, s.id, s.name, NULL, NULL FROM outlets s
  ), usage AS (
    SELECT p.store_id, p.category_id, count(*) FILTER (WHERE p.is_active) AS active_count,
           count(*) AS total_count
    FROM public.products p JOIN outlets s ON s.id = p.store_id
    GROUP BY p.store_id, p.category_id
  )
  SELECT r.id, r.outlet_id, r.outlet_name, coalesce(u.active_count, 0), coalesce(u.total_count, 0),
         r.name, r.is_active
  FROM rows r LEFT JOIN usage u
    ON u.store_id = r.outlet_id AND u.category_id IS NOT DISTINCT FROM r.id
  ORDER BY r.outlet_name, r.outlet_id, lower(r.name) NULLS LAST, r.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.copy_catalog(p_from_store UUID, p_to_store UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_from public.stores%ROWTYPE;
  v_to public.stores%ROWTYPE;
  v_copied INTEGER;
  v_previous_copy_flag TEXT := current_setting('etoong.catalog_copy_rpc', true);
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_from_store IS NULL OR p_to_store IS NULL THEN
    RAISE EXCEPTION 'Cabang asal dan tujuan wajib dipilih' USING ERRCODE = '22023';
  END IF;
  IF p_from_store = p_to_store THEN
    RAISE EXCEPTION 'Cabang asal dan tujuan harus berbeda' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT FROM unnest(ARRAY[p_from_store, p_to_store]) AS requested(id)
    WHERE NOT EXISTS (
      SELECT FROM public.stores s
      WHERE s.id = requested.id AND (
        s.owner_id = v_actor OR EXISTS (
          SELECT FROM public.organization_members om
          WHERE om.organization_id = s.organization_id AND om.user_id = v_actor
            AND om.is_active AND om.role IN ('owner', 'admin')
        ) OR EXISTS (
          SELECT FROM public.store_members sm
          WHERE sm.store_id = s.id AND sm.user_id = v_actor AND sm.is_active AND sm.role = 'owner'
        )
      )
    )
  ) THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh menyalin katalog' USING ERRCODE = '42501';
  END IF;
  -- Kunci UUID berurutan untuk dua salinan yang berjalan berlawanan arah.
  IF p_from_store < p_to_store THEN
    SELECT * INTO v_from FROM public.stores s WHERE s.id = p_from_store FOR SHARE;
    SELECT * INTO v_to FROM public.stores s WHERE s.id = p_to_store FOR UPDATE;
  ELSE
    SELECT * INTO v_to FROM public.stores s WHERE s.id = p_to_store FOR UPDATE;
    SELECT * INTO v_from FROM public.stores s WHERE s.id = p_from_store FOR SHARE;
  END IF;
  IF v_from.id IS NULL OR v_to.id IS NULL THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh menyalin katalog' USING ERRCODE = '42501';
  END IF;
  IF NOT v_from.is_active OR NOT v_to.is_active THEN
    RAISE EXCEPTION 'Kedua cabang harus aktif' USING ERRCODE = '23514';
  END IF;
  IF v_from.organization_id IS NULL OR v_from.organization_id IS DISTINCT FROM v_to.organization_id THEN
    RAISE EXCEPTION 'Cabang harus dalam satu usaha' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT FROM public.store_activity_log sal WHERE sal.store_id = p_to_store
      AND sal.action = 'catalog.copied' AND sal.detail->>'from_store' = p_from_store::TEXT
  ) THEN
    RETURN jsonb_build_object('ok', true, 'copied', 0, 'already_copied', true);
  END IF;
  IF EXISTS (SELECT FROM public.products WHERE store_id = p_to_store) THEN
    RAISE EXCEPTION 'Katalog cabang tujuan sudah berisi produk' USING ERRCODE = '23514';
  END IF;

  -- Tahan nama kategori sampai pemetaan produk selesai.
  PERFORM c.id FROM public.product_categories c
  WHERE c.store_id IN (p_from_store, p_to_store) ORDER BY c.id FOR SHARE;
  INSERT INTO public.product_categories (store_id, organization_id, name, is_active)
  SELECT p_to_store, v_to.organization_id, c.name, c.is_active
  FROM public.product_categories c WHERE c.store_id = p_from_store
  ORDER BY lower(btrim(c.name))
  ON CONFLICT (store_id, lower(btrim(name))) DO NOTHING;

  PERFORM set_config('etoong.catalog_copy_rpc', 'on', true);
  INSERT INTO public.products (
    store_id, category_id, name, category, price, description, current_stock, track_stock,
    created_by, sku, barcode, unit, purchase_price, is_service, min_stock, image_url, is_active
  )
  SELECT p_to_store, target.id, p.name, p.category, p.price, p.description, 0, p.track_stock,
    v_actor, p.sku, p.barcode, p.unit, p.purchase_price, p.is_service, p.min_stock, p.image_url, p.is_active
  FROM public.products p
  LEFT JOIN public.product_categories source ON source.id = p.category_id AND source.store_id = p_from_store
  LEFT JOIN public.product_categories target
    ON target.store_id = p_to_store AND lower(btrim(target.name)) = lower(btrim(source.name))
  WHERE p.store_id = p_from_store
  ORDER BY p.created_at, p.id;
  GET DIAGNOSTICS v_copied = ROW_COUNT;
  PERFORM set_config('etoong.catalog_copy_rpc', coalesce(v_previous_copy_flag, ''), true);

  IF v_copied > 0 THEN
    INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
    VALUES (p_to_store, v_actor, 'catalog.copied', 'store', p_to_store,
      jsonb_build_object('from_store', p_from_store, 'count', v_copied));
  END IF;
  RETURN jsonb_build_object('ok', true, 'copied', v_copied, 'already_copied', false);
END;
$$;

REVOKE ALL ON FUNCTION public.apply_business_template(uuid), public.list_product_category_usage()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.apply_business_template(uuid), public.list_product_category_usage()
  TO authenticated;

CREATE OR REPLACE FUNCTION public.list_team_members(p_store_id UUID)
RETURNS TABLE (
  employee_id UUID, user_id UUID, name TEXT, role TEXT, branch_names TEXT[], branch_ids UUID[],
  is_active BOOLEAN, status TEXT, is_internal BOOLEAN, has_account BOOLEAN, "position" TEXT,
  phone TEXT, employee_number TEXT, contact_email TEXT, home_store_id UUID
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF NOT public.has_store_permission(p_store_id, 'staff.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  WITH team AS (
    SELECT e.id, e.user_id, e.name, coalesce(sm.role, home_member.role) AS role,
      assignments.names AS branch_names, assignments.ids AS branch_ids, e.is_active,
      CASE
        WHEN NOT e.is_active THEN 'inactive'
        WHEN (CASE WHEN e.user_id IS NULL THEN e.pin_locked_until ELSE up.locked_until END) > now() THEN 'locked'
        WHEN (CASE WHEN e.user_id IS NULL THEN e.pin_must_change ELSE up.must_change END) THEN 'must_change_pin'
        ELSE 'active'
      END AS status,
      lower(coalesce(p.email, '')) LIKE '%@etoong.internal' AS is_internal,
      e.user_id IS NOT NULL AS has_account
    FROM public.employees e
    JOIN public.stores branch ON branch.id = p_store_id AND branch.organization_id = e.organization_id
    LEFT JOIN public.store_members sm ON sm.user_id = e.user_id AND sm.store_id = p_store_id
    LEFT JOIN public.store_members home_member ON home_member.user_id = e.user_id AND home_member.store_id = e.store_id
    LEFT JOIN public.profiles p ON p.id = e.user_id
    LEFT JOIN public.user_pins up ON up.user_id = e.user_id
    CROSS JOIN LATERAL (
      SELECT coalesce(array_agg(s.name ORDER BY s.id), ARRAY[]::TEXT[]) AS names,
             coalesce(array_agg(s.id ORDER BY s.id), ARRAY[]::UUID[]) AS ids
      FROM public.employee_branch_assignments a JOIN public.stores s ON s.id = a.store_id
      WHERE a.employee_id = e.id AND a.is_active
    ) assignments
    WHERE e.store_id = p_store_id OR p_store_id = ANY(assignments.ids)

    UNION ALL

    SELECT NULL, sm.user_id, p.full_name, sm.role, ARRAY[]::TEXT[], ARRAY[]::UUID[], sm.is_active,
      CASE
        WHEN NOT sm.is_active THEN 'inactive'
        WHEN up.locked_until > now() THEN 'locked'
        WHEN up.must_change THEN 'must_change_pin'
        ELSE 'active'
      END, false, true
    FROM public.store_members sm
    JOIN public.profiles p ON p.id = sm.user_id
    LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
    WHERE sm.store_id = p_store_id AND NOT EXISTS (
      SELECT FROM public.employees e WHERE e.user_id = sm.user_id
    )
  )
  SELECT team.*, e.position, e.phone, e.employee_number, e.contact_email, e.store_id
  FROM team
  JOIN public.stores branch ON branch.id = p_store_id
  LEFT JOIN public.employees e ON e.id = team.id
    AND team.role IS DISTINCT FROM 'owner' AND team.user_id IS DISTINCT FROM branch.owner_id
  ORDER BY team.name;
END;
$$;

CREATE OR REPLACE FUNCTION public.list_employee_branches(p_employee_id UUID)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_owner BOOLEAN := coalesce(public.organization_role_of(v_org, auth.uid()) IN ('owner', 'admin'), false);
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.view');
  IF NOT EXISTS (
    SELECT FROM public.employees e
    WHERE e.id = p_employee_id AND e.organization_id = v_org
      AND (v_owner OR e.store_id = v_store OR public.employee_assigned_to_store(e.id, v_store))
  ) THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini atau tidak ditugaskan ke outlet aktif'
      USING ERRCODE = '42501';
  END IF;
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object(
      'id', a.id, 'store_id', a.store_id, 'store_name', s.name,
      'is_active', a.is_active, 'assigned_at', a.assigned_at
    ) ORDER BY s.name)
    FROM public.employee_branch_assignments a JOIN public.stores s ON s.id = a.store_id
    WHERE a.employee_id = p_employee_id AND (v_owner OR a.store_id = v_store)
  ), '[]'::JSONB);
END;
$$;

CREATE OR REPLACE FUNCTION public.assign_employee_branch(
  p_employee_id UUID, p_store_id UUID, p_is_active BOOLEAN DEFAULT TRUE
)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_employee_org UUID;
  v_home UUID;
  v_store_org UUID;
  v_id UUID;
  v_active BOOLEAN := coalesce(p_is_active, true);
  v_owner BOOLEAN := coalesce(public.organization_role_of(v_org, auth.uid()) IN ('owner', 'admin'), false);
BEGIN
  PERFORM public.private_assert_session_active();
  PERFORM public.require_store_permission(v_store, 'staff.manage');
  SELECT e.organization_id, e.store_id INTO v_employee_org, v_home
  FROM public.employees e WHERE e.id = p_employee_id FOR UPDATE;
  IF v_employee_org IS NULL THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_employee_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini' USING ERRCODE = '42501';
  END IF;
  IF NOT v_owner AND NOT public.private_has_store_permission(v_home, 'staff.manage', auth.uid()) THEN
    RAISE EXCEPTION 'Karyawan bukan milik outlet ini' USING ERRCODE = '42501';
  END IF;
  SELECT s.organization_id INTO v_store_org FROM public.stores s WHERE s.id = p_store_id;
  IF v_store_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Cabang tujuan bukan milik organisasi ini' USING ERRCODE = '42501';
  END IF;
  IF NOT v_active AND p_store_id = v_home THEN
    RAISE EXCEPTION 'Cabang utama karyawan tidak boleh dinonaktifkan' USING ERRCODE = '23514';
  END IF;
  IF NOT v_owner AND p_store_id <> v_home THEN
    IF NOT public.private_has_store_permission(p_store_id, 'staff.manage', auth.uid()) THEN
      RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage di cabang tujuan' USING ERRCODE = '42501';
    END IF;
    IF v_active AND NOT public.employee_assigned_to_store(p_employee_id, p_store_id) THEN
      RAISE EXCEPTION 'Hanya Pemilik yang dapat menambah penugasan outlet' USING ERRCODE = '42501';
    END IF;
  END IF;
  INSERT INTO public.employee_branch_assignments (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, v_active)
  ON CONFLICT (employee_id, store_id) DO UPDATE
    SET is_active = EXCLUDED.is_active, updated_at = timezone('utc'::text, now())
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_store, auth.uid(), 'employee.branch_assigned', 'employee', p_employee_id,
    jsonb_build_object('store_id', p_store_id, 'is_active', v_active, 'assignment_id', v_id));
  RETURN jsonb_build_object('id', v_id, 'employee_id', p_employee_id, 'store_id', p_store_id, 'is_active', v_active);
END;
$$;

REVOKE ALL ON FUNCTION public.list_team_members(UUID), public.list_employee_branches(UUID),
  public.assign_employee_branch(UUID, UUID, BOOLEAN) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_team_members(UUID), public.list_employee_branches(UUID),
  public.assign_employee_branch(UUID, UUID, BOOLEAN) TO authenticated;

COMMIT;
