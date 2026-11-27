CREATE FUNCTION public.private_insert_registered_device(
  p_store_id UUID, p_name TEXT, p_token_hash TEXT, p_created_by UUID, p_path TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_id UUID;
  v_base TEXT;
  v_name TEXT;
  v_n INTEGER := 1;
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Hash token tidak valid' USING ERRCODE = '23514';
  END IF;

  -- Pemanggil sudah mengunci stores agar nomor perangkat tidak berbenturan.
  IF p_name IS NULL OR btrim(p_name) = '' THEN
    SELECT COALESCE(NULLIF(btrim(o.name), ''), s.name)
      INTO v_base
    FROM public.stores s
    LEFT JOIN public.organizations o ON o.id = s.organization_id
    WHERE s.id = p_store_id;

    IF v_base IS NULL OR btrim(v_base) = '' THEN
      SELECT s.name INTO v_base FROM public.stores s WHERE s.id = p_store_id;
    END IF;

    LOOP
      v_name := btrim(left('Perangkat ' || v_n || ' · ' || v_base, 60));
      EXIT WHEN NOT EXISTS (
        SELECT 1
        FROM public.registered_devices d
        WHERE d.store_id = p_store_id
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

  INSERT INTO public.registered_devices (store_id, name, token_hash, created_by)
  VALUES (p_store_id, v_name, p_token_hash, p_created_by)
  RETURNING id INTO v_id;

  INSERT INTO public.store_activity_log (
    store_id, actor_id, action, target_type, target_id, detail
  ) VALUES (
    p_store_id, p_created_by, 'device.registered', 'registered_device', v_id,
    jsonb_build_object('name', v_name, 'path', p_path)
  );

  RETURN jsonb_build_object('device_id', v_id, 'name', v_name);
END;
$$;
REVOKE ALL ON FUNCTION public.private_insert_registered_device(UUID, TEXT, TEXT, UUID, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.register_device(p_name TEXT, p_token_hash TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_role TEXT;
  v_limit JSONB;
  v_org UUID;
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

  -- Jalur lama menolak hash cacat sebelum menyentuh bucket admin.
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Hash token tidak valid' USING ERRCODE = '23514';
  END IF;

  v_limit := public.private_rate_limit_hit('admin', v_store::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400',
            DETAIL = (v_limit->>'retry_after');
  END IF;

  RETURN public.private_insert_registered_device(v_store, p_name, p_token_hash, auth.uid(), v_path);
END;
$$;

ALTER TABLE public.security_rate_limits
  DROP CONSTRAINT security_rate_limits_kind_check,
  ADD CONSTRAINT security_rate_limits_kind_check
    CHECK (kind IN ('store', 'ip', 'device', 'device_fail', 'admin', 'pair_ip', 'pair_global'));

CREATE TABLE public.device_pairing_codes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  code_hash TEXT NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL CHECK (expires_at > created_at),
  consumed_at TIMESTAMPTZ,
  consumed_device_id UUID REFERENCES public.registered_devices(id) ON DELETE SET NULL,
  revoked_at TIMESTAMPTZ,
  revoked_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  CHECK (consumed_at IS NULL OR revoked_at IS NULL),
  CHECK (consumed_device_id IS NULL OR consumed_at IS NOT NULL),
  CHECK (revoked_by IS NULL OR revoked_at IS NOT NULL)
);

CREATE INDEX idx_device_pairing_codes_active
  ON public.device_pairing_codes (store_id, expires_at)
  WHERE consumed_at IS NULL AND revoked_at IS NULL;

ALTER TABLE public.device_pairing_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.device_pairing_codes FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.create_pairing_code(p_store_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_id UUID;
  v_limit JSONB;
  v_alphabet CONSTANT TEXT := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code TEXT;
  v_random BYTEA;
  v_byte INTEGER;
  v_expires TIMESTAMPTZ := now() + INTERVAL '48 hours';
BEGIN
  PERFORM public.private_assert_session_active();
  -- Helper lama menambah toleransi umur 5 detik; K8 membatasi umur ke 300.
  PERFORM public.private_assert_password_amr(295);

  IF public.private_store_role_of(p_store_id, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh membuat kode pasang' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.stores WHERE id = p_store_id AND is_active FOR UPDATE;
  IF NOT FOUND OR public.private_store_role_of(p_store_id, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Cabang tidak tersedia' USING ERRCODE = '42501';
  END IF;

  IF (SELECT count(*) FROM public.device_pairing_codes c
      WHERE c.store_id = p_store_id AND c.consumed_at IS NULL
        AND c.revoked_at IS NULL AND c.expires_at > now()) >= 5 THEN
    RAISE EXCEPTION 'Maksimal 5 kode pasang aktif' USING ERRCODE = '23514';
  END IF;

  v_limit := public.private_rate_limit_hit('admin', p_store_id::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400', DETAIL = (v_limit->>'retry_after');
  END IF;

  LOOP
    v_code := '';
    WHILE length(v_code) < 6 LOOP
      v_random := extensions.gen_random_bytes(8);
      FOR i IN 0..7 LOOP
        v_byte := get_byte(v_random, i);
        -- 248 adalah kelipatan 31 terbesar di bawah 256.
        IF v_byte < 248 THEN
          v_code := v_code || substr(v_alphabet, (v_byte % 31) + 1, 1);
          EXIT WHEN length(v_code) = 6;
        END IF;
      END LOOP;
    END LOOP;

    INSERT INTO public.device_pairing_codes (store_id, code_hash, created_by, expires_at)
    VALUES (p_store_id, encode(sha256(convert_to(v_code, 'UTF8')), 'hex'), v_actor, v_expires)
    ON CONFLICT (code_hash) DO NOTHING
    RETURNING id INTO v_id;
    EXIT WHEN FOUND;
  END LOOP;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id)
  VALUES (p_store_id, v_actor, 'pairing_code.created', 'device_pairing_code', v_id);

  RETURN jsonb_build_object(
    'id', v_id, 'code', left(v_code, 3) || '-' || right(v_code, 3),
    'expires_at', v_expires, 'store_id', p_store_id
  );
END;
$$;

CREATE FUNCTION public.list_pairing_codes(p_store_id UUID)
RETURNS TABLE (id UUID, created_at TIMESTAMPTZ, expires_at TIMESTAMPTZ)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  PERFORM public.private_assert_session_active();
  IF public.private_store_role_of(p_store_id, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh melihat kode pasang' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT c.id, c.created_at, c.expires_at
  FROM public.device_pairing_codes c
  WHERE c.store_id = p_store_id AND c.consumed_at IS NULL
    AND c.revoked_at IS NULL AND c.expires_at > now()
  ORDER BY c.expires_at, c.id;
END;
$$;

CREATE FUNCTION public.revoke_pairing_code(p_code_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_store UUID;
BEGIN
  PERFORM public.private_assert_session_active();
  SELECT c.store_id INTO v_store FROM public.device_pairing_codes c WHERE c.id = p_code_id;
  IF public.private_store_role_of(v_store, v_actor) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Kode pasang tidak dapat dicabut' USING ERRCODE = '42501';
  END IF;

  UPDATE public.device_pairing_codes c
  SET revoked_at = now(), revoked_by = v_actor
  WHERE c.id = p_code_id AND c.consumed_at IS NULL
    AND c.revoked_at IS NULL AND c.expires_at > now();
  IF FOUND THEN
    INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id)
    VALUES (v_store, v_actor, 'pairing_code.revoked', 'device_pairing_code', p_code_id);
  END IF;

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

CREATE FUNCTION public.private_redeem_pairing_code(p_code_hash TEXT, p_token_hash TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_code public.device_pairing_codes%ROWTYPE;
  v_device JSONB;
  v_device_id UUID;
  v_constraint TEXT;
  v_rejected CONSTANT JSONB := '{"ok":false}';
BEGIN
  IF p_token_hash IS NULL OR p_token_hash !~ '^[0-9a-f]{64}$' THEN
    RETURN v_rejected;
  END IF;

  SELECT c.* INTO v_code
  FROM public.device_pairing_codes c
  WHERE c.code_hash = p_code_hash
  FOR UPDATE;
  IF NOT FOUND OR v_code.consumed_at IS NOT NULL OR v_code.revoked_at IS NOT NULL
     OR v_code.expires_at <= clock_timestamp() THEN
    RETURN v_rejected;
  END IF;

  PERFORM 1 FROM public.stores WHERE id = v_code.store_id AND is_active FOR UPDATE;
  IF NOT FOUND OR v_code.expires_at <= clock_timestamp()
     OR public.private_store_role_of(v_code.store_id, v_code.created_by) IS DISTINCT FROM 'owner' THEN
    RETURN v_rejected;
  END IF;

  BEGIN
    v_device := public.private_insert_registered_device(
      v_code.store_id, NULL, p_token_hash, v_code.created_by, 'pairing_code'
    );
  EXCEPTION WHEN unique_violation THEN
    GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
    IF v_constraint = 'registered_devices_token_hash_key' THEN
      RETURN v_rejected;
    END IF;
    RAISE;
  END;

  v_device_id := (v_device->>'device_id')::UUID;
  UPDATE public.device_pairing_codes
  SET consumed_at = clock_timestamp(), consumed_device_id = v_device_id
  WHERE id = v_code.id;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (v_code.store_id, v_code.created_by, 'pairing_code.consumed', 'device_pairing_code', v_code.id,
          jsonb_build_object('code_id', v_code.id, 'device_id', v_device_id));

  RETURN v_device || jsonb_build_object('ok', TRUE, 'store_id', v_code.store_id);
END;
$$;

REVOKE ALL ON FUNCTION public.create_pairing_code(UUID), public.list_pairing_codes(UUID),
  public.revoke_pairing_code(UUID) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_pairing_code(UUID), public.list_pairing_codes(UUID),
  public.revoke_pairing_code(UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.private_redeem_pairing_code(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.private_redeem_pairing_code(TEXT, TEXT) TO service_role;
