CREATE FUNCTION public.list_open_shifts(p_store_ids UUID[] DEFAULT NULL)
RETURNS TABLE (
  store_id UUID,
  store_name TEXT,
  register_id UUID,
  register_code TEXT,
  register_name TEXT,
  shift_id UUID,
  shift_number TEXT,
  opened_by UUID,
  opener_name TEXT,
  opened_at TIMESTAMPTZ,
  is_stale BOOLEAN
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_organization UUID;
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_organization := public.current_organization_id();

  RETURN QUERY
  SELECT s.id, s.name, r.id, r.code, r.name, cs.id, cs.shift_number, cs.opened_by,
         COALESCE(
           CASE WHEN strpos(e.name, '@') = 0 THEN NULLIF(btrim(e.name), '') END,
           CASE WHEN strpos(p.full_name, '@') = 0 THEN NULLIF(btrim(p.full_name), '') END
         ),
         cs.opened_at,
         (cs.opened_at AT TIME ZONE 'Asia/Jakarta')::DATE < (now() AT TIME ZONE 'Asia/Jakarta')::DATE AS stale
  FROM public.stores s
  JOIN public.cash_shifts cs ON cs.store_id = s.id AND cs.status = 'open'
  JOIN public.registers r ON r.id = cs.register_id AND r.store_id = s.id
  LEFT JOIN public.employees e ON e.user_id = cs.opened_by AND e.organization_id = s.organization_id
  LEFT JOIN public.profiles p ON p.id = cs.opened_by
  WHERE s.organization_id = v_organization
    AND s.is_active
    AND (p_store_ids IS NULL OR s.id = ANY(p_store_ids))
    AND (public.private_has_store_permission(s.id, 'reports.view', v_actor)
         OR public.private_has_store_permission(s.id, 'shift.manage', v_actor))
  ORDER BY stale DESC, cs.opened_at, s.name, cs.id;
END;
$$;

REVOKE ALL ON FUNCTION public.list_open_shifts(UUID[]) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_open_shifts(UUID[]) TO authenticated;

CREATE FUNCTION public.private_normalize_indonesian_phone(p_phone TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
STRICT
SET search_path = pg_catalog
AS $$
  SELECT CASE WHEN normalized COLLATE "C" ~ '^(08|[+]?62)[0-9]{8,13}$' THEN normalized END
  FROM (SELECT regexp_replace(p_phone, '[[:space:]-]', '', 'g') AS normalized) AS phone;
$$;

REVOKE ALL ON FUNCTION public.private_normalize_indonesian_phone(TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

ALTER TABLE public.profiles
  ADD COLUMN whatsapp TEXT,
  ADD CONSTRAINT profiles_whatsapp_format CHECK (
    whatsapp IS NULL OR whatsapp COLLATE "C" ~ '^(08|[+]?62)[0-9]{8,13}$'
  );

-- phase0 sudah mempersempit UPDATE profiles ke full_name; ulangi agar WhatsApp
-- tidak bisa ditulis klien meski grant tabel tingkat hosted ikut berlaku.
REVOKE UPDATE ON public.profiles FROM authenticated, anon;
GRANT UPDATE (full_name) ON public.profiles TO authenticated;

CREATE OR REPLACE FUNCTION public.private_normalize_employee_profile(
  p_position TEXT, p_phone TEXT, p_employee_number TEXT, p_contact_email TEXT
)
RETURNS TABLE ("position" TEXT, phone TEXT, employee_number TEXT, contact_email TEXT)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog
AS $$
BEGIN
  "position" := NULLIF(regexp_replace(p_position, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  phone := public.private_normalize_indonesian_phone(p_phone);
  employee_number := NULLIF(regexp_replace(p_employee_number, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  contact_email := NULLIF(lower(regexp_replace(p_contact_email, '^[[:space:]]+|[[:space:]]+$', '', 'g')), '');

  IF char_length("position") > 60 THEN
    RAISE EXCEPTION 'Posisi maksimal 60 karakter.' USING ERRCODE = '23514';
  END IF;
  IF phone IS NULL AND p_phone ~ '[^[:space:]]' THEN
    RAISE EXCEPTION 'No ponsel harus 10-15 digit dan diawali 08, 62, atau +62.'
      USING ERRCODE = '23514';
  END IF;
  IF employee_number COLLATE "C" !~ '^[A-Za-z0-9]{4,20}$' THEN
    RAISE EXCEPTION 'NIP harus 4-20 karakter, hanya huruf A-Z dan angka.'
      USING ERRCODE = '23514';
  END IF;
  employee_number := upper(employee_number COLLATE "C");
  IF char_length(contact_email) > 254
     OR contact_email !~ '^[^[:space:]@]+@[^[:space:]@.]+([.][^[:space:]@.]+)+$' THEN
    RAISE EXCEPTION 'Email kontak tidak valid. Panjang maksimal 254 karakter.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEXT;
END;
$$;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public AS $$
DECLARE
  v_internal BOOLEAN :=
    lower(COALESCE(NEW.raw_user_meta_data->>'etoong_internal', 'false')) = 'true'
    AND lower(COALESCE(NEW.email, '')) LIKE '%@etoong.internal';
BEGIN
  INSERT INTO public.profiles (id, full_name, email, whatsapp)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    COALESCE(NEW.email, ''),
    CASE WHEN NOT v_internal THEN
      public.private_normalize_indonesian_phone(NEW.raw_user_meta_data->>'whatsapp')
    END
  )
  ON CONFLICT (id) DO UPDATE
    SET full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
        email     = COALESCE(EXCLUDED.email, profiles.email),
        whatsapp  = COALESCE(EXCLUDED.whatsapp, profiles.whatsapp);

  IF v_internal THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.stores (id, name, owner_id, inventory_enabled, onboarding_state)
  VALUES (NEW.id, 'Toko baru', NEW.id, FALSE, 'needs_business_type')
  ON CONFLICT (id) DO NOTHING;

  UPDATE public.profiles
  SET store_id = NEW.id
  WHERE id = NEW.id AND store_id IS NULL;

  RETURN NEW;
END;
$$;
