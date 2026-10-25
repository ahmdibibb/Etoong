-- ============================================
-- Migration: Create Attendance Tables
-- (employees + attendance_records)
-- Idempotent — safe to re-run.
-- Requires: stores table + profiles.store_id
--           from add_tax_store_expense_guards.sql
-- ============================================

-- ── 0. Ensure helper functions exist ──
-- CREATE OR REPLACE = idempotent; no harm if already present.

CREATE OR REPLACE FUNCTION public.current_store_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  SELECT store_id FROM public.profiles WHERE id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.set_store_id_from_profile()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.store_id IS NULL THEN
      NEW.store_id := public.current_store_id();
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    NEW.store_id := OLD.store_id;
  END IF;
  RETURN NEW;
END;
$$;

-- ── 1. Create employees table ──
CREATE TABLE IF NOT EXISTS public.employees (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name       TEXT NOT NULL,
  pin_hash   TEXT NOT NULL DEFAULT '',
  is_active  BOOLEAN NOT NULL DEFAULT true,
  store_id   UUID REFERENCES public.stores(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- If employees already exists but is missing columns:
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS store_id   UUID REFERENCES public.stores(id);
ALTER TABLE public.employees
  ADD COLUMN IF NOT EXISTS pin_hash   TEXT NOT NULL DEFAULT '';

-- ── 2. Create attendance_records table ──
CREATE TABLE IF NOT EXISTS public.attendance_records (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_id UUID NOT NULL REFERENCES public.employees(id) ON DELETE CASCADE,
  store_id    UUID REFERENCES public.stores(id),
  clock_in    TIMESTAMPTZ NOT NULL DEFAULT now(),
  clock_out   TIMESTAMPTZ,
  notes       TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- If attendance_records already exists but is missing store_id:
ALTER TABLE public.attendance_records
  ADD COLUMN IF NOT EXISTS store_id UUID REFERENCES public.stores(id);

-- ── 3. Backfill store_id — MANUAL ──
-- Multi-store setup: backfill TIDAK dilakukan otomatis.
-- Jalankan query diagnostik ini dulu untuk melihat karyawan tanpa toko:
--
--   SELECT e.id, e.name, e.store_id
--   FROM public.employees e
--   WHERE e.store_id IS NULL;
--
-- Lalu lihat daftar toko yang tersedia:
--
--   SELECT s.id, s.name, s.owner_id, p.full_name
--   FROM public.stores s
--   JOIN public.profiles p ON p.id = s.owner_id;
--
-- Assign karyawan ke toko yang benar satu per satu:
--
--   UPDATE public.employees
--   SET store_id = '<store-uuid-here>'
--   WHERE id = '<employee-uuid-here>';
--
-- Atau assign semua sekaligus ke satu toko (jika memang milik toko yang sama):
--
--   UPDATE public.employees
--   SET store_id = '<store-uuid-here>'
--   WHERE store_id IS NULL;
--
-- Setelah employees di-assign, backfill attendance_records dari employee:
--
--   UPDATE public.attendance_records ar
--   SET store_id = e.store_id
--   FROM public.employees e
--   WHERE ar.employee_id = e.id
--     AND ar.store_id IS NULL;
--
-- ⚠️  PENTING: Karyawan dengan store_id NULL TIDAK akan terlihat di
--    aplikasi karena RLS policy memfilter berdasarkan store_id.
--    Pastikan semua karyawan sudah di-assign sebelum menggunakan fitur absensi.

-- ── 4. Enable RLS ──
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;

-- ── 5. Triggers: auto-fill store_id using existing function ──
DROP TRIGGER IF EXISTS set_employees_store_id ON public.employees;
CREATE TRIGGER set_employees_store_id
  BEFORE INSERT OR UPDATE ON public.employees
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

DROP TRIGGER IF EXISTS set_attendance_records_store_id ON public.attendance_records;
CREATE TRIGGER set_attendance_records_store_id
  BEFORE INSERT OR UPDATE ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.set_store_id_from_profile();

-- ── 6. RLS Policies: employees ──
-- SELECT
DROP POLICY IF EXISTS "Store can view employees" ON public.employees;
CREATE POLICY "Store can view employees" ON public.employees
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

-- INSERT
DROP POLICY IF EXISTS "Store can create employees" ON public.employees;
CREATE POLICY "Store can create employees" ON public.employees
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

-- UPDATE
DROP POLICY IF EXISTS "Store can update employees" ON public.employees;
CREATE POLICY "Store can update employees" ON public.employees
  FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

-- ── 7. RLS Policies: attendance_records ──
-- SELECT
DROP POLICY IF EXISTS "Store can view attendance" ON public.attendance_records;
CREATE POLICY "Store can view attendance" ON public.attendance_records
  FOR SELECT TO authenticated
  USING (store_id = public.current_store_id());

-- INSERT
DROP POLICY IF EXISTS "Store can create attendance" ON public.attendance_records;
CREATE POLICY "Store can create attendance" ON public.attendance_records
  FOR INSERT TO authenticated
  WITH CHECK (store_id = public.current_store_id());

-- UPDATE (for clock_out)
DROP POLICY IF EXISTS "Store can update attendance" ON public.attendance_records;
CREATE POLICY "Store can update attendance" ON public.attendance_records
  FOR UPDATE TO authenticated
  USING (store_id = public.current_store_id())
  WITH CHECK (store_id = public.current_store_id());

-- No DELETE policy for attendance_records (by design).

-- ── 8. Unique partial index: one clock-in per employee per Jakarta day ──
-- Drop first to make idempotent.
DROP INDEX IF EXISTS public.idx_attendance_one_per_day;
CREATE UNIQUE INDEX idx_attendance_one_per_day
  ON public.attendance_records (
    employee_id,
    ((clock_in AT TIME ZONE 'Asia/Jakarta')::date)
  );

-- ── 9. Performance indexes ──
CREATE INDEX IF NOT EXISTS idx_attendance_store_clockin
  ON public.attendance_records (store_id, clock_in);

CREATE INDEX IF NOT EXISTS idx_employees_store
  ON public.employees (store_id);
