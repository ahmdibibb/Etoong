-- Phase 5 (M2B): identitas karyawan dipisahkan dari assignment cabang,
-- ditambah permission serta isolasi tenant/cabang untuk absensi.
--
-- Aditif dan forward-only:
--  * `employees.organization_id` menjadi scope identitas karyawan.
--  * `employees.store_id` tetap ada sebagai home branch untuk kompatibilitas.
--  * `employee_branch_assignments` menjadi sumber kebenaran cabang tempat
--    karyawan boleh absen.
--  * Absensi tetap dicatat per cabang pada `attendance_records.store_id`.
--  * Hard delete tidak disediakan; nonaktifkan assignment atau karyawan.

-- ── 1. Kolom yang mungkin belum ada pada database lama ──
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS date DATE;
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS status TEXT;
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS organization_id UUID
    REFERENCES public.organizations(id) ON DELETE CASCADE;

UPDATE public.attendance_records
SET date = (clock_in AT TIME ZONE 'Asia/Jakarta')::date
WHERE date IS NULL;

UPDATE public.attendance_records
SET status = 'Hadir'
WHERE status IS NULL;

ALTER TABLE public.attendance_records
  ALTER COLUMN date SET DEFAULT ((now() AT TIME ZONE 'Asia/Jakarta')::date);
ALTER TABLE public.attendance_records
  ALTER COLUMN date SET NOT NULL;
ALTER TABLE public.attendance_records
  ALTER COLUMN status SET DEFAULT 'Hadir';
ALTER TABLE public.attendance_records
  ALTER COLUMN status SET NOT NULL;

ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS organization_id UUID
    REFERENCES public.organizations(id) ON DELETE CASCADE;

UPDATE public.employees e
SET organization_id = s.organization_id
FROM public.stores s
WHERE s.id = e.store_id
  AND e.organization_id IS NULL;

UPDATE public.attendance_records ar
SET organization_id = e.organization_id
FROM public.employees e
WHERE e.id = ar.employee_id
  AND ar.organization_id IS NULL;

-- ── 2. Assignment cabang ──
CREATE TABLE IF NOT EXISTS public.employee_branch_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID NOT NULL
    REFERENCES public.organizations(id) ON DELETE CASCADE,
  employee_id UUID NOT NULL
    REFERENCES public.employees(id) ON DELETE CASCADE,
  store_id UUID NOT NULL
    REFERENCES public.stores(id) ON DELETE CASCADE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  assigned_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  CONSTRAINT employee_branch_assignments_unique
    UNIQUE (employee_id, store_id)
);

CREATE INDEX IF NOT EXISTS idx_employee_branch_assignments_store
  ON public.employee_branch_assignments (store_id, is_active);
CREATE INDEX IF NOT EXISTS idx_employee_branch_assignments_org
  ON public.employee_branch_assignments (organization_id, is_active);
CREATE INDEX IF NOT EXISTS idx_employees_organization
  ON public.employees (organization_id, is_active);
CREATE INDEX IF NOT EXISTS idx_attendance_store_date
  ON public.attendance_records (store_id, date);

-- Satu clock-in per karyawan per hari Jakarta. Sudah ada di database lama;
-- IF NOT EXISTS menjaga migration tetap aman dijalankan ulang.
CREATE UNIQUE INDEX IF NOT EXISTS idx_attendance_one_per_day
  ON public.attendance_records (
    employee_id,
    ((clock_in AT TIME ZONE 'Asia/Jakarta')::date)
  );

INSERT INTO public.employee_branch_assignments
  (organization_id, employee_id, store_id, is_active)
SELECT e.organization_id, e.id, e.store_id, TRUE
FROM public.employees e
WHERE e.organization_id IS NOT NULL
  AND e.store_id IS NOT NULL
ON CONFLICT (employee_id, store_id) DO NOTHING;

-- ── 3. Helper scope ──
CREATE OR REPLACE FUNCTION public.current_organization_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT s.organization_id
  FROM public.stores s
  WHERE s.id = public.current_store_id();
$$;

CREATE OR REPLACE FUNCTION public.employee_assigned_to_store(
  p_employee_id UUID,
  p_store_id UUID
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(EXISTS (
    SELECT 1
    FROM public.employee_branch_assignments a
    WHERE a.employee_id = p_employee_id
      AND a.store_id = p_store_id
      AND a.is_active
  ), FALSE);
$$;

-- ── 4. Trigger konsistensi ──
CREATE OR REPLACE FUNCTION public.sync_employee_organization()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_org UUID;
BEGIN
  SELECT s.organization_id INTO v_org
  FROM public.stores s
  WHERE s.id = COALESCE(NEW.store_id, public.current_store_id());

  IF NEW.organization_id IS NULL THEN
    NEW.organization_id := v_org;
  ELSIF v_org IS NOT NULL AND NEW.organization_id IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Organisasi karyawan tidak sesuai dengan cabangnya'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_employee_organization ON public.employees;
CREATE TRIGGER sync_employee_organization
  BEFORE INSERT OR UPDATE OF store_id, organization_id ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.sync_employee_organization();

CREATE OR REPLACE FUNCTION public.ensure_home_branch_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.store_id IS NOT NULL AND NEW.organization_id IS NOT NULL THEN
    INSERT INTO public.employee_branch_assignments
      (organization_id, employee_id, store_id, is_active)
    VALUES (NEW.organization_id, NEW.id, NEW.store_id, TRUE)
    ON CONFLICT (employee_id, store_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS ensure_home_branch_assignment ON public.employees;
CREATE TRIGGER ensure_home_branch_assignment
  AFTER INSERT OR UPDATE OF store_id ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.ensure_home_branch_assignment();

CREATE OR REPLACE FUNCTION public.validate_employee_branch_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_employee_org UUID;
  v_store_org UUID;
BEGIN
  SELECT e.organization_id INTO v_employee_org
  FROM public.employees e
  WHERE e.id = NEW.employee_id;

  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = NEW.store_id;

  IF v_employee_org IS NULL OR v_store_org IS NULL
     OR v_employee_org IS DISTINCT FROM v_store_org THEN
    RAISE EXCEPTION 'Assignment cabang harus berada dalam organisasi karyawan'
      USING ERRCODE = '23514';
  END IF;

  NEW.organization_id := v_store_org;
  NEW.updated_at := timezone('utc'::text, now());
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS validate_employee_branch_assignment
  ON public.employee_branch_assignments;
CREATE TRIGGER validate_employee_branch_assignment
  BEFORE INSERT OR UPDATE ON public.employee_branch_assignments
  FOR EACH ROW EXECUTE FUNCTION public.validate_employee_branch_assignment();

CREATE OR REPLACE FUNCTION public.sync_attendance_record_scope()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store_org UUID;
BEGIN
  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = COALESCE(NEW.store_id, public.current_store_id());

  NEW.organization_id := v_store_org;
  NEW.store_id := COALESCE(NEW.store_id, public.current_store_id());
  NEW.date := (COALESCE(NEW.clock_in, now()) AT TIME ZONE 'Asia/Jakarta')::date;
  NEW.status := COALESCE(NULLIF(btrim(NEW.status), ''), 'Hadir');

  IF TG_OP = 'INSERT' THEN
    IF NOT public.employee_assigned_to_store(NEW.employee_id, NEW.store_id) THEN
      RAISE EXCEPTION 'Karyawan tidak memiliki assignment aktif pada cabang ini'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS sync_attendance_record_scope
  ON public.attendance_records;
CREATE TRIGGER sync_attendance_record_scope
  BEFORE INSERT OR UPDATE OF employee_id, store_id, clock_in, status
  ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.sync_attendance_record_scope();

-- ── 5. Permission absensi ──
INSERT INTO public.store_role_permissions (role, permission) VALUES
  ('owner', 'attendance.view'), ('owner', 'attendance.manage'),
  ('owner', 'attendance.clock'), ('owner', 'attendance.report'),
  ('manager', 'attendance.view'), ('manager', 'attendance.manage'),
  ('manager', 'attendance.clock'), ('manager', 'attendance.report'),
  ('cashier', 'attendance.view'), ('cashier', 'attendance.clock'),
  ('warehouse', 'attendance.view'), ('warehouse', 'attendance.clock'),
  ('staff', 'attendance.view'), ('staff', 'attendance.clock')
ON CONFLICT (role, permission) DO NOTHING;

-- ── 6. RLS ──
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_branch_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Store can view employees" ON public.employees;
DROP POLICY IF EXISTS "Store can create employees" ON public.employees;
DROP POLICY IF EXISTS "Store can update employees" ON public.employees;

CREATE POLICY "Attendance users can view assigned employees"
  ON public.employees FOR SELECT TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    )
    AND (
      public.employee_assigned_to_store(employees.id, public.current_store_id())
      OR employees.store_id = public.current_store_id()
    )
  );

CREATE POLICY "Attendance managers can create employees"
  ON public.employees FOR INSERT TO authenticated
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employees.organization_id = public.current_organization_id()
    AND employees.store_id = public.current_store_id()
  );

CREATE POLICY "Attendance managers can update employees"
  ON public.employees FOR UPDATE TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND (
      public.employee_assigned_to_store(employees.id, public.current_store_id())
      OR employees.store_id = public.current_store_id()
    )
  )
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employees.organization_id = public.current_organization_id()
  );

DROP POLICY IF EXISTS "Store can view attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Store can create attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Store can update attendance" ON public.attendance_records;

CREATE POLICY "Attendance users can view branch records"
  ON public.attendance_records FOR SELECT TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    )
    AND attendance_records.store_id = public.current_store_id()
  );

CREATE POLICY "Attendance users can clock in"
  ON public.attendance_records FOR INSERT TO authenticated
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.clock'
    )
    AND attendance_records.store_id = public.current_store_id()
    AND public.employee_assigned_to_store(
      attendance_records.employee_id,
      public.current_store_id()
    )
  );

CREATE POLICY "Attendance users can clock out"
  ON public.attendance_records FOR UPDATE TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.clock'
    )
    AND attendance_records.store_id = public.current_store_id()
  )
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.clock'
    )
    AND attendance_records.store_id = public.current_store_id()
  );

DROP POLICY IF EXISTS "Attendance users can view branch assignments"
  ON public.employee_branch_assignments;
DROP POLICY IF EXISTS "Attendance managers can write branch assignments"
  ON public.employee_branch_assignments;

CREATE POLICY "Attendance users can view branch assignments"
  ON public.employee_branch_assignments FOR SELECT TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.view'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  );

CREATE POLICY "Attendance managers can write branch assignments"
  ON public.employee_branch_assignments FOR INSERT TO authenticated
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  );

CREATE POLICY "Attendance managers can update branch assignments"
  ON public.employee_branch_assignments FOR UPDATE TO authenticated
  USING (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  )
  WITH CHECK (
    public.has_store_permission(
      public.current_store_id(),
      'attendance.manage'
    )
    AND employee_branch_assignments.organization_id
      = public.current_organization_id()
  );

REVOKE ALL ON TABLE public.employees
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.employee_branch_assignments
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.attendance_records
  FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT, UPDATE ON TABLE public.employees TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.employee_branch_assignments
  TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.attendance_records
  TO authenticated;

-- ── 7. RPC ──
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
  IF p_pin IS NULL OR length(p_pin) < 4 THEN
    RAISE EXCEPTION 'PIN minimal 4 digit' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employees (name, pin_hash, is_active, store_id, organization_id)
  VALUES (
    btrim(p_name),
    extensions.crypt(p_pin, extensions.gen_salt('bf')),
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

CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');
  IF p_pin IS NULL OR length(p_pin) < 4 THEN
    RAISE EXCEPTION 'PIN minimal 4 digit' USING ERRCODE = '23514';
  END IF;

  UPDATE public.employees e
  SET pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf'))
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
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_hash TEXT;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  SELECT e.pin_hash INTO v_hash
  FROM public.employees e
  WHERE e.id = p_employee_id
    AND e.is_active
    AND (
      public.employee_assigned_to_store(e.id, v_store)
      OR e.store_id = v_store
    );

  IF v_hash IS NULL OR v_hash = '' THEN
    RETURN FALSE;
  END IF;

  RETURN v_hash = extensions.crypt(p_pin, v_hash);
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_today DATE := (now() AT TIME ZONE 'Asia/Jakarta')::date;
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
    RETURN v_existing;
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

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_record_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_result JSONB;
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.clock');

  UPDATE public.attendance_records ar
  SET clock_out = now()
  WHERE ar.id = p_record_id
    AND ar.store_id = v_store
    AND ar.clock_out IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record tidak ditemukan, bukan cabang ini, atau sudah clock out'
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
  WHERE ar.id = p_record_id;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.assign_employee_branch(
  p_employee_id UUID,
  p_store_id UUID,
  p_is_active BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
  v_employee_org UUID;
  v_home UUID;
  v_store_org UUID;
  v_id UUID;
  v_active BOOLEAN := COALESCE(p_is_active, TRUE);
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.manage');

  SELECT e.organization_id, e.store_id INTO v_employee_org, v_home
  FROM public.employees e
  WHERE e.id = p_employee_id;

  IF v_employee_org IS NULL THEN
    RAISE EXCEPTION 'Karyawan tidak ditemukan' USING ERRCODE = 'P0002';
  END IF;
  IF v_employee_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.organization_id INTO v_store_org
  FROM public.stores s
  WHERE s.id = p_store_id;

  IF v_store_org IS DISTINCT FROM v_org THEN
    RAISE EXCEPTION 'Cabang tujuan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;
  IF NOT v_active AND p_store_id = v_home THEN
    RAISE EXCEPTION 'Cabang utama karyawan tidak boleh dinonaktifkan'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.employee_branch_assignments
    (organization_id, employee_id, store_id, is_active)
  VALUES (v_org, p_employee_id, p_store_id, v_active)
  ON CONFLICT (employee_id, store_id) DO UPDATE
  SET is_active = EXCLUDED.is_active,
      updated_at = timezone('utc'::text, now())
  RETURNING id INTO v_id;

  RETURN jsonb_build_object(
    'id', v_id,
    'employee_id', p_employee_id,
    'store_id', p_store_id,
    'is_active', v_active
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_employee_branches(
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_store UUID := public.current_store_id();
  v_org UUID := public.current_organization_id();
BEGIN
  PERFORM public.require_store_permission(v_store, 'attendance.view');

  IF NOT EXISTS (
    SELECT 1 FROM public.employees e
    WHERE e.id = p_employee_id
      AND e.organization_id = v_org
  ) THEN
    RAISE EXCEPTION 'Karyawan bukan milik organisasi ini'
      USING ERRCODE = '42501';
  END IF;

  RETURN COALESCE((
    SELECT jsonb_agg(jsonb_build_object(
      'id', a.id,
      'store_id', a.store_id,
      'store_name', s.name,
      'is_active', a.is_active,
      'assigned_at', a.assigned_at
    ) ORDER BY s.name)
    FROM public.employee_branch_assignments a
    JOIN public.stores s ON s.id = a.store_id
    WHERE a.employee_id = p_employee_id
  ), '[]'::JSONB);
END;
$$;

-- ── 8. Grant fungsi ──
REVOKE ALL ON FUNCTION public.current_organization_id()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_assigned_to_store(UUID, UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.verify_employee_pin(UUID, TEXT)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_in(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assign_employee_branch(UUID, UUID, BOOLEAN)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.list_employee_branches(UUID)
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_employee_organization()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.ensure_home_branch_assignment()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_employee_branch_assignment()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_attendance_record_scope()
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.current_organization_id()
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_assigned_to_store(UUID, UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_employee_pin(UUID, TEXT)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.assign_employee_branch(UUID, UUID, BOOLEAN)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_employee_branches(UUID)
  TO authenticated;

COMMENT ON TABLE public.employee_branch_assignments IS
  'Cabang tempat karyawan boleh absen. Identitas karyawan tetap pada organization.';
COMMENT ON COLUMN public.employees.store_id IS
  'Home branch untuk kompatibilitas. Assignment cabang ada di employee_branch_assignments.';
