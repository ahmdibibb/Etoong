-- ============================================
-- Migration: Lock Down Expense Categories
-- DROP INSERT/UPDATE/DELETE policies,
-- keep only SELECT for authenticated.
-- Add UNIQUE(name) after deduplication.
-- Idempotent — safe to re-run.
-- ============================================

-- ── 1. Deduplicate category names ──
-- Keep the oldest row per name; reassign daily_expenses references first.
DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN
    SELECT name, (min(id::text))::uuid AS keep_id
    FROM public.expense_categories
    GROUP BY name
    HAVING count(*) > 1
  LOOP
    -- Point daily_expenses to the surviving category
    UPDATE public.daily_expenses
    SET category_id = r.keep_id
    WHERE category_id IN (
      SELECT id FROM public.expense_categories
      WHERE name = r.name AND id <> r.keep_id
    );

    -- Delete the duplicates
    DELETE FROM public.expense_categories
    WHERE name = r.name AND id <> r.keep_id;
  END LOOP;
END;
$$;

-- ── 2. Add UNIQUE constraint on name ──
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.expense_categories'::regclass
      AND contype = 'u'
      AND conname = 'expense_categories_name_key'
  ) THEN
    ALTER TABLE public.expense_categories
      ADD CONSTRAINT expense_categories_name_key UNIQUE (name);
  END IF;
END;
$$;

-- ── 3. Drop mutation policies (keep SELECT only) ──
DROP POLICY IF EXISTS "Authenticated users can insert categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can update categories" ON public.expense_categories;
DROP POLICY IF EXISTS "Authenticated users can delete categories" ON public.expense_categories;
