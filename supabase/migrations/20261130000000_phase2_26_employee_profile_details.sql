ALTER TABLE public.employees
  ADD COLUMN position TEXT,
  ADD COLUMN phone TEXT,
  ADD COLUMN employee_number TEXT,
  ADD COLUMN contact_email TEXT,
  ADD CONSTRAINT employees_position_format CHECK (
    position = regexp_replace(position, '^[[:space:]]+|[[:space:]]+$', '', 'g')
    AND char_length(position) BETWEEN 1 AND 60
  ),
  ADD CONSTRAINT employees_phone_format CHECK (
    phone COLLATE "C" ~ '^(08|[+]?62)[0-9]{8,13}$'
  ),
  ADD CONSTRAINT employees_number_format CHECK (
    employee_number COLLATE "C" ~ '^[A-Z0-9]{4,20}$'
  ),
  ADD CONSTRAINT employees_contact_email_format CHECK (
    contact_email = lower(contact_email)
    AND char_length(contact_email) <= 254
    AND contact_email ~ '^[^[:space:]@]+@[^[:space:]@.]+([.][^[:space:]@.]+)+$'
  );

CREATE UNIQUE INDEX employees_organization_number_unique
  ON public.employees (organization_id, upper(employee_number))
  WHERE employee_number IS NOT NULL;

CREATE FUNCTION public.private_employee_number_prefix(p_name TEXT)
RETURNS TEXT
LANGUAGE sql
STABLE
SET search_path = pg_catalog
AS $$
  SELECT rpad(upper(regexp_replace(p_name COLLATE "C", '[^A-Za-z]', '', 'g')), 2, 'X')
    || to_char(transaction_timestamp() AT TIME ZONE 'Asia/Jakarta', 'YY');
$$;

REVOKE ALL ON FUNCTION public.private_employee_number_prefix(TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.private_next_employee_number(p_organization_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_prefix TEXT;
  v_next INTEGER;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('employee-number:' || p_organization_id::TEXT, 0));

  SELECT public.private_employee_number_prefix(o.name) INTO STRICT v_prefix
  FROM public.organizations o
  WHERE o.id = p_organization_id;

  SELECT COALESCE(MAX(substring(e.employee_number FROM 5 FOR 4)::INTEGER), 0) + 1
  INTO v_next
  FROM public.employees e
  WHERE e.organization_id = p_organization_id
    AND e.employee_number COLLATE "C" ~ ('^' || v_prefix || '[0-9]{4}$');

  IF v_next > 9999 THEN
    RAISE EXCEPTION 'Nomor otomatis tahun ini habis. Isi NIP secara manual.'
      USING ERRCODE = '23514';
  END IF;
  RETURN v_prefix || lpad(v_next::TEXT, 4, '0');
END;
$$;
REVOKE ALL ON FUNCTION public.private_next_employee_number(UUID)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.private_assign_employee_number()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.organization_id IS NOT NULL THEN
    IF NEW.employee_number IS NULL THEN
      NEW.employee_number := public.private_next_employee_number(NEW.organization_id);
    ELSE
      PERFORM pg_advisory_xact_lock(hashtextextended('employee-number:' || NEW.organization_id::TEXT, 0));
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.private_assign_employee_number()
  FROM PUBLIC, anon, authenticated, service_role;

-- Trigger berjalan setelah sync_employee_organization mengisi ID organisasi.
CREATE TRIGGER zz_assign_employee_number
  BEFORE INSERT ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.private_assign_employee_number();

WITH numbered AS (
  SELECT e.id, public.private_employee_number_prefix(o.name) AS prefix,
         row_number() OVER (PARTITION BY e.organization_id ORDER BY e.created_at, e.id) AS seq
  FROM public.employees e
  JOIN public.organizations o ON o.id = e.organization_id
  WHERE e.employee_number IS NULL
)
UPDATE public.employees e
SET employee_number = n.prefix || to_char(n.seq, 'FM0000')
FROM numbered n
WHERE e.id = n.id;

CREATE FUNCTION public.private_normalize_employee_profile(
  p_position TEXT, p_phone TEXT, p_employee_number TEXT, p_contact_email TEXT
)
RETURNS TABLE ("position" TEXT, phone TEXT, employee_number TEXT, contact_email TEXT)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = pg_catalog
AS $$
BEGIN
  "position" := NULLIF(regexp_replace(p_position, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  phone := NULLIF(regexp_replace(p_phone, '[[:space:]-]', '', 'g'), '');
  employee_number := NULLIF(regexp_replace(p_employee_number, '^[[:space:]]+|[[:space:]]+$', '', 'g'), '');
  contact_email := NULLIF(lower(regexp_replace(p_contact_email, '^[[:space:]]+|[[:space:]]+$', '', 'g')), '');

  IF char_length("position") > 60 THEN
    RAISE EXCEPTION 'Posisi maksimal 60 karakter.' USING ERRCODE = '23514';
  END IF;
  IF (phone IS NULL AND p_phone ~ '[^[:space:]]')
     OR phone COLLATE "C" !~ '^(08|[+]?62)[0-9]{8,13}$' THEN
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
REVOKE ALL ON FUNCTION public.private_normalize_employee_profile(TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon, authenticated, service_role;

DROP FUNCTION public.create_employee_account(UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN);

CREATE FUNCTION public.create_employee_account(
  p_actor            UUID,
  p_store_id         UUID,
  p_name             TEXT,
  p_role             TEXT,
  p_employee_id      UUID,
  p_auth_user_id     UUID,
  p_initial_pin_hash TEXT,
  p_is_default       BOOLEAN DEFAULT FALSE,
  p_position         TEXT DEFAULT NULL,
  p_phone            TEXT DEFAULT NULL,
  p_employee_number  TEXT DEFAULT NULL,
  p_contact_email    TEXT DEFAULT NULL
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
  v_existing_store UUID;
  v_existing_org UUID;
  v_actor_role   TEXT;
  v_detail       RECORD;
  v_constraint   TEXT;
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

  SELECT * INTO STRICT v_detail
  FROM public.private_normalize_employee_profile(p_position, p_phone, p_employee_number, p_contact_email);

  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  SELECT e.user_id, e.store_id, e.organization_id INTO v_existing_uid, v_existing_store, v_existing_org
  FROM public.employees e
  WHERE e.id = p_employee_id
  FOR UPDATE;

  -- ID karyawan dari cabang/usaha lain tidak boleh ditimpa.
  IF FOUND AND (v_existing_store IS DISTINCT FROM p_store_id
                OR v_existing_org IS DISTINCT FROM v_org) THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;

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
    (id, name, store_id, organization_id, is_active, user_id, pin_must_change, pin_hash,
     position, phone, employee_number, contact_email)
  VALUES (p_employee_id, v_name, p_store_id, v_org, TRUE, p_auth_user_id, FALSE, NULL,
          v_detail.position, v_detail.phone, v_detail.employee_number, v_detail.contact_email)
  ON CONFLICT (id) DO UPDATE
    SET user_id         = p_auth_user_id,
        name            = v_name,
        pin_must_change = FALSE,
        pin_hash        = NULL,
        position        = COALESCE(EXCLUDED.position, employees.position),
        phone           = COALESCE(EXCLUDED.phone, employees.phone),
        employee_number = COALESCE(v_detail.employee_number, employees.employee_number, EXCLUDED.employee_number),
        contact_email   = COALESCE(EXCLUDED.contact_email, employees.contact_email);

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
EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
  IF v_constraint = 'employees_organization_number_unique' THEN
    RAISE EXCEPTION 'NIP sudah dipakai karyawan lain.' USING ERRCODE = '23514';
  END IF;
  RAISE;
END;
$$;
REVOKE ALL ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee_account(
  UUID, UUID, TEXT, TEXT, UUID, UUID, TEXT, BOOLEAN, TEXT, TEXT, TEXT, TEXT
) TO service_role;

CREATE FUNCTION public.update_employee_profile(
  p_store_id UUID, p_employee_id UUID, p_position TEXT, p_phone TEXT,
  p_employee_number TEXT, p_contact_email TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_actor UUID := auth.uid();
  v_actor_role TEXT;
  v_target_role TEXT;
  v_employee public.employees%ROWTYPE;
  v_detail RECORD;
  v_changed TEXT[];
  v_constraint TEXT;
BEGIN
  v_actor_role := public.private_employee_admin_guard(p_store_id, v_actor);

  SELECT e.* INTO v_employee
  FROM public.employees e
  WHERE e.id = p_employee_id AND e.store_id = p_store_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan.' USING ERRCODE = 'P0002';
  END IF;
  IF v_employee.user_id = v_actor THEN
    RAISE EXCEPTION 'Tidak dapat mengelola akun diri sendiri.' USING ERRCODE = '42501';
  END IF;

  IF v_employee.user_id IS NOT NULL THEN
    SELECT sm.role INTO v_target_role
    FROM public.store_members sm
    WHERE sm.store_id = p_store_id AND sm.user_id = v_employee.user_id
    FOR UPDATE;
  END IF;

  IF v_target_role = 'owner' OR EXISTS (
    SELECT 1 FROM public.stores s
    WHERE s.id = p_store_id AND s.owner_id = v_employee.user_id
  ) THEN
    RAISE EXCEPTION 'Data Pemilik tidak dapat diubah di sini.' USING ERRCODE = '42501';
  END IF;
  IF v_employee.user_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM auth.users u
    WHERE u.id = v_employee.user_id
      AND lower(btrim(u.email)) LIKE '%@etoong.internal'
      AND u.raw_app_meta_data->>'etoong_internal' = 'true'
  ) THEN
    RAISE EXCEPTION 'Data hanya dapat diubah untuk karyawan internal.' USING ERRCODE = '42501';
  END IF;

  PERFORM public.private_employee_admin_guard(p_store_id, v_actor, v_target_role);
  IF v_actor_role = 'manager' AND (v_target_role IS NULL OR v_target_role NOT IN ('cashier', 'warehouse', 'staff')) THEN
    RAISE EXCEPTION 'Manajer hanya boleh mengubah data Kasir, Gudang, dan Staf.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO STRICT v_detail
  FROM public.private_normalize_employee_profile(p_position, p_phone, p_employee_number, p_contact_email);
  v_detail.employee_number := COALESCE(v_detail.employee_number, v_employee.employee_number);
  v_changed := array_remove(ARRAY[
    CASE WHEN v_employee.position IS DISTINCT FROM v_detail.position THEN 'position' END,
    CASE WHEN v_employee.phone IS DISTINCT FROM v_detail.phone THEN 'phone' END,
    CASE WHEN v_employee.employee_number IS DISTINCT FROM v_detail.employee_number THEN 'employee_number' END,
    CASE WHEN v_employee.contact_email IS DISTINCT FROM v_detail.contact_email THEN 'contact_email' END
  ], NULL);

  IF cardinality(v_changed) > 0 THEN
    IF 'employee_number' = ANY(v_changed) AND v_employee.organization_id IS NOT NULL THEN
      PERFORM pg_advisory_xact_lock(hashtextextended('employee-number:' || v_employee.organization_id::TEXT, 0));
    END IF;
    UPDATE public.employees
    SET position = v_detail.position,
        phone = v_detail.phone,
        employee_number = v_detail.employee_number,
        contact_email = v_detail.contact_email
    WHERE id = v_employee.id;

    INSERT INTO public.store_activity_log (store_id, actor_id, action, target_type, target_id, detail)
    VALUES (p_store_id, v_actor, 'employee.profile_updated', 'employee', v_employee.id,
            jsonb_build_object('changed_fields', v_changed));
  END IF;

  RETURN jsonb_build_object('employee_id', v_employee.id, 'changed_fields', v_changed);
EXCEPTION WHEN unique_violation THEN
  GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
  IF v_constraint = 'employees_organization_number_unique' THEN
    RAISE EXCEPTION 'NIP sudah dipakai karyawan lain.' USING ERRCODE = '23514';
  END IF;
  RAISE;
END;
$$;
REVOKE ALL ON FUNCTION public.update_employee_profile(UUID, UUID, TEXT, TEXT, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_employee_profile(UUID, UUID, TEXT, TEXT, TEXT, TEXT)
  TO authenticated;

DROP FUNCTION public.list_team_members(UUID);

CREATE FUNCTION public.list_team_members(p_store_id UUID)
RETURNS TABLE (
  employee_id  UUID,
  user_id      UUID,
  name         TEXT,
  role         TEXT,
  branch_names TEXT[],
  branch_ids   UUID[],
  is_active    BOOLEAN,
  status       TEXT,
  is_internal  BOOLEAN,
  has_account  BOOLEAN,
  "position"   TEXT,
  phone        TEXT,
  employee_number TEXT,
  contact_email TEXT,
  home_store_id UUID
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NOT public.has_store_permission(p_store_id, 'staff.manage') THEN
    RAISE EXCEPTION 'Akses ditolak: tidak punya izin staff.manage'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH team AS (
    SELECT
      e.id AS employee_id, e.user_id, e.name, sm.role,
      ARRAY(
        SELECT s.name
        FROM public.employee_branch_assignments eba
        JOIN public.stores s ON s.id = eba.store_id
        WHERE eba.employee_id = e.id AND eba.is_active
      ) AS branch_names,
      ARRAY(
        SELECT eba.store_id
        FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.is_active
      ) AS branch_ids,
      e.is_active,
      CASE
        WHEN NOT e.is_active THEN 'inactive'
        WHEN up.locked_until > now() THEN 'locked'
        WHEN up.must_change THEN 'must_change_pin'
        ELSE 'active'
      END AS status,
      lower(COALESCE(p.email, '')) LIKE '%@etoong.internal' AS is_internal,
      TRUE AS has_account
    FROM public.store_members sm
    JOIN public.employees e ON e.user_id = sm.user_id
    JOIN public.profiles p ON p.id = sm.user_id
    LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
    WHERE sm.store_id = p_store_id
      AND e.user_id IS NOT NULL

    UNION ALL

    SELECT
      NULL::UUID, sm.user_id, p.full_name, sm.role, ARRAY[]::TEXT[],
      ARRAY[]::UUID[], sm.is_active,
      CASE
        WHEN NOT sm.is_active THEN 'inactive'
        WHEN up.locked_until IS NOT NULL AND up.locked_until > now() THEN 'locked'
        WHEN COALESCE(up.must_change, FALSE) THEN 'must_change_pin'
        ELSE 'active'
      END,
      FALSE, TRUE
    FROM public.store_members sm
    JOIN public.profiles p ON p.id = sm.user_id
    LEFT JOIN public.user_pins up ON up.user_id = sm.user_id
    WHERE sm.store_id = p_store_id
      AND NOT EXISTS (
        SELECT 1 FROM public.employees e2 WHERE e2.user_id = sm.user_id
      )

    UNION ALL

    SELECT
      e.id, NULL::UUID, e.name, NULL::TEXT,
      ARRAY(
        SELECT s.name
        FROM public.employee_branch_assignments eba
        JOIN public.stores s ON s.id = eba.store_id
        WHERE eba.employee_id = e.id AND eba.is_active
      ),
      ARRAY(
        SELECT eba.store_id
        FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.is_active
      ),
      e.is_active,
      CASE
        WHEN NOT e.is_active THEN 'inactive'
        WHEN e.pin_locked_until IS NOT NULL AND e.pin_locked_until > now() THEN 'locked'
        WHEN e.pin_must_change THEN 'must_change_pin'
        ELSE 'active'
      END,
      FALSE, FALSE
    FROM public.employees e
    WHERE e.user_id IS NULL
      AND (e.store_id = p_store_id OR EXISTS (
        SELECT 1 FROM public.employee_branch_assignments eba
        WHERE eba.employee_id = e.id AND eba.store_id = p_store_id
      ))
  )
  SELECT team.*, e.position, e.phone, e.employee_number, e.contact_email, e.store_id AS home_store_id
  FROM team
  JOIN public.stores branch ON branch.id = p_store_id
  LEFT JOIN public.employees e ON e.id = team.employee_id
    AND e.organization_id = branch.organization_id
    AND team.role IS DISTINCT FROM 'owner'
    AND team.user_id IS DISTINCT FROM branch.owner_id
  ORDER BY team.name;
END;
$$;
REVOKE ALL ON FUNCTION public.list_team_members(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_team_members(UUID) TO authenticated;
