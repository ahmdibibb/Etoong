-- ============================================================================
-- PHASE 2.32 — PEMILIK TIDAK DI PERANGKAT OUTLET & RINGKASAN USAHA (K44–K46)
--
-- 1. private_device_employees(p_device_id): keluarkan akun berperan 'owner'
--    pada cabang perangkat (stores.owner_id, organization_members owner/admin,
--    store_members role owner) tanpa mengubah signature/kolom keluaran.
-- 2. private_device_login_subject(p_device_id, p_user_id): tolak 'owner' di
--    cabang perangkat dengan eligible = FALSE (respons seragam device-login
--    dan private_device_align_store).
-- 3. Cabut sesi perangkat aktif milik 'owner' pada cabang perangkatnya lewat
--    private_revoke_user_device_sessions agar auth.sessions ikut berakhir.
--    Idempoten: pengulangan hanya memproses baris revoked_at IS NULL (= 0).
-- 4. RPC public.get_business_overview(p_days INTEGER DEFAULT 7) untuk layar
--    Ringkasan Usaha lintas outlet berizin reports.view.
-- ============================================================================

-- ── 1. Roster perangkat tanpa Pemilik (versi sebelumnya: phase2_25:586) ──────
DROP FUNCTION IF EXISTS public.private_device_employees(UUID);

CREATE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN,
  can_supervise BOOLEAN,
  locked_until TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  WITH device AS (
    SELECT d.store_id
    FROM public.registered_devices d
    JOIN public.stores s ON s.id = d.store_id
    WHERE d.id = p_device_id AND d.revoked_at IS NULL AND s.is_active
  ),
  subjects AS (
    SELECT sm.user_id
    FROM public.store_members sm
    JOIN device d ON d.store_id = sm.store_id
    WHERE sm.is_active
  )
  SELECT
    p.id,
    COALESCE(e.name, p.full_name),
    (up.locked_until IS NOT NULL AND up.locked_until > now()),
    COALESCE(up.is_default, FALSE),
    EXISTS (
      SELECT 1 FROM public.store_role_permissions srp
      WHERE srp.role = r.role AND srp.permission = 'shift.manage'
    ),
    CASE WHEN up.locked_until > now() THEN up.locked_until END
  FROM subjects sub
  CROSS JOIN device d
  CROSS JOIN LATERAL (
    SELECT public.private_store_role_of(d.store_id, sub.user_id) AS role
  ) r
  JOIN public.profiles p ON p.id = sub.user_id
  JOIN public.user_pins up ON up.user_id = sub.user_id
  LEFT JOIN public.employees e ON e.user_id = sub.user_id AND e.is_active
  WHERE r.role IS NOT NULL
    AND r.role <> 'owner'
    AND NOT EXISTS (
      SELECT 1 FROM public.employees e2
      WHERE e2.user_id = sub.user_id AND NOT e2.is_active
    )
  ORDER BY 2;
$$;

REVOKE ALL ON FUNCTION public.private_device_employees(UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;

-- ── 2. Subjek login perangkat menolak Pemilik (versi sebelumnya: phase2_20:897)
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
  v_role TEXT;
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

  v_role := public.private_store_role_of(v_store, p_user_id);
  IF v_role IS NULL OR v_role = 'owner' THEN
    RETURN jsonb_build_object('eligible', FALSE);
  END IF;

  SELECT
    NOT EXISTS (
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

REVOKE ALL ON FUNCTION public.private_device_login_subject(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.private_device_login_subject(UUID, UUID)
  TO service_role;

-- ── 3. Cabut sesi perangkat Pemilik yang masih aktif (idempoten) ─────────────
-- Jumlah baris terdampak = COUNT(registered_device_sessions rds) dengan
-- rds.revoked_at IS NULL dan private_store_role_of(d.store_id, rds.user_id) = 'owner'.
-- Helper private_revoke_user_device_sessions menghapus auth.sessions terkait lalu
-- mengisi rds.revoked_at = now(), sehingga eksekusi ulang memproses 0 baris.
DO $$
DECLARE
  v_row RECORD;
BEGIN
  FOR v_row IN
    SELECT rds.user_id, array_agg(DISTINCT d.store_id) AS store_ids
    FROM public.registered_device_sessions rds
    JOIN public.registered_devices d ON d.id = rds.device_id
    WHERE rds.revoked_at IS NULL
      AND public.private_store_role_of(d.store_id, rds.user_id) = 'owner'
    GROUP BY rds.user_id
  LOOP
    PERFORM public.private_revoke_user_device_sessions(
      v_row.user_id,
      v_row.store_ids,
      NULL
    );
  END LOOP;
END;
$$;

-- ── 4. Ringkasan Usaha lintas outlet (K45) ────────────────────────────────────
CREATE OR REPLACE FUNCTION public.get_business_overview(
  p_days INTEGER DEFAULT 7
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_user UUID := auth.uid();
  v_org UUID;
  v_now TIMESTAMPTZ := now();
  v_today DATE := (v_now AT TIME ZONE 'Asia/Jakarta')::DATE;
  v_days INTEGER := GREATEST(1, LEAST(COALESCE(p_days, 7), 31));
  v_from DATE := v_today - (v_days - 1);
  v_totals JSONB;
  v_stores JSONB;
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  v_org := public.current_organization_id();

  WITH scoped_stores AS (
    SELECT s.id, s.name
    FROM public.stores s
    WHERE v_org IS NOT NULL
      AND s.organization_id = v_org
      AND s.is_active
      AND public.can_access_store(s.id, v_user)
      AND public.has_store_permission(s.id, 'reports.view')
  ),
  days_series AS (
    SELECT d.day::DATE AS day
    FROM generate_series(v_from, v_today, INTERVAL '1 day') AS d(day)
  ),
  sales_by_day AS (
    SELECT
      t.store_id,
      (timezone('Asia/Jakarta', t.created_at))::DATE AS day,
      SUM(GREATEST(
        0,
        COALESCE(t.subtotal, t.total_amount, 0) - COALESCE(t.discount_amount, 0)
      ))::BIGINT AS income,
      COUNT(*)::INTEGER AS cnt
    FROM public.transactions t
    JOIN scoped_stores ss ON ss.id = t.store_id
    WHERE (timezone('Asia/Jakarta', t.created_at))::DATE BETWEEN v_from AND v_today
    GROUP BY t.store_id, 2
  ),
  voids_by_day AS (
    SELECT
      t.store_id,
      (timezone('Asia/Jakarta', t.voided_at))::DATE AS day,
      SUM(GREATEST(
        0,
        COALESCE(t.subtotal, t.total_amount, 0) - COALESCE(t.discount_amount, 0)
      ))::BIGINT AS income,
      SUM(t.total_amount)::BIGINT AS gross,
      COUNT(*)::INTEGER AS cnt
    FROM public.transactions t
    JOIN scoped_stores ss ON ss.id = t.store_id
    WHERE t.status = 'voided'
      AND t.voided_at IS NOT NULL
      AND (timezone('Asia/Jakarta', t.voided_at))::DATE BETWEEN v_from AND v_today
    GROUP BY t.store_id, 2
  ),
  store_daily AS (
    SELECT
      ss.id AS store_id,
      ds.day,
      (COALESCE(s.income, 0) - COALESCE(v.income, 0))::BIGINT AS net_sales,
      COALESCE(s.cnt, 0)::INTEGER AS tx_count,
      COALESCE(v.cnt, 0)::INTEGER AS void_count,
      COALESCE(v.gross, 0)::BIGINT AS void_amount
    FROM scoped_stores ss
    CROSS JOIN days_series ds
    LEFT JOIN sales_by_day s ON s.store_id = ss.id AND s.day = ds.day
    LEFT JOIN voids_by_day v ON v.store_id = ss.id AND v.day = ds.day
  ),
  open_shifts AS (
    SELECT
      cs.store_id,
      COUNT(*)::INTEGER AS open_count,
      COUNT(*) FILTER (
        WHERE (cs.opened_at AT TIME ZONE 'Asia/Jakarta')::DATE < v_today
      )::INTEGER AS stale_count
    FROM public.cash_shifts cs
    JOIN scoped_stores ss ON ss.id = cs.store_id
    WHERE cs.status = 'open'
    GROUP BY cs.store_id
  ),
  low_stock AS (
    SELECT
      p.store_id,
      COUNT(*)::INTEGER AS low_count
    FROM public.products p
    JOIN scoped_stores ss ON ss.id = p.store_id
    WHERE p.is_active
      AND p.track_stock
      AND NOT COALESCE(p.is_service, FALSE)
      AND p.current_stock <= p.min_stock
    GROUP BY p.store_id
  ),
  store_rows AS (
    SELECT
      ss.id AS store_id,
      ss.name,
      COALESCE(MAX(CASE WHEN sd.day = v_today THEN sd.net_sales END), 0)::BIGINT AS net_sales_today,
      COALESCE(MAX(CASE WHEN sd.day = v_today THEN sd.tx_count END), 0)::INTEGER AS transaction_count_today,
      COALESCE(MAX(CASE WHEN sd.day = v_today THEN sd.void_count END), 0)::INTEGER AS voided_count_today,
      COALESCE(MAX(CASE WHEN sd.day = v_today THEN sd.void_amount END), 0)::BIGINT AS voided_amount_today,
      COALESCE(SUM(sd.net_sales), 0)::BIGINT AS net_sales_range,
      jsonb_agg(
        jsonb_build_object(
          'date', sd.day,
          'net_sales', sd.net_sales
        )
        ORDER BY sd.day ASC
      ) AS daily,
      COALESCE(os.open_count, 0)::INTEGER AS open_shift_count,
      COALESCE(os.stale_count, 0)::INTEGER AS stale_open_shift_count,
      COALESCE(ls.low_count, 0)::INTEGER AS low_stock_count
    FROM scoped_stores ss
    JOIN store_daily sd ON sd.store_id = ss.id
    LEFT JOIN open_shifts os ON os.store_id = ss.id
    LEFT JOIN low_stock ls ON ls.store_id = ss.id
    GROUP BY ss.id, ss.name, os.open_count, os.stale_count, ls.low_count
  )
  SELECT
    jsonb_build_object(
      'net_sales_today', COALESCE(SUM(sr.net_sales_today), 0)::BIGINT,
      'transaction_count_today', COALESCE(SUM(sr.transaction_count_today), 0)::INTEGER,
      'voided_count_today', COALESCE(SUM(sr.voided_count_today), 0)::INTEGER,
      'voided_amount_today', COALESCE(SUM(sr.voided_amount_today), 0)::BIGINT,
      'net_sales_range', COALESCE(SUM(sr.net_sales_range), 0)::BIGINT,
      'open_shift_count', COALESCE(SUM(sr.open_shift_count), 0)::INTEGER,
      'stale_open_shift_count', COALESCE(SUM(sr.stale_open_shift_count), 0)::INTEGER,
      'low_stock_count', COALESCE(SUM(sr.low_stock_count), 0)::INTEGER
    ),
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'store_id', sr.store_id,
          'name', sr.name,
          'net_sales_today', sr.net_sales_today,
          'transaction_count_today', sr.transaction_count_today,
          'voided_count_today', sr.voided_count_today,
          'voided_amount_today', sr.voided_amount_today,
          'net_sales_range', sr.net_sales_range,
          'daily', sr.daily,
          'open_shift_count', sr.open_shift_count,
          'stale_open_shift_count', sr.stale_open_shift_count,
          'low_stock_count', sr.low_stock_count
        )
        ORDER BY sr.name, sr.store_id
      ),
      '[]'::JSONB
    )
  INTO v_totals, v_stores
  FROM store_rows sr;

  RETURN jsonb_build_object(
    'generated_at', v_now,
    'days', v_days,
    'totals', v_totals,
    'stores', v_stores
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_business_overview(INTEGER)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_business_overview(INTEGER)
  TO authenticated;

-- 5. Pengelolaan perangkat memakai cabang perangkat, bukan cabang aktif akun.
DROP FUNCTION IF EXISTS public.list_devices();
CREATE OR REPLACE FUNCTION public.list_devices(p_store_id UUID DEFAULT NULL)
RETURNS TABLE (
  id UUID,
  name TEXT,
  created_at TIMESTAMPTZ,
  last_used_at TIMESTAMPTZ,
  store_id UUID,
  store_name TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_org UUID := public.current_organization_id();
  v_user UUID := auth.uid();
BEGIN
  PERFORM public.private_assert_session_active();

  IF NOT EXISTS (
    SELECT 1
    FROM public.stores s
    WHERE s.organization_id = v_org
      AND s.is_active
      AND (p_store_id IS NULL OR s.id = p_store_id)
      AND public.private_store_role_of(s.id, v_user) = 'owner'
  ) THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh melihat perangkat'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT d.id, d.name, d.created_at, d.last_used_at, s.id, s.name
  FROM public.registered_devices d
  JOIN public.stores s ON s.id = d.store_id
  WHERE s.organization_id = v_org
    AND s.is_active
    AND (p_store_id IS NULL OR s.id = p_store_id)
    AND public.private_store_role_of(s.id, v_user) = 'owner'
    AND d.revoked_at IS NULL
  ORDER BY s.name, d.name, d.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.revoke_device(p_device_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
  v_deleted BOOLEAN;
  v_limit JSONB;
BEGIN
  PERFORM public.private_assert_session_active();

  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL;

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
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mencabut perangkat'
      USING ERRCODE = '42501';
  END IF;

  v_deleted := public.private_revoke_device_sessions(p_device_id);

  RETURN jsonb_build_object('ok', TRUE, 'sessions_deleted', v_deleted);
END;
$$;

CREATE OR REPLACE FUNCTION public.unlock_device(p_device_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID;
BEGIN
  PERFORM public.private_assert_session_active();

  SELECT d.store_id INTO v_store
  FROM public.registered_devices d
  WHERE d.id = p_device_id AND d.revoked_at IS NULL;

  IF v_store IS NULL
     OR public.private_store_role_of(v_store, auth.uid()) IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mencabut perangkat'
      USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_assert_password_amr(300);

  UPDATE public.registered_devices
  SET blocked_until = NULL
  WHERE id = p_device_id AND store_id = v_store AND revoked_at IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Hanya Pemilik yang boleh mencabut perangkat'
      USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.security_rate_limits
  WHERE kind IN ('device', 'device_fail')
    AND (key = p_device_id::TEXT OR key LIKE p_device_id::TEXT || ':%');

  RETURN jsonb_build_object('ok', TRUE);
END;
$$;

REVOKE ALL ON FUNCTION public.list_devices(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.revoke_device(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.unlock_device(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_devices(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_device(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unlock_device(UUID) TO authenticated;
