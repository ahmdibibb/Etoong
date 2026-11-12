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
