DROP FUNCTION public.private_device_employees(UUID);

CREATE FUNCTION public.private_device_employees(p_device_id UUID)
RETURNS TABLE (
  employee_id UUID,
  name TEXT,
  locked BOOLEAN,
  pin_is_default BOOLEAN,
  can_supervise BOOLEAN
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
    SELECT d.owner_id AS user_id FROM device d WHERE d.show_owner_in_pos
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
    COALESCE(up.is_default, FALSE),
    COALESCE(r.role = 'owner', FALSE) OR EXISTS (
      SELECT 1 FROM public.store_role_permissions srp
      WHERE srp.role = r.role AND srp.permission = 'shift.manage'
    )
  FROM subjects sub
  CROSS JOIN device d
  CROSS JOIN LATERAL (
    SELECT public.private_store_role_of(d.store_id, sub.user_id) AS role
  ) r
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
GRANT EXECUTE ON FUNCTION public.private_device_employees(UUID) TO service_role;
