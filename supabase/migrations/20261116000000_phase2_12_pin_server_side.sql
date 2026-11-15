-- PK-06a: PIN per akun disimpan dan diverifikasi di server.
--
-- Forward-only dan replay-safe.
--  * PIN akun email: tabel `user_pins` (bcrypt), hanya RPC SECURITY DEFINER.
--  * PIN karyawan tanpa akun: kolom baru pada `employees`, tanpa grant klien.
--  * Hitungan gagal dan waktu kunci disimpan di Postgres, naik dalam statement
--    yang sama dengan pemeriksaan (tidak hilang karena exception).
--  * Semua verifikasi PIN mengembalikan jsonb; exception hanya otorisasi atau
--    validasi.
--  * Bukti PIN (`pin_proofs`): sekali pakai, 60 detik, tujuan terbatas.

-- ── 1. Kolom PIN server untuk karyawan tanpa akun ───────────────────────────
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_failed_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_locked_until TIMESTAMPTZ;
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_must_change BOOLEAN NOT NULL DEFAULT FALSE;

-- PIN lama (4-6 digit) tetap dapat diverifikasi, tetapi wajib diganti.
UPDATE public.employees
SET pin_must_change = TRUE
WHERE pin_hash IS NOT NULL AND pin_hash <> '';

-- Kontrak PK-03 dipertahankan: kolom baru tidak terbaca/ditulis klien.
REVOKE SELECT (pin_failed_count, pin_locked_until, pin_must_change)
  ON TABLE public.employees FROM anon, authenticated;
REVOKE UPDATE (pin_failed_count, pin_locked_until, pin_must_change)
  ON TABLE public.employees FROM anon, authenticated;

-- ── 2. Tabel PIN akun dan bukti PIN ─────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.user_pins (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  pin_hash TEXT NOT NULL,
  must_change BOOLEAN NOT NULL DEFAULT FALSE,
  failed_count INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.user_pins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.user_pins FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.pin_proofs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  purpose TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  consumed_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_pin_proofs_lookup
  ON public.pin_proofs (user_id, purpose, expires_at);

ALTER TABLE public.pin_proofs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.pin_proofs FROM PUBLIC, anon, authenticated;

-- ── 3. Pemeriksaan atomik ───────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.private_check_pin(
  p_kind TEXT,
  p_subject_id UUID,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_hash TEXT;
  v_failed INTEGER;
  v_locked TIMESTAMPTZ;
BEGIN
  IF p_subject_id IS NULL OR p_kind NOT IN ('account', 'employee') THEN
    RAISE EXCEPTION 'Subjek PIN tidak valid' USING ERRCODE = '23514';
  END IF;

  IF p_kind = 'account' THEN
    SELECT up.pin_hash, up.failed_count, up.locked_until
    INTO v_hash, v_failed, v_locked
    FROM public.user_pins up
    WHERE up.user_id = p_subject_id
    FOR UPDATE;
  ELSE
    SELECT e.pin_hash, e.pin_failed_count, e.pin_locked_until
    INTO v_hash, v_failed, v_locked
    FROM public.employees e
    WHERE e.id = p_subject_id
    FOR UPDATE;
  END IF;

  IF NOT FOUND OR v_hash IS NULL OR v_hash = '' THEN
    RETURN jsonb_build_object(
      'ok', FALSE,
      'reason', 'no_pin',
      'remaining_attempts', 0,
      'locked_until', NULL
    );
  END IF;

  -- Terkunci: tidak menaikkan hitungan, tidak membandingkan PIN.
  IF v_locked IS NOT NULL AND v_locked > now() THEN
    RETURN jsonb_build_object(
      'ok', FALSE,
      'reason', 'locked',
      'remaining_attempts', 0,
      'locked_until', v_locked
    );
  END IF;

  -- Kunci sudah lewat: hitungan mulai dari nol.
  IF v_locked IS NOT NULL THEN
    v_failed := 0;
    v_locked := NULL;
  END IF;

  v_failed := COALESCE(v_failed, 0);

  IF v_hash = extensions.crypt(COALESCE(p_pin, ''), v_hash) THEN
    IF p_kind = 'account' THEN
      UPDATE public.user_pins
      SET failed_count = 0, locked_until = NULL, updated_at = now()
      WHERE user_id = p_subject_id;
    ELSE
      UPDATE public.employees
      SET pin_failed_count = 0, pin_locked_until = NULL
      WHERE id = p_subject_id;
    END IF;
    RETURN jsonb_build_object(
      'ok', TRUE,
      'reason', NULL,
      'remaining_attempts', 5,
      'locked_until', NULL
    );
  END IF;

  v_failed := v_failed + 1;
  IF v_failed >= 5 THEN
    v_locked := now() + INTERVAL '15 minutes';
  END IF;

  IF p_kind = 'account' THEN
    UPDATE public.user_pins
    SET failed_count = v_failed, locked_until = v_locked, updated_at = now()
    WHERE user_id = p_subject_id;
  ELSE
    UPDATE public.employees
    SET pin_failed_count = v_failed, pin_locked_until = v_locked
    WHERE id = p_subject_id;
  END IF;

  RETURN jsonb_build_object(
    'ok', FALSE,
    'reason', 'wrong_pin',
    'remaining_attempts', GREATEST(5 - v_failed, 0),
    'locked_until', v_locked
  );
END;
$$;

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
  RETURNING p.id INTO v_id;

  IF v_id IS NULL THEN
    RAISE EXCEPTION 'Verifikasi PIN diperlukan' USING ERRCODE = '42501';
  END IF;

  RETURN v_id;
END;
$$;

-- ── 4. RPC PIN akun ─────────────────────────────────────────────────────────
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
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  SELECT up.pin_hash, up.must_change, up.locked_until
  INTO v_hash, v_must, v_locked
  FROM public.user_pins up
  WHERE up.user_id = v_user;

  RETURN jsonb_build_object(
    'has_pin', COALESCE(v_hash IS NOT NULL AND v_hash <> '', FALSE),
    'must_change', COALESCE(v_must, FALSE),
    'locked_until', v_locked
  );
END;
$$;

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
  IF EXISTS (
    SELECT 1 FROM public.user_pins up
    WHERE up.user_id = v_user AND up.pin_hash <> ''
  ) THEN
    RAISE EXCEPTION 'PIN sudah ada. Gunakan ganti PIN' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (v_user, extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)), FALSE)
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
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

  v_check := public.private_check_pin('account', v_user, p_old_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.user_pins
  SET pin_hash = extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now()
  WHERE user_id = v_user;

  RETURN jsonb_build_object(
    'ok', TRUE, 'reason', NULL, 'remaining_attempts', 5, 'locked_until', NULL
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
    INSERT INTO public.pin_proofs (user_id, purpose, expires_at)
    VALUES (v_user, p_purpose, now() + INTERVAL '60 seconds')
    RETURNING id INTO v_proof;
    v_result := v_result || jsonb_build_object('proof_id', v_proof);
  END IF;

  RETURN v_result;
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

  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (v_user, extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)), FALSE)
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = FALSE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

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
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Pengguna wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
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

  INSERT INTO public.user_pins (user_id, pin_hash, must_change)
  VALUES (
    p_user_id,
    extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10)),
    TRUE
  )
  ON CONFLICT (user_id) DO UPDATE
  SET pin_hash = EXCLUDED.pin_hash,
      must_change = TRUE,
      failed_count = 0,
      locked_until = NULL,
      updated_at = now();

  INSERT INTO public.store_activity_log
    (store_id, actor_id, action, target_type, target_id, detail)
  VALUES (
    v_store, v_actor, 'reset_user_pin', 'user', p_user_id,
    jsonb_build_object('must_change', TRUE)
  );

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE);
END;
$$;

-- ── 5. RPC PIN karyawan tanpa akun ──────────────────────────────────────────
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
  v_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'Cabang tidak memiliki organisasi' USING ERRCODE = '23514';
  END IF;
  IF NULLIF(btrim(COALESCE(p_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Nama karyawan wajib diisi' USING ERRCODE = '23514';
  END IF;
  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employees
    (name, pin_hash, pin_must_change, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(p_pin, extensions.gen_salt('bf', 10)),
    FALSE,
    TRUE,
    v_store,
    v_org
  )
  RETURNING id INTO v_id;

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

DROP FUNCTION IF EXISTS public.set_employee_pin(UUID, TEXT);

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
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'PIN harus 6 digit angka' USING ERRCODE = '23514';
  END IF;

  PERFORM public.private_consume_pin_proof(v_actor, 'reset_pin');

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf', 10)),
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

  RETURN jsonb_build_object('ok', TRUE, 'must_change', TRUE);
END;
$$;

-- Jalur lama tanpa PIN dan tanpa hitungan dihapus.
DROP FUNCTION IF EXISTS public.verify_employee_pin(UUID, TEXT);
DROP FUNCTION IF EXISTS public.employee_clock_in(UUID);
DROP FUNCTION IF EXISTS public.employee_clock_out(UUID);

CREATE OR REPLACE FUNCTION public.employee_clock_in(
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
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.is_active
      AND e.organization_id = v_org
      AND (
        public.employee_assigned_to_store(e.id, v_store)
        OR e.store_id = v_store
      )
  ) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing || jsonb_build_object('ok', TRUE);
  END IF;

  INSERT INTO public.attendance_records
    (employee_id, store_id, organization_id, clock_in, date, status)
  VALUES (p_employee_id, v_store, v_org, now(), v_today, 'Hadir')
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result || jsonb_build_object('ok', TRUE);
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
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
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_check JSONB;
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.is_active
      AND e.organization_id = v_org
      AND (
        public.employee_assigned_to_store(e.id, v_store)
        OR e.store_id = v_store
      )
  ) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan, nonaktif, atau bukan cabang ini'
      USING ERRCODE = 'P0002';
  END IF;

  v_check := public.private_check_pin('employee', p_employee_id, p_pin);
  IF NOT (v_check->>'ok')::BOOLEAN THEN
    RETURN v_check;
  END IF;

  UPDATE public.attendance_records ar
  SET clock_out = now()
  WHERE ar.employee_id = p_employee_id
    AND ar.store_id = v_store
    AND ar.clock_out IS NULL
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Belum absen masuk, bukan cabang ini, atau sudah clock out'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'date', ar.date,
    'status', ar.status,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  RETURN v_result || jsonb_build_object('ok', TRUE);
END;
$$;

-- ── 6. Grant ────────────────────────────────────────────────────────────────
REVOKE ALL ON FUNCTION public.private_check_pin(TEXT, UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_consume_pin_proof(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_my_pin_status()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_my_pin(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.change_my_pin(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.verify_my_pin(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.recover_my_pin(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.reset_user_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_in(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.get_my_pin_status() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.change_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_my_pin(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.recover_my_pin(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reset_user_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID, TEXT) TO authenticated;
