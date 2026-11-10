-- ============================================
-- KALKULASI HARIAN - Database Schema
-- ============================================

-- 1. Expense Categories table
CREATE TABLE IF NOT EXISTS public.expense_categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  icon TEXT,
  is_default BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Daily Expenses table
CREATE TABLE IF NOT EXISTS public.daily_expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  expense_date DATE NOT NULL,
  category_id UUID NOT NULL REFERENCES public.expense_categories(id) ON DELETE RESTRICT,
  amount INTEGER NOT NULL CHECK (amount > 0),
  description TEXT,
  created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================
-- INDEXES
-- ============================================
CREATE INDEX IF NOT EXISTS idx_daily_expenses_date ON public.daily_expenses(expense_date);
CREATE INDEX IF NOT EXISTS idx_daily_expenses_category ON public.daily_expenses(category_id);
CREATE INDEX IF NOT EXISTS idx_daily_expenses_created_by ON public.daily_expenses(created_by);

-- ============================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================
ALTER TABLE public.expense_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_expenses ENABLE ROW LEVEL SECURITY;

-- Expense Categories: all authenticated users can read
CREATE POLICY "Authenticated users can view categories" ON public.expense_categories
  FOR SELECT TO authenticated USING (true);

-- Only admins can modify categories (untuk sementara semua user bisa, nanti bisa disesuaikan)
CREATE POLICY "Authenticated users can insert categories" ON public.expense_categories
  FOR INSERT TO authenticated WITH CHECK (true);

CREATE POLICY "Authenticated users can update categories" ON public.expense_categories
  FOR UPDATE TO authenticated USING (true);

CREATE POLICY "Authenticated users can delete categories" ON public.expense_categories
  FOR DELETE TO authenticated USING (true);

-- Daily Expenses: users can only CRUD their own expenses
CREATE POLICY "Users can view own expenses" ON public.daily_expenses
  FOR SELECT TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can create own expenses" ON public.daily_expenses
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);

CREATE POLICY "Users can update own expenses" ON public.daily_expenses
  FOR UPDATE TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can delete own expenses" ON public.daily_expenses
  FOR DELETE TO authenticated USING (auth.uid() = created_by);

-- ============================================
-- DEFAULT DATA - Insert 2 default categories
-- ============================================
INSERT INTO public.expense_categories (name, icon, is_default)
VALUES 
  ('Belanja', '🛒', true),
  ('Lain-lain', '📦', true)
ON CONFLICT DO NOTHING;
