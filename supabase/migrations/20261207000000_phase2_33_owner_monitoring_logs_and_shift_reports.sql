CREATE FUNCTION public.private_log_device_login()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.store_activity_log
    (store_id, actor_id, action, target_type, target_id, detail)
  SELECT d.store_id, NEW.user_id, 'employee.device_login', 'device', NEW.device_id,
         jsonb_build_object('device_name', d.name)
  FROM public.registered_devices d WHERE d.id = NEW.device_id;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Gagal mencatat employee.device_login (SQLSTATE %)', SQLSTATE;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.private_log_device_login()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER log_device_login
  AFTER INSERT ON public.registered_device_sessions
  FOR EACH ROW EXECUTE FUNCTION public.private_log_device_login();

CREATE FUNCTION public.private_log_attendance()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id)
  VALUES (
    NEW.store_id,
    COALESCE((SELECT e.user_id FROM public.employees e WHERE e.id = NEW.employee_id), auth.uid()),
    CASE TG_OP WHEN 'INSERT' THEN 'attendance.clocked_in' ELSE 'attendance.clocked_out' END,
    'employee', NEW.employee_id
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Gagal mencatat absensi (SQLSTATE %)', SQLSTATE;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.private_log_attendance()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER log_attendance_clock_in
  AFTER INSERT ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.private_log_attendance();

CREATE TRIGGER log_attendance_clock_out
  AFTER UPDATE ON public.attendance_records
  FOR EACH ROW WHEN (OLD.clock_out IS NULL AND NEW.clock_out IS NOT NULL)
  EXECUTE FUNCTION public.private_log_attendance();

ALTER TABLE public.security_rate_limits
  DROP CONSTRAINT security_rate_limits_kind_check,
  ADD CONSTRAINT security_rate_limits_kind_check
    CHECK (kind IN ('store', 'ip', 'device', 'device_fail', 'admin', 'pair_ip', 'pair_global', 'cashier_exit'));

CREATE FUNCTION public.log_cashier_exit()
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_device UUID;
  v_store UUID;
BEGIN
  PERFORM public.private_assert_session_active();

  SELECT d.id, d.store_id INTO v_device, v_store
  FROM public.registered_device_sessions s
  JOIN public.registered_devices d ON d.id = s.device_id
  WHERE s.session_id = NULLIF(NULLIF(current_setting('request.jwt.claims', TRUE), '')::jsonb->>'session_id', '')::uuid
    AND s.user_id = v_actor AND s.revoked_at IS NULL AND d.revoked_at IS NULL;
  IF NOT FOUND THEN RETURN; END IF;

  IF (public.private_rate_limit_hit('cashier_exit', v_actor::text, 3600, 30)->>'allowed')::boolean THEN
    INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id)
    VALUES (v_store, v_actor, 'employee.cashier_exit', 'device', v_device);
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.log_cashier_exit() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.log_cashier_exit() TO authenticated;

CREATE FUNCTION public.list_cash_shift_reports(
  p_store_ids UUID[] DEFAULT NULL,
  p_start DATE DEFAULT NULL,
  p_end DATE DEFAULT NULL,
  p_before_opened_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_limit INTEGER DEFAULT 30
)
RETURNS TABLE (
  shift_id UUID, store_id UUID, store_name TEXT, register_id UUID, register_code TEXT,
  opened_by_name TEXT, opened_at TIMESTAMPTZ, closed_by_name TEXT, closed_at TIMESTAMPTZ,
  status TEXT, opening_cash INTEGER, closing_cash INTEGER, expected_cash INTEGER,
  cash_difference INTEGER, is_stale BOOLEAN
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_org UUID;
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
  v_start TIMESTAMPTZ := p_start::timestamp AT TIME ZONE 'Asia/Jakarta';
  v_end TIMESTAMPTZ := (p_end + 1)::timestamp AT TIME ZONE 'Asia/Jakarta';
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  IF (p_before_opened_at IS NULL) <> (p_before_id IS NULL) THEN
    RAISE EXCEPTION 'p_before_opened_at dan p_before_id harus diisi bersama' USING ERRCODE = '22023';
  END IF;
  v_org := public.current_organization_id();

  RETURN QUERY
  WITH page AS (
    SELECT cs.*, s.name AS outlet_name, r.code AS drawer_code
    FROM public.stores s
    JOIN public.cash_shifts cs ON cs.store_id = s.id
    JOIN public.registers r ON r.id = cs.register_id AND r.store_id = s.id
    WHERE s.organization_id = v_org AND s.is_active
      AND (p_store_ids IS NULL OR s.id = ANY(p_store_ids))
      AND (public.private_has_store_permission(s.id, 'reports.view', v_actor)
        OR public.private_has_store_permission(s.id, 'shift.manage', v_actor))
      AND ((v_start IS NULL OR cs.opened_at >= v_start) AND (v_end IS NULL OR cs.opened_at < v_end)
        OR (cs.status = 'open' AND (p_start IS NULL OR p_start <= v_today)
            AND (p_end IS NULL OR p_end >= v_today)))
      AND (p_before_opened_at IS NULL OR (cs.opened_at, cs.id) < (p_before_opened_at, p_before_id))
    ORDER BY cs.opened_at DESC, cs.id DESC
    LIMIT LEAST(100, GREATEST(1, COALESCE(p_limit, 30)))
  )
  SELECT cs.id, cs.store_id, cs.outlet_name, cs.register_id, cs.drawer_code,
         names.opener, cs.opened_at, names.closer, cs.closed_at, cs.status, cs.opening_cash,
         cs.closing_cash, cs.expected_cash, cs.cash_difference,
         cs.status = 'open' AND (cs.opened_at AT TIME ZONE 'Asia/Jakarta')::date < v_today
  FROM page cs
  CROSS JOIN LATERAL (
    SELECT max(person.name) FILTER (WHERE actor.is_opener) AS opener,
           max(person.name) FILTER (WHERE NOT actor.is_opener) AS closer
    FROM (VALUES (cs.opened_by, TRUE), (cs.closed_by, FALSE)) actor(user_id, is_opener)
    LEFT JOIN LATERAL (
      SELECT COALESCE(
        (SELECT NULLIF(btrim(e.name), '') FROM public.employees e
         WHERE e.user_id = actor.user_id AND e.organization_id = v_org
           AND strpos(e.name, '@') = 0 AND btrim(e.name) <> ''
         ORDER BY e.is_active DESC, e.created_at DESC, e.id DESC LIMIT 1),
        CASE WHEN strpos(p.full_name, '@') = 0 THEN NULLIF(btrim(p.full_name), '') END
      ) AS name
      FROM public.profiles p WHERE p.id = actor.user_id
    ) person ON TRUE
  ) names
  ORDER BY cs.opened_at DESC, cs.id DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.list_cash_shift_reports(UUID[], DATE, DATE, TIMESTAMPTZ, UUID, INTEGER)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_cash_shift_reports(UUID[], DATE, DATE, TIMESTAMPTZ, UUID, INTEGER)
  TO authenticated;

CREATE FUNCTION public.list_product_category_usage()
RETURNS TABLE (
  category_id UUID, store_id UUID, store_name TEXT, active_product_count BIGINT, total_product_count BIGINT
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_org UUID;
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_org := public.current_organization_id();

  RETURN QUERY
  WITH outlets AS MATERIALIZED (
    SELECT s.id, s.name
    FROM public.stores s
    WHERE s.organization_id = v_org AND s.is_active
      AND (public.private_has_store_permission(s.id, 'products.manage', v_actor)
        OR public.private_has_store_permission(s.id, 'reports.view', v_actor)
        OR public.private_has_store_permission(s.id, 'inventory.view', v_actor))
  ), categories AS (
    SELECT c.id FROM public.product_categories c WHERE c.organization_id = v_org
    UNION ALL SELECT NULL::uuid
  ), usage AS (
    SELECT p.store_id, p.category_id, count(*) FILTER (WHERE p.is_active) AS active_count,
           count(*) AS total_count
    FROM public.products p JOIN outlets s ON s.id = p.store_id
    GROUP BY p.store_id, p.category_id
  )
  SELECT c.id, s.id, s.name, COALESCE(u.active_count, 0), COALESCE(u.total_count, 0)
  FROM outlets s CROSS JOIN categories c
  LEFT JOIN usage u ON u.store_id = s.id AND u.category_id IS NOT DISTINCT FROM c.id
  ORDER BY s.name, s.id, c.id NULLS LAST;
END;
$$;

REVOKE ALL ON FUNCTION public.list_product_category_usage()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_product_category_usage() TO authenticated;

-- Resolve a drawer label for historical log rows without trusting a label in detail.
CREATE OR REPLACE FUNCTION public.list_activity_log(
  p_store_ids UUID[] DEFAULT NULL,
  p_actor_id UUID DEFAULT NULL,
  p_actions TEXT[] DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id UUID DEFAULT NULL,
  p_limit INTEGER DEFAULT 50,
  p_exclude_actions TEXT[] DEFAULT NULL
)
RETURNS TABLE (
  id UUID, store_id UUID, store_name TEXT, actor_id UUID, actor_name TEXT,
  action TEXT, target_type TEXT, target_id UUID, detail JSONB, created_at TIMESTAMPTZ
)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_org UUID;
  v_allowed UUID[];
  v_limit INTEGER;
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  IF (p_before_created_at IS NULL) <> (p_before_id IS NULL) THEN
    RAISE EXCEPTION
      'p_before_created_at and p_before_id must both be supplied or both be null'
      USING ERRCODE = '22023';
  END IF;

  v_limit := LEAST(100, GREATEST(1, COALESCE(p_limit, 50)));
  v_org := public.current_organization_id();
  SELECT ARRAY(
    SELECT s.id
    FROM public.stores s
    WHERE s.organization_id = v_org AND s.is_active
      AND public.private_has_store_permission(s.id, 'reports.view', v_actor)
      AND (p_store_ids IS NULL OR s.id = ANY(p_store_ids))
  ) INTO v_allowed;

  RETURN QUERY
  WITH page AS (
    SELECT sal.* FROM public.store_activity_log sal
    WHERE sal.store_id = ANY(v_allowed)
      AND (p_actor_id IS NULL OR sal.actor_id = p_actor_id)
      AND (p_actions IS NULL OR sal.action = ANY(p_actions))
      AND (p_exclude_actions IS NULL OR NOT (sal.action = ANY(p_exclude_actions)))
      AND (p_before_created_at IS NULL OR (sal.created_at, sal.id) < (p_before_created_at, p_before_id))
    ORDER BY sal.created_at DESC, sal.id DESC
    LIMIT v_limit
  )
  SELECT sal.id, sal.store_id, s.name, sal.actor_id,
    COALESCE(
      CASE WHEN strpos(e.name, '@') = 0 THEN NULLIF(btrim(e.name), '') END,
      CASE WHEN strpos(p.full_name, '@') = 0 THEN NULLIF(btrim(p.full_name), '') END
    ),
    sal.action, sal.target_type, sal.target_id,
    (CASE
      WHEN sal.action IN ('register.created', 'register.updated') THEN sal.detail - ARRAY[
        'pin', 'pin_hash', 'hash', 'password', 'phone', 'whatsapp', 'email', 'token', 'secret', 'otp', 'register_code'
      ]
      ELSE sal.detail - ARRAY[
        'pin', 'pin_hash', 'hash', 'password', 'phone', 'whatsapp', 'email', 'code', 'token', 'secret', 'otp', 'register_code'
      ]
    END) || CASE WHEN r.code IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('register_code', r.code) END,
    sal.created_at
  FROM page sal
  JOIN public.stores s ON s.id = sal.store_id
  LEFT JOIN public.cash_shifts cs ON cs.store_id = sal.store_id AND cs.id = sal.target_id
    AND sal.target_type = 'cash_shift'
    AND sal.action IN ('shift.opened', 'shift.closed', 'shift.cash_movement')
  LEFT JOIN public.registers r ON r.store_id = sal.store_id AND r.id = CASE
    WHEN sal.action IN ('shift.opened', 'shift.closed', 'shift.cash_movement')
      AND (sal.detail->>'register_id') ~ '^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$'
    THEN (sal.detail->>'register_id')::uuid
    WHEN sal.action IN ('shift.opened', 'shift.closed', 'shift.cash_movement') THEN cs.register_id
    WHEN sal.action IN ('register.activated', 'register.deactivated') THEN sal.target_id
  END
  LEFT JOIN LATERAL (
    SELECT emp.name
    FROM public.employees emp
    WHERE emp.user_id = sal.actor_id AND emp.organization_id = s.organization_id
    ORDER BY emp.is_active DESC, emp.created_at DESC, emp.id DESC
    LIMIT 1
  ) e ON TRUE
  LEFT JOIN public.profiles p ON p.id = sal.actor_id
  ORDER BY sal.created_at DESC, sal.id DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.list_activity_log(UUID[], UUID, TEXT[], TIMESTAMPTZ, UUID, INTEGER, TEXT[])
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_activity_log(UUID[], UUID, TEXT[], TIMESTAMPTZ, UUID, INTEGER, TEXT[])
  TO authenticated;

CREATE FUNCTION public.list_organization_branches()
RETURNS TABLE (
  id UUID,
  name TEXT,
  address TEXT,
  phone TEXT,
  province TEXT,
  city TEXT,
  is_active BOOLEAN,
  business_type_code TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_org UUID;
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;
  v_org := public.current_organization_id();
  IF v_org IS NULL
     OR COALESCE(public.organization_role_of(v_org, v_actor), '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Akses organisasi ditolak' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    s.id,
    s.name,
    s.address,
    s.phone,
    s.province,
    s.city,
    s.is_active,
    s.business_type,
    s.created_at
  FROM public.stores s
  WHERE s.organization_id = v_org
  ORDER BY s.is_active DESC, s.created_at, s.name, s.id;
END;
$$;

REVOKE ALL ON FUNCTION public.list_organization_branches()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_organization_branches() TO authenticated;

-- K2: rename default initial register name from 'Kasir Utama' to 'Laci 1'.
CREATE OR REPLACE FUNCTION public.ensure_default_register_for_store()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.registers (
    id, store_id, code, name, is_active, created_by
  ) VALUES (
    NEW.id, NEW.id, 'REG-01', 'Laci 1', TRUE, NEW.owner_id
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.ensure_default_register_for_store()
  FROM PUBLIC, anon, authenticated, service_role;

UPDATE public.registers
SET name = 'Laci 1',
    updated_at = timezone('utc'::text, now())
WHERE code = 'REG-01'
  AND name = 'Kasir Utama';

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
              r.id <> s.id OR r.code <> 'REG-01' OR r.name NOT IN ('Kasir Utama', 'Laci 1')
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

REVOKE ALL ON FUNCTION public.list_stale_unverified_accounts(INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.list_stale_unverified_accounts(INTEGER)
  TO service_role;
