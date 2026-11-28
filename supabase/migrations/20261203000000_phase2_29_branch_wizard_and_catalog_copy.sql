-- H6b-a Fase A: perluas create_branch dan tambah RPC copy_catalog.
--
-- Forward-only, tanpa mengubah migration lama:
--  1. create_branch: tambah parameter opsional p_province, p_city,
--     p_tax_enabled, p_tax_rate (semua DEFAULT NULL di akhir). Parameter
--     pajak yang NULL meniru cabang aktif pemanggil (current_store_id).
--  2. pk08_guard_product_status & sync_product_category: izinkan penyalinan
--     produk nonaktif atau berkategori arsip dalam satu organisasi saat GUC
--     transaksi-lokal etoong.catalog_copy_rpc = 'on', tanpa menulis log
--     product.deactivated yang memuat nama produk.
--  3. copy_catalog(p_from_store, p_to_store): salin katalog produk antar
--     cabang satu usaha milik Pemilik secara idempoten dengan stok awal 0.

-- ── 1. Perluas create_branch ─────────────────────────────────────────────────

DROP FUNCTION IF EXISTS public.create_branch(TEXT, TEXT, TEXT, TEXT, BOOLEAN);

CREATE FUNCTION public.create_branch(
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE,
  p_province TEXT DEFAULT NULL,
  p_city TEXT DEFAULT NULL,
  p_tax_enabled BOOLEAN DEFAULT NULL,
  p_tax_rate NUMERIC DEFAULT NULL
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
  v_province TEXT := NULLIF(btrim(COALESCE(p_province, '')), '');
  v_city TEXT := NULLIF(btrim(COALESCE(p_city, '')), '');
  v_cur_tax_enabled BOOLEAN;
  v_cur_tax_rate NUMERIC(5, 2);
  v_tax_enabled BOOLEAN;
  v_tax_rate NUMERIC;
  v_branch public.stores%ROWTYPE;
BEGIN
  PERFORM public.private_assert_session_active();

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

  IF length(COALESCE(v_province, '')) > 100 THEN
    RAISE EXCEPTION 'Provinsi maksimal 100 karakter' USING ERRCODE = '22023';
  END IF;
  IF length(COALESCE(v_city, '')) > 100 THEN
    RAISE EXCEPTION 'Kota maksimal 100 karakter' USING ERRCODE = '22023';
  END IF;
  IF v_city IS NOT NULL AND v_province IS NULL THEN
    RAISE EXCEPTION 'Pilih provinsi sebelum mengisi kota' USING ERRCODE = '22023';
  END IF;

  SELECT s.organization_id,
         COALESCE(s.tax_enabled, FALSE),
         COALESCE(s.tax_rate, 0)
  INTO v_organization, v_cur_tax_enabled, v_cur_tax_rate
  FROM public.stores s
  WHERE s.id = v_current;

  IF v_organization IS NULL
     OR COALESCE(public.organization_role_of(v_organization, v_actor), '')
        NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  v_tax_enabled := COALESCE(p_tax_enabled, v_cur_tax_enabled, FALSE);
  v_tax_rate := COALESCE(p_tax_rate, v_cur_tax_rate, 0);

  IF NOT (v_tax_rate >= 0 AND v_tax_rate <= 100) THEN
    RAISE EXCEPTION 'Tarif pajak harus antara 0 dan 100' USING ERRCODE = '22023';
  END IF;
  IF round(v_tax_rate, 2) <> v_tax_rate THEN
    RAISE EXCEPTION 'Tarif pajak maksimal 2 desimal' USING ERRCODE = '22023';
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
    inventory_enabled, province, city, tax_enabled, tax_rate,
    onboarding_state, onboarding_completed_at, is_active
  )
  VALUES (
    btrim(p_name), v_owner, v_organization,
    NULLIF(btrim(COALESCE(p_address, '')), ''),
    NULLIF(btrim(COALESCE(p_phone, '')), ''),
    v_code,
    COALESCE(p_inventory_enabled, FALSE),
    v_province,
    v_city,
    v_tax_enabled,
    v_tax_rate::NUMERIC(5, 2),
    'ready', timezone('utc'::text, now()), TRUE
  )
  RETURNING * INTO v_branch;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_branch.id, v_actor, 'branch.created', 'store', v_branch.id,
    jsonb_build_object(
      'organization_id', v_organization,
      'business_type_code', v_code,
      'inventory_enabled', v_branch.inventory_enabled,
      'tax_enabled', v_branch.tax_enabled,
      'tax_rate', v_branch.tax_rate,
      'province', v_branch.province,
      'city', v_branch.city
    )
  );

  PERFORM public.apply_business_template(v_branch.id);

  RETURN jsonb_build_object(
    'id', v_branch.id,
    'organization_id', v_branch.organization_id,
    'name', v_branch.name,
    'is_active', v_branch.is_active,
    'business_type', v_branch.business_type,
    'inventory_enabled', v_branch.inventory_enabled,
    'province', v_branch.province,
    'city', v_branch.city,
    'tax_enabled', v_branch.tax_enabled,
    'tax_rate', v_branch.tax_rate
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_branch(
  TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, BOOLEAN, NUMERIC
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_branch(
  TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, BOOLEAN, NUMERIC
) TO authenticated;

-- ── 2. Trigger produk kompatibel dengan salin katalog ───────────────────────

CREATE OR REPLACE FUNCTION public.pk08_guard_product_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF (TG_OP = 'INSERT' AND NEW.is_active IS NOT FALSE)
     OR (TG_OP = 'UPDATE' AND NEW.is_active IS NOT DISTINCT FROM OLD.is_active)
     OR COALESCE(current_setting('etoong.catalog_copy_rpc', TRUE), '') = 'on' THEN
    RETURN NEW;
  END IF;
  IF auth.uid() IS NOT NULL THEN
    PERFORM public.require_store_permission(NEW.store_id, 'products.delete');
    INSERT INTO public.store_activity_log(
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      NEW.store_id, auth.uid(),
      CASE WHEN NEW.is_active THEN 'product.reactivated' ELSE 'product.deactivated' END,
      'product', NEW.id, jsonb_build_object('name', NEW.name)
    );
  END IF;
  RETURN NEW;
END
$$;

CREATE OR REPLACE FUNCTION public.sync_product_category()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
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
  IF NOT v_row.is_active
     AND v_row.id IS DISTINCT FROM v_old_category
     AND COALESCE(current_setting('etoong.catalog_copy_rpc', TRUE), '') <> 'on' THEN
    RAISE EXCEPTION 'Kategori ini nonaktif. Pilih kategori lain atau aktifkan kembali.'
      USING ERRCODE = '23514';
  END IF;
  NEW.category_id := v_row.id;
  NEW.category := v_row.name;
  RETURN NEW;
END
$$;

REVOKE ALL ON FUNCTION public.pk08_guard_product_status(),
  public.sync_product_category()
  FROM PUBLIC, anon, authenticated, service_role;

-- ── 3. Salin katalog antar cabang ────────────────────────────────────────────

CREATE FUNCTION public.copy_catalog(
  p_from_store UUID,
  p_to_store UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_from public.stores%ROWTYPE;
  v_to public.stores%ROWTYPE;
  v_copied INTEGER := 0;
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

  -- Cek kepemilikan pra-kunci: ikuti aturan private_store_role_of tanpa
  -- menindas toko nonaktif supaya cabang nonaktif mengembalikan 23514.
  IF NOT EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = p_from_store
      AND (
        s.owner_id = v_actor
        OR EXISTS (
          SELECT 1 FROM public.organization_members om
          WHERE om.organization_id = s.organization_id
            AND om.user_id = v_actor AND om.is_active AND om.role IN ('owner', 'admin')
        )
        OR EXISTS (
          SELECT 1 FROM public.store_members sm
          WHERE sm.store_id = s.id
            AND sm.user_id = v_actor AND sm.is_active AND sm.role = 'owner'
        )
      )
  ) OR NOT EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = p_to_store
      AND (
        s.owner_id = v_actor
        OR EXISTS (
          SELECT 1 FROM public.organization_members om
          WHERE om.organization_id = s.organization_id
            AND om.user_id = v_actor AND om.is_active AND om.role IN ('owner', 'admin')
        )
        OR EXISTS (
          SELECT 1 FROM public.store_members sm
          WHERE sm.store_id = s.id
            AND sm.user_id = v_actor AND sm.is_active AND sm.role = 'owner'
        )
      )
  ) THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh menyalin katalog' USING ERRCODE = '42501';
  END IF;

  -- Kunci dalam urutan UUID untuk mencegah deadlock saat dua panggilan berlawanan arah.
  IF p_from_store < p_to_store THEN
    SELECT * INTO v_from FROM public.stores s WHERE s.id = p_from_store FOR SHARE;
    SELECT * INTO v_to   FROM public.stores s WHERE s.id = p_to_store   FOR UPDATE;
  ELSE
    SELECT * INTO v_to   FROM public.stores s WHERE s.id = p_to_store   FOR UPDATE;
    SELECT * INTO v_from FROM public.stores s WHERE s.id = p_from_store FOR SHARE;
  END IF;

  -- Pastikan baris terkunci ada, lalu cek aktif, lalu cek satu organisasi.
  IF v_from.id IS NULL OR v_to.id IS NULL THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh menyalin katalog' USING ERRCODE = '42501';
  END IF;

  IF NOT v_from.is_active OR NOT v_to.is_active THEN
    RAISE EXCEPTION 'Kedua cabang harus aktif' USING ERRCODE = '23514';
  END IF;

  IF v_from.organization_id IS NULL
     OR v_from.organization_id IS DISTINCT FROM v_to.organization_id THEN
    RAISE EXCEPTION 'Cabang harus dalam satu usaha' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.store_activity_log sal
    WHERE sal.store_id = p_to_store
      AND sal.action = 'catalog.copied'
      AND sal.detail->>'from_store' = p_from_store::TEXT
  ) THEN
    RETURN jsonb_build_object(
      'ok', TRUE,
      'copied', 0,
      'already_copied', TRUE
    );
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.products p
    WHERE p.store_id = p_to_store
  ) THEN
    RAISE EXCEPTION 'Katalog cabang tujuan sudah berisi produk'
      USING ERRCODE = '23514';
  END IF;

  PERFORM set_config('etoong.catalog_copy_rpc', 'on', TRUE);

  INSERT INTO public.products (
    store_id,
    category_id,
    name,
    category,
    price,
    description,
    current_stock,
    track_stock,
    created_by,
    sku,
    barcode,
    unit,
    purchase_price,
    is_service,
    min_stock,
    image_url,
    is_active
  )
  SELECT
    p_to_store,
    p.category_id,
    p.name,
    p.category,
    p.price,
    p.description,
    0,
    p.track_stock,
    v_actor,
    p.sku,
    p.barcode,
    p.unit,
    p.purchase_price,
    p.is_service,
    p.min_stock,
    p.image_url,
    p.is_active
  FROM public.products p
  WHERE p.store_id = p_from_store
  ORDER BY p.created_at, p.id;

  GET DIAGNOSTICS v_copied = ROW_COUNT;

  IF v_copied > 0 THEN
    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      p_to_store, v_actor, 'catalog.copied', 'store', p_to_store,
      jsonb_build_object(
        'from_store', p_from_store,
        'count', v_copied
      )
    );
  END IF;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'copied', v_copied,
    'already_copied', FALSE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.copy_catalog(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION public.copy_catalog(UUID, UUID)
  TO authenticated;
