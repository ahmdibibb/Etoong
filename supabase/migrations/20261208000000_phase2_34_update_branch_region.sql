-- UI-4 / U4-3: perluas update_branch_profile untuk mendukung provinsi dan kota.
--
-- Forward-only, tanpa mengubah migration lama:
--  1. DROP signature lama (6 argumen) agar tidak ada dua overload ambigu di PostgREST.
--  2. CREATE signature baru (9 argumen) dengan p_province, p_city, p_set_region DEFAULT FALSE.
--  3. Saat p_set_region = FALSE (termasuk panggilan 6 argumen klien Build <= 8),
--     kolom province & city lama dipertahankan apa adanya.
--  4. Saat p_set_region = TRUE, keduanya divalidasi (btrim, <= 100 karakter,
--     kota wajib disertai provinsi) lalu disimpan (NULL menghapus nilai).

DROP FUNCTION IF EXISTS public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN
);

CREATE FUNCTION public.update_branch_profile(
  p_store_id UUID,
  p_name TEXT,
  p_address TEXT DEFAULT NULL,
  p_phone TEXT DEFAULT NULL,
  p_business_type TEXT DEFAULT 'other',
  p_inventory_enabled BOOLEAN DEFAULT FALSE,
  p_province TEXT DEFAULT NULL,
  p_city TEXT DEFAULT NULL,
  p_set_region BOOLEAN DEFAULT FALSE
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
  v_set_region BOOLEAN := COALESCE(p_set_region, FALSE);
  v_province TEXT := NULLIF(btrim(COALESCE(p_province, '')), '');
  v_city TEXT := NULLIF(btrim(COALESCE(p_city, '')), '');
  v_branch public.stores%ROWTYPE;
BEGIN
  PERFORM public.private_assert_session_active();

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

  IF v_set_region THEN
    IF length(COALESCE(v_province, '')) > 100 THEN
      RAISE EXCEPTION 'Provinsi maksimal 100 karakter' USING ERRCODE = '22023';
    END IF;
    IF length(COALESCE(v_city, '')) > 100 THEN
      RAISE EXCEPTION 'Kota maksimal 100 karakter' USING ERRCODE = '22023';
    END IF;
    IF v_city IS NOT NULL AND v_province IS NULL THEN
      RAISE EXCEPTION 'Pilih provinsi sebelum mengisi kota' USING ERRCODE = '22023';
    END IF;
  END IF;

  UPDATE public.stores
  SET name = btrim(p_name),
      address = NULLIF(btrim(COALESCE(p_address, '')), ''),
      phone = NULLIF(btrim(COALESCE(p_phone, '')), ''),
      business_type = v_code,
      inventory_enabled = COALESCE(p_inventory_enabled, FALSE),
      province = CASE WHEN v_set_region THEN v_province ELSE province END,
      city = CASE WHEN v_set_region THEN v_city ELSE city END,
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
    'province', v_branch.province,
    'city', v_branch.city,
    'inventory_enabled', v_branch.inventory_enabled,
    'is_active', v_branch.is_active
  );
END;
$$;

REVOKE ALL ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, BOOLEAN
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.update_branch_profile(
  UUID, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TEXT, TEXT, BOOLEAN
) TO authenticated;
