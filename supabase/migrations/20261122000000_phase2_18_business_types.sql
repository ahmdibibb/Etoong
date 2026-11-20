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
