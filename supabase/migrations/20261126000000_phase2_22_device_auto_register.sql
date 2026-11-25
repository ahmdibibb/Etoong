-- H2 Fase A: perangkat terhubung otomatis setelah setup atau Masuk.
--
-- `register_device` tetap (TEXT, TEXT). Tanpa kata sandi segar, pendaftaran
-- hanya boleh untuk perangkat pertama di seluruh usaha selama 30 menit sejak
-- setup cabang selesai (K3 + K14). Nama otomatis "Perangkat N · [usaha]"
-- dihitung per cabang dan diamankan kunci baris `stores`.

CREATE OR REPLACE FUNCTION public.private_has_fresh_password_amr(
  p_max_seconds INTEGER DEFAULT 300
)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_claims JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN FALSE;
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  RETURN COALESCE((
    SELECT EXISTS (
      SELECT 1
      FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
      WHERE amr->>'method' = 'password'
        AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
          >= extract(epoch FROM now()) - p_max_seconds - 5
        AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
          <= extract(epoch FROM now()) + 5
    )
  ), FALSE);
END;
$$;

REVOKE ALL ON FUNCTION public.private_has_fresh_password_amr(INTEGER)
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.register_device(
  p_name TEXT,
  p_token_hash TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
  v_id UUID;
  v_limit JSONB;
  v_org UUID;
  v_base TEXT;
  v_name TEXT;
  v_n INTEGER := 1;
  v_path TEXT;
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_role := public.private_store_role_of(v_store, auth.uid());
  IF v_role IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mendaftarkan perangkat'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = v_store;

  -- Kunci usaha dulu agar dua cabang tidak sama-sama lolos sebagai perangkat pertama.
  IF v_org IS NOT NULL THEN
    PERFORM 1 FROM public.organizations WHERE id = v_org FOR UPDATE;
  END IF;
  PERFORM 1 FROM public.stores WHERE id = v_store FOR UPDATE;

  IF public.private_has_fresh_password_amr(300) THEN
    v_path := 'password';
  ELSE
    IF NOT EXISTS (
      SELECT 1
      FROM public.stores s
      WHERE s.id = v_store
        AND s.onboarding_completed_at IS NOT NULL
        AND s.onboarding_completed_at >= now() - INTERVAL '30 minutes'
    ) OR EXISTS (
      SELECT 1
      FROM public.registered_devices rd
      JOIN public.stores s ON s.id = rd.store_id
      WHERE rd.revoked_at IS NULL
        AND (
          (v_org IS NOT NULL AND s.organization_id = v_org)
          OR (v_org IS NULL AND s.id = v_store)
        )
    ) THEN
      RAISE EXCEPTION 'Masuk ulang dengan kata sandi' USING ERRCODE = '42501';
    END IF;
    v_path := 'first_device';
  END IF;

  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Hash token tidak valid' USING ERRCODE = '23514';
  END IF;

  v_limit := public.private_rate_limit_hit('admin', v_store::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400',
            DETAIL = (v_limit->>'retry_after');
  END IF;

  IF p_name IS NULL OR btrim(p_name) = '' THEN
    SELECT COALESCE(NULLIF(btrim(o.name), ''), s.name)
      INTO v_base
    FROM public.stores s
    LEFT JOIN public.organizations o ON o.id = s.organization_id
    WHERE s.id = v_store;

    -- Bila organizations.name kosong, pakai stores.name (bukan v_base kosong).
    IF v_base IS NULL OR btrim(v_base) = '' THEN
      SELECT s.name INTO v_base FROM public.stores s WHERE s.id = v_store;
    END IF;

    LOOP
      v_name := btrim(left('Perangkat ' || v_n || ' · ' || v_base, 60));
      EXIT WHEN NOT EXISTS (
        SELECT 1
        FROM public.registered_devices d
        WHERE d.store_id = v_store
          AND d.revoked_at IS NULL
          AND lower(btrim(d.name)) = lower(v_name)
      );
      v_n := v_n + 1;
    END LOOP;
  ELSE
    IF char_length(btrim(p_name)) NOT BETWEEN 1 AND 60 THEN
      RAISE EXCEPTION 'Nama perangkat wajib 1-60 karakter' USING ERRCODE = '23514';
    END IF;
    v_name := btrim(p_name);
  END IF;

  INSERT INTO public.registered_devices (
    store_id, name, token_hash, created_by
  ) VALUES (
    v_store, v_name, p_token_hash, auth.uid()
  )
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    v_store, auth.uid(), 'device.registered', 'registered_device', v_id,
    jsonb_build_object('name', v_name, 'path', v_path)
  );

  RETURN jsonb_build_object('device_id', v_id, 'name', v_name);
END;
$$;
