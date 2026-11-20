-- PK-06c: perangkat terdaftar, masuk nama + PIN, kunci otomatis.
--
-- Forward-only dan replay-safe.
--  * `registered_devices` menyimpan hash SHA-256 token; nol grant klien.
--  * `registered_device_sessions` menautkan sesi Auth tercatat ke perangkat.
--  * `security_rate_limits` menghitung batas laju tanpa pg_cron (bersih
--    oportunistik pada setiap tulis).
--  * Pendaftaran dan pencabutan perangkat hanya Pemilik dengan klaim `amr`
--    password <= 5 menit.

-- ── 1. Tabel ────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.registered_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  store_id UUID NOT NULL REFERENCES public.stores(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 60),
  token_hash TEXT NOT NULL UNIQUE CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  created_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_used_at TIMESTAMPTZ,
  blocked_until TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ,
  revoked_by UUID REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_registered_devices_active_name
  ON public.registered_devices (store_id, lower(btrim(name)))
  WHERE revoked_at IS NULL;

ALTER TABLE public.registered_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.registered_devices FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.registered_device_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id UUID NOT NULL REFERENCES public.registered_devices(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  session_id UUID NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_registered_device_sessions_lookup
  ON public.registered_device_sessions (device_id, revoked_at);

ALTER TABLE public.registered_device_sessions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.registered_device_sessions
  FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.security_rate_limits (
  kind TEXT NOT NULL CHECK (kind IN ('store', 'ip', 'device', 'device_fail', 'admin')),
  key TEXT NOT NULL,
  window_seconds INTEGER NOT NULL DEFAULT 300 CHECK (window_seconds > 0),
  window_start TIMESTAMPTZ NOT NULL,
  count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (kind, key, window_seconds, window_start)
);

ALTER TABLE public.security_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.security_rate_limits FROM PUBLIC, anon, authenticated;

-- ── 2. Batas laju dan klaim ─────────────────────────────────────────────────
-- Satu jendela tetap; kenaikan atomik lewat ON CONFLICT.
CREATE OR REPLACE FUNCTION public.private_rate_limit_hit(
  p_kind TEXT,
  p_key TEXT,
  p_window_seconds INTEGER,
  p_limit INTEGER
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_start TIMESTAMPTZ;
  v_count INTEGER;
BEGIN
  IF p_kind IS NULL OR p_key IS NULL OR p_key = ''
     OR p_window_seconds IS NULL OR p_window_seconds <= 0 OR p_limit IS NULL THEN
    RAISE EXCEPTION 'Parameter batas laju tidak valid' USING ERRCODE = '23514';
  END IF;

  v_start := to_timestamp(
    floor(extract(epoch FROM now()) / p_window_seconds) * p_window_seconds
  );

  INSERT INTO public.security_rate_limits (kind, key, window_seconds, window_start, count)
  VALUES (p_kind, p_key, p_window_seconds, v_start, 1)
  ON CONFLICT (kind, key, window_seconds, window_start)
  DO UPDATE SET count = public.security_rate_limits.count + 1
  RETURNING count INTO v_count;

  -- Bersih oportunistik: jendela lama untuk kunci yang sama tidak berguna.
  DELETE FROM public.security_rate_limits
  WHERE kind = p_kind
    AND key = p_key
    AND window_start < now() - INTERVAL '2 hours';

  RETURN jsonb_build_object(
    'allowed', v_count <= p_limit,
    'count', v_count,
    'retry_after', GREATEST(
      1,
      CEIL(extract(epoch FROM v_start + make_interval(secs => p_window_seconds) - now()))::INTEGER
    )
  );
END;
$$;

-- Klaim `amr` password: umur <= p_max_seconds, toleransi skew -5 detik.
CREATE OR REPLACE FUNCTION public.private_assert_password_amr(
  p_max_seconds INTEGER DEFAULT 300
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_claims JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;

  IF v_claims IS NULL OR NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
    WHERE amr->>'method' = 'password'
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        >= extract(epoch FROM now()) - p_max_seconds - 5
      AND COALESCE((amr->>'timestamp')::DOUBLE PRECISION, 0)
        <= extract(epoch FROM now()) + 5
  ) THEN
    RAISE EXCEPTION 'Masuk ulang dengan kata sandi' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.private_assert_session_active()
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_claims JSONB;
  v_session UUID;
  v_revoked_at TIMESTAMPTZ;
BEGIN
  v_claims := NULLIF(current_setting('request.jwt.claims', TRUE), '')::JSONB;
  IF v_claims IS NULL OR auth.uid() IS NULL THEN
    RETURN;
  END IF;

  v_session := NULLIF(v_claims->>'session_id', '')::UUID;
  SELECT rds.revoked_at INTO v_revoked_at
  FROM public.registered_device_sessions rds
  WHERE rds.session_id = v_session;
  IF FOUND THEN
    IF v_revoked_at IS NOT NULL THEN
      RAISE EXCEPTION 'Sesi perangkat sudah dicabut' USING ERRCODE = '42501';
    END IF;
    RETURN;
  END IF;

  IF lower(v_claims->>'email') LIKE '%@etoong.internal'
     AND NOT EXISTS (
       SELECT 1
       FROM jsonb_array_elements(COALESCE(v_claims->'amr', '[]'::JSONB)) amr
       WHERE amr->>'method' = 'password'
     ) THEN
    RAISE EXCEPTION 'Sesi perangkat tidak aktif' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.guard_session_active()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  PERFORM public.private_assert_session_active();
  RETURN NEW;
END;
$$;

-- Penegakan untuk RPC bernilai tinggi yang menulis tabel ini. RPC baru di
-- bawah memanggil helper secara langsung.
DO $$
DECLARE
  v_table TEXT;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'transactions', 'cash_shifts', 'daily_expenses', 'stock_movements',
    'store_members', 'employees', 'stores', 'user_pins'
  ] LOOP
    EXECUTE format(
      'DROP TRIGGER IF EXISTS guard_session_active ON public.%I', v_table
    );
    EXECUTE format(
      'CREATE TRIGGER guard_session_active
         BEFORE INSERT OR UPDATE ON public.%I
         FOR EACH ROW EXECUTE FUNCTION public.guard_session_active()',
      v_table
    );
  END LOOP;
END;
$$;

-- ── 3. Kunci otomatis ───────────────────────────────────────────────────────
ALTER TABLE public.stores
  ADD COLUMN IF NOT EXISTS auto_lock_minutes SMALLINT NOT NULL DEFAULT 5;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'stores_auto_lock_minutes_check'
      AND conrelid = 'public.stores'::regclass
  ) THEN
    ALTER TABLE public.stores
      ADD CONSTRAINT stores_auto_lock_minutes_check
      CHECK (auto_lock_minutes IN (0, 1, 2, 5, 10, 15));
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.log_store_auto_lock_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.auto_lock_minutes IS DISTINCT FROM OLD.auto_lock_minutes THEN
    INSERT INTO public.store_activity_log (
      store_id, actor_id, action, target_type, target_id, detail
    ) VALUES (
      NEW.id, auth.uid(), 'store.settings_updated', 'store', NEW.id,
      jsonb_build_object(
        'changed', jsonb_build_array('auto_lock_minutes'),
        'old', jsonb_build_object('auto_lock_minutes', OLD.auto_lock_minutes),
        'new', jsonb_build_object('auto_lock_minutes', NEW.auto_lock_minutes)
      )
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS log_store_auto_lock_change ON public.stores;
CREATE TRIGGER log_store_auto_lock_change
  AFTER UPDATE ON public.stores
  FOR EACH ROW EXECUTE FUNCTION public.log_store_auto_lock_change();

-- ── 4. RPC perangkat (authenticated, Pemilik) ───────────────────────────────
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

  PERFORM public.private_assert_password_amr(300);

  IF p_name IS NULL OR char_length(btrim(p_name)) NOT BETWEEN 1 AND 60 THEN
    RAISE EXCEPTION 'Nama perangkat wajib 1-60 karakter' USING ERRCODE = '23514';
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

  INSERT INTO public.registered_devices (
    store_id, name, token_hash, created_by
  ) VALUES (
    v_store, btrim(p_name), p_token_hash, auth.uid()
  )
  RETURNING id INTO v_id;

  RETURN jsonb_build_object('device_id', v_id, 'name', btrim(p_name));
END;
$$;

CREATE OR REPLACE FUNCTION public.list_devices()
RETURNS TABLE (
  id UUID,
  name TEXT,
  created_at TIMESTAMPTZ,
  last_used_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh melihat perangkat'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT d.id, d.name, d.created_at, d.last_used_at
  FROM public.registered_devices d
  WHERE d.store_id = v_store
    AND d.revoked_at IS NULL
  ORDER BY d.name;
END;
$$;

-- Mencabut sesi aktif perangkat. Kegagalan hapus `auth.sessions` (hak ditolak)
-- tidak membatalkan pencabutan lokal; pemanggil melaporkannya.
CREATE OR REPLACE FUNCTION public.private_revoke_device_sessions(
  p_device_id UUID,
  p_keep_session UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted BOOLEAN := TRUE;
  v_session UUID;
BEGIN
  FOR v_session IN
    SELECT rds.session_id
    FROM public.registered_device_sessions rds
    WHERE rds.device_id = p_device_id
      AND rds.revoked_at IS NULL
      AND rds.session_id IS DISTINCT FROM p_keep_session
  LOOP
    BEGIN
      DELETE FROM auth.sessions s WHERE s.id = v_session;
    EXCEPTION WHEN OTHERS THEN
      v_deleted := FALSE;
    END;
  END LOOP;

  UPDATE public.registered_device_sessions
  SET revoked_at = now()
  WHERE device_id = p_device_id
    AND revoked_at IS NULL
    AND session_id IS DISTINCT FROM p_keep_session;

  RETURN v_deleted;
END;
$$;

CREATE OR REPLACE FUNCTION public.revoke_device(p_device_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_deleted BOOLEAN;
  v_limit JSONB;
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mencabut perangkat'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_assert_password_amr(300);

  v_limit := public.private_rate_limit_hit('admin', v_store::TEXT, 3600, 10);
  IF NOT (v_limit->>'allowed')::BOOLEAN THEN
    RAISE EXCEPTION 'Terlalu banyak aksi perangkat'
      USING ERRCODE = '53400', DETAIL = (v_limit->>'retry_after');
  END IF;

  UPDATE public.registered_devices
  SET revoked_at = now(), revoked_by = auth.uid()
  WHERE id = p_device_id AND store_id = v_store AND revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  v_deleted := public.private_revoke_device_sessions(p_device_id);

  RETURN jsonb_build_object('ok', TRUE, 'sessions_deleted', v_deleted);
END;
$$;

-- Membuka blokir perangkat tanpa menunggu 15 menit.
CREATE OR REPLACE FUNCTION public.unlock_device(p_device_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  PERFORM public.private_assert_session_active();

  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh membuka blokir perangkat'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_assert_password_amr(300);

  UPDATE public.registered_devices
  SET blocked_until = NULL
  WHERE id = p_device_id AND store_id = v_store AND revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  DELETE FROM public.security_rate_limits
  WHERE kind IN ('device', 'device_fail')
    AND (key = p_device_id::TEXT OR key LIKE p_device_id::TEXT || ':%');

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

-- Edge Function memanggil setelah verifyOtp; sesi dicatat dan sesi lama perangkat
-- dicabut dalam transaksi yang sama. Penghapusan `auth.sessions` yang ditolak tidak
-- membatalkan login: catatan sesi lama tetap dicabut dan `sessions_deleted` dilaporkan.
-- Hanya service_role yang boleh mengeksekusi.
CREATE OR REPLACE FUNCTION public.private_device_bind_session(
  p_device_id UUID,
  p_user_id UUID,
  p_session_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted BOOLEAN;
BEGIN
  IF p_device_id IS NULL OR p_user_id IS NULL OR p_session_id IS NULL THEN
    RAISE EXCEPTION 'Parameter sesi tidak valid' USING ERRCODE = '23514';
  END IF;

  -- Serialize login with other logins and with revoke_device on this row.
  PERFORM 1 FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF NOT (public.private_device_login_subject(p_device_id, p_user_id)->>'eligible')::BOOLEAN THEN
    RAISE EXCEPTION 'Akun tidak dapat masuk di perangkat ini' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.registered_device_sessions (device_id, user_id, session_id)
  VALUES (p_device_id, p_user_id, p_session_id)
  ON CONFLICT (session_id) DO NOTHING;

  IF NOT EXISTS (
    SELECT 1 FROM public.registered_device_sessions rds
    WHERE rds.session_id = p_session_id
      AND rds.device_id = p_device_id
      AND rds.user_id = p_user_id
      AND rds.revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Sesi perangkat tidak valid' USING ERRCODE = '42501';
  END IF;

  v_deleted := public.private_revoke_device_sessions(p_device_id, p_session_id);

  UPDATE public.registered_devices
  SET last_used_at = now()
  WHERE id = p_device_id;

  RETURN jsonb_build_object('ok', TRUE, 'sessions_deleted', v_deleted);
END;
$$;

-- ── 5. RPC khusus service_role (Edge Function) ──────────────────────────────
CREATE OR REPLACE FUNCTION public.private_device_lookup(p_token_hash TEXT)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT jsonb_build_object(
    'id', d.id,
    'store_id', d.store_id,
    'token_hash', d.token_hash,
    'revoked', d.revoked_at IS NOT NULL
  )
  FROM public.registered_devices d
  WHERE d.token_hash = p_token_hash;
$$;

-- Kelayakan masuk + email untuk generateLink; dipindah toko bila multi-cabang.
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
    EXISTS (SELECT 1 FROM public.user_pins up WHERE up.user_id = p_user_id)
  INTO v_member, v_email, v_must, v_has_pin;

  RETURN jsonb_build_object(
    'eligible', v_member AND v_has_pin AND COALESCE(v_email, '') <> '',
    'email', v_email,
    'must_change', COALESCE(v_must, FALSE)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.private_device_align_store(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
BEGIN
  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL;

  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  IF NOT (public.private_device_login_subject(p_device_id, p_user_id)->>'eligible')::BOOLEAN THEN
    RAISE EXCEPTION 'Akun tidak dapat masuk di perangkat ini' USING ERRCODE = '42501';
  END IF;

  UPDATE public.profiles p
  SET store_id = v_store
  WHERE p.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Profil tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;

  RETURN jsonb_build_object('store_id', v_store);
END;
$$;

-- Daftar nama untuk layar masuk; tanpa email dan tanpa peran.
CREATE OR REPLACE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT s.owner_id AS user_id
    FROM public.stores s JOIN device d ON d.store_id = s.id
    UNION
    SELECT sm.user_id
    FROM public.store_members sm JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now())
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

CREATE OR REPLACE FUNCTION public.private_device_dummy_pin(p_pin TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, extensions
AS $$
BEGIN
  PERFORM extensions.crypt(p_pin, extensions.gen_salt('bf', 10));
END;
$$;

CREATE OR REPLACE FUNCTION public.private_device_failure(
  p_device_id UUID,
  p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_bucket TIMESTAMPTZ;
  v_failures INTEGER;
  v_accounts INTEGER;
  v_blocked_until TIMESTAMPTZ;
BEGIN
  SELECT d.blocked_until INTO v_blocked_until
  FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL
  FOR UPDATE;

  IF NOT FOUND OR v_blocked_until > now() THEN
    RETURN public.private_device_blocked(p_device_id);
  END IF;

  v_bucket := to_timestamp(floor(extract(epoch FROM now()) / 900) * 900);

  INSERT INTO public.security_rate_limits (kind, key, window_seconds, window_start, count)
  VALUES (
    'device_fail',
    p_device_id::TEXT || ':' || p_user_id::TEXT,
    900,
    v_bucket,
    1
  )
  ON CONFLICT (kind, key, window_seconds, window_start)
  DO UPDATE SET count = public.security_rate_limits.count + 1;

  DELETE FROM public.security_rate_limits
  WHERE kind = 'device_fail'
    AND window_start < now() - INTERVAL '1 hour';

  SELECT COALESCE(SUM(count), 0), COUNT(DISTINCT key)
  INTO v_failures, v_accounts
  FROM public.security_rate_limits
  WHERE kind = 'device_fail'
    AND key LIKE p_device_id::TEXT || ':%'
    AND window_start = v_bucket;

  IF v_failures >= 15 OR v_accounts >= 10 THEN
    UPDATE public.registered_devices
    SET blocked_until = now() + INTERVAL '15 minutes'
    WHERE id = p_device_id;
    RETURN jsonb_build_object('blocked', TRUE, 'retry_after', 900);
  END IF;
  RETURN jsonb_build_object(
    'blocked', FALSE, 'retry_after', 0
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.private_device_blocked(p_device_id UUID)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT jsonb_build_object(
    'blocked', COALESCE(d.blocked_until > now(), FALSE),
    'retry_after', GREATEST(0, CEIL(extract(epoch FROM d.blocked_until - now()))::INTEGER)
  )
  FROM public.registered_devices d WHERE d.id = p_device_id;
$$;

-- Membersihkan hitungan keamanan; dijalankan manual, tanpa pg_cron.
CREATE OR REPLACE FUNCTION public.cleanup_security_records()
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH a AS (
    DELETE FROM public.pin_proofs
    WHERE expires_at < now() - INTERVAL '1 hour'
       OR consumed_at < now() - INTERVAL '1 hour'
  ), b AS (
    DELETE FROM public.security_rate_limits
    WHERE window_start < now() - INTERVAL '1 hour'
  ), c AS (
    DELETE FROM public.registered_device_sessions
    WHERE revoked_at < now() - INTERVAL '30 days'
  )
  SELECT jsonb_build_object('ok', TRUE);
$$;

-- ── 6. Grant ────────────────────────────────────────────────────────────────
REVOKE ALL ON FUNCTION public.private_rate_limit_hit(TEXT, TEXT, INTEGER, INTEGER)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_assert_password_amr(INTEGER)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_assert_session_active()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_session_active()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.log_store_auto_lock_change()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.private_device_lookup(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_login_subject(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_align_store(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_dummy_pin(TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_failure(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.private_device_blocked(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cleanup_security_records()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.register_device(TEXT, TEXT)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_devices() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.revoke_device(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unlock_device(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.private_revoke_device_sessions(UUID, UUID)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.private_device_bind_session(UUID, UUID, UUID)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.register_device(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_devices() TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_device(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unlock_device(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_bind_session(UUID, UUID, UUID)
  TO service_role;

GRANT EXECUTE ON FUNCTION public.private_rate_limit_hit(TEXT, TEXT, INTEGER, INTEGER)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_check_pin(TEXT, UUID, TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_lookup(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_login_subject(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_align_store(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_dummy_pin(TEXT) TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_failure(UUID, UUID)
  TO service_role;
GRANT EXECUTE ON FUNCTION public.private_device_blocked(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.cleanup_security_records() TO service_role;
