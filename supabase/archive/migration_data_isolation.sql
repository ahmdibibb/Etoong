-- ============================================
-- KOPRAS POS - Data Isolation Migration
-- Setiap akun (toko) hanya bisa lihat datanya sendiri
-- ============================================
-- JALANKAN SCRIPT INI DI SUPABASE SQL EDITOR

-- ============================================
-- STEP 1: Hapus data testing developer (OPSIONAL)
-- Ganti 'EMAIL_DEVELOPER_ANDA' dengan email akun tes Anda
-- ============================================

-- Hapus transaksi & items milik developer
DELETE FROM public.transaction_items
WHERE transaction_id IN (
  SELECT id FROM public.transactions
  WHERE cashier_id = (
    SELECT id FROM public.profiles WHERE email = 'EMAIL_DEVELOPER_ANDA'
  )
);

DELETE FROM public.transactions
WHERE cashier_id = (
  SELECT id FROM public.profiles WHERE email = 'EMAIL_DEVELOPER_ANDA'
);

-- Hapus produk milik developer
DELETE FROM public.products
WHERE created_by = (
  SELECT id FROM public.profiles WHERE email = 'EMAIL_DEVELOPER_ANDA'
);

-- Hapus profil & akun developer (opsional, bisa juga lewat Supabase Dashboard > Auth)
-- DELETE FROM public.profiles WHERE email = 'EMAIL_DEVELOPER_ANDA';

-- ============================================
-- STEP 2: Update RLS Policies — Per-Store Isolation
-- ============================================

-- === PRODUCTS ===
-- Drop old policies
DROP POLICY IF EXISTS "Authenticated users can view products" ON public.products;
DROP POLICY IF EXISTS "Authenticated users can create products" ON public.products;
DROP POLICY IF EXISTS "Authenticated users can update products" ON public.products;
DROP POLICY IF EXISTS "Authenticated users can delete products" ON public.products;

-- New policies: user hanya bisa lihat/kelola produk yang dia buat
CREATE POLICY "Users can view own products" ON public.products
  FOR SELECT TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can create own products" ON public.products
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);

CREATE POLICY "Users can update own products" ON public.products
  FOR UPDATE TO authenticated USING (auth.uid() = created_by);

CREATE POLICY "Users can delete own products" ON public.products
  FOR DELETE TO authenticated USING (auth.uid() = created_by);

-- === TRANSACTIONS ===
-- Drop old policies
DROP POLICY IF EXISTS "Authenticated users can view transactions" ON public.transactions;
DROP POLICY IF EXISTS "Authenticated users can create transactions" ON public.transactions;

-- New policies: user hanya bisa lihat transaksi miliknya sendiri
CREATE POLICY "Users can view own transactions" ON public.transactions
  FOR SELECT TO authenticated USING (auth.uid() = cashier_id);

CREATE POLICY "Users can create own transactions" ON public.transactions
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = cashier_id);

-- === TRANSACTION ITEMS ===
-- Drop old policies
DROP POLICY IF EXISTS "Authenticated users can view transaction items" ON public.transaction_items;
DROP POLICY IF EXISTS "Authenticated users can create transaction items" ON public.transaction_items;

-- New policies: user hanya bisa lihat items dari transaksi miliknya
CREATE POLICY "Users can view own transaction items" ON public.transaction_items
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_id AND t.cashier_id = auth.uid()
    )
  );

CREATE POLICY "Users can create transaction items" ON public.transaction_items
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.transactions t
      WHERE t.id = transaction_id AND t.cashier_id = auth.uid()
    )
  );
