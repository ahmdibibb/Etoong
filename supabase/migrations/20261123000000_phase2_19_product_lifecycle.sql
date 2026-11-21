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
