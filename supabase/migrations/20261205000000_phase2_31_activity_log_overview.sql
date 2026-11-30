-- Migration: 20261205000000_phase2_31_activity_log_overview
-- Adds list_activity_log() RPC for the owner activity log overview screen (L4).
--
-- Index decision:
-- EXPLAIN ANALYZE on 5,000 test rows showed PostgreSQL ignores an extra
-- (store_id, created_at DESC, id DESC) index for multi-branch queries with
-- `store_id = ANY(...)` and continues using existing `idx_store_activity_log_store`
-- with top-N heapsort (multi-store B-tree key order cannot eliminate cross-store sort).
-- No extra index added. See docs/ACTIVITY_LOG_OVERVIEW_DB_PUSH_REVIEW.md.
--
-- Detail sensitivity filter:
-- Strips sensitive keys (PIN, hashes, passwords, phones, emails, tokens, secrets,
-- OTP, and generic 'code' except register display code on register.created/updated).

CREATE FUNCTION public.list_activity_log(
  p_store_ids         UUID[]      DEFAULT NULL,
  p_actor_id          UUID        DEFAULT NULL,
  p_actions           TEXT[]      DEFAULT NULL,
  p_before_created_at TIMESTAMPTZ DEFAULT NULL,
  p_before_id         UUID        DEFAULT NULL,
  p_limit             INTEGER     DEFAULT 50,
  p_exclude_actions   TEXT[]      DEFAULT NULL
)
RETURNS TABLE (
  id          UUID,
  store_id    UUID,
  store_name  TEXT,
  actor_id    UUID,
  actor_name  TEXT,
  action      TEXT,
  target_type TEXT,
  target_id   UUID,
  detail      JSONB,
  created_at  TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor    UUID    := auth.uid();
  v_org      UUID;
  v_allowed  UUID[];
  v_limit    INTEGER;
BEGIN
  PERFORM public.private_assert_session_active();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Tidak terautentikasi' USING ERRCODE = '42501';
  END IF;

  -- Keyset cursor harus lengkap (keduanya ada atau keduanya NULL).
  IF (p_before_created_at IS NULL) <> (p_before_id IS NULL) THEN
    RAISE EXCEPTION
      'p_before_created_at and p_before_id must both be supplied or both be null'
      USING ERRCODE = '22023';
  END IF;

  v_limit := COALESCE(p_limit, 50);
  IF v_limit < 1   THEN v_limit := 1;   END IF;
  IF v_limit > 100 THEN v_limit := 100; END IF;

  v_org := public.current_organization_id();

  -- Cabang aktif dalam organisasi pemanggil yang memiliki reports.view.
  SELECT ARRAY(
    SELECT s.id
    FROM public.stores s
    WHERE s.organization_id = v_org
      AND s.is_active
      AND public.private_has_store_permission(s.id, 'reports.view', v_actor)
  ) INTO v_allowed;

  -- Irisan dengan p_store_ids; id tidak berizin atau lintas org diabaikan diam-diam.
  IF p_store_ids IS NOT NULL THEN
    v_allowed := ARRAY(
      SELECT unnest(v_allowed)
      INTERSECT
      SELECT unnest(p_store_ids)
    );
  END IF;

  RETURN QUERY
  SELECT
    sal.id,
    sal.store_id,
    s.name AS store_name,
    sal.actor_id,
    COALESCE(
      CASE WHEN strpos(e.name, '@') = 0 THEN NULLIF(btrim(e.name), '') END,
      CASE WHEN strpos(p.full_name, '@') = 0 THEN NULLIF(btrim(p.full_name), '') END
    ) AS actor_name,
    sal.action,
    sal.target_type,
    sal.target_id,
    -- Allowlist/strip kunci sensitif: hanya 'register.created' & 'register.updated'
    -- yang boleh membawa key 'code' (kode kasir REG-01, bukan kode pasang/OTP).
    CASE
      WHEN sal.detail IS NULL THEN NULL
      WHEN sal.action IN ('register.created', 'register.updated') THEN
        sal.detail - ARRAY[
          'pin', 'pin_hash', 'hash', 'password', 'phone', 'whatsapp',
          'email', 'token', 'secret', 'otp'
        ]
      ELSE
        sal.detail - ARRAY[
          'pin', 'pin_hash', 'hash', 'password', 'phone', 'whatsapp',
          'email', 'code', 'token', 'secret', 'otp'
        ]
    END AS detail,
    sal.created_at
  FROM public.store_activity_log sal
  JOIN public.stores s ON s.id = sal.store_id
  LEFT JOIN LATERAL (
    SELECT emp.name
    FROM public.employees emp
    WHERE emp.user_id = sal.actor_id
      AND emp.organization_id = s.organization_id
    ORDER BY emp.is_active DESC, emp.created_at DESC, emp.id DESC
    LIMIT 1
  ) e ON TRUE
  LEFT JOIN public.profiles p ON p.id = sal.actor_id
  WHERE sal.store_id = ANY(v_allowed)
    AND (p_actor_id IS NULL OR sal.actor_id = p_actor_id)
    AND (p_actions  IS NULL OR sal.action   = ANY(p_actions))
    AND (p_exclude_actions IS NULL OR NOT (sal.action = ANY(p_exclude_actions)))
    AND (
          p_before_created_at IS NULL
          OR (sal.created_at, sal.id) < (p_before_created_at, p_before_id)
        )
  ORDER BY sal.created_at DESC, sal.id DESC
  LIMIT v_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.list_activity_log(UUID[], UUID, TEXT[], TIMESTAMPTZ, UUID, INTEGER, TEXT[])
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_activity_log(UUID[], UUID, TEXT[], TIMESTAMPTZ, UUID, INTEGER, TEXT[])
  TO authenticated;
