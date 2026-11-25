-- H1: PIN bawaan 123456.
--
-- Forward-only dan replay-safe.
--  * `user_pins.is_default` menandai PIN bawaan 123456. Baris lama tetap FALSE
--    (K2), tanpa backfill.
--  * PIN lemah ditolak saat orang memilih PIN baru. PIN bawaan 123456 hanya
--    dibuat oleh jalur server (Edge / ensure_owner_default_pin), bukan oleh
--    ketikan orang.
--  * Reset memakai 123456 bila PIN kosong dan selalu mewajibkan ganti (D9c).
--  * `pin_proofs` menyimpan used_default_pin dan store_id supaya penggunaan
--    PIN bawaan tercatat di log saat bukti dikonsumsi (D19c).

-- ── 1. Penanda PIN bawaan ───────────────────────────────────────────────────
ALTER TABLE public.user_pins
  ADD COLUMN IF NOT EXISTS is_default BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.pin_proofs
  ADD COLUMN IF NOT EXISTS used_default_pin BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.pin_proofs
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id) ON DELETE SET NULL;

-- ── 2. Pengaturan toko: tampilkan Owner di daftar PIN perangkat ─────────────
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS show_owner_in_pos BOOLEAN NOT NULL DEFAULT TRUE;

GRANT UPDATE (show_owner_in_pos) ON public.stores TO authenticated;

CREATE OR REPLACE FUNCTION public.log_store_show_owner_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.show_owner_in_pos IS DISTINCT FROM OLD.show_owner_in_pos THEN
    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      NEW.id, auth.uid(), 'store.settings_updated', 'store', NEW.id,
      jsonb_build_object(
        'changed', jsonb_build_array('show_owner_in_pos'),
        'old', jsonb_build_object('show_owner_in_pos', OLD.show_owner_in_pos),
        'new', jsonb_build_object('show_owner_in_pos', NEW.show_owner_in_pos)
      )
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS log_store_show_owner_change ON public.stores;
CREATE TRIGGER log_store_show_owner_change
  AFTER UPDATE ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.log_store_show_owner_change();

REVOKE ALL ON FUNCTION public.log_store_show_owner_change()
  FROM PUBLIC, anon, authenticated;

-- ── 3. Aturan PIN lemah ─────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_is_weak_pin(p_pin TEXT)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, public
AS $$
  SELECT CASE
    WHEN p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN FALSE
    WHEN p_pin ~ '^([0-9])\1{5}$' THEN TRUE
    ELSE (
      SELECT bool_and(
               substr(p_pin, i, 1)::INTEGER
                 - substr(p_pin, i - 1, 1)::INTEGER = 1
             )
             OR bool_and(
               substr(p_pin, i, 1)::INTEGER
                 - substr(p_pin, i - 1, 1)::INTEGER = -1
             )
      FROM generate_series(2, 6) AS i
    )
  END;
$$;

REVOKE ALL ON FUNCTION public.private_is_weak_pin(TEXT)
  FROM PUBLIC, anon, authenticated;

-- ── 4. Bukti PIN dan status ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_consume_pin_proof(
  p_user_id UUID,
  p_purpose TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_id UUID;
  v_default BOOLEAN;
  v_store UUID;
BEGIN
  WITH candidate AS (
    SELECT pp.id
    FROM public.pin_proofs pp
    WHERE pp.user_id = p_user_id
      AND pp.purpose = p_purpose
      AND pp.consumed_at IS NULL
      AND pp.expires_at > now()
    ORDER BY pp.expires_at
    LIMIT 1
    FOR UPDATE
  )
  UPDATE public.pin_proofs p
  SET consumed_at = now()
  FROM candidate c
  WHERE p.id = c.id
  RETURNING p.id, p.used_default_pin, p.store_id
  INTO v_id, v_default, v_store;

  IF v_id IS NULL THEN
    RAISE EXCEPTION 'Verifikasi PIN diperlukan' USING ERRCODE = '42501';
  END IF;

  -- Penanda D19c. Kegagalan menulis log tidak boleh menggagalkan aksi utama.
  IF COALESCE(v_default, FALSE) AND v_store IS NOT NULL THEN
    BEGIN
      INSERT INTO public.store_activity_log
        (store_id, actor_id, action, target_type, target_id, detail)
      VALUES (
        v_store, p_user_id, 'pin.default_used', 'user', p_user_id,
        jsonb_build_object(
          'used_default_pin', TRUE,
          'purpose', p_purpose
        )
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'Gagal mencatat pin.default_used (SQLSTATE %): %',
        SQLSTATE, SQLERRM;
    END;
  END IF;

  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_pin_status()
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_hash TEXT;
  v_must BOOLEAN;
  v_locked TIMESTAMPTZ;
  v_default BOOLEAN;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT up.pin_hash, up.must_change, up.locked_until, up.is_default
  INTO v_hash, v_must, v_locked, v_default
  FROM public.user_pins up
  WHERE up.user_id = v_user;

  RETURN jsonb_build_object(
    'has_pin', COALESCE(v_hash IS NOT NULL AND v_hash <> '', FALSE),
    'must_change', COALESCE(v_must, FALSE),
    'is_default', COALESCE(v_default, FALSE),
    'locked_until', v_locked
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_my_pin(
  p_pin TEXT,
  p_purpose TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_result JSONB;
  v_proof UUID;
  v_ttl INTERVAL;
  v_default BOOLEAN;
  v_store UUID;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_purpose IS NOT NULL AND p_purpose NOT IN (
    'reset_pin', 'close_shift', 'force_close_shift', 'void_transaction'
  ) THEN
    RAISE EXCEPTION 'Tujuan verifikasi PIN tidak dikenal'
      USING ERRCODE = '23514';
  END IF;

  v_result := public.private_check_pin('account', v_user, p_pin);

  IF (v_result->>'ok')::BOOLEAN AND p_purpose IS NOT NULL THEN
    v_ttl := CASE
      WHEN p_purpose IN ('close_shift', 'force_close_shift')
        THEN INTERVAL '10 minutes'
      ELSE INTERVAL '60 seconds'
    END;

    SELECT COALESCE(up.is_default, FALSE) INTO v_default
    FROM public.user_pins up
    WHERE up.user_id = v_user;

    v_store := public.current_store_id();

    UPDATE public.pin_proofs pp
    SET consumed_at = now()
    WHERE pp.user_id = v_user
      AND pp.purpose = p_purpose
      AND pp.consumed_at IS NULL;

    INSERT INTO public.pin_proofs
      (user_id, purpose, expires_at, used_default_pin, store_id)
    VALUES (v_user, p_purpose, now() + v_ttl, COALESCE(v_default, FALSE), v_store)
    RETURNING id INTO v_proof;
    v_result := v_result || jsonb_build_object(
      'proof_id', v_proof,
      'purpose', p_purpose,
      'expires_at', now() + v_ttl
    );
  END IF;

  RETURN v_result;
END;
$$;

-- ── 5. PIN akun: pilih, ganti, pulihkan ─────────────────────────────────────
CREATE OR REPLACE FUNCTION public.set_my_pin(p_new_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.user_pins up
    WHERE up.user_id = v_user AND up.pin_hash <> ''
  ) THEN
    RAISE EXCEPTION 'PIN sudah ada. Gunakan ganti PIN' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    v_user,
    extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    FALSE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      is_default = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.change_my_pin(
  p_old_pin TEXT,
  p_new_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_check JSONB;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  v_check := public.private_check_pin('account', v_user, p_old_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.user_pins
  SET pin_hash = extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
      must_change = FALSE,
      is_default = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now()
  WHERE user_id = v_user;

  RETURN jsonb_build_object(
    'ok', TRUE, 'reason', NULL, 'remaining_attempts', 5, 'locked_until', NULL
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.recover_my_pin(p_new_pin TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_claims JSONB;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  IF v_claims IS NULL OR NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
    WHERE amr->>'method' = 'password'
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        >= extract(epoch FROM now() - INTERVAL '15 minutes')
  ) THEN
    RAISE EXCEPTION 'Masuk ulang dengan kata sandi'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    v_user,
    extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    FALSE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      is_default = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

-- ── 6. Reset PIN akun: wajib ganti (D9c) ─────────────────────────────────────
CREATE OR REPLACE FUNCTION public.reset_user_pin(
  p_user_id UUID,
  p_new_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_actor UUID := auth.uid();
  v_actor_role TEXT;
  v_target_role TEXT;
  v_pin TEXT := NULLIF(btrim(p_new_pin), '');
  v_is_default BOOLEAN := v_pin IS NULL;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_user_id = v_actor THEN
    RAISE EXCEPTION 'Gunakan ganti PIN untuk akun sendiri'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  v_actor_role := public.private_store_role_of(v_store, v_actor);
  v_target_role := public.private_store_role_of(v_store, p_user_id);

  IF v_target_role IS NULL THEN
    RAISE EXCEPTION 'Pengguna bukan anggota toko ini' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'PIN Pemilik hanya dapat dipulihkan sendiri'
      USING ERRCODE = '42501';
  END IF;
  IF v_actor_role = 'owner' THEN
    NULL;
  ELSIF v_actor_role = 'manager'
    AND v_target_role IN ('cashier', 'warehouse', 'staff') THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'Tidak berwenang mereset PIN pengguna ini'
      USING ERRCODE = '42501';
  END IF;

  IF NOT v_is_default AND v_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(v_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_user_id,
    extensions.crypt(COALESCE(v_pin, '123456'), extensions.gen_salt('bf', 10)),
    TRUE,
    v_is_default
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = TRUE,
      is_default = EXCLUDED.is_default,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  INSERT INTO public.store_activity_log
    (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (
    v_store, v_actor, 'reset_user_pin', 'user', p_user_id,
    jsonb_build_object('must_change', TRUE, 'is_default', v_is_default)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE, 'is_default', v_is_default);
END;
$$;

-- ── 7. Owner lama tanpa PIN ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.ensure_owner_default_pin()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_store UUID;
  v_has BOOLEAN;
  v_written INTEGER;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_store
  FROM public.stores s
  WHERE s.owner_id = v_user AND s.is_active
  ORDER BY (s.id = public.current_store_id()) DESC, s.created_at
  LIMIT 1;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Hanya Pemilik toko aktif yang dapat memakai PIN bawaan'
      USING ERRCODE = '42501';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.user_pins up
    WHERE up.user_id = v_user AND up.pin_hash <> ''
  ) INTO v_has;

  IF v_has THEN
    RETURN jsonb_build_object('ok', TRUE, 'created', FALSE);
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    v_user,
    extensions.crypt('123456', extensions.gen_salt('bf', 10)),
    FALSE,
    TRUE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      is_default = TRUE,
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now()
  WHERE public.user_pins.pin_hash = '';

  GET DIAGNOSTICS v_written = ROW_COUNT;
  IF v_written > 0 THEN
    INSERT INTO public.store_activity_log
      (store_id, actor_id, action, target_type, target_id)
    VALUES (v_store, v_user, 'pin.default_created', 'user', v_user);
  END IF;

  RETURN jsonb_build_object('ok', TRUE, 'created', v_written > 0);
END;
$$;

-- ── 8. PIN karyawan tanpa akun ──────────────────────────────────────────────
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
  v_pin TEXT := NULLIF(btrim(COALESCE(p_pin, '')), '');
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

  IF v_pin IS NULL THEN
    v_pin := '123456';
  ELSE
    IF v_pin !~ '^[0-9]{6}$' THEN
      RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
    END IF;
    IF public.private_is_weak_pin(v_pin) THEN
      RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  INSERT INTO public.employees
    (name, pin_hash, pin_must_change, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(v_pin, extensions.gen_salt('bf', 10)),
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
  v_pin TEXT := NULLIF(btrim(p_pin), '');
  v_is_default BOOLEAN := v_pin IS NULL;
BEGIN
  PERFORM public.require_store_permission(v_store, 'staff.manage');

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  IF NOT v_is_default AND v_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;
  IF public.private_is_weak_pin(v_pin) THEN
    RAISE EXCEPTION 'PIN terlalu mudah ditebak. Hindari angka berurutan atau angka yang sama.'
      USING ERRCODE = '23514';
  END IF;

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(COALESCE(v_pin, '123456'), extensions.gen_salt('bf', 10)),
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
    jsonb_build_object('must_change', TRUE, 'is_default', v_is_default)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE, 'is_default', v_is_default);
END;
$$;

-- ── 9. Akun karyawan: PIN awal dari Edge ────────────────────────────────────
DROP FUNCTION IF EXISTS public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT
);

CREATE OR REPLACE FUNCTION public.create_employee_account(
  p_actor            UUID,
  p_store_id         UUID,
  p_name             TEXT,
  p_role             TEXT,
  p_employee_id      UUID,
  p_auth_user_id     UUID,
  p_initial_pin_hash TEXT,
  p_is_default       BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_name         TEXT := btrim(COALESCE(p_name, ''));
  v_role         TEXT := btrim(lower(COALESCE(p_role, '')));
  v_org          UUID;
  v_existing_uid UUID;
  v_actor_role   TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor, NULL, v_role);

  IF char_length(v_name) = 0 THEN
    RAISE EXCEPTION 'Nama karyawan tidak boleh kosong'
      USING ERRCODE = '23514';
  END IF;
  IF char_length(v_name) > 100 THEN
    RAISE EXCEPTION 'Nama karyawan maksimal 100 karakter'
      USING ERRCODE = '23514';
  END IF;

  IF v_role NOT IN ('manager', 'cashier', 'warehouse', 'staff') THEN
    RAISE EXCEPTION 'Peran tidak valid: %', COALESCE(v_role, '(kosong)')
      USING ERRCODE = '23514';
  END IF;

  SELECT e.user_id INTO v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF FOUND AND v_existing_uid = p_auth_user_id THEN
    RETURN jsonb_build_object(
      'employee_id', p_employee_id,
      'name', v_name,
      'role', v_role,
      'store_id', p_store_id,
      'must_change_pin', FALSE,
      'idempotent', TRUE
    );
  END IF;

  IF v_role = 'cashier' AND EXISTS (
    SELECT 1 FROM public.store_members sm
    WHERE sm.user_id = p_auth_user_id
      AND sm.role = 'cashier'
      AND sm.is_active
      AND sm.store_id <> p_store_id
  ) THEN
    RAISE EXCEPTION 'Kasir hanya boleh memiliki satu branch aktif'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  UPDATE public.profiles
  SET full_name = v_name,
      store_id  = p_store_id
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (p_store_id, p_auth_user_id, v_role, TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET role       = EXCLUDED.role,
        is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  INSERT INTO public.employees
    (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, FALSE, NULL)
  ON CONFLICT (id) DO UPDATE
    SET user_id         = p_auth_user_id,
        name            = v_name,
        pin_must_change = FALSE,
        pin_hash        = NULL;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_auth_user_id,
    p_initial_pin_hash,
    FALSE,
    COALESCE(p_is_default, FALSE)
  )
  ON CONFLICT (user_id) DO NOTHING;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, TRUE)
  ON CONFLICT (employee_id, store_id) DO UPDATE
    SET is_active = TRUE;

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    p_store_id, p_actor, 'employee.created', p_employee_id,
    jsonb_build_object(
      'name', v_name,
      'role', v_role,
      'actor_role', v_actor_role
    )
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'name', v_name,
    'role', v_role,
    'store_id', p_store_id,
    'must_change_pin', FALSE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN
) TO service_role;

DROP FUNCTION IF EXISTS public.link_employee_account(UUID, UUID, UUID, TEXT, UUID);

CREATE OR REPLACE FUNCTION public.link_employee_account(
  p_actor        UUID,
  p_employee_id  UUID,
  p_auth_user_id UUID,
  p_pin_hash     TEXT,
  p_store_id     UUID,
  p_is_default   BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_emp_name   TEXT;
  v_store_id   UUID;
  v_org        UUID;
  v_existing_uid UUID;
  v_actor_role TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, p_actor);

  SELECT e.name, e.store_id, e.organization_id, e.user_id
  INTO v_emp_name, v_store_id, v_org, v_existing_uid
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  IF NOT FOUND OR v_store_id IS DISTINCT FROM p_store_id THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_existing_uid IS NOT NULL THEN
    PERFORM public.private_employee_admin_guard(
      p_store_id, p_actor, COALESCE(
        public.private_store_role_of(p_store_id, v_existing_uid),
        (SELECT sm.role FROM public.store_members sm
         WHERE sm.store_id = p_store_id AND sm.user_id = v_existing_uid)
      )
    );
    RETURN jsonb_build_object('already_linked', TRUE, 'employee_id', p_employee_id);
  END IF;

  PERFORM public.private_consume_pin_proof(p_actor, 'reset_pin');

  UPDATE public.profiles
  SET full_name = v_emp_name
  WHERE id = p_auth_user_id;

  INSERT INTO public.store_members (store_id, user_id, role, is_active, invited_by)
  VALUES (v_store_id, p_auth_user_id, 'staff', TRUE, p_actor)
  ON CONFLICT (store_id, user_id) DO UPDATE
    SET is_active  = TRUE,
        invited_by = p_actor,
        updated_at = now();

  UPDATE public.employees
  SET user_id        = p_auth_user_id,
      pin_hash       = NULL,
      pin_must_change = FALSE
  WHERE id = p_employee_id;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change, is_default)
  VALUES (
    p_auth_user_id,
    p_pin_hash,
    FALSE,
    COALESCE(p_is_default, FALSE)
  )
  ON CONFLICT (user_id) DO UPDATE
    SET pin_hash    = EXCLUDED.pin_hash,
        must_change = FALSE,
        is_default  = EXCLUDED.is_default,
        updated_at  = now();

  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_id, detail)
  VALUES (
    v_store_id, p_actor, 'employee.linked', p_employee_id,
    jsonb_build_object('actor_role', v_actor_role, 'auth_user_id', p_auth_user_id)
  );

  RETURN jsonb_build_object(
    'employee_id', p_employee_id,
    'linked', TRUE,
    'must_change_pin', FALSE
  );
END;
$$;

REVOKE ALL ON FUNCTION public.link_employee_account(
  UUID, UUID, UUID, TEXT, UUID, BOOLEAN
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_employee_account(
  UUID, UUID, UUID, TEXT, UUID, BOOLEAN
) TO service_role;

-- ── 10. Daftar perangkat ────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_device_login_subject(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
  v_member BOOLEAN;
  v_email TEXT;
  v_must BOOLEAN;
  v_default BOOLEAN;
  v_has_pin BOOLEAN;
BEGIN
  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  JOIN public.stores s ON s.id = d.store_id
  WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active;

  IF v_store IS NULL THEN
    RETURN jsonb_build_object('eligible', FALSE);
  END IF;

  SELECT
    (
      EXISTS (
        SELECT 1 FROM public.store_members sm
        WHERE sm.store_id = v_store
          AND sm.user_id = p_user_id
          AND sm.is_active
      )
      OR EXISTS (
        SELECT 1 FROM public.stores s
        WHERE s.id = v_store AND s.owner_id = p_user_id
      )
    ) AND NOT EXISTS (
      SELECT 1 FROM public.employees e
      WHERE e.user_id = p_user_id AND NOT e.is_active
    ),
    (SELECT u.email FROM auth.users u WHERE u.id = p_user_id),
    COALESCE((SELECT up.must_change FROM public.user_pins up WHERE up.user_id = p_user_id), FALSE),
    COALESCE((SELECT up.is_default FROM public.user_pins up WHERE up.user_id = p_user_id), FALSE),
    EXISTS (SELECT 1 FROM public.user_pins up WHERE up.user_id = p_user_id)
  INTO v_member, v_email, v_must, v_default, v_has_pin;

  RETURN jsonb_build_object(
    'eligible', v_member AND v_has_pin AND COALESCE(v_email, '') <> '',
    'email', v_email,
    'must_change', COALESCE(v_must, FALSE),
    'pin_is_default', COALESCE(v_default, FALSE)
  );
END;
$$;

DROP FUNCTION IF EXISTS public.private_device_employees(UUID);

CREATE OR REPLACE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id, s.owner_id, s.show_owner_in_pos
    FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT s.owner_id AS user_id
    FROM public.stores s
    JOIN device d ON d.store_id = s.id
    WHERE d.show_owner_in_pos
    UNION
    SELECT sm.user_id
    FROM public.store_members sm
    JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
      AND (d.show_owner_in_pos OR sm.user_id <> d.owner_id)
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now()),
    COALESCE(up.is_default, FALSE)
  FROM subjects sub
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE NOT EXISTS (
    SELECT 1 FROM public.employees e2
    WHERE e2.user_id = sub.user_id AND NOT e2.is_active
  )
  ORDER BY 2;
$$;

REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;

-- ── 11. Grant RPC ───────────────────────────────────────────────────────────
GRANT EXECUTE ON FUNCTION public.ensure_owner_default_pin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_pin_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.change_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.recover_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reset_user_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;

COMMENT ON COLUMN public.user_pins.is_default IS
  'TRUE bila PIN masih bawaan 123456. Baris lama tetap FALSE (K2).';
COMMENT ON COLUMN public.pin_proofs.used_default_pin IS
  'PIN yang diverifikasi saat bukti dibuat adalah PIN bawaan.';
COMMENT ON COLUMN public.pin_proofs.store_id IS
  'Cabang aktif saat bukti dibuat; dipakai log pin.default_used.';
COMMENT ON COLUMN public.stores.show_owner_in_pos IS
  'Tampilkan Owner di daftar nama PIN perangkat (D1).';
