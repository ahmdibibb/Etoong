-- ============================================
-- Migration: Secure Employee PIN
-- Hash plaintext PIN with pgcrypto bcrypt,
-- create server-side RPCs for all PIN and
-- clock-in/out operations.
-- Idempotent — safe to re-run.
-- ============================================

-- ── 1. Enable pgcrypto ──
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- ── 2. Migrate pin → pin_hash ──
-- If the old `pin` column exists, hash its values into `pin_hash`,
-- then drop the plaintext column.

DO $$
BEGIN
  -- Only migrate if `pin` column exists
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'employees'
      AND column_name = 'pin'
  ) THEN
    -- Ensure pin_hash column exists
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'employees'
        AND column_name = 'pin_hash'
    ) THEN
      ALTER TABLE public.employees ADD COLUMN pin_hash TEXT NOT NULL DEFAULT '';
    END IF;

    -- Hash existing plaintext PINs into pin_hash
    UPDATE public.employees
    SET pin_hash = extensions.crypt(pin, extensions.gen_salt('bf'))
    WHERE pin IS NOT NULL
      AND pin <> ''
      AND (pin_hash IS NULL OR pin_hash = '');

    -- Drop the plaintext column
    ALTER TABLE public.employees DROP COLUMN pin;
  END IF;
END;
$$;

-- ── 3. RPC: verify_employee_pin ──
CREATE OR REPLACE FUNCTION public.verify_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_store UUID;
  v_hash TEXT;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT pin_hash INTO v_hash
  FROM public.employees
  WHERE id = p_employee_id
    AND store_id = v_store
    AND is_active = true;

  IF v_hash IS NULL THEN
    RETURN false;
  END IF;

  RETURN v_hash = crypt(p_pin, v_hash);
END;
$$;

REVOKE ALL ON FUNCTION public.verify_employee_pin(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.verify_employee_pin(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.verify_employee_pin(UUID, TEXT) TO authenticated;

-- ── 4. RPC: set_employee_pin ──
CREATE OR REPLACE FUNCTION public.set_employee_pin(
  p_employee_id UUID,
  p_pin TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_store UUID;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  UPDATE public.employees
  SET pin_hash = crypt(p_pin, gen_salt('bf'))
  WHERE id = p_employee_id
    AND store_id = v_store;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Employee not found in your store';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.set_employee_pin(UUID, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.set_employee_pin(UUID, TEXT) TO authenticated;

-- ── 5. RPC: create_employee ──
CREATE OR REPLACE FUNCTION public.create_employee(
  p_name TEXT,
  p_pin TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_store UUID;
  v_id UUID;
  v_result JSONB;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF COALESCE(btrim(p_name), '') = '' THEN
    RAISE EXCEPTION 'Employee name is required';
  END IF;

  IF p_pin IS NULL OR length(p_pin) < 4 THEN
    RAISE EXCEPTION 'PIN must be at least 4 digits';
  END IF;

  INSERT INTO public.employees (name, pin_hash, is_active, store_id)
  VALUES (btrim(p_name), crypt(p_pin, gen_salt('bf')), true, v_store)
  RETURNING id INTO v_id;

  SELECT jsonb_build_object(
    'id', e.id,
    'name', e.name,
    'is_active', e.is_active,
    'created_at', e.created_at
  ) INTO v_result
  FROM public.employees e
  WHERE e.id = v_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_employee(TEXT, TEXT) FROM anon;
GRANT EXECUTE ON FUNCTION public.create_employee(TEXT, TEXT) TO authenticated;

-- ── 6. RPC: employee_clock_in ──
-- Idempotent: if already clocked in today (Jakarta), return existing record.
CREATE OR REPLACE FUNCTION public.employee_clock_in(
  p_employee_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID;
  v_today DATE;
  v_existing JSONB;
  v_new_id UUID;
  v_result JSONB;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Verify employee belongs to this store and is active
  IF NOT EXISTS (
    SELECT 1 FROM public.employees
    WHERE id = p_employee_id AND store_id = v_store AND is_active = true
  ) THEN
    RAISE EXCEPTION 'Employee not found or inactive';
  END IF;

  v_today := (now() AT TIME ZONE 'Asia/Jakarta')::date;

  -- Check if already clocked in today
  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_existing
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.employee_id = p_employee_id
    AND ar.store_id = v_store
    AND (ar.clock_in AT TIME ZONE 'Asia/Jakarta')::date = v_today;

  IF v_existing IS NOT NULL THEN
    -- Already clocked in today — return existing record
    RETURN v_existing;
  END IF;

  -- Create new clock-in record using server time
  INSERT INTO public.attendance_records (employee_id, store_id, clock_in)
  VALUES (p_employee_id, v_store, now())
  RETURNING id INTO v_new_id;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = v_new_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.employee_clock_in(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.employee_clock_in(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.employee_clock_in(UUID) TO authenticated;

-- ── 7. RPC: employee_clock_out ──
CREATE OR REPLACE FUNCTION public.employee_clock_out(
  p_record_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_store UUID;
  v_result JSONB;
BEGIN
  v_store := public.current_store_id();
  IF v_store IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Update clock_out using server time
  UPDATE public.attendance_records
  SET clock_out = now()
  WHERE id = p_record_id
    AND store_id = v_store
    AND clock_out IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Record not found, not in your store, or already clocked out';
  END IF;

  SELECT jsonb_build_object(
    'id', ar.id,
    'employee_id', ar.employee_id,
    'clock_in', ar.clock_in,
    'clock_out', ar.clock_out,
    'notes', ar.notes,
    'created_at', ar.created_at,
    'employees', jsonb_build_object('name', e.name)
  ) INTO v_result
  FROM public.attendance_records ar
  JOIN public.employees e ON e.id = ar.employee_id
  WHERE ar.id = p_record_id;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.employee_clock_out(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.employee_clock_out(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.employee_clock_out(UUID) TO authenticated;
